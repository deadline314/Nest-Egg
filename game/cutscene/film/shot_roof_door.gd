extends FilmShot
## 上屋頂，鏡 2：她用機械手推鐵門。門卡了一下才動，風把頭髮整個往後吹。

const GIVES := 0.62                        ## 門鬆開的那一刻；roof.py 對著這兩個時間
const STOPS := 1.62                        ## 門推到底
const TRAVEL := 205.0                      ## 門總共走多遠
const SHOULDER := Vector2(838, 588)
const ELBOW := Vector2(957, 605)
const PALM := Vector2(1206, 540)

var _world: Node2D
var _leaf: Sprite2D
var _woman: Sprite2D
var _upper: Sprite2D
var _fore: Sprite2D


func _build() -> void:
	fade_out = false
	_world = Node2D.new()
	add_child(_world)
	plate(_world, "roof/door_out")
	sketch(_world, func(canvas: Node2D, t: float) -> void:
		rain(canvas, t, 230, 0.30, Color(0.56, 0.68, 0.82, 0.50), 3, [[Vector2(1100, 465), 210.0, Color(1.0, 0.82, 0.46)]], 0.10))
	glowing_sketch(_world, func(canvas: Node2D, t: float) -> void: glow(canvas, Vector2(1100, 465), 120.0 + 5.0 * sin(t * 5.0), Color(1.0, 0.72, 0.34, 0.07)))
	_leaf = plate(_world, "roof/door_leaf", Vector2(1190, 0))
	plate(_world, "roof/door_wall")
	_upper = plate(_world, "roof/push_upper", Vector2(800, 500), SHOULDER)
	_fore = plate(_world, "roof/push_fore", Vector2(910, 370), ELBOW)
	_woman = plate(_world, "roof/push_body", Vector2.ZERO)
	tune(_woman, {"nudge_count": 6, "nudge_at": [Vector4(230, 560, 260, 150), Vector4(150, 640, 170, 130), Vector4(320, 700, 190, 130), Vector4(260, 330, 170, 200), Vector4(650, 190, 70, 130), Vector4(460, 560, 170, 130)]})
	sketch(self, func(canvas: Node2D, t: float) -> void: near_drops(canvas, t, 3, Color(0.62, 0.72, 0.82, 0.16 * _open(t))))


## 門開了多少（0～1）。先用力推、只動一點；鬆開以後越走越快，撞到底彈一下。
static func _open(t: float) -> float:
	var strain := 0.035 * smoothstep(0.12, GIVES, t) + 0.006 * sin(t * 46.0) * smoothstep(0.2, 0.5, t) * smoothstep(GIVES + 0.05, GIVES, t)
	var way := clampf((t - GIVES) / (STOPS - GIVES), 0.0, 1.0)
	var bounce := 0.0 if t < STOPS else -0.020 * exp(-(t - STOPS) * 7.0) * absf(sin((t - STOPS) * 13.0))
	return lerpf(strain, 1.0, way * way * (2.1 - 1.1 * way)) + bounce


func _show(t: float) -> void:
	var open := _open(t)
	var left := (1.0 - open) * TRAVEL
	var shake := 0.0 if t < STOPS else 5.0 * exp(-(t - STOPS) * 9.0) * sin((t - STOPS) * 60.0)
	_world.scale = Vector2.ONE * 1.03
	_world.position = Vector2(-28, -16) + Vector2(shake, shake * 0.4)
	_leaf.position.x = -left
	tune(_leaf, {"tint": Vector3.ONE * lerpf(0.82, 1.06, open)})
	# 人跟著門往前走，前半段靠身體、後半段把手臂打直。
	var body := Vector2(-left * 0.74, 5.0 * sin(PI * clampf(open, 0.0, 1.0)) + 1.5 * sin(t * 2.4))
	_woman.position = body
	var palm := PALM + Vector2(-left, 0.0)
	_reach(SHOULDER + body, palm)
	var wind := smoothstep(0.03, 0.75, open)
	var gust := wind * (0.75 + 0.25 * sin(t * 7.3) * sin(t * 2.9 + 1.0))
	var flap := 9.0 * wind
	tune(_woman, {"nudge_by": [
		Vector2(46.0 - 74.0 * gust + flap * sin(t * 11.0), 26.0 - 40.0 * gust + flap * sin(t * 9.0 + 1.0)),
		Vector2(30.0 - 50.0 * gust + flap * sin(t * 12.0 + 1.4), 22.0 - 30.0 * gust + flap * sin(t * 10.0)),
		Vector2(20.0 - 34.0 * gust + flap * sin(t * 10.0 + 2.2), 16.0 - 24.0 * gust + flap * 0.8 * sin(t * 11.0 + 2.0)),
		Vector2(14.0 - 22.0 * gust, 0.0), Vector2(8.0 - 20.0 * gust + 4.0 * wind * sin(t * 13.0), 0.0), Vector2(-7.0 * gust, 3.0 * sin(t * 8.0) * wind)]})


## 兩節手臂：肩膀和手掌的位置定了，手肘往下彎。
func _reach(from: Vector2, to: Vector2) -> void:
	var upper := SHOULDER.distance_to(ELBOW)
	var fore := ELBOW.distance_to(PALM)
	var gap := clampf(from.distance_to(to), 30.0, upper + fore - 0.5)
	var bend := acos(clampf((upper * upper + gap * gap - fore * fore) / (2.0 * upper * gap), -1.0, 1.0))
	var turn := (to - from).angle() + bend
	var elbow := from + Vector2.from_angle(turn) * upper
	_upper.position = from
	_upper.rotation = turn - (ELBOW - SHOULDER).angle()
	_fore.position = elbow
	_fore.rotation = (to - elbow).angle() - (PALM - ELBOW).angle()
