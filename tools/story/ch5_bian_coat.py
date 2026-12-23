"""5.05 exposes the name only at the physical coat, after confirming the reading."""

from ch1_closure import Binding, Quest, QuestStep, all_of, flag, item, negate, set_flag
from ch5_alley_layout import LOCK
from ch5_stair_layout import COAT, COAT_KNOWN

READ = "ch5_t_read_bian_coat"
READ_WITH_CLOTH = "ch5_t_read_bian_coat_with_cloth"


def install(source, dispatch, chapter):
    source.bindings[COAT] = Binding("object", chapter, f"res://data/npcs/ch5_{COAT}.tres")
    dispatch[COAT] = ["ch5_t_revisit_bian_coat", READ_WITH_CLOTH, READ]
    lines = (
        ("rin", "外套裡面有縫名字，叫必安。……這個章，我在阿梨那邊看過。"),
        ("rin", "單子上寫的日期不是今天。……所以他今天沒有來嗎？"),
    )
    ready = all_of(flag(LOCK), negate(flag(COAT_KNOWN)))
    cloth = item("ch1_grey_cloth")
    source.add(READ, "5.05", lines, when=all_of(ready, negate(cloth)), mode="animated",
               cancel_on_skip=True, completion=(set_flag(COAT_KNOWN),))
    source.add(READ_WITH_CLOTH, "5.05", (*lines,
        ("rin", "縫線跟我撿到的那塊灰布一模一樣。原來每次都是你載我。"),
    ), when=all_of(ready, cloth), mode="animated", cancel_on_skip=True, completion=(set_flag(COAT_KNOWN),))
    source.add("ch5_t_revisit_bian_coat", "5.05", (
        ("rin", "外套還掛在這裡，人不在。我趕快下去看一下。"),
    ), when=flag(COAT_KNOWN), mode="animated")
    source.quests.append(Quest(
        "ch5_basement_avoidance", "main", "繞過灰衣人，查看梯口的外套",
        "走下面要閃開他，走上面的維修架可以從他頭上過去。",
        "知道灰衣人是誰，打開地下室的門。", COAT_KNOWN,
        (QuestStep("躲開灰衣人，等他走了再看外套。", COAT_KNOWN, COAT),),
        visible_flags=(LOCK,),
    ))
