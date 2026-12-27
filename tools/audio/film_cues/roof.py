"""上屋頂（ST-99，第六章打棘之前）的聲音表。鏡頭裡的秒數對的是 game/cutscene/film/shot_roof_*.gd。

樓梯間只有水聲和喇叭的沙沙聲；門一推開，雨整片進來。她哼的《借傘謠》從罩子裡傳出來，扣上那一下就斷。
最響的是長桿落地，音樂從那一下進來。
"""

LOUDEST = -20.0      # 長桿落地

STEPS = tuple((n - 0.35) * 1.12 for n in range(1, 6))
GIVES, STOPS = 0.62, 1.62                     # 門鬆開、推到底
FLASH = 0.85
DARK = (1.75, 2.05, 2.40, 2.75)               # 哪一秒熄一區
LAID, LETS_GO, TOUCH, LIFT = 1.2, 1.75, 3.75, 4.2
DOOR_HEARD = 0.75
MEETS, CLICK, TESTS = 1.55, 2.25, (3.0, 3.38)
STRIKE = 2.35
BACK_ON = (2.75, 3.20, 3.55, 3.90, 4.35, 4.70, 5.15, 5.55)

# 音樂用棘現在的戰鬥曲開頭；換新曲時只改檔名。
MUSIC = [["roof_strike", STRIKE, "audio/music/boss_thorn.ogg", -5.0]]


def events() -> list:
    out = [["roof_stairs", at, "film_wade_step", -3 + 0.5 * k, 0.05, 0] for k, at in enumerate(STEPS)]
    out += [["roof_stairs", at + 0.12, "step_metal", -16, 0.05, 1800] for at in STEPS]
    out += [["roof_stairs", at, "basement_drip", -4, pan, 0] for at, pan in ((0.9, -0.5), (2.6, 0.6), (4.1, -0.7), (5.2, 0.3))]
    # 門：先吃力，鬆開，撞到底。
    out += [["roof_door", 0.12, "walkway_creak", -2, 0.3, 0], ["roof_door", 0.40, "walkway_creak", -5, 0.3, 1800], ["roof_door", GIVES, "door_steel_open", 2, 0.35, 0], ["roof_door", STOPS, "gate_bar_down", -1, 0.45, 2600]]
    out += [["roof_flash", FLASH + 0.35, "thunder", 0, 0.3, 0], ["roof_flash", FLASH + 0.55, "thunder_near", -7, 0.2, 0]]
    out += [["roof_flash", at, "switch", -10, pan, 1600] for at, pan in zip(DARK, (-0.7, 0.7, -0.4, 0.1))]
    out += [["roof_flash", DARK[-1] + 0.05, "gate_power_down", -6, 0, 1200]]
    # 手：毛線、他的袖子、鑰匙。
    out += [["roof_hands", LAID - 0.35, "brush_cloth", -2, -0.1, 0], ["roof_hands", LETS_GO + 0.25, "brush_cloth", -7, -0.3, 2600], ["roof_hands", LETS_GO + 1.1, "brush_cloth", -7, -0.1, 3200]]
    out += [["roof_hands", TOUCH + 0.05, "key_set", -8, 0.2, 0], ["roof_hands", LIFT + 0.05, "key_drop", -9, 0.2, 0], ["roof_hands", LIFT + 0.75, "key_set", -13, 0.1, 0], ["roof_hands", LIFT + 1.5, "key_set", -17, 0.0, 0]]
    out += [["roof_look", DOOR_HEARD, "door_steel_close", -7, -0.8, 1500]]
    # 玻璃門：滑過來、碰到、扣上、拉兩下。
    out += [["roof_latch", 0.15, "door_slide", -9, -0.2, 2400], ["roof_latch", MEETS, "janus_glass_slap", -9, -0.05, 2200], ["roof_latch", CLICK, "latch_bolt", 4, 0, 0]]
    out += [["roof_latch", at + 0.12, "gate_bar_up", -16, 0, 2000] for at in TESTS]
    # 鑰匙扣上、桿子落地、一區一區來電。
    out += [["roof_strike", 0.05, "latch_bolt", -4, -0.1, 0], ["roof_strike", 0.12, "key_set", -5, -0.1, 0], ["roof_strike", 0.75, "key_set", -13, -0.1, 0]]
    out += [["roof_strike", STRIKE, "land_metal", 7, -0.1, 0], ["roof_strike", STRIKE, "haul_set_down", 5, -0.1, 0], ["roof_strike", STRIKE + 0.02, "film_wade_step", 2, -0.1, 0], ["roof_strike", STRIKE + 0.3, "key_set", -14, -0.1, 0]]
    out += [["roof_strike", at, "switch", -8, pan, 2200] for at, pan in zip(BACK_ON, (0.2, -0.3, -0.5, 0.4, -0.7, 0.6, -0.9, 0.9))]
    return out


BEDS = {
    "amb_rain_heavy": [["roof_stairs", 0.0, -34], ["roof_stairs", 5.5, -26], ["roof_door", GIVES, -24], ["roof_door", STOPS, -6], ["roof_flash", 5.8, -7], ["roof_hands", 0.3, -15], ["roof_hands", 6.3, -15], ["roof_look", 0.2, -8], ["roof_latch", 4.4, -7], ["roof_strike", STRIKE, -8], ["end", 0.0, -13]],
    "amb_rain_roof": [["roof_stairs", 0.0, -40], ["roof_stairs", 0.8, -9], ["roof_door", GIVES, -9], ["roof_door", STOPS, -40]],
    "amb_drip": [["roof_stairs", 0.0, -30], ["roof_stairs", 0.6, -4], ["roof_door", 0.5, -6], ["roof_door", 1.5, -40]],
    # 頂樓那支喇叭只剩雜音。
    "ch2_radio_static": [["roof_stairs", 0.0, -40], ["roof_stairs", 0.9, -21], ["roof_stairs", 5.6, -15], ["roof_door", 0.6, -20], ["roof_door", 1.8, -40]],
    "amb_wind": [["roof_door", GIVES, -40], ["roof_door", 1.3, -3], ["roof_flash", 1.0, -9], ["roof_flash", 6.0, -12], ["roof_hands", 0.3, -22], ["roof_look", 0.3, -14], ["roof_strike", 0.0, -11], ["end", 0.0, -14]],
    # 罩子裡的燈和她哼的歌；扣上那一下全部斷掉。
    "lamp_buzz": [["roof_flash", 3.0, -40], ["roof_flash", 5.8, -17], ["roof_hands", 0.4, -11], ["roof_look", 0.2, -17], ["roof_latch", CLICK, -13], ["roof_latch", CLICK + 0.05, -40]],
    "song_borrowed_umbrella": [["roof_flash", 2.9, -40], ["roof_flash", 4.6, -13], ["roof_hands", 0.4, -5], ["roof_hands", 6.3, -5], ["roof_look", 0.2, -10], ["roof_latch", 0.3, -8], ["roof_latch", CLICK, -8], ["roof_latch", CLICK + 0.04, -60]],
}
