"""棘和他母親（ST-99 第三部）的聲音表。鏡頭裡的秒數對的是 game/cutscene/film/shot_thorn_*.gd。

外面是大雨，一隔著玻璃看她就悶下來；罩子的嗡聲一直在，他按到底才停。最響的是拉桿到底那一下。
"""

LOUDEST = -22.0      # 拉桿到底

MAST_OUT = (1.5, 2.7, 3.9)                    # 天線的三盞燈
PRESS, DOWN, LETS_GO = 3.45, 3.95, 7.7


def events() -> list:
    out = [["thorn_roof", 0.75, "thunder", -7, -0.4, 900], ["thorn_roof", 5.6, "thunder_far", 3, -0.6, 0]]
    out += [["thorn_roof", at, "switch", -9, -0.7, 2200] for at in MAST_OUT]
    # 她補襪子：線拉過毛線；抬頭以後停，說完再繼續。
    out += [["thorn_mother", at, "brush_cloth", -4, -0.1, 3000] for at in (0.25, 6.35)]
    # 手指在玻璃上：碰到，再慢慢摸一小段。
    out += [["thorn_patch", 3.05, "yong_glass_wipe", -1, -0.2, 2200, 0.3]]
    out += [["thorn_patch", 4.7 + 0.9 * k, "yong_glass_wipe", 2 - 2 * k, -0.15 + 0.05 * k, 3400] for k in range(2)]
    out += [["thorn_patch", 0.2, "brush_cloth", -12, -0.5, 2400]]
    # 按拉桿。
    out += [["thorn_switch", 1.35, "haul_set_down", -10, 0.1, 1600], ["thorn_switch", PRESS + 0.05, "walkway_creak", -6, 0.1, 0]]
    out += [["thorn_switch", DOWN, "switch", 6, 0.05, 0], ["thorn_switch", DOWN, "haul_set_down", 0, 0.05, 0], ["thorn_switch", DOWN + 0.05, "gate_power_down", -5, 0, 1400]]
    out += [["thorn_switch", LETS_GO + 0.1, "brush_cloth", -4, 0.4, 0], ["thorn_switch", 8.4, "film_wade_step", -7, 0.4, 0]]
    # 他坐下，背靠上去；她一針一針繼續。
    out += [["thorn_backs", 0.15, "brush_cloth", -3, 0.35, 0], ["thorn_backs", 0.3, "haul_set_down", -9, 0.3, 700], ["thorn_backs", 3.9, "haul_set_down", -14, 0.2, 600]]
    out += [["thorn_backs", 0.1 + 1.7 * k, "brush_cloth", -6 + k, -0.35, 3200] for k in range(5)]
    out += [["thorn_backs", 4.6, "thunder_far", -4, -0.5, 0]]
    return out


BEDS = {
    "amb_rain_heavy": [["thorn_roof", 0.0, -40], ["thorn_roof", 0.8, -4], ["thorn_roof", 7.7, -5], ["thorn_mother", 0.25, -26], ["thorn_patch", 8.8, -27], ["thorn_answer", 0.2, -7], ["thorn_switch", 8.8, -7], ["thorn_backs", 1.0, -9], ["thorn_backs", 7.0, -20], ["end", 0.0, -40]],
    # 隔著玻璃：雨點打在罩子上。
    "amb_rain_window": [["thorn_roof", 7.5, -40], ["thorn_mother", 0.3, -3], ["thorn_patch", 8.7, -3], ["thorn_answer", 0.3, -14], ["thorn_switch", 8.0, -14], ["thorn_backs", 1.5, -7], ["thorn_backs", 7.0, -9], ["end", 0.0, -40]],
    # 罩子的嗡聲：按到底就往下掉。
    "lamp_buzz": [["thorn_roof", 0.5, -30], ["thorn_roof", 7.0, -20], ["thorn_mother", 0.5, -13], ["thorn_patch", 8.5, -13], ["thorn_answer", 0.5, -18], ["thorn_switch", 0.5, -8], ["thorn_switch", DOWN, -7], ["thorn_switch", DOWN + 0.5, -40]],
    "amb_wind": [["thorn_roof", 0.0, -40], ["thorn_roof", 1.0, -10], ["thorn_mother", 0.2, -30], ["thorn_backs", 0.0, -30], ["thorn_backs", 3.0, -14], ["thorn_backs", 7.0, -15], ["end", 0.0, -40]],
}
