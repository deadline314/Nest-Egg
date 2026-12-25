"""ST-19 S01 當舖櫃臺的乾毛巾（NE-575 改演在關卡的店面）：老K把毛巾沿櫃臺推給凜，凜拿起來按一下頭髮再放回櫃臺。

只是演出：毛巾是舞台上的一件擺設，不是物品，不影響結算。舞台是第二章早上的店面（shop_level），握點是毛巾貼圖的原圖像素。
櫃臺只到大腿，兩個人都要上前一步、彎腰才碰得到檯面（站位用 tools/s13_contact_probe 量），推完、放好再退回原位。
重建舞台時毛巾回到老K手邊，接續的段落用 rest_steps() 把它直接放回凜那側。
"""
from __future__ import annotations

from shop_level import COUNTER_TOP, FLOOR, SCALE as ACTOR_SCALE, lean_on_counter, off_counter, shop_layers, shop_stage

TOWEL = "res://art/environment/scene_props/pawnshop_front_contacts/towel.png"
# 同一條毛巾的另外兩個樣子，握點相同：抖開垂著、用過隨手放下（tools/assets/draw_folded_towel.py）
HANGING = "hanging"
USED = "used"
STATES = {state: {"path": TOWEL.replace("towel.png", f"towel_{state}.png")} for state in (HANGING, USED)}
SOURCE = (480, 132)          # 毛巾原圖大小（像素）
WORLD_WIDTH = 11.0           # 摺好的毛巾寬約 30 公分（世界像素，主角身高 58）
SCALE = round(ACTOR_SCALE * WORLD_WIDTH / SOURCE[0], 4)
HEIGHT = SOURCE[1] * SCALE
REST_Y = round(COUNTER_TOP - HEIGHT + 1.5, 1)   # 布底邊略壓在頂面上，不浮空
K_X, K_PUSH_X = 58, 95       # 關卡裡他站在櫃臺左邊；上前一步彎腰推
RIN_X, RIN_TAKE_X = 190, 125 # 櫃臺前；上前一步彎腰拿
START_X = 97                 # 毛巾一開始放在櫃臺左端，老K手邊
PUSHED_X = 111               # 推過去以後
RETURNED_X = 110             # 凜擦完放回自己這側
K_GRIP = [80, 30]            # 老K的掌心按在毛巾左端
RIN_GRIP = [240, 30]         # 凜捏住毛巾中間；抖開後布從這裡往後垂
NAPE = [30, 88]             # 凜頭部貼圖上的後頸（head.png 168×199）：前臂從下巴下面過，不擋臉；布蓋在馬尾上
TAIL = [10, 111]            # 再往下順一段馬尾（再往後手臂就到極限，停步後肩膀轉回正面時會搆不到）
DOWN = 1.4                   # 彎著腰往檯面伸的手的方向（contact probe 量）
IN_FRONT = [101.0, 207.0]    # 從頭後面拿下來時先經過胸前，手腕不從肩膀中間穿過去（NE-530）
SHOT = dict(x=126.0, y=214.0, zoom=1.5)
SHIN = (72.0, 271.0, 3.4)    # 他的小腿和腳邊的地板
LIFTED = [110.0, 222.0]     # 離開檯面、到頭之前：布在這裡抖開；彎著腰也不擋臉


def _walk(actor: str, x: float, time: float) -> dict:
    return dict(do="move", id=actor, to=[x, FLOOR], time=time, wait=True, pose="walk", then="idle")


def _bend(actor: str, reason: str) -> list[dict]:
    return [dict(do="pose", id=actor, pose="stoop", pose_reason=reason, pose_support="兩腳踩著店裡的地板。"), dict(do="wait", time=.25),
            lean_on_counter(actor, RIN_TAKE_X - 1 if actor == "rin" else K_PUSH_X + 1), dict(do="wait", time=.45)]


def _stand(actor: str) -> list[dict]:
    return [off_counter(actor), dict(do="pose", id=actor, pose="idle"), dict(do="wait", time=.35)]


def wet_trousers() -> tuple[dict, ...]:
    """凜還沒開口，鏡頭先靠近他的小腿：褲管濕了，靴子旁邊一灘水。看清楚了才回到兩個人（ST-97）。
    近的那段沒有人說話，鏡頭一直慢慢往前，不停下來。"""
    from build_ch1_story import cam   # 晚點才引入，和 Stage.frame 一樣
    x, y, zoom = SHIN
    return (dict(do="wait", time=.7), dict(do="camera", pos=[x, y], zoom=zoom, time=1.3, wait=True),
            dict(do="sfx", id="door_drip", volume=-6), dict(do="camera", pos=[x + 1, y], zoom=zoom + .15, time=1.7, wait=True),
            cam(**SHOT, t=.8, wait_for=True, feet=FLOOR))


def no_answer() -> tuple[dict, ...]:
    """他沒有回答，過了一下才講粥。"""
    return (dict(do="wait", time=1.1),)


def layers() -> list[dict]:
    return [dict(kind="sprite", id="towel", path=TOWEL, pos=[START_X, REST_Y], scale=SCALE, source_width=SOURCE[0], filter="linear",
                 states=STATES)]


def _stage_point(x: float, grip: list[int]) -> list[float]:
    return [round(x + grip[0] * SCALE, 1), round(REST_Y + grip[1] * SCALE, 1)]


def _reach(actor: str, **fields) -> dict:
    return dict(do="reach", id=actor, hand="front", **fields)


def _look(state: str) -> dict:
    return dict(do="prop", id="towel", state=state)


def push_steps() -> list[dict]:
    """老K張開手掌按在毛巾左端，毛巾沿櫃臺滑到凜那邊、掌心跟著走，再收手。
    他的骨架沒有握拳的手，所以不用拿起（prop_hold），而是讓手停在毛巾上（space=prop 的接觸會跟著擺設移動）。"""
    return [
        _walk("k", K_PUSH_X, .7), *_bend("k", "彎下來推櫃臺上的毛巾。"),
        _reach("k", space="prop", prop="towel", to=K_GRIP, time=.4),
        dict(do="prop_move", id="towel", to=[PUSHED_X, REST_Y], time=.6, wait=True),
        _reach("k", release=True, time=.3), *_stand("k"),
        _walk("k", K_X, .7), dict(do="face", id="k", dir=1),
    ]


def wipe_steps() -> list[dict]:
    """凜拿起毛巾抖開，包著馬尾從後頸往下擰兩下，隨手放回自己這側的櫃臺。"""
    hair = dict(space="part", target_actor="rin", part="head")
    return [
        _walk("rin", RIN_TAKE_X, .8), *_bend("rin", "彎下來拿櫃臺上的毛巾。"),
        _reach("rin", space="prop", prop="towel", to=RIN_GRIP, time=.35, grip=True, angle=DOWN),
        dict(do="prop_hold", id="towel", actor="rin", hand="front", point=RIN_GRIP, follow_rotation=False),
        _reach("rin", to=LIFTED, time=.3),   # 手先離開檯面再站直，站著的手碰不到檯面
        _look(HANGING),   # 離開檯面就抖開，不平舉在嘴前
        off_counter("rin"), dict(do="pose", id="rin", pose="idle"), _reach("rin", to=IN_FRONT, time=.4),   # 站直時手留在胸前，不貼到肩膀上
        _reach("rin", to=NAPE, time=.35, **hair),
        _reach("rin", to=TAIL, time=.4, **hair),
        _reach("rin", to=NAPE, time=.3, **hair),
        _reach("rin", to=TAIL, time=.4, **hair),
        dict(do="wait", time=.2),
        _reach("rin", to=NAPE, time=.25, **hair),
        _reach("rin", to=IN_FRONT, time=.35, via=True),
        _reach("rin", to=LIFTED, time=.25),
        *_bend("rin", "彎下來把毛巾放回櫃臺。"),
        _reach("rin", to=_stage_point(RETURNED_X, RIN_GRIP), time=.25, angle=DOWN),
        _look(USED),
        dict(do="prop_release", id="towel"),
        _reach("rin", release=True, time=.3), *_stand("rin"),
        _walk("rin", RIN_X, .9), dict(do="face", id="rin", dir=-1),
    ]


def rest_steps() -> list[dict]:
    """接續的段落：毛巾已經用過，放在凜那側。"""
    return [_look(USED), dict(do="prop_move", id="towel", to=[RETURNED_X, REST_Y], time=0, wait=True)]


STAGE = shop_stage("ch2_pawnshop_counter", (*shop_layers("ch2_pawnshop_counter")[1], *layers()), SHOT)
