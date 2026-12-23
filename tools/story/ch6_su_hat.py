"""6.11 蘇帽沿裡的名字（NE-574，支線 SQ4 的第六章段落）：問帽子 → 查病房的名冊 → 回去告訴蘇。

陪老K坐過以後，蘇在錄音室拿著帽子。名冊在夜裡的病房外櫃檯（第三章的診所從第六章走不到；桐本來就住在這間病房）。
第二章聽過廣播、第四章聽過「名字要問過本人」、看過病房那條圍巾的玩家，各有一段認得出來的話。
只保存問過、查到、說過三件事；帽子一直在蘇手上，要不要送去是第七章的事。
特寫圖由 tools/assets/build_ch6_hat_insert.py 做。
"""
from __future__ import annotations

from build_ch1_story import stage, wait
from ch1_closure import Quest, QuestStep, all_of, beats, flag, negate, set_flag
from ch2_stages import Stage
from ch4_factory_recording import WARD_DEMO
from ch4_ward_letter import SCARF_SEEN
from ch6_pawnshop_night import COUNTER_DONE

ASKED = "ch6_su_hat_asked"      # 蘇讓她看過帽沿，請她去查
FOUND = "ch6_su_hat_found"      # 名冊上找到桐的床
TOLD = "ch6_su_hat_told"        # 告訴蘇了
SU, REGISTER = "su_hat", "ward_register"
HEARD = "sq4_broadcast_heard"

VIEW = (320.0, 187.0, 0.87)     # 和廣播牌的特寫一樣：名字落在上黑邊和對話框之間
STAGE = Stage(ident="ch6_su_hat_brim", floor=330.0, scale=1.0, shot=VIEW, layers=(
    {"kind": "gradient", "top": "#04050c", "bottom": "#04050c", "parallax": 0.0},
    {"kind": "sprite", "id": "hat", "path": "res://art/environment/scene_props/ch6_su_hat/ch6_su_hat__brim.png", "pos": [0.0, 0.0],
     "scale": 0.5, "source_width": 1280, "filter": "linear", "lighting": "baked"},
))


# 每一種說法各自一場：寫入旗標的場景不能有分支。
SEEN_LINES = {   # 聽過廣播 / 沒聽過
    "heard": (HEARD, True, ("rin", "妳在廣播裡說的帽子，就是這一頂嗎？")),
    "new": (HEARD, False, ("rin", "妳手上那頂帽子是誰的？")),
}
NAME_LINES = {   # 聽過「名字要問過本人」 / 沒聽過
    "consent": (WARD_DEMO, True, (("rin", "妳不是說，名字要問過本人才可以念嗎？"), ("su", "所以我沒有在廣播裡念。我只是想知道他現在睡在哪一床。"))),
    "plain": (WARD_DEMO, False, (("su", "我想知道他現在睡在哪一床。"),)),
}


def _is(name: str, value: bool) -> dict:
    return flag(name) if value else negate(flag(name))


def add_su_hat(source, dispatch) -> None:
    here, asked, found, told = flag(COUNTER_DONE), flag(ASKED), flag(FOUND), flag(TOLD)
    dispatch[SU], dispatch[REGISTER] = [], []

    def add(binding, ident, steps, when, **extra):
        source.add(ident, "6.11", steps=tuple(steps), when=when, mode="animated", **extra)
        dispatch[binding].append(ident)

    for first, (heard, was_heard, opening) in SEEN_LINES.items():
        for second, (demo, was_read, name_lines) in NAME_LINES.items():
            add(SU, f"ch6_t_hat_ask_{first}_{second}", (
                stage(STAGE.ident, *VIEW, fade_in=0.5), wait(0.6),   # 有特寫的場景不疊在地圖上，要先有畫面才開口
                *beats(opening, ("su", "對，到現在還沒有人來領。妳看帽沿裡面，有縫一個字。") if was_heard
                       else ("su", "我也不知道，到現在還沒有人來領。妳看帽沿裡面，有縫一個字。")),
                wait(1.0),
                *beats(("su", "這個字是桐。我以前結過婚，這應該是我先生的名字。"), *name_lines,
                       ("rin", "病房的櫃檯有名冊，我去幫妳查。帽子妳先留著。")),
            ), all_of(here, negate(asked), _is(heard, was_heard), _is(demo, was_read)), completion=(set_flag(ASKED),))
    add(SU, "ch6_t_hat_wait", beats(("su", "名冊晚上也可以看。外面還在下雨，妳路上小心。")), all_of(asked, negate(found)))
    for name, seen, middle in (
            ("scarf", True, (("rin", "他床邊掛著一條女人的圍巾。"), ("su", "我以前也有一條圍巾，不知道丟在哪裡了。"))),
            ("plain", False, (("su", "他有沒有說帽子不見了？"), ("rin", "晚上不能進去，我沒有看到他。")))):
        add(SU, f"ch6_t_hat_tell_{name}", beats(
            ("rin", "找到了，他就住在裡面那間病房。……妳要去看他嗎？"), *middle, ("su", "……帽沿有一段線鬆掉了，我先把它補好。")),
            all_of(found, negate(told), _is(SCARF_SEEN, seen)), completion=(set_flag(TOLD),))
        add(REGISTER, f"ch6_t_register_search_{name}", beats(
            ("caregiver", "名冊放在這裡看就好，不要拿走喔。"), ("rin", "……有了，桐。以前是開碼頭吊車的，住在裡面那間病房。"),
            *((("rin", "這個床號我看過，就寫在那條圍巾上面。"),) if seen else ()), ("rin", "訪客那一欄是空的，都沒有人來看過他。")),
            all_of(asked, negate(found), _is(SCARF_SEEN, seen)), completion=(set_flag(FOUND),))
    add(SU, "ch6_t_hat_told", beats(("su", "帽子還沒有補好。妳要是先看到他，不要跟他說我是誰。")), told)
    add(REGISTER, "ch6_t_register_found", beats(("label", "桐的名字還在名冊上，訪客那一欄還是空的。")), found)
    add(REGISTER, "ch6_t_register_closed", beats(("label", "病人的名冊，上面寫著名字跟床號。"), ("rin", "我現在沒有要找誰。")), negate(asked))

    source.quests.append(Quest(
        "ch6_su_hat", "side", "蘇的帽子是誰的", "蘇在錄音室整理稿子，手上一直拿著一頂舊帽子。", "", TOLD,
        (QuestStep("到錄音室問蘇那頂帽子的事。", ASKED, SU), QuestStep("到病房外的櫃檯查名冊。", FOUND, REGISTER),
         QuestStep("回錄音室告訴蘇。", TOLD, SU)),
        visible_flags=(COUNTER_DONE,), completion_requires_steps=True))
