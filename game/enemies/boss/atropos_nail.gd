class_name AtroposNail
extends Node2D
## 裁的一根釘子（NE-609）：從她手上飛出去、釘在地上，頂端伸出一根細桿把線撐高。
## 打得動：子彈推一小段，近戰踢得遠；線跟著它走（AtroposFrame 每格讀 x）。

enum State { STOWED, FLYING, SET, DROPPED }

const HEIGHT := 17.0
## 細桿伸出多高，線就在多高。
const ROD := 56.0
const ROD_TIME := 0.18
const FLY_TIME := 0.2
## 只有釘子本身那麼高：站著平射從上面過，要瞄低、蹲下打或用踢的。
const BOX := Vector2(12.0, 18.0)
const FRICTION := 900.0
const ROD_COLOR := Color(0.62, 0.66, 0.72)

var state := State.STOWED
var hurtbox: Hurtbox
## 可以滑到哪裡（世界 x）。
var low := -INF
var high := INF
## 每一發子彈、每一次近戰推多遠（像素）。
var bullet_push := 14.0
var melee_push := 72.0
## 這一次細桿伸多高（決鬥時的線比較低）。
var rod_height := ROD
## 線繃緊扯住了：打得到，但推不動。
var held := false

var _health: HealthComponent
var _speed := 0.0
var _t := 0.0
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _tilt := 0.0


func _init() -> void:
	top_level = true
	z_index = WorldLayers.CHARACTERS_BOTTOM - 1


func _ready() -> void:
	_health = HealthComponent.new()
	add_child(_health)
	_health.setup(1000, 0.0)
	hurtbox = Hurtbox.new()
	add_child(hurtbox)
	hurtbox.setup(Combat.Team.ENEMY, _health, BOX, Vector2(0.0, -BOX.y * 0.5))
	hurtbox.hit_material = &"metal"
	hurtbox.enabled = false
	hurtbox.hit_received.connect(_on_hit)
	visible = false


func throw(from: Vector2, to: Vector2) -> void:
	state = State.FLYING
	_from = from
	_to = to
	_t = 0.0
	_speed = 0.0
	_tilt = 0.0
	held = false
	global_position = from
	visible = true


func is_set() -> bool:
	return state == State.SET


## 細桿目前撐多高。
func rod() -> float:
	return rod_height * clampf(_t / ROD_TIME, 0.0, 1.0) if state == State.SET else 0.0


func top() -> Vector2:
	return global_position + Vector2(_tilt * rod_height, -(rod() if rod_height < HEIGHT else maxf(HEIGHT - 2.0, rod())))


## 線甩下來：細桿跟著縮回去。
func drop() -> void:
	state = State.DROPPED
	hurtbox.enabled = false
	_t = 0.0


func stow() -> void:
	state = State.STOWED
	hurtbox.enabled = false
	visible = false


func _on_hit(info: DamageInfo) -> void:
	_health.setup(1000, 0.0)
	var way := signf(info.knockback.x)
	if way == 0.0:
		way = signf(global_position.x - info.origin.x)
	var push := 0.0 if held else (bullet_push if info.is_projectile else melee_push)
	# 滑行距離＝v²／2a；連續打中時距離相加。
	var left := _speed * _speed / (2.0 * FRICTION) * signf(_speed)
	left += way * push
	_speed = signf(left) * sqrt(2.0 * FRICTION * absf(left))
	Fx.sparks(global_position + Vector2(0.0, -HEIGHT * 0.6), Palette.WARNING, 3, 120.0, 0.2, Vector2(way, -0.4), 0.9)
	if not info.is_projectile:
		Fx.dust(global_position, 4, 40.0)
		Sfx.play(&"atropos_nail_kick", 0.0, 0.05, 1)


func _physics_process(delta: float) -> void:
	if state == State.STOWED:
		return
	_t += delta
	match state:
		State.FLYING:
			var t := minf(1.0, _t / FLY_TIME)
			global_position = _from.lerp(_to, t) + Vector2(0.0, -26.0 * sin(t * PI))
			if t >= 1.0:
				state = State.SET
				_t = 0.0
				global_position = _to
				hurtbox.enabled = true
				Fx.dust(_to, 3, 34.0)
				Fx.sparks(_to, Palette.WARNING, 3, 110.0, 0.2, Vector2.UP, 1.2)
				Sfx.play(&"atropos_nail_set", 0.0, 0.05, 1)
		State.SET:
			if _speed != 0.0:
				global_position.x = clampf(global_position.x + _speed * delta, low, high)
				_speed = move_toward(_speed, 0.0, FRICTION * delta)
			_tilt = lerpf(_tilt, clampf(_speed / 1400.0, -0.22, 0.22), minf(1.0, delta * 16.0))
	queue_redraw()


func _draw() -> void:
	match state:
		State.FLYING:
			GearArt.draw(self, &"stake", Vector2(0.0, -HEIGHT * 0.5), (_to - _from).angle() - PI * 0.5)
		State.SET, State.DROPPED:
			var height := rod() if state == State.SET else rod_height * maxf(0.0, 1.0 - _t / 0.08)
			if height > HEIGHT:
				var foot := Vector2(0.0, -HEIGHT + 3.0)
				var tip := Vector2(_tilt * rod_height, -height)
				draw_line(foot, tip, ROD_COLOR.darkened(0.45), 1.4, true)
				draw_line(foot + Vector2(-0.35, 0.0), tip + Vector2(-0.35, 0.0), ROD_COLOR.darkened(0.12), 0.55, true)
			var piece := Rect2(-2.4, -HEIGHT, 4.8, HEIGHT + 1.5)
			draw_set_transform(Vector2.ZERO, _tilt)
			GearArt.fit(self, &"stake", piece)
			draw_set_transform(Vector2.ZERO)
