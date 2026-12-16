"""Side-by-side video from tools/run_compare.gd: left = before, right = after, first at 1/slow speed, then normal speed.

    python tools/run_compare.py --root <folder with before/ and after/> --out run_compare.mp4 [--slow 4] [--normal 2]
         [--title "跑步"] [--note "改後：..."]
Each side is a centre crop (the camera is locked on the character), so the character fills about two thirds of the panel height.
Needs ffmpeg (PATH or C:/ffmpeg/bin) and Pillow.
"""
import argparse
import json
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

FONT = "C:/Windows/Fonts/msjhbd.ttc"
PANEL = (720, 810)
BAND = 96


def ffmpeg() -> str:
    found = shutil.which("ffmpeg") or ("C:/ffmpeg/bin/ffmpeg.exe" if Path("C:/ffmpeg/bin/ffmpeg.exe").exists() else None)
    if not found:
        sys.exit("ffmpeg not found")
    return found


def key_frames(track: list) -> dict:
    """Williams' run keys for one stride of the front foot, from the recorded track (steady run only):
    contact = the front foot lands; down = pelvis lowest while it is planted; passing = the back foot swings past it;
    up = pelvis highest while both feet are off the ground."""
    import numpy as np
    run = [k for k, t in enumerate(track) if t["run"]][40:]
    ground = max(track[k]["ff"][1] for k in run)
    planted = {k: track[k]["ff"][1] > ground - 0.6 and abs(track[k]["ff"][0] - track[k - 1]["ff"][0]) < 0.9 for k in run}
    contact = next(k for k in run[1:] if planted[k] and not planted[k - 1])
    stance = [k for k in run if k >= contact and planted.get(k)]
    stance = stance[: next((i for i in range(1, len(stance)) if stance[i] != stance[i - 1] + 1), len(stance))]
    down = max(stance, key=lambda k: track[k]["hip"][1])
    passing = min(stance, key=lambda k: abs(track[k]["fb"][0] - track[k]["ff"][0]))
    after = [k for k in run if k > stance[-1] and k < stance[-1] + 20]
    airborne = [k for k in after if track[k]["ff"][1] < ground - 0.6 and track[k]["fb"][1] < ground - 0.6] or after
    up = min(airborne, key=lambda k: track[k]["hip"][1])
    return {"觸地": contact, "下沉": down, "經過": passing, "騰空": up}


def keypose_sheet(root: Path, out: str) -> None:
    font = ImageFont.truetype(FONT, 44)
    rows = []
    for tag, label in (("before", "現在"), ("after", "改後")):
        track = json.loads((root / tag / "track.json").read_text(encoding="utf8"))
        keys = key_frames(track)
        tiles = []
        for name, k in keys.items():
            img = Image.open(root / tag / f"f{k:05d}.jpg")
            w, h = img.size
            tile = img.crop((int(w * 0.34), int(h * 0.2), int(w * 0.66), int(h * 0.96)))
            ImageDraw.Draw(tile).text((14, 8), f"{label}｜{name}", font=font, fill=(255, 230, 120))
            tiles.append(tile)
        rows.append(tiles)
        print(tag, keys)
    tw, th = rows[0][0].size
    sheet = Image.new("RGB", (tw * 4, th * 2 + 10), (14, 16, 22))
    for r, tiles in enumerate(rows):
        for c, tile in enumerate(tiles):
            sheet.paste(tile, (c * tw, r * (th + 10)))
    sheet.save(out, quality=88)
    print(f"wrote {out} {sheet.size}")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--slow", type=int, default=4)
    ap.add_argument("--normal", type=int, default=2)
    ap.add_argument("--title", default="凜 持槍 起跑 → 跑 → 急停")
    ap.add_argument("--note", default="改後：重做跑步")
    ap.add_argument("--keyposes", default="", help="also write a sheet of the four key poses (contact, down, passing, up) at full size")
    args = ap.parse_args()
    root = Path(args.root)
    if args.keyposes:
        keypose_sheet(root, args.keyposes)
    before = sorted((root / "before").glob("f*.jpg"))
    after = sorted((root / "after").glob("f*.jpg"))
    count = min(len(before), len(after))
    big, small = ImageFont.truetype(FONT, 40), ImageFont.truetype(FONT, 28)
    work = root / "_compose"
    lines = []
    for speed in ("slow", "normal"):
        folder = work / speed
        folder.mkdir(parents=True, exist_ok=True)
        for i in range(count):
            canvas = Image.new("RGB", (PANEL[0] * 2, PANEL[1] + BAND), (14, 16, 22))
            for side, frames in enumerate((before, after)):
                img = Image.open(frames[i])
                w, h = img.size
                box = (int(w * 0.3), int(h * 0.16), int(w * 0.7), int(h * 0.96))  # 角色約佔面板高度三分之二，腳底留在畫面內
                canvas.paste(img.crop(box).resize(PANEL, Image.LANCZOS), (side * PANEL[0], BAND))
            draw = ImageDraw.Draw(canvas)
            draw.text((20, 10), "現在", font=big, fill=(235, 235, 235))
            draw.text((PANEL[0] + 20, 10), args.note, font=big, fill=(255, 210, 120))
            draw.text((20, 58), args.title, font=small, fill=(170, 180, 200))
            draw.text((PANEL[0] + 20, 58), "0.25 倍慢速" if speed == "slow" else "正常速度（60 格）", font=small,
                      fill=(255, 140, 140) if speed == "slow" else (170, 180, 200))
            draw.line([(PANEL[0], BAND), (PANEL[0], BAND + PANEL[1])], fill=(14, 16, 22), width=4)
            canvas.save(folder / f"c{i:05d}.jpg", quality=90)
        repeats = 1 if speed == "slow" else args.normal
        duration = (args.slow if speed == "slow" else 1) / 60
        for _ in range(repeats):
            lines += [f"file '{(folder / f'c{i:05d}.jpg').as_posix()}'\nduration {duration:.6f}" for i in range(count)]
    lines.append(lines[-1].split("\n")[0])
    listing = work / "list.txt"
    listing.write_text("\n".join(lines), encoding="utf8")
    subprocess.run([ffmpeg(), "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", str(listing), "-fps_mode", "cfr", "-r", "60",
                    "-c:v", "libx264", "-preset", "slow", "-crf", "20", "-pix_fmt", "yuv420p", "-movflags", "+faststart", args.out], check=True)
    print(f"wrote {args.out} ({Path(args.out).stat().st_size / 1e6:.1f} MB, {count} frames per pass)")


if __name__ == "__main__":
    main()
