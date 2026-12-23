#!/usr/bin/env python3
"""第一章道具圖示（ST-8）：背包卡片 32×32、原生詳情大圖 384×384、場景拾取小圖 24×24（另有 _glow 自發光層）。

繪製工具見 item_icon_kit.py（8 倍超採樣的向量形狀，縮小後二值化邊緣並描邊；MATERIAL 裡的不描邊、另外打光）。
之後要換成手繪或 AI 圖，直接用同名檔案覆蓋 art/items/icons、art/items/world 裡的 PNG 即可，程式不需要改。
用法：python3 tools/art/build_item_icons.py [圖示名稱…]（不給名稱就全部重畫）
"""
import math
import json
import os
import sys
from PIL import Image

sys.path.insert(0, os.path.dirname(__file__))
from item_icon_kit import Canvas, hexc, mix, shade  # noqa: E402

ROOT = os.path.join(os.path.dirname(__file__), '..', '..')
ICON_DIR = os.path.join(ROOT, 'art', 'items', 'icons')
WORLD_DIR = os.path.join(ROOT, 'art', 'items', 'world')
SIZES = {'': 32, '_hd': 384}
# 名稱: (邊緣隆起幾個設計單位, 反光)。列在這裡的不描邊，由 item_icon_material 打成有厚度的舊材質（NE-592）；紙類幾乎是平的。
MATERIAL = {
    'med_injector': (5, .6), 'shield_cell': (5, .5), 'ammo_box': (4, .35), 'ch1_data_disk': (1.6, .4),
    'ch1_grey_cloth': (2.5, .05), 'doc_log': (1.5, .2), 'boat_coin': (1.4, .7),
    'doc_flyer': (.5, .05), 'doc_notice': (.5, .05), 'doc_news': (.5, .05), 'doc_stub': (.5, .05),
}
WORLD_SIZE = 24
WORLD_HD = 96  # 敵人掉落的東西在街上最常看到，和手繪的武器、修復包同一個解析度
DROPS = ('med_injector', 'shield_cell', 'ammo_box', 'credits_small', 'credits_large')


# ---------------------------------------------------------------------------
# 各道具：函式收到 Canvas，用 0～64 的設計座標畫
# ---------------------------------------------------------------------------

def med_injector(c):
    """醫療針：鋼製針筒，中段一截沾了污的玻璃看得到暗紅的藥水。水平畫好再整張旋轉，針頭朝右上。"""
    c.line(52, 32, 62.5, 32, 1.1, hexc('aeb6ba'))          # 針
    c.poly([(45, 27), (50, 29.5), (54, 30.6), (54, 33.4), (50, 34.5), (45, 37)], hexc('737b80'))
    c.rrect(3, 25.5, 7, 38.5, 1.2, hexc('565d63'))         # 拇指墊
    c.rrect(6, 30.4, 14, 33.6, .6, hexc('8b9296'))         # 活塞桿
    c.rrect(13, 24.5, 47, 39.5, 2.2, hexc('5a6166'))       # 鋼套
    c.rrect(11, 21, 14.6, 43, 1.2, hexc('757d82'))         # 法蘭
    c.rrect(20, 26.4, 41, 37.6, 1.2, c.vgrad(26, 38, hexc('6f8380'), hexc('2c3937')))   # 玻璃窗
    c.rrect(26, 27.6, 40, 36.4, .8, c.vgrad(27, 37, hexc('b0303a'), hexc('4a0d14')), emit=True)
    c.rrect(22.6, 27.2, 26, 36.8, .5, hexc('1b1e22'))      # 活塞膠頭
    for x in (28.5, 31.5, 34.5, 37.5):
        c.line(x, 27.6, x, 30.2 if x in (31.5, 37.5) else 29.2, .45, hexc('d5dedb', 210))   # 刻度
    c.line(21.5, 28.6, 39.5, 28.6, .7, hexc('eef8f4', 150))   # 玻璃反光
    for x in (17, 44):
        c.rrect(x - .8, 24.5, x + .8, 39.5, .4, hexc('3d4347'))   # 箍


def shield_cell(c):
    """護盾電池：直立的能量電池，中間是發光的青色能量窗。"""
    c.rrect(19, 15, 45, 53, 6, c.vgrad(15, 53, hexc('4a5878'), hexc('252d44')))
    c.rrect(24, 9, 40, 17, 2.5, hexc('b9c6d8'))
    c.rrect(29, 5, 35, 10, 1.5, hexc('e9f0f8'))
    c.rrect(19, 50, 45, 57, 2.5, hexc('8e9bb2'))
    c.rrect(25, 20, 39, 47, 3.5, c.vgrad(20, 47, hexc('8bf7ff'), hexc('13a3c8')), emit=True)
    c.poly([(35, 22), (28, 35), (32.5, 35), (29.5, 46), (38, 31), (33.5, 31)], hexc('f4feff'))
    c.line(22, 21, 22, 47, 1.3, hexc('9fb0cf', 200))
    c.line(42.5, 24, 42.5, 44, 1.0, hexc('141a2c', 180))


def ammo_box(c):
    """彈藥盒：開著的橄欖綠鐵盒，前面一條橘色識別帶，盒口露出一排黃銅子彈。"""
    c.poly([(11, 26), (17, 13), (56, 13), (53, 26)], c.vgrad(13, 26, hexc('5d6b4c'), hexc('38432f')))   # 掀開的蓋子
    c.line(20, 16, 53, 16, 1.2, hexc('8b9a72'))
    for x in (15, 22, 29, 36, 43):
        c.rrect(x, 24, x + 5, 36, 1, c.vgrad(24, 36, hexc('ffd98a'), hexc('b87a2c')))
        c.poly([(x, 25), (x + 2.5, 18), (x + 5, 25)], hexc('d98b52'))
    c.rrect(9, 31, 55, 55, 2.5, c.vgrad(31, 55, hexc('71805a'), hexc('3b4731')))
    c.rrect(9, 39, 55, 45, 0, hexc('ff9a3c'), emit=True)
    c.line(11, 33, 53, 33, 1.4, hexc('a3b286'))
    c.rrect(28, 29, 36, 37, 1.2, hexc('b9c4b0'))           # 扣環
    c.rrect(30, 32, 34, 36, .6, hexc('3b4731'))
    for x in (14, 50):
        c.line(x, 47, x, 53, 1.2, hexc('2a3324'))


def data_disk(c):
    """資料盤：黑色硬殼的磁碟，貼著橘色的收帳人徽章，下緣是金色接點。"""
    c.poly([(10, 9), (42, 9), (54, 21), (54, 55), (10, 55)], c.vgrad(9, 55, hexc('424a5e'), hexc('1f2433')))
    c.rrect(16, 15, 42, 35, 2, hexc('efe6cf'))
    c.ellipse(20, 18, 32, 30, hexc('ff9a2e'), emit=True)
    c.ellipse(23, 21, 29, 27, hexc('2a2f40'))
    c.line(34, 20, 40, 20, 1.3, hexc('9a927d'))
    c.line(34, 24, 40, 24, 1.3, hexc('9a927d'))
    c.line(34, 28, 38, 28, 1.3, hexc('9a927d'))
    c.rrect(16, 43, 48, 54, 1.5, hexc('d9b44a'))
    for x in (20, 26, 32, 38, 44):
        c.line(x, 43.5, x, 53.5, 0.9, hexc('7c6420'))
    c.rrect(44, 14, 50, 22, 1, hexc('151a28'))
    c.line(12, 12, 12, 52, 1.2, hexc('8a95b0', 160))


def grey_cloth(c):
    """灰布角：一塊舊布被折起一個角，有皺褶、縫線，下緣是散開的線頭。"""
    c.poly([(9, 19), (38, 9), (52, 21), (51, 50), (22, 56), (8, 45)], c.vgrad(9, 56, hexc('c7cbd3'), hexc('858c9a')))
    c.poly([(38, 9), (52, 21), (42, 27)], hexc('e6e9ee'))                      # 折起來的角（布的背面）
    c.poly([(38, 9), (42, 27), (33, 20)], hexc('6c7382', 200))                  # 折痕的陰影
    c.polyline([(13, 28), (22, 33), (32, 31), (40, 36)], 1.3, hexc('6f7686', 170))
    c.polyline([(14, 40), (25, 45), (36, 42), (47, 46)], 1.3, hexc('6f7686', 170))
    c.polyline([(12, 22), (14, 30), (13, 38), (11, 44)], 0.9, hexc('e9ecf1', 200))   # 縫線
    for i, (x, y) in enumerate(((24, 56), (29, 55.5), (34, 55), (39, 54), (44, 53))):
        c.line(x, y, x + 0.5 * (i % 2), y + 4.2 - (i % 3) * 0.8, 0.9, hexc('aab0bd'))
    c.ellipse(36, 44, 42, 50, hexc('5b6478', 120))


def doc_flyer(c):
    """回音派傳單：淡青色的紙，上面一圈一圈的回音波紋。"""
    c.poly([(14, 8), (50, 6), (53, 53), (17, 56)], c.vgrad(6, 56, hexc('eefafc'), hexc('b7d9e0')))
    for r, w in ((5, 2.2), (10, 2.2), (15, 2.2)):
        c.arc(32, 26, r, 205, 335, w, hexc('2fc6d6'), emit=True)
    c.ellipse(30, 24, 34, 28, hexc('1f8ea0'))
    for i, ln in enumerate((36, 41, 46)):
        c.line(20, ln + 1, 46 - (i % 2) * 8, ln, 1.5, hexc('6f8f99'))
    c.poly([(46, 56), (53, 53), (51, 47)], hexc('9ec3cb'))


def doc_notice(c):
    """收帳通知單：黃色的紙，紅色的印章與一條膠帶。"""
    c.poly([(12, 9), (52, 9), (52, 55), (12, 55)], c.vgrad(9, 55, hexc('f6dc92'), hexc('dbb04c')))
    c.rrect(13, 12, 51, 22, 1, hexc('c93b32'))
    for i, ln in enumerate((29, 34, 39)):
        c.line(17, ln, 47 - (i % 2) * 9, ln, 1.5, hexc('8b6c2c'))
    c.ellipse(32, 38, 51, 53, hexc('e0453a'), emit=True)
    c.ellipse(35, 41, 48, 50, hexc('f6dc92'))
    c.rrect(41, 42, 43, 47, 0.4, hexc('e0453a'))
    c.rrect(41, 48, 43, 50, 0.4, hexc('e0453a'))
    c.poly([(26, 4), (40, 6), (39, 13), (25, 11)], hexc('efe2c0', 230))


def doc_log(c):
    """水閘維修日誌：深青色的硬皮筆記本，頁尾被撕掉，水漬。"""
    c.rrect(11, 7, 52, 56, 3, c.vgrad(7, 56, hexc('3e7c8a'), hexc('1f4752')))
    c.rrect(11, 7, 18, 56, 3, hexc('265562'))
    c.rrect(22, 14, 47, 30, 1.5, hexc('e8e2cf'))
    for i, ln in enumerate((19, 23, 27)):
        c.line(25, ln, 44 - (i % 2) * 6, ln, 1.3, hexc('5b7c85'))
    c.poly([(52, 44), (47, 47), (50, 50), (45, 52), (52, 56)], hexc('e8e2cf'))
    c.ellipse(24, 36, 40, 50, hexc('1b6b86', 180), emit=False)
    c.ellipse(28, 40, 36, 46, hexc('2f9ab8', 150))
    c.line(15, 12, 15, 52, 1.2, hexc('7fb4c0', 150))


def doc_news(c):
    """港區日報：折起來的報紙，頭版是一張雨天的照片。"""
    c.poly([(10, 12), (46, 10), (49, 52), (13, 55)], hexc('b9bec6'))
    c.poly([(15, 8), (53, 7), (54, 51), (18, 54)], c.vgrad(7, 54, hexc('f0eee6'), hexc('cfcabd')))
    c.rrect(19, 12, 50, 19, 1, hexc('2a2e3a'))
    c.rrect(19, 22, 38, 40, 1, c.vgrad(22, 40, hexc('3a5a7a'), hexc('1c3048')))
    for i in range(5):
        c.line(22 + i * 3.4, 24, 20 + i * 3.4, 38, 0.8, hexc('9ec3e6', 190))
    for i, ln in enumerate((24, 29, 34, 39)):
        c.line(41, ln, 49, ln, 1.2, hexc('7d7a70'))
    c.line(19, 45, 50, 44, 1.3, hexc('7d7a70'))
    c.line(19, 49, 44, 48, 1.3, hexc('7d7a70'))


def doc_stub(c):
    """當票存根：奶油色的長票，左邊一排撕孔，中間是一只懷錶。"""
    c.poly([(17, 6), (47, 6), (47, 58), (17, 58)], c.vgrad(6, 58, hexc('f6ebca'), hexc('d9c48f')))
    for i in range(6):
        c.hole(14.5, 9 + i * 8.5, 19.5, 14 + i * 8.5)
    c.rrect(23, 10, 42, 15, 1, hexc('a5301f'))
    c.ellipse(24, 20, 41, 37, hexc('d8a93a'), emit=True)
    c.ellipse(26, 22, 39, 35, hexc('f6ebca'))
    c.line(32.5, 28.5, 32.5, 23.8, 1.1, hexc('3a3128'))
    c.line(32.5, 28.5, 36.5, 30.5, 1.1, hexc('3a3128'))
    c.rrect(31, 17.5, 34, 20.5, 0.8, hexc('d8a93a'))
    for ln, w in ((43, 17), (47, 12), (51, 15)):
        c.line(23, ln, 23 + w, ln, 1.3, hexc('8a7650'))


def grey_coin_stack(c, coins, big):
    """金幣堆（信用點）：每枚是一個橢圓頂面加側面。"""
    gold_top = hexc('ffe27a')
    gold_side = hexc('c78d1d')
    gold_dark = hexc('8a5a0e')
    positions = []
    if big:
        positions = [(20, 46), (40, 46), (30, 40), (20, 34), (40, 34), (30, 28)][:coins]
    else:
        positions = [(32, 46), (32, 38), (32, 30)][:coins]
    rx, ry, th = (11, 5.5, 5) if big else (13, 6.5, 6)
    for cx, cy in positions:
        c.rrect(cx - rx, cy, cx + rx, cy + th, 1.5, gold_side)
        c.ellipse(cx - rx, cy + th - ry, cx + rx, cy + th + ry, gold_dark)
        c.ellipse(cx - rx, cy - ry, cx + rx, cy + ry, c.vgrad(cy - ry, cy + ry, shade(gold_top, 0.25), gold_top), emit=True)
        c.ellipse(cx - rx * 0.62, cy - ry * 0.6, cx + rx * 0.62, cy + ry * 0.6, hexc('e3b542'))
        c.line(cx - rx * 0.3, cy, cx + rx * 0.3, cy, 1.0, hexc('9c6b12'))


def credits_small(c):
    grey_coin_stack(c, 3, False)


def credits_large(c):
    grey_coin_stack(c, 6, True)


def boat_coin(c):
    """磨舊的船錢硬幣；素材不會自行新增故事道具或取得配置。"""
    c.ellipse(10, 11, 55, 56, hexc('775332'))
    c.ellipse(8, 8, 53, 53, c.vgrad(8, 53, hexc('e8c78d'), hexc('a98757')))
    c.ellipse(12, 12, 49, 49, hexc('7b674b'))
    c.ellipse(14, 14, 47, 47, c.vgrad(14, 47, hexc('d5b985'), hexc('ac8e5c')))
    c.poly([(20, 32), (43, 32), (38, 39), (25, 39)], hexc('665541'))
    c.line(31, 19, 31, 33, 1.8, hexc('665541'))
    c.poly([(33, 20), (33, 30), (42, 30)], hexc('f1d6a3'))
    for y in (42, 45): c.line(22, y, 40, y, 1, hexc('806646'))
    for x, y in ((16, 20), (43, 17), (46, 39), (20, 47)):
        c.line(x, y, x+2, y+1, .8, hexc('f5dfb3'))


def pistol(c):
    """與既有手槍相符的灰色滑套、黃色識別線及黑色握把。"""
    c.poly([(12, 19), (51, 19), (57, 25), (55, 31), (13, 31)], c.vgrad(19, 31, hexc('b9c4d4'), hexc('5d7088')))
    c.rrect(13, 17, 19, 20, .8, hexc('d3dbe8'))
    c.rrect(48, 17, 52, 20, .8, hexc('d3dbe8'))
    c.line(16, 23, 49, 23, 1.3, hexc('ffdf73'))
    c.rrect(51, 26, 58, 29, .8, hexc('263448'))
    c.poly([(14, 31), (35, 31), (33, 35), (26, 35), (22, 53), (13, 50), (18, 34)], hexc('354357'))
    c.poly([(17, 37), (23, 39), (20, 49), (14, 47)], hexc('1b2433'))
    c.polyline([(29, 34), (40, 34), (38, 42), (27, 42)], 1.8, hexc('7e8b9e'))
    c.line(33, 32, 31, 37, 1.8, hexc('a8b4c5'))
    for x in (20, 24, 28): c.line(x, 27, x-1, 30, .9, hexc('37475d'))


def mono_dagger(c):
    """單分子短刃：有刃脊、單側青色刃口、護手和防滑握柄。"""
    c.poly([(9, 32), (40, 24), (59, 30), (40, 35), (9, 36)], c.vgrad(24, 36, hexc('e3f6fa'), hexc('698aa1')))
    c.poly([(11, 34), (41, 32), (59, 30), (40, 35), (11, 36)], hexc('9ceaff'), emit=True)
    c.line(12, 30, 40, 27, 1, hexc('f5feff'))
    c.rrect(7, 26, 11, 42, 1, hexc('b8c9d8'))
    c.rrect(1, 31, 8, 37, 1.5, hexc('3d4c62'))
    for x in (3, 5, 7): c.line(x, 32, x, 36, .7, hexc('8395ad'))


ICONS = {
    # 名稱: (繪製函式, 旋轉角度, 是否畫場景小圖)
    'med_injector': (med_injector, 38.0, True),
    'shield_cell': (shield_cell, 0.0, True),
    'ammo_box': (ammo_box, 0.0, True),
    'ch1_data_disk': (data_disk, 0.0, True),
    'ch1_grey_cloth': (grey_cloth, 0.0, True),
    'doc_flyer': (doc_flyer, 0.0, True),
    'doc_notice': (doc_notice, 0.0, True),
    'doc_log': (doc_log, 0.0, True),
    'doc_news': (doc_news, 0.0, True),
    'doc_stub': (doc_stub, 0.0, True),
    'credits_small': (credits_small, 0.0, True),
    'credits_large': (credits_large, 0.0, True),
    'boat_coin': (boat_coin, 0.0, False),
    'pistol': (pistol, 0.0, False),
    'mono_dagger': (mono_dagger, 38.0, False),
}


def render(name, size):
    """回傳 (本體, 自發光層)。"""
    fn, angle, _ = ICONS[name]
    if name not in MATERIAL:
        cv = Canvas(size, angle=angle)
        fn(cv)
        return cv.result(), cv.glow_result()
    from item_icon_material import finish  # 需要 numpy／scipy，只在真的重畫時載入
    cv = Canvas(96, angle=angle)  # 固定的工作尺寸，各種輸出大小的光影才會一致
    fn(cv)
    bevel, gloss = MATERIAL[name]
    seed = sum(name.encode())
    return finish(cv, size, seed, bevel, gloss), finish(cv, size, seed, glow=True)


def save_changed(image, path):
    if os.path.exists(path):
        with Image.open(path) as previous:
            if previous.mode == image.mode and previous.size == image.size and previous.tobytes() == image.tobytes():
                return
    image.save(path)


def melee_icon_owners():
    paths = [os.path.join(ROOT, 'assets_src', 'pipeline', 'melee_weapons.json'),
             os.path.join(ROOT, 'data', 'weapon_art', 'melee.json')]
    if not any(os.path.exists(path) for path in paths):
        return {}
    documents = []
    for path in paths:
        try:
            with open(path, encoding='utf-8') as source:
                documents.append(json.load(source))
        except (OSError, ValueError) as error:
            raise ValueError(f'{path}: cannot check icon ownership: {error}') from error
    pipeline, runtime = documents
    entries = pipeline.get('weapons') if isinstance(pipeline, dict) else None
    adopted = runtime.get('weapons') if isinstance(runtime, dict) else None
    if not isinstance(entries, list) or not isinstance(adopted, dict):
        raise ValueError(f'{paths}: weapons must be a list in the pipeline and an object in the runtime catalog')
    owners = {}
    for index, entry in enumerate(entries):
        if not isinstance(entry, dict) or not isinstance(entry.get('id'), str) or not isinstance(entry.get('profile', ''), str):
            raise ValueError(f'{paths[0]}/weapons/{index}: expected weapon id and optional profile strings')
        profile = entry.get('profile', '')
        if profile and entry['id'] in adopted:
            if profile in owners:
                raise ValueError(f'{paths[0]}/weapons/{index}: duplicate icon profile {profile}')
            sources = entry.get('icon_sources', {})
            if not isinstance(sources, dict) or any(key not in SIZES or not isinstance(value, str) for key, value in sources.items()):
                raise ValueError(f'{paths[0]}/weapons/{index}/icon_sources: expected icon size suffixes and source paths')
            owners[profile] = entry
    return owners


def field_weapon_icons():
    source = os.path.join(ROOT, 'art_src', 'equipment', 'field_weapons', 'source.json')
    if not os.path.isfile(source):
        return set()
    with open(source, encoding='utf-8') as document:
        outputs = json.load(document)['output_sizes']
    if not isinstance(outputs, dict):
        raise ValueError(f'{source}: output_sizes must list the registered asset paths')
    return {name for name in ICONS if all(f'art/items/icons/{name}{suffix}.png' in outputs for suffix in SIZES)}


def main(names):
    owners = melee_icon_owners()
    field_icons = field_weapon_icons()
    os.makedirs(ICON_DIR, exist_ok=True)
    os.makedirs(WORLD_DIR, exist_ok=True)
    for name in names or ICONS:
        if name in field_icons:
            for suffix in SIZES:
                path = os.path.join(ICON_DIR, f'{name}{suffix}.png')
                if not os.path.isfile(path):
                    raise FileNotFoundError(f'{path}: rebuild with art_src/equipment/field_weapons/split.py')
            print(f'preserved {name}: registered field weapon artwork')
            continue
        if name in owners:
            for suffix in SIZES:
                path = os.path.join(ICON_DIR, f'{name}{suffix}.png')
                if not os.path.isfile(path):
                    source = owners[name].get('icon_sources', {}).get(suffix)
                    if not source:
                        raise FileNotFoundError(f'{path}: rebuild adopted weapon {owners[name]["id"]} with tools/assets/melee_art.py')
                    if os.path.isabs(source) or os.path.splitdrive(source)[0]:
                        raise ValueError(f'{source}: icon source must stay inside the project')
                    source_path = os.path.realpath(os.path.join(ROOT, source))
                    if os.path.commonpath([os.path.realpath(ROOT), source_path]) != os.path.realpath(ROOT):
                        raise ValueError(f'{source}: icon source must stay inside the project')
                    with Image.open(source_path) as image:
                        if image.mode != 'RGBA' or image.size != (SIZES[suffix], SIZES[suffix]):
                            raise ValueError(f'{source_path}: expected {SIZES[suffix]}x{SIZES[suffix]} RGBA icon master')
                        save_changed(image, path)
            print(f'preserved {name}: owned by tools/assets/melee_art.py ({owners[name]["id"]})')
            continue
        fn, angle, world = ICONS[name]
        for suffix, size in SIZES.items():
            save_changed(render(name, size)[0], os.path.join(ICON_DIR, f'{name}{suffix}.png'))
        if world:
            body, glow = render(name, WORLD_HD if name in DROPS else WORLD_SIZE)
            save_changed(body, os.path.join(WORLD_DIR, f'{name}.png'))
            save_changed(glow, os.path.join(WORLD_DIR, f'{name}_glow.png'))
        print('drew', name)


if __name__ == '__main__':
    main(sys.argv[1:])
