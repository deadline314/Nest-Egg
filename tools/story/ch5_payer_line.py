"""第五章的帳本（NE-614）：老K說完備份的事以後，凜翻開櫃台的帳本，在一路空著的「付錢的人」寫上老K。

寫字的畫面在 game/minigames/counter/ledger_peek.gd，什麼時候可以寫、帳本有哪幾行在 game/level/payer_ledger.gd。不寫也走得完主線。
"""
from __future__ import annotations

from ch1_closure import flag

FILLED = "ch5_payer_filled"
DEFAULTS = {FILLED: False}


def install(source) -> None:
    source.add("ch5_t_ledger_fill", "5.08", (("rin", "付錢的人這一格，他每一行都空著。這一行我來寫。"),),
               when=flag("ch5_backup_trade_explained"), mode="animated")
