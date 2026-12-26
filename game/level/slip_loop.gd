class_name SlipLoop
extends Node
## 第二章寫著「清」的單子（NE-614）：早上顧完櫃台掉出來 → 在櫃台上攤平 → 還榕伯、拿給鷺、先帶在身上。
## 這裡只管「現在在誰手上」；字與位置在 data/owned_things/ch2_slip.json，不顧櫃台也走得完主線。

const PATH := "res://data/owned_things/ch2_slip.json"
const ITEM := &"ch2_paid_slip"
const CHOICE := &"ch2_slip_choice"
const UNSET := "unset"
const FOUND := &"ch2_t_slip_found"
## 播完這一段，東西就不在凜手上了。
const HANDED_BACK := &"ch2_t_slip_banyan_return"
const LENT_OUT := &"ch2_t_slip_sell"
## 屋頂上喝完茶、接下委託的那一段：說完就把單子拿給她。
const TEA_DONE := &"ch2_t_s03_rain"
const RETURNED := &"ch2_slip_returned"
const LENT := &"ch2_slip_lent"
## 說好要拿給鷺：在屋頂和她說話時接得到（data/npcs/ch2_egret.tres）。
const FOR_EGRET := &"ch2_slip_for_egret"
const DOORMAN := &"ch2_b_slip_doorman"
## 說到這一段時，單子遞給誰。
const RECEIVERS: Dictionary[StringName, StringName] = {HANDED_BACK: &"ch2_banyan", LENT_OUT: &"ch2_egret"}
## 說到這一段時，單子舉給誰看，說完收回去。
const SHOWN_TO: Dictionary[StringName, StringName] = {&"ch2_t_slip_vig": &"ch2_vig"}
const SHOW_SECONDS := 2.2
## 帳房門口的人看過那個字了。
const SHOWN := &"ch2_slip_door_shown"
## 只說一次的幾段：播完就記下來。
const TOLD: Dictionary[StringName, StringName] = {
	&"ch2_t_slip_banyan_sold": &"ch2_slip_banyan_asked", &"ch2_t_slip_banyan_kept": &"ch2_slip_banyan_asked",
	&"ch2_t_slip_vig": &"ch2_slip_vig_seen"}

var _spec: Dictionary
var _level: Level
var _screen: CounterScreen
var _spot: LampSearch.Spot
var _hands: SlipHandover


static func attach(level: Level) -> void:
	if String(level.data.chapter) != "ch2_heron":
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var problem := check(parsed)
	if problem != "":
		push_error("[SlipLoop] %s：%s，單子不在櫃台上看。" % [PATH, problem])
		return
	var loop := SlipLoop.new()
	loop.name = "SlipLoop"
	loop._spec = parsed
	loop._level = level
	level.add_child(loop)


## 第一個寫錯的地方；沒有就是空字串。
static func check(spec: Variant) -> String:
	if not spec is Dictionary:
		return "要是物件"
	for key: String in ["slip", "ledger", "prompts"]:
		if not spec.get(key) is Dictionary:
			return key + " 要是物件"
	if not spec.get("weights") is Array or spec["weights"].size() < 3:
		return "weights 要有三樣東西，不然壓不住剩下的三個角"
	for entry: Variant in spec["weights"]:
		if not entry is Dictionary or not entry.get("at") is Array or entry["at"].size() != 2 or not entry.has_all(["art", "width", "base"]):
			return "weights 每一樣要有 art、width、base、at"
	if not spec.get("stand") is Array or spec["stand"].size() != 2:
		return "stand 要是兩個數字"
	for key: String in ["today", "payer", "return", "sell", "keep"]:
		if not spec["ledger"].get(key) is Dictionary:
			return "ledger/%s 要有文字" % key
	if not spec["ledger"].get("morning") is String or not ResourceLoader.exists(spec["ledger"]["morning"]):
		return "ledger/morning 找不到早上的櫃台"
	if not spec.get("door") is Dictionary or not spec["door"].has_all(["level", "at", "reach", "face", "until", "hush"]):
		return "door 要有 level、at、reach、face、until、hush"
	for key: String in ["look", "pick", "put", "hint", "browse", "show"]:
		if not spec["prompts"].get(key) is Dictionary:
			return "prompts/%s 要有文字" % key
	return ""


static func scene_ids() -> PackedStringArray:
	return CounterScreen.scene_ids()


static func flags() -> PackedStringArray:
	return PackedStringArray([CHOICE, RETURNED, LENT, FOR_EGRET, SHOWN, &"ch2_slip_banyan_asked", &"ch2_slip_vig_seen"])


## 單子帶在身上：帳房門口的人看到那個字就不攔。
static func carried() -> bool:
	return choice() == "keep" and StoryItems.holds(ITEM)


static func choice() -> String:
	return str(GameState.get_flag(CHOICE, UNSET))


func _ready() -> void:
	Story.scene_started.connect(_on_scene_started)
	Story.scene_finished.connect(_on_scene_finished)
	if String(_level.data.id) == _spec["shop"]:
		_spot = LampSearch.Spot.new()   # 沒看完就離開過：東西還在櫃台上，回來接著看
		_spot.is_ready = _can_look
		_spot.use = look
		_spot.text = RecorderLoop.text.bind(_spec, "look")
		_spot.position = Vector2((float(_spec["stand"][0]) + float(_spec["stand"][1])) * 0.5, _level.player.global_position.y)
		_level.add_child(_spot)
	elif String(_level.data.id) == _spec["door"]["level"]:
		if GameState.has_flag(SHOWN):
			_wave_through.call_deferred()
		_spot = LampSearch.Spot.new()
		_spot.is_ready = _can_show
		_spot.use = _show_at_door
		_spot.text = RecorderLoop.text.bind(_spec, "show")
		_spot.position = Vector2(float(_spec["door"]["at"]), _level.player.global_position.y)
		_level.add_child(_spot)


func _can_show() -> bool:
	var player := _level.player
	return carried() and not GameState.has_flag(SHOWN) and not GameState.has_flag(StringName(str(_spec["door"]["until"]))) \
			and player.state == Player.State.NORMAL and player.is_on_floor() and absf(player.global_position.x - float(_spec["door"]["at"])) <= float(_spec["door"]["reach"])


## 把單子舉給門口的人看。
func _show_at_door() -> void:
	var player := _level.player
	player.facing = 1 if float(_spec["door"]["face"]) >= player.global_position.x else -1
	GameState.set_flag(SHOWN, true)
	GameState.request_story_save()
	_wave_through()
	Story.drop_bubbles(_spec["door"]["hush"])   # 他們聊到一半，看到紙就停下來
	var hands := _hold_out_to(&"ch2_ledger_guard")
	if hands != null:
		hands.show_only(SHOW_SECONDS)
	Story.play(DOORMAN)


## 說話的時候單子拿在凜伸出去的手上；找不到對方就不演，字照樣說。
func _hold_out_to(who: StringName) -> SlipHandover:
	for npc: NpcActor in get_tree().get_nodes_in_group(NpcActor.GROUP):
		if npc.data != null and npc.data.id == who and npc.is_present():
			_hands = SlipHandover.new()
			_hands.configure(_level.player, npc)
			_level.add_child(_hands)
			return _hands
	return null


func _on_scene_started(scene: StringName, _mode: StringName) -> void:
	if RECEIVERS.has(scene) and not is_instance_valid(_hands):
		_hold_out_to(RECEIVERS[scene])
	elif SHOWN_TO.has(scene) and not is_instance_valid(_hands) and _hold_out_to(SHOWN_TO[scene]) != null:
		_hands.raise()


## 看過字以後他們就不動手，除非先打他們。
func _wave_through() -> void:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is Enemy and _level.is_ancestor_of(node):
			(node as Enemy).let_pass()


func _can_look() -> bool:
	var player := _level.player
	return choice() == UNSET and StoryItems.holds(ITEM) and not is_instance_valid(_screen) and player.state == Player.State.NORMAL and player.is_on_floor() and not player.is_dead() \
			and player.global_position.x >= float(_spec["stand"][0]) and player.global_position.x <= float(_spec["stand"][1])


## 彎身看櫃台。測試與開發快捷也走這裡。
func look() -> CounterScreen:
	if not is_instance_valid(_screen):
		_screen = CounterScreen.new()
		_screen.configure(_spec, _level.player)
		_screen.decided.connect(_on_decided)
		add_child(_screen)
	return _screen


func _on_decided(which: StringName) -> void:
	GameState.set_flag(CHOICE, String(which))
	if which == &"sell":
		GameState.set_flag(FOR_EGRET, true)
	GameState.request_story_save()


func _on_scene_finished(scene: StringName) -> void:
	if TOLD.has(scene):
		GameState.set_flag(TOLD[scene], true)
		GameState.request_story_save()
	if SHOWN_TO.has(scene) and is_instance_valid(_hands):
		_hands.lower()
	match scene:
		FOUND:
			if String(_level.data.id) == _spec["shop"] and choice() == UNSET:
				look()
		TEA_DONE:
			if GameState.has_flag(FOR_EGRET) and StoryItems.holds(ITEM):
				Story.play.call_deferred(LENT_OUT)
		HANDED_BACK:
			if StoryItems.transfer(ITEM):
				GameState.set_flag(RETURNED, true)
				_pass_over()
				GameState.request_story_save()
		LENT_OUT:
			if StoryItems.transfer(ITEM):
				GameState.set_flag(LENT, true)
				_pass_over()
				EventBus.toast_requested.emit(NoticeText.of(&"credits_up") % Progression.add_credits(int(_spec["sell_credits"])))
				GameState.request_story_save()


func _pass_over() -> void:
	if is_instance_valid(_hands):
		_hands.pass_over()
