class_name LampSearch
extends Node2D
## 把燈移過去（NE-586）：當舖跳電，玩家提著一盞電池燈換地方掛，靠光的角度找出看不見的痕跡。
## 內容（鉤子、標籤、櫃台、地板、句子）寫在 data/lamp_search/ 的資料檔，由 LevelData.lamp_search 指定。
## 痕跡只看燈和它的相對位置：在旁邊、差不多高才浮得出來（raking）；提在手上會晃，只看得到一點，掛好才算數。
## 沒有失敗。燈最後掛在哪裡寫成旗標，之後回來、讀檔與第六章都照那個位置亮著。

## 只有這一章能找；其他章節（第六章）只看得到燈留在哪裡。
const CHAPTER := &"ch5_paymaster"
const LAMP := &"ch5_lamp_hook"
const TAKEN := &"ch5_lamp_taken"
const DONE := &"ch5_shop_searched"
const LABELS := &"ch5_pawnshop_labels_matched"
const LEDGER := &"ch5_fee_ledger_compared"
const LAMP_ART := "res://data/environment/scene_props/lamps/lamps__cage_worklight.tres"
const BLACKOUT := "res://data/lighting/pawnshop_blackout.tres"
const LIGHT_RADIUS := 190.0
const LIGHT_ENERGY := 1.25
## 手邊多遠拿得到燈、掛得上去；站多近才看得到近看的那一張。
const REACH := 24.0
const LOOK := 96.0
## 提著的時候燈會晃：痕跡最多浮出這麼多，要掛好才看得清楚。
const HELD_RELIEF := 0.26
const CLEAR := 0.6
const FIND_SECONDS := 1.1
const PAGE := "page"
const VIEW_SIDE := 52.0
const VIEW_SWAP := 12.0
const VIEW_LIFT := 34.0
## 紙要讓開的高度：從腳底到頭髮上面一點。
const HEAD_ROOM := 64.0
## 近看的那一張離畫面邊緣至少幾個畫面像素；上面讓出血量，下面讓出對話。
const VIEW_SAFE := Rect2(8, 46, 624, 214)
## 提燈的手：從肩膀往前下方伸，手臂留一點彎。
const CARRY_REACH := Vector2(0.55, 0.835)
const CARRY_BEND := 0.93
const MOVE_SECONDS := 0.28

var player: Player
var hook := ""
var held := false
var active := false

var _spec: Dictionary = {}
var _playable := true
var _said := {}
var _lamp: Node2D
var _light: PointLight2D
var _view: LampView
var _view_id := ""
var _view_left := false
var _relief := {}
var _gleam := 0.0
var _floor := 0.0
var _marks: Node2D
var _seen := 0.0
var _busy := false
## 櫃台那一段推開了，正在看總帳那一頁。
var _page_open := false
var _swing := 0.0
var _swing_speed := 0.0
var _last_x := 0.0
var _move: Tween
var _drawn := -1.0


static func read(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not parsed is Dictionary:
		push_error("[LampSearch] %s：找不到或不是物件" % path)
		return {}
	for key: String in ["columns", "start", "hooks", "views", "page", "rim", "path", "scenes", "writes", "prompts"]:
		if not (parsed as Dictionary).has(key):
			push_error("[LampSearch] %s：缺少 %s" % [path, key])
			return {}
	if not (parsed["hooks"] as Dictionary).has(parsed["start"]):
		push_error("[LampSearch] %s：start「%s」不在 hooks 裡" % [path, parsed["start"]])
		return {}
	return parsed


## 資料檔會寫的旗標（連續性檢查用）。
static func flags(path: String) -> PackedStringArray:
	var spec := read(path)
	var names := PackedStringArray()
	if spec.is_empty():
		return names
	for view: Dictionary in (spec["views"] as Dictionary).values():
		if view.has("found"):
			names.append(str(view["found"]))
	for list: Array in (spec["writes"] as Dictionary).values():
		names.append_array(PackedStringArray(list))
	return names


## 資料檔會播的場景（連續性檢查用）。
static func scene_ids(path: String) -> PackedStringArray:
	var spec := read(path)
	var ids := PackedStringArray()
	if spec.is_empty():
		return ids
	for id: Variant in (spec["scenes"] as Dictionary).values():
		ids.append(str(id))
	for view: Dictionary in (spec["views"] as Dictionary).values():
		if view.has("scene"):
			ids.append(str(view["scene"]))
	return ids


## 光從旁邊、差不多同樣高度照過來才有 1；正對著、太遠或高低差太多都是 0。
static func raking(light: Vector2, target: Vector2) -> float:
	var dx := absf(light.x - target.x)
	var side := smoothstep(14.0, 24.0, dx) * (1.0 - smoothstep(60.0, 84.0, dx))
	return side * (1.0 - smoothstep(8.0, 15.0, absf(light.y - target.y)))


func configure(path: String, p_player: Player, p_playable: bool) -> bool:
	_spec = read(path)
	_playable = p_playable
	player = p_player
	return not _spec.is_empty()


func _ready() -> void:
	process_physics_priority = 60   # 排在玩家的骨架之後：手放到燈的提把上
	z_as_relative = false
	z_index = WorldLayers.PROPS + 1
	_marks = Node2D.new()
	_marks.z_as_relative = false
	_marks.z_index = WorldLayers.TERRAIN + 2
	_marks.material = CanvasItemMaterial.new()
	(_marks.material as CanvasItemMaterial).light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	hook = str(GameState.get_flag(LAMP))
	if not (_spec["hooks"] as Dictionary).has(hook):
		hook = str(_spec["start"])
	active = _playable and not GameState.has_flag(DONE)
	_build_lamp()
	_view = LampView.new()
	add_child(_view)
	PromptLayout.add_obstacle(_view, _view_rect, true)  # 提示、氣泡與任務卡都不蓋住正在看的紙
	if active:
		_cut_power()
		for box: Array in _spec.get("keep_clear", []):
			var sign := Node2D.new()
			add_child(sign)
			PromptLayout.add_obstacle(sign, func() -> Rect2: return Rect2(box[0], box[1], box[2], box[3]), true)
		for id: String in _spec["hooks"]:
			_add_spot(_hook_at(id), _hook_ready.bind(id), _use_hook.bind(id), _hook_prompt.bind(id))
		var rim: Dictionary = _spec["rim"]
		_add_spot(Vector2((float(rim["worn"][0]) + float(rim["worn"][1])) * 0.5, float(rim["y"])), _can_push, _push, _prompt_text.bind("push"))
	queue_redraw()


func light_at() -> Vector2:
	return _light.global_position


func relief_of(id: String) -> float:
	return float(_relief.get(id, 0.0))


func gleam() -> float:
	return _gleam


func path_shown() -> float:
	return _floor


func _hook_at(id: String) -> Vector2:
	var at: Array = _spec["hooks"][id]["at"]
	return Vector2(at[0], at[1])


func _build_lamp() -> void:
	var art := load(LAMP_ART) as PropData
	_lamp = Node2D.new()
	_lamp.z_as_relative = false
	add_child(_lamp)
	var top := Vector2(-art.size.x * 0.5, 0.0)
	for path: String in [art.texture, art.glow_path()]:
		var sprite := Sprite2D.new()
		sprite.texture = LitTextures.load_texture(path, Vector2i(art.size) * PropData.TEXTURE_SCALE) if path == art.texture else RigLibrary.optional_texture(path)
		if sprite.texture == null:
			sprite.free()
			continue
		sprite.centered = false
		sprite.scale = art.size / sprite.texture.get_size()
		sprite.position = top
		if path != art.texture:
			sprite.material = LightKit.additive_emissive_material()
			sprite.modulate = Color(1, 1, 1, 0.55)
		_lamp.add_child(sprite)
	_light = LightKit.create_point_light(Color(1.0, 0.83, 0.56), LIGHT_RADIUS, LIGHT_ENERGY, true)
	_light.position = Vector2(0.0, art.light_offset.y)
	_lamp.add_child(_light)
	_seat()


## 掛好的位置：燈泡對準資料裡的 at。
func _seat() -> void:
	_lamp.z_index = WorldLayers.PROPS + 2
	_lamp.rotation = 0.0
	_lamp.global_position = _hook_at(hook) - _light.position


func _cut_power() -> void:
	var grid := PowerGrid.of(self)
	if grid == null:
		return
	var columns: Array = _spec["columns"]
	grid.register_zone(&"lamp_search", int(columns[0]), int(columns[1]), load(BLACKOUT) as LightingProfile)
	grid.set_zone_powered(&"lamp_search", false)


func _add_spot(at: Vector2, ready: Callable, use: Callable, text: Callable) -> void:
	var spot := Spot.new()
	spot.position = Vector2(at.x, 320.0)
	spot.is_ready = func() -> bool: return _can_act() and absf(player.global_position.x - at.x) <= REACH and absf(player.global_position.y - 320.0) <= 24.0 and bool(ready.call())
	spot.use = use
	spot.text = text
	spot.height = clampf(320.0 - at.y + 22.0, 62.0, 96.0)
	add_child(spot)


## 燈還在手和鉤子之間移動時不能按，也不出提示。
func _can_act() -> bool:
	return not _busy and (_move == null or not _move.is_running()) and is_instance_valid(player) and not player.is_dead() and not Story.is_cinematic_active()


func _hook_ready(id: String) -> bool:
	return held or id == hook


func _hook_prompt(id: String) -> String:
	return _prompt_text("take" if not held else str(_spec["hooks"][id]["style"]))


func _prompt_text(key: String) -> String:
	var texts: Dictionary = _spec["prompts"][key]
	return str(texts.get(Story.language, texts["zh"]))


func _use_hook(id: String) -> void:
	if held:
		hang(id)
	else:
		take()


func take() -> void:
	held = true
	if not GameState.has_flag(TAKEN):
		GameState.set_flag(TAKEN)
	_swing_speed = 2.0
	_last_x = player.global_position.x
	player.set_noncombat_room(true)
	_lamp.z_index = WorldLayers.ABOVE_CHARACTERS
	_glide(func() -> Vector2: return _hand_goal())
	Sfx.play(&"switch", -14.0)


func hang(id: String) -> void:
	hook = id
	held = false
	_seen = 0.0
	player.set_noncombat_room(false)
	GameState.set_flag(LAMP, id)
	var goal := _hook_at(id) - _light.position
	_glide(func() -> Vector2: return goal)
	_move.tween_callback(_seat)
	Sfx.play(&"latch_bolt" if _spec["hooks"][id]["style"] == "hook" else &"drawer_pull", -14.0)
	GameState.request_story_save()


func _glide(goal: Callable) -> void:
	if _move != null:
		_move.kill()
	var from := _lamp.global_position
	_move = create_tween()
	_move.tween_method(func(t: float) -> void: _lamp.global_position = from.lerp(goal.call(), t), 0.0, 1.0, MOVE_SECONDS).set_trans(Tween.TRANS_SINE)


## 燈的提把就在手裡：先把手擺到肩膀前下方，燈再跟著手，兩邊不會分開。
func _hand_goal() -> Vector2:
	var rig: CharacterRig = (player._visual as PlayerVisual).rig
	if rig == null or not rig.has_bone(&"arm_front_upper"):
		return player.global_position + Vector2(player.facing * 9.0, -31.0)
	var reach := (rig.rest(&"arm_front_lower").length() + rig.rest(&"hand_front").length()) * rig.body_scale() * CARRY_BEND
	var goal := rig.bone(&"arm_front_upper").global_position + Vector2(CARRY_REACH.x * player.facing, CARRY_REACH.y) * reach
	rig.place_hand(&"front", goal, 0.0 if player.facing > 0 else PI)
	var palm := rig.hand_contact_global(&"front")
	return palm if palm.is_finite() else goal


func _physics_process(delta: float) -> void:
	if held:
		if not is_instance_valid(player) or player.is_dead():
			held = false
			_seat()
		else:
			_carry(delta)
	_measure()
	if active:
		_look(delta)
	_update_view(delta)
	var total := _gleam + _floor
	if absf(total - _drawn) > 0.01:
		_drawn = total
		_marks.queue_redraw()


func _carry(delta: float) -> void:
	var speed := (player.global_position.x - _last_x) / maxf(delta, 0.001)
	_last_x = player.global_position.x
	_swing_speed += (-_swing * 46.0 - _swing_speed * 3.2 - (speed + _swing * 60.0) * 0.012) * delta
	_swing = clampf(_swing + _swing_speed * delta, -0.35, 0.35)
	var palm := _hand_goal()
	if _move == null or not _move.is_running():
		_lamp.global_position = palm
	_lamp.rotation = _swing


func _measure() -> void:
	var light := light_at()
	var limit := HELD_RELIEF if held else 1.0
	for id: String in _spec["views"]:
		var at: Array = _spec["views"][id]["at"]
		# 提著的燈上下晃，不計較高度：站在標籤旁邊就看得到淡淡的筆痕。
		_relief[id] = minf(limit, raking(Vector2(light.x, at[1]) if held else light, Vector2(at[0], at[1])))
	var rim: Dictionary = _spec["rim"]
	var reach := absf(light.x - (float(rim["worn"][0]) + float(rim["worn"][1])) * 0.5)
	_gleam = minf(limit, (1.0 - smoothstep(9.0, 16.0, absf(light.y - float(rim["y"])))) * (1.0 - smoothstep(86.0, 120.0, reach)))
	_floor = minf(limit, 1.0 - smoothstep(26.0, 36.0, float(_spec["path"]["y"]) - light.y))


## 找到了什麼：燈掛好、人在旁邊、看清楚一秒多，才算看見。
func _look(delta: float) -> void:
	if not _can_act() or not GameState.has_flag(TAKEN):
		if not _busy and not GameState.has_flag(TAKEN):
			_say("dark")
		return
	var target := _best_unread()
	if held:
		if target != "" and relief_of(target) >= HELD_RELIEF * 0.95:
			_say("sways")
		return
	if target != "" and relief_of(target) >= CLEAR:
		_seen += delta
		if _seen >= FIND_SECONDS:
			_seen = 0.0
			_find(target)
		return
	_seen = 0.0
	if GameState.has_flag(LEDGER) and _floor >= CLEAR and _on_path():
		_say("path")


func _on_path() -> bool:
	var path: Dictionary = _spec["path"]
	return player.global_position.x <= float(path["from"]) + 10.0 and player.global_position.x >= float(path["to"]) - 10.0 and absf(light_at().x - player.global_position.x) < 130.0


func _best_unread(near_only := true) -> String:
	var best := ""
	if GameState.has_flag(LABELS):
		return best
	for id: String in _spec["views"]:
		var view: Dictionary = _spec["views"][id]
		if not view.has("found") or GameState.has_flag(StringName(str(view["found"]))) or (near_only and not _near(id)):
			continue
		if best == "" or relief_of(id) > relief_of(best):
			best = id
	return best


func _near(id: String) -> bool:
	return is_instance_valid(player) and absf(player.global_position.x - float(_spec["views"][id]["at"][0])) <= LOOK


func _say(key: String) -> void:
	if not _said.has(key):
		_said[key] = true
		Story.play(StringName(str(_spec["scenes"][key])))


## 寫下結果並立刻存檔；街道的門看兩件事都做完了沒（衍生旗標）。
func _record(names: Array) -> void:
	for name: Variant in names:
		GameState.set_flag(StringName(str(name)))
	Story.outcomes.refresh_derived()
	GameState.request_story_save()


func _find(id: String) -> void:
	_busy = true
	var view: Dictionary = _spec["views"][id]
	await Story.play_and_wait(StringName(str(view["scene"])), false)
	if not is_inside_tree():
		return
	_record([view["found"]])
	if _best_unread(false) == "":
		await Story.play_and_wait(StringName(str(_spec["scenes"]["both"])), false)
		if not is_inside_tree():
			return
		_record(_spec["writes"]["labels"])
	_busy = false


## 燈要放好：推開銅邊得兩隻手。
func _can_push() -> bool:
	return not held and _gleam >= CLEAR and not GameState.has_flag(LEDGER)


func _push() -> void:
	_busy = true
	Sfx.play(&"drawer_pull", -6.0)
	await get_tree().create_timer(0.35).timeout
	_page_open = true
	while _view_id != PAGE or _view.shown < 1.0:   # 說話時關卡是停住的，帳頁要先攤開
		await get_tree().physics_frame
		if not is_inside_tree():
			return
	await Story.play_and_wait(StringName(str(_spec["scenes"]["opened"])), false)
	if not is_inside_tree():
		return
	_page_open = false
	_record(_spec["writes"]["ledger"])
	_busy = false


func _update_view(delta: float) -> void:
	var best := ""
	var score := 0.0
	for id: String in _spec["views"]:
		var at: Array = _spec["views"][id]["at"]
		var lit := clampf(1.0 - light_at().distance_to(Vector2(at[0], at[1])) / 92.0, 0.0, 1.0)
		var value := lit + relief_of(id) * 1.5
		if active and lit > 0.02 and _near(id) and value > score:
			best = id
			score = value
	if _page_open:
		best = PAGE
	# 燈換到另一側掛好，紙也換邊，才不會蓋住燈。
	# 提著走過去也一樣換邊，不蓋住人；在正前方來回晃時不換。
	var past := 0.0 if best == "" else light_at().x - float(_paper(best)["at"][0])
	var left := past > 0.0
	if best != _view_id or (best != "" and left != _view_left and (not held or absf(past) > VIEW_SWAP)):
		_view.shown = move_toward(_view.shown, 0.0, delta * 6.0)
		if _view.shown <= 0.0:
			_view_id = best
			if best != "":
				_view_left = left
				_open_view(best)
	elif best != "":
		_view.shown = move_toward(_view.shown, 1.0, delta * 5.0)
	if _view_id == "":
		return
	var tag := Vector2(_paper(_view_id)["at"][0], _paper(_view_id)["at"][1])
	_place_view(tag)
	var offset := light_at() - tag
	_view.relief = relief_of(_view_id)
	_view.light = clampf(1.18 - offset.length() / 170.0, 0.35, 1.0)
	_view.side = clampf(offset.x / 12.0, -1.0, 1.0)
	_view.queue_redraw()


## 正在看的那一張：架上的標籤、柱子，或櫃台裡的總帳。
func _paper(id: String) -> Dictionary:
	return _spec["page"] if id == PAGE else _spec["views"][id]


func _open_view(id: String) -> void:
	var spec := _paper(id)
	var texts: Dictionary = spec["text"]
	_view.kind = str(spec["kind"])
	_view.number = str(spec.get("number", ""))
	_view.lines = PackedStringArray(texts.get(Story.language, texts["zh"]))


## 放在燈的另一側，不蓋住燈；鏡頭跟著人走，紙一直留在畫面裡。
func _place_view(tag: Vector2) -> void:
	var unit := WorldText.fit(_view)
	var screen := get_viewport().get_canvas_transform()
	var half := _view.size() * 0.5
	var lift := float(_paper(_view_id).get("lift", VIEW_LIFT))
	var at := screen * (tag + Vector2(VIEW_SIDE * (-1.0 if _view_left else 1.0), -lift))
	at = at.clamp(VIEW_SAFE.position + half, VIEW_SAFE.end - half)
	# 人靠在畫面邊上時紙沒有地方讓，就抬到頭頂上面。
	if is_instance_valid(player):
		var head := screen * (player.global_position + Vector2(0.0, -HEAD_ROOM))
		if absf(head.x - at.x) < half.x + 14.0 and at.y - half.y < (screen * player.global_position).y:
			at.y = maxf(minf(at.y, head.y - half.y), VIEW_SAFE.position.y + half.y)
	_view.global_position = screen.affine_inverse() * at
	_view.tag_from = (tag - _view.global_position) / unit


func _view_rect() -> Rect2:
	if _view.shown <= 0.1:
		return Rect2()
	var size := _view.size() * _view.global_scale
	return Rect2(_view.global_position - size * 0.5, size)


func _draw() -> void:
	for id: String in _spec["hooks"]:
		if _spec["hooks"][id]["style"] == "hook":
			_draw_hook(_hook_at(id) - _light.position)
	for id: String in _spec["views"]:
		if _spec["views"][id]["kind"] != "post":
			_draw_tag(Vector2(_spec["views"][id]["at"][0], _spec["views"][id]["at"][1]))
	_draw_rim()


## 鎖在牆上的鐵掛鉤：切角的鐵片、上下兩顆螺絲，鉤從鐵片往前彎上來；燈的提把落在鉤的最低點。
func _draw_hook(top: Vector2) -> void:
	var iron := Color("8d8f96")
	var ink := Color("15181d")
	var plate := top + Vector2(-1.7, -6.6)
	var outline := PackedVector2Array([plate + Vector2(-1.5, -4.0), plate + Vector2(1.5, -4.0), plate + Vector2(2.4, -3.1),
		plate + Vector2(2.4, 3.1), plate + Vector2(1.5, 4.0), plate + Vector2(-1.5, 4.0), plate + Vector2(-2.4, 3.1), plate + Vector2(-2.4, -3.1)])
	draw_colored_polygon(outline, iron.darkened(0.42))
	draw_line(outline[0], outline[1], iron.lightened(0.15), 0.6, true)
	draw_line(outline[7], outline[6], iron.darkened(0.1), 0.5, true)
	outline.append(outline[0])
	draw_polyline(outline, ink, 0.5, true)
	for y: float in [-2.7, 2.7]:
		draw_circle(plate + Vector2(0.0, y), 0.75, ink)
		draw_circle(plate + Vector2(0.0, y), 0.5, iron.lightened(0.1))
	var hook := PackedVector2Array([plate + Vector2(0.0, -1.2)])
	for step in 9:
		hook.append(top + Vector2(0.0, -1.0) + Vector2.from_angle(PI - PI * step / 8.0) * 1.7)
	hook.append(top + Vector2(1.9, -2.6))
	draw_polyline(hook, ink, 1.8, true)
	draw_polyline(hook, iron, 1.0, true)


func _draw_tag(at: Vector2) -> void:
	draw_line(at + Vector2(-0.4, -6.0), at + Vector2(0.0, -2.4), LampView.STRING, 0.4, true)
	var sheet := PackedVector2Array([at + Vector2(-1.5, -3.0), at + Vector2(1.5, -3.0), at + Vector2(2.2, -2.1), at + Vector2(2.2, 3.0), at + Vector2(-2.2, 3.0), at + Vector2(-2.2, -2.1)])
	draw_colored_polygon(sheet, LampView.PAPER_COLOR)
	sheet.append(sheet[0])
	draw_polyline(sheet, LampView.PAPER_COLOR.darkened(0.72), 0.45, true)
	draw_circle(at + Vector2(0.0, -2.0), 0.4, LampView.PAPER_COLOR.darkened(0.8))


## 銅邊整排是霧的，只有常被手摸的那一小段會反光。
func _draw_rim() -> void:
	var rim: Dictionary = _spec["rim"]
	var y := float(rim["y"])
	var worn: Array = rim["worn"]
	var dull := Color(0.19, 0.15, 0.11, 0.62)
	draw_line(Vector2(rim["from"], y), Vector2(worn[0], y), dull, 2.6)
	draw_line(Vector2(worn[1], y), Vector2(rim["to"], y), dull, 2.6)


## 燈掛低了才浮出來的磨痕：畫在地板之上、人物之下，不吃跳電後的冷色。
func _draw_marks() -> void:
	if _gleam > 0.02:
		_draw_gleam()
	if _floor > 0.02:
		_draw_path()


## 摸亮的銅邊：一小片柔邊的反光，中間最亮，兩頭淡掉。
func _draw_gleam() -> void:
	var worn: Array = _spec["rim"]["worn"]
	var center := Vector2((float(worn[0]) + float(worn[1])) * 0.5, float(_spec["rim"]["y"]) - 0.4)
	var half := (float(worn[1]) - float(worn[0])) * 0.5
	for layer: Array in [[Vector2(half + 4.0, 1.9), Color(0.95, 0.62, 0.28), 0.6], [Vector2(half, 1.1), Color(1.0, 0.93, 0.74), 0.95]]:
		var size: Vector2 = layer[0]
		var core := Color(layer[1], float(layer[2]) * _gleam)
		var fade := Color(core, 0.0)
		for i in 24:
			var a := center + Vector2.from_angle(TAU * i / 24.0) * size
			var b := center + Vector2.from_angle(TAU * (i + 1) / 24.0) * size
			_marks.draw_primitive(PackedVector2Array([center, a, b]), PackedColorArray([core, fade, fade]), PackedVector2Array())


## 走得發白的路：漆磨掉的一長條，加上很多道短擦痕，中間密、兩頭散。
func _draw_path() -> void:
	var path: Dictionary = _spec["path"]
	var from := float(path["from"])
	var to := float(path["to"])
	var y := float(path["y"])
	var light := light_at().x
	for i in 31:
		var x0 := lerpf(from, to, i / 31.0)
		var x1 := lerpf(from, to, (i + 1) / 31.0)
		var worn := (1.0 - smoothstep(70.0, 170.0, absf((x0 + x1) * 0.5 - light))) * smoothstep(0.0, 0.18, (i + 0.5) / 31.0) * smoothstep(0.0, 0.18, 1.0 - (i + 0.5) / 31.0)
		_marks.draw_line(Vector2(x0, y + 1.0), Vector2(x1, y + 1.0), Color(0.86, 0.7, 0.5, _floor * worn * 0.8), 1.8)
	for i in 46:
		var along := fposmod(i * 0.618, 1.0)
		var x := lerpf(from, to, along)
		var near := 1.0 - smoothstep(70.0, 170.0, absf(x - light))
		if near <= 0.0:
			continue
		var length := 5.0 + fposmod(i * 3.7, 7.0)
		var depth := 0.3 + fposmod(i * 1.3, 2.3)
		_marks.draw_line(Vector2(x - length * 0.5, y + depth), Vector2(x + length * 0.5, y + depth + 0.2), Color(0.8, 0.7, 0.56, _floor * near * (0.75 - depth * 0.22)), 0.8, true)


func _exit_tree() -> void:
	if held and is_instance_valid(player):
		player.set_noncombat_room(false)


## 一個可以按互動鍵的位置（鉤子、櫃台磨亮的那一段）：提示與選最近目標走共用的流程。
class Spot extends Node2D:
	var is_ready: Callable
	var use: Callable
	var text: Callable
	var height := 60.0
	var _prompt: WorldPrompt

	func _ready() -> void:
		_prompt = WorldPrompt.new()
		_prompt.offset = Vector2(0.0, -height)
		_prompt.reach_check = interaction_available
		_prompt.interaction_owner = self
		_prompt.text = text.call()
		add_child(_prompt)
		Story.framing.register_target(self)

	## 鏡頭不為鉤子靠近：整個房間的光要看得到。
	func preview_available() -> bool:
		return false

	func interaction_available() -> bool:
		return bool(is_ready.call())

	func _physics_process(_delta: float) -> void:
		var now: String = text.call()
		if _prompt.text != now and interaction_available():   # 正在淡出的提示不換字
			_prompt.text = now
		if get_tree().paused or GameplayLock.is_locked():
			return
		if Input.is_action_just_pressed(&"interact") and interaction_available() and Story.framing.is_interaction_target(self):
			use.call()
