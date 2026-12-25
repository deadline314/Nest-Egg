"""Cut each weapon out of its source atlas at twice the size for the menu (NE-639): art/items/menu/<look>.png,
and the parts that fit on it out of the painted guns of NE-641: art/items/menu/parts/<part>.png."""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

SOURCE = Path(__file__).resolve().parent
OUT = SOURCE.parents[2] / "art/items/menu"
SCALE = 2
MARGIN = 3
# the look id the game uses for each weapon that has a menu page
LOOKS = {"pistol": "pistol", "smg": "smg", "rifle": "rifle", "shotgun": "shotgun", "railgun": "railgun", "laser": "laser",
         "launcher": "launcher", "melee_dagger": "mono_dagger", "melee_blade": "thermal_blade", "melee_glaive": "ion_glaive",
         "melee_maul": "hydraulic_maul", "melee_whip": "mono_whip"}
# parts are painted over this exact crop (NE-641), so it must not move
FIXED = {"shotgun": (15, 1023, 1008, 1273)}


GUNS = SOURCE.parents[1] / "weapons/modular_guns"
SEAMS = SOURCE.parents[2] / "data/ui/loadout_stage.json"
# part -> (look, slot); the longer tube also needs the piece of plain tube that joins its cap to the pump
PARTS = {"spread_choke": ("shotgun", "muzzle"), "spread_dragon": ("shotgun", "muzzle"), "spread_fork": ("shotgun", "muzzle"),
         "spread_recoil": ("shotgun", "stock"), "spread_sawn": ("shotgun", "stock"), "spread_long_tube": ("shotgun", "magazine")}
PLAIN_TUBE = (1600, 148, 1700, 300)
LINK = (1700, 1880)


def cut(atlas, box, fixed=None):
    region = atlas.crop(fixed or box)
    solid = np.asarray(region)[:, :, 3] > 100
    rows, cols = np.flatnonzero(solid.any(axis=1)), np.flatnonzero(solid.any(axis=0))
    if not fixed:
        region = region.crop((cols[0] - MARGIN, rows[0] - MARGIN, cols[-1] + 1 + MARGIN, rows[-1] + 1 + MARGIN))
    big = np.asarray(region.resize((region.width * SCALE, region.height * SCALE), Image.Resampling.LANCZOS)).copy()
    alpha = big[:, :, 3].astype(np.float32)
    big[:, :, 3] = np.clip((alpha - 40) * 255 / 200, 0, 255)  # the atlas has a faint halo around every weapon
    big[big[:, :, 3] == 0] = 0
    return Image.fromarray(big, "RGBA")


def part(name):
    """The slot's own pieces (and whatever the part adds past the end of the gun), with the corner of the slot at 0, 0."""
    look, slot = PARTS[name]
    gun = json.loads((GUNS / "guns.json").read_text(encoding="utf-8"))["guns"][look]
    rects = json.loads(SEAMS.read_text(encoding="utf-8"))["weapons"][look][slot]["rects"]
    with Image.open(GUNS / "source" / gun["parts"][name]["source"]) as image:
        whole = image.convert("RGBA")
    if name == "spread_long_tube":
        strip = whole.crop(PLAIN_TUBE)
        for x in range(LINK[0], LINK[1], strip.width):
            whole.paste(strip.crop((0, 0, min(strip.width, LINK[1] - x), strip.height)), (x, PLAIN_TUBE[1]))
        rects = rects + [[LINK[0], PLAIN_TUBE[1], whole.width, PLAIN_TUBE[3]]]
    mask = Image.new("L", whole.size)
    for x0, y0, x1, y1 in rects:
        ImageDraw.Draw(mask).rectangle((x0, y0, (whole.width if slot == "muzzle" else x1) - 1, y1 - 1), fill=255)
    kept = Image.new("RGBA", whole.size)
    kept.paste(whole, mask=mask)
    corner = min(r[0] for r in rects), min(r[1] for r in rects)
    return kept.crop((*corner, kept.getbbox()[2], max(r[3] for r in rects)))


def main():
    registration = json.loads((SOURCE / "registration.json").read_text(encoding="utf-8"))
    boxes = {key: (entry[0], entry[1]) for key, entry in registration["firearms"].items()}
    boxes |= {key: ("melee", entry[0]) for key, entry in registration["melee"].items()}
    OUT.mkdir(parents=True, exist_ok=True)
    for key, look in LOOKS.items():
        atlas, box = boxes[key]
        with Image.open(SOURCE / f"{atlas}.png") as image:
            picture = cut(image.convert("RGBA"), box, FIXED.get(key))
        picture.save(OUT / f"{look}.png", optimize=True)
        print(look, picture.size)
    (OUT / "parts").mkdir(exist_ok=True)
    for name in PARTS:
        part(name).save(OUT / f"parts/{name}.png", optimize=True)


if __name__ == "__main__":
    main()
