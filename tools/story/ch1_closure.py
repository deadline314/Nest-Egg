"""ST-9 authored production source; never a runtime fixture.

The approved script is split at whole-scene commit boundaries.  This module
describes presentation, explicit decisions, preconditions and real producers.
Only a backend implementing these contracts may turn it into loaded Story JSON.
The current engine cannot silently ignore authoring fields and publish success.
"""
from __future__ import annotations

from dataclasses import dataclass, field
import hashlib
import json
from pathlib import Path
from typing import Any, Protocol
import story_contracts

SCRIPT = "design/13-story-v2/CH01_CLOSURE_SCRIPT.md"
ENTRY_CONTRACT = {"upstream_source": "design/13-story-v2/PROLOGUE_SCRIPT.md", "upstream_section": "P06",
                  "entry_scene": "ch1_b_dinner", "required_order": ["P06 safe exit", "ch1_b_dinner_food completed", "ch1_t_egret_1 completed"],
                  "runtime_prologue_integrated": False}
LEVEL = "res://data/levels/ch1_%s.tres"
ITEM_DIR = "res://data/story_items/"
# Read-only projections of canonical receipts, never saved account values.
# Backend verifies each recorded definition fingerprint against its resource.
# Untrusted, conflicting or definition-changed receipts are an error, not none.
MEAL_RECEIPTS = tuple("ch1.revival_meal." + suffix for suffix in ("order", "paid", "tab", "gift", "later_pay"))
ACCOUNT_RECEIPTS = {
    "none": {"exact_recorded_sets": [[]]},
    "open200": {"exact_recorded_sets": [[MEAL_RECEIPTS[0]]]},
    "paid200": {"exact_recorded_sets": [[MEAL_RECEIPTS[0], MEAL_RECEIPTS[1]], [MEAL_RECEIPTS[0], MEAL_RECEIPTS[2], MEAL_RECEIPTS[4]]]},
    "owed200": {"exact_recorded_sets": [[MEAL_RECEIPTS[0], MEAL_RECEIPTS[2]]]},
    "gifted200": {"exact_recorded_sets": [[MEAL_RECEIPTS[0], MEAL_RECEIPTS[3]]]},
}


def author_account_state(recorded_canonical_ids: set[str]) -> str:
    """Pure author-rule check, not a runtime ledger or a saved account.

    Runtime must first reject untrusted/fingerprint-drifted receipts via the
    canonical service.  This only proves the six permitted meal subsets are
    disjoint; dinner/commission/other receipts are outside the meal subset.
    """
    subset = recorded_canonical_ids.intersection(MEAL_RECEIPTS)
    matches = [state for state, rule in ACCOUNT_RECEIPTS.items()
               if any(subset == set(allowed) for allowed in rule["exact_recorded_sets"])]
    if len(matches) != 1:
        raise ValueError("Invalid meal receipt combination; preserve evidence and refuse account predicate")
    return matches[0]


def flag(name: str, value: Any = True) -> dict:
    return {"flag": name, "equals": value}


def item(name: str) -> dict:
    return {"item": name}


def account(state: str) -> dict:
    return {"account": "ch1_lounge", "equals": state}


def receipt(name: str) -> dict:
    return {"receipt": name, "status": "recorded"}


def all_of(*conditions: dict) -> dict:
    return {"all": list(conditions)}


def any_of(*conditions: dict) -> dict:
    return {"any": list(conditions)}


def negate(condition: dict) -> dict:
    return {"not": condition}


def set_flag(name: str, value: Any = True) -> dict:
    return {"kind": "flag", "id": name, "value": value}


def grant(name: str, source_binding: str | None = None) -> dict:
    operation = {"kind": "item_acquire", "id": name}
    if source_binding:
        operation["source_binding"] = source_binding
    return operation


def transfer(name: str, destination: str) -> dict:
    return {"kind": "item_transfer", "id": name, "destination": destination}


def transaction(name: str) -> dict:
    # The registered transaction owns amount, guards, state and receipt.  No
    # choice flag is evidence that payment succeeded, and no raw cash step exists.
    return {"kind": "transaction", "id": name}


def say(speaker: str, text: str) -> dict:
    return {"do": "say", "speaker": speaker, "text": text}


def beats(*lines: tuple[str, str]) -> list[dict]:
    result = []
    for index, (speaker, text) in enumerate(lines):
        if index and index % 3 == 0:
            result.append({"do": "wait", "time": 0.35})
        result.append(say(speaker, text))
    return result


@dataclass(frozen=True)
class Option:
    id: str
    text: str
    target: str | None
    explanation: str
    when: dict = field(default_factory=dict)
    # Only reversible route intent or investigation visibility may be selected
    # here.  Items, payment and irreversible results belong to segment completion.
    intent: tuple[dict, ...] = ()


@dataclass(frozen=True)
class Segment:
    id: str
    section: str
    steps: tuple[dict, ...]
    when: dict = field(default_factory=dict)
    completion: tuple[dict, ...] = ()
    options: tuple[Option, ...] = ()
    binding: str = ""
    mode: str = "dialogue"
    next_scene: str | None = None
    staging: str = ""
    # Returning from a confirmation is not a successful completed scene.
    on_cancel: str = "return_without_completion"
    silence_music: bool = False
    ambience_only: str = ""
    skip_then: bool | str = False     # True＝略過後只寫最後一段的旗標；"play"＝只略過這一段，下一段照常播
    cancel_on_skip: bool = False
    reference_items: tuple[str, ...] = ()
    cancel_choice_on_back: bool = False


@dataclass(frozen=True)
class QuestStep:
    title: str
    complete_flag: str
    binding: str


@dataclass(frozen=True)
class Quest:
    id: str
    kind: str
    title: str
    background: str
    reward: str
    complete_flag: str
    steps: tuple[QuestStep, ...]
    visible_flags: tuple[str, ...] = ()
    requires_flags: tuple[str, ...] = ()
    blocked_reason: str = ""
    suggestion: str = ""
    completion_requires_steps: bool = False


@dataclass(frozen=True)
class Binding:
    kind: str
    owner: str
    source: str
    location_candidate: dict | None = None
    pending: str = ""


def choice_ui_fields(segment: Segment, documents: dict) -> dict:
    ids = segment.reference_items
    fields = {"cancel_choice_on_back": True} if segment.cancel_choice_on_back else {}
    if ids:
        if len(ids) > 3 or len(set(ids)) != len(ids) or any(item not in documents for item in ids):
            raise ValueError(f"{segment.id}: invalid choice document references {ids!r}")
        fields["reference_items"] = list(ids)
    return fields


@dataclass
class ProductionSource:
    segments: dict[str, Segment] = field(default_factory=dict)
    quests: list[Quest] = field(default_factory=list)
    bindings: dict[str, Binding] = field(default_factory=dict)
    external_producers: dict[str, str] = field(default_factory=dict)
    transactions: dict[str, dict] = field(default_factory=dict)
    documents: dict[str, dict] = field(default_factory=dict)
    derived_flags: dict[str, dict] = field(default_factory=dict)
    speakers: dict[str, dict] = field(default_factory=dict)
    flag_defaults: dict[str, Any] = field(default_factory=lambda: {"ch1_supper_choice": "unset"})

    def add(self, ident, section, lines=(), *, steps=None, **kwargs):
        if ident in self.segments:
            raise ValueError(f"{SCRIPT} {section}: duplicate scene {ident}")
        self.segments[ident] = Segment(
            ident, section, tuple(steps if steps is not None else beats(*lines)), **kwargs)

    def producer_index(self) -> dict[str, list[str]]:
        index = {name: [where] for name, where in self.external_producers.items()}
        for segment in self.segments.values():
            for operation in segment.completion:
                if operation["kind"] == "flag":
                    index.setdefault(operation["id"], []).append(f"{segment.id}:completion")
            for option in segment.options:
                for operation in option.intent:
                    index.setdefault(operation["id"], []).append(f"{segment.id}:explicit:{option.id}")
        for name in self.derived_flags:
            index[name] = ["derived from verified producers"]
        return index

    def result_producer_index(self) -> dict[str, list[str]]:
        index = {"item:ch1_data_disk": [self.external_producers["ledger_disk_obtained"]],
                 "transaction:ch1.commission.settled": [self.external_producers["ch2_previous_job_settled"]]}
        for segment in self.segments.values():
            for operation in segment.completion:
                index.setdefault(f"{operation['kind']}:{operation['id']}", []).append(f"{segment.id}:completion")
        return index


def location(level, x, y):
    return {"level": LEVEL % level, "cell": [x, y]}


def _bindings(source):
    # These are honest authoring candidates, never proof of runtime reachability.
    entries = {
        "ledger_box": ("object", "NE-240", "pawnshop locked ledger box", location("pawnshop", 53, 19), "inspect the lock without opening the ledger"),
        "umbrella_stand": ("object", "NE-178", "pawnshop umbrella stand", location("pawnshop", 69, 19), "optional look and short revisit"),
        "pump_service": ("object", "NE-240", "warehouse pump casing switch", location("warehouse", 86, 48), "optional casing service, independent of the flood gate"),
        "dinner": ("map_scene", "ST-9/ST-16/ST-22", "P06 safe exit -> ch1_pawnshop kitchen dinner", location("pawnshop", 82, 19), "real prologue safe exit and split bubble continuation"),
        "brief": ("npc", "ST-9/ST-22", "ch1_rooftop Egret talks", location("rooftop", 54, 49), "bind complete briefing"),
        "street_clear": ("mechanism", "level owner", "street arena_blockade/last required encounter", location("street", 167, 36), "map exact persistent clear producer"),
        "watchdog": ("mechanism", "level owner", "warehouse watchdog_gate", location("warehouse", 58, 48), "channel event to flag"),
        "flood": ("mechanism", "level owner", "warehouse flood_c", location("warehouse", 123, 54), "persistent mechanism state to flag"),
        "disk_pickup": ("pickup", "ST-9/level owner", "vault legend y -> ch1_data_disk.tres", location("vault", 40, 28), "acquire history+world producer"),
        "cabinet": ("object", "NE-178/ST-9", "lounge new exterior handoff cabinet", location("handoff", 18, 19), "exterior/staging/object absent"),
        "ali_lounge": ("npc", "ST-9/ST-22", "lounge Y -> ali talks", location("lounge", 30, 19), "conditions and explicit menu"),
        "ali_stall": ("npc", "ST-9/ST-22", "stall Q -> ali talks", location("stall", 21, 19), "explicit route and account result"),
        "home": ("map_scene", "ST-9/ST-22", "pawnshop_dawn entry ch1_c14_home", location("pawnshop_dawn", 74, 19), "home gate reads supper_done"),
        "first_clinic": ("stage_interaction", "ST-9/ST-22", "ch1_c09_wake first real death stage", None, "no playable clinic level; stage menu backend"),
        "voice": ("object", "ST-9/level owner", "booth_alley C recording interaction", location("booth_alley", 29, 19), "actual recording heard event and safe interaction"),
        "next_morning": ("chapter_handoff", "ST-19", "chapter2 S01 job settlement", None, "chapter2 real location/terminal objective type"),
    }
    for label, cell in zip(("watch", "guitar", "raincoat", "fare"), ((34, 19), (48, 19), (36, 19), (38, 19))):
        entries[f"label_{label}"] = ("object", "ST-9/level owner", f"pawnshop unique {label} object", location("pawnshop", *cell), "true object absent")
    for ident, values in entries.items():
        source.bindings[ident] = Binding(*values)
    source.external_producers.update({
        "ch1_street_route_open": "street_clear:actual persistent encounter clearance; not radio/region entry",
        "watchdog_defeated": "watchdog:actual persistent gate event",
        "ch1_flood_gate_open": "flood:actual persistent flood_c event",
        "ledger_disk_obtained": "disk_pickup:world slot taken and StoryItems.acquire together",
        "ch1_booth_restoration_done": "NE-230 real ordinary booth restoration completion; no death-count inference",
        "ch1_true_death_record_known": "NE-230 canonical service facts present (not a second death counter)",
        "ch1_zero_true_deaths": "NE-230 derived from real death service, excludes training",
        "ch1_recording_heard": "voice:first actual recording completion or clinic recording playback",
        "ch1_booth_registered": "existing actual checkpoint registration; no clinic/recording inference",
        "ch1_first_clinic_active": "first_clinic:actual first-death presentation context, false in memory replay",
        "ch1_supper_can_rechoose": "NE-231 derived: no irreversible account result/no accepted noodle yet",
        "ch2_previous_job_settled": "NE-231 chapter2 S01 canonical ch1.commission.settled recorded receipt; chapter1 never writes or invokes",
    })


def _documents(source):
    source.documents = {
        "ch1_delivery_receipt": {
            "name": "交盤驗收回執", "icon": "doc_stub", "description": "原盤已由委託方驗收。次晨核對800報酬與80抽成，預計淨額720。",
            "body": "委託：碼頭保險箱資料盤取回。實體已驗收，原盤由委託方保管。報酬800信用點，次晨核對。一成抽成由老K依既有約定處理；預計凜淨額720，尚未入帳。閱覽授權限市場修繕代收批號M17與付款附件，非原盤持有權。"},
        "ch1_market_summary": {
            "name": "市場M17待查摘要", "icon": "doc_log", "description": "這筆代收缺付款附件。它是待查記錄，不能直接當作待付結論。",
            "body": "市場修繕代收批號為M17，記錄本金為200信用點。本期利息為20信用點，代收簿記載待收120信用點，但付款附件缺失。以上為待查記錄，不等於合法待付結論。須在市集代收處找同批收據、租攤合約與代收簿核對；本頁無法證明已付金額。查核安排與額外報酬次晨另行說明。"},
        "ch1_lounge_bill": {
            "name": "今晚餐酒明細", "icon": "doc_stub", "description": "明確點餐後才成立的200餐酒單；宵夜麵不收費。是否結清請看今晚的結帳紀錄。",
            "body": "復原餐120信用點；酒80信用點；合計200。離店前再結；陪坐與宵夜麵不另收費。此紙列消費明細，不代表已付。是否已付、招待或保留欠條，請核對當晚實際結帳紀錄。"},
        "ch1_lounge_tab": {
            "name": "餐酒200欠條", "icon": "doc_notice", "description": "凜親自確認保留的餐酒欠條，未付200，無利息、無抵押。",
            "body": "餐酒200信用點／未付。現在不扣款、不加息、不抵押資料盤。之後可主動確認付清；不從次晨720報酬、市集代墊40或阿梨私人債務自動抵扣。本條與委託回執分開保管。"},
    }


def render_document_resource(ident: str, document: dict, order: int) -> str:
    """Godot resource text from the same authored document source.

    These key papers are MANUAL and do not increase unattainable exploration
    collectible totals.  Loading their definitions never grants an item.
    """
    quote = lambda value: json.dumps(value, ensure_ascii=False)
    source_actor = document.get("source_actor", "")
    if not isinstance(source_actor, str):
        raise ValueError(f"{ident}: source_actor must be an NPC id")
    origin = [f"source_actor = &{quote(source_actor)}"] if source_actor else []
    wants_readout = document.get("show_run_restorations") is True
    if wants_readout and document["body"].count("{run_restorations}") != 1:
        raise ValueError(f"{ident}: restoration count requires one marker in the document body")
    readout = ["show_run_restorations = true"] if wants_readout else []
    return "\n".join([
        '[gd_resource type="Resource" script_class="StoryItemData" load_steps=2 format=3]', "",
        '[ext_resource type="Script" path="res://data/scripts/story_item_data.gd" id="1_script"]', "",
        '[resource]', 'script = ExtResource("1_script")', f'id = &{quote(ident)}',
        f'display_name = {quote(document["name"])}', f'description = {quote(document["description"])}',
        'color = Color(0.78, 0.86, 0.92, 1.0)', 'category = 0', f'order = {order}',
        'chapter = &"ch1_kasa"', f'body = {quote(document["body"])}', 'trigger = 3', *origin, *readout,
        f'icon = {quote(document["icon"])}', "",
    ])


def _transactions(source):
    # References only.  NE-231 resources own money/conditions/fingerprint; this
    # author does not copy delta/from/to or maintain a second ledger/wallet.
    for canonical, filename, caller in (
        ("ch1.daily_dinner", "ch1_daily_dinner", "chapter1"),
        ("ch1.revival_meal.order", "ch1_revival_meal_order", "chapter1"),
        ("ch1.revival_meal.paid", "ch1_revival_meal_paid", "chapter1"),
        ("ch1.revival_meal.tab", "ch1_revival_meal_tab", "chapter1"),
        ("ch1.revival_meal.gift", "ch1_revival_meal_gift", "chapter1"),
        ("ch1.revival_meal.later_pay", "ch1_revival_meal_later_pay", "later_explicit_visit"),
        ("ch1.commission.settled", "ch1_commission_settled", "chapter2_only"),
    ):
        source.transactions[canonical] = {"resource": f"res://data/story_transactions/{filename}.tres", "caller": caller}
    source.transactions["ch1.revival_meal.paid"]["on_failure"] = {"insufficient_credits": "ch1_t_supper_insufficient"}
    source.derived_flags["ch1_lounge_ordered"] = receipt("ch1.revival_meal.order")
    source.derived_flags["ch1_lounge_tab_settled"] = receipt("ch1.revival_meal.later_pay")


def _opening(source):
    source.add("ch1_b_dinner", "dinner", (
        ("old_k", "吃飯了喔。今天不收妳那四十。"),
        ("rin", "記我帳上。"),
        ("old_k", "記什麼記，趁熱吃。"),
        ("rin", "你又放紅蘿蔔。")), binding="dinner", mode="bubbles", next_scene="ch1_b_dinner_food",
        staging="老K把碗放穩並推筷子。凜鬆開外套袋口，沒有錢或抽屜入款。")
    source.add("ch1_b_dinner_food", "dinner", (("old_k", "切很細了啊。"), ("rin", "還是看得到。")),
        binding="dinner", mode="bubbles", completion=(transaction("ch1.daily_dinner"), set_flag("ch1_dinner_done")), staging="凜挑紅蘿蔔；段尾真0交易收據與吃飯完成同存，不以flag冒充已有收據。")
    source.add("ch1_t_egret_1", "F01", (
        ("egret", "小鬼，碼頭倉庫的保險箱裡有一片資料盤。今晚拿出來，八百是妳的。"),
        ("rin", "七百二。一成是老K的。"),
        ("egret", "大廳養了一隻看門狗，保全機甲，脾氣比我還差。"),
        ("egret", "拿到從樓上的出口走，會通到復原館後面。外面有個交接櫃，放進去就好，別抱著盤到處跑。"),
        ("rin", "誰要的？"),
        ("egret", "天穹。櫃子會吐一張回執，拿好，明天早上憑那張跟我拿錢。"),
        ("rin", "天穹自己怎麼不去拿。")),
        binding="brief", when=flag("ch1_dinner_done"), completion=(set_flag("ch1_heard_brief"),),
        staging="紙角由茶杯壓住，鷺畫回程線後收筆。茶與傘不交凜。")
    source.add("ch1_t_egret_brief_revisit", "F01", (("egret", "妳剛剛在看風景喔？盤拿到走樓上出口，放進交接櫃，回執要拿。"),),
        binding="brief", when=flag("ch1_heard_brief"))
    source.add("ch1_g10_disk_unclaimed", "F02", (("lamp", "欸，盤還在保險箱裡。"),),
        binding="disk_pickup", mode="radio", when=all_of(flag("ch1_flood_gate_open"), negate(flag("ledger_disk_obtained"))))
    source.add("ch1_g10_disk", "F02", (("rin", "上面是收帳人的徽章。"),
        ("lamp", "收帳人的帳？天穹要這個幹嘛……")),
        binding="disk_pickup", mode="radio", when=all_of(flag("ledger_disk_obtained"), item("ch1_data_disk")),
        next_scene="ch1_g10_disk_return", staging="由真正y拾取生產者完成後播放；本場不發盤。")
    source.add("ch1_g10_disk_return", "F02", (("rin", "有錢拿就好。"),
        ("lamp", "樓上的燈亮了。欸，出口那邊還有守衛。")), binding="disk_pickup", mode="radio",
        when=all_of(flag("ledger_disk_obtained"), item("ch1_data_disk")))
    source.add("ch1_g10_disk_missing", "F02", (("lamp", "妳是不是忘了什麼？盤還在保險箱裡。"),),
        binding="disk_pickup", mode="radio", when=negate(flag("ledger_disk_obtained")))


def _handoff(source):
    source.add("ch1_b_handoff", "F03", (("lamp", "藍燈那個櫃子。旁邊就是復原館。"), ("rin", "裡面有沒有毛巾？")),
        binding="cabinet", mode="bubbles", when=item("ch1_data_disk"))
    source.add("ch1_t_handoff_confirm", "F03", (("terminal", "請確認交付資料盤，接收完成後原盤由委託方保管。"),),
        binding="cabinet", when=all_of(flag("ledger_disk_obtained"), item("ch1_data_disk"), negate(flag("ch1_disk_delivered"))),
        options=(Option("deliver", "交付這片資料盤", "ch1_t_handoff_accept", "報酬800，隔天早上核對。原盤交給委託方保管。"),
                 Option("return", "先退出", None, "盤還在你身上，也拿不到回執。")))
    source.add("ch1_t_handoff_accept", "F03", steps=[dict(do="world_action", id="handoff_insert"),
        say("terminal", "資料盤已接收，徽章與委託編號一致。驗收回執已建立。")], mode="animated",
        binding="cabinet", when=all_of(item("ch1_data_disk"), negate(flag("ch1_disk_delivered"))),
        completion=(transfer("ch1_data_disk", "dock_commission_cabinet"), set_flag("ch1_disk_delivered")),
        staging="明確交付才手放盤入有支撐插口；鎖聲一次。這一完成段尾原子移盤，先前動畫不落盤。")
    source.add("ch1_t_handoff_receipt_prompt", "F03", (("terminal", "原盤已接收，請取驗收回執。"),),
        binding="cabinet", when=all_of(flag("ch1_disk_delivered"), negate(flag("ch1_disk_receipt_taken"))),
        options=(Option("take", "取出驗收回執", "ch1_t_handoff_receipt", "拿回執和電子副本，錢明天才領。"),
                 Option("return", "先退出", None, "原盤留在櫃子裡，之後可以回來拿紙。")))
    source.add("ch1_t_handoff_receipt", "F03", steps=[dict(do="world_action", id="handoff_take_paper"), *beats(
        ("lamp", "回執好了。我這邊也存了一份，紙的妳一定會弄濕。"),
        ("rin", "我哪次弄濕了？"))], binding="cabinet", mode="animated",
        when=all_of(flag("ch1_disk_delivered"), negate(flag("ch1_disk_receipt_taken"))),
        completion=(grant("ch1_delivery_receipt"), set_flag("ch1_disk_receipt_taken")),
        staging="紙捲伸出，凜取乾紙夾筆記。文件全文在背包，取紙段尾同存。")
    source.add("ch1_t_handoff_summary_prompt", "F03", (("lamp", "對了，盤裡有一筆帳怪怪的，少一張單子。要不要留個底？"),),
        binding="cabinet", when=all_of(flag("ch1_disk_receipt_taken"), negate(flag("ch1_market_summary_known"))),
        options=(Option("save", "保留可閱覽摘要", "ch1_t_handoff_summary", "記下批號 M17，還有缺的那張單子。"),
                 Option("return", "先退出", None, "回執在你身上，之後可以回來存摘要。")))
    source.add("ch1_t_handoff_summary", "F03", (
        ("egret", "燈跟我說了。市場修繕那筆，付錢的單子不見了？明天到屋頂再講。"),
        ("rin", "是沒付，還是有人收了錢不認帳？"),
        ("egret", "我哪知道，就少一張紙。小鬼，別人的帳別亂猜。"),
        # ST-68：拿掉兩句流程話（批號與摘要用途已在選項說明與摘要文件裡），交盤後的戲留給人。
        ("egret", "旁邊那間有熱湯。去喝啦，妳牙齒打架我這邊都聽得到。"),
        ("rin", "多少錢？")), binding="cabinet",
        when=all_of(flag("ch1_disk_delivered"), flag("ch1_disk_receipt_taken"), negate(flag("ch1_market_summary_known"))),
        completion=(grant("ch1_market_summary"), set_flag("ch1_market_summary_known"), set_flag("ch1_handoff_done")),
        staging="只顯完整待查摘要，沒有已付120答案或父女姓名。凜按紙角收筆記。")
    source.add("ch1_t_handoff_revisit", "F03", (("terminal", "驗收紀錄已保存，請於明天早上到當舖核對報酬。"),
        ("egret", "交完就收工啦，站在那邊幹嘛。")), binding="cabinet", when=flag("ch1_handoff_done"))


def _ali_meeting(source):
    source.add("ch1_b_lounge", "F04", (("ali", "外面那個，進來擦一擦啦。地板我自己拖。"),),
        binding="ali_lounge", mode="bubbles", when=all_of(flag("ch1_handoff_done"), negate(flag("ch1_lounge_evening_done"))))
    variants = {
        "booth": (all_of(flag("ch1_first_death_done"), flag("ch1_booth_restoration_done")), (
            ("ali", "剛從亭子來的喔。布在桌上，頭髮先擦。"),
            ("rin", "妳怎麼知道？"),
            ("ali", "從那裡出來的人都會一直摸自己的手。妳摸三次了。"),
            ("rin", "……有什麼熱的？"))),
        "clinic": (all_of(flag("ch1_first_death_done"), flag("ch1_true_death_record_known"), negate(flag("ch1_booth_restoration_done"))), (
            ("ali", "妳手上那條是診間的紙帶吧。剛登記完？"),
            ("rin", "醒來就在那了。說是有個穿灰衣服的載我去的。"),
            ("ali", "那妳運氣不錯，有的人是醒在水溝旁邊。"),
            ("rin", "……有什麼熱的？"))),
        "no_death": (all_of(flag("ch1_true_death_record_known"), flag("ch1_zero_true_deaths")), (
            ("ali", "來等人醒的？還是路過？"),
            ("rin", "來交東西的。今天還沒死。"),
            ("ali", "那恭喜啊。要吃什麼？還是坐著就好？"),
            ("rin", "多少錢？"))),
        "unknown": (negate(flag("ch1_true_death_record_known")), (
            ("ali", "坐啊，椅子不收錢。"),
            ("rin", "坐一下就走。"))),
    }
    for name, (condition, lines) in variants.items():
        source.add(f"ch1_t_ali_meet_{name}", "F04", lines, binding="ali_lounge",
            when=all_of(flag("ch1_handoff_done"), negate(flag("ch1_met_ali")), negate(flag("ch1_ali_reception_selected")), condition), next_scene="ch1_t_ali_1",
            staging="按實際服務事實挑一組問候；阿梨只知凜回答，不知錨人或戰鬥次數。")
    source.add("ch1_t_ali_1", "F04", (
        ("ali", "復原餐一百二，有湯有肉有麵包。酒八十。走的時候再一起算。"),),
        binding="ali_lounge", when=all_of(flag("ch1_handoff_done"), negate(flag("ch1_met_ali")), negate(flag("ch1_ali_reception_selected"))),
        options=(Option("order", "湯和酒我都要，合計200", "ch1_t_ali_order", "現在不扣錢。走之前可以付清、留欠條，或接受今晚的招待。"),
                 Option("sit", "先只坐一下", "ch1_t_ali_sit", "沒點餐酒，就不會欠200。"),
                 Option("return", "先返回", None, "不點餐也不扣款，之後還可以再問。")),
        staging="菜單先放乾桌；價格與未結帳狀態公開。阿梨不端未點餐的碗。")
    source.add("ch1_t_ali_order", "F04", (("rin", "都要。"),
        ("ali", "兩百。湯先來，空肚子別喝酒。"), ("rin", "妳管真多。")),
        binding="ali_lounge", when=all_of(flag("ch1_handoff_done"), negate(flag("ch1_met_ali")), negate(flag("ch1_ali_reception_selected")), account("none")),
        completion=(transaction("ch1.revival_meal.order"), grant("ch1_lounge_bill"), set_flag("ch1_ali_reception_selected")), next_scene="ch1_t_ali_name",
        staging="真正訂單段尾事務成功才發明細，現在扣0；碗杯各一次。")
    source.add("ch1_t_ali_sit", "F04", (("rin", "我坐一下就好。"),
        ("ali", "坐啊。要睡也可以，別倒在門口就好。")), binding="ali_lounge",
        when=all_of(flag("ch1_handoff_done"), negate(flag("ch1_met_ali")), negate(flag("ch1_ali_reception_selected")), account("none")), completion=(set_flag("ch1_ali_reception_selected"),), next_scene="ch1_t_ali_name")
    source.add("ch1_t_ali_name", "F04", (("ali", "怎麼叫妳？"), ("rin", "凜。"),
        ("ali", "阿梨，梨子的梨。別跟人分著吃喔，老人說會散。"),
        ("rin", "那我一個人吃掉。")), binding="ali_lounge",
        when=all_of(flag("ch1_handoff_done"), flag("ch1_ali_reception_selected"), negate(flag("ch1_met_ali"))), completion=(set_flag("ch1_met_ali"),))


def _evening(source):
    waiting = all_of(flag("ch1_met_ali"), negate(flag("ch1_lounge_evening_done")))
    for ordered in (True, False):
        suffix = "ordered" if ordered else "sit"
        question = "這湯怎麼是甜的？" if ordered else "鍋裡怎麼有梨的味道？"
        response = "那妳還坐在這？" if ordered else "那妳還坐在這？"
        source.add(f"ch1_t_ali_2_{suffix}", "F05", (
            ("rin", question), ("ali", "放了梨。以前有人這樣煮給我喝。"),
            ("rin", "這麼晚還開著，有客人嗎？"), ("ali", "我半小時前就下班了。"),
            ("rin", response)), binding="ali_lounge", when=all_of(waiting, negate(flag("ch1_ali_evening_talk_done")), account("open200" if ordered else "none")),
            completion=(set_flag("ch1_ali_evening_talk_done"),), next_scene="ch1_t_ali_evening_close", staging="阿梨把胸牌放櫃邊；點餐者喝真正湯，未點者只看收鍋。")
    source.add("ch1_t_ali_evening_close", "F05", (
        ("ali", "等麵啊。外面那攤每天留一碗給我。要不要一起吃？"),
        ("rin", "我看一下雨停了沒。")), binding="ali_lounge", when=all_of(waiting, flag("ch1_ali_evening_talk_done")),
        completion=(set_flag("ch1_lounge_evening_done"),),
        staging="阿梨收杯、到唯一攤位；館內不留第二個阿梨。沒有未選就塞麵。")
    source.add("ch1_t_ali_death_topic", "F05", (
        ("rin", "妳不問我今天怎麼死的？"), ("ali", "妳想講嗎？"),
        ("rin", "……不想。")), binding="ali_lounge",
        when=all_of(flag("ch1_met_ali"), flag("ch1_first_death_done"), account("open200")))
    source.add("ch1_t_ali_late_topic", "F05", (("rin", "妳不問我這麼晚在外面幹嘛？"),
        ("ali", "問了妳會講嗎？")), binding="ali_lounge", when=flag("ch1_met_ali"))
    source.add("ch1_t_ali_evening_revisit", "F05", (("ali", "鍋子洗好了。麵攤就在外面。"),),
        binding="ali_lounge", when=all_of(flag("ch1_lounge_evening_done"), negate(flag("ch1_supper_done"))))


def _supper_choice(source):
    undecided = all_of(flag("ch1_lounge_evening_done"), negate(flag("ch1_supper_done")), flag("ch1_supper_choice", "unset"))
    source.add("ch1_b_stall", "F06", (("ali", "還熱的。坐嗎？"),), binding="ali_stall", mode="bubbles", when=undecided)
    for ordered in (True, False):
        suffix = "ordered" if ordered else "none"
        account_line = ("妳留下來，那兩百也算我的。我一個人吃麵很無聊。" if ordered
                        else "我知道啊。所以才問妳餓不餓。")
        lines = [("ali", "要回去了？還是吃一碗再走？麵我請。"),
                 ("rin", "剛剛那兩百呢？" if ordered else "我剛剛什麼都沒點。"), ("ali", account_line)]
        if ordered:
            lines.append(("ali", "要走的話就現在付，沒帶夠也可以欠著。"))
        source.add(f"ch1_t_supper_choice_{suffix}", "F06", lines, binding="ali_stall",
            when=all_of(undecided, account("open200" if ordered else "none")), options=(
                Option("leave", "結清餐酒，先回家。" if ordered else "先回家，改天再聊。",
                       "ch1_t_supper_leave_options" if ordered else "ch1_t_supper_leave_none",
                       "付200。錢不夠可以先留欠條。" if ordered else "沒有點餐酒，不會扣錢。",
                       intent=(set_flag("ch1_supper_choice", "leave"),)),
                Option("stay", "留下來吃一碗麵。", "ch1_t_supper_host_prompt" if ordered else "ch1_t_supper_host_none_prompt",
                       "接受阿梨今晚請的餐酒，麵也不收錢。" if ordered else "麵是阿梨請的，沒有餐酒帳。",
                       intent=(set_flag("ch1_supper_choice", "stay"),)),
                Option("return", "先返回，讓我想一下。", None, "先不決定，可以再跟阿梨說話。")),
            staging="空椅從攤後拉出、有實際支撐，阿梨不碰凜；原傘掛棚鉤。焦點不是預設結果。")


def _leave(source):
    unpaid_leave = all_of(flag("ch1_supper_choice", "leave"), negate(flag("ch1_supper_done")), account("open200"))
    back = Option("rechoose", "回去想一下", "ch1_t_supper_return", "還沒付錢、簽欠條或接受招待，可以重選。", when=flag("ch1_supper_can_rechoose"))
    source.add("ch1_t_supper_leave_options", "F07", (
        ("rin", "麵不用了。家裡有人等門。"),
        ("ali", "好啊，那我吃兩人份。")), binding="ali_stall", when=unpaid_leave,
        options=(Option("pay", "確認支付200信用點", "ch1_t_supper_pay", "付清今晚的餐酒再回家。錢不夠就不會扣。"),
                 Option("defer", "保留200欠條，先回家", "ch1_t_supper_tab_confirm", "現在不扣錢，也不算利息，之後自己付清。"), back),
        staging="只轉已點餐酒菜單；離開路不坐麵椅、不吃麵。")
    source.add("ch1_t_supper_pay", "F07", (("rin", "兩百，妳點一下。"),),
        binding="ali_stall", when=unpaid_leave,
        completion=(transaction("ch1.revival_meal.paid"), set_flag("ch1_supper_done")), next_scene="ch1_t_supper_paid_goodbye",
        staging="確認與段尾交易成功才扣200及supper_done；失敗轉不足額，不演已收到錢。")
    source.add("ch1_t_supper_paid_goodbye", "F07", (
        ("ali", "剛好。妳口袋那張紙別放爐子上烤，字會不見。"), ("rin", "妳試過？"),
        ("ali", "烤掉過一個月薪水。"), ("rin", "……湯還可以。")),
        binding="ali_stall", when=all_of(flag("ch1_supper_done"), account("paid200")))
    source.add("ch1_t_supper_insufficient", "F07", (
        ("rin", "……不夠。錢明天才拿得到。"),
        ("ali", "那就欠著。不然坐下來吃麵，今晚都算我的。")), binding="ali_stall", when=unpaid_leave,
        options=(Option("defer", "保留200欠條，先回家。", "ch1_t_supper_tab_confirm", "現在不扣錢，也不算利息。"),
                 Option("stay", "回去選留下吃麵。", "ch1_t_supper_return", "回去重新決定，還沒接受招待。"),
                 Option("return", "先返回。", None, "帳先不結，之後可以再選。")))
    source.add("ch1_t_supper_tab_confirm", "F07", (("ali", "兩百，先欠著。不算妳利息。"),),
        binding="ali_stall", when=unpaid_leave,
        options=(Option("confirm", "確認保留200欠條", "ch1_t_supper_tab", "欠條跟委託回執分開，不會從720報酬裡自動扣。"),
                 Option("return", "先返回", None, "不寫欠條，也不扣錢。")))
    source.add("ch1_t_supper_tab", "F07", (
        ("rin", "欠條我自己寫。"),
        ("ali", "妳字好醜。")), binding="ali_stall", when=unpaid_leave,
        completion=(transaction("ch1.revival_meal.tab"), grant("ch1_lounge_tab"), set_flag("ch1_supper_done")),
        next_scene="ch1_t_supper_tab_goodbye", staging="凜寫餐酒200未付，阿梨取副本；真欠條段尾同存，不扣現金。")
    source.add("ch1_t_supper_tab_goodbye", "F07", (("ali", "收好了。走啦，很晚了。"),
        ("rin", "兩百，我會拿來。")), binding="ali_stall", when=all_of(account("owed200"), flag("ch1_supper_done")))
    source.add("ch1_t_supper_leave_none", "F07", (
        ("rin", "我回去了。"),
        ("ali", "嗯。門口滑，踩那塊木板。"),
        ("ali", "餓了就來，不用等到下雨。"), ("rin", "這裡哪天沒下雨？")),
        binding="ali_stall", when=all_of(flag("ch1_supper_choice", "leave"), account("none"), negate(flag("ch1_supper_done"))),
        completion=(set_flag("ch1_supper_done"),), staging="阿梨收空椅，沒有支付確認、欠條、麵或地址。")
    source.add("ch1_t_supper_return", "F06", (("rin", "等一下，我想想。"),
        ("ali", "慢慢想，麵糊了而已。")), binding="ali_stall", when=flag("ch1_supper_can_rechoose"),
        completion=(set_flag("ch1_supper_choice", "unset"),), staging="明確返回後恢復操作；不可逆結果發生後本場不可用。")
    for state, line in (("paid200", "還不回去？等門的人要睡著了。"),
                        ("owed200", "收好了。走啦，很晚了。"),
                        ("none", "還在啊？早點回去。")):
        source.add(f"ch1_t_supper_leave_revisit_{state}", "F07", (("ali", line),), binding="ali_stall",
            when=all_of(flag("ch1_supper_done"), flag("ch1_supper_choice", "leave"), account(state)))


def _stay(source):
    stay = all_of(flag("ch1_supper_choice", "stay"), negate(flag("ch1_supper_done")))
    for ordered in (True, False):
        suffix = "" if ordered else "_none"
        host_lines = (("rin", "那兩百真的不用？"),
                      ("ali", "我很少請人，妳不要一直問。")) if ordered else (
                      ("rin", "就一碗？"), ("ali", "一人一半。筷子自己拿。"))
        source.add(f"ch1_t_supper_host{suffix}_prompt", "F08", host_lines, binding="ali_stall",
            when=all_of(stay, account("open200" if ordered else "none"), negate(flag("ch1_supper_host_accepted"))),
            options=(Option("accept", "接受今晚的招待" if ordered else "接受這碗麵", f"ch1_t_supper_stay_host{suffix}",
                            "今晚的餐酒阿梨請，不能換成現金。麵也不收錢。" if ordered else "只吃這碗麵，不會有餐酒帳。"),
                     Option("return", "回去想一下", "ch1_t_supper_return", "還沒接受招待，可以回去重新決定。", when=flag("ch1_supper_can_rechoose"))))
        completion = ((transaction("ch1.revival_meal.gift"),) if ordered else ()) + (set_flag("ch1_supper_host_accepted"),)
        source.add(f"ch1_t_supper_stay_host{suffix}", "F08", (
            ("rin", "那我欠妳一碗麵。"), ("ali", "那就欠著。椅子幫妳留一張。")),
            binding="ali_stall", when=all_of(stay, account("open200" if ordered else "none"), negate(flag("ch1_supper_host_accepted"))),
            completion=completion, next_scene="ch1_t_supper_stay_meal",
            staging="明確接受後阿梨在紙單寫當班招待；無訂單不造單。段尾事務gifted不增減現金。人情不是欠條。")
    source.add("ch1_t_supper_stay_meal", "F08", (
        ("rin", "麵裡也有梨。妳是多喜歡梨啊。"),
        ("ali", "我以後的攤子就要賣這個。不好吃要講喔。"),
        ("rin", "太甜。……湯還有嗎？")), binding="ali_stall",
        when=all_of(stay, flag("ch1_supper_host_accepted"), negate(flag("ch1_supper_meal_done"))),
        completion=(set_flag("ch1_supper_meal_done"),), next_scene="ch1_t_supper_stay_address",
        staging="凜自行選坐有支撐椅並吃真麵，固定演出≤8秒。無租攤成功或永久增益。")
    source.add("ch1_t_supper_stay_address", "F08", (
        ("ali", "妳路上有遇到穿黃衣服的吧。他們也在找我。"),
        ("rin", "妳欠多少？"),
        ("ali", "借的我會還。可是我付過的，他們又算一次。"),
        ("rin", "單子給我看。"),
        ("ali", "不要。妳看了就會想幫我付，妳有那種臉。"),
        ("rin", "……妳住哪？"),
        ("ali", "市集後面那棟三樓，代收處旁邊有外梯。敲兩下，停一下，再敲一下，我就知道是妳。"),
        ("rin", "兩下，再一下。"),
        ("ali", "沒事也可以來。"),
        ("rin", "我哪有沒事的時候。"),
        ("ali", "那就有事的時候順便來。")), binding="ali_stall", mode="animated",
        when=all_of(stay, flag("ch1_supper_meal_done")),
        completion=(set_flag("knows_ali_address"), set_flag("sq1_first_supper_done"), set_flag("ch1_supper_done")),
        staging="地圖疊加短夜話，傘移到實掛鉤、凜放筆再記地址。資訊略後地址全文可讀；只在本段尾保存。")
    source.add("ch1_t_ali_4", "F08", (("ali", "回去吧，都幾點了。"),),
        binding="ali_stall", when=all_of(flag("ch1_supper_done"), flag("ch1_supper_choice", "stay")))
    source.add("ch1_t_supper_stay_revisit", "F08", (("ali", "三樓，兩下再一下。走啦，回家睡覺。"),),
        binding="ali_stall", when=all_of(flag("ch1_supper_done"), flag("knows_ali_address"), flag("ch1_supper_choice", "stay")))


def _clinic_and_home(source):
    # Existing rig IDs, idle/walk and known stage geometry only.  New prop states
    # remain staging requirements for the owning stage/world implementation.
    # 初次建檔：舞台、坐姿與光影沿用已量測的診間演出（build_ch1_story 的 ch1_c09_wake），這裡只寫台詞。
    # 「歡迎回來」與「你的聲音跟電話亭很像」是燈與錄音聲線的伏筆（O03 支線會回頭問），保留原有日英文。
    clinic_steps = [
        say("rin", "幹，嘴裡全是金屬味。"),
        {"do": "wait", "time": 0.8},
        {**say("lamp", "歡迎回來。妳死了十一分鐘。"), "ja": "おかえり。十一分、死んでたよ。", "en": "Welcome back. You were dead for eleven minutes.", "transcreate": True},
        say("rin", "這哪裡？我平常不是醒在這。"),
        say("lamp", "公共診間。有個穿灰衣服的開貨車載妳來的。他們這邊沒有妳的資料，要先建檔。"),
        # 推近到凜的臉：她坐在檢查台上，鏡頭中心夠高才不會把頭與馬尾推進 21:9 黑邊（ST-22）。
        {"do": "camera", "pos": [316, 198], "zoom": 1.55, "time": 1.0},
        say("lamp", "建好以後就會醒在妳按過的電話亭，不用再讓人用載的。"),
        {**say("rin", "你聲音跟電話亭那個好像。"), "ja": "電話ボックスの声、お前に似てるな。", "en": "You sound like the phone booth.", "transcreate": True},
        say("lamp", "港區的男生聲音都長這樣啦。"),
        {"do": "camera", "pos": [316, 205], "zoom": 1.4, "time": 1.0},
        say("lamp", "建檔免費，下次開始就要扣錢了。還有……多少會忘掉一點東西。"),
        {"do": "fx", "kind": "noise", "time": 0.4},
        say("rin", "我有保單。老K弄的。"),
        say("lamp", "保單？這邊只寫妳可以過，沒寫誰付的。"),
        say("rin", "他就愛買便宜的。我的槍呢？"),
    ]
    source.add("ch1_c09_wake", "O04", steps=clinic_steps, binding="first_clinic", mode="animated",
        when=all_of(flag("ch1_first_clinic_active"), negate(flag("ch1_first_death_done"))),
        completion=(set_flag("ch1_first_death_done"),),
        staging="真首次死亡建檔；裝備依持有袋保留，沒有不存在盤或回執。可選托盤菜單不鎖建檔。")
    # Correct backup question uses real registration; no new death counter.
    source.add("ch1_t_clinic_backup_registered", "O04", (("rin", "我在街角那個亭子按過了，怎麼沒醒在那？"),
        ("lamp", "那只是備份啦，還要建檔。現在都弄好了，下次就會在那邊醒。")), binding="first_clinic",
        when=all_of(flag("ch1_first_clinic_active"), flag("ch1_booth_registered")))
    source.add("ch1_t_clinic_backup_missing", "O04", (("rin", "那我下次死了，又要從這裡走回去？"),
        ("lamp", "街上有電話亭，進去按一下就好。拜託去按一下。")), binding="first_clinic",
        when=all_of(flag("ch1_first_clinic_active"), negate(flag("ch1_booth_registered"))))
    try:
        from . import kitchen_staging as kitchen
    except ImportError:
        import kitchen_staging as kitchen
    home_steps = [
        {"do": "scene", "id": "ch1_pawnshop_kitchen", "pos": [320, 245], "zoom": 0.8, "fade": 1.0,
         "props": {"kettle": {"pos": kitchen.STOVE, "state": "default"},
                   "stove_dial": {"angle": 0}, "stove_flame": {"visible": True}, "stove_heat": {"visible": True}}},
        {"do": "actor", "id": "rin", "kind": "rin", "pos": [575, 304], "facing": -1, "scale": 3.9, "pose": "idle", "layer": 1},
        {"do": "actor", "id": "k", "kind": "old_k", "speaker": "old_k", "pos": [145, 304], "facing": -1, "scale": 4.0, "pose": "idle", "layer": 0},
        {"do": "move", "id": "rin", "to": [330, 304], "time": 2.0, "wait": True, "then": "idle"},
        say("rin", "老K！水壺都燒乾了。"),
    ]
    home_steps.extend(kitchen.close_stove())
    home_steps.extend(beats(
        ("old_k", "喔，回來啦。我想說給妳燒壺水。"),
        ("rin", "燒多久了？你手給我看。")))
    home_steps.extend(kitchen.show_hand())
    home_steps.append(say("old_k", "沒燙到啦。妳看妳，全身都濕的。"))
    home_steps.extend(kitchen.take_hand_back())
    home_steps.append(say("old_k", "我再去裝一壺，妳坐著。"))
    home_steps.extend(kitchen.fill_kettle())
    # ST-68（CUTSCENE_PLAN.md CH1-3）：問完「你什麼時候回來的」之後不收回到對帳，留一段沉默；
    # 老K下樓看漏水，凜接過燒水的事。地下室的門與門縫的光、凜翻本子是過場線的舞台需求（CH01_STAGING_REQUESTS.md）。
    home_steps.extend(beats(("old_k", "妳什麼時候回來的？"), ("rin", "……剛剛啊。火是我關的。")))
    home_steps.extend([{"do": "wait", "time": 1.2}])
    home_steps.extend(beats(("old_k", "我知道啊，考妳的。"), ("old_k", "地下室又在滴水，我下去看看。妳先睡喔。"),
        ("rin", "以後水我燒。")))
    # NE-500：地下室的門和關卡一樣在店面櫃台的左邊。老K從廚房走回店面、解開鍊子下樓；凜跟到店面看著門縫的光，
    # 翻開本子寫 800、劃掉、旁邊寫「明早」（字太小，用本子的特寫），最後一格同時看得到她的臉與門縫。
    try:
        from . import shop_staging
    except ImportError:
        import shop_staging
    pause = lambda seconds: {"do": "wait", "time": seconds}
    home_steps.extend([
        {"do": "move", "id": "k", "to": [700, 304], "time": 2.0, "wait": True, "then": "idle"},
        {"do": "remove", "id": "k"},
        {"do": "wait", "time": 0.6},
        {"do": "face", "id": "rin", "dir": 1},
        {"do": "wait", "time": 0.6},
    ])
    home_steps.extend(shop_staging.basement_light(pause))
    home_steps.extend(shop_staging.notebook_insert(pause))
    # 章末卡只由關卡結尾播一次（章節資訊的 end_title 與 teaser），這裡不再疊一張同樣的完成卡。
    home_steps.extend(shop_staging.basement_last_look(pause, lambda to, time: {"do": "fade", "to": to, "time": time}))
    source.add("ch1_c14_home", "F09", steps=home_steps, binding="home", mode="animated",
        when=all_of(flag("ch1_supper_done"), flag("ch1_handoff_done"), negate(flag("ch1_home_done"))),
        completion=(set_flag("ch1_home_done"), set_flag("ch1_complete")),
        staging="凜真關爐、壺移耐熱墊；老K到現有水缸裝水。段尾爐關且壺有水未沸，乾杯不倒熱水。由正式舞台道具重建；物件不自行發故事結果。")
    source.add("ch1_t_home_revisit", "F09", (("old_k", "飯在鍋裡，吃了再睡喔。"),),
        binding="home", when=flag("ch1_home_done"))


def _optional(source):
    source.add("ch1_t_egret_sunday_prompt", "O01", (("egret", "我今晚有事，不陪妳去。自己可以吧？"),),
        binding="brief", when=all_of(flag("ch1_heard_brief"), negate(flag("asked_egret_sunday"))),
        options=(Option("ask", "問今晚與週日的事", "ch1_t_egret_sunday", "不影響今晚的差事。", intent=(set_flag("ch1_sunday_accepted"),)),
                 Option("return", "先去做差事", None, "之後還可以再問。")))
    source.add("ch1_t_egret_sunday", "O01", (
        ("rin", "妳有別的活？"),
        ("egret", "去看一個人。禮拜天我也不接活，先跟妳講。"),
        ("rin", "每個禮拜天？"),
        ("egret", "每個。人家肯讓我坐旁邊，總不能坐到一半接妳電話吧。"),
        ("rin", "誰啊？"),
        ("egret", "妳什麼時候這麼關心我了？"),
        ("egret", "茶喝了啦，都要涼了。")), binding="brief",
        when=all_of(flag("ch1_heard_brief"), flag("ch1_sunday_accepted"), negate(flag("asked_egret_sunday"))),
        completion=(set_flag("asked_egret_sunday"),), staging="鷺收杯看錶，用杯擋紙角，不畫私人目的地、不提棠。")
    source.add("ch1_t_egret_sunday_revisit", "O01", (("egret", "禮拜天就是禮拜天，還問。去幹活啦。"),),
        binding="brief", when=flag("asked_egret_sunday"))
    labels = {
        "watch": ("送貨員押來的懷錶。他說遲到二十分鐘會被罵，三年沒有贖回。", (
            ("rin", "都三年了，他不會來了啦。"), ("old_k", "他說明天來，那就留到明天喔。")), "還在還在，沒賣喔。"),
        "guitar": ("押來時已經沒有弦。主人說，彈的人不在了。", (
            ("rin", "連弦都沒有，你收這個幹嘛？"), ("old_k", "彈的那個人很大聲，吵死了。……收著啦，又不佔位子。")), "別靠牆放，木頭會潮喔。"),
        "raincoat": ("碼頭舊雨衣。主人說，這件曾替另一個人擋過水。", (
            ("rin", "袖子破了，擋不了什麼水吧。"), ("old_k", "擋過一次就夠啦。")), "袖子我補了兩次，又破了喔。"),
        "fare": ("船錢，留給回不來的人渡河用的。", (
            ("rin", "這罐也要賣？"), ("old_k", "這個不賣。……妳別往裡面丟錢喔，那不是存錢筒。")), "那罐別動喔。"),
    }
    for name, (label, dialogue, revisit) in labels.items():
        seen = f"ch1_label_{name}_seen"
        source.add(f"ch1_t_label_{name}", "O02", (("label", label),) + dialogue,
            binding=f"label_{name}", when=negate(flag(seen)), completion=(set_flag(seen),),
            staging="玩家主動讀此真物獨立標籤；腳在地、物不離架。標籤全文留日誌，不發物或硬幣。")
        source.add(f"ch1_t_label_{name}_revisit", "O02", (("label", label), ("old_k", revisit)),
            binding=f"label_{name}", when=flag(seen))
    label_flags = tuple(flag(f"ch1_label_{name}_seen") for name in labels)
    source.derived_flags["ch1_labels_started"] = any_of(*label_flags)
    source.derived_flags["sq8_first_labels_done"] = all_of(*label_flags)
    source.add("ch1_t_umbrella_stand", "O02", (
        ("old_k", "禾留下來的。她都叫它 kasa，老港話。"),
        ("rin", "拿著傘怎麼開槍。")), binding="umbrella_stand", mode="radio")
    source.add("ch1_t_umbrella_stand_revisit", "O02", (("rin", "拿著傘怎麼開槍。"),),
               binding="umbrella_stand", mode="radio")
    source.add("ch1_t_lamp_voice_prompt", "O03", (("lamp", "幹嘛？我還在啊。"),),
        binding="voice", when=all_of(flag("ch1_recording_heard"), negate(flag("ch1_lamp_voice_asked"))),
        options=(Option("ask", "問燈為什麼像錄音", "ch1_t_lamp_voice_first", "錄音的聲音跟他很像。", intent=(set_flag("ch1_voice_accepted"),)),
                 Option("return", "先把路走完", None, "不影響現在的主線，下次還能問。")))
    source.add("ch1_t_lamp_voice_first", "O03", (
        ("rin", "亭子裡那個「歡迎使用」，是不是你？"),
        ("lamp", "那個喇叭爛成那樣，誰講話都像我啦。"),
        ("rin", "你講話也像那個喇叭。"), ("lamp", "欸，很傷人。")), binding="voice",
        when=all_of(flag("ch1_recording_heard"), flag("ch1_voice_accepted"), negate(flag("ch1_lamp_voice_asked"))),
        completion=(set_flag("ch1_lamp_voice_asked"),), next_scene="ch1_t_lamp_voice_second_prompt")
    source.add("ch1_t_lamp_voice_second_prompt", "O03", (("lamp", "妳又要問那個喔？"),), binding="voice",
        when=all_of(flag("ch1_lamp_voice_asked"), negate(flag("sq5_lamp_voice_noticed"))),
        options=(Option("ask", "再問錄音是不是他", "ch1_t_lamp_voice_second", "上次他岔開了話題。"),
                 Option("later", "先不問", "ch1_t_lamp_voice_later", "之後還可以再問。")))
    source.add("ch1_t_lamp_voice_second", "O03", (
        ("rin", "我不是在問喇叭。"),
        ("lamp", "……以前的聲音，又不一定跟現在一樣。"),
        ("rin", "什麼意思？"), ("lamp", "沒什麼意思。妳看路啦。")), binding="voice",
        when=all_of(flag("ch1_lamp_voice_asked"), negate(flag("sq5_lamp_voice_noticed"))),
        completion=(set_flag("sq5_lamp_voice_noticed"),), staging="鍵聲停一拍；安全亭／診間真互動，不需要再死一次。")
    source.add("ch1_t_lamp_voice_later", "O03", (("rin", "沒事，晚點再說。"),
        ("lamp", "喔。……好。")), binding="voice", when=flag("ch1_lamp_voice_asked"))
    source.add("ch1_t_lamp_voice_revisit", "O03", (("lamp", "不要再問喇叭了啦。"),),
        binding="voice", when=flag("sq5_lamp_voice_noticed"))
    real_clinic = all_of(flag("ch1_first_clinic_active"), flag("ch1_first_death_done"), negate(item("ch1_grey_cloth")))
    source.add("ch1_t_clinic_tray_prompt", "O04", (("lamp", "旁邊有杯茶，好像是留給妳的。"),),
        binding="first_clinic", when=real_clinic,
        options=(Option("look", "看杯邊的布角", "ch1_t_clinic_cloth_look", "走到臺邊看托盤上的杯子和布角。"),
                 Option("leave", "先離開診間", "ch1_t_clinic_cloth_leave", "不拿布角也能繼續走。")))
    source.add("ch1_t_clinic_cloth_look", "O04", (("rin", "還熱的。這塊布是誰的？"),
        ("lamp", "載妳來的那個人吧。他們說他放下就走了。")), binding="first_clinic", when=real_clinic,
        completion=(set_flag("ch1_grey_cloth_examined"),), next_scene="ch1_t_clinic_cloth_decide",
        staging="真托盤固定、杯旁壓灰布，不穿杯底；查看段只看、不給物。")
    source.add("ch1_t_clinic_cloth_decide", "O04", (("rin", "也沒寫名字。"),),
        binding="first_clinic", when=all_of(real_clinic, flag("ch1_grey_cloth_examined")),
        options=(Option("take", "收起布角", "ch1_t_clinic_cloth_take", "把杯子挪開，收起布角，茶留在原處。"),
                 Option("leave", "留在托盤", "ch1_t_clinic_cloth_leave", "不拿走布角，托盤保持原樣。")))
    source.add("ch1_t_clinic_cloth_take", "O04", (("rin", "那就當作沒人要的。"),
        ("lamp", "欸，那是人家的。……算了，當我沒看到。")), binding="first_clinic",
        when=all_of(real_clinic, flag("ch1_grey_cloth_examined")),
        completion=(grant("ch1_grey_cloth", "first_clinic"), set_flag("has_grey_cloth")),
        staging="凜挪杯到托盤另側、真取灰布；托盤world空側和held同一整輪事務保存，非回憶收藏發獎。")
    source.add("ch1_t_clinic_cloth_leave", "O04", (("rin", "放著吧，搞不好他會回來拿。"),
        ("lamp", "嗯。電話亭在哪，門口的人會跟妳說。")), binding="first_clinic", when=flag("ch1_first_clinic_active"))


def _world_maintenance(source):
    unchecked = negate(flag("ch1_ledger_checked"))
    source.add("ch1_t_ledger_check", "O05", steps=[dict(do="world_action", id="ledger_lock_check"),
        say("rin", "封條還在，沒人動過。")], binding="ledger_box", mode="animated",
        when=unchecked, completion=(set_flag("ch1_ledger_checked"),))
    source.add("ch1_t_ledger_revisit", "O05", (("rin", "還是鎖著。"),),
        binding="ledger_box", when=flag("ch1_ledger_checked"))
    needs_service = all_of(flag("watchdog_defeated"), negate(flag("ch1_pump_case_reset")))
    source.add("ch1_t_pump_check", "O06", (("rin", "開關不動，燈也不亮。"),),
        binding="pump_service", when=needs_service,
        options=(Option("reset", "扶正機殼的開關。", "ch1_t_pump_reset", "只排掉機殼裡的積水，水坑和水閘不會變。"),
                 Option("later", "先保持原狀。", None, "不影響去保險箱，回來還能修。")))
    source.add("ch1_t_pump_reset", "O06", steps=[dict(do="world_action", id="pump_case_reset"),
        say("rin", "燈亮了。水閘還是沒動。")], binding="pump_service", mode="animated",
        when=needs_service, completion=(set_flag("ch1_pump_case_reset"),))


def _quests(source):
    def step(title, complete_flag, binding):
        return QuestStep(title, complete_flag, binding)

    source.quests = [
        Quest("ch1_meet_egret", "main", "吃完飯，上屋頂找鷺", "鷺帶來碼頭的差事。老K已留晚飯，吃完再上屋頂聽簡報。", "報酬等驗收後再對。", "ch1_heard_brief",
            (step("回廚房吃老K這次免收的晚飯", "ch1_dinner_done", "dinner"), step("上屋頂聽鷺的完整簡報", "ch1_heard_brief", "brief"))),
        Quest("ch1_take_disk", "main", "到碼頭倉庫取回資料盤", "這趟的報酬能讓晴岸那頁再多記一筆。資料盤在倉庫保險箱裡，市集今晚封路，燈會帶你走碼頭。", "拿到後送去復原館外的交接櫃驗收。", "ledger_disk_obtained",
            (step("擊倒看門狗，打開倉庫隔牆", "watchdog_defeated", "watchdog"),
             step("打開水閘，確認浮橋還在", "ch1_flood_gate_open", "flood"), step("打開保險箱，取出資料盤", "ledger_disk_obtained", "disk_pickup")),
            ("ch1_heard_brief",), ("ch1_heard_brief",), "還沒聽完差事。", "上屋頂找鷺，聽完回程安排。", completion_requires_steps=True),
        Quest("ch1_handoff_disk", "main", "把資料盤交到館外交接櫃", "從倉庫上層出口走，就會到復原館外。櫃子收了盤會吐回執，明早拿它對錢。", "收好回執，800 報酬明早再算。", "ch1_handoff_done",
            (step("走上層回程，到館外櫃確認交盤", "ch1_disk_delivered", "cabinet"), step("從交接櫃取出驗收回執", "ch1_disk_receipt_taken", "cabinet"),
             step("存下批號 M17 那筆市場帳的摘要", "ch1_handoff_done", "cabinet")), ("ledger_disk_obtained",), ("ledger_disk_obtained",), "還沒有取到實體資料盤。", "回保險箱取盤；已交盤可在櫃子補印回執。"),
        Quest("ch1_close_evening", "main", "去麵攤找阿梨", "盤交出去了。阿梨下班了，找你一起吃麵。", "留不留下，都可以回家。", "ch1_supper_done",
            (step("進復原館，和吧臺的阿梨說話", "ch1_met_ali", "ali_lounge"), step("問阿梨怎麼還沒回家", "ch1_lounge_evening_done", "ali_lounge"),
             step("到麵攤決定要不要留下", "ch1_supper_done", "ali_stall")), ("ch1_handoff_done",), ("ch1_handoff_done",), "還沒決定要不要留下。", "到麵攤找阿梨。錢不夠可以先欠著。"),
        Quest("ch1_go_home", "main", "回當舖，把回執收好", "很晚了，當舖的燈還亮著。", "第一章結束，明早對回執。", "ch1_complete",
            (step("從麵攤回當舖，和老K說話", "ch1_home_done", "home"), step("把回執收好，結束今晚", "ch1_complete", "home")),
            ("ch1_supper_done",), ("ch1_supper_done",), "還沒跟阿梨道別。", "先到麵攤找阿梨。"),
        Quest("ch1_next_morning", "main", "明早核對回執與市集附件", "原盤已交，摘要顯示代收缺付款附件。鷺約好明早核對800報酬與80抽成。", "淨額720只在次晨確認後入帳。", "ch2_previous_job_settled",
            (step("次晨在當舖核對交盤回執與報酬", "ch2_previous_job_settled", "next_morning"),), ("ch1_complete",), ("ch1_complete",), "這個版本尚未包含第二章。", "第一章進度已保存；待正式第二章入口繼續。"),
        Quest("sq8_ch1_labels", "side", "讀老K留下的四張標籤", "貨架上有沒賣出的舊物，老K還記得它們在等誰。", "四張標籤都記下了，東西仍留在當舖。", "sq8_first_labels_done",
            tuple(step(f"讀{label}的標籤", f"ch1_label_{name}_seen", f"label_{name}") for name, label in (("watch", "懷錶"), ("guitar", "吉他"), ("raincoat", "雨衣"), ("fare", "船錢罐"))), ("ch1_labels_started",)),
        Quest("sq2_ch1_sunday", "side", "問鷺為什麼留著週日", "鷺今晚不一起去，也沒說要去哪裡。", "記下她週日不接案。", "asked_egret_sunday",
            (step("在屋頂問鷺今晚與週日的事", "asked_egret_sunday", "brief"),), ("ch1_sunday_accepted",), ("ch1_heard_brief",), "還沒有聽差事。", "先聽簡報，之後可選擇追問。"),
        Quest("sq5_ch1_voice", "side", "問燈為什麼像電話亭錄音", "電話亭的錄音，聽起來跟耳機裡的燈很像。", "燈的反應，記在本子裡。", "sq5_lamp_voice_noticed",
            (step("聽完電話亭的錄音再問燈", "ch1_lamp_voice_asked", "voice"), step("再問一次錄音是不是他，或先不問", "sq5_lamp_voice_noticed", "voice")),
            ("ch1_voice_accepted",), ("ch1_recording_heard",), "還沒有實際聽過亭子錄音。", "在安全電話亭聽錄音，不需要再死一次。"),
        Quest("sq6_ch1_cloth", "side", "看看診間茶杯邊的灰布", "送凜來的人留下熱茶，布角沒有名字。你可以收起，也可以留下。", "實際收起後保留灰布，不自動知道送來的人。", "has_grey_cloth",
            (step("初次建檔時查看托盤，選擇收布", "has_grey_cloth", "first_clinic"),), ("ch1_grey_cloth_examined",)),
        Quest("sq1_ch1_supper", "side", "留下吃麵，聽阿梨說自己的事", "阿梨下班了，外面那攤留了一碗麵給她。", "阿梨告訴你之後，把住處和敲門暗號記進本子。", "sq1_first_supper_done",
            (step("答應阿梨，留下來吃麵", "ch1_supper_meal_done", "ali_stall"), step("聽她把話說完，記下她的住址", "sq1_first_supper_done", "ali_stall")), ("ch1_lounge_evening_done",)),
    ]


def build_source() -> ProductionSource:
    source = ProductionSource()
    source.speakers = {
        "terminal": {"name": "交接櫃", "color": "#9ad7ff", "portrait": "res://art/portraits/system.png", "formal": True},
        "label": {"name": "標籤", "color": "#ded5b0", "portrait": "res://art/portraits/system.png", "formal": True},
    }
    _bindings(source)
    _documents(source)
    _transactions(source)
    _opening(source)
    _handoff(source)
    _ali_meeting(source)
    _evening(source)
    _supper_choice(source)
    _leave(source)
    _stay(source)
    _clinic_and_home(source)
    _optional(source)
    _world_maintenance(source)
    _quests(source)
    return source


NATIVE_STEPS = frozenset({"scene", "letterbox", "camera", "actor", "pose", "gesture", "move", "face", "remove", "say", "narrate", "title", "fx", "sfx", "wait", "fade", "transition", "end", "reach", "prop", "prop_move", "prop_hold", "prop_release", "prop_visible", "world_action"})
CAPABILITIES = frozenset({
    "scene_preconditions_v1", "explicit_decisions_v1", "whole_scene_atomic_results_v1",
    "canonical_account_predicates_v1", "manual_item_transfer_v1",
    "resolved_interaction_bindings_v1", "quest_nonmap_targets_v1",
    "truthful_restoration_facts_v1", "safe_scene_continuation_v1", "atomic_world_item_results_v1",
})


def _condition_flags(expression):
    if not isinstance(expression, dict) or not expression:
        return []
    if "flag" in expression:
        return [expression["flag"]]
    if "not" in expression:
        return _condition_flags(expression["not"])
    return [name for key in ("all", "any") for child in expression.get(key, []) for name in _condition_flags(child)]


def _condition_receipts(expression):
    if not isinstance(expression, dict) or not expression:
        return []
    if "receipt" in expression:
        return [expression["receipt"]]
    if "not" in expression:
        return _condition_receipts(expression["not"])
    return [name for key in ("all", "any") for child in expression.get(key, []) for name in _condition_receipts(child)]


def _condition_errors(expression, where):
    if not isinstance(expression, dict):
        return [f"{where}: condition must be a dictionary"]
    if not expression:
        return []
    if set(expression) == {"flag", "equals"} and isinstance(expression["flag"], str) and expression["flag"]:
        return []
    if set(expression) == {"account", "equals"} and expression["account"] == "ch1_lounge" and expression["equals"] in {"none", "open200", "paid200", "owed200", "gifted200"}:
        return []
    if set(expression) == {"item"} and expression["item"] in {"ch1_data_disk", "ch1_grey_cloth", "ch1_delivery_receipt", "ch1_market_summary"}:
        return []
    if set(expression) == {"receipt", "status"} and isinstance(expression["receipt"], str) and expression["receipt"].startswith("ch1.") and expression["status"] == "recorded":
        return []
    if set(expression) == {"not"}:
        return _condition_errors(expression["not"], where + ".not")
    for key in ("all", "any"):
        if set(expression) == {key} and isinstance(expression[key], list) and expression[key]:
            return [problem for i, child in enumerate(expression[key]) for problem in _condition_errors(child, f"{where}.{key}[{i}]")]
    return [f"{where}: unknown/invalid condition {expression!r}; never treat as eligible"]


def validate_source(source: ProductionSource) -> list[str]:
    """Meaningful CPU source checks; not StoryLint, engine or save/load tests."""
    problems = []
    try:
        contracts = story_contracts.load_records()
    except ValueError as error:
        return [str(error)]
    try:
        npc = story_contracts.validate_author_bindings(source, "res://data/story/ch1_kasa.json")
        for ident in npc:
            segment = source.segments[ident]
            if (segment.completion or any(option.intent for option in segment.options)) and ident not in contracts:
                problems.append(f"res://data/story/ch1_kasa.json/scenes/{ident}: NPC effects/intent require an independent catalog contract")
    except ValueError as error:
        problems.append(str(error))
    producers = source.producer_index()
    sections = {segment.section for segment in source.segments.values()}
    required = {f"F{i:02}" for i in range(1, 10)} | {f"O{i:02}" for i in range(1, 5)}
    if not required.issubset(sections):
        problems.append(f"missing approved script sections: {sorted(required - sections)}")
    if len(source.quests) != 11 or sum(q.kind == "main" for q in source.quests) != 6:
        problems.append("approved quest semantics must contain six main plus five side quests")
    known_items = {"ch1_data_disk", "ch1_grey_cloth"} | set(source.documents)
    for segment in source.segments.values():
        where = segment.id
        if segment.binding not in source.bindings:
            problems.append(f"{where}: unresolved author binding id {segment.binding}")
        problems.extend(_condition_errors(segment.when, where))
        for name in _condition_receipts(segment.when):
            if name not in source.transactions:
                problems.append(f"{where}: receipt {name} has no canonical resource")
        references = _condition_flags(segment.when)
        spoken = [entry for entry in segment.steps if entry.get("do") == "say"]
        limit = {"radio": 2, "bubbles": 4, "dialogue": 8, "animated": 16}.get(segment.mode)
        if limit is None or len(spoken) > limit:
            problems.append(f"{where}: {len(spoken)} lines exceeds {segment.mode} limit {limit}")
        for index, entry in enumerate(segment.steps):
            if entry.get("do") not in NATIVE_STEPS:
                problems.append(f"{where}.steps[{index}]: unknown presentation handler {entry.get('do')}")
            if entry.get("do") == "say":
                maximum = 30 if segment.mode == "bubbles" else 56
                if not entry.get("text") or len(entry["text"]) > maximum:
                    problems.append(f"{where}.steps[{index}]: text exceeds {maximum} characters")
                if entry.get("speaker") not in {"rin", "old_k", "egret", "lamp", "ali", "terminal", "label"}:
                    problems.append(f"{where}.steps[{index}]: unknown speaker")
        targets = [segment.next_scene] if segment.next_scene else []
        if segment.options and not 2 <= len(segment.options) <= 4:
            problems.append(f"{where}: decisions require two to four explicit choices")
        if len({option.id for option in segment.options}) != len(segment.options):
            problems.append(f"{where}: duplicate option id")
        for option in segment.options:
            if not option.text or len(option.text) > 56 or not option.explanation:
                problems.append(f"{where}/{option.id}: missing or oversized choice text")
            if option.target:
                targets.append(option.target)
            references.extend(_condition_flags(option.when))
            problems.extend(_condition_errors(option.when, f"{where}/{option.id}"))
            for name in _condition_receipts(option.when):
                if name not in source.transactions:
                    problems.append(f"{where}/{option.id}: unknown receipt {name}")
            intent_problem = story_contracts.validate_intent(segment.id, option, contracts)
            if intent_problem:
                problems.append(intent_problem)
        for target in targets:
            if target not in source.segments:
                problems.append(f"{where}: next/option target {target} missing")
        for operation in segment.completion:
            kind, ident = operation.get("kind"), operation.get("id")
            if kind == "flag":
                if ident == "ch2_previous_job_settled":
                    problems.append(f"{where}: chapter1 cannot settle chapter2 job")
            elif kind == "transaction":
                if ident not in source.transactions:
                    problems.append(f"{where}: transaction {ident} not registered in source")
                elif source.transactions[ident]["caller"] != "chapter1":
                    problems.append(f"{where}: chapter1 invokes later/chapter2 transaction {ident}")
            elif kind in {"item_acquire", "item_transfer"}:
                if ident not in known_items:
                    problems.append(f"{where}: unknown item {ident}")
                if kind == "item_acquire" and ident == "ch1_data_disk":
                    problems.append(f"{where}: real disk must originate at world pickup, never scene reward")
                if operation.get("source_binding") not in (None, *source.bindings):
                    problems.append(f"{where}: unknown physical item source binding")
                if kind == "item_acquire" and ident == "ch1_grey_cloth" and operation.get("source_binding") != "first_clinic":
                    problems.append(f"{where}: gray cloth requires real clinic tray consumption")
            else:
                problems.append(f"{where}: unknown completion operation {kind}")
        for name in references:
            if name not in producers:
                problems.append(f"{where}: flag {name} has no declared producer")
    for name, condition in source.derived_flags.items():
        problems.extend(_condition_errors(condition, f"derived:{name}"))
        for dependency in _condition_flags(condition):
            if dependency not in producers or dependency == name:
                problems.append(f"derived:{name}: unresolved/self-dependent producer {dependency}")
        for dependency in _condition_receipts(condition):
            if dependency not in source.transactions:
                problems.append(f"derived:{name}: unknown canonical receipt {dependency}")
    quest_ids = set()
    for quest in source.quests:
        if quest.id in quest_ids:
            problems.append(f"{quest.id}: duplicate quest")
        quest_ids.add(quest.id)
        if len(quest.title) > 16 or not quest.title or quest.kind not in {"main", "side"}:
            problems.append(f"{quest.id}: title/kind budget invalid")
        if not quest.background or not quest.reward or not quest.steps:
            problems.append(f"{quest.id}: missing complete player-facing quest description")
        if quest.requires_flags and (not quest.blocked_reason or not quest.suggestion):
            problems.append(f"{quest.id}: no blocked explanation/suggestion")
        names = [quest.complete_flag, *quest.visible_flags, *quest.requires_flags]
        for step in quest.steps:
            names.append(step.complete_flag)
            if not step.title or len(step.title) > 28 or step.binding not in source.bindings:
                problems.append(f"{quest.id}: invalid step title/binding {step.title}")
        for name in names:
            if name not in producers:
                problems.append(f"{quest.id}: missing flag producer {name}")
    for name, document in source.documents.items():
        if not all(document.get(key) for key in ("name", "description", "body", "icon")) or len(document["body"]) > 220:
            problems.append(f"{name}: incomplete/oversized StoryItemData text")
    for name, definition in source.transactions.items():
        if not definition.get("resource", "").startswith("res://data/story_transactions/") or not name.startswith("ch1."):
            problems.append(f"{name}: missing canonical NE-231 resource reference")
        if any(key in definition for key in ("cash_delta", "credits_delta", "from", "to", "wallet", "receipt")):
            problems.append(f"{name}: duplicate monetary/receipt truth in authoring registry")
        for status, scene in definition.get("on_failure", {}).items():
            if status != "insufficient_credits" or scene not in source.segments:
                problems.append(f"{name}: unsupported failure status/scene {status}/{scene}")
    return problems


class ProductionNotReady(RuntimeError):
    pass


class ProductionBackend(Protocol):
    """Implement once the real runtime owners hand over their tested interfaces.

    No CLI switch accepts pretend capabilities or fixture locations.  A verified
    backend must compile predicates/results/decisions and report actual producer
    and interaction bindings for continuity/navigation review.
    """
    def capabilities(self) -> set[str]: ...
    def binding_errors(self, source: ProductionSource) -> list[str]: ...
    def compile_story(self, source: ProductionSource, base_document: dict) -> dict: ...


def compile_production(source: ProductionSource, backend: ProductionBackend | None = None, base_document: dict | None = None) -> dict:
    errors = validate_source(source)
    if errors:
        raise ValueError("\n".join(errors))
    missing = CAPABILITIES - (backend.capabilities() if backend is not None else set())
    if missing:
        raise ProductionNotReady("Formal export refused: runtime backend missing " + ", ".join(sorted(missing)))
    errors = backend.binding_errors(source)
    if errors:
        raise ProductionNotReady("Formal export refused: " + "\n".join(errors))
    if base_document is None:
        raise ProductionNotReady("Formal export refused: retained chapter presentation source missing")
    # Returning a dictionary is not publishing it.  The integration owner must
    # validate generated engine JSON before the CLI writes the loaded path.
    return backend.compile_story(source, base_document)


def source_report(source: ProductionSource) -> dict:
    errors = validate_source(source)
    script_path = Path(__file__).resolve().parents[2] / SCRIPT
    return {
        "author_source": SCRIPT,
        "author_source_sha256": hashlib.sha256(script_path.read_bytes()).hexdigest(),
        "entry_contract": ENTRY_CONTRACT,
        "sections": sorted({s.section for s in source.segments.values()}),
        "segments": len(source.segments), "explicit_decision_segments": sum(bool(s.options) for s in source.segments.values()),
        "quest_semantics": len(source.quests), "published_quests": 0,
        "producer_index": source.producer_index(), "source_errors": errors,
        "result_producers": source.result_producer_index(), "account_receipt_projections": ACCOUNT_RECEIPTS,
        "runtime_backend_required": sorted(CAPABILITIES),
        "pending_bindings": {name: binding.pending for name, binding in source.bindings.items() if binding.pending},
        "unlocated_semantics": [q.id for q in source.quests if any(source.bindings[s.binding].location_candidate is None for s in q.steps)],
        "runtime_verified": False,
    }

