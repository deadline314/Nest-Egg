"""ST-9：把第一章作者來源（ch1_closure.py）轉成遊戲讀取的 data/story/ch1_kasa.json。

規則（執行期契約見 core/story_outcomes.gd 與 autoload/story.gd）：
- 段落的 when 原樣成為場景的前置條件；結果（旗標、取得、交出、交易）成為 results，只在整段播完時一起生效。
- 有選項的段落成為「疊加動畫」場景：台詞後接一個選擇步驟，選項帶 when、意圖旗標與接續 target；
  略過演出時套用 default，而 default 一律是不做不可逆決定的「先返回」類選項。
- 三句以上的對話保留 dialogue；一兩句的回訪若每句 ≤30 字且非接續段落，改成地圖氣泡；其餘用疊加動畫。
- 每個人物或物件入口是一個分派場景：依劇本的階段順序挑第一個成立的段落；可選話題收進最後的「話題」選擇。
- 任務只發布有真實地圖位置、玩家走得到的目標；需要第二章入口或只在初次建檔舞台出現的語義不發布成地圖任務。

本檔不讀寫存檔、不送旗標，只產生資料；執行 `python3 tools/story/ch1_runtime_backend.py` 會覆寫 ch1_kasa.json 與舞台。
"""
from __future__ import annotations

import copy
import story_contracts
import json
import os
import sys
from pathlib import Path

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/story"))

import build_ch1_story as legacy  # noqa: E402
import dinner_staging  # noqa: E402
import kitchen_staging  # noqa: E402
import meal_staging  # noqa: E402
import shop_staging  # noqa: E402
import hand_grips  # noqa: E402
import key_lines  # noqa: E402
import story_i18n  # noqa: E402
import story_moods  # noqa: E402
from ch1_closure import build_source, choice_ui_fields, validate_source  # noqa: E402
import prologue_source  # noqa: E402
import ch1_opening  # noqa: E402
import ch1_recorder  # noqa: E402

OUT = ROOT / "data/story/ch1_kasa.json"
BUBBLE_MAX_CHARS = 30
BUBBLE_MAX_LINES = 4
DIALOGUE_MIN_LINES = 3
# 舊稿裡被正式稿取代的場景。
SUPERSEDED_LEGACY = {"ch1_t_ali_2", "ch1_t_ali_3"}
# 任務的公開時機：第一章的第一個目標在序章結束（或略過）後才出現，序章期間只看得到序章的目標。
EXTRA_VISIBLE = {"ch1_meet_egret": ["ch1_prologue_exit"]}

# 人物／物件入口的階段順序：越前面越優先（劇本的主線節點先於回訪）。
DISPATCH_PHASES = {
    "ledger_box": ["ch1_t_ledger_check", "ch1_t_ledger_revisit"],
    "pump_service": ["ch1_t_pump_check"],
    "cabinet": ["ch1_t_handoff_accept", "ch1_t_handoff_receipt", "ch1_t_handoff_summary", "ch1_t_handoff_revisit"],
    "brief": ["ch1_t_egret_1", "ch1_t_egret_sunday", "ch1_t_egret_sunday_prompt", "ch1_t_egret_sunday_revisit"],
    "ali_lounge": ["ch1_t_ali_meet_booth", "ch1_t_ali_meet_clinic", "ch1_t_ali_meet_no_death", "ch1_t_ali_meet_unknown",
                   "ch1_t_ali_name", "ch1_t_ali_2_ordered", "ch1_t_ali_2_sit", "ch1_t_ali_evening_close", "ch1_t_ali_evening_revisit"],
    "ali_stall": ["ch1_t_supper_choice_ordered", "ch1_t_supper_choice_none", "ch1_t_supper_leave_options", "ch1_t_supper_leave_none",
                  "ch1_t_supper_host_prompt", "ch1_t_supper_host_none_prompt", "ch1_t_supper_stay_meal", "ch1_t_supper_stay_address",
                  "ch1_t_supper_leave_revisit_paid200", "ch1_t_supper_leave_revisit_owed200", "ch1_t_supper_leave_revisit_none",
                  "ch1_t_supper_stay_revisit", "ch1_t_ali_4"],
    **{f"label_{n}": [f"ch1_t_label_{n}", f"ch1_t_label_{n}_revisit"] for n in ("watch", "guitar", "raincoat", "fare")},
    "voice": ["ch1_t_lamp_voice_prompt", "ch1_t_lamp_voice_second_prompt", "ch1_t_lamp_voice_revisit"],
}
# 可選話題「中樞」：replace 指定的入口段落被中樞取代；中樞先說 lines_from 的台詞，再列話題與 extra 選項，
# 話題播完回到中樞，選「先這樣」結束。
OPTIONAL_TOPICS = {
    "brief": {"replace": ["ch1_t_egret_sunday_revisit"], "lines_from": "ch1_t_egret_sunday_revisit", "prompt": "還想問鷺什麼？",
              "topics": [("ch1_t_egret_brief_revisit", "再問一次回程跟交接櫃。")], "extra": []},
    "ali_lounge": {"replace": ["ch1_t_ali_2_ordered", "ch1_t_ali_2_sit"], "lines_from": None, "prompt": "想和阿梨聊什麼？",
                   "topics": [("ch1_t_ali_death_topic", "聊今天復原的事。"), ("ch1_t_ali_late_topic", "聊這麼晚怎麼還在外面。")],
                   "extra": [{"id": "evening", "text": "問她店裡今晚的事。", "explanation": "聊完阿梨會準備下班。",
                              "target": "ch1_dispatch_ali_evening"}],
                   "extra_dispatch": {"ch1_dispatch_ali_evening": ["ch1_t_ali_2_ordered", "ch1_t_ali_2_sit"]}},
}
# 劇本中由真實服務推出、不存檔的事實（StoryOutcomes.runtime_facts 的提供者）。
RUNTIME_FACTS = {
    "ch1_zero_true_deaths": "deaths_zero",
    "ch1_true_death_record_known": "always",
    "ch1_booth_registered": "checkpoint_registered",
    "ch1_first_clinic_active": "context:first_clinic",
}
# 由正式帳務與旗標推出、每段結果後重算的旗標（任務與條件都讀得到）。
EXTRA_DERIVED = {
    "ch1_supper_can_rechoose": {"all": [
        {"any": [{"account": "ch1_lounge", "equals": "none"}, {"account": "ch1_lounge", "equals": "open200"}]},
        {"not": {"flag": "ch1_supper_host_accepted", "equals": True}},
        {"not": {"flag": "ch1_supper_meal_done", "equals": True}},
        {"not": {"flag": "ch1_supper_done", "equals": True}}]},
    **ch1_opening.DERIVED,
    "ch2_previous_job_settled": {"receipt": "ch1.commission.settled", "status": "recorded"},
}
# 真實世界事件的旗標由產生它的資料寫入：關卡的機關頻道（tools/level/build_ch1.py 的 STORY channels_done／channels_cleared）
# 與物品的 acquire_flag（ch1_data_disk → ledger_disk_obtained），一起走路的人走出門時也寫一個（地圖的 walk_along）。這裡只登記預設值。
WORLD_FLAGS = ("ch1_street_route_open", "watchdog_defeated", "ch1_flood_gate_open", "ledger_disk_obtained", "ch1_ali_walked_out",
               # supper_guard.gd 寫入
               "ch1_noodle_guard_down")
# 章節資訊：章末卡的下一步提示，與結算畫面說明這一版收錄到哪裡（進度已保存，不偽裝成已有第二章）。
CHAPTER_EXTRA = {
    "teaser": "老K說要下樓看漏水。水聲停了很久，他還沒上來。",
    "release_note": "進度已保存。",
}
# 一般死亡依本輪累計次數選序列；初次建檔已計入第一次死亡，之後首次回電話亭就用第二次的簡化版。
# 錄音的「再來一次，沒關係」→ 一個呼吸後燈說「歡迎回來」→ 狀態列 → 記憶卡；之後縮短，再之後可略過。
DEATH_SEQUENCES = [
    {"min_deaths": 1, "skippable": False, "steps": [
        {"kind": "line", "speaker": "voice", "text": "再來一次，沒關係。", "time": 2.2},
        {"kind": "line", "speaker": "lamp", "text": "歡迎回來。沒事，妳在亭子裡。", "time": 1.8},
        {"kind": "status", "text": "復原完成，復原費已從身上的信用點扣除。", "time": 1.6},
        {"kind": "card", "time": 2.4}]},
    {"min_deaths": 2, "skippable": False, "steps": [
        {"kind": "line", "speaker": "lamp", "text": "歡迎回來。路我幫妳記著。", "time": 1.2},
        {"kind": "status", "text": "復原完成，復原費已結算。", "time": 1.0},
        {"kind": "card", "time": 1.2}]},
    {"min_deaths": 3, "skippable": True, "steps": [
        {"kind": "line", "speaker": "lamp", "text": "好，再來一次。", "time": 0.9},
        {"kind": "card", "time": 0.8}]},
]
# 第一次在電話亭備份（或初次建檔登記）時播放的錄音；播完才算聽過。
BOOTH_RECORDING = "ch1_t_booth_recording"
# 亭子自己會顯示「已備份」與話筒裡的「再來一次，沒關係。」（NE-494），錄音只留亭子沒有的那一句：是天穹在提供這個服務。
BOOTH_RECORDING_SCENE = {"mode": "radio", "set_flags": ["ch1_recording_heard"], "lines": [
    {"speaker": "voice", "text": "歡迎使用天穹備份服務。", "delay": 2.0}]}   # 等亭子的勾號與「已備份」演完再出聲（NE-494）
# 只在初次建檔舞台或第二章入口才成立、沒有地圖位置的任務語義，不發布成地圖任務。
UNPUBLISHED_QUESTS = {"ch1_next_morning", "sq6_ch1_cloth"}
# 任務步驟的真實格位（角色腳底所在格；入口物件或人物站的位置）。
## 任務步驟的地圖位置：指向完成這一步的人物、物件、機關或觸發點所在的格子（角色腳底那一格）。
## 關卡改了位置要一起改；tests/suite/test_ch1_map.gd 會逐步核對格子上真的是那個東西。
QUEST_LOCATIONS = {
    "dinner": ("pawnshop", 82, 19), "brief": ("rooftop", 54, 49), "street_clear": ("street", 167, 36),
    "watchdog": ("warehouse", 58, 48), "flood": ("warehouse", 123, 54), "disk_pickup": ("vault", 40, 28),
    "cabinet": ("handoff", 18, 19), "ali_lounge": ("lounge", 30, 19), "ali_stall": ("stall", 20, 19),
    "home": ("pawnshop_dawn", 74, 19), "voice": ("booth_alley", 29, 19),
    "label_watch": ("pawnshop", 34, 19), "label_guitar": ("pawnshop", 48, 19),
    "label_raincoat": ("pawnshop", 36, 19), "label_fare": ("pawnshop", 38, 19),
}
LEVEL = "res://data/levels/ch1_%s.tres"


class CompileError(ValueError):
    pass


def _say_lines(steps):
    return [{"speaker": s["speaker"], "text": s["text"]} for s in steps if s.get("do") == "say"]


def _results(segment):
    ops = []
    for op in segment.completion:
        kind = op["kind"]
        if kind == "flag":
            ops.append({"kind": "flag", "id": op["id"], "value": op["value"]})
        elif kind in ("item_acquire", "item_transfer", "transaction"):
            ops.append({"kind": kind, "id": op["id"]})
        else:
            raise CompileError(f"{segment.id}: 不支援的結果種類 {kind}")
    return ops


def _choice_step(segment, source):
    options = []
    default = None
    for option in segment.options:
        entry = {"id": option.id, "text": option.text, "explanation": option.explanation}
        if option.when:
            entry["when"] = copy.deepcopy(option.when)
        intent = {op["id"]: op["value"] for op in option.intent if op["kind"] == "flag"}
        if len(intent) != len(option.intent):
            raise CompileError(f"{segment.id}.{option.id}: 選項只能帶可逆的意圖旗標")
        if intent:
            entry["set_flags"] = intent
        if option.target:
            if option.target not in source.segments:
                raise CompileError(f"{segment.id}.{option.id}: 接續段落不存在 {option.target}")
            entry["target"] = option.target
        options.append(entry)
    # 略過演出時套用的預設：先找「先返回」（沒有接續），再找只寫可逆旗標的接續；交易、交付或取物一律不當預設。
    def reversible(target_id):
        target = source.segments.get(target_id)
        return target is None or all(op["kind"] == "flag" for op in target.completion)

    for option in segment.options:
        if option.target is None:
            default = option.id
            break
    if default is None:
        for option in reversed(segment.options):
            if reversible(option.target):
                default = option.id
                break
    if default is None:
        raise CompileError(f"{segment.id}: 找不到安全的預設選項")
    # 選擇時對話框會收起：把這段最後一句（通常是價格、確認內容）留在選擇提示上，邊看邊決定。
    says = [s for s in segment.steps if s.get("do") == "say"]
    prompt = "請選擇接下來的行動。"
    if says:
        prompt = says[-1]["text"]
    return {"do": "choice", "text": prompt, "default": default, "options": options,
            **choice_ui_fields(segment, source.documents)}


def _presentation_targets(source):
    """必須在鎖操作的演出裡播放的段落：人物／物件入口的段落（玩家主動對話）、被選項或演出接續帶進來的段落，
    以及自己會接續到下一段的段落。地圖觸發的短句才用氣泡或通訊。"""
    targets = set()
    talk_bindings = {b for b in DISPATCH_PHASES} | {"first_clinic", "home"}
    for segment in source.segments.values():
        if segment.binding in talk_bindings and segment.mode not in ("radio", "bubbles"):
            targets.add(segment.id)
        for option in segment.options:
            if option.target:
                targets.add(option.target)
        if segment.next_scene and segment.mode not in ("radio", "bubbles"):
            targets.update((segment.id, segment.next_scene))
    return targets


def _bubble_ok(lines):
    return len(lines) <= BUBBLE_MAX_LINES and all(len(line["text"]) <= BUBBLE_MAX_CHARS for line in lines)


def _compile_segment(segment, source, inside_presentation, base_scene):
    scene = {}
    results = _results(segment)
    lines = _say_lines(segment.steps)
    if segment.options:
        steps = [copy.deepcopy(s) for s in segment.steps] + [_choice_step(segment, source)]
        scene.update(mode="animated", overlay=True, steps=steps)
    elif segment.mode == "animated":
        steps = [copy.deepcopy(s) for s in segment.steps]
        if base_scene and not any(s.get("do") == "scene" for s in steps) and any(s.get("do") == "scene" for s in base_scene.get("steps", [])):
            # 作者只寫台詞時沿用已量測的舞台：開頭的佈景／演員／光影與結尾的收勢都來自原演出。
            base_steps = base_scene["steps"]
            first_say = next(i for i, s in enumerate(base_steps) if s.get("do") == "say")
            last_say = max(i for i, s in enumerate(base_steps) if s.get("do") == "say")
            steps = copy.deepcopy(base_steps[:first_say]) + steps + copy.deepcopy(base_steps[last_say + 1:])
        scene.update(mode="animated", steps=steps)
        if not any(s.get("do") == "scene" for s in steps):
            scene["overlay"] = True
        for key in ("budget", "pose_policy"):
            if base_scene and key in base_scene:
                scene[key] = base_scene[key]
        if segment.budget:   # 自己帶舞台的正式過場
            scene.update(budget=segment.budget, pose_policy="supported")
    elif segment.mode in ("radio", "bubbles"):
        scene.update(mode=segment.mode, lines=lines)
        if segment.follows:
            scene["follows"] = True
    elif len(lines) >= DIALOGUE_MIN_LINES:
        scene.update(mode="dialogue", lines=lines)
    elif not inside_presentation and not any(op["kind"] != "flag" for op in results) and _bubble_ok(lines):
        scene.update(mode="bubbles", lines=lines)
    else:
        scene.update(mode="animated", overlay=True, steps=[copy.deepcopy(s) for s in segment.steps])
    if segment.when:
        scene["when"] = copy.deepcopy(segment.when)
    if results:
        scene["results"] = results
    for op in segment.completion:
        failure = source.transactions.get(op["id"], {}).get("on_failure") if op["kind"] == "transaction" else None
        if failure:
            scene["on_failure"] = dict(failure)
    if segment.next_scene:
        scene["then"] = segment.next_scene
    if segment.skip_then:
        scene["skip_then"] = segment.skip_then
    # Main owns durable completion of the automatic home boundary. This limited
    # flag policy does not advertise the future atomic item/money coordinator.
    if segment.binding == "home" and scene.get("mode") == "animated" and results and all(op["kind"] == "flag" for op in results) and not segment.options and not segment.next_scene:
        scene["completion_policy"] = "main_flags_v1"
    if segment.id == "ch1_b_dinner_food":
        scene["completion_policy"] = "main_terminal_results_v1"
    # Existing physical cabinet adapter, not a catalog-granted destination.
    if segment.id == "ch1_t_handoff_accept":
        for authored in segment.completion:
            if authored["kind"] == "item_transfer" and authored.get("destination") != "dock_commission_cabinet":
                raise CompileError(f"{segment.id}: transfer differs from original physical cabinet binding")
        for op in scene.get("results", []):
            if op["kind"] == "item_transfer":
                op["destination"] = "ch1_handoff_cabinet"
    if segment.id in {"ch1_c09_wake", "ch1_t_clinic_cloth_look"}:
        scene["completion_policy"] = "main_flags_continuation_v1"
    if segment.id in {"ch1_t_clinic_cloth_take", "ch1_t_clinic_cloth_leave"}:
        scene["completion_policy"] = "main_terminal_results_v1"
    return scene


def _dispatchers(source, scenes, dispatch_phases):
    out = {}
    for binding, phases in dispatch_phases.items():
        routes = []
        for name in phases:
            if name not in scenes:
                raise CompileError(f"分派 {binding}：段落不存在 {name}")
            when = copy.deepcopy(scenes[name].get("when", {}))
            # 已經完成的節點不從入口重播：段尾把某個旗標設成完成，路線就要求它尚未成立。
            done = [{"not": {"flag": op["id"], "equals": True}} for op in scenes[name].get("results", [])
                    if op["kind"] == "flag" and op["value"] is True]
            clauses = ([when] if when else []) + done
            routes.append({"when": clauses[0] if len(clauses) == 1 else ({"all": clauses} if clauses else {}), "target": name})
        out[f"ch1_dispatch_{binding}"] = {"mode": "dispatch", "routes": routes}
    return out


def _as_presentation(scene, segment):
    """可選話題要能接回中樞，必須是鎖操作的演出；一兩句的話題改用疊加動畫。"""
    if scene.get("mode") in ("animated", "dialogue"):
        return
    steps = [{"do": "say", "speaker": l["speaker"], "text": l["text"]} for l in scene.get("lines", [])]
    keep = {k: scene[k] for k in ("when", "results") if k in scene}
    scene.clear()
    scene.update(mode="animated", overlay=True, steps=steps, **keep)


def _attach_topics(source, scenes, dispatch_phases):
    for binding, spec in OPTIONAL_TOPICS.items():
        hub_id = f"ch1_hub_{binding}"
        options = []
        for scene_id, title in spec["topics"]:
            _as_presentation(scenes[scene_id], source.segments[scene_id])
            scenes[scene_id]["then"] = hub_id
            option = {"id": scene_id.replace("ch1_t_", ""), "text": title, "explanation": "不急，想問再問。", "target": scene_id}
            if source.segments[scene_id].when:
                option["when"] = copy.deepcopy(source.segments[scene_id].when)
            options.append(option)
        options.extend(copy.deepcopy(spec["extra"]))
        options.append({"id": "leave", "text": "先聊到這裡，我還有事。", "explanation": "結束對話，之後可以再來。"})
        if len(options) > 4:
            raise CompileError(f"{hub_id}：選項超過 4 個")
        lines = _say_lines(source.segments[spec["lines_from"]].steps) if spec["lines_from"] else []
        replaced = [scenes[name].get("when", {}) for name in spec["replace"]]
        hub = {"mode": "animated", "overlay": True, "steps": [
            {"do": "say", "speaker": l["speaker"], "text": l["text"]} for l in lines] + [
            {"do": "choice", "text": spec["prompt"], "default": "leave", "options": options}]}
        when = replaced[0] if len(replaced) == 1 else {"any": replaced}
        if when:
            hub["when"] = copy.deepcopy(when)
        scenes[hub_id] = hub
        for dispatch_id, targets in spec.get("extra_dispatch", {}).items():
            scenes[dispatch_id] = {"mode": "dispatch", "routes": [
                {"when": copy.deepcopy(scenes[t].get("when", {})), "target": t} for t in targets]}
        phases = dispatch_phases[binding]
        first = phases.index(spec["replace"][0])
        dispatch_phases[binding] = phases[:first] + [hub_id] + [p for p in phases[first:] if p not in spec["replace"]]


CLINIC_CONTINUATIONS = ("ch1_t_clinic_tray_prompt", "ch1_t_clinic_cloth_look", "ch1_t_clinic_cloth_decide", "ch1_t_clinic_cloth_take",
                        "ch1_t_clinic_cloth_leave", "ch1_t_clinic_backup_registered", "ch1_t_clinic_backup_missing")
CLINIC_EXITS = ("ch1_t_clinic_cloth_leave",)


def _first_clinic(scenes):
    """初次建檔：建檔演出本身由死亡場景表觸發；播完接托盤與「下次在哪裡醒來」的選擇。"""
    wake = scenes["ch1_c09_wake"]
    wake["context_facts"] = ["first_clinic"]
    when = wake.get("when", {})
    clauses = when.get("all", [when]) if when else []
    clauses = [c for c in clauses if c != {"flag": "ch1_first_clinic_active", "equals": True}]
    wake["when"] = clauses[0] if len(clauses) == 1 else {"all": clauses}
    wake["then"] = "ch1_t_clinic_tray_prompt"
    tray = scenes["ch1_t_clinic_tray_prompt"]
    choice = next(s for s in tray["steps"] if s.get("do") == "choice")
    choice["options"].insert(1, {"id": "backup", "text": "問下次會在哪裡醒來。", "explanation": "問復原點怎麼算。",
                                 "target": "ch1_dispatch_clinic_backup"})
    for topic in ("ch1_t_clinic_backup_registered", "ch1_t_clinic_backup_missing"):
        scene = scenes[topic]
        if scene.get("mode") != "animated":
            steps = [{"do": "say", "speaker": l["speaker"], "text": l["text"]} for l in scene.get("lines", [])]
            when = scene.get("when")
            scene.clear()
            scene.update(mode="animated", overlay=True, steps=steps)
            if when:
                scene["when"] = when
        scene["then"] = "ch1_t_clinic_tray_prompt"
    # 托盤與灰布都還在診間：沿用建檔的舞台與凜（極短淡入，接續同一場），只有離開的那一段收黑幕。
    staging = []
    for step in wake["steps"]:
        if step.get("do") == "say":
            break
        if step.get("do") in ("scene", "actor"):
            entry = copy.deepcopy(step)
            if entry.get("do") == "scene":
                entry["fade"] = 0.25
            staging.append(entry)
    if wake["steps"] and wake["steps"][-1].get("do") == "fade":
        wake["steps"].pop()
    for ident in CLINIC_CONTINUATIONS:
        scene = scenes[ident]
        scene.pop("overlay", None)
        scene["steps"] = copy.deepcopy(staging) + scene["steps"]
        scene["pose_policy"] = wake.get("pose_policy", "supported")
        if ident == "ch1_t_clinic_cloth_take":
            import clinic_staging
            scene["steps"].extend(clinic_staging.actions())
        if ident in CLINIC_EXITS or ident == "ch1_t_clinic_cloth_take":
            scene["steps"].append({"do": "fade", "to": 1.0, "time": 0.8})
    scenes["ch1_dispatch_clinic_backup"] = {"mode": "dispatch", "routes": [
        {"when": copy.deepcopy(scenes[t].get("when", {})), "target": t}
        for t in ("ch1_t_clinic_backup_registered", "ch1_t_clinic_backup_missing")]}


def _quests(source):
    quests = []
    for q in source.quests:
        if q.id in UNPUBLISHED_QUESTS:
            continue
        steps = []
        for step in q.steps:
            if step.binding not in QUEST_LOCATIONS:
                raise CompileError(f"任務 {q.id}：步驟「{step.title}」沒有真實地點 {step.binding}")
            level, x, y = QUEST_LOCATIONS[step.binding]
            steps.append({"title": step.title, "complete_flag": step.complete_flag, "location": {"level": LEVEL % level, "cell": [x, y]}})
        quest = {"id": q.id, "kind": q.kind, "title": q.title, "background": q.background, "reward": q.reward,
                 "complete_flag": q.complete_flag, "steps": steps}
        visible = list(q.visible_flags) + EXTRA_VISIBLE.get(q.id, [])
        if visible:
            quest["visible_flags"] = visible
        if q.completion_requires_steps:
            quest["completion_requires_steps"] = True
        if q.requires_flags:
            quest["requires_flags"] = list(q.requires_flags)
            quest["blocked_reason"] = q.blocked_reason
            quest["suggestion"] = q.suggestion
        quests.append(quest)
    return quests


def _defaults(source, scenes):
    out = dict(source.flag_defaults)
    for scene in scenes.values():
        for op in scene.get("results", []):
            if op["kind"] == "flag":
                out.setdefault(op["id"], "unset" if isinstance(op["value"], str) else False)
        for entry in _walk(scene.get("steps", [])):
            for name, value in entry.get("set_flags", {}).items() if isinstance(entry.get("set_flags"), dict) else ():
                out.setdefault(name, "unset" if isinstance(value, str) else False)
    for name in (*WORLD_FLAGS, *ch1_opening.FLAGS, *ch1_recorder.FLAGS):
        out.setdefault(name, False)
    out.setdefault("ch1_recording_heard", False)
    out.setdefault("ch1_watchdog_losses", 0)   # 輸給看門狗幾次（下面的 cause_counters）
    out.setdefault("ch1_booth_restoration_done", False)
    for name in (*source.derived_flags, *EXTRA_DERIVED):
        out.setdefault(name, False)
    for name in RUNTIME_FACTS:
        out.pop(name, None)
    return out


def _walk(steps):
    for step in steps if isinstance(steps, list) else []:
        if isinstance(step, dict):
            yield step
            for key in ("options", "steps", "else_steps"):
                yield from _walk(step.get(key))


# 劇本的三場主要談話在對應場景的舞台上演（ST-9；SCRIPT_CH01 第 2.2 節：1.03 屋頂、1.11 復原館、1.12 天亮的麵攤）。
# 只有這場戲本身的段落上舞台；事後回頭找人時的一兩句回應（revisit）留在地圖上，不打斷操作。
# 縮放沿用各舞台已量測的值（build_ch1_story.SCALE：麵攤的攤車與桌凳也照 1.7 放），同舞台的人用同一個縮放，身高差由骨架決定。
# 站位：兩人面向對方；麵攤的長凳登記成座位（舞台資料的 furniture），站著的人不站進凳子裡。
LOUNGE_SCENES = ("ch1_t_ali_meet_booth", "ch1_t_ali_meet_clinic", "ch1_t_ali_meet_no_death", "ch1_t_ali_meet_unknown",
                 "ch1_t_ali_1", "ch1_t_ali_order", "ch1_t_ali_sit", "ch1_t_ali_name", "ch1_hub_ali_lounge",
                 "ch1_t_ali_death_topic", "ch1_t_ali_late_topic", "ch1_t_ali_2_ordered", "ch1_t_ali_2_sit",
                 "ch1_t_ali_evening_close")
STAGED_TALKS = {
    "roof": {
        # NE-500：劇本 C1-03 鷺坐在水塔邊。她坐在水塔左邊的電箱上、面向凜；凜站在她前面。鏡頭框住兩人與水塔。
        "stage": "ch1_rooftop", "camera": (440, 222, 1.25),
        "cast": (("egret", "egret", 541, -1), ("rin", "rin", 458, 1)),
        "scenes": ("ch1_t_egret_1", "ch1_t_egret_sunday_prompt", "ch1_t_egret_sunday"),
        "seated": {"actor": "egret", "from": ("ch1_t_egret_1", "ch1_t_egret_sunday_prompt", "ch1_t_egret_sunday"),
                   "x": 541, "seat_y": 203, "feet_y": 232, "seat_sag": 0.536,  # seat_contact_scan --solve
                   "reason": "鷺在屋頂等凜，坐在水塔邊的電箱上。",
                   "support": "屋頂電箱頂面：舞台 x=520～562、y=203（舞台 furniture 的 roof_utility_box）；腳踩在電箱前的碎石地面 y=232。"},
    },
    "lounge": {
        # 鏡頭 1.3（ST-10）：演員縮放從 2.4 改成照吧台量的 2.0，鏡頭推近讓人在畫面上一樣大。
        "stage": "ch1_revival_lounge", "camera": (252, 218, 1.3),
        # NE-500：凜坐在吧台凳上（劇本 C1-12「凜走進來，坐下」），阿梨站在吧台邊、面向她；湯碗、湯鍋與杯子都在兩人之間的檯面上。
        "cast": (("ali", "ali", 316, -1), ("rin", "rin", 247, 1)),
        "scenes": LOUNGE_SCENES,
        # 吧台凳比椅子高：腳踩在凳子底座那一層的地面（y=249），臀部落在座面上（坐深由 seat_contact_scan --solve 量）。
        "seated": {"from": LOUNGE_SCENES, "x": 247, "seat_y": 203, "feet_y": 249,
                   "seat_sag": 0.224,  # seat_contact_scan --solve（腳踩 y=249）
                   "reason": "深夜在阿梨的店裡歇腳，坐在吧台凳上和她說話。",
                   "support": "復原館中間那張吧台凳座面：舞台 x=231～259、y=203（舞台 furniture 的 bar_stool_3）；腳踩在凳子底座那一層的地面。"},
    },
    "stall": {
        "stage": "ch1_dawn_noodle_stall", "camera": (360, 262, 1.3),
        # 阿梨站在攤車前面，和地圖上走到的位置一樣（NE-687）。
        "off": {"ali": ("apron",)},   # 走出店門就脫了圍裙
        "cast": (("ali", "ali", 466, -1), ("rin", "rin", 270, 1)),
        "scenes": ("ch1_t_supper_choice_ordered", "ch1_t_supper_choice_none", "ch1_t_supper_leave_options",
                   "ch1_t_supper_pay", "ch1_t_supper_paid_goodbye", "ch1_t_supper_insufficient", "ch1_t_supper_tab_confirm",
                   "ch1_t_supper_tab", "ch1_t_supper_tab_goodbye", "ch1_t_supper_leave_none", "ch1_t_supper_return",
                   "ch1_t_supper_host_prompt", "ch1_t_supper_stay_host", "ch1_t_supper_host_none_prompt",
                   "ch1_t_supper_stay_host_none", "ch1_t_supper_stay_meal", "ch1_t_supper_stay_address"),
        # 結果要看得見（ST-9）：付清時凜走到攤前把錢交給阿梨、留欠條時把紙交過去、阿梨答應留人時把麵端到桌上，說完話再做、做完回到原位。
        "actions": {
            "ch1_t_supper_pay": (("move", "rin", 392, 1.6), ("sfx", "pickup"), ("wait", 0.4), ("move", "rin", 270, 1.6), ("face", "rin", 1)),
            "ch1_t_supper_tab": (("move", "rin", 392, 1.6), ("sfx", "pickup"), ("wait", 0.4), ("move", "rin", 270, 1.6), ("face", "rin", 1)),
            "ch1_t_supper_stay_host": (("move", "ali", 366, 0.9), ("sfx", "pickup"), ("wait", 0.3), ("move", "ali", 466, 0.9), ("face", "ali", -1)),
            "ch1_t_supper_stay_host_none": (("move", "ali", 366, 0.9), ("sfx", "pickup"), ("wait", 0.3), ("move", "ali", 466, 0.9), ("face", "ali", -1)),
        },
        # Same measured bench and table geometry as the stage builder.
        "seated": {"from": ("ch1_t_supper_stay_meal", "ch1_t_supper_stay_address"), "x": meal_staging.RIN_X, "seat_y": meal_staging.SEAT_Y,
                   "seat_sag": 0.642,  # NE-530：臀部落在長凳座面上（seat_contact_scan --solve 量測）
                   "reason": "留下來吃阿梨請的麵，坐在攤前的塑膠凳上。",
                   "support": f"麵攤塑膠凳座面：舞台 x={meal_staging.BENCH_X}～{meal_staging.BENCH_X + meal_staging.BENCH_WIDTH}、y={meal_staging.SEAT_Y}（舞台 furniture 的 stool）；腳底由 sit_y 量測。"},
    },
}
# 圖鑑裡可以重看的過場（ST-16）與它們的名稱；看過才會出現，重看不改進度（Story.replay）。
REPLAY_TITLES = {
    "ch1_o_film": "序章　誰付的",
    "ch1_b_street_in": "第一章　帶傘了嗎",
    "ch1_c09_wake": "第一章　初次建檔",
    "ch1_c14_home": "第一章　回家",
}
# 從地圖走進舞台的第一段用完整淡入；同一場戲接著播的段落只用很短的淡入，站位不變，看起來是同一個鏡頭。
STAGE_FADE_ENTRY = 1.0
STAGE_FADE_CONTINUE = 0.25
STAGE_FADE_BOTH = 0.6
STAGE_FADE_OUT = 0.6


def _scene_links(scene):
    """這個場景會直接接到哪些場景（then、選項的 target、分派的 target）。"""
    out = set()
    if scene.get("then"):
        out.add(scene["then"])
    for route in scene.get("routes", []):
        if route.get("target"):
            out.add(route["target"])
    for step in _walk(scene.get("steps", [])):
        if step.get("target"):
            out.add(step["target"])
    return out


def _stage_actions(actions, floor):
    """STAGED_TALKS 的 actions：(move, 演員, x, 秒)、(face, 演員, 方向)、(sfx, 音效)、(wait, 秒)。走路都在地面線上。"""
    steps = []
    for action in actions:
        kind = action[0]
        if kind == "move":
            steps.append(legacy.move(action[1], action[2], floor, action[3]))
        elif kind == "face":
            steps.append(legacy.face(action[1], action[2]))
        elif kind == "sfx":
            steps.append(legacy.sfx(action[1]))
        elif kind == "wait":
            steps.append(legacy.wait(action[1]))
        else:
            raise CompileError(f"舞台動作 {action}：不支援的種類 {kind}")
    return steps


def _stage_talks(scenes):
    """把 STAGED_TALKS 列的段落搬上舞台：對話改成逐句的過場台詞，前面補佈景與演員，播完沒有下一段的收黑幕。"""
    for name, spec in STAGED_TALKS.items():
        group = set(spec["scenes"])
        missing = sorted(group - set(scenes))
        if missing:
            raise CompileError(f"舞台談話 {name}：場景不存在 {missing}")
        linked_inside = set()
        linked_outside = set()
        for ident, scene in scenes.items():
            for target in _scene_links(scene):
                if target in group:
                    (linked_inside if ident in group else linked_outside).add(target)
        stage_id = spec["stage"]
        floor = legacy.FLOOR[stage_id]
        x, y, zoom = spec["camera"]
        seated = spec.get("seated", {})
        for ident in spec["scenes"]:
            scene = scenes[ident]
            if scene.get("variants"):
                raise CompileError(f"舞台談話 {name}：{ident} 有依死亡次數換句的變體，舞台台詞不支援")
            if scene.get("mode") == "dialogue":
                body = [{"do": "say", "speaker": l["speaker"], "text": l["text"]} for l in scene.pop("lines", [])]
            elif scene.get("mode") == "animated":
                body = [s for s in scene.get("steps", []) if s.get("do") not in ("scene", "actor")]
            else:
                raise CompileError(f"舞台談話 {name}：{ident} 是 {scene.get('mode')}，不能上舞台")
            inside, outside = ident in linked_inside, ident in linked_outside
            fade_in = STAGE_FADE_BOTH if inside and outside else (STAGE_FADE_CONTINUE if inside else STAGE_FADE_ENTRY)
            sit = ident in seated.get("from", ())
            cast = []
            for actor_id, kind, ax, facing in spec["cast"]:
                scale = legacy.actor_scale(stage_id, "rin")
                if sit and actor_id == seated.get("actor", "rin"):
                    feet = seated.get("feet_y", legacy.sit_y(stage_id, "rin", seated["seat_y"]))
                    cast.append(legacy.actor(actor_id, kind, seated["x"], feet, facing,
                                             scale=scale, speaker=actor_id, pose="sit",
                                             pose_reason=seated["reason"], pose_support=seated["support"], seat_sag=seated.get("seat_sag")))
                    if "feet_y" in seated:
                        cast[-1]["ground"] = feet  # 接地陰影與站起來落回的地面：凳子底座那一層
                else:
                    cast.append(legacy.actor(actor_id, kind, ax, floor, facing, scale=scale, speaker=actor_id))
                if actor_id in spec.get("off", {}):
                    cast[-1]["off"] = list(spec["off"][actor_id])
            # 動作接在台詞之後、選擇之前：先把話說完再遞東西，做完回到原位，接續的段落站位一致。
            actions = _stage_actions(spec.get("actions", {}).get(ident, ()), floor)
            choice_at = next((i for i, step in enumerate(body) if step.get("do") == "choice"), len(body))
            steps = [legacy.stage(stage_id, x, y, zoom, fade_in)] + cast + legacy.spaced(body[:choice_at]) + actions + body[choice_at:]
            if ident == "ch1_t_ali_2_sit":
                pot = legacy.LOUNGE_POT
                steps[0]["props"] = {pot["id"]: {"visible": True}, "ali_lounge_pot_shadow": {"visible": True}}
                after_cast = 1 + len(cast)
                steps[after_cast:after_cast] = [
                    {"do": "reach", "id": "ali", "hand": "front", "space": "prop", "prop": pot["id"],
                     "to": [158, 28], "time": 0.32, "contact": [80.5, 24.5], "angle": 3.14},
                    {"do": "prop_visible", "id": "ali_lounge_pot_shadow", "visible": False},
                    {"do": "prop_move", "id": pot["id"], "to": [legacy.LOUNGE_POT_TO, pot["pos"][1]], "time": 0.42},
                    {"do": "prop_visible", "id": "ali_lounge_pot_shadow_pushed", "visible": True},
                    {"do": "reach", "id": "ali", "hand": "front", "release": True, "time": 0.26},
                ]
            elif ident == "ch1_t_ali_2_ordered":
                bowl = legacy.LOUNGE_BOWL
                grip = [14, 73]
                # Return this source pixel to its original counter position before releasing.
                counter = [round(x + (point - origin - pivot) * bowl["scale"], 3)
                           for x, point, origin, pivot in zip(bowl["pos"], grip, bowl["region"], bowl["pivot"])]
                steps[0]["props"] = {bowl["id"]: {"visible": True}, "ali_lounge_bowl_shadow": {"visible": True}}
                after_cast = 1 + len(cast)
                steps[after_cast:after_cast] = [
                    {"do": "reach", "id": "rin", "hand": "front", "space": "prop", "prop": bowl["id"],
                     "to": grip, "grip": True, "time": 0.30},
                    {"do": "prop_hold", "id": bowl["id"], "actor": "rin", "hand": "front", "point": grip,
                     "follow_rotation": False},
                    {"do": "prop_visible", "id": "ali_lounge_bowl_shadow", "visible": False},
                    {"do": "prop_move", "id": bowl["id"], "angle": -0.35, "time": 0.36, "wait": False},
                    {"do": "reach", "id": "rin", "hand": "front", "to": [257.0, 166.0], "angle": -0.18, "time": 0.36},  # 坐在吧台凳上把碗端到嘴邊
                    {"do": "wait", "time": 0.28},
                    {"do": "prop_move", "id": bowl["id"], "angle": 0.0, "time": 0.32, "wait": False},
                    {"do": "reach", "id": "rin", "hand": "front", "to": counter, "time": 0.32},
                    {"do": "prop_visible", "id": "ali_lounge_bowl_shadow", "visible": True},
                    {"do": "prop_release", "id": bowl["id"]},
                    {"do": "reach", "id": "rin", "hand": "front", "release": True, "time": 0.24},
                ]
            elif ident == "ch1_t_ali_evening_close":
                cup = legacy.LOUNGE_CUP
                grip = [162, 858]
                surface_grip = [round(x + (point - origin - pivot) * cup["scale"], 3)
                                for x, point, origin, pivot in zip(cup["pos"], grip, cup["region"], cup["pivot"])]
                # 阿梨把凜喝完的杯子收到自己這一側的檯面上（放回檯面才放手，NE-530）。
                rest = [surface_grip[0] + legacy.LOUNGE_CUP_SHIFT, surface_grip[1]]
                touch = {"do": "reach", "id": "ali", "hand": "front", "contact": [80.5, 24.5], "angle": 3.14}
                steps[0]["props"] = {cup["id"]: {"visible": True}, "ali_lounge_cup_shadow": {"visible": True}}
                steps.extend([
                    dict(touch, space="prop", prop=cup["id"], to=grip, time=0.32),
                    {"do": "prop_hold", "id": cup["id"], "actor": "ali", "hand": "front", "point": grip},
                    {"do": "prop_visible", "id": "ali_lounge_cup_shadow", "visible": False},
                    dict(touch, to=[surface_grip[0], surface_grip[1] - 5], time=0.24),
                    dict(touch, to=[rest[0], rest[1] - 5], time=0.32),
                    dict(touch, to=rest, time=0.24),
                    {"do": "prop_visible", "id": "ali_lounge_cup_shadow_moved", "visible": True},
                    {"do": "prop_release", "id": cup["id"]},
                    {"do": "reach", "id": "ali", "hand": "front", "release": True, "time": 0.24},
                    legacy.move("ali", 413, floor, 1.0),
                ])
            elif ident == "ch1_t_supper_stay_meal":
                # The last line explicitly says Rin has finished her bowl.
                # Apply the visible state before that line, never award results here.
                last_say = max(i for i, step in enumerate(steps) if step.get("do") == "say")
                steps[last_say:last_say] = meal_staging.actions(floor, legacy.actor_scale(stage_id, "rin")) + [{"do": "prop", "id": "noodle_table", "state": "eaten"}]
            elif ident == "ch1_t_supper_stay_address":
                # A new stage instance must reconstruct the already-eaten state.
                steps[0]["prop_states"] = {"noodle_table": "eaten"}
            ends = not scene.get("then") and not any(s.get("do") == "choice" for s in body)
            if ends:
                steps.append(legacy.fade(1.0, STAGE_FADE_OUT))
            scene.pop("overlay", None)
            scene.update(mode="animated", steps=steps, pose_policy="supported")


# 重要通訊（NE-246）：教學、頭目、謎題提示與劇情通訊顯示時凍結世界、等玩家確認。
# 只有這些一句話的隨口回應維持不暫停（死後回來的反應、清場後的一句）。
AMBIENT_RADIO = {"ch1_p01_announce", "ch1_p04_dash", "ch1_g06_clear", "ch1_d_back_a", "ch1_d_back_b", "ch1_d_back_c", "ch1_g07_third_loss"}
REPEATABLE_NOTICES = {"ch1_t_umbrella_stand", "ch1_t_umbrella_stand_revisit", "ch1_t_duty_roster"}


def _mark_important_radio(scenes):
    for ident, scene in scenes.items():
        if ident in REPEATABLE_NOTICES:
            scene["dismissible"] = True
        elif scene.get("mode", "radio") == "radio" and not scene.get("follows") and ident not in AMBIENT_RADIO and scene.get("lines"):
            scene["freeze"] = True


# An explicit policy opts into an existing Main-owned gate. Its concrete
# source/operations still require the independent finite runtime contract.
DURABLE_POLICIES = ("main_flags_v1", "main_terminal_results_v1",
                    "main_flags_continuation_v1", "main_source_results_continuation_v1")


def apply_npc_contracts(scenes, source_path, author_source, entry_ids):
    try:
        records = story_contracts.load_records()
        story_contracts.apply_policies(scenes, source_path, records)
        for ident, record in records.items():
            if record["source"] != source_path or record["role"] != "boundary":
                continue
            segment = author_source.segments.get(ident)
            if segment is None:
                continue
            for authored, operation in zip(segment.completion, scenes[ident].get("results", [])):
                if operation["kind"] != "item_transfer" or "destination" in operation:
                    continue
                # Only an authored destination may be compared to the independent contract.
                # Unregistered legacy transfers retain their existing result shape.
                operation["destination"] = authored["destination"]
        story_contracts.validate_generated(scenes, source_path, records)
        story_contracts.validate_npc_declarations(scenes, source_path, author_source, records, entry_ids)
    except ValueError as error:
        raise CompileError(str(error)) from error


def validate_completion_policies(scenes):
    for ident, scene in scenes.items():
        if not isinstance(scene, dict):
            raise CompileError(f"{ident}: 場景必須是物件")
        if "map_interaction" in scene:
            marked = scene["map_interaction"]
            if type(marked) is not bool or (marked and scene.get("mode") != "dialogue"):
                raise CompileError(f"{ident}: map_interaction 必須是布林值，且只能宣告地圖 dialogue")
        results = scene.get("results", [])
        transfers = scene.get("transfer_items", [])
        if not (results or transfers or scene.get("set_flags", [])):
            continue
        policy = scene.get("completion_policy")
        if isinstance(policy, str) and policy in DURABLE_POLICIES:
            continue
        # Important flag-only radio already has its original Main save owner;
        # adding rewards/transfers must not silently use legacy publication.
        if scene.get("mode") == "radio" and scene.get("freeze") is True and not results and not transfers:
            continue
        raise CompileError(f"{ident}: 正式故事結果必須登記保存政策與對應的原遊戲來源")


def compile_document():
    source = build_source()
    errors = validate_source(source)
    if errors:
        raise CompileError("\n".join(errors))
    legacy.build()
    base_scenes = {k: v for k, v in legacy.SCENES.items() if k not in SUPERSEDED_LEGACY}
    scenes = {k: v for k, v in base_scenes.items() if k not in source.segments}
    targets = _presentation_targets(source)
    for ident, segment in source.segments.items():
        scenes[ident] = _compile_segment(segment, source, ident in targets, base_scenes.get(ident))
    scenes[BOOTH_RECORDING] = copy.deepcopy(BOOTH_RECORDING_SCENE)
    prologue_scenes, prologue_quests, prologue_defaults, prologue_derived = prologue_source.build()
    scenes.update(prologue_scenes)
    scenes.update(ch1_recorder.scenes())
    scenes.update(ch1_opening.scenes())
    for ident, condition in ch1_opening.WHEN.items():
        scenes[ident]["when"] = copy.deepcopy(condition)
    _first_clinic(scenes)
    dispatch_phases = copy.deepcopy(DISPATCH_PHASES)
    _attach_topics(source, scenes, dispatch_phases)
    scenes.update(_dispatchers(source, scenes, dispatch_phases))
    _stage_talks(scenes)
    # 死了十一分鐘剛醒過來，還在喘；同一鏡頭的其他段落照平常呼吸
    scenes["ch1_c09_wake"]["steps"] = [dict(step, breath="winded") if step.get("do") == "actor" and step.get("id") == "rin" else step
                                       for step in scenes["ch1_c09_wake"]["steps"]]
    for order, (ident, title) in enumerate(REPLAY_TITLES.items()):
        if ident not in scenes:
            raise CompileError(f"圖鑑回看：場景不存在 {ident}")
        scenes[ident]["title"] = title
        scenes[ident]["gallery_order"] = order
    _mark_important_radio(scenes)
    apply_npc_contracts(scenes, "res://data/story/ch1_kasa.json", source, {binding:f"ch1_dispatch_{binding}" for binding in DISPATCH_PHASES})
    validate_completion_policies(scenes)
    speakers = copy.deepcopy(legacy.SPEAKERS)
    speakers.update(copy.deepcopy(source.speakers))
    speakers.update(copy.deepcopy(prologue_source.SPEAKERS))
    speakers.update(copy.deepcopy(ch1_recorder.SPEAKERS))
    speakers.update(copy.deepcopy(ch1_opening.SPEAKERS))
    # 凜與老K的名牌原本只寫在舊稿（chapter_01.json）；正式第一章自己帶，三語名牌才有地方放（ST-2）。
    speakers.setdefault("rin", {"name": "凜", "color": "#ff3fa4", "portrait": "res://art/portraits/rin.png"})
    speakers.setdefault("old_k", {"name": "老K", "color": "#ffd23f", "portrait": "res://art/portraits/old_k.png"})
    derived = copy.deepcopy(source.derived_flags)
    derived.update(copy.deepcopy(EXTRA_DERIVED))
    derived.update(prologue_derived)
    defaults = _defaults(source, scenes)
    defaults.update({k: v for k, v in prologue_defaults.items() if k not in defaults})
    return {
        "chapter": {**legacy.CHAPTER, **CHAPTER_EXTRA}, "speakers": speakers, "death_sequences": copy.deepcopy(DEATH_SEQUENCES),
        "respawn_scenes": legacy.RESPAWN, "death_scenes": legacy.DEATH_SCENES,
        "cause_counters": {"watchdog_": "ch1_watchdog_losses"},
        "flag_defaults": defaults,
        "transactions": {k: {"resource": v["resource"]} for k, v in source.transactions.items() if v["caller"] == "chapter1"},
        "derived_flags": derived, "runtime_facts": dict(RUNTIME_FACTS),
        "event_scenes": [{"event": "checkpoint", "scene": BOOTH_RECORDING}],
        "restoration_flag": "ch1_booth_restoration_done",
        "quests": ch1_opening.quests() + prologue_quests + _quests(source), "scenes": scenes,
    }


def main():
    try:
        data = compile_document()
    except CompileError as error:
        print(str(error), file=sys.stderr)
        return 2
    hand_grips.close_hands(data["scenes"])
    key_lines.mark(data["scenes"])
    # ST-2：每一句補上日文與英文（對照表在 tools/story/i18n/ch1_kasa.json）；缺譯列出具體位置，遊戲端退回英文再退回中文。
    data["chapter"]["languages"] = ["zh", *story_i18n.LANGUAGES]
    missing = story_i18n.apply(data, story_i18n.load_table(story_i18n.table_path("ch1_kasa")))
    if missing:
        print(f"缺譯 {len(missing)} 處（補在 tools/story/i18n/ch1_kasa.json）：" + "；".join(missing[:5]), file=sys.stderr)
    story_moods.apply(data, "ch1_kasa")
    os.makedirs(legacy.STAGE_DIR, exist_ok=True)
    for stage_id, (scene, top, bottom, rain, glow, extra) in legacy.STAGES.items():
        legacy.write_stage(stage_id, scene, top, bottom, rain, glow, extra)
    for shop_or_kitchen in (*shop_staging.STAGES, kitchen_staging.STAGE, dinner_staging.STAGE):   # 當舖的店面與廚房演在關卡裡（NE-575）
        text = json.dumps(shop_or_kitchen.definition(), ensure_ascii=False, indent=1) + "\n"
        (Path(legacy.STAGE_DIR) / f"{shop_or_kitchen.ident}.json").write_text(text, encoding="utf-8", newline="\n")
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print("wrote", OUT, f"({len(data['scenes'])} scenes, {len(data['quests'])} quests)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
