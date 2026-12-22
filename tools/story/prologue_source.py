"""ST-16 序章「雨裡的燈」：依 design/13-story-v2/PROLOGUE_SCRIPT.md 的 P01～P06 寫成遊戲劇本。

與製作稿的差異（配合實際機制，意思不變）：
- 製作稿的試貨是「借訓練槍、刀」；遊戲沒有借用裝備的存檔投影，改成用凜自己的槍與徒手近戰試老 K 剛收的靶與訓練器，
  台詞把「試這把槍」改成「試這批器材」。不發槍、不改裝備、不給錢。
- P06 的收膠帶、扣門扣與關燈三個小互動併入和老 K 收尾的對話；鷺的聯絡在收尾對話裡用電話說。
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


def _p01():
    st = "ch1_pawnshop_front"
    y = legacy.FLOOR[st]
    steps = [
        {"do": "scene", "id": "rainy_harbor", "pos": [320, 330], "fade": 1.0},
        legacy.narrate(["沉港市的下層港區，雨沒有停過，水位每晚都在漲。", "在這座城市，人死了還可以再來一次。"], 2.6),
        # 標題移到左邊的水面與霧上方，不壓到右邊當舖的牆與掛燈（BG-116）
        legacy.title("序章　雨裡的燈", "巢蛋當舖", 1.8, x=-110.0),
        # 21:9 遮幅（ST-22）：腳底在對話框頂（y≈232）之上、頭頂在上黑邊（y≈43）之下，人在畫面上約 3 倍。
        # 演員用這個舞台量過的縮放、鏡頭拉遠到 0.88（ST-10）：人在畫面上一樣大，但櫃台回到約 0.65 個身高；
        # 直接把人縮到 2.9 的話櫃台會高到胸口以上。
        # 走位照 CH01_STAGING_REQUESTS.md（NE-500，shop_staging.prologue_shop）：老 K 在櫃台後擦手、凜進門甩雨、掏本子寫數字、「保單」之後老 K 停手。
        *shop_staging.prologue_shop(say, legacy.wait, legacy.fade),
    ]
    return {"mode": "animated", "pose_policy": "supported", "budget": 40.0, "steps": legacy.spaced(steps)}


def build():
    """回傳 (scenes, quests, dispatch)；場景 id 都以 ch1_p 開頭。"""
    s = {}
    s["ch1_p01_door"] = _p01()
    # 門外雨裡的街頭廣播：不鎖操作，邊走邊讀（地圖觸發點在 build_ch1.py 的序章）。
    s["ch1_p01_announce"] = {"mode": "radio", "lines": lines(("voice", "沉港市復原服務提醒您，出門前請確認自己的登記與接應地點。"))}
    # P02：工作桌旁的對話（走到工作桌才算完成移動練習）、自願閱讀的目錄、跳上搬貨台取工具。
    # 晴岸的話移到開場（ST-68）；工作桌只交代今天的貨與工具，仍是走到工作桌才算完成移動練習。
    s["ch1_p02_talk"] = {"mode": "dialogue", "map_interaction": True, "lines": lines(
        ("old_k", "今天收的都在後面，單子在桌上。"),
        ("rin", "又一整批？上次那箱訓練彈還沒賣完。"),
        ("old_k", "便宜嘛。工具在搬貨台上，妳跳上去拿，我這腰上不去喔。"))}
    s["ch1_p02_catalog"] = {"mode": "dialogue", "lines": lines(
        ("note", "晴岸住宅目錄：日照區邊緣住宅，標價480,000信用點。看房須預約，目錄不代表已經購屋。"),
        ("note", "凜的手記：目前存了27,400。還沒拿到的錢不算。"),
        ("rin", "窗戶真大。"))}
    # 拿到工具後老 K 跟到後面的白線外看試貨（見 build_ch1.py 的站位），P03～P04 的話改成邊練邊說的氣泡。
    s["ch1_p02_tool"] = {"mode": "bubbles", "lines": lines(("rin", "就這個？"))}
    # P03：射擊線。
    s["ch1_p03_range"] = {"mode": "bubbles", "lines": lines(
        ("old_k", "用妳自己的槍打打看，看這靶準不準。"),
        ("rin", "你站後面一點，白線外面。"),
        ("old_k", "好好好。先打下面那個喔。"),
        ("rin", "鉸鏈是新換的。你又被騙了。"))}
    s["ch1_p03_hit"] = {"mode": "bubbles", "lines": lines(
        ("old_k", "妳看，很準啊，哪有被騙。"),
        ("rin", "是我準。它的框在晃。"),
        ("old_k", "上面還有一個，想打就跳上去。不想就往後走。"))}
    s["ch1_p03_high"] = {"mode": "bubbles", "lines": lines(("rin", "這個也晃。"))}
    # P04：橡膠靶、訓練器、衝刺線。
    s["ch1_p04_intro"] = {"mode": "bubbles", "lines": lines(
        ("old_k", "刀也試試。巷子窄，槍轉不過來的。"),
        ("rin", "這個都裂了，你還賣？"),
        ("old_k", "貼一貼就好啦。旁邊那台會打人，打之前燈會亮，看到再擋喔。"),
        ("rin", "你先把它調慢一點。"))}
    s["ch1_p04_melee"] = {"mode": "bubbles", "lines": lines(("rin", "握得住，可以賣。"))}
    s["ch1_p04_fall"] = {"mode": "dialogue", "map_interaction": True, "lines": lines(
        ("old_k", "停停停，機器關了。有沒有怎樣？"),
        ("rin", "墊子捲起來了，不算。"),
        ("old_k", "好，不算。燈亮了再舉盾喔。"))}
    s["ch1_p04_guard"] = {"mode": "bubbles", "lines": lines(("rin", "看吧，擋到了。"))}
    # 老 K 已回櫃台，凜可邊走邊讀收尾。
    s["ch1_p04_dash"] = {"mode": "radio", "lines": lines(
        ("rin", "靶框鬆了，那根桿子太長，其他可以賣。"),
        ("old_k", "好啦好啦，我寫上去。妳過來櫃台，有張單子給妳看。"))}
    # P05：服務單與老 K 的說明；依剛才是否真的被訓練器打停而分兩種收尾。
    service = [
        ("rin", "上面寫復原會忘東西。這個我的保單有包嗎？"),
        ("old_k", "有啦有啦。那是寫給別人看的，跟妳沒關係喔。"),
        ("rin", "那你叫我看什麼？"),
        ("old_k", "最下面那行。電話亭要進去按一下，走過去的不算。妳每次都忘。"),
    ]
    s["ch1_p05_service_fall"] = {"mode": "dialogue", "completion_policy": "main_terminal_results_v1", "results": done("ch1_prologue_service_heard"), "lines": lines(*service,
        ("old_k", "剛才那一跤不用寫上去喔，摔在墊子上又不算死。"))}
    s["ch1_p05_service_clean"] = {"mode": "dialogue", "completion_policy": "main_terminal_results_v1", "results": done("ch1_prologue_service_heard"), "lines": lines(*service,
        ("old_k", "好了，單子收一收，飯要涼了喔。"))}
    s["ch1_p05_sheet"] = {"mode": "dialogue", "lines": lines(
        ("note", "沉港市公共復原服務說明：復原需要有效登記、備份與接應地點，不保證每次都能執行。"),
        ("note", "首次建檔與一般復原不同，請依服務人員指示辦理。"),
        ("note", "復原會產生費用，也可能消耗契約承擔者的記憶。"),
        ("note", "電話亭的確認紀錄用來查找最近的備份與接應位置；地圖上的標記不代表已經辦妥登記。"))}
    # P06：收尾與鷺的聯絡，交到第一章的第一個目標。
    s["ch1_p06_call"] = {"mode": "dialogue", "completion_policy": "main_terminal_results_v1", "results": done("ch1_prologue_done", "ch1_prologue_exit"), "lines": lines(
        ("egret", "小鬼，我在妳家屋頂。有個差事，吃飽再上來。"),
        ("rin", "妳就不能走一次正門？"),
        # 收尾兩句併成一句（ST-16 鎖定壓縮）：走側門由門上的提示與任務目標接手。
        ("old_k", "叫她也下來吃啦，飯煮太多了喔。"))}
    s["ch1_p_k_wait"] = {"mode": "animated", "overlay": True, "steps": [
        say("old_k", "東西都在後面，慢慢試，不急喔。")]}
    s["ch1_p_k_backyard"] = {"mode": "animated", "overlay": True, "steps": [
        say("old_k", "我在這裡看，妳試妳的。")]}
    s["ch1_p_k_after"] = {"mode": "animated", "overlay": True, "steps": [
        say("old_k", "飯在廚房，旁邊那扇門進去。吃完再上屋頂喔。")]}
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
             "background": "老 K 今天收了一批靶和訓練器，要你幫忙試。試完晚飯在廚房保溫，鷺說有份差事。",
             "reward": "練過基本動作，這趟沒有報酬。",
             "complete_flag": "ch1_prologue_exit",
             "steps": [step("看看工作桌上今天要試的器材", "ch1_prologue_bench_done", 24),
                       step("取下搬貨台上的試貨工具", "ch1_prologue_jump_done", 30, 17),
                       step("試訓練槍的落點", "ch1_prologue_shot_done", 60),
                       step("試橡膠靶的近戰手感", "ch1_prologue_melee_done", 79),
                       step("試訓練器的正面防禦", "ch1_prologue_guard_done", 90),
                       step("試地上的衝刺訓練線", "ch1_prologue_dash_done", 103),
                       step("回櫃台，聽老 K 說明復原服務", "ch1_prologue_service_heard", 38),
                       step("跟老 K 收尾，從旁邊的門回店裡", "ch1_prologue_exit", 40)]}
    defaults = {name: False for name in (
        "ch1_prologue_bench_done", "ch1_prologue_jump_done", "ch1_prologue_range_reached", "ch1_prologue_shot_done", "ch1_prologue_high_shot_done",
        "ch1_prologue_trainer_reached", "ch1_prologue_melee_done", "ch1_prologue_guard_done", "ch1_prologue_dash_done", "ch1_prologue_fall_shown",
        "ch1_prologue_service_heard", "ch1_prologue_done", "ch1_prologue_skipped", "ch1_prologue_exit")}
    # 舊存檔已經在第一章（吃過晚飯）就視為走過序章，不倒塞序章。
    derived = {"ch1_prologue_exit": {"any": [flag("ch1_prologue_done"), flag("ch1_prologue_skipped"), flag("ch1_dinner_done")]}}
    return s, [quest], defaults, derived
