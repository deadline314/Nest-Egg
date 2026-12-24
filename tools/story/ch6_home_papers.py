"""老K的筆記本（ST-78）、查驗通知與地下室的封條（ST-79）。都是可以看、可以不看的東西，不擋主線。

筆記本：第六章回到當舖後攤在櫃台上。左頁是第五章讀過的那一句；右頁是後來又寫的：第六章每死一次多一行，最多三行，
一行比一行歪；沒死過的是同一句寫到一半。畫面不說明原因，凜也不說話。
通知：第五章拒絕葉以後塞在當舖前門底下，這時凜正要出門打電話。日期印星期三，第五章是星期一，也就是後天。
封條：第六章回家時已經貼在地下室的鐵門上，比通知上的日期早。
紙的圖沒有字（tools/assets/build_ch6_home_papers.py），字由舞台的 writing 圖層寫，三種語言同一張紙。
"""
from __future__ import annotations

from build_ch1_story import cam, fade, letterbox, sfx, stage, wait
from ch1_closure import Binding, all_of, flag, negate, say, set_flag
from ch2_stages import Stage
from ch5_anchor_record import CARROT_NOTE

ART = "res://art/environment/scene_props/ch6_home/ch6_home__%s.png"
DEATHS = "ch6_restorations"            # 第六章死過幾次（章節的 restoration_counter）
MAX_LINES = 3
FLAG_DEFAULTS = {DEATHS: 0}
# 結果登記只收真假值，次數先換成推得的旗標；三次以上都是三行。
WROTE = ["ch6_notebook_half_written", "ch6_notebook_once_more", "ch6_notebook_second_try", "ch6_notebook_full_page"]
DERIVED = {name: flag(DEATHS, n) for n, name in enumerate(WROTE[:-1])}
DERIVED[WROTE[-1]] = all_of(*(negate(flag(DEATHS, n)) for n in range(MAX_LINES)))
INK = "#2c3654e0"
HAND = {"color": INK, "angle": 1.4}    # 筆記本在桌上轉了 1.4 度
PRINT = {"color": "#2a2e36e6", "angle": -1.2}

DECLINED = "ch5_ye_offer_declined"
NOTICE_READ = "ch5_inspection_notice_read"
NOTICE = "door_notice"


def _paper(name: str) -> tuple[dict, ...]:
    return ({"kind": "gradient", "top": "#0c0806", "bottom": "#0c0806", "parallax": 0.0},
            {"kind": "sprite", "path": ART % name, "pos": [0, 0], "scale": 0.5, "source_width": 1280, "filter": "linear", "lighting": "baked"})


def _writing(ident: str, zh: str, ja: str, en: str, x: float, y: float, size: float, **extra) -> dict:
    return {"kind": "writing", "id": ident, "text": zh, "ja": ja, "en": en, "pos": [x, y], "size": size, **extra}


def _again(ident: str, y: float, shake: float, drift: float, seed: int) -> dict:
    return _writing(ident, "她不吃紅蘿蔔。", "あの子はにんじんを\n食べない。", "She won't eat carrots.",
                    344, y, 23, line=31, width=196, shake=shake, drift=drift, seed=seed, **HAND)


REWRITES = ("again_1", "again_2", "again_3")
HALF = "half"
STATES = {HALF: (HALF,), **{f"wrote_{n}": REWRITES[:n] for n in range(1, MAX_LINES + 1)}}
BOOK = Stage(
    ident="ch6_old_k_notebook", floor=330.0, scale=1.0, shot=(320.0, 180.0, 1.0),
    layers=(
        *_paper("notebook"),
        _writing("first", "她不吃紅蘿蔔。\n下次買菜記得避開。", "あの子はにんじんを食べない。\n次に買い物するときは\n買わないこと。",
                 "She won't eat carrots.\nDon't buy them\nnext time.", 100, 78, 21, line=31, width=200, shake=0.12, seed=3, **HAND),
        _writing(HALF, "她不吃紅", "あの子はに", "She won't eat ca", 344, 84, 23, line=31, width=196, shake=0.45, drift=0.5, seed=5, **HAND),
        _again("again_1", 84, 0.4, 0.3, 7), _again("again_2", 148, 0.85, 1.0, 12), _again("again_3", 214, 1.35, 1.9, 19),
    ),
    light_states=tuple((name, {"layers": {ident: float(ident in shown) for ident in (HALF, *REWRITES)}}) for name, shown in STATES.items()),
)

NOTICE_STAGE = Stage(
    ident="ch5_inspection_notice", floor=330.0, scale=1.0, shot=(320.0, 180.0, 1.0),
    layers=(
        *_paper("notice"),
        _writing("title", "查驗通知", "検査のお知らせ", "Notice of Inspection", 192, 86, 23, width=250, **PRINT),
        _writing("body", "地點　當舖地下室\n項目　座椅一張\n時間　星期三　上午十時", "場所　質屋の地下室\n対象　椅子　一脚\n日時　水曜日　午前十時",
                 "Place: Pawnshop basement\nItem: One chair\nTime: Wednesday, 10 a.m.", 193, 124, 17, line=27, width=250, **PRINT),
        _writing("manners", "當日請派一人在場。\n造成不便，敬請見諒。", "当日はどなたか一名、お立ち会いください。\nご不便をおかけいたします。",
                 "Please have one person present.\nWe are sorry for the inconvenience.", 195, 216, 14, line=21, width=250, **PRINT),
        _writing("sender", "天穹復原服務", "天穹　復元サービス", "Skydome Restoration Service", 197, 292, 12, width=200, **PRINT),
    ),
)


def _open(ident: str, state: str = "") -> tuple[dict, ...]:
    lights = ({"do": "fx", "kind": "lights", "state": state, "time": 0.0},) if state else ()
    return (stage(ident, 320, 180, zoom=1.0, fade_in=0.6), *lights, letterbox(), sfx("foley_paper", -12))


def notebook_steps(state: str) -> tuple[dict, ...]:
    """先看整本，再慢慢推到右頁；沒有台詞。"""
    return (*_open(BOOK.ident, state), wait(2.6), cam(410, 158, zoom=1.3, t=2.4), wait(4.6), fade(1.0, 0.8))


def add_notebook(source, dispatch) -> None:
    names = []
    for count in range(MAX_LINES + 1):
        state = f"wrote_{count}" if count else HALF
        name = f"ch6_t_old_k_notebook_{count}"
        source.add(name, "6.10", steps=notebook_steps(state), mode="animated", completion=(set_flag(CARROT_NOTE),), when=flag(WROTE[count]), repeats=True)
        names.append(name)
    dispatch["old_k_notebook"] = names


def add_seal(source, dispatch) -> None:
    printed = ("label", "封條上印著：天穹復原服務。查驗完成前，請勿開啟。")
    source.add("ch6_t_basement_seal_early", "6.10", (printed, ("rin", "……他們不是說星期三才會來嗎？")), when=flag(NOTICE_READ), mode="animated")
    source.add("ch6_t_basement_seal", "6.10", (printed, ("rin", "……他們已經來過了。")), mode="animated")
    dispatch["basement_seal"] = ["ch6_t_basement_seal_early", "ch6_t_basement_seal"]


def add_notice(source, dispatch, chapter) -> None:
    source.bindings[NOTICE] = Binding("object", chapter, f"res://data/npcs/ch5_{NOTICE}.tres")
    source.add("ch5_t_inspection_notice", "5.09", steps=(
        *_open(NOTICE_STAGE.ident), wait(5.0), say("rin", "……他們不是答應老K不會來查嗎？"), wait(0.6), fade(1.0, 0.8),
    ), when=flag(DECLINED), mode="animated", completion=(set_flag(NOTICE_READ),), repeats=True)
    dispatch[NOTICE] = ["ch5_t_inspection_notice"]
