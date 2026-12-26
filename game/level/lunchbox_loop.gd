class_name LunchboxLoop
extends Node
## 老賈的鐵便當盒（NE-614 第三章）：從診所櫃子上拿下來 → 在掛號櫃台上敲開 → 放回他桌上、帶在身上，晚上也可以當給老K。
## 這裡只管「現在在誰手上」；字與位置在 data/owned_things/ch3_lunchbox.json，沒拿也走得完主線。

const PATH := "res://data/owned_things/ch3_lunchbox.json"
const CHAPTER := &"ch3_clearwater"
const ITEM := &"ch3_iron_lunchbox"
const CHOICE := &"ch3_lunchbox_choice"
const UNSET := "unset"
const RETURNED := &"ch3_lunchbox_returned"
const PAWNED := &"ch3_lunchbox_pawned"
const SHELF := &"ch3_t_lunchbox_shelf"
const ON_DESK := &"ch3_t_lunchbox_desk"
const PAWN := &"ch3_t_lunchbox_pawn"
const KNOCK := &"ch3_b_lunch_knock"
const NOON_BOX := &"ch3_b_lunch_noon_box"
const NURSES: Array[StringName] = [&"ch3_zhi", &"ch3_zhi_round"]
## 她在櫃台旁邊這個範圍內才問得到。
const NURSE_NEAR := 70.0
## 送完飯她留在走廊：凜拿到便當盒時，她從畫面外這麼遠走回來。
const OUT_OF_VIEW := 350.0
const KNOCK_REST := 10.0

var _spec: Dictionary
var _level: Level
var _spot: LampSearch.Spot
var _screen: CounterScreen
var _hands: LunchboxHands
var _on_desk: Sprite2D
var _boss: JanusBoss
var _rest := 0.0


static func attach(level: Level) -> void:
	if level.data.chapter != CHAPTER:
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var problem := check(parsed)
	if problem != "":
		push_error("[LunchboxLoop] %s：%s，便當盒只能看不能用。" % [PATH, problem])
		return
	var loop := LunchboxLoop.new()
	loop.name = "LunchboxLoop"
	loop._spec = parsed
	loop._level = level
	level.add_child(loop)


## 第一個寫錯的地方；沒有就是空字串。
static func check(spec: Variant) -> String:
	if not spec is Dictionary:
		return "要是物件"
	for place: String in ["reception", "desk", "book"]:
		var entry: Variant = spec.get(place)
		if not entry is Dictionary or not entry.has("level") or not entry.get("stand") is Array or entry["stand"].size() != 2:
			return "%s 要有 level 與 stand（兩個數字）" % place
	if not spec["reception"].has("nurse"):
		return "reception/nurse 要有芷姐站的位置"
	if not spec["desk"].get("at") is Array or spec["desk"]["at"].size() != 2:
		return "desk/at 要是兩個數字"
	if not spec.get("rust") is Array or spec["rust"].size() != LunchboxCounter.SPOTS.size() or spec["rust"].max() < 1:
		return "rust 要有 %d 個數字，至少一個地方是鏽住的" % LunchboxCounter.SPOTS.size()
	if not spec.get("names") is Array or spec["names"].is_empty():
		return "names 要有名字"
	if not spec.get("label") is Dictionary:
		return "label 要有蓋子上寫的字"
	for key: String in ["today", "payer", "return", "keep", "pawn"]:
		if not spec.get("ledger") is Dictionary or not spec["ledger"].get(key) is Dictionary:
			return "ledger/%s 要有文字" % key
	for key: String in ["look", "knock", "hint", "put", "take_out", "book", "browse"]:
		if not spec.get("prompts") is Dictionary or not spec["prompts"].get(key) is Dictionary:
			return "prompts/%s 要有文字" % key
	return ""


static func scene_ids() -> PackedStringArray:
	return LunchboxCounter.scene_ids() + PackedStringArray([ON_DESK, KNOCK, NOON_BOX])


static func flags() -> PackedStringArray:
	return PackedStringArray([CHOICE, RETURNED, PAWNED])


static func choice() -> String:
	return str(GameState.get_flag(CHOICE, UNSET))


## 帳本上寫的是哪一行；還沒決定就沒有。
static func ledger_key() -> String:
	if GameState.has_flag(PAWNED):
		return "pawn"
	if GameState.has_flag(RETURNED):
		return "return"
	return "keep" if choice() != UNSET else ""


func _ready() -> void:
	Story.scene_finished.connect(_on_scene_finished)
	var here := String(_level.data.id)
	if here == _spec["reception"]["level"]:
		_add_spot("reception", "look", _can_look, look)
		if StoryItems.holds(ITEM) and choice() == UNSET and GameState.has_flag(MealRound.DONE):
			_bring_nurse.call_deferred(false)
	elif here == _spec["desk"]["level"]:
		_add_spot("desk", "put", _can_put, _put)
		_ready_hall.call_deferred()   # 守門人進場了才找得到
	elif here == _spec["book"]["level"]:
		_add_spot("book", "book", _can_read, _read)


func _add_spot(place: String, prompt: String, ready: Callable, use: Callable) -> void:
	_spot = LampSearch.Spot.new()
	_spot.is_ready = ready
	_spot.use = use
	_spot.text = RecorderLoop.text.bind(_spec, prompt)
	_spot.position = Vector2((float(_spec[place]["stand"][0]) + float(_spec[place]["stand"][1])) * 0.5, _level.player.global_position.y)
	_level.add_child(_spot)


func _standing_at(place: String) -> bool:
	var player := _level.player
	return not is_instance_valid(_screen) and not is_instance_valid(_hands) and player.state == Player.State.NORMAL and player.is_on_floor() and not player.is_dead() \
			and player.global_position.x >= float(_spec[place]["stand"][0]) and player.global_position.x <= float(_spec[place]["stand"][1])


func _physics_process(delta: float) -> void:
	_rest = maxf(0.0, _rest - delta)
	if is_instance_valid(_on_desk) and is_instance_valid(_boss):
		_on_desk.visible = not _boss.is_resting()   # 吃飯的時候拿在他手邊
	if _rest <= 0.0 and choice() == "keep" and StoryItems.holds(ITEM) and Input.is_action_just_pressed(&"interact") and Input.is_action_pressed(&"move_down") and _can_knock():
		knock()


# ---------------------------------------------------------------------------
# 診所：芷姐在的時候把便當盒放上掛號櫃台
# ---------------------------------------------------------------------------

func _nurse() -> NpcActor:
	for npc: NpcActor in get_tree().get_nodes_in_group(NpcActor.GROUP):
		if npc.data != null and npc.data.id in NURSES and npc.is_present():
			return npc
	return null


func _can_look() -> bool:
	if choice() != UNSET or not StoryItems.holds(ITEM) or not _standing_at("reception"):
		return false
	var nurse := _nurse()
	return nurse != null and not nurse.is_strolling() and absf(nurse.global_position.x - float(_spec["reception"]["nurse"])) <= NURSE_NEAR and GameState.has_flag(&"ch3_clinic_access")


## 送完飯她在走廊那一頭；要問她便當盒的事，她得回到掛號櫃台。
func _bring_nurse(walking: bool) -> void:
	var nurse := _nurse()
	var at := float(_spec["reception"]["nurse"])
	if nurse == null or absf(nurse.global_position.x - at) <= NURSE_NEAR:
		return
	if walking:
		nurse.global_position.x = minf(nurse.global_position.x, _level.player.global_position.x + OUT_OF_VIEW)
		nurse.stroll_to(at)
	else:
		nurse.global_position.x = at


## 彎身看櫃台。測試與開發快捷也走這裡。
func look() -> CounterScreen:
	if not is_instance_valid(_screen):
		var nurse := _nurse()
		if nurse != null:
			nurse.turn(1 if _level.player.global_position.x > nurse.global_position.x else -1)
			_level.player.facing = -nurse.looks()
		_screen = LunchboxCounter.new()
		_screen.configure(_spec, _level.player)
		_screen.decided.connect(_on_decided)
		add_child(_screen)
	return _screen


func _on_decided(which: StringName) -> void:
	GameState.set_flag(CHOICE, String(which))
	GameState.request_story_save()
	if which == &"keep":
		EventBus.toast_requested.emit(InputBindings.format(RecorderLoop.text(_spec, "take_out")))


# ---------------------------------------------------------------------------
# 門禁大廳：放回他桌上，或在他面前敲
# ---------------------------------------------------------------------------

func _ready_hall() -> void:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is JanusBoss and _level.is_ancestor_of(node):
			_boss = node
	if GameState.has_flag(RETURNED):
		_show_on_desk()


func _show_on_desk() -> void:
	_on_desk = LunchboxHands.box_sprite()
	_on_desk.position = _desk_at()
	_on_desk.z_as_relative = false
	_on_desk.z_index = WorldLayers.PROPS + 1
	_level.add_child(_on_desk)
	if is_instance_valid(_boss):
		_boss.has_lunchbox = true


func _desk_at() -> Vector2:
	return Vector2(_spec["desk"]["at"][0], _spec["desk"]["at"][1])


func _can_put() -> bool:
	return choice() == "return" and StoryItems.holds(ITEM) and _standing_at("desk")


func _put() -> void:
	var hands := _take_hands(_desk_at())
	hands.put_down.connect(_on_put)
	hands.stood.connect(_after_put)


func _on_put() -> void:
	if not StoryItems.transfer(ITEM):
		return
	GameState.set_flag(RETURNED, true)
	_show_on_desk()
	GameState.request_story_save()


## 手收回來、站直了才說話，不然她會彎著腰停在那裡。
func _after_put() -> void:
	if GameState.has_flag(RETURNED):
		Story.play(ON_DESK)


func _take_hands(desk := Vector2.INF) -> LunchboxHands:
	_hands = LunchboxHands.new()
	_hands.configure(_level.player, desk)
	_level.add_child(_hands)
	return _hands


func _can_knock() -> bool:
	var player := _level.player
	return not is_instance_valid(_hands) and player.state == Player.State.NORMAL and player.is_on_floor() and not player.is_dead() \
			and not player.carry.is_holding() and not GameplayLock.is_locked() and Story.framing.interaction_prompt_target() == null


## 拿出來敲三下；守門人聽得見就停手。
func knock() -> void:
	_rest = KNOCK_REST
	_take_hands().knocked.connect(_heard)


func _heard() -> void:
	if is_instance_valid(_boss) and _boss.hear_lunchbox():
		Story.cut_radio()   # 他正在道歉的那一句停在一半
		Story.play(KNOCK)


# ---------------------------------------------------------------------------
# 當舖：帳本上的那一行
# ---------------------------------------------------------------------------

func _can_read() -> bool:
	return ledger_key() != "" and GameState.has_flag(StringName(str(_spec["book"]["from"]))) and _standing_at("book")


func _read() -> void:
	var ledger: Dictionary = _spec["ledger"]
	var peek := LedgerPeek.new()
	peek.heading = RecorderLoop.local(ledger["today"])
	peek.payer = RecorderLoop.local(ledger["payer"])
	peek.lines = PackedStringArray([RecorderLoop.local(ledger[ledger_key()]).format({"amount": int(_spec["pawn_credits"])})])
	peek.configure(_spec, _level.player)
	_screen = peek
	add_child(peek)


func _on_scene_finished(scene: StringName) -> void:
	match scene:
		SHELF:
			if GameState.has_flag(MealRound.DONE):
				_bring_nurse(true)
		JanusBoss.LUNCH_SCENE:
			if GameState.has_flag(RETURNED):
				Story.play.call_deferred(NOON_BOX)
		PAWN:
			if StoryItems.transfer(ITEM):
				GameState.set_flag(PAWNED, true)
				EventBus.toast_requested.emit(NoticeText.of(&"credits_up") % Progression.add_credits(int(_spec["pawn_credits"])))
				GameState.request_story_save()
