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
signal sinking

const KEYS := ["mother", "carer", "door", "jamb", "inside", "beside", "watch", "stairs", "floor", "seat"]
const GLASS_OUT := Color(0.42, 0.62, 1.5, 0.3)  ## 停電時罩子裡那片黃光乘上這個，變回看得穿的玻璃
const GLASS := "res://art/environment/scene_props/broadcast_roof/broadcast_roof__glass_dome_%s.png"
## 罩子的下緣在圖的第幾成；沉下去要多久。
const GLASS_FOOT := 0.901
const SINK_TIME := 2.6
## 鏡頭兩邊各多留多少、腳下的地面在畫面中心下方多遠、最多拉遠到平常的幾倍視野。
const FRAME_EDGE := 26.0
const FRAME_UP := 50.0
const FARTHEST_VIEW := 0.72
const WALK := 30.0
const SLOW_WALK := 13.0
## 扶著走：他在她遠的那一側、慢半步，身體大半被她擋住；近側的手從她背後環過來扶著她的上臂，遠側的手在前面托著她的手。
## 手的位置都從她腳下算（x 正＝往前）。從扶起來到走進門裡都是這個姿勢，不換手。
const BEHIND := 6.0
const TURN_WITH := 11.0  ## 他走到離她這麼近，她開始轉身
const HANDS_ACROSS := 0.45  ## 轉身時他托著的手從一側換到另一側的秒數
const ARM_DOWN := 4.0  ## 轉到正面那一刻她的手垂低多少：手臂伸直，手肘才不會從背後翹出來
const HER_ARM := 0.9  ## 扶在她肩膀到手肘的第幾成
const OVER_ARM := Vector2(1.5, 0.5)  ## 掌心蓋過手臂多少
const WRAP_ANGLE := 0.3
const WRAP_TIME := 0.7  ## 手從她背後搭上去要多久
const ROUND_BACK := Vector2(-15.0, -31.0)  ## 近側的手先從她背後繞到這裡，再搭上去
## 她的手和他托著的手離她多遠：前面是轉身前（手臂伸在前面，手肘不往背後翹），後面是一起走的時候。高度從兩人的地面中間算。
const HER_HANDS: Array[Vector2] = [Vector2(-13.0, -30.0), Vector2(8.5, -30.0)]
const HIS_PALM: Array[Vector2] = [Vector2(-12.5, -29.6), Vector2(0.3, -32.7)]
const NEAR_ARM: PackedStringArray = ["arm_front_lower", "hand_front"]
## 她駝著背、看著地上；他低頭看她（背、頭彎多少，弧度）。
const STOOPED := Vector2(0.34, 0.3)
const LOOKS_AT_HER := Vector2(0.14, 0.26)
## 台階：往下幾階、每一階她踩穩以後停多久、他晚多久才踩。
const TREADS := 4
const TREAD_REST := 0.12
const STEP_AT := {false: [0.0, 0.92], true: [0.32, 0.66]}  ## 每一階裡什麼時候抬腳（前腳、後腳）：她是 true，他是 false
const STEP_TIME := 0.42
const STEP_LIFT := 2.6
const STEP_DB := -20.0
const HIS_FOOT := -1.0  ## 前腳的腳踝離階緣多遠
const HER_FOOT := 2.0
const FEET_APART := 1.8
const KEEPS_BACK := 5.0  ## 他的腳先踩下去，身體還留在她後面這麼多，臉才不會疊在她臉上
## 他面對她伸手：掌心離自己多遠、多高。
const OFFER := Vector2(19.0, -28.0)
const OFFER_STAND := Vector2(14.0, -32.0)
const PALM := 5.0  ## 掌心比手腕多伸出去多遠
const PALM_WALKING := 2.0  ## 邊走邊牽時少算一點：身體會起伏，留著伸得到的餘地
## 站起來時腳落在椅子前面多遠。
const STEP_OUT := -13.0
const SILL := 5.2
const SILL_NEAR := 9.0
const SILL_SPEED := 14.0
const REGRIP := 0.45
const LEAF := Rect2(168.0, 166.0, 110.0, 246.0)  ## 門板在關著那張圖上的位置（像素）
const LEAF_TIME := 0.7
const CLIP := Vector2(200.0, 120.0)

var mother: NpcActor
var carer: NpcActor

var _chair: PropNode
var _outcome := &""
var _spec := {}
var _glass: Array[Sprite2D] = []
var _lip: Sprite2D  ## 底環的前緣和椅子的扶手，在她前面
var _open_door: PropNode
var _leaf_open := 0.0
var _sunk := 0.0
var _sinking := false
var _todo: Array[Callable] = []
var _time := 0.0
var _risen := 0.0  ## 她站起來多少
var _started := false
var _across := 1.0  ## 他托著她的手從她原本面向的那一側（0）換到門那一側（1）
var _lowered := 0.0
var _holds := {}  ## 正扶著、牽著的手：「人:手」→ 每一格去哪裡
var _feet := {}  ## 下台階的人兩隻腳踩在哪裡（世界座標），_feet_from 是這一階開始時的位置
var _feet_from := {}
var _feet_lead := {}
var _feet_middle := {}  ## 身體比兩腳中間往前多少
var _sill := {}  ## 每個人現在踩高了多少
var _entering: Array[NpcActor] = []  ## 正要進門（或剛要出門）的人
var _walled: Array[NpcActor] = []  ## 正被牆擋著的人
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


## 罩子降下去、椅子斷電了。
func is_sinking() -> bool:
	return _sinking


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
	npc.configure(data.duplicate(), Vector2i(at / 16.0))  # 自己的一份：站起來以後，停下腳步不再坐回去
	npc.position = at
	among.add_child(npc)
	return npc


## 罩子拆成兩片：後面的底色畫在椅子後面，前面的反光畫在她前面、別的角色後面。底環的前緣另外一片，擋在她的鞋前面。
func _add_glass() -> void:
	_chair.z_as_relative = false  # 和扶手、底環一樣畫在霧的前面，她起身後那一片淡掉才看不出換過
	_chair.z_index = WorldLayers.ENTITY_BEHIND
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
		LightKit.mark_emissive(pane)
		if side == "back":
			pane.show_behind_parent = true
			_chair.add_child(pane)
		else:
			pane.z_index = WorldLayers.CHARACTER_MAX_Z
			mother.add_child(pane)
		_glass.append(pane)
	_lay_glass()


## 玻璃上的反光、裡面的黃光都來自罩子裡的燈：燈暗了，反光變淡，黃光只剩一層冷冷的玻璃。
func light_glass(level: float) -> void:
	for pane in _glass:
		if pane.show_behind_parent:
			pane.self_modulate = GLASS_OUT.lerp(Color.WHITE, clampf(inverse_lerp(ThornChair.MAINS_OUT, 1.0, level), 0.0, 1.0))
		else:
			pane.self_modulate.a = clampf(level, 0.0, 1.0)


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
		mother.hold_still()
		carer.hold_still()
		_todo = _refused_steps() if _outcome == &"refused" else _cut_steps()
	if _todo.is_empty():
		return
	_frame_them()
	_time += delta
	if _todo[0].call():
		_todo.pop_front()
		_time = 0.0
	_keep_holds(delta)


func _process(delta: float) -> void:
	if _sinking and _sunk < 1.0:
		_sunk = move_toward(_sunk, 1.0, delta / SINK_TIME)
		_lay_glass()
	if not _started:
		return
	for npc in _walled:
		_clip(npc)
	for npc: NpcActor in [mother, carer]:
		if npc != null and not _feet.has(npc) and (npc.is_strolling() or _sill.has(npc)):   # 下台階時照腳踩的那一階
			npc.global_position.y = _floor_at(npc.global_position.x) - _over_sill(npc, delta)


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


## 門檻比屋頂高一點：正要進門或在門裡的人踩在門檻上，從門前走過的人不會。
func _over_sill(npc: NpcActor, delta: float) -> float:
	if not _sill.has(npc):
		return 0.0
	var x := 0.0  # 扶著走的兩個人從中間算，一起跨上門檻
	for one in _entering:
		x += one.global_position.x / _entering.size()
	var inside := npc in _entering and (absf(x - float(_spec["door"])) < SILL_NEAR or npc in _walled)
	_sill[npc] = move_toward(float(_sill[npc]), SILL if inside else 0.0, delta * SILL_SPEED)
	return smoothstep(0.0, SILL, float(_sill[npc])) * SILL


func _cut_steps() -> Array[Callable]:
	var stairs := Vector2(float(_spec["stairs"][0]), float(_spec["stairs"][1]))
	var door := float(_spec["door"])
	var steps: Array[Callable] = [
		_open_up, _come_out, _walk_to(carer, float(_spec["beside"]), WALK),
		_do(func() -> void:
			_face(carer, 1)
			_sinking = true
			sinking.emit()
			_put_behind(carer, mother)
			Sfx.play(&"power_down", -8.0, 0.0, 0, 0.7)),
		_wait(SINK_TIME - 0.6),
		_do(func() -> void: carer.present_pose(&"half_squat")), _wait(0.9),
		_say(ASK), _wait(0.3), _say(WORRY), _wait(0.35),
		_do(func() -> void: carer.present_pose(&"idle")), _wait(0.7),
		_do(_face.bind(carer, -1)), _wait(1.3),   # 看一眼護欄邊的棘
		_do(_face.bind(carer, 1)), _wait(0.5),
		_say(ANSWER),
		_do(func() -> void: carer.present_pose(&"half_squat")), _wait(0.7),   # 蹲低一點伸手，和她一起站起來
		_do(_offer_both), _wait(0.8),
		_do(_take_both), _wait(0.8),
		_rise, _wait(0.4),
		_come_alongside, _do(_turn_to_door), _alongside, _wait(0.3),
		_do(_arm_around), _wait(WRAP_TIME + 0.2),
		_walk_together(stairs.x - 6.0), _wait(0.5),
	]
	steps.append_array(_down_the_stairs(stairs))
	steps.append_array([_walk_together(door, true), _go_in([mother, carer]), _shut_door, _do(_finish)] as Array[Callable])
	return steps


func _refused_steps() -> Array[Callable]:
	return [
		_open_up, _come_out, _walk_to(carer, float(_spec["watch"]), WALK), _wait(1.6),
		_say(LEAVE_BE), _wait(0.6),
		_to_door(carer), _go_in([carer]), _do(_finish),
	]


## 門板往裡收到旁邊，整個門洞亮著。
func _open_up() -> bool:
	if _open_door == null and _time <= 0.02:
		_show_door()
		_swing_leaf(1.0, 0.0)
		Sfx.play(&"door_steel_open", -10.0, 0.04, 0, 1.0)
	return _time >= LEAF_TIME


func _shut_door() -> bool:
	if _time <= 0.02:
		_swing_leaf(0.0, 1.0)
	return _time >= LEAF_TIME


## 關著的門換成開著的那一張，蓋在同一個位置。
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


## 門板繞著鉸鏈轉：從正面看就是越來越窄。
func _swing_leaf(from: float, to: float) -> void:
	var shut := _open_door.get_parent() as PropNode if _open_door != null else null
	if shut == null:
		return
	var leaf := Sprite2D.new()
	leaf.texture = shut._sprite.texture
	leaf.material = shut._sprite.material
	leaf.centered = false
	leaf.region_enabled = true
	leaf.region_rect = LEAF
	leaf.flip_h = shut.flip
	var unit := shut.data.size / leaf.texture.get_size()
	var hinge := LEAF.end.x if not shut.flip else leaf.texture.get_size().x - LEAF.end.x
	var place := func(open: float) -> void:
		_leaf_open = 1.0 - open
		leaf.scale = Vector2(unit.x * maxf(open, 0.001), unit.y)
		leaf.position = Vector2(hinge - (0.0 if shut.flip else LEAF.size.x * open), LEAF.position.y) * unit
	place.call(from)
	_open_door.add_child(leaf)
	var swing := leaf.create_tween()
	swing.tween_method(place, from, to, LEAF_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if to < from:
		swing.tween_callback(leaf.queue_free)


## 從門裡的走道走出來：先被牆擋著，到了門洞中間才走到門外。
func _come_out() -> bool:
	if not carer.visible:
		carer.global_position.x = float(_spec["inside"])
		carer.show()
		_behind_wall([carer])
		_entering = [carer]
		_sill[carer] = SILL
		carer.stroll_to(float(_spec["door"]) - SILL_NEAR, WALK)
	if carer.is_strolling():
		return false
	_behind_wall([])
	_entering = []
	return true


## 走到門洞中間，踩上門檻。
func _to_door(npc: NpcActor) -> Callable:
	return func() -> bool:
		if _time <= 0.02:
			_step_up([npc])
			npc.stroll_to(float(_spec["door"]), SLOW_WALK * 1.4)
		return not npc.is_strolling()


func _step_up(people: Array[NpcActor]) -> void:
	_entering = people
	for npc in people:
		_sill.get_or_add(npc, 0.0)


## 站在門洞中間以後往裡走，被牆擋住就看不見了。兩個人一起進去時維持扶著的樣子。
func _go_in(people: Array[NpcActor]) -> Callable:
	return func() -> bool:
		if _time <= 0.02:
			_behind_wall(people)
			for npc in people:
				npc.stroll_to(float(_spec["inside"]) + npc.global_position.x - float(_spec["door"]) + BEHIND, SLOW_WALK * (1.0 if people.size() > 1 else 1.4))
		if people.any(func(npc: NpcActor) -> bool: return npc.is_strolling()):
			return false
		for npc in people:
			npc.hide()
		_behind_wall([])
		return true


## 門洞右邊是牆：走進去的人過了門框就看不見。
func _behind_wall(people: Array[NpcActor]) -> void:
	for npc in _walled:
		npc.draw.disconnect(_clip)
		RenderingServer.canvas_item_set_clip(npc.get_canvas_item(), false)
		RenderingServer.canvas_item_set_custom_rect(npc.get_canvas_item(), false)
	_walled = people
	for npc in people:
		npc.draw.connect(_clip.bind(npc))
		_clip(npc)


## 重畫會把裁切清掉，所以每次重畫、每次移動都再設一次。
func _clip(npc: NpcActor) -> void:
	var left := float(_spec["jamb"]) - npc.global_position.x - CLIP.x
	RenderingServer.canvas_item_set_custom_rect(npc.get_canvas_item(), true, Rect2(left, -CLIP.y, CLIP.x, CLIP.y * 2.0))
	RenderingServer.canvas_item_set_clip(npc.get_canvas_item(), true)


## 轉身；之後停下腳步也朝著這一邊。
func _face(npc: NpcActor, direction: int) -> void:
	npc.data.facing = direction
	npc.turn(direction)


## 她從椅子上站起來：腳從腳踏移到底座上，身體往前一點；跨過底環以後，前緣就在她後面了。
func _rise() -> bool:
	if _time <= 0.02:
		mother.data.pose = &"idle"
		mother.present_pose(&"idle")
		carer.present_pose(&"idle")
	var t := smoothstep(0.0, 1.5, _time)
	_risen = t
	mother.global_position = _seat().lerp(Vector2(_seat().x + STEP_OUT, _floor_at(_seat().x)), t)
	if _lip != null:
		_lay_glass()
		_lip.modulate.a = 1.0 - smoothstep(0.35, 0.75, t)
	return _time >= 1.6


## 他面對坐著的她，兩手掌心朝上伸過去；她站起來時，他的手跟著抬高。
func _offer_both() -> void:
	for hand: String in ["front", "back"]:
		var aside := Vector2.ZERO if hand == "front" else Vector2(-2.0, -1.5)
		_hold(carer, hand, func() -> Vector2: return carer.global_position + OFFER.lerp(OFFER_STAND, _risen) + aside, -0.12)


func _take_both() -> void:
	for hand: String in ["front", "back"]:
		_hold(mother, hand, func() -> Vector2: return carer.palm(StringName(hand)), PI - 0.1)


## 兩個人重疊時，整個 back 在 front 後面。
func _put_behind(back: NpcActor, front: NpcActor) -> void:
	var layers := [back.z_index, front.z_index]
	back.z_index = layers.min()
	front.z_index = layers.max()


## 近側的手先放開；遠側的手一直牽著，他從她後面走到遠的那一側。
func _come_alongside() -> bool:
	if _time <= 0.02:
		_let_go(carer, "front")
		_let_go(mother, "front")
		_across = 0.0
		_hold(carer, "back", func() -> Vector2: return _in_front_of_her(HIS_PALM, _across), 0.1, "", PALM_WALKING)
		_hold(mother, "back", _in_front_of_her.bind(HER_HANDS, 0.0), 0.15)
		carer.stroll_to(mother.global_position.x - BEHIND, SLOW_WALK)
	return mother.global_position.x - carer.global_position.x < TURN_WITH


func _in_front_of_her(spots: Array[Vector2], across := 1.0) -> Vector2:
	return Vector2(mother.global_position.x, (mother.global_position.y + carer.global_position.y) * 0.5) + spots[0].lerp(spots[1], across)


## 她轉向門：她的手跟著身體換邊，他的手從身前跟過去。
func _turn_to_door() -> void:
	_hold(mother, "back", func() -> Vector2: return _in_front_of_her(HER_HANDS) + Vector2(0.0, _lowered), 0.15)
	_face(mother, 1)
	mother.bow(STOOPED)
	carer.bow(LOOKS_AT_HER)
	create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).tween_property(self, ^"_across", 1.0, HANDS_ACROSS)
	var arm := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	arm.tween_property(self, ^"_lowered", ARM_DOWN, 0.13)
	arm.tween_property(self, ^"_lowered", 0.0, HANDS_ACROSS - 0.13)


func _alongside() -> bool:
	if _time <= 0.02:
		_hold(mother, "front", func() -> Vector2: return _in_front_of_her(HER_HANDS) + Vector2(-0.8, 1.4), 0.2)
		_hold(carer, "front", func() -> Vector2: return mother.global_position + ROUND_BACK, 1.2, "wrap")
	return _time >= HANDS_ACROSS and not carer.is_strolling()


## 近側的前臂和手到了她背後的外側才換到她前面，看不出換了一層。
func _arm_around() -> void:
	carer.set_parts_over(NEAR_ARM, mother)
	carer.show_part(&"arm_back_upper", false)  # 遠側的袖子這時整片在兩人後面；下台階時身體挺起來，會從他胸前鼓出一塊
	_hold(carer, "front", func() -> Vector2: return mother.joint(&"arm_front_upper").lerp(mother.joint(&"arm_front_lower"), HER_ARM) + OVER_ARM, WRAP_ANGLE, "wrap", PALM, WRAP_TIME)


## 兩人一起走，步子一樣小，左右腳錯開。
func _walk_together(x: float, to_door := false) -> Callable:
	return func() -> bool:
		if _time <= 0.02:
			carer.walk_in_step(mother)
			if to_door:
				_step_up([mother, carer])
			mother.stroll_to(x, SLOW_WALK)
			carer.stroll_to(x - BEHIND, SLOW_WALK)
		return not mother.is_strolling() and not carer.is_strolling()


## 一階一階下：他先踩下去，扶著她兩隻腳都踩到那一階，他的後腳再跟。最後一步踩到屋頂。
func _down_the_stairs(stairs: Vector2) -> Array[Callable]:
	var steps: Array[Callable] = [_do(_find_feet)]
	for i in TREADS + 1:
		steps.append(_step_down.bind(stairs, i))
		steps.append(_wait(TREAD_REST))
	steps.append(_do(_free_feet))
	return steps


func _find_feet() -> void:
	for npc: NpcActor in [carer, mother]:
		var feet := PackedVector2Array()
		for bone: StringName in [&"foot_front", &"foot_back"]:
			feet.append(Vector2(npc.joint(bone).x, npc.global_position.y))
		_feet[npc] = feet
		_feet_middle[npc] = npc.global_position.x - (feet[0].x + feet[1].x) * 0.5


func _step_down(stairs: Vector2, tread: int) -> bool:
	var wide := (stairs.y - stairs.x) / TREADS
	var top := _floor_at(stairs.x)
	var tall := (_floor_at(stairs.y) - top) / TREADS
	var landing := Vector2(stairs.x + wide * tread, top + tall * minf(tread + 0.5, TREADS))
	var done := true
	for npc: NpcActor in [mother, carer]:
		var feet: PackedVector2Array = _feet[npc]
		if _time <= 0.02:
			_feet_from[npc] = feet.duplicate()
			_feet_lead[npc] = 0 if feet[0].x > feet[1].x else 1
		var lead: int = _feet_lead[npc]
		var from: PackedVector2Array = _feet_from[npc]
		var shown := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
		for i in 2:
			var trails := i != lead
			var u := clampf((_time - STEP_AT[npc == mother][int(trails)]) / STEP_TIME, 0.0, 1.0)
			var to := landing + Vector2((HER_FOOT if npc == mother else HIS_FOOT) - (FEET_APART if trails else 0.0), 0.0)
			var landed := feet[i] == to
			# 先抬起來、往前過了階緣才往下踩
			feet[i] = Vector2(lerpf(from[i].x, to.x, smoothstep(0.05, 0.75, u)), lerpf(from[i].y, to.y, smoothstep(0.35, 1.0, u))) if u < 1.0 else to
			shown[i] = feet[i] - Vector2(0.0, STEP_LIFT * pow(sin(PI * u), 2.0))
			if u >= 1.0 and not landed:
				Sfx.play(&"step_metal", STEP_DB, 0.08)
			done = done and u >= 1.0
		_feet[npc] = feet
		npc.global_position = (feet[0] + feet[1]) * 0.5 + Vector2(_feet_middle[npc], 0.0)
		if npc == carer:
			npc.global_position.x = minf(npc.global_position.x, mother.global_position.x - KEEPS_BACK)
		npc.plant_feet(shown)
	return done


func _free_feet() -> void:
	for npc: NpcActor in [carer, mother]:
		npc.plant_feet()
	_feet.clear()


## 讓一隻手跟著 at 算出來的點（世界座標）；還搆不到時先伸著等。
func _hold(npc: NpcActor, hand: String, at: Callable, angle: float, shape := "", palm := PALM, take := REGRIP) -> void:
	_holds["%s:%s" % [npc.name, hand]] = {"npc": npc, "hand": hand, "at": at, "angle": angle, "shape": shape, "palm": palm, "take": take, "since": 0.0}


func _keep_holds(delta: float) -> void:
	for hold: Dictionary in _holds.values():
		var npc: NpcActor = hold["npc"]
		hold["since"] += delta
		if npc.is_turning():
			continue  # 手的目標照新的方向算，等轉過去
		var to := npc.within_reach(StringName(hold["hand"]), (hold["at"] as Callable).call() - npc.global_position, hold["palm"])
		npc.reach({"hand": hold["hand"], "space": "actor", "to": [to.x, to.y], "angle": hold["angle"], "grip": true, "shape": hold["shape"], "open_early": true,
				"time": maxf(0.0, float(hold["take"]) - float(hold["since"]))})


func _let_go(npc: NpcActor, hand: String) -> void:
	if _holds.erase("%s:%s" % [npc.name, hand]):
		npc.reach({"hand": hand, "release": true, "time": REGRIP})


func _let_go_all() -> void:
	for hold: Dictionary in _holds.values():
		_let_go(hold["npc"], hold["hand"])


func _finish() -> void:
	_holds.clear()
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
