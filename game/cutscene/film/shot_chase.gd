extends FilmShot
## 鏡 2-1：屋頂上，送件的年輕人抱著箱子往前跑，收帳人舉著槍、槍口的燈照著他，在後面追。鏡頭跟著他跑。

const FEET := 870.0              ## 收帳人踩的那條線
const MAN_X := 330.0             ## 收帳人離左邊多遠
const MAN_SIZE := 1.42
const TORCH := Color(0.86, 0.93, 1.0)
const DECK := 2.6                ## 屋頂放大幾倍；s2_deck 的左右兩邊接得起來
const DECK_FEET := 420.0         ## 收帳人踩在 s2_deck 的哪一列
const RUN_SPEED := 1250.0        ## 屋頂往後退多快（畫面像素／秒）
const LEAN := -0.55              ## 鏡頭往右衝，雨看起來往左斜
const STEP := 0.31               ## 送件的人一步幾秒

## 他身上會各自晃的地方（s2_run 的像素：中心、半徑）：頭、箱子和手、衣襬、前面的大腿、後面的大腿。
const PARTS := [Vector4(930, 120, 190, 170), Vector4(1000, 370, 230, 200), Vector4(620, 400, 150, 110), Vector4(850, 620, 130, 170), Vector4(640, 640, 130, 170)]

var _sky: Sprite2D
var _deck: Sprite2D
var _behind: Node2D
var _man: Sprite2D
var _runner: Sprite2D


func _build() -> void:
	fade_out = false
	_sky = plate(self, "opening/s2_bg")
	tune(_sky, {"soft": 3.0})
	_sky.scale = Vector2.ONE * 3.5
	_deck = plate(self, "opening/s2_deck")
	tune(_deck, {"soft": 2.0})
	_deck.scale = Vector2.ONE * DECK
	_deck.region_enabled = true
	_deck.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_behind = Node2D.new()
	add_child(_behind)
	_man = plate(_behind, FilmChaser.ART)
	FilmChaser.dress(_man, MAN_SIZE)
	tune(_man, {"tint": Vector3(0.26, 0.32, 0.42), "soft": 1.5})
	sketch(_behind, _paint_splash)
	glowing_sketch(self, _paint_torches)
	sketch(self, func(canvas: Node2D, t: float) -> void: rain(canvas, t, 240, 0.25, Color(0.6, 0.72, 0.86, 0.30), 0, [], LEAN))
	_runner = plate(self, "opening/s2_run", Vector2.ZERO, Vector2(800, 620))   # 只拍上半身，腿在畫面外
	tune(_runner, {"nudge_count": PARTS.size(), "nudge_at": PARTS})
	sketch(self, _paint_front)


## 收帳人慢慢追近，中間被他拉開一點。
func _man_at(t: float) -> Vector2:
	return Vector2(MAN_X + 90.0 * smoothstep(0.0, 5.0, t) - 70.0 * sin(t * 0.9), FEET + _bob(t))


## 收帳人跑了幾個步伐：照實際跑過的地面算，腳才不會滑。
func _way(t: float) -> float:
	return (RUN_SPEED * t + _man_at(t).x) / (FilmChaser.SPAN * MAN_SIZE)


static func _bob(t: float) -> float:
	return 7.0 * sin(t * TAU / STEP * 0.5)


func _show(t: float) -> void:
	var bob := _bob(t)
	_sky.position = Vector2(-3290.0 - t * 40.0, -820.0 + bob * 0.4)
	var size := _deck.texture.get_size() if _deck.texture != null else Vector2.ONE
	_deck.region_rect = Rect2(t * RUN_SPEED / DECK, 0.0, FRAME.x / DECK + 2.0, size.y)
	_deck.position = Vector2(0.0, FEET - DECK_FEET * DECK + bob)
	FilmChaser.step(_man, _way(t))
	_man.position = _man_at(t)
	var beat := t * PI / STEP
	var hurry := smoothstep(3.6, 5.4, t)
	_runner.scale = Vector2.ONE * (1.5 + 0.06 * hurry)
	_runner.position = Vector2(1190.0 + 150.0 * hurry + 16.0 * sin(beat), 1120.0 - 34.0 * absf(sin(beat)))
	_runner.rotation = 0.035 * sin(beat) + 0.05 * hurry
	# 手電筒掃到他背上的時候，背後亮一下。
	var lit := exp(-pow((_aim(t) + 0.06) / 0.10, 2.0))
	tune(_runner, {"tint": Vector3(0.36, 0.44, 0.56).lerp(Vector3(0.72, 0.78, 0.86), lit * 0.8), "nudge_by": [
		Vector2(4.0 * sin(beat + 0.9), 9.0 * absf(sin(beat - 0.5))),
		Vector2(5.0 * sin(beat), 15.0 * absf(sin(beat - 0.9))),
		Vector2(-10.0 + 9.0 * sin(t * 13.0), 12.0 * sin(t * 13.0 - 1.1)),
		Vector2(30.0 * sin(beat), -26.0 * sin(beat)),
		Vector2(-30.0 * sin(beat), 26.0 * sin(beat))]})


## 手電筒往哪裡照（弧度，負的往上）：跑步的手在晃，光也跟著晃。
func _aim(t: float) -> float:
	return -0.10 + 0.07 * sin(t * 2.6) + FilmChaser.aim(_way(t))


## 腳踩進積水：每一步在落地的地方濺起幾滴，然後跟著屋頂往後退。
func _paint_splash(canvas: Node2D, t: float) -> void:
	var way := _way(t)
	var span := FilmChaser.SPAN * MAN_SIZE
	for land: float in FilmChaser.LANDS:
		var since := fposmod(way - land, 1.0)
		var age := since * span / RUN_SPEED
		var life := age / 0.42
		if life >= 1.0:
			continue
		var at := _man_at(t) + Vector2(FilmChaser.LAND_X * MAN_SIZE - since * span, 0.0)
		var salt := int(floor(way - land)) * 2 + int(land * 2.0)
		var color := Color(0.55, 0.70, 0.88, 0.60 * (1.0 - life))
		canvas.draw_set_transform(at, 0.0, Vector2(1.0, 0.2))
		for i in 3:                      # 水面的波紋斷斷續續，不是一個整圈
			var from := TAU * (i / 3.0 + 0.3 * pick(salt, i))
			canvas.draw_arc(Vector2.ZERO, 26.0 + 100.0 * sqrt(life), from, from + lerpf(0.5, 1.3, pick(salt, i + 5)), 12, Color(color, color.a * 0.4), 9.0 * (1.0 - life) + 2.0, true)
		canvas.draw_set_transform(Vector2.ZERO)
		for i in 22:                     # 水往前、往後兩邊噴，貼著地的快，往上的慢
			var side := -1.0 if i % 2 == 0 else 1.0
			var steep := pick(salt * 22 + i, 3)
			var go := Vector2(side * lerpf(460.0, 90.0, steep) - 60.0, -lerpf(130.0, 470.0, steep) * lerpf(0.7, 1.1, pick(salt * 22 + i, 4)))
			var tail := maxf(0.0, age - 0.05)
			var drop := at + go * age + Vector2(0.0, 1150.0 * age * age)
			if age < 0.015 or drop.y > at.y + 3.0:
				continue
			canvas.draw_line(at + go * tail + Vector2(0.0, 1150.0 * tail * tail), drop, Color(color, color.a * lerpf(0.4, 0.9, pick(i, 6))), lerpf(1.2, 3.2, pick(i, salt)), true)


func _paint_torches(canvas: Node2D, t: float) -> void:
	var lamp_at := _man_at(t) + FilmChaser.lamp(_way(t)) * MAN_SIZE
	beam(canvas, lamp_at, _aim(t), 1500.0, 0.13, Color(TORCH, 0.26))
	glow(canvas, lamp_at, 18.0, Color(TORCH, 1.0))
	glow(canvas, lamp_at, 70.0, Color(TORCH, 0.16))


func _paint_front(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 110, 0.9, Color(0.70, 0.82, 0.95, 0.34), 40, [], LEAN)
	near_drops(canvas, t, 5, Color(0.72, 0.82, 0.94, 0.16))
