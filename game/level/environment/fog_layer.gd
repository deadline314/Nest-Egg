class_name FogLayer
extends Node2D
## 地面霧氣：貼地的半透明色帶與緩慢飄移的霧團，只畫在鏡頭範圍內。
## 霧貼著每一欄實心的地面（鏡頭中央往下第一個實心格的頂面），不畫進地面的剖面，也不積在懸空的單向走道上；
## 台階上的霧頂是一條平順的線，相鄰兩階接得起來，不會一階一塊直邊的長方形（NE-559）。
## 霧團是邊緣淡出的柔光，不是實心圓。

const BAND_HEIGHT := 70.0
## 地面斷掉的那一端（屋頂邊緣、坑口）色帶用這麼長淡出；旁邊是牆，或只是矮一點的台階就不淡。
const END_FADE := 56.0
const LOW_STEP := 32.0
## 霧頂的高度取左右各幾欄地面的平均。
const SMOOTH := 4
const BLOBS := 7
## 光源染色的影響距離與染色程度、光源清單的更新間隔（秒）。
const TINT_RANGE := 240.0
const TINT_STRENGTH := 0.7
const TINT_REFRESH := 0.25
## 找地面時從鏡頭中央往上多少像素開始找（讓站在中央平台上的角色腳下也有霧）。
const FLOOR_SEARCH_ABOVE := 40.0
## 霧團：柔光貼圖的不透明度（中心）、壓扁比例與中心離地的高度。貼著地面、又扁又淡，
## 才不會飄到桌子與門窗的高度，在沒有燈的牆上讀成一團光（BG-124、BG-140）。
const BLOB_ALPHA := 0.054
const BLOB_FLATTEN := 0.22
const BLOB_RISE := 6.3
const BLOB_RISE_STEP := 3.5

var ground_y := 320.0
## 關卡的格子資料，由關卡設定：有它就逐欄找地面；沒有（測試、預覽）就用 ground_y 一條線。
var layout: LevelLayout
var color := Color(0.55, 0.45, 0.85, 1.0)
## 濃度倍率（1 = 標準），由光影設定調整。
var density := 1.0

var _time := 0.0
## 附近光源（染色用），定期更新，不在每影格配置陣列。
var _tint_sources: Array[PointLight2D] = []
var _tint_refresh := 0.0
## 色帶的網格：看得到的欄、找地面的那一列、顏色都沒變就沿用。
var _band_key := []
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _triangles := PackedInt32Array()

func _ready() -> void:
	LightKit.mark_emissive(self)


func _process(delta: float) -> void:
	_time += delta
	_tint_refresh -= delta
	if _tint_refresh <= 0.0:
		_tint_refresh = TINT_REFRESH
		_tint_sources.clear()
		if LightQuality.volumetrics():
			for node in get_tree().get_nodes_in_group(LightKit.SCENE_LIGHTS):
				var light := node as PointLight2D
				if light != null and light.visible and light.enabled and light.energy > 0.3:
					_tint_sources.append(light)
	queue_redraw()


func _draw() -> void:
	var inverse := get_viewport().get_canvas_transform().affine_inverse()
	var view_size := get_viewport().get_visible_rect().size
	var top_left := inverse * Vector2.ZERO
	var bottom_right := inverse * view_size
	var left := top_left.x
	var right := bottom_right.x
	var from_y := (top_left.y + bottom_right.y) * 0.5 - FLOOR_SEARCH_ABOVE
	var step := float(layout.tile_size) if layout != null else BAND_HEIGHT
	# 兩側多看一段：剛出畫面的斷口與台階才不會讓霧突然跳掉。
	var margin := ceili(END_FADE / step) + SMOOTH
	var key := [floori(left / step) - margin, ceili(right / step) + margin, floori(from_y / step), Color(color, clampf(0.16 * density, 0.0, 1.0))]
	if key != _band_key:
		_band_key = key
		_build_band(key[0], key[1], from_y, step, key[3])
	if not _triangles.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _triangles, _points, _colors)
	var soft := LightKit.soft_texture()
	for i in BLOBS:
		var span := right - left + 200.0
		var blob_x := left - 100.0 + fposmod(i * 173.0 + _time * (8.0 + i * 2.0), span)
		var floor_y := _floor_at(blob_x, from_y)
		if floor_y == INF:
			continue
		var blob := Vector2(blob_x, floor_y - BLOB_RISE - (i % 3) * BLOB_RISE_STEP)
		var radius := 40.0 + (i % 4) * 12.0
		draw_texture_rect(soft, Rect2(blob - Vector2(radius, radius * BLOB_FLATTEN), Vector2(radius * 2.0, radius * 2.0 * BLOB_FLATTEN)), false,
				Color(_tinted(blob), clampf(BLOB_ALPHA * density, 0.0, 1.0)))


## 色帶：連著走得過去的欄是一段，每一欄三排頂點（霧頂、平順後的地面、真正的地面）。
func _build_band(first: int, last: int, from_y: float, step: float, tint: Color) -> void:
	_points.clear()
	_colors.clear()
	_triangles.clear()
	var floors := PackedFloat32Array()
	for column in range(first, last):
		floors.append(_floor_at((column + 0.5) * step, from_y))
	var start := 0
	while start < floors.size():
		var end := start + 1
		if floors[start] != INF:
			while end < floors.size() and absf(floors[end] - floors[end - 1]) <= LOW_STEP:
				end += 1
			var from_x := (first + start) * step
			var to_x := (first + end) * step
			var fade := minf(END_FADE, (to_x - from_x) * 0.5)
			var fade_left := start > 0 and _thins_out(from_x - 1.0, floors[start], from_y)
			var fade_right := end < floors.size() and _thins_out(to_x + 1.0, floors[end - 1], from_y)
			for i in range(start, end):
				for side in 2:
					var x := (first + i + side) * step
					var alpha := tint.a
					if fade_left:
						alpha *= clampf((x - from_x) / fade, 0.0, 1.0)
					if fade_right:
						alpha *= clampf((to_x - x) / fade, 0.0, 1.0)
					var ground := _lie(clampf(x, (first + i) * step + 0.01, (first + i + 1) * step - 0.01), floors[i])
					var even := _even(floors, i + side, start, end, first * step, step)
					var top := minf(even - BAND_HEIGHT, ground)
					var low := minf(even, ground)
					var thick := Color(tint, alpha * (low - top) / BAND_HEIGHT)
					_points.append_array([Vector2(x, top), Vector2(x, low), Vector2(x, ground)])
					_colors.append_array([Color(tint, 0.0), thick, thick])
				var base := _points.size() - 6
				_triangles.append_array([base, base + 3, base + 4, base, base + 4, base + 1, base + 1, base + 4, base + 5, base + 1, base + 5, base + 2])
		start = end


## 第 edge 條格線上平順後的地面：左右各 SMOOTH 欄（只算同一段）的平均。
func _even(floors: PackedFloat32Array, edge: int, start: int, end: int, origin: float, step: float) -> float:
	var total := 0.0
	var from := maxi(start, edge - SMOOTH)
	var to := mini(end, edge + SMOOTH)
	for i in range(from, to):
		total += _lie(origin + (i + 0.5) * step, floors[i])
	return total / (to - from)


## 地面的高度：斜坡上貼著斜面，不照格子一階一階切（BG-164）。
func _lie(x: float, floor_y: float) -> float:
	return minf(floor_y, layout.slope_height(x, floor_y)) if layout != null else floor_y


## 這一段的霧到這裡要淡掉：隔壁往下掉很多、是一道比霧矮的牆，或斜坡還在往上走（比找地面的高度高，找不到）。
func _thins_out(world_x: float, floor_y: float, from_y: float) -> bool:
	if layout != null and layout.slope_height(world_x, floor_y) != INF:
		return true
	var rise := floor_y - _floor_at(world_x, from_y)
	return _drops_off(world_x, floor_y, from_y) or (rise > LOW_STEP and rise < BAND_HEIGHT)


## 站在 floor_y 的地面上，隔壁 world_x 那一欄是不是空的（往下掉很多或沒有底）；是牆、矮台階或地圖外就不是。
func _drops_off(world_x: float, floor_y: float, from_y: float) -> bool:
	if layout == null:
		return false
	var column := int(floor(world_x / layout.tile_size))
	if column < 0 or column >= layout.width or layout.cell(column, int(floor_y / layout.tile_size) - 1) == LevelBuilder.SOLID:
		return false
	return _floor_at(world_x, from_y) - floor_y > LOW_STEP


## world_x 這一欄的地面高度（世界 y）：從 from_y 往下第一個實心格的頂面；沒有就回傳 INF。
## from_y 落在岩層裡時，岩層中間不是地面：往下找到空的地方再算。
## 單向平台不算：霧會沉到下面的地面，不會積在半空中的走道上。
func _floor_at(world_x: float, from_y: float) -> float:
	if layout == null:
		return ground_y
	var column := int(floor(world_x / layout.tile_size))
	if column < 0 or column >= layout.width:
		return INF
	for row in range(maxi(0, int(from_y / layout.tile_size)), layout.height):
		if layout.cell(column, row) == LevelBuilder.SOLID and layout.cell(column, row - 1) != LevelBuilder.SOLID:
			return float(row * layout.tile_size)
	return INF


## 霧團被附近光源染色：越靠近光源越接近光源的顏色，光池之外維持霧本來的冷色。
func _tinted(position: Vector2) -> Color:
	var result := color
	for light in _tint_sources:
		# 清單每 0.25 秒才更新，期間燈可能已被移除（壞掉、關卡中途生成的臨時燈）。
		if not is_instance_valid(light):
			continue
		var distance := light.global_position.distance_to(to_global(position))
		if distance < TINT_RANGE:
			var weight := (1.0 - distance / TINT_RANGE) * TINT_STRENGTH
			result = result.lerp(light.color, weight)
	return result
