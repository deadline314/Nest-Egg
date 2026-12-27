class_name RecorderLoop
extends Node
## 紅色錄音機的一圈（NE-612）：街上摔下來 → 撿起來 → 櫃台看清楚 → 還、當、留。
## 位置與文字在 data/owned_things/ch1_recorder.json；不撿也走得完主線。這裡只管「現在在誰手上」和這一區要放什麼。

const PATH := "res://data/owned_things/ch1_recorder.json"
const ITEM := &"ch1_recorder"
const KEPT := &"ch1_recorder_kept"
const DECISIONS: Dictionary[StringName, StringName] = {
	&"return": RETURNING, &"pawn": PAWNED, &"keep": KEPT}
const RETURNING := &"ch1_recorder_returning"
const PAWNED := &"ch1_recorder_pawned"
const PICKUP := &"ch1_t_rec_pickup"
## 還給她的那一段播完，東西就在她手上了。
const HANDED_OVER := &"ch1_t_rec_flyer_return"
const RETURNED := &"ch1_recorder_returned"
## 當掉以後離開過當舖，老K才來得及借給別人。
const LENT := &"ch1_recorder_with_guard"
const STALL_TALK := &"ch1_b_rec_stall_lit"
const GUARD_TALK := &"ch1_b_rec_guard"
const GUARD_VOICE := &"wh_guard"
const PROP_DIR := "res://data/environment/scene_props/%s.tres"
const STALL_SONG := "res://audio/music/safe_pawnshop.ogg"
const TALK_NEAR := 150.0
const STALL_FREE := 180.0
## 守衛聽一段、倒回去、再聽一段；等宵夜的那個聽到碗聲會站在那裡等這麼久。
const LISTEN_SECONDS := 5.0
const REWIND_SECONDS := 1.6
const NOODLE_WAIT := 12.0
## 丟到畫面下面撿不回來的地方多遠就算掉了：自己回到身上，不會弄丟別人的東西。
const LOST_BELOW := 420.0

var _spec: Dictionary
var _level: Level
var _out: TapeRecorder
var _spot: LampSearch.Spot
var _counter: RecorderCounter
var _shelf_left := -1.0
var _bumper: Enemy
var _on_shelf: RecorderBody
## 棚子亮著、放著歌的那台，或守衛桌上那台。
var _shown: RecorderBody
var _handover: RecorderHandover
var _guard: Enemy
var _guard_time := 0.0
var _talk_at := Vector2.INF
var _talk := &""


## 這一關有沒有錄音機的事。
static func belongs(data: LevelData) -> bool:
	return data.id in [&"ch1_street", &"ch1_pawnshop", &"ch1_warehouse"]


static func attach(level: Level) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var problem := check(parsed)
	if problem != "":
		push_error("[RecorderLoop] %s/%s，這一章沒有錄音機。" % [PATH, problem])
		return
	if String(level.data.chapter) != parsed["chapter"]:
		return
	var loop := RecorderLoop.new()
	loop.name = "RecorderLoop"
	loop._spec = parsed
	loop._level = level
	level.add_child(loop)


## 第一個寫錯的地方；沒有就是空字串。
static func check(spec: Variant) -> String:
	if not spec is Dictionary:
		return "要是物件"
	for key: String in ["street", "shop", "warehouse", "cover", "prompts"]:
		if not spec.get(key) is Dictionary:
			return key + " 要是物件"
	if not spec.get("chapter") is String:
		return "chapter 要是章節 id"
	for path: Array in [["street", "shelf", 2], ["street", "props", -1], ["warehouse", "props", -1], ["shop", "stand", 2], ["shop", "at", 2], ["shop", "camera", 2], ["shop", "near_camera", 2]]:
		var value: Variant = spec[path[0]].get(path[1])
		if not value is Array or (path[2] >= 0 and value.size() != path[2]):
			return "%s/%s 要是 %d 個數字（-1 是清單）" % path
	for place: String in ["street", "warehouse"]:
		for entry: Dictionary in spec[place]["props"]:
			if not ResourceLoader.exists(PROP_DIR % entry.get("prop", "")):
				return "%s/props 找不到物件 %s" % [place, entry.get("prop", "")]
	for key: String in ["place", "turn", "light", "rewind", "play", "take_out"]:
		if not spec["prompts"].get(key) is Dictionary:
			return "prompts/%s 要有文字" % key
	return ""


static func text(spec: Dictionary, key: String) -> String:
	return local(spec["prompts"][key])


## 讀一份「有主人的東西」的資料；讀不到就記錄並回空的。
static func spec_at(path: String) -> Dictionary:
	var spec: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if spec is Dictionary and spec.get("ledger") is Dictionary:
		return spec
	push_error("[RecorderLoop] %s 讀不到或沒有 ledger" % path)
	return {}


## 第一章的帳本寫的是哪一行；沒撿到就沒有。
static func ledger_key() -> String:
	if GameState.has_flag(RETURNED):
		return "return"
	for which: StringName in DECISIONS:
		if GameState.has_flag(DECISIONS[which]):
			return String(which)
	return ""


## 這一種語言沒有寫就用中文。
static func local(entry: Dictionary) -> String:
	return str(entry.get(Story.language, entry.get("zh", "")))


## 這一圈會播的場景與會寫的旗標（連續性檢查用；老K與發傳單的人說的話在他們自己的資料裡）。
static func scene_ids() -> PackedStringArray:
	return PackedStringArray([PICKUP, STALL_TALK, GUARD_TALK, TapeRecorder.LINE]) + RecorderCounter.scene_ids()


static func flags() -> PackedStringArray:
	return PackedStringArray([RETURNING, PAWNED, KEPT, RETURNED, LENT])


static func decided() -> bool:
	for flag: StringName in DECISIONS.values():
		if GameState.has_flag(flag):
			return true
	return false


func _ready() -> void:
	process_physics_priority = 10   # 排在玩家之後：拿出來的那一下互動鍵不會又被當成放下
	var id := String(_level.data.id)
	if id == _spec["street"]["level"]:
		_place_props("street", _spec["street"]["floor_y"])
		if not StoryItems.owns(ITEM):
			_set_out_shelf()
		elif GameState.has_flag(RETURNED):
			_light_stall()
			_free_stall.call_deferred()
		elif GameState.has_flag(PAWNED):
			GameState.set_flag(LENT, true)
		Story.scene_started.connect(_on_scene_started)
		Story.scene_finished.connect(_on_scene_finished)
	elif id == _spec["shop"]["level"] and StoryItems.holds(ITEM) and not decided():
		_open_counter()
	elif id == _spec["warehouse"]["level"]:
		_place_props("warehouse", _spec["warehouse"]["floor_y"])
		_ready_warehouse.call_deferred()   # 敵人都進場了才挑得到守衛


func _place_props(place: String, floor_y: float) -> void:
	for entry: Dictionary in _spec[place]["props"]:
		var data := load(PROP_DIR % entry["prop"]) as PropData
		_place_prop(data, Vector2(entry["x"], floor_y - data.size.y * float(entry["scale"])), float(entry["scale"]))


## top：物件上緣的中點。
func _place_prop(data: PropData, top: Vector2, size := 1.0) -> void:
	var node := PropNode.new()
	node.scale = Vector2.ONE * size
	node.setup(data, top - Vector2(data.size.x * size * 0.5, 0.0))
	node.z_as_relative = false
	node.z_index = WorldLayers.PROPS
	_level.add_child(node)
	if _level.data.scenery_reacts and not data.impacts.is_empty():
		PropImpact.attach(node)


func _physics_process(delta: float) -> void:
	if _on_shelf != null:
		_watch_shelf(delta)
	if _talk != &"" and _level.player.global_position.distance_to(_talk_at) <= TALK_NEAR and not GameplayLock.is_locked():
		Story.play(_talk)
		_talk = &""
	if _guard != null:
		_keep_listening(delta)
	if is_instance_valid(_out):
		if _out.state != Throwable.State.HELD and _out.global_position.y > _level.player.global_position.y + LOST_BELOW:
			_out.stow()
	elif GameState.has_flag(KEPT) and StoryItems.holds(ITEM):
		_offer_out()


# ---------------------------------------------------------------------------
# 街上：收帳的人撞到棚子，錄音機摔下來
# ---------------------------------------------------------------------------

func _set_out_shelf() -> void:
	_on_shelf = _show_at(Vector2(_spec["street"]["shelf"][0], _spec["street"]["shelf"][1]))


func _show_at(at: Vector2) -> RecorderBody:
	var body := RecorderBody.new()
	body.lit = true
	body.position = at
	body.z_as_relative = false
	body.z_index = WorldLayers.PROPS + 1
	_level.add_child(body)
	return body


## 凜走近時，最近的收帳人正好翻到棚子這裡；他碰到，東西就掉。沒有人可以撞就直接躺在地上。
func _watch_shelf(delta: float) -> void:
	var player := _level.player
	var at := _on_shelf.global_position
	if _shelf_left < 0.0:
		if absf(player.global_position.x - at.x) > float(_spec["street"]["near"]) or absf(player.global_position.y - at.y) > 120.0:
			return
		_shelf_left = float(_spec["street"]["wait"])
		_bumper = _nearest_enemy(at)
		if _bumper != null:
			_bumper.lure_to(Vector2(at.x, _spec["street"]["floor_y"]), _shelf_left)
	_shelf_left -= delta
	var bumped := is_instance_valid(_bumper) and absf(_bumper.global_position.x - at.x) <= float(_spec["street"]["bump"])
	if bumped or _shelf_left <= 0.0 or not is_instance_valid(_bumper):
		_knock_off(at)


func _nearest_enemy(at: Vector2) -> Enemy:
	var best: Enemy = null
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dying() or absf(enemy.global_position.y - at.y) > 80.0 or absf(enemy.global_position.x - at.x) > 320.0:
			continue
		if best == null or absf(enemy.global_position.x - at.x) < absf(best.global_position.x - at.x):
			best = enemy
	return best


func _knock_off(at: Vector2) -> void:
	_on_shelf.queue_free()
	_on_shelf = null
	var recorder := _bring_out(at)
	recorder.stowed.connect(_first_pickup, CONNECT_ONE_SHOT)
	recorder.launch(at, Vector2(46.0, -70.0), Combat.Team.PLAYER)
	Sfx.play(&"rattle", -8.0)


func _first_pickup() -> void:
	StoryItems.acquire(ITEM)
	Story.play(PICKUP)


# ---------------------------------------------------------------------------
# 還給她：棚子亮起來，放著歌，有人在底下躲雨
# ---------------------------------------------------------------------------

func _on_scene_started(scene: StringName, _mode: StringName) -> void:
	if scene != HANDED_OVER or is_instance_valid(_handover):
		return
	for npc: NpcActor in get_tree().get_nodes_in_group(NpcActor.GROUP):
		if npc.data != null and npc.data.talks.any(func(talk: NpcTalk) -> bool: return talk.scene == HANDED_OVER):
			_handover = RecorderHandover.new()
			_handover.configure(_level.player, npc)
			_handover.gone.connect(_light_stall)
			_level.add_child(_handover)
			return


func _on_scene_finished(scene: StringName) -> void:
	if scene != HANDED_OVER or not StoryItems.transfer(ITEM):
		return
	GameState.set_flag(RETURNED, true)
	GameState.request_story_save()
	if is_instance_valid(_handover):
		_handover.pass_over()   # 棚子等凜走遠了再亮
	else:
		_light_stall()


## 還了以後再來：棚子亮著、有人在躲雨，收帳的不站在這裡。
func _free_stall() -> void:
	var street: Dictionary = _spec["street"]
	for enemy: Enemy in get_tree().get_nodes_in_group(&"enemies"):
		if absf(enemy.global_position.x - float(street["shelf"][0])) < STALL_FREE and absf(enemy.global_position.y - float(street["floor_y"])) < 60.0:
			enemy.queue_free()


func _light_stall() -> void:
	var street: Dictionary = _spec["street"]
	_shown = _show_at(Vector2(street["shelf"][0], street["shelf"][1]))
	_shown.fixed_antenna = true
	_shown.spin = 0.9
	_shown.press(&"play", 1.0)
	var lit: Dictionary = street["lit"]
	var lamp := LightKit.create_point_light(Color(1.0, 0.8, 0.52), float(lit["radius"]), float(lit["energy"]))
	lamp.position = Vector2(lit["at"][0], lit["at"][1])
	_level.add_child(lamp)
	_place_prop(load(PROP_DIR % lit["prop"]) as PropData, Vector2(lit["at"][0], lit["top"]))
	var song := AudioStreamPlayer2D.new()
	song.stream = load(STALL_SONG)
	song.max_distance = 420.0
	song.volume_db = -6.0
	song.bus = &"SFX"
	song.finished.connect(song.play)
	_shown.add_child(song)
	song.play()
	for node in get_tree().get_nodes_in_group(NpcActor.GROUP):
		var npc := node as NpcActor
		if npc != null and npc.data != null and String(npc.data.id) == street["sheltering"]["npc"]:
			npc.global_position = Vector2(street["sheltering"]["x"], street["floor_y"])
			npc.turn(1)
	_talk = STALL_TALK
	_talk_at = Vector2(street["shelf"][0], street["floor_y"])


# ---------------------------------------------------------------------------
# 倉庫：守衛在聽借來的那台，或在等人敲碗
# ---------------------------------------------------------------------------

func _ready_warehouse() -> void:
	var house: Dictionary = _spec["warehouse"]
	var desk := Vector2(house["desk_x"], house["floor_y"])
	if GameState.has_flag(PAWNED):
		_guard = _nearest_enemy(Vector2(house["guard_x"], house["floor_y"]))
		if _guard == null:
			return
		_guard.global_position.x = desk.x - Enemy.LURE_ARRIVE_DISTANCE
		_guard.set_meta(MapBubbles.VOICE_OF, GUARD_VOICE)
		_guard.add_to_group(MapBubbles.VOICES)
		_shown = _show_at(Vector2(desk.x, house["recorder_y"]))
		_talk = GUARD_TALK
		_talk_at = desk
	elif GameState.has_flag(RETURNED):
		# 愛吃麵的那個先倒在後門了（NE-682）：碗一樣會響，只是沒有人在等。
		var hungry: Enemy = null if GameState.has_flag(preload("res://game/enemies/supper_guard.gd").DOWN) else _nearest_enemy(Vector2(house["guard_x"], house["floor_y"]))
		var bowl := RingingBowl.new()
		_level.add_child(bowl)
		bowl.global_position = Vector2(house["bowl"][0], house["bowl"][1])
		bowl.rang.connect(func(at: Vector2) -> void:
			if is_instance_valid(hungry):
				hungry.lure_to(at, NOODLE_WAIT))


## 守衛背對著門，一段聽完就倒回去再聽。他倒下或發現凜以後，那台就可以拿來用。
func _keep_listening(delta: float) -> void:
	if not is_instance_valid(_guard) or _guard.is_dying() or _guard.is_engaged():
		_guard = null
		_talk = &""
		var at := _shown.global_position
		_shown.queue_free()
		_bring_out(at, true)
		return
	_guard.facing = 1
	_guard.lure_to(Vector2(_spec["warehouse"]["desk_x"], _spec["warehouse"]["floor_y"]), 1.0)
	var was := _shown.is_pressed(&"rewind")
	_guard_time = fmod(_guard_time + delta, LISTEN_SECONDS + REWIND_SECONDS)
	var back := _guard_time > LISTEN_SECONDS
	_shown.spin = -4.5 if back else 0.9
	if back != was:
		_shown.press(&"rewind", 1.0 if back else 0.0)
		_shown.press(&"play", 0.0 if back else 1.0)
		if _level.player.global_position.distance_to(_shown.global_position) < float(_spec["warehouse"]["hears"]):
			Sfx.play(&"latch_bolt", -16.0)


# ---------------------------------------------------------------------------
# 櫃台
# ---------------------------------------------------------------------------

func _open_counter() -> void:
	var shop: Dictionary = _spec["shop"]
	for node in get_tree().get_nodes_in_group(NpcActor.GROUP):
		var npc := node as NpcActor
		if npc != null and npc.data != null and String(npc.data.id) == shop["keeper"]:
			npc.global_position.x = float(shop["keeper_x"])
			npc.turn(1)
			npc.occupied = true
	_spot = LampSearch.Spot.new()
	_spot.is_ready = _can_place
	_spot.use = _place
	_spot.text = text.bind(_spec, "place")
	_spot.position = Vector2((float(shop["stand"][0]) + float(shop["stand"][1])) * 0.5, _level.player.global_position.y)
	_level.add_child(_spot)


func _can_place() -> bool:
	var player := _level.player
	var stand: Array = _spec["shop"]["stand"]
	return _counter == null and player.state == Player.State.NORMAL and player.is_on_floor() and not player.is_dead() \
			and player.global_position.x >= float(stand[0]) and player.global_position.x <= float(stand[1])


func _place() -> void:
	_counter = RecorderCounter.new()
	_counter.configure(_spec, _level.player, _level.camera)
	_counter.decided.connect(_on_decided)
	_level.add_child(_counter)


func _on_decided(choice: StringName) -> void:
	_spot.queue_free()
	GameState.set_flag(DECISIONS[choice], true)
	if choice == &"pawn":
		StoryItems.transfer(ITEM)
		EventBus.toast_requested.emit(NoticeText.of(&"credits_up") % Progression.add_credits(int(_spec["pawn_credits"])))
	GameState.request_story_save()
	if choice == &"keep":
		EventBus.toast_requested.emit(InputBindings.format(text(_spec, "take_out")))


# ---------------------------------------------------------------------------
# 帶在身上：放出去、收回來
# ---------------------------------------------------------------------------

func _offer_out() -> void:
	var player := _level.player
	if not Input.is_action_just_pressed(&"interact") or not Input.is_action_pressed(&"move_down"):
		return
	if player.state != Player.State.NORMAL or not player.is_on_floor() or player.is_noncombat_room() or player.carry.is_holding() \
			or GameplayLock.is_locked() or Story.framing.interaction_prompt_target() != null:
		return
	player.carry.pick(_bring_out(player.global_position + Vector2(player.facing * 10.0, 0.0)))


func _bring_out(at: Vector2, borrowed := false) -> TapeRecorder:
	_out = TapeRecorder.new()
	_out.borrowed = borrowed
	_level.add_child(_out)
	_out.global_position = at
	return _out
