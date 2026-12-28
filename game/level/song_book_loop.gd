class_name SongBookLoop
extends Node
## 第六章的點歌簿（NE-614）：從檔案櫃抱到播放台的燈下 → 翻到夾在最後面的單子 → 夾回去或帶著 → 停電以後屋頂放不放歌。
## 這裡管簿子在哪裡、單子在誰那裡、歌排進去了沒有；字與位置在 data/owned_things/ch6_song_request.json，沒翻也走得完主線。

const PATH := "res://data/owned_things/ch6_song_request.json"
const CHAPTER := &"ch6_unmooring"
const ITEM := &"ch6_song_request"
const CHOICE := &"ch6_song_request_choice"
const UNSET := "unset"
const TAKEN := &"ch6_song_slip_taken"
const RETURNED := &"ch6_song_slip_returned"
const SONG := &"ch6_roof_song"
const RELAYED := &"ali_call_relayed"
const WRITTEN := &"ch6_t_song_console_written"
const CLIPPING: Array[StringName] = [&"ch6_t_song_console_placed", WRITTEN]
const SLIP_WIDE := 3.8
const FORWARD := &"ch6_t_relay_ali_call"
const ROOF_DONE := &"ch6_roof_resolved"
const LEDGER := &"ch6_t_ledger_read"
## 凜在第五章補過「付錢的人」，老K會看到自己的名字。
const PAYER := &"ch6_t_ledger_payer"
const PROP := &"recording_booth__request_book"
const BOOK_ART := preload("res://art/environment/scene_props/recording_booth/recording_booth__request_book_lifted.png")
const STAND_ART := "res://art/environment/scene_props/recording_booth/recording_booth__request_book_stand.png"

var _spec: Dictionary
var _level: Level
var _screen: CounterScreen
var _hands: HeavyCarry
var _clipping: LunchboxHands
## 已經搬過來的簿子，平放在播放台的燈下。
var _on_console: Sprite2D


static func attach(level: Level) -> void:
	if level.data.chapter != CHAPTER:
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var problem := check(parsed)
	if problem != "":
		push_error("[SongBookLoop] %s：%s，點歌簿不能翻。" % [PATH, problem])
		return
	var loop := SongBookLoop.new()
	loop.name = "SongBookLoop"
	loop._spec = parsed
	loop._level = level
	level.add_child(loop)


## 第一個寫錯的地方；沒有就是空字串。
static func check(spec: Variant) -> String:
	if not spec is Dictionary:
		return "要是物件"
	for place: String in ["cabinet", "book"]:
		var entry: Variant = spec.get(place)
		if not entry is Dictionary or not entry.has("level") or not entry.get("stand") is Array or entry["stand"].size() != 2:
			return "%s 要有 level 與 stand（兩個數字）" % place
	for place: String in ["cabinet", "console"]:
		if not spec.get(place) is Dictionary or not spec[place].get("at") is Array or spec[place]["at"].size() != 2:
			return "%s/at 要是兩個數字" % place
	if not (spec.get("leaves") is float) or int(spec["leaves"]) < SongBookPages.FRIDAYS:
		return "leaves 至少要 %d" % SongBookPages.FRIDAYS
	if not spec.get("others") is Array or spec["others"].is_empty() or spec["others"].size() > SongBookPages.FRIDAYS:
		return "others 要有 1～%d 頁" % SongBookPages.FRIDAYS
	for key: String in ["time", "song", "from", "to"]:
		if not spec.get("form") is Dictionary or not spec["form"].get(key) is Dictionary:
			return "form/%s 要有文字" % key
		for page: Variant in spec["others"]:
			if not page is Dictionary or not page.get(key) is Dictionary:
				return "others 的每一頁都要有 %s" % key
	for key: String in ["time", "song", "from", "letter"]:
		if not spec.get("friday") is Dictionary or not spec["friday"].get(key) is Dictionary:
			return "friday/%s 要有文字" % key
	for key: String in ["today", "payer", "return", "keep"]:
		if not spec.get("ledger") is Dictionary or not spec["ledger"].get(key) is Dictionary:
			return "ledger/%s 要有文字" % key
	for key: String in ["look", "flip", "book", "browse"]:
		if not spec.get("prompts") is Dictionary or not spec["prompts"].get(key) is Dictionary:
			return "prompts/%s 要有文字" % key
	return ""


static func scene_ids() -> PackedStringArray:
	return SongBookCounter.scene_ids() + PackedStringArray([LEDGER, PAYER])


static func flags() -> PackedStringArray:
	return PackedStringArray([CHOICE, TAKEN, RETURNED, SONG])


static func choice() -> String:
	return str(GameState.get_flag(CHOICE, UNSET))


## 帳本上寫的是哪一行：看單子現在在哪裡；夾上播放台也算還了。沒看過就沒有。
static func ledger_key() -> String:
	if not GameState.has_flag(TAKEN):
		return ""
	return "keep" if StoryItems.holds(ITEM) else "return"


func _ready() -> void:
	Story.scene_finished.connect(_on_scene_finished)
	var here := String(_level.data.id)
	if here == _spec["cabinet"]["level"]:
		if GameState.has_flag(SONG):
			_hang_slip.call_deferred()
		_add_spot("cabinet", "look", _can_look, _pick_up)
		if GameState.has_flag(TAKEN):
			_lay_down.call_deferred()
	elif here == _spec["book"]["level"]:
		_add_spot("book", "book", _can_read, _read)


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


func _at(place: String) -> Vector2:
	return Vector2(_spec[place]["at"][0], _spec[place]["at"][1])


# ---------------------------------------------------------------------------
# 錄音室：把簿子從檔案櫃抱到燈下
# ---------------------------------------------------------------------------

## 屋頂的事過了以後，那天晚上的歌已經來不及排了。
func _can_look() -> bool:
	return not GameState.has_flag(TAKEN) and not GameState.has_flag(ROOF_DONE) and _standing_at("cabinet")


func _pick_up() -> void:
	_hands = HeavyCarry.new()
	_hands.art = BOOK_ART
	_hands.configure(_level.player, _at("cabinet"), _at("console"))
	_hands.lifted.connect(_empty_stand)
	_hands.put_down.connect(_lay_down)
	_hands.settled.connect(look)
	_level.add_child(_hands)


func _empty_stand() -> void:
	var stand := PropNode.find(get_tree(), PROP)
	if stand != null:
		stand.show_broken(STAND_ART)


func _lay_down() -> void:
	_empty_stand()
	_on_console = HeavyCarry.sprite_of(BOOK_ART)
	_on_console.position = _at("console")
	_on_console.modulate = HeavyCarry.IN_ROOM
	_on_console.z_as_relative = false
	_on_console.z_index = WorldLayers.PROPS + 2
	_level.add_child(_on_console)


## 彎身看燈下的簿子。測試與開發快捷也走這裡。
func look() -> CounterScreen:
	if not is_instance_valid(_screen):
		var screen := SongBookCounter.new()
		screen.cut_off = GameState.has_flag(RELAYED)
		screen.configure(_spec, _level.player)
		screen.decided.connect(_on_decided)
		_screen = screen
		add_child(_screen)
	return _screen


func _on_decided(which: StringName) -> void:
	GameState.set_flag(TAKEN, true)
	GameState.set_flag(CHOICE, String(which))
	if which == &"keep":
		StoryItems.acquire(ITEM)
	else:
		GameState.set_flag(RETURNED, true)
		GameState.set_flag(SONG, not GameState.has_flag(RELAYED))
	Story.outcomes.refresh_derived()   # 播放台看的是推得的「單子還在手上」
	GameState.request_story_save()


# ---------------------------------------------------------------------------
# 當舖：和老K看帳本
# ---------------------------------------------------------------------------

func _can_read() -> bool:
	return GameState.has_flag(StringName(str(_spec["book"]["from"]))) and _standing_at("book") and not LedgerVisitors.talking(_level) and not LanternLoop.towel_waits()


func _read() -> void:
	var peek := LedgerPeek.new()
	PayerLedger.fill_in(peek, RecorderLoop.local(_spec["ledger"][ledger_key()]) if ledger_key() != "" else "")
	peek.talks = [LEDGER]
	if GameState.has_flag(PayerLedger.FILLED):
		peek.talks.append(PAYER)
	peek.configure(_spec, _level.player)
	_screen = peek
	add_child(peek)


## 播放台：把單子夾到那三張後面；單子已經還給蘇的，先捏著一張空白的寫好再夾。
func _clip_after(scene: StringName) -> void:
	if not scene in CLIPPING or String(_level.data.id) != _spec["cabinet"]["level"] or is_instance_valid(_clipping):
		return
	if scene == WRITTEN:
		var writing := _paper()
		writing.writes = 3
		writing.configure(_level.player)
		writing.tree_exited.connect(_clip)
		_clipping = writing
		_level.add_child(writing)
	else:
		_clip()


func _paper() -> LunchboxHands:
	var hands := LunchboxHands.new()
	hands.art = load(CounterScreen.ART + "request_slip.webp") as Texture2D
	hands.wide = SLIP_WIDE
	hands.sound = &"foley_paper"
	hands.pinch = 4.0
	hands.modulate = HeavyCarry.IN_ROOM
	return hands


func _clip() -> void:
	if not is_inside_tree() or _level.player.is_dead():
		return
	var hands := _paper()
	hands.configure(_level.player, _at("tape"))
	hands.put_down.connect(_hang_slip)
	_clipping = hands
	_level.add_child.call_deferred(hands)


func _hang_slip() -> void:
	var slip := LunchboxHands.box_sprite(load(CounterScreen.ART + "request_slip.webp") as Texture2D, SLIP_WIDE)
	slip.position = _at("tape")
	slip.rotation = 0.2
	slip.modulate = HeavyCarry.IN_ROOM
	slip.z_as_relative = false
	slip.z_index = WorldLayers.ENTITY_BEHIND - 1   # 夾在錄音機前面，手放開也看得到
	_level.add_child(slip)


## 排好以後才把電話轉走：蘇的線斷了，歌掉出來，要去播放台補寫一張。
func _on_scene_finished(scene: StringName) -> void:
	_clip_after(scene)   # 說話時場景是停住的，說完手才動
	if scene == FORWARD and GameState.has_flag(RETURNED) and GameState.has_flag(SONG):
		GameState.set_flag(SONG, false)
		Story.outcomes.refresh_derived()
		GameState.request_story_save()
		Story.play.call_deferred(SongBookCounter.BACK)
