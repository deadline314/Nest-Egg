extends "res://game/cutscene/film/names_shot.gd"
## 天光，鏡 6 下半後段：她抬頭。光照到臉上，她眯起眼睛，再慢慢睜開。沒有台詞。

const LIGHT := 0.15
const SQUINTS := 0.42
const SHUTS := 0.5
const OPENS := 0.86
const LOOKS := 1.08
const DARK := Vector3(0.36, 0.42, 0.58)
const EYE := Vector2(413.0, 147.0)

var _face: Array[Sprite2D] = []


func _init() -> void:
	fade_in = false


func _build() -> void:
	for row: Array in [["sky/face", Vector2.ZERO], ["sky/face_squint", EYE], ["sky/face_shut", EYE]]:
		_face.append(plate(world, row[0], row[1]))
	tune(_face[0], {"nudge_count": 4, "nudge_at": [Vector4(1390, 700, 330, 330), Vector4(1560, 860, 260, 240), Vector4(560, 520, 90, 210), Vector4(420, 420, 60, 160)]})
	glowing_sketch(world, _paint_light)
	sketch(world, _paint_drops)


func _show(t: float) -> void:
	aim(Vector2(lerpf(850.0, 830.0, t / seconds), 430.0), lerpf(1.0, 1.05, t / seconds), Vector2(0.0, 56.0))
	var on := smoothstep(LIGHT, 0.75, t)
	var shade := DARK.lerp(Vector3(1.04, 1.02, 0.98), on)
	for part in _face:
		tune(part, {"tint": shade})
	_face[1].visible = (t >= SQUINTS and t < SHUTS) or (t >= OPENS and t < LOOKS)
	_face[2].visible = t >= SHUTS and t < OPENS
	var breath := sin(t * 2.0)
	tune(_face[0], {"nudge_by": [Vector2(7.0 * sin(t * 1.9), 3.0 * breath), Vector2(13.0 * sin(t * 1.9 - 0.7), 0.0), Vector2(3.0 * sin(t * 2.4), 0.0), Vector2(2.5 * sin(t * 2.8 + 1.0), 0.0)]})


func _paint_light(canvas: Node2D, t: float) -> void:
	var on := smoothstep(LIGHT, 0.8, t)
	glow(canvas, Vector2(660, -120), 760.0, Color(1.0, 0.94, 0.80, 0.16 * on))
	glow(canvas, Vector2(420, 60), 420.0, Color(1.0, 0.94, 0.80, 0.06 * on))


## 雨停了，光裡只剩幾滴慢慢掉。
func _paint_drops(canvas: Node2D, t: float) -> void:
	for i in 9:
		var y := 1000.0 * pick(i, 3) + t * lerpf(240.0, 420.0, pick(i, 2)) - 200.0
		var x := 60.0 + 1600.0 * pick(i, 1)
		canvas.draw_line(Vector2(x, y), Vector2(x - 1.0, y + 20.0), Color(1.0, 0.97, 0.90, 0.30), 1.8, true)
