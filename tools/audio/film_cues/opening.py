"""開場動畫（ST-89）的聲音表。鏡頭裡的秒數對的是 game/cutscene/film/shot_*.gd。"""
import numpy as np

LOUDEST = -17.0      # 槍聲、落水那一刻
STRIDE, STEP_TIME, START, STAND, SLOW = 108.0, 1.02, -250.0, 1140.0, 1.6   # shot_carry.gd、carry_rig.gd


def walk_landings() -> list:
    """灰衣人每一步踩進水裡的秒數；最後一步是慢慢放下去的，不算。"""
    steps = (STAND - START) / STRIDE
    until = steps * STEP_TIME - SLOW * 0.5
    return [k * STEP_TIME for k in range(1, int(steps)) if k * STEP_TIME <= until]


def events() -> list:
    out = [["fall", 0.0, "film_fall", 0, 0, 0]]
    # 追逐：送件的人在鏡頭前，步子近；兩個收帳人在左後方。
    out += [["chase", 0.31 * k, "step_wet", -7 - 2 * (k % 2), 0.25, 0] for k in range(18)]
    out += [["chase", 0.26 * k + 0.06, "step_concrete", -15 - 3 * (k % 2), -0.6, 2600] for k in range(1, 21)]
    # 他跑到第 2 秒才跳（shot_leap.gd 的 JUMP）；收帳人追到屋簷邊停下來。
    out += [["leap", 0.14 + 0.325 * k, "step_wet", -7 - 2 * (k % 2), 0.05, 0] for k in range(6)]
    out += [["leap", 0.26 * k, "step_concrete", -13 + 0.4 * k, -0.45, 3500] for k in range(11)]
    out += [["leap", 2.0, "jump", -5, 0.1, 0], ["leap", 2.04, "brush_cloth", -4, 0.1, 0],
            ["leap", 1.15, "shot_enemy", 0, -0.35, 0], ["leap", 1.75, "shot_enemy", -1, -0.35, 0]]
    # 抓到牆邊，三次滑動，手放開。
    out += [["slip", 0.14, "janus_glass_slap", 5, 0, 0], ["slip", 0.14, "mat_wet", -2, 0, 0], ["slip", 0.92, "yong_glass_wipe", -3, 0, 0],
            ["slip", 1.70, "yong_glass_wipe", -1, 0, 0], ["slip", 2.32, "yong_glass_wipe", 1, 0, 0], ["slip", 2.60, "brush_cloth", -2, 0, 0]]
    out += [["sink", 0.0, "film_sink", 6, 0, 0]]
    out += [["sink", at, "low_health", db, 0, 700] for at, db in ((1.0, -4), (2.1, -5), (3.4, -8), (5.0, -12))]
    # 扛人：從左邊走進來。麵攤的人在他經過的時候停下筷子，過去了才接著吃。
    for k, at in enumerate(walk_landings()):
        x = START + STRIDE * at / STEP_TIME
        out.append(["carry", at, "film_wade_step", min(0, -10 + 2 * k), float(np.clip((x - 960.0) / 960.0, -0.8, 0.8)) * 0.7, 0])
    out += [["carry", at, "film_stall_bowl", 3, -0.45, 0] for at in (0.7, 2.2, 3.4, 9.6, 11.3, 12.7)]
    # 電話亭：燈管跳兩下才亮。
    out += [["booth", 1.05, "lamp_buzz", -8, 0, 0, 0.09], ["booth", 1.42, "lamp_buzz", -4, 0, 0, 0.12], ["booth", 1.60, "lamp_buzz", -5, 0, 0, 0.7], ["wake", 0.97, "film_gasp", 0, 0, 0],
            ["wake", 1.85, "radio_on", -2, 0.3, 3000]]
    out += [["slot", 0.35 + 2.35 / 9.0 * k, "film_print", 5, 0, 0] for k in range(9)]
    out += [["slot", 4.7, "foley_paper", -10, 0.1, 0], ["slot", 5.45, "yong_page_pick", 2, 0.1, 0]]
    out += [["stall", at, "film_stall_bowl", db, pan, 0] for at, db, pan in ((0.25, 4, -0.5), (2.9, 1, 0.5), (4.55, 3, -0.5), (6.75, 2, 0.4), (8.9, 3, -0.4))]
    out += [["drift", 3.85, "film_slip_lift", 4, 0.2, 0], ["pocket", 0.2, "yong_page_keep", 2, 0, 0]]
    # 屋頂的槍聲隔著一棟樓，悶而遠。她跑到左邊屋簷、跳、落在右邊；追的人停在邊上，手電筒照了一下就關掉。
    out += [["up", 0.55, "shot_enemy", -4, -0.4, 1500], ["up", 0.92, "shot_enemy", -5, -0.4, 1500]]
    out += [["up", 1.06 + 0.2 * k, "step_concrete", -9 + 1.5 * k, -0.45, 3200] for k in range(4)]
    out += [["up", 1.54, "mat_concrete", -9, -0.4, 5000], ["up", 1.88, "jump", -1, -0.35, 0], ["up", 1.94, "brush_cloth", 1, -0.1, 0],
            ["up", 2.88, "land_concrete", -2, 0.4, 3600], ["up", 2.94, "mat_concrete", -7, 0.4, 5000], ["up", 3.12, "step_concrete", -9, 0.5, 2600], ["up", 3.36, "step_concrete", -12, 0.55, 2000]]
    out += [["up", 2.86 + 0.23 * k, "step_concrete", -14, -0.5, 1800] for k in range(2)]
    out += [["up", 3.25, "switch", -8, -0.45, 3000], ["up", 3.97, "switch", -10, -0.45, 3000], ["up", 4.1, "thunder_far", 2, 0, 0],
            ["up", 5.75, "lamp_buzz", -12, -0.05, 0, 0.07], ["up", 5.95, "lamp_buzz", -11, -0.05, 0, 0.08], ["up", 6.17, "lamp_buzz", -13, -0.05, 0, 0.5]]
    return out


BEDS = {
    "amb_rain": [["fall", 9.5, -50], ["fall", 12.0, -9], ["leap", 0.0, -9], ["leap", 0.7, -19], ["slip", 0.0, -14], ["slip", 3.2, -12], ["sink", 0.0, -14],
                 ["sink", 0.25, -60], ["sink", 7.4, -60], ["carry", 0.8, -14], ["carry", 12.4, -14], ["carry", 13.8, -34], ["booth", 0.9, -34], ["booth", 1.8, -24],
                 ["wake", 0.0, -34], ["wake", 0.3, -50], ["wake", 0.95, -50], ["wake", 2.6, -28], ["slot", 6.2, -28], ["stall", 0.4, -19], ["stall", 9.4, -17], ["drift", 1.0, -7],
                 ["read", 0.0, -8], ["read", 1.0, -11], ["receipt", 1.0, -14], ["receipt", 4.6, -14], ["pocket", 0.4, -8], ["up", 0.0, -8], ["up", 7.4, -8], ["end", 0.9, -50]],
    "amb_rain_canopy": [["carry", 0.0, -40], ["carry", 1.5, -4], ["carry", 6.0, 0], ["carry", 12.0, -4], ["carry", 13.8, -40], ["stall", -0.1, -40], ["stall", 0.5, 1], ["stall", 9.2, 0], ["drift", 0.4, -40]],
    "amb_rain_window": [["booth", 1.0, -40], ["booth", 2.6, -10], ["wake", 0.0, -14], ["wake", 0.3, -34], ["wake", 0.95, -40], ["wake", 1.4, -20], ["wake", 3.0, -5], ["slot", 6.0, -5], ["stall", 0.1, -40]],
    "prop_loop_neon": [["booth", 1.6, -40], ["booth", 1.7, -16], ["wake", 0.0, -20], ["wake", 0.9, -30], ["wake", 2.0, -19], ["slot", 5.8, -20], ["stall", 0.0, -40]],
    "ch2_radio_static": [["wake", 1.85, -30], ["wake", 2.0, -15], ["slot", 4.3, -18], ["slot", 4.8, -40]],
    "amb_wind": [["leap", 0.0, -40], ["leap", 0.6, -12], ["leap", 2.8, -8], ["slip", 0.2, -24], ["slip", 2.6, -18], ["slip", 3.3, -8], ["sink", 0.1, -50],
                 ["up", 1.8, -40], ["up", 2.3, -9], ["up", 4.0, -14], ["up", 7.4, -22], ["end", 0.9, -50]],
}
