"""replaced_sounds.py 的自我檢查：存舊音、換檔、對齊、檢查，都在暫存資料夾做。

用法：python tools/audio/test_replaced_sounds.py
"""
import json
import sys
import tempfile
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import audio_lib as lib  # noqa: E402
from replaced_sounds import Store  # noqa: E402


def write(path: Path, gain: float, hz: float) -> None:
    t = np.arange(int(0.6 * lib.SR)) / lib.SR
    lib.encode_ogg((np.sin(2 * np.pi * hz * t) * gain).astype(np.float32), path)


def main() -> int:
    with tempfile.TemporaryDirectory() as folder:
        root = Path(folder)
        (root / "data/audio").mkdir(parents=True)
        (root / "audio/sfx").mkdir(parents=True)
        (root / "data/audio/sound_bank.json").write_text(json.dumps({"sounds": {"a": {"files": ["res://audio/sfx/a_01.ogg"]}}}), encoding="utf-8")
        (root / "data/audio/slots.json").write_text(json.dumps({"slots": [{"target": "a", "kind": "sfx", "current": ["GUN-0001"]}]}), encoding="utf-8")
        sound = root / "audio/sfx/a_01.ogg"
        write(sound, 0.1, 440)
        store = Store(root)
        assert store.keep(["a"]) == ["a"] and store.keep(["a"]) == [], "已經存過的不覆蓋"
        assert any("還沒換掉" in p for p in Store(root).problems())
        write(sound, 0.2, 440)
        assert any("沒有對齊" in p for p in Store(root).problems())
        gap = Store(root).match([])["a"]
        assert 5.5 < gap < 6.5, f"兩倍振幅要差約 6 dB，量到 {gap}"
        assert Store(root).problems() == [] and Store(root).sounds["a"]["assets"] == ["GUN-0001"]
        (store.dir / "extra.ogg").write_bytes(b"x")
        assert any("extra.ogg" in p for p in Store(root).problems())
    assert Store().problems() == [], "\n".join(Store().problems())
    print("replaced_sounds: OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
