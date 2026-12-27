extends FilmShot
## 「名字傳出去」（ST-99 第六章第三支）每一鏡共用的底：圖層都用原稿的座標（1792×1024），鏡頭只說看哪裡、放多大。

const SIZE := Vector2(1792.0, 1024.0)
const FIT := 1920.0 / 1792.0

var world: Node2D


func _ready() -> void:
	world = Node2D.new()
	add_child(world)
	super()


## 鏡頭對著原稿的 at，放大 zoom 倍；不會拍到圖外面。
func aim(at: Vector2, zoom: float, shake := Vector2.ZERO, tall := SIZE.y) -> void:
	var size := FIT * zoom
	world.scale = Vector2.ONE * size
	world.position = (FRAME * 0.5 - at * size).clamp(FRAME - Vector2(SIZE.x, tall) * size, Vector2.ZERO) + shake


## 一扇窗：畫在裡面的東西只在 mask 那張圖有顏色的地方看得到（玻璃外面的雨、人後面的雨）。
func window(mask: String, origin := Vector2.ZERO, grow := 1.0) -> Sprite2D:
	var pane := Sprite2D.new()
	pane.centered = false
	pane.position = origin
	pane.scale = Vector2.ONE * grow
	pane.texture = load_art(mask)
	pane.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	world.add_child(pane)
	return pane


## 一點一點抖：名字從喇叭出來的時候，喇叭跟著震。
static func buzz(t: float, from: float, to: float, size := 1.2) -> Vector2:
	var on := smoothstep(from, from + 0.05, t) * smoothstep(to, to - 0.15, t)
	return Vector2(sin(t * 211.0), sin(t * 173.0 + 1.0)) * size * on * (0.6 + 0.4 * sin(t * 13.0))
