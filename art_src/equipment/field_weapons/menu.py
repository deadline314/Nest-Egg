"""Cut each weapon out of its source atlas at twice the size for the menu (NE-639): art/items/menu/<look>.png,
and the parts that fit on it out of the painted guns of NE-641: art/items/menu/parts/<part>.png."""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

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
         "spread_recoil": ("shotgun", "stock"), "spread_sawn": ("shotgun", "stock"), "spread_long_tube": ("shotgun", "magazine"),
         "shotgun_muzzle": ("shotgun", "muzzle")}
PLAIN_TUBE = (1600, 148, 1700, 300)
LINK = (1700, 1880)
SEAM = (1690, 1756)  # where two paintings of the plain tube meet; covered with the tube next to it
# the shotgun's magazine tube runs on under the muzzle: it stays with the gun, so no muzzle may carry a piece of it along
TUBE_TOP = 148
MUZZLE_X = 1725
TUBE_END = 1921
STOCK_END = 375
ACROSS = {
    "shotgun_muzzle": {"shapes": [[(1736, 130), (1810, 130), (1810, 248), (1801, 261), (1748, 261), (1739, 250), (1745, 246), (1745, 158), (1736, 154)]]},
    "spread_choke": {"boxes": [(1745, 140, 1780, 151)]},
    "spread_dragon": {"boxes": [(1749, 140, 1921, 157)], "lines": [(6, [(1750, 169), (1756, 175), (1764, 180), (1778, 181.5), (1793, 178), (1801, 170), (1804, 156)]),
                                                                   (4, [(1802, 172), (1825, 168), (1846, 161), (1852, 156)])]},
    "spread_fork": {"boxes": [(1762, 140, 1874, 157), (1874, 140, 1925, 153)], "lines": [(23, [(1750.5, 189.5), (1775, 189), (1795, 184), (1815, 173), (1835, 163), (1850, 158)])]},
}
# what is left when a part is off: a threaded stub (or the bare post) the part goes over; [x0, y0, x1, y1], which way it points
SEATS = {"muzzle": ((1725, 54, 1789, 132), 1, True), "magazine": ((898, 160, 966, 244), 1, True), "stock": ((318, 104, 392, 158), -1, False)}

ACTION_SEAT = (392, 40, 898, 204)  # the receiver lifts off the back of the barrel


def source(name):
    guns = json.loads((GUNS / "guns.json").read_text(encoding="utf-8"))["guns"]["shotgun"]
    with Image.open(GUNS / "source" / (guns["parts"][name]["source"] if name else guns["source"])) as image:
        return image.convert("RGBA")


def without_tube(name, whole):
    """A muzzle with the magazine tube taken out from under it; what lies across the tube (a clamp, a wire) stays."""
    big = 4
    mask = Image.new("L", (whole.width * big, whole.height * big))
    draw = ImageDraw.Draw(mask)
    for x0, y0, x1, y1 in [(MUZZLE_X, 0, whole.width, TUBE_TOP), (TUBE_END + 4, 0, whole.width, whole.height)] + ACROSS[name].get("boxes", []):
        draw.rectangle((x0 * big, y0 * big, x1 * big, y1 * big), fill=255)
    for points in ACROSS[name].get("shapes", []):
        draw.polygon([(x * big, y * big) for x, y in points], fill=255)
    for wide, points in ACROSS[name].get("lines", []):
        draw.line([(x * big, y * big) for x, y in points], fill=255, width=int(wide * big), joint="curve")
    out = np.asarray(whole).copy()
    keep = np.asarray(mask.resize(whole.size, Image.Resampling.BOX)).astype(np.float32) / 255
    out[:, :, 3] = out[:, :, 3] * keep
    out[out[:, :, 3] == 0] = 0
    return Image.fromarray(out, "RGBA")


def seat(slot):
    """The stub in the gun's own steel: a strip of the plain tube, narrower, with a thread cut into it and a bevelled end."""
    (x0, y0, x1, y1), way, thread = SEATS[slot]
    w, h = x1 - x0, y1 - y0
    tube = source("spread_choke").crop((1770, 160, 1870, 252)).resize((w, h), Image.Resampling.LANCZOS)
    out = np.asarray(tube).astype(np.float32).copy()
    out[:, :, 3] = 255
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    from_gun = xx if way > 0 else w - 1 - xx
    if thread:
        turn = np.sin((from_gun + yy * 0.05) * 2 * np.pi / 7.5)
        out[:, :, :3] *= (0.86 + 0.42 * turn)[:, :, None]
    round_off = np.clip(1.05 - ((yy - h * 0.42) / (h * 0.62)) ** 2, 0.2, 1)
    shade = np.clip(0.35 + from_gun / 26, 0, 1)  # the gun's edge throws a shadow onto it
    out[:, :, :3] *= (round_off * shade)[:, :, None]
    bevel = np.clip(from_gun - (w - 7), 0, None)
    inside = (yy >= bevel) & (yy <= h - 1 - bevel)
    rim = (yy < bevel + 3) | (yy > h - 4 - bevel) | (from_gun > w - 4)
    out[rim, :3] = out[rim, :3] * 0.25
    out[~inside, 3] = 0
    out[:, :, 3] = np.asarray(Image.fromarray(out[:, :, 3].astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6)))
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA")


def action_seat():
    """What the receiver covers: the barrel running back to the stock, with a locking collar and a bolt handle slot, on a low rail."""
    w, h = ACTION_SEAT[2] - ACTION_SEAT[0], ACTION_SEAT[3] - ACTION_SEAT[1]
    out = np.zeros((h, w, 4), np.float32)
    steel = np.asarray(source("spread_choke").crop((1100, 40, 1700, 140)).resize((w, 100), Image.Resampling.LANCZOS)).astype(np.float32)[:, :, :3]

    def bar(x0, y0, x1, y1, light, bevel=7):
        yy, xx = np.mgrid[0:y1 - y0, 0:x1 - x0].astype(np.float32)
        tall = y1 - y0
        skin = np.asarray(Image.fromarray(steel[14:86, x0:x1].clip(0, 255).astype(np.uint8)).resize((x1 - x0, tall), Image.Resampling.LANCZOS)).astype(np.float32)
        skin *= light * np.clip(1.08 - ((yy - tall * 0.36) / (tall * 0.68)) ** 2, 0.18, 1.1)[:, :, None]
        side = np.minimum(xx, x1 - x0 - 1 - xx)
        inside = np.minimum(yy, tall - 1 - yy) >= np.clip(bevel - side, 0, None)
        rim = (np.minimum(yy, tall - 1 - yy) < np.clip(bevel - side, 0, None) + 3) | (side < 3)
        skin[rim] *= 0.25
        spot = out[y0:y1, x0:x1]
        spot[inside, :3], spot[inside, 3] = skin[inside], 255

    bar(0, 118, w, h, 0.62)            # the rail the receiver sits on
    bar(26, 98, 74, 132, 0.8)          # its two locking blocks
    bar(w - 92, 98, w - 40, 132, 0.8)
    bar(0, 28, w, 100, 0.86, 0)        # the barrel's rear end
    bar(w - 118, 18, w - 66, 110, 1.0)  # locking collar
    bar(60, 22, 92, 106, 0.95)
    slot = Image.new("L", (w * 4, h * 4))  # the slot the bolt handle runs in, with a worn lower lip
    ImageDraw.Draw(slot).rounded_rectangle((150 * 4, 55 * 4, 330 * 4, 71 * 4), radius=8 * 4, fill=255)
    slot = np.asarray(slot.resize((w, h), Image.Resampling.BOX)).astype(np.float32)[:, :, None] / 255
    out[:, :, :3] *= 1 + 0.8 * np.clip(np.roll(slot, 3, axis=0) - slot, 0, 1)
    out[:, :, :3] *= 1 - 0.86 * slot
    edge = np.minimum(np.arange(w), w - 1 - np.arange(w))
    out[:, :, :3] *= np.clip(0.4 + edge / 40, 0, 1)[None, :, None]
    out[:, :, 3] = np.asarray(Image.fromarray(out[:, :, 3].astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6)))
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA")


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
    whole = source(name if name in gun["parts"] else "")
    if slot == "muzzle":
        whole = without_tube(name, whole)
        rects = [[MUZZLE_X, 0, whole.width, 300]]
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
    if slot == "stock":  # the last columns hold slivers of the receiver: only what the stock itself reaches stays
        pixels = np.asarray(kept).copy()
        pixels[:, STOCK_END:, 3] = np.minimum(pixels[:, STOCK_END:, 3], pixels[:, STOCK_END - 1:STOCK_END, 3])
        pixels[190:214, 390:, 3] = 0
        reach = np.where(pixels[:190, 380, 3] > 20)[0]  # the joint ends in a dark rim, like every other outline of the gun
        end = np.where(pixels[reach.mean().astype(int), :, 3] > 20)[0].max() + 1
        pixels[reach.min():reach.max() + 1, end - 5:end, :3] = (9, 9, 10)
        kept = Image.fromarray(pixels, "RGBA")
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
        if look == "shotgun":  # its own muzzle, with the clamp, is a part like the others; under it the tube is bare
            plain = np.asarray(source("spread_choke").crop((0, 0, *picture.size))).astype(np.float32)
            weight = np.clip(np.minimum(np.arange(SEAM[1] - SEAM[0]), SEAM[1] - SEAM[0] - np.arange(SEAM[1] - SEAM[0])) / 14, 0, 1)[None, :, None]
            joint, clean = plain[:, SEAM[0]:SEAM[1]], plain[:, SEAM[1]:2 * SEAM[1] - SEAM[0]]
            plain[:, SEAM[0]:SEAM[1]] = joint * (1 - weight) + clean * weight
            ramp = np.clip((np.arange(picture.width) - 1640) / (MUZZLE_X - 1640), 0, 1)[None, :, None] * (np.arange(picture.height) > TUBE_TOP + 3)[:, None, None]
            picture = Image.fromarray((np.asarray(picture) * (1 - ramp) + plain * ramp).round().astype(np.uint8), "RGBA")
            picture.paste((0, 0, 0, 0), (MUZZLE_X, 141, picture.width, TUBE_TOP + 4))
        picture.save(OUT / f"{look}.png", optimize=True)
        print(look, picture.size)
    (OUT / "parts").mkdir(exist_ok=True)
    for name in PARTS:
        part(name).save(OUT / f"parts/{name}.png", optimize=True)
    for slot in SEATS:
        seat(slot).save(OUT / f"parts/shotgun_{slot}_seat.png", optimize=True)
    action_seat().save(OUT / "parts/shotgun_action_seat.png", optimize=True)


if __name__ == "__main__":
    main()
