"""第六章的結尾（ST-86，ST-92 重排）：陪老K坐過之後由關卡接著播（LevelData.outro_scene），播完接「天光」，再到主選單跑製作名單（沒有章末畫面）。

兩段各講一件事：老K不認得凜 → 凜留下來陪他等（ch6_ending_shop.py）。外面變了什麼，下屋頂時已經看過（ST-99 名字傳出去）。
都照玩家做過的事換畫面和句子，不加新的事件；這一場只演，不寫旗標，看過沒有由關卡記。屋頂用講的：棘的母親還沒有定案的外觀（NE-566）。
"""
from __future__ import annotations

from build_ch1_story import fade
from ch1_closure import flag
import ch6_ending_shop as shop
from ch6_pawnshop_night import COUNTER_DONE

SHOP = "ch6_t_ending_shop"
SKYLIGHT = "ch6_t_skylight"             # 最後一支短片「天光」（data/films/skylight.json）；由關卡接在 SHOP 之後播，看過可以在圖鑑單獨重看


def add_ending(source) -> None:
    source.add(SHOP, "6.10", steps=(fade(1.0, 0.0), *shop.coat_steps(), *shop.stay_steps()), when=flag(COUNTER_DONE), mode="animated")
    source.add(SKYLIGHT, "6.10", steps=(fade(1.0, 0.0), dict(do="film", id="skylight")), when=flag(COUNTER_DONE), mode="animated", silence_music=True)
