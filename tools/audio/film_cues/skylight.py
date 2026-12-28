"""天光（ST-99 第四部，全劇最後一支短片）的聲音表。鏡頭裡的秒數對的是 game/cutscene/film/shot_sky_*.gd。

音樂就是主選單那一首：屋頂上小聲進來，推開窗那一下才整個打開（高八度和低八度各疊一層），掉回屋頂又收小，接主選單。
雨從屋頂往上越來越小，第四扇窗以前就沒有了；穿進雲裡只剩風。每扇窗只有一個聲音，光掉下來時倒著很快再出現一次。
"""

GAIN = -3.0
TUNE = "audio/music/menu_dark.ogg"

BOWL, CORD, OFF = 2.05, 2.75, 3.25                      # 碗放下、手抬起來、關燈
KNOCKS = (10.9, 11.25, 11.6, 12.75, 13.1, 13.45)        # 棠敲桌子
SLIPPER = 16.1
OPENS = 1.55                                            # 窗推開那一下
FALLS = {"w4": 0.35, "w3": 1.0, "w2": 1.65, "w1": 2.3}  # 光經過每扇窗的時間


def events() -> list:
    out = [["sky_blanket", at, "basement_drip", -4, 0.5, 0] for at in (0.4, 1.9)] + [["sky_latch", 1.0, "basement_drip", -8, -0.4, 0], ["sky_door", 1.5, "basement_drip", -5, -0.4, 0]]
    out += [["sky_blanket", 0.55, "brush_cloth", 6, 0.1, 0], ["sky_latch", 0.35, "latch_bolt", -12, 0, 2400]]
    out += [["sky_door", 0.2, "step_wood", -3, 0.3, 0], ["sky_door", 1.05, "door_wood_close", -3, 0.4, 0]]
    out += [["sky_roof", 0.15, "step_wet", -10, 0, 0], ["sky_roof", 1.1, "coat_wet_off", -14, 0, 0], ["sky_roof", 1.35, "sit_by_glass", -14, 0, 1800]]
    out += [["sky_rise", BOWL - 0.05, "film_stall_bowl", 0, 0.1, 0], ["sky_rise", OFF, "switch", 3, 0.1, 0]]
    out += [["sky_rise", at, "mat_wood", -4 if k % 3 else -2, 0.2, 2600] for k, at in enumerate(KNOCKS)]
    out += [["sky_rise", SLIPPER - 0.45, "brush_cloth", 0, 0, 0]]
    out += [["sky_book", 0.2, "book_page_turn", 8, 0, 0], ["sky_book", 1.5, "foley_paper", -4, 0, 0], ["sky_window", OPENS - 0.25, "door_wood_open", -8, 0.1, 0]]
    # 光掉下來：剛才的聲音倒著、很短
    out += [["sky_fall", FALLS["w4"], "brush_cloth", -8, 0, 0], ["sky_fall", FALLS["w3"], "mat_wood", -10, 0.2, 2600], ["sky_fall", FALLS["w1"], "switch", -6, 0.1, 0]]
    return out


BEDS = {
    "amb_rain_roof": [["sky_blanket", 0.0, -40], ["sky_blanket", 0.6, -10], ["sky_door", 0.4, -10], ["sky_door", 0.7, -3], ["sky_door", 1.1, -11], ["sky_roof", 0.1, 0], ["sky_rise", 0.0, 0], ["sky_rise", 6.0, -5], ["sky_rise", 10.0, -12], ["sky_rise", 14.5, -40], ["sky_fall", 1.6, -40], ["sky_fall", 3.2, -8], ["sky_face", 1.0, -9], ["end", 0.0, -30]],
    "lamp_buzz": [["sky_blanket", 0.0, -40], ["sky_blanket", 0.5, -26], ["sky_door", 1.9, -24], ["sky_roof", 0.0, -40]],
    "amb_wind": [["sky_roof", 0.0, -40], ["sky_roof", 0.5, -20], ["sky_rise", 12.0, -18], ["sky_rise", 17.0, -10], ["sky_cloud", 0.6, 3], ["sky_cloud", 2.6, 3], ["sky_book", 0.0, -30], ["sky_window", OPENS, -26], ["sky_window", OPENS + 0.3, -9], ["sky_fall", 0.3, -7], ["sky_fall", 3.2, -18], ["end", 0.0, -40]],
}

# [鏡頭, 第幾秒, 曲子, 分貝, 從曲子的第幾秒, 到第幾秒, 淡入幾秒, 幾倍速]
MUSIC = [
    ["sky_roof", 2.2, TUNE, -8.0, 0.0, 21.8, 5.0, 1.0],
    ["sky_window", OPENS, TUNE, -2.0, 40.0, 49.6, 0.25, 1.0],
    ["sky_window", OPENS, TUNE, -7.0, 40.0, 59.2, 0.5, 2.0],
    ["sky_window", OPENS, TUNE, -5.0, 40.0, 44.8, 0.25, 0.5],
]
