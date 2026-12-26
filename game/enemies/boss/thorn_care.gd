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
const KEYS := ["mother", "carer", "door", "jamb", "inside", "beside", "watch", "stairs", "floor", "seat"]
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
## 扶著走：他慢半步走在她旁邊，兩人之間看得到空隙；一手貼著她的背，一手從下面托著她的前臂。手的位置都從她腳下算（x 正＝往前）。
const BESIDE := 17.0
const ON_BACK := Vector2(-8.0, -37.0)
const UNDER_ARM := Vector2(-4.0, -32.5)
const FOREARM := Vector2(8.0, -30.0)
## 他面對她伸手：掌心離自己多遠、多高；牽著她下樓、倒退著走時離她多遠。
const OFFER := Vector2(19.0, -28.0)
const OFFER_STAND := Vector2(14.0, -32.0)
const AHEAD := 27.0
const LEAD_ARM := 16.0
const LEAD_UP := Vector2(-31.0, -35.0)  ## 牽著的手離她、離他的地面各多高，取中間
## 扶手在踏板上方多高；她的手在自己前面多遠扶著它。
const RAIL := 26.0
const RAIL_AHEAD := 5.0
const PALM := 5.0  ## 掌心比手腕多伸出去多遠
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
var _lip: Sprite2D  ## 底環的前緣，在她的鞋前面
var _open_door: PropNode
var _leaf_open := 0.0
var _sunk := 0.0
var _sinking := false
var _todo: Array[Callable] = []
var _time := 0.0
var _risen := 0.0  ## 她站起來多少
var _started := false
var _holds := {}  ## 正扶著、牽著的手：「人:手」→ 每一格去哪裡
var _sill := {}  ## 每個人現在踩高了多少
var _entering: NpcActor  ## 正要進門（或剛要出門）的人
var _walled: NpcActor  ## 正被牆擋著的人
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
	npc.configure(data.duplicate(), Vector2i(at / 16.0))  # 自己的一份：站起來以後，停下腳步不再坐回去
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
	if _walled != null:
		_clip(_walled)
	for npc: NpcActor in [mother, carer]:
		if npc != null and (npc.is_strolling() or _sill.has(npc)):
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
	var inside := _entering == npc and (absf(npc.global_position.x - float(_spec["door"])) < SILL_NEAR or npc == _walled)
	_sill[npc] = move_toward(float(_sill[npc]), SILL if inside else 0.0, delta * SILL_SPEED)
	return smoothstep(0.0, SILL, float(_sill[npc])) * SILL


func _cut_steps() -> Array[Callable]:
	var stairs := Vector2(float(_spec["stairs"][0]), float(_spec["stairs"][1]))
	var door := float(_spec["door"])
	return [
		_open_up, _come_out, _walk_to(carer, float(_spec["beside"]), WALK),
		_do(func() -> void:
			_face(carer, 1)
			_sinking = true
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
		_do(_let_go_all), _wait(0.3),
		_come_alongside, _wait(0.4),
		_walk_beside.bind(stairs.x - 6.0), _wait(0.3),
		# 台邊：她扶著欄杆等，他先踩下去，轉過來伸手；她搭上來，兩人一階一階下去，再到門邊
		_do(_let_go_all),
		_do(func() -> void: _hold(mother, "back", _on_rail, 0.9)), _wait(0.4),
		_walk_to(carer, stairs.x - 6.0 + AHEAD, SLOW_WALK * 1.4),
		_do(_face.bind(carer, -1)), _wait(0.5),
		_do(func() -> void: _hold(carer, "front", _palm_ahead, PI + 0.1)), _wait(0.6),
		_do(func() -> void: _hold(mother, "front", func() -> Vector2: return carer.palm(&"front"), 0.1)), _wait(0.7),
		_lead_to(door),
		_do(_let_go_all), _wait(0.3),
		_go_in(mother), _wait(0.2),
		_to_door(carer), _go_in(carer),
		_shut_door,
		_do(_finish),
	]


func _refused_steps() -> Array[Callable]:
	return [
		_open_up, _come_out, _walk_to(carer, float(_spec["watch"]), WALK), _wait(1.6),
		_say(LEAVE_BE), _wait(0.6),
		_to_door(carer), _go_in(carer), _do(_finish),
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
		_behind_wall(carer)
		_entering = carer
		_sill[carer] = SILL
		carer.stroll_to(float(_spec["door"]) - SILL_NEAR, WALK)
	if carer.is_strolling():
		return false
	_behind_wall(null)
	_entering = null
	return true


## 走到門洞中間，踩上門檻。
func _to_door(npc: NpcActor) -> Callable:
	return func() -> bool:
		if _time <= 0.02:
			_entering = npc
			_sill.get_or_add(npc, 0.0)
			npc.stroll_to(float(_spec["door"]), SLOW_WALK * 1.4)
		return not npc.is_strolling()


## 站在門洞中間以後往裡走，被牆擋住就看不見了。
func _go_in(npc: NpcActor) -> Callable:
	return func() -> bool:
		if _time <= 0.02:
			_behind_wall(npc)
			npc.stroll_to(float(_spec["inside"]), SLOW_WALK * 1.4)
		if npc.is_strolling():
			return false
		npc.hide()
		_behind_wall(null)
		return true


## 門洞右邊是牆：走進去的人過了門框就看不見。
func _behind_wall(npc: NpcActor) -> void:
	if _walled != null:
		_walled.draw.disconnect(_clip)
		RenderingServer.canvas_item_set_clip(_walled.get_canvas_item(), false)
		RenderingServer.canvas_item_set_custom_rect(_walled.get_canvas_item(), false)
	_walled = npc
	if npc != null:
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


## 她轉身，他走到她旁邊慢半步：一手貼著她的背，一手托著她的前臂。
func _come_alongside() -> bool:
	if _time <= 0.02:
		_face(mother, 1)
	var spot := mother.global_position.x - BESIDE
	if absf(carer.global_position.x - spot) > 0.5 and not carer.is_strolling():
		carer.stroll_to(spot, SLOW_WALK * 1.4)
	if carer.is_strolling() or _time < 0.6:
		return false
	_hold(mother, "front", func() -> Vector2: return mother.global_position + FOREARM, 0.3)
	_hold(carer, "front", func() -> Vector2: return mother.global_position + UNDER_ARM, 0.0)
	_hold(carer, "back", func() -> Vector2: return mother.global_position + ON_BACK, -1.15, "flat")
	return true


## 兩人一起走，中間一直隔著同樣的距離。
func _walk_beside(x: float) -> bool:
	if _time <= 0.02:
		mother.stroll_to(x, SLOW_WALK)
		carer.stroll_to(x - BESIDE, SLOW_WALK)
	return not mother.is_strolling() and not carer.is_strolling()


## 牽著她倒退著走，停在門的另一邊。
func _lead_to(door: float) -> Callable:
	return func() -> bool:
		if _time <= 0.02:
			_entering = mother
			_sill[mother] = 0.0
			mother.stroll_to(door, SLOW_WALK)
			carer.stroll_to(door + AHEAD, SLOW_WALK, true)
		if mother.global_position.x > float(_spec["stairs"][1]) - RAIL_AHEAD:
			_let_go(mother, "back")
		return not mother.is_strolling() and not carer.is_strolling()


## 他站得比她低時手抬高一點，停在兩個人之間。
func _palm_ahead() -> Vector2:
	return Vector2(carer.global_position.x - LEAD_ARM, (mother.global_position.y + LEAD_UP.x + carer.global_position.y + LEAD_UP.y) * 0.5)


## 樓梯的扶手跟著樓梯往下斜；過了樓梯就放手。
func _on_rail() -> Vector2:
	var x := mother.global_position.x + RAIL_AHEAD
	return Vector2(x, _floor_at(x) - RAIL)


## 讓一隻手跟著 at 算出來的點（世界座標）；還搆不到時先伸著等。
func _hold(npc: NpcActor, hand: String, at: Callable, angle: float, shape := "") -> void:
	_holds["%s:%s" % [npc.name, hand]] = {"npc": npc, "hand": hand, "at": at, "angle": angle, "shape": shape, "since": 0.0}


func _keep_holds(delta: float) -> void:
	for hold: Dictionary in _holds.values():
		var npc: NpcActor = hold["npc"]
		hold["since"] += delta
		var to := npc.within_reach(StringName(hold["hand"]), (hold["at"] as Callable).call() - npc.global_position, PALM)
		npc.reach({"hand": hold["hand"], "space": "actor", "to": [to.x, to.y], "angle": hold["angle"], "grip": true, "shape": hold["shape"], "open_early": true,
				"time": maxf(0.0, REGRIP - float(hold["since"]))})


func _let_go(npc: NpcActor, hand: String) -> void:
	if _holds.erase("%s:%s" % [npc.name, hand]):
		npc.reach({"hand": hand, "release": true, "time": REGRIP})


func _let_go_all() -> void:
	for hold: Dictionary in _holds.values():
		_let_go(hold["npc"], hold["hand"])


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
