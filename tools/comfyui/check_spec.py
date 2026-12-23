"""Check a character recipe and spec before any slow step runs; every problem is reported with its exact place.

    python tools/comfyui/check_spec.py --recipe tools/comfyui/recipes/trooper.json [--joints]

--joints also requires every joint and the scale numbers to be filled (the parts / textures steps need them).
Exit code 1 when there is at least one error; warnings never fail.
"""
import argparse
import json
import math
import sys
from pathlib import Path

MODES = {"bone", "upright", "hand"}
REQUIRED_TOP = ["id", "display_name", "scale", "tex_px_per_wp", "joints", "groups", "parts", "bones", "weapon_anchor"]
REQUIRED_BONES = ["hip", "chest", "neck", "head", "arm_front_upper", "arm_front_lower", "hand_front",
                  "leg_front_upper", "leg_front_lower", "foot_front"]


def check(recipe: dict, spec: dict, need_joints: bool) -> tuple[list[str], list[str]]:
    errors: list[str] = []
    warns: list[str] = []

    def err(where: str, msg: str) -> None:
        errors.append(f"{where}: {msg}")

    for key in ["id", "spec", "rig", "work", "design"]:
        if key not in recipe:
            err(f"recipe.{key}", "missing")
    rebuilds = recipe.get("source_rebuilds", [])
    if not isinstance(rebuilds, list) or any(not isinstance(path, str) for path in rebuilds):
        err("recipe.source_rebuilds", "must be a list of registered source script paths")
    for key in REQUIRED_TOP:
        if key not in spec:
            err(f"spec.{key}", "missing")
    if errors:
        return errors, warns
    if spec["id"] != recipe["id"]:
        err("spec.id", f"is '{spec['id']}' but the recipe id is '{recipe['id']}'")
    if "armor_debris" in spec and type(spec["armor_debris"]) is not bool:
        err("spec.armor_debris", "must be a boolean")
    cap_scale = spec.get("light_cap_scale", 1.0)
    if type(cap_scale) not in (int, float) or not 0.2 <= cap_scale <= 1.0:
        err("spec.light_cap_scale", "must be a number from 0.2 to 1.0")
    if "preserve_source_alpha" in spec and type(spec["preserve_source_alpha"]) is not bool:
        err("spec.preserve_source_alpha", "must be a boolean")
    joints = spec["joints"]
    for name, value in joints.items():
        if value is None:
            if need_joints:
                err(f"spec.joints.{name}", "is empty (run the pose step, or fill it by hand)")
        elif not (isinstance(value, list) and len(value) == 2 and all(isinstance(v, (int, float)) for v in value)):
            err(f"spec.joints.{name}", f"must be [x, y], got {value}")
    if need_joints:
        for key in ["ground_y", "illustration_px_per_wp"]:
            if spec.get(key) is None:
                err(f"spec.{key}", "is empty (run the pose step)")
        if spec["weapon_anchor"].get("reach") is None:
            err("spec.weapon_anchor.reach", "is empty (run the pose step)")
    known_joints = ", ".join(joints)

    def joint(where: str, name: str) -> None:
        if name not in joints:
            err(where, f"unknown joint '{name}' (known: {known_joints})")

    def polygon(where: str, points) -> None:
        if not isinstance(points, list) or len(points) < 3 or any(
            not isinstance(pt, list) or len(pt) != 2 or not all(type(v) in (int, float) and math.isfinite(v) for v in pt) for pt in points
        ):
            err(where, "needs at least three finite [x, y] points on the original image")

    bone_names: list[str] = []
    for i, b in enumerate(spec["bones"]):
        where = f"spec.bones[{i}] ({b.get('name', '?')})"
        name = b.get("name")
        if not name:
            err(where, "has no name")
            continue
        if name in bone_names:
            err(where, "duplicate bone name")
        parent = b.get("parent", "")
        if parent and parent not in bone_names:
            err(where, f"parent '{parent}' must be defined before it")
        for key in ("at", "tip", "from"):
            if key in b and key != "from":
                joint(f"{where}.{key}", b[key])
        parent_tip = any(o.get("name") == parent and "tip" in o for o in spec["bones"])
        if name not in REQUIRED_BONES and "fixed" not in b and "at" not in b and not parent_tip:
            err(where, "a dedicated bone needs \"fixed\": [x, y] (rig px from its parent), \"at\": <joint>, or a parent that has a \"tip\"")
        if "fixed" in b and not (isinstance(b["fixed"], list) and len(b["fixed"]) == 2 and all(isinstance(v, (int, float)) for v in b["fixed"])):
            err(f"{where}.fixed", f"must be [x, y], got {b['fixed']}")
        bone_names.append(name)
    for name in REQUIRED_BONES:
        if name not in bone_names:
            err("spec.bones", f"the rig needs a bone named '{name}'")
    anchor = spec["weapon_anchor"]
    if anchor.get("bone") not in bone_names:
        err("spec.weapon_anchor.bone", f"unknown bone '{anchor.get('bone')}'")
    for key in ("from", "to"):
        joint(f"spec.weapon_anchor.{key}", anchor.get(key, ""))

    stages = {s["name"] for s in spec.get("stages", [])}
    for i, s in enumerate(spec.get("stages", [])):
        if s.get("from") is not None and s["from"] not in stages:
            err(f"spec.stages[{i}].from", f"unknown stage '{s['from']}'")
    for gname, g in spec["groups"].items():
        where = f"spec.groups.{gname}"
        if not g.get("sam") and "points" not in g and not g.get("rest") and "outline" not in g:
            err(f"{where}.sam", "needs at least one SAM text prompt (or points / outline / rest)")
        if "outline" in g:
            polygon(f"{where}.outline", g["outline"])
        c = g.get("complete")
        if c:
            for o in c.get("occluders", []):
                if o not in spec["groups"]:
                    err(f"{where}.complete.occluders", f"unknown group '{o}'")
            if "stage" in c and c["stage"] not in stages:
                err(f"{where}.complete.stage", f"unknown stage '{c['stage']}' (stages: {', '.join(sorted(stages)) or 'none'})")
            if "stage_silhouette" in c and not isinstance(c["stage_silhouette"], bool):
                err(f"{where}.complete.stage_silhouette", "must be a boolean")
    nl_cfg = spec.get("near_leg")
    if nl_cfg is not None:
        if "stage" in nl_cfg and nl_cfg["stage"] not in stages:
            err("spec.near_leg.stage", f"unknown stage '{nl_cfg['stage']}'")
        if "stage_until" in nl_cfg:
            joint("spec.near_leg.stage_until", nl_cfg["stage_until"])
            if "stage" not in nl_cfg:
                err("spec.near_leg.stage_until", "requires a stage")
        if "lower_outline" in nl_cfg:
            polygon("spec.near_leg.lower_outline", nl_cfg["lower_outline"])
            if "stage_until" not in nl_cfg:
                err("spec.near_leg.lower_outline", "requires stage_until")
        if "root_overlap" in nl_cfg and (type(nl_cfg["root_overlap"]) is not int or nl_cfg["root_overlap"] < 0):
            err("spec.near_leg.root_overlap", "must be a nonnegative integer (source pixels)")
        if not nl_cfg.get("pos"):
            err("spec.near_leg.pos", "needs at least one [x, y] point on the near leg")
        for key in ("pos", "neg"):
            for i, pt in enumerate(nl_cfg.get(key, [])):
                if not (isinstance(pt, list) and len(pt) == 2 and all(isinstance(v, (int, float)) for v in pt)):
                    err(f"spec.near_leg.{key}[{i}]", f"must be [x, y], got {pt}")
        for key in ("fill", "exclude"):
            for g in nl_cfg.get(key, []):
                if g not in spec["groups"]:
                    err(f"spec.near_leg.{key}", f"unknown group '{g}'")
    uses_names: list[str] = []
    orders: dict[int, list[str]] = {}
    grip_textures = {u["grip_texture"] for p in spec["parts"].values() for u in p.get("uses", []) if isinstance(u.get("grip_texture"), str)}
    for pname, p in spec["parts"].items():
        where = f"spec.parts.{pname}"
        if "crop_phase" in p:
            from crop_phase import validate_crop_phase
            try:
                density = spec.get("illustration_px_per_wp")
                if type(density) not in (int, float) or not math.isfinite(density) or density <= 0:
                    raise ValueError(f"{where}.crop_phase.k: requires positive illustration_px_per_wp before generation")
                k = spec["tex_px_per_wp"] / density
                scaled = {name: [v * k for v in point] for name, point in joints.items() if isinstance(point, list)}
                source_size = recipe.get("design", {}).get("size")
                if (not isinstance(source_size, list) or len(source_size) != 2 or
                        any(type(v) is not int or v <= 0 for v in source_size)):
                    raise ValueError(f"{where}.crop_phase.size: requires native recipe.design.size before generation")
                validate_crop_phase(p["crop_phase"], p, scaled, k, f"{where}.crop_phase", source_size)
            except (ValueError, TypeError, KeyError) as problem:
                err(where, str(problem))
        if "damage_of" in p:
            if p["damage_of"] not in spec["parts"]:
                err(f"{where}.damage_of", f"unknown part '{p['damage_of']}'")
            continue
        if p.get("group") not in spec["groups"] and not (p.get("group") == "near_leg" and "near_leg" in spec):
            err(f"{where}.group", f"unknown group '{p.get('group')}' (near_leg needs spec.near_leg)")
        if p.get("mode") not in MODES:
            err(f"{where}.mode", f"must be one of {sorted(MODES)}, got '{p.get('mode')}'")
        if "seam" in p and (type(p["seam"]) is not int or p["seam"] < 0):
            err(f"{where}.seam", "must be a nonnegative integer (source pixels)")
        for key in ("from", "to"):
            joint(f"{where}.{key}", p.get(key, ""))
        if "pivot" in p:
            joint(f"{where}.pivot", p["pivot"])
        if "y" in p and not (isinstance(p["y"], list) and len(p["y"]) == 2):
            err(f"{where}.y", "must be [low, high]")
        elif "y" in p and need_joints and any(isinstance(v, str) for v in p["y"]):
            err(f"{where}.y", f"{p['y']} still has an unresolved '@joint' (run the pose step)")
        if not p.get("uses") and pname not in grip_textures:
            err(f"{where}.uses", "needs at least one use (name, bone, z)")
        if pname in grip_textures and not (isinstance(p.get("grasp"), list) and len(p["grasp"]) == 2 and all(type(v) in (int, float) and math.isfinite(v) for v in p["grasp"])):
            err(f"{where}.grasp", "gripping attachment needs a finite [x, y] palm grasp point")
        for u in p.get("uses", []):
            if "grip_texture" in u and (not isinstance(u["grip_texture"], str) or u["grip_texture"] not in spec["parts"] or u.get("bone") not in ("hand_front", "hand_back")):
                err(f"{where}.uses.{u.get('name')}.grip_texture", "must reference a known gripping attachment on a hand bone")
            if u.get("bone") not in bone_names:
                err(f"{where}.uses.{u.get('name')}.bone", f"unknown bone '{u.get('bone')}'")
            if "offset" in u and not (isinstance(u["offset"], list) and len(u["offset"]) == 2 and all(isinstance(v, (int, float)) for v in u["offset"])):
                err(f"{where}.uses.{u.get('name')}.offset", f"must be [x, y], got {u['offset']}")
            if not isinstance(u.get("z"), int):
                err(f"{where}.uses.{u.get('name')}.z", "must be an integer")
            if u.get("name") in uses_names:
                err(f"{where}.uses.{u.get('name')}", "duplicate use name")
            uses_names.append(u.get("name"))
            if "armor_order" in u:
                if not (isinstance(u["armor_order"], int) and u["armor_order"] > 0):
                    err(f"{where}.uses.{u.get('name')}.armor_order", "must be a positive integer")
                else:
                    orders.setdefault(u["armor_order"], []).append(u["name"])
    for part in spec.get("glow", {}):
        if part not in spec["parts"]:
            err(f"spec.glow.{part}", "is not a part")
    dp = spec.get("dialog_portrait")
    if dp is not None:
        if not dp.get("out"):
            err("spec.dialog_portrait.out", "is missing")
        if dp.get("box") is None:
            if need_joints:
                err("spec.dialog_portrait.box", "is empty (run the pose step)")
        elif not (isinstance(dp["box"], list) and len(dp["box"]) == 4):
            err("spec.dialog_portrait.box", "must be [x0, y0, x1, y1]")
    blink = spec.get("blink")
    if blink and blink.get("part") not in spec["parts"]:
        err("spec.blink.part", f"unknown part '{blink.get('part')}'")
    if orders:
        steps = sorted(orders)
        if steps != list(range(1, len(steps) + 1)):
            warns.append(f"spec armor_order values {steps} are not 1..{len(steps)} without gaps (still works, steps keep their order)")
    return errors, warns


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--recipe", required=True)
    ap.add_argument("--joints", action="store_true")
    args = ap.parse_args()
    root = Path(__file__).resolve().parents[2]
    try:
        recipe = json.loads(Path(args.recipe).read_text(encoding="utf8"))
        spec_path = root / recipe["spec"]
        spec = json.loads(spec_path.read_text(encoding="utf8"))
    except (OSError, ValueError, KeyError) as e:
        print(f"ERROR {args.recipe}: cannot read the recipe or its spec: {e}")
        sys.exit(1)
    errors, warns = check(recipe, spec, args.joints)
    for w in warns:
        print("WARN ", w)
    for e in errors:
        print("ERROR", e)
    print(f"check_spec {recipe.get('id')}: {len(errors)} error(s), {len(warns)} warning(s)")
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
