class_name SongBookPages
extends Node2D
## 攤開的點歌簿（NE-614 第六章）：右邊一疊翻到左邊，每一張都是彎的、有正反面，離檯燈近的亮。
## 每個禮拜五都是同一個人寫的同一頁，只有「點給」那格塗掉的筆畫不同：翻得快，前幾頁還留在眼睛裡，疊起來的字就看得出來。
## 紙上的字先印成一張大圖（_Faces），翻的時候字跟著紙彎。

const ART := "res://art/minigames/counter/"
## 簿子的圖一個像素在畫面上多大。
const SHRINK := 0.255
## 書背在圖上的 x；單頁的圖從哪裡裁出來的（art_src/minigames/counter/song_book/build.py）。
const FOLD := 800.0
const FRONT := Rect2(798, 53, 543, 779)
const BACK := Rect2(260, 53, 541, 779)
## 表格在單頁圖上：標籤從哪裡開始、直線、右邊到哪裡。
const FRONT_COLUMNS := Vector3(38, 141, 496)
const BACK_COLUMNS := Vector3(46, 149, 508)
const RULES: Array[float] = [103.4, 195.9, 288.3, 380.8, 658.1]
const SLIP_COLUMNS := Vector3(29, 131, 486)
const SLIP_RULES: Array[float] = [46.2, 138.7, 231.1, 323.6, 600.9]
const ACROSS := 12
const DOWN := 6
## 手捏在紙上的哪裡（0～1）。
const GRIP := Vector2(0.8, 0.925)
## 檯燈的光落在桌上的哪裡，近的和遠的紙各多亮。
const LAMP := Vector2(64, 150)
const NEAR := Color(0.98, 0.92, 0.79)
const FAR := Color(0.6, 0.54, 0.46)
const FALL := Vector2(110, 520)
## 前一頁在眼睛裡留多久：慢慢翻、翻得快。
const LINGER := Vector2(0.1, 0.5)
## 翻得快的時候，現在這一頁只算這麼重。
const FRESH := 0.45
const FRIDAYS := 8

var leaves := 24
## 右邊最上面是第幾張。
var top := 0
## 手捏著的那一張翻到哪裡（0 平放在右邊～1 平放在左邊）；負的是沒有捏。
var held := -1.0
## 放手以後還在翻的：x 第幾張、y 放手時翻到哪裡、z 放手後過了多少（0～1）。
var flying: Array[Vector3] = []
## 翻得多快（0～1）。
var rush := 0.0
var _landed := -1
var _now := 0.0
## 最近翻過去的幾頁各是什麼時候離開的。
var _left_at: Dictionary[int, float] = {}
var _book: Texture2D
var _faces: ViewportTexture
var _cell := Vector2.ZERO
var _sheet_size := Vector2.ZERO
var _others := 1


func setup(spec: Dictionary) -> void:
	leaves = int(spec["leaves"])
	_book = load(ART + "request_open.webp") as Texture2D
	var faces := _Faces.new()
	faces.spec = spec
	_others = (spec["others"] as Array).size()
	_cell = (Vector2(FRONT.size) * SHRINK * _Faces.FINE).ceil() + Vector2(2, 2)
	faces.cell = _cell
	_faces = _print_once(faces, Vector2i(_cell * Vector2(maxi(FRIDAYS, _others), 2)))
	_sheet_size = _faces.get_size()


## 夾在最後面的那張單子。
func slip_picture(spec: Dictionary) -> ViewportTexture:
	var face := _Faces.new()
	face.spec = spec
	face.slip = true
	return _print_once(face, Vector2i((Vector2(505, 633) * SHRINK * _Faces.FINE).ceil()))


func _print_once(what: Node2D, size: Vector2i) -> ViewportTexture:
	var view := SubViewport.new()
	view.transparent_bg = true
	view.size = size
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.add_child(what)
	add_child(view)
	return view.get_texture()


static func light_at(at: Vector2) -> Color:
	return NEAR.lerp(FAR, smoothstep(FALL.x, FALL.y, at.distance_to(LAMP)))


## 放手：剩下的自己翻過去。
func let_go() -> void:
	flying.append(Vector3(top, held, 0.0))
	_left_at[top] = _now
	held = -1.0
	top += 1


## 右邊平放著看得到的是第幾張：捏起來的那一張底下是下一張。
func page_under() -> int:
	return top + int(held >= 0.0)


func advance(delta: float, fall: float) -> bool:
	_now += delta
	var landed := false
	for i in range(flying.size() - 1, -1, -1):
		flying[i].z += delta / fall
		if flying[i].z >= 1.0:
			_landed = maxi(_landed, int(flying[i].x))
			flying.remove_at(i)
			landed = true
	queue_redraw()
	return landed


## 手捏著的那一點在哪裡（和這個節點同一個座標）。
func grip_at(turn: float) -> Vector2:
	return _point(turn, GRIP.x, GRIP.y)


## 這一頁左上角在哪裡。
static func page_corner(right: bool) -> Vector2:
	return (FRONT.position if right else BACK.position) * SHRINK


## 紙上一點翻到 turn 時在畫面的哪裡：u 從書背往外、v 從上往下。手先提起下面那個角，外緣走在前面；放手之後換書背那邊先倒。
func _point(turn: float, u: float, v: float) -> Vector2:
	var wide := FRONT.size.x * SHRINK
	var swing := sin(PI * turn)
	var here := clampf(turn + 0.1 * (v - 0.5) * swing, 0.0, 1.0)
	var bend := lerpf(1.1, -0.8, smoothstep(0.2, 0.75, here)) * swing
	var along := Vector2.ZERO
	var steps := maxi(1, ceili(u * ACROSS))
	for i in steps:
		var part := u / steps
		along += Vector2.from_angle(_angle(here, bend, part * (i + 0.5))) * part * wide
	var tall := FRONT.size.y * SHRINK
	var at := Vector2(FOLD * SHRINK + along.x, FRONT.position.y * SHRINK + tall * v)
	# 離桌面越高離眼睛越近：往外放大一點，也往上移一點。
	return at + (at - Vector2(FOLD * SHRINK, tall * 0.5)) * along.y * 0.0011 - Vector2(0.0, along.y * 0.2)


static func _angle(here: float, bend: float, u: float) -> float:
	return clampf(PI * here + bend * (u - 0.45), 0.0, PI)


func _draw() -> void:
	if _book == null or _faces == null:
		return
	if _landed >= 0:
		_draw_flat(false, 1, _landed % _others)
	else:
		_draw_flat(false, 1, _others - 1)
	var under := page_under()
	if under < leaves:
		for seen in _in_the_eye(under):
			_draw_flat(true, 0, int(seen.x) % FRIDAYS, seen.y)
	# 右半邊越早翻的越上面，左半邊越晚翻的越上面。
	var order := flying.duplicate()
	order.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x > b.x)
	for leaf: Vector3 in order:
		if turn_of(leaf) < 0.5:
			draw_leaf(self, int(leaf.x), turn_of(leaf))
	order.reverse()
	for leaf: Vector3 in order:
		if turn_of(leaf) >= 0.5:
			draw_leaf(self, int(leaf.x), turn_of(leaf))


## 看著 page 的時候，前幾頁還留在眼睛裡：按離開多久加權平均，同樣的地方不變，塗掉的筆畫互相沖淡。
## 回傳（第幾張、疊上去的濃度），照這個順序畫。
func _in_the_eye(page: int) -> Array[Vector2]:
	var seen: Array[Vector2] = []
	var total := 0.0
	for before in range(maxi(0, page - 8), page + 1):
		var weight := lerpf(1.0, FRESH, rush) if before == page else exp(-(_now - _left_at.get(before, -INF)) / lerpf(LINGER.x, LINGER.y, rush))
		if weight >= 0.04:
			total += weight
			seen.append(Vector2(before, weight / total))
	return seen


static func turn_of(leaf: Vector3) -> float:
	return lerpf(leaf.y, 1.0, 1.0 - pow(1.0 - leaf.z, 1.6))


func _face(row: int, column: int) -> Rect2:
	return Rect2(_cell * Vector2(column, row) + Vector2.ONE, _cell - Vector2(2, 2))


func _draw_flat(right: bool, row: int, column: int, strength := 1.0) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var corner := page_corner(right)
	var size := (FRONT.size if right else BACK.size) * SHRINK
	var from := _face(row, column)
	for y in DOWN + 1:
		for x in ACROSS + 1:
			var at := Vector2(x / float(ACROSS), y / float(DOWN))
			points.append(corner + at * size)
			colors.append(Color(light_at(position + points[-1]), strength))
			uvs.append((from.position + at * from.size) / _sheet_size)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _grid(0, ACROSS), points, colors, uvs, PackedInt32Array(), PackedFloat32Array(), _faces.get_rid())


static func _grid(first: int, last: int) -> PackedInt32Array:
	var indices := PackedInt32Array()
	for x in range(first, last):
		for y in DOWN:
			var a := y * (ACROSS + 1) + x
			indices.append_array([a, a + 1, a + ACROSS + 1, a + 1, a + ACROSS + 2, a + ACROSS + 1])
	return indices


## 正在翻的一張：看得到正面的那幾條用正面的字，翻過去的用背面的；底下先畫它的影子。
func draw_leaf(on: CanvasItem, leaf: int, turn: float) -> void:
	var points := PackedVector2Array()
	var shade := PackedVector2Array()
	var colors := PackedColorArray()
	var backs := PackedVector2Array()
	var back := _face(1, leaf % _others)
	var swing := sin(PI * turn)
	var bend := lerpf(1.1, -0.8, smoothstep(0.2, 0.75, turn)) * swing
	var turned := ACROSS
	for y in DOWN + 1:
		for x in ACROSS + 1:
			var u := x / float(ACROSS)
			var v := y / float(DOWN)
			var at := _point(turn, u, v)
			points.append(at)
			shade.append(at + Vector2(9.0, 7.0) * swing * u)
			# 剛提起來的正面朝著檯燈；翻過去的背面先背光，落下來才亮。
			var angle := _angle(turn, bend, u)
			var lit := 1.0 + 0.1 * sin(angle) if angle < PI * 0.5 else lerpf(0.58, 1.0, smoothstep(PI * 0.5, PI, angle))
			colors.append(Color(light_at(position + at) * lit, 1.0))
			backs.append((back.position + Vector2(1.0 - u, v) * back.size) / _sheet_size)
			if y == 0 and angle > PI * 0.5:
				turned = mini(turned, x)
	var item := on.get_canvas_item()
	if swing > 0.02:
		var dark := PackedColorArray()
		dark.resize(shade.size())
		dark.fill(Color(0.05, 0.03, 0.02, 0.2 * swing))
		RenderingServer.canvas_item_add_triangle_array(item, _grid(0, ACROSS), shade, dark)
	if turned > 0:
		for seen in _in_the_eye(leaf):
			var front := _face(0, int(seen.x) % FRIDAYS)
			var fronts := PackedVector2Array()
			var faint := PackedColorArray()
			for i in points.size():
				fronts.append((front.position + Vector2(i % (ACROSS + 1) / float(ACROSS), i / (ACROSS + 1) / float(DOWN)) * front.size) / _sheet_size)
				faint.append(Color(colors[i], seen.y))
			RenderingServer.canvas_item_add_triangle_array(item, _grid(0, turned), points, faint, fronts, PackedInt32Array(), PackedFloat32Array(), _faces.get_rid())
	if turned < ACROSS:
		RenderingServer.canvas_item_add_triangle_array(item, _grid(turned, ACROSS), points, colors, backs, PackedInt32Array(), PackedFloat32Array(), _faces.get_rid())


## 每一頁的紙和字。
class _Faces:
	extends Node2D
	const FINE := 3.0
	const LABEL := 10
	const HAND := 15
	const LETTER := 38
	const INK := Color("20263a")
	const PRINT := Color(0.27, 0.22, 0.2, 0.95)
	var spec: Dictionary
	var cell := Vector2.ZERO
	var slip := false
	var _scale := SHRINK * FINE
	## 印完以前要留著：圖先放掉的話，紙會變成一片空白。
	var _papers: Array[Texture2D] = []

	func _draw() -> void:
		if slip:
			_paper("request_slip.webp", Vector2.ZERO)
			_form(Vector2.ZERO, SLIP_COLUMNS, SLIP_RULES, spec["friday"], 3)
			_cross_out(Vector2.ZERO, SLIP_COLUMNS, SLIP_RULES, 40, 2)
			return
		for i in FRIDAYS:
			var at := Vector2(i * cell.x + 1.0, 1.0)
			_paper("request_page_front.webp", at)
			_form(at, FRONT_COLUMNS, RULES, spec["friday"], 3)
			_cross_out(at, FRONT_COLUMNS, RULES, i, 2)
		for i in (spec["others"] as Array).size():
			var at := Vector2(i * cell.x + 1.0, cell.y + 1.0)
			_paper("request_page_back.webp", at)
			_form(at, BACK_COLUMNS, RULES, spec["others"][i], 50 + i * 17)

	func _paper(file: String, at: Vector2) -> void:
		var art := load(ART + file) as Texture2D
		if art != null:
			_papers.append(art)
			draw_texture_rect(art, Rect2(at, art.get_size() * _scale), false)

	func _form(at: Vector2, columns: Vector3, rules: Array[float], entry: Dictionary, seed_of: int) -> void:
		var printed := Typography.font(&"body")
		var hand := Typography.font(LedgerBook.HAND_FONT_ROLE)
		var room := (columns.z - columns.y) * _scale - 8.0 * FINE
		var keys: Array[String] = ["time", "song", "from", "to"]
		for i in keys.size():
			var floor_y := at.y + rules[i + 1] * _scale if i < 3 else at.y + (rules[3] + 92.5) * _scale
			draw_string(printed, Vector2(at.x + columns.x * _scale, floor_y - 7.0 * FINE), RecorderLoop.local(spec["form"][keys[i]]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(LABEL * FINE), PRINT)
			if not entry.has(keys[i]):
				continue
			var lines := RecorderLoop.local(entry[keys[i]]).split("\n")
			var px := int(HAND * FINE)
			while px > 18 and Array(lines).any(func(line: String) -> bool: return LedgerBook.hand_width(hand, line, px) > room):
				px -= 1
			for n in lines.size():
				LedgerBook.handwrite(self, hand, lines[n], Vector2(at.x + columns.y * _scale + 6.0 * FINE, floor_y - 6.0 * FINE + n * px * 1.3), px, Color(INK, 0.92), seed_of + i * 7 + n * 3)

	## 每次都寫一樣的字，再用不一樣的線塗掉。
	func _cross_out(at: Vector2, columns: Vector3, rules: Array[float], variant: int, passes: int) -> void:
		var font := Typography.font(LedgerBook.HAND_FONT_ROLE)
		var letter := RecorderLoop.local(spec["friday"]["letter"])
		var px := int(LETTER * FINE)
		while px > 30 and LedgerBook.hand_width(font, letter, px) > (columns.z - columns.y) * _scale - 24.0 * FINE:
			px -= 1
		var wide := LedgerBook.hand_width(font, letter, px)
		var middle := at + Vector2((columns.y + columns.z) * 0.5, (rules[3] + rules[4]) * 0.5) * _scale
		LedgerBook.handwrite(self, font, letter, middle + Vector2(-wide * 0.5, px * 0.38), px, Color(INK, 0.95), 9)
		var half := Vector2(wide * 0.5 + 5.0 * FINE, px * 0.5)
		for turn in passes:
			var salt := variant * 13 + turn * 5
			var tilt := (LedgerBook.hash_of(salt, 2.0) - 0.5) * 0.9 + (0.5 if turn == 1 else 0.0)
			var line := PackedVector2Array()
			var rows := 9 + int(LedgerBook.hash_of(salt, 4.0) * 3.0)
			for i in rows * 2:
				var side := -1.0 if i % 2 == 0 else 1.0
				var down := (i / float(rows * 2 - 1)) * 2.0 - 1.0 + (LedgerBook.hash_of(salt + i, 6.0) - 0.5) * 0.14
				var reach := 0.82 + LedgerBook.hash_of(salt + i, 9.0) * 0.3
				line.append(middle + (Vector2(side * reach, down) * half).rotated(tilt * 0.5))
			draw_polyline(_rounded(line), Color(INK, 0.9), 1.5 * FINE, true)

	## 筆轉回來的地方是圓的。
	static func _rounded(line: PackedVector2Array) -> PackedVector2Array:
		var curve := Curve2D.new()
		for i in line.size():
			var away := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]) * 0.22
			curve.add_point(line[i], -away, away)
		return curve.tessellate(4, 6.0)
