"""Check the free-asset pipeline (NE-57): size budget and licence coverage.

Usage: python tools/assets/check_assets.py

Fails (exit 1) when
  - art/environment grows past TOTAL_LIMIT_MB or a single file passes FILE_LIMIT_MB,
  - a pipeline entry uses a source asset that has no licence record (or a non-CC0 one) in assets_src/LICENSES.json,
    unless the source is art another pipeline entry generated locally (its prompt and seed are on record),
  - assets_src/pipeline/grade_master.json (the one place that retunes all art, NE-66) is invalid,
  - a prop in data/environment (shared or scene pack) has no normal map, or claims a glow layer that is missing.
Prints the largest files so the next thing to shrink is obvious.
"""
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import grade as grade_lib  # noqa: E402
import texture_import  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "art" / "environment"
PIPELINE = ROOT / "assets_src" / "pipeline"
LICENSES = ROOT / "assets_src" / "LICENSES.json"
TOTAL_LIMIT_MB = 60.0       # the shared library (everything except the scene packs)
SCENE_LIMIT_MB = 175.0     # per-scene packs on disk (a level only loads its own): art/environment/scene_props and art/environment/scenes (BG-11); 160 until the exits got their own pictures (BG-165)
WALL_LIMIT_MB = 400.0      # whole walls repainted as one picture, per level (BG-156): art/environment/walls
FILE_LIMIT_MB = 1.5
ALLOWED = {"CC0-1.0"}


def pipeline_sources() -> list[tuple[str, str]]:
    found = []
    for path in sorted(PIPELINE.glob("*.json")):
        data = json.loads(path.read_text(encoding="utf-8"))
        for key, entries in data.items():
            if not isinstance(entries, list):
                continue
            for e in entries:
                # Other pipeline files also contain scalar metadata arrays
                # (canvas dimensions, placement IDs, import glob patterns).
                if not isinstance(e, dict):
                    continue
                for field in ("source", "model"):
                    if field in e:
                        found.append((f"{path.name}:{e.get('id', '?')}", e[field]))
    return found


def generated_outputs() -> set[str]:
    """Art a pipeline generated locally (prompt and seed on record); a derived pipeline may use it as its source."""
    found = set()
    for path in sorted(PIPELINE.glob("*.json")):
        for entries in json.loads(path.read_text(encoding="utf-8")).values():
            if isinstance(entries, list):
                found.update(e["out"] for e in entries if isinstance(e, dict) and "out" in e and "prompt" in e and "seed" in e)
    return found


def prop_light_problems() -> list[str]:
    """Props without a normal map render as flat, unlit planes; a glow flag without the glow file is a broken emissive layer."""
    problems = []
    for path in sorted((ROOT / "data" / "environment").glob("props/*.tres")) + sorted((ROOT / "data" / "environment").glob("scene_props/*/*.tres")):
        text = path.read_text(encoding="utf-8")
        m = re.search(r'texture = "res://([^"]+)"', text)
        if not m:
            continue
        texture = ROOT / m.group(1)
        where = path.relative_to(ROOT).as_posix()
        # Same companion rule as the game (RigLibrary.companion_normal_path): "<name>_n" with the texture's own extension,
        # so an AtlasTexture .tres pairs with an "_n.tres" atlas over the normal sheet.
        normal = texture.with_name(texture.stem + "_n" + texture.suffix)
        if not normal.exists():
            problems.append(f"{where}: no normal map ({normal.name})")
        glow = texture.with_name(texture.stem + "_glow" + texture.suffix)
        if "has_glow = true" in text and not glow.exists():
            problems.append(f"{where}: has_glow but {glow.name} is missing")
    return problems


def main() -> int:
    problems = []
    if texture_import.apply_policy(check=True):
        problems.append("environment import policy is stale (run tools/assets/texture_import.py before Godot import)")
    master_path = grade_lib.MASTER_PATH
    try:
        problems += [f"grade_master.json: {p}" for p in grade_lib.validate(json.loads(master_path.read_text(encoding="utf-8")))]
    except (OSError, ValueError) as err:
        problems.append(f"grade_master.json: cannot read {master_path.as_posix()}: {err}")
    problems += prop_light_problems()
    files = [(p, p.stat().st_size) for p in ART.rglob("*") if p.is_file() and p.suffix in (".png", ".webp", ".jpg")]
    is_scene = lambda p: p.relative_to(ART).parts[0] in ("scene_props", "scenes")  # noqa: E731
    is_wall = lambda p: p.relative_to(ART).parts[0] == "walls"  # noqa: E731
    shared = [(p, s) for p, s in files if not is_scene(p) and not is_wall(p)]
    wall_total = sum(s for p, s in files if is_wall(p)) / 1048576
    scene = [(p, s) for p, s in files if is_scene(p)]
    total = sum(s for _, s in shared) / 1048576
    scene_total = sum(s for _, s in scene) / 1048576
    print(f"art/environment (shared): {len(shared)} images, {total:.1f} MB (limit {TOTAL_LIMIT_MB} MB)")
    print(f"art/environment (scene packs): {len(scene)} images, {scene_total:.1f} MB (limit {SCENE_LIMIT_MB} MB)")
    print(f"art/environment (repainted walls): {wall_total:.1f} MB (limit {WALL_LIMIT_MB} MB)")
    if wall_total > WALL_LIMIT_MB:
        problems.append(f"repainted walls total {wall_total:.1f} MB exceeds {WALL_LIMIT_MB} MB")
    if total > TOTAL_LIMIT_MB:
        problems.append(f"shared total {total:.1f} MB exceeds {TOTAL_LIMIT_MB} MB")
    if scene_total > SCENE_LIMIT_MB:
        problems.append(f"scene packs total {scene_total:.1f} MB exceeds {SCENE_LIMIT_MB} MB")
    for p, s in sorted(files, key=lambda t: -t[1])[:8]:
        print(f"  {s / 1048576:5.2f} MB  {p.relative_to(ROOT).as_posix()}")
    for p, s in files:
        if s / 1048576 > FILE_LIMIT_MB:
            problems.append(f"{p.relative_to(ROOT).as_posix()} is {s / 1048576:.2f} MB (limit {FILE_LIMIT_MB} MB)")
    licenses = json.loads(LICENSES.read_text(encoding="utf-8")) if LICENSES.exists() else {}
    generated = generated_outputs()
    for where, source in pipeline_sources():
        if source in generated:
            continue
        record = licenses.get(source)
        if record is None:
            problems.append(f"{where}: source '{source}' has no licence record (run fetch_assets.py)")
        elif record.get("license") not in ALLOWED:
            problems.append(f"{where}: source '{source}' is {record.get('license')}, only {sorted(ALLOWED)} allowed")
    for p in problems:
        print("FAIL ", p, file=sys.stderr)
    print("OK" if not problems else f"{len(problems)} problem(s)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
