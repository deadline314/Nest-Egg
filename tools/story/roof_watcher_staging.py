"""S22 的原屋頂遠景。雨傘及門框都直接取現有貼圖區域。"""
from __future__ import annotations

from math import pi

from build_ch1_story import actor, stage

STAGE = "ch2_rooftop_watcher"
WATCHER = "greycoat"
UMBRELLA = "watcher_black_umbrella"
FLOOR = 140.0
SCALE = 0.6
START_X = 521.0
DOOR_X = 569.0
FOLD_X = 550.0
SHOT = (526, 152, 1.8)
GRIP = [158.5, 184.0]
MASS = [162.0, 60.0]      # 撐開的傘重心在傘面：走動時傘面慢半拍，停下再輕輕定住
HAND = [75.5, 48.5]
CANOPY_SCALE = 0.095   # 傘面寬約 0.88H（150 公分）；原本 0.14 有 222 公分，比人還寬（NE-503）
LOCAL_HAND = [-6.0, -29.0]   # 握在傘柄下端、舉到下巴高：傘緣（傘骨尖）要在頭頂之上，頭的剪影才看得到；改傘的大小時這兩個數字要一起重量（NE-551）
# 收傘（NE-531）：手一直握著傘柄，傘布一格一格往下收；(這一格的 id, 握在貼圖哪裡, 手離腳底多遠)。
# 先收攏再放低，撐開的傘面不會從臉前面刷下來；收好以後直直握在身前走進門，不換成另一把傘。
FOLDS = (("watcher_umbrella_fold_1", [162.0, 205.0], [6.0, -26.0]),
         ("watcher_umbrella_fold_2", [162.0, 225.0], [6.0, -22.0]),
         ("watcher_umbrella_fold_3", [162.0, 236.0], [6.0, -18.5]))
FOLD_ART = "res://art/environment/scene_props/rooftop/rooftop__folding_umbrella_%d.png"


def layers() -> tuple[dict, ...]:
    canopy_scale = CANOPY_SCALE
    exit_scale = 0.168
    exit_art = "res://art/environment/scene_props/rooftop/rooftop__stairwell_hut.png"
    exit_left = 530
    exit_top = FLOOR - 432 * exit_scale
    return (
        dict(kind="sprite", id="opposite_stairwell", path=exit_art,
             source_width=422, region=[0, 0, 422, 432], pos=[exit_left, exit_top], scale=exit_scale,
             filter="linear", lighting="baked", modulate="#5f7f9e", support="對面屋頂梯間承重於遠景女兒牆後方"),
        dict(kind="sprite", id=UMBRELLA, path="res://art/environment/scene_props/suo_boat/suo_boat__boat_umbrella.png",
             source_width=324, region=[0, 0, 324, 188],
             pos=[START_X + LOCAL_HAND[0] - GRIP[0] * canopy_scale, FLOOR + LOCAL_HAND[1] - GRIP[1] * canopy_scale],
             scale=canopy_scale, filter="linear", modulate="#6a7387", visible=True, depth="front",
             support="灰衣人扶在真實傘柄上的掌心"),
        *(dict(kind="sprite", id=name, path=FOLD_ART % number, source_width=324,
               pos=[round(FOLD_X + hand[0] - grip[0] * canopy_scale, 3), round(FLOOR + hand[1] - grip[1] * canopy_scale, 3)],
               scale=canopy_scale, filter="linear", modulate="#6a7387", visible=False, depth="front",
               support="灰衣人握著，正在收")
          for number, (name, grip, hand) in enumerate(FOLDS, 1)),
        dict(kind="sprite", id="opposite_door_leaf", path=exit_art,
             source_width=422, region=[181, 166, 94, 266], pos=[exit_left + 181 * exit_scale, exit_top + 166 * exit_scale],
             scale=exit_scale, filter="linear", lighting="baked", modulate="#5f7f9e", depth="front", support="同一梯間的前方門扇"),
    )


def _fold():
    """每一格：手帶著現在的形狀往下，到位的那一刻換成更收攏的一格，握著的地方不動。"""
    held = UMBRELLA
    for name, grip, hand in FOLDS:
        yield dict(do="reach", id=WATCHER, hand="front", space="actor", to=hand,
                   contact=HAND, angle=pi / 2, time=0.16, wait=True)
        yield dict(do="prop_release", id=held)
        yield dict(do="reach", id=WATCHER, hand="front", space="prop", prop=name, to=grip,
                   contact=HAND, angle=pi / 2, time=0.0, wait=True)
        yield dict(do="prop_hold", id=name, actor=WATCHER, hand="front", point=grip, follow_rotation=False)
        yield dict(do="prop_visible", id=name, visible=True)
        yield dict(do="prop_visible", id=held, visible=False)
        held = name


def reveal_and_retreat() -> list[dict]:
    return [
        stage(STAGE, x=SHOT[0], y=SHOT[1], zoom=SHOT[2], fade_in=0.25, feet=FLOOR),
        dict(actor(WATCHER, "ch2_greycoat", START_X, FLOOR, facing=-1, scale=SCALE, speaker="", weapon=""),
             shade=0.42, backdrop=True),
        # NE-501：灰衣人一進畫面就撐著黑傘（原本傘在他出現後才憑空冒出來）。
        dict(do="reach", id=WATCHER, hand="front", space="prop", prop=UMBRELLA, to=GRIP,
             contact=HAND, angle=pi / 2, time=0.0, wait=True),
        dict(do="prop_hold", id=UMBRELLA, actor=WATCHER, hand="front", point=GRIP, hang=MASS),
        dict(do="reach", id=WATCHER, hand="front", space="actor", to=LOCAL_HAND,
             contact=HAND, angle=pi / 2, time=0.2, wait=True),
        dict(do="wait", time=0.6),
        dict(do="move", id=WATCHER, to=[FOLD_X, FLOOR], time=1.3, pose="walk", then="idle", wait=True),
        dict(do="sfx", id="pickup", volume=-26),
        *_fold(),
        dict(do="reach", id=WATCHER, hand="front", space="actor", to=FOLDS[-1][2],
             contact=HAND, angle=pi / 2, time=0.2, wait=True),
        dict(do="move", id=WATCHER, to=[DOOR_X, FLOOR], time=0.85, pose="walk", then="idle", wait=True),
        dict(do="prop_visible", id=FOLDS[-1][0], visible=False),
        dict(do="remove", id=WATCHER),
        dict(do="wait", time=0.15),
    ]
