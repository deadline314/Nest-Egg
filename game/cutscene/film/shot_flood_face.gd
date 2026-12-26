extends FilmShot
## 洪水那一夜，鏡 5：老K看著椅子上的她，說他來按。水從頭髮一直滴下來。

const SPEAKS := [[1.5, 3.3], [4.9, 6.5]]        ## 對著 flood.json 的字幕
const ANCHOR := Vector2(1024, 1024)             ## 圖的右下角：右邊和下面是裁斷的，要留在畫面外
const EYE := Vector4(344, 517, 78, 31)          ## 眼皮（臉那張圖的座標，左邊少 128）；不能碰到眉毛，會糊掉
const FAR_EYE := Vector4(190, 518, 34, 22)
const HEAD := Vector4(350, 440, 420, 460)
const CHIN := Vector4(350, 735, 130, 80)
const SHOULDER := Vector4(180, 960, 330, 190)
const LIDS := Vector2(150, 490)                 ## 眼皮那張圖在臉上的位置
const BROW := Vector4(330, 470, 130, 42)
## 臉頰上那道水走的路（原圖座標）。
const TRICKLE := [Vector2(552, 372), Vector2(549, 450), Vector2(557, 540), Vector2(562, 610), Vector2(548, 690), Vector2(512, 752), Vector2(494, 772)]
const LAMP := Vector4(60, 200, 760, 900)
const WET := Color(0.92, 0.95, 0.96)

var _room: Sprite2D
var _bulb: Sprite2D
var _man: Node2D
var _face: Sprite2D
var _lids: Sprite2D                             ## 閉上的眼皮，眨眼最深的那幾格才出現
var _shut: Texture2D
var _open: Texture2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_room = plate(self, "flood/room", Vector2.ZERO, Vector2(1500, 500))
	_bulb = lamp(self, Vector2(420, 40), Vector2(560, 480), Color(1.0, 0.74, 0.40))
	_man = Node2D.new()
	add_child(_man)
	_face = plate(_man, "flood/face", Vector2(128, 0) - ANCHOR)
	_lids = plate(_man, "flood/face_lids", Vector2(128, 0) + LIDS - ANCHOR)
	_shut = _face.texture
	_open = load_art("flood/face_talk")
	tune(_face, {"nudge_count": 6, "nudge_at": [HEAD, CHIN, SHOULDER, EYE, FAR_EYE, BROW]})
	tune(_lids, {"nudge_count": 2, "nudge_at": [within(HEAD, LIDS), within(BROW, LIDS)]})
	sketch(_man, _paint_wet)


## 把臉上的位置換成貼在 corner 的小圖自己的座標。
static func within(area: Vector4, corner: Vector2) -> Vector4:
	return area - Vector4(corner.x, corner.y, 0.0, 0.0)


func _show(t: float) -> void:
	_face.texture = _open if mouth(t) > 0.5 else _shut
	_pose(t, smoothstep(0.0, seconds, t), mouth(t), 1.0)


static func mouth(t: float) -> float:
	for span: Array in SPEAKS:
		if t >= span[0] and t <= span[1]:
			return absf(sin(t * 12.0 + 1.6 * sin(t * 4.1)))
	return 0.0


## push：鏡頭推多近（0～1）；says：嘴巴開多大；alive：呼吸和抬眉的力氣。
func _pose(t: float, push: float, says: float, alive: float) -> void:
	var zoom := lerpf(1.24, 1.36, push)
	_room.position = Vector2(1130.0 - 24.0 * push, 470.0)
	_room.scale = Vector2.ONE * (1.45 + 0.05 * push)
	var flicker := 1.0 + 0.04 * sin(t * 12.0 + 1.0) * sin(t * 3.3)
	tune(_room, {"soft": 11.0, "tint": Vector3.ONE * 1.5 * flicker})
	_bulb.position.x = 420.0 - 18.0 * push
	_bulb.modulate.a = 0.085 * flicker
	_man.scale = Vector2.ONE * zoom
	_man.position = Vector2(1952.0 + 26.0 * push, 1112.0) + Vector2(2.0 * sin(t * 0.9), 2.0 * sin(t * 1.3))
	var breath := sin(t * 2.2) * alive
	var speaking := says * 0.5
	var shut := maxf(blink(t, 0.9), maxf(blink(t, 4.2), blink(t, 7.4))) * alive
	var head := Vector2(3.0 * sin(t * 0.8) - 5.0 * smoothstep(4.4, 5.0, t) * alive, 3.0 * breath + 4.0 * speaking)
	var brow := Vector2(0.0, -4.0 * speaking)
	_lids.visible = shut > 0.5
	tune(_face, {"nudge_by": [
		head,
		Vector2(-1.0, 6.0) * says,
		Vector2(0.0, -7.0 * breath),
		Vector2(0.0, 10.0) * minf(shut, 0.5), Vector2(0.0, 7.0) * minf(shut, 0.5),
		brow]})
	tune(_lids, {"nudge_by": [head, brow]})
	var light := {"tint": Vector3(0.30, 0.37, 0.47) * flicker, "lit": LAMP, "lit_color": Vector3(0.90, 0.77, 0.59) * flicker}
	tune(_face, light)
	light["lit"] = within(LAMP, LIDS)
	tune(_lids, light)


func _paint_wet(canvas: Node2D, t: float) -> void:
	canvas.draw_set_transform(-ANCHOR)
	# 一道水沿著臉頰往下，走走停停，流到下巴掉下去。
	var turn := fposmod(t * 0.30 + 0.25, 1.0)
	var along := (turn + 0.05 * sin(turn * 25.0)) * 1.12 * (TRICKLE.size() - 1)
	var path := PackedVector2Array()
	var shades := PackedColorArray()
	for i in 13:
		var spot := clampf(along - i * 0.085, 0.0, TRICKLE.size() - 1.001)
		var at: Vector2 = TRICKLE[int(spot)].lerp(TRICKLE[int(spot) + 1], fposmod(spot, 1.0))
		if path.is_empty() or path[-1].distance_to(at) > 0.5:
			path.append(at)
			shades.append(Color(WET, 0.42 * (1.0 - i / 12.0)))
	if path.size() > 1:
		canvas.draw_polyline_colors(path, shades, 2.6, true)
		canvas.draw_circle(path[0], 2.7, Color(WET, 0.75), true, -1.0, true)
	for source: Array in [[Vector2(494, 774), 3.33, 0.0], [Vector2(362, 384), 2.1, 0.8], [Vector2(434, 352), 2.9, 1.7], [Vector2(366, 662), 2.5, 0.3]]:
		drip(canvas, t + source[2], source[0], 1300.0, source[1], 3.0, Color(WET, 0.6), int(source[0].x))
	canvas.draw_set_transform(Vector2.ZERO)
