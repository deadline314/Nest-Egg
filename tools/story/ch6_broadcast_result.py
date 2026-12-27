"""6.07 隊伍還在（NE-568）：屋頂的事結束後，名單播到城裡；之後廣場的喇叭、廣播牌、牆上的公共稿和排隊的女人都照結果換。

從屋頂下到前庭先看「名字傳出去」（ST-99，data/films/names.json）：控制室留了線，名字念完，小販離開隊伍；
電話轉給了凜，念到一半就斷了，他還在排（names_cut.json）。看完或跳過都一次寫入兩個旗標（SETTLED＝有結果了、COMPLETE＝三頁都播完）。
廣播牌與公共稿只畫播出去的頁（tools/assets/build_ch6_broadcast_insert.py）；圖上只有編號與格子；
牌子的標題、欄名和總數由遊戲照語言寫在圖上（總數照 ch6_broadcast_pages.py 的格子算），其他文字都在字幕裡。
舞台、隊伍和鏡頭沿用 CH6-1（ch6_plaza_speaker.py）。
"""
from __future__ import annotations

from build_ch1_story import cam, fade, letterbox, sfx, stage, wait
from ch1_closure import Quest, QuestStep, all_of, flag, negate, say, set_flag
from ch2_stages import Stage
import ch6_broadcast_pages as pages_of
import ch6_plaza_speaker as plaza
from ch6_control_station_story import DECIDED, RELAYED

ROOF = "ch6_roof_resolved"             # 屋頂的事已結束：只由 NE-567 寫，這裡只讀
SETTLED = "ch6_broadcast_settled"      # 播出有結果了
COMPLETE = "ch6_broadcast_complete"    # true＝三頁都播完；false＝播出中斷，待續
INTERCOM, BOARD, SHEET, NURSE = "plaza_intercom", "plaza_board", "plaza_sheet", "queue_nurse"
YARD, FILM = "yard_gauge", "names_film"      # 前庭的水位尺（任務指到這裡）；前庭一進門的觸發點
TALK = "ch6_t_broadcast_result_queue"
WOMAN = "queue_woman"                  # 名牌只寫「排隊的女人」；人就是 CH6-1 隊伍裡蹲著的那一位

ART = "res://art/environment/scene_props/ch6_broadcast/ch6_broadcast__%s_%d.png"
INSERT_POS, INSERT_SCALE = (0.0, 0.0), 0.5     # 1280×720 鋪滿 640×360 的舞台
INSERT_VIEW = (320.0, 183.0, 0.87)             # 標題到最後一列都落在上黑邊和對話框之間


LED = "#d6f0ff"
TITLE = ("第十七批復原名單", "17番の組　復元の名簿", "Batch 17 Restoration List")
HEADS = (("姓名", "名前", "Name"), ("復原費", "復元費", "Fee"), ("付款人", "支払人", "Payer"))
EMPTY_BOX = ("空格是本人還沒同意公開", "空欄は、本人がまだ公開に同意していない", "Empty box: person hasn't agreed yet")
WAITING = ("還沒播出", "まだ放送していない", "Not broadcast yet")
DIGITS = "零一二三四五六七八九"


def _number(value: int) -> str:
    """兩位數以內的中文數字（十五、九）。"""
    tens, ones = divmod(value, 10)
    return ("" if tens < 2 else DIGITS[tens]) + ("十" if tens else "") + (DIGITS[ones] if ones or not tens else "")


def _total(pages: int) -> tuple[str, str, str]:
    if not pages:
        return WAITING
    rows, full = pages_of.totals(pages)
    return (f"{_number(rows)}筆，{_number(full)}筆三格都公開", f"{_number(rows)}件のうち、{_number(full)}件は全部公開",
            f"{rows} entries, {full} fully public")


def _writing(ident: str, words: tuple[str, str, str], x: float, y: float, size: float, width: float, **extra) -> dict:
    """圖上的位置（1280×720 的像素，y 是字的底線）換成舞台座標。"""
    zh, ja, en = words
    return {"kind": "writing", "id": ident, "text": zh, "ja": ja, "en": en, "pos": [round(x * INSERT_SCALE, 1), round(y * INSERT_SCALE, 1)],
            "size": size, "width": width, "color": LED, **extra}


def _board_writing() -> tuple[tuple[dict, ...], tuple]:
    """（文字圖層, 亮幾頁時哪些字看得到）。"""
    left, top, right, bottom = pages_of.BOARD
    layers = [_writing("title", TITLE, (left + right) / 2, pages_of.TITLE_BOTTOM - 17, 16, 400, align="center"),
              _writing("empty_box", EMPTY_BOX, right - 26 - 440, bottom - 24, 11, 220)]
    shown = {}
    for page in range(len(pages_of.PAGES)):
        for column, words in enumerate(HEADS):
            ident = f"head_{page + 1}_{column + 1}"
            layers.append(_writing(ident, words, pages_of.column_centre(page, column), pages_of.TITLE_BOTTOM + 48, 12, 39, align="center"))
            shown[ident] = lambda count, page=page: count > page
    for total in range(len(pages_of.PAGES) + 1):
        layers.append(_writing(f"total_{total}", _total(total), left + 26, bottom - 22, 15, 330))
        shown[f"total_{total}"] = lambda count, total=total: count == total
    return tuple(layers), tuple((f"pages_{count}", {"layers": {ident: float(rule(count)) for ident, rule in shown.items()}})
                                for count in range(len(pages_of.PAGES) + 1))


def _insert(ident: str, name: str, states: tuple[int, ...], writing: tuple[dict, ...] = (), light_states: tuple = ()) -> Stage:
    first, *others = states
    return Stage(ident=ident, floor=330.0, scale=1.0, shot=INSERT_VIEW, light_states=light_states, layers=(
        {"kind": "gradient", "top": "#04050c", "bottom": "#04050c", "parallax": 0.0},
        {"kind": "sprite", "id": name, "path": ART % (name, first), "pos": list(INSERT_POS), "scale": INSERT_SCALE,
         "source_width": 1280, "filter": "linear", "lighting": "baked",
         "states": {f"pages_{count}": {"path": ART % (name, count)} for count in others}},
        *writing,
    ))


BOARD_STAGE = _insert("ch6_broadcast_board", "board", (0, 1, 2, 3), *_board_writing())
SHEET_STAGE = _insert("ch6_public_sheet", "sheet", (0, 1, 3))


def _close(insert: Stage, name: str, pages: int, fade_in: float = 0.4) -> tuple[dict, ...]:
    scene = stage(insert.ident, *INSERT_VIEW, fade_in=fade_in)
    if pages:
        scene["props"] = {name: {"state": f"pages_{pages}"}}
    return (scene, _board_words(pages)) if insert is BOARD_STAGE else (scene,)


def _board_words(count: int) -> dict:
    """牌子上的欄名與總數換成亮 count 頁時的樣子。"""
    return {"do": "fx", "kind": "lights", "state": f"pages_{count}", "time": 0.0}


def _light_page(count: int) -> tuple[dict, ...]:
    return ({"do": "prop", "id": "board", "state": f"pages_{count}"}, _board_words(count), sfx("switch", -20.0))


def _speaker() -> list[dict]:
    return plaza._shot(plaza.SHOT_SPEAKER, 0.8)


def _waiting(steps: list[dict]) -> list[dict]:
    """名字念完了，小販已經離開隊伍；念到一半斷掉的話他還在排。"""
    return [step for step in steps if step.get("id") != plaza.HAWKER]


def _complete_steps() -> tuple[dict, ...]:
    """喇叭：名單念完了 → 廣播牌三頁一頁一頁亮起來 → 廣場上的隊伍沒有散。"""
    return (
        *_speaker(), letterbox(), wait(1.0),
        say("su", "三頁我都念完了。如果想知道自己的那一筆，可以到廣場來問我。"),
        *_close(BOARD_STAGE, "board", 0), wait(0.6),
        *_light_page(1), wait(0.7), *_light_page(2), wait(0.7), *_light_page(3), wait(3.2),
        *_waiting(plaza._shot(plaza.SHOT_WIDE, 0.8)), wait(2.2),
        fade(1.0, 0.8),
    )


def _interrupted_steps() -> tuple[dict, ...]:
    """喇叭：後兩頁沒播 → 廣播牌只亮第一頁，喇叭重播那一段，雜訊切斷 → 播出中斷，待續 → 隊伍沒有散。"""
    return (
        *_speaker(), letterbox(), wait(1.0),
        say("su", "剛才訊號斷掉了，後面兩頁沒有播出去。我會再找時間重新播一次。"),
        *_close(BOARD_STAGE, "board", 0), wait(0.6),
        *_light_page(1), wait(0.5),
        say("su", "第一頁我再念一次，有名字、復原費，還有是誰幫他付的。"),
        sfx("ch2_radio_static", -6.0), wait(1.6),
        say("label", "播出中斷，待續"),
        *plaza._shot(plaza.SHOT_WIDE, 0.8), wait(2.2),
        fade(1.0, 0.8),
    )


SHOT_ASK = dict(x=196, y=237, zoom=2.0, feet=235)     # 蹲著的兩個人胸口以上都在對話框上面
ASK_X = plaza.NURSE_X - 67.0      # 凜蹲在隊伍前面，和蹲著的女人平視；兩張臉之間留半個人寬


def _queue_steps() -> tuple[dict, ...]:
    """凜蹲到她面前、手擱在自己膝上問；女人先抬頭看她，再回答。"""
    scene, rin, *people = plaza._shot(SHOT_ASK, 0.6)
    people = [{**step, "speaker": WOMAN} if step["do"] == "actor" and step["id"] == NURSE else step for step in people]
    hawker = [step for step in people if step.get("id") == plaza.HAWKER]
    return (
        scene, {**rin, "pos": [ASK_X, plaza.FLOOR], "hands_still": True, "pose": "squat",
                "pose_reason": "和蹲著的人平視說話", "pose_support": "雙腳踩在廣場地面"},
        *(dict(do="reach", id="rin", hand=hand, space="actor", to=[-at[0], at[1]], time=0.0, wait=True) for hand, at in plaza.KNEES.items()),
        *_waiting(people), dict(do="branch", when=negate(flag(COMPLETE)), steps=hawker), letterbox(), wait(0.8),
        say("rin", "妳剛剛有聽到廣播嗎？這樣妳還要排？"),
        dict(do="gesture", id=NURSE, name="chin_up"), wait(0.4),
        say(WOMAN, "我有聽到。可是他還沒有回來，我還是要排。"),
        wait(1.8),
        fade(1.0, 0.8),
    )


def _reading(insert: Stage, name: str, pages: int, *lines: str) -> tuple[dict, ...]:
    return (*_close(insert, name, pages), wait(0.4), *(say("label", line) for line in lines))


COLUMNS = ("第一格是姓名，本人同意才念。", "第二格是復原費。", "第三格是誰替他付。", "空著的格子，本人還沒同意公開。")
GUIDE_HEAD, GUIDE_ROWS, PAGES_SPOT = (190.0, 120.0), (190.0, 162.0), (384.0, 150.0)


def _sheet_steps(pages: int, beside: str = "") -> tuple[dict, ...]:
    """公共稿：先看欄位對照的三格，再看空格是什麼；有播出去的頁就把鏡頭帶過去。"""
    steps = [*_close(SHEET_STAGE, "sheet", pages), wait(0.4), cam(*GUIDE_HEAD, zoom=1.7, t=1.0, wait_for=True),
             *(say("label", line) for line in COLUMNS[:3]), cam(*GUIDE_ROWS, zoom=1.7, t=0.8, wait_for=True), say("label", COLUMNS[3])]
    if beside:
        steps += [cam(*PAGES_SPOT, zoom=1.25, t=1.2, wait_for=True), say("label", beside)]
    return tuple(steps)


def add_broadcast_result(source, dispatch):
    roof, decided, relayed = flag(ROOF), flag(DECIDED), flag(RELAYED)
    settled, complete = flag(SETTLED), flag(COMPLETE)
    pending = (roof, decided, negate(settled))
    film = dict(mode="animated", silence_music=True, ambience_only="amb_rain", budget=60.0)
    source.speakers[WOMAN] = {"name": "排隊的女人", "name_en": "Woman in Line", "name_ja": "列に並ぶ女の人", "color": "#cfc8b8",
                              "portrait": "res://art/portraits/nurse.png"}

    source.add("ch6_t_names", "6.07", steps=[{"do": "film", "id": "names"}], title="第六章　名字傳出去",
               when=all_of(*pending, negate(relayed)), completion=(set_flag(COMPLETE), set_flag(SETTLED)), **film)
    source.add("ch6_t_names_cut", "6.07", steps=[{"do": "film", "id": "names_cut"}], title="第六章　名字念到一半",
               when=all_of(*pending, relayed), completion=(set_flag(COMPLETE, False), set_flag(SETTLED)), **film)
    dispatch[FILM] = ["ch6_t_names", "ch6_t_names_cut"]
    source.add("ch6_t_broadcast_result_complete_again", "6.07", steps=_complete_steps(), mode="animated",
               when=all_of(settled, complete))
    source.add("ch6_t_broadcast_result_interrupted_again", "6.07", steps=_interrupted_steps(), mode="animated",
               when=all_of(settled, negate(complete)))
    source.add("ch6_t_broadcast_result_undecided", "6.07", (("label", "回控制台，決定電話要不要轉過去。"),), mode="animated",
               when=all_of(roof, negate(decided)))
    dispatch[INTERCOM] = ["ch6_t_broadcast_result_complete_again", "ch6_t_broadcast_result_interrupted_again",
                          "ch6_t_broadcast_result_undecided", *dispatch[INTERCOM]]

    source.add("ch6_t_board_complete", "6.07", steps=_reading(BOARD_STAGE, "board", 3, "三頁名單都播出去了。"),
               mode="animated", when=all_of(settled, complete))
    source.add("ch6_t_board_interrupted", "6.07", steps=_reading(BOARD_STAGE, "board", 1, "播出中斷，待續", "牌子上只有播出去的第一頁。"),
               mode="animated", when=all_of(settled, negate(complete)))
    source.add("ch6_t_board_waiting", "6.07", steps=_reading(BOARD_STAGE, "board", 0, "廣播牌還在待播，三頁都空著。"),
               mode="animated", when=negate(settled))
    dispatch[BOARD] = ["ch6_t_board_complete", "ch6_t_board_interrupted", "ch6_t_board_waiting"]

    source.add("ch6_t_sheet_complete", "6.07", steps=_sheet_steps(3, "旁邊釘著播出去的三頁。"),
               mode="animated", when=all_of(settled, complete))
    source.add("ch6_t_sheet_interrupted", "6.07", steps=_sheet_steps(1, "旁邊只釘著播出去的第一頁。"),
               mode="animated", when=all_of(settled, negate(complete)))
    source.add("ch6_t_sheet_waiting", "6.07", steps=_sheet_steps(0), mode="animated", when=negate(settled))
    dispatch[SHEET] = ["ch6_t_sheet_complete", "ch6_t_sheet_interrupted", "ch6_t_sheet_waiting"]

    source.add(TALK, "6.07", steps=_queue_steps(), mode="animated", when=settled)

    source.quests.append(Quest(
        "ch6_broadcast_result", "main", "聽播出的結果",
        "屋頂的事結束了，名單可以播出去了。",
        "", SETTLED,
        (QuestStep("從屋頂下來，回前庭聽廣播。", SETTLED, YARD),),
        visible_flags=(ROOF,), completion_requires_steps=True,
    ))
