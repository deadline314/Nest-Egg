"""Scene 6.04 keeps diagnostics local and resolves the incoming call once."""

from build_ch1_story import sfx, wait
from ch1_closure import Option, Quest, QuestStep, all_of, flag, negate, say, set_flag
from ch6_control_station import OBJECT, STAGE
from ch6_studio_trial import TRIAL

DECIDED = "ch6_control_call_decided"
RELAYED = "ali_call_relayed"
DIAGNOSTICS = "ch6_t_control_diag"
CHOICE = "ch6_t_control_decision"
FORWARD = "ch6_t_relay_ali_call"
KEEP = "ch6_t_keep_relay_feed"
# 來電時求救面板的紅燈（一閃一閃）和綠燈亮起來；面板本身一直在牆上（BG-120）
ALARM_ON = dict(call_alarm=True, call_alarm_lamp=True, call_alarm_ready=True)


# CH6-2 只有一條線（ST-72；CUTSCENE_PLAN CH6-2，約 25 秒）：燈的控制室，從他的位子看設備。
# 燈沒有角色骨架，這一場是他的視角：監看牆的紅色警示、求救面板在閃（阿梨來電）、中繼圖上唯一一條線、
# 他的麥克風和飲料罐（燈說話），最後回到整間控制室出選項。
# 選項前只能有舞台、台詞和登記過的停頓（data/story_contracts/ch6.json 這一場的 waits，位置和秒數要一致）。
CALL_PROPS = {
    "relay_dim": {"visible": False}, "relay_active": {"visible": True},
    "noisy_display": {"visible": False}, "clear_display": {"visible": True},
    **{key: {"visible": True} for key in ALARM_ON},
}
ROOM = (320.0, 180.0, 1.0)          # 整間控制室
ALERT_WALL = (225.0, 150.0, 2.2)    # 監看牆中間那格紅色警示
SOS_PANEL = (507.0, 156.0, 2.4)     # 右牆的求救面板（紅燈在閃、綠燈亮）；鏡頭推到背景圖右緣為止，面板在畫面右三分之一
RELAY_MAP = (472.0, 108.0, 2.6)     # 中繼圖：港區只剩一條接通的線
CONSOLE = (315.0, 236.0, 2.0)       # 燈的通訊台：麥克風和一罐飲料
HOLDS = (1.6, 1.4, 0.8, 0.8, 2.0, 0.8, 1.0, 1.0)   # 畫面是靜止的設備，停久了只是在等（ST-84：原本兩句話前後要等 19 秒）


def _shot(shot, fade=0.8):
    x, y, zoom = shot
    return dict(do="scene", id=STAGE, props=CALL_PROPS, pos=[x, y], zoom=zoom, fade=fade)


def _decision_steps():
    return (
        _shot(ROOM, 0.15), wait(HOLDS[0]),
        _shot(ALERT_WALL), wait(HOLDS[1]),
        _shot(SOS_PANEL), wait(HOLDS[2]),
        say("ali", "燈，你有在嗎？有人一直站在我家門口不走。……你可以幫我找凜嗎？"), wait(HOLDS[3]),
        _shot(RELAY_MAP), wait(HOLDS[4]),
        _shot(CONSOLE), wait(HOLDS[5]),
        say("lamp", "可是線只有一條。……我把電話轉給凜的話，蘇那邊就會斷掉。"), wait(HOLDS[6]),
        _shot(ROOM), wait(HOLDS[7]),
    )


def _visibility(**values):
    return [dict(do="prop_visible", id=key, visible=visible) for key, visible in values.items()]


def _local_choice(text, ident, title, explanation, **next_step):
    return dict(do="choice", text=text, default="leave", cancel_choice_on_back=True, options=[
        dict(id=ident, text=title, explanation=explanation, **next_step),
        dict(id="leave", text="離開控制畫面", explanation="接線不會變。"),
    ])


def _diagnostic_steps():
    communications = _local_choice("聽得清楚了。有一通電話，要接嗎？", "listen", "接電話",
                                   "先聽是誰，還不轉接。", target=CHOICE)
    levelled = [*_visibility(noisy_display=False, clear_display=True, **ALARM_ON),
                sfx("phone_ring", -26), communications]
    interference = _local_choice("線通了，可是有雜訊。要調掉嗎？", "filter", "調掉雜訊",
                                 "調到聽得清楚。", steps=levelled)
    relay_selected = [*_visibility(relay_dim=False, relay_active=True), sfx("switch", -22), interference]
    return (
        dict(do="scene", id=STAGE),
        say("lamp", "線路我會在這邊看著。凜，妳去幫她顧一下門口。"),
        _local_choice("要查看中繼訊號嗎？", "relay", "查看中繼訊號",
                      "看前庭到錄音室的兩條線通不通。", steps=relay_selected),
    )


def add_control_station(source, dispatch, request):
    requested = flag(request)
    trial = flag(TRIAL)
    decided = flag(DECIDED)
    routed = flag(RELAYED)
    ready = all_of(requested, trial, negate(decided))

    dispatch[OBJECT] = ["ch6_t_control_revisit_forward", "ch6_t_control_revisit_keep", DIAGNOSTICS, "ch6_t_control_wait"]
    source.add("ch6_t_control_wait", "6.04", (
        ("label", "先跟蘇試音，控制室才收得到訊號。"),
    ), when=negate(trial), mode="animated")
    source.add(DIAGNOSTICS, "6.04", steps=_diagnostic_steps(), when=ready, mode="animated")
    source.add(CHOICE, "6.04", steps=_decision_steps(), when=ready, options=(
        Option("forward", "把電話轉給凜", FORWARD, "蘇那邊先斷線，讓阿梨直接跟凜講。"),
        Option("keep", "線留給蘇", KEEP, "蘇繼續試音，這通電話不轉過去。"),
        Option("leave", "先不決定", None, "兩邊都先不動。"),
        Option("review", "回去查線路", None, "回錄音室再看一次線路。"),
    ), cancel_choice_on_back=True)

    source.add(FORWARD, "6.04", (
        ("lamp", "凜，阿梨打來說有人站在她家門口。……妳快點過去，這邊我來顧。"),
        ("label", "電話轉過去了，蘇那邊的線先停。"),
    ), when=ready, mode="animated", completion=(set_flag(RELAYED), set_flag(DECIDED)), cancel_on_skip=True)
    source.add(KEEP, "6.04", (
        ("su", "試音都弄好了。可是屋頂上有腳步聲，那不是我這邊的人。妳可以去樓梯看一下嗎？"),
        ("label", "線留給蘇，這通電話沒有轉過去。"),
    ), when=ready, mode="animated", completion=(set_flag(RELAYED, False), set_flag(DECIDED)), cancel_on_skip=True)
    source.add("ch6_t_control_revisit_forward", "6.04", (
        ("label", "電話轉給凜了，蘇那邊的線停著。"),
    ), when=all_of(decided, routed), mode="animated")
    source.add("ch6_t_control_revisit_keep", "6.04", (
        ("label", "線留給蘇了，電話沒有轉過去。"),
    ), when=all_of(decided, negate(routed)), mode="animated")

    source.quests.append(Quest(
        "ch6_control_call", "main", "看是誰打到控制室",
        "從錄音室接上控制室，看是誰打來的，再決定電話給誰接。",
        "", DECIDED,
        (QuestStep("接上控制室，看線路通不通。", DECIDED, OBJECT),),
        visible_flags=(TRIAL,), completion_requires_steps=True,
    ))
