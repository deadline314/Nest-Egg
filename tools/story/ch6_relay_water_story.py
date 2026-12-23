"""Durable service steps for scene 6.02, from high gauge to safe backup power."""

from build_ch1_story import sfx
from ch1_closure import Option, Quest, QuestStep, all_of, flag, negate, say, set_flag
from ch6_relay_water import DIVERTED, DRAINED, POWERED


def add_relay_water(source, dispatch, gauge):
    gauge_read = flag(gauge)
    divided = flag(DIVERTED)
    lowered = flag(DRAINED)
    powered = flag(POWERED)
    missing_gauge = "ch6_t_relay_need_gauge"
    source.add(missing_gauge, "6.02", (
        ("label", "先去前庭看水位尺。"),
    ), when=negate(gauge_read), mode="animated")

    dispatch["yard_gauge"].insert(0, "ch6_t_yard_gauge_safe")
    source.add("ch6_t_yard_gauge_safe", "6.02", (
        ("rin", "水退到白線下面了，現在可以去接電了。"),
    ), when=all_of(gauge_read, lowered), mode="animated")

    dispatch["relay_diverter"] = [missing_gauge, "ch6_t_diverter_revisit", "ch6_t_relay_divert"]
    source.add("ch6_t_diverter_revisit", "6.02", (
        ("label", "雨水改流到外槽了。退水盒在泵房第一階。"),
    ), when=divided, mode="animated")
    source.add("ch6_t_relay_divert", "6.02", steps=(
        say("su", "屋簷的雨水全部都流進泵房了。妳把手輪轉到底，水就會流到外面的水槽。"),
        dict(do="world_action", id="ch6_turn_diverter"),
        sfx("switch", -14),
        say("label", "手輪轉到底了，可以去開泵房的退水盒。"),
    ), when=all_of(gauge_read, negate(divided)), mode="animated",
       completion=(set_flag(DIVERTED),), cancel_on_skip=True)

    dispatch["relay_drain"] = [missing_gauge, "ch6_t_drain_need_diversion",
                               "ch6_t_drain_revisit", "ch6_t_relay_drain"]
    source.add("ch6_t_drain_need_diversion", "6.02", (
        ("label", "雨水還在往泵房流。先轉水位尺旁邊的手輪。"),
    ), when=negate(divided), mode="animated")
    source.add("ch6_t_drain_revisit", "6.02", (
        ("label", "水退到白線下面了。備援箱在上層的乾台。"),
    ), when=lowered, mode="animated")
    source.add("ch6_t_relay_drain", "6.02", steps=(
        dict(do="world_action", id="ch6_press_drain"),
        sfx("switch", -15),
        say("rin", "水開始退了。……再退一點就好。"),
    ), when=all_of(gauge_read, divided, negate(lowered)), mode="animated",
       completion=(set_flag(DRAINED),), cancel_on_skip=True)

    ready = all_of(gauge_read, divided, lowered, negate(powered))
    dispatch["relay_backup"] = [missing_gauge, "ch6_t_drain_need_diversion", "ch6_t_backup_need_drain",
                                "ch6_t_backup_revisit", "ch6_t_choose_backup"]
    source.add("ch6_t_backup_need_drain", "6.02", (
        ("label", "水還在白線上面。先開階梯旁邊的退水盒。"),
    ), when=negate(lowered), mode="animated")
    source.add("ch6_t_backup_revisit", "6.02", (
        ("label", "備援電源好了。錄音室的門在乾台右邊的地面。"),
    ), when=powered, mode="animated")
    source.add("ch6_t_choose_backup", "6.02", (
        ("label", "水退到白線下面了。要接上錄音室的備援電源嗎？"),
    ), when=ready, options=(
        Option("connect", "接上備援電源", "ch6_t_relay_connect", "接好了就能進錄音室。"),
        Option("leave", "先不接", None, "可以回來接電。"),
    ), cancel_choice_on_back=True)
    source.add("ch6_t_relay_connect", "6.02", steps=(
        dict(do="world_action", id="ch6_press_backup"),
        sfx("switch", -12),
        say("label", "中繼器有電了。錄音室的門可以開，麥克風還沒開。"),
    ), when=ready, mode="animated", completion=(set_flag(POWERED),), cancel_on_skip=True)

    source.quests.append(Quest(
        "ch6_relay_water", "main", "讓廣播站恢復供電",
        "雨水一直往泵房流。要先把雨水引開，等水退到白線下面，才能接備援電源。",
        "可以進錄音室了。", POWERED,
        (QuestStep("轉水位尺旁邊的分流手輪。", DIVERTED, "relay_diverter"),
         QuestStep("到泵房第一階把水排掉。", DRAINED, "relay_drain"),
         QuestStep("到上層乾台接備援電源。", POWERED, "relay_backup")),
        visible_flags=(gauge,), completion_requires_steps=True,
    ))
