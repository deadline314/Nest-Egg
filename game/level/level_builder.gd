class_name LevelBuilder
extends RefCounted
## 把 LevelData（ASCII 地圖 + legend）解析成 LevelLayout。
## 只做解析，不建立節點；遇到格式問題會修正並記錄警告，而不是讓遊戲崩潰。

const SOLID := "#"
const PLATFORM := "="
const SPIKES := "^"
const LASER := "|"
## 光橋：看不見的單向平台，只有被場景燈照到時才顯示出來（碰撞一直都在）。
const GHOST := "~"
const PLAYER_START := "P"
const CHECKPOINT := "C"
const HEALTH := "H"
const ARENA := "B"
const LAMP := "*"
const STORY := "&"
const EMPTY := "."


static func parse(data: LevelData) -> LevelLayout:
	var layout := LevelLayout.new()
	if data == null:
		layout.warnings.append("LevelData 為 null")
		return layout
	layout.tile_size = maxi(4, data.tile_size)
	layout.height = maxi(1, data.height)
	var document := data.load_layout_document()
	var segments: Array[PackedStringArray] = data.load_segments(document) if document != null else []
	layout.rows = _compose_rows(segments, layout)
	layout.width = layout.rows[0].length() if not layout.rows.is_empty() else 0
	if layout.width == 0:
		layout.warnings.append("地圖是空的")
		return layout
	_read_slopes(document.data.get("slopes", []), layout)
	_scan_cells(data, layout)
	_mark_elevated_credits(layout, document.data.get("capability_targets", {}))
	layout.solid_rects = _merge_cells(layout, SOLID, true, true)
	layout.platform_rects = _merge_cells(layout, PLATFORM, true, false)
	layout.spike_rects = _merge_cells(layout, SPIKES, true, false)
	layout.laser_rects = _merge_cells(layout, LASER, false, true)
	layout.ghost_rects = _merge_cells(layout, GHOST, true, false)
	_compute_surfaces(layout)
	_assign_story_triggers(data, layout)
	if not layout.has_player_start:
		layout.warnings.append("地圖缺少玩家起點 P")
	for warning in layout.warnings:
		push_warning("[LevelBuilder] %s: %s" % [data.id, warning])
	return layout


## 斜坡（BG-164）：地圖 JSON 的 slopes，{ "x0", "x1"：從哪一欄的左邊到哪一欄的右邊, "y0", "y1"：兩端的地面列 }。太陡或超出地圖的略過。
## 有寫 "kind"（stands.json 的種類）的是懸空的斜面（BG-167）：斷掉的線槽、塌下來的屋頂。
const STEEPEST := 0.6

static func _read_slopes(raw: Variant, layout: LevelLayout) -> void:
	if not raw is Array:
		layout.warnings.append("slopes 必須是陣列")
		return
	for entry: Variant in raw:
		if not entry is Dictionary or not entry.has_all(["x0", "x1", "y0", "y1"]):
			layout.warnings.append("斜坡缺 x0、x1、y0 或 y1：%s" % [entry])
			continue
		var line := Vector4(entry["x0"], entry["y0"], float(entry["x1"]) + 1.0, entry["y1"])
		if line.x < 0.0 or line.z > layout.width or line.z <= line.x or minf(line.y, line.w) < 0.0 or maxf(line.y, line.w) >= layout.height \
				or absf(line.w - line.y) > (line.z - line.x) * STEEPEST:
			layout.warnings.append("斜坡太陡或超出地圖，已略過：%s" % [entry])
			continue
		(layout.ramps if entry.has("kind") else layout.slopes).append(line * layout.tile_size)
		var kind: Dictionary = StandLook.kinds().get(entry.get("kind", ""), {})
		if float(kind.get("steps", 0.0)) > 0.0:
			layout.stairs[line * layout.tile_size] = float(kind["steps"])


## 把各分段左右串接；列數不足或寬度不一致時補空氣並警告。
static func _compose_rows(segments: Array[PackedStringArray], layout: LevelLayout) -> PackedStringArray:
	var rows := PackedStringArray()
	rows.resize(layout.height)
	rows.fill("")
	for index in segments.size():
		var lines := segments[index]
		if lines.size() != layout.height:
			layout.warnings.append("第 %d 段有 %d 列，預期 %d 列" % [index, lines.size(), layout.height])
		var segment_width := 0
		for line in lines:
			segment_width = maxi(segment_width, line.length())
		for y in layout.height:
			var line: String = lines[y] if y < lines.size() else ""
			if line.length() < segment_width:
				layout.warnings.append("第 %d 段第 %d 列寬度不足，已補空氣" % [index, y])
				line = line.rpad(segment_width, EMPTY)
			rows[y] += line
	return rows


static func _mark_elevated_credits(layout: LevelLayout, targets: Variant) -> void:
	if not targets is Dictionary or targets.size() > 32:
		layout.warnings.append("capability_targets 必須是最多 32 個格位的物件")
		return
	if targets.is_empty():
		return
	for spawn: Dictionary in layout.spawns:
		if not spawn["resource"] is CreditPileData:
			continue
		var cell: Vector2i = spawn["cell"]
		var key := "%d,%d" % [cell.x, cell.y]
		if not targets.has(key):
			continue
		var target: Variant = targets[key]
		# 要空中衝刺才到得了的信用點（NE-462）沒有旗標；一樣要站上高臺才撿得到，從下面跳起來碰到圖示不算。
		var dash_target: bool = target is Dictionary and target.size() == 1 and target.get("ability") == "dash"
		if not dash_target and (not target is Dictionary or target.get("ability") != "air_jump" or not target.get("flag") is String or target["flag"].is_empty()):
			layout.warnings.append("capability_targets[%s] 的能力或旗標無效" % key)
			continue
		spawn["elevated_credit"] = true


static func _scan_cells(data: LevelData, layout: LevelLayout) -> void:
	var unknown: Dictionary = {}
	for y in layout.height:
		for x in layout.width:
			var c := layout.cell(x, y)
			match c:
				SOLID, PLATFORM, SPIKES, LASER, GHOST, EMPTY, " ":
					pass
				PLAYER_START:
					if layout.has_player_start:
						layout.warnings.append("有多個玩家起點，使用第一個")
					else:
						layout.has_player_start = true
						layout.player_start = layout.cell_to_feet(x, y)
				CHECKPOINT:
					layout.checkpoints.append(layout.cell_to_feet(x, y))
				HEALTH:
					layout.health_pickups.append(layout.cell_to_feet(x, y))
				STORY:
					layout.story_triggers.append({"x": float(x * layout.tile_size), "scene": &""})
				LAMP:
					layout.lamps.append(Vector2((x + 0.5) * layout.tile_size, y * layout.tile_size))
				ARENA:
					var arena := float(x * layout.tile_size)
					layout.arena_x = arena if layout.arena_x < 0.0 else minf(layout.arena_x, arena)
				_:
					if c.is_valid_int():
						_add_hint(data, layout, c, x, y)
					elif data.decor.has(c):
						layout.decor.append({"kind": data.decor[c], "cell": Vector2i(x, y),
								"position": Vector2(x, y) * layout.tile_size})
					elif data.legend.has(c):
						_add_spawn(data.legend[c], layout, c, x, y)
					elif not unknown.has(c):
						unknown[c] = true
						layout.warnings.append("未知字元 '%s'（第 %d 列第 %d 欄），視為空氣" % [c, y, x])


## & 字元由左至右對應 LevelData.story_triggers；數量不符時記錄警告。
static func _assign_story_triggers(data: LevelData, layout: LevelLayout) -> void:
	layout.story_triggers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["x"] < b["x"])
	if layout.story_triggers.size() != data.story_triggers.size():
		layout.warnings.append("劇情觸發點 & 有 %d 個，但 story_triggers 有 %d 筆" % [layout.story_triggers.size(), data.story_triggers.size()])
	for i in layout.story_triggers.size():
		layout.story_triggers[i]["scene"] = StringName(data.story_triggers[i]) if i < data.story_triggers.size() else &""


## 計算每欄的地表高度與是否有屋頂（雨、霧、背牆、倒影都依此判斷）。
static func _compute_surfaces(layout: LevelLayout) -> void:
	layout.surface_heights.resize(layout.width)
	layout.covered_columns.resize(layout.width)
	# 街道地面（ground_y）只看實心地形：單向平台是街道上方的雨棚或走道，寬的雨棚不能把前景欄杆拉上來蓋住真正的地面。
	var heights: Array[float] = []
	for x in layout.width:
		var surface := INF
		var street := INF
		for y in layout.height:
			var c := layout.cell(x, y)
			if surface == INF and (c == SOLID or c == PLATFORM):
				surface = layout.floor_below(x, y)
			if c == SOLID:
				street = float(y * layout.tile_size)
				break
		layout.surface_heights[x] = surface
		layout.covered_columns[x] = 1 if layout.cell(x, 0) == SOLID else 0
		if street != INF and street > 0.0:
			heights.append(street)
	heights.sort()
	layout.ground_y = heights[heights.size() / 2] if not heights.is_empty() else layout.pixel_size().y


static func _add_hint(data: LevelData, layout: LevelLayout, c: String, x: int, y: int) -> void:
	var index := c.to_int() - 1
	if index < 0 or index >= data.hints.size():
		layout.warnings.append("教學看板 '%s' 沒有對應的 hints 文字" % c)
		return
	layout.hints.append({"text": data.hints[index], "position": layout.cell_to_feet(x, y)})


static func _add_spawn(resource: Variant, layout: LevelLayout, c: String, x: int, y: int) -> void:
	var res := resource as Resource
	if res == null:
		layout.warnings.append("legend '%s' 沒有指定資源" % c)
		return
	var entry := {"resource": res, "position": layout.cell_to_feet(x, y), "cell": Vector2i(x, y)}
	if res is EnemyData and (res as EnemyData).is_boss:
		if not layout.boss_spawn.is_empty():
			layout.warnings.append("有多個頭目，使用第一個")
		else:
			layout.boss_spawn = entry
	else:
		layout.spawns.append(entry)


## 貪婪合併相同字元的格子成矩形，大幅減少碰撞形狀與繪製數量。
static func _merge_cells(layout: LevelLayout, ch: String, grow_x: bool, grow_y: bool) -> Array[Rect2i]:
	var w := layout.width
	var h := layout.height
	var used := PackedByteArray()
	used.resize(w * h)
	used.fill(0)
	var result: Array[Rect2i] = []
	for y in h:
		for x in w:
			if used[y * w + x] != 0 or layout.cell(x, y) != ch:
				continue
			var rw := 1
			if grow_x:
				while x + rw < w and used[y * w + x + rw] == 0 and layout.cell(x + rw, y) == ch:
					rw += 1
			var rh := 1
			if grow_y:
				while y + rh < h and _row_span_free(layout, used, x, y + rh, rw, ch):
					rh += 1
			for yy in range(y, y + rh):
				for xx in range(x, x + rw):
					used[yy * w + xx] = 1
			result.append(Rect2i(x, y, rw, rh))
	return result


static func _row_span_free(layout: LevelLayout, used: PackedByteArray, x: int, y: int, span: int, ch: String) -> bool:
	for xx in range(x, x + span):
		if used[y * layout.width + xx] != 0 or layout.cell(xx, y) != ch:
			return false
	return true
