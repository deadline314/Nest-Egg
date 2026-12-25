"""5.05 exposes the name only at the physical coat, after confirming the reading."""

from ch1_closure import Binding, Quest, QuestStep, all_of, flag, item, negate, set_flag
from ch5_alley_layout import LOCK
from ch5_stair_layout import COAT, COAT_KNOWN

READ = "ch5_t_read_bian_coat"
CLOTH = "ch1_grey_cloth"
## 被扛走三次，最後是他把她放在門口（data/encounters/ch5_haul.json 的 delivered）。
SET_DOWN = "ch5_haul_set_down_at_door"
DEFAULTS = {SET_DOWN: False}   # 由搬運戰在關卡裡寫入；沒登記的話條件判不成立，外套就看不了


def install(source, dispatch, chapter):
    source.bindings[COAT] = Binding("object", chapter, f"res://data/npcs/ch5_{COAT}.tres")
    lines = (
        ("rin", "外套裡面有縫名字，叫必安。……這個章，我在阿梨那邊看過。"),
        ("rin", "單子上寫的日期不是今天。……那他今天來做什麼？"),
    )
    same_cloth = ("rin", "縫線跟我撿到的那塊灰布一模一樣。原來每次都是你載我。")
    carried = ("rin", "一路上要抓我，最後又把我放在門口，他到底想幹嘛啊。")
    reads = []
    for down in (True, False):
        for cloth in (True, False):
            scene = READ + ("_set_down" if down else "") + ("_with_cloth" if cloth else "")
            held = lambda condition, on: condition if on else negate(condition)
            source.add(scene, "5.05", (*((carried,) if down else ()), *lines, *((same_cloth,) if cloth else ())),
                       when=all_of(flag(LOCK), negate(flag(COAT_KNOWN)), held(flag(SET_DOWN), down), held(item(CLOTH), cloth)),
                       mode="animated", cancel_on_skip=True, completion=(set_flag(COAT_KNOWN),))
            reads.append(scene)
    dispatch[COAT] = ["ch5_t_revisit_bian_coat", *reads]
    source.add("ch5_t_revisit_bian_coat", "5.05", (
        ("rin", "外套還放在這裡，人不在。我趕快下去看一下。"),
    ), when=flag(COAT_KNOWN), mode="animated")
    source.quests.append(Quest(
        "ch5_basement_avoidance", "main", "繞過灰衣人，走到地下室",
        "灰衣人在後巷裡走來走去，看到我就想把我扛走。",
        "", COAT_KNOWN,
        (QuestStep("走到後巷最底下的那扇門。", COAT_KNOWN, COAT),),
        visible_flags=(LOCK,),
    ))
