"""Batch body-keypoint prediction for the motion atlas readback (NE-535): does a pose model read the drawn character the way the rig says?

    D:/ComfyUI/.venv-aot-amd/Scripts/python.exe tools/comfyui/pose_readback.py --images <folder of .png> --out keypoints.json
Wrap with tools/comfyui/gpu_lock.py so it never runs while a ComfyUI job holds the GPU. Loads SAM 3D Body once (see pose_keypoints.py
for the model and the MHR70 keypoint layout) and writes {"<file name>": {"people": n, "points": {...}}} for every picture.
"""
import argparse
import gc
import json
import sys
from pathlib import Path

COMFY = Path("D:/ComfyUI")
NAMES = {0: "nose", 5: "left_shoulder", 6: "right_shoulder", 7: "left_elbow", 8: "right_elbow", 9: "left_hip", 10: "right_hip",
         11: "left_knee", 12: "right_knee", 13: "left_ankle", 14: "right_ankle", 41: "right_wrist", 62: "left_wrist", 69: "neck"}


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--images", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--model", default="sam_3d_body_dinov3_bf16.safetensors")
    args = ap.parse_args()
    sys.path = [p for p in sys.path if Path(p or ".").resolve() != Path(__file__).resolve().parent]
    sys.path.insert(0, str(COMFY))
    import numpy as np
    import torch
    from PIL import Image
    import comfy_extras.nodes_sam3d_body as nb
    import comfy.model_management as model_management
    torch.set_grad_enabled(False)
    results = {}
    model = None
    try:
        model = nb.SAM3DBody_Loader.execute(args.model).args[0]
        for path in sorted(Path(args.images).glob("*.png")):
            img = Image.open(path).convert("RGB")
            arr = torch.from_numpy(np.asarray(img).astype(np.float32) / 255.0)[None]
            people = nb.SAM3DBody_Predict.execute(model, arr, run_hand_refinement=False).args[0]["frames"][0]
            entry = {"people": len(people), "size": list(img.size)}
            if people:
                kp = np.asarray(people[0]["pred_keypoints_2d"], dtype=float)
                entry["points"] = {name: [round(float(kp[i, 0]), 1), round(float(kp[i, 1]), 1)] for i, name in NAMES.items()}
            results[path.name] = entry
            print(path.name, entry["people"], flush=True)
        Path(args.out).write_text(json.dumps(results, indent=1), encoding="utf8")
    finally:
        model_management.unload_all_models()
        model = None
        gc.collect()


if __name__ == "__main__":
    main()
