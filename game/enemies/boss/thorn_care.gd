class_name ThornCare
extends Node2D
## 坐在椅子裡的母親、罩著她的玻璃，和打完以後從照護出口過來的看護（NE-566、NE-567）。
## 斷了線：罩子沉進底環，看護扶她站起來、慢慢走進屋。棘自己按掉復原：看護看見他們坐在一起，只說門開著，就回門邊去。
## 照護出口平常關著、沒有燈（BG-165）；看護出來時才換成亮著的門，他們進去以後再關上。
## 位置寫在 data/bosses/thorn.json 的 hooks.care；資料或人物不齊時不演，頭目戰照常。

const RESOLVED := &"ch6_roof_resolved"
const SEEN := &"ch6_roof_care_seen"
const ASK := &"ch6_t_roof_care_cut_1"
const WORRY := &"ch6_t_roof_care_cut_2"
const ANSWER := &"ch6_t_roof_care_cut_3"
const LEAVE_BE := &"ch6_t_roof_care_refused"
const FADED := &"faded"
const KEYS := ["mother", "carer", "door", "beside", "watch", "floor", "seat"]
const GLASS := "res://art/environment/scene_props/broadcast_roof/broadcast_roof__glass_dome_%s.png"
## 罩子的下緣在圖的第幾成；沉下去要多久。
const GLASS_FOOT := 0.88
const SINK_TIME := 2.6
## 鏡頭兩邊各多留多少、腳下的地面在畫面中心下方多遠、最多拉遠到平常的幾倍視野。
const FRAME_EDGE := 26.0
const FRAME_UP := 50.0
const FARTHEST_VIEW := 0.72
const WALK := 30.0
const SLOW_WALK := 13.0
## 扶著走時他走在她後面多遠；手扶在她身上的哪裡（從她腳下算，x 正＝離他較遠的那邊）。
## 她面對他站起來時扶住兩隻手肘；轉身往門走以後，一隻托著手肘、一隻扶在背上。
const BEHIND := 9.0
const RISING := {"front": Vector2(-3.0, -34.0), "back": Vector2(-2.0, -37.0)}
const WALKING := {"front": Vector2(1.5, -33.0), "back": Vector2(-3.0, -36.0)}
const LOWEST_HOLD := -32.0  # 她先踏下一階時，手改扶上臂與肩膀，不往下追手肘
## 站起來時腳落在椅子前面多遠。
const STEP_OUT := -13.0
const REGRIP := 0.35

var mother: NpcActor
var carer: NpcActor

var _chair: PropNode
var _outcome := &""
var _spec := {}
var _glass: Array[Sprite2D] = []
var _lip: Sprite2D  ## 底環的前緣，在她的鞋前面
var _open_door: PropNode
var _sunk := 0.0
var _sinking := false
var _todo: Array[Callable] = []
var _time := 0.0
var _started := false
var _supporting := false
var _gripped := 0.0
var _hold := {}
var _framing := false
var _saying := &""
var _said := false


func _init() -> void:
	name = "Care"
	top_level = true
	process_physics_priority = 60  # 排在人物之後：手跟著她走
	process_priority = 60


## 椅子找到以後才放人；已經演完的存檔只留下該在的東西。
func setup(chair: PropNode, among: Node, hooks: Dictionary, outcome: StringName) -> bool:
	_spec = hooks.get("care", {})
	_outcome = outcome
	if chair == null or among == null or not _spec.has_all(KEYS):
		push_warning("[ThornCare] 這裡沒有椅子，或 data/bosses/thorn.json 的 hooks.care 缺少 %s，母親與看護不出現" % [KEYS])
		return false
	_chair = chair
	Story.scene_finished.connect(_on_scene_finished)
	var gone := GameState.has_flag(SEEN) and outcome != &"refused"
	mother = null if gone else _place(among, "mother", _seat())
	if mother == null:
		return gone
	if outcome == &"cut_after" or outcome == &"refused":
		forget()
	_add_glass()
	if gone or GameState.has_flag(SEEN):
		_show_door()  # 他說過門先開著
		return true
	carer = _place(among, "carer", Vector2(float(_spec["door"]), _floor_at(float(_spec["door"]))))
	if carer != null:
		carer.hide()
	return carer != null


## 這一場怎麼結束的；檢修梯打開以後才開始演。
func ended(outcome: StringName) -> void:
	_outcome = outcome


## 記憶被讀過以後，她的臉認不得人。
func forget() -> void:
	if mother != null and not mother.present_expression(FADED):
		push_warning("[ThornCare] 母親的外觀沒有表情 %s，維持平常的臉" % FADED)


func is_playing() -> bool:
	return _started and not _todo.is_empty()


func _seat() -> Vector2:
	return Vector2(float(_spec["seat"][0]), float(_spec["seat"][1]))


func _place(among: Node, who: String, at: Vector2) -> NpcActor:
	var data := load(str(_spec[who])) as NpcData if ResourceLoader.exists(str(_spec[who])) else null
	if data == null:
		push_warning("[ThornCare] 找不到 hooks.care.%s 指的人物資料 %s" % [who, _spec[who]])
		return null
	var npc := NpcActor.new()
	npc.configure(data, Vector2i(at / 16.0))
	npc.position = at
	among.add_child(npc)
	return npc


## 罩子拆成兩片：後面的底色畫在椅子後面，前面的反光畫在她前面、別的角色後面。底環的前緣另外一片，擋在她的鞋前面。
func _add_glass() -> void:
	_add_lip()
	for side: String in ["back", "front"]:
		var path := GLASS % side
		var texture := load(path) as Texture2D if ResourceLoader.exists(path) else null
		if texture == null:
			push_warning("[ThornCare] 找不到玻璃罩的圖 %s" % path)
			continue
		var pane := Sprite2D.new()
		pane.texture = texture
		pane.centered = false
		pane.region_enabled = true
		pane.scale = _chair.data.size / texture.get_size()
		if side == "back":
			pane.show_behind_parent = true
			_chair.add_child(pane)
		else:
			LightKit.mark_emissive(pane)
			pane.z_index = WorldLayers.CHARACTER_MAX_Z
			mother.add_child(pane)
		_glass.append(pane)
	_lay_glass()


## 和椅子同一套打光，看不出是另外一片；罩子沉下去時它不動。
func _add_lip() -> void:
	var path := GLASS % "lip"
	if not ResourceLoader.exists(path):
		push_warning("[ThornCare] 找不到底環前緣的圖 %s，她的鞋會畫在底環前面" % path)
		return
	_lip = Sprite2D.new()
	_lip.texture = LitTextures.add(path, load(path), load(RigLibrary.companion_normal_path(_chair.data.texture)))
	_lip.material = _chair._sprite.material
	_lip.centered = false
	_lip.scale = _chair.data.size / _lip.texture.get_size()
	_lip.z_index = WorldLayers.CHARACTER_MAX_Z
	mother.add_child(_lip)


func _lay_glass() -> void:
	if _lip != null:
		_lip.position = _chair.global_position - mother.global_position
	var foot := _chair.data.size.y * GLASS_FOOT
	for pane in _glass:
		var size := pane.texture.get_size()
		pane.region_rect = Rect2(0.0, 0.0, size.x, size.y * GLASS_FOOT * (1.0 - _sunk))
		var top := Vector2(0.0, foot * _sunk)
		pane.position = top if pane.get_parent() == _chair else _chair.to_global(top) - mother.global_position
		pane.visible = _sunk < 1.0


func _physics_process(delta: float) -> void:
	if not _started:
		if carer == null or _outcome == &"" or not GameState.has_flag(RESOLVED) or not _frame_them():
			return
		_started = true
		_todo = _refused_steps() if _outcome == &"refused" else _cut_steps()
	if _todo.is_empty():
		return
	_frame_them()
	_time += delta
	if _todo[0].call():
		_todo.pop_front()
		_time = 0.0
	if _supporting:
		_support()


func _process(delta: float) -> void:
	if _sinking and _sunk < 1.0:
		_sunk = move_toward(_sunk, 1.0, delta / SINK_TIME)
		_lay_glass()
	if not _started:
		return
	for npc: NpcActor in [mother, carer]:
		if npc != null and npc.is_strolling():
			npc.global_position.y = _floor_at(npc.global_position.x)


## 鏡頭同時看得到凜和他們；玩家照常走動，走遠了就放開鏡頭。別的演出佔著鏡頭時等它。
func _frame_them() -> bool:
	var camera := get_viewport().get_camera_2d() as LevelCamera
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if camera == null or player == null:
		return true
	var ends := [player.global_position.x, _chair.global_position.x + _chair.data.size.x]
	if carer.visible:
		ends.append(carer.global_position.x)
	var span: float = ends.max() - ends.min() + FRAME_EDGE * 2.0
	var width := get_viewport_rect().size.x / camera.tuning.zoom
	if span > width / FARTHEST_VIEW:
		_framing = false
		camera.release_presentation_focus(self)
		return false
	var share := minf(1.0, width / span)
	var at := Vector2((ends.max() + ends.min()) * 0.5, player.global_position.y - FRAME_UP)
	if not _framing:
		_framing = camera.acquire_presentation_focus(self, at, share)
	camera.move_presentation_focus(self, at, share)
	return _framing


## 椅子的底座比屋頂高一截，邊上有一階踏板：[x, y] 之間直線連過去。
func _floor_at(x: float) -> float:
	var points: Array = _spec["floor"]
	for i in range(1, points.size()):
		if x <= float(points[i][0]):
			return lerpf(float(points[i - 1][1]), float(points[i][1]), clampf(inverse_lerp(float(points[i - 1][0]), float(points[i][0]), x), 0.0, 1.0))
	return float(points.back()[1])


func _cut_steps() -> Array[Callable]:
	return [
		_appear, _walk_to(carer, float(_spec["beside"]), WALK),
		_do(func() -> void:
			carer.turn(1)
			_sinking = true
			Sfx.play(&"power_down", -8.0, 0.0, 0, 0.7)),
		_wait(SINK_TIME - 0.6),
		_do(func() -> void: carer.present_pose(&"half_squat")), _wait(0.9),
		_say(ASK), _wait(0.3), _say(WORRY), _wait(0.35),
		_do(func() -> void: carer.present_pose(&"idle")), _wait(0.7),
		_do(func() -> void: carer.turn(-1)), _wait(1.3),   # 看一眼護欄邊的棘
		_do(func() -> void: carer.turn(1)), _wait(0.5),
		_say(ANSWER),
		_do(func() -> void: _supporting = true), _wait(0.6),
		_rise, _wait(0.5),
		_leave_together,
		_do(_finish),
	]


func _refused_steps() -> Array[Callable]:
	return [
		_appear, _walk_to(carer, float(_spec["watch"]), WALK), _wait(1.6),
		_say(LEAVE_BE), _wait(0.6),
		_walk_to(carer, float(_spec["door"]), WALK),
		_do(func() -> void: _fade(carer)), _wait(0.7),
		_do(_finish),
	]


## 從門縫的光裡走出來。
func _appear() -> bool:
	if not carer.visible:
		_show_door()
		carer.show()
		carer.modulate.a = 0.0
		Sfx.play(&"door_steel_open", -10.0, 0.04, 0, 1.0)
	carer.modulate.a = minf(1.0, _time / 0.6)
	return _time >= 0.6


## 關著的門換成亮著的那一張，蓋在同一個位置。
func _show_door() -> void:
	var shut := PropNode.find(get_tree(), StringName(str(_spec.get("door_prop", ""))))
	var path := str(_spec.get("door_open", ""))
	var data := load(path) as PropData if ResourceLoader.exists(path) else null
	if shut == null or data == null:
		push_warning("[ThornCare] 找不到 hooks.care 的 door_prop「%s」或 door_open「%s」，門維持關著" % [_spec.get("door_prop", ""), path])
		return
	_open_door = PropNode.new()
	_open_door.setup(data, Vector2.ZERO, shut.flip)
	shut.add_child(_open_door)


## 她從椅子上站起來：腳從腳踏移到底座上，身體往前一點；跨過底環以後，前緣就在她後面了。
func _rise() -> bool:
	if _time <= 0.02:
		mother.present_pose(&"idle")
	var t := smoothstep(0.0, 1.5, _time)
	mother.global_position = _seat().lerp(Vector2(_seat().x + STEP_OUT, _floor_at(_seat().x)), t)
	if _lip != null:
		_lay_glass()
		_lip.modulate.a = 1.0 - smoothstep(0.35, 0.75, t)
	return _time >= 1.6


func _leave_together() -> bool:
	var door := float(_spec["door"])
	if not mother.is_strolling() and mother.global_position.x < door - 2.0:
		mother.stroll_to(door, SLOW_WALK)
	if _supporting:  # 她轉身時他跟上來，之後兩人一樣慢
		var gap := mother.global_position.x - carer.global_position.x
		carer.stroll_to(door - BEHIND, SLOW_WALK * (2.0 if gap > BEHIND + 1.0 else 1.0))
	if mother.global_position.x < door - 2.0:
		return false
	if _supporting:
		_supporting = false
		for hand in ["front", "back"]:
			carer.reach({"hand": hand, "release": true, "time": 0.4})
		_fade(mother)
		_fade(carer)
	return _time >= 0.7 and mother.modulate.a <= 0.01


## 他的兩隻手一直跟著她，還搆不到時先伸著等她；換地方扶的時候慢慢移過去。
func _support() -> void:
	var hold: Dictionary = WALKING if mother.is_strolling() else RISING
	if hold != _hold:
		_hold = hold
		_gripped = 0.0
	_gripped += get_physics_process_delta_time()
	var under := mother.global_position if mother.is_strolling() else Vector2(mother.global_position.x, _floor_at(mother.global_position.x))  # 還坐著時從地面算，不從椅面算
	for hand: String in hold:
		var point: Vector2 = under + hold[hand] - carer.global_position
		point.y = minf(point.y, LOWEST_HOLD)
		var at: Vector2 = carer.within_reach(StringName(hand), point)
		carer.reach({"hand": hand, "space": "actor", "to": [at.x, at.y], "angle": 0.0, "time": maxf(0.0, REGRIP - _gripped)})


func _fade(npc: NpcActor) -> void:
	npc.create_tween().tween_property(npc, "modulate:a", 0.0, 0.6)


func _finish() -> void:
	GameState.set_flag(SEEN)
	var camera := get_viewport().get_camera_2d() as LevelCamera
	if camera != null:
		camera.release_presentation_focus(self)
	carer.queue_free()
	carer = null
	if _outcome != &"refused":
		mother.queue_free()
		mother = null
		if _open_door != null:
			_open_door.queue_free()
			Sfx.play(&"door_steel_close", -10.0, 0.04, 0, 1.0)


func _walk_to(npc: NpcActor, x: float, speed: float) -> Callable:
	return func() -> bool:
		if _time <= 0.02:
			npc.stroll_to(x, speed)
		return not npc.is_strolling()


func _wait(seconds: float) -> Callable:
	return func() -> bool: return _time >= seconds


func _do(action: Callable) -> Callable:
	return func() -> bool:
		action.call()
		return true


## 說完才走下一步；這一句沒有播出來（例如已經說過）就直接往下。
func _say(scene: StringName) -> Callable:
	return func() -> bool:
		if _saying != scene:
			_saying = scene
			_said = not Story.play(scene, false)
		return _said


func _on_scene_finished(scene: StringName) -> void:
	_said = _said or scene == _saying
