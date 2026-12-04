extends RefCounted
## BG-114：整理過的區域的背景不能再長回來。照 data/environment/clutter_limits.json，對列出來的區域逐個畫面寬檢查：
## 亮窗的顏色與數量、安靜區、遠景的燈點、近前景件數、自己會動的擺設。最後故意換回一排彩色亮窗，確認檢查真的會失敗。

const LIMITS := "res://data/environment/clutter_limits.json"
const LEVEL := "res://data/levels/%s.tres"
const THEME := "res://data/environment/themes/%s.tres"
const OLD_FACADES: Array[String] = ["res://data/environment/facades/shopfront.tres", "res://data/environment/facades/apartment.tres"]
const OLD_SKYLINE := "res://art/environment/backdrop/far_skyline.webp"
const PANEL := BackWallGeometry.PANEL_TILES
## 一扇亮窗在縮到 THUMB 寬的發光圖上至少幾個像素；亮到多少才算亮；多鮮豔才算重點色。
const THUMB := 48
const MIN_PIXELS := 6
const LIT := 0.14
const VIVID := 0.22

static var _lights: Dictionary = {}


static func run(suite: TestSuite) -> void:
	var limits: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIMITS))
	suite.check(limits is Dictionary and not (limits as Dictionary).get("areas", {}).is_empty(), "the clutter limits are readable")
	if not limits is Dictionary:
		return
	var screen := int(limits["screen_tiles"])
	for id: String in limits["areas"]:
		var data := load(LEVEL % id) as LevelData
		var layout := LevelBuilder.parse(data)
		var problems := _area_problems(data, layout, data.environment, limits["areas"][id], screen)
		suite.check(problems.is_empty(), "%s stays tidy (%s)" % [id, "; ".join(problems.slice(0, 4))])
		var old := data.environment.duplicate(true) as EnvironmentTheme
		var coloured: Array[FacadeData] = []
		for path in OLD_FACADES:
			coloured.append(load(path) as FacadeData)
		for zone in old.zones:
			zone.facades = coloured
		var broken := _area_problems(data, layout, old, limits["areas"][id], screen)
		suite.check(broken.size() > 0, "putting the rows of coloured lit windows back into %s fails the check" % id)
		if not data.environment.backdrop.is_empty():
			var skyline := data.environment.duplicate() as EnvironmentTheme
			var layer := data.environment.backdrop[0].duplicate() as BackdropLayer
			layer.texture = OLD_SKYLINE
			skyline.backdrop = [layer] as Array[BackdropLayer]
			suite.check(_area_problems(data, layout, skyline, limits["areas"][id], screen).size() > 0, "putting the skyline full of lit windows back behind %s fails the check" % id)
	_lights.clear()


static func _area_problems(data: LevelData, layout: LevelLayout, theme: EnvironmentTheme, limit: Dictionary, screen: int) -> PackedStringArray:
	var problems := PackedStringArray()
	for window in count_windows(data, layout, theme, screen):
		var where := "columns %d-%d" % [window["from"], window["to"]]
		if window["lit"] > int(limit["lit_per_screen"]):
			problems.append("%s have %d lit windows, at most %d" % [where, window["lit"], limit["lit_per_screen"]])
		if window["hues"] > int(limit["facade_hues"]):
			problems.append("%s have lit windows in %d colours, at most %d" % [where, window["hues"], limit["facade_hues"]])
		if window["quiet"] < int(limit["quiet_tiles"]):
			problems.append("%s have no calm stretch of %d tiles (longest %d)" % [where, limit["quiet_tiles"], window["quiet"]])
		if window["fronts"] > int(limit["foreground_per_screen"]):
			problems.append("%s have %d foreground pieces, at most %d" % [where, window["fronts"], limit["foreground_per_screen"]])
		if window["moving"] > int(limit["moving_per_screen"]):
			problems.append("%s have %d props moving on their own, at most %d" % [where, window["moving"], limit["moving_per_screen"]])
	for layer in theme.backdrop:
		var lights := _lights_in(layer.glow_path())
		if int(lights["count"]) > int(limit["backdrop_lights"]) or (lights["hues"] as Dictionary).size() > int(limit["facade_hues"]):
			problems.append("%s has %d lights in %d colours" % [layer.texture.get_file(), lights["count"], (lights["hues"] as Dictionary).size()])
	return problems


## 逐個畫面寬數：亮窗、亮窗的顏色、最長的安靜區（格）、近前景、自己會動的擺設。盤點與檢查用同一個算法。
static func count_windows(data: LevelData, layout: LevelLayout, theme: EnvironmentTheme, screen: int) -> Array[Dictionary]:
	var windows: Array[Dictionary] = []
	var walls := BackWallGeometry.new()
	walls.setup(layout, hash(data.id), theme)
	var props := data.load_props()
	var moving := PackedInt32Array()
	var occupied: Array[Vector2i] = []
	for entry in props:
		var prop := _prop(str(entry["id"]), theme)
		if prop == null:
			continue
		occupied.append(Vector2i(int(entry["x"]), int(entry["x"]) + ceili(prop.size.x / layout.tile_size)))
		if _moves(prop):
			moving.append(int(entry["x"]))
	var enemy_x := PackedFloat32Array()
	for spawn in layout.spawns:
		if spawn["resource"] is EnemyData:
			enemy_x.append((spawn["position"] as Vector2).x)
	var near := NearForeground.plan(data.load_layout_value("near_foreground"),
			func(x: float) -> float: return layout.surface_heights[clampi(int(x / layout.tile_size), 0, layout.surface_heights.size() - 1)],
			enemy_x, float(layout.tile_size), str(data.id), layout.ground_y, layout.stand_heights, layout.reachable_items())
	for from in range(0, maxi(1, layout.width - screen + 1), PANEL):
		var to := mini(from + screen, layout.width)
		var lit := 0
		var hues := {}
		var quiet := 0
		var run := 0
		for col in range(from / PANEL, ceili(float(to) / PANEL)):
			var here := 0
			for part: Dictionary in (walls.modules[col] if col < walls.modules.size() else []):
				if float((part["rect"] as Rect2).position.y) >= walls.ground[col]:
					continue  # 地面以下，走道上看不到
				var lights := _lights_in(FacadeData.glow_path(str(part["path"])))
				here += int(lights["count"])
				hues.merge(lights["hues"])
			lit += here
			for x in range(maxi(from, col * PANEL), mini(to, (col + 1) * PANEL)):
				var empty := here == 0 and not occupied.any(func(span: Vector2i) -> bool: return span.x <= x and span.y > x)
				run = run + 1 if empty else 0
				quiet = maxi(quiet, run)
		var alive := 0
		for x in moving:
			alive += 1 if x >= from and x < to else 0
		windows.append({"from": from, "to": to, "lit": lit, "hues": hues.size(), "quiet": quiet, "moving": alive,
				"fronts": near.filter(func(item: Dictionary) -> bool: return _front_x(item) >= from * layout.tile_size and _front_x(item) < to * layout.tile_size).size()})
	return windows


static func _front_x(item: Dictionary) -> float:
	return (item["rect"] as Rect2).get_center().x


static func _prop(id: String, theme: EnvironmentTheme) -> PropData:
	for dir: String in [theme.prop_dir] + Array(theme.extra_prop_dirs):
		var path := dir.path_join(id + ".tres")
		if ResourceLoader.exists(path):
			return load(path) as PropData
	return null


## 不用碰、自己會動的擺設（燈的明滅不算，那是光不是動作）。
static func _moves(prop: PropData) -> bool:
	return prop.sway > 0.0 or prop.steam or not prop.steam_wisps.is_empty() or (not prop.sway_parts.is_empty() and prop.part_sway > 0.0) or prop.flow_region.has_area()


## 一張發光圖裡有幾個亮塊、分屬哪些色相（12 等分；很淡的光不算顏色）。{"count": int, "hues": {色相: true}}
static func _lights_in(path: String) -> Dictionary:
	if _lights.has(path):
		return _lights[path]
	var result := {"count": 0, "hues": {}}
	if ResourceLoader.exists(path):
		var image := (load(path) as Texture2D).get_image()
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		var wide := image.get_width() > image.get_height() * 3  # 遠景是一整條，縮太小燈點會不見
		var width := THUMB * (16 if wide else 1)
		image.resize(width, maxi(1, width * image.get_height() / image.get_width()), Image.INTERPOLATE_BILINEAR)
		var size := image.get_size()
		var seen := PackedByteArray()
		seen.resize(size.x * size.y)
		for y in size.y:
			for x in size.x:
				if seen[y * size.x + x] == 1 or not _lit(image.get_pixel(x, y)):
					continue
				var sum := Vector3.ZERO
				var count := 0
				var queue: Array[Vector2i] = [Vector2i(x, y)]
				seen[y * size.x + x] = 1
				while not queue.is_empty():
					var at: Vector2i = queue.pop_back()
					var pixel := image.get_pixelv(at)
					sum += Vector3(pixel.r, pixel.g, pixel.b)
					count += 1
					for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
						var next := at + step
						if next.x >= 0 and next.y >= 0 and next.x < size.x and next.y < size.y and seen[next.y * size.x + next.x] == 0 and _lit(image.get_pixelv(next)):
							seen[next.y * size.x + next.x] = 1
							queue.append(next)
				if count >= (2 if wide else MIN_PIXELS):
					result["count"] += 1
					var colour := Color(sum.x / count, sum.y / count, sum.z / count)
					if colour.s > VIVID:
						result["hues"][int(colour.h * 12.0)] = true
	_lights[path] = result
	return result


static func _lit(pixel: Color) -> bool:
	return maxf(pixel.r, maxf(pixel.g, pixel.b)) * pixel.a > LIT
