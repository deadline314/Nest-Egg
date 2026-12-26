"""Record the opaque bottom edge of each scenery sprite as normalized contact spans.

Run after changing environment props. Reads one image at a time; changes no art.
`--check` writes nothing and lists the props whose recorded footprint no longer matches their picture.
"""
import argparse
import json
import re
import sys
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
# How much of the bottom counts as standing on the floor, in world pixels. Drawn furniture has some depth:
# its far legs end a little higher than the near ones. One pixel only caught the lowest corner, so the shadow
# lay under that corner alone. Two pixels already joined the feet of an air conditioner and of a cupboard; the far side of a whole
# hut or water tower ends higher, so tall things get a share of their height instead.
FOOT, FOOT_SHARE = 1.75, 0.025

def write(target, data, **options):
    target.write_text(json.dumps(data, indent=2, **options) + "\n", encoding="utf-8", newline="\n")

def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="write nothing; exit 1 when a record is out of date")
    check = parser.parse_args().check
    contacts = {}
    for resource in sorted((ROOT / "data/environment").rglob("*.tres")):
        text = resource.read_text(encoding="utf-8")
        ident = re.search(r'^id = &"([^"]+)"', text, re.M)
        texture = re.search(r'^texture = "res://([^"]+\.png)"', text, re.M)
        size = re.search(r'^size = Vector2\([^,]+, ([^)]+)\)', text, re.M)
        if not (ident and texture and size):
            continue
        with Image.open(ROOT / texture[1]) as image:
            alpha = image.convert("RGBA").getchannel("A")
            bounds = alpha.getbbox()
            if bounds is None:
                raise ValueError(f"Empty scenery image: {texture[1]}")
            band = max(1, round(image.height * max(FOOT / float(size[1]), FOOT_SHARE)))
            solid = alpha.point(lambda value: 255 if value >= 128 else 0).getbbox() or bounds  # without a soft shadow painted under it
            strip = alpha.crop((0, solid[3] - band, image.width, solid[3]))
            pixels = strip.load()
            spans = []
            start = None
            for x in range(image.width + 1):
                opaque = x < image.width and any(pixels[x, y] >= 128 for y in range(band))
                if opaque and start is None:
                    start = x
                elif not opaque and start is not None:
                    if x - start > 2:
                        spans.append([round(start / image.width, 5), round(x / image.width, 5)])
                    start = None
            contacts[ident[1]] = {"spans": spans or [[0, 1]], "bottom_margin": round((image.height - bounds[3]) / image.height, 8),
                                 "bounds": [round(bounds[0]/image.width, 8), round(bounds[1]/image.height, 8), round(bounds[2]/image.width, 8), round(bounds[3]/image.height, 8)]}
    target = ROOT / "data/environment/scenery_contacts.json"
    if check:
        recorded = json.loads(target.read_text(encoding="utf-8"))
        stale = sorted(k for k in contacts.keys() | recorded.keys() if contacts.get(k) != recorded.get(k))
        print(f"{len(contacts)} scenery footprints, {len(stale)} out of date" + "".join(f"\n  {k}" for k in stale) + ("\nRun: python tools/assets/scenery_contacts.py" if stale else ""))
        sys.exit(1 if stale else 0)
    write(target, contacts, ensure_ascii=False)
    print(f"Recorded {len(contacts)} scenery footprints")
    walls = {}
    for texture in sorted((ROOT / "art/environment/facades").glob("*.png")):
        if "_glow" in texture.stem or texture.stem.endswith("_n"):
            continue
        with Image.open(texture) as image:
            alpha = image.convert("RGBA").getchannel("A")
            pixels = alpha.load()
            top = image.height
            # Roof ornaments and triangular gables do not constitute a full wall surface.
            for y in range(image.height - 1, -1, -1):
                if not all(pixels[x, y] >= 128 for x in range(image.width)):
                    break
                top = y
            walls["res://" + texture.relative_to(ROOT).as_posix()] = top / image.height
    target = ROOT / "data/environment/facade_wall_support.json"
    write(target, walls)
    print(f"Recorded {len(walls)} facade opaque wall surfaces")

if __name__ == "__main__":
    main()
