extends "res://game/cutscene/film/shot_flood_face.gd"
## 洪水那一夜，鏡 7：螢幕的光從他臉上掃過去，每掃一次，他就少記得一點。最後他還看著她，像在想她是誰。

const SWEEPS := [0.7, 2.1, 3.4, 4.6]      ## 每一道光從第幾秒開始
const TAKES := 0.85                       ## 掃過整張臉要多久
const TEAL := Vector3(0.38, 0.92, 1.30)

const EYES := Vector2(100, 376)           ## 眉眼那塊圖在臉上的位置

var _steps: Array[Sprite2D] = []          ## 眼神一步一步空掉的四張，後一張蓋過前一張


func _build() -> void:
	super()
	fade_out = true
	for i in SWEEPS.size():
		var step := plate(_man, "flood/face_blank_%d" % (i + 1), Vector2(128, 0) + EYES - ANCHOR)
		_man.move_child(step, i + 1)
		tune(step, {"nudge_count": 6, "nudge_at": [HEAD, CHIN, SHOULDER, EYE, FAR_EYE, BROW].map(within.bind(EYES))})
		_steps.append(step)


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
	_lids.visible = _lids.visible and gone <= 0.5
	# 眼神空掉以後，頭慢慢歪一點點，像在認人。
	_man.rotation = 0.014 * smoothstep(5.6, 7.2, t)
	var face := _face.material as ShaderMaterial
	for i in _steps.size():
		_steps[i].modulate.a = clampf(gone * _steps.size() - i, 0.0, 1.0)
		for key: String in ["nudge_by", "lit_color", "tint"]:
			tune(_steps[i], {key: face.get_shader_parameter(key)})
		tune(_steps[i], {"lit": within(LAMP, EYES)})
		_sweep(_steps[i], EYES, band, glare)
	_sweep(_face, Vector2.ZERO, band, glare)
	_sweep(_lids, LIDS, band, glare)
	tune(_room, {"tint": Vector3.ONE * (1.5 - 0.7 * glare)})


## 光帶是斜的：小圖貼在 corner，要換成它自己的那一列。
func _sweep(sprite: Sprite2D, corner: Vector2, band: float, glare: float) -> void:
	tune(sprite, {"sweep": Vector3(band - corner.y - 0.22 * corner.x, 190.0, 0.85 * glare), "sweep_color": TEAL})
