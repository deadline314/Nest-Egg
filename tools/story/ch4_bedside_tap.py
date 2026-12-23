"""CH4-2 你好，我是鷺（ST-70；設計 CUTSCENE_PLAN CH4-2）。

鷺走到雨窗邊的棠面前，像第一次見面一樣自我介紹；棠客氣地問她要不要放東西。鷺坐下，敲床頭櫃三下，
棠擱在毛巾上的手跟著敲了三下。凜在門邊看。鷺回頭，用玩笑帶過她每個禮拜都要當一次陌生人。
接著凜才上前，照原本的台詞借取件聯。原本三句台詞與完成旗標不變；新的兩句是鷺的口頭禪「你好，我是鷺。」（照劇本原句，文字檢查逐句豁免）與內容卡寫的玩笑。

舞台（nursing_ward 背景，地面 y=312，演員縮放 2.6 ≈ 89 舞台像素／公尺，門約 2.1 公尺高），由左到右：
病房門（x -52～-8）→ 凜站在門邊 → 藍色塑膠椅，鷺坐在上面、面向右 → 床頭櫃（鷺敲它靠自己這一側）→
棠坐在第四床前、靠雨窗那一側，面向左。背景右緣在 x 704，近景的鏡頭都要停在這之內，所以全部往左擺。
棠是關卡同一張坐姿圖的高解析度版，近側的手另外切開、繞手腕轉（tools/assets/build_ch4_linden_hand.py）。

手搆得到的範圍：鷺坐在 35 像素高的塑膠椅上，肩約在骨盆上方 50、手最遠約 45；敲的點在床頭櫃桌面靠她這邊的角，和肩差不多高。
"""
from __future__ import annotations

from build_ch1_story import actor, cam, face, fade, letterbox, move, pose, sfx, stage, wait
from ch1_closure import say
from ch2_stages import Stage, background, floor_extension, prop_layer

STAGE_ID = "ch4_bedside_tap"
SCENE = "nursing_ward"
FLOOR = 312.0
SCALE = 2.6
WARD_EXPOSURE = "#e0e0e0"   # 中性灰壓一點曝光（不改色調）：白床單上緣原本有 148 個像素 ≥250
FLOOR_EDGE_ROW = 704   # 病房背景在這一列以下是平塗的灰帶；地面延伸從這裡接著亮面地板往下畫

RIN_DOOR_X = 56.0
RIN_TALK_X = 292.0
EGRET_START_X = -64.0  # 整個人在畫面外（左緣 -28）：淡入時不能露出半個身體
EGRET_STAND_X = 352.0     # 站在塑膠椅左邊，對著棠自我介紹
EGRET_SEAT_X = 368.0      # 坐在塑膠椅上（骨盆在椅面中間）
STOOL_X = EGRET_SEAT_X - 13.0
LOCKER_X = 388.0          # 床頭櫃 62×86：鷺的小腿在它前面（她的膝蓋伸到櫃子前），敲它靠自己這邊的桌面
LINDEN_X = 490.0          # 棠的坐姿圖 73×122，臉朝左

LINDEN_W = 448.0          # 高解析度坐姿圖的寬（關卡那張的四倍）
LINDEN_SCALE = SCALE * 28.0 / LINDEN_W
LINDEN_TOP = FLOOR - 47.0 * SCALE
HAND_BOX = (192.0, 412.0)          # 手在坐姿圖上的方框左上角（build_ch4_linden_hand.py 印出來的）
WRIST = (270.3, 428.7)             # 手腕在坐姿圖上的位置：手繞這裡轉
HAND_LIFT = 0.22                   # 手指抬起約 12 度；手底下補過的地方露出來像手的影子

LOCKER_TOP = 256.0                 # 床頭櫃的桌面（貼圖上緣是水壺頂，桌面低 30）
KNOCK = [LOCKER_X + 6.0, LOCKER_TOP - 1.0]    # 桌面靠鷺這一邊的角，水壺在它右邊
KNOCK_BACK = [LOCKER_X + 5.0, LOCKER_TOP - 10.0]

# 鏡頭（y 是鏡頭中心，都在腳底線限制之上；鷺坐著的臉特寫沒有台詞，另給腳底線）
SHOT_ROOM = dict(x=320, y=258, zoom=0.92)      # 整間病房：門、床、雨窗
SHOT_WALK = dict(x=330, y=270, zoom=1.15)      # 鷺往雨窗走
SHOT_MEET = dict(x=398, y=266, zoom=1.05)      # 鷺站著（整個頭在黑邊下）、棠坐著；右緣停在背景圖右緣
SHOT_KNOCK = dict(x=465, y=262, zoom=2.0)      # 鷺的頭與手、床頭櫃、棠的手都在裡面（沒有台詞，另給腳底線）
KNOCK_FEET = 280.0
SHOT_HAND = dict(x=522, y=264, zoom=3.0)       # 棠的手（沒有台詞，用 KNOCK_FEET）
SHOT_FACE = dict(x=388, y=232, zoom=2.4)       # 鷺坐著的臉（沒有台詞）
FACE_FEET = 252.0
SHOT_DOOR = dict(x=182, y=274, zoom=1.3)       # 門邊的凜（整個人；畫面左緣就是背景的左緣）
SHOT_JOKE = dict(x=330, y=277, zoom=1.4)       # 鷺轉頭對凜說笑
SHOT_TALK = dict(x=400, y=271, zoom=1.2)       # 凜上前，三個人

SIT_REASON = "鷺坐在棠旁邊的藍色塑膠椅上，跟她一樣高。"
SIT_SUPPORT = "骨盆落在塑膠椅面 y277，雙腳踩病房地板 y312。"
EGRET_SAG = 0.515   # seat_contact_scan --solve：臀部落在椅面 y277.2

LINDEN_HAND = "linden_hand"
EGRET_HELLO = "妳好，我是鷺。"   # 她的口頭禪（劇本原句、這場的標題）；文字檢查的短子句數在 data/story_lint/exemptions.json 逐句豁免
EGRET_JOKE = "我們每個禮拜都是第一次見面。這樣也不錯，同一個笑話我講給她聽，她每次都會笑。"


def _linden() -> tuple[dict, dict]:
    """棠：身體一張、近側的手一張；手掛在身體的手腕上，prop_move 轉它就是手指抬起、放下。"""
    body = {"kind": "sprite", "id": "linden_body", "path": "res://art/environment/scene_props/ch4_ward/ch4_ward__linden_body.png",
            "pos": [LINDEN_X, round(LINDEN_TOP, 2)], "scale": round(LINDEN_SCALE, 5), "filter": "linear", "source_width": int(LINDEN_W),
            "support": "坐在自己的椅子上，椅腳與鞋底都在病房地板 y312"}
    hand = {"kind": "sprite", "id": LINDEN_HAND, "path": "res://art/environment/scene_props/ch4_ward/ch4_ward__linden_hand.png",
            "pos": [0, 0], "scale": round(LINDEN_SCALE, 5), "filter": "linear", "source_width": 87,
            "pivot": [round(WRIST[0] - HAND_BOX[0], 1), round(WRIST[1] - HAND_BOX[1], 1)],
            "parent_prop": "linden_body", "anchor": list(WRIST), "support": "擱在腿上的毛巾上，手腕接著前臂"}
    return body, hand


STAGE = Stage(
    ident=STAGE_ID, floor=FLOOR, scale=SCALE, shot=(SHOT_ROOM["x"], SHOT_ROOM["y"], SHOT_ROOM["zoom"]),
    layers=(
        {"kind": "gradient", "top": "#1b2023", "bottom": "#2a3032", "parallax": 0.0},
        background(SCENE, WARD_EXPOSURE),
        floor_extension(SCENE, WARD_EXPOSURE, start_row=FLOOR_EDGE_ROW),
        # 雨窗上的雨（背景畫裡也有雨，這層只讓它動）
        {"kind": "rain", "id": "window_rain", "area": [540.0, 24.0, 160.0, 176.0], "count": 60, "opacity": 0.22,
         "wind": 0.04, "color": "#c9d6de"},
        prop_layer("gate_hall", "gate_hall__desk_stool", STOOL_X, FLOOR, SCALE),
        prop_layer(SCENE, "nursing_ward__bedside_locker", LOCKER_X, FLOOR, SCALE),
        *_linden(),
    ),
    furniture=({"id": "visitor_stool", "kind": "low_stool", "rect": [STOOL_X, round(FLOOR - 13.4 * SCALE, 1), 26.0, round(13.4 * SCALE, 1)]},
               {"id": "bedside_locker", "kind": "table", "rect": [LOCKER_X, LOCKER_TOP, 62.4, FLOOR - LOCKER_TOP]}),
)


def _reach(who, to, time=0.3, wait_for=True):
    return dict(do="reach", id=who, hand="front", to=[round(to[0], 1), round(to[1], 1)], time=time, wait=wait_for, angle=0.0)


def _let_go(who, time=0.5, wait_for=True):
    return dict(do="reach", id=who, hand="front", release=True, time=time, wait=wait_for)


def _hand_to(angle, time):
    return dict(do="prop_move", id=LINDEN_HAND, angle=angle, time=time, wait=True)


def _egret_face(expression, sitting=True):
    """換鷺的表情（gentle＝眼皮低一點、閉著嘴的淺笑；空字串＝她平常歪一邊的笑）。姿勢不變。"""
    if sitting:
        return dict(pose("egret", "sit", pose_reason=SIT_REASON, pose_support=SIT_SUPPORT), expression=expression)
    return dict(pose("egret", "idle"), expression=expression)


def _knocks():
    """鷺用指節敲床頭櫃三下，跟關卡裡示範的節奏一樣。"""
    steps = []
    for index in range(3):
        steps += [_reach("egret", KNOCK, time=0.1), sfx("step_wood", -13), _reach("egret", KNOCK_BACK, time=0.14)]
        if index < 2:
            steps.append(wait(0.06))
    return steps


def _linden_taps():
    """棠擱在毛巾上的手跟著敲三下：手指抬起、落下，落在毛巾上的聲音很輕。"""
    steps = []
    for index in range(3):
        steps += [_hand_to(HAND_LIFT, 0.16), wait(0.05), _hand_to(0.0, 0.09), sfx("brush_cloth", -22)]
        if index < 2:
            steps.append(wait(0.1))
    return steps


def bedside_steps():
    """病房全景 → 鷺走到棠面前（凜停在門邊）→「你好，我是鷺。」→ 棠問要不要放東西 → 鷺坐下 →
    敲床頭櫃三下，停一下，棠的手跟著敲三下 → 鷺的臉 → 門邊的凜 → 鷺轉頭說笑 → 凜上前借取件聯。"""
    return (
        fade(1.0, 0.0),
        stage(STAGE_ID, SHOT_ROOM["x"], SHOT_ROOM["y"], zoom=SHOT_ROOM["zoom"], fade_in=0.0, feet=FLOOR),
        dict(actor("egret", "egret", EGRET_START_X, FLOOR, facing=1, scale=SCALE, seat_sag=EGRET_SAG),
             layer=1, hands_still=True, expression="gentle"),
        dict(actor("rin", "rin", EGRET_START_X - 16.0, FLOOR, facing=1, scale=SCALE), layer=0, hands_still=True),
        letterbox(), fade(0.0, 1.6), wait(0.8),
        # 鷺先進門，一路走到雨窗邊；凜跟進來，停在門邊
        cam(**SHOT_WALK, t=4.4),
        move("egret", EGRET_STAND_X, FLOOR, t=4.46, wait_for=False),
        wait(0.6),
        move("rin", RIN_DOOR_X, FLOOR, t=1.6),
        wait(1.0),
        cam(**SHOT_MEET, t=1.2), wait(0.5),
        say("egret", EGRET_HELLO),
        wait(0.5),
        say("linden", "妳好，東西幫我放桌上就好。我右手比較拿得穩。"),
        # 鷺沒有東西要放；她坐到椅子上，跟棠一樣高
        move("egret", EGRET_SEAT_X, FLOOR, t=0.9, then="sit", pose_reason=SIT_REASON, pose_support=SIT_SUPPORT),
        wait(0.3),
        cam(**SHOT_KNOCK, t=1.2, feet=KNOCK_FEET), wait(0.5),
        *_knocks(),
        _let_go("egret", time=0.4, wait_for=False),
        wait(0.9),
        # 棠的手跟著敲：切到手的近景
        cam(**SHOT_HAND, t=0.0), wait(0.5),
        *_linden_taps(),
        wait(1.2),
        # 鷺看著那隻手（沒有台詞，鏡頭可以只取她坐著的臉）
        cam(**SHOT_FACE, t=0.0, feet=FACE_FEET), wait(2.2),
        # 門邊的凜
        cam(**SHOT_DOOR, t=0.0, feet=FLOOR), wait(2.0),
        # 鷺轉過身來對凜說笑，臉回到她平常的笑
        face("egret", -1), _egret_face(""),
        cam(**SHOT_JOKE, t=0.0), wait(0.4),
        say("egret", EGRET_JOKE),
        wait(0.6),
        # 凜這才上前，照原本的話借取件聯；鷺轉回去陪棠
        face("egret", 1), _egret_face("gentle"),
        cam(**SHOT_TALK, t=1.6),
        move("rin", RIN_TALK_X, FLOOR, t=2.2),
        say("rin", "我是凜。……護士說妳的床頭櫃裡有一張取件聯，可以借我看嗎？"),
        say("linden", "凜。……好像是放在下層吧，可是我忘記要怎麼開了。護士怕我忘記，在走廊跟窗邊都有放教學。"),
        wait(0.8),
        fade(1.0, 1.6),
    )


def add_bedside(source, *, when, completion):
    """取代原本只有對話框的 ch4_t_linden_meet：同一個 id、觸發與完成旗標，改成病房舞台的演出。"""
    source.add("ch4_t_linden_meet", "03", steps=bedside_steps(), when=when, mode="animated", completion=completion)
