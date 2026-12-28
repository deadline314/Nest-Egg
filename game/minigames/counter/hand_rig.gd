class_name HandRig
extends Node2D
## 櫃台上凜的手怎麼彎（NE-614）。兩個角度各一套關節，接同一截袖子：
## 看虎口的（捏、握筆、橫拿鉛筆、翻頁）——食指和拇指的指腹要放在哪裡由動作決定，關節自己算；筆和手指互相頂著，筆尖往哪裡走，手指就跟著伸縮。
## 看手背的（張開、握住、按下）——四根手指往桌面彎，每一節看起來跟著變短，彎過頭的那一節收到底下。
## 零件和它們原本的座標由 art_src/minigames/counter/hand_parts.py 產生；這裡的座標都和它一樣（捏的手那張圖的像素）。

const PARTS := preload("res://art/minigames/counter/hand_parts.png")
const PLACES := "res://data/minigames/counter_hand.json"
enum Stick { NONE, PEN, PENCIL }

## 看虎口的關節：食指根、中節、末節、指腹；拇指根、中間、尖端、指腹。
const KNUCKLE := Vector2(487, 590)
const MIDDLE := Vector2(509.5, 459)
const LAST := Vector2(455, 416)
const INDEX_PAD := Vector2(404, 378)
const PALM_ROOT := Vector2(332, 815)
const THUMB_ROOT := Vector2(289, 613)
const THUMB_MIDDLE := Vector2(303.5, 482)
const THUMB_PAD := Vector2(377, 394)
## 中指和無名指照食指的樣子縮小、往後暗一階：根在哪裡、多大、多亮。
const OTHERS: Array[Array] = [[Vector2(589, 655), 0.84, 0.72], [Vector2(542, 618), 0.93, 0.84]]
## 手腕的中心。
const WRIST := Vector2(420, 870)
## 看手背的手指：掌指關節、中節、末節。順序是小指到食指（後面的先畫）。
const BACK := {&"back_little": [Vector2(509, 591), Vector2(527, 472), Vector2(519, 424)], &"back_ring": [Vector2(432, 558), Vector2(424, 412), Vector2(414, 364)],
	&"back_middle": [Vector2(343, 558), Vector2(322, 392), Vector2(321, 342)], &"back_index": [Vector2(255, 587), Vector2(221, 446), Vector2(224, 386)]}
const BACK_THUMB: Array[Vector2] = [Vector2(205, 800), Vector2(158, 725), Vector2(108, 642)]
## 彎到底的時候中節還看得到這麼長（指節的頂端）。
const CAP := 0.36
## 筆在手裡：尖端、靠在虎口的那一點；手指捏在離尖端多遠、筆的半徑。
const PEN_NIB := Vector2(276, 426)
const PEN_REST := Vector2(446, 673)
const PENCIL_NIB := Vector2(180, 486)
const PENCIL_REST := Vector2(431, 649)
const GRIP_BACK := 92.0
const PEN_THICK := 13.0
const PENCIL_THICK := 17.0
## 尖端在零件圖裡的位置。
const NIB_IN_ART := Vector2(10, 30)
## 袖子最後這幾列是直的，可以拉長。
const SLEEVE_END := 6.0

## 一隻手擺成什麼樣子。
class Shape:
	var index := INDEX_PAD
	var thumb := THUMB_PAD
	## 食指第一節、拇指離眼睛斜過去，看起來短多少。
	var index_long := 1.0
	var thumb_long := 1.0
	var root := 0.0
	var tip := 0.0
	## 中指、無名指：第一節的方向（往上是 0）、中節多彎、末節多彎。
	var middle := Vector3(0.21, 0.0, 0.0)
	var ring := Vector3(0.09, 0.17, 0.0)
	## 看手背：三節各往下彎多少；手指往外張多少；拇指三節。
	var curl := Vector3.ZERO
	var fan := 0.0
	var back_thumb := Vector3.ZERO

	static func make(values: Dictionary) -> Shape:
		var shape := Shape.new()
		for key: StringName in values:
			shape.set(key, values[key])
		return shape

	func mix(to: Shape, part: float) -> Shape:
		var out := Shape.new()
		for key: StringName in [&"index", &"thumb", &"index_long", &"thumb_long", &"root", &"tip", &"middle", &"ring", &"curl", &"fan", &"back_thumb"]:
			out.set(key, lerp(get(key), to.get(key), part))
		return out

static var _places: Dictionary = {}

## 只畫拇指：捏著紙的時候拇指在紙的前面。
var only_thumb := false
var stick := Stick.NONE
## 筆現在在哪裡（和這個節點同一個座標）：尖端、方向。
var nib := PEN_NIB
var lean := 0.0
## 看虎口還是看手背。
var from_back := false
var _side := Node2D.new()
var _back := Node2D.new()
var _parts: Dictionary[StringName, Sprite2D] = {}


func _init() -> void:
	if _places.is_empty():
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLACES))
		if read is Dictionary:
			_places = read
		else:
			push_error("[HandRig] 讀不到 %s，手不畫" % PLACES)
	add_child(_side)
	add_child(_back)
	for name: StringName in [&"arm", &"web"]:
		_add(_side, name)
	_add_finger(&"ring", 0.72)
	_add_finger(&"middle", 0.84)
	for name: StringName in [&"pencil", &"palm", &"meta", &"pen"]:
		_add(_side, name)
	_add_finger(&"index", 1.0)
	_add(_side, &"knuckle", &"index_ball")
	for entry: Array in [[&"thumb_socket", &"socket"], [&"thumb_tip_socket", &"socket"], [&"thumb_tip", &"thumb_tip"], [&"thumb", &"thumb"], [&"thumb_ball", &"thumb_ball"], [&"thumb_tip_ball", &"thumb_tip_ball"]]:
		_add(_side, entry[0], entry[1])
	_add(_back, &"back_arm")
	for name: StringName in BACK:
		for j: int in [2, 1]:
			_add(_back, "%s_socket_%d" % [name, j], &"socket_small")
		for part: String in ["_tip", "_mid", ""]:
			_add(_back, name + part)
	_add(_back, &"back_palm")
	for i in 3:
		_add(_back, "back_thumb_socket_%d" % i, &"socket_small" if i == 2 else &"socket")
	for name: StringName in [&"back_thumb_tip", &"back_thumb", &"back_thumb_base"]:
		_add(_back, name)
	var sleeve := _add(self, &"sleeve")
	var more := sleeve.duplicate() as Sprite2D   # 最後幾列拉長：手伸到最遠，袖子還是從畫面外面進來
	more.region_rect = Rect2(sleeve.region_rect.position + Vector2(0.0, sleeve.region_rect.size.y - SLEEVE_END), Vector2(sleeve.region_rect.size.x, SLEEVE_END))
	more.offset = Vector2.ZERO
	more.position = sleeve.offset + Vector2(0.0, sleeve.region_rect.size.y - 1.0)
	more.scale.y = 1200.0 / SLEEVE_END
	sleeve.add_child(more)


func _add_finger(finger: StringName, tone: float) -> void:
	for entry: Array in [["_root", &"socket"], ["_socket", &"socket"], ["_last", &"socket_small"], ["_tip", &"index_tip"], ["_mid", &"index_mid"], ["", &"index"], ["_mid_ball", &"index_mid_ball"]]:
		_add(_side, finger + entry[0], entry[1]).self_modulate = Color(tone, tone, tone)


func _add(under: Node2D, name: StringName, art := &"") -> Sprite2D:
	var part := Sprite2D.new()
	var place: Dictionary = _places.get(String(art if art != &"" else name), {})
	part.texture = PARTS
	part.region_enabled = true
	part.centered = false
	if place.is_empty():
		part.visible = false
	else:
		part.region_rect = Rect2(place["rect"][0], place["rect"][1], place["rect"][2], place["rect"][3])
		part.offset = Vector2(place["at"][0], place["at"][1])
	under.add_child(part)
	_parts[name] = part
	return part


## 平放在桌上的筆：筆尖在原點，朝右。
static func lying_pen() -> Sprite2D:
	var place: Dictionary = _places.get("pen", {})
	var pen := Sprite2D.new()
	pen.texture = PARTS
	pen.region_enabled = true
	pen.centered = false
	pen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not place.is_empty():
		pen.region_rect = Rect2(place["rect"][0], place["rect"][1], place["rect"][2], place["rect"][3])
		pen.offset = Vector2(place["at"][0], place["at"][1]) - NIB_IN_ART
	return pen


## pivot 這一點搬到 at，沿著 axis 那個方向縮成 long 倍，再轉 turn。
func _put(name: StringName, pivot: Vector2, at: Vector2, turn := 0.0, axis := 0.0, long := 1.0, size := 1.0) -> void:
	var shape := Transform2D(axis + turn, Vector2.ZERO) * Transform2D(0.0, Vector2(long, 1.0) * size, 0.0, Vector2.ZERO) * Transform2D(-axis, Vector2.ZERO)
	shape.origin = at - shape.basis_xform(pivot)
	_parts[name].transform = shape


## 兩節的手指碰得到 to 就碰到，太遠就伸直：回傳中間關節的位置。
static func bend(from: Vector2, to: Vector2, first: float, second: float, side: float) -> Vector2:
	var far := clampf(from.distance_to(to), absf(first - second) + 1.0, first + second - 1.0)
	var open := acos(clampf((first * first + far * far - second * second) / (2.0 * first * far), -1.0, 1.0))
	return from + Vector2.from_angle(from.angle_to_point(to) + side * open) * first


## 筆尖在 at 的時候，筆靠著虎口斜向哪裡。
static func lean_from(kind: Stick, at: Vector2) -> float:
	return at.angle_to_point(PEN_REST if kind == Stick.PEN else PENCIL_REST)


## 食指和拇指捏在筆桿的兩邊；held 是筆尖和方向。
static func hold(shape: Shape, kind: Stick, held: Transform2D) -> void:
	var pen := kind == Stick.PEN
	var out := Vector2(0.0, PEN_THICK if pen else PENCIL_THICK)
	shape.index = held * (Vector2(GRIP_BACK if pen else GRIP_BACK - 4.0, 0.0) + out)
	shape.thumb = held * (Vector2(GRIP_BACK + (8.0 if pen else 22.0), 0.0) - out)


func pose(shape: Shape) -> void:
	_side.visible = not from_back
	_back.visible = from_back
	_parts[&"sleeve"].visible = not only_thumb
	if from_back:
		_pose_back(shape)
	else:
		_pose_side(shape)


func _pose_side(shape: Shape) -> void:
	if only_thumb:
		for part: CanvasItem in _side.get_children():
			part.visible = part in [_parts[&"thumb_socket"], _parts[&"thumb_tip_socket"], _parts[&"thumb_tip"], _parts[&"thumb"], _parts[&"thumb_ball"], _parts[&"thumb_tip_ball"]]
	else:
		_parts[&"pen"].visible = stick == Stick.PEN
		_parts[&"pencil"].visible = stick == Stick.PENCIL
		if stick != Stick.NONE:
			_put(&"pen" if stick == Stick.PEN else &"pencil", NIB_IN_ART, nib, lean)
		_curl_finger(&"ring", OTHERS[0][0], OTHERS[0][1], shape.ring)
		_curl_finger(&"middle", OTHERS[1][0], OTHERS[1][1], shape.middle)
	var upright := (MIDDLE - KNUCKLE).angle()
	var to_pad := LAST - MIDDLE + (INDEX_PAD - LAST).rotated(-shape.tip)
	var joint := bend(KNUCKLE, shape.index, KNUCKLE.distance_to(MIDDLE) * shape.index_long, to_pad.length(), 1.0)
	_finger(&"index", KNUCKLE, joint, (joint - KNUCKLE).angle() - upright, joint.angle_to_point(shape.index) - to_pad.angle(), shape.tip, shape.index_long, 1.0)
	_put(&"knuckle", KNUCKLE, KNUCKLE)
	var axis := (THUMB_ROOT - PALM_ROOT).angle()
	var root := PALM_ROOT + Vector2.from_angle(axis + shape.root) * PALM_ROOT.distance_to(THUMB_ROOT) * shape.thumb_long
	_put(&"meta", PALM_ROOT, PALM_ROOT, shape.root, axis, shape.thumb_long)
	var first := THUMB_MIDDLE - THUMB_ROOT
	var second := THUMB_PAD - THUMB_MIDDLE
	var middle := bend(root, shape.thumb, first.length() * shape.thumb_long, second.length() * shape.thumb_long, -1.0)
	var turn := root.angle_to_point(middle) - first.angle()
	_put(&"thumb_socket", Vector2(17, 29), root, turn)
	_put(&"thumb_tip_socket", Vector2(18, 28), middle, turn, 0.0, 1.0, 1.08)
	_put(&"thumb_tip", THUMB_MIDDLE, middle, middle.angle_to_point(shape.thumb) - second.angle(), second.angle(), shape.thumb_long)
	_put(&"thumb", THUMB_ROOT, root, turn, first.angle(), shape.thumb_long)
	_put(&"thumb_ball", THUMB_ROOT, root)
	_put(&"thumb_tip_ball", THUMB_MIDDLE, middle)


func _curl_finger(finger: StringName, root: Vector2, size: float, shape: Vector3) -> void:
	var bone := MIDDLE - KNUCKLE
	var turn := shape.x - PI * 0.5 - bone.angle()
	_finger(finger, root, root + bone.rotated(turn) * size, turn, turn - shape.y, shape.z, 1.0, size)


func _finger(finger: StringName, root: Vector2, joint: Vector2, first: float, second: float, tip: float, long: float, size: float) -> void:
	var last := joint + (LAST - MIDDLE).rotated(second) * size
	_put(finger + "_root", Vector2(31, 29), root, 0.0, 0.0, 1.0, size * 0.8)
	_put(finger + "_socket", Vector2(44, 28), joint, first, 0.0, 1.0, size * 1.08)
	_put(finger + "_last", Vector2(23, 22), last, second, 0.0, 1.0, size * 0.85)
	_put(finger + "_tip", LAST, last, second - tip, 0.0, 1.0, size)
	_put(finger + "_mid", MIDDLE, joint, second, 0.0, 1.0, size)
	_put(finger, KNUCKLE, root, first, (MIDDLE - KNUCKLE).angle(), long, size)
	_put(finger + "_mid_ball", MIDDLE, joint, first, 0.0, 1.0, size)


func _pose_back(shape: Shape) -> void:
	_put(&"back_arm", Vector2(420, 0), Vector2(420, 0), 0.0, 0.0, 0.92)
	_put(&"back_palm", Vector2.ZERO, Vector2.ZERO)
	var bends := Vector3(shape.curl.x, shape.curl.x + shape.curl.y, shape.curl.x + shape.curl.y + shape.curl.z)
	var side := -1.5
	for finger: StringName in BACK:
		var joints: Array = BACK[finger]
		var yaw := -side * shape.fan
		side += 1.0
		var at: Vector2 = joints[0]
		for j in 3:
			var name: StringName = finger + ["", "_mid", "_tip"][j]
			var from: Vector2 = joints[j]
			var bone: Vector2 = (joints[j + 1] - from) if j < 2 else Vector2.UP * 40.0
			var flat := cos(bends[j])
			_parts[name].visible = flat > (-0.3 if j < 2 else 0.3)
			var long := maxf(flat, CAP if j == 1 else 0.16)
			var tone := 1.0 - 0.25 * minf(1.0, bends[j] / 1.6) * minf(j, 1.0)
			_parts[name].self_modulate = Color(tone, tone, tone)
			_put(name, from, at, yaw, bone.angle(), long)
			if j > 0:
				_put("%s_socket_%d" % [finger, j], Vector2(23, 18), at, yaw, PI * 0.5, maxf(flat, 0.4), 0.9)
			if j < 2:
				at += bone.rotated(yaw) * flat
	var turns := Vector3(shape.back_thumb.x, shape.back_thumb.x + shape.back_thumb.y, shape.back_thumb.x + shape.back_thumb.y + shape.back_thumb.z)
	var middle := BACK_THUMB[0] + (BACK_THUMB[1] - BACK_THUMB[0]).rotated(turns.x)
	var last := middle + (BACK_THUMB[2] - BACK_THUMB[1]).rotated(turns.y)
	_put(&"back_thumb_socket_0", Vector2(31, 29), BACK_THUMB[0], turns.x, 0.0, 1.0, 0.95)
	_put(&"back_thumb_socket_1", Vector2(31, 29), middle, turns.x, 0.0, 1.0, 0.85)
	_put(&"back_thumb_socket_2", Vector2(23, 22), last, turns.y, 0.0, 1.0, 1.05)
	_put(&"back_thumb_base", BACK_THUMB[0], BACK_THUMB[0], turns.x)
	_put(&"back_thumb", BACK_THUMB[1], middle, turns.y)
	_put(&"back_thumb_tip", BACK_THUMB[2], last, turns.z)
