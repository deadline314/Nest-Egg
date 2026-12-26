"""洪水那一夜（ST-99）的聲音表。鏡頭裡的秒數對的是 game/cutscene/film/shot_flood_*.gd。

外面是大雨，越往下走雨越悶；地下室只剩滴水、機器的低音和他的呼吸。按下去以後雨聲也沒有了。
"""

LOUDEST = -19.0      # 按下去那一刻
FIRST, STEP_TIME = -1.7, 1.08      # shot_flood_stairs.gd


def events() -> list:
    out = [["flood_stairs", 1.35, "thunder_far", -4, 0.1, 1400]]
    # 抱著一個人下樓：每一步都重，越走越近。
    for k in range(0, 7):
        at = (k - FIRST) * STEP_TIME
        out += [["flood_stairs", at, "film_wade_step", -9 + 1.2 * k, 0.1 if k % 2 else -0.1, 0], ["flood_stairs", at, "step_concrete", -9 + k, 0.1 if k % 2 else -0.1, 1500]]
        out += [["flood_stairs", at + 0.42, "brush_cloth", -11 + k, 0, 2600]]
    # 跪下去：外套先落，膝蓋著地。
    out += [["flood_room", 0.7, "brush_cloth", 0, 0.35, 0], ["flood_room", 1.98, "yong_knees", 1, 0.35, 0], ["flood_room", 2.02, "mat_wet", -6, 0.35, 0], ["flood_room", 2.5, "yong_settle", -4, 0.35, 0]]
    out += [["flood_room", at, "door_drip", db, pan, 0] for at, db, pan in ((3.3, 0, 0.3), (4.1, -3, 0.45), (4.9, 0, 0.2), (5.6, -2, 0.35), (7.4, -3, 0.3), (8.6, -4, 0.45))]
    out += [["flood_room", 6.0, "yong_terminal_wake", 0, -0.6, 0]]
    # 他捏了一下她的手，再放開。
    out += [["flood_hands", 2.28, "brush_cloth", -7, -0.2, 1800], ["flood_hands", 3.88, "brush_cloth", -10, -0.2, 1500]]
    out += [["flood_hands", at, "door_drip", db, pan, 0] for at, db, pan in ((0.9, -2, 0.2), (2.7, -4, 0.1), (4.7, 0, 0.2), (6.4, -3, 0.0))]
    out += [["flood_screen", 0.70, "yong_terminal_wake", 1, -0.1, 0]]
    out += [["flood_screen", 1.2 + 0.75 * row + 0.09 * k, "ui_type", 2, 0, 0] for row, count in enumerate((5, 4, 5)) for k in range(count)]
    out += [["flood_screen", 3.4 + 1.5 * k, "beep", -16, 0, 2200] for k in range(5)]
    out += [["flood_screen", 4.4, "brush_cloth", -3, 0.4, 0], ["flood_screen", 7.1, "brush_cloth", -8, 0.2, 3000]]
    out += [["flood_screen", at, "door_drip", 1, 0.2, 0] for at in (5.7, 7.9, 8.9)]
    out += [["flood_face", at, "door_drip", -3, pan, 0] for at, pan in ((0.8, -0.1), (3.9, 0.1), (7.2, 0))]
    out += [["flood_press", 0.94, "switch", 7, 0, 0], ["flood_press", 0.95, "yong_terminal_hand", 2, 0, 0], ["flood_press", 1.02, "power_up", -1, 0, 0]]
    # 每掃一次，心跳慢一點、悶一點。
    for k, at in enumerate((0.7, 2.1, 3.4, 4.6)):
        out += [["flood_blank", at + 0.1, "gate_scan_aim", -4 - k, 0, 3600 - 500 * k], ["flood_blank", at + 0.5, "low_health", -1 - 2 * k, 0, 600]]
    out += [["flood_blank", 6.6, "door_drip", 0, 0.1, 0]]
    # 三天後的早上：鍋子在滾，他放下湯匙，轉過頭。
    out += [["flood_kitchen", 1.6, "film_stall_bowl", -8, -0.3, 0], ["flood_kitchen", 2.65, "brush_cloth", -2, -0.1, 0], ["flood_kitchen", 9.4, "brush_cloth", -8, -0.1, 0]]
    return out


BEDS = {
    "amb_rain_heavy": [["flood_stairs", 0.0, -40], ["flood_stairs", 0.6, -6], ["flood_stairs", 4.0, -9], ["flood_stairs", 9.0, -18], ["flood_room", 0.8, -30], ["flood_room", 1.6, -50]],
    "prop_loop_gutter": [["flood_stairs", 0.0, -40], ["flood_stairs", 0.8, -3], ["flood_stairs", 8.4, 0], ["flood_room", 0.6, -14], ["flood_room", 10.0, -18], ["flood_screen", 0.6, -26], ["flood_press", 0.9, -28], ["flood_press", 1.1, -60]],
    "amb_drip": [["flood_room", 0.0, -40], ["flood_room", 1.0, -3], ["flood_room", 10.0, -3], ["flood_screen", 1.0, -9], ["flood_press", 0.9, -10], ["flood_press", 1.1, -50], ["flood_blank", 5.6, -50], ["flood_blank", 6.6, -9], ["flood_blank", 8.6, -30], ["flood_kitchen", 0.2, -60]],
    "amb_machine_room": [["flood_room", 5.9, -50], ["flood_room", 7.0, -15], ["flood_screen", 1.0, -11], ["flood_face", 0.0, -15], ["flood_face", 8.0, -13], ["flood_press", 0.95, -11], ["flood_press", 1.6, -4], ["flood_blank", 4.6, -5], ["flood_blank", 5.6, -20], ["flood_blank", 8.6, -40], ["flood_kitchen", 0.2, -60]],
    "lamp_buzz": [["flood_room", 0.4, -40], ["flood_room", 1.4, -20], ["flood_face", 8.0, -20], ["flood_press", 0.9, -20], ["flood_press", 1.0, -50]],
    "prop_loop_steam": [["flood_blank", 8.6, -60], ["flood_kitchen", 0.0, -40], ["flood_kitchen", 2.2, -5], ["flood_kitchen", 9.8, -5], ["end", 0.0, -40]],
    "amb_kitchen_night": [["flood_blank", 8.6, -60], ["flood_kitchen", 0.0, -40], ["flood_kitchen", 2.2, 1], ["flood_kitchen", 9.8, 1], ["end", 0.0, -40]],
}
