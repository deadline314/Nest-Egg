"""Localized encounter names and lock messages for chapter-one encounters and arena gates (en, ja)."""

TEXTS = {
    "競技場閘門": ("Arena Gate", "アリーナのゲート"),
    "遭遇：路障": ("Encounter: Roadblock", "戦闘：バリケード"),
    "前面有收帳人在搜人。": ("There are collectors ahead, looking for someone.", "この先で取り立て屋が人を捜している。"),
    "遭遇：街心": ("Encounter: Plaza", "戦闘：広場"),
    "廣場有收帳人。": ("There are collectors in the plaza.", "広場に取り立て屋がいる。"),
    "遭遇：保險箱守衛": ("Encounter: Safe Guards", "戦闘：金庫の見張り"),
    "有人守著保險箱。": ("Someone's guarding the safe.", "金庫に見張りがいる。"),
    "遭遇：上層走道": ("Encounter: Upper Walkway", "戦闘：上の通路"),
    "遭遇：走道巡查": ("Encounter: Walkway Patrol", "戦闘：通路の巡回"),
    "走道有守衛。": ("There are guards on the walkway.", "通路に見張りがいる。"),
}


def localized(text):
    """{"en": ..., "ja": ...} for a Chinese encounter text, or None when it has no translation yet."""
    pair = TEXTS.get(text)
    return {"en": pair[0], "ja": pair[1]} if pair else None
