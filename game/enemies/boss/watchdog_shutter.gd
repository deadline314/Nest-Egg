class_name WatchdogShutter
extends Node2D
## 倉庫進門處的鐵捲門（NE-606 第三段）：只剩兩個鉤子掛著，兩個都射斷就砸下來。砸到看門狗就把牠壓在底下；
## 太早射斷只是躺在地上，拉旁邊的吊鍊就收得回去，再來一次。原點在門正下方的地面。

signal fell
signal hook_cut(index: int)
signal raised

enum State { HANGING, FALLING, DOWN, RISING }

const GROUP := &"watchdog_shutters"
const ART := "res://art/props/watchdog/shutter_%s.png"
## 躺平的兩片：撕裂的那一頭佔幾像素（沒壓到東西時不裂開，只取完整的部分）。
const TORN_END := 120.0
const SIZE := Vector2(104, 46)
## 門片下緣離地多高（掛著時）；進門那一刻先滑下來一截。
const HANG := 112.0
const SLIP := 12.0
const SLIP_NEAR := 70.0
## 底座拔起來的那一震，門片再掉這麼多，上面的縫漏進外面的光。
const SAG := 14.0
const LEAK_COLOR := Color(0.62, 0.78, 0.95)
const CEILING := 192.0
const HOOK_HEALTH := 1
const HOOK_AT := 40.0
const HOOK_BOX := Vector2(18, 20)
## 掉下來要 0.45 秒：和 shutter_fall 砸到地的那一刻對齊。
const FALL_GRAVITY := 930.0
## 掛著時貼在牆上，路過的東西都在它前面；砸下來才蓋住底下的人。
const HANGING_Z := WorldLayers.TERRAIN + 1
const LIE := 6.0
const RISE_TIME := 1.1
## 倒平之後看得到多厚；壓在牠身上時中間裂開多寬（背上的電源從這裡露出來）。
const FLAT := 11.0
const GAP := 26.0

var state := State.HANGING
var _lift := HANG
var _speed := 0.0
var _slipped := false
var _sagged := false
var _leak: LightShaft
var _swing := 0.0
var _hooks: Array[Hurtbox] = []
var _cut := [false, false]
var _pull: BossHoldPoint
var _whole: Texture2D
var _halves: Array[Texture2D] = []
## 壓在什麼上面（離地多高）、隆起的地方在哪裡（本地 x）。
var _rest := LIE
var _hump := 0.0


func _init() -> void:
	name = "Shutter"
	add_to_group(GROUP)
	z_index = HANGING_Z


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_whole = LitTextures.load_texture(ART % "hanging")
	_halves = [LitTextures.load_texture(ART % "flat_left"), LitTextures.load_texture(ART % "flat_right")]
	for i in 2:
		var health := HealthComponent.new()
		add_child(health)
		health.setup(HOOK_HEALTH, 0.0)
		var hook := Hurtbox.new()
		add_child(hook)
		hook.setup(Combat.Team.ENEMY, health, HOOK_BOX)
		hook.hit_material = &"metal"
		health.damaged.connect(func(_info: DamageInfo) -> void: _swing = 1.0)
		health.died.connect(func(_info: DamageInfo) -> void: _cut_hook(i))
		_hooks.append(hook)
	_pull = BossHoldPoint.new()
	_pull.setup(0.8, "", "none")
	_pull.position = Vector2(-SIZE.x * 0.5 - 10.0, 0.0)
	_pull.completed.connect(_raise)
	add_child(_pull)
	_place()


func half_width() -> float:
	return SIZE.x * 0.5


func is_hanging() -> bool:
	return state == State.HANGING


func hook_point(index: int) -> Vector2:
	return _hooks[index].global_position


func is_cut(index: int) -> bool:
	return _cut[index]


## 她走進門：門自己滑下來一截卡住。只有第一次。
func slip(quietly := false) -> void:
	if _slipped or state != State.HANGING:
		return
	_slipped = true
	_lift = _hung()
	_place()
	if quietly:
		return
	_swing = 1.0
	Fx.dust(global_position + Vector2(0.0, -CEILING + 8.0), 8, 50.0)
	Sfx.play(&"shutter_slip", 0.0)
	EventBus.world_noise.emit(global_position + Vector2(0.0, -_lift), 1.2)


## 掛著時門片下緣離地多高。
func _hung() -> float:
	return HANG - SLIP - (SAG if _sagged else 0.0)


## 遠處那一震：又鬆了一截，門楣上的縫漏進光來，從此看得到那扇門只剩兩個鉤子。
func sag(quietly := false) -> void:
	if _sagged or state != State.HANGING:
		return
	_slipped = true
	_sagged = true
	_lift = _hung()
	_place()
	_leak = LightShaft.new()
	_leak.position = Vector2(-SIZE.x * 0.2, -CEILING + 4.0)
	_leak.direction = Vector2(0.42, 1.0).normalized()
	_leak.length = CEILING * 1.1
	_leak.source_half_width = SIZE.x * 0.34
	_leak.half_width = SIZE.x * 0.62
	_leak.halo_radius = 0.0
	_leak.crisp = false
	_leak.color = LEAK_COLOR
	_leak.floor_y = global_position.y
	add_child(_leak)
	if quietly:
		return
	_swing = 1.0
	_leak.intensity = 0.0
	create_tween().tween_property(_leak, "intensity", 1.0, 0.25)
	Fx.dust(global_position + Vector2(0.0, -CEILING + 8.0), 14, 60.0)
	Feel.shake(3.0, 0.25, Vector2.ZERO, global_position)
	Sfx.play(&"shutter_slip", 0.0)


## 牠一步一步跑近：掛著的門片抖一下，近了才掉灰。
func tremble(strength: float) -> void:
	if state != State.HANGING:
		return
	_swing = maxf(_swing, strength * 0.7)
	if strength > 0.4:
		Fx.dust(global_position + Vector2(randf_range(-HOOK_AT, HOOK_AT), -_lift), 2, 14.0)


func _cut_hook(index: int) -> void:
	_cut[index] = true
	Fx.sparks(_hooks[index].global_position, Palette.WARNING, 10, 180.0, 0.4, Vector2.UP, 1.4, 300.0)
	Sfx.play(&"chain_snap", -3.0)
	_swing = 1.0
	_hooks[index].set_deferred(&"monitorable", false)
	if _cut[0] and _cut[1] and state == State.HANGING:
		state = State.FALLING
		z_index = WorldLayers.CHARACTERS_TOP
		_speed = 0.0
		Sfx.play(&"shutter_fall", 0.0)
	hook_cut.emit(index)


## 落在 height 高的東西上（壓住牠時由 Watchdog 給）。
func rest_on(height: float, at_x: float) -> void:
	_rest = height
	_hump = clampf(at_x - global_position.x, -SIZE.x * 0.5, SIZE.x * 0.5)


func _raise() -> void:
	if state != State.DOWN:
		return
	state = State.RISING
	Sfx.play(&"shutter_roll", 0.0)


func _hang_again() -> void:
	state = State.HANGING
	z_index = HANGING_Z
	_rest = LIE
	_hump = 0.0
	_lift = _hung()
	_cut = [false, false]
	for hook in _hooks:
		hook.health.is_dead = false
		hook.health.heal(HOOK_HEALTH)
		hook.set_deferred(&"monitorable", true)
	raised.emit()


func _physics_process(delta: float) -> void:
	_swing = maxf(0.0, _swing - delta * 1.8)
	if not _slipped and state == State.HANGING:
		var player := get_tree().get_first_node_in_group(&"player") as Player
		if player != null and absf(player.global_position.x - global_position.x) < SLIP_NEAR:
			slip()
	match state:
		State.FALLING:
			_speed += FALL_GRAVITY * delta
			_lift -= _speed * delta
			if _lift <= _rest or _lift <= LIE:
				_lift = maxf(LIE, _rest)
				state = State.DOWN
				_pull.done = false
				_pull.enabled = true
				Feel.shake_strength(7.0, 0.35)
				Fx.dust(global_position + Vector2(-SIZE.x * 0.4, 0.0), 12, 130.0)
				Fx.dust(global_position + Vector2(SIZE.x * 0.4, 0.0), 12, 130.0)
				EventBus.world_noise.emit(global_position, 2.0)
				fell.emit()
		State.RISING:
			_lift = move_toward(_lift, _hung(), (HANG - LIE) / RISE_TIME * delta)
			if _lift >= _hung():
				_hang_again()
	_place()
	queue_redraw()


## 被牠從底下頂開：落回地上。
func shove_off() -> void:
	_rest = LIE
	_hump = 0.0
	_lift = LIE
	_swing = 1.0
	_pull.done = false
	_pull.enabled = true


## 有東西壓著的時候先不能收。
func hold(on: bool) -> void:
	_pull.enabled = not on and state == State.DOWN


func _place() -> void:
	for i in 2:
		_hooks[i].position = Vector2(HOOK_AT * (1.0 if i == 1 else -1.0), -_lift - SIZE.y - 8.0)


## 少一個鉤子就往那一邊斜。
func _tilt() -> float:
	var lean := 0.0
	if state == State.HANGING and _cut[0] != _cut[1]:
		lean = -0.16 if _cut[0] else 0.16
	return lean + 0.03 * _swing * sin(Time.get_ticks_msec() * 0.03)


func _draw() -> void:
	var middle := Vector2(0.0, -_lift - SIZE.y * 0.5)
	var angle := _tilt()
	for i in 2:
		var side := 1.0 if i == 1 else -1.0
		var top := Vector2(HOOK_AT * side, -CEILING)
		var eye := middle + Vector2(HOOK_AT * side, -SIZE.y * 0.5 + 2.0).rotated(angle)
		if _cut[i] or state == State.FALLING or state == State.DOWN:
			GearArt.draw_chain(self, top, top + Vector2(2.0 * sin(Time.get_ticks_msec() * 0.004 + i), 44.0), 0.0)
		else:
			GearArt.draw_chain(self, top, eye, 0.0)
	var flat := clampf(1.0 - _lift / HANG, 0.0, 1.0) if state != State.HANGING else 0.0
	if flat < 0.75:
		var size := Vector2(SIZE.x, lerpf(SIZE.y, FLAT, flat))
		draw_set_transform(middle, angle)
		draw_texture_rect(_whole, Rect2(-size * 0.5, size), false)
		draw_set_transform(Vector2.ZERO)
		return
	# 倒平了，看到的是它的厚度：從隆起的地方折成兩片搭下來，中間裂開。
	for side: float in [-1.0, 1.0]:
		var crest := Vector2(_hump + side * GAP * (0.5 if _rest > LIE else 0.0), -_lift - FLAT * 0.5)
		var end := Vector2(_hump + side * SIZE.x * 0.5, -minf(_lift, LIE) - 2.0)
		draw_set_transform((crest + end) * 0.5, (end - crest).angle() if side > 0.0 else (crest - end).angle())
		var piece := Vector2(crest.distance_to(end) + 1.0, FLAT)
		var picture := _halves[1 if side > 0.0 else 0]
		var part := Rect2(Vector2.ZERO, picture.get_size())
		if _rest <= LIE:
			part.size.x -= TORN_END
			part.position.x = TORN_END if side > 0.0 else 0.0
		draw_texture_rect_region(picture, Rect2(-piece * 0.5, piece), part)
	draw_set_transform(Vector2.ZERO)
