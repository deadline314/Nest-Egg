extends FilmShot
## 鏡 7：屋頂上傳來槍聲。她抬頭看，下一秒整個人往上跳出去。

const SHOTS_AT := [0.55, 0.92]
const GO := 1.9
const TITLE := 4.0               ## 片名什麼時候出來；人已經跳到上面去了
const SKY := Vector2(960, 300)

var _alley: Sprite2D
var _rin: Sprite2D
var _flash: Sprite2D
var _title: Label


func _build() -> void:
	fade_out = false
	_alley = plate(self, "opening/s7_up", Vector2.ZERO, SKY)
	_flash = lamp(self, SKY + Vector2(-60, -120), Vector2(620, 300), Color(1.0, 0.72, 0.4))
	_rin = plate(self, "opening/s7_leap", Vector2.ZERO, Vector2(430, 740))
	sketch(self, _paint_rain)
	# 和主選單同一個片名：同樣的字、同樣的漸層。
	_title = UiKit.pixel("NEST EGG", 192, UiStyle.color(&"accent"), HORIZONTAL_ALIGNMENT_CENTER)
	_title.material = UiStyle.title_material()
	_title.position = Vector2(0.0, 430.0)
	_title.size = Vector2(FRAME.x, 220.0)
	add_child(_title)


func _show(t: float) -> void:
	var rise := maxf(t - GO, 0.0)
	var climb := smoothstep(0.0, 2.7, rise)
	_alley.scale = Vector2.ONE * (1.04 + 0.02 * t + 0.55 * climb)
	_alley.position = SKY + Vector2(5.0 * sin(t * 1.1), 0.0)
	tune(_alley, {"blur_centre": SKY / FRAME, "blur": 0.10 * smoothstep(0.0, 0.25, rise) * smoothstep(1.6, 0.6, rise)})
	_title.modulate.a = smoothstep(TITLE, TITLE + 0.9, t)
	var flash := 0.0
	for shot: float in SHOTS_AT:
		if t >= shot:
			flash += exp(-(t - shot) * 22.0)
	_flash.modulate.a = 0.20 * flash
	# 從鏡頭旁邊竄上去：一開始很大很快，越跳越小。
	var along := 1.0 - pow(1.0 - clampf(rise / 2.2, 0.0, 1.0), 2.6)
	_rin.visible = rise > 0.0
	_rin.position = Vector2(620.0, 1750.0).lerp(Vector2(1000.0, 380.0), along) + Vector2(-90.0 * sin(PI * along), 0.0)
	_rin.scale = Vector2.ONE * lerpf(1.15, 0.24, pow(along, 0.8))
	_rin.rotation = lerpf(0.16, -0.05, along)
	tune(_rin, {"tint": Vector3(0.70, 0.78, 0.92).lerp(Vector3(0.34, 0.40, 0.52), along)})


## 雨從正上方掉下來，往四周散開。
func _paint_rain(canvas: Node2D, t: float) -> void:
	for i in 230:
		var life := lerpf(0.5, 1.1, pick(i, 1))
		var turn := t / life + pick(i, 2)
		var at := i + int(floorf(turn)) * 409
		var age := fposmod(turn, 1.0)
		var way := Vector2.from_angle(pick(at, 3) * TAU)
		var reach := 50.0 * exp(age * 3.4)
		canvas.draw_line(SKY + way * reach, SKY + way * reach * lerpf(1.10, 1.24, pick(i, 4)), Color(0.66, 0.78, 0.92, 0.20 * smoothstep(0.1, 0.8, age)), 0.8 + age * age * 2.4, true)
