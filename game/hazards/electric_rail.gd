class_name ElectricRail
extends Node2D
## 電軌：貼在地面的一段通電區域。先閃黃燈預警，接著通電一段時間，通電時接觸會受傷。
## 由頭目或機關呼叫 arm()；平時完全隱形、不佔碰撞。rect 是世界座標的像素範圍。

const DAMAGE := 2
const SOURCE_ID := &"reclaimer_rail"
const HEIGHT := 10.0
## 一段電弧大約多長（像素）。
const ARC_LENGTH := 48.0

enum State { IDLE, WARNING, LIVE }

var rect := Rect2()
var state := State.IDLE

var _hitbox: ContactHitbox
var _fx: TelegraphFx
var _light: PointLight2D
var _warn_left := 0.0
var _live_left := 0.0
var _time := 0.0


func setup(p_rect: Rect2) -> void:
	rect = p_rect


func _ready() -> void:
	LightKit.mark_emissive(self)
	position = Vector2(rect.position.x, rect.end.y - HEIGHT)
	z_index = 3
	_hitbox = ContactHitbox.new()
	add_child(_hitbox)
	_hitbox.setup(Combat.Team.ENEMY, DAMAGE, SOURCE_ID, Vector2(rect.size.x, HEIGHT + 6.0), Vector2(rect.size.x * 0.5, HEIGHT * 0.5 - 3.0))
	_hitbox.knockback_override = Vector2(60, -220)
	_hitbox.active = false
	_light = LightKit.create_point_light(Palette.WARNING, rect.size.x * 0.8, 0.0, false)
	_light.position = Vector2(rect.size.x * 0.5, -6)
	add_child(_light)
	set_physics_process(false)


## 開始預警：warn 秒後通電，持續 live 秒。已經在預警或通電時重新計時。
func arm(warn: float, live: float) -> void:
	_warn_left = maxf(0.0, warn)
	_live_left = maxf(0.0, live)
	state = State.WARNING
	_hitbox.active = false
	set_physics_process(true)
	Sfx.play(&"telegraph", -12.0)


func is_live() -> bool:
	return state == State.LIVE


func disarm() -> void:
	state = State.IDLE
	_hitbox.active = false
	_light.energy = 0.0
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	_time += delta
	match state:
		State.WARNING:
			_warn_left -= delta
			_light.energy = 0.5 + 0.3 * sin(_time * 30.0)
			if _warn_left <= 0.0:
				state = State.LIVE
				_hitbox.active = true
				Sfx.play(&"hit", -4.0)
		State.LIVE:
			_live_left -= delta
			_light.energy = 1.4 + 0.5 * sin(_time * 50.0)
			if _live_left <= 0.0:
				disarm()
				return
	_show_current()


func _show_current() -> void:
	if state == State.IDLE:
		return
	if _fx == null:
		_fx = TelegraphFx.attach(self)
	var live := state == State.LIVE
	var from := to_global(Vector2(0.0, HEIGHT - 2.0))
	var to := to_global(Vector2(rect.size.x, HEIGHT - 2.0))
	if not live:
		# 預警：軌道兩端冒出零星電火花、塵土被靜電帶起來，越接近通電越密。
		var amount := clampf(1.0 - _warn_left, 0.15, 1.0)
		_fx.ground(from, to, amount, Palette.WARNING, 12.0)
		_fx.charge(from, amount, Palette.WARNING, 9.0)
		_fx.charge(to, amount, Palette.WARNING, 9.0)
	var pieces := clampi(ceili(rect.size.x / ARC_LENGTH), 1, 8)
	for i in pieces:
		# 預警時每一拍只有幾段跳火；通電後整段都有電。
		if live or fmod(floorf(_time * 7.0) + i * 3.0, 4.0) < 1.0:
			_fx.arc(from.lerp(to, float(i) / pieces), from.lerp(to, float(i + 1) / pieces), 0.99 if live else 0.35, Palette.CYAN if live else Palette.WARNING, 8.0)
