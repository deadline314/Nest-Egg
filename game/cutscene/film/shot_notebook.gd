extends FilmShot
## 凜的存錢本（NE-685）：兩手拿著看 27,400，右手離開去拿筆，一筆一筆寫 800、停一下、劃掉、在旁邊寫「明早」。
## 字是手寫的筆畫（data/films/notebook_strokes.json），照著紙上的橫線彎；寫的時候筆尖就在筆劃的最前面。

const STROKES := "res://data/films/notebook_strokes.json"
const TAKE_PEN := 2.0            ## 右手離開本子：這一格直接換圖
const FIRST := 2.75               ## 第一筆什麼時候碰到紙
const PICTURE := 1.25            ## 圖是 1536×864，畫面是 1920×1080
const RULE := 34.0               ## 紙上兩條橫線的距離（圖的像素）
const OLD_INK := Color(0.30, 0.31, 0.42, 0.62)
const INK := Color(0.13, 0.14, 0.23, 0.90)
const NIB := Vector2(1.0, 11.0)
const LIFT := Vector2(5.0, -13.0)
## 早就寫在上面的：[字, 右頁, 離書脊多遠, 第幾條線, 字高, 墨色]
const OLD := [
	["3,200", false, 352.0, 1, 25.0, OLD_INK], ["8,900", false, 349.0, 2, 25.0, OLD_INK], ["14,000", false, 353.0, 3, 25.0, OLD_INK],
	["19,600", false, 348.0, 4, 25.0, OLD_INK], ["25,300", false, 351.0, 5, 25.0, OLD_INK], ["27,400", true, 74.0, 4, 54.0, INK],
]
## 現在寫的：[字, 離書脊多遠, 第幾條線, 字高, 寫之前停幾秒, 一筆的速度（像素／秒）]
const WRITE := [["800", 78.0, 7, 54.0, 0.0, 300.0], ["800_strike", 78.0, 7, 54.0, 0.75, 420.0], ["明早", 232.0, 7, 50.0, 0.45, 330.0]]
const HOP := 0.075               ## 兩筆之間筆離開紙多久

static var _edge: GradientTexture2D

var _camera: Node2D
var _held: Sprite2D
var _page: Sprite2D
var _hand: Sprite2D
var _shade: Sprite2D
var _writing: Array[Dictionary] = []     ## {line, points, from, to}


func _build() -> void:
	_camera = Node2D.new()
	add_child(_camera)
	var picture := Node2D.new()
	picture.scale = Vector2.ONE * PICTURE
	_camera.add_child(picture)
	_page = plate(picture, "notebook/page")
	_held = plate(picture, "notebook/two_hands")
	var file := load(STROKES) as JSON if ResourceLoader.exists(STROKES) else null
	if file == null or not file.data is Dictionary:
		push_error("[Film] 讀不到筆畫 %s，本子上不會有字" % STROKES)
	else:
		_put_words(picture, file.data)
	_shade = plate(picture, "notebook/pen_hand", Vector2.ZERO, NIB)
	tune(_shade, {"tint": Vector3.ZERO, "soft": 9.0})
	_shade.modulate.a = 0.30
	_hand = plate(picture, "notebook/pen_hand", Vector2.ZERO, NIB)


func _put_words(parent: Node, strokes: Dictionary) -> void:
	for word: Array in OLD:
		for stroke: Dictionary in strokes.get(word[0], []):
			_pen_line(parent, stroke, word[4], word[5]).points = _on_page(stroke, word[1], word[2], word[3], word[4])
	var clock := FIRST
	for word: Array in WRITE:
		clock += word[4]
		for stroke: Dictionary in strokes.get(word[0], []):
			var points := _on_page(stroke, true, word[1], word[2], word[3])
			var long := 0.0
			for i in range(1, points.size()):
				long += points[i].distance_to(points[i - 1])
			var takes := maxf(long / float(word[5]), 0.05)
			_writing.append({"line": _pen_line(parent, stroke, word[3], INK), "points": points, "from": clock, "to": clock + takes})
			clock += takes + HOP
	if clock > seconds - 0.8:
		push_error("[Film] 存錢本寫到 %.1f 秒，鏡頭只有 %.1f 秒" % [clock, seconds])


static func _pen_line(parent: Node, stroke: Dictionary, high: float, ink: Color) -> Line2D:
	var line := Line2D.new()
	line.width = high * 0.092 * float(stroke["width"])
	line.default_color = ink
	line.texture = _ink_edge()
	line.texture_mode = Line2D.LINE_TEXTURE_STRETCH
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	parent.add_child(line)
	return line


## 墨線兩邊往外淡掉，不會有鋸齒。
static func _ink_edge() -> GradientTexture2D:
	if _edge == null:
		_edge = GradientTexture2D.new()
		_edge.width = 4
		_edge.height = 32
		_edge.fill_to = Vector2(0.0, 1.0)
		_edge.gradient = Gradient.new()
		_edge.gradient.offsets = PackedFloat32Array([0.0, 0.26, 0.74, 1.0])
		_edge.gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	return _edge


## 筆畫放到紙上：左頁往外翹，右頁往外翹得少一點，橫線靠近書脊時往下彎。
static func _on_page(stroke: Dictionary, right: bool, out: float, rule: int, high: float) -> PackedVector2Array:
	var placed := PackedVector2Array()
	for point: Array in stroke["points"]:
		var along := out + float(point[0]) * high * (1.0 if right else -1.0)
		var down := rule * RULE + float(point[1]) * high
		var spine := 746.0 - down * 0.067
		if right:
			placed.append(Vector2(spine + along, 130.0 + down * 0.96 + 0.083 * (372.0 - along) + 24.0 * exp(-along / 34.0)))
		else:
			placed.append(Vector2(spine - along, 142.0 + down - 0.157 * (along - 205.0) + 34.0 * exp(-along / 32.0)))
	return placed


func _show(t: float) -> void:
	var near := smoothstep(0.0, seconds, t)
	var zoom := lerpf(1.02, 1.36, near)
	var focus := Vector2(lerpf(960.0, 1130.0, near), lerpf(530.0, 465.0, near))
	_camera.scale = Vector2.ONE * zoom
	_camera.position = (FRAME * 0.5 - focus * zoom).clamp(FRAME - FRAME * zoom, Vector2.ZERO)
	_held.visible = t < TAKE_PEN
	_hand.visible = t >= TAKE_PEN
	_shade.visible = _hand.visible
	var nib := Vector2.INF
	var up := 1.0
	for i in _writing.size():
		var stroke := _writing[i]
		var points: PackedVector2Array = stroke["points"]
		var from: float = stroke["from"]
		var to: float = stroke["to"]
		var line: Line2D = stroke["line"]
		var done := clampf((t - from) / (to - from), 0.0, 1.0)
		var last := (points.size() - 1) * done
		var whole := int(last)
		var drawn := points.slice(0, whole + 1)
		if whole + 1 < points.size():
			drawn.append(points[whole].lerp(points[whole + 1], last - whole))
		line.points = drawn
		line.visible = t > from
		if t < from:
			# 筆還在路上：第一筆從畫面右下角進來，之後從上一筆的尾巴移過來。
			var before: PackedVector2Array = _writing[i - 1]["points"] if i > 0 else PackedVector2Array([points[0] + Vector2(330.0, 420.0)])
			var left: float = _writing[i - 1]["to"] if i > 0 else TAKE_PEN
			var way := smoothstep(maxf(left, from - 0.55), from, t)
			nib = before[-1].lerp(points[0], way)
			up = sin(PI * clampf((t - left) / (from - left), 0.0, 1.0)) if i > 0 else 1.0 - way
			break
		if t <= to:
			nib = drawn[-1]
			up = 0.0
			break
	if nib == Vector2.INF and not _writing.is_empty():
		up = smoothstep(0.0, 0.5, t - float(_writing[-1]["to"]))
		nib = (_writing[-1]["points"] as PackedVector2Array)[-1] + Vector2(26.0, 34.0) * up
	_hand.position = nib + LIFT * up
	_hand.rotation = 0.03 * sin(t * 2.1) * (0.4 + up)
	_shade.position = nib + Vector2(-9.0, 16.0) + Vector2(-10.0, 14.0) * up     # 燈在右上
	_shade.rotation = _hand.rotation
