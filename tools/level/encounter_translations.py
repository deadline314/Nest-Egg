"""Localized encounter names and lock messages for chapter-one encounters and arena gates (en, ja)."""

TEXTS = {
    "競技場閘門": ("Arena Gate", "アリーナのゲート"),
    "遭遇：路障": ("Encounter: Roadblock", "戦闘：バリケード"),
    "前面有收帳人在搜人，要小心。": ("There are collectors ahead, looking for someone. Be careful.", "この先で取り立て屋が人を捜している。気をつけて。"),
    "前面的追兵都倒了。": ("Everyone chasing you up ahead is down.", "この先の追っ手は全員倒した。"),
    "遭遇：街心": ("Encounter: Plaza", "戦闘：広場"),
    "廣場有收帳人，小心還有人會來。": ("There are collectors in the plaza. Be careful, more may come.", "広場に取り立て屋がいる。後からも来るので気をつけて。"),
    "廣場暫時安全了。": ("The plaza is safe for now.", "広場はひとまず安全になった。"),
    "遭遇：保險箱守衛": ("Encounter: Safe Guards", "戦闘：金庫の見張り"),
    "有人守著保險箱，要小心。": ("Someone's guarding the safe. Be careful.", "金庫に見張りがいる。気をつけて。"),
    "保險箱安全了": ("The safe is clear.", "金庫はもう安全だ。"),
    "遭遇：上層走道": ("Encounter: Upper Walkway", "戦闘：上の通路"),
    "走道有守衛，小心還有人會來。": ("There are guards on the walkway. Be careful, more may come.", "通路に見張りがいる。後からも来るので気をつけて。"),
    "走道暫時安全了。": ("The walkway is safe for now.", "通路はひとまず安全になった。"),
}


def localized(text):
    """{"en": ..., "ja": ...} for a Chinese encounter text, or None when it has no translation yet."""
    pair = TEXTS.get(text)
    return {"en": pair[0], "ja": pair[1]} if pair else None
