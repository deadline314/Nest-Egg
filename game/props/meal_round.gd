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
## 舀一勺多久；連著按的時候快一點。
const SCOOP_SECONDS := 0.9
const HURRY := 1.25
## 粥在這一刻落進碗裡（拿回來的是在這一刻舀起來）。
const POURED := 0.64
const TAKEN_BACK := 0.5
const SCRAPE_SECONDS := 1.5
## 手從把手移到勺子、再移回去要多久；停手多久才移回去。
const HANDS_MOVE := 0.24
const HANDS_STAY := 0.5
## 勺子的動作：[第幾成, 勺口中心離鍋面或碗口多遠 x, y, 柄往後上方抬幾度, 0 在鍋裡～1 在碗上]。
## 勺子是一整支：柄抬 LADLE_REST 度時勺口是平的，再往上抬就往前倒。在鍋裡柄是直的；倒粥時手也不會高過下巴。
const GIVE := [[0.0, -2.5, 0.6, 72.0, 0.0], [0.13, -0.6, 1.8, 50.0, 0.0], [0.25, -0.6, -2.2, 11.0, 0.0], [0.45, -2.7, -2.4, 7.0, 1.0],
	[0.54, -2.7, -1.4, 11.0, 1.0], [0.66, -2.4, -0.3, 34.0, 1.0], [0.78, -2.8, -1.4, 18.0, 1.0], [1.0, -2.5, 0.6, 72.0, 0.0]]
const TAKE_BACK := [[0.0, -2.5, 0.6, 72.0, 0.0], [0.15, -1.6, -3.4, 30.0, 0.0], [0.32, -0.9, -1.8, 18.0, 1.0], [0.44, -0.4, 0.2, 20.0, 1.0],
	[0.56, -1.2, -1.9, 8.0, 1.0], [0.76, -1.0, -3.4, 12.0, 0.0], [0.87, -0.5, -3.0, 52.0, 0.0], [1.0, -2.5, 0.6, 72.0, 0.0]]
const SCRAPE := [[0.0, -2.5, 0.6, 72.0, 0.0], [0.16, 0.4, 4.6, 62.0, 0.0], [0.32, -3.5, 5.0, 76.0, 0.0], [0.46, 0.8, 4.8, 60.0, 0.0],
	[0.62, -2.0, -3.0, 16.0, 0.0], [0.82, -2.0, -3.4, 40.0, 0.0], [1.0, -2.5, 0.6, 72.0, 0.0]]
## 勺子圖的範圍（世界像素，原點在勺口中心）、勺口的半徑；要和 paint_ladle.py 一致。
const LADLE_BOX := Rect2(-12.6, -3.6, 14.5, 5.6)
const LADLE_MOUTH := Vector2(1.26, 0.36)
## 手握在離勺口多遠：[在鍋裡握柄尾, 到碗邊往前握一點，倒的時候手才不會太高]。
const GRIP := [9.2, 6.8]
const LADLE_REST := 11.5
## 勺子伸進粥裡時，旁邊被擠開的一圈多寬、多高。
const RIPPLE := Vector2(1.9, 0.5)
## 鍋口前緣在鍋口中心下面多少。
const POT_LIP := 1.3
## 舀起來以後幾時從勺底滴下來（第幾成）。
const DRIPS := [0.3, 0.37, 0.79]
## 離開窗口多久、下一盞燈才亮。
const NEXT_LAMP := 0.7
## 窗口在她前面這個範圍內就搆得到；停下來會自己把車推到剛好的距離（鍋在前，碗在鍋的正上方）。
const REACH := Vector2(4.0, 40.0)
const STEP_IN := 23.0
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
const HANDED_AT := Vector2(-3.2, 1.6)
const POT_SIZE := Vector2(17.0, 13.0)
## 鍋底坐進檯面的圍邊裡。
const POT_AT := Vector2(-3.0, 1.1)
const PORRIDGE := Color("c4b48c")
const METAL := Color(0.82, 0.85, 0.9)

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
var _scrape := false
var _queued := false
var _landed := false
## 手在勺子上的程度（0 是都在把手上）。
var _hands := 0.0
var _idle := 0.0
## 畫出來的粥面，慢慢跟上鍋裡的勺數。
var _level := 0.0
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
	_level = pot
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
		_add_spot(windows[i].position.x - STEP_IN, _window_ready.bind(i), _use_window.bind(i), _window_prompt.bind(i))
	_grip = _add_spot(_handle_x(), _grip_ready, take, _text.bind("push"))
	_place_cart()


func _build_cart() -> void:
	_pot_layer = Node2D.new()
	_pot_layer.z_as_relative = false
	_pot_layer.z_index = WorldLayers.PROPS + 3
	add_child(_pot_layer)
	var pot_at := POT_AT + Vector2(0.0, -CART_SIZE.y + CART_TOP)
	var stew := Node2D.new()
	stew.name = "Pot"
	stew.position = pot_at
	_pot_layer.add_child(stew)
	_sprite(stew, "pot", POT_SIZE, Vector2(0.0, -POT_SIZE.y * 0.5)).modulate = Color(0.74, 0.77, 0.83)
	var surface := Node2D.new()
	surface.name = "Surface"
	surface.draw.connect(_draw_porridge.bind(surface))
	stew.add_child(surface)
	_tin = _sprite(_pot_layer, "lunchbox", Vector2(11.5, 10.2), Vector2(11.5, -CART_SIZE.y + CART_TOP - 4.4))
	_sprite(_pot_layer, "trolley", CART_SIZE, Vector2(0.0, -CART_SIZE.y * 0.5))   # 檯面的圍邊在鍋子前面
	_tin.visible = GameState.has_flag(SHARED)
	_ladle = Node2D.new()
	_ladle.z_as_relative = false
	_ladle.z_index = WorldLayers.PROPS + 4   # 在鍋子與碗的前面、人的後面：柄握在手裡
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
	_stand_close(true)
	player.load_scale = LOAD
	player.global_position.x = clampf(_cart_x - float(_spec["cart"]["ahead"]), player.global_position.x - 6.0, player.global_position.x + 6.0)
	_last_x = player.global_position.x
	Sfx.play(&"latch_bolt", -18.0)
	if bowls.is_empty() and windows[0].stage == MealWindow.Stage.DARK:
		_say("taken")
		_wait = NEXT_LAMP


## 扶著推車停下來時兩腳收到肩膀底下，不是持槍的寬步。
func _stand_close(on: bool) -> void:
	var visual := player._visual as PlayerVisual
	if visual != null:
		visual._input.stand_close = on


func let_go() -> void:
	held = false
	_scoop = 0.0
	_scooping = null
	_queued = false
	_hands = 0.0
	if is_instance_valid(player):
		player.pushing_cart = false
		player.cart_drive = NAN
		var visual := player._visual as PlayerVisual
		if visual != null:
			visual._input.hand_grip_front = false
		player.load_scale = 1.0
		_stand_close(false)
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
			if held:
				_hold(delta)   # 勺子先動，手再放上去，才不會慢一格
	_slosh_speed += (-_slosh * 90.0 - _slosh_speed * 3.4) * delta
	_slosh = clampf(_slosh + _slosh_speed * delta, -1.0, 1.0)
	if _scooping == null or not _back or _scoop > 0.86:
		_level = move_toward(_level, float(pot), delta * 9.0)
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
		_chore_window.handed = 0.9 * smoothstep(0.4, 1.0, _chore_time) - 1.8 * smoothstep(1.3, 2.2, _chore_time)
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
	_draw_near()
	if _camera == null:
		var camera := get_viewport().get_camera_2d() as LevelCamera
		if camera != null and camera.acquire_presentation_focus(self, _view_point(), VIEW):
			_camera = camera
	else:
		_camera.move_presentation_focus(self, _view_point(), VIEW)


## 鏡頭靠近一點、往前看兩扇窗；看不到走廊到底還有幾盞。
func _view_point() -> Vector2:
	return Vector2(player.global_position.x + 34.0, FLOOR_Y - 44.0)


## 停在窗口前就把車推到剛好的距離；舀到一半不讓人走開。真的用腳走過去，不是滑過去。
func _draw_near() -> void:
	var here := windows.find(_scooping) if _scooping != null else _at_window()
	player.cart_drive = NAN
	if here < 0 or _scooping == null and (windows[here].taken or not windows[here].is_ready() or not is_zero_approx(Input.get_axis(&"move_left", &"move_right"))):
		return
	var off := _off(here)
	player.cart_drive = 0.0 if absf(off) < 1.0 else clampf(off / 12.0, -0.7, 0.7)


## 離剛好的距離還差多少（正的是要再往前）。
func _off(i: int) -> float:
	return windows[i].position.x - STEP_IN - player.global_position.x


## 推車時兩隻手在把手上；盛粥時前手握勺、後手扶著鍋邊，眼睛看著碗。
func _hold(delta: float) -> void:
	_idle = 0.0 if _scooping != null else _idle + delta
	var serving := _scooping != null or _hands > 0.0 and _idle < HANDS_STAY and absf(player.velocity.x) < 8.0
	_hands = move_toward(_hands, 1.0 if serving else 0.0, delta / HANDS_MOVE)
	var visual := player._visual as PlayerVisual
	var rig := visual.rig
	if rig == null or not rig.has_bone(&"arm_front_upper"):
		return
	visual._input.hand_grip_front = _hands >= 0.9
	var bar := Vector2(_handle_x() + 1.0, FLOOR_Y - CART_SIZE.y + 2.0)
	var w := smoothstep(0.0, 1.0, _hands)
	var pose := ladle_pose()
	var up: float = pose[2]
	if w > 0.0:
		rig.bow(lerpf(0.16, 0.07, up) * w, lerpf(0.22, 0.1, up) * w)
	# 前手先放（搆不到就稍微前傾），後手跟著傾過的肩膀放
	rig.place_hand(&"front", bar.lerp(_grip_of(pose), w), (float(pose[1]) - 0.6) * 0.6 * w, 1.0, null, LEAN_FAR if w > 0.0 else LEAN)
	rig.place_hand(&"back", (bar + Vector2(1.5, -0.6)).lerp(_pot_mouth() + Vector2(-7.4, 0.5), w), 0.0)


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
		_queued = true   # 還沒舀完就又按了：這一勺做完馬上接下一勺
		return
	if i < bowls.size() and windows[i].taken:
		if int(windows[i].person.get("back", 1)) <= 0:
			windows[i].refuse()
			_say("keeps")
			return
		_back = true
	else:
		_back = false
	_scrape = pot <= 0 and not _back
	_scooping = windows[i]
	_scoop = 0.0
	_landed = false
	_queued = false
	if _scrape:
		Sfx.play(&"rattle", -20.0)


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
		var hurry := HURRY if _queued or Input.is_action_pressed(&"interact") else 1.0
		var next_scoop := _scoop + delta / (SCRAPE_SECONDS if _scrape else SCOOP_SECONDS) * hurry
		# 手還沒握到勺子、車還沒推到位以前，勺子留在鍋裡
		if _hands >= 1.0 and (absf(_off(windows.find(_scooping))) < 1.5 or next_scoop < 0.14):
			_scoop = next_scoop
		if not _landed and _scoop >= (0.62 if _scrape else TAKEN_BACK if _back else POURED):
			_landed = true
			if not _scrape:
				_land()
		if _scoop >= 1.0:
			_end_scoop()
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


## 勺子回到鍋裡：還按著或又按過就接著下一勺，鍋底刮過了就知道沒有了。
func _end_scoop() -> void:
	var i := windows.find(_scooping)
	var again := _queued
	_scooping = null
	_scoop = 0.0
	_queued = false
	if _scrape:
		_scrape = false
		_share_lunch()
	elif again and _window_ready(i):
		_use_window(i)


func _land() -> void:
	var i := windows.find(_scooping)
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


## 粥掉進鍋裡，看得到的最低處：鍋子快空時，後半段被鍋子前緣擋住。
func _pot_end() -> float:
	return _pot_mouth().y + minf((1.0 - pot_share()) * 6.0, POT_LIP)


func _pot_is_deep() -> bool:
	return (1.0 - pot_share()) * 6.0 > POT_LIP


func _pot_mouth() -> Vector2:
	return (_pot_layer.get_node("Pot") as Node2D).global_position + Vector2(0.0, -POT_SIZE.y * 0.837)


func pot_share() -> float:
	return clampf(_level / (float(_spec["bowl"]) * float(_spec["portions"])), 0.0, 1.0)


func _draw_porridge(on: Node2D) -> void:
	MealWindow.draw_surface(on, Vector2(0.0, -POT_SIZE.y * 0.837), Vector2(POT_SIZE.x * 0.385, 1.75), pot_share(), 6.0, _slosh * 0.16)


## 勺子現在的樣子：[勺口中心, 柄往後上方抬幾弧度, 0 在鍋裡～1 在碗上]。
func ladle_pose() -> Array:
	return _pose_at(_scoop if _scooping != null else 0.0)


func _pose_at(t: float) -> Array:
	var keys: Array = SCRAPE if _scrape else TAKE_BACK if _back else GIVE
	var k := 1
	while k < keys.size() - 1 and t > float(keys[k][0]):
		k += 1
	var at: Array = [keys[maxi(k - 2, 0)], keys[k - 1], keys[k], keys[mini(k + 1, keys.size() - 1)]]
	var u := (t - float(at[1][0])) / (float(at[2][0]) - float(at[1][0]))
	var v := []
	for n in range(1, 5):
		v.append(cubic_interpolate_in_time(float(at[1][n]), float(at[2][n]), float(at[0][n]), float(at[3][n]), u,
			float(at[2][0]) - float(at[1][0]), float(at[0][0]) - float(at[1][0]), float(at[3][0]) - float(at[1][0])))
	var over := clampf(v[3], 0.0, 1.0)
	# 粥少了要伸得深一點
	var from := _pot_mouth() + Vector2(0.0, 3.4 * (1.0 - pot_share()) if not _scrape else 0.0)
	var to := _scooping.bowl_mouth() if _scooping != null else from
	return [from.lerp(to, over) + Vector2(v[0], v[1]), deg_to_rad(v[2]), over]


func ladle_tip() -> Vector2:
	return ladle_pose()[0]


func _grip_of(pose: Array) -> Vector2:
	return (pose[0] as Vector2) + Vector2.from_angle(PI + float(pose[1])) * lerpf(GRIP[0], GRIP[1], float(pose[2]))


## 勺子裡還有幾成粥：舀起來是滿的，倒的時候流掉。
func _load() -> float:
	if _scooping == null or _scrape:
		return 0.0
	return smoothstep(0.93, 0.83, _scoop) if _back and _scoop > TAKEN_BACK - 0.08 else smoothstep(0.7, 0.57, _scoop) if not _back and _scoop > 0.14 else 0.0


## 粥從勺口流下去的這一段：[開始, 結束]（第幾成）。
func _pouring() -> Vector2:
	return Vector2(0.83, 0.94) if _back else Vector2(0.57, 0.72)


## 伸進鍋裡（或從碗裡舀回來）時，粥面在哪個高度把勺子蓋住。
func _cover(pose: Array) -> float:
	if float(pose[2]) < 0.5:
		return _pot_mouth().y + (1.0 - pot_share()) * 6.0 + 0.4 if pot_share() > 0.0 else INF
	if not _back or _scooping == null:
		return INF
	var sunk := smoothstep(0.36, 0.43, _scoop) * smoothstep(0.55, 0.47, _scoop)
	return _scooping.bowl_mouth().y + lerpf(4.0, 0.5, sunk) if sunk > 0.0 else INF


## 粥面貼著勺子的那條線：勺子是圓的，靠近看的人這一側低一點，切口才不會是一條直線。
func _waterline(x: float, tip: float, cover: float) -> float:
	var side := (x - tip) / RIPPLE.x
	return cover + RIPPLE.y * sqrt(maxf(0.0, 1.0 - side * side))


## 看得到勺子的範圍：粥面以上、鍋子前緣後面。
func _open_area(pose: Array) -> PackedVector2Array:
	var mouth := _pot_mouth()
	var cover := minf(_cover(pose), mouth.y + 40.0)
	var tip: Vector2 = pose[0]
	var open := PackedVector2Array([mouth + Vector2(40.0, -60.0), mouth + Vector2(-40.0, -60.0)])
	if float(pose[2]) >= 0.5:
		open.append(Vector2(mouth.x - 40.0, cover))
		for i in 13:
			var x := tip.x + RIPPLE.x * (i / 6.0 - 1.0)
			open.append(Vector2(x, _waterline(x, tip.x, cover)))
		open.append(Vector2(mouth.x + 40.0, cover))
		return open
	var wide := POT_SIZE.x * 0.385
	open.append(mouth + Vector2(-40.0, 0.0))
	for i in 41:
		var side := i / 20.0 - 1.0
		var x := mouth.x + side * wide
		open.append(Vector2(x, minf(mouth.y + sqrt(maxf(0.0, 1.0 - side * side)) * 1.75, _waterline(x, tip.x, cover))))
	open.append(mouth + Vector2(40.0, 0.0))
	return open


func _draw_ladle() -> void:
	if _ladle == null or not _playable or not GameState.has_flag(STARTED) or GameState.has_flag(DONE):
		return
	var pose := ladle_pose()
	var tip: Vector2 = pose[0]
	var at := Transform2D(float(pose[1]) - deg_to_rad(LADLE_REST), tip)
	var open := _open_area(pose)
	var picture := MealWindow.art("ladle")
	if picture != null:
		var back := at.affine_inverse()
		var corners := PackedVector2Array([LADLE_BOX.position, Vector2(LADLE_BOX.end.x, LADLE_BOX.position.y), LADLE_BOX.end, Vector2(LADLE_BOX.position.x, LADLE_BOX.end.y)])
		for shape in Geometry2D.intersect_polygons(at * corners, open):
			if Geometry2D.triangulate_polygon(shape).is_empty():
				continue  # 只露出一條線那麼薄
			var uv := PackedVector2Array()
			for point in shape:
				uv.append((back * point - LADLE_BOX.position) / LADLE_BOX.size)
			_ladle.draw_colored_polygon(shape, METAL, uv, picture)
	var amount := _load()
	if amount > 0.02:
		_draw_load(at, amount, open)
	_draw_ripple(pose)
	_draw_pour(at, amount)
	_draw_drips()


## 勺子伸進粥裡時，貼著勺子擠起來的一圈。
func _draw_ripple(pose: Array) -> void:
	var tip: Vector2 = pose[0]
	var cover := _cover(pose)
	if _scooping == null or tip.y + 1.6 < cover:
		return
	var ring := PackedVector2Array()
	for i in 13:
		var x := tip.x + RIPPLE.x * (i / 6.0 - 1.0)
		ring.append(Vector2(x, _waterline(x, tip.x, cover)))
	for i in range(12, -1, -1):
		var side := i / 6.0 - 1.0
		ring.append(ring[i] + Vector2(0.0, 0.3 * (1.0 - side * side)))
	var room := PackedVector2Array()   # 鍋口以外看不到
	var mouth := _pot_mouth() if float(pose[2]) < 0.5 else _scooping.bowl_mouth()
	for i in 28:
		room.append(mouth + Vector2.from_angle(TAU * i / 28.0) * (Vector2(POT_SIZE.x * 0.385, 1.75) if float(pose[2]) < 0.5 else _scooping.bowl_radius()))
	for shape in Geometry2D.intersect_polygons(ring, room):
		MealWindow.fill(_ladle, shape, tip, Color(1.1, 1.1, 1.08))


## 勺裡的粥：勺子歪了粥面還是平的，往低的那一邊聚；剛舀起來會晃幾下。
func _draw_load(at: Transform2D, amount: float, open: PackedVector2Array) -> void:
	var brim := PackedVector2Array()
	var high := INF
	var low := -INF
	for i in 18:
		var point := at * (Vector2.from_angle(TAU * i / 18.0) * LADLE_MOUTH)
		brim.append(point)
		high = minf(high, point.y)
		low = maxf(low, point.y)
	var since := maxf(0.0, _scoop - (0.56 if _back else 0.25))
	var slope := sin(since * 42.0) * exp(-since * 9.0) * 0.3
	var level := lerpf(low, high - 0.1, amount)
	var below := PackedVector2Array([Vector2(at.origin.x - 9.0, level - slope * 9.0), Vector2(at.origin.x + 9.0, level + slope * 9.0), at.origin + Vector2(9.0, 20.0), at.origin + Vector2(-9.0, 20.0)])
	for pool in Geometry2D.intersect_polygons(brim, below):
		for shape in Geometry2D.intersect_polygons(pool, open):
			MealWindow.fill(_ladle, shape, at.origin, Color(0.84, 0.84, 0.84))
		for inner in Geometry2D.offset_polygon(pool, -0.13):   # 邊上一圈暗，中間才亮：看得出粥比勺緣低
			for shape in Geometry2D.intersect_polygons(inner, open):
				MealWindow.fill(_ladle, shape, at.origin)


## 倒下去的那一道：從勺口最低的地方拉長、落下，越往下越細；落點攤開一小堆，最後斷掉。
func _draw_pour(at: Transform2D, amount: float) -> void:
	var span := _pouring()
	if _scooping == null or _scrape or _scoop < span.x or _scoop > span.y + 0.05:
		return
	var lip := at * Vector2(LADLE_MOUTH.x + 0.1, 0.05)
	var end := _pot_end() if _back else _scooping.bowl_mouth().y + 0.7
	var head := lerpf(lip.y, end, smoothstep(span.x, span.x + 0.05, _scoop))
	var top := lerpf(lip.y, end, smoothstep(span.y - 0.02, span.y + 0.05, _scoop))
	if head - top < 0.15:
		return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in 7:
		var u := i / 6.0
		var width := lerpf(0.5, 0.26, sqrt(u)) * lerpf(0.55, 1.0, amount) * (1.0 + 0.18 * sin(u * 9.0 - _scoop * 90.0))
		var middle := Vector2(lip.x + 0.25 * sqrt(u), lerpf(top, head, u))
		left.append(middle - Vector2(width, 0.0))
		right.append(middle + Vector2(width, 0.0))
	right.reverse()
	left.append_array(right)
	if head >= end - 0.05 and not (_back and _pot_is_deep()):   # 落點攤開的一小堆
		var spread := smoothstep(span.x + 0.05, span.y, _scoop)
		var heap := PackedVector2Array()
		for i in 14:
			heap.append(Vector2(lip.x + 0.25, end) + Vector2.from_angle(TAU * i / 14.0) * Vector2(0.55 + 0.5 * spread, 0.24 + 0.16 * spread))
		MealWindow.fill(_ladle, heap, lip, Color(1.06, 1.06, 1.06))
	MealWindow.fill(_ladle, left, lip, Color(0.94, 0.94, 0.94))


## 勺底與勺口滴下來的幾滴。
func _draw_drips() -> void:
	if _scooping == null or _back or _scrape:
		return
	for born: float in DRIPS:
		var age := _scoop - born
		if age <= 0.0 or age > 0.16:
			continue
		var pose := _pose_at(born)
		var at := Transform2D(float(pose[1]) - deg_to_rad(LADLE_REST), pose[0])
		var from := at * (Vector2(LADLE_MOUTH.x, 0.2) if born > POURED else Vector2(0.2, 1.6))
		var drop := from + Vector2(0.0, 420.0 * age * age)
		var end := _scooping.bowl_mouth().y + 0.6 if born > POURED else _pot_end()
		if drop.y < end:
			_ladle.draw_circle(drop, 0.24, PORRIDGE)
			_ladle.draw_circle(drop - Vector2(0.0, 0.26), 0.13, PORRIDGE)


func _exit_tree() -> void:
	if held:
		let_go()
