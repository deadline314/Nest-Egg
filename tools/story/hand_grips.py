"""拿著東西的手要握住（NE-585）：劇本寫檔前的共用整理，不用每一場自己記得。

有握拳圖的角色，從伸手去拿、拿著移動到放開，伸手步驟一律改成 grip；握拳有自己登記的握點，所以拿掉張開手的 contact。
劇本自己寫了 grip（包含 False：手掌托著、按著）就照劇本。
"""

HAS_FIST = {"rin"}  # art/characters/<角色> 有 hand_grip 圖的


def close_hands(scenes: dict) -> None:
    for scene in scenes.values():
        steps = scene.get("steps", [])
        kinds = {s.get("id"): s.get("kind") for s in steps if s.get("do") == "actor"}
        for index, step in enumerate(steps):
            if step.get("do") == "prop_hold" and kinds.get(step.get("actor")) in HAS_FIST:
                _close(steps, index)


def _close(steps: list, hold: int) -> None:
    prop, who, hand = (steps[hold][key] for key in ("id", "actor", "hand"))

    def same_hand(step):
        return step.get("do") == "reach" and step.get("id") == who and step.get("hand") == hand

    pickup = next((i for i in range(hold - 1, -1, -1) if same_hand(steps[i])), None)
    if pickup is None or "grip" in steps[pickup]:
        return
    held = True
    for index, step in enumerate(steps[pickup:], pickup):
        if index > hold and step.get("do") == "prop_release" and step.get("id") == prop:  # 之前那次是上一個人放手
            held = False
        if not same_hand(step):
            continue
        if step.get("release") or "grip" in step:
            return
        if held:
            step.pop("contact", None)
        step["grip"] = held
        if not held:
            return
