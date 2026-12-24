class_name ThornWhip
extends Node2D
## 棘甩纜（NE-560 第 3 步）：纜頭在頭上轉兩圈，第一圈落點跟著玩家，第二圈落點釘住；拋出去落地，躺在地上的那一段帶電半秒，再拖回來。
## 打中誰由 ThornBoss 決定，這裡只管軌跡、落點記號與銅纜（ThornCable）。
## 落點是地面被震起的塵土，和落雷（地面竄電）不同。

const TURNS := 2.0
## 頭上那一圈的大小（側面看是壓扁的）。
const SPIN_RADIUS := Vector2(19.0, 6.0)
const FLIGHT := 0.22
const ARCH := 34.0
const SCRAPE := Color(1.0, 0.78, 0.45)

var cable: ThornCable
## 落點（世界座標，地面上）。
var mark := Vector2.ZERO
var locked := false

var _boss: ThornBoss
var _radius := 18.0
var _reach := 230.0
var _t := 0.0
var _shut := 0.0
var _heard := 0
var _spark_at := 0.0
var _showing := false
var _fx: TelegraphFx
var _ray := PhysicsRayQueryParameters2D.new()


func _init() -> void:
	name = "Whip"
	top_level = true
	z_index = WorldLayers.ABOVE_CHARACTERS


func setup(boss: ThornBoss, p_cable: ThornCable) -> void:
	_boss = boss
	cable = p_cable
	global_position = Vector2.ZERO


func begin(radius: float, reach: float) -> void:
	_radius = radius
	_reach = reach
	_t = 0.0
	_shut = 0.0
	_heard = 0
	_spark_at = 0.0
	locked = false
	_showing = true
	cable.take(true)


## 預兆的進度 0～1。前一半跟著 aim（世界座標），後一半不動。停電時纜頭刮著屋頂的鐵件，一路冒火花，看得到也聽得到。
func spin(t: float, aim: Vector2) -> void:
	_t = t
	if _heard < int(t * TURNS) + 1 and _heard < int(TURNS):
		_heard += 1
		Sfx.play(&"melee_swing_heavy", -5.0 + _heard, 0.0, 1, 0.62 + 0.1 * _heard)
	if t < 0.5:
		mark = _landing(aim)
	elif not locked:
		locked = true
		Sfx.play(&"latch_bolt", -3.0, 0.0, 1, 1.5)
	cable.spin(t * TURNS * _boss.facing, SPIN_RADIUS)
	if _boss.dark.active and t >= _spark_at:
		_spark_at = t + 0.16
		Fx.sparks(cable.at, Palette.WARNING, 5, 120.0, 0.35, Vector2.DOWN, 1.2)
		Fx.flash_light(cable.at, SCRAPE, 90.0, 0.45, 0.22)
		Sfx.play(&"land_metal", -9.0, 0.15, 0, 1.6)


## aim 腳下的地面；太遠就落在構得到的最遠處，不越過護欄。
func _landing(aim: Vector2) -> Vector2:
	var x := clampf(aim.x, _boss.global_position.x - _reach, _boss.global_position.x + _reach)
	x = minf(x, _boss.far_limit())
	_ray.from = Vector2(x, aim.y - 6.0)
	_ray.to = _ray.from + Vector2(0.0, 200.0)
	_ray.collision_mask = Layers.SOLID
	var hit := get_world_2d().direct_space_state.intersect_ray(_ray)
	return hit["position"] if not hit.is_empty() else Vector2(x, _boss.global_position.y)


func release() -> void:
	locked = true
	cable.throw(mark + Vector2(0.0, -1.0), ARCH)
	Sfx.play(&"dash", -9.0, 0.0, 0, 0.8)


## 落地：回傳前先把線放平，之後由 ThornBoss 判定。
func land() -> void:
	_showing = false
	cable.lie(mark + Vector2(0.0, -1.0))
	var powered := not _boss.dark.active
	cable.live = powered
	Fx.sparks(mark + Vector2(0.0, -2.0), ThornCable.LIVE_COLOR if powered else SCRAPE, 5 if powered else 10, 130.0, 0.25, Vector2.UP, 1.4)
	Sfx.play(&"land_metal", -1.0, 0.05, 1, 0.9)
	if powered:
		Sfx.play(&"short_circuit", -10.0, 0.05)
	Feel.shake_strength(1.6, 0.1)


## 收招、被打斷、倒下。
func finish() -> void:
	_showing = false
	cable.reel()


func is_showing() -> bool:
	return _showing


## 落點：地面先被震起塵土與碎石，寬度就是會被打到的範圍。跟著玩家時薄、暗，釘住之後變厚、變紅。
func _physics_process(delta: float) -> void:
	_shut = move_toward(_shut, 1.0 if locked and _showing else 0.0, delta * 9.0)
	if not _showing:
		return
	if _fx == null:
		_fx = TelegraphFx.attach(self)
	var side := Vector2(_radius, 0.0)
	_fx.ground(mark - side, mark + side, lerpf(0.35, 0.95, _shut), Palette.WARNING.lerp(Palette.DANGER, _shut))
