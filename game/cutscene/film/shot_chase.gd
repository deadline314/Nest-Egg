extends FilmShot
## 鏡 2-1：屋頂上，送件的年輕人抱著箱子往前跑，兩個收帳人拿手電筒在後面追。鏡頭跟著他跑。

const FEET := 870.0              ## 收帳人踩的那條線
const CELL := Vector2(420, 440)
const CYCLE := 0.52              ## 收帳人跑一個來回幾秒
const CHASERS := [["opening/s2_gunner", 390.0, 1.42, 0.0], ["opening/s2_brute", 60.0, 1.62, 0.37]]   ## [圖, 離左邊多遠, 大小, 步伐錯開多少]
const LAMP := Vector2(94.0, -248.0)      ## 槍口下面那盞燈；只有拿槍的人有光，旁邊那個用跑的
const TORCH := Color(0.86, 0.93, 1.0)
const DECK := 2.6                ## 屋頂放大幾倍；s2_deck 的左右兩邊接得起來
const DECK_FEET := 420.0         ## 收帳人踩在 s2_deck 的哪一列
const RUN_SPEED := 960.0         ## 屋頂往後退多快（畫面像素／秒）
const LEAN := -0.55              ## 鏡頭往右衝，雨看起來往左斜
const STEP := 0.31               ## 送件的人一步幾秒

## 他身上會各自晃的地方（s2_run 的像素：中心、半徑）：頭、箱子和手、衣襬、前面的大腿、後面的大腿。
const PARTS := [Vector4(930, 120, 190, 170), Vector4(1000, 370, 230, 200), Vector4(620, 400, 150, 110), Vector4(850, 620, 130, 170), Vector4(640, 640, 130, 170)]

var _sky: Sprite2D
var _deck: Sprite2D
var _behind: Node2D
var _men: Array[Sprite2D] = []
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
	for man: Array in CHASERS:
		var sprite := plate(_behind, man[0])
		sprite.region_enabled = true
		sprite.offset = Vector2(-CELL.x * 0.5, -CELL.y + 24.0)
		sprite.scale = Vector2.ONE * float(man[2])
		tune(sprite, {"tint": Vector3(0.20, 0.25, 0.33), "soft": 2.0})
		_men.append(sprite)
	glowing_sketch(self, _paint_torches)
	sketch(self, func(canvas: Node2D, t: float) -> void: rain(canvas, t, 240, 0.25, Color(0.6, 0.72, 0.86, 0.30), 0, [], LEAN))
	_runner = plate(self, "opening/s2_run", Vector2.ZERO, Vector2(800, 620))   # 只拍上半身，腿在畫面外
	tune(_runner, {"nudge_count": PARTS.size(), "nudge_at": PARTS})
	sketch(self, _paint_front)


## 收帳人慢慢追近，中間被他拉開一點。
func _man_at(index: int, t: float) -> Vector2:
	var man: Array = CHASERS[index]
	return Vector2(man[1] + 90.0 * smoothstep(0.0, 5.0, t) - 70.0 * sin(t * 0.9 + index), FEET + 26.0 * index)


func _show(t: float) -> void:
	var bob := 7.0 * sin(t * TAU / STEP * 0.5)
	_sky.position = Vector2(-3290.0 - t * 40.0, -820.0 + bob * 0.4)
	var size := _deck.texture.get_size() if _deck.texture != null else Vector2.ONE
	_deck.region_rect = Rect2(t * RUN_SPEED / DECK, 0.0, FRAME.x / DECK + 2.0, size.y)
	_deck.position = Vector2(0.0, FEET - DECK_FEET * DECK + bob)
	for i in _men.size():
		var frame := int(fposmod(t / CYCLE + float(CHASERS[i][3]), 1.0) * 12.0)
		_men[i].region_rect = Rect2(Vector2(frame % 6, frame / 6) * CELL, CELL)
		_men[i].position = _man_at(i, t)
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
	return -0.06 + 0.13 * sin(t * 2.6) + 0.03 * sin(t * 12.0)


func _paint_torches(canvas: Node2D, t: float) -> void:
	var lamp_at := _man_at(0, t) + LAMP * float(CHASERS[0][2])
	beam(canvas, lamp_at, _aim(t), 1500.0, 0.13, Color(TORCH, 0.26))
	glow(canvas, lamp_at, 18.0, Color(TORCH, 1.0))
	glow(canvas, lamp_at, 70.0, Color(TORCH, 0.16))


func _paint_front(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 110, 0.9, Color(0.70, 0.82, 0.95, 0.34), 40, [], LEAN)
	near_drops(canvas, t, 5, Color(0.72, 0.82, 0.94, 0.16))
