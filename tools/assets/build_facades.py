"""Paint the building facade modules in cel style and patch the facade data (BG-2; replaces the NE-57 / NE-59 model renders).

Usage: python tools/assets/build_facades.py [--only ID ...]

Reads assets_src/pipeline/facades.json and paints every module with cel_facade.py / decor.py (flat colours, ink lines,
hard two-tone shadows, chamfered octagon windows; no external art needed). A module is one of
  ground: storefront / garage / door (64 x 40 logical px)   body: standard floor (64 x 32)   cap: roof edge with clutter (64 x 8)
and is written as art/environment/facades/<id>_g<i>|_b<i>|_cap<i>.png with _n.png (normals, from the painted heights) and _glow.png
(window light, LEDs, beacons) at texture_scale pixels per logical px (normals and glow at map_scale when the facade or
variant sets it). Then data/environment/facades/<id>.tres gets its ground /
body / cap arrays rewritten, so the number of variants is whatever the JSON lists.

facades.json, per facade:
  id, light_chance, light_colors, pal {...}      palette (hex); keys in cel_facade.DEFAULT_PAL; "tones" is a list of wall tones
  wall {"kind": plaster|brick|corrugated|slab|panel|curtain, ...painter parameters}
  window {cols, rows, w, h, y, chamfer, panes [c, r], frame, sill, grill, blind, glare, row_gap, margin}   defaults for every body module
  decor  {pipe, pipe_x [logical px], ac, balcony, led, traces, camera...}        chances / counts, can also be set per variant
  body / ground / cap  lists of variant dicts; each is deep-merged over the facade defaults (window, wall, decor) and so
                       can change the layout. ground variants hold "items": [{"t": shutter|door|shop|vent, "cx", "w", "h", ...}]
                       cap variants hold {"kind": parapet|saw|pediment|stepped, "clutter": ["antenna", "vent", "dish", "tank", "mast"]}
Arranged by hand instead of by chance (BG-114, one building = one kind of window): window "lit" lists the lit windows (may be empty),
decor "ac_at" the windows with an air conditioner, decor "pipe_at" the downpipe in logical px.
Life-size facades (BG-124, buildings that stand on the player's ground line): "heights" {ground, body, cap} in logical px, every floor
lists its "items" one by one (place_items; damage with a cause: wear.py), "span" paints a variant over several modules so a shop front can be wider than one.
Otherwise every body module has at least one lit window (the data promises a glow layer). Fixed random seed per module name, so a
rebuild gives the same picture. Lit windows are lit as a whole in a colour from light_colors scaled by light_gain (big bright
windows next to the player flatten dark-scene readability).
"""
import argparse
import copy
import json
import random
import re
import sys
import zlib
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import cel_facade as cf  # noqa: E402
import decor  # noqa: E402
import grade as grade_lib  # noqa: E402
import street_front as sf  # noqa: E402
import wear  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
PIPELINE = ROOT / "assets_src" / "pipeline" / "facades.json"
OUT = ROOT / "art" / "environment" / "facades"
DATA = ROOT / "data" / "environment" / "facades"
MODULE_W = 64.0
HEIGHTS = {"ground": 40.0, "body": 32.0, "cap": 8.0}
SUFFIX = {"ground": "g", "body": "b", "cap": "cap"}
PLINTH = 3.0


def size_of(e: dict, kind: str, v: dict) -> tuple[float, float]:
    """Canvas of one variant in logical px. "heights" overrides the module heights of a facade, "span" paints several modules in one go."""
    return MODULE_W * int(v.get("span", 1)), float((e.get("heights") or {}).get(kind, HEIGHTS[kind]))


def deep_merge(base: dict, over: dict) -> dict:
    out = copy.deepcopy(base)
    for k, v in over.items():
        out[k] = deep_merge(out[k], v) if isinstance(v, dict) and isinstance(out.get(k), dict) else copy.deepcopy(v)
    return out


def chance(rng: random.Random, value) -> bool:
    """decor entries are booleans or probabilities."""
    if value is True:
        return True
    return bool(value) and rng.random() < float(value)


def paint_decor(c: cf.Canvas, p: dict, rng: random.Random, d: dict, colors: list, lit_boxes: list, boxes: list) -> None:
    u, W, H = c.u, c.w, c.h
    for i in d.get("ac_at", []):  # arranged by hand: the same windows on every floor
        decor.ac_unit(c, p, (boxes[i][0] + boxes[i][2]) / 2 - 3.5 * u, boxes[i][3] + 3.4 * u)
    if "pipe_at" in d:  # arranged by hand: one downpipe at the same place on every floor of the building
        decor.pipe_run(c, p, float(d["pipe_at"]) * u)
    for b in boxes:  # things hung under windows
        if chance(rng, d.get("balcony", 0)) and b[3] + 1.0 * u + 3.0 * u < H - 2.6 * u:
            decor.balcony(c, p, b[0] - 0.8 * u, b[2] + 0.8 * u, b[3] + 2.4 * u)
        elif chance(rng, d.get("ac", 0)) and b[3] + 3.4 * u + 4.5 * u < H - 2.4 * u:
            decor.ac_unit(c, p, (b[0] + b[2]) / 2 - 3.5 * u, b[3] + 3.4 * u)
    if chance(rng, d.get("pipe", 0)):  # one pipe per module, in a gap between windows or at the module edge
        spots = [1.2 * u, W - 3.4 * u] + [(a[2] + b[0]) / 2 - 1.1 * u for a, b in zip(boxes, boxes[1:]) if b[0] > a[2]]
        rng.shuffle(spots)
        for x in spots:
            if c.is_free(x - 0.6 * u, 0, x + 3.0 * u, H):
                decor.pipe_run(c, p, x)
                break
    if d.get("traces"):
        decor.circuit_traces(c, p, rng, colors, int(d["traces"]))
    if chance(rng, d.get("led", 0)):
        decor.led_row(c, p, rng, colors)
    if chance(rng, d.get("camera", 0)):
        decor.wall_camera(c, p, rng.uniform(0.1, 0.8) * W, rng.uniform(0.08, 0.2) * H)
    if chance(rng, d.get("lamp", 0)):
        decor.emergency_lamp(c, p, rng.uniform(0.1, 0.8) * W, rng.uniform(0.1, 0.25) * H)


def build_body(e: dict, v: dict, name: str, k: int):
    rng = random.Random(zlib.crc32(name.encode()))
    p = cf.pal_of(e)
    w_u, h_u = size_of(e, "body", v)
    c = cf.Canvas(int(w_u * k), int(h_u * k), k, p["ink"], rng)
    cf.paint_wall(c, p, v["wall"])
    if "items" in v:  # life-size windows placed one by one
        cf.floor_edges(c, p)
        place_items(e, p, c, v, rng, c.h)
        return c
    spec = v["window"]
    boxes, lit = cf.window_grid(c, p, spec, rng, e["light_colors"], float(e["light_chance"]), float(e["light_gain"]), float(spec.get("y", 0.44)))
    cf.floor_edges(c, p)
    paint_decor(c, p, rng, v.get("decor", {}), e["light_colors"], lit, boxes)
    return c


def place_items(e: dict, p: dict, c: cf.Canvas, v: dict, rng: random.Random, ground: float) -> None:
    """Life-size things (street_front.py): {"t", "cx" or "x" / "y" in logical px, sizes}. Heights are counted from the foot of the module."""
    k, gain = c.u, float(e["light_gain"])

    def glow(scale: float) -> tuple:  # one building, one colour of window light: only the brightness differs a little
        return tuple(int(255 * min(1.0, ch * gain * scale * level)) for ch in e["light_colors"][0])

    for it in v["items"]:
        t = it["t"]
        level = rng.uniform(0.85, 1.0)
        lit = glow(float(it.get("gain", 1.0))) if it.get("lit") else None
        cx, w, h = float(it.get("cx", 0)) * k, float(it.get("w", 0)), float(it.get("h", 0))
        x, y = float(it.get("x", 0)) * k, ground - float(it.get("y", 0)) * k
        cloth = cf.hexc(it["cloth"]) if it.get("cloth") else None
        if t == "door":
            sf.door(c, p, cx, w, h, ground, lit, glow(1.6) if it.get("lamp") else None, int(it.get("hinge", -1)))
        elif t == "shop":
            sf.shop(c, p, rng, cx, w, h, float(it["sill"]), ground, lit, cloth, bool(it.get("bars")), bool(it.get("shut")))
        elif t == "window":
            sf.window(c, p, rng, cx, w, h, y, lit, it.get("inside", "curtain"), bool(it.get("bars")))
        elif t == "shutter":
            sf.shutter(c, p, cx, w, h, ground, rng)
        elif t == "counter":
            sf.counter(c, p, rng, cx, w, h, float(it["sill"]), ground, lit, cloth)
        elif t == "slider":
            sf.slider(c, p, cx, w, h, ground, rng)
        elif t == "pen":
            sf.pen(c, p, cx, w, h, ground, lit)
        elif t == "passage":
            sf.passage(c, p, cx, w, h, ground, lit, bool(it.get("gate")))
        elif t == "strip":
            sf.strip_windows(c, p, cx - w * k / 2, cx + w * k / 2, y, h, lit)
        elif t == "cage":
            sf.cage(c, p, cx, w, y, h, [cf.hexc(tone) for tone in it.get("laundry", [])], rng)
        elif t == "condenser":
            sf.condenser(c, p, x, y)
        elif t == "awning":
            sf.awning(c, p, cx - w * k / 2, cx + w * k / 2, y, float(it.get("depth", 10)), cloth)
        elif t == "ac":
            decor.ac_unit(c, p, x, y, w or 24.0, h or 15.0)
        elif t == "pipe":
            decor.pipe_run(c, p, x, width=w or 3.2)
        elif t == "meter":
            sf.meter(c, p, x, y)
        elif t == "mailbox":
            sf.mailbox(c, p, x, y)
        elif t == "vent":
            sf.vent(c, p, x, y, w, h)
        elif t == "lamp":
            sf.wall_lamp(c, p, x, y, glow(1.6))
        elif not wear.paint(c, p, rng, it, ground, lit):
            raise KeyError(f"unknown item '{t}'")


def build_ground(e: dict, v: dict, name: str, k: int):
    rng = random.Random(zlib.crc32(name.encode()))
    p = cf.pal_of(e)
    w_u, h_u = size_of(e, "ground", v)
    c = cf.Canvas(int(w_u * k), int(h_u * k), k, p["ink"], rng)
    cf.paint_wall(c, p, v["wall"])
    cf.floor_edges(c, p, top_shadow=True, bottom_ledge=False)
    H = c.h
    bottom = H - PLINTH * k
    if "heights" in e:  # life-size street front: people walk right up to it, so things stand on the pavement
        cf.plinth(c, p, bottom)
        place_items(e, p, c, v, rng, H)
        return c
    colors, gain = e["light_colors"], float(e["light_gain"])

    def color(scale: float = 1.0):
        return cf.lit_color(rng, colors, gain * scale)

    for it in v.get("items", []):
        t, cx, w = it["t"], float(it["cx"]) * k, float(it["w"]) * k
        h = float(it.get("h", 22)) * k
        g = float(it.get("gain", 0.7))  # big ground-floor lights are dimmer than a floor of small windows
        lit = color(g) if rng.random() < float(it.get("lit", e["light_chance"])) else None
        if t == "shutter":
            lamp = color(1.0) if it.get("lamp") else None
            cf.shutter(c, p, cx, w, bottom - h, bottom, bool(it.get("hazard")), lamp)
        elif t == "door":
            cf.door(c, p, cx, w, bottom - h, bottom, lit, color(1.0) if it.get("sign") else None)
        elif t == "shop":
            awning = cf.hexc(it["awning"]) if it.get("awning") else None
            cf.shop_window(c, p, cx, w, bottom - h, bottom - float(it.get("sill", 3.0)) * k, lit or color(g), rng, awning)
        elif t == "vent":
            cf.vent_grate(c, p, cx, w, bottom - h, bottom - float(it.get("sill", 4.0)) * k)
        elif t == "window":
            spec = deep_merge(e["window"], it.get("window", {}))
            spec.update({k2: it[k2] for k2 in ("w", "h", "panes", "chamfer") if k2 in it})
            y0 = bottom - h - float(it.get("sill", 7.0)) * k
            cf.window(c, p, (cx - w / 2, y0, cx + w / 2, y0 + h), spec, lit, rng)
        else:
            raise KeyError(f"{name}: unknown ground item '{t}'")
    cf.plinth(c, p, bottom)
    d = v.get("decor", {})
    if chance(rng, d.get("hazard", 0)):
        decor.hazard_band(c, p, bottom + 0.9 * k, H - 0.5 * k)
    paint_decor(c, p, rng, {kk: vv for kk, vv in d.items() if kk != "ac" and kk != "balcony"}, colors, [], [])
    return c


def build_cap(e: dict, v: dict, name: str, k: int):
    rng = random.Random(zlib.crc32(name.encode()))
    p = cf.pal_of(e)
    w_u, h_u = size_of(e, "cap", v)
    c = cf.Canvas(int(w_u * k), int(h_u * k), k, p["ink"], rng, transparent=True)
    sf.cap(c, p, v, rng) if "heights" in e else cf.cap_module(c, p, v, rng)
    for it in v.get("items", []):  # damage to the roof edge (wear.py), drawn over it
        wear.paint(c, p, rng, it, c.h)
    return c


BUILDERS = {"body": build_body, "ground": build_ground, "cap": build_cap}


def variant_spec(e: dict, kind: str, v: dict) -> dict:
    base = {"wall": e.get("wall", {}), "window": e.get("window", {}), "decor": (e.get("decor") or {}).get(kind, {})}
    return deep_merge(base, v)


def write_module(e: dict, kind: str, i: int, first: int) -> list[str]:
    """Paint variant i and write it as one module per 64 logical px, numbered from `first`."""
    k = int(e["texture_scale"])
    v = variant_spec(e, kind, e[kind][i])
    span = int(v.get("span", 1))
    names = [f"{e['id']}_{SUFFIX[kind]}{first + j}" for j in range(span)]
    # "seed": another variant's first module name, to paint the same picture (same stains and details) with different light.
    c = BUILDERS[kind](e, v, str(v.get("seed", names[0])), k)
    images = list(c.finish(float(e.get("normal_strength", 4.0)), max(0.8, k * 0.2)))
    images[0] = grade_lib.grade_image(images[0], "facade")
    if kind == "body" and "lit" not in v["window"] and "items" not in v and not images[2].getbbox():
        raise ValueError(f"{names[0]}: no lit window")
    OUT.mkdir(parents=True, exist_ok=True)
    width = int(MODULE_W * k)
    maps = float(v.get("map_scale", e.get("map_scale", k)))
    for j, name in enumerate(names):
        color, normal, glow = (im.crop((j * width, 0, (j + 1) * width, im.height)) for im in images)
        if maps != k:  # 法線與窗光是柔和的光，用較低的解析度就夠（BG-124 顯示記憶體）
            size = (round(color.width * maps / k), round(color.height * maps / k))
            normal, glow = normal.resize(size, Image.BOX), glow.resize(size, Image.BOX)
        color.save(OUT / f"{name}.png", optimize=True)
        normal.save(OUT / f"{name}_n.png", optimize=True)
        glow_path = OUT / f"{name}_glow.png"
        if glow.getbbox():
            glow.save(glow_path, optimize=True)
        else:
            drop(glow_path)
    return names


def drop(path: Path) -> None:
    """Delete a picture and its import record: with the record left behind the game still finds the old picture (a light with no lamp)."""
    path.unlink(missing_ok=True)
    path.with_name(path.name + ".import").unlink(missing_ok=True)


def write_kind(e: dict, kind: str) -> list[str]:
    names: list[str] = []
    for i in range(len(e[kind])):
        names += write_module(e, kind, i, len(names))
    return names


def remove_stale(e: dict, counts: dict[str, int]) -> None:
    """Delete variants of this facade that the JSON no longer lists."""
    for kind, n in counts.items():
        for path in OUT.glob(f"{e['id']}_{SUFFIX[kind]}[0-9]*.png"):
            m = re.fullmatch(rf"{re.escape(e['id'])}_{SUFFIX[kind]}(\d+)(_n|_glow)?\.png", path.name)
            if m and int(m.group(1)) >= n:
                drop(path)


LAMP_DROP = 32  # the shade throws a wall lamp's light down: its pool sits this far below the bulb, over the step and not the wall around it ...
LAMP_REACH = 1.0  # ... and no wider than the door, so the siding next to it stays quiet


def light_table(e: dict, ground: list[str]) -> str:
    """Ground-floor things that shine on the street (PART_STANDARD 4): "module file name": [x, height, strength] in logical px from the module's foot."""
    rows, first = [], 0
    for v in e["ground"]:
        for it in v.get("items", []):
            x, y, strength = 0.0, 0.0, 0.0
            if it["t"] in ("shop", "counter") and it.get("lit"):
                x, y, strength = it["cx"], it["sill"] + it["h"] * 0.5, it["w"] / 64.0
            elif it["t"] == "passage" and it.get("lit"):
                x, y, strength = it["cx"], it["h"] * 0.3, it["w"] / 64.0
            elif it["t"] == "lamp":
                x, y, strength = it["x"], it["y"] - LAMP_DROP, LAMP_REACH
            elif it["t"] == "door" and it.get("lamp"):
                x, y, strength = it["cx"], it["h"] + 6 - LAMP_DROP, LAMP_REACH
            if strength > 0.0 and "heights" in e:
                rows.append(f'"{ground[first + int(x // MODULE_W)]}": Vector3({x % MODULE_W:g}, {y:g}, {strength:g})')
        first += int(v.get("span", 1))
    color = ", ".join(f"{c:g}" for c in e["light_colors"][0])
    return "{%s}\nlight_color = Color(%s, 1)" % (", ".join(rows), color) if rows else ""


def barred_table(e: dict, ground: list[str]) -> str:
    """Doors nobody can open (BG-165), so the level check can tell when a real exit ends up in front of one: "module file name": [x, width]."""
    rows, first = [], 0
    for v in e["ground"]:
        items = v.get("items", [])
        if any(it["t"] in ("boards", "lockbar") for it in items):
            rows += [f'"{ground[first + int(it["cx"] // MODULE_W)]}": Vector2({it["cx"] % MODULE_W:g}, {it["w"]:g})' for it in items if it["t"] == "door"]
        first += int(v.get("span", 1))
    return "{%s}" % ", ".join(rows) if rows else ""


def set_field(text: str, name: str, value: str) -> str:
    """Write one `name = value` line of the resource (empty value removes it)."""
    text = re.sub(rf"^{name} = .*\n(light_color = .*\n)?", "", text, flags=re.M) if name == "lights" else re.sub(rf"^{name} = .*\n", "", text, flags=re.M)
    return text.rstrip("\n") + "\n" + (f"{name} = {value}\n" if value else "")


def patch_tres(e: dict, names: dict[str, list[str]]) -> None:
    path = DATA / f"{e['id']}.tres"
    raw = path.read_bytes().decode("utf-8")
    eol = "\r\n" if "\r\n" in raw else "\n"  # keep the file's own line ending
    text = raw.replace("\r\n", "\n")
    for kind in ("ground", "body", "cap"):
        paths = ", ".join(f'"res://art/environment/facades/{n}.png"' for n in names[kind])
        text = re.sub(rf"^{kind} = PackedStringArray\(.*\)$", lambda m, k=kind, v=paths: f"{k} = PackedStringArray({v})", text, flags=re.M)
    if "heights" in e:
        for kind, value in e["heights"].items():
            text = set_field(text, f"{kind}_height", f"{float(value)}")
    if "below" in e:  # which body modules go under the street (no windows down there)
        text = set_field(text, "below", "PackedStringArray(%s)" % ", ".join(f'"res://art/environment/facades/{names["body"][i]}.png"' for i in e["below"]))
    text = set_field(text, "lights", light_table(e, names["ground"]))
    text = set_field(text, "barred", barred_table(e, names["ground"]))
    path.write_bytes(text.replace("\n", eol).encode("utf-8"))


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", nargs="*", default=[])
    args = ap.parse_args()
    cfg = json.loads(PIPELINE.read_text(encoding="utf-8"))
    failed = 0
    for spec in cfg["facades"]:
        if args.only and spec["id"] not in args.only:
            continue
        e = {**cfg["defaults"], **spec}
        try:
            if not (DATA / f"{e['id']}.tres").exists():
                raise FileNotFoundError(f"{e['id']}.tres not found")
            names = {kind: write_kind(e, kind) for kind in ("ground", "body", "cap")}
            remove_stale(e, {kind: len(names[kind]) for kind in names})
            patch_tres(e, names)
            print(f"ok    {e['id']:14} ground {len(names['ground'])} body {len(names['body'])} cap {len(names['cap'])}  [{e['wall']['kind']}]")
        except Exception as ex:  # one bad facade must not block the rest
            failed += 1
            print(f"FAIL  {spec.get('id')}: {ex!r}", file=sys.stderr)
    return 1 if failed else 0


if __name__ == "__main__":
    from texture_import import finish_pipeline
    sys.exit(finish_pipeline(main()))
