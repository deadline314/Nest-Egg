class_name DeckLook
extends RefCounted
## 一種地方的架子外觀（BG-160）：從圖集切出一塊一塊來拼，寬度不同也不會被拉長。
## 哪張地圖用哪一種寫在 data/environment/deck_looks.json；圖缺了或資料壞了就退回原本的鋼架並記錄。

const PATH := "res://data/environment/deck_looks.json"
const ART := "res://art/environment/decks/%s.png"
## 一個世界像素是圖上幾個像素；下面每一塊的位置是世界像素（和 tools/assets/build_decks.py 的 PIECES 相同）。
const PX := 8.0
const RUN := Rect2(0, 0, 96, 14)
const LEFT := Rect2(0, 16, 10, 14)
const RIGHT := Rect2(12, 16, 10, 14)
const BRACE := Rect2(24, 16, 20, 22)
const FOOT := Rect2(46, 16, 18, 10)
const CAP := Rect2(66, 16, 14, 6)
const POST := Rect2(0, 40, 10, 32)
const HANGER := Rect2(12, 40, 6, 32)
const STAIN := Rect2(24, 40, 16, 36)
## 斜撐圖上鎖牆的那一點，與鏽水從斜撐頂端下面多少開始流。
const BRACE_ANCHOR := 4.0
const STAIN_TOP := 18.0
## 架子落在牆上的影子。
const SHADOW := Color(0.0, 0.0, 0.0, 0.34)
const SHADOW_OFFSET := Vector2(3.0, 4.0)

static var _data: Dictionary = {}

## 離地幾格以內改用自己站著的柱子（0＝能鎖牆就鎖牆）。
var stand_tiles := 0
var _path := ""
var _texture: Texture2D


## 這張地圖的架子外觀；沒有指定或缺圖回傳 null（用原本的鋼架）。
static func for_theme(theme: EnvironmentTheme) -> DeckLook:
	if theme == null:
		return null
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if typeof(parsed) != TYPE_DICTIONARY or typeof(parsed.get("maps")) != TYPE_DICTIONARY or typeof(parsed.get("looks")) != TYPE_DICTIONARY:
			push_error("[DeckLook] %s 讀不到 maps 與 looks，架子都用原本的鋼架" % PATH)
			parsed = {"maps": {}, "looks": {}}
		_data = parsed
	var id := str(_data["maps"].get(theme.resource_path.get_file().get_basename(), ""))
	if id.is_empty():
		return null
	var entry: Variant = _data["looks"].get(id)
	if typeof(entry) != TYPE_DICTIONARY or not ResourceLoader.exists(ART % id):
		push_error("[DeckLook] %s 的架子外觀「%s」沒有資料或沒有圖（%s），改用鋼架" % [theme.resource_path, id, ART % id])
		return null
	var look := DeckLook.new()
	look._path = ART % id
	look.stand_tiles = int((entry as Dictionary).get("stand_tiles", 0))
	return look


## 這根柱子（世界座標的外框）會不會擋在立面的門窗前面。
func hides_opening(post: Rect2, walls: BackWallGeometry) -> bool:
	if walls == null:
		return false
	var openings: Dictionary = _data.get("openings", {})
	for side: float in [post.position.x, post.end.x]:
		for module: Dictionary in walls.modules_at(side):
			var rect: Rect2 = module["rect"]
			var span: Array = openings.get(str(module["path"]).get_file().get_basename(), [])
			if span.size() == 2 and post.intersects(Rect2(rect.position.x + float(span[0]), rect.position.y, float(span[1]) - float(span[0]), rect.size.y)):
				return true
	return false


## 貼圖由地形的快取給（和其他地形材質一樣），這裡留著一份才不會被放掉（BG-32）。
func load_art(texture_for: Callable) -> void:
	if _texture == null:
		_texture = texture_for.call(_path)


## 甲板落在 left～right 的那一段。兩端各一塊收尾（接到實心牆的那一端直接進牆），中間照順序接下去。
func draw_deck(canvas: CanvasItem, deck: Rect2, left: float, right: float, in_wall_left: bool, in_wall_right: bool) -> void:
	var cap := minf(LEFT.size.x, deck.size.x * 0.5)
	var from := deck.position.x + (0.0 if in_wall_left else cap)
	var to := deck.end.x - (0.0 if in_wall_right else cap)
	# 每個架子從不同的地方開始，旁邊兩個才不會一模一樣。
	var x := from - fposmod(deck.position.x * 0.37 + deck.position.y, RUN.size.x)
	while x < minf(right, to):
		var a := maxf(maxf(x, from), left)
		var b := minf(minf(x + RUN.size.x, to), right)
		if b > a:
			_piece(canvas, Rect2(RUN.position.x + a - x, RUN.position.y, b - a, RUN.size.y), Vector2(a, deck.position.y))
		x += RUN.size.x
	if left == deck.position.x and not in_wall_left:
		_piece(canvas, Rect2(LEFT.position, Vector2(cap, LEFT.size.y)), deck.position)
	if right == deck.end.x and not in_wall_right:
		_piece(canvas, Rect2(RIGHT.position + Vector2(RIGHT.size.x - cap, 0.0), Vector2(cap, RIGHT.size.y)), Vector2(deck.end.x - cap, deck.position.y))


## 鎖在牆上的斜撐：先是從固定點往下流的鏽水，再來是牆上的影子，最後是斜撐本身。
func draw_brace(canvas: CanvasItem, at: Vector2, side: float, stain: float) -> void:
	if stain > 0.0:
		_piece(canvas, Rect2(STAIN.position, Vector2(STAIN.size.x, minf(stain, STAIN.size.y))), at + Vector2(-STAIN.size.x * 0.5, STAIN_TOP))
	for pass_: Array in [[SHADOW_OFFSET, SHADOW], [Vector2.ZERO, Color.WHITE]]:
		canvas.draw_set_transform(at + pass_[0], 0.0, Vector2(side, 1.0))
		_piece(canvas, BRACE, Vector2(-BRACE_ANCHOR, 0.0), pass_[1])
	canvas.draw_set_transform(Vector2.ZERO)


## 站在地上的柱子：柱頭托住梁，柱腳落在 bottom。
func draw_post(canvas: CanvasItem, x: float, top: float, bottom: float) -> void:
	for pass_: Array in [[SHADOW_OFFSET, SHADOW], [Vector2.ZERO, Color.WHITE]]:
		var shift: Vector2 = pass_[0]
		_column(canvas, POST, Vector2(x + shift.x, top), bottom, pass_[1])
	_piece(canvas, CAP, Vector2(x - CAP.size.x * 0.5, top))
	if bottom - top > FOOT.size.y:
		_piece(canvas, FOOT, Vector2(x - FOOT.size.x * 0.5, bottom - FOOT.size.y))


func draw_hanger(canvas: CanvasItem, x: float, top: float, bottom: float) -> void:
	_column(canvas, HANGER, Vector2(x, top), bottom, Color.WHITE)


## 上下重複的一條，中線在 at.x。
func _column(canvas: CanvasItem, piece: Rect2, at: Vector2, bottom: float, tint: Color) -> void:
	var y := at.y
	while y < bottom:
		_piece(canvas, Rect2(piece.position, Vector2(piece.size.x, minf(piece.size.y, bottom - y))), Vector2(at.x - piece.size.x * 0.5, y), tint)
		y += piece.size.y


func _piece(canvas: CanvasItem, piece: Rect2, at: Vector2, tint := Color.WHITE) -> void:
	canvas.draw_texture_rect_region(_texture, Rect2(at, piece.size), Rect2(piece.position * PX, piece.size * PX), tint)
