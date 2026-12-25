extends FilmShot
## 棘和他母親，鏡 3：她的手指隔著玻璃，順著他袖子補丁的針腳慢慢劃過去，停住。劃過的玻璃留下一道霧氣。

const WetGlass := preload("res://game/cutscene/film/wet_glass.gd")
const TIP := Vector2(846, 352)                  ## 手擺在定位時，中指的指尖
const TRACE := [Vector2(-44, 104), Vector2(-46, 44), Vector2(-22, -14), Vector2(26, -62)]   ## 指尖照著針腳走的路
const FROM := 1.5
const TO := 5.4

var _world: Node2D
var _sleeve: Sprite2D
var _shade: Sprite2D
var _hand: Sprite2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_world = Node2D.new()
	add_child(_world)
	_sleeve = plate(_world, "thorn/sleeve")
	tune(_sleeve, {"nudge_count": 1, "nudge_at": [Vector4(1150, 520, 900, 700)], "tint": Vector3(0.92, 0.94, 0.98)})
	sketch(_world, _paint_water)
	glowing_sketch(_world, _paint_mist)
	_shade = plate(_world, "thorn/hand", Vector2(-270, 330))
	_shade.modulate = Color(0, 0, 0, 0.42)
	_hand = plate(_world, "thorn/hand", Vector2(-270, 330))
	for sprite: Sprite2D in [_shade, _hand]:
		tune(sprite, {"nudge_count": 3, "nudge_at": [Vector4(1090, 90, 90, 100), Vector4(1140, 100, 80, 90), Vector4(1200, 180, 90, 80)]})


## 手離定位多遠：先從左下伸過來，碰到玻璃，再照著針腳走。
static func reach(t: float) -> Vector2:
	var come := smoothstep(0.0, FROM - 0.25, t)
	if t < FROM:
		return Vector2(-190, 190).lerp(TRACE[0], come)
	return along(smoothstep(FROM, TO, t))


static func along(u: float) -> Vector2:
	var at := clampf(u, 0.0, 1.0) * (TRACE.size() - 1)
	var i := mini(int(at), TRACE.size() - 2)
	return TRACE[i].cubic_interpolate(TRACE[i + 1], TRACE[maxi(i - 1, 0)], TRACE[mini(i + 2, TRACE.size() - 1)], at - i)


func _show(t: float) -> void:
	var push := smoothstep(0.0, seconds, t)
	_world.scale = Vector2.ONE * lerpf(1.04, 1.12, push)
	_world.position = Vector2(1100, 440) * (1.0 - _world.scale.x)
	tune(_sleeve, {"nudge_by": [Vector2(1.5, -4.0) * sin(t * 1.9)]})      # 他的呼吸
	var at := reach(t)
	var press := smoothstep(FROM - 0.3, FROM, t)
	var tap := maxf(sin((t - 6.3) * 5.0), 0.0) if t > 6.3 and t < 7.55 else 0.0      # 停住，指尖在同一個地方輕輕點了兩下
	var bend := [Vector2(-4, 7) * tap + Vector2(1.5, 2.0) * sin(t * 1.3), Vector2(-3, 5) * tap, Vector2(-3, 3) * sin(t * 0.9)]
	_hand.position = at
	_shade.position = at + Vector2(22, 16) * lerpf(2.4, 1.0, press)
	tune(_hand, {"nudge_by": bend, "tint": Vector3(0.98, 0.95, 0.90)})
	tune(_shade, {"nudge_by": bend, "soft": lerpf(30.0, 14.0, press)})


## 水在玻璃外面，手在裡面：水珠畫在袖子上、手的下面。
func _paint_water(canvas: Node2D, t: float) -> void:
	WetGlass.beads(canvas, Rect2(0, 40, 1920, 1000), 60, 7.5, Color(0.70, 0.82, 0.92, 0.42), 20)
	WetGlass.runs(canvas, t, Rect2(20, 20, 1880, 1060), 12, 9.0, Color(0.74, 0.85, 0.94, 0.55), 31)


## 指尖劃過的霧氣：越早劃的越淡。
func _paint_mist(canvas: Node2D, t: float) -> void:
	for k in 40:
		var u := k / 39.0
		var when := FROM + (TO - FROM) * (0.5 - sin(asin(1.0 - 2.0 * u) / 3.0))    # smoothstep 的反函數
		var age := t - when
		if age <= 0.0:
			break
		glow(canvas, TIP + along(u) + Vector2(3, 4), 30.0, Color(0.72, 0.82, 0.88, 0.030 * smoothstep(0.0, 0.5, age) * exp(-age * 0.16)))
