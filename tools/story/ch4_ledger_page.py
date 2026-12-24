"""CH4-3 後半：翻開原帳（ST-70；設計 CUTSCENE_PLAN CH4-3「凜上樓翻開原帳：受錨者是凜，錨人匿名，耗損九成一」）。

辦公室的遠景（雨打在百葉窗下半截的玻璃上，桌燈還亮著）→ 鏡頭推向桌子 → 帳本特寫：封面的批次 17 → 翻開 →
鏡頭推到 17-13 那一列：錨人欄位被麥克筆塗黑，耗損 91%。凜唸出來，燈解釋錨人，之後只剩雨聲。
帳本特寫的兩張圖由 tools/assets/build_ch4_ledger_insert.py 畫（只有編號與數字，不用翻譯）。
"""
from __future__ import annotations

from build_ch1_story import cam, fade, letterbox, sfx, stage, wait
from ch1_closure import say
from ch2_stages import Stage, background

OFFICE_ID = "ch4_ledger_office"
INSERT_ID = "ch4_ledger_insert"
LEDGER = "ledger"
LEDGER_ART = "res://art/environment/scene_props/ch4_ledger/ch4_ledger__%s.png"
# 帳本特寫鋪在舞台中間 512×288（同凜的記帳本特寫）；17-13 那一列在貼圖 (945, 385)
INSERT_POS, INSERT_SCALE = (64.0, 36.0), 0.4
ROW_FOCUS = (INSERT_POS[0] + 900 * INSERT_SCALE, INSERT_POS[1] + 385 * INSERT_SCALE)

OFFICE = Stage(
    ident=OFFICE_ID, floor=330.0, scale=3.9, shot=(320.0, 180.0, 1.0),
    layers=(
        {"kind": "gradient", "top": "#141414", "bottom": "#24201a", "parallax": 0.0},
        background("factory_office"),
        # 百葉窗下半截看得到外面的雨
        {"kind": "window_rain", "windows": [[262.0, 106.0, 208.0, 58.0]], "inside": True},
        {"kind": "glow", "pos": [266.0, 184.0], "radius": 90, "color": "#ffcf8a", "intensity": 0.8, "additive": True,
         "alpha": 0.45, "pulse": 0.05, "pulse_depth": 0.1},
    ),
)

INSERT = Stage(
    ident=INSERT_ID, floor=330.0, scale=1.0, shot=(320.0, 180.0, 1.0),
    layers=(
        {"kind": "gradient", "top": "#120c08", "bottom": "#2a1c12", "parallax": 0.0},
        {"kind": "sprite", "id": LEDGER, "path": LEDGER_ART % "cover", "pos": list(INSERT_POS), "scale": INSERT_SCALE,
         "source_width": 1280, "filter": "linear", "lighting": "baked", "states": {"page": {"path": LEDGER_ART % "page"}}},
        {"kind": "glow", "pos": [250, 70], "radius": 320, "color": "#ffd9a0", "intensity": 0.5, "additive": True, "alpha": 0.16},
    ),
)


def ledger_steps():
    """辦公室 → 推向桌子 → 封面 → 翻開 → 推到塗黑的那一列 → 凜、燈 → 雨聲。"""
    return (
        stage(OFFICE_ID, 320, 180, zoom=1.0, fade_in=1.2), letterbox(),
        cam(300, 172, zoom=1.3, t=3.6), wait(3.8),
        sfx("foley_paper", -12),
        dict(stage(INSERT_ID, 320, 180, zoom=1.0, fade_in=0.5)),
        wait(1.4),
        sfx("foley_paper", -10), {"do": "prop", "id": LEDGER, "state": "page"},
        wait(1.6),
        cam(ROW_FOCUS[0], ROW_FOCUS[1], zoom=1.6, t=2.0, wait_for=True),
        wait(0.6),
        say("rin", "醒來的人寫的是我。可是付的人是誰，被塗掉了。"),
        wait(0.8),
        say("lamp", "凜，那個人付的不是錢。妳每醒來一次，他就會忘掉一些事情。"),
        wait(1.2),
        say("rin", "……所以棠才會不記得鷺姐。"),
        wait(0.8),
        say("lamp", "嗯。……棠那邊能忘的，都已經忘光了。"),
        wait(2.4),
        fade(1.0, 1.5),
    )
