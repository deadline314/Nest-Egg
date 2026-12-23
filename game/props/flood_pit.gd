class_name FloodPit
extends Node2D
## 水坑（第一章水位謎，以死解謎）：站上坑底的踏板，水在 rise_time 秒內漲滿，頭頂被淹過就溺斃；
## 踏板一被踩下，data.channel 的閘門就打開（EventBus.mechanism_toggled）。水位與閘門在死後保留（WorldState），
## 漲滿之後水面上浮著一排棧板（單向平台）讓人走過坑。原點是踏板所在格的底邊中點（坑底正中），
## 坑的內部由 data.size_tiles（寬×深，格）決定，地形要在這個範圍挖空。
##
## 設計成「踩下就回不了頭」：坑深比跳躍高度大，所以進了坑只剩踏板這條路；進坑前有提示牌與踏板上的提示。

const PLATE_HALF_WIDTH := 20.0
const PLATE_HEIGHT := 10.0
## 頭頂高度：水面超過腳底往上這麼多就溺斃。
const HEAD_HEIGHT := 40.0
const DROWN_SOURCE := &"flood"
## 水面畫在所有角色之上：淹過頭頂時整個角色都在水裡，不是手臂浮在水面上。
const WATER_Z := WorldLayers.ABOVE_CHARACTERS
const RAFT_THICKNESS := 6.0
## 水面那一層（人走在它前面）與浮橋：兩層棧板的圖，一塊寬 RAFT_WIDTH。
const BACK_Z := WorldLayers.TERRAIN + 1
const RAFT_ART := "res://art/environment/props/pallet_stack.png"
const RAFT_REGION := Rect2(0, 248, 457, 105)
const RAFT_WIDTH := 44.0
const PLATE_HINT: Dictionary[String, String] = {
	"en": "Step on the plate to open the gate. The water will rise.",
	"ja": "踏み板で水門が開き、水位が上がる。",
}
const FLOOD_WATER := preload("res://game/level/environment/flood_water.gd")
const FLOOD_WARNING: Dictionary[String, String] = {
	"en": "The gate opened. Water is rising.",
	"ja": "水門が開いた。水位が上昇している。",
}

var data: MechanismData
var cell := Vector2i.ZERO
## 是否已經被觸發（漲水中或已漲滿）；存進世界狀態。
var triggered := false

var _tile := 16
## 0＝乾，1＝漲滿。
var _water := 0.0
var _time := 0.0
var _surface: FLOOD_WATER
var _screen: VisibleOnScreenNotifier2D
var _planks: Array[Sprite2D] = []
var _interior := Rect2()
var _raft: StaticBody2D
var _raft_shape: CollisionShape2D
var _plate_in_range := false
var _prompt: WorldPrompt


func configure(p_data: MechanismData, p_cell: Vector2i, tile_size: int) -> void:
	data = p_data
	cell = p_cell
	_tile = tile_size


func _ready() -> void:
	if data == null:
		push_error("[FloodPit] 未指定 MechanismData，已移除。")
		queue_free()
		return
	var size := Vector2(data.size_tiles) * float(_tile)
	_interior = Rect2(Vector2(-size.x * 0.5, -size.y), size)
	z_index = WATER_Z
	_build_water()
	_build_plate()
	_build_raft()
	add_to_group(WorldState.GROUP)
	WaterSurfaces.add(self)


func _exit_tree() -> void:
	WaterSurfaces.remove(self)


func _build_plate() -> void:
	var area := Area2D.new()
	area.name = "Plate"
	area.collision_layer = 0
	area.collision_mask = Layers.PLAYER
	area.monitorable = false
	var shape := RectangleShape2D.new()
	shape.size = Vector2(PLATE_HALF_WIDTH * 2.0, PLATE_HEIGHT)
	var shape_node := CollisionShape2D.new()
	shape_node.shape = shape
	shape_node.position = Vector2(0, -PLATE_HEIGHT * 0.5)
	area.add_child(shape_node)
	area.body_entered.connect(_on_plate_entered)
	area.body_exited.connect(_on_plate_exited)
	add_child(area)
	_prompt = WorldPrompt.new()
	var hint := data.hint_for(Story.language)
	_prompt.text = hint if not hint.is_empty() else StoryLocale.optional_text(
		PLATE_HINT, Story.language, "踩下踏板會打開水閘，水也會漲上來。")
	_prompt.radius = 44.0
	_prompt.offset = Vector2(0, -PLATE_HEIGHT - 52.0)
	add_child(_prompt)


## 畫面上的水：和洪水那一夜同一套水面（BG-141）；低畫質用不讀畫面的簡化版。
func _build_water() -> void:
	var back := Node2D.new()
	back.z_index = BACK_Z - WATER_Z
	add_child(back)
	var front := Node2D.new()
	add_child(front)
	_surface = FLOOD_WATER.new()
	_surface.view = Vector2(_interior.position.x, _interior.end.x)
	_surface.floor_y = _interior.end.y
	_surface.above = 8.0
	_surface.surface = 5.0
	_surface.swell = 0.55
	_surface.sight = 3.5
	_surface.daylight = 0.6
	_surface.setup(back, front)
	add_child(_surface)
	for i in roundi(_interior.size.x / RAFT_WIDTH):
		var plank := Sprite2D.new()
		plank.texture = RigLibrary.optional_texture(RAFT_ART)
		plank.region_enabled = true
		plank.region_rect = RAFT_REGION
		plank.centered = false
		plank.scale = Vector2.ONE * RAFT_WIDTH / RAFT_REGION.size.x
		plank.flip_h = i % 2 == 1
		plank.visible = false
		back.add_child(plank)
		_planks.append(plank)
	_screen = VisibleOnScreenNotifier2D.new()
	_screen.rect = _interior.grow(16.0)
	add_child(_screen)
	Settings.display_changed.connect(_refresh_quality)
	_refresh_quality()


func _refresh_quality() -> void:
	_surface.set_plain(LightQuality.tier() == LightQuality.Tier.LOW)


## 水面只在看得到的時候算。
func _process(delta: float) -> void:
	if _water > 0.0 and _screen.is_on_screen():
		_move_water(delta)


func _move_water(delta: float) -> void:
	_time += delta
	# 漲滿時水線比浮橋的面低一點，踩在上面不會泡到腳。
	_surface.line_y = lerpf(_interior.end.y, _interior.position.y + 4.0, _water)
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	_surface.body_x = player.global_position.x - global_position.x if player != null and holds(player.global_position) and not is_flooded() else -9999.0   # 遠到畫不出來
	var view := get_viewport()
	_surface.advance(delta, view.get_canvas_transform().get_scale().y / view.get_visible_rect().size.y)
	for i in _planks.size():
		var plank := _planks[i]
		plank.visible = is_flooded()
		plank.position = Vector2(_interior.position.x + i * RAFT_WIDTH, _interior.position.y + sin(_time * 1.6 + i * 2.1) * 0.7)
		plank.rotation = sin(_time * 1.1 + i * 1.7) * 0.008


func _build_raft() -> void:
	_raft = StaticBody2D.new()
	_raft.name = "Raft"
	_raft.collision_layer = Layers.PLATFORM
	_raft.collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = Vector2(_interior.size.x, RAFT_THICKNESS)
	_raft_shape = CollisionShape2D.new()
	_raft_shape.shape = shape
	_raft_shape.one_way_collision = true
	_raft_shape.position = Vector2(0, _interior.position.y + RAFT_THICKNESS * 0.5)
	_raft_shape.disabled = true
	_raft.add_child(_raft_shape)
	add_child(_raft)


func _on_plate_entered(body: Node2D) -> void:
	if Pickup.resolve_player(body) != null:
		_plate_in_range = true
		trigger()


func _on_plate_exited(body: Node2D) -> void:
	if Pickup.resolve_player(body) != null:
		_plate_in_range = false


## 觸發漲水（踩下踏板；測試也直接呼叫）。已經觸發過就不再做。
func trigger() -> void:
	if triggered:
		return
	triggered = true
	_prompt.enabled = false
	EventBus.mechanism_toggled.emit(data.channel, true)
	EventBus.toast_requested.emit(StoryLocale.optional_text(FLOOD_WARNING, Story.language, "水閘開了，水在漲"))
	Sfx.play(&"gate", -2.0)
	Feel.play(&"gate_open")


## 這個世界座標點在不在坑裡。
func holds(point: Vector2) -> bool:
	return _interior.grow(2.0).has_point(point - global_position)


func is_flooded() -> bool:
	return _water >= 1.0


## 水面的世界座標 y。
func surface_y() -> float:
	return global_position.y + _interior.end.y - _interior.size.y * _water


## 水面的左右範圍；還沒進水時是空的。
func water_span() -> Vector2:
	return Vector2(global_position.x + _interior.position.x, global_position.x + _interior.end.x) if _water > 0.0 else Vector2(INF, -INF)


func _physics_process(delta: float) -> void:
	if triggered and _water < 1.0:
		_water = minf(1.0, _water + delta / data.rise_time)
		if _water >= 1.0:
			_set_raft(true)
	if _water > 0.0:
		_check_drowning()


func _check_drowning() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if player == null or player.is_dead():
		return
	var local := player.global_position - global_position
	if local.x < _interior.position.x or local.x > _interior.end.x or local.y < _interior.position.y:
		return
	if player.global_position.y - HEAD_HEIGHT > surface_y():
		var info := DamageInfo.create(player.health.current, Combat.Team.ENEMY, DROWN_SOURCE)
		info.ignore_invulnerability = true
		player.health.kill(info)


func _set_raft(on: bool) -> void:
	_raft_shape.set_deferred(&"disabled", not on)


# ---------------------------------------------------------------------------
# 世界狀態：任何非乾的狀態（含漲水中）都存成「已漲滿」，死亡後回來水已經滿了。
# ---------------------------------------------------------------------------

func state_key() -> String:
	return "flood@%d,%d" % [cell.x, cell.y]


func capture_state() -> Variant:
	return triggered


func restore_state(state: Variant) -> void:
	if state == true:
		triggered = true
		_prompt.enabled = false
		_water = 1.0
		_set_raft(true)
