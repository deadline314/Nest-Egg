"""換掉音效之前的存檔與對齊（NE-576）：音效實驗室的「舊的／現在」對照從 tools/sound_lab/compare/replaced/ 讀。

用法：
  python tools/audio/replaced_sounds.py keep <音效 id>…     換掉之前先跑：把現在的音檔與素材編號存起來（已經存過的不覆蓋，--force 才重存）
  python tools/audio/replaced_sounds.py match [音效 id…]    換好之後跑：量新舊的最大瞬時響度，寫下讓舊音和新音一樣大聲要加幾分貝
  python tools/audio/replaced_sounds.py check                檢查：檔案都在、沒有多餘的檔、和現在的聲音真的不同、對齊的分貝是最新的

響度用最大瞬時響度（EBU R128 的 M），多個變體取平均；環境音這類長聲音也用同一把尺。
"""
from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import audio_lib as lib  # noqa: E402
from ab_report import momentary_max  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
NOTE = "換掉之前的音效，只給音效實驗室對照。由 tools/audio/replaced_sounds.py 產生，不要手改。match_db 是讓舊音和新音一樣大聲要加的分貝。"
TOLERANCE_DB = 0.3


class Store:
    """舊音的資料夾；root 換成別的專案根目錄就能在暫存資料夾測試。"""

    def __init__(self, root: Path = ROOT):
        self.root = root
        self.dir = root / "tools" / "sound_lab" / "compare" / "replaced"
        self.path = self.dir / "index.json"
        self.bank = json.loads((root / "data" / "audio" / "sound_bank.json").read_text(encoding="utf-8"))["sounds"]
        slots = json.loads((root / "data" / "audio" / "slots.json").read_text(encoding="utf-8"))["slots"]
        self.assets = {s["target"]: s["current"] for s in slots if s["kind"] != "music"}
        self.sounds = json.loads(self.path.read_text(encoding="utf-8"))["sounds"] if self.path.exists() else {}

    def current(self, sound: str) -> list[Path]:
        return [self.root / f.replace("res://", "") for f in self.bank[sound]["files"]]

    def old(self, sound: str) -> list[Path]:
        return [self.dir / f for f in self.sounds[sound]["files"]]

    def save(self) -> None:
        self.dir.mkdir(parents=True, exist_ok=True)
        (self.dir / ".gdignore").touch()
        text = json.dumps({"_說明": NOTE, "sounds": dict(sorted(self.sounds.items()))}, ensure_ascii=False, indent=1)
        self.path.write_text(text + "\n", encoding="utf-8", newline="\n")

    def keep(self, ids: list[str], force: bool = False) -> list[str]:
        """存下現在的聲音；回傳這次真的存了哪些。"""
        unknown = [i for i in ids if i not in self.bank]
        if unknown:
            raise SystemExit("音效庫沒有：" + "、".join(unknown))
        kept = []
        self.dir.mkdir(parents=True, exist_ok=True)
        for sound in ids:
            if sound in self.sounds and not force:
                continue
            for stale in self.old(sound) if sound in self.sounds else []:
                stale.unlink(missing_ok=True)
            files = []
            for number, source in enumerate(self.current(sound), 1):
                target = self.dir / f"{sound}_{number:02d}.ogg"
                shutil.copyfile(source, target)
                files.append(target.name)
            self.sounds[sound] = {"files": files, "assets": self.assets.get(sound, []), "match_db": 0.0}
            kept.append(sound)
        self.save()
        return kept

    def match(self, ids: list[str]) -> dict[str, float]:
        out = self.gaps(ids or list(self.sounds))
        for sound, gap in out.items():
            self.sounds[sound]["match_db"] = gap
        self.save()
        return out

    def gaps(self, ids: list[str]) -> dict[str, float]:
        """量測都在等 ffmpeg，同時跑幾個。"""
        with ThreadPoolExecutor(4) as pool:
            return dict(zip(ids, pool.map(self.gap, ids)))

    def gap(self, sound: str) -> float:
        return round(loudness(self.current(sound)) - loudness(self.old(sound)), 1)

    def problems(self) -> list[str]:
        out = []
        expected = {"index.json", ".gdignore"}
        ready = [s for s in self.sounds if s in self.bank and all(p.exists() for p in self.old(s))]
        gaps = self.gaps(ready)
        for sound, entry in self.sounds.items():
            expected.update(entry["files"])
            missing = [p.name for p in self.old(sound) if not p.exists()]
            if sound not in self.bank:
                out.append(f"{sound}：音效庫已經沒有這個聲音")
            elif missing:
                out.append(f"{sound}：舊檔不見了：{'、'.join(missing)}")
            elif [digest(p) for p in self.old(sound)] == [digest(p) for p in self.current(sound)]:
                out.append(f"{sound}：和現在的聲音一樣，還沒換掉")
            elif abs(gaps[sound] - float(entry["match_db"])) > TOLERANCE_DB:
                out.append(f"{sound}：音量沒有對齊（記 {entry['match_db']}，量到 {gaps[sound]}），重跑 match {sound}")
        if self.dir.exists():
            out += [f"{p.name}：沒有被 index.json 用到" for p in sorted(self.dir.iterdir()) if p.name not in expected]
        return out


def digest(path: Path) -> str:
    return hashlib.md5(path.read_bytes()).hexdigest()


def loudness(files: list[Path]) -> float:
    return float(np.mean([momentary_max(lib.decode(p)) for p in files]))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("action", choices=["keep", "match", "check"])
    parser.add_argument("ids", nargs="*")
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args()
    store = Store()
    if args.action == "keep":
        print("存了：" + ("、".join(store.keep(args.ids, args.force)) or "沒有新的"))
    elif args.action == "match":
        for sound, gap in store.match(args.ids).items():
            print(f"{sound}：舊音加 {gap:+.1f} dB")
    else:
        problems = store.problems()
        print("\n".join(problems) or f"{len(store.sounds)} 個舊音都對得上")
        return 1 if problems else 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
