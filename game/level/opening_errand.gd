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
const DONE := &"ch1_opening_done"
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
	return PackedStringArray([COUNTER, BATTERY, LIT, CALL, YARD] + ANSWERS.keys())


static func flags() -> PackedStringArray:
	return PackedStringArray(ANSWERS.values() + CALLED + [DASH, DONE, RETURNED, CHECKED, BLOCK])


static func decided() -> bool:
	return ANSWERS.values().any(func(flag: StringName) -> bool: return GameState.has_flag(flag))


func _ready() -> void:
	Story.scene_finished.connect(_on_scene_finished)
	# 當掉的票已經不在身上，靠決定過的旗標接著換電池；換完還要等電話、等她走到後空地。
	set_physics_process(_level.data.id == SHOP and (StoryItems.owns(ITEM) or decided() or _call_waiting() or GameState.has_flag(DONE)))


static func _call_waiting() -> bool:
	return GameState.has_flag(CHECKED) and not GameState.has_flag(CALLED[1])


func _physics_process(_delta: float) -> void:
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
	elif _slid and player.is_on_floor():
		_slid = false
		if not Story.play(LIT):
			_write(DONE)


func _on_scene_finished(scene: StringName) -> void:
	if ANSWERS.has(scene) and not decided():
		_answer(ANSWERS[scene])
	elif scene == BATTERY:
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


func _end_call() -> void:
	for flag in CALLED:
		_write(flag)


func _answer(flag: StringName) -> void:
	if flag == PAWNED and StoryItems.transfer(ITEM):
		EventBus.toast_requested.emit(NoticeText.of(&"credits_up") % Progression.add_credits(PAWN_CREDITS))
	_write(flag)


func _write(flag: StringName) -> void:
	GameState.set_flag(flag, true, false)
	Story.outcomes.refresh_derived()   # 前門看的是推得的 ch1_shop_open
	GameState.request_story_save()
