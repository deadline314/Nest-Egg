extends "res://game/cutscene/film/names_shot.gd"
## 天光，鏡 2：自家屋頂，從她背後看。她坐下來，肩膀垂下去，呼出一口白氣；坐好了鏡頭才往上升，離開她。

const SITS := 1.3
const DROPS := 2.4                 ## 肩膀垂下去
const BREATHES := 2.7
const LEAVES := 3.9                ## 鏡頭開始往上
const MOUTH := Vector2(676.0, 548.0)
## 積水：[中心, 半徑]
const POOLS := [[Vector2(1255, 930), Vector2(230, 62)], [Vector2(330, 795), Vector2(120, 42)], [Vector2(1170, 830), Vector2(210, 26)]]

var _bend: Sprite2D
var _sit: Sprite2D


func _init() -> void:
	fade_out = false


func _build() -> void:
	_sit = plate(world, "sky/roof")
	_bend = plate(world, "sky/roof_bend")
	tune(_sit, {"nudge_count": 4, "nudge_at": [Vector4(560, 640, 260, 210), Vector4(640, 490, 130, 130), Vector4(500, 620, 100, 150), Vector4(470, 690, 60, 70)]})
	tune(_bend, {"nudge_count": 2, "nudge_at": [Vector4(600, 470, 330, 330), Vector4(520, 480, 90, 140)]})
	sketch(world, _paint_water)
	sketch(world, _paint_breath)
	sketch(self, func(canvas: Node2D, t: float) -> void:
		rain(canvas, t, 170, 0.35, Color(0.58, 0.69, 0.84, 0.30), 5)
		near_drops(canvas, t, 4, Color(0.54, 0.64, 0.80, 0.16)))


func _show(t: float) -> void:
	var up := maxf(t - LEAVES, 0.0)
	var rise := 0.5 * 150.0 * up * up if up < 1.0 else 75.0 + 150.0 * (up - 1.0)
	aim(Vector2(720.0 + 60.0 * smoothstep(LEAVES, seconds, t), lerpf(540.0, 640.0, smoothstep(SITS - 0.5, SITS + 0.5, t)) - rise), lerpf(1.42, 1.34, t / seconds), Vector2(1.5 * sin(t * 0.8), 0.0))
	_bend.visible = t < SITS
	var down := smoothstep(0.0, SITS, t)
	tune(_bend, {"nudge_by": [Vector2(-6.0, 34.0) * (down * down) - Vector2(0, 14.0) * (1.0 - down), Vector2(-7.0 + 14.0 * down, 0.0)]})
	var after := maxf(t - SITS, 0.0)
	var settle := -16.0 * exp(-after * 7.0)                       # 坐下去的重量
	var drop := smoothstep(DROPS, DROPS + 0.7, t)
	var breath := sin(maxf(t - DROPS, 0.0) * 1.7)
	var swing := 9.0 * exp(-after * 2.4) * sin(after * 9.0)       # 頭髮跟著晃，再停下來
	tune(_sit, {"nudge_by": [Vector2(0.0, settle + 9.0 * drop - 3.0 * breath), Vector2(3.0, 9.0) * drop, Vector2(swing + 3.0 * sin(t * 1.3), 0.0), Vector2(1.4 * swing + 5.0 * sin(t * 1.3 - 0.6), 0.0)]})


## 雨打在積水上：一圈一圈小的，很快散掉。
func _paint_water(canvas: Node2D, t: float) -> void:
	for i in 34:
		var turn := t * lerpf(1.5, 2.4, pick(i, 1)) + pick(i, 2)
		var age := fposmod(turn, 1.0)
		var seed_ := i + int(floorf(turn)) * 131
		var pool: Array = POOLS[i % POOLS.size()]
		var spot := Vector2.from_angle(TAU * pick(seed_, 3)) * sqrt(pick(seed_, 4)) * 0.86
		var at: Vector2 = pool[0] + spot * pool[1]
		canvas.draw_set_transform(at, 0.0, Vector2(1.0, 0.30))
		canvas.draw_arc(Vector2.ZERO, 4.0 + 20.0 * age, 0.0, TAU, 20, Color(0.72, 0.82, 0.96, 0.42 * (1.0 - age) * (1.0 - age)), 1.6, true)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 呼出來的白氣：往前、往上飄，散開。
func _paint_breath(canvas: Node2D, t: float) -> void:
	for i in 12:
		var age := (t - BREATHES - i * 0.06) / 1.7
		if age <= 0.0 or age >= 1.0:
			continue
		var at := MOUTH + Vector2(95.0 * (1.0 - pow(1.0 - age, 2.0)) + 10.0 * pick(i, 6), -46.0 * age - 14.0 * pick(i, 7) * age)
		glow(canvas, at, 14.0 + 74.0 * age, Color(0.80, 0.86, 0.94, 0.055 * (1.0 - 0.55 * age) * sin(PI * minf(age * 1.6 + 0.12, 1.0))))
