"""NE-555：列出字型缺哪些遊戲畫面會用到的字。

用法：python tools/ui/font_coverage.py 繁中字檔 [--ja 日文字檔]
  掃劇本、介面與資料裡所有字串（腳本只取字串，不算註解）；含假名的字串算日文，其餘算繁中與英文；關卡地圖的格子代號不算。
  繁中字檔要涵蓋繁中與英文字串用到的字，日文字檔要涵蓋日文字串用到的字。
缺字時結束碼為 1，並依類別列出缺的字（缺的字會退回後備字型，畫面上字形會不一致）。
"""

import argparse
import re
import subprocess
import sys
import unicodedata
from pathlib import Path

from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parents[2]
STRING = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
KANA = re.compile(r"[぀-ヿ]")
GROUPS = (
    ("假名", lambda c: 0x3040 <= c <= 0x30FF or 0x31F0 <= c <= 0x31FF),
    ("漢字", lambda c: 0x3400 <= c <= 0x9FFF or 0xF900 <= c <= 0xFAFF),
    ("拉丁與數字", lambda c: c < 0x250),
    ("全形與符號", lambda c: True),
)


def game_text() -> tuple[set[int], set[int]]:
    """(繁中與英文字串用到的字, 日文字串用到的字)；控制字元、空白與變體選擇符不算。"""
    zh: set[int] = set()
    ja: set[int] = set()
    paths = subprocess.check_output(
        ["git", "ls-files", "-z", "autoload", "core", "data", "game", "scenes", "ui"], cwd=ROOT,
    ).decode("utf-8").split("\0")
    for path in map(Path, paths):
        if path.suffix not in {".gd", ".json", ".tres", ".tscn"}:
            continue
        if path.name.endswith("_map.json"):
            continue  # 關卡地圖格子
        legend = path.parent in (Path("data/levels"), Path("data/navigation"))
        for text in STRING.findall((ROOT / path).read_text(encoding="utf-8")):
            if legend and len(text) == 1:
                continue  # 地圖格子的代號，不會畫在畫面上
            (ja if KANA.search(text) else zh).update(map(ord, text))
    drawable = lambda codes: {c for c in codes if unicodedata.category(chr(c))[0] not in "CZ"
                              and not 0xFE00 <= c <= 0xFE0F}
    return drawable(zh), drawable(ja)


def group_of(code: int) -> str:
    return next(name for name, test in GROUPS if test(code))


def report(font_path: Path, needed: set[int]) -> int:
    with TTFont(font_path, lazy=True) as font:
        cmap = set(font.getBestCmap())
    gaps: dict[str, list[str]] = {}
    for code in sorted(needed - cmap):
        gaps.setdefault(group_of(code), []).append(chr(code))
    total = sum(map(len, gaps.values()))
    print("%s  %.2f MB  需要 %d 字，缺 %d" % (font_path.name, font_path.stat().st_size / 1048576, len(needed), total))
    for name, chars in gaps.items():
        print("  %s %d：%s%s" % (name, len(chars), "".join(chars[:80]), "…" if len(chars) > 80 else ""))
    return total


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("font", type=Path)
    parser.add_argument("--ja", type=Path)
    config = parser.parse_args()
    zh, ja = game_text()
    total = report(config.font, zh)
    if config.ja:
        total += report(config.ja, ja)
    return 1 if total else 0


if __name__ == "__main__":
    sys.exit(main())
