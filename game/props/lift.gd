class_name Lift
extends AnimatableBody2D
## 升降梯：單向平台，在兩端停留、上下往返；玩家站上去會被帶著走，也能按「下＋跳」落下。
## 斷電時停擺；MechanismData.channel 不為空時，只在該頻道的開關啟動後運作。
## 原點在底端平台的頂面中點。

const PLATFORM_THICKNESS := 6.0
## 聲音（BG-134）：起動與停靠各一聲門閂、移動時馬達迴圈（PropLoops 的 lift 種類）、移動中斷電一聲斷電。
## 離鏡頭中心越遠越小，SOUND_RANGE 外不播。
const SOUND_RANGE := 300.0
const LOOP_KIND := &"lift"
const START_SOUND := &"latch_bolt"
const STOP_SOUND := &"latch_bolt"
const CUT_SOUND := &"power_down"
## 各聲的音量與音高：[聲音, dB, 音高]（遊戲裡約起動 -36、停靠 -39、斷電 -36、馬達 -42）。
const START := [START_SOUND, -10.0, 1.0]
const STOP := [STOP_SOUND, -13.0, 0.82]
const CUT := [CUT_SOUND, -20.0, 1.0]

enum Phase { WAIT_BOTTOM, UP, WAIT_TOP, DOWN }

var data: MechanismData
var cell := Vector2i.ZERO

var _width := 32.0
var _travel := 96.0
var _phase := Phase.WAIT_BOTTOM
var _wait_left := 0.0
var _start_y := 0.0
var _enabled := true
var _powered := true
var _time := 0.0
var _rails: _Rails
var _prompt: WorldPrompt
var _art: Sprite2D


func configure(p_data: MechanismData, p_cell: Vector2i, tile_size: int) -> void:
	data = p_data
	cell = p_cell
	_width = data.size_tiles.x * tile_size
	_travel = data.travel_tiles * tile_size


func _ready() -> void:
	if data == null:
		push_error("[Lift] 未指定 MechanismData，已移除。")
		queue_free()
		return
	LightKit.mark_emissive(self)
	collision_layer = Layers.PLATFORM
	collision_mask = 0
	sync_to_physics = true
	_start_y = position.y
	_enabled = data.channel == &""
	_wait_left = data.wait_time
	var shape := RectangleShape2D.new()
	shape.size = Vector2(_width, PLATFORM_THICKNESS)
	var shape_node := CollisionShape2D.new()
	shape_node.shape = shape
	shape_node.one_way_collision = true
	shape_node.position = Vector2(0, PLATFORM_THICKNESS * 0.5)
	add_child(shape_node)
	_art = FixtureArt.attach(self, &"lift_deck", Vector2(-_width * 0.5, 0), Vector2(_width, PLATFORM_THICKNESS))
	var look := StruckLook.attach(self, Rect2(-_width * 0.5, 0, _width, PLATFORM_THICKNESS), &"metal", _art, [_art])
	look.axis = Vector2.DOWN   # 平台往下頓一下
	var hint := data.hint_for(Story.language)
	if not hint.is_empty():
		_prompt = WorldPrompt.new()
		_prompt.text = hint
		_prompt.once = data.hint
		_prompt.radius = 70.0
		_prompt.offset = Vector2(0, -34.0)
		add_child(_prompt)
	# 導軌固定在原地（不跟著平台移動），畫在平台後方。
	_rails = _Rails.new()
	_rails.travel = _travel
	_rails.width = _width
	_rails.position = position
	_rails.z_index = WorldLayers.RAILS
	get_parent().add_child.call_deferred(_rails)
	tree_exiting.connect(_free_rails)
	EventBus.mechanism_toggled.connect(_on_channel_toggled)
	add_to_group(WorldState.GROUP)


func _free_rails() -> void:
	if is_instance_valid(_rails):
		_rails.queue_free()


func _physics_process(delta: float) -> void:
	_time += delta
	var powered := PowerGrid.is_powered(self)
	if powered != _powered:
		_powered = powered
		queue_redraw()
		if _moving() and _enabled:
			_set_running(powered, CUT if not powered else START)
	if not _enabled or not _powered:
		return
	match _phase:
		Phase.WAIT_BOTTOM, Phase.WAIT_TOP:
			_wait_left -= delta
			if _wait_left <= 0.0:
				_phase = Phase.UP if _phase == Phase.WAIT_BOTTOM else Phase.DOWN
				_set_running(true, START)
		Phase.UP:
			position.y = maxf(_start_y - _travel, position.y - data.speed * delta)
			if position.y <= _start_y - _travel + 0.01:
				_arrive(Phase.WAIT_TOP)
		Phase.DOWN:
			position.y = minf(_start_y, position.y + data.speed * delta)
			if position.y >= _start_y - 0.01:
				_arrive(Phase.WAIT_BOTTOM)


func _arrive(next: Phase) -> void:
	_phase = next
	_wait_left = data.wait_time
	_set_running(false, STOP)


func _moving() -> bool:
	return _phase == Phase.UP or _phase == Phase.DOWN


## 馬達開或停：播 cue 這一聲，移動中登記馬達迴圈、停下就撤掉（迴圈自己淡出）。
func _set_running(running: bool, cue: Array) -> void:
	if running:
		Ambience.prop_loops.add(self, LOOP_KIND)
	else:
		Ambience.prop_loops.remove(self, LOOP_KIND)
	var near := PropLoops.nearness_to_camera(self, SOUND_RANGE)
	if near > PropLoops.SILENT:
		Sfx.play(cue[0], cue[1] + linear_to_db(near), 0.03, 0, cue[2])


func _on_channel_toggled(channel: StringName, active: bool) -> void:
	if channel == data.channel and data.channel != &"":
		if _moving() and _powered and active != _enabled:
			_set_running(active, START if active else CUT)
		_enabled = active
		queue_redraw()


func state_key() -> String:
	return "lift@%d,%d" % [cell.x, cell.y]


## 只存「頻道是否啟動」；位置重生後回到底端。
func capture_state() -> Variant:
	return _enabled


func restore_state(state: Variant) -> void:
	_enabled = data.channel == &"" or state == true


func _draw() -> void:
	var rect := Rect2(-_width * 0.5, 0, _width, PLATFORM_THICKNESS)
	if _art == null:
		draw_rect(rect, Palette.PLATFORM)
		draw_rect(rect, Palette.TERRAIN_TOP, false, 1.0)
	var running := _enabled and _powered
	var color := data.color if running else data.color.darkened(0.7)
	for x in [-_width * 0.5 + 3.0, _width * 0.5 - 3.0]:
		draw_circle(Vector2(x, 3), 1.4, LightKit.glow(color, 1.8 if running else 0.5))


## 導軌：平台行程上的兩條細線與端點燈。
class _Rails:
	extends Node2D

	var travel := 96.0
	var width := 32.0
	var _left: Sprite2D
	var _right: Sprite2D
	var _top: Sprite2D
	var _bottom: Sprite2D

	func _ready() -> void:
		LightKit.mark_emissive(self)
		_left = FixtureArt.attach(self, &"lift_rail", Vector2(-width * 0.5, -travel), Vector2(4, travel), true)
		_right = FixtureArt.attach(self, &"lift_rail", Vector2(width * 0.5 - 4, -travel), Vector2(4, travel), true)
		_top = FixtureArt.attach(self, &"lift_stop", Vector2(-width * 0.5, -travel - 4), Vector2(width, 4))
		_bottom = FixtureArt.attach(self, &"lift_stop", Vector2(-width * 0.5, 4), Vector2(width, 4))

	func _draw() -> void:
		if _left == null:
			draw_line(Vector2(-width * 0.5 + 2, 0), Vector2(-width * 0.5 + 2, -travel), Color(Palette.TERRAIN_EDGE, 0.9), 1.0)
		if _right == null:
			draw_line(Vector2(width * 0.5 - 2, 0), Vector2(width * 0.5 - 2, -travel), Color(Palette.TERRAIN_EDGE, 0.9), 1.0)
		if _top == null:
			draw_rect(Rect2(-width * 0.5, -travel - 2.0, width, 2.0), Palette.TERRAIN_TOP)
		if _bottom == null:
			draw_rect(Rect2(-width * 0.5, 4.0, width, 2.0), Palette.TERRAIN_EDGE)
