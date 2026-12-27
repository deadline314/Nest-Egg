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
## 掛著或架高的實心物（抽油煙機箱、架高的倉櫃）佔的格子：擋路，但不是地面，樓房不能從它頂上開始蓋（BG-163）。
var fixtures: Array[Rect2i] = []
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
## 斜坡（BG-164）：每一段是地面線的左端與右端（世界像素：x 左、y 左、x 右、y 右）。格子只填到斜線以下整格的地方，
## 斜線和格子之間那一塊由 Terrain 補成斜面。
var slopes: Array[Vector4] = []
## 懸空的斜面（BG-167，斜坡有寫 kind 的那幾段）：只有上面踩得住，從底下走得過去；圖由 StandLook 畫。
var ramps: Array[Vector4] = []
## 其中是樓梯的（種類有寫 steps）：亮的是每一階的前緣，不畫整條亮邊。
var stairs: Dictionary[Vector4, float] = {}


## 懸空的斜面每一欄踩在哪一格（算站在中間那個高度），檢查走不走得到用。
func ramp_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for ramp in ramps:
		for x in range(int(ramp.x / tile_size), int(ramp.z / tile_size)):
			cells.append(Vector2i(x, int(lerpf(ramp.y, ramp.w, ((x + 0.5) * tile_size - ramp.x) / (ramp.z - ramp.x)) / tile_size)))
	return cells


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


## 斜坡在這個世界 x 的高度；沒有斜坡是 INF。near 是要找哪一層的斜坡（同一欄上下可能各有一段）。
func slope_height(x: float, near: float) -> float:
	var best := INF
	for slope in slopes:
		if x < slope.x or x > slope.z:
			continue
		var y := lerpf(slope.y, slope.w, (x - slope.x) / (slope.z - slope.x))
		if absf(y - near) < absf(best - near):
			best = y
	return best if absf(best - near) <= tile_size * 2.0 else INF


func is_fixture(x: int, y: int) -> bool:
	for rect in fixtures:
		if rect.has_point(Vector2i(x, y)):
			return true
	return false


## 地面不積水的欄：有屋頂的，和斜坡（水往下流走了，也就沒有倒影）。
func dry_columns() -> PackedByteArray:
	var dry := covered_columns.duplicate()
	for slope in slopes:
		for x in range(int(slope.x / tile_size), mini(ceili(slope.z / tile_size), dry.size())):
			dry[x] = 1
	return dry


## 從上面看下去第一個踩得到的是架子或走道的欄（1），其餘是地面（0）。
func platform_columns() -> PackedByteArray:
	var found := PackedByteArray()
	found.resize(width)
	for cells in platform_rects:
		for x in range(cells.position.x, cells.end.x):
			if is_equal_approx(surface_heights[x], float(cells.position.y * tile_size)):
				found[x] = 1
	return found


## 這一格有沒有被斜坡蓋到（格子本身是空的，裡面有一塊斜面）。
func on_slope(x: int, y: int) -> bool:
	for slope in slopes:
		var left := maxf(x * tile_size, slope.x)
		var right := minf((x + 1) * tile_size, slope.z)
		if right <= left:
			continue
		var a := lerpf(slope.y, slope.w, (left - slope.x) / (slope.z - slope.x))
		var b := lerpf(slope.y, slope.w, (right - slope.x) / (slope.z - slope.x))
		if minf(a, b) < (y + 1) * tile_size - 0.01 and maxf(a, b) > y * tile_size + 0.01:
			return true
	return false


## 格子地面 y（第 x 欄）上面有斜面就換成斜面的高度。
func _with_slope(x: int, y: float) -> float:
	if slopes.is_empty() or y == INF:
		return y
	var slope := slope_height((x + 0.5) * tile_size, y)
	return minf(y, slope)


## 格子 → 腳底座標（格子底邊中點；在斜坡上就是斜面）。
func cell_to_feet(x: int, y: int) -> Vector2:
	return Vector2((x + 0.5) * tile_size, _with_slope(x, (y + 1) * tile_size) if on_slope(x, y) or cell(x, y + 1) == "#" else float((y + 1) * tile_size))


## 這一欄（世界座標 x）所有站得住的地方：上面一格是空的實心或平台，回傳腳底的 y（像素）。
## 近前景用它避開每一個站位的頭部高度（NE-462）。
func stand_heights(x: float) -> PackedFloat32Array:
	var col := clampi(int(x / tile_size), 0, maxi(0, width - 1))
	var result := PackedFloat32Array()
	for y in range(1, height):
		var c := cell(col, y)
		var above := cell(col, y - 1)
		if (c == "#" or c == "=") and above != "#" and above != "=":
			result.append(_with_slope(col, float(y * tile_size)) if c == "#" else float(y * tile_size))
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
	var ramp := _ramp_below((x + 0.5) * tile_size, float(y * tile_size))
	for yy in range(maxi(0, y), height):
		var c := cell(x, yy)
		if c == "#" or c == "=":
			return minf(ramp, _with_slope(x, float(yy * tile_size)) if c == "#" else float(yy * tile_size))
	return ramp


## 世界 (x, y) 往下第一段懸空斜面的高度；沒有是 INF。
func _ramp_below(x: float, y: float) -> float:
	var best := INF
	for ramp in ramps:
		if x >= ramp.x and x <= ramp.z:
			var at := lerpf(ramp.y, ramp.w, (x - ramp.x) / (ramp.z - ramp.x))
			if at >= y:
				best = minf(best, at)
	return best


func cell(x: int, y: int) -> String:
	if y < 0 or y >= rows.size() or x < 0 or x >= rows[y].length():
		return "."
	return rows[y][x]
