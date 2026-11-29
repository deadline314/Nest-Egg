#!/usr/bin/env python3
"""List every hint and tutorial sentence the player reads, and count manual-style patterns (ST-66).

Hints are text nobody voices but everybody reads: map tutorial boards, the reason a
path is locked, boss phase toasts, defeat-card tips, gadget hints, challenge texts and
the shared system prompts. The guide (design/13-story-v2/VOICE_SCRIPT_GUIDE.md §3.8)
asks them to sound like a person giving a quick heads-up, not a rule from a manual.

Reads only these files (no recursive search):
  data/levels/*.tres        hints, locked_text, skip_note
  data/props/*.tres         hint, latch_blocked_text
  data/challenges/*.tres    goal, start_text, clear_text, fail_repeat_text
  data/bosses/*.json        enter_toast, first_hint, box_hint, box_done_toast, lock_retry_toast, subdued_toast, unlock_text
  data/codex/defeat_cards.json  hint
  data/scripts/npc_data.gd  COMBAT_PROMPT

  python tools/story/hint_text_scan.py                  # counts per source and pattern
  python tools/story/hint_text_scan.py --list semicolon # print the hits of one pattern
  python tools/story/hint_text_scan.py --all            # print every hint with its location
  python tools/story/hint_text_scan.py --rev HEAD~1     # counts at another commit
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
TRES_FIELDS = {
    "data/levels/*.tres": ("hints", "locked_text", "skip_note"),
    "data/props/*.tres": ("hint", "latch_blocked_text"),
    "data/challenges/*.tres": ("goal", "start_text", "clear_text", "fail_repeat_text"),
}
BOSS_FIELDS = ("enter_toast", "first_hint", "box_hint", "box_done_toast", "lock_retry_toast", "subdued_toast", "unlock_text")
CJK = re.compile(r"[一-鿿]")

PATTERNS: "OrderedDict[str, tuple[str, re.Pattern]]" = OrderedDict([
    ("semicolon", ("分號把兩件事接成一句", re.compile(r"；"))),
    ("list3", ("一個子句裡用頓號串三項以上", re.compile(r"[^，。；：、]+、[^，。；：、]+、"))),
    ("will_then", ("「會……；……」狀況說明接指令", re.compile(r"會[^。；！？]*；"))),
    ("first_then", ("「先……再……」步驟句", re.compile(r"先[^。；！？]{1,24}再"))),
    ("then_can", ("「……就能／才能／即可……」條件句", re.compile(r"就能|才能|即可|就可以"))),
    ("rule_then_order", ("規則接指令：「不能／不會／無法……，先……」", re.compile(r"(不能|不會|無法|沒辦法)[^。；！？]{0,12}[，；]\s*先"))),
    ("label_colon", ("冒號或等號，像標籤或條目", re.compile(r"[：＝]"))),
    ("bang", ("驚嘆號或破折號", re.compile(r"[！—]"))),
    ("paren", ("括號裡補說明", re.compile(r"[（(]"))),
])


def _git_files(pattern: str, rev: str | None) -> list[str]:
    if rev:
        out = subprocess.check_output(["git", "ls-tree", "-r", "--name-only", rev, "--", str(Path(pattern).parent)], cwd=ROOT)
        names = out.decode("utf-8").split()
        suffix = Path(pattern).suffix
        return [n for n in names if n.endswith(suffix) and Path(n).parent.as_posix() == Path(pattern).parent.as_posix()]
    out = subprocess.check_output(["git", "ls-files", "--", pattern], cwd=ROOT)
    return out.decode("utf-8").split()


def _read(path: str, rev: str | None) -> str:
    if rev:
        return subprocess.check_output(["git", "show", f"{rev}:{path}"], cwd=ROOT).decode("utf-8")
    return (ROOT / path).read_text(encoding="utf-8")


def _tres_strings(line: str) -> list[str]:
    return [s for s in re.findall(r'"((?:[^"\\]|\\.)*)"', line) if CJK.search(s)]


def collect(rev: str | None = None) -> list[tuple[str, str, str]]:
    """(file, field, text) for every hint sentence."""
    rows: list[tuple[str, str, str]] = []
    for pattern, fields in TRES_FIELDS.items():
        for path in _git_files(pattern, rev):
            for line in _read(path, rev).splitlines():
                key = line.split(" = ", 1)[0].strip()
                if key in fields:
                    for text in _tres_strings(line):
                        rows.append((path, key, text))
    for path in _git_files("data/bosses/*.json", rev):
        def walk(node):
            if isinstance(node, dict):
                for k, v in node.items():
                    if k in BOSS_FIELDS and isinstance(v, str) and CJK.search(v):
                        rows.append((path, k, v))
                    else:
                        walk(v)
            elif isinstance(node, list):
                for v in node:
                    walk(v)
        walk(json.loads(_read(path, rev)))
    cards = json.loads(_read("data/codex/defeat_cards.json", rev))
    for card in cards.get("cards", cards if isinstance(cards, list) else []):
        if isinstance(card, dict) and CJK.search(str(card.get("hint", ""))):
            rows.append(("data/codex/defeat_cards.json", f"hint:{card.get('id', '?')}", card["hint"]))
    npc = _read("data/scripts/npc_data.gd", rev)
    match = re.search(r'COMBAT_PROMPT := \{"zh": "([^"]+)"', npc)
    if match:
        rows.append(("data/scripts/npc_data.gd", "COMBAT_PROMPT", match.group(1)))
    return rows


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--rev", default=None)
    parser.add_argument("--list", default=None)
    parser.add_argument("--all", action="store_true")
    args = parser.parse_args()
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    rows = collect(args.rev)
    if args.all:
        for path, field, text in rows:
            print(f"{path}\t{field}\t{text}")
        return 0
    groups = OrderedDict()
    for path, field, text in rows:
        group = path.split("/")[1] if path.startswith("data/") else path
        groups.setdefault(group, []).append((path, field, text))
    print("\t".join(["source", "lines"] + list(PATTERNS) + ["any"]))
    total = Counter()
    for group, items in groups.items():
        counts = Counter()
        for path, field, text in items:
            hit = False
            for name, (_, rx) in PATTERNS.items():
                if rx.search(text):
                    counts[name] += 1
                    hit = True
                    if args.list == name:
                        print(f"  {path}\t{field}\t{text}")
            counts["any"] += hit
        total["lines"] += len(items)
        total.update(counts)
        print("\t".join([group, str(len(items))] + [str(counts[n]) for n in PATTERNS] + [str(counts["any"])]))
    print("\t".join(["total", str(total["lines"])] + [str(total[n]) for n in PATTERNS] + [str(total["any"])]))
    if not args.list:
        print()
        for name, (desc, _) in PATTERNS.items():
            print(f"{name}: {desc}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
