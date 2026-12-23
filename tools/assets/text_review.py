"""玩家看得到的圖有沒有讀過字（BG-139）：每張圖在 assets_src/pipeline/text_review.json 登記一列，新圖或改過的圖沒登記就不通過。

檢查：  python tools/assets/text_review.py
放大：  python tools/assets/text_review.py --sheets <資料夾> <圖檔路徑>…                  每張圖照固定倍率放大，太大就切開，不會縮小塞進格子
細看：  python tools/assets/text_review.py --sheets <資料夾> <圖檔路徑>@x0,y0,x1,y1 …     圖上有記號的那一塊放大 8 倍
登記：  python tools/assets/text_review.py --record <圖檔路徑> --verdict <判定> --read <資料夾> [--text "圖上的字，或哪裡要修"]
登記只收放大過的圖：沒有字要整張讀過；其他判定還要把有記號的地方細看過。讀到哪裡由 --sheets 寫進紀錄，不能自己填。
別人說「這張不用看」也一樣要放大過才能登記。一次只收一張，不能整批更新。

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
UNIT = 18  # 讀整張：一個世界單位放大到幾像素。4K 螢幕上最近的過場大約是 20，平常玩是 6
CLOSE = 8  # 判斷一處記號：貼圖放大幾倍
SHEET = 1860  # 放大圖的邊長上限，再大看的時候會被縮小
PLACES = ("data/levels", "data/cutscene", "data/story", "game", "ui", "data/environment/training_art.json",
          "data/environment/door_looks.json", "data/environment/prop_reactions.json", "data/environment/breakable_patches.json")  # 圖從這些地方放進遊戲：部件寫 id，背景寫檔名
PROPS = ("data/environment/props", "data/environment/scene_props")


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


def read_well(row: dict) -> bool:
    """這一列是放大讀過的（舊的登記沒有 read，要重讀）：whole 整張讀過，marks 連有記號的地方也細看過。"""
    return row.get("read") == "marks" or row.get("read") == "whole" and row["verdict"] == "none"


def scan_scale(texture_width: int, texture_height: int, world_width: float | None) -> float:
    """讀整張要放大幾倍：照它在遊戲裡的大小算；不是部件的圖看長邊。"""
    if world_width:
        return min(3.0, max(1.5, UNIT * world_width / texture_width))
    return 3.0 if max(texture_width, texture_height) <= 700 else 2.0


def world_widths() -> dict[str, float]:
    found = {}
    for place in ("data/environment", "data/props"):
        for file in (ROOT / place).rglob("*.tres"):
            text = file.read_text(encoding="utf-8")
            size, texture = re.search(r"^size = Vector2\(([\d.]+),", text, re.M), re.search(r'^texture = "res://([^"]+)"', text, re.M)
            if size and texture:
                found[texture[1]] = float(size[1])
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


def placed_text(root: Path = ROOT) -> str:
    """關卡、舞台與程式的全文，加上「放進遊戲的部件用到哪些圖」：部件可以借用另一個部件的圖，只對名字會漏。"""
    files = [file for place in PLACES for file in ([root / place] if (root / place).is_file() else sorted((root / place).rglob("*")))]
    text = "\n".join(file.read_text(encoding="utf-8") for file in files if file.suffix in (".json", ".tres", ".tscn", ".gd"))
    lamps = root / "data/environment/lamp_fixtures.json"   # 燈具寫款式不寫部件 id，光影設定也會輪流挑：有登記的款式都算用到
    if lamps.is_file():
        text += "\n" + "\n".join(f'"lamps__{ident}"' for ident in json.loads(lamps.read_text(encoding="utf-8"))["fixtures"])
    props = [file for place in PROPS for file in sorted((root / place).rglob("*.tres")) if f'"{file.stem}"' in text]
    return "\n".join([text] + [line for file in props for line in file.read_text(encoding="utf-8").splitlines() if "res://art/" in line])


def load() -> dict:
    return json.loads(REGISTER.read_text(encoding="utf-8"))


def save(register: dict) -> None:
    """一張圖一行，合併時才不會撞在一起。"""
    rows = ",\n".join(f"  {json.dumps(path)}: {json.dumps(row, ensure_ascii=False)}" for path, row in sorted(register["images"].items()))
    REGISTER.write_text(f'{{\n "note": {json.dumps(register["note"], ensure_ascii=False)},\n "images": {{\n{rows}\n }}\n}}\n', encoding="utf-8", newline="\n")


def busy_boxes(picture, scale: float) -> list[tuple[int, int, int, int]]:
    """圖上有明暗變化的範圍；平的和透明的地方不可能有字，不佔版面。"""
    import numpy as np
    from PIL import Image, ImageFilter
    alpha = picture.getchannel("A")
    grey = Image.composite(picture.convert("L"), Image.new("L", picture.size, 128), alpha.point(lambda a: 255 * (a > 40)))
    contrast = np.asarray(grey.filter(ImageFilter.MaxFilter(3))).astype(int) - np.asarray(grey.filter(ImageFilter.MinFilter(3)))
    step, (width, height) = 24, picture.size
    busy = {(x, y) for y in range(0, height, step) for x in range(0, width, step) if contrast[y:y + step, x:x + step].max() >= 24}
    boxes = []
    while busy:
        group, queue = set(), [busy.pop()]
        while queue:
            x, y = queue.pop()
            group.add((x, y))
            near = {(x + dx, y + dy) for dx in (-step, 0, step) for dy in (-step, 0, step)} & busy
            busy -= near
            queue += near
        left, top = max(0, min(x for x, _ in group) - 4), max(0, min(y for _, y in group) - 4)
        right, bottom = min(width, max(x for x, _ in group) + step + 4), min(height, max(y for _, y in group) + step + 4)
        boxes += tiles((left, top, right, bottom), scale)
    return boxes


def tiles(box: tuple[int, ...], scale: float) -> list[tuple[int, int, int, int]]:
    """放大後超過一張大圖的範圍切成幾塊，邊緣重疊；不縮小。"""
    left, top, right, bottom = box
    most, overlap = int(SHEET / scale), 30
    return [(x, y, min(right, x + most), min(bottom, y + most)) for y in range(top, max(top + 1, bottom - overlap), most - overlap)
            for x in range(left, max(left + 1, right - overlap), most - overlap)]


def sheets(folder: Path, wanted: list[str]) -> None:
    """把圖放大排成幾張大圖，並記下每張圖是用幾倍讀的。"""
    from PIL import Image, ImageDraw
    folder.mkdir(parents=True, exist_ok=True)
    log = folder / "read.json"
    read = json.loads(log.read_text(encoding="utf-8")) if log.is_file() else {}
    pieces, widths = [], world_widths()
    for item in wanted:
        path, _, area = item.partition("@")
        name = Path(path).resolve().relative_to(ROOT).as_posix()
        picture = Image.open(ROOT / name).convert("RGBA")
        scale = CLOSE if area else scan_scale(*picture.size, widths.get(name))
        for box in tiles(tuple(map(int, area.split(","))), scale) if area else busy_boxes(picture, scale):
            piece = picture.crop(box)
            pieces.append((piece.resize((int(piece.width * scale), int(piece.height * scale)), Image.LANCZOS), f"{Path(name).stem} {box[0]},{box[1]}"))
        now = digest(name)
        whole = read.get(name, {}).get("sha") == now
        if area and not whole:
            raise SystemExit(f"[text_review] {name}: lay out the whole picture first, then its marks")
        read[name] = {"sha": now, "read": "marks" if area or whole and read[name]["read"] == "marks" else "whole"}
    first = len(list(folder.glob("sheet_*.png")))
    cell, columns = 6, SHEET // 6 + 1
    pages, tops = [], []  # 每張大圖與它每一欄已經用到的高度；高的先放，放進第一個放得下的位置
    for piece, label in sorted(pieces, key=lambda one: -one[0].height):
        wide = -(-piece.width // cell)
        for page, top in zip(pages + [None], tops + [None]):
            if page is None:
                page, top = Image.new("RGB", (SHEET + cell, SHEET + 13), (118, 122, 130)), [0] * columns
                pages.append(page)
                tops.append(top)
            y, x = min((max(top[at:at + wide]), at) for at in range(columns - wide + 1))
            if y + piece.height + 13 <= SHEET + 13:
                break
        page.paste(piece, (x * cell, y + 13), piece)
        ImageDraw.Draw(page).text((x * cell + 1, y), label[:max(8, piece.width // 6)], fill=(255, 240, 90))
        top[x:x + wide + 1] = [y + piece.height + 13] * len(top[x:x + wide + 1])
    for number, (page, top) in enumerate(zip(pages, tops), first):
        page.crop((0, 0, SHEET, max(top))).save(folder / f"sheet_{number:03}.png")
    log.write_text(json.dumps(read, indent=1), encoding="utf-8", newline="\n")
    print(f"[text_review] {len(wanted)} pictures on {len(pages)} sheets in {folder}")


def record(path: str, verdict: str, text: str, read: dict) -> None:
    given = Path(path).resolve()
    if not given.is_file() or not given.is_relative_to(ROOT) or not reviewed(given.relative_to(ROOT).as_posix()):
        raise SystemExit(f"[text_review] {path}: not a picture that is registered (normal, glow and guide maps are not)")
    if verdict in NEEDS_TEXT and not text:
        raise SystemExit(f"[text_review] verdict {verdict} needs --text: what is written on the picture, or what has to be repaired")
    register = load()
    name = given.relative_to(ROOT).as_posix()
    seen = read.get(name, {})
    row = {"sha": digest(name), "verdict": verdict, **({"read": seen["read"]} if seen.get("sha") == digest(name) else {})}
    if not read_well(row):
        raise SystemExit(f"[text_review] {name}: not enlarged since it last changed; lay it out with --sheets first" +
                         ("" if verdict == "none" else ", the whole picture and every mark on it as <path>@x0,y0,x1,y1"))
    reason = register["images"].get(name, {}).get("name_only")  # 手寫的原因，重讀後還是沒用到就留著
    if text:
        row["text"] = text
    if verdict == "unused" and reason:
        row["name_only"] = reason
    register["images"][name] = row
    register["images"] = {known: kept for known, kept in register["images"].items() if (ROOT / known).is_file()}
    save(register)
    print(f"[text_review] {name}: {verdict}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--record", metavar="PATH")
    parser.add_argument("--verdict", choices=VERDICTS)
    parser.add_argument("--text", default="")
    parser.add_argument("--read", metavar="FOLDER", help="where --sheets wrote the sheets this picture was read on")
    parser.add_argument("--sheets", nargs="+", metavar=("FOLDER", "PATH"))
    args = parser.parse_args()
    if args.sheets:
        sheets(Path(args.sheets[0]), args.sheets[1:])
        return 0
    if args.record:
        if not args.verdict or not args.read:
            parser.error("--record needs --verdict and --read")
        record(args.record, args.verdict, args.text, json.loads((Path(args.read) / "read.json").read_text(encoding="utf-8")))
        return 0
    rows, files = load()["images"], current_files()
    found = problems(rows, files, placed_text())
    for line in found:
        print(f"[text_review] {line}")
    if found:
        print("[text_review] enlarge each picture with --sheets, read every letter on it, then --record it; how: python tools/assets/text_review.py --help")
    waiting = sum(rows[path]["verdict"] == "pending" for path in files if path in rows)
    old = sum(not read_well(rows[path]) for path in files if path in rows)
    print(f"[text_review] {len(files)} pictures, {len(found)} problems, {waiting} waiting for repair, {old} not read again at a fixed enlargement yet")
    return 1 if found else 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    raise SystemExit(main())
