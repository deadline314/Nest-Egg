"""ST-16 序章「雨裡的燈」：依 design/13-story-v2/PROLOGUE_SCRIPT.md 的 P01～P06 寫成遊戲劇本。

與製作稿的差異（配合實際機制，意思不變）：
- 製作稿的試貨是「借訓練槍、刀」；遊戲沒有借用裝備的存檔投影，改成用凜自己的槍與徒手近戰試老K剛收的靶與訓練器，
  台詞把「試這把槍」改成「試這批器材」。不發槍、不改裝備、不給錢。
- P06 的收膠帶、扣門扣與關燈三個小互動併入和老K收尾的對話；鷺的聯絡在收尾對話裡用電話說。
- 練習倒地由訓練站處理：訓練器打中只會停機並補回生命，不會死亡、不計死亡次數、不扣錢、不碰初次建檔。
本檔只產生資料，由 ch1_runtime_backend.py 合進 data/story/ch1_kasa.json。
"""
from __future__ import annotations

import build_ch1_story as legacy

SPEAKERS = {"note": {"name": "紙本", "color": "#ded5b0", "portrait": "res://art/portraits/system.png", "formal": True}}
LEVEL = "res://data/levels/ch1_prologue.tres"


def say(speaker, text):
    return {"do": "say", "speaker": speaker, "text": text}


def lines(*pairs):
    return [{"speaker": s, "text": t} for s, t in pairs]


def flag(name, value=True):
    return {"flag": name, "equals": value}


def done(*flags):
    return [{"kind": "flag", "id": f, "value": True} for f in flags]


import shop_staging  # noqa: E402


NARRATION_BOX = [44, 214, 240]  # 開場旁白：左邊的水面，當舖的牆從畫面 x 305 開始


def _p01():
    steps = [
        {"do": "scene", "id": "rainy_harbor", "pos": [320, 330], "fade": 1.0},
        # 一次一句，放在左邊的海面上，不壓到當舖的招牌（ST-89）
        legacy.narrate(["沉港市的下層港區，雨沒有停過，水位每晚都在漲。"], 2.0, at=NARRATION_BOX),
        legacy.narrate(["在這座城市，人死了還可以再來一次。"], 2.2, at=NARRATION_BOX),
        # 標題移到左邊的水面與霧上方，不壓到右邊當舖的牆與掛燈（BG-116）
        legacy.title("序章　雨裡的燈", "巢蛋當舖", 1.8, x=-110.0),
        # 21:9 遮幅（ST-22）：腳底在對話框頂（y≈232）之上、頭頂在上黑邊（y≈43）之下，人在畫面上約 3 倍。
        # 演員用這個舞台量過的縮放、鏡頭拉遠到 0.88（ST-10）：人在畫面上一樣大，但櫃台回到約 0.65 個身高；
        # 直接把人縮到 2.9 的話櫃台會高到胸口以上。
        # 走位照 CH01_STAGING_REQUESTS.md（NE-500，shop_staging.prologue_shop）：老K在櫃台後擦手、凜進門甩雨、掏本子寫數字、「保單」之後老K停手。
        *shop_staging.prologue_shop(say, legacy.wait, legacy.fade),
    ]
    # 44 秒：旁白一次一句、存錢本近景停一下，各多一秒多（ST-89、ST-94）
    return {"mode": "animated", "pose_policy": "supported", "budget": 44.0, "steps": legacy.spaced(steps)}


def build():
    """回傳 (scenes, quests, dispatch)；場景 id 都以 ch1_p 開頭。"""
    s = {}
    s["ch1_p01_door"] = _p01()
    # 門外雨裡的街頭廣播：不鎖操作，邊走邊讀（地圖觸發點在 build_ch1.py 的序章）。
    s["ch1_p01_announce"] = {"mode": "radio", "lines": lines(("voice", "沉港市復原服務提醒您，出門前請確認自己的登記與接應地點。"))}
    # P02：工作桌旁的對話（走到工作桌才算完成移動練習）、自願閱讀的目錄、跳上搬貨台取工具。
    # 晴岸的話移到開場（ST-68）；工作桌只交代今天的貨與工具，仍是走到工作桌才算完成移動練習。
    s["ch1_p02_talk"] = {"mode": "dialogue", "map_interaction": True, "lines": lines(
        ("old_k", "今天收來的東西都放在後面，單子在桌上。"),
        ("rin", "你怎麼又買一整批？上次那箱訓練彈都還沒賣完欸。"),
        ("old_k", "因為很便宜嘛。工具放在搬貨台上，妳跳上去拿一下，我的腰上不去了喔。"))}
    s["ch1_p02_catalog"] = {"mode": "dialogue", "lines": lines(
        ("note", "晴岸住宅目錄：日照區邊緣的房子，標價480,000信用點。看房請先預約。"),
        ("note", "凜的手記：目前存了27,400。還沒拿到的錢不算。"),
        ("rin", "窗戶真大。"))}
    # 拿到工具後老K跟到後面的白線外看試貨（見 build_ch1.py 的站位），P03～P04 的話改成邊練邊說的氣泡。
    s["ch1_p02_tool"] = {"mode": "bubbles", "lines": lines(("rin", "就只有這個？"))}
    # P03：射擊線。
    s["ch1_p03_range"] = {"mode": "bubbles", "lines": lines(
        ("old_k", "妳用自己的槍打打看，看這個靶準不準。"),
        ("rin", "你先退後一點，站到白線外面去。"),
        ("old_k", "好好好。妳先打下面那個喔。"),
        ("rin", "這個鉸鏈是後來才換上去的，你又被騙了。"))}
    s["ch1_p03_hit"] = {"mode": "bubbles", "lines": lines(
        ("old_k", "妳看，很準啊，哪有被騙。"),
        ("rin", "那是我打得準。你看，它的框一直在晃。"),
        ("old_k", "上面還有一個，妳想打就跳上去打，不想打的話就往後面走。"))}
    s["ch1_p03_high"] = {"mode": "bubbles", "lines": lines(("rin", "這個也晃。"))}
    # P04：橡膠靶、訓練器、衝刺線。
    s["ch1_p04_intro"] = {"mode": "bubbles", "lines": lines(
        ("old_k", "刀也順便試一下。巷子那麼窄，妳拿槍會轉不過來。"),
        ("rin", "這個都裂了，你還賣？"),
        ("old_k", "貼一貼就好啦。旁邊那台會打人，妳看到燈亮就趕快把盾舉起來喔。"),
        ("rin", "你先把它調慢一點。"))}
    s["ch1_p04_melee"] = {"mode": "bubbles", "lines": lines(("rin", "這把還滿好握的，可以賣。"))}
    s["ch1_p04_fall"] = {"mode": "dialogue", "map_interaction": True, "lines": lines(
        ("old_k", "停停停，機器我關掉了。妳有沒有怎麼樣？"),
        ("rin", "是墊子捲起來害我絆到，這次不算。"),
        ("old_k", "好好好，這次不算。下次妳看到燈亮，就要舉盾喔。"))}
    s["ch1_p04_guard"] = {"mode": "bubbles", "lines": lines(("rin", "你看，我擋到了。"))}
    # 老K已回櫃台，凜可邊走邊讀收尾。
    s["ch1_p04_dash"] = {"mode": "radio", "lines": lines(
        ("rin", "靶框鬆掉了，那根桿子也太長，其他的都可以賣。"),
        ("old_k", "好啦好啦，我寫上去。妳過來櫃台，我有張單子要給妳看。"))}
    # P05：服務單與老K的說明；依剛才是否真的被訓練器打停而分兩種收尾。
    service = [
        ("rin", "上面寫說復原之後會忘記事情。我的保單有包含這個嗎？"),
        ("old_k", "有啦有啦。那是寫給別人看的，跟妳沒關係喔。"),
        ("rin", "那你叫我看什麼？"),
        ("old_k", "看最下面那行。電話亭要走進去按才算數，路過的不算，妳每次都忘記。"),
    ]
    s["ch1_p05_service_fall"] = {"mode": "dialogue", "completion_policy": "main_terminal_results_v1", "results": done("ch1_prologue_service_heard"), "lines": lines(*service,
        ("old_k", "妳剛才跌倒那次不用寫上去喔，摔在墊子上又不會死。"))}
    s["ch1_p05_service_clean"] = {"mode": "dialogue", "completion_policy": "main_terminal_results_v1", "results": done("ch1_prologue_service_heard"), "lines": lines(*service,
        ("old_k", "好了，單子收一收，飯都要涼掉了喔。"))}
    s["ch1_p05_sheet"] = {"mode": "dialogue", "lines": lines(
        ("note", "沉港市公共復原服務說明：復原需要有效登記、備份與接應地點，不保證每次都能執行。"),
        ("note", "首次建檔與一般復原不同，請依服務人員指示辦理。"),
        ("note", "復原會產生費用，也可能消耗契約承擔者的記憶。"),
        ("note", "電話亭會記下最近的備份與接應位置。地圖上有標記，不代表已經辦好登記。"))}
    # P06：收尾與鷺的聯絡，交到第一章的第一個目標。
    s["ch1_p06_call"] = {"mode": "dialogue", "completion_policy": "main_terminal_results_v1", "results": done("ch1_prologue_done", "ch1_prologue_exit"), "lines": lines(
        ("egret", "小鬼，我在妳家屋頂。有個工作給妳做，吃飽之後再上來。"),
        ("rin", "妳就不能走一次正門？"),
        # 收尾兩句併成一句（ST-16 鎖定壓縮）：走側門由門上的提示與任務目標接手。
        ("old_k", "妳叫她也下來一起吃啦，我飯煮太多了喔。"))}
    s["ch1_p_k_wait"] = {"mode": "animated", "overlay": True, "steps": [
        say("old_k", "東西都在後面，妳慢慢試，不急喔。")]}
    s["ch1_p_k_backyard"] = {"mode": "animated", "overlay": True, "steps": [
        say("old_k", "我站在這邊看就好，妳慢慢來。")]}
    s["ch1_p_k_after"] = {"mode": "animated", "overlay": True, "steps": [
        say("old_k", "飯在廚房，從旁邊那扇門進去就是了。妳吃完再上屋頂喔。")]}
    s["ch1_dispatch_prologue_old_k"] = {"mode": "dispatch", "routes": [
        {"when": {"all": [flag("ch1_prologue_exit"), {"not": flag("ch1_dinner_done")}]}, "target": "ch1_p_k_after"},
        {"when": {"all": [flag("ch1_prologue_service_heard"), {"not": flag("ch1_prologue_done")}]}, "target": "ch1_p06_call"},
        {"when": {"all": [flag("ch1_prologue_dash_done"), flag("ch1_prologue_fall_shown"), {"not": flag("ch1_prologue_service_heard")}]}, "target": "ch1_p05_service_fall"},
        {"when": {"all": [flag("ch1_prologue_dash_done"), {"not": flag("ch1_prologue_service_heard")}]}, "target": "ch1_p05_service_clean"},
        {"when": {}, "target": "ch1_p_k_wait"},
    ]}

    # 格座標指向完成這一步的那個物件或人物（tests/suite/test_ch1_map.gd 會核對）。
    def step(title, done_flag, x, y=19):
        return {"title": title, "complete_flag": done_flag, "location": {"level": LEVEL, "cell": [x, y]}}
    quest = {"id": "ch1_prologue", "kind": "main", "title": "試完器材，回店吃飯",
             "background": "老K今天收了一批靶和訓練器，要你幫忙試。試完去廚房吃晚飯，鷺說有工作要給你。",
             "reward": "",
             "complete_flag": "ch1_prologue_exit",
             "steps": [step("看看工作桌上今天要試的器材", "ch1_prologue_bench_done", 24),
                       step("跳上搬貨台，拿試貨的工具", "ch1_prologue_jump_done", 30, 17),
                       step("試試看訓練槍打得準不準", "ch1_prologue_shot_done", 60),
                       step("拿刀砍橡膠靶", "ch1_prologue_melee_done", 79),
                       step("舉盾擋住訓練器", "ch1_prologue_guard_done", 90),
                       step("衝刺一次，衝過地上那條線", "ch1_prologue_dash_done", 103),
                       step("回櫃台，聽老K講復原的事", "ch1_prologue_service_heard", 38),
                       step("跟老K說一聲，從旁邊的門回店裡", "ch1_prologue_exit", 40)]}
    defaults = {name: False for name in (
        "ch1_prologue_bench_done", "ch1_prologue_jump_done", "ch1_prologue_range_reached", "ch1_prologue_shot_done", "ch1_prologue_high_shot_done",
        "ch1_prologue_trainer_reached", "ch1_prologue_melee_done", "ch1_prologue_guard_done", "ch1_prologue_dash_done", "ch1_prologue_fall_shown",
        "ch1_prologue_service_heard", "ch1_prologue_done", "ch1_prologue_skipped", "ch1_prologue_exit")}
    # 舊存檔已經在第一章（吃過晚飯）就視為走過序章，不倒塞序章。
    derived = {"ch1_prologue_exit": {"any": [flag("ch1_prologue_done"), flag("ch1_prologue_skipped"), flag("ch1_dinner_done")]}}
    return s, [quest], defaults, derived
