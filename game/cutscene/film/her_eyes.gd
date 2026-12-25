extends RefCounted
## 從凜的眼睛看出去（ST-99 第二部）：眼皮、快暈過去時從邊緣收進來的黑。

const RAYS := 48
const DARK := Color(0.004, 0.006, 0.012)


## 中間留一個橢圓看得見，外面是黑的；soft 是邊緣有多寬（橢圓的倍數）。
static func veil(canvas: CanvasItem, centre: Vector2, open: Vector2, soft: float) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()
	const SHADES := [0.0, 0.3, 0.8, 1.0, 1.0]
	for ray in RAYS + 1:
		var way := Vector2.from_angle(TAU * ray / RAYS)
		for ring in SHADES.size():
			points.append(centre + (way * open * (1.0 + soft * ring / 3.0) if ring < 4 else way * 4000.0))
			colors.append(Color(DARK, SHADES[ring]))
	for ray in RAYS:
		for ring in SHADES.size() - 1:
			var corner := ray * SHADES.size() + ring
			var next := corner + SHADES.size()
			order.append_array([corner, corner + 1, next + 1, corner, next + 1, next])
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), order, points, colors)


## 眼皮：0＝閉上，1＝全開。
static func lids(canvas: CanvasItem, open: float) -> void:
	if open < 0.995:
		veil(canvas, Vector2(960.0, 560.0), Vector2(2100.0, 1300.0 * open * open), lerpf(0.9, 0.35, open) if open > 0.01 else 0.0)
