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
## 撕開的那一頭（外皮裂開、銅線散開）：圖上每單位的像素、電纜接進來的地方。
const TORN_ART := "res://art/props/drawn_fixtures/torn_cable.png"
const TORN_DENSITY := 12.0
const TORN_GRIP := Vector2(6.0, 37.0)
## 吊點的絕緣子高度。
const MOUNT_LENGTH := 11.0
## 電纜的外皮（沿長度重複）與粗細、上面那段固定導管的粗細。
const SHEATH_ART := "res://art/props/drawn_fixtures/cable.png"
const THICKNESS := 2.4
const CONDUIT_THICKNESS := 3.0
## 多出來的電纜折三折、用橘色扣環綁住：綁在電纜的哪一段（0＝上、1＝下）、折起來的一半多高、股與股隔多遠。射斷扣環，折起來的那段鬆開垂進水裡。
const FOLD_AT := 0.4
const FOLD_HALF := 9.0
const FOLD_GAP := 1.9
const POINTS := 14
## 吊著時偶爾冒火花的間隔（秒）。
const SPARK_EVERY := Vector2(0.6, 1.6)
const ARC_EVERY := LiveWater.ARC_EVERY
const SHOCK_HEIGHT := LiveWater.SHOCK_HEIGHT
const LIVE_COLOR := LiveWater.LIVE_COLOR
const HURTBOX_WIDTH := 10.0
const PROMPT_REACH := 150.0

var _curve := PackedVector2Array()
var _sheath: Line2D
var _shackle: ReleaseShackle
var _torn: Texture2D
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
	_curve.resize(POINTS)
	if data == null:
		push_error("[LiveCable] 未指定 LiveCableData，已移除。")
		queue_free()
		return
	add_to_group(GROUP)
	_torn = LitTextures.load_texture(TORN_ART, Vector2i(96, 64))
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
	_sheath = Line2D.new()
	_sheath.show_behind_parent = true
	_sheath.texture = LitTextures.load_texture(SHEATH_ART, Vector2i(256, 32))
	_sheath.texture_mode = Line2D.LINE_TEXTURE_TILE
	_sheath.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_sheath.width = THICKNESS
	_sheath.joint_mode = Line2D.LINE_JOINT_ROUND
	add_child(_sheath)
	_shackle = ReleaseShackle.new(false)
	_shackle.rotation = -PI * 0.5  # 橫著夾住那三股
	add_child(_shackle)
	var hint := data.hint_for(Story.language)
	if not hint.is_empty():
		_prompt = WorldPrompt.new()
		_prompt.text = hint
		_prompt.once = data.hint
		_prompt.offset = Vector2(0.0, -_cable_bottom() - 20.0)
		_prompt.reach_check = _prompt_in_reach
		add_child(_prompt)
	_lay_cable()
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
	_shackle.snap_off()
	Fx.sparks(global_position + Vector2(0.0, -_cable_bottom()), LIVE_COLOR, 6, 160.0, 0.35)
	Sfx.play(&"cable_cut")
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
	_lay_cable()
	queue_redraw()


func _go_live() -> void:
	state = State.LIVE
	_drop = 1.0
	water.go_live(data.live_seconds)
	Fx.flash_light(global_position + Vector2(0.0, -8.0), LIVE_COLOR, data.water_width * 0.8, 1.2, data.live_seconds, data.live_seconds * 0.6)
	Sfx.play(&"arc_discharge")
	electrified.emit(self)


func _draw() -> void:
	if data == null:
		return
	# 吊點更高時上面先接一段固定的導管。
	var top := Vector2(0.0, -_mount_height())
	if _mount_height() < _anchor_height:
		draw_set_transform(Vector2(0.0, -_anchor_height), PI * 0.5)
		GearArt.draw_rail(self, 0.0, _anchor_height - _mount_height(), 0.0, CONDUIT_THICKNESS)
		draw_set_transform(Vector2.ZERO)
	var end := _curve[-1]
	if state == State.HANGING:
		# 斷口還帶電：一小團忽明忽暗的光，遠遠就看得出來。
		var flicker := 0.5 if Settings.get_reduce_flashes() else 0.5 + 0.3 * sin(_time * 11.0) * sin(_time * 4.3)
		draw_texture_rect(LightKit.soft_texture(), Rect2(end - Vector2(7.0, 5.0), Vector2(14.0, 14.0)), false, Color(LIVE_COLOR, flicker))
	# 斷口：外皮剝開，露出一截銅線；吊點是一顆絕緣子。
	draw_set_transform(end, _curve[-2].direction_to(end).angle(), Vector2.ONE / TORN_DENSITY)
	draw_texture(_torn, -TORN_GRIP)
	draw_set_transform(Vector2.ZERO)
	GearArt.draw(self, &"insulator", _curve[0], PI * 0.5)


## 電纜走過的點：吊著時中段折三折綁在扣環裡、下端輕輕晃；斷了之後折起來的那段拉直，尾端落進水裡彎起來。
func _lay_cable() -> void:
	var start := Vector2(0.0, MOUNT_LENGTH - _mount_height())
	var sway := 0.0 if Settings.get_reduce_ui_motion() else sin(_time * 1.7) * 2.0
	var end := Vector2(sway, -_cable_bottom())
	var span := end.y - start.y
	var middle := start.y + span * FOLD_AT
	var half := minf(FOLD_HALF, span * 0.2)
	var shift := sway * FOLD_AT * 0.5
	var left := shift - FOLD_GAP
	var right := shift + FOLD_GAP
	_curve[0] = start
	_curve[1] = Vector2(left * 0.6, middle - half - 3.0)
	_curve[2] = Vector2(left, middle - half)
	_curve[3] = Vector2(left, middle + half - 1.0)
	_curve[4] = Vector2((left + shift) * 0.5, middle + half)
	_curve[5] = Vector2(shift, middle + half - 1.0)
	_curve[6] = Vector2(shift, middle - half + 1.0)
	_curve[7] = Vector2((right + shift) * 0.5, middle - half)
	_curve[8] = Vector2(right, middle - half + 1.0)
	_curve[9] = Vector2(right, middle + half)
	for i in range(10, POINTS):
		var t := float(i - 9) / (POINTS - 10)
		_curve[i] = Vector2(lerpf(right, end.x, smoothstep(0.0, 1.0, t)), lerpf(middle + half, end.y, t))
	_shackle.position = Vector2(shift, middle)
	if _drop > 0.0:
		var fallen := Vector2(10.0, -1.0)
		var belly := start.lerp(fallen, 0.62) + Vector2(9.5, 0.0)
		for i in POINTS:
			var t := float(i) / (POINTS - 1)
			_curve[i] = _curve[i].lerp(start.lerp(belly, t).lerp(belly.lerp(fallen, t), t), _drop * _drop)
	_sheath.points = _curve
