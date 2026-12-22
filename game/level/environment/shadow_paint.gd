class_name ShadowPaint
extends RefCounted
## 影子的共用畫法（BG-141）：角色腳下（ContactShadow）、過場演員（CutsceneActor）、擺設（PropGrounding）
## 與平台下方、牆腳的暗處（Terrain、PlatformDeck）都用這裡的三種筆觸，深淺與邊緣才會一致。
##   patch  踩在地面上的一小片：最深的地方就在接觸線上，往下與往兩端散開。
##   streak 從腳邊往背光那一側拖出去的影子：靠近腳的一端硬而深，越遠越淡。
##   pool   畫成有透視的地板（過場舞台）上的一片：地板看得到深度，所以前後左右四邊都是軟的，正中央最深。
##   shade  平台底下、牆腳的暗處：貼著遮住光的那條邊最深，往外散開。
## 影子不用純黑：帶一點冷藍，疊再多層底下的材質仍然看得出來。
## 小貼圖全部共用、只算一次；沒有每影格配置。

const TINT := Color(0.012, 0.016, 0.026)
## 走道的亮邊在碰撞面上下各約兩像素：影子從這麼多像素以上開始，整條亮邊才會一起暗下去。
const LIP := 2.0
## 一片影子的高（像素）：側視只看得到地板的亮邊與正面最上面幾像素。
const HEIGHT := 10.0
## 貼圖大小與「最深的那一段」占高度的比例（亮邊的厚度）。
const SIZE := Vector2i(64, 16)
const FLAT_PART := 0.4
## 平台下方的暗處兩端各漸變多少像素。
const SHADE_END := 14.0
## 一盞燈最遠把影子拖出多少像素，以及燈的亮度到多少算最深。
const MAX_LEAN := 44.0
const FULL_LEVEL := 0.7
## 腳掌的半寬、腳踝到腳掌中心的距離、腳抬多高就沒有影子（像素）。
const FOOT_HALF := 13.0
const FOOT_FORWARD := 3.5
const FOOT_LIFT := 12.0
const FEET: Array[StringName] = [&"foot_front", &"foot_back"]

static var _patch_texture: ImageTexture
static var _streak_texture: ImageTexture
static var _shade_texture: ImageTexture
static var _pool_texture: ImageTexture
static var _pool_streak_texture: ImageTexture


## 一片影子：[from, to] 是左右範圍；spans 是腳下的支撐面，每筆（左、右、面的高度），跨過台階時每一階各畫自己那一段。
static func patch(canvas: CanvasItem, from: float, to: float, spans: PackedVector3Array, alpha: float) -> void:
	_across(canvas, contact_texture(), from, to, spans, alpha)


## 往背光側拖出去的影子：near 是靠腳的一端，far 是遠的一端（可以在左邊）。
static func streak(canvas: CanvasItem, near: float, far: float, spans: PackedVector3Array, alpha: float) -> void:
	_across(canvas, _streak(), near, far, spans, alpha)


## 有透視的地板上的一片影子，中心線在 y；dragged＝往背光側拖出去的那一道（start 是靠腳的一端，可以往左）。
static func pool(canvas: CanvasItem, start: float, end: float, y: float, alpha: float, dragged := false) -> void:
	if absf(end - start) < 0.5 or alpha <= 0.004:
		return
	canvas.draw_texture_rect(_pool_streak() if dragged else _pool(), Rect2(minf(start, end), y - HEIGHT * 0.5, end - start, HEIGHT), false, Color(TINT, minf(alpha, 1.0)))


static func _across(canvas: CanvasItem, texture: Texture2D, start: float, end: float, spans: PackedVector3Array, alpha: float) -> void:
	var length := end - start
	if absf(length) < 0.5 or alpha <= 0.004:
		return
	var low := minf(start, end)
	var high := maxf(start, end)
	var color := Color(TINT, minf(alpha, 1.0))
	for span in spans:
		var left := maxf(low, span.x)
		var right := minf(high, span.y)
		if right - left < 0.25:
			continue
		# 從 start 這一端開始讀貼圖；往左拖的影子整張左右相反。負的寬度只翻轉貼圖、不移動位置，所以位置一律給左上角。
		var u := ((left if length > 0.0 else right) - start) / length * SIZE.x
		var width := (right - left) / absf(length) * SIZE.x
		canvas.draw_texture_rect_region(texture, Rect2(left, span.z - LIP, (right - left) * signf(length), HEIGHT), Rect2(u, 0.0, width, SIZE.y), color)


## 貼著一條水平邊的暗處。edge 是那條邊（左、右、y），depth 往外多遠（負的往上）；只畫 clip 裡面的部分。
## soft_ends＝false 時兩端不漸變（牆腳一段接一段）。
static func shade(canvas: CanvasItem, edge: Vector3, depth: float, clip: Rect2, alpha: float, soft_ends := true) -> void:
	var limit := depth
	if depth > 0.0:
		if clip.position.y > edge.z + 0.5:
			return
		limit = minf(depth, clip.end.y - edge.z)
	else:
		if clip.end.y < edge.z - 0.5:
			return
		limit = maxf(depth, clip.position.y - edge.z)
	if absf(limit) < 1.0 or signf(limit) != signf(depth):
		return
	var end := minf(SHADE_END, (edge.y - edge.x) * 0.5) if soft_ends else 0.0
	var color := Color(TINT, alpha)
	var v := SIZE.y * limit / depth
	var middle := SIZE.x * 0.5
	_shade_piece(canvas, Vector2(edge.x, edge.x + end), Vector2(0.0, middle), edge.z, limit, v, clip, color)
	_shade_piece(canvas, Vector2(edge.x + end, edge.y - end), Vector2(middle, middle), edge.z, limit, v, clip, color)
	_shade_piece(canvas, Vector2(edge.y - end, edge.y), Vector2(middle, SIZE.x), edge.z, limit, v, clip, color)


static func _shade_piece(canvas: CanvasItem, span: Vector2, u: Vector2, y: float, height: float, v: float, clip: Rect2, color: Color) -> void:
	var left := maxf(span.x, clip.position.x)
	var right := minf(span.y, clip.end.x)
	if right - left < 0.25:
		return
	var from := remap(left, span.x, span.y, u.x, u.y)
	var to := remap(right, span.x, span.y, u.x, u.y)
	canvas.draw_texture_rect_region(_shade(), Rect2(left, minf(y, y + height), right - left, height), Rect2(from, 0.0, to - from, v), color)


## 位置 light 的光照到 feet 時，影子往哪一側拖多遠（x，像素，左負右正）、多深（y，0～1）。
## 燈在正上方時影子留在腳邊；燈越低影子越長。燈在腳下、離得太遠或太暗就沒有。
static func lean(light: Vector2, radius: float, energy: float, feet: Vector2) -> Vector2:
	var offset := feet - light
	var level := energy * (1.0 - offset.length() / maxf(radius, 1.0))
	if level <= 0.02 or offset.y < 4.0:
		return Vector2.ZERO
	var slope := absf(offset.x) / maxf(offset.y, 20.0)
	return Vector2(signf(offset.x) * MAX_LEAN * minf(slope * 0.8, 1.0), minf(level / FULL_LEVEL, 1.0))


## 骨架兩隻腳的位置寫進 out（每隻腳：x＝腳掌中心、y＝這隻腳比低的那隻高多少；canvas 的本地座標）。沒有腳的骨架回傳 false。
static func feet_of(rig: CharacterRig, canvas: CanvasItem, out: PackedVector2Array) -> bool:
	if rig == null or not rig.has_bone(FEET[0]) or not rig.has_bone(FEET[1]):
		return false
	var to_canvas := canvas.get_global_transform().affine_inverse()
	var forward := signf((rig.skeleton_to_global(Vector2.RIGHT) - rig.skeleton_to_global(Vector2.ZERO)).x)
	var lowest := -INF
	for i in FEET.size():
		out[i] = to_canvas * rig.bone(FEET[i]).global_position + Vector2(FOOT_FORWARD * forward, 0.0)
		lowest = maxf(lowest, out[i].y)
	for i in FEET.size():
		out[i].y = lowest - out[i].y
	return true


## 抬起來 lift 像素的腳還剩多少影子（0～1）。
static func foot_weight(lift: float) -> float:
	return clampf(1.0 - lift / FOOT_LIFT, 0.0, 1.0)


## 一片影子的貼圖（自己決定擺放範圍的擺設用）。
static func contact_texture() -> ImageTexture:
	if _patch_texture == null:
		_patch_texture = _bake(func(u: float, v: float) -> float: return _bell(u) * _below_lip(v))
	return _patch_texture


static func _streak() -> ImageTexture:
	if _streak_texture == null:
		# 前 6% 從零升到最深（接在腳底的那片影子裡），之後一路變淡；越遠邊緣也越薄。
		_streak_texture = _bake(func(u: float, v: float) -> float:
			return smoothstep(0.0, 0.06, u) * pow(1.0 - u, 1.4) * _below_lip(minf(v * lerpf(1.0, 1.25, u), 1.0)))
	return _streak_texture


static func _pool() -> ImageTexture:
	if _pool_texture == null:
		_pool_texture = _bake(func(u: float, v: float) -> float: return 1.0 - smoothstep(0.1, 1.0, Vector2(u - 0.5, v - 0.5).length() * 2.0))
	return _pool_texture


static func _pool_streak() -> ImageTexture:
	if _pool_streak_texture == null:
		_pool_streak_texture = _bake(func(u: float, v: float) -> float:
			return smoothstep(0.0, 0.12, u) * pow(1.0 - u, 1.4) * (1.0 - smoothstep(0.1, 1.0, absf(v - 0.5) * 2.0)))
	return _pool_streak_texture


static func _shade() -> ImageTexture:
	if _shade_texture == null:
		_shade_texture = _bake(func(u: float, v: float) -> float: return smoothstep(0.0, 0.5, minf(u, 1.0 - u)) * (1.0 - v) * (1.0 - v))
	return _shade_texture


static func _bell(u: float) -> float:
	return smoothstep(0.0, 0.42, minf(u, 1.0 - u))


## 亮邊那一段一樣深，再往下（地板正面）很快散掉。
static func _below_lip(v: float) -> float:
	return 1.0 - smoothstep(FLAT_PART, 1.0, v)


static func _bake(shape: Callable) -> ImageTexture:
	var image := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	for y in SIZE.y:
		for x in SIZE.x:
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, shape.call((x + 0.5) / SIZE.x, (y + 0.5) / SIZE.y)))
	return ImageTexture.create_from_image(image)
