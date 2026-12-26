class_name Downpipes
extends Node2D
## 店面和店面交界的雨水管：兩張牆的接縫藏在管子和它的影子裡。位置寫在環境主題的 downpipes（欄）。
## 畫在牆面上面，整條重畫過的背牆和一格一格拼的立面都用得到。

## 借後巷那組管線裡最粗的那一根，一節一節往上接。
const ART := "res://art/environment/scene_props/rain_chase_alley/rain_chase_alley__wall_pipe_run.png"
const FROM := Rect2(18.0, 58.0, 28.0, 236.0)
const WIDTH := 7.0
const TONE := Color(0.62, 0.62, 0.6)
const SHADOW := 7.0
const BELOW_ROOF := 3.0

var walls: BackWall
var tiles := PackedInt32Array()


func _draw() -> void:
	var geometry := walls.geometry
	var texture := walls.lit_texture(ART, Vector2i(108, 540))
	var scaled := FROM.size.x / WIDTH
	for tile in tiles:
		var col := tile / BackWallGeometry.PANEL_TILES
		if tile % BackWallGeometry.PANEL_TILES != 0 or col < 0 or col >= geometry.columns or geometry.visible_roof[col] == INF:
			push_error("[Downpipes] 第 %d 欄不是一間店面的左緣，那根雨水管不畫" % tile)
			continue
		var left := float(tile * walls.tile_size())
		var top := geometry.visible_roof[col] + BELOW_ROOF
		var bottom := geometry.ground[col]
		# 管子貼著牆，影子往兩邊淡掉：接縫兩側的明暗在這裡接起來。
		for side: float in [-1.0, 1.0]:
			var near := left + (WIDTH if side > 0.0 else 0.0)
			var far := near + SHADOW * side
			draw_polygon(PackedVector2Array([Vector2(near, top), Vector2(far, top), Vector2(far, bottom), Vector2(near, bottom)]),
					PackedColorArray([Color(0, 0, 0, 0.5), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.5)]))
		var step := FROM.size.y / scaled
		var y := bottom
		while y > top:
			var shown := minf(step, y - top)
			draw_texture_rect_region(texture, Rect2(left, y - shown, WIDTH, shown),
					Rect2(FROM.position.x, FROM.end.y - shown * scaled, FROM.size.x, shown * scaled), TONE)
			y -= shown
