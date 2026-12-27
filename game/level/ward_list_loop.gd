class_name WardListLoop
extends Node
## 病房的寄放清單（NE-614 第四章）：從輸送帶上追回來 → 在安全臺的工作檯上塗出字 → 拿回去給護理員、投進回收櫃、帶在身上。
## 這裡只管「現在在誰手上」；字與位置在 data/owned_things/ch4_ward_list.json，沒拿也走得完主線。鷺離開以後就不再問。

const PATH := "res://data/owned_things/ch4_ward_list.json"
const CHAPTER := &"ch4_hollow"
const ITEM := &"ch4_ward_list"
const CHOICE := &"ch4_ward_list_choice"
const UNSET := "unset"
const RETURNED := &"ch4_ward_list_returned"
const SOLD := &"ch4_ward_list_sold"
const RACK_SEEN := &"ch4_umbrella_rack_seen"
## 員工梯開了：拿到鑰匙，也聽過廠內廣播。
const STAIRS := &"ch4_staff_stairs_open"
const BRIEFED := &"ch4_cleaning_briefing_read"
const EGRET_GONE := &"ch4_egret_departed"
const NURSE := &"ch4_t_list_nurse"
const POSTED := &"ch4_t_list_sell"
const RACK := &"ch4_t_list_rack_kept"
const NEXT_ROW := &"ch4_b_list_next"
const LIST_WIDE := 10.0
## 廠房裡暗，紙不能比燈還亮。
const PAPER_IN_ROOM := Color(0.74, 0.75, 0.74)

var _spec: Dictionary
var _level: Level
var _screen: CounterScreen
var _hands: LunchboxHands


static func attach(level: Level) -> void:
	if level.data.chapter != CHAPTER:
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var problem := check(parsed)
	if problem != "":
		push_error("[WardListLoop] %s：%s，單子只能看不能用。" % [PATH, problem])
		return
	var loop := WardListLoop.new()
	loop.name = "WardListLoop"
	loop._spec = parsed
	loop._level = level
	level.add_child(loop)


## 第一個寫錯的地方；沒有就是空字串。
static func check(spec: Variant) -> String:
	if not spec is Dictionary:
		return "要是物件"
	for place: String in ["bench", "box", "rack", "book"]:
		var entry: Variant = spec.get(place)
		if not entry is Dictionary or not entry.has("level") or not entry.get("stand") is Array or entry["stand"].size() != 2:
			return "%s 要有 level 與 stand（兩個數字）" % place
	if not spec["box"].get("at") is Array or spec["box"]["at"].size() != 2:
		return "box/at 要是兩個數字"
	if not spec.get("lanes") is Dictionary or not spec["lanes"].has("level") or float(spec.get("early", 0.0)) < 1.0:
		return "lanes 要有 level，early 要至少是 1"
	if not spec.get("rows") is Array or spec["rows"].size() != WardListCounter.RULES.size() - 1:
		return "rows 要有 %d 格" % (WardListCounter.RULES.size() - 1)
	for row: Variant in spec["rows"]:
		if not row is Dictionary or not row.get("text") is Dictionary or not row.has("left"):
			return "rows 的每一格要有 text 與 left"
	for key: String in ["today", "payer", "return", "sell", "keep"]:
		if not spec.get("ledger") is Dictionary or not spec["ledger"].get(key) is Dictionary:
			return "ledger/%s 要有文字" % key
	for key: String in ["look", "rub", "hint", "post", "rack", "book", "browse"]:
		if not spec.get("prompts") is Dictionary or not spec["prompts"].get(key) is Dictionary:
			return "prompts/%s 要有文字" % key
	return ""


static func scene_ids() -> PackedStringArray:
	return WardListCounter.scene_ids() + PackedStringArray([POSTED, RACK, NEXT_ROW])


static func flags() -> PackedStringArray:
	return PackedStringArray([CHOICE, RETURNED, SOLD, RACK_SEEN, STAIRS])


static func choice() -> String:
	return str(GameState.get_flag(CHOICE, UNSET))


## 帳本上寫的是哪一行：看單子後來真的在哪裡，不是看她當時怎麼說。沒拿過就沒有。
static func ledger_key() -> String:
	if GameState.has_flag(SOLD):
		return "sell"
	if GameState.has_flag(RETURNED):
		return "return"
	return "keep" if StoryItems.holds(ITEM) else ""


func _ready() -> void:
	Story.scene_finished.connect(_on_scene_finished)
	_open_stairs()
	var here := String(_level.data.id)
	if here == _spec["bench"]["level"]:
		_add_spot("bench", "look", _can_look, look)
	if here == _spec["box"]["level"]:
		_add_spot("box", "post", _can_post, _post)
	if here == _spec["rack"]["level"]:
		_add_spot("rack", "rack", _can_see_rack, _see_rack)
	if here == _spec["book"]["level"]:
		_add_spot("book", "book", _can_read, _read)
	if here == _spec["lanes"]["level"]:
		_watch_lanes.call_deferred()   # 清掃線擺好了才找得到


func _add_spot(place: String, prompt: String, ready: Callable, use: Callable) -> void:
	var spot := LampSearch.Spot.new()
	spot.is_ready = ready
	spot.use = use
	spot.text = RecorderLoop.text.bind(_spec, prompt)
	spot.position = Vector2((float(_spec[place]["stand"][0]) + float(_spec[place]["stand"][1])) * 0.5, _level.player.global_position.y)
	_level.add_child(spot)


func _standing_at(place: String) -> bool:
	var player := _level.player
	return not is_instance_valid(_screen) and not is_instance_valid(_hands) and player.state == Player.State.NORMAL and player.is_on_floor() and not player.is_dead() \
			and player.global_position.x >= float(_spec[place]["stand"][0]) and player.global_position.x <= float(_spec[place]["stand"][1])


# ---------------------------------------------------------------------------
# 安全臺：工作檯上塗、回收櫃投
# ---------------------------------------------------------------------------

func _can_look() -> bool:
	return choice() == UNSET and StoryItems.holds(ITEM) and not GameState.has_flag(EGRET_GONE) and _standing_at("bench")


## 彎身看工作檯。測試與開發快捷也走這裡。
func look() -> CounterScreen:
	if not is_instance_valid(_screen):
		_screen = WardListCounter.new()
		_screen.configure(_spec, _level.player)
		_screen.decided.connect(_on_decided)
		add_child(_screen)
	return _screen


func _on_decided(which: StringName) -> void:
	GameState.set_flag(CHOICE, String(which))
	GameState.request_story_save()


func _can_post() -> bool:
	return choice() == "sell" and StoryItems.holds(ITEM) and not GameState.has_flag(EGRET_GONE) and _standing_at("box")


func _post() -> void:
	_hands = LunchboxHands.new()
	_hands.art = load(CounterScreen.ART + "ward_list.png") as Texture2D
	_hands.wide = LIST_WIDE
	_hands.sound = &"foley_paper"
	_hands.modulate = PAPER_IN_ROOM
	_hands.post_into(_level.player, Vector2(_spec["box"]["at"][0], _spec["box"]["at"][1]))
	_hands.put_down.connect(_on_posted)
	_hands.stood.connect(func() -> void: Story.play(POSTED))
	_level.add_child(_hands)


func _on_posted() -> void:
	if not StoryItems.transfer(ITEM):
		return
	GameState.set_flag(SOLD, true)
	EventBus.toast_requested.emit(NoticeText.of(&"credits_up") % Progression.add_credits(int(_spec["sell_credits"])))
	GameState.request_story_save()


# ---------------------------------------------------------------------------
# 清理工作帶：帶著單子，清掃線要動之前就看得出來
# ---------------------------------------------------------------------------

func _watch_lanes() -> void:
	if not StoryItems.holds(ITEM):
		return
	for lane: FactorySweepLane in _level.find_children("*", "FactorySweepLane", true, false):
		lane.early = float(_spec["early"])
		lane.warned.connect(_row_fades)


func _row_fades() -> void:
	if choice() != UNSET and not Story.was_seen(NEXT_ROW):
		Story.play(NEXT_ROW)


# ---------------------------------------------------------------------------
# 病房外：員工梯、傘架；當舖：帳本上的那一行
# ---------------------------------------------------------------------------

func _open_stairs() -> void:
	if GameState.has_flag(RETURNED) and GameState.has_flag(BRIEFED):
		GameState.set_flag(STAIRS, true)


func _can_see_rack() -> bool:
	return GameState.has_flag(EGRET_GONE) and StoryItems.holds(ITEM) and not GameState.has_flag(RACK_SEEN) and _standing_at("rack")


func _see_rack() -> void:
	GameState.set_flag(RACK_SEEN, true)
	Story.play(RACK)


func _can_read() -> bool:
	return ledger_key() != "" and GameState.has_flag(StringName(str(_spec["book"]["from"]))) and _standing_at("book")


func _read() -> void:
	var ledger: Dictionary = _spec["ledger"]
	var peek := LedgerPeek.new()
	peek.heading = RecorderLoop.local(ledger["today"])
	peek.payer = RecorderLoop.local(ledger["payer"])
	peek.lines = PackedStringArray([RecorderLoop.local(ledger[ledger_key()]).format({"amount": int(_spec["sell_credits"])})])
	peek.configure(_spec, _level.player)
	_screen = peek
	add_child(peek)


func _on_scene_finished(scene: StringName) -> void:
	if scene != NURSE or not StoryItems.transfer(ITEM):
		return
	GameState.set_flag(RETURNED, true)
	_open_stairs()
	GameState.request_story_save()
