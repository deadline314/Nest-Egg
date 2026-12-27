"""Reads the keyed pictures of the muzzle_gap scenario: how many world pixels lie between the end of the barrel and the root of the flame.
Below zero: the flame starts that far inside the barrel. The dark rim of the muzzle counts as gun, so a flame that only touches it (0) still looks loose; it has to start inside.
  python tools/muzzle_gap.py <folder> <log with the GAP lines> [most allowed, world pixels]
Prints one line per gun and fails when a gap is wider than allowed."""
import re
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np
from PIL import Image

BAND = 1.5  # world pixels above and below the bore that count


def gap(picture: Path, x: float, y: float, angle: float, scale: float) -> float:
    a = np.asarray(Image.open(picture).convert("RGB")).astype(int)
    yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]]
    along = (xx + 0.5 - x) * np.cos(angle) + (yy + 0.5 - y) * np.sin(angle)
    across = -(xx + 0.5 - x) * np.sin(angle) + (yy + 0.5 - y) * np.cos(angle)
    near = abs(across) <= BAND * scale
    gun = near & (a[..., 1] < 60) & (a[..., 2] > 200)  # magenta is bright metal, blue its dark outline: both are the gun
    fire = near & ~gun & (a.max(2) > 140) & (along > -6 * scale)
    if not fire.any():
        return float("nan")
    end = along[gun].max() if gun.any() else 0.0
    return (along[fire].min() - end - 1) / scale


def main() -> int:
    folder, most = Path(sys.argv[1]), float(sys.argv[3]) if len(sys.argv) > 3 else 1.0
    found = defaultdict(list)
    for line in Path(sys.argv[2]).read_text(encoding="utf-8", errors="replace").splitlines():
        got = re.match(r"GAP (\S+)_(\d)_(\d)_key (\S+) (\S+) (\S+) (\S+)", line)
        if got:
            name, shot, frame = got.groups()[:3]
            found[name].append((shot, frame, gap(folder / f"{name}_{shot}_{frame}_key.png", *map(float, got.groups()[3:]))))
    bad = 0
    for name, rows in found.items():
        seen = [g for *_, g in rows if g == g]
        worst = max(seen, default=float("nan"))
        bad += not worst <= most
        print(f"{name:24s} worst {worst:5.2f}   " + "  ".join(f"{s}.{f}:{g:.2f}" for s, f, g in rows))
    print(f"MUZZLE_GAP guns={len(found)} bad={bad}")
    return 1 if bad or not found else 0


if __name__ == "__main__":
    sys.exit(main())
