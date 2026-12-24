"""每一句台詞用哪張臉（ST-95）：moods/<章>.json 寫 {場景: {整句台詞: 臉}}，產生劇本時填進那一句的 mood。

放鬆 relaxed、難受 troubled；沒寫就是平常那張。台詞改了而對照表沒改會停下來，不會默默少一張臉。
"""
from __future__ import annotations

import json
from pathlib import Path

MOODS = ("relaxed", "troubled")
TABLES = Path(__file__).resolve().parent / "moods"


def _spoken(node):
    if isinstance(node, dict):
        if "speaker" in node and "text" in node:
            yield node
        node = list(node.values())
    if isinstance(node, list):
        for child in node:
            yield from _spoken(child)


def apply(document: dict, chapter: str) -> None:
    table = json.loads((TABLES / f"{chapter}.json").read_text(encoding="utf-8"))
    for ident, moods in table.items():
        lines = list(_spoken(document["scenes"].get(ident, {})))
        for text, mood in moods.items():
            hits = [line for line in lines if line["text"] == text]
            if not hits or mood not in MOODS:
                raise ValueError(f"moods/{chapter}.json 的 {ident}：找不到這一句，或臉不是 {'、'.join(MOODS)}：{text} [{mood}]")
            for line in hits:
                line["mood"] = mood
