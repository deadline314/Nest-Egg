"""5.02 的總帳：移燈照出櫃台磨亮的那一段、推開後攤開的那一頁（NE-586），之後可以回櫃台再翻。"""

from build_ch1_story import sfx, wait
from ch1_closure import all_of, flag, say
from ch5_fee_layout import LEDGER_OPENED

PAGE = "總帳翻在常看的那一頁：每筆抽 10%，存到現在有 52,000 信用點，留給凜。"


# 第二章早上的櫃台（NE-562）：凜那天早上寫進老K帳本的三行，事後再翻總帳時先看到，接著是總帳頁。
# 三個結果旗標一起寫，所以三行一起出現；沒接櫃台的人第一個分派沒有路，直接翻到原本的總帳頁。
COUNTER_LINES = (
    ("appraisal_watch", {"taken": "榕伯　手錶續當一個月", "returned": "榕伯　手錶　退回"}),
    ("appraisal_camera", {"taken": "相機一台　照保證單收", "returned": "相機一台　號碼磨過，退回"}),
    ("appraisal_ring", {"taken": "金戒指一枚　利息當", "returned": "金戒指一枚　退回"}),
)


def _register_counter_lines(source, dispatch):
    unlocked = flag(LEDGER_OPENED)
    for index, (result, lines) in enumerate(COUNTER_LINES):
        last = index + 1 == len(COUNTER_LINES)
        follow = "ch5_dispatch_fee_ledger_page" if last else f"ch5_dispatch_counter_{COUNTER_LINES[index + 1][0]}"
        scenes = []
        for value, text in lines.items():
            scene = f"ch5_t_counter_{result}_{value}"
            scenes.append(scene)
            source.add(scene, "5.02", (("label", text),), when=all_of(unlocked, flag(result, value)), mode="animated", next_scene=follow)
        if index == 0:
            # 翻總帳：有早上的三行就先看三行，沒有就直接是總帳頁。
            page = dispatch["fee_ledger"]
            dispatch["fee_ledger_page"] = list(page)
            dispatch["fee_ledger"] = scenes + page
        else:
            dispatch[f"counter_{result}"] = scenes


def install(source, dispatch):
    dispatch["fee_ledger"] = ["ch5_t_revisit_fee_ledger"]
    source.add("ch5_t_revisit_fee_ledger", "5.02", (("label", PAGE),), when=flag(LEDGER_OPENED), mode="animated")
    _register_counter_lines(source, dispatch)
    # 第一次打開：早上寫過三行的人先看到那三行，接著就是留給她的那一頁
    source.add("ch5_t_confirm_fee", "5.02", steps=(
        *({"do": "branch", "when": {"flag": result, "equals": value}, "steps": [say("label", text)]}
          for result, lines in COUNTER_LINES for value, text in lines.items()),
        sfx("foley_paper", -18), wait(0.3),
        say("label", PAGE),
        wait(0.5),
        say("rin", "五萬二。……上面寫的全都是我的名字。"),
        say("rin", "那些根本不是保費。……那每次載我回來的錢，是誰付的？我去問阿梨。"),
    ), mode="animated")
