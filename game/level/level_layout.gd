class_name LevelLayout
extends RefCounted
## LevelBuilder 解析後的純資料結構（不含任何節點），方便測試與重複使用。

var tile_size := 16
var width := 0
var height := 0
var rows := PackedStringArray()

var has_player_start := false
var player_start := Vector2.ZERO
var solid_rects: Array[Rect2i] = []
var platform_rects: Array[Rect2i] = []
var spike_rects: Array[Rect2i] = []
var laser_rects: Array[Rect2i] = []
## 光橋（~）：只有被場景燈照到才看得見的單向平台。
var ghost_rects: Array[Rect2i] = []
var checkpoints := PackedVector2Array()
var health_pickups := PackedVector2Array()
var lamps := PackedVector2Array()
## { "x": float（觸發的像素 x）, "scene": StringName }，依 x 排序。
var story_triggers: Array[Dictionary] = []
## { "kind": String, "cell": Vector2i, "position": Vector2（格子左上角像素）}
var decor: Array[Dictionary] = []
## 每一欄由上往下第一個地表（實心或平台）的像素高度；沒有則為 INF。
var surface_heights := PackedFloat32Array()
## 每一欄是否在室內（最上方一列就是實心＝有屋頂）。
var covered_columns := PackedByteArray()
## 主要地面高度（各欄地表的中位數），霧氣與倒影使用。
var ground_y := 0.0
## { "text": String, "position": Vector2 }
var hints: Array[Dictionary] = []
## { "resource": Resource, "position": Vector2（腳底）, "cell": Vector2i（所在格）}
var spawns: Array[Dictionary] = []
## { "resource": EnemyData, "position": Vector2 }；空字典代表沒有頭目。
var boss_spawn: Dictionary = {}
## 頭目戰場左界（像素）；< 0 代表沒有頭目戰。
var arena_x := -1.0
var warnings := PackedStringArray()


func is_valid() -> bool:
	return width > 0 and height > 0 and has_player_start


func fits_body(position: Vector2, size: Vector2) -> bool:
	var body := Rect2(position - Vector2(size.x * 0.5, size.y), size)
	if not position.is_finite() or not Rect2(Vector2.ZERO, pixel_size()).encloses(body):
		return false
	for solid in solid_rects:
		if body.intersects(cells_to_pixels(solid)):
			return false
	return true


func pixel_size() -> Vector2:
	return Vector2(width, height) * tile_size


## 鏡頭看得到的範圍：左右兩端整欄實心的邊界牆不進畫面，走到底看到的是牆邊，不是一條黑（BG-144）。
const MIN_VIEW_TILES := 30


func view_rect() -> Rect2:
	var left := 0
	var right := width
	while right - left > MIN_VIEW_TILES and _solid_column(left):
		left += 1
	while right - left > MIN_VIEW_TILES and _solid_column(right - 1):
		right -= 1
	return Rect2(left * tile_size, 0.0, (right - left) * tile_size, height * tile_size)


## 走得到的空間外圍（四周整片實心的牆與地層不算），多留一格邊。
func open_rect() -> Rect2:
	var low := Vector2i(width, height)
	var high := Vector2i.ZERO
	for y in height:
		for x in width:
			if cell(x, y) != LevelBuilder.SOLID:
				low = low.min(Vector2i(x, y))
				high = high.max(Vector2i(x + 1, y + 1))
	return cells_to_pixels(Rect2i(low, high - low)).grow(tile_size).intersection(view_rect()) if low.x < high.x else view_rect()


func _solid_column(x: int) -> bool:
	for y in height:
		if cell(x, y) != LevelBuilder.SOLID:
			return false
	return true


func cells_to_pixels(rect: Rect2i) -> Rect2:
	return Rect2(Vector2(rect.position) * tile_size, Vector2(rect.size) * tile_size)


## 格子 → 腳底座標（格子底邊中點）。
func cell_to_feet(x: int, y: int) -> Vector2:
	return Vector2((x + 0.5) * tile_size, (y + 1) * tile_size)


## 這一欄（世界座標 x）所有站得住的地方：上面一格是空的實心或平台，回傳腳底的 y（像素）。
## 近前景用它避開每一個站位的頭部高度（NE-462）。
func stand_heights(x: float) -> PackedFloat32Array:
	var col := clampi(int(x / tile_size), 0, maxi(0, width - 1))
	var result := PackedFloat32Array()
	for y in range(1, height):
		var c := cell(col, y)
		var above := cell(col, y - 1)
		if (c == "#" or c == "=") and above != "#" and above != "=":
			result.append(float(y * tile_size))
	return result



## 拾取物與可互動物佔的範圍（世界座標）：近前景不蓋住它們。每個一格寬、從腳底往上兩格高。
func reachable_items() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for spawn in spawns:
		var res: Variant = spawn.get("resource")
		if res is CreditPileData or res is ConsumableData or res is StoryItemData or res is ThrowableData or res is WeaponGrantData \
				or res is WeaponUpgradeData or res is NpcData or res is MechanismData or res is ShopData or res is PortalData \
				or res is HidingSpotData:
			var feet: Vector2 = spawn["position"]
			result.append(Rect2(feet.x - tile_size * 0.5, feet.y - tile_size * 2.0, tile_size, tile_size * 2.0))
	return result

## 從格子 (x, y) 往下找到的第一個地表（實心或平台）的像素高度；沒有則為 INF。
func floor_below(x: int, y: int) -> float:
	for yy in range(maxi(0, y), height):
		var c := cell(x, yy)
		if c == "#" or c == "=":
			return float(yy * tile_size)
	return INF


func cell(x: int, y: int) -> String:
	if y < 0 or y >= rows.size() or x < 0 or x >= rows[y].length():
		return "."
	return rows[y][x]
