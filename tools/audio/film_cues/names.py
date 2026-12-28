"""名字傳出去（ST-99，第六章從屋頂回到廣場）的聲音表。鏡頭裡的秒數對的是 game/cutscene/film/shot_names_*.gd。

插頭推到底「喀」一聲，電流聲上來，音樂跟著進來，一鏡比一鏡滿；念到小販太太的名字，音樂一下子收掉，只剩雨。
名字沒有真人配音，用話筒裡聽不清楚的人聲，一個字一聲；離喇叭越遠越悶。
"""

GAIN = -6.4         # 固定住，換音樂時雨和其他聲音不變

TOUCH, CLICK, POWER = 1.15, 1.95, 2.35
SHAKES = 0.55
STALL_NAME, TURNS = 1.70, 2.95
SHOP_HEARS = 1.35
WALL_HEARS, DROPS_AT, LISTENS = 0.95, 2.25, 4.15
HERS = 5.90                       # 小販太太的名字
CRUSH, LEAVES, STEP = 2.45, 3.15, 0.56
CALLS = 2.30
QUEUE, HAWKER, LINE = "names_queue", "names_hawker", "names_line"

# 結局的曲子 The Final Battle（CC0），和「上屋頂」長桿落地是同一段。一小節 3 秒，正好對上鏡頭：
# 接頭通電放開頭安靜的三小節，麵攤那一鏡接 104.5 秒，窗邊那一鏡再上去一層，隊伍抬頭是最滿的 121.5 秒；念到她的名字剛好收掉。
FINAL_BATTLE = "assets_src/raw/audio/music/oga_the-final-battle/the_final_battle.ogg"
MUSIC = [
    ["names_plug", POWER + 0.02, FINAL_BATTLE, -3.0, 0.37, 9.1, 0.6],
    ["names_stall", -0.08, FINAL_BATTLE, -4.0, 104.42, 121.5 + HERS, 0.1],
]


def spoken(shot: str, at: float, count: int, db: float, pan: float, lowpass: int, pace: float = 0.27) -> list:
    """一個字一聲。"""
    return [[shot, at + pace * k + (0.05 if k else 0.0), "phone_voice", db - 0.8 * (k % 2), pan, lowpass] for k in range(count)]


def before() -> list:
    """前五鏡：兩個版本都一樣。"""
    out = [["names_plug", 0.25, "brush_cloth", -7, -0.2, 2600], ["names_plug", TOUCH, "key_set", -13, 0, 3000], ["names_plug", TOUCH + 0.18, "key_set", -16, 0, 2600]]
    out += [["names_plug", CLICK, "latch_bolt", 3, 0, 0], ["names_plug", CLICK + 0.02, "switch", -2, 0, 0], ["names_plug", POWER, "power_up", -9, 0.1, 1800], ["names_plug", POWER + 0.15, "radio_on", -8, 0.1, 0]]
    out += [["names_plug", at, "basement_drip", -10, pan, 0] for at, pan in ((0.7, 0.4), (1.6, -0.5), (3.3, 0.5), (4.7, -0.3))]
    out += [["names_fall", SHAKES, "basement_drip", -4, -0.3, 0], ["names_fall", SHAKES + 0.13, "basement_drip", -7, 0.2, 0], ["names_fall", SHAKES + 0.30, "basement_drip", -8, 0.0, 0]]
    out += spoken("names_fall", 1.35, 3, -3, 0.1, 2600)
    # 麵攤：筷子碰碗，名字念出來以後就停了。
    out += [["names_stall", 0.35, "dinner_chopsticks", 0, 0.5, 0], ["names_stall", 1.15, "film_stall_bowl", -2, 0.5, 0], ["names_stall", 0.2, "radio_playing", -4, 0.05, 0]]
    out += spoken("names_stall", STALL_NAME, 3, 0, 0.05, 0)
    out += [["names_stall", TURNS + 0.12, "switch", -14, -0.3, 2000]]
    # 當鋪：門外面悶悶的一聲，布擦過桌面。
    out += spoken("names_shop", SHOP_HEARS, 3, -7, 0.6, 520)
    out += [["names_shop", SHOP_HEARS + 0.95, "brush_cloth", -7, -0.1, 1800], ["names_shop", SHOP_HEARS + 1.5, "walkway_creak", -18, -0.1, 900]]
    # 一面牆：名字一個疊一個，聽得出是名字，聽不清楚是誰。
    out += [["names_wall", 0.12, "film_stall_bowl", -8, 0.3, 0], ["names_wall", 0.5, "mat_water", -14, 0.35, 3000]]
    for k, (at, pan) in enumerate(((0.35, -0.5), (1.45, -0.4), (2.35, 0.2), (3.0, -0.6), (3.5, 0.5), (4.1, -0.2), (4.65, 0.6), (5.2, -0.5))):
        out += spoken("names_wall", at, 3, -6 + 0.5 * k, pan, 1400 + 200 * k, 0.25)
    return out


def events() -> list:
    out = before()
    out += [e for k, at in enumerate((0.25, 1.35, 2.5, 3.6)) for e in spoken(QUEUE, at, 3, -5, (-0.6, -0.4, -0.7, -0.5)[k], 2600, 0.26)]
    out += spoken(QUEUE, HERS, 3, 2, -0.5, 0, 0.36)
    out += [[QUEUE, HERS + 1.55, "film_gasp", -14, -0.1, 1800, 0.55]]
    out += [[HAWKER, CRUSH - 0.05, "foley_paper", 4, 0.2, 0], [HAWKER, CRUSH + 0.14, "foley_paper", -2, 0.2, 0]]
    out += [[HAWKER, LEAVES + STEP * (k + 0.9), "step_wet", -4 - 2.5 * k, 0.2 + 0.25 * k, 0] for k in range(3)]
    out += [[LINE, at, "step_wet", db, pan, 2400] for at, db, pan in ((0.1, -13, 0.7), (0.66, -17, 0.8))]
    return out + kiosk(LINE)


def kiosk(line: str) -> list:
    """申請機叫號：嗶一聲，三個字。"""
    return [[line, CALLS - 0.12, "beep", -10, -0.7, 0]] + spoken(line, CALLS + 0.05, 3, -5, -0.7, 1800, 0.30)


BEDS = {
    "amb_rain_heavy": [["names_plug", 0.0, -34], ["names_plug", 0.4, -11], ["names_fall", 0.5, -10], ["names_fall", 4.8, -6], ["names_stall", 0.05, -22], ["names_stall", 5.9, -22], ["names_shop", 0.05, -36], ["names_wall", 0.0, -36], ["names_wall", 0.1, -11], ["names_wall", 5.9, -12], [QUEUE, 0.1, -9], [QUEUE, HERS, -11], [QUEUE, HERS + 0.8, -5], [LINE, 3.0, -5], ["end", 0.0, -9]],
    "amb_rain_canopy": [["names_fall", 4.6, -40], ["names_stall", 0.1, -6], ["names_stall", 5.8, -6], ["names_shop", 0.05, -40]],
    "amb_rain_window": [["names_stall", 5.9, -40], ["names_shop", 0.1, -10], ["names_shop", 4.8, -10], ["names_wall", 0.05, -40]],
    "amb_wind": [["names_plug", 0.0, -30], ["names_plug", 0.6, -13], ["names_fall", 0.8, -11], ["names_fall", 3.6, 0], ["names_fall", 4.95, 1], ["names_stall", 0.08, -34]],
    "lamp_buzz": [["names_plug", POWER, -40], ["names_plug", POWER + 0.1, -15], ["names_plug", 5.8, -11], ["names_fall", 0.6, -14], ["names_fall", 2.0, -40]],
}
