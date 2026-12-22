#!/usr/bin/env python3
"""Count written-sounding patterns in lines that will be voiced (ST-66).

Scans only the chapter files in data/story/ (no recursive search). Each category
maps to a section of design/13-story-v2/VOICE_SCRIPT_GUIDE.md. Counts are
indicators, not verdicts: a hit is a line to read aloud again, and a line that
stays must have a reason (listed in the chapter's before/after table).

  python tools/story/voice_pattern_scan.py                 # counts per chapter
  python tools/story/voice_pattern_scan.py --list contrast # print the hits
  python tools/story/voice_pattern_scan.py --rev HEAD~1    # same counts at a commit
  python tools/story/voice_pattern_scan.py --chapters ch1_kasa
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from collections import Counter, OrderedDict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CHAPTERS = ["ch1_kasa", "ch2_heron", "ch3_clearwater", "ch4_hollow", "ch5_paymaster", "ch6_unmooring"]
# Text shown on screen but not spoken by anyone (labels, notes, screens).
UNVOICED = {"label", "note", "terminal", "panel", "factory_terminal"}

CLAUSE = re.compile(r"[，。？！；：…]+")

# category -> (description, test(text, speaker) -> bool)
WRITTEN_WORDS = (
    "意味著", "某種程度", "值得注意", "彷彿", "宛如", "與此同時", "毫無疑問", "然而", "因此",
    "儘管", "由於", "此外", "並且", "以及", "對於", "進行", "之所以", "確實", "尚未", "予以",
    "皆", "均已", "須", "準你", "則是", "並非", "亦",
)
FEELING = re.compile(r"我(很|好|真的|有點)?(擔心|難過|害怕|開心|生氣|感動|不安|緊張|在乎)")
CONTRAST = re.compile(r"不是[^。？！]{1,18}?(，|而)(是|叫|要|只|就)|不是[^。？！]{1,12}就算|與其|不如說|不只是|這不只")
NEG_TAIL = re.compile(r"，(不|沒有|沒)(?!關係)[^，。？！]{1,14}[。！]$")  # 「別……」的叮嚀是自然口語，不算
# 句尾的自我表態（ST-66 使用者點名「上層是棠的東西，我不動。」）：最後一個子句在宣告自己會做、不會做什麼，
# 或把兩件事分得很清楚。問句、叮嚀別人（「別……」）、交代下一步（「我先去看」）不算。
STANCE_TAIL = re.compile(
    r"(^|[，。！])\s*("
    r"我(也)?(不|沒|只|分開|不會|不再|不替|不把|不拿|不動|不猜|不收|不寫|不標|不簽)[^，。？！]{0,16}"
    r"|(不|沒)(替|把|拿|動|算|標|寫|猜|拆|簽|答應)[^，。？！]{0,14}"
    r"|[^，。？！]{0,12}(說成|記著|先留著|分開放|不算數)"
    r")[。！]$")


def _clauses(text: str) -> list[str]:
    return [c for c in CLAUSE.split(text) if c.strip()]


def _parallel(text: str) -> bool:
    """Two or more clauses opening with the same two characters (你想…你想…、有人…有人…)."""
    heads = [c.strip()[:2] for c in _clauses(text) if len(c.strip()) >= 4]
    counts = Counter(heads)
    return any(n >= 2 for h, n in counts.items() if h not in ("我先", "先把"))


def _long_breath(text: str) -> bool:
    """A single clause too long to say in one breath, or a whole line over 40 characters."""
    return len(text) > 40 or any(len(c) > 20 for c in _clauses(text))


# Names whose reading is fixed in the pronunciation table (VOICE_SCRIPT_GUIDE.md §6).
FIXED_READINGS = ("老 K",)


def _visual_only(text: str) -> bool:
    """Digits, Latin letters, brackets or slashes: needs a fixed reading for the actor."""
    for name in FIXED_READINGS:
        text = text.replace(name, "")
    return bool(re.search(r"[0-9A-Za-z（）()／/「」『』]", text))


CATEGORIES: "OrderedDict[str, tuple[str, object]]" = OrderedDict([
    ("contrast", ("「不是……是……」與其他對比套句", lambda t, s: bool(CONTRAST.search(t)))),
    ("neg_tail", ("句尾用「不……／沒……」收一個對照（A，不 B）", lambda t, s: bool(NEG_TAIL.search(t)) and len(_clauses(t)) >= 2)),
    ("stance_tail", ("句尾的自我表態：宣告自己做什麼、不做什麼（我不動、我先記著、不把 A 說成 B）", lambda t, s: bool(STANCE_TAIL.search(t)) and len(_clauses(t)) >= 2)),
    ("parallel", ("同一行兩個子句用同樣的開頭（排比）", lambda t, s: _parallel(t))),
    ("written", ("書面語、翻譯腔的詞", lambda t, s: any(w in t for w in WRITTEN_WORDS))),
    ("feeling", ("直接講出自己的情緒", lambda t, s: bool(FEELING.search(t)))),
    ("ledger_echo", ("凜把話收成「記著／記下／記住」", lambda t, s: s == "rin" and bool(re.search(r"記(著|下|住)", t)))),
    ("voice_rule", ("角色設定裡不會說的話（凜：我需要、幫我；老 K：對不起）", lambda t, s: (s == "rin" and bool(re.search(r"我需要|幫我", t))) or (s == "old_k" and "對不起" in t))),
    ("long_breath", ("一口氣唸不完（一行超過 40 字或一個子句超過 20 字）", lambda t, s: _long_breath(t))),
    ("visual_only", ("要看字才知道怎麼唸（數字、字母、括號、引號）", lambda t, s: _visual_only(t))),
])


def _load(chapter: str, rev: str | None) -> dict:
    rel = f"data/story/{chapter}.json"
    if rev:
        raw = subprocess.check_output(["git", "show", f"{rev}:{rel}"], cwd=ROOT)
        return json.loads(raw.decode("utf-8"))
    return json.loads((ROOT / rel).read_text(encoding="utf-8"))


def voiced_lines(data: dict) -> list[tuple[str, str, str]]:
    """(scene, speaker, text) for every distinct line someone says out loud."""
    out: "OrderedDict[tuple[str, str], tuple[str, str, str]]" = OrderedDict()

    def walk(node, scene):
        if isinstance(node, dict):
            speaker = node.get("speaker")
            text = node.get("text")
            if isinstance(speaker, str) and speaker and speaker not in UNVOICED and isinstance(text, str):
                out.setdefault((speaker, text), (scene, speaker, text))
            for key, value in node.items():
                if key in ("ja", "en") or key.endswith("_ja") or key.endswith("_en"):
                    continue
                walk(value, scene)
        elif isinstance(node, list):
            for value in node:
                walk(value, scene)

    for scene_id, scene in data.get("scenes", {}).items():
        walk(scene, scene_id)
    for key in ("death_sequences", "restoration_states"):
        walk(data.get(key, []), key)
    return list(out.values())


# Speech habits (VOICE_CHARACTERS.md). Particles are a share of the speaker's lines;
# catchphrases may appear at most once per scene (VOICE_SCRIPT_GUIDE.md §3.9).
PARTICLES = {"old_k": ("喔", "啦"), "lamp": ("啦", "欸"), "egret": ("啦", "欸")}
CATCHPHRASES = {
    "egret": ("小鬼", "老頭子", "這次最後一次"),
    "old_k": ("帶傘了嗎",),
    "ali": ("那就欠著", "這碗不用欠"),
    "rin": ("記住了", "記著", "下面本來就是水"),
    "lamp": ("歡迎回來",),
}


def scene_lines(data: dict) -> list[tuple[str, str, str]]:
    """(scene, speaker, text) for each voiced line, once per scene (a scene can repeat a line in its choice prompt)."""
    out: "OrderedDict[tuple[str, str, str], tuple[str, str, str]]" = OrderedDict()
    for scene, speaker, text in _walk_all(data):
        out.setdefault((scene, speaker, text), (scene, speaker, text))
    return list(out.values())


def _walk_all(data: dict):
    def walk(node, scene):
        if isinstance(node, dict):
            speaker, text = node.get("speaker"), node.get("text")
            if isinstance(speaker, str) and speaker and speaker not in UNVOICED and isinstance(text, str):
                yield scene, speaker, text
            for key, value in node.items():
                if key in ("ja", "en") or key.endswith("_ja") or key.endswith("_en"):
                    continue
                yield from walk(value, scene)
        elif isinstance(node, list):
            for value in node:
                yield from walk(value, scene)

    for scene_id, scene in data.get("scenes", {}).items():
        yield from walk(scene, scene_id)


def print_habits(chapters: list[str], rev: str | None) -> None:
    """Particle share per speaker, and every scene where a catchphrase shows up more than once."""
    print("chapter\tspeaker\tlines\twith_particle\tshare")
    for chapter in chapters:
        lines = scene_lines(_load(chapter, rev))
        for speaker, particles in PARTICLES.items():
            own = [t for _, s, t in lines if s == speaker]
            if own:
                hit = sum(1 for t in own if any(p in t for p in particles))
                print(f"{chapter}\t{speaker}\t{len(own)}\t{hit}\t{hit / len(own):.0%}")
    print()
    print("chapter\tspeaker\tcatchphrase\tuses\tscenes_over_once")
    for chapter in chapters:
        lines = scene_lines(_load(chapter, rev))
        for speaker, phrases in CATCHPHRASES.items():
            for phrase in phrases:
                per_scene = Counter(sc for sc, s, t in lines if s == speaker and phrase in t)
                uses = sum(per_scene.values())
                if uses:
                    over = [f"{sc}×{n}" for sc, n in per_scene.items() if n > 1]
                    print(f"{chapter}\t{speaker}\t{phrase}\t{uses}\t{', '.join(over) or '-'}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--chapters", default=",".join(CHAPTERS))
    parser.add_argument("--rev", default=None, help="read the chapter files from this git revision")
    parser.add_argument("--list", default=None, help="print the lines hit by this category")
    parser.add_argument("--habits", action="store_true", help="particle share per speaker and catchphrases repeated within a scene")
    args = parser.parse_args()
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    chapters = [c for c in args.chapters.split(",") if c]
    if args.habits:
        print_habits(chapters, args.rev)
        return 0
    header = ["chapter", "lines"] + list(CATEGORIES)
    print("\t".join(header))
    totals = Counter()
    for chapter in chapters:
        lines = voiced_lines(_load(chapter, args.rev))
        row = Counter()
        for scene, speaker, text in lines:
            for name, (_, test) in CATEGORIES.items():
                if test(text, speaker):
                    row[name] += 1
                    if args.list == name:
                        print(f"  {chapter}\t{scene}\t{speaker}\t{text}")
        totals["lines"] += len(lines)
        totals.update(row)
        print("\t".join([chapter, str(len(lines))] + [str(row[c]) for c in CATEGORIES]))
    print("\t".join(["total", str(totals["lines"])] + [str(totals[c]) for c in CATEGORIES]))
    if not args.list:
        print()
        for name, (desc, _) in CATEGORIES.items():
            print(f"{name}: {desc}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
