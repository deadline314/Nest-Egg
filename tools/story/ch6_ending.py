"""第六章的結尾（ST-86，ST-92 重排）：陪老K坐過之後由關卡接著播（LevelData.outro_scene），播完出章末畫面，再回到店裡。

三段各講一件事：外面變了什麼（ch6_plaza_board.py：排隊的人離開申請機去找名字）→ 老K不認得凜 → 凜留下來陪他等（ch6_ending_shop.py）。
都照玩家做過的事換畫面和句子，不加新的事件；這一場只演，不寫旗標，看過沒有由關卡記。屋頂用講的：棘的母親還沒有定案的外觀（NE-566）。
"""
from __future__ import annotations

from build_ch1_story import fade
from ch1_closure import flag
import ch6_ending_shop as shop
import ch6_plaza_board as board
from ch6_pawnshop_night import COUNTER_DONE

ENDING = "ch6_t_ending"
SHOP = "ch6_t_ending_shop"


def add_ending(source) -> None:
    source.speakers[board.HAWKER] = {"name": "排隊的小販", "name_en": "Vendor in Line", "name_ja": "列に並ぶ屋台の人", "color": "#c8b090",
                                     "portrait": "res://art/portraits/ch2_hawker.png"}
    source.speakers[board.MACHINE] = {"name": "申請機", "name_en": "Application Kiosk", "name_ja": "申請機", "color": "#80d8d0",
                                      "portrait": "res://art/portraits/system.png", "formal": True}
    source.add(ENDING, "6.10", steps=board.plaza_steps(), when=flag(COUNTER_DONE), mode="animated", next_scene=SHOP)
    source.add(SHOP, "6.10", steps=(fade(1.0, 0.0), *shop.coat_steps(), *shop.stay_steps()), when=flag(COUNTER_DONE), mode="animated")
