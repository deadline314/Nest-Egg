class_name FilmChaser
## 開場追人的收帳人（ST-89）：一個步伐 24 格的跑步圖，還有每一格槍口的燈在哪裡、照哪個方向。
## 圖和這些數字都由 art_src/film/opening/run_sheet.gd 產生。

const ART := "opening/s2_gunner"
const CELL := Vector2(420, 440)
const COUNT := 24
const COLUMNS := 6
const SPAN := 585.6                ## 一個步伐（左右各一步）前進多少，圖上的像素
const LANDS := [11.0 / 24.0, 23.0 / 24.0]      ## 腳落地的時候
const LAND_X := 78.0               ## 落地那隻腳在身體前面多遠
const LAMP: Array[Vector2] = [Vector2(130, -213), Vector2(130, -202), Vector2(130, -195), Vector2(130, -193), Vector2(131, -197), Vector2(133, -206), Vector2(134, -218), Vector2(133, -230), Vector2(132, -239), Vector2(131, -242), Vector2(131, -240), Vector2(131, -233), Vector2(131, -223), Vector2(131, -213), Vector2(132, -207), Vector2(132, -205), Vector2(133, -209), Vector2(133, -217), Vector2(133, -227), Vector2(132, -237), Vector2(131, -242), Vector2(130, -242), Vector2(130, -236), Vector2(130, -226)]
const AIM := [0.06, 0.13, 0.18, 0.2, 0.18, 0.13, 0.05, -0.02, -0.08, -0.11, -0.11, -0.07, -0.02, 0.04, 0.08, 0.1, 0.08, 0.04, -0.01, -0.07, -0.1, -0.11, -0.08, -0.02]


static func dress(sprite: Sprite2D, size: float) -> void:
	sprite.region_enabled = true
	sprite.offset = Vector2(-CELL.x * 0.5, -CELL.y + 24.0)
	sprite.scale = Vector2.ONE * size


## way：從起點跑了幾個步伐。
static func step(sprite: Sprite2D, way: float) -> void:
	var cell := int(fposmod(way, 1.0) * COUNT)
	sprite.region_rect = Rect2(Vector2(cell % COLUMNS, cell / COLUMNS) * CELL, CELL)


static func lamp(way: float) -> Vector2:
	return LAMP[int(fposmod(way, 1.0) * COUNT)]


static func aim(way: float) -> float:
	var at := fposmod(way, 1.0) * COUNT
	return lerpf(AIM[int(at)], AIM[(int(at) + 1) % COUNT], fposmod(at, 1.0))
