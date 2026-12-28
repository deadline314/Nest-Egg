"""製作名單的資料（ST-99）：從素材登記抄出作者，寫成 data/ui/credits.json。用法（專案根目錄）：python tools/ui/build_credits.py [--check]

people 是製作團隊，只由人手填，這支程式重跑時原樣留著；空的時候名單不顯示那一段。
作者照登記的名字列一次；登記裡沒有名字的、用電子郵件當名字的，只算進「沒有留名字的人」，不把信箱放上畫面。
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "data/ui/credits.json"
FONTS = ["Glow Sans　Celestial Phineas", "Noto Sans　Adobe, Google", "Cubic 11　ACh-K", "JF Dot M+H 12　M+ FONTS PROJECT, COZ"]
NAMELESS = {"zh": "還有 OpenGameArt 和 Freesound 上沒有留名字的人", "ja": "OpenGameArt と Freesound の、名前のない作者のみなさん", "en": "and the unnamed authors on OpenGameArt and Freesound"}


def authors(path: str) -> list[str]:
    rows = json.loads((ROOT / path).read_text(encoding="utf-8"))
    names: dict[str, str] = {}
    for row in rows.values() if isinstance(rows, dict) else rows:
        whole = re.sub(r"\s*[(（].*?[)）]|, et al\.|, collection donated.*", "", str(row.get("author", ""))).strip()
        for name in (part.strip() for part in whole.split(",")):
            if name and name != "?" and "@" not in name and not re.match(r"Nest Egg|衍生自|Freesound", name):
                names.setdefault(name.casefold(), name)
    return sorted(names.values(), key=str.casefold)


def build() -> dict:
    kept = json.loads(OUT.read_text(encoding="utf-8")) if OUT.exists() else {}
    return {
        "note": "製作名單（ST-99）。people 由人手填：{\"role\": {\"zh\", \"ja\", \"en\"}, \"names\": [...]}，還沒有名字時留空，畫面上就沒有那一段。groups 由 tools/ui/build_credits.py 從素材登記產生，不要手改。",
        "people": kept.get("people", []),
        "groups": [
            {"role": {"zh": "場景素材", "ja": "背景素材", "en": "Scenery"}, "names": authors("assets_src/LICENSES.json")},
            {"role": {"zh": "聲音和音樂", "ja": "音と音楽", "en": "Sound and music"}, "names": authors("assets_src/audio/LICENSES.json"), "after": NAMELESS},
            {"role": {"zh": "字型", "ja": "フォント", "en": "Fonts"}, "names": FONTS},
            {"role": {"zh": "引擎", "ja": "エンジン", "en": "Engine"}, "names": ["Godot Engine"]},
        ],
    }


if __name__ == "__main__":
    text = json.dumps(build(), ensure_ascii=False, indent=1) + "\n"
    if "--check" in sys.argv:
        sys.exit(0 if OUT.read_text(encoding="utf-8") == text else "data/ui/credits.json 和素材登記對不上，請重跑 tools/ui/build_credits.py")
    OUT.write_text(text, encoding="utf-8", newline="\n")
