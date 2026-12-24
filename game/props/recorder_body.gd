class_name RecorderBody
extends Node2D
## 紅色手提錄音機的樣子（NE-612）：正面、背面、側面、兩顆按得下去的鍵、會轉的帶盤、天線與背蓋上小孩寫的字。
## 地上那台與櫃台上拿近看的那台用同一份圖，只差 width。原點在底邊中點，圖上的座標都是正面圖的像素。

const ART := "res://art/props/recorder/%s.png"
const SHEET := Vector2(922.0, 409.0)
const REELS: Array[Vector2] = [Vector2(388.3, 251.0), Vector2(525.3, 251.0)]
## 鍵帽的左上角；按下去時從下面收短，看起來是沉進機身裡。
const KEYS: Dictionary[StringName, Vector2] = {&"rewind": Vector2(352.5, 46.0), &"play": Vector2(402.5, 46.0)}
const KEY_TRAVEL := 13.0
## 提把橫桿的高度。
const HANDLE_Y := 14.0
## 天線根部（正面圖的右上角，背面在左上角）。
const ANTENNA := Vector2(868.0, 66.0)
## 膠布：寫字的起點、最長多寬、斜度與字高。
const TAPE := Vector2(100.0, 203.0)
const TAPE_WIDTH := 700.0
const TAPE_TILT := 0.051
const TAPE_SIZE := 50
## 卡帶窗（播放時裡面的小燈泡會亮）與電源燈。
const WINDOW := Rect2(330.0, 190.0, 226.0, 104.0)
const POWER := Vector2(690.0, 92.0)
const PENCIL := Color(0.2, 0.18, 0.18)

## 機身在世界裡多寬（像素）。
var width := 22.0:
	set(value):
		width = value
		_layout()
## 0＝正面，1＝背面；中間是轉到一半，看得到側面。
var turned := 0.0:
	set(value):
		turned = value
		_layout()
## 有電：小紅燈亮著，暗處也找得到它；帶子在轉的時候卡帶窗也亮。
var lit := false:
	set(value):
		lit = value
		_glow.visible = value
## 帶盤每秒轉幾圈；負的是倒帶。
var spin := 0.0:
	set(value):
		if (value == 0.0) != (spin == 0.0):
			_glow.queue_redraw()
		spin = value
var fixed_antenna := false:
	set(value):
		fixed_antenna = value
		_layout()
## 背蓋上的字看得多清楚（0～1）。
var legible := 1.0:
	set(value):
		if absf(value - legible) > 0.004:
			legible = value
			_writing.queue_redraw()
var writing := "":
	set(value):
		writing = value
		_writing.queue_redraw()

var _front := Node2D.new()
var _back := Node2D.new()
var _side: Sprite2D
var _reels: Array[Sprite2D] = []
var _keys: Dictionary[StringName, Sprite2D] = {}
var _pressed: Dictionary[StringName, float] = {}
var _antennas: Array[Sprite2D] = []
var _writing := Node2D.new()
var _glow := Node2D.new()


func _init() -> void:
	add_child(_back)
	add_child(_front)
	for face: Array in [[_front, "front", ANTENNA], [_back, "back", Vector2(SHEET.x - ANTENNA.x, ANTENNA.y)]]:
		var parent: Node2D = face[0]
		for id: String in ["antenna_broken", "antenna_fixed"]:
			var rod := _sprite(id, parent)
			if rod.texture != null:
				rod.position = _at(face[2]) - Vector2(rod.texture.get_width() * 0.5, rod.texture.get_height())
			_antennas.append(rod)
		_sprite(face[1], parent).position = _at(Vector2.ZERO)
	for at in REELS:
		var reel := _sprite("reel", _front)
		reel.centered = true
		reel.position = _at(at)
		_reels.append(reel)
	for id: StringName in KEYS:
		var key := _sprite("key", _front)
		key.region_enabled = true
		_keys[id] = key
		press(id, 0.0)
	_glow.material = LightKit.additive_emissive_material()
	_glow.draw.connect(_draw_glow)
	_glow.visible = false
	_front.add_child(_glow)
	_writing.position = _at(TAPE)
	_writing.rotation = TAPE_TILT
	_writing.draw.connect(_draw_writing)
	_back.add_child(_writing)
	_side = _sprite("side", self)
	if _side.texture != null:
		_side.offset = Vector2(-_side.texture.get_width() * 0.5, -SHEET.y)
	_layout()


func _process(delta: float) -> void:
	if spin != 0.0 and _front.visible:
		for reel in _reels:
			reel.rotation = wrapf(reel.rotation + spin * TAU * delta, -PI, PI)


## 提把中間到底邊有多遠：提著的時候掛在手下面。
static func handle_drop(at_width: float) -> float:
	return (SHEET.y - HANDLE_Y) * at_width / SHEET.x


## 只讓 mask 裡的燈照到（櫃台上只有凜手上那盞，房間的燈疊上來會把紅色沖平）。
func light_only_by(mask: int) -> void:
	for item in find_children("*", "CanvasItem", true, false):
		(item as CanvasItem).light_mask = mask


func press(id: StringName, amount: float) -> void:
	var key := _keys[id]
	if key.texture == null:
		return
	_pressed[id] = amount
	var size := key.texture.get_size()
	var down := KEY_TRAVEL * amount
	key.region_rect = Rect2(0.0, 0.0, size.x, size.y - down)
	key.position = _at(KEYS[id] + Vector2(0.0, down))


func is_pressed(id: StringName) -> bool:
	return _pressed[id] > 0.5


## 正面圖上的一點在世界的哪裡（轉到背面時左右相反）。
func point_at(pixel: Vector2) -> Vector2:
	return (_back if turned > 0.5 else _front).to_global(_at(pixel))


func _at(pixel: Vector2) -> Vector2:
	return pixel - Vector2(SHEET.x * 0.5, SHEET.y)


func _sprite(id: String, parent: Node2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if ResourceLoader.exists(ART % id):
		sprite.texture = load(ART % id)
	else:
		push_error("[RecorderBody] 缺少圖片 %s" % (ART % id))
	parent.add_child(sprite)
	return sprite


## 轉身：正面壓窄、側面變寬，過了一半換背面。
func _layout() -> void:
	scale = Vector2.ONE * (width / SHEET.x)
	var angle := turned * PI
	var face := cos(angle)
	_front.visible = face > 0.02
	_back.visible = face < -0.02
	_front.scale.x = maxf(face, 0.001)
	_back.scale.x = maxf(-face, 0.001)
	_side.visible = absf(face) < 0.98
	_side.scale.x = maxf(sin(angle), 0.001)
	if _side.texture != null:
		_side.position.x = (SHEET.x * absf(face) + _side.texture.get_width() * sin(angle)) * 0.5 * signf(face + 0.0001)
	for i in _antennas.size():
		_antennas[i].visible = (i % 2 == 1) == fixed_antenna


func _draw_glow() -> void:
	var soft := LightKit.soft_texture()
	if spin != 0.0:
		_glow.draw_texture_rect(soft, Rect2(_at(WINDOW.position), WINDOW.size), false, Color(1.0, 0.62, 0.24, 0.75))
	_glow.draw_texture_rect(soft, Rect2(_at(POWER) - Vector2.ONE * 34.0, Vector2.ONE * 68.0), false, Color(1.0, 0.16, 0.1))


## 小孩用鉛筆寫的：一筆一筆高低不齊，越寫越往上飄。
func _draw_writing() -> void:
	if writing.is_empty() or legible <= 0.01:
		return
	var font := Typography.font(&"body")
	var size := TAPE_SIZE
	var full := font.get_string_size(writing, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if full > TAPE_WIDTH:
		size = int(size * TAPE_WIDTH / full)
	var x := 0.0
	for i in writing.length():
		var mark := writing[i]
		var wobble := fposmod(i * 0.618, 1.0) - 0.5
		_writing.draw_set_transform(Vector2(x, wobble * 9.0 - x * 0.012), wobble * 0.13)
		for pass_index in 2:   # 鉛筆描兩次，第二次輕一點、歪一點
			_writing.draw_string(font, Vector2(pass_index * 1.6, pass_index * -1.1), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(PENCIL, legible * (0.85 if pass_index == 0 else 0.4)))
		x += font.get_string_size(mark, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_writing.draw_set_transform_matrix(Transform2D.IDENTITY)
