class_name ThornWhip
extends Node2D
## 棘甩纜（NE-560 第 3 步）：纜頭在頭上轉兩圈，第一圈落點跟著玩家，第二圈落點釘住；拋出去落地，躺在地上的那一段帶電半秒，再拖回來。
## 打中誰由 ThornBoss 決定，這裡只管軌跡、落點記號與銅纜（ThornCable）。
## 落點記號是一副鉗口：跟著玩家時張開，釘住時合上咬住地面。和雷圈（扁圓、裡面沿圓周填滿）形狀不同。

const TURNS := 2.0
## 頭上那一圈的大小（側面看是壓扁的）。
const SPIN_RADIUS := Vector2(19.0, 6.0)
const FLIGHT := 0.22
const ARCH := 34.0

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
var _showing := false
var _ray := PhysicsRayQueryParameters2D.new()


func _init() -> void:
	name = "Whip"
	top_level = true
	z_index = WorldLayers.ABOVE_CHARACTERS
	LightKit.mark_emissive(self)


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
	locked = false
	_showing = true
	cable.take(true)


## 預兆的進度 0～1。前一半跟著 target，後一半不動。
func spin(t: float, target: Node2D) -> void:
	_t = t
	if _heard < int(t * TURNS) + 1 and _heard < int(TURNS):
		_heard += 1
		Sfx.play(&"melee_swing_heavy", -5.0 + _heard, 0.0, 1, 0.62 + 0.1 * _heard)
	if t < 0.5 and target != null:
		mark = _landing(target)
	elif not locked:
		locked = true
		Sfx.play(&"latch_bolt", -3.0, 0.0, 1, 1.5)
	cable.spin(t * TURNS * _boss.facing, SPIN_RADIUS)


## 目標腳下的地面；太遠就落在構得到的最遠處，不越過護欄。
func _landing(target: Node2D) -> Vector2:
	var x := clampf(target.global_position.x, _boss.global_position.x - _reach, _boss.global_position.x + _reach)
	x = minf(x, _boss.far_limit())
	_ray.from = Vector2(x, target.global_position.y - 6.0)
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
	cable.live = true
	Fx.sparks(mark + Vector2(0.0, -2.0), ThornCable.LIVE_COLOR, 5, 130.0, 0.25, Vector2.UP, 1.4)
	Sfx.play(&"land_metal", -1.0, 0.05, 1, 0.9)
	Sfx.play(&"zap", -7.0, 0.05, 0)
	Feel.shake_strength(1.6, 0.1)


## 收招、被打斷、倒下。
func finish() -> void:
	_showing = false
	cable.reel()


func is_showing() -> bool:
	return _showing


func _process(delta: float) -> void:
	if not _showing and _shut <= 0.0:
		return
	_shut = move_toward(_shut, 1.0 if locked and _showing else 0.0, delta * 9.0)
	queue_redraw()


## 一副平放在地上的鉗口：左右兩片帶齒的弧，張開時離得遠、細，釘住時合攏、變粗。
func _draw() -> void:
	if not _showing:
		return
	var gap := lerpf(9.0, 0.0, _shut)
	var width := lerpf(1.2, 2.2, _shut)
	var color := Color(LightKit.glow(Palette.DANGER, lerpf(0.85, 1.1, _shut)), lerpf(0.5, 0.92, _shut))
	for side: float in [-1.0, 1.0]:
		var center := mark + Vector2(side * gap, 0.0)
		var tip := center + Vector2(side * _radius, 0.0)
		draw_line(tip + Vector2(0.0, -11.0), tip + Vector2(0.0, 1.0), color, width)
		draw_line(tip + Vector2(0.0, -11.0), tip + Vector2(-side * 6.0, -11.0), color, width)
		for tooth in 3:
			var x := center.x + side * _radius * (0.72 - tooth * 0.27)
			draw_line(Vector2(x - side * 2.2, mark.y), Vector2(x, mark.y - 4.5), color, width * 0.8)
			draw_line(Vector2(x, mark.y - 4.5), Vector2(x + side * 2.2, mark.y), color, width * 0.8)
