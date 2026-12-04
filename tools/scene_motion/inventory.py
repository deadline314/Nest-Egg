"""場景部件要活（NE-462）：全遊戲擺設的動態盤點。

用法：python tools/scene_motion/inventory.py [--out design/22-living-scenes/MOTION_INVENTORY.md]

讀 data/environment 底下每一份 PropData（.tres 文字）、它的貼圖、關卡地圖與過場舞台的擺放次數，逐件判斷：
- 現在會不會動（sway／sway_hang／glow_life／scan／flicker／ripple／flow／drip／steam／steam_wisps／breathe_region／sway_parts）；
- 該不該動：依名稱分類，寫出動態的來源（熱、風、電、水、懸掛）；分類表在 CATEGORIES，新增一類加一行；
- 被碰到該不該有反應（懸掛物、輕的小東西、水面）、能不能互動（地圖上有 react）；
- 貼圖上畫死的效果：半透明的淡色大片（煙、蒸汽、光暈、水花），比例超過門檻就列出。
"""
from __future__ import annotations

import argparse
import glob
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]

# (分類, 關鍵字, 該不該動, 來源／該怎麼動, 被碰到該不該有反應)
# (分類, id 裡的整個字（用 _ 切開）, 中文名稱裡的字, 該不該動, 來源／該怎麼動, 被碰到該不該有反應)
# 只比對整個字：catwalk 不算 cat、clearwater 不算 water、tear_off 不算 tea。
CATEGORIES = [
    ("熱：湯、茶、鍋、爐", {"bowl", "bowls", "noodle", "noodles", "soup", "tea", "cup", "cups", "mug", "kettle", "pot", "stove", "heater", "steamer", "wok", "brazier", "grill", "thermos", "flask"},
     "湯|茶|碗|麵|壺|鍋|爐|保溫杯|暖爐", True, "熱：一縷縷熱氣（steam_wisps）或噴口蒸汽（steam）", False),
    ("火：火焰、蠟燭、火盆", {"fire", "flame", "candle", "torch", "incense"}, "火焰|蠟燭|火盆|香", True, "熱：火焰跳動（局部、小幅）", False),
    ("懸掛：燈籠、吊燈、鍊、纜線、吊掛物", {"hanging", "lantern", "lanterns", "chain", "chains", "pulley", "pendant"}, "吊|掛|燈籠|鍊", True,
     "懸掛：頂端固定、下垂部分擺動（sway_hang）；被碰到會晃", True),
    ("電：燈、霓虹、招牌、螢幕", {"lamp", "light", "bulb", "neon", "sign", "screen", "monitor", "tv", "display", "kiosk", "terminal", "arcade", "jukebox", "vending", "beacon", "strobe", "led"},
     "燈|霓虹|招牌|螢幕|終端|販賣機|點唱機", True, "電：燈的微閃、螢幕掃描、窗光生命（已有機制）", False),
    ("風：布、旗、晾衣、雨棚、傘", {"cloth", "curtain", "flag", "banner", "laundry", "clothesline", "towel", "awning", "tarp", "umbrella", "umbrellas", "noren", "ribbon", "streamer", "chime"},
     "布|簾|旗|晾|曬衣|毛巾|雨棚|油布|傘|風鈴", True, "風：只動可活動的部分（sway／sway_hang，同一區風向一致）", True),
    ("風：植物", {"plant", "plants", "tree", "bush", "foliage", "leaf", "leaves", "vine", "flower", "flowers", "bamboo", "grass", "weed", "planter"},
     "植物|盆栽|樹|葉|花|竹|草", True, "風：葉片擺動（sway）", True),
    ("機械：風扇、馬達、泵", {"fan", "turbine", "gear", "motor", "pump", "generator", "compressor"}, "風扇|換氣扇|馬達|抽水機|發電機", True,
     "電：葉片轉動（要先把葉片分層）或機殼微震", False),
    ("水：水窪、漏水、排水、水桶", {"puddle", "drain", "gutter", "leak", "bucket", "fountain", "tap", "faucet", "sink", "downpipe", "barrel"},
     "水窪|漏水|排水|接雨|水桶|洗碗|飲水機|噴水", True, "水：滴水、水流、漣漪（drip／flow／ripple）", True),
    ("動物", {"cat", "pigeon", "pigeons", "bird", "birds", "dog", "rat", "fish"}, "貓|鴿|鳥|狗|老鼠|魚(?!販)", True,
     "生物：待機的小動作；被靠近會被驚動", True),
    ("輕的小東西：罐、紙、袋", {"can", "cans", "bottle", "bottles", "paper", "papers", "newspaper", "flyer", "flyers", "bag", "bags", "trash", "litter", "cardboard"},
     "罐|瓶|紙|報紙|傳單|袋|垃圾", False, "靜止；被踢到可以滾動或翻動", True),
]
STATIC_CAT = "靜止的家具與構造"
STATIC_REASON = "靜止：家具、建築、器材、牆上的東西，現實裡不會自己動"

FIELDS = {
    "sway": r"^sway = ([0-9.]+)", "sway_hang": r"^sway_hang = true", "glow_life": r"^glow_life = true",
    "scan": r"^scan = ([0-9.]+)", "flicker": r"^flicker = ([0-9.]+)", "ripple": r"^ripple = true",
    "flow": r"^flow_region = Rect2\((?!0, 0, 0, 0)", "drip": r"^drip_from = ", "steam": r"^steam = true",
    "wisps": r"^steam_wisps = ", "breathe": r"^breathe_region = Rect2\((?!0, 0, 0, 0)",
    "parts": r"^sway_parts = Array",
}
# 被碰到的反應：sway 與 sway_parts 會被帶動（SwayKick），nudge 擦過會晃，critter 是動物的反應。
REACTIONS = {"nudge": r"^nudge = ([0-9.]+)", "critter": r"^critter_range = ([0-9.]+)"}
LABELS = {"sway": "擺動", "sway_hang": "懸掛擺動", "glow_life": "窗光生命", "scan": "螢幕掃描", "flicker": "燈閃",
          "ripple": "漣漪", "flow": "水流", "drip": "滴水", "steam": "蒸汽", "wisps": "熱氣縷", "breathe": "呼吸", "parts": "局部擺動"}


def read_props() -> list[dict]:
    props = []
    for path in sorted(glob.glob(str(ROOT / "data/environment/**/*.tres"), recursive=True)):
        text = Path(path).read_text(encoding="utf-8", errors="ignore")
        if 'script_class="PropData"' not in text:
            continue

        def get(key: str) -> str:
            m = re.search(rf'^{key} = &?"([^"\n]*)"', text, re.M)
            return m.group(1) if m else ""

        entry = {"id": get("id"), "name": get("display_name"), "texture": get("texture")}
        for field, pattern in {**FIELDS, **REACTIONS}.items():
            m = re.search(pattern, text, re.M)
            entry[field] = bool(m) and (not m.groups() or float(m.group(1)) > 0.0)
        props.append(entry)
    return props


def painted_effect(texture: str) -> str:
    """貼圖上畫死的效果：半透明（alpha 15～200）且淡色的像素佔看得到部分的比例；超過 6% 回傳描述。"""
    path = ROOT / texture.replace("res://", "")
    if not texture or not path.exists():
        return ""
    try:
        img = Image.open(path).convert("RGBA")
    except OSError:
        return ""
    img.thumbnail((256, 256))
    a = np.asarray(img).astype(np.float32)
    alpha = a[..., 3]
    seen = alpha > 15
    if seen.sum() < 50:
        return ""
    lum = a[..., :3] @ np.array([0.2126, 0.7152, 0.0722])
    pale = (alpha > 15) & (alpha < 200) & (lum > 150)
    share = pale.sum() / seen.sum()
    if share < 0.06:
        return ""
    r, b = a[..., 0][pale].mean(), a[..., 2][pale].mean()
    kind = "藍白（蒸汽／煙）" if b >= r else ("暖色（火光／燈暈）" if r > b + 25 else "淡色（光暈／水花）")
    return f"{kind} {share * 100:.0f}%"


def placements() -> tuple[Counter, Counter, set]:
    level, stage, reactive = Counter(), Counter(), set()
    for path in glob.glob(str(ROOT / "data/levels/*_map.json")):
        data = json.loads(Path(path).read_text(encoding="utf-8"))
        for prop in data.get("props", []):
            level[prop.get("id", "")] += 1
            if prop.get("react"):
                reactive.add(prop.get("id", ""))
    for path in glob.glob(str(ROOT / "data/cutscene/stages/*.json")):
        data = json.loads(Path(path).read_text(encoding="utf-8"))
        for layer in data.get("layers", []):
            if isinstance(layer, dict) and layer.get("kind") == "sprite":
                stage[Path(str(layer.get("path", ""))).stem] += 1
    return level, stage, reactive


def classify(entry: dict) -> tuple[str, bool, str, bool]:
    tokens = set(re.split(r"_+", entry["id"].lower().split("__")[-1]))
    for name, words, zh, should, how, react in CATEGORIES:
        if tokens & words or re.search(zh, entry["name"]):
            return name, should, how, react
    return STATIC_CAT, False, STATIC_REASON, False


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="")
    args = ap.parse_args()
    level, stage, reactive = placements()
    review = json.loads((ROOT / "data/environment/motion_review.json").read_text(encoding="utf-8"))
    rows = []
    for entry in read_props():
        cat, should, how, react = classify(entry)
        if entry["id"] in review:
            manual = review[entry["id"]]
            should, react, how = bool(manual["should"]), bool(manual["react"]), "（人工）" + manual["why"]
        stem = Path(entry["texture"]).stem
        rows.append({**entry, "cat": cat, "should": should, "how": how, "react": react,
                     "moves": [LABELS[f] for f in LABELS if entry[f]], "painted": painted_effect(entry["texture"]),
                     "level": level[entry["id"]], "stage": stage[stem], "used": level[entry["id"]] + stage[stem],
                     "interactive": entry["id"] in reactive,
                     "reacts": any(entry[f] for f in ("sway", "parts", *REACTIONS))})
    used = [r for r in rows if r["used"] > 0]
    by_cat = defaultdict(list)
    for r in used:
        by_cat[r["cat"]].append(r)
    still = [r for r in used if r["should"] and not r["moves"]]
    out = ["# 場景部件的動態盤點（NE-462，自動產生）", "",
           "`python tools/scene_motion/inventory.py --out design/22-living-scenes/MOTION_INVENTORY.md` 產生；分類規則在 `tools/scene_motion/inventory.py` 的 CATEGORIES（依名稱判斷，少數會誤分，逐件表照實列出，人工確認時以這張表為準）。",
           "", "## 總數", "",
           f"- 擺設資料 {len(rows)} 種，其中關卡或過場舞台實際用到 {len(used)} 種（關卡 {sum(1 for r in rows if r['level'])} 種、舞台 {sum(1 for r in rows if r['stage'])} 種）。",
           f"- 用到的裡面：現在會動 {sum(1 for r in used if r['moves'])} 種；**現實裡會動、現在靜止 {len(still)} 種**；"
           f"被碰到該有反應 {sum(1 for r in used if r['react'])} 種（已經有 {sum(1 for r in used if r['react'] and r['reacts'])} 種）；地圖上可互動 {sum(1 for r in used if r['interactive'])} 種。",
           f"- 貼圖上畫死的煙、火、光、水（半透明淡色超過 6%）：{sum(1 for r in used if r['painted'])} 種。", "",
           "## 逐類", "", "| 分類 | 用到幾種 | 現在會動 | 該動但靜止 | 被碰到該有反應 | 畫死的效果 | 怎麼動、來源 |", "|---|---|---|---|---|---|---|"]
    for cat in [c[0] for c in CATEGORIES] + [STATIC_CAT]:
        group = by_cat.get(cat, [])
        if group:
            out.append(f"| {cat} | {len(group)} | {sum(1 for r in group if r['moves'])} | {sum(1 for r in group if r['should'] and not r['moves'])} | "
                       f"{sum(1 for r in group if r['react'])} | {sum(1 for r in group if r['painted'])} | {group[0]['how']} |")
    out += ["", "## 現實裡會動、現在靜止（逐件）", "", "| 擺設 | 名稱 | 分類 | 該怎麼動、來源 | 關卡／舞台用到 | 畫死的效果 |", "|---|---|---|---|---|---|"]
    for r in sorted(still, key=lambda r: (r["cat"], -r["used"])):
        out.append(f"| `{r['id']}` | {r['name']} | {r['cat']} | {r['how']} | {r['level']}／{r['stage']} | {r['painted'] or '—'} |")
    reacting = [r for r in used if r["react"]]
    out += ["", "## 被碰到該有反應（逐件）", "", "| 擺設 | 名稱 | 分類 | 現在的動態 | 已經有反應 | 關卡／舞台用到 |", "|---|---|---|---|---|---|"]
    for r in sorted(reacting, key=lambda r: (r["cat"], r["id"])):
        out.append(f"| `{r['id']}` | {r['name']} | {r['cat']} | {'、'.join(r['moves']) or '靜止'} | {'有' if r['reacts'] else '還沒有'} | {r['level']}／{r['stage']} |")
    out += ["", "## 貼圖上畫死的效果（候選，逐件人工確認）", "", "自動偵測的是半透明的淡色大片，玻璃、金屬反光也會被抓到；人工看過的結論寫在最後一欄。", "", "| 擺設 | 名稱 | 效果 | 現在的動態 |", "|---|---|---|---|"]
    for r in sorted((r for r in used if r["painted"]), key=lambda r: r["id"]):
        out.append(f"| `{r['id']}` | {r['name']} | {r['painted']} | {'、'.join(r['moves']) or '靜止'} |")
    out += ["", "自動偵測抓不到實心的煙（賽璐璐畫法的煙幾乎不透明）。2026-12-04 把所有和熱、火有關的擺設逐張看過原圖：用到的九張（麵碗、攤車、麵攤吃完的桌子、屋頂傘下的茶、阿梨家的湯鍋與電鍋、市場茶桶、通用麵攤、廣播站冷卻閥）已經把畫死的煙拿掉，換成會動的熱氣或蒸汽。"]
    unused = [i for i in review.get("_painted_steam_unused", [])]
    if unused:
        out += ["", "還沒有地方用到、圖上仍有畫死的煙（要用之前先清掉並寫熱氣）：" + "、".join(f"`{i}`" for i in unused) + "。"]
    todo = review.get("_stage_todo", [])
    if todo:
        out += ["", "## 過場舞台上該動但靜止、要看劇情的（人工，給過場線）", "", "永遠會動的已經在共用元件上解掉（市場燈籠與霓虹、當舖門外霓虹、茶壺）；下面這些熱不熱、開不開由劇本決定，要在舞台資料加。", "", "| 舞台 | 部件 | 來源與做法 |", "|---|---|---|"]
        out += [f"| {t['stage']} | {t['part']} | {t['why']} |" for t in todo]
    text = "\n".join(out) + "\n"
    if args.out:
        (ROOT / args.out).write_text(text, encoding="utf-8", newline="\n")
    print("\n".join(out[5:22]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
