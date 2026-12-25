class_name CampaignWalk
extends RefCounted
## 只照規則走一遍戰役 (不開畫面、沒有角色)：用正式的出入口、人物、劇本條件與段尾結果推進本輪進度。
## 連續性稽核 (core/continuity_audit.gd) 只看「整張圖拿不拿得到」，看不到「先做了甲，乙就再也做不成」；這裡真的照順序走，專門抓那種卡關。
## 隨機亂走 -> 把到得了的地方都做到沒有新東西 -> 檢查目標旗標。同一個種子走法固定，失敗時 journal 是重現步驟。
## 關卡內的地形 (跳不跳得上去) 與戰鬥不在這裡驗：同一個區域裡的東西都當作走得到、打得贏。

const START := "res://data/levels/ch1_opening_roof.tres"
const LEVEL := "res://data/levels/%s.tres"
const CHAIN_LIMIT := 60
const SWEEP_LIMIT := 80
## 連續幾輪什麼都沒變才算走不下去 (選單要多問幾次才輪得到每一個選項)。
const STALL_LIMIT := 12

## 程式控制、不寫在關卡資料裡的玩法：關卡 -> 每一步 { needs: 要有的旗標, unless: 有了就不做, item, scenes: 會播的場景, flags: 做完寫入的旗標 }。
## 只列「做完會得到什麼」；玩法本身各有自己的測試。
const SYSTEMS := {
	"ch1_warehouse": [{"name": "forearm guard", "after": &"ch1_o_guard_note", "unless": [&"ability_block"], "flags": ["ability_block"]}],
	"ch1_street": [
		{"name": "closed junction", "after": &"ch1_o_blocked", "unless": [&"ch1_street_checked"], "flags": ["ch1_street_checked"]},
		{"name": "collector drops the blade", "needs": [&"ch1_heard_brief"], "unless": [&"weapon_blade_taken"], "scenes": ["ch1_o_blade"], "flags": ["weapon_blade_taken"]},
		{"name": "recorder falls", "wants": &"ch1_recorder", "scenes": ["ch1_t_rec_pickup"]},
		{"name": "recorder handed back", "item": &"ch1_recorder", "seen": [&"ch1_t_rec_flyer_return"], "gives": &"ch1_recorder", "flags": ["ch1_recorder_returned"]},
		{"name": "soup ticket handed back", "item": &"ch1_soup_ticket", "seen": [&"ch1_t_tk_flyer_return"], "gives": &"ch1_soup_ticket", "flags": ["ch1_ticket_returned"]},
	],
	"ch1_pawnshop": [
		{"name": "recorder keep", "item": &"ch1_recorder", "unless": RECORDER, "flags": ["ch1_recorder_kept"]},
		{"name": "recorder return", "item": &"ch1_recorder", "unless": RECORDER, "flags": ["ch1_recorder_returning"]},
		{"name": "recorder pawn", "item": &"ch1_recorder", "unless": RECORDER, "gives": &"ch1_recorder", "flags": ["ch1_recorder_pawned"]},
		{"name": "soup ticket keep", "item": &"ch1_soup_ticket", "unless": TICKET, "flags": ["ch1_ticket_kept", "ability_dash", "ch1_opening_done"]},
		{"name": "soup ticket return", "item": &"ch1_soup_ticket", "unless": TICKET, "flags": ["ch1_ticket_returning", "ability_dash", "ch1_opening_done"]},
		{"name": "soup ticket pawn", "item": &"ch1_soup_ticket", "unless": TICKET, "gives": &"ch1_soup_ticket", "flags": ["ch1_ticket_pawned", "ability_dash", "ch1_opening_done"]},
		# 一進門電話就響，講完才走得到廚房，所以晚飯接在後面。
		{"name": "Egret calls", "needs": [&"ch1_street_checked"], "unless": [&"ch1_prologue_exit"], "scenes": ["ch1_o_call", "ch1_b_dinner"], "flags": ["ch1_prologue_done", "ch1_prologue_exit"]},
	],
	"ch2_market_gate": [{"name": "caller names her", "unless": [&"ch2_named_1"], "flags": ["ch2_named_1"], "scenes": ["ch2_b_named_1"]}],
	"ch2_market": [
		{"name": "collector round", "needs": [&"ch2_market_contact_done"], "unless": [&"ch2_evidence_collection", &"ch2_market_reconciled", &"ch2_round_done"],
			"flags": ["ch2_round_window", "ch2_round_banyan", "ch2_round_hawker", "ch2_round_done"]},
	],
	"ch2_loading": [
		{"name": "lane unseen", "unless": [&"ch2_loading_unseen"], "flags": ["ch2_loading_unseen"], "scenes": ["ch2_c_unseen_done"]},
		{"name": "book handed over", "needs": [&"ch2_evidence_collection"], "unless": [&"ch2_market_reconciled"], "scenes": ["ch2_t_s10_upstairs"]},
	],
	"ch3_clinic": [
		{"name": "lunch round", "needs": [&"ch3_meal_started"], "unless": [&"ch3_meal_served", &"ch3_report_reconciled"], "flags": ["ch3_meal_cart", "ch3_meal_served"],
			"values": {"ch3_lunch_shared": [true, false], "ch3_meal_bowls": ["2,2,2"], "ch3_meal_fullest": ["none", "old", "iv", "young"]}},
	],
	"ch4_factory_cleaning": [
		{"name": "sweep the lower lane", "unless": [&"ch4_work_cover_erased"], "flags": ["ch4_work_cover_erased"]},
		{"name": "Atropos midpoint", "unless": [&"ch4_atropos_midpoint_ready"], "flags": ["ch4_atropos_midpoint_ready"]},
		{"name": "Atropos retreat", "needs": [&"ch4_atropos_midpoint_ready"], "after": &"ch4_t_egret_handoff", "unless": [&"ch4_atropos_retreat_ready"], "flags": ["ch4_atropos_retreat_ready"]},
	],
	"ch5_pawnshop": [
		{"name": "take the lamp", "unless": [&"ch5_lamp_taken"], "flags": ["ch5_lamp_taken"]},
		{"name": "read the tags", "needs": [&"ch5_lamp_taken"], "unless": [&"ch5_pawnshop_labels_matched"], "scenes": ["ch5_t_watch_pressed", "ch5_t_lift_catch"],
			"flags": ["ch5_pawnshop_watch_read", "ch5_pawnshop_raincoat_read", "ch5_pawnshop_index_read", "ch5_pawnshop_guitar_read", "ch5_pawnshop_fare_read", "ch5_pawnshop_labels_matched"]},
		{"name": "read the ledger", "needs": [&"ch5_lamp_taken"], "unless": [&"ch5_fee_ledger_compared"], "scenes": ["ch5_t_confirm_fee"],
			"flags": ["ch5_fee_receipt_read", "ch5_fee_ledger_read", "ch5_fee_ledger_compared"]},
	],
	"ch6_rain_chase_alley": [
		{"name": "reach Ali's porch", "needs": [&"ali_call_relayed", &"ch6_control_call_decided"], "unless": [&"ch6_ali_rain_arrival_resolved"], "scenes": ["ch6_dispatch_ali_eaves_door"]},
	],
	"ch6_broadcast_roof": [
		{"name": "Thorn", "unset": &"ch6_roof_end", "values": {"ch6_roof_end": ["cut_before", "cut_after", "refused"]}},
	],
}
const RECORDER: Array[StringName] = [&"ch1_recorder_kept", &"ch1_recorder_returning", &"ch1_recorder_pawned", &"ch1_recorder_returned"]
const TICKET: Array[StringName] = [&"ch1_ticket_kept", &"ch1_ticket_returning", &"ch1_ticket_pawned"]
var rng := RandomNumberGenerator.new()
## 怎麼看過場。WATCH：都看完。SETTING：設定裡的「略過過場動畫」(有選擇的場景照常播，接續的段落照常接)。
## ESC：一半的演出會按 Esc：選擇走預設、接續的段落不播、cancel_on_skip 的段落退回原處。
enum Viewing { WATCH, SETTING, ESC }
var viewing := Viewing.WATCH
## 指定某個選擇：{ 選項 id: true }；有列出的優先選。
var prefer: Dictionary[StringName, bool] = {}
var level := ""
var journal := PackedStringArray()
var problems := PackedStringArray()
var visited: Dictionary[String, bool] = {}
## 走近了、有提示，按下去卻什麼都沒有的人與物："關卡/人物" -> 第一次發生時的步數。
var silent: Dictionary[String, int] = {}

var _layouts: Dictionary[String, LevelLayout] = {}
var _datas: Dictionary[String, LevelData] = {}
var _talks: Dictionary[String, int] = {}
var _claimed: Dictionary[String, bool] = {}
var _cancelled: Dictionary[StringName, bool] = {}
var _option_uses: Dictionary[String, int] = {}


func begin(walk_seed: int) -> void:
	rng.seed = walk_seed
	GameState.start_new_run(GameState.difficulties[1])
	Story.outcomes.refresh_derived()
	enter(START)


func note(text: String) -> void:
	journal.append(text)


func has(flag: StringName) -> bool:
	return GameState.has_flag(flag)


func data_of(path: String) -> LevelData:
	if not _datas.has(path):
		_datas[path] = load(path) as LevelData
		_layouts[path] = LevelBuilder.parse(_datas[path])
	return _datas[path]


## 進場：開場、走到地圖上每一個短句的位置，然後看這一區是不是一進來就結束。
func enter(path: String) -> void:
	level = path
	visited[path] = true
	var data := data_of(path)
	note("-> %s" % path.get_file().get_basename())
	if data.intro_scene != &"" and not Story.was_seen(data.intro_scene):
		play(data.intro_scene, true)
	for id in data.story_triggers:
		play(StringName(id), true)
	if data.after_intro_portal != &"":
		for portal in portals():
			if portal.id == data.after_intro_portal and portal.can_travel(GameState.get_flag(portal.requires_flag)):
				enter(portal.target_level)
				return
	elif data.complete_after_intro and not data.next_level.is_empty():
		enter(data.next_level)


## 章末旗標成立就離開這一章。
func _chapter_end() -> bool:
	var data := data_of(level)
	if data.complete_on_flag == &"" or not has(data.complete_on_flag) or data.next_level.is_empty():
		return false
	enter(data.next_level)
	return true


func portals(path := level) -> Array[PortalData]:
	data_of(path)
	var result: Array[PortalData] = []
	for spawn in _layouts[path].spawns:
		if spawn["resource"] is PortalData:
			var portal := (spawn["resource"] as PortalData).current()
			if not portal.is_locked_door():
				result.append(portal)
	return result


func npcs(path := level) -> Array[NpcData]:
	data_of(path)
	var result: Array[NpcData] = []
	for spawn in _layouts[path].spawns:
		if spawn["resource"] is NpcData and (spawn["resource"] as NpcData).should_spawn():
			result.append(spawn["resource"])
	return result


## 現在這一區能做的事；每一項是 { name, run: Callable, cell: 位置 (程式控制的玩法沒有固定位置就不寫) }。
func actions() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for spawn in _layouts[level].spawns:
		var res := spawn["resource"] as Resource
		var npc := res as NpcData
		if npc != null and npc.should_spawn() and not npc.start_locked_locally and talk_index(npc) >= 0:
			result.append({"name": "talk %s" % npc.id, "run": talk.bind(npc), "cell": spawn["cell"]})
		if res is StoryItemData and not StoryItems.owns((res as StoryItemData).id):
			result.append({"name": "take %s" % (res as StoryItemData).id, "run": StoryItems.acquire.bind((res as StoryItemData).id, false), "cell": spawn["cell"]})
		elif res is MinigameData and _minigame_open(res):
			result.append({"name": "play %s" % (res as MinigameData).id, "run": _minigame.bind(res), "cell": spawn["cell"]})
		elif res is TrainingData and (res as TrainingData).done_flag != &"" and not has((res as TrainingData).done_flag) \
				and ((res as TrainingData).requires_flag == &"" or has((res as TrainingData).requires_flag)):
			result.append({"name": "train %s" % (res as TrainingData).id, "run": _training.bind(res), "cell": spawn["cell"]})
	for step: Dictionary in _channel_steps() + SYSTEMS.get(level.get_file().get_basename(), []):
		if _step_open(step):
			result.append({"name": str(step["name"]), "run": _system.bind(step)})
	return result


func _step_open(step: Dictionary) -> bool:
	if step.has("item") and not StoryItems.holds(step["item"]):
		return false
	if step.has("wants") and StoryItems.owns(step["wants"]):
		return false
	if step.has("after") and not Story.was_seen(step["after"]):
		return false
	if step.has("unset") and str(GameState.get_flag(step["unset"], "unset")) not in ["", "unset", "false"]:
		return false
	if step.has("seen") and (not step["seen"].all(Story.was_seen) or has(&"ch1_recorder_returned")):
		return false
	return step.get("needs", []).all(has) and not step.get("unless", []).any(has)


## 機關與頭目的頻道結果 (LevelData.channel_*)。
func _channel_steps() -> Array:
	var data := data_of(level)
	var result: Array = []
	for pair: Array in [[data.channel_done_flags, data.channel_done_extra_flags, true], [data.channel_cleared_flags, data.channel_cleared_extra_flags, false]]:
		for channel: StringName in pair[0]:
			var flags: Array = [pair[0][channel]]
			flags.append_array(Array((pair[1] as Dictionary).get(channel, PackedStringArray())))
			var scenes: Array = [data.channel_scenes[channel]] if pair[2] and data.channel_scenes.has(channel) else []
			result.append({"name": "channel %s" % channel, "unless": [pair[0][channel]], "flags": flags, "scenes": scenes})
	return result


func _system(step: Dictionary) -> void:
	for flag: Variant in step.get("flags", []):
		GameState.set_flag(StringName(str(flag)))
	for flag: Variant in step.get("values", {}):
		var values: Array = step["values"][flag]
		GameState.set_flag(StringName(str(flag)), values[rng.randi() % values.size()])
	if step.has("wants"):
		StoryItems.acquire(step["wants"], false)
	if step.has("gives"):
		StoryItems.transfer(step["gives"])
	Story.outcomes.refresh_derived()
	for scene: Variant in step.get("scenes", []):
		play(StringName(str(scene)), false)


func _minigame_open(data: MinigameData) -> bool:
	return (data.requires_flag == &"" or has(data.requires_flag)) and (data.unless_flag == &"" or not has(data.unless_flag)) and not has(data.done_flag())


func _minigame(data: MinigameData) -> void:
	if data.intro_scene != &"":
		play(data.intro_scene, true)
	for entry in data.rounds:
		if entry.has("flag"):
			GameState.set_flag(StringName(str(entry["flag"])), ["taken", "returned"][rng.randi() % 2])
	GameState.set_flag(data.done_flag())
	Story.outcomes.refresh_derived()
	for scene in data.after_scenes:
		play(scene, true)


func _training(data: TrainingData) -> void:
	GameState.set_flag(data.done_flag)
	if data.done_scene != &"":
		play(data.done_scene, true)


func talk_index(npc: NpcData) -> int:
	return npc.pick_talk(_talks.get(_key(npc), 0), Story.was_seen, GameState.deaths, GameState.has_flag, StoryItems.owns)


func _key(npc: NpcData) -> String:
	return "%s/%s" % [level.get_file().get_basename(), npc.id]


## 說一次話或看一次東西；跟 NpcActor._talk 一樣：播完才算談過、才發獎勵。
func talk(npc: NpcData) -> bool:
	var index := talk_index(npc)
	if index < 0:
		return false
	var key := _key(npc)
	var entry := npc.talks[index]
	if not play(entry.scene, entry.once):
		if not _was_cancelled(entry.scene) and not silent.has(key):
			silent[key] = journal.size()
		return false
	_talks[key] = _talks.get(key, 0) + 1
	var claim := "%s#%d" % [key, index]
	if entry.has_reward() and not _claimed.has(claim):
		_claimed[claim] = true
		if entry.credits > 0:
			Progression.add_credits(entry.credits)
		if entry.story_item != null:
			StoryItems.acquire(entry.story_item.id, false)
	return true


func _was_cancelled(scene: StringName) -> bool:
	return _cancelled.has(Story.resolve_dispatch(scene))


## 播一段 (含它接著的段落)；回傳有沒有播成。規則和 Story 的結束流程一樣：選項的 target 優先，其次是交易失敗的接續，再來是 then。
func play(id: StringName, once: bool) -> bool:
	var target := Story.resolve_dispatch(id)
	if target == &"" or not Story.has_scene(target) or not Story.scene_available(target) or not Story.can_transfer_for(target):
		return false
	if once and target == id and Story.was_seen(target):
		return false
	var played := false
	for hop in CHAIN_LIMIT:
		var next := _play_one(target)
		if next.get("cancelled", false):
			return played
		played = true
		target = next["next"]
		if target == &"":
			return true
	problems.append("%s 接了 %d 段還沒有結束" % [id, CHAIN_LIMIT])
	return true


func _play_one(id: StringName) -> Dictionary:
	var scene: Dictionary = Story.audit_data()["scenes"][String(id)]
	var animated := Story.scene_mode(id) in [Story.MODE_ANIMATED, Story.MODE_CINEMATIC]
	var esc := viewing == Viewing.ESC and animated and rng.randf() < 0.5
	if esc and Story.cancels_on_skip(id):
		_cancelled[id] = true
		note("%s (Esc)" % id)
		return {"cancelled": true}
	var skip := esc or viewing == Viewing.SETTING and animated and not Story.cancels_on_skip(id) and not Story.offers_choice(scene)
	Story._seen[id] = true
	var picked := {"target": &"", "transfers": []}
	_walk_steps(scene.get("steps", []), picked, skip)
	if not (picked["transfers"] as Array).is_empty():
		Story._pending_transfers[id] = picked["transfers"]
	note(String(id) + (" (Esc)" if esc else ""))
	var applied: Dictionary = Story._apply_scene_results(id)
	if applied["ok"]:
		Story._completed[id] = true
		Story.scene_finished.emit(id)
	elif str(applied["failure_scene"]).is_empty():
		problems.append("%s 的段尾結果沒有生效：%s" % [id, applied.get("reason", "?")])
	var next := StringName(str(applied["failure_scene"])) if not applied["ok"] else StringName(picked["target"])
	if next != &"":
		return {"next": _resolved(next)}
	return {"next": _then(id, scene, esc)}


func _resolved(id: StringName) -> StringName:
	var target := Story.resolve_dispatch(id)
	return target if target != &"" and Story.scene_available(target) and Story.can_transfer_for(target) else &""


func _then(id: StringName, scene: Dictionary, skipped: bool) -> StringName:
	var next := StringName(str(scene.get("then", "")))
	if next == &"" or not Story.has_scene(next):
		return &""
	if skipped and not Story._plays_next_after_skip(scene):
		return Story._skip_tail_target(String(id), scene) if scene.get("skip_then", false) is bool and scene.get("skip_then", false) else &""
	var target: Dictionary = Story.audit_data()["scenes"][String(next)]
	if target.get("mode") == String(Story.MODE_DISPATCH):
		return _resolved(next)
	var again: bool = Story._can_replay_chain_middle(scene, target) or Story._asks_again(target)
	return next if (not Story.was_seen(next) or again) and Story.scene_available(next) else &""


func _walk_steps(raw: Variant, picked: Dictionary, skip: bool) -> void:
	if not raw is Array:
		return
	for step: Variant in raw:
		if not step is Dictionary:
			continue
		match str(step.get("do", "")):
			"branch":
				_walk_steps(step.get("steps" if StoryRules.eligible(step, GameState.has_flag, StoryItems.owns) else "else_steps", []), picked, skip)
			"choice":
				var open := StoryRules.options(step, GameState.has_flag, StoryItems.owns)
				if open.is_empty():
					problems.append("選擇沒有任何可選的項目：%s" % step.get("text", "?"))
					continue
				var option := StoryRules.default_option(step, open) if skip else _pick(open)
				note("  = %s" % option.get("id", "?"))
				var flags: Variant = option.get("set_flags", {})
				for flag: Variant in StoryRules.flag_names(flags):
					GameState.set_flag(StringName(str(flag)), flags[flag] if flags is Dictionary else true)
				if str(option.get("target", "")) != "":
					picked["target"] = str(option["target"])
				(picked["transfers"] as Array).append_array(StoryRules.transfer_ids(option))
				_walk_steps(option.get("steps", []), picked, skip)


## 指定的選項優先；其次挑最少用過的，才不會一直在「回上一頁」繞圈。
func _pick(open: Array[Dictionary]) -> Dictionary:
	for option in open:
		if prefer.has(StringName(str(option.get("id", "")))):
			return option
	var least := 1 << 30
	var pool: Array[Dictionary] = []
	for option in open:
		var uses: int = _option_uses.get(_option_key(option), 0)
		if uses < least:
			least = uses
			pool.clear()
		if uses == least:
			pool.append(option)
	var option := pool[rng.randi() % pool.size()]
	_option_uses[_option_key(option)] = least + 1
	return option


func _option_key(option: Dictionary) -> String:
	return "%s>%s>%s" % [option.get("id", ""), option.get("target", ""), option.get("text", "")]


# ---------------------------------------------------------------------------
# 走法
# ---------------------------------------------------------------------------

func open_portals() -> Array[PortalData]:
	return portals().filter(func(portal: PortalData) -> bool: return portal.can_travel(GameState.get_flag(portal.requires_flag)))


## 亂走 steps 步：說話、撿東西、玩小遊戲、進出門，順序隨機。
func wander(steps: int, goal: StringName) -> void:
	for i in steps:
		if has(goal):
			return
		if _chapter_end():
			continue
		var todo := actions()
		var doors := open_portals()
		if not todo.is_empty() and (doors.is_empty() or rng.randf() < 0.6):
			(todo[rng.randi() % todo.size()]["run"] as Callable).call()
		elif not doors.is_empty():
			enter(doors[rng.randi() % doors.size()].target_level)
		else:
			problems.append("%s 沒有事可做，也沒有門可以走" % level)
			return


## 把到得了的每一區都做到沒有新東西為止；目標成立就停。回傳目標有沒有達成。
func finish(goal: StringName) -> bool:
	if viewing == Viewing.ESC:
		viewing = Viewing.WATCH   # 亂走時按過的 Esc 不可以留下補不回來的洞；從這裡起好好看完。
	var stalled := 0
	for sweep in SWEEP_LIMIT:
		var before := progress_mark()
		for path in reachable():
			if has(goal):
				return true
			if not _walk_to(path):
				continue
			for pass_index in 3:
				for entry in actions():
					(entry["run"] as Callable).call()
					if has(goal):
						return true
				if _chapter_end():
					break
		stalled = stalled + 1 if progress_mark() == before else 0
		if stalled >= STALL_LIMIT:
			break
	return has(goal)


func progress_mark() -> int:
	return hash([GameState.world_flags, StoryItems.snapshot()["held"], StoryItems.snapshot()["transferred"]])


## 從現在的位置走得到的區域 (照門現在的狀態)。
func reachable() -> Array[String]:
	return _routes().keys()


func _routes() -> Dictionary[String, String]:
	var came: Dictionary[String, String] = {level: ""}
	var queue: Array[String] = [level]
	while not queue.is_empty():
		var at: String = queue.pop_front()
		for portal in portals(at):
			if portal.can_travel(GameState.get_flag(portal.requires_flag)) and not came.has(portal.target_level):
				came[portal.target_level] = at
				queue.append(portal.target_level)
	return came


func _walk_to(path: String) -> bool:
	var came := _routes()
	if not came.has(path):
		return false
	var route: Array[String] = []
	var at := path
	while at != level:
		route.push_front(at)
		at = came[at]
	for stop in route:
		enter(stop)
		if level != stop:
			return false   # 進場就被帶去別的地方
	return true


# ---------------------------------------------------------------------------
# 任務指引
# ---------------------------------------------------------------------------

static var _catalog: QuestCatalog


## 現在這一章進行中的主線步驟：[{ quest, step }]；空的代表畫面上沒有告訴玩家要做什麼。
func open_main_steps() -> Array[Dictionary]:
	if _catalog == null:
		_catalog = QuestCatalog.new()
		_catalog.load_story_sources()
	var result: Array[Dictionary] = []
	for quest in _catalog.list_for(String(data_of(level).chapter), "main", false, GameState.world_flags):
		if QuestCatalog.status(quest, GameState.world_flags) == "active":
			result.append({"quest": quest["id"], "step": QuestCatalog.current_step(quest, GameState.world_flags)})
	return result


## 只照畫面上的主線目標走 (不亂逛)：每一刻都要有目標、標記到得了、走到標記旁邊就做得成。做不成的記在 guidance，再到處走走找出路。
func follow_quests(goal: StringName) -> bool:
	for round_index in QUEST_ROUNDS:
		if has(goal):
			return true
		if _chapter_end():
			continue
		var target := shown_goal()
		if target.is_empty():
			_gap("%s：畫面上沒有目標" % level.get_file().get_basename())
			if not _any_progress():
				return viewing == Viewing.ESC and finish(goal)
			continue
		if not _do_step(QuestCatalog.current_step(target, GameState.world_flags)) and not _any_progress():
			return viewing == Viewing.ESC and finish(goal)   # 剛好又按了 Esc：好好看一遍再說
	problems.append("照任務走了 %d 步還沒有走完" % QUEST_ROUNDS)
	return false


## 畫面右上角現在會顯示的目標 (和 QuestGuidance 同一條路)。
func shown_goal() -> Dictionary:
	open_main_steps()   # 確保任務目錄讀好了
	var chapter := data_of(level).chapter
	return QuestMapState.new().target(_catalog, String(chapter), GameState.world_flags, QuestMapIndex.for_chapter(chapter))


const QUEST_ROUNDS := 400
## 標記和人物的距離在這個格數以內，才算「走到標記就看得到」。
const NEAR_CELLS := 14.0
var guidance: Dictionary[String, bool] = {}


func _gap(text: String) -> void:
	if not guidance.has(text):
		guidance[text] = true
		note("  !! " + text)


func _do_step(step: Dictionary) -> bool:
	var flag := StringName(str(step["complete_flag"]))
	var title := "「%s」(%s)" % [step["title"], flag]
	var target := str(step["location"]["level"])
	var from := level
	if not _walk_to(target):
		if level != from or has(flag):
			return true   # 半路上就發生了事情
		_gap("%s 的標記在 %s，從 %s 走不到" % [title, target.get_file().get_basename(), level.get_file().get_basename()])
		return false
	if has(flag):
		return true
	var at := Vector2(step["location"]["cell"][0], step["location"]["cell"][1])
	var door := _open_door_at(at)
	if door != "":
		return _walk_to(door) or level != target   # 標記就在門上：走過去就是了
	for near: bool in [true, false]:
		for attempt in STALL_LIMIT:
			for entry in actions():
				var away: float = at.distance_to(Vector2(entry["cell"])) if entry.has("cell") else 0.0
				if not near or away <= NEAR_CELLS:
					(entry["run"] as Callable).call()
				if has(flag):
					if away > NEAR_CELLS:
						_gap("%s 的標記離真正要去的 %s 有 %d 格" % [title, entry["name"], int(away)])
					return true
				if near and QuestCatalog.current_step(shown_goal(), GameState.world_flags).get("complete_flag", "") != step["complete_flag"]:
					return true   # 做到一半，畫面上換了一個目標（老K要先休息）：改照新的走
		if has(flag):
			return true
	_gap("%s 走到標記那一區也做不成" % title)
	return false


## 標記放在哪一扇開著的門上 (門通往哪一區)；不是門回傳空字串。
func _open_door_at(cell: Vector2) -> String:
	for spawn in _layouts[level].spawns:
		var portal := spawn["resource"] as PortalData
		if portal != null and cell.distance_to(Vector2(spawn["cell"])) <= 2.0:
			portal = portal.current(GameState.world_flags)
			if QuestMapIndex.portal_is_open(portal, GameState.world_flags):
				return portal.target_level
	return ""


## 任務沒說清楚的時候：到處走走看，只要有新東西就回去照任務走。
func _any_progress() -> bool:
	var before := progress_mark()
	for path in reachable():
		if not _walk_to(path):
			return true
		for entry in actions():
			(entry["run"] as Callable).call()
		if _chapter_end() or progress_mark() != before:
			return true
	return false
