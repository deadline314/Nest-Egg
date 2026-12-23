"""把一套受擊音與戰鬥配樂（assets_src/audio/sound_sets/<代號>.json）寫進加工清單（NE-600）。

用法：python tools/audio/apply_sound_set.py a|b|c
接著跑 build_audio.py（重做有變的檔）與 Godot 匯入。套組檔：sfx 是加工清單的 sfx 項目；music 是曲目 id → {source: 加工清單的 music 項目, bpm}。
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SETS = ROOT / "assets_src" / "audio" / "sound_sets"


def merge(chosen: dict, pipeline: dict, bank: dict, music: dict) -> None:
    for sound_id, entry in chosen["sfx"].items():
        pipeline["sfx"][sound_id] = entry
        if sound_id in bank["sounds"]:  # 加工工具會保留音效庫裡的音量與說明，所以兩邊一起寫
            bank["sounds"][sound_id].update(volume_db=entry["volume_db"], note=entry["note"])
    for track_id, entry in chosen["music"].items():
        pipeline["music"][track_id] = entry["source"]
        music["tracks"][track_id].update(bpm=entry["bpm"], downbeat=0.0)


def main() -> int:
    path = SETS / f"{sys.argv[1] if len(sys.argv) == 2 else ''}.json"
    if not path.is_file():
        print(f"用法：apply_sound_set.py {'|'.join(sorted(p.stem for p in SETS.glob('*.json')))}")
        return 2
    files = [ROOT / "assets_src/audio/pipeline.json", ROOT / "data/audio/sound_bank.json", ROOT / "data/audio/music.json"]
    data = [json.loads(f.read_text(encoding="utf-8")) for f in files]
    merge(json.loads(path.read_text(encoding="utf-8")), *data)
    for file, content in zip(files, data):
        file.write_text(json.dumps(content, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")
    print(f"已套用 {path.name}；接著跑 build_audio.py 與匯入")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
