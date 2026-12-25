"""第一次死掉再醒來（ST-99 第二部）的聲音表。鏡頭裡的秒數對的是 game/cutscene/film/shot_wake_*.gd。

雨越來越悶、心跳越來越慢；黑掉以後是貨車；再睜開眼是日光燈和筆尖。最響的是蓋章那一下。
"""

LOUDEST = -21.0      # 蓋章

OUT = (2.7, 4.3, 5.8, 7.75)                              # 手背上的燈一顆一顆滅
BEATS = (0.5, 1.4, 2.4, 3.5, 4.8, 6.3, 8.1)
RIPS = (4.35, 4.62, 4.95)
STAMP, TURN_PAGE = 4.95, 5.55


def events() -> list:
    out = [["wake_hand", 0.2, "brush_cloth", -9, 0, 1600]]
    for k, at in enumerate(BEATS):
        out += [["wake_hand", at, "low_health", 4 - 0.8 * k, 0, 700 - 60 * k]]
    out += [["wake_hand", at, "switch", -5, pan, 3800] for at, pan in zip(OUT, (-0.15, 0, 0.1, 0.2))]
    out += [["wake_hand", OUT[3] - 0.75, "switch", -12, 0.2, 3000], ["wake_hand", OUT[3] - 0.36, "switch", -12, 0.2, 3000]]
    out += [["wake_hand", 9.25, "cart_tailgate", -7, 0.2, 1200]]
    # 車上：過坑洞的時候鐵板跟著抖。
    for at in (1.7, 3.6, 6.3):
        out += [["wake_truck", at, "gate_counterweight", -7, 0.3, 2600], ["wake_truck", at + 0.12, "walkway_creak", -12, -0.3, 2200], ["wake_truck", at + 0.03, "film_wade_step", -9, 0.1, 2400]]
    for k, at in enumerate(RIPS):
        out += [["wake_truck", at, "janus_sheet", 3 + k, -0.45, 0], ["wake_truck", at + 0.02, "foley_paper", -1 + k, -0.45, 0], ["wake_truck", at, "brush_cloth", -4, -0.45, 0]]
    out += [["wake_truck", 5.9, "brush_cloth", -5, -0.5, 0]]
    # 煞車、拉門。
    out += [["wake_truck", 7.75, "dock_drag", -5, 0.1, 2600], ["wake_truck", 8.35, "load_land", -12, 0, 900], ["wake_truck", 8.55, "door_slide", 2, 0.2, 0]]
    out += [["wake_ceiling", at, "lamp_buzz", -4, 0.2, 0, 0.16] for at in (1.75, 1.92, 4.6)]
    out += [["wake_ceiling", at, "switch", db, 0, 0] for at, db in ((3.35, 0), (3.57, -4), (3.80, -2))]
    out += [["wake_ceiling", 2.6, "bed_roll_away", -17, -0.6, 1500], ["wake_ceiling", 5.5, "brush_cloth", -6, 0, 0]]
    # 護理師一直寫：每一行好幾筆。
    out += [["wake_nurse", 0.10 + 1.15 * row + 0.15 * k, "yong_ledger_write", -6 - 2 * (k % 2), 0.35, 0] for row in range(4) for k in range(6)]
    out += [["wake_nurse", STAMP - 0.72, "brush_cloth", -9, 0.5, 0], ["wake_nurse", STAMP, "ink_stamp", 9, 0.45, 0], ["wake_nurse", STAMP, "haul_set_down", 0, 0.45, 900]]
    out += [["wake_nurse", TURN_PAGE - 0.05, "yong_page_pick", 0, 0.3, 0], ["wake_nurse", TURN_PAGE + 0.18, "yong_ledger_page", 2, 0.2, 0]]
    out += [["wake_nurse", 6.45 + 0.15 * k, "yong_ledger_write", -7, 0.35, 0] for k in range(3)]
    return out


BEDS = {
    "amb_rain_heavy": [["wake_hand", 0.0, -30], ["wake_hand", 0.5, -5], ["wake_hand", 2.5, -16], ["wake_hand", 4.0, -40]],
    # 同一場雨，隔著一層：悶的版本接在後面。
    "amb_rain_roof": [["wake_hand", 1.0, -40], ["wake_hand", 3.0, -9], ["wake_hand", 6.5, -17], ["wake_hand", 8.9, -40], ["wake_truck", 0.0, -14], ["wake_truck", 1.0, -10], ["wake_truck", 8.0, -12], ["wake_truck", 9.0, -40]],
    "cart_engine": [["wake_hand", 9.3, -24], ["wake_hand", 9.9, 8], ["wake_hand", 10.7, 4], ["wake_truck", 1.0, 6], ["wake_truck", 7.3, 5], ["wake_truck", 8.1, -5], ["wake_truck", 8.6, -36]],
    "prop_loop_gutter": [["wake_hand", 10.6, -40], ["wake_truck", 0.8, -5], ["wake_truck", 7.2, -5], ["wake_truck", 8.0, -40]],
    "lamp_buzz": [["wake_ceiling", 0.1, -40], ["wake_ceiling", 0.9, -11], ["wake_ceiling", 3.6, -8], ["wake_nurse", 0.5, -12], ["wake_tray", 0.0, -15], ["wake_tray", 2.2, -17], ["end", 0.0, -40]],
    "amb_ventilation": [["wake_ceiling", 0.1, -40], ["wake_ceiling", 1.2, -12], ["wake_nurse", 7.0, -13], ["wake_tray", 2.2, -15], ["end", 0.0, -40]],
}
