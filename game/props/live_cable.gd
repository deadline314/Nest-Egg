class_name LiveCable
extends Node2D
## 斷電纜（NE-400）：天花板垂下一條冒火花的電纜，下面是一灘積水。
## 玩家的子彈、近戰或爆炸打中電纜，電纜就斷掉掉進水裡；水面先閃一下預警，接著通電 live_seconds 秒：
## 站在水裡的人（敵人與玩家都一樣）會觸電，跳起來就不會；格擋擋不住電流。用過一次就只剩一灘普通的水。
## 原點在積水中央的地面上。外觀、寬度、時間與傷害來自 LiveCableData；用過了沒跟著檢查點保存。

signal electrified(cable: LiveCable)

enum State { HANGING, WARNING, LIVE, SPENT }

const GROUP := &"live_cables"
## 電纜最長畫多長（世界像素）；吊點更高時上面接一段固定的導管。
const CABLE_MAX := 72.0
## 吊著的下端至少離地這麼高：在人的頭頂上，朝人平射不會誤打到（NE-595）。
const CLEAR_HEIGHT := 50.0
## 露出來的銅線長度與粗細、吊點的絕緣子高度。
const BARE_LENGTH := 9.0
const BARE_THICKNESS := 2.2
const MOUNT_LENGTH := 11.0
const CABLE_COLOR := Color("1b2028")
const CABLE_EDGE := Color("48525f")
const CONDUIT_COLOR := Color("4a5361")
## 吊著時偶爾冒火花的間隔（秒）。
const SPARK_EVERY := Vector2(0.6, 1.6)
const ARC_EVERY := LiveWater.ARC_EVERY
const SHOCK_HEIGHT := LiveWater.SHOCK_HEIGHT
const LIVE_COLOR := LiveWater.LIVE_COLOR
const HURTBOX_WIDTH := 10.0
const PROMPT_REACH := 150.0

var _curve := PackedVector2Array()
var _curve_edge := PackedVector2Array()
var _bare := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
var data: LiveCableData
var cell := Vector2i.ZERO
var state: State = State.HANGING
var health: HealthComponent
var hurtbox: Hurtbox

var _anchor_height := 96.0
var _left := 0.0
var _spark_in := 1.0
var _time := 0.0
var _drop := 0.0  # 斷掉後電纜下端掉到哪裡（0＝還吊著，1＝落在水面）
var water: LiveWater
var _hit_players: ContactHitbox:
	get:
		return water.hit_players
var _hit_enemies: ContactHitbox:
	get:
		return water.hit_enemies
var _prompt: WorldPrompt
var _player_ref := PlayerRef.new()


## anchor_height：吊點（天花板底面）離水面多高（像素）。
func configure(p_data: LiveCableData, p_cell: Vector2i, anchor_height: float) -> void:
	data = p_data
	cell = p_cell
	_anchor_height = clampf(anchor_height, 32.0, 400.0) if is_finite(anchor_height) else 96.0


func _ready() -> void:
	_curve.resize(9)
	_curve_edge.resize(9)
	if data == null:
		push_error("[LiveCable] 未指定 LiveCableData，已移除。")
		queue_free()
		return
	add_to_group(GROUP)
	health = HealthComponent.new()
	add_child(health)
	health.setup(1, 0.0)
	health.died.connect(func(_info: DamageInfo) -> void: cut())
	hurtbox = Hurtbox.new()
	add_child(hurtbox)
	# 整條垂下來的電纜都打得斷，不用剛好打中斷口。
	var low := _cable_bottom()
	var high := maxf(low + 22.0, _mount_height() - MOUNT_LENGTH)
	hurtbox.setup(Combat.Team.ENEMY, health, Vector2(HURTBOX_WIDTH, high - low), Vector2(0.0, -(high + low) * 0.5))
	hurtbox.hit_material = &"metal"
	water = LiveWater.new()
	water.show_behind_parent = true
	water.open_surface = true
	add_child(water)
	water.setup(data.water_width, data.damage, data.source_id)
	var hint := data.hint_for(Story.language)
	if not hint.is_empty():
		_prompt = WorldPrompt.new()
		_prompt.text = hint
		_prompt.once = data.hint
		_prompt.offset = Vector2(0.0, -_cable_bottom() - 20.0)
		_prompt.reach_check = _prompt_in_reach
		add_child(_prompt)
	_spark_in = randf_range(SPARK_EVERY.x, SPARK_EVERY.y)


func _prompt_in_reach() -> bool:
	if state != State.HANGING:
		return false
	var player := _player_ref.get_player(get_tree())
	return player != null and player.global_position.distance_to(global_position) <= PROMPT_REACH


## 電纜下端離水面多高（吊著時）。
func _cable_bottom() -> float:
	return minf(CLEAR_HEIGHT, _anchor_height - 24.0)


## 吊點離地多高：天花板更高時，中間接一段固定的導管，電纜才不會縮在高處打不到。
func _mount_height() -> float:
	return minf(_anchor_height, _cable_bottom() + CABLE_MAX)


func is_live() -> bool:
	return state == State.LIVE


## 觸電範圍在世界座標的矩形（測試與量測用）。
func shock_rect() -> Rect2:
	return water.rect()


## 剪斷電纜：開始掉進水裡。已經斷了就不做事；回傳有沒有剪斷。
func cut() -> bool:
	if state != State.HANGING:
		return false
	state = State.WARNING
	_left = data.warning_seconds
	hurtbox.enabled = false
	if _prompt != null:
		_prompt.enabled = false
	Fx.sparks(global_position + Vector2(0.0, -_anchor_height + 4.0), LIVE_COLOR, 8, 160.0, 0.35)
	Sfx.play(&"zap", -6.0)
	EventBus.world_noise.emit(global_position, 0.6)
	water.warn()
	return true


func _process(delta: float) -> void:
	_time += delta
	match state:
		State.HANGING:
			_spark_in -= delta
			if _spark_in <= 0.0:
				_spark_in = randf_range(SPARK_EVERY.x, SPARK_EVERY.y)
				if not Settings.get_reduce_flashes():
					Fx.sparks(global_position + Vector2(0.0, -_cable_bottom()), LIVE_COLOR, 3, 90.0, 0.25)
		State.WARNING:
			_drop = minf(1.0, _drop + delta / maxf(data.warning_seconds * 0.6, 0.05))
			_left -= delta
			if _left <= 0.0:
				_go_live()
		State.LIVE:
			if not water.is_live():
				state = State.SPENT
		State.SPENT:
			set_process(false)
	queue_redraw()


func _go_live() -> void:
	state = State.LIVE
	_drop = 1.0
	water.go_live(data.live_seconds)
	Fx.flash_light(global_position + Vector2(0.0, -8.0), LIVE_COLOR, data.water_width * 0.8, 1.2, data.live_seconds, data.live_seconds * 0.6)
	Sfx.play(&"zap", -1.0)
	electrified.emit(self)


func _draw() -> void:
	if data == null:
		return
	# 電纜：吊點固定，下端在吊著時輕輕晃，斷了之後落到水面並蜷在水裡。
	var top := Vector2(0.0, -_mount_height())
	if _mount_height() < _anchor_height:
		draw_line(Vector2(0.0, -_anchor_height), top, CONDUIT_COLOR, 2.0)
		draw_line(Vector2(-0.8, -_anchor_height), top + Vector2(-0.8, 0.0), CABLE_EDGE, 0.5)
	var start := top + Vector2(0.0, MOUNT_LENGTH)
	var sway := 0.0 if Settings.get_reduce_ui_motion() else sin(_time * 1.7) * 2.0
	var hanging_end := Vector2(sway, -_cable_bottom())
	var fallen_end := Vector2(10.0, -1.0)
	var end := hanging_end.lerp(fallen_end, _drop) if state != State.HANGING else hanging_end
	# 垂著是重力拉直的一條，斷了之後中段鬆垂、尾端在水裡彎起來。
	var belly := start.lerp(end, 0.62) + Vector2(3.5 + 6.0 * _drop, 0.0)
	for i in _curve.size():
		var t := float(i) / (_curve.size() - 1)
		_curve[i] = start.lerp(belly, t).lerp(belly.lerp(end, t), t)
		_curve_edge[i] = _curve[i] + Vector2(-0.7, 0.0)
	draw_polyline(_curve, CABLE_COLOR, 2.4, true)
	draw_polyline(_curve_edge, CABLE_EDGE, 0.7, true)  # 受光的一側
	# 斷口：外皮剝開，露出一截銅線；吊點是一顆絕緣子。
	_bare[0] = end
	_bare[1] = end + _curve[-2].direction_to(end) * BARE_LENGTH
	GearArt.draw_cable(self, &"copper_cable", _bare, BARE_THICKNESS)
	if state == State.HANGING:
		# 斷口還帶電：一小團忽明忽暗的光，遠遠就看得出來。
		var flicker := 0.5 if Settings.get_reduce_flashes() else 0.5 + 0.3 * sin(_time * 11.0) * sin(_time * 4.3)
		draw_texture_rect(LightKit.soft_texture(), Rect2(end - Vector2(7.0, 5.0), Vector2(14.0, 14.0)), false, Color(LIVE_COLOR, flicker))
	GearArt.draw(self, &"insulator", start, PI * 0.5)
