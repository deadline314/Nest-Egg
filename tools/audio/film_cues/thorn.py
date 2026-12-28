"""棘和他母親（ST-99 第三部）的聲音表。鏡頭裡的秒數對的是 game/cutscene/film/shot_thorn_*.gd。

外面是大雨，一隔著玻璃看她就悶下來；罩子的嗡聲一直在，他按到底才停。最響的是拉桿到底那一下。
雨聲使用者說沒問題，不要動；增益固定住，改動作聲的時候雨才不會跟著變大變小。
"""

GAIN = -2.5

MAST_OUT = (1.5, 2.7, 3.9)                    # 天線的三盞燈
TURNS, LOOKS_UP = 7.78, 1.42                  # 她在椅子上轉過來（跨過換鏡頭那一刻）、抬頭看他
FINGERS, STROKE = 3.03, 4.6                   # 手指貼上玻璃、順著補丁摸
HAND_ON, PRESS, DOWN, LETS_GO = 1.38, 3.45, 3.95, 7.7
STITCH = 1.7                                  # 最後一鏡，一針幾秒
HEAD = 4.05                                   # 他的頭靠到玻璃上


def events() -> list:
    out = [["thorn_roof", 0.75, "thunder", -7, -0.4, 900], ["thorn_roof", 5.6, "thunder_far", 3, -0.6, 0]]
    out += [["thorn_roof", at, "mast_lamp_out", 0, -0.7, 0] for at in MAST_OUT]
    # 她轉過來、抬頭；補襪子的手抬頭以後停，說完再繼續。
    out += [["thorn_roof", TURNS, "mum_chair_turn", 0, 0.25, 0], ["thorn_mother", LOOKS_UP, "mum_look_up", 0, 0.15, 0]]
    out += [["thorn_mother", at, "yarn_pull", 0, 0.05, 0] for at in (0.95, 6.35)]
    # 她的手慢慢伸過去，手指一根一根貼到玻璃上，再順著補丁摸一小段。
    out += [["thorn_patch", 0.55, "wool_reach", 0, -0.35, 0], ["thorn_patch", FINGERS, "glass_fingertips", 0, 0, 0], ["thorn_patch", STROKE, "glass_skin_drag", 0, 0.05, 0]]
    # 拉桿：袖子伸過去、拇指放上去、按到底（聲音裡的 0.5 秒就是到底）、椅子停下來、手離開、走開一步。
    out += [["thorn_switch", 0.3, "cuff_reach", 0, 0.35, 0], ["thorn_switch", HAND_ON, "lever_touch", 0, 0.1, 0], ["thorn_switch", DOWN - 0.5, "lever_press", 0, 0.05, 0]]
    out += [["thorn_switch", DOWN + 0.02, "chair_read_stop", 0, -0.25, 0], ["thorn_switch", LETS_GO, "lever_leave", 0, 0.05, 0]]
    out += [["thorn_switch", LETS_GO + 0.15, "cuff_reach", -4, 0.45, 2600], ["thorn_switch", 8.45, "step_wet", -10, 0.5, 0]]
    # 他背靠玻璃坐下，頭往後靠；她一針一針繼續。
    out += [["thorn_backs", 0.05, "sit_by_glass", 0, 0.35, 0], ["thorn_backs", HEAD, "head_on_glass", 0, 0.15, 0]]
    out += [["thorn_backs", 0.1 + STITCH * k, "yarn_pull", 0.5 * k - 1, -0.35, 0] for k in range(1, 5)]
    out += [["thorn_backs", 4.6, "thunder_far", -4, -0.5, 0]]
    return out


BEDS = {
    "amb_rain_heavy": [["thorn_roof", 0.0, -40], ["thorn_roof", 0.8, -4], ["thorn_roof", 7.7, -5], ["thorn_mother", 0.25, -26], ["thorn_patch", 8.8, -27], ["thorn_answer", 0.2, -7], ["thorn_switch", 8.8, -7], ["thorn_backs", 1.0, -9], ["thorn_backs", 7.0, -20], ["end", 0.0, -40]],
    # 隔著玻璃：雨點打在罩子上。
    "amb_rain_window": [["thorn_roof", 7.5, -40], ["thorn_mother", 0.3, -3], ["thorn_patch", 8.7, -3], ["thorn_answer", 0.3, -14], ["thorn_switch", 8.0, -14], ["thorn_backs", 1.5, -7], ["thorn_backs", 7.0, -9], ["end", 0.0, -40]],
    # 罩子的嗡聲：按到底就往下掉。
    "dome_lamp_hum": [["thorn_roof", 0.5, -30], ["thorn_roof", 7.0, -20], ["thorn_mother", 0.5, -13], ["thorn_patch", 8.5, -13], ["thorn_answer", 0.5, -18], ["thorn_switch", 0.5, -8], ["thorn_switch", DOWN, -7], ["thorn_switch", DOWN + 0.5, -40]],
    "amb_wind": [["thorn_roof", 0.0, -40], ["thorn_roof", 1.0, -10], ["thorn_mother", 0.2, -30], ["thorn_backs", 0.0, -30], ["thorn_backs", 3.0, -14], ["thorn_backs", 7.0, -15], ["end", 0.0, -40]],
}
