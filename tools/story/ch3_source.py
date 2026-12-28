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
import ch3_gate_hints
import ch3_lunchbox
import ch3_kitchen
import ch3_meal_round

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
        "body": "月報17追蹤同一批錨人100名，編號從R17-001到R17-100。結論寫需要持續護理的有3名，耗損比例3%。頁尾有一行小字，說有八個編號轉去帳房，所以沒有算進來。編號是R17-012、018、024、037、053、067、082、096。"},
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
        "name": "阿翰的錄音", "icon": "recording", "description": "跟寄存櫃借的錄音，是一個哥哥留給妹妹的。不能賣，也不能當。",
        "body": "錄音的人叫阿翰，這一卷是錄給他妹妹聽的。借出單在芷姐那裡，找到他妹妹之後，錄音要還回寄存櫃。"},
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
    "zhi": ("clinic", 24, 19), "report": ("clinic", 34, 19), "zhi_round": ("clinic", 49, 19),
    "drawer": ("clinic", 75, 19), "scanner_gate": ("gate_hall", 18, 19),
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
# 掛號窗口是地圖那座（BG-150，tools/assets/build_matched_scenes.py 畫進立繪）：x 294～535、檯面後緣 y≈218、前緣 y≈229、落地 y≈291；窗洞 x 328～502、y 153～218。後牆踢腳線 y≈276。
# 檯面以下切成一塊，畫在芷姐前面、凜後面（actor_slot 1）：芷姐站在窗裡露出上半身，凜站在窗外。
# 凜 58 × 2.14 ≈ 124，檯面在她腰的高度；芷姐在窗裡、離鏡頭遠一點，縮放 2.0，頭頂在窗洞上緣以內。
CLINIC_STAGE = "ch3_clinic_counter"
CLINIC_FLOOR = 302
CLINIC_BEHIND = 276
# 芷姐站在椅子前、螢幕左邊；凜站在窗洞左緣外，兩人之間留給遞單子的手。
CLINIC_CAST = (("rin", "rin", 315, CLINIC_FLOOR, 1, 2.14, 2), ("zhi", "zhi", 405, CLINIC_BEHIND, -1, 2.0, 0))
CLINIC_SHOT = (372, 196, 1.25)
# 立繪像素：檯面後緣以下、整座窗口的寬度。
CLINIC_COUNTER_REGION = [716, 508, 481, 148]
CLINIC_SLIP = "clinic_review_slip"
CLINIC_SLIP_ZHI = [73, 45]
CLINIC_SLIP_RIN = [19, 45]


def clinic_stage() -> dict:
    """診所公開櫃檯的舞台（data/cutscene/stages/ch3_clinic_counter.json 由 build_ch3_story.py 寫出）。"""
    background = {"kind": "sprite", "path": "res://art/environment/scenes/clinic.webp", "pos": [-64, -36.0], "scale": 0.5,
                  "filter": "linear", "source_width": 1536, "modulate": "#d2d8dc"}
    region = CLINIC_COUNTER_REGION
    counter_front = dict(background, pos=[-64 + region[0] * 0.5, -36.0 + region[1] * 0.5], region=region, actor_slot=1)
    layers = [
        {"kind": "gradient", "top": "#1a2026", "bottom": "#2a3238", "parallax": 0.0},
        {"kind": "rect", "rect": [-200, 392, 1040, 160], "color": "#9aa0a6"},
        background,
        # 白色診間壓暗一點，凜的白髮與芷姐的淺色制服才不會糊進牆面（同 NE-251）。
        {"kind": "glow", "pos": [470, 120], "radius": 300, "color": "#0c1218", "intensity": 1.0, "alpha": 0.25},
        counter_front,
        dict(kind="sprite", id=CLINIC_SLIP, path="res://art/items/world/document.png", source_width=96,
             pos=[375, 190], scale=0.14, depth="front", filter="linear", visible=False, glow=False),
    ]
    furniture = [{"id": "clinic_counter", "kind": "counter", "rect": [294, 229, 241, 62],
                  "exempt": "和地圖的掛號窗口同一座，檯面在腰的高度"}]
    return {"camera": {"pos": list(CLINIC_SHOT[:2]), "zoom": CLINIC_SHOT[2]}, "floor": CLINIC_FLOOR,
            "floors": [CLINIC_BEHIND], "furniture": furniture, "layers": layers}


def _clinic_staged(lines: tuple, opening: bool = False) -> list[dict]:
    x, y, zoom = CLINIC_SHOT
    steps = [stage_scene(CLINIC_STAGE, x=x, y=y, zoom=zoom, fade_in=0.8 if opening else 0.25, feet=CLINIC_FLOOR)]
    for ident, kind, ax, ay, facing, scale, layer in CLINIC_CAST:
        steps.append(dict(stage_actor(ident, kind, ax, ay, facing=facing, scale=scale, speaker=kind, weapon=""), ground=ay, layer=layer))
    return steps + beats(*lines)


def _clinic_review_handoff() -> list[dict]:
    zhi = dict(do="reach", id="zhi", hand="front", contact=[99.5, 16.5], angle=2.34, wait=True)
    rin = dict(do="reach", id="rin", hand="front", contact=[96.5, 37.5], angle=0.0, wait=True)
    return [
        dict(stage_move("rin", 330, CLINIC_FLOOR, t=0.65), wait=False),
        stage_move("zhi", 396, CLINIC_BEHIND, t=0.95),
        dict(zhi, space="prop", prop=CLINIC_SLIP, to=CLINIC_SLIP_ZHI, time=0.28),
        dict(do="prop_visible", id=CLINIC_SLIP, visible=True),
        dict(do="prop_hold", id=CLINIC_SLIP, actor="zhi", hand="front", point=CLINIC_SLIP_ZHI),
        dict(zhi, to=[367.2, 205], time=0.36),
        dict(rin, space="prop", prop=CLINIC_SLIP, to=CLINIC_SLIP_RIN, time=0.35),
        stage_wait(0.2),
        dict(do="prop_release", id=CLINIC_SLIP),
        dict(do="prop_hold", id=CLINIC_SLIP, actor="rin", hand="front", point=CLINIC_SLIP_RIN),
        dict(do="reach", id="zhi", hand="front", release=True, time=0.28, wait=False),
        dict(rin, to=[344, 215], time=0.4),
        stage_wait(0.18),
        dict(do="prop_visible", id=CLINIC_SLIP, visible=False),
        dict(do="prop_release", id=CLINIC_SLIP),
        dict(do="reach", id="rin", hand="front", release=True, time=0.3, wait=True),
    ]


def _documents_and_transactions(source: ProductionSource):
    source.documents = {**DOCUMENTS, **ch3_meal_round.DOCUMENTS}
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
        ("old_k", "妳先把早餐吃完再出門。昨天那碗飯，妳只吃兩口就去睡了喔。"),
        ("rin", "我要去診所查一張表。"),
        ("old_k", "上面那邊……有什麼好去的。妳要查什麼，叫鷺幫妳去查就好了嘛。"),
        ("rin", "她禮拜天不工作的。"),
        ("rin", "查完我想順便去晴岸看一下房子，看一下就好。"),
        ("old_k", "人家拿東西叫妳簽，妳不要亂簽喔。"),
        ("rin", "我只是去看看有沒有窗戶，不會簽名啦。"))),
        when=all_of(negate(departed), negate(heard)), mode="animated", completion=(set_flag("ch3_breakfast_heard"),),
        next_scene="ch3_t_c00_choice")
    source.add("ch3_t_c00_choice", "C00", steps=ch3_kitchen.breakfast_seated((("old_k", "東西都有帶到嗎？妳要出門的時候跟我講一聲喔。"),)),
               when=negate(departed), options=(
                   _opt("ask", "問老K去過上面沒有。", "ch3_t_c00_ask", "不急，想問再問。"),
                   _opt("go", "出門，去廣場搭貨梯。", "ch3_t_c00_go", "燈會先說貨梯怎麼了。"),
                   _opt("later", "先在店裡看看。", None, "要出門再找老K。")))
    source.add("ch3_t_c00_ask", "C00", steps=ch3_kitchen.breakfast_ask((
        ("rin", "你有去過上面嗎？"),
        ("old_k", "我做生意的，什麼地方都去過啊。妳先把蛋吃掉，不要又藏在碗底。"))),
        when=negate(departed), mode="animated", next_scene="ch3_t_c00_choice")
    source.add("ch3_t_c00_go", "C00", steps=ch3_kitchen.breakfast_go((
        ("lamp", "搭廣場那台貨梯就可以上去，可是它現在亮紅燈。妳先過來，我們再看看怎麼回事。"),
        ("rin", "怎麼又壞掉了？"),
        ("rin", "我今天一定要上去。"))),
        when=negate(departed), mode="animated", completion=(set_flag("ch3_departure_done"),))
    source.add("ch3_t_c00_revisit", "C00", (("old_k", "要去就早一點去，不要太晚回來喔。"),), when=departed)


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
        ("shift_nurse", "妳也在等貨梯嗎？它泡到水，不會動了。我早就應該去接班，都遲到四十分鐘了。"),
        ("rin", "不能走外梯上去嗎？"),
        ("shift_nurse", "不行，外梯跟貨梯是鎖在一起的，水沒有退就打不開。"),
        ("shift_nurse", "我剛剛還跑去泵室看，結果把識別證掉在上面那條橋了。沒有那張我又進不了診所，今天怎麼這麼倒楣。")),
        when=negate(ready), completion=(set_flag("sq9_badge_asked"),))
    source.add("ch3_t_plaza_nurse_revisit", "C01", (("shift_nurse", "泵室往右邊走，要從上面那條橋過去。以前每天都有人去轉排水輪，現在都沒有人管了。"),), when=negate(ready))
    source.add("ch3_t_plaza_nurse_ready", "C01", (("shift_nurse", "貨梯會動了！是妳去修的嗎？謝謝妳，芷姐一個人顧了一整晚，我得趕快上去。"),), when=ready)
    # 小委託（ST-65）：到泵室上橋找回護理員的識別證，還給她。找東西，不開槍；可以放著不做。
    badge_found, badge_back = flag("sq9_badge_found"), flag("sq9_badge_returned")
    source.add("ch3_t_sq9_badge", "C02", (
        ("label", "上橋的欄杆卡著一張識別證，照片是廣場那個早班護理員。"),
        ("rin", "照片拍得好兇，跟本人差好多。")), when=negate(badge_found), completion=(set_flag("sq9_badge_found"),))
    source.add("ch3_t_sq9_return", "C01", (
        ("rin", "這張是妳的吧？我在橋的欄杆上撿到的。"),
        ("shift_nurse", "啊，是我的！重辦一張要等三天欸，我剛剛真的快哭了。"),
        ("shift_nurse", "這個給妳。芷姐說有人幫忙就要謝謝人家，妳不要跟我客氣。")),
        when=all_of(badge_found, negate(badge_back)), completion=(set_flag("sq9_badge_returned"), transaction("ch3.sq9_badge")))
    # 維修備品室的櫃子裡（NE-613）。
    source.add("ch3_t_blue_slippers_pickup", "C03", (
        ("label", "備品櫃最下面那層沒有零件，只有一雙拖鞋，排得很整齊。"),
        ("rin", "拖鞋放在這裡，那這個人是穿什麼回去的？"),
    ), mode="animated")
    source.add("ch3_t_sq9_after", "C01", (("shift_nurse", "我把它掛在脖子上了，這次不會再弄丟了。"),), when=badge_back, mode="animated")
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
    source.add("ch3_laser_pickup", "C02", (("rin", "這是拿來切管子的，拿來打人應該也可以。"),), mode="bubbles")
    source.add("ch3_b_c02_upper_route", "C02", (("rin", "上面那條橋沒有泡到水，我跳得上去。"),),
               when=negate(low), mode="bubbles")
    source.add("ch3_t_c01_box", "C01", (
        ("panel", "集水槽水位過高，貨梯安全聯鎖未解除。沿右側上橋去排水泵室。"),
        ("rin", "所以是因為底下泡到水，它才不動。"),
        ("lamp", "對。妳看旁邊有一支水尺，水要退到紅線下面，貨梯才會動。")),
        when=negate(chart), mode="animated", completion=(set_flag("ch3_interlock_seen"),))
    source.add("ch3_t_c02_call_early", "C02", (("panel", "水位尚未到安全線，請先排水，再關閉浸水支路。"),),
               when=all_of(chart, negate(all_of(low, isolated, powered))))
    source.add("ch3_t_c02_call", "C02", (
        ("rin", "好了，叫它下來。"),
        ("lamp", "來了來了，它下來了。欸，旁邊那個外梯的鎖也打開了。")),
        when=all_of(low, isolated, powered, negate(ready)), mode="animated", completion=(set_flag("ch3_freight_ready"),))
    source.add("ch3_t_c02_box_revisit", "C02", (("panel", "貨梯已接通，可以搭乘到夾層。"),), when=ready)
    source.add("ch3_t_c01_gauge", "C01", (("rin", "水還要再退一點才夠。"), ("rin", "原來排水的輪子在對面。"),), when=negate(low))
    source.add("ch3_t_c01_gauge_low", "C01", (("label", "水退到低線了，浮標停在綠色刻度上。"),), when=low)
    source.add("ch3_t_c02_ladder_locked", "C02", (("label", "外梯跟貨梯鎖在一起，貨梯停好才放得下來。"),), when=negate(ready))
    source.add("ch3_t_c02_ladder", "C02", (
        ("rin", "梯子先放下來，下次就不用再繞一圈了。"),
        ("lamp", "妳今天心情很好喔？")),
        when=all_of(ready, negate(ladder)), mode="animated", completion=(set_flag("ch3_outer_ladder_down"),))
    source.add("ch3_t_c02_ladder_revisit", "C02", (("label", "外梯放下來了，可以直接走到泵室的上橋。"),), when=ladder)

    source.add("ch3_t_c02_wheel", "C02", (("lamp", "妳把水放到旁邊那個蓄水槽，讓它退到低線就可以了。"),),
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
        ("lamp", "夠了夠了，水退下去了。接下來要去下面，把泡過水的那條支路關掉。"))],
        mode="animated", completion=(set_flag("ch3_pump_low"),))
    source.add("ch3_t_c02_wheel_revisit", "C02", (("label", "排水輪停在蓄水槽那邊，主槽的水沒有再漲。"),), when=low)

    source.add("ch3_t_c02_panel_wet", "C02", (("label", "配電盤前面還泡著水，先去上橋把水排掉。"),), when=negate(low))
    source.add("ch3_t_c02_panel", "C02", (("label", "先關掉泡水的支路，再接貨梯的主路。"),),
               when=all_of(low, negate(isolated)), options=(
                   _opt("branch", "關掉標著浸水支路的開關。", "ch3_t_c02_isolated", "只關泡過水的那一條。"),
                   _opt("main", "關掉標著主路的開關。", "ch3_t_c02_panel_wrong", "主路接的是貨梯。"),
                   _opt("leave", "先不動配電盤。", None, "之後可以再來。")))
    source.add("ch3_t_c02_panel_wrong", "C02", (
        ("lamp", "啊，不是那條，那條是貨梯的電。妳快推回去，要關的是泡過水的那條。"),),
        mode="animated", next_scene="ch3_t_c02_panel")
    source.add("ch3_t_c02_isolated", "C02", (("lamp", "對，就是那條。現在可以把主路打開了。"),),
               mode="animated", completion=(set_flag("ch3_wet_branch_isolated"),), next_scene="ch3_t_c02_power")
    source.add("ch3_t_c02_power", "C02", (("label", "泡水的支路關掉了，再來接貨梯的主路。"),),
               when=all_of(isolated, negate(powered)), options=(
                   _opt("power", "接上貨梯的主路。", "ch3_t_c02_powered", "主路有電，貨梯才叫得下來。"),
                   _opt("leave", "等一下再接。", None, "之後可以再來。")))
    source.add("ch3_t_c02_powered", "C02", (("lamp", "有電了！我們回去廣場，叫貨梯下來吧。"),),
               mode="animated", completion=(set_flag("ch3_lift_powered"),))
    source.add("ch3_t_c02_panel_revisit", "C02", (("label", "泡水的支路關著，貨梯的主路有電。"),), when=powered)


# ---------------------------------------------------------------------------
# M1 夾層通道：C03
# ---------------------------------------------------------------------------

def _mezzanine(source: ProductionSource):
    source.add("ch3_c03_arrive", "C03", (
        ("rin", "招牌怎麼裝在裡面？"),
        ("lamp", "可能他們沒想過會有港區的人來吧。櫃檯在右邊。")),
        mode="bubbles", completion=(set_flag("ch3_mezzanine_reached"),))
    cut = flag("yong_link_choice", "cut")
    source.add("ch3_t_c03_notice_cut", "C03", (
        ("label", "市場收款批號轉介回執：父女連結已撤銷，兩人都已離場，沒有讀取記憶。"),
        ("rin", "阿勇跟小薇也有來過這裡。")), when=cut, mode="animated")
    source.add("ch3_t_c03_notice_keep", "C03", (
        ("label", "市場收款批號轉介回執：連結暫停維修，兩人都已離場。先前讀取過一次，記憶沒有恢復。"),
        ("rin", "阿勇跟小薇也有來過這裡。")), when=negate(cut), mode="animated")


# ---------------------------------------------------------------------------
# M5a／M5b 夾層診所：C04 公開櫃檯、C05 公開報表、C05～C08 送午飯、C09 寄存櫃
# ---------------------------------------------------------------------------

def _clinic(source: ProductionSource):
    access = flag("ch3_clinic_access")
    report = flag("ch3_public_report_taken")
    reconciled = flag("ch3_report_reconciled")
    # 第一次見芷姐是正式過場（ST-21）：診所公開櫃檯的舞台，凜在櫃檯前、芷姐在櫃檯後；接著的追問留在同一個畫面上。
    source.add("ch3_t_c04_counter", "C04", steps=[*_clinic_staged((
        ("rin", "市集說他們是照妳們的月報十七在收錢，我想看一下那份月報。"),
        ("zhi", "妳小聲一點，裡面有人在睡覺。大家都叫我芷姐。妳有帶查核證嗎？"),
        ("zhi", "統計資料可以給妳看，上面只有編號。病歷真的不行，妳跟我吵也沒有用。"),
        ("rin", "我沒有要看病歷，看數字就好。")), opening=True),
        *_clinic_review_handoff(),
        *beats(*ch3_meal_round.ASK)],
        when=all_of(negate(access), item("ch2_clinic_index")), mode="animated",
        completion=(set_flag("ch3_clinic_access"), set_flag(ch3_meal_round.STARTED), grant("ch3_review_slip")), next_scene="ch3_t_c04_after")
    source.add("ch3_t_c04_after", "C04", steps=_clinic_staged((("zhi", "有看不懂的地方再來問我。裡面那扇門今天不會開，妳不要去敲。"),)),
               options=(
                   _opt("disease", "問她「錨人耗損症」是什麼。", "ch3_t_c04_disease", "不急，想問再問。"),
                   _opt("go", "先去送飯。", None, "推車在裡面的走廊。")))
    source.add("ch3_t_c04_disease", "C04", steps=_clinic_staged((
        ("rin", "「錨人耗損症」是什麼？會生病的是復原的那個人嗎？"),
        ("zhi", "是等他醒來的那個人。一開始會忘記鑰匙放在哪裡，後來連家裡有誰都不記得。"),
        ("rin", "那總表在哪裡？"))), mode="animated")
    source.add("ch3_t_c04_no_index", "C04", (("zhi", "沒有索引，我沒辦法幫妳找。北棟帳房的帳櫃裡有一份，妳先去拿過來。"),),
               when=all_of(negate(access), negate(item("ch2_clinic_index"))))
    source.add("ch3_t_c04_revisit", "C04", (("zhi", "紙弄丟了可以再印，不要憑印象亂寫。"),), when=access)
    source.add("ch3_t_c08_zhi_revisit", "C08", (("zhi", "上面還沒有回我們。那三張紙妳都要收好，少了一張，他們就會說是妳自己算錯。"),),
               when=reconciled)

    source.add("ch3_t_c05_locked", "C05", (("label", "要看資料，先去櫃檯找芷姐登記。"),), when=negate(access))
    source.add("ch3_t_c05_report", "C05", (
        ("label", "月報十七：觀察期一到三十日，同批錨人100名，編號R17-001到R17-100。"),
        ("label", "公開結論：需要持續護理的有三名，耗損比例百分之三。"),
        ("lamp", "欸，妳看最下面那行，字印得好小。"),
        ("label", "頁尾註記：另有八個編號列為轉存，不計入護理人數。"),
        ("label", "這八個轉去了帳房，後續要看護理表。上面沒寫他們治好了。"),
        ("rin", "上面說只有三個人，結果下面還有八個。"),
        ("rin", "那這八個人跑去哪裡了？")),
        when=all_of(access, negate(report)), mode="animated", completion=(set_flag("ch3_public_report_taken"), grant("ch3_report_p17")))
    source.add("ch3_t_c05_revisit", "C05", (("label", "公開報表P17：100個人只寫了3個，另外8個寫成轉存。副本在筆記裡。"),), when=report)

    # C06～C08：不再核對三份表，改成送一趟午飯（NE-588）。
    ch3_meal_round.install(source, DISPATCH)

    # C09 寄存櫃：完全可選。
    heard = flag("sq7_ahan_clip_heard")
    held = flag("sq7_ahan_recording_held")
    source.add("ch3_t_c09_drawer", "C09", (
        ("label", "第三個抽屜有一卷帶子，標籤寫著：阿翰寄放，給家人的錄音。片頭可以聽，帶走要登記。"),
        ("rin", "阿翰的這卷錄音，一直都沒有人來拿嗎？"),
        ("zhi", "他說家裡的人會過來拿。他也說過，前面那一段誰都可以聽。")),
        when=all_of(access, negate(heard)), options=(
            _opt("play", "播放片頭。", "ch3_t_c09_play", "聽完可以決定借不借。"),
            _opt("leave", "把抽屜關上。", None, "之後可以再來。")))
    source.add("ch3_t_c09_play", "C09", (
        ("ahan", "我是阿翰，是妳哥哥。妳想不起來也沒關係，坐著聽我講話就好。"),
        ("ahan", "妳小時候每天都要等我下播，燈都沒關，坐著坐著就睡著了。今天換我等妳，妳慢慢來。"),
        ("rin", "所以她真的忘記了？"),
        ("zhi", "應該是吧，所以才一直沒有人來拿。妳常常在外面跑，如果有遇到她，幫我拿給她好不好？")),
        mode="animated", completion=(set_flag("sq7_ahan_clip_heard"),), next_scene="ch3_t_c09_lend")
    source.add("ch3_t_c09_lend", "C09", (("zhi", "妳想帶走嗎？要的話，先幫我簽一張借出單。"),), options=(
        _opt("lend", "登記借出這卷錄音。", "ch3_t_c09_borrowed", "找到收件人再歸還，不能賣也不能當。"),
        _opt("keep", "先留在第三個抽屜。", "ch3_t_c09_kept", "下次想借再找芷姐。")))
    source.add("ch3_t_c09_borrowed", "C09", (
        ("rin", "我要簽在哪裡？"),
        ("zhi", "簽這裡就好。我知道妳家是開當舖的，妳不要把它拿去當掉喔。")),
        mode="animated", completion=(set_flag("sq7_ahan_recording_held"), grant("ch3_ahan_tape"), transaction("ch3.sq7_tape")))
    source.add("ch3_t_c09_kept", "C09", (
        ("rin", "先不要好了，我怕我會弄丟。"),
        ("zhi", "好，那就先放在我這裡。它都在第三個抽屜，沒有人會去碰。")), mode="animated")
    source.add("ch3_t_c09_lend_again", "C09", (("zhi", "阿翰那卷錄音還在，妳想要帶走了嗎？"),),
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
        ("rin", "有，護士有給我這張證。"),
        ("zhi", "老賈，讓她過去，那張是我開給她的。"),
        ("janus", "對不起，我這邊找不到您的預約。不好意思，要請您先在這裡等一下。真的很對不起。"),
        ("label", "工作架的螢幕一直停在昨天的日程，上面找不到Q17。閘門夾起來了。"),
        ("zhi", "他不記得今天已經有人來過了。是身上那個架子一直叫他擋人的。妳不要打他，把架子關掉就好。"),
        ("zhi", "就當作是診所請妳幫忙，我付妳一百。拜託妳了。"),
        ("lamp", "他整個人都被綁在裡面欸。妳輕一點，他年紀很大了。"),
        ("rin", "我把證件放在這裡給你看，你不用再找了。"),
        ("janus", "不好意思，要請您先退到等待線後面。")),
        when=negate(intro), mode="animated", completion=(set_flag("ch3_janus_intro_seen"),))
    source.add("ch3_t_c10_hint", "C10", (
        ("lamp", "他請妳等一下，還先跟妳說不好意思欸。"),
        ("lamp", "我上次去掛號，人家都是用吼的。")),
        when=all_of(intro, negate(disabled)))
    source.add("ch3_t_c10_revisit", "C10", (("label", "門禁已經斷電了，綠燈還亮著，閘門也開著。"),), when=disabled)
    # 戰鬥中的短句與首次敗北提示（戰鬥組在對應時機播放）。
    source.add("ch3_c11_bark_sorry", "C11", (("janus", "對不起，我再幫您查一次。"),), mode="radio")
    source.add("ch3_c11_bark_repeat", "C11", (("rin", "你不要再跟我道歉了。"),), mode="radio")
    source.add("ch3_c11_defeat_hint", "C11", (
        ("lamp", "我剛剛問芷姐，她說他以前叫號從來沒有叫錯過。"),
        ("lamp", "有人插隊的話，他就從一號重新叫，叫到大家都排好。")), mode="radio")

    # 扶椅是凜自己的動作（WorldPropAction 的 support）：說完「你先坐」，手扶住守門人的肩膀，他坐回櫃檯旁的凳子時手跟著下來。
    source.add("ch3_t_c12_aftercare", "C12", steps=[*beats(
        ("janus", "謝謝光臨，歡迎您再來。"),
        ("rin", "你先坐一下吧，門已經打開了。")),
        dict(do="world_action", id="janus_sit_support"), *beats(
        ("zhi", "老賈，你可以休息了。名牌我先幫你放在桌上。"),
        ("janus", "請問您有預約嗎？"),
        ("zhi", "有，她有預約。你坐著休息就好。"),
        ("zhi", "妳先去吧，電梯在那邊。他以前很厲害，每一個客人的名字都記得。"))],
        when=all_of(disabled, negate(aftercare)), mode="animated",
        completion=(set_flag("ch3_janus_aftercare_done"), set_flag("ch3_care_passage_open"), set_flag("m3_available"),
                    transaction("ch3.gate_disabled"), grant("ch3_gate_receipt")))
    ch3_meal_round.install_gatekeeper(source, DISPATCH, item)
    source.add("ch3_t_c12_revisit", "C12", (("janus", "您好，請問您有預約嗎？"), ("zhi", "有啦，她有預約。你先喝點水。")),
               when=aftercare, mode="animated")
    ch3_gate_hints.install(source, DISPATCH)
    ch3_lunchbox.install(source, DISPATCH, _opt)


# ---------------------------------------------------------------------------
# H1 貨架：M3 未署名的記錄（停機後可讀，可選）
# ---------------------------------------------------------------------------

def _memory(source: ProductionSource):
    source.add("ch3_t_m3_record", "M3", (
        ("label", "她講價的時候，手指都會在桌邊敲三下。我提醒過她，她說這樣才記得住數字。"),
        ("rin", "我講價的時候會敲桌子？")),
        when=all_of(flag("m3_available"), negate(flag("m3_seen"))), mode="animated", completion=(set_flag("m3_seen"),))
    source.add("ch3_t_m3_revisit", "M3", (("label", "那張沒署名的紙夾回貨架上了，紙角摺過。"),), when=flag("m3_seen"))


# ---------------------------------------------------------------------------
# S1 玻璃邊緣：C13 第一次陽光、C14 白傘遠景
# ---------------------------------------------------------------------------

def _glass_edge(source: ProductionSource):
    source.add("ch3_c13_arrive", "C13", (
        ("rin", "地板居然是熱的。"),
        ("lamp", "因為妳站在太陽下面啊。")),
        mode="bubbles", completion=(set_flag("ch3_sunlight_reached"),))
    paused = flag("ch3_sunlight_pause_seen")
    source.add("ch3_t_c13_pause", "C13", (
        ("rin", "你看，我有影子欸。"),
        ("lamp", "妳就多站一下啦，紙晚一點再交又沒關係。")),
        when=negate(paused), mode="animated", completion=(set_flag("ch3_sunlight_pause_seen"),))
    source.add("ch3_t_c13_revisit", "C13", (("rin", "我想再多站五分鐘。"),), when=paused)
    source.add("ch3_t_c14_view", "C14", (
        ("label", "遠遠看得到塔頂花園。一個白頭髮的老太太撐著白傘在顧盆栽，旁邊的椅子被葉子擋住。"),
        ("rin", "又沒有下雨，她幹嘛要撐傘？"),
        ("lamp", "應該是怕曬黑吧？上面的人好奇怪。對了，接待桌就在門裡面。")), mode="animated")


# ---------------------------------------------------------------------------
# S2 晴岸樣品房：C15 接待、C16 三扇窗與提案（SQ3-C1）、C17 細問
# ---------------------------------------------------------------------------

ROOMS = (
    ("morning", "A 晨窗", (
        ("rin", "他每天五點就起床了，坐在這裡曬太陽剛剛好。"),
        ("rin", "他吃完早餐，碗還可以放在窗臺上。"),
        ("lin", "八點到十點是最亮的時候。下午就不會有太陽了，很適合睡午覺。")),
     "A 晨窗已經量過了，早上最亮，下午就會陰下來。"),
    ("quiet", "B 靜窗", (
        ("rin", "好安靜。"),
        ("lin", "太陽不會直接照進來。有的客人很喜歡，也有客人說太安靜了，會睡不著。"),
        ("rin", "他耳朵很好，哪個水龍頭在滴水他都聽得出來。"),
        ("rin", "這裡太安靜了，他會坐不住，一直找東西來修。")),
     "B 靜窗量過了，太陽不會直接照進來，外面也比較安靜。"),
    ("late", "C 晚窗", (
        ("rin", "這間下午才有太陽，可是他下午都在睡覺。"),
        ("rin", "椅子要放進來一點，不然會照到眼睛。"),
        ("lin", "您父親……知道您今天來看房子嗎？"),
        ("rin", "知道啊，他叫我不要亂簽名。")),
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
        "furniture": [{"id": "window_chair", "kind": "seat", "rect": [523, 273, 40, 32], "plane": "actor", "back_x": 556}],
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
        dict(stage_actor("rin", "rin", 492, MORNING_FLOOR, facing=-1, scale=2.4), seat_sag=0.706),
        *beats(*lines[2:]),
        stage_move("rin", 547, MORNING_FLOOR, t=0.85, then="sit",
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
        ("lin", "不好意思，您的……頭髮都濕了。要不要我拿一條毛巾給您？"),
        ("rin", "不用了，我是來看房子的。"),
        ("lin", "好的，我姓林。這三間樣品房都可以進去看，椅子也可以坐，您慢慢參觀。"),
        ("rin", "真的可以坐嗎？"),
        ("rin", "啊，還有這一張，是要交給隔壁天穹的。")),
        when=negate(started), options=(
            _opt("post", "把異議回執放進公文格。", "ch3_t_c15_posted", "林小姐會蓋收件章，看房不用訂金。"),
            _opt("later", "先不交。", None, "之後可以再來。")))
    source.add("ch3_t_c15_posted", "C15", steps=[*showroom_stamp_staging.steps(), *beats(
        ("lin", "好的，我們下午會幫您送過去。您放心，這個跟看房子沒有關係，也不用先付訂金。"),
        ("rin", "三間都是四十八萬？那差別在哪裡？"),
        ("lin", "差別在窗戶。一間早上有太陽，一間下午有太陽，還有一間很安靜。")),
        stage_pose("rin", "idle"), stage_wait(0.5), *beats(
        ("lin", "您是自己住嗎？"),
        ("rin", "是要給我爸住的。我們店裡很暗，他看個單子都要拿到燈泡下面看。"))],
        mode="animated", completion=(set_flag("ch3_clearwater_tour_started"), grant("ch3_tour_card")))
    source.add("ch3_t_c15_hub", "C15", (("lin", "您看得怎麼樣？不用急，可以慢慢看。"),),
               when=all_of(started, negate(done)), options=(
                   _opt("propose", "挑一間，請她記下來。", "ch3_dispatch_proposal", "只是記下來，不簽約，也不扣錢。", when=any_measured),
                   _opt("ask", "問林小姐住不住這裡。", "ch3_t_c17_ask", "不急，想問再問。", when=negate(flag("ch3_lin_asked"))),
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
        ("rin", "那就先寫這間好了。"),
        ("lin", "好的，我幫您寫在卡片上。這個不是預訂，您想改隨時都可以改。")),
        mode="animated", completion=(set_flag("sq3_room_proposal_done"), transaction("ch3.sq3_room")))
    source.add("ch3_t_c16_repropose", "C16", (("label", "換一間也可以，她會改看房卡上的房名。"),),
               when=flag("sq3_room_proposal_done"),
               options=tuple(_opt(o.id, o.text, "ch3_t_c16_reproposed", "只換卡上的房名。", when=o.when, intent=o.intent) for o in choices)
               + (_opt("keep", "不改了。", None, "看房卡不變。"),))
    source.add("ch3_t_c16_reproposed", "C16", (("lin", "好的，已經幫您改好了。沒關係，大家都會改好幾次。"),), mode="animated")
    source.add("ch3_t_c16_none", "C16", (
        ("rin", "我選不出來。"),
        ("lin", "那您下次帶他一起來坐坐看吧。椅子我會幫您留在這個位子。")), mode="animated")

    source.add("ch3_t_c17_ask", "C17", (
        ("rin", "妳也住在這裡嗎？"),
        ("lin", "我？沒有、沒有，我也住港區，每天搭第一班貨梯來上班。這些椅子我一次都沒有坐過。"),
        ("rin", "現在又沒有別人，妳坐一下啊。"),
        ("lin", "不好意思，我真的不可以坐。窗邊那張坐起來很軟嗎？")),
        mode="animated", completion=(set_flag("ch3_lin_asked"),))
    source.add("ch3_t_c17_leave", "C17", (
        ("lin", "不好意思，您的回執已經送到候梯廊了，就放在取件格裡。您要回去的話，從那邊搭電梯也比較近。"),
        ("rin", "好，謝謝。那張椅子很軟。")),
        mode="animated", completion=(set_flag("ch3_clearwater_tour_done"),))
    source.add("ch3_t_c17_revisit", "C17", (("lin", "您的回執在候梯廊那邊。您還想再看一下房子的話，也可以慢慢看。"),), when=done,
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
        *say_(("rin", "老K？他怎麼會在這裡？")),
        stage_pose("rin", "listen"),
        _hear("lamp", "欸？他不是應該在顧店嗎？")],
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
        _hear("lamp", "我也不知道。她每次開會之前，都會先在手上寫字。")],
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
                *say_(("rin", "「他叫阿翰。」這種事要寫在手上才記得住嗎？"), ("rin", last_line))]
    source.add("ch3_t_c19_read_tape", "C19", steps=read_name("診所抽屜裡那卷錄音，也是阿翰的。"),
               when=all_of(flag("sq7_ahan_clip_heard"), negate(name_seen)), mode="animated",
               completion=(set_flag("sq7_ye_name_seen"), transaction("ch3.sq7_name")), next_scene="ch3_t_c19_choice")
    source.add("ch3_t_c19_read_new", "C19", steps=read_name("阿翰是誰啊？"),
               when=all_of(negate(flag("sq7_ahan_clip_heard")), negate(name_seen)), mode="animated",
               completion=(set_flag("sq7_ye_name_seen"), transaction("ch3.sq7_name")), next_scene="ch3_t_c19_choice")

    # C20 前半：條件與交付。室內兩句、凜的反應、室內兩句，最後一句推近再切回凜。
    source.add("ch3_t_c20_trade", "C20", steps=[
        *_shot("inside", "old_k", "ye", "rin", fade=0.25, rin_pose="listen"),
        _hear("old_k", "備份我早就已經給妳了，我今天不是要來再賣一次的。"),
        _hear("ye", "資料是你交給我們的，現在由天穹保管。這件事到現在都沒有變。"),
        *_shot("rin", "old_k", "ye", "rin", rin_pose="listen"),
        stage_wait(0.9),
        *_shot("inside", "old_k", "ye", "rin", rin_pose="listen"),
        _hear("old_k", "妳那時候答應我她會好好的。她這個月死了幾次，妳那邊都有紀錄，妳自己唸給我聽。"),
        _hear("ye", "樣本要活著，我們的研究才有意義。清理區的工作，我可以不要再派給她。她在街上會遇到什麼事，我沒有辦法保證。"),
        stage_cam(260, 250, 1.2, t=1.8, wait_for=False, feet=OFFICE_INSIDE),
        stage_wait(0.6),
        _hear("old_k", "她不知道備份是我給妳的。妳千萬不要跟她講。"),
        *_shot("rin", "old_k", "ye", "rin"),
        stage_wait(1.1)],
        when=all_of(seen, negate(half)), mode="animated", completion=(set_flag("ch3_trade_half_heard"),),
        next_scene="ch3_t_c20_middle")
    # 中段的選擇：情緒先給玩家表達（推門會被燈叫住，不懲罰）；退開後回等候臺從這裡接著聽。
    source.add("ch3_t_c20_middle", "C20", steps=[
        *_shot("rin", "old_k", "ye", "rin", fade=0.25),
        *say_(("rin", "我的備份……，是老K給他們的。"))],
        when=all_of(half, negate(listened)), options=(
            _opt("stay", "忍住，聽他們說完。", "ch3_t_c20_rest", "躲在等候臺，他們不會發現你。"),
            _opt("door", "伸手推門。", "ch3_t_c20_hold", "進去當面問他們。"),
            _opt("leave", "先退開，晚點再回來聽。", None, "之後回等候臺，從這裡接著聽。")))
    source.add("ch3_t_c20_hold", "C20", steps=[
        *_shot("rin", "old_k", "ye", "rin", fade=0.25),
        _hear("lamp", "凜，妳先等一下。妳現在進去的話，他就什麼都不會講了。"),
        stage_pose("rin", "listen"),
        *say_(("rin", "……我知道。"))],
        when=all_of(half, negate(listened)), mode="animated", next_scene="ch3_t_c20_rest")
    # C20 後半：協議與月報異議。葉提到異議時推近，老K說要回去時凜退開一步，最後停在凜身上。
    source.add("ch3_t_c20_rest", "C20", steps=[
        *_shot("inside", "old_k", "ye", "rin", fade=0.25, rin_pose="listen"),
        _hear("ye", "你開的條件，我們都有做到。她本人沒有同意過，這件事紀錄裡也有寫。"),
        _hear("old_k", "我知道啦。單子是我自己一個人簽的，我沒有讓她知道。"),
        *_shot("rin", "old_k", "ye", "rin", rin_pose="listen"),
        stage_wait(0.8),
        {"do": "branch", "requires_flag": "sq7_ye_name_seen",
         "steps": [stage_say("rin", "她剛剛說的樣本是在說我嗎？")], "else_steps": []},
        *_shot("inside", "old_k", "ye", "rin", rin_pose="listen"),
        _hear("ye", "那就照我們原本講好的。只要你不說，就不會有人告訴她。"),
        _hear("old_k", "妳們不要再叫她去那種會死人的地方了。算我……，算我求妳。"),
        _pan("ye", t=1.6, wait_for=False),
        stage_wait(0.4),
        _hear("ye", "剛剛有人送來一份月報的異議，內容寫得很仔細。是她寫的嗎？"),
        *_shot("rin", "old_k", "ye", "rin", rin_pose="listen"),
        stage_wait(0.7),
        _hear("old_k", "對，她寫字都是這樣，一筆一筆慢慢寫。她有來過這裡？"),
        dict(stage_move("old_k", OFFICE_K_LEAVING, OFFICE_INSIDE, t=0.7), wait=False),
        stage_move("rin", OFFICE_RIN_ASIDE, OFFICE_FLOOR, t=0.8),
        stage_face("rin", 1),
        stage_pose("rin", "idle"),
        _hear("ye", "才送來沒多久，她說不定還在樓上看房子。"),
        stage_face("old_k", -1),
        dict(stage_move("old_k", -60, OFFICE_INSIDE, t=3.0), wait=False),
        stage_wait(1.4)],
        when=all_of(half, negate(listened)), mode="animated", completion=(set_flag("ch3_trade_listened"),), next_scene="ch3_t_c20_react")
    source.add("ch3_t_c20_react", "C20", steps=[
        *_shot("rin", "ye", "rin", fade=0.25, rin_pose="aside"),
        *say_(("rin", "他今天早上還叫我把蛋吃掉。"),
              ("lamp", "凜，他沒有說他為什麼要這樣做。"),
              ("rin", "嗯。你有筆嗎？啊，我自己有帶。"))],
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
        ("lamp", "從這邊搭邊緣電梯，下去就是廣場了。妳還好嗎？"),
        ("rin", "那八個人的名冊，我有帶在身上吧？"),
        ("lamp", "有，妳有帶。我們先回去吃飯吧，他應該煮好了。")),
        mode="animated", completion=(set_flag("ch3_l2_route_announced"),))


# ---------------------------------------------------------------------------
# H1／H2 傍晚：C22 留飯與兩次問傘、C23 鷺的通訊
# ---------------------------------------------------------------------------

def _evening(source: ProductionSource):
    traded = flag("ch3_trade_overheard")
    supper = flag("ch3_home_supper_done")
    source.add("ch3_t_c22_door", "C22", steps=ch3_kitchen.supper_door((
        ("old_k", "回來啦？帶傘了嗎？"),
        ("rin", "我忘了帶，有淋到一點雨。"),
        ("rin", "你今天寫的字怎麼抖成這樣。"),
        ("old_k", "那是紙受潮了啦。快點過來坐，今天有煮魚喔。"),
        ("old_k", "上面……好玩嗎？"),
        ("rin", "地板居然是熱的。"),
        ("old_k", "這樣喔。然後呢？"),
        ("rin", "就這樣啊。我沒有亂簽名。"))),
        when=all_of(traded, negate(supper), negate(flag("ch3_umbrella_asked_twice"))), mode="animated",
        next_scene="ch3_dispatch_c22_room")
    source.add("ch3_t_c22_room_set", "C22", steps=ch3_kitchen.supper_seated((
        ("rin", "我有看到一間有太陽的，你下次要不要跟我去坐坐看？"),
        ("old_k", "等我有空再說啦。妳快吃，魚要趁熱吃。"))),
        when=negate(flag("room_choice", "unset")), mode="animated", next_scene="ch3_t_c22_second")
    source.add("ch3_t_c22_room_unset", "C22", steps=ch3_kitchen.supper_seated((
        ("rin", "有三間，我不知道要選哪一間。你下次要不要自己去看看？"),
        ("old_k", "等我有空再說啦。妳快吃，魚要趁熱吃。"))),
        when=flag("room_choice", "unset"), mode="animated", next_scene="ch3_t_c22_second")
    twice = flag("ch3_umbrella_asked_twice")
    source.add("ch3_t_c22_second", "C22", steps=ch3_kitchen.supper_second((
        ("old_k", "帶傘了嗎？"),
        ("rin", "……沒帶。"),
        ("rin", "你自己也快點吃啦。"),
        ("old_k", "好好好，我有在吃啦。妳等一下頭髮要擦乾喔。"))),
        when=negate(supper), mode="animated", completion=(set_flag("ch3_umbrella_asked_twice"),), next_scene="ch3_t_c22_note")
    source.add("ch3_t_c22_note", "C22", steps=ch3_kitchen.supper_note((("label", "那筆交易還夾在筆記裡。"),)),
               when=all_of(twice, negate(supper)), options=(
                   _opt("note", "先把那一頁收好。", "ch3_t_c22_done", "吃飯的時候不講這件事。"),
                   _opt("wait", "先吃飯，等一下再收。", None, "之後再找老K。")))
    # 餐桌上的盤子縮回正常大小以後，紙牌上的字要靠近才讀得到
    source.add("ch3_t_lunch_plate", "C22", (("label", "盤子旁邊立著一張紙牌：「今天的」。"), ("rin", "他以前不會寫這種牌子。")), mode="animated")
    source.add("ch3_t_c22_done", "C22", (("rin", "今天的飯很好吃。"),),
               mode="animated", completion=(set_flag("ch3_home_supper_done"),))
    source.add("ch3_t_c22_revisit", "C22", (("old_k", "碗放著就好，等一下我來洗。妳今天怎麼都不太講話啊。"),), when=supper)

    call = flag("ch3_egret_call_heard")
    agreed = flag("ch3_next_sunday_agreed")
    source.add("ch3_t_c23_quiet_day", "C23", (("label", "鷺今天不工作，傍晚才會打來。先回家吃飯。"),), when=negate(supper))
    source.add("ch3_t_c23_call", "C23", (
        ("egret", "小鬼，我今天放假，所以我只問妳一件事。那張表妳查到了嗎？"),
        ("rin", "查到了。一百個人裡面有十一個要人家照顧，可是他們只寫三個。"),
        ("rin", "剩下那八個人，他們寫成「轉存」。"),
        ("egret", "講什麼轉存，又不是在存錢。他們一定把那八個人記在另外一本帳上，我們去把那本找出來。"),
        ("rin", "那本帳在哪裡？")),
        when=all_of(supper, negate(call)), options=(
            _opt("tell", "跟鷺說老K把備份給了天穹。", "ch3_t_c23_tell", "把今天聽到的告訴她。"),
            _opt("report", "只講報表的事。", "ch3_t_c23_report", "老K的事先不說。"),
            _opt("later", "等一下再回鷺。", None, "之後可以再打給她。")))
    source.add("ch3_t_c23_tell", "C23", (
        ("rin", "鷺姐，我今天在上面看到老K。他把我的備份交給天穹的人了。"),
        ("rin", "他還叫他們不要跟我講。"),
        ("egret", "……妳先不要跟他吵架，他說什麼也先不要相信。等我回去，我陪妳一起去問他。")),
        mode="animated", completion=(set_flag("ch3_told_egret_trade"), set_flag("ch3_egret_call_heard")), next_scene="ch3_t_c23_invite")
    source.add("ch3_t_c23_report", "C23", (("egret", "妳聲音聽起來怪怪的。沒關係，等妳想講的時候再跟我講。"),),
               mode="animated", completion=(set_flag("ch3_egret_call_heard"),), next_scene="ch3_t_c23_invite")
    source.add("ch3_t_c23_invite", "C23", (
        ("egret", "下禮拜天妳來夾層找我，我在病房外面的櫃檯等妳。那三張紙也要記得帶來。"),
        ("rin", "妳禮拜天不是都有事嗎？"),
        ("egret", "我要看的人就在那裡。我也想帶妳去給她看看。")),
        when=all_of(call, negate(agreed)), options=(
            _opt("agree", "好，下禮拜天去病房找她。", "ch3_t_c23_agreed", "確認後本章結束。"),
            _opt("later", "先等等，晚點再回她。", None, "要答應的時候再打給她。")))
    source.add("ch3_t_c23_agreed", "C23", (
        ("rin", "那我要穿什麼？"),
        ("egret", "穿什麼都好，不要濕濕的就好。"),
        ("lamp", "下禮拜天，在病房外面的櫃檯。我幫妳記起來了。")),
        mode="animated", completion=(set_flag("ch3_next_sunday_agreed"), set_flag("ch3_shore_closed")))
    source.add("ch3_t_c23_revisit", "C23", (("label", "通訊器上記著：下禮拜天，夾層病房外面的櫃檯。"),), when=agreed)


# ---------------------------------------------------------------------------
# 任務（劇本第 5 節）
# ---------------------------------------------------------------------------

def _quests(source: ProductionSource):
    q = source.quests
    q.append(Quest("ch3_clinic", "main", "到夾層診所查月報十七", "帳房的原帳只寫了編號，月報十七的原表在夾層診所。", "拿到號碼Q17，可以看公開資料了。", "ch3_clinic_access", (
        QuestStep("跟老K吃完早飯再出門。", "ch3_departure_done", "old_k"),
        QuestStep("看廣場的貨梯控制箱。", "ch3_interlock_seen", "control_box"),
        QuestStep("到泵室上橋轉排水輪，把水排到低線。", "ch3_pump_low", "drain_wheel"),
        QuestStep("到泵室配電盤關掉泡水的線路，接通主線路。", "ch3_lift_powered", "branch_panel"),
        QuestStep("回控制箱把貨梯叫下來。", "ch3_freight_ready", "control_box"),
        QuestStep("到診所櫃檯，給芷姐看月報十七的編號。", "ch3_clinic_access", "zhi"))))
    q.append(ch3_meal_round.quest())
    q.append(Quest("ch3_gate", "main", "讓診所的門禁停下來", "證件沒有問題，可是舊的門禁工作架就是不放人過去。", "100信用點。", "ch3_janus_aftercare_done", (
        QuestStep("到門禁大廳掃夾層證。", "ch3_janus_intro_seen", "scanner_gate"),
        QuestStep("讓門禁工作架停下來，扶守門人回櫃檯坐。", "ch3_janus_aftercare_done", "gatekeeper")),
        visible_flags=("ch3_report_reconciled",)))
    q.append(Quest("ch3_petition", "main", "到晴岸展示層送異議", "風控接待在玻璃邊緣，展示層旁邊。", "", "ch3_petition_receipt_taken", (
        QuestStep("到晴岸接待桌，把異議交出去。", "ch3_clearwater_tour_started", "lin"),
        QuestStep("看一扇樣品房的窗，再跟林小姐說看完了。", "ch3_clearwater_tour_done", "lin"),
        QuestStep("到候梯迴廊的取件格拿回執。", "ch3_petition_receipt_taken", "petition_box")),
        visible_flags=("ch3_janus_aftercare_done",)))
    q.append(Quest("ch3_k_office", "main", "查清老K在辦公廊做什麼", "去拿回執的路上，看到老K走進葉的辦公室。", "", "ch3_trade_overheard", (
        QuestStep("在等候臺看葉在手背上寫什麼。", "ye_handwriting_seen", "bench"),
        QuestStep("聽完門裡的人講話，記進筆記。", "ch3_trade_overheard", "bench")),
        visible_flags=("ch3_k_at_office_seen",)))
    q.append(Quest("ch3_home", "main", "回家收好副本，跟鷺約下個禮拜天", "光看公開的月報，看不到整本帳。", "", "ch3_shore_closed", (
        QuestStep("回當舖廚房吃老K留的飯。", "ch3_home_supper_done", "old_k_kitchen"),
        QuestStep("在店裡接鷺的電話，約下個禮拜天。", "ch3_shore_closed", "shop_radio")),
        visible_flags=("ch3_trade_overheard",)))
    q.append(Quest("sq3_room_proposal", "side", "看樣品房的窗戶", "三間都是480,000，差在朝哪邊、幾點有太陽、吵不吵。", "20信用點。",
                   "sq3_room_proposal_done", (
                       QuestStep("量一扇窗，再跟林小姐說你想要哪一間。", "sq3_room_proposal_done", "lin"),),
                   visible_flags=("ch3_clearwater_tour_started",)))
    q.append(Quest("sq7_ahan_tape", "side", "借第三個抽屜的錄音", "寄存櫃裡有一卷錄音，是一個哥哥留給妹妹的。開頭那段誰都可以聽。", "20信用點。",
                   "sq7_ahan_recording_held", (
                       QuestStep("到寄存櫃聽開頭，登記借出。", "sq7_ahan_recording_held", "drawer"),),
                   visible_flags=("ch3_clinic_access",)))
    q.append(Quest("sq9_badge", "side", "找回護理員的識別證", "廣場等貨梯的早班護理員把識別證掉在泵室，沒有它進不了護理內門。", "40信用點。",
                   "sq9_badge_returned", (
                       QuestStep("到泵室上橋找識別證。", "sq9_badge_found", "lost_badge"),
                       QuestStep("把識別證還給廣場的護理員。", "sq9_badge_returned", "plaza_nurse")),
                   visible_flags=("sq9_badge_asked",)))
    q.append(Quest("sq7_ye_name", "side", "看清葉寫的名字", "葉講話以前，先在手背上寫了一行字。", "20信用點。", "sq7_ye_name_seen", (
        QuestStep("在等候臺看清楚手背上那一行。", "sq7_ye_name_seen", "bench"),),
        visible_flags=("ye_handwriting_seen",)))


def build_source() -> ProductionSource:
    source = ProductionSource()
    source.speakers = dict(SPEAKERS)
    # 前章的結果只讀不重置；本章的初值只對新輪。room_choice 是可逆的提案值，unset 代表沒有提案。
    source.flag_defaults = {"room_choice": "unset", "ch3_janus_disabled": False,
                            "ch3_janus_device_stability": 100, "ch3_janus_shield_misses": 0,
                            "ch3_janus_comm_broken": False, "ch3_janus_lost_once": False,
                            # 夾層儲物間的櫃子拉開了（關卡的 channel_done_flags 寫入）。
                            "ch3_mezz_storeroom_open": False,
                            **ch3_meal_round.DEFAULTS, **ch3_gate_hints.FLAG_DEFAULTS,
                            **ch3_lunchbox.FLAG_DEFAULTS}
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
