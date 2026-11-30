#!/usr/bin/env python3
"""Build the voice-actor line list for a chapter (ST-66).

Every voiced line gets a running number, a stable audio file name, the character, the
kind of delivery (dialogue, cutscene, bubble, radio, combat call, recording), the scene,
a one-sentence situation note and the Chinese line. The list is what a voice actor reads
from, so it carries no engine field names.

Situation notes live in tools/story/vo_notes/<chapter>.json, keyed by scene id or by the
start of a scene id (the longest match wins). A voiced scene without a note is an error:
add the note rather than shipping a line nobody explained.

  python tools/story/vo_script.py ch1_kasa            # write design/13-story-v2/vo/ch1_kasa.tsv
  python tools/story/vo_script.py ch1_kasa --check    # fail if notes are missing or the file is stale
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from voice_pattern_scan import UNVOICED  # noqa: E402

OUT_DIR = ROOT / "design/13-story-v2/vo"
HEADER = ["編號", "音檔名", "角色", "類型", "場景", "情境", "台詞"]
KIND = {"dialogue": "對話", "animated": "過場", "bubbles": "氣泡", "radio": "通訊"}
COMBAT_SCENE = re.compile(r"^ch\d+_k_")  # 戰鬥中的短喊話場景


def _note(notes: dict, scene: str) -> str | None:
    best = None
    for key, text in notes.items():
        if key.startswith("_"):
            continue
        if scene.startswith(key) and (best is None or len(key) > len(best[0])):
            best = (key, text)
    return best[1] if best else None


def _lines(data: dict):
    """(scene, mode, speaker, text) in authoring order, each line once per scene."""
    seen = set()

    def walk(node, scene, mode):
        if isinstance(node, dict):
            speaker, text = node.get("speaker"), node.get("text")
            if isinstance(speaker, str) and speaker and speaker not in UNVOICED and isinstance(text, str):
                if (scene, speaker, text) not in seen:
                    seen.add((scene, speaker, text))
                    yield scene, mode, speaker, text
            for key, value in node.items():
                if key in ("ja", "en") or key.endswith("_ja") or key.endswith("_en") or key == "options":
                    continue
                yield from walk(value, scene, mode)
        elif isinstance(node, list):
            for value in node:
                yield from walk(value, scene, mode)

    for scene_id, scene in data.get("scenes", {}).items():
        yield from walk(scene, scene_id, scene.get("mode", ""))
    yield from walk(data.get("death_sequences", []), "death_sequences", "recording")


def build(chapter: str) -> tuple[list[list[str]], list[str]]:
    data = json.loads((ROOT / f"data/story/{chapter}.json").read_text(encoding="utf-8"))
    notes_path = ROOT / f"tools/story/vo_notes/{chapter}.json"
    notes = json.loads(notes_path.read_text(encoding="utf-8")) if notes_path.exists() else {}
    speakers = data.get("speakers", {})
    prefix = chapter.split("_")[0].upper()
    rows, missing = [], []
    per_scene: dict[str, int] = {}
    for scene, mode, speaker, text in _lines(data):
        note = _note(notes, scene)
        if note is None:
            if scene not in missing:
                missing.append(scene)
            continue
        per_scene[scene] = per_scene.get(scene, 0) + 1
        kind = "戰鬥喊話" if COMBAT_SCENE.match(scene) else ("復原畫面" if scene == "death_sequences" else KIND.get(mode, "錄音"))
        name = speakers.get(speaker, {}).get("name", speaker)
        number = f"{prefix}-{len(rows) + 1:04d}"
        audio = f"{scene}_{per_scene[scene]:02d}"
        rows.append([number, audio, name, kind, scene, note, text])
    return rows, missing


def render(rows: list[list[str]]) -> str:
    lines = ["\t".join(HEADER)] + ["\t".join(cell.replace("\t", " ") for cell in row) for row in rows]
    return "﻿" + "\n".join(lines) + "\n"  # 開頭的 BOM 讓試算表直接打開不亂碼；換行和 repo 一樣用 LF


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("chapter")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    rows, missing = build(args.chapter)
    if missing:
        print(f"[vo_script] {args.chapter}：這些場景有台詞但沒有情境說明（tools/story/vo_notes/{args.chapter}.json）：{', '.join(missing)}")
        return 1
    out = OUT_DIR / f"{args.chapter}.tsv"
    text = render(rows)
    if args.check:
        current = out.read_bytes().decode("utf-8") if out.exists() else ""
        if current != text:
            print(f"[vo_script] {out.relative_to(ROOT)} 和目前的台詞不一致，重跑 python tools/story/vo_script.py {args.chapter}")
            return 1
        print(f"[vo_script] {args.chapter}：{len(rows)} 句，清單是最新的")
        return 0
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    out.write_bytes(text.encode("utf-8"))
    print(f"[vo_script] wrote {out.relative_to(ROOT)} ({len(rows)} lines)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
