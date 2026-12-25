extends "res://game/cutscene/film/shot_flood_face.gd"
## 洪水那一夜，鏡 7：螢幕的光從他臉上掃過去，每掃一次，他就少記得一點。最後他還看著她，像在想她是誰。

const SWEEPS := [0.7, 2.1, 3.4, 4.6]      ## 每一道光從第幾秒開始
const TAKES := 0.85                       ## 掃過整張臉要多久
const TEAL := Vector3(0.38, 0.92, 1.30)

var _empty: Sprite2D


func _build() -> void:
	super()
	fade_out = true
	_empty = plate(_man, "flood/face_blank", Vector2(128, 0) - ANCHOR)
	_man.move_child(_empty, 1)
	tune(_empty, {"nudge_count": 6, "nudge_at": [HEAD, CHIN, SHOULDER, EYE, FAR_EYE, BROW]})


func _show(t: float) -> void:
	var gone := 0.0
	var band := 0.0
	var glare := 0.0
	for start: float in SWEEPS:
		var into := (t - start) / TAKES
		gone += smoothstep(0.35, 0.75, into) / SWEEPS.size()
		if into > 0.0 and into < 1.0:
			band = lerpf(1250.0, 60.0, into)
			glare = sin(PI * into)
	_pose(t + 2.0, 1.0, 0.0, 1.0 - 0.55 * gone)
	_empty.modulate.a = gone
	# 眼神空掉以後，頭慢慢歪一點點，像在認人。
	_man.rotation = 0.014 * smoothstep(5.6, 7.2, t)
	var face := _face.material as ShaderMaterial
	for key: String in ["nudge_by", "lit", "lit_color", "tint"]:
		tune(_empty, {key: face.get_shader_parameter(key)})
	for sprite: Sprite2D in [_face, _empty]:
		tune(sprite, {"sweep": Vector3(band, 190.0, 0.85 * glare), "sweep_color": TEAL})
	tune(_room, {"tint": Vector3.ONE * (1.5 - 0.7 * glare)})
