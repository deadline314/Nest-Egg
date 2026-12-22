"""當舖的過場演在關卡的店面（NE-575）：第一、二、四、五章共用的舞台底稿。

每一關的店面擺設在同一組欄位（build_ch1._pawnshop），差的是時間、燈光和桌上的東西，所以每一關各照一張背景，
座標都一樣：櫃台左緣在 x=90、地面線 292、放大 2 倍（和 NE-571 的 ch6_pawnshop_counter 相同）。
"""
from __future__ import annotations

from stage_model import Stage
from level_set import LevelSet

FLOOR, SCALE = 292, 2.0
BEHIND_COUNTER = FLOOR - 4   # 凜站在櫃台後面：站遠一點，亮色鞋底才不會從櫃台下緣露出來
COUNTER = "pawnshop_front__counter_register"
COUNTER_X = 90.0
COUNTER_TOP = 252.0      # 櫃台桌面（約 0.34H）
COUNTER_RIGHT = 300.0
BENCH_TOP = 256.0        # 工作桌桌面
FEET = 236.0             # 鏡頭不為對話框往下讓：對話框會自己換到上面


def shop_layers(plate: str, *, replace: dict[str, dict] | None = None, skip: tuple[str, ...] = ()) -> tuple[LevelSet, list[dict]]:
    """這一關的店面背景和擺設。replace：擺設名稱 → 要蓋過的欄位（給可以拿起來的東西取 id）；skip：這一場不畫的擺設。"""
    level = LevelSet(plate, floor=FLOOR, scale=SCALE, anchor=COUNTER, anchor_x=COUNTER_X)
    top = FLOOR - (20 * 16 - level.plate["rect"][1]) * SCALE
    layers: list[dict] = [{"kind": "gradient", "top": "#0c0a0a", "bottom": "#0c0a0a", "parallax": 0.0}]
    wanted = dict(replace or {})
    for layer in level.layers(top, walls=True):
        name = str(layer.get("path", "")).rsplit("/", 1)[-1].removesuffix(".png")
        if name.removesuffix("_glow") in skip:
            continue
        layers.append({**layer, **wanted.pop(name, {})})
    if wanted:
        raise ValueError(f"{plate}：這一關的店面沒有擺設 {', '.join(wanted)}")
    return level, layers


def lean_on_counter(who: str, x: float) -> dict:
    """彎腰拿檯面上的東西時，空著的遠側手撐在檯面上（x 是手掌的位置，肩膀的正下方附近）。站直前要放開。"""
    return dict(do="reach", id=who, hand="back", to=[round(x, 1), COUNTER_TOP], time=0.45, wait=False, angle=1.2, contact=[62, 60])


def off_counter(who: str) -> dict:
    return dict(do="reach", id=who, hand="back", release=True, time=0.35, wait=False)


def shop_stage(ident: str, layers, shot: dict, *, furniture: tuple = (), light_states: tuple = ()) -> Stage:
    return Stage(ident=ident, floor=FLOOR, scale=SCALE, shot=(shot["x"], shot["y"], shot["zoom"]), layers=tuple(layers),
                 furniture=(dict(id="counter_edge", kind="counter", rect=[COUNTER_X, COUNTER_TOP, COUNTER_RIGHT - COUNTER_X, FLOOR - COUNTER_TOP],
                                 exempt="當舖矮櫃台的桌面；照關卡同一個大小（約 0.34H），上面還有收銀機和檯燈"), *furniture),
                 light_states=light_states)
