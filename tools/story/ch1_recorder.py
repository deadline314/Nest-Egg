"""紅色錄音機（NE-612；設計 design/27-one-loop 第 7 節）：發傳單那一家的東西，從街上帶回櫃台，還、當、留。

玩法與旗標在 game/level/recorder_loop.gd，這裡只有台詞。句子由故事線定稿；日文與英文在 tools/story/i18n/ch1_kasa.json。
背蓋的字由畫面上那台錄音機自己顯示，不再用一句旁白重念。
"""
from __future__ import annotations

SPEAKERS = {
    "tape_kid": {"name": "錄音裡的孩子", "color": "#e6d2a0", "portrait": "res://art/portraits/system.png"},
    "tape_dad": {"name": "錄音裡的爸爸", "color": "#c9b48a", "portrait": "res://art/portraits/system.png"},
    "shop_ledger": {"name": "帳本", "color": "#ded5b0", "portrait": "res://art/portraits/system.png", "formal": True},
    "wh_guard": {"name": "倉庫的守衛", "color": "#c8b090", "portrait": "res://art/portraits/night_worker.png"},
}
# 和 data/owned_things/ch1_recorder.json 的 pawn_credits 同一個數字（RecorderLoopSuite 會比對）。
PAWN_CREDITS = 80
# recorder_loop.gd 與撿起它的那一刻寫入。
FLAGS = ("ch1_recorder_taken", "ch1_recorder_kept", "ch1_recorder_returning", "ch1_recorder_pawned", "ch1_recorder_returned",
         "ch1_recorder_with_guard")
QUESTION = ("tape_kid", "爸，我最不敢吃的是什麼？")
TALKS = {
    "ch1_t_rec_counter": (
        ("old_k", "這個哪裡撿的？"),
        ("rin", "街上。收帳的撞到棚子，它就掉下來了。"),
        ("old_k", "燈拿過來一點。天線斷掉了，可是裡面沒有壞喔。")),
    "ch1_t_rec_hand_flyer": (
        ("rin", "這個字跟傳單背面的一樣。"),
        ("old_k", "那就是她兒子寫的啊，他寫字都會寫到格子外面。")),
    "ch1_t_rec_hand": (
        ("rin", "這是誰家小孩寫的？"),
        ("old_k", "發傳單那個太太的兒子啦，他在我門口也寫過。")),
    "ch1_t_rec_rewind": (("old_k", "帶子轉到底了，先倒回去喔。"),),
    "ch1_t_rec_after": (
        ("rin", "後面沒有了。"),
        ("old_k", "妳是不敢吃紅蘿蔔喔。"),
        ("rin", "又沒有人問你。")),
    "ch1_t_rec_return": (
        ("rin", "我拿去還她。"),
        ("old_k", "天線我接好了。棚子那邊會漏水，叫她放裡面一點喔。")),
    "ch1_t_rec_pawn": (
        ("rin", "這台可以當多少？"),
        ("old_k", "人家的東西，我就先收著喔。錢妳拿去，她來拿的時候我不會跟她收。")),
    "ch1_t_rec_keep": (
        ("rin", "我先借用一下。"),
        ("old_k", "妳有跟人家講嗎？"),
        ("rin", "我等一下遇到再講。")),
    "ch1_t_rec_flyer_return": (
        ("flyer", "這台怎麼會在妳那裡？收帳的一來我就先跑了，來不及拿。"),
        ("rin", "剛剛有人撞到棚子，它摔下來了。天線是老K接的。"),
        ("flyer", "裡面那段還在嗎？我兒子每天都問他爸一樣的問題，答錯了就洗掉重錄。"),
        ("rin", "有答對過嗎？"),
        ("flyer", "有啊，上禮拜對了一次，他高興到半夜都不睡覺。")),
    "ch1_t_rec_flyer_soup": (
        ("flyer", "發完這疊就有湯了，我要拿去倉庫給我先生喝。"),
        ("rin", "他們會讓妳進去？"),
        ("flyer", "後門那個人很愛吃麵啊。外面一敲碗他就跑出去，我湯都送完了，他還在加辣椒。")),
    "ch1_t_rec_flyer_pawned": (
        ("flyer", "妳有看到一台錄音機嗎？我放在上面那個棚子，剛剛去拿就不見了。"),
        ("rin", "……妳去巢蛋當舖問問看。"),
        ("flyer", "當舖？我又沒有拿去當。")),
    "ch1_t_rec_shelf_empty": (
        ("rin", "剛剛那台呢？"),
        ("old_k", "倉庫的人進來躲雨，說晚上顧門很無聊，我就借他聽一晚喔。")),
    "ch1_t_rec_flyer_kept": (
        ("flyer", "妳有看到一台錄音機嗎？背面有我兒子寫的字。"),
        ("rin", "……什麼顏色的？"),
        ("flyer", "紅的啊。算了，我再去上面找一次。")),
    # 老K在帳本上記的那一行。付錢的欄位照樣空著，第五章才查得到是誰。
    "ch1_t_rec_ledger_return": (("shop_ledger", "錄音機一台　凜拿去還　天線接好，沒收錢"),),
    "ch1_t_rec_ledger_pawn": (("shop_ledger", f"錄音機一台　凜拿來的　給她 {PAWN_CREDITS}，等人家來拿"),),
    "ch1_t_rec_ledger_keep": (("shop_ledger", "錄音機一台　凜帶走了　天線還沒接"),),
    "ch1_t_rec_flyer_never": (("flyer", "我的錄音機還在上面那個棚子，等那些人走了我再去拿。"),),
}
BUBBLES = {
    "ch1_t_rec_pickup": (("rin", "還在轉欸。"),),
    "ch1_b_rec_tape": (QUESTION, ("tape_dad", "這個喔……你等一下，我想一下。")),
    "ch1_b_rec_decoy": (QUESTION,),
    "ch1_b_rec_stall_lit": (("dock_worker", "這首我會唱。妳轉大聲一點，雨吵死了。"),),
    "ch1_b_rec_guard": (("wh_guard", "所以他到底不敢吃什麼啊？怎麼沒有錄完。"),),
}
# 三個決定：選了哪一個，由接著播的那一段分出來。略過時當作先帶在身上，東西不會不見。
CHOICE = "ch1_t_rec_choice"
OPTIONS = (("return", "拿去還她"), ("pawn", "當給老K"), ("keep", "先帶在身上"))


def scenes() -> dict[str, dict]:
    built = {ident: {"mode": "dialogue", "lines": _lines(lines)} for ident, lines in TALKS.items()}
    built.update({ident: {"mode": "bubbles", "lines": _lines(lines)} for ident, lines in BUBBLES.items()})
    options = [{"id": ident, "text": text, "target": f"ch1_t_rec_{ident}"} for ident, text in OPTIONS]
    built[CHOICE] = {"mode": "animated", "overlay": True, "steps": [
        {"do": "choice", "text": "這台要怎麼辦？", "default": "keep", "middle": True, "options": options}]}
    return built


def _lines(pairs) -> list[dict]:
    return [{"speaker": who, "text": text} for who, text in pairs]
