class_name Gate
extends StaticBody2D
## 閘門：擋路。同頻道的開關啟動時打開（滑進天花板），關閉時放下。原點在底邊中點。
## 門閂門（MechanismData.latch_side，NE-430）：站在門閂那一側按互動鍵拉開，之後一直開著（回頭的捷徑）；另一側只看到一句提示。
## 外觀（BG-84）：捲門有兩側導軌、上方捲軸箱、門簾（平鋪）與底部橫桿，開時捲進箱子裡；門閂門是厚重的隔艙門板，
## 閂那一側的閂桿穿過門板上的托架、插進門框的插孔座，另一側是平的；開時閂先滑開、門板再連閂一起升起。開關緩入緩出，「減少動態」時直接到位。
## 狀態燈在捲軸箱或門楣上：關著是紅燈，開了是黃燈加一個往上的箭頭。別的系統用 open()、close()、openness() 操作。

## 門開始打開（true）或關上（false）。
signal moved(opening: bool)

const SLIDE_SPEED := 3.0
## 門閂門：離門多近（水平，從門邊算起；垂直，從門底算起）可以拉門閂。
const LATCH_REACH := Vector2(30.0, 48.0)
const LATCH_PROMPT_RANGE := Vector2(64.0, 64.0)
const LATCH_STEEL := Color("8796a6")
const LATCH_DARK := Color("2a3038")
## 捲軸箱與門檻的高度、捲軸箱比門寬出多少、導軌寬（世界像素）；門閂在開門過程的前幾成先滑開。
const HOUSING_H := 10.0
const HOUSING_OVERHANG := 5.0
const SILL_H := 3.0
const RAIL_W := 4.0
const BOLT_PHASE := 0.3
## 門閂的三件：帶把手的閂桿、門板上的托架、門框上的插孔座（世界像素）；閂桿往門板裡滑多遠、桿身中心離圖頂多高。
const LATCH_BAR := Vector2(16.0, 6.0)
const LATCH_PLATE := Vector2(3.0, 8.0)
const LATCH_SLIDE := 5.5
const LATCH_AXIS := 1.2
## 門簾一片的高度（世界像素）：door_openings.py 切出的門簾每片 35 貼圖像素，貼圖每世界像素 10。
const SLAT_PX := 3.5

## 電磁鎖門判斷「有人站在門口」的左右餘裕（像素，含人的半寬）。
const DOORWAY_CLEARANCE := 10.0

var data: MechanismData
var cell := Vector2i.ZERO
var is_open := false

var _size := Vector2(16, 64)
## 0 = 關閉、1 = 完全打開（動畫用）。
var _openness := 0.0
var _shape_node: CollisionShape2D
var _occluder: LightOccluder2D
var _prompt: WorldPrompt
var _time := 0.0
var _power_seen := false
## 捲門板的貼圖（依閘門大小平鋪，開門時高度跟著縮）；讀不到時是 null，改用簡單畫法。
var _art: Sprite2D
var _player_ref := PlayerRef.new()
var _on_latch_side := true
## 生成的外觀零件（DoorLooks.part）：空字典＝舊的平鋪捲門畫法。
var _parts: Dictionary = {}
## 升降與門閂的聲音（DoorLooks.gate_sounds）。
var _sounds: Dictionary = {}
var _curtain: Sprite2D
var _bar: Sprite2D
var _housing: Sprite2D
var _slab: Sprite2D
## 門閂的閂桿、托架、插孔座；圖讀不到的那一件是 null。
var _bolt: Sprite2D
var _bolt_bracket: Sprite2D
var _bolt_keeper: Sprite2D
var _frame: _GateFrame
## 被打到的反應；門開著就關掉，揮刀不會打到空的門洞。
var _struck: StruckLook
## 捲軸箱燈的光（照在門簾上緣），顏色跟著開關狀態。
var _lamp_light: PointLight2D


func configure(p_data: MechanismData, p_cell: Vector2i, tile_size: int) -> void:
	data = p_data
	cell = p_cell
	_size = Vector2(data.size_tiles) * tile_size


func _ready() -> void:
	if data == null:
		push_error("[Gate] 未指定 MechanismData，已移除。")
		queue_free()
		return
	if data.is_retired_arena_gate():
		# 舊的一般遭遇門沒有封路用途：不建立碰撞、遮光或門板，也不加入持久世界。
		is_open = true
		collision_layer = 0
		hide()
		set_process(false)
		return
	LightKit.mark_emissive(self)
	_build_look()
	collision_layer = Layers.WORLD
	collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = _size
	_shape_node = CollisionShape2D.new()
	_shape_node.shape = shape
	_shape_node.position = Vector2(0, -_size.y * 0.5)
	add_child(_shape_node)
	_occluder = LightOccluder2D.new()
	var polygon := OccluderPolygon2D.new()
	polygon.polygon = PackedVector2Array([Vector2(-_size.x * 0.5, -_size.y), Vector2(_size.x * 0.5, -_size.y), Vector2(_size.x * 0.5, 0), Vector2(-_size.x * 0.5, 0)])
	_occluder.occluder = polygon
	LightKit.mark_shadow_occluder(_occluder)
	add_child(_occluder)
	var hint := data.hint_for(Story.language)
	if not hint.is_empty():
		_prompt = WorldPrompt.new()
		_prompt.text = hint
		_prompt.radius = 64.0
		_prompt.offset = Vector2(0, -_size.y - 10.0)
		add_child(_prompt)
	EventBus.mechanism_toggled.connect(_on_channel_toggled)
	if data.is_latch_door():
		if _prompt == null:
			_prompt = WorldPrompt.new()
			_prompt.radius = 64.0
			_prompt.offset = Vector2(0, -_size.y - 10.0)
			add_child(_prompt)
		_prompt.reach_check = _latch_prompt_in_reach
		_prompt.interaction_owner = self
		Story.framing.register_target(self)
	elif _prompt != null and not data.arena_gate:
		_prompt.reach_check = _try_in_reach
	set_physics_process(data.is_latch_door() or _can_be_tried())
	if data.arena_gate:
		# 競技場閘門：重生與重新進場時一定是打開的，不存進世界狀態。
		_set_open(true, true)
	elif data.power_lock:
		pass   # 電磁鎖門跟著電力走（_process），不存進世界狀態
	elif data.open_flag != &"":
		_set_open(GameState.has_flag(data.open_flag), true)
	else:
		add_to_group(WorldState.GROUP)


func _process(delta: float) -> void:
	_time += delta
	if data.power_lock:
		_follow_power()
	var target := 1.0 if is_open else 0.0
	if not is_equal_approx(_openness, target) or not is_open:
		_openness = move_toward(_openness, target, SLIDE_SPEED * delta)
		_place_parts()
		queue_redraw()


## 電磁鎖門（NE-563）：斷電即開（逃生門的常見設計）。進場第一次判斷不出聲，之後每次開關都有門的聲音。
func _follow_power() -> void:
	var unlocked := not PowerGrid.is_powered(self)
	# 復電時有人站在門口：門先不關，等人離開門口再關（不夾人、不把人關進牆裡）。
	if not unlocked and is_open and _power_seen and _player_in_doorway():
		return
	if unlocked != is_open or not _power_seen:
		_set_open(unlocked, not _power_seen)
		_power_seen = true


func _player_in_doorway() -> bool:
	var player := _player_ref.get_player(get_tree())
	if player == null:
		return false
	var feet := player.global_position
	return absf(feet.x - global_position.x) < _size.x * 0.5 + DOORWAY_CLEARANCE and feet.y > global_position.y - _size.y - 1.0 \
			and feet.y < global_position.y + DOORWAY_CLEARANCE


# ---------------------------------------------------------------------------
# 門閂門（NE-430）
# ---------------------------------------------------------------------------

func preview_available() -> bool:
	return false


## 站在門閂那一側、離門夠近、門還關著：按互動鍵就拉得開。
func interaction_available() -> bool:
	if not data.is_latch_door() or is_open:
		return false
	var player := _player_ref.get_player(get_tree())
	if player == null:
		return false
	var at := player.global_position - global_position
	return at.x * data.latch_side > 0.0 and absf(at.x) <= _size.x * 0.5 + LATCH_REACH.x and absf(at.y) <= LATCH_REACH.y


func _latch_prompt_in_reach() -> bool:
	if is_open:
		return false
	var player := _player_ref.get_player(get_tree())
	if player == null:
		return false
	var at := player.global_position - global_position
	return absf(at.x) <= LATCH_PROMPT_RANGE.x and absf(at.y) <= LATCH_PROMPT_RANGE.y


## 由開關、電力或劇情打開的門（BG-165）：有說明的都可以推推看。
func _can_be_tried() -> bool:
	return _prompt != null and not data.arena_gate and not data.is_latch_door()


func _try_in_reach() -> bool:
	return not is_open and _latch_prompt_in_reach()


## 推不動：門簾晃一下、喀一聲，說明輕晃。
func _try_by_hand() -> void:
	var player := _player_ref.get_player(get_tree())
	if is_open or player == null or not Input.is_action_just_pressed(&"interact") or get_tree().paused \
			or not _latch_prompt_in_reach() or Story.framing.interaction_prompt_target() != null:
		return
	var away := Vector2(signf(global_position.x - player.global_position.x), 0.0)
	_struck.react(global_position + Vector2(0.0, -30.0), away)
	Sfx.play(DoorLooks.sound(_sounds, "locked", &"shutter_held"), -7.0, 0.04)
	_prompt.reject()


func _physics_process(_delta: float) -> void:
	if data != null and _can_be_tried():
		_try_by_hand()
		return
	if is_open or data == null or not data.is_latch_door() or _prompt == null:
		set_physics_process(false)
		return
	var player := _player_ref.get_player(get_tree())
	if player == null:
		return
	var latch_side := (player.global_position.x - global_position.x) * data.latch_side > 0.0
	if latch_side != _on_latch_side or _prompt.text.is_empty():
		_on_latch_side = latch_side
		_prompt.text = data.hint_for(Story.language) if latch_side else data.latch_blocked_text_for(Story.language)
		# 門閂那一側是互動提示（被選中才顯示）；另一側只是說明，走近就顯示。
		_prompt.interaction_owner = self if latch_side else null
	if Input.is_action_just_pressed(&"interact") and interaction_available() and Story.framing.is_interaction_target(self):
		open_latch()
	elif Input.is_action_just_pressed(&"interact") and not latch_side and not get_tree().paused and _latch_prompt_in_reach() \
			and Story.framing.interaction_prompt_target() == null:
		# 另一側按互動鍵：拉不開，給一聲拒絕音並讓說明輕晃（NE-432 的同一套回饋）。
		UiCue.fire(&"ui_denied")
		_prompt.reject()


## 拉開門閂：門打開並一直開著。已經開了就不做事；回傳有沒有拉開。
func open_latch() -> bool:
	if not data.is_latch_door() or is_open:
		return false
	_set_open(true, false)
	Sfx.play(DoorLooks.sound(_sounds, "latch", &"switch"), -3.0)
	Fx.burst(global_position + Vector2(data.latch_side * _size.x * 0.5, -_size.y * 0.5), LATCH_STEEL, 6, 70.0, 0.25)
	return true


func _on_channel_toggled(channel: StringName, active: bool) -> void:
	if channel == &"":
		return
	if channel == data.channel:
		# 競技場閘門與一般閘門相反：頻道啟動（遭遇開始）時關上，結束時打開。
		_set_open(not active if data.arena_gate else active, false)


func _set_open(open: bool, silent: bool) -> void:
	if open == is_open:
		return
	is_open = open
	_struck.enabled = not open
	_shape_node.set_deferred(&"disabled", open)
	# 說明講的是「為什麼關著」，打開後就收起。
	if _prompt != null:
		_prompt.enabled = not open
	if _lamp_light != null:
		_lamp_light.color = Palette.NEON_YELLOW if open else Palette.DANGER
		# 電磁鎖門：門楣紅燈是鎖的電，斷電就熄（不換黃燈）。
		_lamp_light.visible = not (open and data.power_lock)
	if silent or Settings.get_reduce_ui_motion():
		_openness = 1.0 if open else 0.0
		_place_parts()
		queue_redraw()
	if not silent:
		Sfx.play(DoorLooks.sound(_sounds, "move", &"gate"), -3.0)
		Feel.play(&"gate_open")
		moved.emit(open)


## 給別的系統用：打開、關上（instant 直接到位、不出聲），與目前開了幾成（0 關、1 全開）。不經過頻道與門閂的規則。
func open(instant := false) -> void:
	_set_open(true, instant)


func close(instant := false) -> void:
	_set_open(false, instant)


func openness() -> float:
	return _openness


## 狀態的形狀記號（自動檢查用）：關著＝紅燈；開了＝黃燈加往上的箭頭；門閂門另有閂那一側的閂桿。
func state_marks() -> Dictionary:
	return {"lamp_red": not is_open, "arrow": is_open, "bolt": data != null and data.is_latch_door() and _openness < BOLT_PHASE,
		"housing": _housing != null or _slab != null}


func _build_look() -> void:
	_build_parts()
	var shaken: Array[Sprite2D] = [_art, _curtain, _bar, _slab, _bolt, _bolt_bracket]
	_struck = StruckLook.attach(self, Rect2(-_size.x * 0.5, -_size.y, _size.x, _size.y), &"metal", null, shaken)
	_struck.solid = true


func _build_parts() -> void:
	var part_id := "bulkhead" if data.is_latch_door() else "shutter"
	_parts = DoorLooks.part(part_id)
	_sounds = DoorLooks.gate_sounds(part_id)
	if _parts.is_empty():
		_art = FixtureArt.attach(self, &"gate_shutter", Vector2(-_size.x * 0.5, -_size.y), _size, true)
		return
	_frame = _GateFrame.new()
	_frame.owner_gate = self
	_frame.show_behind_parent = true
	add_child(_frame)
	if data.is_latch_door():
		_slab = _part_sprite(_parts["slab"], "Slab")
		# 由後往前：門框上的插孔座、閂桿、門板上壓著閂桿的托架。
		_bolt_keeper = FixtureArt.attach(self, &"gate_latch_keeper", Vector2.ZERO, LATCH_PLATE)
		_bolt = FixtureArt.attach(self, &"gate_latch_bar", Vector2.ZERO, LATCH_BAR)
		_bolt_bracket = FixtureArt.attach(self, &"gate_latch_bracket", Vector2.ZERO, LATCH_PLATE)
		if _bolt != null:
			_bolt.flip_h = data.latch_side < 0
	else:
		_curtain = _part_sprite(_parts["tile"], "Curtain")
		_curtain.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		_curtain.region_enabled = true
		_bar = _part_sprite(_parts["bar"], "BottomBar")
	# 捲軸箱蓋在門簾上面（門簾捲進去）：同樣墊在門自己畫的東西後面、靠加入順序疊在門簾上，門楣的燈畫在箱上才看得到。
	_housing = _part_sprite(_parts["housing"], "Housing")
	_lamp_light = LightKit.create_point_light(Palette.DANGER, 30.0, 0.55, false)
	_lamp_light.position = Vector2(0.0, -_size.y + HOUSING_H + 2.0)
	add_child(_lamp_light)
	_place_parts()


func _part_sprite(texture: Texture2D, node_name: String) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = node_name
	sprite.texture = texture
	sprite.centered = false
	sprite.show_behind_parent = true
	add_child(sprite)
	return sprite


func _housing_rect() -> Rect2:
	return Rect2(-_size.x * 0.5 - HOUSING_OVERHANG, -_size.y, _size.x + HOUSING_OVERHANG * 2.0, HOUSING_H)


## 依開度擺零件：捲門的門簾從捲軸箱底往下鋪到底部橫桿；門閂門的閂先滑開，門板再整片升進門楣。
func _place_parts() -> void:
	# 門開到底就不擋光：門洞後面的燈照得出來（NE-563：斷電時門洞是一塊亮的開口）。
	if _occluder != null:
		_occluder.visible = _openness < 0.98
	if _parts.is_empty():
		return
	var t := smoothstep(0.0, 1.0, _openness)
	var housing := _housing_rect()
	_fit(_housing, housing)
	var top := housing.end.y
	if _slab != null:
		var rise := smoothstep(0.0, 1.0, clampf((_openness - BOLT_PHASE) / (1.0 - BOLT_PHASE), 0.0, 1.0))
		var slab_h := _size.y - HOUSING_H - SILL_H
		var visible_h := slab_h * (1.0 - rise)
		_slab.region_enabled = true
		var tex := _slab.texture.get_size()
		_slab.region_rect = Rect2(0.0, tex.y * rise, tex.x, maxf(0.01, tex.y * (1.0 - rise)))
		_slab.visible = visible_h > 0.3
		_fit(_slab, Rect2(-_size.x * 0.5, top, _size.x, maxf(0.01, visible_h)))
		_place_latch(slab_h * rise, top)
	else:
		var bar_h := _size.x * _bar.texture.get_size().y / _bar.texture.get_size().x
		var bottom := lerpf(-SILL_H, top + bar_h, t)
		var curtain_h := maxf(0.0, bottom - bar_h - top)
		var texel := _curtain.texture.get_size().x / _size.x
		_curtain.region_rect = Rect2(0.0, -curtain_h * texel, _curtain.texture.get_size().x, maxf(0.01, curtain_h * texel))
		_curtain.position = Vector2(-_size.x * 0.5, top)
		_curtain.scale = Vector2.ONE / texel
		_curtain.visible = curtain_h > 0.3
		_fit(_bar, Rect2(-_size.x * 0.5, bottom - bar_h, _size.x, bar_h))
	if _frame != null:
		_frame.queue_redraw()


## 門閂：開門的前三成往門板裡滑出插孔，之後跟著門板升進門楣；插孔座留在門框上。
func _place_latch(lifted: float, top: float) -> void:
	var slide := LATCH_SLIDE * smoothstep(0.0, 1.0, clampf(_openness / BOLT_PHASE, 0.0, 1.0))
	var side := float(data.latch_side)
	var edge := side * _size.x * 0.5
	var y := -_size.y * 0.5
	if _bolt_keeper != null:
		_bolt_keeper.position = Vector2(edge + side * (RAIL_W * 0.5) - LATCH_PLATE.x * 0.5, y - LATCH_PLATE.y * 0.5)
	var riding := y - lifted
	var shown := riding > top - LATCH_PLATE.y * 0.5
	if _bolt_bracket != null:
		_bolt_bracket.position = Vector2(edge - side * 3.6 - LATCH_PLATE.x * 0.5, riding - LATCH_PLATE.y * 0.5)
		_bolt_bracket.visible = shown
	if _bolt != null:
		var tip := edge + side * (RAIL_W * 0.5 + 0.7 - slide)
		_bolt.position = Vector2(tip - (LATCH_BAR.x if side > 0.0 else 0.0), riding - LATCH_AXIS)
		_bolt.visible = shown


static func _fit(sprite: Sprite2D, rect: Rect2) -> void:
	var size := sprite.region_rect.size if sprite.region_enabled else sprite.texture.get_size()
	sprite.position = rect.position
	sprite.scale = rect.size / Vector2(maxf(0.01, size.x), maxf(0.01, size.y))


func state_key() -> String:
	return "gate@%d,%d" % [cell.x, cell.y]


func capture_state() -> Variant:
	return is_open


func restore_state(state: Variant) -> void:
	if data != null and data.is_retired_arena_gate():
		is_open = true
		return
	_set_open(state == true, true)


func _draw() -> void:
	if not _parts.is_empty():
		_draw_state()
		return
	# 閘板往上收：打開時只剩頂端一小段。
	var visible_height := lerpf(_size.y, 6.0, _openness)
	var rect := Rect2(Vector2(-_size.x * 0.5, -_size.y), Vector2(_size.x, visible_height))
	if _art != null:
		FixtureArt.resize(_art, rect.size, true)
		# 捲門底緣的橫桿。
		draw_rect(Rect2(rect.position.x, rect.end.y - 2.0, rect.size.x, 2.0), Palette.TERRAIN_TOP)
	else:
		draw_rect(rect, Palette.TERRAIN_FILL)
		var y := rect.position.y + 4.0
		while y < rect.end.y:
			draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y + 6.0), Palette.TERRAIN_EDGE, 2.0)
			y += 12.0
		draw_rect(rect, Palette.TERRAIN_TOP, false, 1.0)
	# 閘板中央的狀態燈：關閉時發紅（頻道顏色），打開時熄滅。
	var closed := 1.0 - _openness
	if data.is_latch_door() and closed > 0.05:
		_draw_latch(closed)
	if closed > 0.05:
		var glow := LightKit.glow(data.color, (1.2 + 0.4 * sin(_time * 3.0)) * closed)
		draw_line(Vector2(0, rect.position.y + 4), Vector2(0, rect.end.y - 4), glow, 2.0)


## 門閂：門閂那一側門板中段的一支橫插栓加兩個托架；打開時跟著收起。
func _draw_latch(closed: float) -> void:
	var side := float(data.latch_side)
	var edge := side * _size.x * 0.5
	var y := -_size.y * 0.5
	var bolt := Color(LATCH_STEEL, closed)
	var dark := Color(LATCH_DARK, closed)
	var reach := 9.0 * closed
	# 托架：門板上一個、門框上一個。
	draw_rect(Rect2(edge - side * 4.0 - 1.5, y - 4.0, 3.0, 8.0), dark)
	draw_rect(Rect2(edge + side * 6.0 - 1.5, y - 4.0, 3.0, 8.0), dark)
	# 插栓本體與把手。
	var start := edge - side * 6.0
	draw_line(Vector2(start, y), Vector2(start + side * (6.0 + reach), y), bolt, 2.0)
	draw_line(Vector2(start + side * 2.0, y), Vector2(start + side * 2.0, y + 4.0), bolt, 2.0)


## 捲軸箱正面的狀態燈（自發光）：關著是紅燈；開了是黃燈加一個往上的小箭頭（慢慢起伏、不閃）。
## 兩側導軌內緣各一條頻道顏色的細亮線（和開關同色，暗處也找得到門、知道哪個開關管它），開了以後變暗。
func _draw_state() -> void:
	var rail_glow := Color(LightKit.glow(data.color, 1.1), lerpf(0.55, 0.15, _openness))
	var top := -_size.y + HOUSING_H
	for side in [-1.0, 1.0]:
		var x: float = side * (_size.x * 0.5 + 0.2)
		if data.is_latch_door() and side == float(data.latch_side):
			# 門閂穿過的那一段不畫，亮線不壓在閂桿上。
			var middle := -_size.y * 0.5
			draw_line(Vector2(x, top + 1.0), Vector2(x, middle - LATCH_PLATE.y * 0.5), rail_glow, 0.6)
			draw_line(Vector2(x, middle + LATCH_PLATE.y * 0.5), Vector2(x, -SILL_H - 1.0), rail_glow, 0.6)
		else:
			draw_line(Vector2(x, top + 1.0), Vector2(x, -SILL_H - 1.0), rail_glow, 0.6)
	if _curtain != null and _curtain.visible:
		# 門簾簾片的橫向明暗：每一片上緣一條很淡的冷白亮線，暗處也看得出是一片片的捲門（不是把整扇調亮）。
		# 門簾的貼圖從底部對齊，所以從橫桿往上一片片數。
		var y0 := _curtain.position.y
		var y := _bar.position.y - SLAT_PX
		while y > y0 + 0.5:
			draw_line(Vector2(-_size.x * 0.5 + 0.5, y), Vector2(_size.x * 0.5 - 0.5, y), Color(0.75, 0.85, 1.0, 0.13), 0.5)
			y -= SLAT_PX
	var housing := _housing_rect()
	var c := Vector2(0.0, housing.position.y + housing.size.y * 0.5)
	var r := Vector2(2.6, 1.3)
	var color := Palette.NEON_YELLOW if is_open else Palette.DANGER.darkened(0.1)
	if is_open and data.power_lock:
		draw_rect(Rect2(c - r, r * 2.0), Palette.DANGER.darkened(0.75))   # 斷電：紅燈熄了
	else:
		draw_rect(Rect2(c - r, r * 2.0), LightKit.glow(color, 1.5))
	if is_open:
		var bob := 0.0 if Settings.get_reduce_ui_motion() else 0.6 * sin(_time * 2.2)
		var y := housing.end.y + 3.5 + bob
		draw_polyline(PackedVector2Array([Vector2(-2.4, y + 1.6), Vector2(0.0, y - 0.6), Vector2(2.4, y + 1.6)]), Color(LightKit.glow(Palette.NEON_YELLOW, 1.2), 0.8), 0.8)


## 門框：兩側導軌與地上的門檻（受光，墊在門簾後面），讓門像嵌在牆與地板裡，而不是一片立著的板子。
class _GateFrame:
	extends Node2D

	const STEEL := Color("3a414b")
	const STEEL_LIGHT := Color("66707c")
	## 有螺栓的和沒有螺栓的輪流接，螺栓才不會排得太密。
	const RAIL_ART: Array[StringName] = [&"gate_rail_plain", &"gate_rail"]
	const SILL_ART: Array[StringName] = [&"gate_sill", &"gate_sill_plain"]

	var owner_gate: Gate

	func _draw() -> void:
		if owner_gate == null:
			return
		var size := owner_gate._size
		var top := -size.y + HOUSING_H
		for side in [-1.0, 1.0]:
			var x: float = side * (size.x * 0.5 + RAIL_W * 0.5)
			var rail := Rect2(x - RAIL_W * 0.5, top, RAIL_W, size.y - HOUSING_H)
			if FixtureArt.draw_run(self, RAIL_ART, rail, true, side > 0.0):
				continue
			draw_rect(rail, STEEL)
			draw_line(Vector2(rail.position.x + 0.3, rail.position.y), Vector2(rail.position.x + 0.3, rail.end.y), STEEL_LIGHT, 0.5)
		var sill := Rect2(-size.x * 0.5 - RAIL_W - 1.0, -SILL_H, size.x + RAIL_W * 2.0 + 2.0, SILL_H)
		if FixtureArt.draw_run(self, SILL_ART, sill, false):
			return
		draw_rect(sill, STEEL.darkened(0.2))
		draw_line(sill.position, Vector2(sill.end.x, sill.position.y), STEEL_LIGHT, 0.5)
