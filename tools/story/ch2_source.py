"""第二章「鷺」的作者來源（ST-19）：劇本 design/13-story-v2/SCRIPT_CH02.md 的 S01～S22 落成段落、選擇、結果與任務。

台詞照劇本；劇本描述的動作（遞毛巾、偏傘、洗碗）由演出與擺設表現，不寫成台詞。
新動詞一律用既有的選擇演出：修收音機是三個接點與一次調頻、對帳是依序選欄位、客人簿是問聽記與回答；選錯有一句完整的提示，再選一次，不扣東西。
轉譯與寫檔：python3 tools/story/build_ch2_story.py
"""
from __future__ import annotations

import sys
from dataclasses import dataclass, replace
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

from ch1_closure import (Option, ProductionSource, Quest, QuestStep, all_of, any_of, beats, flag, grant, item,  # noqa: E402
                         negate, receipt, say, set_flag, transaction, transfer)
from build_ch1_story import actor as stage_actor, stage as stage_scene  # noqa: E402
from chapter_compiler import route_back_to_choices  # noqa: E402
import towel_staging  # noqa: E402
import guest_ticket_staging  # noqa: E402
import guest_letter_staging  # noqa: E402
import guest_soup_staging  # noqa: E402
import guest_closing_staging  # noqa: E402
import rent_window_staging  # noqa: E402
import medic_transport_staging  # noqa: E402
import booth_return_staging  # noqa: E402
import market_pass_staging  # noqa: E402
import roof_watcher_staging  # noqa: E402
import roof_tea_staging  # noqa: E402
from ch2_stages import BOOTH, COLLECTION, LEDGER, LEDGER_DISPUTE, RENT_WINDOW, MEDIC_LEDGER, MARKET_PASS, Cast, Stage  # noqa: E402
from ch2_stages import LEDGER_CONTROLS, LEDGER_XIAOWEI, ledger_xiaowei_actor  # noqa: E402
from ch2_stages import COLLECTION_BEHIND, COLLECTION_CLERK_X, COLLECTION_RECEIPT_STAMP  # noqa: E402
import ledger_dispute_staging  # noqa: E402

# 屋頂使用原場景與原茶座。早晚共用同樣的站位與比例。
# 兩人站在茶座兩側、面向對方（0.40W 與 0.60W）；接續的段落沿用同一個舞台與站位，只用很短的淡入。
ROOF_STAGE = roof_tea_staging.STAGE
ROOF_FLOOR = 262
ROOF_SCALE = 2.2
ROOF_EGRET_SAG = 0.484  # tools/seat_contact_scan --solve：臀部落在右邊凳子的座面 y=231.6


def _roof_cast(fade: float = 1.0, *, cup_shifted: bool = False, morning: bool = False) -> list[dict]:
    stage = stage_scene(roof_tea_staging.MORNING_STAGE if morning else ROOF_STAGE, x=320, y=212, zoom=1.0, fade_in=fade)
    if cup_shifted:
        stage["props"] = roof_tea_staging.briefing_props()
    return [stage,
            # 鷺坐在茶桌右邊的凳子上（roof_right_stool）；seat_sag 由 tools/seat_contact_scan --solve 量出。
            stage_actor("egret", "egret", roof_tea_staging.EGRET_SEAT_X, ROOF_FLOOR, facing=-1, scale=ROOF_SCALE, speaker="egret", pose="sit",
                        pose_reason="鷺坐在天台茶桌旁的凳子上泡茶。", pose_support="臀部在右邊凳子的座面，兩腳踩在屋頂 y262。",
                        seat_sag=ROOF_EGRET_SAG),
            stage_actor("rin", "rin", 268, ROOF_FLOOR, facing=1, scale=ROOF_SCALE, speaker="rin")]


def _on_roof(lines: tuple, opening: bool = False) -> list[dict]:
    """屋頂舞台上的一段對話：開場淡入，接續的段落沿用站位、極短淡入。"""
    return _roof_cast(1.0 if opening else 0.25) + beats(*lines)

CHAPTER = {
    "id": "ch2_heron", "title": "第二章　鷺", "subtitle": "沉港市・霓虹市集",
    "end_title": "第二章　鷺　完",
    "teaser": "阿勇也只是照表收錢。寫那張表的人，在上面。",
    "release_note": "進度已保存。",
}

SPEAKERS = {
    "rin": {"name": "凜", "color": "#ff3fa4", "portrait": "res://art/portraits/rin.png"},
    "old_k": {"name": "老K", "color": "#ffd23f", "portrait": "res://art/portraits/old_k.png"},
    "egret": {"name": "鷺", "color": "#b8c4d6", "portrait": "res://art/portraits/egret.png"},
    "lamp": {"name": "燈", "color": "#8fe39a", "portrait": "res://art/portraits/lamp.png"},
    "ali": {"name": "阿梨", "color": "#f2b8c6", "portrait": "res://art/portraits/ali.png"},
    "vig": {"name": "利息", "color": "#e0a050", "portrait": "res://art/portraits/vig.png"},
    "yong": {"name": "阿勇", "color": "#d46a4a", "portrait": "res://art/portraits/yong.png"},
    "xiaowei": {"name": "小薇", "color": "#f4e07a", "portrait": "res://art/portraits/xiaowei.png"},
    "banyan": {"name": "榕伯", "color": "#9fc28a", "portrait": "res://art/portraits/banyan.png"},
    "ye": {"name": "葉", "color": "#c8d8f0", "portrait": "res://art/portraits/ye.png", "formal": True},
    "patroller": {"name": "巡帳員", "color": "#c0a080", "portrait": "res://art/portraits/ch2_patroller.png"},
    "collector_caller": {"name": "聯絡員", "color": "#e0a050", "portrait": "res://art/portraits/system.png"},
    "window_clerk": {"name": "窗口職員", "color": "#a0b0c0", "portrait": "res://art/portraits/ch2_window_clerk.png", "formal": True},
    "hawker": {"name": "小販", "color": "#c8b090", "portrait": "res://art/portraits/ch2_hawker.png"},
    "medic": {"name": "救護員", "color": "#a8d0c8", "portrait": "res://art/portraits/ch2_medic.png"},
    "broadcast": {"name": "陌生廣播", "color": "#c8c0e8", "portrait": "res://art/portraits/system.png", "formal": True},
    "weather": {"name": "氣象臺", "color": "#9ad7ff", "portrait": "res://art/portraits/system.png", "formal": True},
    "shen": {"name": "沈望", "color": "#e8e0d0", "portrait": "res://art/portraits/ch2_shen.png", "formal": True},
    "terminal": {"name": "委託終端", "color": "#9ad7ff", "portrait": "res://art/portraits/system.png", "formal": True},
    "label": {"name": "說明", "color": "#ded5b0", "portrait": "res://art/portraits/system.png", "formal": True},
    "voice": {"name": "錄音", "color": "#c8c0e8", "portrait": "res://art/portraits/system.png", "formal": True},
    "zheng": {"name": "鄭先生", "color": "#b0b8c8", "portrait": "res://art/portraits/guest_zheng.png"},
    "chen": {"name": "陳女士", "color": "#c8b8b0", "portrait": "res://art/portraits/guest_chen.png"},
    "hong": {"name": "洪先生", "color": "#b0c8b8", "portrait": "res://art/portraits/guest_hong.png"},
    # 第一章市集口的兩位街坊，第二章早上又在港區街道遇到（ST-60）。
    "dock_worker": {"name": "夜班工人", "color": "#c8b090", "portrait": "res://art/portraits/night_worker.png"},
    "flyer": {"name": "發傳單的人", "color": "#c9b8e0", "portrait": "res://art/portraits/resident.png"},
}

# 劇本第 5 節的金額（NE-231 可以調整資源檔的數字；這裡只引用交易）。
TRANSACTIONS = {
    "ch1.commission.settled": ("ch1_commission_settled", 720),        # 第一章的委託，次晨在本章結算
    "ch2.market_advance": ("ch2_market_advance", -40),               # S06 代墊四十
    "ch2.yong_subdued": ("ch2_yong_subdued", 120),                   # S12 制伏阿勇
    "ch2.audit_settled": ("ch2_audit_settled", 250),                 # S15 查核報酬
    "ch2.sq1_need": ("ch2_sq1_need", 20),                            # S06／S16 問出阿梨的需要
    "ch2.sq1_soup": ("ch2_sq1_soup", 40),                            # S07 洗碗試湯
    "ch2.sq1_ledger": ("ch2_sq1_ledger", 40),                        # S16 把錯帳交她決定
    "ch2.guest_zheng": ("ch2_guest_zheng", 20),
    "ch2.guest_chen": ("ch2_guest_chen", 20),
    "ch2.guest_hong": ("ch2_guest_hong", 20),
    "ch2.guest_book": ("ch2_guest_book", 40),                        # S21 收本（客人簿完成）
    "ch2.sq2_sunday": ("ch2_sq2_sunday", 20),                        # S04
    "ch2.sq4_radio": ("ch2_sq4_radio", 20),                          # S02
    "ch2.sq8_soup": ("ch2_sq8_soup", 40),                            # ST-65 替排隊的人把熱湯送到復原館
}

DOCUMENTS = {
    "ch2_check_card": {
        "name": "市場查核證", "icon": "doc_stub", "description": "鷺給的查核證，可以進市集的公眾攤道。",
        "body": "拿著這張證，可以進市集的公眾攤道查市場修繕代收批號M17。後面的帳房和貨道不能進。這張證不能拿來付錢，也不能免除任何費用。"},
    "ch2_evidence_contract": {
        "name": "租攤合約副本", "icon": "doc_notice", "description": "租攤窗口給的合約副本：押金本金200，本期利息20。",
        "source_actor": "ch2_rent_window",
        "body": "市場修繕代收批號M17。攤位押金本金200信用點，本期利息20信用點。申請核准前不收續租款。蓋章：暫未核准。"},
    "ch2_evidence_receipt": {
        "name": "代收收據副本", "icon": "doc_stub", "description": "代收處印的收據副本：已經付了120，這一期還要付100。",
        "source_actor": "ch2_vig",
        "body": "市場修繕代收／批號M17／本金200／本期利息20／已付120／本期應付100。蓋章日期清楚。若當天代墊，另有一行「今日代墊40，待查核抵扣」。"},
    "ch2_evidence_collection": {
        "name": "代收簿副本", "icon": "doc_log", "description": "裝卸間代收簿的副本：同一批還寫著要收120。",
        "source_actor": "ch2_collection_book",
        "body": "批號M17／已收120，本金100、利息20／送北棟二樓／還要收120。照合約和收據算，應該只剩100。"},
    "ch2_original_ledger": {
        "name": "公開原帳副本", "icon": "doc_log", "description": "帳櫃裡的原帳：還要收100。代收簿多寫的20不知道哪來的。",
        "body": "批號M17：還要收100，代收簿多加20。收費標準請看夾層診所月報17。"},
    "ch2_ali_page": {
        "name": "阿梨那一頁帳的副本", "icon": "doc_notice", "description": "帳櫃裡阿梨那一頁的副本。本金兩百她認，錯加的六十她不認。",
        "body": "阿梨開攤借了600，還了400，還欠200。這一期的利息60已經付了，帳上又多加了一次，變成還要付260。今天市場代墊的40另外記，還沒算進來。"},
    "ch2_clinic_index": {
        "name": "診所報表索引", "icon": "doc_log", "description": "港區代收批號M17，對到夾層診所的月報17。這裡只有編號，沒有原表。",
        "body": "診所報表索引：港區代收批號M17→夾層診所月報17。夾層在港區和日照區中間，搭廣場的貨梯就到診所。原始月報要到診所現場申請才看得到。"},
    "ch2_radio_clip": {
        "name": "陌生廣播的片段", "icon": "recording", "description": "收音機錄下的一段尋人廣播：念了三個名字，還提到一頂帽子。",
        "body": "陌生廣播：今晚先念三個還在等回覆的名字。陳海生、周美蘭、林兆安，你們的家人來過。名字念錯了請告訴我。我還留著一頂帽子，如果有人認得帽沿的補線，請到港區電臺留言。"},
}

# 任務步驟的真實格位（人物或物件站的那一格；區域 id 對應 data/levels/ch2_<區域>.tres）。
QUEST_LOCATIONS = {
    "old_k": ("pawnshop", 50, 19), "radio": ("pawnshop", 61, 19), "egret": ("rooftop", 40, 17), "patroller": ("market_gate", 18, 35),
    "vig": ("market", 30, 35), "ali_market": ("market", 25, 35), "rent_window": ("market", 53, 35), "ali_home": ("ali_home", 32, 19),
    "collection_book": ("loading", 112, 35), "reconcile": ("loading", 128, 35), "ledger_door": ("ledger_front", 46, 19),
    "cabinet": ("ledger_office", 54, 19), "egret_booth": ("market_gate", 96, 35), "terminal": ("lounge_front", 16, 19),
    "ali_lounge": ("lounge_front", 33, 19), "guest_entry": ("lounge_front", 44, 19),
    "street_flyer": ("harbor_street", 55, 35), "soup_cubby": ("lounge_front", 24, 19),
}


def _documents_and_transactions(source: ProductionSource):
    source.documents = dict(DOCUMENTS)
    for canonical, (filename, _amount) in TRANSACTIONS.items():
        source.transactions[canonical] = {"resource": f"res://data/story_transactions/{filename}.tres", "caller": "chapter2"}
    source.transactions["ch2.market_advance"]["on_failure"] = {"insufficient_credits": "ch2_t_s06_short"}


def _opt(ident, text, target, explanation, **kw):
    return Option(ident, text, target, explanation, **kw)


# ---------------------------------------------------------------------------
# H1 當舖：S01 次晨結算、S02 收音機
# ---------------------------------------------------------------------------

def _morning(source: ProductionSource):
    settled = receipt("ch1.commission.settled")
    stayed = flag("knows_ali_address")
    source.add("ch2_s01_morning", "S01", (("old_k", "妳醒啦？先去把頭髮擦乾，妳看水滴得到處都是喔。"),), mode="bubbles")
    source.add("ch2_t_s01_settle", "S01", (
        ("old_k", "原本那個壺底都燒黑了，我換了一個新的喔。"),
        ("rin", "是誰燒黑的？"),
        ("egret", "小鬼，天穹那邊說東西沒問題，這裡是八百。"),
        ("old_k", "照老規矩，我拿八十，妳拿七百二。")),
        when=negate(settled), options=(
            _opt("settle", "對過帳，把這筆結掉。", "ch2_t_s01_settled", "報酬800，老K抽80，你拿720。"),
            _opt("later", "等一下再對帳。", None, "先不結，之後再找老K。")))
    source.add("ch2_t_s01_settled", "S01", (
        ("rin", "抽一成就有保單，算很便宜了。"),
        ("old_k", "……先吃早餐啦。"),
        ("rin", "你那本帳本借我看一下。"),
        ("old_k", "客人的東西，不能看啦。"),
        ("egret", "昨天那筆市場修繕費還是找不到付款的單子，天穹要我們去市集對帳。這次用問的就好，不要開槍。"),
        ("rin", "去對帳可以拿多少錢？"),
        ("old_k", "錢多少都沒關係，問完就趕快回來喔。"),
        ("rin", "飯先留著，我等一下回來吃。")),
        when=negate(settled), completion=(transaction("ch1.commission.settled"), set_flag("ch2_morning_settled")),
        next_scene="ch2_t_s01_reaction")
    # 選擇反應：依第一章宵夜的實際結果挑一版。
    source.add("ch2_t_s01_reaction", "S01", (("old_k", "妳昨天在外面吃過麵了喔？那粥也要喝一點。"), ("rin", "你怎麼知道？")),
               when=all_of(stayed), mode="animated")
    source.segments["ch2_t_s01_settled"] = source.segments["ch2_t_s01_settled"]
    source.add("ch2_t_s01_reaction_left", "S01", (("old_k", "人家請妳吃麵妳不吃，回來又來翻我的鍋子。"), ("rin", "我只是聞一下。")),
               when=negate(stayed), mode="animated")
    source.add("ch2_t_s01_revisit", "S01", (("old_k", "她在樓上泡茶了，快上去。"),), when=settled)
    # 早上的櫃台（NE-562）：第一次接櫃台前老K交代規矩；收了號碼磨過的相機，老K回來會說一句。
    source.add("ch2_t_counter_handoff", "S01", (
        ("old_k", "我上去收一下衣服，妳幫我顧櫃台喔。"),
        ("old_k", "票對不起來的就不要收。東西哪來的講不清楚，也不要收。"),
        ("rin", "那對得起來的呢？"),
        ("old_k", "那就借錢給他啊。")), mode="bubbles")
    source.add("ch2_t_counter_camera", "S01", (("old_k", "妳摸摸看這邊，號碼被人磨掉了。失竊名單上就有這一台喔。"),),
               when=flag("appraisal_camera", "taken"), mode="bubbles")

    # S02 收音機：三個接點、一次調頻、聽完廣播、選擇儲存或關掉。
    repaired = flag("ch2_radio_repaired")
    source.add("ch2_t_s02_intro", "S02", (
        ("rin", "明明有電啊，怎麼都沒有聲音？"),
        ("old_k", "它以前摔過，裡面的線鬆掉了。零件盒裡有接頭，妳不要用敲的喔。")),
        when=negate(repaired), next_scene="ch2_t_s02_power", mode="animated")
    static_cue = dict(do="sfx", id="ch2_radio_static", volume=0.0, jitter=0.0)
    wiring = (("power", "電源線", "標著電源的孔", "ch2_t_s02_antenna", "三條線都鬆了，先接電源線。找標著電源的孔。"),
              ("antenna", "天線", "標著天線的孔", "ch2_t_s02_speaker", "還有兩條線鬆著，再來接天線。找標著天線的孔。"),
              ("speaker", "喇叭線", "標著音源的孔", "ch2_t_s02_tune", "只剩喇叭線了，找標著音源的孔。"))
    holes = (("power", "接到標著電源的孔。"), ("antenna", "接到標著天線的孔。"), ("speaker", "接到標著音源的孔。"))
    for wire, name, right, next_id, ask in wiring:
        options = []
        for hole, text in holes:
            target = next_id if hole == wire else f"ch2_t_s02_{wire}_wrong"
            options.append(_opt(hole, text, target, f"把{name}{text[:-1]}。"))
        options.append(_opt("leave", "先把收音機放著。", None, "不修也能出門，之後可以再來。"))
        source.add(f"ch2_t_s02_{wire}", "S02", (("label", ask),),
                   when=negate(repaired), options=tuple(options))
        source.add(f"ch2_t_s02_{wire}_wrong", "S02", steps=[static_cue, *beats(
            ("label", f"喇叭只有雜訊，接錯孔了。{name}要接{right}。"))],
                   mode="animated", next_scene=f"ch2_t_s02_{wire}")
    source.add("ch2_t_s02_tune", "S02", (("lamp", "妳把指針轉到兩條線中間。對，再慢一點。"),), when=negate(repaired), options=(
        _opt("middle", "把指針轉到兩條刻線中間。", "ch2_t_s02_broadcast", "停在聲音最清楚的地方。"),
        _opt("edge", "把指針轉到刻線外面。", "ch2_t_s02_tune_wrong", "刻線外只有雜訊。")))
    source.add("ch2_t_s02_tune_wrong", "S02", steps=[dict(do="world_action", id="radio_tune_noise"), static_cue, *beats(
        ("label", "刻線外面只有雜訊，把指針轉回兩條刻線中間。"))],
               mode="animated", next_scene="ch2_t_s02_tune")
    source.add("ch2_t_s02_broadcast", "S02", steps=[dict(do="world_action", id="radio_tune_clear"), *beats(
        ("weather", "港區午後降雨持續，市場低窪通道請改走上層雨棚。"),
        ("broadcast", "今晚先念三個人的名字。陳海生、周美蘭、林兆安，你們的家人有來找過你們。"),
        ("broadcast", "如果名字念錯了，請告訴我，我會重新念。"),
        ("broadcast", "名單上面只寫編號，這些名字是我一個一個去問來的。"),
        ("broadcast", "我這裡還有一頂帽子，帽沿有補過。如果有人認得，請到港區電臺跟我說一聲。"),
        ("rin", "連帽子也要幫它找主人啊。"),
        ("old_k", "帽子還比人好認啦。"))],
        when=negate(repaired), options=(
            _opt("save", "把這段廣播存下來。", "ch2_t_s02_saved", "收音機修好了，這段會記進筆記。"),
            _opt("off", "先關掉收音機。", "ch2_t_s02_off", "收音機修好了，之後可以回來重聽。"),
            _opt("leave", "先離開工作檯。", None, "這次不算修好，之後可以再來。")))
    done = (set_flag("ch2_radio_repaired"), set_flag("sq4_broadcast_heard"), transaction("ch2.sq4_radio"))
    source.add("ch2_t_s02_saved", "S02", (("rin", "帽沿有補過……認得的話要去找港區電臺。"),), mode="animated",
               when=negate(repaired), completion=done + (set_flag("sq4_clip_saved"), grant("ch2_radio_clip")))
    source.add("ch2_t_s02_off", "S02", (("rin", "陳海生、周美蘭……還有一個誰？"),), mode="animated",
               when=negate(repaired), completion=done)
    source.add("ch2_t_s02_relisten", "S02", (
        ("broadcast", "今晚先念三個人的名字。陳海生、周美蘭、林兆安，你們的家人有來找過你們。"),
        ("broadcast", "我這裡還有一頂帽子，帽沿有補過。如果有人認得，請到港區電臺跟我說一聲。")),
        when=all_of(repaired, negate(flag("sq4_clip_saved"))), options=(
            _opt("save", "這次把廣播存下來。", "ch2_t_s02_save_late", "這段會記進筆記，沒有另外的獎勵。"),
            _opt("off", "聽完就好。", None, "收音機留在工作檯，之後還能再聽。")))
    source.add("ch2_t_s02_save_late", "S02", (("rin", "他還在念。……林兆安，對，就是這個名字。"),), mode="animated",
               when=negate(flag("sq4_clip_saved")), completion=(set_flag("sq4_clip_saved"), grant("ch2_radio_clip")))
    source.add("ch2_t_s02_revisit", "S02", (("label", "收音機修好了，廣播也存在筆記裡了。"),),
               when=all_of(repaired, flag("sq4_clip_saved")))


# ---------------------------------------------------------------------------
# H7 屋頂：S03 簡報、S04 週日（可選）、S22 章末
# ---------------------------------------------------------------------------

def _rooftop(source: ProductionSource):
    brief = flag("ch2_brief_done")
    source.add("ch2_t_s03_tea", "S03", steps=_roof_cast(morning=True) + roof_tea_staging.slide_cup() + beats(
        ("egret", "小鬼，妳坐裡面那張，只有那張椅子還沒弄濕。"),
        ("rin", "椅腳都泡到腫起來了。"),
        ("rin", "妳那邊一直在漏水，傘骨斷掉了啦。"),
        ("egret", "沒關係啦，反正我都已經濕一半了。"),
        ("rin", "換我來撐傘。"),
        ("egret", "妳那麼矮，換妳撐我不就要蹲著？喝妳的茶啦。")),
        when=negate(brief), next_scene="ch2_t_s03_brief", mode="animated")
    source.add("ch2_t_s03_brief", "S03", steps=_roof_cast(0.25, cup_shifted=True, morning=True) + roof_tea_staging.show_check_card() + beats(
        ("egret", "這張查核證給妳，進市集要用。後面的帳房妳還進不去，那是阿勇的地方，這一帶的收帳人都聽他的。"),
        ("egret", "那筆錢有批號，就是沒有收據。妳去幫我把那天的租攤合約跟收款存根找出來。"),
        ("rin", "他們會肯給我看嗎？"),
        ("egret", "當然不肯，所以才叫妳去啊。天穹只想知道是誰多收了錢，付錢的是誰，他們連問都沒問。"))
        + roof_tea_staging.pass_check_card() + beats(
        ("rin", "查到就有錢可以拿？"),
        ("egret", "帳要對得起來才有錢。妳把人打倒了，收據也不會自己跑出來。")),
        when=negate(brief), next_scene="ch2_t_s03_rain", mode="animated")
    source.add("ch2_t_s03_rain", "S03", steps=_roof_cast(0.25, cup_shifted=True, morning=True) + beats(
        ("egret", "妳仔細聽，雨會先打到屋頂，再打到雨棚。聲音悶悶的那邊就是積水了。"),
        ("rin", "妳一直坐在這裡，就是在聽這個？"),
        ("egret", "哪有，是老頭子不准我在店裡喝酒。")),
        when=negate(brief), completion=(set_flag("ch2_brief_done"), grant("ch2_check_card")), mode="animated")
    # 簡報後的話題：週日（SQ2）、重擊的練法、再聽一次查帳的重點。
    sunday_asked_ch1 = flag("asked_egret_sunday")
    source.add("ch2_t_egret_hub", "S03", (("egret", "妳還有什麼想問的？等我喝完茶就不講了。"),),
               when=all_of(brief, negate(flag("ch2_audit_submitted"))), options=(
                   _opt("sunday", "問她禮拜天都去哪。", "ch2_dispatch_sunday", "想問再問，不影響主線。", when=negate(flag("sq2_sunday_heard"))),
                   _opt("heavy", "問重擊怎麼打。", "ch2_t_s03_heavy", "鷺會告訴你在哪裡試重擊。"),
                   _opt("brief", "再問一次要找什麼。", "ch2_t_s03_brief_again", "再聽一次要找哪三張紙。"),
                   _opt("leave", "先這樣，我去市集。", None, "結束對話，之後可以再來。")))
    source.add("ch2_t_s03_heavy", "S03", (("egret", "樓梯旁邊有靶，妳去砍幾刀看看。連續砍不要停，最後那一刀會最重。"),), mode="animated", next_scene="ch2_t_egret_hub")
    source.add("ch2_t_s03_brief_again", "S03", (
        ("egret", "妳又忘了啊？收據去代收處拿，合約去租攤窗口拿，代收簿放在裝卸間。總共三樣，這次要記好。"),),
        mode="animated", next_scene="ch2_t_egret_hub")
    source.add("ch2_t_s04_asked", "S04", (
        ("rin", "妳昨天晚上是去看誰？"),
        ("egret", "去看一個脾氣很好的人。"),
        ("rin", "妳是欠她錢嗎？"),
        ("egret", "我欠她的可多了。以前我生氣亂摔東西，她都不罵我，還去倒水給我喝。現在換我去陪她，讓她嫌我吵。"),
        ("rin", "她是誰？"),
        ("egret", "……茶都要涼了，快喝。"),
        ("rin", "妳每次不想講，就叫我喝茶。")),
        when=sunday_asked_ch1, completion=(set_flag("sq2_sunday_heard"), transaction("ch2.sq2_sunday")), mode="animated", next_scene="ch2_t_egret_hub")
    source.add("ch2_t_s04_new", "S04", (
        ("rin", "妳每個禮拜天都不接工作，都在幹嘛？"),
        ("egret", "去看一個脾氣很好的人。"),
        ("rin", "妳是欠她錢嗎？"),
        ("egret", "我欠她的可多了。以前我生氣亂摔東西，她都不罵我，還去倒水給我喝。現在換我去陪她，讓她嫌我吵。"),
        ("rin", "她是誰？"),
        ("egret", "……茶都要涼了，快喝。"),
        ("rin", "妳每次不想講，就叫我喝茶。")),
        when=negate(sunday_asked_ch1), completion=(set_flag("sq2_sunday_heard"), transaction("ch2.sq2_sunday")), mode="animated", next_scene="ch2_t_egret_hub")

    # S22 章末：兩只茶杯、索引、週日、灰衣人、通路接上。
    ready = all_of(flag("ch2_audit_submitted"), flag("ch2_egret_returned"))
    source.add("ch2_t_s22_tea", "S22", steps=_on_roof((
        ("egret", "快喝啊，哪天我不在了，就沒有人泡給妳喝了。"),
        ("rin", "阿勇的櫃子被我們弄壞了，妳賠得起嗎？"),
        ("egret", "賠什麼賠，叫天穹去付啊。"),
        ("rin", "阿勇說他也是照上面給的表在收錢。他說那張表在夾層的診所。"),
        ("egret", "從夾層再上去就是晴岸了欸。妳是真的要去查表，還是想去看房子？")), opening=True),
        when=all_of(ready, negate(flag("ch2_heron_closed"))), options=(
            _opt("go", "明天去夾層診所看原本那張表。", "ch2_t_s22_decided", "明天就去夾層，今晚先到這裡。"),
            _opt("wait", "先把茶喝完再說。", None, "想好了再來找她。")))
    source.add("ch2_t_s22_decided", "S22", steps=_on_roof((
        ("rin", "去查表啦。……順便看一下房子。"),
        ("egret", "明天不要找我，明天是禮拜天。")), opening=False),
        when=all_of(ready, negate(flag("ch2_heron_closed"))), mode="animated", next_scene="ch2_dispatch_s22_sunday")
    source.add("ch2_t_s22_sunday_known", "S22", steps=_on_roof((
        ("rin", "我知道，妳要去讓人家嫌妳吵。"),
        ("egret", "……原來妳有在聽我講話嘛。")), opening=False),
        when=flag("sq2_sunday_heard"), mode="animated", next_scene="ch2_t_s22_greycoat")
    source.add("ch2_t_s22_sunday_unknown", "S22", steps=_on_roof((
        ("rin", "禮拜天妳到底都去哪？"),
        ("egret", "去看一個人啦。喝妳的茶。")), opening=False),
        when=negate(flag("sq2_sunday_heard")), mode="animated", next_scene="ch2_t_s22_greycoat")
    watcher_lines = beats(
        ("rin", "對面屋頂有個人一直在看我們。"),
        ("egret", "我知道，他從下午就站在那裡了。妳不要用手指人家。"),
        ("lamp", "市場後門打開了，妳可以直接走回當舖。上面那條路還沒修好，明天要從廣場過去。"))
    closing_lines = beats(
        ("rin", "我先回去了，不然老K會一直熱飯等我。"),
        ("egret", "喂，妳的茶還沒喝完欸。"))
    reframe = dict(do="camera", pos=[320, 220], zoom=1.08, time=0.55, wait=True)
    source.add("ch2_t_s22_greycoat", "S22", steps=(
        _roof_cast(0.25) + watcher_lines[:1] + roof_watcher_staging.reveal_and_retreat()
        + _roof_cast(0.25) + watcher_lines[1:] + [reframe] + closing_lines + roof_tea_staging.drink_and_set_down()),
        mode="animated", completion=(set_flag("ch2_heron_closed"), set_flag("harbor_walk_ready")))
    source.add("ch2_t_s22_revisit", "S22", (("egret", "明天不要找我，明天是禮拜天。"),), when=flag("ch2_heron_closed"))


# ---------------------------------------------------------------------------
# H12a 市集入口：S05
# ---------------------------------------------------------------------------

def _gate(source: ProductionSource):
    source.add("ch2_t_s05_gate", "S05", (
        ("patroller", "妳是來查核的？那妳走雨棚下面，後面的貨道不准進去。"),
        ("rin", "代收處在哪？"),
        ("lamp", "往裡面走就會看到了。欸，妳不要想從那個柵門鑽過去，我知道妳在看。")),
        when=all_of(flag("ch2_brief_done"), negate(flag("ch2_gate_checked"))), completion=(set_flag("ch2_gate_checked"),))
    source.add("ch2_t_s05_no_card", "S05", (("patroller", "沒有查核證不能進去。誰叫妳來的，妳就回去跟他要。"),),
               when=negate(flag("ch2_brief_done")))
    source.add("ch2_t_s05_revisit", "S05", (("patroller", "妳走有攤子的這邊就好，貨道還是不准進去。"),), when=flag("ch2_gate_checked"))
    # 不被記名（NE-583）：聯絡員講完一通電話就記一筆，帳房門口照筆數多幾個人。
    source.add("ch2_b_caller_seen", "S05", (("rin", "那個人拿著電話，看到誰就跟帳房講。"),), mode="bubbles")
    source.add("ch2_b_call_1", "S05", (("collector_caller", "喂，帳房嗎？市場門口來了一個白頭髮的女生。"),), mode="bubbles")
    source.add("ch2_b_call_2", "S05", (("collector_caller", "對，我又看到她了，她正往你們那邊走。"),), mode="bubbles")
    source.add("ch2_b_call_cut", "S05", (("collector_caller", "喂？喂，聽得到嗎？"),), mode="bubbles")
    source.add("ch2_b_named_1", "S05", (("rin", "他跟帳房說我長什麼樣子了。"),), mode="bubbles")
    source.add("ch2_b_named_2", "S05", (("rin", "他又講了一次，帳房那邊知道我要過去了。"),), mode="bubbles")
    source.add("ch2_b_door_named", "S11", (("rin", "門口多了好幾個人，是因為市場那通電話吧。"),), mode="bubbles")
    source.add("ch2_b_door_quiet", "S11", (("rin", "門口的人沒有變多，他們還不知道我來了。"),), mode="bubbles")
    source.add("ch2_b_booth_b3", "S05", (("lamp", "這邊也有電話亭，妳順便進去按一下啦。"),), mode="radio")


# ---------------------------------------------------------------------------
# H12b 代收處：S06（追帳兩路）、證據與攤道上的人
# ---------------------------------------------------------------------------

def _collection_office(source: ProductionSource):
    contact = flag("ch2_market_contact_done")
    source.add("ch2_t_s06_open", "S06", (
        ("vig", "今天要收四十，之前的利息要另外算。您先把錢付清，我才能幫您收件。"),
        ("ali", "申請表上又沒有寫要收這個。你上次收了我兩筆，那些錢呢？"),
        ("rin", "她不是付過了嗎，為什麼還要再付？"),
        ("vig", "請問您是？啊，是來查核的。我是阿勇的副手，大家都叫我利息。帳是他在管，我只負責收錢。"),
        ("ali", "我只是要租攤位，他一直叫我再跟他借錢。"),
        ("ali", "凜，妳先不要掏錢。")),
        when=negate(contact), options=(
            _opt("pay", "先付40，拿張收據。", "ch2_t_s06_pay_confirm", "只擋得了今天，阿梨的債還在。"),
            _opt("ask", "先問阿梨想要什麼。", "ch2_t_s06_ask", "把手從口袋拿開，先聽她說。")))
    source.add("ch2_t_s06_pay_confirm", "S06", (("label", "幫阿梨付40信用點，他們今天就不會再收。她欠的錢還是一樣多。"),),
               when=negate(contact), options=(
                   _opt("confirm", "幫她墊40。", "ch2_t_s06_paid", "扣40信用點，拿到蓋章的收據。"),
                   _opt("back", "先不付錢。", "ch2_t_s06_open_again", "什麼都不扣，回到剛才的選擇。")))
    source.add("ch2_t_s06_open_again", "S06", (("ali", "凜，妳先不要掏錢。"),), when=negate(contact), options=(
        _opt("pay", "先付40，拿張收據。", "ch2_t_s06_pay_confirm", "只擋得了今天，阿梨的債還在。"),
        _opt("ask", "先問阿梨想要什麼。", "ch2_t_s06_ask", "把手從口袋拿開，先聽她說。")))
    source.add("ch2_t_s06_short", "S06", (("label", "信用點不夠，先問阿梨想要什麼。"),), mode="animated", next_scene="ch2_t_s06_open_again")
    source.add("ch2_t_s06_paid", "S06", (
        ("rin", "四十在這裡，你開一張收據給我。"),
        ("ali", "……我不是叫妳不要付嗎。那四十我會還妳。")),
        when=negate(contact), completion=(transaction("ch2.market_advance"), set_flag("ali_advance_40", 40),
                                         grant("ch2_evidence_receipt"), set_flag("ch2_evidence_receipt")),
        mode="animated", next_scene="ch2_t_s06_invite")
    source.add("ch2_t_s06_ask", "S06", (
        ("rin", "那妳想要什麼？"),
        ("ali", "我想要一個可以煮麵的攤位，還要申請一張許可。妳把錢收起來啦。"),
        ("rin", "妳上次付錢的收據給我，我去問他為什麼要收兩次。"),
        ("vig", "您要查當然沒問題，可是今天這四十還是要付。"),
        ("egret", "利息，我們還沒查完，你一毛錢都不准多收。不然報告上我把你的名字寫得特別大。"),
        ("vig", "……存根您可以看，正本就真的不方便借您了。")),
        when=negate(contact), completion=(set_flag("ch2_ali_need_asked"), transaction("ch2.sq1_need"),
                                         grant("ch2_evidence_receipt"), set_flag("ch2_evidence_receipt")),
        mode="animated", next_scene="ch2_t_s06_invite")
    stayed = flag("knows_ali_address")
    source.add("ch2_t_s06_invite", "S06", (
        ("ali", "我今天要在家裡試煮湯，就在後面那棟三樓。妳忙完要不要來喝？"),), mode="animated", next_scene="ch2_dispatch_s06_supper")
    source.add("ch2_t_s06_invite_left", "S06", (("ali", "妳昨天沒有留下來吃麵，這次不可以跑掉喔。"),), when=negate(stayed),
               mode="animated", next_scene="ch2_t_s06_close")
    source.add("ch2_t_s06_invite_stayed", "S06", (("ali", "妳昨天說湯太甜，我今天有改過了。"),), when=stayed,
               mode="animated", next_scene="ch2_t_s06_close")
    source.add("ch2_t_s06_close", "S06", (
        ("rin", "等我查完再去找妳。"),
        ("ali", "好，妳從外梯上來，敲門就可以了。")),
        mode="animated", completion=(set_flag("ch2_market_contact_done"),))
    # 回訪：付款路可以補問需要；利息只有一句。
    source.add("ch2_t_s06_ali_paid_revisit", "S06", (("ali", "四十我有記得要還妳。妳現在要聽我講攤位的事了嗎？"),),
               when=all_of(contact, negate(flag("ch2_ali_need_asked"))), options=(
                   _opt("ask", "聽她說攤位的事。", "ch2_t_s06_ask_late", "問她到底想要什麼。"),
                   _opt("later", "我先把委託查完。", "ch2_t_s06_later", "她會等你回來再談。")))
    source.add("ch2_t_s06_ask_late", "S06", (
        ("rin", "那妳想要什麼？"),
        ("ali", "我想要一個可以煮麵的攤位，還要申請一張許可。妳把錢收起來啦。"),
        ("rin", "我去問他為什麼收兩次。")),
        when=negate(flag("ch2_ali_need_asked")), mode="animated", completion=(set_flag("ch2_ali_need_asked"), transaction("ch2.sq1_need")))
    source.add("ch2_t_s06_later", "S06", (("ali", "好，那我先在這裡排隊。"),), mode="animated")
    source.add("ch2_t_s06_ali_revisit", "S06", (("ali", "湯還在煮，妳晚一點再過來喝啊。"),),
               when=all_of(contact, flag("ch2_ali_need_asked")))
    source.add("ch2_t_s06_vig_revisit", "S06", (("vig", "您慢慢查沒關係，反正利息也是每天在算。"),), when=contact)

    # S08 三份證據與攤道上的人（任意順序；拿到即儲存）。
    source.add("ch2_t_s08_contract", "S08", (
        ("window_clerk", "攤位押金是兩百，這一期的利息是二十。申請還沒過之前，我們窗口不會收錢。"),
        ("rin", "那外面那個人是在收什麼錢？"),
        ("window_clerk", "這個我們窗口不清楚。這份副本給您。")),
        when=negate(flag("ch2_evidence_contract")), completion=(grant("ch2_evidence_contract"), set_flag("ch2_evidence_contract")))
    source.add("ch2_t_s08_contract_revisit", "S08", (("window_clerk", "副本已經給過您了。下一位。"),),
               when=flag("ch2_evidence_contract"))
    source.add("ch2_t_s08_banyan", "S08", (
        ("banyan", "我跟妳說，鷺以前有一次把我整個攤子都翻了。隔天她拿了三倍的錢來賠我，還先付了十年的茶錢。"),
        ("rin", "她？她會賠錢給人家？"),
        ("banyan", "她那時候脾氣很壞啊。這幾年突然變得很客氣，我反而不習慣。")),
        when=negate(flag("ch2_banyan_heard")), completion=(set_flag("ch2_banyan_heard"),))
    # 早上的櫃台（NE-562）：榕伯記得凜早上怎麼處理他的錶。沒接櫃台的人看到原本那句。
    source.add("ch2_t_s08_banyan_revisit_watch_taken", "S08", (("banyan", "那支錶我下個月就去贖回來。妳幫我跟老K說，不要把它賣掉。"),),
               when=all_of(flag("ch2_banyan_heard"), flag("appraisal_watch", "taken")))
    source.add("ch2_t_s08_banyan_revisit_watch_returned", "S08", (("banyan", "不收我的錶就算了嘛。……茶還是可以來喝啊。"),),
               when=all_of(flag("ch2_banyan_heard"), flag("appraisal_watch", "returned")))
    source.add("ch2_t_s08_banyan_revisit", "S08", (("banyan", "妳們喝茶欠的錢我都有記下來，不要裝作沒聽到。"),), when=flag("ch2_banyan_heard"))
    source.add("ch2_t_s08_screen", "S08", (
        ("shen", "請大家記得一件事，每一份申請的後面，都有一個人在等另一個人回家。"),
        ("label", "天穹週年演說，創辦人沈望。旁邊的氣象欄寫著：今晚降雨偏多，復原申請量預計增加。")),
        mode="radio")
    source.add("ch2_t_s08_rumor", "S08", (
        ("hawker", "欸，妳有聽過付帳人嗎？聽說他早晚會來找每個人收錢。"),
        ("rin", "他要跟我們收什麼錢？"),
        ("hawker", "我怎麼會知道，我也是聽別人說的。")),
        when=negate(flag("ch2_rumor_heard")), completion=(set_flag("ch2_rumor_heard"),))
    # 港區街道（白天）（ST-60）：昨晚封路的那條街，早上換了樣子。台詞只講凜看得到的現況，回訪與查帳上傳後各換一句。
    source.add("ch2_b_street_morning", "S05", (
        ("rin", "這裡就算是白天，也還是暗暗的。"),
        ("dock_worker", "早啊，菜車半夜總算過來了，我有領到工錢了！")), mode="bubbles")
    source.add("ch2_t_street_worker", "S05", (
        ("dock_worker", "我剛下班，快累死了。昨天路口那幾個人，到半夜就走光了。"),
        ("rin", "市集今天全部都開了嗎？"),
        ("dock_worker", "只有前面賣東西的有開，後面的貨道還是不給進。我要回去睡覺了，晚上還要上班。")))
    source.add("ch2_t_street_worker_revisit", "S05", (("dock_worker", "妳還要聊喔，我真的要去睡了。"),), mode="animated")
    source.add("ch2_t_street_worker_audit", "S05", (("dock_worker", "欸，市集大家都在說，有人查到他們多收了二十。那個人是不是妳啊？"),), mode="animated")
    source.add("ch2_t_street_flyer_audit", "S05", (("flyer", "孩子他爸醒來了，第一句話就問我晚上要吃什麼。"),),
               when=flag("ch2_audit_submitted"), mode="animated")
    source.add("ch2_t_street_news", "S05", (
        ("label", "早報頭版：天穹週年慶，創辦人沈望今晚在市集螢幕演說。"),
        ("label", "社會版只有一小格：港區昨夜降雨偏多，復原館今早排隊的人比平常多。")))
    # 區域挑戰完成時的一句反應（ST-64）：讀挑戰自己的完成狀態，不寫旗標。
    source.add("ch2_c_env_done", "S05", (("lamp", "妳連一槍都沒開欸。那個巡帳員醒來之後，報告是要怎麼寫啊。"),), mode="radio")
    source.add("ch2_c_unseen_done", "S09", (("lamp", "呼。……我可以呼吸了嗎？"),), mode="radio")
    # 北棟二樓前室裂縫牆後的暗櫃（ST-64）：劇本沒有寫是誰的，內容不指向任何人。
    source.add("ch2_t_unsent_notices", "S11", (
        ("label", "暗櫃裡壓著一疊沒寄出去的催收單，收件人欄都還空著。"),
        ("label", "最上面那張用鉛筆寫著：這批先不要寄，等雨季過了再說。")), mode="animated")
    # 小委託（ST-65）：排隊的人託凜把熱湯送到復原館，交給在那裡工作的阿梨。送東西，不開槍；可以放著不做。
    taken, delivered, paid = flag("sq8_soup_taken"), flag("sq8_soup_delivered"), flag("sq8_soup_paid")
    source.add("ch2_t_sq8_ask", "S05", (
        ("flyer", "我今天沒有要發傳單，我在排復原館的號碼。"),
        ("rin", "妳是幫誰排的？"),
        ("flyer", "幫我先生排的。他昨天下班之後就沒有回家，這已經是第三次了。"),
        ("rin", "妳付得起嗎？"),
        ("flyer", "付不起也要先排啊，不然還能怎麼辦。"),
        ("flyer", "妳等一下會不會經過復原館？可以幫我帶這壺湯過去嗎？他每次醒來都說很冷。"),
        ("flyer", "那邊有一個叫阿梨的，妳拿給她就好。")),
        when=all_of(negate(taken), negate(flag("ch2_audit_submitted"))), completion=(set_flag("sq8_soup_taken"),))
    source.add("ch2_t_sq8_waiting", "S05", (("flyer", "妳放在外面的寄放架上就好，阿梨會幫我看著。蓋子要記得轉緊，不然湯會漏出來。"),),
               when=all_of(taken, negate(delivered)), mode="animated")
    source.add("ch2_t_sq8_deliver", "S16", (
        ("rin", "有人請我幫忙送湯過來。她先生今天早上會醒來。"),
        ("label", "寄放架一格一格貼著名字。阿梨在空著的那格貼了一張字條：「醒來先喝湯，你家人在外面排隊。」")),
        when=all_of(taken, negate(delivered)), completion=(set_flag("sq8_soup_delivered"),))
    source.add("ch2_t_sq8_cubby_idle", "S16", (("label", "寄放架一格一格貼著名字，是替還沒醒來的人留東西的地方。"),), mode="animated")
    source.add("ch2_t_sq8_cubby_done", "S16", (("label", "寄放架那一格的湯壺還在，字條也還貼著。"),), when=delivered, mode="animated")
    source.add("ch2_t_sq8_thanks", "S05", (
        ("flyer", "他有喝到湯了！阿梨說他一醒來就一直抱著那個壺。"),
        ("flyer", "來，這個給妳，謝謝妳幫我跑一趟。收下啦。"),
        ("rin", "妳下次不要裝那麼滿，真的會漏出來。")),
        when=all_of(delivered, negate(paid)), completion=(set_flag("sq8_soup_paid"), transaction("ch2.sq8_soup")))
    source.add("ch2_t_sq8_after", "S05", (("flyer", "他還是一直說很冷，不過湯都有喝完。"),), when=paid, mode="animated")
    source.add("ch2_t_s08_rumor_revisit", "S08", (("hawker", "我就說我是聽別人講的啊，妳問我我也不知道。"),), when=flag("ch2_rumor_heard"))
    source.add("ch2_t_s08_collection", "S08", (
        ("label", "批號M17：收款120，本金100、利息20，轉送北棟二樓。待收欄還是寫120。"),
        ("rin", "一百還了，利息二十也付了……結果他又多算二十？")),
        when=negate(flag("ch2_evidence_collection")), completion=(grant("ch2_evidence_collection"), set_flag("ch2_evidence_collection")))
    source.add("ch2_t_s08_collection_revisit", "S08", (("label", "代收簿的副本在筆記裡，正本留在裝卸間。"),),
               when=flag("ch2_evidence_collection"))


# ---------------------------------------------------------------------------
# H21 阿梨的小廚房：S07
# ---------------------------------------------------------------------------

def _ali_home(source: ProductionSource):
    visited = flag("ch2_ali_home_visit")
    knows = flag("knows_ali_address")
    resume_soup = all_of(visited, negate(flag("sq1_soup_practice_done")))
    source.add("ch2_t_s07_door", "S07", (
        ("ali", "妳找到我家了！鞋子脫下來，放在那把補過的傘旁邊就好。"),),
        when=negate(visited), next_scene="ch2_dispatch_s07_address", mode="animated")
    source.add("ch2_t_s07_address_new", "S07", (
        ("rin", "我剛剛走錯了，走到貨梯那邊去了。"),
        ("ali", "大家第一次來都會走錯。妳下次來就敲兩下，停一下，再敲一下，我就知道是妳。")),
        when=negate(knows), completion=(set_flag("knows_ali_address"),), mode="animated", next_scene="ch2_t_s07_bowls")
    source.add("ch2_t_s07_address_known", "S07", (
        ("ali", "兩下，再一下，我一聽就知道是妳。可是妳敲得好大力喔。"),
        ("rin", "我怕妳沒有聽到啊。")),
        when=knows, mode="animated", next_scene="ch2_t_s07_bowls")
    source.add("ch2_t_s07_bowls", "S07", (("ali", "妳來得剛好，可以先幫我洗碗嗎？我一直在試味道，三個碗都用完了。"),),
               when=negate(visited), options=(
                   _opt("wash", "洗碗試湯。", "ch2_t_s07_wash", "喝湯回復 2 點生命。"),
                   _opt("address", "記下地址，先走。", "ch2_t_s07_leave", "地址記下了，下次再來。")))
    source.add("ch2_t_s07_leave", "S07", (("ali", "好啊，那妳先去忙。門口的燈我不會關。"),), mode="animated",
               completion=(set_flag("ch2_ali_home_visit"),))
    source.add("ch2_t_s07_wash", "S07", (("label", "碗沖好了，放到架子上晾。左邊的架子是乾的。"),), options=(
        _opt("left", "把碗放到左邊的架子。", "ch2_t_s07_soup", "左邊是乾的。"),
        _opt("right", "把碗放到右邊的架子。", "ch2_t_s07_wash_wrong", "右邊還在滴水。"),
        _opt("stop", "先不洗了，下次再來。", None, "地址記下了，試湯留到下次。")))
    # 洗碗是凜自己的動作（WorldPropAction 的 place）：在水龍頭下沖一隻碗，放到碗架上；放錯是放到碗架右邊還在滴水的那一頭。
    source.add("ch2_t_s07_wash_wrong", "S07", steps=[dict(do="world_action", id="ali_bowl_wet_end"), *beats(
        ("ali", "那邊會滴水，妳把碗放左邊啦。"))], mode="animated", next_scene="ch2_t_s07_wash")
    soup_steps = [dict(do="world_action", id="ali_bowl_rack"), *beats(
        ("rin", "妳今天放的梨子比昨天還多欸。"),
        ("ali", "這是梨嬸教我的，要煮一整個晚上。她是賣梨子的，我是在她攤子旁邊被撿到的，所以叫阿梨。"),
        ("rin", "那妳的攤子要叫什麼？"),
        ("ali", "我還沒有想好。反正不要再叫梨什麼的了。"),
        ("rin", "攤位的租金我可以先幫妳付。"),
        ("ali", "妳看，妳又來了。……妳幫我把他們多算的錢查出來就好，攤子我自己租。"),
        ("rin", "……再給我一碗。"))]
    soup_reward = (set_flag("sq1_soup_practice_done"), transaction("ch2.sq1_soup"))
    source.add("ch2_t_s07_soup", "S07", steps=soup_steps, mode="animated",
               completion=(set_flag("ch2_ali_home_visit"), *soup_reward))
    source.add("ch2_t_s07_resume_wash", "S07", (("ali", "湯還是熱的，妳把碗放在左邊，就過來喝吧。"),),
               when=resume_soup, options=(
                   _opt("left", "把碗放到左邊的架子。", "ch2_t_s07_resume_soup", "喝湯回復 2 點生命。"),
                   _opt("stop", "先不洗了，下次再來。", None, "地址記下了，試湯留到下次。")))
    source.add("ch2_t_s07_resume_soup", "S07", steps=soup_steps, when=resume_soup,
               mode="animated", completion=soup_reward)
    source.add("ch2_t_s07_revisit", "S07", (("ali", "碗放左邊就好。今天這鍋煮壞了，妳不要喝。"),), when=visited)


# ---------------------------------------------------------------------------
# H12c 雨棚背面：S09 路痕、SC1 捷徑、S10 對帳
# ---------------------------------------------------------------------------

def _loading(source: ProductionSource):
    # 第一次撿到霰彈槍時播一次（裝卸間收帳人的槍櫃；玩法線的武器取得資料指到這個場景）
    source.add("ch2_shotgun_pickup", "S09", (("rin", "這把是拿來破門用的？還不錯。"),), mode="bubbles")
    source.add("ch2_s09_wire", "S09", (("rin", "電線被人剪斷了。"), ("lamp", "那橋上就沒有電了，妳可以走過去。……可是是誰剪的啊？")), mode="bubbles")
    source.speakers["hawker_far"] = dict(source.speakers["hawker"], name="遠處的小販",
        name_ja="遠くの屋台の店主", name_en="Distant vendor")
    source.add("ch2_s09_hawker", "S09", (("hawker_far", "聽說灰無常來過這裡，我才不敢上去看。"),), mode="radio")
    source.add("ch2_t_s09_guard", "S09", steps=[dict(do="world_action", id="loading_guard_inspect"), *beats(
        ("rin", "他還有在呼吸。有人比我先來過這裡了。"),
        ("lamp", "監視器什麼都沒拍到，只看到門自己打開。"),
        ("lamp", "而且他身上完全沒有受傷欸，好可怕。"))], mode="animated",
        when=negate(flag("ch2_guard_seen")), completion=(set_flag("ch2_guard_seen"),))
    source.add("ch2_t_s09_guard_revisit", "S09", (("label", "守衛靠著牆睡著了，身上沒有傷。"),), when=flag("ch2_guard_seen"))
    source.add("ch2_t_s09_lever", "S09", steps=[dict(do="world_action", id="loading_bridge_lever"), *beats(
        ("rin", "把這個放下來，之後就不用再繞路了。"))],
        when=negate(flag("ch2_sc1_open")), completion=(set_flag("ch2_sc1_open"),))
    source.add("ch2_t_s09_lever_revisit", "S09", (("label", "橋梯放下來了，可以直接走到代收處。"),), when=flag("ch2_sc1_open"))

    have_all = all_of(flag("ch2_evidence_contract"), flag("ch2_evidence_receipt"), flag("ch2_evidence_collection"))
    evidence = ("ch2_evidence_contract", "ch2_evidence_receipt", "ch2_evidence_collection")
    done = flag("ch2_market_reconciled")
    source.add("ch2_t_s10_missing_receipt", "S10", (("label", "還缺付過錢的收據，去代收處問阿梨。"),),
               when=all_of(negate(done), negate(flag("ch2_evidence_receipt"))))
    source.add("ch2_t_s10_missing_collection", "S10", (("label", "還缺代收簿，去雨棚後面的裝卸間找。"),),
               when=all_of(negate(done), flag("ch2_evidence_receipt"), negate(flag("ch2_evidence_collection"))))
    source.add("ch2_t_s10_missing_contract", "S10", (("label", "還缺租攤合約，去租攤窗口要。"),),
               when=all_of(negate(done), flag("ch2_evidence_receipt"), flag("ch2_evidence_collection"), negate(flag("ch2_evidence_contract"))))
    source.add("ch2_t_s10_principal", "S10", (
        ("egret", "本金跟利息要分開算，不要看到一百二，就把一百二全部扣掉。"),
        ("label", "三張紙攤在桌上。先找出本金還剩多少。")),
        when=all_of(have_all, negate(done)), reference_items=evidence, cancel_choice_on_back=True, options=(
            _opt("principal", "選收據的本金欄：本金還剩100。", "ch2_t_s10_interest", "收據寫本金200、已付的120裡有100是本金。"),
            _opt("total", "把已付的120整筆當本金減掉。", "ch2_t_s10_principal_wrong", "已付的120裡還有利息。")))
    source.add("ch2_t_s10_principal_wrong", "S10", (("label", "收據的120裡，100是本金，20是利息，要分開算。"),),
               mode="animated", next_scene="ch2_t_s10_principal")
    source.add("ch2_t_s10_interest", "S10", (
        ("rin", "所以本金還剩一百，利息那二十已經付過了。"),
        ("label", "再找哪一欄把付過的利息又算了一次。")),
        reference_items=evidence, cancel_choice_on_back=True, options=(
            _opt("collection", "選代收簿的待收欄：120。", "ch2_t_s10_batch", "利息已經付過了，這裡又算一次。"),
            _opt("contract", "選合約的利息欄：20。", "ch2_t_s10_interest_wrong", "合約的20是這期本來就要付的。")))
    source.add("ch2_t_s10_interest_wrong", "S10", (("label", "合約的20是這期利息，收據上寫付過了。再找又算一次的那一欄。"),),
               mode="animated", next_scene="ch2_t_s10_interest")
    source.add("ch2_t_s10_batch", "S10", (
        ("rin", "可是這本簿子上還是寫一百二。那二十早就付過了，他又再收了一次。"),
        ("label", "最後看這筆帳送到哪裡。")),
        reference_items=evidence, cancel_choice_on_back=True, options=(
            _opt("north", "選代收簿的批號：轉送北棟二樓。", "ch2_t_s10_done", "三張的批號都一樣。"),
            _opt("window", "選租攤窗口的地址。", "ch2_t_s10_batch_wrong", "租攤窗口只開合約，帳不是送到那裡。")))
    source.add("ch2_t_s10_batch_wrong", "S10", (("label", "租攤窗口只開合約。帳送去哪裡，寫在代收簿的批號旁邊。"),),
               mode="animated", next_scene="ch2_t_s10_batch")
    source.add("ch2_t_s10_done", "S10", (
        ("lamp", "這三張的批號都一樣，錢都是送到北棟二樓。"),
        ("egret", "一攤是才多二十沒錯，可是小鬼，妳算算看這個市場有多少攤。"),
        ("rin", "……所以他人就在二樓？")),
        mode="animated", completion=(set_flag("ch2_market_reconciled"),))
    source.add("ch2_t_s10_revisit", "S10", (("label", "重複的20已經對出來了，可以從貨門上北棟二樓。"),), when=done)


# ---------------------------------------------------------------------------
# H13 帳房：S11 登場、S12 頭目戰的選擇（由頭目戰呼叫）、S13 結果與鷺倒下
# ---------------------------------------------------------------------------

def _ledger(source: ProductionSource):
    intro = flag("ch2_yong_intro_seen")
    source.add("ch2_t_s11_diagram", "S11", (
        ("label", "安全撤銷會永久切斷這條復原連結，動力也會一起停。座位上的人不會受傷。"),
        ("label", "維修用的暫停閂在側箱裡。側箱被帶電的護板擋住，手伸不進去。")))
    source.add("ch2_t_s11_intro", "S11", (
        ("yong", "妳拿三張影印的紙來，就想叫我不要收錢？"),
        ("rin", "這二十她付過了。"),
        ("egret", "你把原本的帳拿出來，我們對一下就知道了。"),
        ("yong", "上面每天都會給我一張表，上面寫多少，我就收多少。昨天的帳妳現在才來跟我吵？"),
        ("rin", "那你把那張表拿給我看。"),
        ("yong", "櫃子鑰匙在我身上，有本事妳自己來拿。")),
        when=negate(intro), next_scene="ch2_t_s11_xiaowei", mode="animated", skip_then=True)
    source.add("ch2_t_s11_xiaowei", "S11", (
        ("xiaowei", "爸爸，傘要放在哪裡？"),
        ("yong", "放在腳邊就好。小薇乖，坐著不要動。"),
        ("rin", "你帶女兒來上班？"),
        ("yong", "她是我的錨人。我每次死掉，都是她叫我回來的。"),
        ("xiaowei", "我不想要爸爸又不見。")),
        when=negate(intro), next_scene="ch2_t_s11_boxes", mode="animated", skip_then=True)
    source.add("ch2_t_s11_boxes", "S11", (
        ("lamp", "欸，他的裝甲跟那張椅子接的是同一個電源。妳把主箱拆掉，兩邊都會停下來。"),
        ("egret", "主機就在她的腳下面，妳的槍不要對著那邊。"),
        ("lamp", "可是主箱拆掉就裝不回去了。他之後如果再死掉，就不會再醒來了。")),
        when=negate(intro), mode="animated", completion=(set_flag("ch2_yong_intro_seen"),))
    source.add("ch2_t_s11_revisit", "S11", (("lamp", "小薇還坐在那張椅子上。……妳準備好了就進去吧。"),), when=intro)
    source.add("ch2_t_xiaowei_line", "S11", (("xiaowei", "爸爸說不要離開椅子。"),))

    # S12：頭目戰在血量門檻安全暫停後播出（NE-265 呼叫），選擇只寫意圖，真正的撤銷由隔離箱的操作寫入。
    source.add("ch2_t_s12_choice", "S12", (
        ("label", "永久切斷以後，機器會停。阿勇不能再靠小薇復原，小薇也不會再替他忘掉事情。"),
        ("lamp", "等他沒電，妳先打他棍子上的鎖扣，再把儲能匣拔掉。他還是會還手，妳要小心。"),
        ("label", "不切斷連結，直接打。儲能匣還有電，打到它的話阿勇可能會死。他每復原一次，小薇就會忘掉一些事。"),
        ("label", "側箱被護板擋住，暫停閂用不了。直接打的話，兩個人都可能出事。")),
        when=negate(flag("ch2_yong_subdued")), options=(
            _opt("cut", "永久切斷父女的連結，再制伏他。", None, "接著要親手操作主隔離箱。", intent=(set_flag("yong_link_choice", "cut"),)),
            _opt("keep", "留著連結，直接打。", None, "阿勇可能會死，小薇可能會忘記事情。", intent=(set_flag("yong_link_choice", "keep"),)),
            _opt("back", "從頭再看一次說明。", "ch2_t_s12_choice", "回到第一段。")))
    source.add("ch2_s12_bark_mark", "S12", (("lamp", "快去踩會發光的墊子，標記就會不見！"),), mode="radio")
    source.add("ch2_s12_bark_egret", "S12", (("egret", "小心，他還有一棍！"),), mode="radio")
    source.add("ch2_t_s12_keep_revival", "S12", (
        ("xiaowei", "爸爸，你說你回來就要一起吃飯。"),
        ("yong", "爸爸回來了，爸爸在這裡。小薇，妳看著我。"),
        ("xiaowei", "這把傘是誰的？")),
        when=negate(flag("yong_revival_done")), mode="animated",
        completion=(set_flag("yong_revival_done"), set_flag("xiaowei_read_count", 1), set_flag("xiaowei_yellow_umbrella_recognized", False)))
    source.add("ch2_t_s12_keep_pause", "S12", (("lamp", "蓋子打開了，妳快趁現在拔！"),),
               when=negate(flag("yong_link_isolated")), mode="animated", completion=(set_flag("yong_link_isolated"),))
    source.add("ch2_s12_defeat_hint", "S12", (("lamp", "看到他舉起棍子，妳就趕快躲。踩地上會發光的墊子可以消掉標記，打開隔離箱可以讓椅子停下來。"),), mode="radio")

    subdued = flag("ch2_yong_subdued")
    taken = flag("ch2_original_ledger_taken")
    source.add("ch2_t_s13_locked", "S13", (("label", "帳櫃鎖著，鑰匙掛在阿勇身上。"),), when=negate(subdued))
    source.add("ch2_t_s13_cut", "S13", steps=tuple(beats(
        ("yong", "妳把線拆掉了。……沒有那條線，下次就沒有人叫我回來了。"),
        ("rin", "那你以後就小心一點，不要再死了。"),
        ("xiaowei", "爸爸，我們回家嗎？"),
        ("yong", "妳先回去，爸爸晚一點再回家。傘要拿好，外面的叔叔會送妳。"))) + medic_transport_staging.escort_steps("cut"),
        when=all_of(subdued, flag("yong_link_choice", "cut"), negate(taken)), mode="animated", next_scene="ch2_t_s13_cabinet",
        completion=(transaction("ch2.yong_subdued"),))
    source.add("ch2_t_s13_keep", "S13", steps=tuple(beats(
        ("yong", "她連自己的傘都不認得了，妳現在滿意了嗎？"),
        ("rin", "把她接上那台機器的人是你。"),
        ("medic", "我先把機器停掉了，今天不會再抽她的記憶。之後要不要再接，等她吃過飯我們再談。"),
        ("xiaowei", "爸爸，傘給你拿，我要自己走路。"),
        ("yong", "好，那爸爸走在妳後面。"))) + medic_transport_staging.escort_steps("keep"),
        when=all_of(subdued, negate(flag("yong_link_choice", "cut")), negate(taken)), mode="animated", next_scene="ch2_t_s13_cabinet",
        completion=(transaction("ch2.yong_subdued"),))
    source.add("ch2_t_s13_cabinet", "S13", (
        ("label", "原帳寫著待收100，代收簿多加了20。收費標準要看夾層診所的月報17。"),
        ("rin", "真的是一百。本來就只要收一百。"),
        ("lamp", "旁邊這行有寫，要收多少是照診所的月報。……診所在夾層。"),
        ("yong", "我拿到的也是人家抄好的，妳要罵就去罵上面的人。")),
        when=all_of(subdued, negate(taken)), mode="animated",
        completion=(set_flag("ch2_original_ledger_taken"), grant("ch2_original_ledger"), grant("ch2_ali_page"), grant("ch2_clinic_index")),
        next_scene="ch2_t_s13_fall")
    source.add("ch2_t_s13_fall", "S13", steps=tuple(beats(
        ("rin", "鷺姐？妳先不要動，我看一下妳哪裡受傷。"),
        ("egret", "完了，茶又要重泡一壺了。"),
        ("lamp", "她等一下會在市集的電話亭醒來。凜，妳先把門口的東西搬開，他們要進來帶她走。"),
        ("rin", "傘也要一起幫她帶走。……怎麼又斷了一根。"))) + medic_transport_staging.transport_tail(),
        when=all_of(taken, negate(flag("ch2_egret_transport_done"))), mode="animated", silence_music=True,
        completion=(set_flag("ch2_egret_transport_done"),))
    source.add("ch2_t_s13_revisit", "S13", (("label", "帳櫃空了，原帳的副本在筆記裡。去市集的電話亭等鷺。"),), when=taken)


# ---------------------------------------------------------------------------
# B3 與 H10：S14 第 214 次、S15 結案、S16 私人帳、S17～S21 客人簿
# ---------------------------------------------------------------------------

def _return_and_audit(source: ProductionSource):
    returned = flag("ch2_egret_returned")
    source.add("ch2_t_s14_return", "S14", (
        ("voice", "歡迎回來。"),
        ("lamp", "恭喜鷺姐，這次是第兩百一十四次了。"),
        ("egret", "都已經兩百多次了，也沒有送我一個杯子。"),
        ("banyan", "妳們喝茶欠的錢我都有記下來，不要裝作沒聽到。"),
        ("rin", "妳人是好了，傘還是壞的。"),
        ("egret", "廢話，傘又沒有保單。")),
        when=negate(returned), next_scene="ch2_t_s14_quiet", mode="animated", silence_music=True, ambience_only="amb_rain", skip_then=True)
    source.add("ch2_t_s14_quiet", "S14", (
        ("rin", "妳都不會怕嗎？萬一哪一次就醒不過來了。"),
        ("egret", "當然怕啊。我才剛買了一整箱茶，我要是醒不來，那箱要給誰喝？"),
        ("lamp", "……那個，現在可以去把帳傳上去了。終端機就在復原館外面。")),
        when=negate(returned), mode="animated", silence_music=True, ambience_only="amb_rain",
        completion=(set_flag("ch2_egret_returned"), set_flag("egret_restoration_count", 214)))
    source.add("ch2_t_s14_revisit", "S14", (("egret", "看什麼看，我又沒有哪裡少一塊。"),), when=returned)

    ready = all_of(returned, flag("ch2_original_ledger_taken"), flag("ch2_market_reconciled"))
    submitted = flag("ch2_audit_submitted")
    source.add("ch2_t_s15_not_ready", "S15", (("terminal", "上傳要三份證據跟原帳。原帳在北棟二樓的帳櫃裡。"),),
               when=all_of(negate(submitted), negate(flag("ch2_original_ledger_taken"))))
    source.add("ch2_t_s15_wait_egret", "S15", (("lamp", "我們先等一下鷺姐吧。她在市集的電話亭，應該快醒了。"),),
               when=all_of(negate(submitted), flag("ch2_original_ledger_taken"), negate(returned)))
    source.add("ch2_t_s15_upload", "S15", steps=[dict(do="world_action", id="audit_terminal_submit"), *beats(
        ("ye", "我是天穹的葉，這次由我負責抽查。三份副本我都核對過了，那二十確實不應該收。"),
        ("rin", "可是他說，他是照你們給的表在收的。"),
        ("ye", "從數字上來看，是有這個可能。原本的月報在夾層診所，我把索引給妳，妳可以去查。"),
        ("egret", "好了好了，你們先把我們的錢結一結。"),
        ("rin", "阿梨的那一頁，我自己拿去給她。"),
        ("terminal", "市場查核報酬250信用點已結算。夾層是港區和日照區之間的工作層，診所從廣場貨梯上去。"))],
        when=all_of(ready, negate(submitted)), mode="animated",
        completion=(set_flag("ch2_audit_submitted"), transaction("ch2.audit_settled")))
    source.add("ch2_t_s15_revisit", "S15", (("terminal", "查核已結案。索引保存在你的筆記裡。"),), when=submitted)

    delivered = flag("sq1_ledger_delivered")
    source.add("ch2_t_s16_page", "S16", (
        ("rin", "妳的帳他們也多算了，多了六十。"),
        ("ali", "……那兩百是我借的沒錯，可是我沒有借過這六十。"),
        ("ali", "妳沒有偷偷幫我付掉吧？……沒有就好。妳要陪我去跟他們講嗎？還是這張紙先放我這裡？")),
        when=all_of(submitted, item("ch2_ali_page"), negate(delivered)), options=(
            _opt("correct", "陪她去講。", "ch2_t_s16_correct", "多算的60先不收，她借的200還在。"),
            _opt("hold", "把紙留給她。", "ch2_t_s16_hold", "她會自己挑日子去。"),
            _opt("later", "先不談這頁。", None, "紙還在你手上，之後可以再交給她。")))
    advance = flag("ali_advance_40", 40)
    source.add("ch2_t_s16_correct", "S16", (
        ("rin", "走啊，我陪妳去。妳來講，我站在旁邊。"),
        ("terminal", "附加的60已暫停催收，等待核對。本金200不變。")),
        mode="animated", next_scene="ch2_dispatch_s16_close",
        completion=(set_flag("sq1_ledger_delivered"), set_flag("ali_ledger_action", "correct"), transfer("ch2_ali_page", "ali"),
                    transaction("ch2.sq1_ledger")))
    source.add("ch2_t_s16_hold", "S16", (
        ("rin", "這張紙給妳，妳自己決定。"),
        ("ali", "我找一天再去。去吵架之前，我要先把頭髮洗好。")),
        mode="animated", next_scene="ch2_dispatch_s16_close",
        completion=(set_flag("sq1_ledger_delivered"), set_flag("ali_ledger_action", "hold"), transfer("ch2_ali_page", "ali"),
                    transaction("ch2.sq1_ledger")))
    source.add("ch2_t_s16_advance", "S16", (
        ("ali", "妳幫我付那四十的收據，我也夾在這裡。妳不要以為我會忘記。"),
        ("rin", "我又沒有說什麼。")),
        when=advance, mode="animated")
    source.add("ch2_t_s16_need", "S16", (("ali", "妳不是有事情要問我嗎？攤位的事啊。"),),
               when=negate(flag("ch2_ali_need_asked")), options=(
                   _opt("ask", "問攤位的事。", "ch2_t_s06_ask_late", "問她到底想要什麼。"),
                   _opt("no", "今天先不問。", None, "不影響主線。")))
    source.add("ch2_t_s16_revisit_correct", "S16", (("ali", "他們說那六十先不收了！我的許可還少一張，我再去排隊。"),),
               when=flag("ali_ledger_action", "correct"))
    source.add("ch2_t_s16_revisit_hold", "S16", (("ali", "我還沒去啦，我還在想要怎麼罵他們。"),), when=flag("ali_ledger_action", "hold"))
    source.add("ch2_t_s16_idle", "S16", (("ali", "我在等客人，妳先去忙啊。湯我會留給妳。"),))


def _guest_book(source: ProductionSource):
    """S17～S21：阿梨的視角，以舞台演出播出；三位客人可以任意順序，每位各自儲存。"""
    source.add("ch2_t_s17_offer", "S17", (
        ("ali", "我等一下還有三個客人，今天會忙到很晚。湯我先幫妳留著。"),
        ("rin", "他們來找妳都是要做什麼？")),
        when=all_of(flag("ch2_audit_submitted"), negate(flag("guest_book_completed"))), options=(
            _opt("watch", "看她今晚的工作。", "ch2_dispatch_s17_enter", "接下來換成阿梨的夜班，隨時可以回到凜這邊。"),
            _opt("leave", "先回屋頂。", None, "客人簿之後還能再看。")))
    source.add("ch2_t_s17_book", "S17", (("ali", "今天有三位，鄭先生、陳女士，還有洪先生……他是第一次來。"),),
               when=negate(flag("ch2_guest_book_entered")), mode="animated", completion=(set_flag("ch2_guest_book_entered"),),
               next_scene="ch2_t_s17_open")
    source.add("ch2_t_s17_open", "S17", (("label", "阿梨翻開客人簿，看下一位預約的客人。"),),
               when=negate(flag("guest_book_completed")), options=(
                   _opt("zheng", "第一位客人：鄭先生。", "ch2_t_s18_ticket", "他想有人問他今天吃了什麼。", when=negate(flag("guest_ticket_answered"))),
                   _opt("chen", "第二位客人：陳女士。", "ch2_t_s19_band", "她想有人坐在那張椅子上。", when=negate(flag("guest_band_answered"))),
                   _opt("hong", "第三位客人：洪先生。", "ch2_t_s20_letter", "他想先把話講完。", when=negate(flag("guest_letter_answered"))),
                   _opt("back", "先回到凜那邊。", None, "剩下的客人之後還能再陪。")))
    # S18 鄭先生
    source.add("ch2_t_s18_ticket", "S18", (("zheng", "妳……問我今天吃了什麼就好，我女兒以前每天都會問我。……她二十六歲那一年，出門之後就沒有回來了。"),), options=(
        _opt("ask", "問他：「您想讓我怎麼稱呼您？」", "ch2_t_s18_name", "先問稱呼。"),
        _opt("dad", "直接叫他爸爸。", "ch2_t_s18_dad", "沒問就直接演他女兒。")))
    source.add("ch2_t_s18_dad", "S18", (("zheng", "……先不要這樣叫。妳叫我鄭先生就好。"),), mode="animated", next_scene="ch2_t_s18_ticket")
    source.add("ch2_t_s18_name", "S18", (
        ("ali", "您想讓我怎麼稱呼您？"),
        ("zheng", "叫鄭先生就好。……妳要是叫我爸爸，我會以為是她回來了。"),
        ("zheng", "我今天吃魚，可是沒有吃完。以前她都會先幫我把魚刺挑出來，放在左邊的小盤子，排得很整齊。")), options=(
            _opt("fish", "叫他鄭先生，問他魚怎麼沒吃完，刺放左邊的小盤子。", "ch2_t_s18_done", "用他剛說過的三件事。"),
            _opt("meat", "問鄭先生今天的肉好不好吃。", "ch2_t_s18_wrong", "和他說的不一樣。")))
    source.add("ch2_t_s18_wrong", "S18", (("zheng", "……我今天是吃魚。沒關係，我再講一次。"),), mode="animated", next_scene="ch2_t_s18_name")
    source.add("ch2_t_s18_done", "S18", (
        ("ali", "鄭先生，今天的魚怎麼沒有吃完啊？來，魚刺放在左邊這個小盤子。"),
        ("zheng", "……對，就放在那裡。她看到我這樣，一定會笑我。")),
        mode="animated", next_scene="ch2_dispatch_s17_next",
        completion=(set_flag("guest_ticket_answered"), transaction("ch2.guest_zheng")))
    # S19 陳女士
    source.add("ch2_t_s19_band", "S19", (
        ("chen", "我太太在別的港口，今天趕不回來。妳陪我坐一下就好，不用學她講話。"),
        ("ali", "好，那我坐在這裡。您今天想聊什麼？")), options=(
            _opt("today", "問她：「您今晚想談今天，還是只想安靜一點？」", "ch2_t_s19_quiet", "讓她決定要不要說。"),
            _opt("death", "問她怎麼死的。", "ch2_t_s19_wrong_death", "直接問她上次復原的事。")))
    source.add("ch2_t_s19_wrong_death", "S19", (("chen", "今天晚上先不要聊這個，好嗎？"),), mode="animated", next_scene="ch2_t_s19_band")
    source.add("ch2_t_s19_quiet", "S19", (
        ("chen", "每個人看到我，都問我是怎麼死的。我都記得，我只是不想講。……妳這裡有沒有熱的可以喝？"),
        ("chen", "她每次幫我掛外套，都會先把帽子翻出來，領子才不會濕掉。……妳可以也幫我翻一下嗎？"),
        ("ali", "好啊。您有什麼東西不能吃嗎？"),
        ("chen", "給我一碗梨湯就好，不要放蔥。")), options=(
            _opt("soup", "替她翻好雨帽，端一碗沒有蔥的梨湯。", "ch2_t_s19_done", "她要熱的，不要蔥，還要有人幫她翻帽子。"),
            _opt("scallion", "端一碗加了蔥的湯。", "ch2_t_s19_wrong_soup", "忘了她不吃蔥。")))
    source.add("ch2_t_s19_wrong_soup", "S19", (("chen", "啊，這碗裡面有蔥。……可以幫我換一碗嗎？"),), mode="animated", next_scene="ch2_t_s19_quiet")
    source.add("ch2_t_s19_done", "S19", (
        ("ali", "來，這碗沒有放蔥。很燙，您慢慢喝。"),
        ("chen", "好香喔。……妳陪我再坐一下就好。")),
        mode="animated", next_scene="ch2_dispatch_s17_next",
        completion=(set_flag("guest_band_answered"), transaction("ch2.guest_chen")))
    # S20 洪先生
    source.add("ch2_t_s20_letter", "S20", (
        ("hong", "我有一個朋友，以前別人問他什麼，都是我幫他回答。後來他就不跟我一起出海了。妳可以……聽我說一下嗎？"),
        ("ali", "我可以聽您說，可是我沒辦法代替他回答您。")), options=(
            _opt("listen", "問他：「您希望我回答，還是先讓您說完？」", "ch2_t_s20_story", "讓他先說。"),
            _opt("forgive", "說：「我替他原諒您。」", "ch2_t_s20_wrong", "替不在場的人回答。")))
    source.add("ch2_t_s20_wrong", "S20", (("ali", "……對不起，這句話不應該是我來說的。您可以再跟我說一次嗎？"), ("hong", "嗯。他從來沒有跟我說過沒關係。")),
               mode="animated", next_scene="ch2_t_s20_letter")
    source.add("ch2_t_s20_story", "S20", (
        ("hong", "妳先聽我說完，不要跟我說沒關係。"),
        ("hong", "那天我沒有先問他，就幫他報名了下一趟船。位子很難搶，我以為我是在幫他。他跟我說他不想去，我也沒有問他為什麼。"),
        ("hong", "後來我把他的名字劃掉了。這封信寫好了，一直沒有寄出去。")), options=(
            _opt("heard", "回答：「那就把這件事寫進去，寫您那天沒有問他。」", "ch2_t_s20_done", "不替朋友回答，把筆交給他。"),
            _opt("fine", "告訴他沒關係，朋友一定會懂。", "ch2_t_s20_wrong_fine", "他剛說過不要這句。")))
    source.add("ch2_t_s20_wrong_fine", "S20", (("hong", "……他沒有說過這種話，妳不要幫他說。"),), mode="animated", next_scene="ch2_t_s20_story")
    source.add("ch2_t_s20_done", "S20", (
        ("ali", "那就把這件事寫進去，寫您那天沒有問他。"),
        ("hong", "好，這封信我自己去寄。"),
        ("ali", "信封在這裡，我這邊也有郵票。")),
        mode="animated", next_scene="ch2_dispatch_s17_next",
        completion=(set_flag("guest_letter_answered"), transaction("ch2.guest_hong")))
    # S21 收本
    all_guests = all_of(flag("guest_ticket_answered"), flag("guest_band_answered"), flag("guest_letter_answered"))
    source.add("ch2_t_s21_close", "S21", (
        ("ali", "鄭先生，不要叫他爸爸。陳女士，湯不要放蔥。洪先生……下次要多準備幾張郵票。"),
        ("label", "阿梨把一顆梨放進鍋裡。"),
        ("ali", "梨嬸，今天來了三個人，湯都有喝完喔。"),
        ("ali", "今天又站了一整個晚上。……如果有一天是我死掉，沒有人會叫我回來。")),
        when=all_of(all_guests, negate(flag("guest_book_completed"))), mode="animated", cancel_on_skip=True,
        completion=(set_flag("guest_book_completed"), transaction("ch2.guest_book")))
    source.add("ch2_t_s17_revisit", "S17", (("ali", "我都已經收工了，妳怎麼還沒回去？"),), when=flag("guest_book_completed"))


# 坐在右椅的客人（NE-267）：段落 -> (講者／演員 id, 外觀, 走進來坐下的第一段, 說完起身離開的最後一段, 坐著的理由, 坐深, 坐著的 x)。
# NE-530：坐著的 x 讓臀部後緣靠到右椅椅背（舞台 back_x），不是坐在座位前段；坐深讓臀部剛好落在座面上（seat_contact_scan --solve 量測）。
# 坐深依各自的腿長在正式舞台上量：臀底要落在右椅座面上，不浮空也不陷進去。
_SEATED_GUESTS = {
    "S19": ("chen", "guest_chen", "ch2_t_s19_band", "ch2_t_s19_done", "坐下和阿梨談今晚想要的那一碗湯。", 0.373, 424.0),
    "S20": ("hong", "guest_hong", "ch2_t_s20_letter", "ch2_t_s20_done", "坐下把想寫給朋友的話說完。", 0.432, 423.5),
}


_ZHENG_SEAT_X = 421.5


def _guest_book_frames(source: ProductionSource):
    """BG-46：整段夜班留在客人簿房間；客人談話用有支撐的坐姿，入口及回訪仍在凜所在的館外。"""
    for ident, segment in list(source.segments.items()):
        if segment.section not in {"S17", "S18", "S19", "S20", "S21"} or ident in {"ch2_t_s17_offer", "ch2_t_s17_revisit"}:
            continue
        seated = segment.section in {"S18", "S19", "S20"}
        actor = stage_actor("ali", "ali", 232 if seated else 150, 265.5, facing=1, scale=3.9, speaker="ali",
                            pose="sit" if seated else "idle",
                            pose_reason="坐下陪成年客人談話。" if seated else None,
                            pose_support="左椅座面 x=204.25～272.25、y=209；腳底在地板 y=265.5。" if seated else None)
        if seated:
            actor["seat_sag"] = 0.536  # NE-530：臀部落在左椅座面上
            if segment.options:
                segment = replace(segment, options=segment.options + (_opt("back", "先回到凜那邊。", None, "剩下的客人之後還能再陪。"),))
        cast = [stage_scene("ch2_guest_book_room", x=320, y=206.3, zoom=0.84, fade_in=0.35, feet=265.5), actor]
        guest_start: tuple[dict, ...] = ()
        guest_end: tuple[dict, ...] = ()
        if segment.section == "S18":
            # NE-267: the guest's speaker and body are separate from his approved portrait.
            # These dimensions come from the room's right chair, not Ali's seat calibration.
            support = "右椅座面 x=377.75～442.75、y=209；雙腳落在地板 y=265.5。"
            guest = stage_actor("zheng", "guest_zheng", 470 if ident == "ch2_t_s18_ticket" else _ZHENG_SEAT_X, 265.5, facing=-1, scale=3.7, speaker="zheng",
                                pose="idle" if ident == "ch2_t_s18_ticket" else "sit",
                                pose_reason="坐下和阿梨談今晚的晚飯。" if ident != "ch2_t_s18_ticket" else None,
                                pose_support=support if ident != "ch2_t_s18_ticket" else None)
            guest["seat_sag"] = 0.298
            cast.append(guest)
            cast[0]["props"] = guest_ticket_staging.initial(placing=ident == "ch2_t_s18_ticket")
            if ident == "ch2_t_s18_ticket":
                # Initialize stand on a real NPC update before targeting sit.
                guest_start = ({"do": "wait", "time": .25},
                               {"do": "move", "id": "zheng", "to": [_ZHENG_SEAT_X, 265.5], "time": 1.2, "pose": "walk", "then": "sit", "wait": True, "pose_reason": "沿椅前地板走到預約窗桌後坐下談話。",
                                "pose_support": support}, {"do": "wait", "time": 1.1}) + guest_ticket_staging.place_steps()
            elif ident == "ch2_t_s18_done":
                guest_end = ({"do": "move", "id": "zheng", "to": [470, 265.5], "time": 1.5, "pose": "walk", "then": "idle", "wait": True},
                             {"do": "wait", "time": 1.3})
        elif segment.section in _SEATED_GUESTS:
            # NE-267: S19/S20 guests use the same right chair; each walks in on the first beat and leaves after the last.
            speaker, kind, first, last, reason, sag, seat_x = _SEATED_GUESTS[segment.section]
            support = "右椅座面 x=377.75～442.75、y=209；雙腳落在地板 y=265.5。"
            entering = ident == first
            guest = stage_actor(speaker, kind, 470 if entering else seat_x, 265.5, facing=-1, scale=3.7, speaker=speaker,
                                pose="idle" if entering else "sit",
                                pose_reason=None if entering else reason,
                                pose_support=None if entering else support)
            guest["seat_sag"] = sag
            cast.append(guest)
            if entering:
                guest_start = ({"do": "wait", "time": .25},
                               {"do": "move", "id": speaker, "to": [seat_x, 265.5], "time": 1.2, "pose": "walk", "then": "sit", "wait": True,
                                "pose_reason": "走到預約窗桌後坐下。", "pose_support": support}, {"do": "wait", "time": 1.1})
            elif ident == last:
                guest_end = ({"do": "move", "id": speaker, "to": [470, 265.5], "time": 1.5, "pose": "walk", "then": "idle", "wait": True},
                             {"do": "wait", "time": 1.3})
        dialogue = segment.steps
        if ident == "ch2_t_s19_done":
            cast[0]["props"] = guest_soup_staging.initial()
            dialogue = _with_cues(dialogue, ((0, guest_soup_staging.fulfill()),), ident)
        if segment.section == "S20":
            response = ident == "ch2_t_s20_done"
            cast[0]["props"] = guest_letter_staging.initial(response=response)
            if response:
                dialogue = _with_cues(dialogue, ((1, guest_letter_staging.exchange()), (2, guest_letter_staging.offer_envelope())), ident)
                guest_end = guest_letter_staging.collect_letter() + guest_end
        if ident == "ch2_t_s21_close":
            actor["pos"][0] = guest_closing_staging.ALI_X
            cast[0]["props"] = {guest_closing_staging.STOVE: {"visible": True}}
            dialogue = _with_cues(dialogue, ((1, guest_closing_staging.add_pear()),), ident)
        source.segments[ident] = replace(segment, mode="animated", steps=tuple(cast) + guest_start + dialogue + guest_end)



# 正式過場（ST-19）：當舖櫃臺、代收處、帳房與電話亭的對話放上舞台（tools/story/ch2_stages.py），選擇也留在同一個畫面上。
# 每段給舞台、演員、是否為開場（開場淡入較長，接續的段落沿用站位只用很短的淡入），以及插在第幾句台詞之前的動作；
# 回訪的一句話仍留在地圖上。
@dataclass(frozen=True)
class Frame:
    stage: Stage
    cast: tuple[Cast, ...]
    opening: bool = False
    cues: tuple[tuple[int, tuple[dict, ...]], ...] = ()   # （第幾句台詞之前, 動作）


_PAWNSHOP_CAST = (Cast("k", towel_staging.K_X, 1, kind="old_k"), Cast("rin", towel_staging.RIN_X, -1))
_COLLECTION_CAST = (Cast("rin", 230, 1), Cast("ali", 300, 1), Cast("vig", COLLECTION_CLERK_X, -1, floor=COLLECTION_BEHIND))
_COLLECTION_WORK_CAST = (*_COLLECTION_CAST[:-1], replace(_COLLECTION_CAST[-1], ground=COLLECTION_BEHIND))
# NE-501：阿梨站在凜和利息中間。開場那兩句是對利息說的（面向右），其餘她的台詞都是對凜說的：轉向凜，不背對她說話。
_COLLECTION_TO_RIN = (_COLLECTION_CAST[0], replace(_COLLECTION_CAST[1], facing=-1), _COLLECTION_CAST[2])
_COLLECTION_WORK_TO_RIN = (_COLLECTION_WORK_CAST[0], replace(_COLLECTION_WORK_CAST[1], facing=-1), _COLLECTION_WORK_CAST[2])
_LEDGER_CAST = (Cast("rin", 250, 1), Cast("yong", 440, -1), Cast("xiaowei", 490, -1))
# S13 的演員圖層（最多 4 組）：凜 0（和救護員共用，兩人不會重疊）、阿勇 1、鷺 2、小薇 3（從鷺前面走過）。
_S13_KEEP_CAST = (Cast("rin", 250, 1, layer=0), Cast("yong", 440, -1, layer=1, breath="tense"), Cast("xiaowei", 490, -1, layer=3))
_S13_CUT_CAST = (Cast("rin", 250, -1, layer=0), Cast("yong", medic_transport_staging.YONG_CHAIR_X, 1, pose="sit", layer=1, seat_sag=0.369, breath="tense",
                                              pose_reason=medic_transport_staging.REASONS["sit"][0],
                                              pose_support=medic_transport_staging.REASONS["sit"][1]),
                 Cast("xiaowei", 430, -1, layer=3))
_TOWEL_RESTS = ((0, tuple(towel_staging.rest_steps())),)
FORMAL_FRAMES = {
    "ch2_t_s05_gate": Frame(MARKET_PASS, (Cast("rin", 304, 1), Cast("patroller", 350, -1, kind="ch2_patroller")), True,
        ((0, market_pass_staging.inspect_steps()), (2, market_pass_staging.clear_steps()))),
    "ch2_t_s08_contract": Frame(RENT_WINDOW, (Cast("rin", 290, 1),), True,
        ((0, rent_window_staging.opening_steps()), (2, rent_window_staging.stamp_steps()))),
    "ch2_t_s08_contract_revisit": Frame(RENT_WINDOW, (Cast("rin", 290, 1),), True,
        ((0, rent_window_staging.opening_steps(revisit=True)),)),
    # S01：老K把乾毛巾推過櫃臺，說「頭髮先擦乾」，凜拿起來按一下頭髮再回話。
    "ch2_t_s01_settle": Frame(towel_staging.STAGE, _PAWNSHOP_CAST, True, ((0, tuple(towel_staging.push_steps())), (1, tuple(towel_staging.wipe_steps())))),
    "ch2_t_s01_settled": Frame(towel_staging.STAGE, _PAWNSHOP_CAST, cues=_TOWEL_RESTS),
    "ch2_t_s01_reaction": Frame(towel_staging.STAGE, _PAWNSHOP_CAST, cues=_TOWEL_RESTS),
    "ch2_t_s01_reaction_left": Frame(towel_staging.STAGE, _PAWNSHOP_CAST, cues=_TOWEL_RESTS),
    "ch2_t_s06_open": Frame(COLLECTION, _COLLECTION_CAST, True, ((5, (dict(do="face", id="ali", dir=-1),)),)),
    **{ident: Frame(COLLECTION, _COLLECTION_TO_RIN, ident == "ch2_t_s06_ali_paid_revisit") for ident in (
        "ch2_t_s06_pay_confirm", "ch2_t_s06_open_again", "ch2_t_s06_short", "ch2_t_s06_paid", "ch2_t_s06_ask",
        "ch2_t_s06_invite_left", "ch2_t_s06_invite_stayed", "ch2_t_s06_close",
        "ch2_t_s06_ali_paid_revisit", "ch2_t_s06_ask_late", "ch2_t_s06_later")},
    "ch2_t_s06_invite": Frame(COLLECTION, _COLLECTION_WORK_TO_RIN,
        cues=((0, (dict(do="branch", when=flag("ali_advance_40", 40), steps=list(COLLECTION_RECEIPT_STAMP),
                       else_steps=[]),)),)),
    "ch2_t_s11_intro": Frame(LEDGER_DISPUTE, (
        Cast("egret", 161, 1), Cast("rin", ledger_dispute_staging.RIN_X, 1), Cast("yong", 409, -1, breath="tense")),
        True, ((1, ledger_dispute_staging.place_papers(LEDGER_DISPUTE.floor)),)),
    "ch2_t_s11_xiaowei": Frame(LEDGER_XIAOWEI, (Cast("rin", 225, 1), Cast("yong", 384, 1, breath="tense")), True, (
        (0, (ledger_xiaowei_actor(),)),
        (2, (dict(do="face", id="yong", dir=-1),)),
        (4, (dict(do="camera", pos=[398,255], zoom=1.17, time=0.45, wait=True),)),
    )),
    "ch2_t_s11_boxes": Frame(LEDGER_CONTROLS, (Cast("rin", 225, 1), Cast("egret", 304, 1), Cast("yong", 384, -1)), False, (
        (0, (ledger_xiaowei_actor(),)),
        (1, (dict(do="face", id="yong", dir=1),)),
        (2, (dict(do="camera", pos=[414, 254], zoom=1.19, time=0.45, wait=True),)),
    )),
    # S13（導演稿 CH02_S13_DIRECTION）：cut 路的阿勇綁在帳桌左邊的椅子上；keep 路的阿勇站著，之後跟到門口。
    "ch2_t_s13_cut": Frame(MEDIC_LEDGER, _S13_CUT_CAST, True, ((0, medic_transport_staging.medic_opening(keep=False)),)),
    "ch2_t_s13_keep": Frame(MEDIC_LEDGER, _S13_KEEP_CAST, True, ((0, medic_transport_staging.medic_opening(keep=True)),)),
    # 取帳：凜在帳桌前背對房間翻帳，鷺拿著傘走向裝卸機；cut 路阿勇綁在畫面外左邊的椅子上，keep 路他站在門邊講完那句才出門。
    "ch2_t_s13_cabinet": Frame(MEDIC_LEDGER, (Cast("rin", 300, -1, layer=medic_transport_staging.LAYER["rin"]), Cast("egret", 420, 1, kind="egret/transport", layer=medic_transport_staging.LAYER["egret"]),
                                                Cast("yong", medic_transport_staging.YONG_OFFSTAGE_X, -1, layer=2)), cues=(
        (0, medic_transport_staging.cabinet_opening()), (1, medic_transport_staging.cabinet_walk()), (4, medic_transport_staging.cabinet_keep_exit()))),
    # 鷺去關裝卸機被長臂打倒；凜跪在她肩旁；灰衣人用肢體托抱把她抬上擔架，推出鐵柵門。
    "ch2_t_s13_fall": Frame(MEDIC_LEDGER, (
        Cast("rin", 300, -1, layer=medic_transport_staging.LAYER["rin"], hands_still=True, breath="tense"), Cast("egret", medic_transport_staging.EGRET_X, 1, kind="egret/transport", layer=medic_transport_staging.LAYER["egret"], hands_still=True)),
        cues=((0, medic_transport_staging.fall_opening()), (1, medic_transport_staging.fall_grip()),
              (2, medic_transport_staging.fall_silence()), (3, medic_transport_staging.fall_clear()))),
}


def _with_cues(steps: tuple[dict, ...], cues: tuple[tuple[int, tuple[dict, ...]], ...], ident: str) -> tuple[dict, ...]:
    """把動作插在指定的第幾句台詞（do=say）之前；指到不存在的台詞就報錯，不默默略過。"""
    wanted = dict(cues)
    result: list[dict] = []
    says = 0
    for step in steps:
        if step.get("do") == "say":
            result.extend(wanted.pop(says, ()))
            says += 1
        result.append(step)
    result.extend(wanted.pop(says, ()))  # 指到「最後一句之後」：接在段落最後
    if wanted:
        raise ValueError(f"{ident} 只有 {says} 句台詞，動作指到第 {sorted(wanted)} 句")
    return tuple(result)


def _formal_frames(source: ProductionSource):
    for ident, frame in FORMAL_FRAMES.items():
        segment = source.segments.get(ident)
        if segment is None:
            raise KeyError(f"FORMAL_FRAMES 指到不存在的段落 {ident}")
        steps = tuple(frame.stage.frame(frame.cast, frame.opening)) + _with_cues(segment.steps, frame.cues, ident)
        source.segments[ident] = replace(segment, mode="animated", steps=steps)

def _booth_return_frames(source: ProductionSource):
    for ident, opening in (("ch2_t_s14_return", True), ("ch2_t_s14_quiet", False)):
        segment = source.segments[ident]
        stage = BOOTH.frame((), opening)[0]
        stage["props"] = booth_return_staging.initial(opening=opening)
        steps = (stage, *booth_return_staging.cast(opening=opening))
        if opening:
            cues = ((0, booth_return_staging.opening()), (2, booth_return_staging.rise()),
                    (3, booth_return_staging.banyan_retort()),
                    (4, booth_return_staging.laugh("rin", "banyan", "resident_side", "worker_side", duration=0.83)
                     + booth_return_staging.return_umbrella()))
            steps += _with_cues(segment.steps, cues, ident)
            steps += booth_return_staging.laugh("egret", duration=1.06)
        else:
            steps += booth_return_staging.resume_equipment() + segment.steps
        source.segments[ident] = replace(segment, steps=steps)


DISPATCH = {
    "old_k": ["ch2_t_s01_settle", "ch2_t_s01_revisit"],
    "s01_reaction": ["ch2_t_s01_reaction", "ch2_t_s01_reaction_left"],
    "radio": ["ch2_t_s02_intro", "ch2_t_s02_relisten", "ch2_t_s02_revisit"],
    "egret": ["ch2_t_s03_tea", "ch2_t_s22_tea", "ch2_t_egret_hub", "ch2_t_s22_revisit"],
    "sunday": ["ch2_t_s04_asked", "ch2_t_s04_new"],
    "s22_sunday": ["ch2_t_s22_sunday_known", "ch2_t_s22_sunday_unknown"],
    "patroller": ["ch2_t_s05_no_card", "ch2_t_s05_gate", "ch2_t_s05_revisit"],
    "vig": ["ch2_t_s06_open", "ch2_t_s06_vig_revisit"],
    "ali_market": ["ch2_t_s06_open", "ch2_t_s06_ali_paid_revisit", "ch2_t_s06_ali_revisit"],
    "s06_supper": ["ch2_t_s06_invite_stayed", "ch2_t_s06_invite_left"],
    "rent_window": ["ch2_t_s08_contract", "ch2_t_s08_contract_revisit"],
    "banyan": ["ch2_t_s08_banyan", "ch2_t_s08_banyan_revisit_watch_taken", "ch2_t_s08_banyan_revisit_watch_returned",
               "ch2_t_s08_banyan_revisit"],
    "notice": ["ch2_t_s08_screen"],
    "hawker": ["ch2_t_s08_rumor", "ch2_t_s08_rumor_revisit"],
    "ali_home": ["ch2_t_s07_door", "ch2_t_s07_revisit"],
    "s07_address": ["ch2_t_s07_address_known", "ch2_t_s07_address_new"],
    "collection_book": ["ch2_t_s08_collection", "ch2_t_s08_collection_revisit"],
    "guard": ["ch2_t_s09_guard", "ch2_t_s09_guard_revisit"],
    "sc1": ["ch2_t_s09_lever", "ch2_t_s09_lever_revisit"],
    "reconcile": ["ch2_t_s10_missing_receipt", "ch2_t_s10_missing_collection", "ch2_t_s10_missing_contract", "ch2_t_s10_principal",
                  "ch2_t_s10_revisit"],
    "diagram": ["ch2_t_s11_diagram"],
    "ledger_door": ["ch2_t_s11_intro", "ch2_t_s11_revisit"],
    "xiaowei": ["ch2_t_xiaowei_line"],
    "cabinet": ["ch2_t_s13_locked", "ch2_t_s13_cut", "ch2_t_s13_keep", "ch2_t_s13_fall", "ch2_t_s13_revisit"],
    "egret_booth": ["ch2_t_s14_return", "ch2_t_s14_revisit"],
    "terminal": ["ch2_t_s15_not_ready", "ch2_t_s15_wait_egret", "ch2_t_s15_upload", "ch2_t_s15_revisit"],
    "ali_lounge": ["ch2_t_s16_page", "ch2_t_s16_revisit_correct", "ch2_t_s16_revisit_hold", "ch2_t_s16_idle"],
    # 排隊的人（ST-60 的街坊）：初見、託付熱湯、等待、查帳後、送到之後。越前面越優先。
    "street_flyer": ["ch2_t_sq8_after", "ch2_t_sq8_thanks", "ch2_t_sq8_waiting", "ch2_t_sq8_ask", "ch2_t_street_flyer_audit"],
    "soup_cubby": ["ch2_t_sq8_cubby_done", "ch2_t_sq8_deliver", "ch2_t_sq8_cubby_idle"],
    "s16_close": ["ch2_t_s16_advance", "ch2_t_s16_need"],
    "guest_entry": ["ch2_t_s17_offer", "ch2_t_s17_revisit"],
    # 每位客人談完：三位都談完就收本（S21），否則回到客人名單。
    "s17_next": ["ch2_t_s21_close", "ch2_t_s17_open"],
    "s17_enter": ["ch2_t_s17_book", "ch2_t_s17_open"],
}


def _quests(source: ProductionSource):
    q = source.quests
    q.append(Quest("ch2_settle", "main", "跟老K算昨晚的報酬", "盤已經交了，錢還沒算。", "實拿720信用點。", "ch2_brief_done", (
        QuestStep("到櫃台跟老K算報酬。", "ch2_morning_settled", "old_k"),
        QuestStep("上屋頂跟鷺拿查核證。", "ch2_brief_done", "egret"))))
    q.append(Quest("ch2_reconcile", "main", "查市集為什麼多收一次利息", "那筆帳少了付款附件，要去市集找單據。", "知道原帳在哪裡。", "ch2_market_reconciled", (
        QuestStep("拿查核證給巡帳員看，進市集。", "ch2_gate_checked", "patroller"),
        QuestStep("到代收處問這筆錢是怎麼算的。", "ch2_market_contact_done", "vig"),
        QuestStep("到租攤窗口拿合約副本。", "ch2_evidence_contract", "rent_window"),
        QuestStep("到雨棚後面的裝卸間翻代收簿。", "ch2_evidence_collection", "collection_book"),
        QuestStep("到作業桌把三張單子對一遍。", "ch2_market_reconciled", "reconcile")),
        visible_flags=("ch2_brief_done",)))
    q.append(Quest("ch2_ledger", "main", "到北棟二樓找原帳", "照收據看，錢送到阿勇管的帳房去了。", "制伏阿勇的報酬120信用點。", "ch2_egret_returned", (
        QuestStep("進帳房，問阿勇這筆帳。", "ch2_yong_intro_seen", "ledger_door"),
        QuestStep("制伏阿勇，打開帳櫃。", "ch2_original_ledger_taken", "cabinet"),
        QuestStep("到市集電話亭等鷺。", "ch2_egret_returned", "egret_booth")),
        visible_flags=("ch2_market_reconciled",)))
    q.append(Quest("ch2_audit", "main", "把查到的帳交出去", "原帳看得出來真的多收了。診所那條線索之後再查。", "查核報酬250信用點。", "ch2_heron_closed", (
        QuestStep("到復原館外的委託終端上傳證據。", "ch2_audit_submitted", "terminal"),
        QuestStep("回當舖屋頂找鷺。", "ch2_heron_closed", "egret")),
        visible_flags=("ch2_egret_returned",)))
    q.append(Quest("sq1_ali_need", "side", "問阿梨需要什麼", "阿梨在代收處被催帳，付錢以前可以先問她。", "20信用點。", "ch2_ali_need_asked", (
        QuestStep("問阿梨現在最需要什麼。", "ch2_ali_need_asked", "ali_market"),), visible_flags=("ch2_market_contact_done",)))
    q.append(Quest("sq1_ali_soup", "side", "到阿梨家試湯", "阿梨找你去她家的小廚房，在後樓三樓。", "40信用點，還有一碗熱湯。", "sq1_soup_practice_done", (
        QuestStep("到阿梨家洗碗，幫她試湯。", "sq1_soup_practice_done", "ali_home"),), visible_flags=("ch2_market_contact_done",)))
    q.append(Quest("sq1_ali_ledger", "side", "把帳頁交給阿梨", "帳櫃裡有阿梨的那一頁，上面多算了60。", "40信用點。", "sq1_ledger_delivered", (
        QuestStep("把阿梨的帳頁交給她。", "sq1_ledger_delivered", "ali_lounge"),), visible_flags=("ch2_audit_submitted",)))
    q.append(Quest("sq1_guest_book", "side", "看阿梨的客人簿", "阿梨今晚有三位客人，你可以看她怎麼工作。", "每陪一位客人20信用點，收好客人簿再40。", "guest_book_completed", (
        QuestStep("在復原館外看阿梨的客人簿。", "guest_book_completed", "guest_entry"),), visible_flags=("ch2_audit_submitted",)))
    q.append(Quest("sq2_egret_sunday", "side", "問鷺禮拜天去哪裡", "鷺禮拜天從來不工作。", "20信用點。", "sq2_sunday_heard", (
        QuestStep("在屋頂問鷺禮拜天去哪裡。", "sq2_sunday_heard", "egret"),), visible_flags=("ch2_brief_done",)))
    q.append(Quest("sq8_soup", "side", "替排隊的人把熱湯送到復原館", "港區街道有人在排早班號碼，走不開，請你把熱湯送給剛醒來的家人。", "40信用點。",
                   "sq8_soup_paid", (
                       QuestStep("把熱湯放進復原館外的寄放架。", "sq8_soup_delivered", "soup_cubby"),
                       QuestStep("回港區街道告訴排隊的人。", "sq8_soup_paid", "street_flyer")),
                   visible_flags=("sq8_soup_taken",)))
    q.append(Quest("sq4_radio", "side", "修好收音機，聽聽看是什麼廣播", "工作檯上的收音機線鬆掉了。", "20信用點。", "sq4_broadcast_heard", (
        QuestStep("修好工作檯的收音機。", "sq4_broadcast_heard", "radio"),)))


def build_source() -> ProductionSource:
    source = ProductionSource()
    source.speakers = dict(SPEAKERS)
    source.flag_defaults = {"yong_link_choice": "unset", "ali_ledger_action": "unset", "ali_advance_40": 0, "xiaowei_read_count": 0,
                            "xiaowei_yellow_umbrella_recognized": True, "yong_alive": True, "egret_restoration_count": 213,
                            "yong_link_revoked": False, "yong_link_restoration_agreed": False, "ch2_yong_subdued": False,
                            "ch2_roof_combo_practiced": False,
                            # 市集入口的聯絡員講完幾通電話（NE-583）。
                            "ch2_named_1": False, "ch2_named_2": False,
                            # 早上的櫃台（NE-562）的結果：taken／returned；沒接櫃台就一直是 unset。
                            "appraisal_watch": "unset", "appraisal_camera": "unset", "appraisal_ring": "unset"}
    _documents_and_transactions(source)
    _morning(source)
    _rooftop(source)
    _gate(source)
    _collection_office(source)
    _ali_home(source)
    _loading(source)
    _ledger(source)
    _return_and_audit(source)
    _guest_book(source)
    _guest_book_frames(source)
    _formal_frames(source)
    _booth_return_frames(source)
    _quests(source)
    route_back_to_choices(source, DISPATCH, "ch2")
    return source
