extends "res://game/cutscene/film/names_shot.gd"
## 天光，鏡 4：穿進雲裡。同一個速度往上，整個畫面灰白；越往上越亮。

var _back: Sprite2D
var _mid: Array[Sprite2D] = []
var _white: ColorRect


func _init() -> void:
	fade_in = false
	fade_out = false


func _build() -> void:
	_back = plate(world, "sky/cloud")
	for i in 4:                 # 兩層，一層兩張接著往下捲；近的大、快、淡
		var puff := plate(self, "sky/cloud_soft")
		puff.scale = Vector2.ONE * (2.7 if i < 2 else 4.2)
		puff.modulate.a = 0.55 if i < 2 else 0.4
		puff.flip_h = i >= 2
		_mid.append(puff)
	_white = ColorRect.new()
	_white.size = FRAME
	add_child(_white)


func _show(t: float) -> void:
	aim(Vector2(896, lerpf(700.0, 380.0, t / seconds)), 1.35, Vector2(3.0 * sin(t * 1.3), 0.0))
	for i in _mid.size():
		var tall := 512.0 * _mid[i].scale.y
		var fall := t * (620.0 if i < 2 else 1250.0)
		_mid[i].position = Vector2(-300.0 + 40.0 * sin(t * 0.8 + i / 2), fposmod(fall + (i % 2) * tall, tall * 2.0) - tall)
	var mist := smoothstep(0.5, 0.0, t)
	var sun := smoothstep(seconds - 1.0, seconds, t)
	_white.color = Color(0.72, 0.77, 0.81, mist * 0.7).lerp(Color(1.0, 0.97, 0.90, 1.0), sun)
