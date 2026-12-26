#!/usr/bin/env python3
"""Hand-delivered drawings of single objects -> game pictures (BG-147).

    python tools/assets/place_drawn_props.py [id ...]

Sources: assets_src/generated/drawn_props/<id>.png (transparent, larger than needed). The picture is cut to its outline, scaled to
`TEXELS` texture pixels per world pixel at the real height in LIST, given a normal map (and an emissive layer when GLOW names it), and its .tres is created or resized.
"""
from __future__ import annotations

import sys

import numpy as np
from PIL import Image

from build_props import ROOT, fmt, set_field
from depth_normals import depth_normal_map
from qwen_matte import glow_mask

TEXELS = 8.0
# id: (display name, world height in px (58 px = 1.7 m), normal profile, extra fields of a new .tres)
LIST = {
    "harbor_street__tin_shelter": ("鐵皮棚", 78.0, "flat", 'impacts = PackedStringArray("metal")\n'),
    "harbor_street__tin_eave": ("鐵皮雨遮", 15.5, "flat", 'impacts = PackedStringArray("metal")\n'),   # 鐵皮棚的棚頂，裁掉柱子，裝在牆上
    "dock_warehouse__guard_table": ("守衛的摺疊桌", 25.5, "pillow", 'wall_shadow = true\nimpacts = PackedStringArray("metal")\n'),
    "dock_warehouse__guard_chair": ("守衛的摺疊椅", 29.0, "pillow", 'wall_shadow = true\nnudge = 1.2\nimpacts = PackedStringArray("metal")\n'),
    "dock_warehouse__dog_power_box": ("狗屋的配電箱", 40.0, "pillow", 'wall_shadow = true\nimpacts = PackedStringArray("power", "metal")\n'),
    "dock_warehouse__crane_beam": ("放低的吊車橫梁", 150.0, "flat", 'platform = Rect2(0, 136, 72, 6)\nimpacts = PackedStringArray("metal")\n'),
    "dock_warehouse__duty_roster": ("守衛的值班表", 14.0, "flat", 'impacts = PackedStringArray("paper")\n'),
    "gate_hall__work_schedule": ("守門人的作息表", 14.0, "flat", 'impacts = PackedStringArray("paper")\n'),   # 中午那一格被紅筆圈起來（NE-608）
    "clinic__lunchbox": ("老賈的便當盒", 10.0, "pillow", 'impacts = PackedStringArray("metal")\n'),   # 用橡皮筋綁好，放在報表櫃上（NE-608）
    "yong_hideout__notched_desk": ("砸出溝的大桌", 29.8157, "pillow", 'light_energy = 0.6\nlight_radius = 50.0\nlight_color = Color(1.0, 0.8, 0.4, 1)\nflicker = 0.05\nlight_offset = Vector2(16.9, 10.8)\nwall_shadow = true\nimpacts = PackedStringArray("wood")\n'),   # 帳房大桌改畫：桌緣的溝裡卡著半截鐵棍（NE-607）
    "factory_office__safe_closed": ("關著的保險箱", 45.0, "pillow", 'wall_shadow = true\nimpacts = PackedStringArray("metal", "bell")\n'),
    "dock_warehouse__pallet_rack": ("倉庫貨架", 104.0, "flat", 'impacts = PackedStringArray("metal", "box")\n'),
    "dock_warehouse__closed_container": ("關著的貨櫃", 81.0, "flat", 'impacts = PackedStringArray("metal", "bell")\n'),
    "pawnshop_front__used_targets": ("打過的靶紙", 33.0, "flat", 'nudge = 1.8\nimpacts = PackedStringArray("paper")\n'),
    "common__splinter_pile": ("碎木板", 6.0, "pillow", ""),
    "common__glass_pile": ("碎玻璃", 2.4, "pillow", ""),
    "abandoned_factory__cut_shelf": ("只剩一截的貨架", 56.0, "pillow", 'wall_shadow = true\nimpacts = PackedStringArray("metal")\n'),
    "abandoned_factory__footprints_return": ("來回走的腳印", 1.6, "flat", "layer = 2\nground_shadow = false\n"),   # 由 place_atropos_art.py 壓成地面的角度
    "common__crushed_boxes": ("壓扁的紙箱", 11.5, "pillow", ""),
    "pawnshop_front__kerosene_can": ("煤油桶", 15.0, "pillow", 'impacts = PackedStringArray("metal", "bell")\n'),   # 地下室鐵門邊，漏斗掛在把手上（ST-97）
    # 上屋頂之前的三處提示（NE-605）
    "broadcast_outside__ladders_down": ("放倒的梯子", 12.75, "flat", 'wall_shadow = true\nimpacts = PackedStringArray("metal")\n'),
    "broadcast_outside__burnt_ladder": ("燒剩半支的梯子", 7.5, "flat", 'wall_shadow = true\nimpacts = PackedStringArray("metal")\n'),
    "broadcast_outside__boot_hooks": ("門邊的兩個掛鉤", 26.6, "pillow", 'wall_shadow = true\n'),
    "broadcast_outside__glue_pot": ("補膠罐", 7.6, "pillow", ""),
    "broadcast_roof__chair_step": ("椅台旁的鐵踏階", 8.0, "pillow", 'impacts = PackedStringArray("metal")\n'),   # 半個台高，護理員扶棘的母親下來踩的（NE-567）
    "recording_booth__request_book": ("點歌簿", 10.1, "flat", ""),
    "recording_booth__request_slips": ("夾好的點歌單", 6.4, "flat", ""),
    "dawn_noodle_stall__ali_noodle_cart": ("阿梨的小麵攤車", 66.0, "flat", ""),   # 這四件照過場背景重畫（BG-150），過場和地圖才是同一件
    "guest_book_room__guest_book_table": ("客人簿桌椅", 31.5, "pillow", ""),   # 桌面 0.43 個人高，椅面 0.28
    "guest_book_room__paper_floor_lamp": ("布罩落地燈", 45.0, "pillow", ""),
    "neon_market__rent_window": ("租攤窗口", 63.0, "flat", ""),
    "tianqiong_corridor__frosted_partition": ("會議室的玻璃牆", 78.0, "flat", ""),   # 直接從過場的畫裁下來：看得到裡面的會議桌
    "revival_lounge__booth_sofa": ("卡座沙發與小桌燈", 30.5, "pillow", ""),   # 椅腳到椅背頂；桌燈在橘椅和紫椅中間
    "yong_hideout__ledger_wall": ("債務簿牆", 69.0, "flat", ""),
    "clearwater__sill_with_coin": ("窗台與舊硬幣", 58.0, "flat", ""),   # 樣品房要量的那扇窗，一路畫到地面
    "clearwater__late_window_shaded": ("遮光後的晚窗", 58.0, "flat", ""),   # 量完之後放下簾子的同一扇窗
}
# id -> rules of the emissive layer (qwen_matte.glow_mask): what is already lit in the drawing.
GLOW = {
    "guest_book_room__paper_floor_lamp": [{"hue": [15, 65], "smin": 0.2, "vmin": 0.85, "soft": 1.5}],
    "revival_lounge__booth_sofa": [{"hue": [28, 62], "smin": 0.15, "vmin": 0.7, "soft": 1.5}],
    "neon_market__rent_window": [{"hue": [15, 70], "smin": 0.06, "vmin": 0.78, "soft": 1.2}],
}
# <folder>__<name> -> normal profile: pictures drawn by code, not placed in levels. Kept at their own size, saved as art/props/<folder>/<name>.png.
PIECES = {
    "watchdog__dock_torn": "pillow",
    "watchdog__dock_hole": "flat",
    "watchdog__shutter_hanging": "flat",
    "watchdog__shutter_flat_left": "flat",
    "watchdog__shutter_flat_right": "flat",
    "watchdog__guard_whistle": "pillow",
    "watchdog__can_standing": "pillow",
    "watchdog__can_flat": "pillow",
    "yong__ledger": "pillow",
    "yong__ledger_open": "pillow",
    "yong__ledger_torn": "pillow",
    "yong__loose_pages": "flat",
    "yong__loose_books": "pillow",
    "yong__plate": "flat",
    "yong__plate_lit": "flat",
    "yong__shelf_fallen": "flat",
    "yong__desk_broken": "pillow",
    "yong__cage_broken": "pillow",
}
TRES = """[gd_resource type="Resource" script_class="PropData" format=3]

[ext_resource type="Script" path="res://data/scripts/prop_data.gd" id="1_prop"]

[resource]
script = ExtResource("1_prop")
id = &"{id}"
display_name = "{name}"
texture = "res://{art}"
size = Vector2(1, 1)
category = &"scene"
{extra}"""


def place(ident: str) -> None:
    name, height, profile, extra = LIST[ident]
    scene = ident.split("__")[0]
    source = Image.open(ROOT / f"assets_src/generated/drawn_props/{ident}.png").convert("RGBA")
    a = np.asarray(source).astype(np.float32) / 255.0
    ys, xs = np.nonzero(a[..., 3] > 0.25)
    a = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    size = (round(a.shape[1] * height * TEXELS / a.shape[0]), round(height * TEXELS))
    # premultiplied, so the colour under transparent pixels does not bleed into the edge
    pre = np.dstack([a[..., :3] * a[..., 3:], a[..., 3]])
    small = np.dstack([np.asarray(Image.fromarray(pre[..., c]).resize(size, Image.LANCZOS)) for c in range(4)])
    alpha = np.clip(small[..., 3:], 0.0, 1.0)
    out = np.dstack([np.clip(small[..., :3] / np.maximum(alpha, 1e-3), 0.0, 1.0), alpha])
    art = ROOT / f"art/environment/scene_props/{scene}/{ident}.png"
    Image.fromarray((out * 255.0 + 0.5).astype(np.uint8), "RGBA").save(art)
    Image.fromarray((depth_normal_map(out, profile) * 255.0 + 0.5).astype(np.uint8), "RGBA").save(art.with_name(f"{ident}_n.png"))
    tres = ROOT / f"data/environment/scene_props/{scene}/{ident}.tres"
    text = tres.read_text(encoding="utf-8") if tres.exists() else TRES.format(id=ident, name=name, art=art.relative_to(ROOT).as_posix(), extra=extra)
    text = set_field(text, "display_name", f'"{name}"')
    glow, glow_art = glow_mask(out, GLOW[ident]) if ident in GLOW else None, art.with_name(f"{ident}_glow.png")
    if glow is not None:
        Image.fromarray((glow * 255.0 + 0.5).astype(np.uint8), "RGBA").save(glow_art)
        text = set_field(text, "has_glow", "true")
    elif glow_art.exists():
        glow_art.unlink()
        glow_art.with_name(glow_art.name + ".import").unlink(missing_ok=True)
        text = set_field(text, "has_glow", "false")
    text = set_field(text, "size", f"Vector2({fmt(size[0] / TEXELS)}, {fmt(size[1] / TEXELS)})")
    tres.write_text(text, encoding="utf-8", newline="\n")
    print(ident, size[0] / TEXELS, size[1] / TEXELS)


def place_piece(ident: str) -> None:
    folder, name = ident.split("__")
    art = ROOT / f"art/props/{folder}/{name}.png"
    art.parent.mkdir(parents=True, exist_ok=True)
    source = Image.open(ROOT / f"assets_src/generated/drawn_props/{ident}.png").convert("RGBA")
    source.save(art)
    normal = depth_normal_map(np.asarray(source).astype(np.float32) / 255.0, PIECES[ident])
    Image.fromarray((normal * 255.0 + 0.5).astype(np.uint8), "RGBA").save(art.with_name(f"{name}_n.png"))
    print(ident, *source.size)


if __name__ == "__main__":
    wanted = sys.argv[1:] or [i for i in [*LIST, *PIECES] if (ROOT / f"assets_src/generated/drawn_props/{i}.png").exists()]
    for one in wanted:
        (place_piece if one in PIECES else place)(one)
