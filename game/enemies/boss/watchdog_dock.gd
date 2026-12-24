class_name WatchdogDock
extends Node2D
## 看門狗的充電座（NE-606 第二段）：牠撞第一次歪掉、螺絲彈出來，撞第二次連地板一起拔起來，之後拖在牠後面。
## 子彈打在上面會響，牠聽得到。圖是場景裡原本那一座，這裡只管它變成什麼樣子。

enum State { FIXED, LOOSE, TORN }

const PROP := &"dock_warehouse__watchdog_dock"
const TILT := 0.13
const RATTLE := 1.2
## 拔起來的那一截（圖和原本那座同一個比例）看得到的寬度。
const DRAG_WIDTH := 46.0
const TORN_ART := "res://art/props/watchdog/dock_torn.png"
const HOLE_ART := "res://art/props/watchdog/dock_hole.png"
const HOLE_SIZE := Vector2(56, 12)

var state := State.FIXED
## 拖在後面的那一截現在在哪裡（腳底中點）。
var dragged := Vector2.ZERO

var _prop: PropNode
var _home := Vector2.ZERO
var _box := Vector2.ZERO
var _tilt := 0.0
var _lean := 0.0
var _hurtbox: Hurtbox
var _piece: Sprite2D
var _hole: Texture2D
var _side := 1.0


func _init() -> void:
	name = "Dock"
	top_level = true
	z_index = WorldLayers.CHARACTERS_BOTTOM - 1


func setup() -> bool:
	_prop = PropNode.find(get_tree(), PROP)
	if _prop == null:
		return false
	global_position = Vector2.ZERO
	_home = _prop.position
	_box = _prop.data.size
	var health := HealthComponent.new()
	add_child(health)
	health.setup(1000, 0.0)
	_hurtbox = Hurtbox.new()
	add_child(_hurtbox)
	_hurtbox.position = center()
	_hurtbox.setup(Combat.Team.ENEMY, health, _box * Vector2(0.8, 0.9))
	_hurtbox.hit_material = &"metal"
	_hurtbox.monitorable = false
	health.damaged.connect(func(info: DamageInfo) -> void:
		health.heal(1000)
		_clang(info.contact_point if info.contact_point.is_finite() else center()))
	return true


func center() -> Vector2:
	return _prop.global_position + _box * 0.5


func feet() -> Vector2:
	return _prop.global_position + Vector2(_box.x * 0.5, _box.y)


## 第二段開始才擋子彈：之前打狗不會先打到它。
func listen(on: bool) -> void:
	_hurtbox.set_deferred(&"monitorable", on)


func _clang(at: Vector2) -> void:
	_lean += 0.05
	Sfx.play(&"block", -2.0)
	EventBus.world_noise.emit(at, RATTLE)


## 被牠撞上；回傳這一下之後的狀態。
func ram(direction: int) -> State:
	state = mini(state + 1, State.TORN) as State
	_side = direction
	var at := center()
	Fx.sparks(at + Vector2(-direction * _box.x * 0.4, 0.0), Palette.WARNING, 14, 230.0, 0.45, Vector2(-direction, -0.7), 1.1, 300.0)
	Fx.dust(feet(), 12, 110.0)
	Fx.burst(feet() + Vector2(0.0, -4.0), Color(0.45, 0.42, 0.4), 8 if state == State.LOOSE else 18, 200.0, 0.6)
	Sfx.play(&"crate_break", 0.0)
	Sfx.play(&"door_steel_close", 0.0)
	_lean += 0.3 * direction
	_apply()
	return state


## 直接擺成記下來的樣子，不演出。
func restore(p_state: int) -> void:
	state = clampi(p_state, 0, State.TORN) as State
	_tilt = TILT if state == State.LOOSE else 0.0
	_apply()


func _apply() -> void:
	if state != State.TORN:
		return
	_prop.visible = false
	listen(false)
	if _piece == null:
		_piece = Sprite2D.new()
		_piece.texture = LitTextures.load_texture(TORN_ART)
		_piece.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var size := _piece.texture.get_size()
		_piece.scale = Vector2.ONE * (_box.x / size.x)
		_piece.offset = Vector2(0.0, -size.y * 0.5)
		_piece.top_level = true
		_piece.z_index = z_index
		add_child(_piece)
		dragged = feet()
		_hole = LitTextures.load_texture(HOLE_ART)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	queue_redraw()


## 鍊子另一頭接在哪裡。
func ring() -> Vector2:
	if state == State.TORN:
		return dragged + Vector2(0.0, -14.0)
	return feet() + Vector2(-_box.x * 0.5 + 4.0, -PatternBoss.STAKE_HEIGHT)


## 拖著走：離牠的頸圈超過 slack 就被拉過去，在地上刮。
func drag(neck: Vector2, slack: float, floor_y: float, delta: float) -> void:
	if state != State.TORN or _piece == null:
		return
	var gap := neck.x - dragged.x
	var before := dragged.x
	if absf(gap) > slack:
		dragged.x = neck.x - signf(gap) * slack
	dragged.y = move_toward(dragged.y, minf(floor_y, neck.y + slack), 420.0 * delta)
	var moved := absf(dragged.x - before)
	if moved > 0.6 and absf(dragged.y - floor_y) < 4.0 and Engine.get_physics_frames() % 5 == 0:
		Fx.sparks(dragged + Vector2(-signf(gap) * 16.0, -2.0), Palette.WARNING, 2, 90.0, 0.25, Vector2(-signf(gap), -0.5), 0.8, 300.0)
	if absf(gap) > 2.0:
		_side = signf(gap)
	_piece.rotation = lerp_angle(_piece.rotation, -_side * 1.15 + 0.05 * sin(dragged.x * 0.21), minf(1.0, delta * 8.0))
	# 倒著拖：底邊的角碰地，不插進地板。
	_piece.global_position = dragged - Vector2(0.0, DRAG_WIDTH * 0.5 * absf(sin(_piece.rotation)))


func _physics_process(delta: float) -> void:
	if _prop == null or state == State.TORN:
		return
	var rest := TILT * _side if state == State.LOOSE else 0.0
	_tilt = lerpf(_tilt, rest, minf(1.0, delta * 9.0))
	_lean *= exp(-6.0 * delta)
	var angle := _tilt + _lean * sin(Time.get_ticks_msec() * 0.045)
	var pivot := Vector2(_box.x * 0.5, _box.y)
	_prop.rotation = angle
	_prop.position = _home + pivot - pivot.rotated(angle)


## 底座拔走之後地板上的洞。
func _draw() -> void:
	if state == State.TORN and _hole != null:
		draw_texture_rect(_hole, Rect2(feet() - Vector2(HOLE_SIZE.x * 0.5, 1.0), HOLE_SIZE), false)
