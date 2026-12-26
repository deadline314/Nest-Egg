class_name OpeningErrand
extends Node
## 開場後第一圈（NE-637）：巷底撿到湯票 → 回當舖問要還、當、留 → 老K換好鞋底的電池 → 在店裡滑一次 → 街上把票還給她。
## → 上街發現路口被封 → 回店裡告訴老K，鷺打電話來。
## 沒撿到湯票就什麼都不會發生。中途離開也接得上：下一步只看手上的東西和旗標，不另外記。

const ITEM := &"ch1_soup_ticket"
const SHOP := &"ch1_pawnshop"
const STREET := &"ch1_street"
const WAREHOUSE := &"ch1_warehouse"
const PAWN_CREDITS := 20
const RETURNING := &"ch1_ticket_returning"
const PAWNED := &"ch1_ticket_pawned"
const KEPT := &"ch1_ticket_kept"
const COUNTER := &"ch1_o_counter"
const ANSWERS: Dictionary[StringName, StringName] = {&"ch1_o_return": RETURNING, &"ch1_o_pawn": PAWNED, &"ch1_o_keep": KEPT}
const BATTERY := &"ch1_o_battery"
## 換好電池（和功能開放表的 dash 同一個旗標）。
const DASH := &"ability_dash"
const LIT := &"ch1_o_battery_lit"
## 換好電池還沒滑過：提示每隔幾秒再出現一次；去推門，老K叫她先滑一下。
const TRY_FIRST := &"ch1_o_try_first"
const HINT_TIME := 12.0
## 換電池那一段演完，凜站起來的地方：和過場裡坐的凳子同一個位置（櫃台左緣在第 52 欄，舞台放大 2 倍）。
const STOOL := 913.0
## 接到鷺的電話以前，老K都在櫃台旁邊（過場裡修鞋子的位置）；講完電話才走去廚房。
const OLD_K := &"ch1_old_k"
const BENCH := 882.0
const DONE := &"ch1_opening_done"
const SHOP_OPEN := &"ch1_shop_open"
## 還給她的那一段播完，票就在她手上了。
const HANDED_OVER := &"ch1_t_tk_flyer_return"
const RETURNED := &"ch1_ticket_returned"
## 第一趟上街走到被封住的路口；回店裡說完，鷺的電話就來了，可以吃飯。
const BLOCKED := &"ch1_o_blocked"
const CHECKED := &"ch1_street_checked"
const CALL := &"ch1_o_call"
## 倉庫門口的守衛櫃：看完櫃門上的紙條，護板就在她手上（和功能開放表的 block 同一個旗標）。
const GUARD_NOTE := &"ch1_o_guard_note"
const BLOCK := &"ability_block"
## 後空地的練習場：忙完之後走到那裡，老K才說一句，不去也沒關係。YARD_EDGE 是後空地與店面之間那道牆（世界 x）。
const YARD := &"ch1_o_yard"
const YARD_EDGE := 496.0
const CALLED: Array[StringName] = [&"ch1_prologue_done", &"ch1_prologue_exit"]

var _level: Level
var _slid := false
var _hint_left := 0.0
var _hint_shown := 0
var _old_k: NpcActor
var _kitchen := 0.0


static func belongs(data: LevelData) -> bool:
	return data.id in [SHOP, STREET, WAREHOUSE]


static func attach(level: Level) -> void:
	if not belongs(level.data):
		return
	var errand := OpeningErrand.new()
	errand.name = "OpeningErrand"
	errand._level = level
	level.add_child(errand)


## 這一圈會播的場景與會寫的旗標（連續性檢查用）。
static func scene_ids() -> PackedStringArray:
	return PackedStringArray([COUNTER, BATTERY, LIT, TRY_FIRST, CALL, YARD] + ANSWERS.keys())


static func flags() -> PackedStringArray:
	return PackedStringArray(ANSWERS.values() + CALLED + [DASH, DONE, RETURNED, CHECKED, BLOCK])


static func decided() -> bool:
	return ANSWERS.values().any(func(flag: StringName) -> bool: return GameState.has_flag(flag))


func _ready() -> void:
	Story.scene_finished.connect(_on_scene_finished)
	if _level.data.id == SHOP:
		_keep_old_k_in_front()
	# 當掉的票已經不在身上，靠決定過的旗標接著換電池；換完還要等電話、等她走到後空地。
	set_physics_process(_level.data.id == SHOP and (StoryItems.owns(ITEM) or decided() or _call_waiting() or GameState.has_flag(DONE)))


func _keep_old_k_in_front() -> void:
	if GameState.has_flag(CALLED[1]) or not (StoryItems.owns(ITEM) or decided()):
		return
	for npc: NpcActor in _level.npc_sources:
		if npc.data.id == OLD_K:
			_old_k = npc
			_kitchen = npc.global_position.x
			npc.global_position.x = BENCH
			npc.turn(1)


static func _call_waiting() -> bool:
	return GameState.has_flag(CHECKED) and not GameState.has_flag(CALLED[1])


func _physics_process(delta: float) -> void:
	var player := _level.player
	if player == null or Story.is_cinematic_active() or GameplayLock.is_locked():
		return
	if _call_waiting():
		if not Story.play(CALL):
			_end_call()
	elif GameState.has_flag(DONE):
		if player.global_position.x < YARD_EDGE:
			set_physics_process(false)
			Story.play(YARD)
	elif not decided():
		if not Story.play(COUNTER):
			_answer(KEPT)   # 問到一半按略過：沒有回答就當作先留著
	elif not GameState.has_flag(DASH):
		if not Story.play(BATTERY):
			_write(DASH)
	elif player.state == Player.State.DASH:
		_slid = true
		_level.hud.clear_context_hint(_hint_shown)
	elif _slid and player.is_on_floor():
		_slid = false
		if not Story.play(LIT):
			_write(DONE)
	elif not _slid:
		_wait_for_slide(delta)


## 滑過以前提示不收掉，鎖著的門換老K開口。
func _wait_for_slide(delta: float) -> void:
	_hint_left -= delta
	if _hint_left > 0.0:
		return
	_hint_left = HINT_TIME
	_hint_shown = _level.hud.show_context_hint(_level.player, Unlocks.hint_for_flag(DASH, Story.language), HINT_TIME, true)
	_doors_say(TRY_FIRST)


func _doors_say(line: StringName) -> void:
	for portal: Portal in _level._portals.values():
		if portal.data.requires_flag == SHOP_OPEN:
			portal.refusal_scene = line


func _on_scene_finished(scene: StringName) -> void:
	if ANSWERS.has(scene) and not decided():
		_sit_by_the_counter()   # 畫面還在過場裡，鏡頭先跟過去
		_answer(ANSWERS[scene])
	elif scene == BATTERY:
		_sit_by_the_counter()
		_write(DASH)
	elif scene == LIT:
		_write(DONE)
	elif scene == BLOCKED:
		_write(CHECKED)
	elif scene == GUARD_NOTE:
		_write(BLOCK)
	elif scene == CALL:
		_end_call()
	elif scene == HANDED_OVER and StoryItems.transfer(ITEM):
		_write(RETURNED)


func _sit_by_the_counter() -> void:
	if _level.data.id == SHOP:
		_level.player.global_position.x = STOOL
		_level.player.facing = -1


func _end_call() -> void:
	for flag in CALLED:
		_write(flag)
	if is_instance_valid(_old_k):
		_old_k.stroll_to(_kitchen)


func _answer(flag: StringName) -> void:
	if flag == PAWNED and StoryItems.transfer(ITEM):
		EventBus.toast_requested.emit(NoticeText.of(&"credits_up") % Progression.add_credits(PAWN_CREDITS))
	_write(flag)


func _write(flag: StringName) -> void:
	GameState.set_flag(flag, true, false)
	Story.outcomes.refresh_derived()   # 前門看的是推得的 ch1_shop_open
	GameState.request_story_save()
