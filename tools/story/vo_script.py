#!/usr/bin/env python3
"""Build the voice-actor line list for a chapter (ST-66, NE-541).

Every voiced line gets a running number, a stable audio file name, the character, the
kind of delivery (dialogue, cutscene, bubble, radio, combat call, recording), the scene,
a one-sentence situation note, the tone (emotion, intensity, volume, pace, contour, note)
and the Chinese line. The list is what a voice actor reads from, so it carries no engine
field names.

Situation notes live in tools/story/vo_notes/<chapter>.json, keyed by scene id or by the
start of a scene id (the longest match wins). A voiced scene without a note is an error:
add the note rather than shipping a line nobody explained.

Tone tags live in tools/story/vo_tone/<chapter>.json, keyed by audio file name, each with
a copy of the line it was written for. Fields not tagged are inferred from the kind, the
situation note, the punctuation and the cutscene style (design/23-dialogue-voice §3.3).
A tag whose saved line no longer matches is reported as "待重看" and the inferred tone is
used instead, so a tag never silently moves onto a rewritten line.

The same run writes data/voice/lines/<chapter>.json, which the game reads: per scene, each
line's audio name, its Chinese, Japanese and English text, and its tone.

  python tools/story/vo_script.py ch1_kasa            # write the tsv and the game's line list
  python tools/story/vo_script.py ch1_kasa --check    # fail if notes are missing, tags are invalid or a file is stale
  python tools/story/vo_script.py ch2_heron --todo    # list lines without a tag or whose tag needs a second look
  python tools/story/vo_script.py --all [--check]     # every chapter in data/story (line lists for all, tsv where notes exist)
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
LINES_DIR = ROOT / "data/voice/lines"
TONE_DIR = ROOT / "tools/story/vo_tone"
HEADER = ["編號", "音檔名", "角色", "類型", "場景", "情境", "情緒", "強度", "音量", "速度", "句型", "註", "語氣來源", "台詞"]
KIND = {"dialogue": "對話", "animated": "過場", "bubbles": "氣泡", "radio": "通訊"}
RESTORATION = ("death_sequences", "restoration_states")
COMBAT_SCENE = re.compile(r"^ch\d+_k_")  # 戰鬥中的短喊話場景

# 語氣欄位（design/23-dialogue-voice/DESIGN.md §3.1）：值 -> 試算表上的中文。
EMOTIONS = {"neutral": "平靜", "warm": "溫和", "tease": "調侃", "angry": "生氣", "sad": "難過", "afraid": "害怕",
            "surprised": "驚訝", "tense": "緊張", "tired": "疲倦", "cold": "冷淡"}
VOLUMES = {"whisper": "低語", "soft": "輕聲", "normal": "一般", "loud": "大聲", "shout": "喊"}
PACES = {"slow": "慢", "normal": "一般", "fast": "快"}
CONTOURS = {"statement": "陳述", "question": "問句", "rhetorical": "反問", "exclaim": "感嘆", "trailing": "沒說完", "cut": "被打斷"}
FIELDS = {"emotion": EMOTIONS, "volume": VOLUMES, "pace": PACES, "contour": CONTOURS}
SOURCE_LABEL = {"tagged": "標記", "inferred": "推定", "stale": "待重看"}

# 情境說明的關鍵詞（§3.3 第 2 步）：（詞, 欄位, 值）。
NOTE_HINTS = [
    (("急", "趕", "喘", "慌"), "pace", "fast"), (("急", "慌", "緊張"), "emotion", "tense"),
    (("低聲", "小聲", "悄悄", "耳語"), "volume", "soft"), (("喊", "吼", "大叫"), "volume", "shout"),
    (("輕快", "笑"), "emotion", "warm"), (("虧", "調侃", "挖苦", "打趣"), "emotion", "tease"),
    (("累", "疲"), "emotion", "tired"), (("慢慢", "緩"), "pace", "slow"),
    (("冷淡", "平板", "沒有情緒", "不帶情緒", "公事公辦"), "emotion", "cold"), (("怕", "害怕"), "emotion", "afraid"),
    (("生氣", "火大", "惱"), "emotion", "angry"), (("難過", "哽", "低落"), "emotion", "sad"),
]
RHETORICAL = re.compile(r"(不是.+嗎|還要.+[啊嗎]|難道|哪.+得|怎麼會).{0,3}[？?]$")
CLOSERS = "」』）)\"'"


def _shown(path: Path) -> str:
    """錯誤訊息裡的路徑：專案裡的用相對路徑。"""
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def _note(notes: dict, scene: str) -> str | None:
    best = None
    for key, text in notes.items():
        if key.startswith("_"):
            continue
        if scene.startswith(key) and (best is None or len(key) > len(best[0])):
            best = (key, text)
    return best[1] if best else None


def _lines(data: dict):
    """(scene, mode, speaker, text, ja, en, style) in authoring order, each line once per scene."""
    seen = set()

    def walk(node, scene, mode):
        if isinstance(node, dict):
            speaker, text = node.get("speaker"), node.get("text")
            if isinstance(speaker, str) and speaker and speaker not in UNVOICED and isinstance(text, str):
                if (scene, speaker, text) not in seen:
                    seen.add((scene, speaker, text))
                    yield scene, mode, speaker, text, str(node.get("ja", "")), str(node.get("en", "")), str(node.get("style", ""))
            for key, value in node.items():
                if key in ("ja", "en") or key.endswith("_ja") or key.endswith("_en") or key == "options":
                    continue
                yield from walk(value, scene, mode)
        elif isinstance(node, list):
            for value in node:
                yield from walk(value, scene, mode)

    for scene_id, scene in data.get("scenes", {}).items():
        yield from walk(scene, scene_id, scene.get("mode", ""))
    for key in RESTORATION:
        yield from walk(data.get(key, []), key, "recording")


def infer_tone(kind: str, note: str | None, text: str, style: str) -> dict:
    """推定的語氣（設計文件 §3.3）：類型 → 情境說明的關鍵詞 → 標點 → 過場的說話風格，後面的覆蓋前面的。"""
    tone = {"emotion": "neutral", "intensity": 2, "volume": "normal", "pace": "normal", "contour": "statement", "note": ""}
    if kind == "戰鬥喊話":
        tone.update(emotion="tense", volume="loud", pace="fast")
    for words, field, value in NOTE_HINTS:
        if note and any(word in note for word in words):
            tone[field] = value
    tail = text.strip().rstrip(CLOSERS)
    if tail.endswith(("……", "...", "…")):
        tone["contour"] = "trailing"
    elif tail.endswith(("——", "—")):
        tone["contour"] = "cut"
    elif tail.endswith(("？", "?")):
        tone["contour"] = "rhetorical" if RHETORICAL.search(tail) else "question"
    elif tail.endswith(("！", "!")):
        tone["contour"] = "exclaim"
        tone["volume"] = {"whisper": "soft", "soft": "normal", "normal": "loud", "loud": "shout"}.get(tone["volume"], tone["volume"])
    if style == "whisper":
        tone["volume"] = "whisper"
    elif style == "shout":
        tone["volume"] = "shout"
    return tone


def validate_tag(where: str, tag) -> list[str]:
    if not isinstance(tag, dict):
        return [f"{where}：語氣標記要是物件"]
    errors = []
    for key, value in tag.items():
        if key in FIELDS:
            if value not in FIELDS[key]:
                errors.append(f"{where}：{key}「{value}」不認得（可用：{', '.join(FIELDS[key])}）")
        elif key == "intensity":
            if not isinstance(value, int) or not 1 <= value <= 3:
                errors.append(f"{where}：intensity「{value}」要是 1～3 的整數")
        elif key not in ("note", "text"):
            errors.append(f"{where}：不認得的欄位「{key}」")
    if "text" not in tag:
        errors.append(f"{where}：要附上標記當時的台詞 text（改字後才認得出來）")
    return errors


def build(chapter: str) -> tuple[list[dict], list[str], list[str]]:
    """每一句（含沒有情境說明的場景）、缺情境說明的場景、語氣標記的錯誤。"""
    data = json.loads((ROOT / f"data/story/{chapter}.json").read_text(encoding="utf-8"))
    notes_path = ROOT / f"tools/story/vo_notes/{chapter}.json"
    notes = json.loads(notes_path.read_text(encoding="utf-8")) if notes_path.exists() else {}
    tone_path = TONE_DIR / f"{chapter}.json"
    tags = json.loads(tone_path.read_text(encoding="utf-8")) if tone_path.exists() else {}
    speakers = data.get("speakers", {})
    prefix = chapter.split("_")[0].upper()
    rows, missing, errors = [], [], []
    per_scene: dict[str, int] = {}
    seen_audio = set()
    for scene, mode, speaker, text, ja, en, style in _lines(data):
        note = _note(notes, scene)
        if note is None and scene not in missing:
            missing.append(scene)
        per_scene[scene] = per_scene.get(scene, 0) + 1
        kind = "戰鬥喊話" if COMBAT_SCENE.match(scene) else ("復原畫面" if scene in RESTORATION else KIND.get(mode, "錄音"))
        audio = f"{scene}_{per_scene[scene]:02d}"
        seen_audio.add(audio)
        tone = infer_tone(kind, note, text, style)
        source = "inferred"
        tag = tags.get(audio)
        if tag is not None:
            problems = validate_tag(f"{_shown(tone_path)} 的 {audio}", tag)
            errors.extend(problems)
            if not problems and tag.get("text") == text:
                tone.update({k: v for k, v in tag.items() if k != "text"})
                source = "tagged"
            elif not problems:
                source = "stale"
        rows.append({"number": f"{prefix}-{len(rows) + 1:04d}", "audio": audio, "name": speakers.get(speaker, {}).get("name", speaker),
                     "speaker": speaker, "kind": kind, "scene": scene, "note": note or "", "tone": tone, "source": source,
                     "text": text, "ja": ja, "en": en})
    for audio in tags:
        if not audio.startswith("_") and audio not in seen_audio:
            errors.append(f"{_shown(tone_path)} 的 {audio}：這一章沒有這個音檔名（場景改名或刪句了？）")
    return rows, missing, errors


def render(rows: list[dict]) -> str:
    lines = ["\t".join(HEADER)]
    for row in rows:
        t = row["tone"]
        cells = [row["number"], row["audio"], row["name"], row["kind"], row["scene"], row["note"],
                 EMOTIONS[t["emotion"]], str(t["intensity"]), VOLUMES[t["volume"]], PACES[t["pace"]], CONTOURS[t["contour"]],
                 t.get("note", ""), SOURCE_LABEL[row["source"]], row["text"]]
        lines.append("\t".join(cell.replace("\t", " ").replace("\n", " ") for cell in cells))
    return "﻿" + "\n".join(lines) + "\n"  # 開頭的 BOM 讓試算表直接打開不亂碼；換行和 repo 一樣用 LF


def render_runtime(chapter: str, rows: list[dict]) -> str:
    scenes: dict[str, list] = {}
    for row in rows:
        t = {k: v for k, v in row["tone"].items() if k != "note" or v}
        scenes.setdefault(row["scene"], []).append([row["audio"], row["text"], row["ja"], row["en"], t])
    doc = f"由 python tools/story/vo_script.py {chapter} 產生，不要手改。每一句：[音檔名, 中文, 日文, 英文, 語氣]（design/23-dialogue-voice §3）。"
    out = ["{", f' "_doc": {json.dumps(doc, ensure_ascii=False)},', ' "scenes": {']
    items = list(scenes.items())
    for index, (scene, lines) in enumerate(items):
        out.append(f"  {json.dumps(scene)}: [")
        out.append(",\n".join("   " + json.dumps(line, ensure_ascii=False, separators=(",", ":")) for line in lines))
        out.append("  ]" + ("," if index < len(items) - 1 else ""))
    out.append(" }")
    out.append("}")
    return "\n".join(out) + "\n"


def _write_or_check(path: Path, text: str, check: bool, hint: str) -> bool:
    current = path.read_bytes().decode("utf-8") if path.exists() else ""
    if check:
        if current != text:
            print(f"[vo_script] {path.relative_to(ROOT)} 和目前的台詞不一致，重跑 {hint}")
            return False
        return True
    if current != text:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(text.encode("utf-8"))
    return True


def run(chapter: str, check: bool, todo: bool, require_notes: bool) -> int:
    rows, missing, errors = build(chapter)
    hint = f"python tools/story/vo_script.py {chapter}"
    for message in errors:
        print(f"[vo_script] {message}")
    if todo:
        pending = [row for row in rows if row["source"] != "tagged"]
        stale = sum(1 for row in pending if row["source"] == "stale")
        print(f"[vo_script] {chapter}：{len(rows)} 句，待標 {len(pending)} 句（其中待重看 {stale} 句）")
        for row in pending:
            print(f"{row['audio']}\t{SOURCE_LABEL[row['source']]}\t{row['name']}\t{row['text']}")
        return 1 if errors else 0
    ok = _write_or_check(LINES_DIR / f"{chapter}.json", render_runtime(chapter, rows), check, hint)
    if missing:
        if require_notes:
            print(f"[vo_script] {chapter}：這些場景有台詞但沒有情境說明（tools/story/vo_notes/{chapter}.json）：{', '.join(missing)}")
            return 1
        return 0 if ok and not errors else 1
    ok = _write_or_check(OUT_DIR / f"{chapter}.tsv", render([r for r in rows if r["scene"] not in missing]), check, hint) and ok
    tagged = sum(1 for row in rows if row["source"] == "tagged")
    if ok and not errors:
        print(f"[vo_script] {chapter}：{len(rows)} 句（標記 {tagged}），清單{'是最新的' if check else '已更新'}")
    return 0 if ok and not errors else 1


def chapters() -> list[str]:
    return sorted(path.stem for path in (ROOT / "data/story").glob("ch*_*.json"))


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("chapter", nargs="?")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--todo", action="store_true")
    parser.add_argument("--all", action="store_true")
    args = parser.parse_args()
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    if args.all:
        return max([run(chapter, args.check, args.todo, require_notes=False) for chapter in chapters()] or [0])
    if not args.chapter:
        parser.error("要給章節（例如 ch1_kasa）或 --all")
    return run(args.chapter, args.check, args.todo, require_notes=True)


if __name__ == "__main__":
    raise SystemExit(main())
