class_name MealRound
extends Node2D
## 三份飯，十一個人（NE-588）：診所工作廊的午飯。玩家推著一鍋粥，燈亮一扇就給一碗，一碗幾勺自己決定。
## 一鍋剛好三碗滿的份量，玩家事先不知道有幾個人；給過的可以回頭勻回來，鍋子刮乾淨時芷姐把自己的便當分出去。
## 沒有失敗。內容寫在 data/meal_round/ 的資料檔，由 LevelData.meal_round 指定；每一碗的勺數寫成旗標，讀檔接著送。

const CHAPTER := &"ch3_clearwater"
const STARTED := &"ch3_meal_started"
## 凜走近工作廊才換芷姐進來等（在畫面外換，不會看到她消失）。
const AWAKE := &"ch3_meal_cart"
const BOWLS := &"ch3_meal_bowls"
const SHARED := &"ch3_lunch_shared"
const FULLEST := &"ch3_meal_fullest"
const SERVED := &"ch3_meal_served"
const DONE := &"ch3_report_reconciled"
const ART := "res://art/minigames/meal_round/%s.png"
const SCOOP_SECONDS := 0.46
## 離開窗口多久、下一盞燈才亮。
const NEXT_LAMP := 0.7
const REACH := Vector2(-6.0, 24.0)
const STEP_IN := 13.0
const LOAD := 0.52
const VIEW := 1.35
const FLOOR_Y := 320.0
const CART_SIZE := Vector2(38.0, 34.0)
## 桌面離推車圖的上緣多遠（把手比桌面高）。
const CART_TOP := 10.29
## 扶把手與伸手到窗裡時，上身最多往前傾多少（弧度）。
const LEAN := 0.25
const LEAN_FAR := 0.45
## 芷姐輪流做的事（每件幾秒，中間停一下）與她站在窗的左邊多遠。
const CHORES: Array[StringName] = [&"hand", &"sill", &"pot"]
const CHORE_SECONDS := 3.2
const CHORE_REST := 0.7
const NURSE_AT := 15.0
## 遞碗時手扶在碗的哪裡（從碗口算）。
const HANDED_AT := Vector2(-6.5, 3.0)
const POT_SIZE := Vector2(17.0, 13.0)
const PORRIDGE := Color("c4b48c")
const STEEL := Color("9aa3ad")

var player: Player
var bowls := PackedInt32Array()
var pot := 0
var held := false
var windows: Array[MealWindow] = []

var _spec: Dictionary = {}
var _playable := true
var _cart_x := 0.0
var _slosh := 0.0
var _slosh_speed := 0.0
var _last_x := 0.0
var _scoop := 0.0
var _scooping: MealWindow
var _back := false
var _wait := 0.0
var _camera: LevelCamera
var _nurse: NpcActor
var _chore := &""
var _chore_next := 0
var _chore_time := 0.0
var _chore_window: MealWindow
var _grip: LampSearch.Spot
var _pot_layer: Node2D
var _ladle: Node2D
var _tin: Sprite2D
var _said := {}
var _wheel := 0.0


static func read(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not parsed is Dictionary:
		push_error("[MealRound] %s：找不到或不是物件" % path)
		return {}
	for key: String in ["slots", "empty", "gap", "ledge_y", "cart", "nurse", "bowl", "portions", "too_full", "people", "lines", "prompts"]:
		if not (parsed as Dictionary).has(key):
			push_error("[MealRound] %s：缺少 %s" % [path, key])
			return {}
	if slots_of(parsed).size() != (parsed["people"] as Array).size():
		push_error("[MealRound] %s：有人的窗口 %d 扇，people 有 %d 個" % [path, slots_of(parsed).size(), (parsed["people"] as Array).size()])
		return {}
	return parsed


## 有人的窗口在哪幾個位置（去掉空房與擺了櫃子的那一格）。
static func slots_of(spec: Dictionary) -> PackedInt32Array:
	var slots := PackedInt32Array()
	for i in int(spec["slots"]["count"]):
		if not (spec["empty"] as Array).has(float(i)) and not (spec["gap"] as Array).has(float(i)):
			slots.append(i)
	return slots


## 存檔裡的勺數；壞掉或太長的內容當作還沒送過。
static func parse_bowls(saved: String, people: int, full: int) -> PackedInt32Array:
	var list := PackedInt32Array()
	if saved.is_empty() or saved == "unset":
		return list
	for part in saved.split(","):
		if not part.is_valid_int() or int(part) < 1 or int(part) > full or list.size() >= people:
			push_warning("[MealRound] 存檔的 %s 讀不懂：「%s」，從頭送" % [BOWLS, saved])
			return PackedInt32Array()
		list.append(int(part))
	return list


static func scene_ids(path: String) -> PackedStringArray:
	var spec := read(path)
	return PackedStringArray((spec["lines"] as Dictionary).values()) if not spec.is_empty() else PackedStringArray()


static func flags() -> PackedStringArray:
	return PackedStringArray([AWAKE, BOWLS, SHARED, FULLEST, SERVED])


func configure(path: String, p_player: Player, p_playable: bool) -> bool:
	_spec = read(path)
	_playable = p_playable
	player = p_player
	return not _spec.is_empty()


func _ready() -> void:
	process_physics_priority = 60   # 排在玩家的骨架之後：手放到推車的把手上
	var people: Array = _spec["people"]
	bowls = parse_bowls(str(GameState.get_flag(BOWLS)), people.size(), int(_spec["bowl"]))
	pot = int(_spec["bowl"]) * int(_spec["portions"])
	for amount in bowls:
		pot -= amount
	pot = people.size() - bowls.size() if GameState.has_flag(SHARED) else maxi(pot, 0)
	var slots := slots_of(_spec)
	for i in int(_spec["slots"]["count"]):
		if (_spec["gap"] as Array).has(float(i)):
			continue
		var order := slots.find(i)
		var window := MealWindow.new()
		window.position = Vector2(float(_spec["slots"]["first"]) + float(_spec["slots"]["step"]) * i, float(_spec["ledge_y"]))
		if order >= 0:
			window.person = people[order]
			windows.append(window)
		add_child(window)
	_cart_x = float(_spec["cart"]["start"]) + float(_spec["cart"]["ahead"])
	_build_cart()
	# 送完的（含舊存檔）：燈都亮著，碗收走了。
	if GameState.has_flag(SERVED) or GameState.has_flag(DONE):
		for window in windows:
			window.settle(0)
		_cart_x = float(_spec["cart"]["to"])
		pot = 0
	else:
		for i in bowls.size():
			windows[i].settle(bowls[i])
		if not bowls.is_empty():
			_cart_x = windows[bowls.size() - 1].position.x
	for i in windows.size():
		_add_spot(windows[i].position.x - 16.0, _window_ready.bind(i), _use_window.bind(i), _window_prompt.bind(i))
	_grip = _add_spot(_handle_x(), _grip_ready, take, _text.bind("push"))
	_place_cart()


func _build_cart() -> void:
	_pot_layer = Node2D.new()
	_pot_layer.z_as_relative = false
	_pot_layer.z_index = WorldLayers.PROPS + 3
	add_child(_pot_layer)
	_sprite(_pot_layer, "trolley", CART_SIZE, Vector2(0.0, -CART_SIZE.y * 0.5))
	var pot_at := Vector2(-CART_SIZE.x * 0.5 + 12.0, -CART_SIZE.y + CART_TOP)
	var stew := Node2D.new()
	stew.name = "Pot"
	stew.position = pot_at
	_pot_layer.add_child(stew)
	_sprite(stew, "pot", POT_SIZE, Vector2(0.0, -POT_SIZE.y * 0.5)).modulate = Color(0.74, 0.77, 0.83)
	var surface := Node2D.new()
	surface.name = "Surface"
	surface.draw.connect(_draw_porridge.bind(surface))
	stew.add_child(surface)
	_tin = _sprite(_pot_layer, "lunchbox", Vector2(11.5, 10.2), Vector2(9.0, -CART_SIZE.y + CART_TOP - 5.0))
	_tin.visible = GameState.has_flag(SHARED)
	_ladle = Node2D.new()
	_ladle.z_as_relative = false
	_ladle.z_index = WorldLayers.ABOVE_CHARACTERS - 3
	_ladle.draw.connect(_draw_ladle)
	add_child(_ladle)


## 美術缺圖時留一個空的節點，玩法照走。
func _sprite(parent: Node, id: String, size: Vector2, center: Vector2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = MealWindow.art(id)
	if sprite.texture != null:
		sprite.scale = size / sprite.texture.get_size()
	sprite.position = center
	parent.add_child(sprite)
	return sprite


func _add_spot(x: float, ready: Callable, use: Callable, text: Callable) -> LampSearch.Spot:
	var spot := LampSearch.Spot.new()
	spot.position = Vector2(x, FLOOR_Y)
	spot.is_ready = ready
	spot.use = use
	spot.text = text
	spot.height = 78.0
	add_child(spot)
	return spot


func _text(key: String) -> String:
	var texts: Dictionary = _spec["prompts"][key]
	return str(texts.get(Story.language, texts["zh"]))


func _can_act() -> bool:
	return _playable and is_instance_valid(player) and not player.is_dead() and not Story.is_cinematic_active() \
		and GameState.has_flag(STARTED) and not GameState.has_flag(SERVED) and not GameState.has_flag(DONE)


# ---------------------------------------------------------------------------
# 推車
# ---------------------------------------------------------------------------

func _handle_x() -> float:
	return _cart_x - CART_SIZE.x * 0.5


func _grip_ready() -> bool:
	return _can_act() and not held and player.is_on_floor() and absf(player.global_position.x - _handle_x()) <= 24.0 and absf(player.global_position.y - FLOOR_Y) < 20.0


func take() -> void:
	held = true
	player.pushing_cart = true
	player.set_noncombat_room(true)
	player.load_scale = LOAD
	player.global_position.x = clampf(_cart_x - float(_spec["cart"]["ahead"]), player.global_position.x - 6.0, player.global_position.x + 6.0)
	_last_x = player.global_position.x
	Sfx.play(&"latch_bolt", -18.0)
	if bowls.is_empty() and windows[0].stage == MealWindow.Stage.DARK:
		_say("taken")
		_wait = NEXT_LAMP


func let_go() -> void:
	held = false
	_scoop = 0.0
	_scooping = null
	if is_instance_valid(player):
		player.pushing_cart = false
		player.set_noncombat_room(false)
		player.load_scale = 1.0
	if _camera != null:
		_camera.release_presentation_focus(self)
		_camera = null


func _physics_process(delta: float) -> void:
	_wake(delta)
	if held:
		if not _can_act() or not player.is_on_floor() or player.global_position.x < float(_spec["cart"]["from"]) - 12.0 or player.state == Player.State.DASH:
			let_go()
		else:
			_push(delta)
			_serve(delta)
	_slosh_speed += (-_slosh * 90.0 - _slosh_speed * 3.4) * delta
	_slosh = clampf(_slosh + _slosh_speed * delta, -1.0, 1.0)
	_place_cart()


func _wake(delta: float) -> void:
	if not _playable or GameState.has_flag(DONE) or not GameState.has_flag(STARTED):
		return
	if not GameState.has_flag(AWAKE):
		if is_instance_valid(player) and player.global_position.x >= float(_spec["cart"]["wake"]):
			GameState.set_flag(AWAKE)
		return
	if _nurse == null or not is_instance_valid(_nurse):
		for node in get_tree().get_nodes_in_group(NpcActor.GROUP):
			if node is NpcActor and (node as NpcActor).data != null and String((node as NpcActor).data.id) == str(_spec["nurse"]["npc"]):
				_nurse = node as NpcActor
				_open_corridor()
		return
	_help(delta)


# ---------------------------------------------------------------------------
# 芷姐
# ---------------------------------------------------------------------------

## 凜背後最近一扇有人的窗；沒有就是 null。
func _nurse_window() -> MealWindow:
	var found: MealWindow = null
	for window in windows:
		var behind := player.global_position.x - window.position.x
		if window.taken and window.is_ready() and not window.is_empty_room() and behind >= 30.0 and behind <= 130.0:
			found = window
	return found


## 芷姐跟在後面，停在凜剛送過的那一扇：把碗遞進去、撐著窗台看裡面的人、抬頭看鍋還剩多少，三件輪流做。
func _help(delta: float) -> void:
	var window := _nurse_window() if held else null
	var spot := window.position.x - NURSE_AT if window != null else player.global_position.x - float(_spec["nurse"]["behind"])
	var apart := absf(player.global_position.x - _nurse.global_position.x)
	var away := apart > float(_spec["nurse"]["leash"]) or apart < 20.0 or (window != null and absf(spot - _nurse.global_position.x) > 2.0 and _chore == &"")
	if held and away and not _nurse.is_strolling():
		_end_chore()
		_nurse.stroll_to(spot)
	if not held or _nurse.is_strolling():
		_end_chore()
		return
	_chore_time += delta
	if _chore == &"":
		if _chore_time >= CHORE_REST:
			_begin_chore(window)
	elif _chore_time >= CHORE_SECONDS:
		_end_chore()
	elif _chore == &"hand":
		# 先捧出來一點，再推進去；手一直扶著碗邊
		_chore_window.handed = 1.4 * smoothstep(0.4, 1.0, _chore_time) - 3.0 * smoothstep(1.3, 2.2, _chore_time)
		if _chore_time > 0.4:
			_nurse_hand(&"front", _chore_window.bowl_mouth() + HANDED_AT, -0.2, 0.0)


func _begin_chore(window: MealWindow) -> void:
	_chore = CHORES[_chore_next] if window != null else &"pot"
	if window != null:
		_chore_next = (_chore_next + 1) % CHORES.size()
	_chore_time = 0.0
	_chore_window = window
	match _chore:
		&"hand":
			_nurse.act(&"", &"look_down")
			_nurse_hand(&"front", window.bowl_mouth() + HANDED_AT, -0.2, 0.4)
		&"sill":
			_nurse.act(&"", &"look_down")
			_nurse_hand(&"front", window.global_position + Vector2(-6.5, 0.6), 0.1, 0.45)
			_nurse_hand(&"back", window.global_position + Vector2(-3.0, -0.4), 0.1, 0.45)
		&"pot":
			_nurse.act(&"chin_up")


func _nurse_hand(hand: StringName, at: Vector2, angle: float, time: float) -> void:
	var to := at - _nurse.global_position
	_nurse.reach({"hand": String(hand), "space": "actor", "to": [to.x, to.y], "angle": angle, "time": time})


func _end_chore() -> void:
	if _chore == &"":
		return
	_nurse.act(&"")
	for hand in ["front", "back"]:
		_nurse.reach({"hand": hand, "release": true, "time": 0.35})
	_chore = &""
	_chore_time = 0.0


## 芷姐先進了走廊，門閂是她拉開的：凜不必再從上面翻過去。
func _open_corridor() -> void:
	for node in get_tree().get_nodes_in_group(WorldState.GROUP):
		if node is Gate:
			(node as Gate).open_latch()


func _push(delta: float) -> void:
	player.facing = 1
	var x := player.global_position.x
	var limit := float(_spec["cart"]["to"]) - float(_spec["cart"]["ahead"])
	if x > limit:
		player.global_position.x = limit
		x = limit
	var moved := x - _last_x
	_last_x = x
	_slosh_speed -= moved * 0.9
	_wheel += moved
	_cart_x = x + float(_spec["cart"]["ahead"])
	if absf(_wheel) >= 46.0:
		_wheel = 0.0
		Sfx.play(&"rattle", -26.0)
	_hold_handle()
	if _camera == null:
		var camera := get_viewport().get_camera_2d() as LevelCamera
		if camera != null and camera.acquire_presentation_focus(self, _view_point(), VIEW):
			_camera = camera
	else:
		_camera.move_presentation_focus(self, _view_point(), VIEW)


## 鏡頭靠近一點、往前看兩扇窗；看不到走廊到底還有幾盞。
func _view_point() -> Vector2:
	return Vector2(player.global_position.x + 34.0, FLOOR_Y - 44.0)


func _hold_handle() -> void:
	var rig: CharacterRig = (player._visual as PlayerVisual).rig
	if rig == null or not rig.has_bone(&"arm_front_upper"):
		return
	var bar := Vector2(_handle_x() + 1.0, FLOOR_Y - CART_SIZE.y + 2.0)
	# 前手先放（搆不到就稍微前傾），後手跟著傾過的肩膀放
	if _scooping == null:
		rig.place_hand(&"front", bar, 0.0, 1.0, null, LEAN)
	else:
		rig.place_hand(&"front", ladle_tip() + Vector2(-6.0, -7.0), 0.6, 1.0, null, LEAN_FAR)
	rig.place_hand(&"back", bar + Vector2(1.5, -0.6), 0.0)


# ---------------------------------------------------------------------------
# 盛粥
# ---------------------------------------------------------------------------

## 現在站在哪一扇前面（手搆得到）；沒有就是 -1。
func _at_window() -> int:
	for i in windows.size():
		var offset := windows[i].position.x - player.global_position.x
		if offset >= REACH.x and offset <= REACH.y and windows[i].stage != MealWindow.Stage.DARK:
			return i
	return -1


func current() -> int:
	return bowls.size()


func _window_ready(i: int) -> bool:
	if not held or not _can_act() or _at_window() != i or not windows[i].is_ready():
		return false
	if i < bowls.size() and windows[i].taken:
		return bowls[i] > 1 and not windows[i].keeps and not GameState.has_flag(SHARED)
	return not (i < bowls.size() and (pot <= 0 or bowls[i] >= int(_spec["bowl"])))


func _window_prompt(i: int) -> String:
	if i < bowls.size() and windows[i].taken:
		return _text("back")
	return _text("scrape" if pot <= 0 else "give")


func _use_window(i: int) -> void:
	if _scooping != null:
		return
	if i < bowls.size() and windows[i].taken:
		if int(windows[i].person.get("back", 1)) <= 0:
			windows[i].refuse()
			_say("keeps")
			return
		_back = true
	else:
		if pot <= 0:
			_share_lunch()
			return
		_back = false
	_scooping = windows[i]
	_scoop = 0.0


## 鍋子見底、後面還有人：芷姐把自己的便當分出去，之後一人一勺，一定送得完。
func _share_lunch() -> void:
	pot = windows.size() - bowls.size()
	GameState.set_flag(SHARED)
	_tin.visible = true
	Sfx.play(&"drawer_pull", -10.0)
	_say("lunch")


func _serve(delta: float) -> void:
	var here := _at_window()
	if _scooping != null:
		_scoop += delta / SCOOP_SECONDS
		# 站得遠就連人帶車挨近一點，手一定搆得到碗
		var near := _scooping.position.x - STEP_IN
		if player.global_position.x < near:
			player.global_position.x = move_toward(player.global_position.x, near, 36.0 * delta)
		if _scoop >= 1.0:
			_land()
		return
	# 按住就一勺接一勺；剛亮起來的這一扇才會連續舀，勻回來的要一勺一勺按；分便當之後一人一勺。
	if here >= 0 and here == bowls.size() - 1 and not windows[here].taken and not GameState.has_flag(SHARED) and Input.is_action_pressed(&"interact") and _window_ready(here) and not GameplayLock.is_locked():
		_use_window(here)
		return
	var last := bowls.size() - 1
	if last >= 0 and not windows[last].taken and (here != last or GameState.has_flag(SHARED) or windows[last].is_empty_room()):
		windows[last].take()
		_wait = NEXT_LAMP
		if last == windows.size() - 1:
			_finish()
			return
	var next := bowls.size()
	if next < windows.size() and windows[next].stage == MealWindow.Stage.DARK and (next == 0 or windows[next - 1].taken):
		_wait -= delta
		if _wait <= 0.0:
			_light(next)


func _light(i: int) -> void:
	windows[i].open()
	Sfx.play(&"switch", -12.0)
	if i == 3:
		_say("fourth")
	elif windows[i].is_empty_room():
		_say("nobody")
	elif pot <= 0:
		_say("empty")


func _land() -> void:
	var i := windows.find(_scooping)
	_scooping = null
	_scoop = 0.0
	if _back:
		var amount := mini(int(windows[i].person.get("back", 1)), bowls[i] - 1)
		bowls[i] -= amount
		pot += amount
		if amount > 1:
			_say("gives")
	else:
		pot -= 1
		if i == bowls.size():
			bowls.append(1)
		else:
			bowls[i] += 1
	windows[i].pour(bowls[i])
	_slosh_speed += 2.0
	Sfx.play(&"hit_weak" if _back else &"land_wet", -20.0)
	GameState.set_flag(BOWLS, ",".join(Array(bowls).map(func(n: int) -> String: return str(n))))


func _finish() -> void:
	var worst := -1
	for i in bowls.size():
		if bowls[i] >= int(_spec["too_full"]) and (worst < 0 or bowls[i] > bowls[worst]):
			worst = i
	GameState.set_flag(FULLEST, "none" if worst < 0 else str(windows[worst].person["hands"]) if str(windows[worst].person["hands"]) != "" else "none")
	GameState.set_flag(SERVED)
	GameState.request_story_save()
	let_go()


func _say(key: String) -> void:
	if not _said.has(key):
		_said[key] = true
		Story.play(StringName(str(_spec["lines"][key])))


# ---------------------------------------------------------------------------
# 畫面
# ---------------------------------------------------------------------------

func _place_cart() -> void:
	_pot_layer.position = Vector2(_cart_x, FLOOR_Y)
	_grip.position.x = _handle_x()
	(_pot_layer.get_node("Pot/Surface") as Node2D).queue_redraw()
	_ladle.queue_redraw()


func _pot_mouth() -> Vector2:
	return (_pot_layer.get_node("Pot") as Node2D).global_position + Vector2(0.0, -POT_SIZE.y * 0.837)


func pot_share() -> float:
	return clampf(float(pot) / (float(_spec["bowl"]) * float(_spec["portions"])), 0.0, 1.0)


func _draw_porridge(on: Node2D) -> void:
	MealWindow.draw_surface(on, Vector2(0.0, -POT_SIZE.y * 0.837), Vector2(POT_SIZE.x * 0.385, 1.75), pot_share(), 6.0, _slosh * 0.16)


## 勺子從鍋裡舀起來、送到碗上、翻過去；勻回來時路線反過來。
func ladle_tip() -> Vector2:
	var pot_at := _pot_mouth() + Vector2(1.0, 1.0)
	if _scooping == null:
		return pot_at
	var bowl_at := _scooping.bowl_mouth() + Vector2(0.0, -2.5)
	var t := 1.0 - _scoop if _back else _scoop
	if t < 0.25:
		return pot_at + Vector2(0.0, sin(t / 0.25 * PI) * 2.0)
	var way := smoothstep(0.25, 0.7, t)
	return pot_at.lerp(bowl_at, way) - Vector2(0.0, sin(way * PI) * 4.0)


func _draw_ladle() -> void:
	if _ladle == null or not _playable or not GameState.has_flag(STARTED) or GameState.has_flag(DONE):
		return
	var tip := ladle_tip()
	var t := 1.0 - _scoop if _back else _scoop
	var tilt := 0.0 if _scooping == null else smoothstep(0.72, 0.95, t) * 1.1
	var grip := tip + Vector2(-6.5, -7.5) if _scooping != null else tip + Vector2(-3.4, -8.0)
	_ladle.draw_line(tip + Vector2(-1.4, -0.6), grip, STEEL.darkened(0.6), 1.5, true)
	_ladle.draw_line(tip + Vector2(-1.4, -0.6), grip, STEEL, 0.8, true)
	if _scooping == null:
		return
	var cup := PackedVector2Array()
	for i in 9:
		cup.append(tip + Vector2.from_angle(PI * i / 8.0 + tilt) * Vector2(1.9, 1.7))
	_ladle.draw_colored_polygon(cup, STEEL.darkened(0.25))
	if t > 0.2 and t < 0.9:
		_ladle.draw_line(cup[0], cup[8], PORRIDGE, 1.1, true)
	if t > 0.78 and not _back:
		var bowl := _scooping.bowl_mouth()
		_ladle.draw_line(cup[0], Vector2(cup[0].x + 0.2, bowl.y + 0.4), PORRIDGE, 1.2, true)


func _exit_tree() -> void:
	if held:
		let_go()
