"""第三章「晴岸」的作者來源（ST-21）：劇本 design/13-story-v2/SCRIPT_CH03.md 的 C00～C23 落成段落、選擇、結果與任務。

台詞照劇本；劇本描述的動作（推碗、轉輪、扶椅）由演出與擺設表現，不寫成台詞。
新動詞一律用既有的選擇演出：排水是選轉輪方向、隔離是選要關的開關、對帳是依序確認三個事實、看房是量窗與記提案；
選錯有一句完整的提示，再選一次，不扣東西。旗標名稱避開和前章只差一兩個字的寫法（見 CH03_IMPLEMENTATION.md）。
轉譯與寫檔：python3 tools/story/build_ch3_story.py
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

from ch1_closure import (Option, ProductionSource, Quest, QuestStep, all_of, any_of, flag, grant, item,  # noqa: E402
                         negate, set_flag, transaction)
import showroom_stamp_staging
import showroom_late_window
import ch3_kitchen

from build_ch1_story import (actor as stage_actor, cam as stage_cam, face as stage_face, move as stage_move,  # noqa: E402
                             pose as stage_pose, say as stage_say, sfx as stage_sfx, stage as stage_scene, wait as stage_wait)
from chapter_compiler import route_back_to_choices  # noqa: E402
from ch1_closure import beats  # noqa: E402

CHAPTER = {
    "id": "ch3_clearwater", "title": "第三章　晴岸", "subtitle": "夾層診所・玻璃邊緣",
    "end_title": "第三章　晴岸　完",
    "teaser": "鷺要帶凜去見一個人。下禮拜天，她應該會在那裡。",
    "release_note": "進度已保存。",
}

SPEAKERS = {
    "rin": {"name": "凜", "color": "#ff3fa4", "portrait": "res://art/portraits/rin.png"},
    "old_k": {"name": "老K", "color": "#ffd23f", "portrait": "res://art/portraits/old_k.png"},
    "lamp": {"name": "燈", "color": "#8fe39a", "portrait": "res://art/portraits/lamp.png"},
    "egret": {"name": "鷺", "color": "#b8c4d6", "portrait": "res://art/portraits/egret.png"},
    "zhi": {"name": "芷姐", "color": "#a8d8d0", "portrait": "res://art/portraits/zhi.png"},
    "janus": {"name": "守門人", "color": "#c8b8a0", "portrait": "res://art/portraits/janus.png"},
    "lin": {"name": "林小姐", "color": "#f0d0a8", "portrait": "res://art/portraits/lin.png"},
    "ye": {"name": "葉", "color": "#c8d8f0", "portrait": "res://art/portraits/ye.png"},
    "ahan": {"name": "阿翰的錄音", "color": "#c8c0e8", "portrait": "res://art/portraits/system.png", "formal": True},
    "panel": {"name": "控制箱", "color": "#9ad7ff", "portrait": "res://art/portraits/system.png", "formal": True},
    "label": {"name": "說明", "color": "#ded5b0", "portrait": "res://art/portraits/system.png", "formal": True},
    # 廣場貨梯等交班的護理員（ST-61）。
    "shift_nurse": {"name": "早班護理員", "color": "#a8d0c8", "portrait": "res://art/portraits/nurse.png"},
}

# 劇本第 5 節的金額（NE-231 可以調整資源檔的數字；這裡只引用交易）。
TRANSACTIONS = {
    "ch3.report_reconciled": ("ch3_report_reconciled", 180),   # C08 三處核對與異議回執
    "ch3.gate_disabled": ("ch3_gate_disabled", 100),           # C12 門禁裝置停機回執
    "ch3.sq3_room": ("ch3_sq3_room", 20),                      # C16 房間提案（SQ3-C1）
    "ch3.sq7_tape": ("ch3_sq7_tape", 20),                      # C09 借出阿翰的錄音（SQ7-G1）
    "ch3.sq7_name": ("ch3_sq7_name", 20),                      # C19 看清葉手背的字（SQ7-G2）
    "ch3.sq9_badge": ("ch3_sq9_badge", 40),                    # ST-65 找回護理員的識別證
}

DOCUMENTS = {
    "ch3_review_slip": {
        "name": "核閱號Q17", "icon": "doc_stub", "description": "芷姐給的號碼，可以看三份公開資料，不能拿來開門。",
        "body": "夾層診所公開查核，核閱號Q17。可以看月報17的公開報表、護理輪班表和追蹤名冊。資料只寫編號，沒有姓名。這個號碼不能開病房的門。"},
    "ch3_report_p17": {
        "name": "公開報表P17副本", "icon": "doc_notice", "description": "報表寫一批一百人，耗損比例3%。頁尾有八個編號沒算進去。",
        "body": "月報17追蹤同一批錨人100名，編號從R17-001到R17-100。結論寫需要持續護理的有3名，耗損比例3%。頁尾小字寫著：八個編號轉到別處，不算在護理人數裡，去向是帳房。八個編號：R17-012、018、024、037、053、067、082、096。"},
    "ch3_roster_n17": {
        "name": "護理輪班表N17副本", "icon": "doc_log", "description": "白班十一個編號，晚班也是同樣十一個。看起來像二十二個人，其實是十一個。",
        "body": "月報17這一批錨人，三十日白班和晚班的紀錄。兩班寫的是同樣十一個編號，就是報表上的三名，加上轉走的八名。交班一共看了22次，人只有11名。"},
    "ch3_register_t17": {
        "name": "追蹤名冊T17副本", "icon": "doc_log", "description": "轉走的八個人還是同一批的，到月底都還需要護理。",
        "body": "追蹤對象：1日建檔的同一批錨人，共100名，換了院區也照樣算在內。留在本站護理的3名，轉走的8名，到月底都還需要護理。轉走只是換了院區，不是治好了。"},
    "ch3_petition_receipt": {
        "name": "異議回執", "icon": "doc_stub", "description": "公開報表寫3%，實際追蹤是11%，對不起來。已經請公布報表的單位答覆。",
        "body": "公開查核Q17的異議回執。三份資料對過了：公開報表寫3%，同一批人實際追蹤是11%。診所已經請公布報表的單位答覆。報表目前還沒有更正。"},
    "ch3_mezz_pass": {
        "name": "夾層證：公開查核", "icon": "maintenance_pass", "description": "芷姐給的證，可以走診所旁邊的通道，也可以搭邊緣電梯。",
        "body": "這是公開查核用的夾層證。可以進診所旁邊的通道、護理通道外段、邊緣電梯，還有晴岸展示的接待層。病房內門、廠房、塔跟住宅內區都不能進。"},
    "ch3_gate_receipt": {
        "name": "門禁停機回執", "icon": "doc_stub", "description": "診所請你停下門禁工作架的回執。守門人沒事，坐回櫃檯休息了。",
        "body": "門禁工作架已停機。盾架、掃描臂和通訊器都斷電了，維修插銷也拔掉了。人員平安，由護理人員照顧。報酬已付。"},
    "ch3_tour_card": {
        "name": "晴岸看房卡", "icon": "doc_flyer", "description": "林小姐給的看房卡。三間都是四十八萬，差在朝哪邊、幾點有太陽、吵不吵。",
        "body": "晴岸的三間樣品房，總價都是480,000。A晨窗朝東，上午八點到十點最亮。B靜窗朝北，太陽很少直接照進來，也比較安靜。C晚窗朝西，下午兩點到四點最亮。寫在提案欄的只是想法，不會幫你留房子。"},
    "ch3_ahan_tape": {
        "name": "阿翰的錄音", "icon": "recording", "description": "跟寄存櫃借的錄音，是家屬在找人。不能賣，也不能當。",
        "body": "錄音的人叫阿翰，一開頭先說了自己的名字，請聽的人聽他把名字說完。借出單在芷姐那裡，找到要聽的人以後，錄音要還回寄存櫃。"},
    "ch3_intake_receipt": {
        "name": "接待收件回執", "icon": "doc_stub", "description": "風控接待收了月報17的回執。只是收下，還沒有答覆。",
        "body": "風控接待已收到月報17的查核件。這張回執只代表收到，答覆會由當初公布報表的單位寄出。"},
    "ch3_trade_note": {
        "name": "凜的談話記錄", "icon": "doc_log", "description": "凜在候梯迴廊記下的話：老K拿她的備份去換了條件，沒問過她。",
        "body": "老K跟葉說，備份是他交的，條件是不要再派危險的工作給我。他沒讓我看。葉說資料在天穹那裡，是他交出去的。拿了多少錢、為什麼、還寫了什麼，都沒聽到。"},
}

# 任務步驟的真實格位（人物或物件站的那一格；區域 id 對應 data/levels/ch3_<區域>.tres）。
QUEST_LOCATIONS = {
    "old_k": ("pawnshop", 50, 19), "old_k_kitchen": ("pawnshop", 93, 19), "shop_radio": ("pawnshop", 66, 19),
    "control_box": ("plaza", 40, 35), "drain_wheel": ("pump", 30, 28), "branch_panel": ("pump", 64, 35),
    "zhi": ("clinic", 24, 19), "report": ("clinic", 34, 19), "register": ("clinic", 12, 19), "roster": ("clinic", 60, 19),
    "reading_desk": ("clinic", 38, 19), "drawer": ("clinic", 76, 19), "scanner_gate": ("gate_hall", 18, 19),
    "gatekeeper": ("gate_hall", 32, 19), "lin": ("showroom", 16, 19), "petition_box": ("office_hall", 14, 19),
    "bench": ("office_hall", 28, 19),
    "plaza_nurse": ("plaza", 21, 35), "lost_badge": ("pump", 50, 28),
}

# 人物／物件入口 → 依序檢查的段落（第一個成立的播出）。
DISPATCH = {
    "old_k": ["ch3_t_c00_breakfast", "ch3_t_c00_choice", "ch3_t_c00_revisit"],
    "supper": ["ch3_t_c22_door", "ch3_t_c22_note", "ch3_t_c22_revisit"],
    "c22_room": ["ch3_t_c22_room_set", "ch3_t_c22_room_unset"],
    "lunch_plate": ["ch3_t_lunch_plate"],
    "m3": ["ch3_t_m3_record", "ch3_t_m3_revisit"],
    "call": ["ch3_t_c23_quiet_day", "ch3_t_c23_call", "ch3_t_c23_invite", "ch3_t_c23_revisit"],
    "control_box": ["ch3_t_c01_box", "ch3_t_c02_call_early", "ch3_t_c02_call", "ch3_t_c02_box_revisit"],
    "gauge": ["ch3_t_c01_gauge", "ch3_t_c01_gauge_low"],
    # ST-61：廣場、泵室與兩處秘密空間的環境敘事（排水、貨梯通電、月報對出來之後內容會變）。
    "plaza_nurse": ["ch3_t_sq9_after", "ch3_t_sq9_return", "ch3_t_plaza_nurse", "ch3_t_plaza_nurse_ready"],
    "plaza_nurse_again": ["ch3_t_sq9_after", "ch3_t_sq9_return", "ch3_t_plaza_nurse_revisit", "ch3_t_plaza_nurse_ready"],
    "lost_badge": ["ch3_t_sq9_badge"],
    "plaza_notice": ["ch3_t_plaza_notice", "ch3_t_plaza_notice_ready"],
    "pump_locker": ["ch3_t_pump_locker", "ch3_t_pump_locker_low"],
    "clinic_cups": ["ch3_t_clinic_cups", "ch3_t_clinic_cups_checked"],
    "office_vent": ["ch3_t_office_vent"],
    "ladder": ["ch3_t_c02_ladder_locked", "ch3_t_c02_ladder", "ch3_t_c02_ladder_revisit"],
    "wheel": ["ch3_t_c02_wheel", "ch3_t_c02_wheel_revisit"],
    "panel": ["ch3_t_c02_panel_wet", "ch3_t_c02_panel", "ch3_t_c02_power", "ch3_t_c02_panel_revisit"],
    "notice": ["ch3_t_c03_notice_cut", "ch3_t_c03_notice_keep"],
    "zhi": ["ch3_t_c04_counter", "ch3_t_c04_no_index", "ch3_t_c08_zhi_revisit", "ch3_t_c04_revisit"],
    "report": ["ch3_t_c05_locked", "ch3_t_c05_report", "ch3_t_c05_revisit"],
    "roster": ["ch3_t_c05_locked", "ch3_t_c06_board", "ch3_t_c06_revisit"],
    "register": ["ch3_t_c05_locked", "ch3_t_c07_register", "ch3_t_c07_revisit"],
    "reconcile": ["ch3_t_c05_locked", "ch3_t_c08_missing_report", "ch3_t_c08_missing_roster", "ch3_t_c08_missing_register",
                  "ch3_t_c08_population", "ch3_t_c08_revisit"],
    "drawer": ["ch3_t_c05_locked", "ch3_t_c09_drawer", "ch3_t_c09_lend_again", "ch3_t_c09_revisit"],
    "gate": ["ch3_t_c10_scan", "ch3_t_c10_hint", "ch3_t_c10_revisit"],
    "gatekeeper": ["ch3_t_c12_aftercare", "ch3_t_c12_revisit"],
    "light": ["ch3_t_c13_pause", "ch3_t_c13_revisit"],
    "telescope": ["ch3_t_c14_view"],
    "lin": ["ch3_t_c15_welcome", "ch3_t_c15_hub", "ch3_t_c17_revisit"],
    "room_morning": ["ch3_t_c16_locked", "ch3_t_c16_morning", "ch3_t_c16_morning_revisit"],
    "room_quiet": ["ch3_t_c16_locked", "ch3_t_c16_quiet", "ch3_t_c16_quiet_revisit"],
    "room_late": ["ch3_t_c16_locked", "ch3_t_c16_late", "ch3_t_c16_late_revisit"],
    "proposal": ["ch3_t_c16_propose", "ch3_t_c16_repropose"],
    "petition": ["ch3_t_c18_box", "ch3_t_c18_revisit"],
    "bench": ["ch3_t_c19_early", "ch3_t_c19_watch", "ch3_t_c20_react", "ch3_t_c20_middle", "ch3_t_c19_choice", "ch3_t_c20_revisit"],
    "c19_read": ["ch3_t_c19_read_tape", "ch3_t_c19_read_new"],
}


# 夾層診所的公開櫃檯（C04，ST-21）：舞台用 art/environment/scenes/clinic.webp（1536×864 縮 0.5，鋪滿 -64..704 × -36..396）。
# 量自立繪：接待櫃檯正面左緣 x≈460、頂面 y≈213、左下角落地 y≈290（正面高約 77）；後牆踢腳線 y≈276。
# 櫃檯正面切成一塊畫在演員前面（depth front），芷姐站在櫃檯後只露出上半身；凜站在櫃檯左前方的地板上。
# 縮放照櫃檯高度定：櫃檯正面高 77 是身高的 0.62（stage_proportions 的 counter 0.6～0.64）→ 凜 58 × 2.14 ≈ 124；芷姐在後面一點，縮放 2.0。
CLINIC_STAGE = "ch3_clinic_counter"
CLINIC_FLOOR = 302
CLINIC_BEHIND = 276
# 芷姐站在電話座與螢幕之間（x 480～540 的空檔；原本在 584 被螢幕擋住腰與手，NE-502），凜站到櫃檯左端前。
CLINIC_CAST = (("rin", "rin", 420, CLINIC_FLOOR, 1, 2.14), ("zhi", "zhi", 510, CLINIC_BEHIND, -1, 2.0))
CLINIC_SHOT = (440, 196, 1.25)  # 鏡頭右緣停在立繪右緣（704）以內
# 櫃檯左端檯面低於右側。分兩塊，讓移到遞單位置的芷姐被檯面遮住腰部。
CLINIC_COUNTER_REGIONS = ([1048, 507, 164, 253], [1212, 494, 324, 266])
CLINIC_SLIP = "clinic_review_slip"
CLINIC_SLIP_ZHI = [73, 45]
CLINIC_SLIP_RIN = [19, 45]


def clinic_stage() -> dict:
    """診所公開櫃檯的舞台（data/cutscene/stages/ch3_clinic_counter.json 由 build_ch3_story.py 寫出）。"""
    background = {"kind": "sprite", "path": "res://art/environment/scenes/clinic.webp", "pos": [-64, -36.0], "scale": 0.5,
                  "filter": "linear", "source_width": 1536, "modulate": "#d2d8dc"}
    counter_front = [dict(background, pos=[-64 + region[0] * 0.5, -36.0 + region[1] * 0.5],
                          region=region, depth="front") for region in CLINIC_COUNTER_REGIONS]
    layers = [
        {"kind": "gradient", "top": "#1a2026", "bottom": "#2a3238", "parallax": 0.0},
        {"kind": "rect", "rect": [-200, 392, 1040, 160], "color": "#9aa0a6"},
        background,
        # 白色診間壓暗一點，凜的白髮與芷姐的淺色制服才不會糊進牆面（同 NE-251）。
        {"kind": "glow", "pos": [470, 120], "radius": 300, "color": "#0c1218", "intensity": 1.0, "alpha": 0.25},
        *counter_front,
        dict(kind="sprite", id=CLINIC_SLIP, path="res://art/items/world/document.png", source_width=96,
             pos=[480, 190], scale=0.14, depth="front", filter="linear", visible=False, glow=False),
    ]
    furniture = [{"id": "clinic_counter", "kind": "counter", "rect": [460, 213, 244, 77]}]
    return {"camera": {"pos": list(CLINIC_SHOT[:2]), "zoom": CLINIC_SHOT[2]}, "floor": CLINIC_FLOOR,
            "floors": [CLINIC_BEHIND], "furniture": furniture, "layers": layers}


def _clinic_staged(lines: tuple, opening: bool = False) -> list[dict]:
    x, y, zoom = CLINIC_SHOT
    steps = [stage_scene(CLINIC_STAGE, x=x, y=y, zoom=zoom, fade_in=0.8 if opening else 0.25, feet=CLINIC_FLOOR)]
    for ident, kind, ax, ay, facing, scale in CLINIC_CAST:
        steps.append(dict(stage_actor(ident, kind, ax, ay, facing=facing, scale=scale, speaker=kind, weapon=""), ground=ay))
    return steps + beats(*lines)


def _clinic_review_handoff() -> list[dict]:
    zhi = dict(do="reach", id="zhi", hand="front", contact=[99.5, 16.5], angle=2.34, wait=True)
    rin = dict(do="reach", id="rin", hand="front", contact=[96.5, 37.5], angle=0.0, wait=True)
    return [
        dict(stage_move("rin", 435, CLINIC_FLOOR, t=0.65), wait=False),
        stage_move("zhi", 501, CLINIC_BEHIND, t=0.95),
        dict(zhi, space="prop", prop=CLINIC_SLIP, to=CLINIC_SLIP_ZHI, time=0.28),
        dict(do="prop_visible", id=CLINIC_SLIP, visible=True),
        dict(do="prop_hold", id=CLINIC_SLIP, actor="zhi", hand="front", point=CLINIC_SLIP_ZHI),
        dict(zhi, to=[472.2, 205], time=0.36),
        dict(rin, space="prop", prop=CLINIC_SLIP, to=CLINIC_SLIP_RIN, time=0.35),
        stage_wait(0.2),
        dict(do="prop_release", id=CLINIC_SLIP),
        dict(do="prop_hold", id=CLINIC_SLIP, actor="rin", hand="front", point=CLINIC_SLIP_RIN),
        dict(do="reach", id="zhi", hand="front", release=True, time=0.28, wait=False),
        dict(rin, to=[449, 215], time=0.4),
        stage_wait(0.18),
        dict(do="prop_visible", id=CLINIC_SLIP, visible=False),
        dict(do="prop_release", id=CLINIC_SLIP),
        dict(do="reach", id="rin", hand="front", release=True, time=0.3, wait=True),
    ]


def _documents_and_transactions(source: ProductionSource):
    source.documents = dict(DOCUMENTS)
    for canonical, (filename, _amount) in TRANSACTIONS.items():
        source.transactions[canonical] = {"resource": f"res://data/story_transactions/{filename}.tres", "caller": "chapter3"}


def _opt(ident, text, target, explanation, **kw):
    return Option(ident, text, target, explanation, **kw)


# ---------------------------------------------------------------------------
# H1／H2 當舖：C00 早飯與出門
# ---------------------------------------------------------------------------

def _morning(source: ProductionSource):
    departed = flag("ch3_departure_done")
    heard = flag("ch3_breakfast_heard")
    source.add("ch3_t_c00_breakfast", "C00", steps=ch3_kitchen.breakfast((
        ("old_k", "妳吃完再走。昨天晚上那杯茶不能算是飯喔。"),
        ("rin", "我要去診所一趟，看一張表。"),
        ("old_k", "上面那邊……有什麼好看的。妳要那張表，叫鷺去幫妳拿嘛。"),
        ("rin", "她禮拜天不工作。"),
        ("rin", "看完之後，我順便去晴岸看房子，就看一下。"),
        ("old_k", "妳不要給我亂簽什麼東西喔。"),
        ("rin", "我是去看窗戶的，又不用簽名。"))),
        when=all_of(negate(departed), negate(heard)), mode="animated", completion=(set_flag("ch3_breakfast_heard"),),
        next_scene="ch3_t_c00_choice")
    source.add("ch3_t_c00_choice", "C00", steps=ch3_kitchen.breakfast_seated((("old_k", "東西有沒有帶？要走的時候跟我講一聲喔。"),)),
               when=negate(departed), options=(
                   _opt("ask", "問老K去過上面沒有。", "ch3_t_c00_ask", "不問也沒關係，主線照樣走。"),
                   _opt("go", "出門，去廣場搭貨梯。", "ch3_t_c00_go", "燈會先說貨梯怎麼了。"),
                   _opt("later", "先在店裡看看。", None, "要出門再找老K。")))
    source.add("ch3_t_c00_ask", "C00", steps=ch3_kitchen.breakfast_ask((
        ("rin", "你去過上面嗎？"),
        ("old_k", "做生意嘛，哪裡沒有去過。……把蛋吃掉，不要留在碗底。"))),
        when=negate(departed), mode="animated", next_scene="ch3_t_c00_choice")
    source.add("ch3_t_c00_go", "C00", steps=ch3_kitchen.breakfast_go((
        ("lamp", "廣場那台貨梯可以上去。可是它現在亮紅燈，等妳到了我們再看。"),
        ("rin", "它又壞掉了？"),
        ("rin", "我今天一定要上去。"))),
        when=negate(departed), mode="animated", completion=(set_flag("ch3_departure_done"),))
    source.add("ch3_t_c00_revisit", "C00", (("old_k", "要去就趕快去，早去早回喔。"),), when=departed)


# ---------------------------------------------------------------------------
# H14 廣場貨梯與泵室：C01 聯鎖、C02 排水、隔離、呼梯與外梯
# ---------------------------------------------------------------------------

def _freight(source: ProductionSource):
    chart = flag("ch3_interlock_seen")
    low = flag("ch3_pump_low")
    isolated = flag("ch3_wet_branch_isolated")
    powered = flag("ch3_lift_powered")
    ready = flag("ch3_freight_ready")
    ladder = flag("ch3_outer_ladder_down")
    # 廣場與泵室為什麼泡水、誰在等貨梯（ST-61）：排完水、貨梯通電後內容會變。不寫旗標、不給物品。
    source.add("ch3_t_plaza_nurse", "C01", (
        ("shift_nurse", "妳也要上去嗎？不用等了，貨梯泡水停掉了。我交班都已經遲到四十分鐘了。"),
        ("rin", "那外梯呢？"),
        ("shift_nurse", "外梯跟貨梯鎖在一起，水沒有退就打不開。"),
        ("shift_nurse", "我剛剛還跑去泵室看，結果識別證掉在上面的橋。今天真的是……沒有那張我進不了門。")),
        when=negate(ready), completion=(set_flag("sq9_badge_asked"),))
    source.add("ch3_t_plaza_nurse_revisit", "C01", (("shift_nurse", "泵室在右邊，走上面的橋。以前有人排班去轉的，現在都沒人了。"),), when=negate(ready))
    source.add("ch3_t_plaza_nurse_ready", "C01", (("shift_nurse", "貨梯通了！是妳去轉的嗎？謝謝妳，芷姐已經一個人撐一整晚了。"),), when=ready)
    # 小委託（ST-65）：到泵室上橋找回護理員的識別證，還給她。找東西，不開槍；可以放著不做。
    badge_found, badge_back = flag("sq9_badge_found"), flag("sq9_badge_returned")
    source.add("ch3_t_sq9_badge", "C02", (
        ("label", "上橋的欄杆卡著一張識別證，照片是廣場那個早班護理員。"),
        ("rin", "照片看起來比本人兇。")), when=negate(badge_found), completion=(set_flag("sq9_badge_found"),))
    source.add("ch3_t_sq9_return", "C01", (
        ("rin", "這是妳的吧，它卡在欄杆上。"),
        ("shift_nurse", "啊！補辦要三天欸，我剛剛差點哭出來。"),
        ("shift_nurse", "這個妳拿著。芷姐規定的，不能讓人白跑。")),
        when=all_of(badge_found, negate(badge_back)), completion=(set_flag("sq9_badge_returned"), transaction("ch3.sq9_badge")))
    source.add("ch3_t_sq9_after", "C01", (("shift_nurse", "我掛在脖子上了，這次不會再掉了。"),), when=badge_back, mode="animated")
    source.add("ch3_t_plaza_notice", "C01", (
        ("label", "廣場公告：集水槽夜間漲水，貨梯的安全聯鎖已啟動，暫停載運。"),
        ("label", "下面釘著一張手寫的紙：泵室改成手動以後，誰有空誰去轉一下排水輪。")), when=negate(ready))
    source.add("ch3_t_plaza_notice_ready", "C01", (("label", "公告下面多了一行鉛筆字：貨梯通了，不知道是誰轉的輪子。"),), when=ready)
    source.add("ch3_t_pump_locker", "C02", (
        ("label", "櫃門上貼著值班表，最後一個簽名是兩週前，之後的格子都空著。"),
        ("label", "旁邊的通知寫著：泵室改由巡檢器巡視，值班人員調往廣場站。")), when=negate(low))
    source.add("ch3_t_pump_locker_low", "C02", (("label", "值班表最後一格多了今天的日期，旁邊沒有簽名。"),), when=low)
    # 兩處秘密空間（NE-419 做的備品間與空調維修廊）：要打破牆或爬上去才看得到的紙條。
    checked = flag("ch3_report_reconciled")
    source.add("ch3_t_clinic_cups", "C09", (
        ("label", "備品間的床邊櫃裡排著一列保溫杯，每個都貼著編號，沒有名字。"),
        ("label", "櫃門內側夾著一張紙：R17 那幾格，家屬還沒來領，先不要丟。")), when=negate(checked))
    source.add("ch3_t_clinic_cups_checked", "C09", (("label", "紙條下面多了一行：月報有人對出來了，這幾格再留一個月。"),), when=checked)
    source.add("ch3_t_office_vent", "C19", (
        ("label", "維修口貼著一張工作單：辦公內門上方的出風口太吵，請改成靜音。"),
        ("label", "下面有人用鉛筆補了一句：改好以後太安靜了，門縫裡的話聽得一清二楚。")))
    # 第一次撿到切割雷射時播一次（泵室上橋的維修推車；玩法線的武器取得資料指到這個場景）
    source.add("ch3_laser_pickup", "C02", (("rin", "這是切管子用的，切別的東西應該也可以。"),), mode="bubbles")
    source.add("ch3_b_c02_upper_route", "C02", (("rin", "上面那條橋是乾的，跳得上去。"),),
               when=negate(low), mode="bubbles")
    source.add("ch3_t_c01_box", "C01", (
        ("panel", "集水槽水位過高，貨梯安全聯鎖未解除。沿右側上橋去排水泵室。"),
        ("rin", "所以是底下泡到水了。"),
        ("lamp", "對，旁邊有支水尺。退到紅線下面，它才肯動。")),
        when=negate(chart), mode="animated", completion=(set_flag("ch3_interlock_seen"),))
    source.add("ch3_t_c02_call_early", "C02", (("panel", "水位尚未到安全線，請先排水，再關閉浸水支路。"),),
               when=all_of(chart, negate(all_of(low, isolated, powered))))
    source.add("ch3_t_c02_call", "C02", (
        ("rin", "好了，下來。"),
        ("lamp", "下來了下來了。欸，旁邊外梯的鎖也開了。")),
        when=all_of(low, isolated, powered, negate(ready)), mode="animated", completion=(set_flag("ch3_freight_ready"),))
    source.add("ch3_t_c02_box_revisit", "C02", (("panel", "貨梯已接通，可以搭乘到夾層。"),), when=ready)
    source.add("ch3_t_c01_gauge", "C01", (("rin", "水還差一截。"), ("rin", "輪子在對面那邊啊。"),), when=negate(low))
    source.add("ch3_t_c01_gauge_low", "C01", (("label", "水退到低線了，浮標停在綠色刻度上。"),), when=low)
    source.add("ch3_t_c02_ladder_locked", "C02", (("label", "外梯跟貨梯鎖在一起，貨梯停好才放得下來。"),), when=negate(ready))
    source.add("ch3_t_c02_ladder", "C02", (
        ("rin", "梯子放在這裡，下次就不用再繞了。"),
        ("lamp", "妳剛剛是不是笑了一下？")),
        when=all_of(ready, negate(ladder)), mode="animated", completion=(set_flag("ch3_outer_ladder_down"),))
    source.add("ch3_t_c02_ladder_revisit", "C02", (("label", "外梯放下來了，可以直接走到泵室的上橋。"),), when=ladder)

    source.add("ch3_t_c02_wheel", "C02", (("lamp", "把水引去旁邊那個蓄水槽，讓它退到低線就好。"),),
               when=negate(low), options=(
                   _opt("drain", "把輪子轉向蓄水槽那邊。", "ch3_t_c02_drained", "水會流進蓄水槽。"),
                   _opt("back", "把輪子轉向主槽那邊。", "ch3_t_c02_wheel_wrong", "主槽已經滿了。"),
                   _opt("leave", "先不轉。", None, "之後可以再來。")))
    # 轉輪是凜自己的動作（WorldPropAction 的 turn）：手握手輪前緣推過去；轉錯方向推到三成就頂住、往回彈。
    source.add("ch3_t_c02_wheel_wrong", "C02", steps=[dict(do="world_action", id="pump_wheel_jam"), *beats(
        ("label", "輪子轉不動，水位也沒變。要轉向蓄水槽那邊。"))],
               mode="animated", next_scene="ch3_t_c02_wheel")
    source.add("ch3_t_c02_drained", "C02", steps=[dict(do="world_action", id="pump_wheel_drain"), *beats(
        ("label", "水流進蓄水槽，主槽的水退到低線，下面的燈亮了。"),
        ("lamp", "到了到了。再來是下面，把泡過水的那條支路關掉。"))],
        mode="animated", completion=(set_flag("ch3_pump_low"),))
    source.add("ch3_t_c02_wheel_revisit", "C02", (("label", "排水輪停在蓄水槽那邊，主槽的水沒有再漲。"),), when=low)

    source.add("ch3_t_c02_panel_wet", "C02", (("label", "配電盤前面還泡著水，先去上橋把水排掉。"),), when=negate(low))
    source.add("ch3_t_c02_panel", "C02", (("label", "先關掉泡水的支路，再接貨梯的主路。"),),
               when=all_of(low, negate(isolated)), options=(
                   _opt("branch", "關掉標著浸水支路的開關。", "ch3_t_c02_isolated", "只關泡過水的那一條。"),
                   _opt("main", "關掉標著主路的開關。", "ch3_t_c02_panel_wrong", "主路接的是貨梯。"),
                   _opt("leave", "先不動配電盤。", None, "之後可以再來。")))
    source.add("ch3_t_c02_panel_wrong", "C02", (
        ("lamp", "啊，那條是貨梯的。推回去推回去，要關的是泡水那條。"),),
        mode="animated", next_scene="ch3_t_c02_panel")
    source.add("ch3_t_c02_isolated", "C02", (("lamp", "對，就是它。現在把主路打開。"),),
               mode="animated", completion=(set_flag("ch3_wet_branch_isolated"),), next_scene="ch3_t_c02_power")
    source.add("ch3_t_c02_power", "C02", (("label", "泡水的支路關掉了，再來接貨梯的主路。"),),
               when=all_of(isolated, negate(powered)), options=(
                   _opt("power", "接上貨梯的主路。", "ch3_t_c02_powered", "主路有電，貨梯才叫得下來。"),
                   _opt("leave", "等一下再接。", None, "之後可以再來。")))
    source.add("ch3_t_c02_powered", "C02", (("lamp", "有電了！我們回廣場，把貨梯叫下來。"),),
               mode="animated", completion=(set_flag("ch3_lift_powered"),))
    source.add("ch3_t_c02_panel_revisit", "C02", (("label", "泡水的支路關著，貨梯的主路有電。"),), when=powered)


# ---------------------------------------------------------------------------
# M1 夾層通道：C03
# ---------------------------------------------------------------------------

def _mezzanine(source: ProductionSource):
    source.add("ch3_c03_arrive", "C03", (
        ("rin", "招牌怎麼裝在裡面？"),
        ("lamp", "大概沒打算招呼港區來的人吧。櫃檯在右邊。")),
        mode="bubbles", completion=(set_flag("ch3_mezzanine_reached"),))
    cut = flag("yong_link_choice", "cut")
    source.add("ch3_t_c03_notice_cut", "C03", (
        ("label", "市場收款批號轉介回執：父女連結已撤銷，兩人都已離場，沒有讀取記憶。"),
        ("rin", "……阿勇他們也在上面。")), when=cut, mode="animated")
    source.add("ch3_t_c03_notice_keep", "C03", (
        ("label", "市場收款批號轉介回執：連結暫停維修，兩人都已離場。先前讀取過一次，記憶沒有恢復。"),
        ("rin", "……阿勇他們也在上面。")), when=negate(cut), mode="animated")


# ---------------------------------------------------------------------------
# M5a／M5b 夾層診所：C04 公開櫃檯、C05～C07 三份資料、C08 核對、C09 寄存櫃
# ---------------------------------------------------------------------------

def _clinic(source: ProductionSource):
    access = flag("ch3_clinic_access")
    report = flag("ch3_public_report_taken")
    roster = flag("ch3_nursing_roster_taken")
    register = flag("ch3_followup_register_taken")
    reconciled = flag("ch3_report_reconciled")
    # 第一次見芷姐是正式過場（ST-21）：診所公開櫃檯的舞台，凜在櫃檯前、芷姐在櫃檯後；接著的追問留在同一個畫面上。
    source.add("ch3_t_c04_counter", "C04", steps=[*_clinic_staged((
        ("rin", "市集收錢都是照你們的月報十七，我要看那一份。"),
        ("zhi", "小聲一點，有人在睡覺。我姓芷，叫我芷姐就好。妳有查核證嗎？"),
        ("zhi", "妳可以看的是統計，上面只有編號。病歷不能看，跟我吵也沒有用。"),
        ("rin", "我只要看數字就好。")), opening=True),
        *_clinic_review_handoff(),
        *beats(("zhi", "報表在桌上，輪班表在工作廊，名冊在門邊的櫃子裡。看完之後要放回去。"),
               ("label", "診所委託：對出報表哪裡不一樣，三份資料對完，付180信用點。"))],
        when=all_of(negate(access), item("ch2_clinic_index")), mode="animated",
        completion=(set_flag("ch3_clinic_access"), grant("ch3_review_slip")), next_scene="ch3_t_c04_after")
    source.add("ch3_t_c04_after", "C04", steps=_clinic_staged((("zhi", "看不懂再來問我。裡面那扇門今天不會開，不要去敲。"),)),
               options=(
                   _opt("disease", "問她「錨人耗損症」是什麼。", "ch3_t_c04_disease", "不問也沒關係，主線照樣走。"),
                   _opt("go", "先去看三份資料。", None, "三份先看哪一份都可以。")))
    source.add("ch3_t_c04_disease", "C04", steps=_clinic_staged((
        ("rin", "「錨人耗損症」？生病的是醒來的那個？"),
        ("zhi", "是等他醒來的那個。會先忘記鑰匙放在哪裡，再來是忘記家裡有誰。"),
        ("rin", "……總表在哪裡？"))), mode="animated")
    source.add("ch3_t_c04_no_index", "C04", (("zhi", "沒有索引的話我找不到。北棟帳房的帳櫃裡面有，妳先拿來再說。"),),
               when=all_of(negate(access), negate(item("ch2_clinic_index"))))
    source.add("ch3_t_c04_revisit", "C04", (("zhi", "紙不見了就再印一張，不要用猜的。"),), when=access)
    source.add("ch3_t_c08_zhi_revisit", "C08", (("zhi", "上面還沒有回覆。三張紙都要收好，少一張他們就會說是妳算錯。"),),
               when=reconciled)

    source.add("ch3_t_c05_locked", "C05", (("label", "要看資料，先去櫃檯找芷姐登記。"),), when=negate(access))
    source.add("ch3_t_c05_report", "C05", (
        ("label", "月報十七：觀察期一到三十日，同批錨人100名，編號R17-001到R17-100。"),
        ("label", "公開結論：需要持續護理的有三名，耗損比例百分之三。"),
        ("lamp", "欸，看最下面。字好小。"),
        ("label", "頁尾註記：另有八個編號列為轉存，不計入護理人數。"),
        ("label", "這八個轉去了帳房，後續要看護理表。上面沒寫他們治好了。"),
        ("rin", "上面寫三個人，下面藏了八個。"),
        ("rin", "那這八個去哪了？"),
        ("lamp", "護理的人應該有另外一張表。我們去問芷姐？")),
        when=all_of(access, negate(report)), options=(
            _opt("save", "把公開頁印一份。", "ch3_t_c05_saved", "副本可以在筆記裡重看。"),
            _opt("leave", "先放回桌上。", None, "之後可以再來。")))
    source.add("ch3_t_c05_saved", "C05", (("rin", "三個人。……誰信。"),),
               mode="animated", completion=(set_flag("ch3_public_report_taken"), grant("ch3_report_p17")))
    source.add("ch3_t_c05_revisit", "C05", (("label", "公開報表P17：100個人只寫了3個，另外8個寫成轉存。副本在筆記裡。"),), when=report)

    source.add("ch3_t_c06_board", "C06", (
        ("label", "護理表N17：跟月報十七同一批人，記的是三十日的白班跟晚班。"),
        ("label", "白班有11個編號：R17-001、004、009，加上轉存的那8個。"),
        ("rin", "那八個人都在這裡，每天都有人餵他們吃飯。"),
        ("label", "晚班也是同樣11個編號。兩班一共看了22次，這11個人月底都還需要護理。"),
        ("lamp", "白天跟晚上的會重複。同一個編號算一個人就好。")),
        when=all_of(access, negate(roster)), options=(
            _opt("eleven", "照編號算：11名。", "ch3_t_c06_saved", "兩班重複的編號只算一次。"),
            _opt("twentytwo", "兩班加起來：22名。", "ch3_t_c06_wrong", "把每一次交班都算成一個人。"),
            _opt("leave", "先不看輪班表。", None, "之後可以再來。")))
    source.add("ch3_t_c06_wrong", "C06", (("label", "兩班寫的是同樣的編號，一個編號算一個人就好。"),),
               mode="animated", next_scene="ch3_t_c06_board")
    source.add("ch3_t_c06_saved", "C06", (("rin", "一共是十一個。"),),
               mode="animated", completion=(set_flag("ch3_nursing_roster_taken"), grant("ch3_roster_n17")))
    source.add("ch3_t_c06_revisit", "C06", (("label", "輪班表N17：兩班都是同樣的11個人。副本在筆記裡。"),), when=roster)

    source.add("ch3_t_c07_register", "C07", (
        ("label", "名冊T17：一日建檔的同一批100名，換了院區也還算在這一批。"),
        ("label", "留在本站護理的三名，轉出去還在追蹤的八名，月底都還需要護理。"),
        ("rin", "桌上那張說這八個人不算。可是你們這本還在記。"),
        ("label", "「轉介完成」只代表換了院區。病沒有好，記憶也還在掉。"),
        ("zhi", "我早上才幫其中一個剪指甲。……外面那張不是我寫的。")),
        when=all_of(access, negate(register)), options=(
            _opt("save", "把名冊印一份。", "ch3_t_c07_saved", "副本可以在筆記裡重看。"),
            _opt("ask", "問「轉存」是什麼意思。", "ch3_t_c07_ask", "不問也沒關係，主線照樣走。"),
            _opt("leave", "先不看名冊。", None, "之後可以再來。")))
    source.add("ch3_t_c07_ask", "C07", (("zhi", "意思就是把人換到別的病房，數字搬到別人的帳上。帳在中央，我也沒有看過。"),),
               mode="animated", next_scene="ch3_t_c07_register")
    source.add("ch3_t_c07_saved", "C07", (("rin", "這本我印走了。"),),
               mode="animated", completion=(set_flag("ch3_followup_register_taken"), grant("ch3_register_t17")))
    source.add("ch3_t_c07_revisit", "C07", (("label", "名冊T17：一批100名，轉出去的8名還在追蹤。副本在筆記裡。"),), when=register)

    # C08：三份都在手上才能核對；缺哪一份就說去哪裡補。
    pending = negate(reconciled)
    source.add("ch3_t_c08_missing_report", "C08", (("label", "還缺公開報表，在閱覽桌上。"),),
               when=all_of(access, pending, negate(report)))
    source.add("ch3_t_c08_missing_roster", "C08", (("label", "還缺輪班表，在工作廊。"),),
               when=all_of(access, pending, negate(roster)))
    source.add("ch3_t_c08_missing_register", "C08", (("label", "還缺名冊，在門邊的閱覽櫃。"),),
               when=all_of(access, pending, negate(register)))
    have_all = all_of(access, report, roster, register, pending)
    source.add("ch3_t_c08_population", "C08", (("label", "第一處：這一批到底有幾個人？"),),
               when=have_all, options=(
                   _opt("hundred", "照名冊：換了地方也算，還是100名。", "ch3_t_c08_nursing", "報表頁尾寫了轉存的那八個。"),
                   _opt("ninetytwo", "扣掉轉存的8名：92名。", "ch3_t_c08_population_wrong", "照公開頁的算法。"),
                   _opt("leave", "先收起資料。", None, "之後可以再來對。")))
    source.add("ch3_t_c08_population_wrong", "C08", (("label", "名冊上寫，換了院區也還算這一批。再選一次。"),),
               mode="animated", next_scene="ch3_t_c08_population")
    source.add("ch3_t_c08_nursing", "C08", (("label", "第二處：這一批裡還需要護理的有幾個人？"),), options=(
        _opt("eleven", "照輪班表的編號：11名。", "ch3_t_c08_excluded", "公開頁只列三名。"),
        _opt("twentytwo", "照交班次數：22名。", "ch3_t_c08_nursing_wrong", "把次數當人數。"),
        _opt("three", "照公開頁：三名。", "ch3_t_c08_nursing_wrong", "只看大字那一格。")))
    source.add("ch3_t_c08_nursing_wrong", "C08", (("label", "兩班寫的是同一批人，一個編號只算一次。再選一次。"),),
               mode="animated", next_scene="ch3_t_c08_nursing")
    source.add("ch3_t_c08_excluded", "C08", (("label", "第三處：公開頁少算的八名去了哪裡？"),), options=(
        _opt("tracked", "名冊寫還在追蹤這8名：3加8是11，100個裡面有11個。", "ch3_t_c08_result", "三處都對好了，送出去。"),
        _opt("cured", "轉存的八名已經不需要護理。", "ch3_t_c08_excluded_wrong", "照報表的寫法。")))
    source.add("ch3_t_c08_excluded_wrong", "C08", (("label", "名冊上寫，他們只是換了院區，月底都還需要護理。再選一次。"),),
               mode="animated", next_scene="ch3_t_c08_excluded")
    source.add("ch3_t_c08_result", "C08", (
        ("rin", "一百個人裡面，十一個。"),
        ("rin", "他們只寫了三個。"),
        ("zhi", "這是一個月的量。妳不要拿去算妳自己的。"),
        ("rin", "我沒有在算我自己。"),
        ("lamp", "……凜，這個可以申請異議。三張都有了。"),
        ("rin", "那要交給誰？"),
        ("label", "異議回執：公開報表寫3%，名冊追蹤的是11%，已要求發布單位回覆。"),
        ("zhi", "這張妳拿著，可以走側門去搭邊緣電梯，到上面的接待廊投進去。"),
        ("rin", "裡面那扇門也可以開嗎？"),
        ("zhi", "不能，妳不要去試。……上面就是晴岸了，妳把鞋子擦一擦。")),
        mode="animated", completion=(set_flag("ch3_report_reconciled"), transaction("ch3.report_reconciled"),
                                     grant("ch3_petition_receipt"), grant("ch3_mezz_pass")))
    source.add("ch3_t_c08_revisit", "C08", (("label", "三處都送出去了，異議回執在筆記裡。接著去門禁大廳。"),), when=reconciled)

    # C09 寄存櫃：完全可選，三份資料不放在這裡。
    heard = flag("sq7_ahan_clip_heard")
    held = flag("sq7_ahan_recording_held")
    source.add("ch3_t_c09_drawer", "C09", (
        ("label", "第三個抽屜有一卷帶子，標籤寫著：阿翰寄放，給家人的錄音。片頭可以聽，帶走要登記。"),
        ("rin", "這卷阿翰的，都沒有人來拿嗎？"),
        ("zhi", "他說家裡的人會來拿。前面那段他說誰都可以聽。")),
        when=all_of(access, negate(heard)), options=(
            _opt("play", "播放片頭。", "ch3_t_c09_play", "聽完可以決定借不借。"),
            _opt("leave", "把抽屜關上。", None, "之後可以再來。")))
    source.add("ch3_t_c09_play", "C09", (
        ("ahan", "我是阿翰，我是妳哥哥。想不起來也沒關係，妳坐著聽就好。"),
        ("ahan", "妳小時候會等我下播，燈開著，人已經睡歪了。今天換我開著，妳慢慢來。"),
        ("rin", "……她忘了？"),
        ("zhi", "所以沒有人來。……妳在外面跑，要是遇到了，幫我拿給她。")),
        mode="animated", completion=(set_flag("sq7_ahan_clip_heard"),), next_scene="ch3_t_c09_lend")
    source.add("ch3_t_c09_lend", "C09", (("zhi", "妳要帶走嗎？要帶走的話，要先簽借出單。"),), options=(
        _opt("lend", "登記借出這卷錄音。", "ch3_t_c09_borrowed", "找到收件人再歸還，不能賣也不能當。"),
        _opt("keep", "先留在第三個抽屜。", "ch3_t_c09_kept", "下次想借再找芷姐。")))
    source.add("ch3_t_c09_borrowed", "C09", (
        ("rin", "要簽在哪裡？"),
        ("zhi", "簽在這裡。不要拿去當掉喔，我知道妳家是開什麼店的。")),
        mode="animated", completion=(set_flag("sq7_ahan_recording_held"), grant("ch3_ahan_tape"), transaction("ch3.sq7_tape")))
    source.add("ch3_t_c09_kept", "C09", (
        ("rin", "我怕我會弄丟。"),
        ("zhi", "那就先放在這裡。它在第三個抽屜，沒有人會去動。")), mode="animated")
    source.add("ch3_t_c09_lend_again", "C09", (("zhi", "阿翰那卷還在，妳改變主意了嗎？"),),
               when=all_of(heard, negate(held)), options=(
                   _opt("lend", "登記借出這卷錄音。", "ch3_t_c09_borrowed", "找到收件人再歸還。"),
                   _opt("keep", "還是先留著。", None, "抽屜關上。")))
    source.add("ch3_t_c09_revisit", "C09", (("label", "第三個抽屜是空的，借出單寫著凜的名字。"),), when=held)


# ---------------------------------------------------------------------------
# M5c 門禁大廳：C10 登場、C11 戰鬥提示（戰鬥組呼叫）、C12 扶守門人坐回櫃檯
# ---------------------------------------------------------------------------

def _gate_hall(source: ProductionSource):
    intro = flag("ch3_janus_intro_seen")
    disabled = flag("ch3_janus_disabled")
    aftercare = flag("ch3_janus_aftercare_done")
    source.add("ch3_t_c10_scan", "C10", (
        ("janus", "您好，請問您有預約嗎？"),
        ("rin", "有，是護士給我的。"),
        ("zhi", "老賈，讓她過去，那張是我開給她的。"),
        ("janus", "對不起，我這裡查不到您。不好意思，請您先不要走。對不起。"),
        ("label", "工作架的螢幕一直停在昨天的日程，上面找不到Q17。閘門夾起來了。"),
        ("zhi", "他記不住今天的事。那個架子一直叫他擋，他就一直擋。……不要打他，把架子停掉就好。"),
        ("zhi", "就算是診所委託妳的，給妳一百。拜託妳了。"),
        ("lamp", "正面有盾，打不動。他手臂亮起來的時候打手臂。背後那個通訊器會叫人，也要關掉。"),
        ("rin", "我的證件放在這裡，你不用再找了。"),
        ("janus", "不好意思，請您站回等待線後面。")),
        when=negate(intro), mode="animated", completion=(set_flag("ch3_janus_intro_seen"),))
    source.add("ch3_t_c10_hint", "C10", (
        ("lamp", "打亮橘燈的地方。讓他撞空三次，盾就會裂。通訊器在背後。"),),
        when=all_of(intro, negate(disabled)))
    source.add("ch3_t_c10_revisit", "C10", (("label", "門禁已經斷電了，綠燈還亮著，閘門也開著。"),), when=disabled)
    # 戰鬥中的短句與首次敗北提示（戰鬥組在對應時機播放）。
    source.add("ch3_c11_bark_sorry", "C11", (("janus", "對不起，我再查一次。"),), mode="radio")
    source.add("ch3_c11_bark_repeat", "C11", (("rin", "不要再道歉了。"),), mode="radio")
    source.add("ch3_c11_defeat_hint", "C11", (
        ("lamp", "他手臂亮橘燈的時候就打手臂，不要打他。"),
        ("lamp", "讓他撞空三次，盾就會裂開。把背後的通訊器關掉，他就不會叫人來。"),), mode="radio")

    # 扶椅是凜自己的動作（WorldPropAction 的 support）：說完「你先坐」，手扶住守門人的肩膀，他坐回櫃檯旁的凳子時手跟著下來。
    source.add("ch3_t_c12_aftercare", "C12", steps=[*beats(
        ("janus", "謝謝光臨，歡迎您再來。"),
        ("rin", "你坐一下，門已經開了。")),
        dict(do="world_action", id="janus_sit_support"), *beats(
        ("zhi", "老賈，可以休息了。牌子我幫你放在桌上。"),
        ("janus", "請問您有預約嗎？"),
        ("zhi", "有，她有預約。你坐著就好。"),
        ("zhi", "去吧，電梯在那邊。……他以前記得每一個客人的名字。"))],
        when=all_of(disabled, negate(aftercare)), mode="animated",
        completion=(set_flag("ch3_janus_aftercare_done"), set_flag("ch3_care_passage_open"), set_flag("m3_available"),
                    transaction("ch3.gate_disabled"), grant("ch3_gate_receipt")))
    source.add("ch3_t_c12_revisit", "C12", (("janus", "您好，請問您有預約嗎？"), ("zhi", "有啦，她有預約。你先喝口水。")),
               when=aftercare, mode="animated")


# ---------------------------------------------------------------------------
# H1 貨架：M3 未署名的記錄（停機後可讀，可選）
# ---------------------------------------------------------------------------

def _memory(source: ProductionSource):
    source.add("ch3_t_m3_record", "M3", (
        ("label", "她講價的時候，手指都會在桌邊敲三下。我提醒過她，她說這樣才記得住數字。"),
        ("rin", "……我有敲桌子嗎？")),
        when=all_of(flag("m3_available"), negate(flag("m3_seen"))), mode="animated", completion=(set_flag("m3_seen"),))
    source.add("ch3_t_m3_revisit", "M3", (("label", "那張沒署名的紙夾回貨架上了，紙角摺過。"),), when=flag("m3_seen"))


# ---------------------------------------------------------------------------
# S1 玻璃邊緣：C13 第一次陽光、C14 白傘遠景
# ---------------------------------------------------------------------------

def _glass_edge(source: ProductionSource):
    source.add("ch3_c13_arrive", "C13", (
        ("rin", "地板是熱的。"),
        ("lamp", "妳站在太陽裡面欸。")),
        mode="bubbles", completion=(set_flag("ch3_sunlight_reached"),))
    paused = flag("ch3_sunlight_pause_seen")
    source.add("ch3_t_c13_pause", "C13", (
        ("rin", "我有影子。"),
        ("lamp", "多站一下啦。紙又不會跑掉。")),
        when=negate(paused), mode="animated", completion=(set_flag("ch3_sunlight_pause_seen"),))
    source.add("ch3_t_c13_revisit", "C13", (("rin", "再給我五分鐘。"),), when=paused)
    source.add("ch3_t_c14_view", "C14", (
        ("label", "遠遠看得到塔頂花園。一個白頭髮的老太太撐著白傘在顧盆栽，旁邊的椅子被葉子擋住。"),
        ("rin", "又沒有下雨，她撐傘要幹嘛？"),
        ("lamp", "怕曬黑吧？上面的人好奇怪。……接待桌在門裡面。")), mode="animated")


# ---------------------------------------------------------------------------
# S2 晴岸樣品房：C15 接待、C16 三扇窗與提案（SQ3-C1）、C17 細問
# ---------------------------------------------------------------------------

ROOMS = (
    ("morning", "A 晨窗", (
        ("rin", "他五點就起床了，坐在這裡剛剛好。"),
        ("rin", "窗臺還可以放碗。"),
        ("lin", "八點到十點最亮。下午就陰了，睡午覺剛好。")),
     "A 晨窗已經量過了，早上最亮，下午就會陰下來。"),
    ("quiet", "B 靜窗", (
        ("rin", "好安靜。"),
        ("lin", "太陽不會直接進來。喜歡的很喜歡，也有人說太靜了，睡不著。"),
        ("rin", "他聽得出哪個水龍頭在滴。"),
        ("rin", "太安靜，他會去找東西修。")),
     "B 靜窗量過了，太陽不會直接照進來，外面也比較安靜。"),
    ("late", "C 晚窗", (
        ("rin", "這間下午才有太陽。他下午都在睡覺。"),
        ("rin", "椅子要往裡面放一點，才不會刺眼。"),
        ("lin", "您父親……知道您今天來嗎？"),
        ("rin", "他叫我不要簽名。")),
     "C 晚窗量過了，下午最亮，夏天要放遮陽板。"),
)

MORNING_STAGE = "ch3_morning_window"
MORNING_FLOOR = 305
MORNING_SHOT = (485, 268, 1.15)
MORNING_RULER_SHOT = (510, 264, 1.25)
MORNING_RULER = "morning_paper_ruler"


def morning_window_stage() -> dict:
    """Tie the chair and floor to the morning showroom painting at half scale."""
    return {
        "camera": {"pos": list(MORNING_SHOT[:2]), "zoom": MORNING_SHOT[2]},
        "floor": MORNING_FLOOR,
        "furniture": [{"id": "window_chair", "kind": "seat", "rect": [511, 262, 48, 43], "plane": "actor", "back_x": 550}],
        "layers": [
            {"kind": "sprite", "path": "res://art/environment/scenes/clearwater.webp",
             "pos": [0, 0], "scale": 0.5, "filter": "linear", "source_width": 1536, "modulate": "#ced2d4"},
            {"kind": "rect", "rect": [591, 250, 36, 1], "color": "#77756a"},
            {"kind": "rect", "id": MORNING_RULER, "rect": [591, 246, 36, 4], "color": "#e9d49c"},
            *({"kind": "rect", "rect": [593 + tick * 4, 250 - height, 1, height], "color": "#776149"}
              for tick, height in enumerate((2, 1) * 4 + (2,))),
        ],
    }


def _morning_window(lines) -> list[dict]:
    ruler_touch = dict(do="reach", id="rin", hand="front", space="prop", prop=MORNING_RULER,
                       contact=[96.5, 37.5], angle=0.8, time=0.38, wait=True)
    return [
        stage_scene(MORNING_STAGE, *MORNING_RULER_SHOT, fade_in=0.25, feet=MORNING_FLOOR),
        stage_actor("rin", "rin", 566, MORNING_FLOOR, facing=1, scale=2.4),
        *beats(lines[0]),
        stage_pose("rin", "squat", pose_reason="凜蹲低量窗臺", pose_support="雙腳踩在展示房的地面"),
        stage_wait(0.5),
        dict(ruler_touch, to=[597, 247]),
        stage_wait(0.16),
        dict(ruler_touch, to=[613, 247]),
        *beats(lines[1]),
        dict(do="reach", id="rin", hand="front", release=True, time=0.3, wait=True),
        stage_scene(MORNING_STAGE, *MORNING_SHOT, fade_in=0.0, feet=MORNING_FLOOR),
        stage_actor("lin", "lin", 412, MORNING_FLOOR, facing=1, scale=2.26),
        # NE-530：坐深讓臀部剛好落在晨窗椅的座面上（seat_contact_scan --solve 量測）。
        dict(stage_actor("rin", "rin", 492, MORNING_FLOOR, facing=-1, scale=2.4), seat_sag=0.456),
        *beats(*lines[2:]),
        stage_move("rin", 541, MORNING_FLOOR, t=0.85, then="sit",
                   pose_reason="凜試坐晨窗的椅子", pose_support="window_chair"),
        stage_face("rin", -1),
        stage_wait(1.0),
        stage_move("rin", 508, MORNING_FLOOR, t=0.55),
        stage_wait(0.3),
    ]


def _showroom(source: ProductionSource):
    started = flag("ch3_clearwater_tour_started")
    done = flag("ch3_clearwater_tour_done")
    measured = {room: flag(f"room_{room}_measured") for room, _name, _lines, _note in ROOMS}
    any_measured = any_of(*measured.values())
    source.add("ch3_t_c15_welcome", "C15", (
        ("lin", "不好意思，您……頭髮濕了。我拿條毛巾給您，好嗎？"),
        ("rin", "不用了，我是來看房子的。"),
        ("lin", "好的，敝姓林。三間樣品房都開著，您隨意看，椅子也可以坐。"),
        ("rin", "真的可以坐嗎？"),
        ("rin", "啊，還有這張，要給隔壁天穹的。")),
        when=negate(started), options=(
            _opt("post", "把異議回執放進公文格。", "ch3_t_c15_posted", "林小姐會蓋收件章，看房不用訂金。"),
            _opt("later", "先不交。", None, "之後可以再來。")))
    source.add("ch3_t_c15_posted", "C15", steps=[*showroom_stamp_staging.steps(), *beats(
        ("lin", "下午會送過去。跟看房沒有關係，也不用先付訂金，您放心。"),
        ("rin", "三間都是四十八萬？那差別在哪裡？"),
        ("lin", "差別在窗戶。一間早上有太陽，一間下午有太陽，還有一間很安靜。")),
        stage_pose("rin", "idle"), stage_wait(0.5), *beats(
        ("lin", "您是自己住嗎？"),
        ("rin", "是我爸要住的。……他在店裡看單子，都要湊到燈泡下面看。"))],
        mode="animated", completion=(set_flag("ch3_clearwater_tour_started"), grant("ch3_tour_card")))
    source.add("ch3_t_c15_hub", "C15", (("lin", "您看得怎麼樣？可以慢慢看，不急的。"),),
               when=all_of(started, negate(done)), options=(
                   _opt("propose", "挑一間，請她記下來。", "ch3_dispatch_proposal", "只是記下來，不簽約，也不扣錢。", when=any_measured),
                   _opt("ask", "問林小姐住不住這裡。", "ch3_t_c17_ask", "想多知道再問，不影響主線。", when=negate(flag("ch3_lin_asked"))),
                   _opt("finish", "看完了，去拿異議的收件回執。", "ch3_t_c17_leave", "回執跟看房卡是兩張。", when=any_measured),
                   _opt("leave", "先去看窗。", None, "三扇窗先看哪一扇都可以。")))
    source.add("ch3_t_c16_locked", "C16", (("label", "要看房，先去接待桌找林小姐。"),), when=negate(started))
    for room, name, lines, note in ROOMS:
        if room == "morning":
            steps = _morning_window(lines)
        elif room == "late":
            dialogue = beats(*lines)
            steps = [*showroom_late_window.opening(), *dialogue[:2],
                     *showroom_late_window.move_chair(), *dialogue[2:]]
        else:
            steps = beats(*lines)
        source.add(f"ch3_t_c16_{room}", "C16", steps=steps, when=all_of(started, negate(measured[room])), mode="animated",
                   completion=(set_flag(f"room_{room}_measured"),))
        source.add(f"ch3_t_c16_{room}_revisit", "C16", (("label", note),), when=measured[room])
    choices = tuple(
        _opt(room, f"就記{name}。", "ch3_t_c16_proposed", "林小姐會寫在看房卡上，這不算預訂。",
             when=measured[room], intent=(set_flag("room_choice", room),)) for room, name, _lines, _note in ROOMS)
    source.add("ch3_t_c16_propose", "C16", (("label", "只是記下來，不簽約也不扣錢。老K之後可以自己改。"),),
               when=negate(flag("sq3_room_proposal_done")),
               options=choices + (_opt("none", "今天先不選。", "ch3_t_c16_none", "看房卡先空著。"),))
    source.add("ch3_t_c16_proposed", "C16", (
        ("rin", "這間好了，先寫這間。"),
        ("lin", "我寫在您的卡上。不是預訂，您隨時可以改。")),
        mode="animated", completion=(set_flag("sq3_room_proposal_done"), transaction("ch3.sq3_room")))
    source.add("ch3_t_c16_repropose", "C16", (("label", "換一間也可以，她會改看房卡上的房名。"),),
               when=flag("sq3_room_proposal_done"),
               options=tuple(_opt(o.id, o.text, "ch3_t_c16_reproposed", "只換卡上的房名。", when=o.when, intent=o.intent) for o in choices)
               + (_opt("keep", "不改了。", None, "看房卡不變。"),))
    source.add("ch3_t_c16_reproposed", "C16", (("lin", "好的，換好了。大家都會改很多次。"),), mode="animated")
    source.add("ch3_t_c16_none", "C16", (
        ("rin", "我選不出來。"),
        ("lin", "那您帶他來坐坐看吧。椅子我會照這樣放著。")), mode="animated")

    source.add("ch3_t_c17_ask", "C17", (
        ("rin", "妳住這裡嗎？"),
        ("lin", "我？沒有、沒有。我住港區，搭第一班貨梯上來。……這些椅子，我一張都沒坐過。"),
        ("rin", "現在又沒有人在。"),
        ("lin", "不好意思，真的不行。……窗邊那張，很軟嗎？")),
        mode="animated", completion=(set_flag("ch3_lin_asked"),))
    source.add("ch3_t_c17_leave", "C17", (
        ("lin", "不好意思，您的回執送到候梯廊了，在取件格裡。從那邊搭電梯也比較近。"),
        ("rin", "好。……椅子很軟。")),
        mode="animated", completion=(set_flag("ch3_clearwater_tour_done"),))
    source.add("ch3_t_c17_revisit", "C17", (("lin", "回執在候梯廊。窗戶都還在，您想再看一下也可以。"),), when=done,
               options=(
                   _opt("propose", "換一間。", "ch3_dispatch_proposal", "只改看房卡，不簽約。", when=any_measured),
                   _opt("leave", "先這樣。", None, "結束對話。")))


# ---------------------------------------------------------------------------
# S3 天穹辦公接待廊：C18 取回執、C19 手背的字（SQ7-G2）、C20 交易、C21 回去的路
# ---------------------------------------------------------------------------
# 正式過場（偷聽戲）的分鏡規則，參考與取捨見 design/13-story-v2/CH03_OFFICE_STAGING.md：
# 1. 先用全景交代誰在哪：凜在門外走廊、老K與葉在玻璃會議室裡，門縫透出光。
# 2. 室內的談話用「隔著玻璃」的鏡頭：窗框與玻璃反光畫在演員前面，台詞用低語（灰字、慢速），字幕一律保留。
# 3. 每兩三句切回凜的反應鏡頭；情緒放在聽的人身上，不放在說的人身上。
# 4. 談話中段讓玩家選：忍住聽完、伸手推門（燈叫住她）或先退開；退開後回等候臺從中段接著聽，不重播前半。
# 5. 最後停在凜身上收尾。

OFFICE_STAGE = "ch3_office_hall"
OFFICE_HAND_STAGE = "ch3_ye_hand_detail"
# 舞台座標量自 art/environment/scenes/tianqiong_corridor.webp（1536×864 縮 0.5 鋪滿，-64..704 × -36..396）：
# 走廊地面從 y≈296 開始，凜站在 300；玻璃會議室的底框在 285～294，室內的人站在 285（底框剛好碰到鞋底）。
# 側門在 x 538～652（門框），門縫在左緣；玻璃牆的直框在 187、307.5、419.5，玻璃在 514 結束；514～538 是一段實牆。
OFFICE_FLOOR = 300
OFFICE_INSIDE = 285
# 身高（骨架站立高 × 縮放）：凜 58.3 × 2.95 ≈ 172，接近門高 227 的四分之三（約 1.6 公尺）；
# 室內兩人在玻璃後一兩公尺，縮放 2.4（約 135～140）。
# 凜偷聽時站在門縫右邊、整個人在門板前（580，面向門縫）；退開時再往右一步、轉身背對玻璃（594），仍整個人在門板前。
# 520～538 那段實牆只有 18 像素可站，比凜的身體窄：靠在那裡身體一定會跨過立柱或門縫暗線（NE-551），所以不靠牆
# （檢查會報「姿勢要的寬度大於可停留的區間」）。
OFFICE_RIN_ASIDE = 594  # 手垂下時不碰到門把（x≈644），背離門縫暗線（543）約 25 像素
# 不能停留的區間（深度宣告，LAYER_ORDER.md §3.3）：keep_clear "body"＝身體不能碰到，"centre"＝身體中線不能壓在上面。
OFFICE_BLOCKED = [
    {"x": [508, 520], "floor": OFFICE_FLOOR, "keep_clear": "body",
     "reason": "玻璃牆結束的立柱（512～516，畫在演員前面）：身體碰到就會被立柱切開"},
    {"x": [538, 548], "floor": OFFICE_FLOOR, "keep_clear": "body",
     "reason": "門縫暗線（540～546）：從頭頂穿到腳邊，人看起來被剖開"},
    *({"x": [x, x + 2], "floor": OFFICE_INSIDE, "keep_clear": "centre",
       "reason": "玻璃牆的直框（畫在室內的人前面）：直框不能壓在人的身體中線上"} for x in (186, 306.5, 418.5)),
]
OFFICE_CAST = {"rin": (580, OFFICE_FLOOR, 2.95), "old_k": (245, OFFICE_INSIDE, 2.4), "ye": (360, OFFICE_INSIDE, 2.4)}
OFFICE_K_LEAVING = 222  # 老K轉身往他進來的那一側走一步就停：葉對著他的背回話，他再走出去（原本繞到葉背後，她對著空椅說話）
# 鏡頭：(x, y, 縮放, 這個鏡頭裡最低的腳底線)。x 的範圍讓畫面不超出立繪；室內鏡頭讓凜留在畫面外（她不在這個鏡頭裡）。
OFFICE_SHOTS = {
    "wide": (330, 243.5, 0.88, OFFICE_FLOOR),
    "rin": (399, 254, 1.05, OFFICE_FLOOR),
    "inside": (285, 250, 1.2, OFFICE_INSIDE),
    "ye": (288, 250, 1.24, OFFICE_INSIDE),
}
# 舞台立繪壓暗一階：走廊與窗外都是白色，角色的白髮與淺色衣服才不會糊成一片（同 NE-251 的處理）。
OFFICE_TONE = (0.769, 0.8, 0.839)


def _toned(rgb) -> str:
    return "#%02x%02x%02x" % tuple(round(c * t) for c, t in zip(rgb, OFFICE_TONE))


def office_stage() -> dict:
    """辦公接待廊的舞台資料（data/cutscene/stages/ch3_office_hall.json 由 build_ch3_story.py 寫出）。
    窗框、底框與反光畫在演員前面（depth front），室內的人看起來在玻璃後面；凜站在玻璃結束之後，不會被蓋到。"""
    glass_top, trim_top, trim_bottom, glass_end = 42, OFFICE_INSIDE, 294, 516
    mullion = _toned((195, 208, 218))
    front = lambda layer, traces: dict(layer, depth="front", traces=traces)  # noqa: E731
    layers = [
        {"kind": "gradient", "top": "#141c26", "bottom": "#222c38", "parallax": 0.0},
        # 立繪下緣在 396；全景鏡頭的下緣多露出幾個像素，用同色的地板補上。
        {"kind": "rect", "rect": [-200, 392, 1040, 160], "color": _toned((238, 238, 238))},
        {"kind": "sprite", "id": "office_desk_background",
         "path": "res://art/environment/scenes/tianqiong_corridor.webp", "pos": [-64, -36.0], "scale": 0.5,
         "filter": "linear", "source_width": 1536, "modulate": _toned((255, 255, 255))},
        # 支點取自立繪的桌沿，透明傘與桌沿在換鏡頭時一起移動。
        {"kind": "sprite", "path": "res://art/environment/stages/ch3_ye_clear_umbrella.png",
         "pos": [332, 242], "scale": 0.25, "filter": "linear", "source_width": 80,
         "id": "ye_clear_umbrella", "parent_prop": "office_desk_background", "anchor": [792, 556], "pivot": [44, 8]},
        # 會議室裡的午後陽光；走廊這一側壓暗，偷聽的人站在暗處。
        {"kind": "glow", "pos": [250, 150], "radius": 260, "color": "#ffe6bf", "intensity": 0.7, "additive": True, "alpha": 0.2,
         "pulse": 0.05, "pulse_depth": 0.15},
        {"kind": "glow", "pos": [640, 230], "radius": 240, "color": "#0c121b", "intensity": 1.0, "alpha": 0.45},
        # 側門開了一道縫：左緣一條暗縫，縫裡透出會議室的冷光，在走廊地上拉出一道光。
        {"kind": "poly", "points": [[540, 66], [546, 66], [546, 293], [540, 293]], "color": "#2e3640"},
        {"kind": "poly", "points": [[543.5, 70], [545, 70], [545, 292], [543.5, 292]], "color": "#e8f2ff", "alpha": 0.85},
        {"kind": "poly", "points": [[540, 294], [546, 294], [585, 340], [519, 340]], "color": "#e8f2ff", "alpha": 0.18},
        {"kind": "glow", "pos": [544, 200], "radius": 46, "color": "#dcecff", "intensity": 0.6, "additive": True, "alpha": 0.3},
        {"kind": "motes", "count": 18, "color": "#fff4dc", "opacity": 0.25, "area": [0, 80, 510, 200], "drift": [1, -2], "size": 1.0, "seed": 31},
        # 以下在演員前面：玻璃牆的直框、玻璃結束的立柱、底框與反光。
        front({"kind": "rect", "rect": [186, glass_top, 2, trim_top - glass_top], "color": mullion}, "立繪裡玻璃牆的直框"),
        front({"kind": "rect", "rect": [306.5, glass_top, 2, trim_top - glass_top], "color": mullion}, "立繪裡玻璃牆的直框"),
        front({"kind": "rect", "rect": [418.5, glass_top, 2, trim_top - glass_top], "color": mullion}, "立繪裡玻璃牆的直框"),
        front({"kind": "rect", "rect": [512, glass_top, 4, trim_bottom - glass_top], "color": _toned((230, 233, 234))}, "立繪裡玻璃牆結束的立柱"),
        front({"kind": "rect", "rect": [-64, trim_top, glass_end + 64, trim_bottom - trim_top], "color": _toned((173, 183, 193))}, "立繪裡玻璃牆的底框"),
        front({"kind": "rect", "rect": [-64, trim_top + 1, glass_end + 64, 1.5], "color": _toned((243, 246, 248))}, "立繪裡底框上緣的反光"),
        front({"kind": "poly", "points": [[-64, glass_top], [glass_end, glass_top], [glass_end, trim_top], [-64, trim_top]],
               "color": "#e6f0fa", "alpha": 0.07}, "玻璃本身的淡色"),
        front({"kind": "poly", "points": [[70, glass_top], [118, glass_top], [40, trim_top], [-8, trim_top]], "color": "#ffffff", "alpha": 0.08}, "玻璃反光"),
        front({"kind": "poly", "points": [[330, glass_top], [350, glass_top], [282, trim_top], [262, trim_top]], "color": "#ffffff", "alpha": 0.06}, "玻璃反光"),
    ]
    # floors：玻璃牆後的會議室地面（舞台檢查據此判斷室內的人站在地上，不是浮空）。
    return {"camera": {"pos": list(OFFICE_SHOTS["wide"][:2]), "zoom": OFFICE_SHOTS["wide"][2]}, "floor": OFFICE_FLOOR,
            "floors": [OFFICE_INSIDE], "blocked": OFFICE_BLOCKED, "layers": layers}


def office_hand_stage() -> dict:
    """選擇看清名字時，插入從等候臺讀見的手背細節。

    BG-122：一張照特寫大小畫的手（qwen 管線 ch3_ye_hand_closeup），背後的會議室糊成只剩顏色與明暗；
    字是 tools/assets/build_ye_hand_closeup.py 照旁白寫上去的，沿著手背的弧度、有筆壓與褪色。
    袖口是葉那件深炭灰的拉鍊外套推到小臂、手腕上一圈灰色矽膠環，和同場的葉一樣。"""
    return {"camera": {"pos": [320, 180], "zoom": 1.0}, "layers": [
        {"kind": "gradient", "top": "#1d2730", "bottom": "#2c353c", "parallax": 0.0},
        {"kind": "sprite", "path": "res://art/environment/scenes/ch3_ye_hand_written.webp",
         "pos": [-64, -58.0], "scale": 0.5, "filter": "linear", "source_width": 1536, "glow": False},
    ]}


def _cut(shot: str, fade: float = 0.0) -> dict:
    """換到某個鏡頭（舞台重建，fade 0 是硬切）。之後要重新放演員。"""
    x, y, zoom, feet = OFFICE_SHOTS[shot]
    return stage_scene(OFFICE_STAGE, x=x, y=y, zoom=zoom, fade_in=fade, feet=feet)


def _pan(shot: str, t: float = 1.4, wait_for: bool = True) -> dict:
    """在同一個舞台上把鏡頭推到某個鏡頭（不重建演員）。"""
    x, y, zoom, feet = OFFICE_SHOTS[shot]
    return stage_cam(x, y, zoom, t=t, wait_for=wait_for, feet=feet)


def _cast(*who: str, rin_x: float | None = None, rin_pose: str | None = None, ye_loop: str | None = None) -> list[dict]:
    """rin_pose="aside"：凜退開一步、轉身背對玻璃（整個人在門板前，站著）。"""
    facing = {"rin": -1, "old_k": 1, "ye": -1}
    steps = []
    for ident in who:
        x, y, scale = OFFICE_CAST[ident]
        extra, face_dir = {}, facing[ident]
        if ident == "rin":
            x = rin_x if rin_x is not None else (OFFICE_RIN_ASIDE if rin_pose == "aside" else x)
            if rin_pose == "aside":
                face_dir = 1
        steps.append(dict(stage_actor(ident, ident, x, y, facing=face_dir, scale=scale, speaker=ident, weapon="",
                                      pose=rin_pose if ident == "rin" and rin_pose != "aside" else None, loop=ye_loop if ident == "ye" else None,
                                      **extra),
                          ground=y))
    return steps


def _shot(shot: str, *who: str, fade: float = 0.0, **cast) -> list[dict]:
    return [_cut(shot, fade)] + _cast(*who, **cast)


def _hear(speaker: str, text: str) -> dict:
    """門縫聽到的話：低語（灰字、慢速），字幕照常顯示。"""
    return stage_say(speaker, text, style="whisper")


def _office(source: ProductionSource):
    receipt = flag("ch3_petition_receipt_taken")
    seen = flag("ye_handwriting_seen")
    traded = flag("ch3_trade_overheard")
    name_seen = flag("sq7_ye_name_seen")
    half = flag("ch3_trade_half_heard")
    listened = flag("ch3_trade_listened")
    say_ = beats
    # C18：全景交代位置。凜在門外拿回執，老K從會議室另一頭走進來；鏡頭再推到凜身上。
    arrival = _shot("wide", "rin", "ye", fade=1.0)
    arrival[0]["props"] = {"ye_clear_umbrella": {"visible": False}}
    source.add("ch3_t_c18_box", "C18", steps=[
        *arrival,
        stage_sfx("pickup", -10),
        *say_(("label", "取件格裡的回執寫著：月報17的異議，風控接待已收件。")),
        dict(stage_actor("old_k", "old_k", -60, OFFICE_INSIDE, facing=1, scale=OFFICE_CAST["old_k"][2], speaker="old_k", weapon=""),
             ground=OFFICE_INSIDE),
        dict(stage_move("old_k", OFFICE_CAST["old_k"][0], OFFICE_INSIDE, t=3.2), wait=False),
        *say_(("label", "側門開了一道縫，老K把來客卡收起來，走到葉的桌前。")),
        _pan("rin", t=1.6),
        *say_(("rin", "……老K？")),
        stage_pose("rin", "listen"),
        _hear("lamp", "欸？他不是在顧店嗎？")],
        when=negate(receipt), mode="animated",
        completion=(set_flag("ch3_petition_receipt_taken"), set_flag("ch3_k_at_office_seen"), grant("ch3_intake_receipt")),
        next_scene="ch3_t_c19_watch")
    source.add("ch3_t_c18_revisit", "C18", (("label", "取件格空了，回執已經收在筆記裡。"),), when=receipt)

    source.add("ch3_t_c19_early", "C19", (("label", "這裡是候梯迴廊的等候臺，公文取件格在左邊。"),), when=negate(receipt))
    # C19：隔著玻璃看葉的手。鏡頭往葉推一點，看完切回凜。
    source.add("ch3_t_c19_watch", "C19", steps=[
        *_shot("inside", "old_k", "ye", "rin", fade=0.25, rin_pose="listen", ye_loop="read_note"),
        _pan("ye", t=2.2, wait_for=False),
        *say_(("label", "葉把透明傘掛在桌邊，看了一下自己的手背，補上一行字，才翻開檔案。")),
        stage_pose("ye", "idle", loop=""),
        stage_wait(0.5),
        *_shot("rin", "old_k", "ye", "rin", rin_pose="listen"),
        *say_(("rin", "她在手上寫什麼？")),
        _hear("lamp", "不知道。她每次開會前都會寫。")],
        when=all_of(receipt, negate(seen)), mode="animated", completion=(set_flag("ye_handwriting_seen"),),
        next_scene="ch3_t_c19_choice")
    source.add("ch3_t_c19_choice", "C19", steps=[
        *_shot("rin", "old_k", "ye", "rin", fade=0.25, rin_pose="listen"),
        *say_(("label", "門縫裡的話聽得很清楚。站在等候臺這邊，他們看不到。"))],
               when=all_of(seen, negate(traded)), options=(
                   _opt("read", "看清楚葉手背上寫什麼。", "ch3_dispatch_c19_read", "不看也沒關係。看了會記下上面的名字。", when=negate(name_seen)),
                   _opt("listen", "留下來聽完。", "ch3_t_c20_trade", "他們不會發現你。聽完記得寫進筆記。"),
                   _opt("leave", "先退回樣品房。", None, "之後可以再來。")))

    def read_name(last_line):
        return [stage_scene(OFFICE_HAND_STAGE, fade_in=0.25),
                *say_(("label", "葉的手背上寫著一行字：「他叫阿翰。你愛他。」")),
                *_shot("rin", "old_k", "ye", "rin", rin_pose="listen"),
                *say_(("rin", "「他叫阿翰。」……要寫在手上才記得？"), ("rin", last_line))]
    source.add("ch3_t_c19_read_tape", "C19", steps=read_name("抽屜那卷錄音，也是阿翰。"),
               when=all_of(flag("sq7_ahan_clip_heard"), negate(name_seen)), mode="animated",
               completion=(set_flag("sq7_ye_name_seen"), transaction("ch3.sq7_name")), next_scene="ch3_t_c19_choice")
    source.add("ch3_t_c19_read_new", "C19", steps=read_name("這個人是誰啊。"),
               when=all_of(negate(flag("sq7_ahan_clip_heard")), negate(name_seen)), mode="animated",
               completion=(set_flag("sq7_ye_name_seen"), transaction("ch3.sq7_name")), next_scene="ch3_t_c19_choice")

    # C20 前半：條件與交付。室內兩句、凜的反應、室內兩句，最後一句推近再切回凜。
    source.add("ch3_t_c20_trade", "C20", steps=[
        *_shot("inside", "old_k", "ye", "rin", fade=0.25, rin_pose="listen"),
        _hear("old_k", "備份我給妳了。我不是來賣第二次的。"),
        _hear("ye", "資料由天穹保管，交付人是你。這一點沒有改。"),
        *_shot("rin", "old_k", "ye", "rin", rin_pose="listen"),
        stage_wait(0.9),
        *_shot("inside", "old_k", "ye", "rin", rin_pose="listen"),
        _hear("old_k", "妳答應過我她會好好的。她這個月死幾次了，妳那邊有數字，妳唸給我聽。"),
        _hear("ye", "……樣本要活著，研究才有意義。清理區的派案，我可以撤。街上的事，我保證不了。"),
        stage_cam(260, 250, 1.2, t=1.8, wait_for=False, feet=OFFICE_INSIDE),
        stage_wait(0.6),
        _hear("old_k", "她不知道是我給的。妳不要跟她講。"),
        *_shot("rin", "old_k", "ye", "rin"),
        stage_wait(1.1)],
        when=all_of(seen, negate(half)), mode="animated", completion=(set_flag("ch3_trade_half_heard"),),
        next_scene="ch3_t_c20_middle")
    # 中段的選擇：情緒先給玩家表達（推門會被燈叫住，不懲罰）；退開後回等候臺從這裡接著聽。
    source.add("ch3_t_c20_middle", "C20", steps=[
        *_shot("rin", "old_k", "ye", "rin", fade=0.25),
        *say_(("rin", "……是他給的。"))],
        when=all_of(half, negate(listened)), options=(
            _opt("stay", "忍住，聽他們說完。", "ch3_t_c20_rest", "躲在等候臺，他們不會發現你。"),
            _opt("door", "伸手推門。", "ch3_t_c20_hold", "進去當面問他們。"),
            _opt("leave", "先退開，晚點再回來聽。", None, "之後回等候臺，從這裡接著聽。")))
    source.add("ch3_t_c20_hold", "C20", steps=[
        *_shot("rin", "old_k", "ye", "rin", fade=0.25),
        _hear("lamp", "凜。凜，等一下。妳現在進去，他就不會講了。"),
        stage_pose("rin", "listen"),
        *say_(("rin", "……我知道。"))],
        when=all_of(half, negate(listened)), mode="animated", next_scene="ch3_t_c20_rest")
    # C20 後半：協議與月報異議。葉提到異議時推近，老K說要回去時凜退開一步，最後停在凜身上。
    source.add("ch3_t_c20_rest", "C20", steps=[
        *_shot("inside", "old_k", "ye", "rin", fade=0.25, rin_pose="listen"),
        _hear("ye", "你要的條件，我們執行了。她沒有同意過，這也寫在紀錄裡。"),
        _hear("old_k", "我知道啦。單子是我自己簽的，我沒有給她看。"),
        *_shot("rin", "old_k", "ye", "rin", rin_pose="listen"),
        stage_wait(0.8),
        {"do": "branch", "requires_flag": "sq7_ye_name_seen",
         "steps": [stage_say("rin", "她手上寫著要記得誰，講到我就只說是樣本。")], "else_steps": []},
        *_shot("inside", "old_k", "ye", "rin", rin_pose="listen"),
        _hear("ye", "那就照原來的協議。你不提，紀錄上也不會有人提。"),
        _hear("old_k", "不要再叫她去會死的地方。……我求妳。"),
        _pan("ye", t=1.6, wait_for=False),
        stage_wait(0.4),
        _hear("ye", "剛剛送來一份月報的異議，寫得很仔細。那是她寫的嗎？"),
        *_shot("rin", "old_k", "ye", "rin", rin_pose="listen"),
        stage_wait(0.7),
        _hear("old_k", "她寫字就是那樣，一筆一筆慢慢寫。……她有來過？"),
        dict(stage_move("old_k", OFFICE_K_LEAVING, OFFICE_INSIDE, t=0.7), wait=False),
        stage_move("rin", OFFICE_RIN_ASIDE, OFFICE_FLOOR, t=0.8),
        stage_face("rin", 1),
        stage_pose("rin", "idle"),
        _hear("ye", "下午送來的。也許還在樓上看房子。"),
        stage_face("old_k", -1),
        dict(stage_move("old_k", -60, OFFICE_INSIDE, t=3.0), wait=False),
        stage_wait(1.4)],
        when=all_of(half, negate(listened)), mode="animated", completion=(set_flag("ch3_trade_listened"),), next_scene="ch3_t_c20_react")
    source.add("ch3_t_c20_react", "C20", steps=[
        *_shot("rin", "ye", "rin", fade=0.25, rin_pose="aside"),
        *say_(("rin", "他早上還叫我把蛋吃掉。"),
              ("lamp", "……凜。他沒說是為什麼。"),
              ("rin", "嗯。……筆借我一下。啊，我自己有。"))],
        when=all_of(listened, negate(traded)), options=(
            _opt("record", "把剛剛聽到的寫進筆記。", "ch3_t_c20_recorded", "只寫今天聽到的。"),
            _opt("later", "先站一下，等等再寫。", None, "之後回等候臺再寫。")))
    source.add("ch3_t_c20_recorded", "C20", steps=[
        *_shot("rin", "ye", "rin", fade=0.25, rin_pose="aside"),
        *say_(("rin", "我們走吧。他要是比我先到家，會到處找我。")),
        stage_pose("rin", "idle"),
        stage_face("rin", 1),
        stage_move("rin", 760, OFFICE_FLOOR, t=1.8)],
        mode="animated", completion=(set_flag("ch3_trade_overheard"), grant("ch3_trade_note")),
        next_scene="ch3_t_c21_route")
    source.add("ch3_t_c20_revisit", "C20", steps=[
        *_shot("rin", "ye", "rin", fade=0.25),
        *say_(("label", "辦公室的門關著，裡面沒有人在講話了。"))], when=traded, options=(
        _opt("read", "再看一次葉手背上的字。", "ch3_dispatch_c19_read", "剛才沒看清的話，可以再看一次。", when=negate(name_seen)),
        _opt("leave", "從候梯迴廊回去。", None, "回當舖吃飯。")))
    source.add("ch3_t_c21_route", "C21", (
        ("lamp", "搭邊緣電梯下去就是廣場。……妳還好嗎？"),
        ("rin", "那八個人的表，還在我這裡吧？"),
        ("lamp", "在。……先回去吃飯吧，他應該煮好了。")),
        mode="animated", completion=(set_flag("ch3_l2_route_announced"),))


# ---------------------------------------------------------------------------
# H1／H2 傍晚：C22 留飯與兩次問傘、C23 鷺的通訊
# ---------------------------------------------------------------------------

def _evening(source: ProductionSource):
    traded = flag("ch3_trade_overheard")
    supper = flag("ch3_home_supper_done")
    source.add("ch3_t_c22_door", "C22", steps=ch3_kitchen.supper_door((
        ("old_k", "回來啦？帶傘了嗎？"),
        ("rin", "我沒帶。有淋到一點雨。"),
        ("rin", "……你今天寫的字抖得好厲害。"),
        ("old_k", "是紙受潮了啦。快點坐下，今天有魚。"),
        ("old_k", "上面……好玩嗎？"),
        ("rin", "地板是熱的。"),
        ("old_k", "喔。還有呢？"),
        ("rin", "沒有了。我沒有簽名。"))),
        when=all_of(traded, negate(supper), negate(flag("ch3_umbrella_asked_twice"))), mode="animated",
        next_scene="ch3_dispatch_c22_room")
    source.add("ch3_t_c22_room_set", "C22", steps=ch3_kitchen.supper_seated((
        ("rin", "我看了一間，有太陽。你要不要去坐坐看？"),
        ("old_k", "有空再說啦。魚要趁熱吃。"))),
        when=negate(flag("room_choice", "unset")), mode="animated", next_scene="ch3_t_c22_second")
    source.add("ch3_t_c22_room_unset", "C22", steps=ch3_kitchen.supper_seated((
        ("rin", "有三間，我選不出來。你要不要自己去看看？"),
        ("old_k", "有空再說啦。魚要趁熱吃。"))),
        when=flag("room_choice", "unset"), mode="animated", next_scene="ch3_t_c22_second")
    twice = flag("ch3_umbrella_asked_twice")
    source.add("ch3_t_c22_second", "C22", steps=ch3_kitchen.supper_second((
        ("old_k", "帶傘了嗎？"),
        ("rin", "……沒帶。"),
        ("rin", "你也快吃。"),
        ("old_k", "好好好。……頭髮去擦一擦喔。"))),
        when=negate(supper), mode="animated", completion=(set_flag("ch3_umbrella_asked_twice"),), next_scene="ch3_t_c22_note")
    source.add("ch3_t_c22_note", "C22", steps=ch3_kitchen.supper_note((("label", "那筆交易還夾在筆記裡。"),)),
               when=all_of(twice, negate(supper)), options=(
                   _opt("note", "先把那一頁收好。", "ch3_t_c22_done", "吃飯的時候不講這件事。"),
                   _opt("wait", "先吃飯，等一下再收。", None, "之後再找老K。")))
    # 餐桌上的盤子縮回正常大小以後，紙牌上的字要靠近才讀得到
    source.add("ch3_t_lunch_plate", "C22", (("label", "盤子旁邊立著一張紙牌：「今天的」。"), ("rin", "……以前沒寫過這個。")), mode="animated")
    source.add("ch3_t_c22_done", "C22", (("rin", "……飯很好吃。"),),
               mode="animated", completion=(set_flag("ch3_home_supper_done"),))
    source.add("ch3_t_c22_revisit", "C22", (("old_k", "碗放著就好，我來洗。妳今天話好少喔。"),), when=supper)

    call = flag("ch3_egret_call_heard")
    agreed = flag("ch3_next_sunday_agreed")
    source.add("ch3_t_c23_quiet_day", "C23", (("label", "鷺今天不工作，傍晚才會打來。先回家吃飯。"),), when=negate(supper))
    source.add("ch3_t_c23_call", "C23", (
        ("egret", "小鬼，我今天放假，只問妳一句。妳查到了沒？"),
        ("rin", "一百個人裡面有十一個要人家照顧。他們只寫了三個。"),
        ("rin", "剩下八個，說是「轉存」。"),
        ("egret", "……轉存。講得跟存錢一樣。那八個人的帳在別的地方，我們要去找那一本。"),
        ("rin", "那一本在哪裡？")),
        when=all_of(supper, negate(call)), options=(
            _opt("tell", "跟鷺說老K把備份給了天穹。", "ch3_t_c23_tell", "把今天聽到的告訴她。"),
            _opt("report", "只講報表的事。", "ch3_t_c23_report", "老K的事先不說。"),
            _opt("later", "等一下再回鷺。", None, "之後可以再打給她。")))
    source.add("ch3_t_c23_tell", "C23", (
        ("rin", "鷺姐，老K今天也在上面。他把我的備份給了天穹的人。"),
        ("rin", "他說不要讓我知道。"),
        ("egret", "……妳先不要罵他，也先不要信他。等我回來，我們再一起去問他。")),
        mode="animated", completion=(set_flag("ch3_told_egret_trade"), set_flag("ch3_egret_call_heard")), next_scene="ch3_t_c23_invite")
    source.add("ch3_t_c23_report", "C23", (("egret", "妳聲音怪怪的。……好，不想講就不要講。"),),
               mode="animated", completion=(set_flag("ch3_egret_call_heard"),), next_scene="ch3_t_c23_invite")
    source.add("ch3_t_c23_invite", "C23", (
        ("egret", "下禮拜天，妳到夾層病房外面的櫃檯找我，那三張紙也要帶著。"),
        ("rin", "妳禮拜天不是有事？"),
        ("egret", "她就在那裡。……帶妳去給她看看。")),
        when=all_of(call, negate(agreed)), options=(
            _opt("agree", "好，下禮拜天去病房找她。", "ch3_t_c23_agreed", "確認後本章結束。"),
            _opt("later", "先等等，晚點再回她。", None, "要答應的時候再打給她。")))
    source.add("ch3_t_c23_agreed", "C23", (
        ("rin", "那我要穿什麼？"),
        ("egret", "穿乾的就好。"),
        ("lamp", "下禮拜天，病房外面的櫃檯。我記起來了。")),
        mode="animated", completion=(set_flag("ch3_next_sunday_agreed"), set_flag("ch3_shore_closed")))
    source.add("ch3_t_c23_revisit", "C23", (("label", "通訊器上記著：下禮拜天，夾層病房外面的櫃檯。"),), when=agreed)


# ---------------------------------------------------------------------------
# 任務（劇本第 5 節）
# ---------------------------------------------------------------------------

def _quests(source: ProductionSource):
    q = source.quests
    q.append(Quest("ch3_clinic", "main", "到夾層診所查月報十七", "北棟帳房的原帳裡只有索引，月報十七的原表在夾層診所。", "公開核閱號Q17。", "ch3_clinic_access", (
        QuestStep("和老K吃完早飯，確認出門。", "ch3_departure_done", "old_k"),
        QuestStep("查看廣場的貨梯控制箱。", "ch3_interlock_seen", "control_box"),
        QuestStep("在泵室上橋轉排水輪，把水排到低線。", "ch3_pump_low", "drain_wheel"),
        QuestStep("在泵室配電盤關掉浸水支路，接通主路。", "ch3_lift_powered", "branch_panel"),
        QuestStep("回控制箱叫下貨梯車廂。", "ch3_freight_ready", "control_box"),
        QuestStep("在診所櫃檯出示月報十七的索引。", "ch3_clinic_access", "zhi"))))
    q.append(Quest("ch3_reconcile", "main", "核對三份公開資料", "公開報表把轉存的人排除了，要確認同一批人和他們的護理狀態。", "提出異議的報酬180信用點。",
                   "ch3_report_reconciled", (
                       QuestStep("在閱覽桌儲存公開報表。", "ch3_public_report_taken", "report"),
                       QuestStep("在工作廊核對護理輪班表。", "ch3_nursing_roster_taken", "roster"),
                       QuestStep("在門邊閱覽櫃查追蹤名冊。", "ch3_followup_register_taken", "register"),
                       QuestStep("在閱覽桌確認三處核對，提出異議。", "ch3_report_reconciled", "reading_desk")),
                   visible_flags=("ch3_clinic_access",)))
    q.append(Quest("ch3_gate", "main", "解除診所門禁裝置", "證件是有效的，舊的門禁工作架還是不放行。", "停機處理報酬100信用點。", "ch3_janus_aftercare_done", (
        QuestStep("在門禁大廳掃夾層證。", "ch3_janus_intro_seen", "scanner_gate"),
        QuestStep("停下門禁工作架，扶守門人坐回櫃檯。", "ch3_janus_aftercare_done", "gatekeeper")),
        visible_flags=("ch3_report_reconciled",)))
    q.append(Quest("ch3_petition", "main", "到晴岸展示層投遞異議", "風控接待在玻璃邊緣的展示層旁邊。", "異議送達風控接待。", "ch3_petition_receipt_taken", (
        QuestStep("在晴岸接待桌投遞異議回執。", "ch3_clearwater_tour_started", "lin"),
        QuestStep("看過至少一扇展示窗，向林小姐確認看完。", "ch3_clearwater_tour_done", "lin"),
        QuestStep("在候梯迴廊的取件格拿回執。", "ch3_petition_receipt_taken", "petition_box")),
        visible_flags=("ch3_janus_aftercare_done",)))
    q.append(Quest("ch3_k_office", "main", "查清老K在辦公廊做什麼", "取回執的路上看見老K走進葉的辦公室。", "知道他今天上來的原因。", "ch3_trade_overheard", (
        QuestStep("在等候臺看葉手背上的習慣。", "ye_handwriting_seen", "bench"),
        QuestStep("聽完門縫裡的談話，記進筆記。", "ch3_trade_overheard", "bench")),
        visible_flags=("ch3_k_at_office_seen",)))
    q.append(Quest("ch3_home", "main", "回家收好副本，確認下一個週日", "光靠公開月報，找不到完整的帳。", "知道下一個週日要去哪裡。", "ch3_shore_closed", (
        QuestStep("回當舖的廚房吃留飯。", "ch3_home_supper_done", "old_k_kitchen"),
        QuestStep("在店內接鷺的通訊，確認下一個週日。", "ch3_shore_closed", "shop_radio")),
        visible_flags=("ch3_trade_overheard",)))
    q.append(Quest("sq3_room_proposal", "side", "比較樣品房的窗", "三間都是480,000，差在朝向、光照時間和安靜程度。", "20信用點。",
                   "sq3_room_proposal_done", (
                       QuestStep("量過一扇窗後，向林小姐記下房間提案。", "sq3_room_proposal_done", "lin"),),
                   visible_flags=("ch3_clearwater_tour_started",)))
    q.append(Quest("sq7_ahan_tape", "side", "借閱第三個抽屜的錄音", "寄存櫃裡有一卷家屬尋人錄音，片頭同意公開。", "20信用點。",
                   "sq7_ahan_recording_held", (
                       QuestStep("在寄存櫃聽片頭，登記借出。", "sq7_ahan_recording_held", "drawer"),),
                   visible_flags=("ch3_clinic_access",)))
    q.append(Quest("sq9_badge", "side", "找回護理員的識別證", "廣場等貨梯的早班護理員把識別證掉在泵室，沒有它進不了護理內門。", "40信用點。",
                   "sq9_badge_returned", (
                       QuestStep("在泵室的上橋找到識別證。", "sq9_badge_found", "lost_badge"),
                       QuestStep("把識別證還給廣場的護理員。", "sq9_badge_returned", "plaza_nurse")),
                   visible_flags=("sq9_badge_asked",)))
    q.append(Quest("sq7_ye_name", "side", "看清葉寫的名字", "葉在談話前先在手背補了一行字。", "20信用點。", "sq7_ye_name_seen", (
        QuestStep("在等候臺看清手背上那一行。", "sq7_ye_name_seen", "bench"),),
        visible_flags=("ye_handwriting_seen",)))


def build_source() -> ProductionSource:
    source = ProductionSource()
    source.speakers = dict(SPEAKERS)
    # 前章的結果只讀不重置；本章的初值只對新輪。room_choice 是可逆的提案值，unset 代表沒有提案。
    source.flag_defaults = {"room_choice": "unset", "ch3_janus_disabled": False,
                            "ch3_janus_device_stability": 100, "ch3_janus_shield_misses": 0,
                            "ch3_janus_comm_broken": False, "ch3_janus_lost_once": False}
    _documents_and_transactions(source)
    _morning(source)
    _freight(source)
    _mezzanine(source)
    _clinic(source)
    _gate_hall(source)
    _memory(source)
    _glass_edge(source)
    _showroom(source)
    _office(source)
    _evening(source)
    _quests(source)
    route_back_to_choices(source, DISPATCH, "ch3")
    return source
