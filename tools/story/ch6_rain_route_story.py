"""Scene 6.05 only writes a consent-aware result at an actual arrival source."""

from ch1_closure import Option, Quest, QuestStep, all_of, flag, negate, set_flag
from ch6_control_station_story import DECIDED
from ch6_rain_route import ARRIVED, DOOR, KNOWN, ON_TIME, PORCH, RELAYED, START

NORMAL = "ch6_t_ali_run_arm"
GUIDED = "ch6_t_ali_guide_arm"
EARLY = "ch6_t_ali_at_eaves"
PORCH_CHOICE = "ch6_t_ali_porch_choice"
PROTECT = "ch6_t_ali_protective_arrival"


def add_rain_route(source, dispatch):
    relay = all_of(flag(DECIDED), flag(RELAYED))
    pending = all_of(relay, negate(flag(ARRIVED)))
    knows = flag(KNOWN)
    early = flag(ON_TIME)
    dry = all_of(pending, knows)
    settled = all_of(relay, flag(ARRIVED))

    dispatch[START] = ["ch6_t_ali_lane_revisit", "ch6_t_ali_routes_known", "ch6_t_ali_routes_public"]
    source.add("ch6_t_ali_routes_public", "6.05", (
        ("rin", "我沒有去過她家。……先往有燈的那條街找找看。"),
    ), when=all_of(pending, negate(knows)), mode="animated")
    source.add("ch6_t_ali_routes_known", "6.05", (
        ("rin", "她家在三樓，從代收處旁邊的外梯上去。……還好粉筆畫的箭頭還在。"),
    ), when=dry, options=(
        Option("run", "從乾台跑到便門", NORMAL, "踩上起跑的踏板才開始計時。"),
        Option("guide", "沿箭頭慢慢走", GUIDED, "走同一條路，時間比較多。"),
        Option("leave", "先走亮著燈的外街", None, "外街也走得到門廊。"),
    ), cancel_choice_on_back=True)
    source.add(NORMAL, "6.05", (
        ("label", "從粉筆箭頭旁邊站上乾台，再往三樓的便門跑。"),
    ), when=dry, mode="animated", cancel_on_skip=True)
    source.add(GUIDED, "6.05", (
        ("label", "找到粉筆箭頭，沿著有扶手的踏板上樓。站穩了才開始計時。"),
    ), when=dry, mode="animated", cancel_on_skip=True)
    source.add("ch6_t_ali_lane_revisit", "6.05", (
        ("label", "門廊那邊已經問過了，可以從市集路口繞回去。"),
    ), when=settled, mode="animated")

    dispatch[DOOR] = [EARLY]
    source.add(EARLY, "6.05", (
        ("rin", "是我，我在樓下，那個人已經走了。……妳要去哪裡？"),
        ("ali", "我想走到路口有燈的地方，妳陪我走到那裡就好。傘我自己拿。"),
    ), when=dry, mode="animated",
        completion=(set_flag(ON_TIME), set_flag(ARRIVED)), cancel_on_skip=True)

    source.speakers["porch_neighbor"] = {"name":"鄰居", "name_en":"Neighbor", "name_ja":"近所の人",
                                        "color":"#d5c991", "portrait":"res://art/portraits/system.png", "formal":True}
    dispatch[PORCH] = ["ch6_t_ali_porch_early", "ch6_t_ali_porch_protective", PORCH_CHOICE]
    source.add(PORCH_CHOICE, "6.05", (
        ("label", "鄰居在門燈下等著，手上拿著阿梨的傘。要問她嗎？"),
    ), when=pending, options=(
        Option("hear", "問鄰居", PROTECT, "問阿梨去哪裡了。"),
        Option("leave", "先離開門廊", None, "可以回屋簷的路標再跑一次。"),
    ), cancel_choice_on_back=True)
    source.add(PROTECT, "6.05", (
        ("porch_neighbor", "那個人走了之後，她也出門了，傘放在我這裡。她說她想一個人靜一靜。"),
        ("rin", "那傘就先放在妳這裡。……她回來的話，妳跟她說我有來過。"),
    ), when=pending, mode="animated",
        completion=(set_flag(ON_TIME, False), set_flag(ARRIVED)), cancel_on_skip=True)
    source.add("ch6_t_ali_porch_early", "6.05", (
        ("label", "阿梨自己撐著傘，往有燈的路口走了。後門開著。"),
    ), when=all_of(settled, early), mode="animated")
    source.add("ch6_t_ali_porch_protective", "6.05", (
        ("label", "傘留在門燈下。阿梨想見人的時候會自己來，後門可以走。"),
    ), when=all_of(settled, negate(early)), mode="animated")

    source.quests.append(Quest(
        "ch6_ali_rain_route", "main", "沿雨巷找阿梨",
        "阿梨的電話接過來了。從前庭去市集外街，沿路找她家的門牌。",
        "", ARRIVED,
        # 標記放在門廊，不放在巷口的路標：走過路標以後，方向才不會反過來指回巷口。
        (QuestStep("到市集外街，跟著路標走。", ARRIVED, PORCH),),
        visible_flags=(RELAYED,), requires_flags=(DECIDED,),
        blocked_reason="控制室的電話還沒轉過來。", suggestion="回控制台，決定電話要不要轉過去。",
        completion_requires_steps=True,
    ))
