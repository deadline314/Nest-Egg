"""玩家看得到的圖有沒有讀過字（BG-139）：每張圖在 assets_src/pipeline/text_review.json 登記一列，新圖或改過的圖沒登記就不通過。

檢查：  python tools/assets/text_review.py
登記：  python tools/assets/text_review.py --record <圖檔路徑> --verdict <判定> [--text "圖上的字，或哪裡要修"]
登記前先放大到讀得出字的倍率，把圖上每一處字讀過。一次只收一張，不能整批更新。

判定：none 沒有字；ok 字都正確；lines 只有不成字的線條；pending 有假字或錯字，等著修；unused 有假字，但關卡和過場都沒用到。
unused 的那一列可以手寫 name_only：關卡裡同名的東西其實由程式畫，沒有用到這張圖，寫原因。
法線（_n）與自發光（_glow）跟著主圖走，不登記；art/guides 是對位用的圖，遊戲不載入。
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REGISTER = ROOT / "assets_src/pipeline/text_review.json"
VERDICTS = ("none", "ok", "lines", "pending", "unused")
NEEDS_TEXT = ("ok", "pending", "unused")
SKIP = ("art/guides/",)
PLACES = ("data/levels", "data/cutscene", "data/story", "game", "ui")  # 圖從這些地方放進遊戲：部件寫 id，背景寫檔名


def reviewed(path: str) -> bool:
    """這個檔案要不要登記。"""
    return bool(re.search(r"(?<!_n)(?<!_glow)\.(png|webp|jpg)$", path)) and not path.startswith(SKIP)


def problems(rows: dict, files: dict[str, str], placed: str) -> list[str]:
    """rows 是登記，files 是目前的圖與雜湊，placed 是關卡與舞台資料的全文。"""
    found = []
    for path, now in sorted(files.items()):
        row = rows.get(path)
        if row is None:
            found.append(f"{path}: not registered")
        elif row.get("sha") != now:
            found.append(f"{path}: changed since its text was read")
        elif row.get("verdict") not in VERDICTS:
            found.append(f"{path}: unknown verdict {row.get('verdict')!r}, use one of {', '.join(VERDICTS)}")
        elif row["verdict"] in NEEDS_TEXT and not row.get("text"):
            found.append(f"{path}: verdict {row['verdict']} has to say what the text is")
        elif row["verdict"] == "unused" and "name_only" not in row and in_use(path, placed):
            found.append(f"{path}: is placed in a level or a stage now but still has made-up text ({row['text']})")
    return found


def in_use(path: str, placed: str) -> bool:
    name = Path(path)
    return f"/{name.name}" in placed or ("/scene_props/" in path or "/props/" in path) and f'"{name.stem}"' in placed


def current_files() -> dict[str, str]:
    listed = subprocess.run(["git", "-c", "core.quotepath=off", "ls-files", "--cached", "--others", "--exclude-standard", "--", "art"], cwd=ROOT, check=True,
                            capture_output=True, encoding="utf-8").stdout.splitlines()
    return {path: digest(path) for path in listed if reviewed(path) and (ROOT / path).is_file()}


def digest(path: str) -> str:
    return hashlib.sha256((ROOT / path).read_bytes()).hexdigest()[:16]


def placed_text() -> str:
    return "\n".join(file.read_text(encoding="utf-8") for place in PLACES for file in sorted((ROOT / place).rglob("*"))
                     if file.suffix in (".json", ".tres", ".tscn", ".gd"))


def load() -> dict:
    return json.loads(REGISTER.read_text(encoding="utf-8"))


def save(register: dict) -> None:
    """一張圖一行，合併時才不會撞在一起。"""
    rows = ",\n".join(f"  {json.dumps(path)}: {json.dumps(row, ensure_ascii=False)}" for path, row in sorted(register["images"].items()))
    REGISTER.write_text(f'{{\n "note": {json.dumps(register["note"], ensure_ascii=False)},\n "images": {{\n{rows}\n }}\n}}\n', encoding="utf-8", newline="\n")


def record(path: str, verdict: str, text: str) -> None:
    given = Path(path).resolve()
    if not given.is_file() or not given.is_relative_to(ROOT) or not reviewed(given.relative_to(ROOT).as_posix()):
        raise SystemExit(f"[text_review] {path}: not a picture that is registered (normal, glow and guide maps are not)")
    if verdict in NEEDS_TEXT and not text:
        raise SystemExit(f"[text_review] verdict {verdict} needs --text: what is written on the picture, or what has to be repaired")
    register = load()
    name = given.relative_to(ROOT).as_posix()
    row = {"sha": digest(name), "verdict": verdict}
    register["images"][name] = {**row, "text": text} if text else row
    register["images"] = {known: kept for known, kept in register["images"].items() if (ROOT / known).is_file()}
    save(register)
    print(f"[text_review] {name}: {verdict}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--record", metavar="PATH")
    parser.add_argument("--verdict", choices=VERDICTS)
    parser.add_argument("--text", default="")
    args = parser.parse_args()
    if args.record:
        if not args.verdict:
            parser.error("--record needs --verdict")
        record(args.record, args.verdict, args.text)
        return 0
    rows, files = load()["images"], current_files()
    found = problems(rows, files, placed_text())
    for line in found:
        print(f"[text_review] {line}")
    if found:
        print("[text_review] enlarge each picture, read every letter on it, then: python tools/assets/text_review.py --record <path> --verdict <verdict> --text \"...\"")
    waiting = sum(rows[path]["verdict"] == "pending" for path in files if path in rows)
    print(f"[text_review] {len(files)} pictures, {len(found)} problems, {waiting} waiting for repair")
    return 1 if found else 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    raise SystemExit(main())
