class_name QuestMapCanvas
extends Control
## 靜態地圖貼圖按探索版本快取；標記是可聚焦按鈕，手把也能閱讀說明。
## 區域地圖：只畫已探索地形的邊（亮）與實心（暗），空中不填色；寬而矮的區域依高度放大並以主角（或目標）為中心，
## 底部附整區縮圖與目前視窗框；畫面外的出口與目標貼邊標出名稱。
## 世界地圖：有城市示意圖的章節（CityMap）照圖擺，去過的是實線方塊、只知道有的是虛線、不知道的不畫；其他章節依出入口在區域裡的方向（左右上下）排出相對位置，連線走直角。

signal marker_selected(text: String)
signal area_selected(path: String)
## 世界地圖上焦點或游標移到某個區域（左欄顯示那個區域的事）。
signal area_focused(path: String)
signal connection_selected(path: String, landing: StringName)
## 每次重建標記之後發出（畫面用來更新探索百分比等統計）。
signal refreshed
const SYMBOLS := {"player": "▲", "exit": "↔", "checkpoint": "◆", "shop": "＄", "pickup": "＋", "goal": "◎", "gate": "▣"}
## 你在這裡：和其他標記分得開的顏色。
static var HERE := UiStyle.color(&"here")
## 城市示意圖上寫名字的那一條有多高、第二行多高、名字比地方寬多少還寫得下一行（示意圖上的長度）。
const CITY_NAME := 15.0
const CITY_NAME_ROW := 9.0
const CITY_NAME_SPARE := 24.0
static var COLORS := {"player": HERE, "exit": UiStyle.color(&"ink"), "checkpoint": UiStyle.color(&"ink"), "shop": UiStyle.color(&"ink"), "pickup": UiStyle.color(&"accent"), "goal": UiStyle.color(&"accent"), "gate": UiStyle.color(&"danger")}
## 會動的樣式的線是洋紅，和「過不去」的紅太近，過得去的路改用數據色。
static var WORLD_OPEN := Color(UiStyle.color(&"data" if UiFx.on() else &"line"), 0.75 if UiFx.on() else 0.95)
static var WORLD_BLOCKED := Color(UiStyle.color(&"danger"), 0.9)
static var WORLD_UNKNOWN := Color(Color(UiStyle.color(&"line"), 0.5), 0.9)
## 區域地形由亮到暗：能站的面、牆與天花板的邊、牆和平台的本體、走過的空處；沒去過的地方不畫。
static var STAND := UiStyle.color(&"ink")
static var EDGE := UiStyle.color(&"line")
static var ROCK := UiStyle.color(&"line").darkened(0.62)
static var SEEN := Color(UiStyle.color(&"accent"), 0.012)
## 地形貼圖每格的像素數：邊線佔一像素，本體才看得出是一整塊。
const CELL_PX := 4
const PAD := 10.0
const MARKER := Vector2(12, 12)
## 區域地圖每格的最小與最大顯示尺寸：太小看不出地形，太大會把小房間撐滿整個畫面。
const MIN_CELL := 4.5
const MAX_CELL := 6.0
const OVERVIEW_H := 14.0
## 縮放倍率：AUTO_ZOOM 表示依走過的範圍決定，剛進一區時放大到主角附近，走得越遠看得越廣。
const AUTO_ZOOM := 0.0
const MAX_ZOOM := 4.0
## 走過的範圍外再留幾格，看得到接下來往哪裡走。
const AUTO_ZOOM_MARGIN := 3.0
const WORLD_NODE := Vector2(104, 20)
## 共用同一條空隙的連線錯開的條數與間距（欄間空隙最窄約 8 像素）。
const WORLD_LANES := 3
const WORLD_LANE_GAP := 2.0

var maps: QuestMapIndex
var state: QuestMapState
var path := ""
var player_path := ""
var player_position := Vector2.ZERO
var goal: Dictionary = {}
var goal_name := ""
var flags: Dictionary = {}
var world: Dictionary = {}
var world_mode := false
var allow_portal_links := true
var hidden_marker_kinds: Dictionary[String, bool] = {}
## 這一區目前已經找到的標記種類（圖例用：還沒找到的先變暗）。
var found_kinds: Dictionary[String, bool] = {}
var latest_checkpoint_position := Vector2.INF
var language := StoryLocale.SOURCE_LANGUAGE
## 世界地圖的區域名稱是否折成兩行（欄寬放不下一行時）。
var _wrap_names := false
var zoom := 1.0
## An unset manual center keeps the existing player/goal framing.
var pan_center := Vector2.INF
var builds := 0
## 目前區域已探索的可通行格子比例（0～1），隨貼圖一起快取。
var explored_ratio := 0.0
## 頁切換與關閉覆蓋畫面會銷毀 Canvas，因此地形快取跨實例保存。
## 弱引用不延長關卡／新遊戲的生命；同一章每區只留最新版。
static var _cache: Dictionary = {}
static var _cache_state: WeakRef
static var _cache_maps: WeakRef
static var _cache_parse_count := -1
var _texture: Texture2D
## 縮圖用的地形，每格一像素：縮得很小時邊線才不會被略過。
var _overview_texture: Texture2D
## 還沒打破的秘密牆：畫成普通的牆，地圖不洩漏密道。
var _secret_walls: Array[Rect2i] = []
var _map_rect := Rect2()
var _map_cells := Vector2.ZERO
var _cell_pixels := 0.0
var _view := Rect2()
## 自動縮放時的中心（走過範圍的中央）；INF 表示照主角或目標置中。
var _auto_center := Vector2.INF
var _overview := Rect2()
## 這一章的城市示意圖（沒有就是 null）、圖畫在哪裡、去過的地方，以及世界地圖上找得到哪些東西（圖例用）。
var _city: CityMap
var _city_rect := Rect2()
var _city_visited: Array[int] = []
var _city_shown: Array[int] = []
var _city_view: QuestMapCityView
var world_kinds: Dictionary[String, bool] = {}
var _lines: Array[PackedVector2Array] = []
var _line_colors: PackedColorArray = []
var _markers: Array[Button] = []
var _labels: Array[Label] = []
## Layout passes resize the canvas several times in one frame; rebuild once, at the final size.
var _refresh_queued := false
var _built_size := Vector2(-1, -1)


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	resized.connect(queue_refresh)


## Coalesced rebuild for layout-driven changes: at most once per frame, skipped when the
## size already matches the last build. Use refresh() after changing zoom, path or goal.
func queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_flush_refresh.call_deferred()


func _flush_refresh() -> void:
	_refresh_queued = false
	if size != _built_size:
		refresh()


func refresh() -> void:
	if not is_inside_tree() or maps == null or state == null or size.x < 1 or size.y < 1:
		return
	_built_size = size
	var owner := get_viewport().gui_get_focus_owner() as Button
	var focus_key := str(owner.get_meta(&"nav_key", "")) if owner != null and owner.get_parent() == self else ""
	for button in _markers:
		remove_child(button)
		button.queue_free()
	_markers.clear()
	for label in _labels:
		remove_child(label)
		label.queue_free()
	_labels.clear()
	_lines.clear()
	_line_colors.clear()
	_texture = null
	_overview = Rect2()
	_city = null
	world_kinds.clear()
	if _city_view != null:
		_city_view.visible = world_mode
	_map_cells = Vector2.ZERO
	_cell_pixels = 0.0
	if world_mode:
		_world_map()
	elif maps.areas.has(path):
		_region_map()
	if not focus_key.is_empty():
		for button in _markers:
			if button.get_meta(&"nav_key") == focus_key:
				button.grab_focus()
				break
	queue_redraw()
	refreshed.emit()


# ---------------------------------------------------------------------------
# 區域地圖
# ---------------------------------------------------------------------------

func _region_map() -> void:
	var area: Dictionary = maps.areas[path]
	var layout: LevelLayout = area["layout"]
	if _cache_state == null or _cache_state.get_ref() != state or _cache_maps == null or _cache_maps.get_ref() != maps or _cache_parse_count != maps.parse_count:
		_cache.clear()
		_cache_state = weakref(state)
		_cache_maps = weakref(maps)
		_cache_parse_count = maps.parse_count
	_secret_walls = maps.secret_walls(path, world)
	var revision := [state.exploration_revision(path), _secret_walls]
	if not _cache.has(path) or _cache[path]["revision"] != revision:
		_cache[path] = _build_terrain(layout)
		_cache[path]["revision"] = revision
		builds += 1
	_texture = _cache[path]["texture"]
	_overview_texture = _cache[path]["overview"]
	explored_ratio = _cache[path]["ratio"]
	var cells := Vector2(layout.width, layout.height)
	var avail := size - Vector2(PAD, PAD) * 2
	if zoom <= AUTO_ZOOM:
		zoom = _auto_zoom(cells, avail)
	var factor := _cell_size(cells, avail)
	if cells.x * factor > avail.x + 0.5:
		# 寬區域：底部留給整區縮圖，地圖再依剩下的高度放大。
		avail.y -= OVERVIEW_H + 4
		factor = _cell_size(cells, avail)
	_view = Rect2(Vector2(PAD, PAD), avail)
	var focus := cells * 0.5
	if path == player_path and goal_name.is_empty():
		focus = player_position / layout.tile_size
	elif goal.get("level", "") == path:
		var goal_cell: Array = goal.get("cell", [0, 0])
		focus = Vector2(goal_cell[0], goal_cell[1])
	if pan_center.is_finite():
		focus = pan_center
	elif _auto_center.is_finite():
		focus = _auto_center
	_map_cells = cells
	_cell_pixels = factor
	var display := cells * factor
	var origin := _view.position + (avail - display) * 0.5
	if display.x > avail.x:
		origin.x = clampf(_view.get_center().x - focus.x * factor, _view.end.x - display.x, _view.position.x)
	if display.y > avail.y:
		origin.y = clampf(_view.get_center().y - focus.y * factor, _view.end.y - display.y, _view.position.y)
	_map_rect = Rect2(origin, display)
	if display.x > avail.x + 0.5:
		_overview = Rect2(PAD, size.y - PAD - OVERVIEW_H, avail.x, OVERVIEW_H)
	found_kinds.clear()
	found_kinds["player"] = path == player_path
	found_kinds["goal"] = goal.get("level", "") == path
	var markers: Array[Dictionary] = area["markers"]
	for index in markers.size():
		var marker := markers[index]
		var cell: Vector2i = marker["cell"]
		if not state.knows(path, cell) or marker["kind"] == "secret_wall" or QuestMapIndex.hides_marker(marker, flags, world):
			continue
		var kind := str(marker["kind"])
		var point: Vector2 = _map_rect.position + marker["position"] / layout.tile_size * factor
		var text := maps.marker_text(marker, flags, language)
		var symbol := str(SYMBOLS.get(kind, "·"))
		var color: Color = COLORS.get(kind, UiStyle.color(&"accent"))
		if kind == "checkpoint":
			var position: Vector2 = marker["position"]
			if latest_checkpoint_position.distance_squared_to(position) < 1.0:
				text = _text(["最後一次備份在這裡。", "最後にバックアップした場所です。", "This is where you last backed up."])
				color = UiStyle.color(&"accent")
			elif state.used_checkpoint(path, position, layout.tile_size):
				text = _text(["你曾在這裡備份。", "前にここでバックアップしました。", "You've backed up here before."])
			else:
				symbol = "◇"
				color = UiStyle.color(&"muted")
		elif kind == "gate":
			var resource := marker["resource"] as MechanismData
			var open: bool = world.get("gate@%d,%d" % [cell.x, cell.y], resource.arena_gate) == true
			if open:
				text = _text(["這道閘門現在過得去。", "このゲートは今通れます。", "You can get through this gate now."])
				kind = "exit"
				symbol = SYMBOLS[kind]
				color = COLORS[kind]
		var portal := marker.get("resource") as PortalData
		if portal != null:
			portal = portal.current(flags)  # 後來改通別處的門（PortalData.later）照現在通往的地方標
		var destination := _destination_name(portal)
		var can_open_map := false
		if portal != null:
			if not QuestMapIndex.portal_is_open(portal, flags):
				kind = "gate"
				symbol = SYMBOLS[kind]
				color = COLORS[kind]
			elif allow_portal_links and not destination.is_empty():
				can_open_map = true
				text = _text(["查看%s的地圖。", "%sの地図を見ます。", "See the map of %s."]) % destination
		found_kinds[kind] = true
		if hidden_marker_kinds.has(kind):
			continue
		if not _view.grow(1).has_point(point):
			if not destination.is_empty():
				_edge_label(point, destination, color)
			continue
		var button := _button("marker:%d" % index, symbol, text, point, MARKER, color)
		if can_open_map:
			button.pressed.connect(connection_selected.emit.bind(portal.target_level, portal.target_portal))
		else:
			button.pressed.connect(marker_selected.emit.bind(text))
		if not destination.is_empty():
			var arrow := "← %s" % destination if point.x < _view.get_center().x else "%s →" % destination
			_label(arrow, point + Vector2(0, -MARKER.y), color)
	if path == player_path:
		var point := _map_rect.position + player_position / layout.tile_size * factor
		if _view.grow(1).has_point(point):
			_button("marker:player", "▲", _text(["你在這裡。", "あなたはここにいます。", "You're here."]), _player_marker_point(point), MARKER, UiStyle.color(&"accent"))
	if goal.get("level", "") == path:
		var cell: Array = goal.get("cell", [0, 0])
		var point := _map_rect.position + Vector2(cell[0] + 0.5, cell[1] + 1.0) * factor
		if _view.grow(1).has_point(point):
			var text := _text(["現在要去這裡。", "次に行く所です。", "This is where to go next."]) if goal_name.is_empty() else goal_name
			var marker := _button("marker:goal", "◎", text, point, MARKER, UiStyle.color(&"accent"))
			if not goal_name.is_empty():
				marker.pressed.connect(marker_selected.emit.bind(text))
		else:
			_edge_label(point, _text(["◎ 目標", "◎ 目標", "◎ Goal"]), UiStyle.color(&"accent"))


## Keep the player marker next to the entrance when both occupy the same cells.
func _player_marker_point(origin: Vector2) -> Vector2:
	if _marker_point_free(origin):
		return origin
	for offset in [Vector2(0, 14), Vector2(14, 0), Vector2(-14, 0), Vector2(0, -14)]:
		var point: Vector2 = origin + offset
		if _view.grow(-MARKER.x * 0.5).has_point(point) and _marker_point_free(point):
			return point
	return origin


func _marker_point_free(point: Vector2) -> bool:
	var bounds := Rect2(point - MARKER * 0.5, MARKER)
	for marker in _markers:
		# The normal deferred fit runs after the markers are built. Use their intended dimensions.
		if bounds.intersects(Rect2(marker.position, MARKER)):
			return false
	return true


func pan(direction: Vector2) -> bool:
	if _cell_pixels <= 0.0:
		return false
	var center := (_view.get_center() - _map_rect.position) / _cell_pixels
	return _pan_to(center + direction * _view.size / _cell_pixels * 0.35)


func _pan_to(point: Vector2) -> bool:
	var half_view := (_view.size / _cell_pixels * 0.5).min(_map_cells * 0.5)
	var centered := point.clamp(half_view, _map_cells - half_view)
	if centered.is_equal_approx((_view.get_center() - _map_rect.position) / _cell_pixels):
		return false
	pan_center = centered
	refresh()
	return true


func _get_tooltip(at_position: Vector2) -> String:
	return _text(["點縮圖，跳到那個地方。", "縮図を選ぶと、その場所へ動きます。", "Pick a spot on the small map to jump there."]) if _overview.has_point(at_position) else ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and _overview.has_point(event.position) and _cell_pixels > 0.0:
		var map_fraction: Vector2 = (event.position - _overview.position) / _overview.size
		_pan_to(map_fraction * _map_cells)
		accept_event()


func _cell_size(cells: Vector2, avail: Vector2) -> float:
	var fit_h := avail.y / cells.y
	var fit_w := avail.x / cells.x
	return clampf(minf(fit_h, maxf(fit_w, MIN_CELL)), 0.5, MAX_CELL) * zoom


## 把走過的範圍放進畫面的倍率，並以那個範圍置中；放不下時以主角置中。看別的區域或文件來源時維持 1 倍。
func _auto_zoom(cells: Vector2, avail: Vector2) -> float:
	zoom = 1.0
	_auto_center = Vector2.INF
	var seen: Rect2 = _cache[path]["seen"]
	if path != player_path or not goal_name.is_empty() or not seen.has_area():
		return zoom
	var span := seen.grow(AUTO_ZOOM_MARGIN).size * _cell_size(cells, avail)
	var fitted := minf(avail.x / span.x, avail.y / span.y)
	if fitted > 1.0:
		_auto_center = seen.get_center()
	return clampf(fitted, 1.0, MAX_ZOOM)


## 每格一個像素：已探索的實心格依是否鄰接空處分成亮邊與暗心，走過的空處墊一層很淡的底色，未探索透明。
func _build_terrain(layout: LevelLayout) -> Dictionary:
	var image := Image.create(layout.width * CELL_PX, layout.height * CELL_PX, false, Image.FORMAT_RGBA8)
	var small := Image.create(layout.width, layout.height, false, Image.FORMAT_RGBA8)
	var open_total := 0
	var open_known := 0
	var seen := Rect2()
	for y in layout.height:
		for x in layout.width:
			var known := state.knows(path, Vector2i(x, y))
			if known:
				var cell := Rect2(x, y, 1, 1)
				seen = seen.merge(cell) if seen.has_area() else cell
			if not _solid(layout, x, y):
				open_total += 1
				open_known += int(known)
			if not _drawn_solid(layout, x, y):
				if known:
					image.fill_rect(Rect2i(x * CELL_PX, y * CELL_PX, CELL_PX, CELL_PX), SEEN)
					small.set_pixel(x, y, SEEN)
				continue
			_draw_solid(image, small, layout, Vector2i(x, y), known)
	return {"texture": ImageTexture.create_from_image(image), "overview": ImageTexture.create_from_image(small), "ratio": float(open_known) / maxf(1.0, float(open_total)), "seen": seen}


## 地面和視線幾乎平行，走過的走道只有腳邊幾格算看過；所以貼著看過的空處的地面與牆也畫出來（只影響畫法，不算探索）。
func _draw_solid(image: Image, small: Image, layout: LevelLayout, cell: Vector2i, known: bool) -> void:
	var faces: Array[Vector2i] = []
	for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP]:
		if not _drawn_solid(layout, cell.x + side.x, cell.y + side.y) and state.knows(path, cell + side):
			faces.append(side)
	if not known and faces.is_empty():
		return
	small.set_pixelv(cell, STAND if Vector2i.UP in faces else ROCK if faces.is_empty() else EDGE)
	var at := cell * CELL_PX
	# 可以從下面跳上去的薄平台只畫上半格，和實心地面分得開。
	var thin := layout.cell(cell.x, cell.y) == "="
	image.fill_rect(Rect2i(at, Vector2i(CELL_PX, CELL_PX / 2 if thin else CELL_PX)), ROCK)
	for side in faces:
		if side == Vector2i.UP:
			image.fill_rect(Rect2i(at, Vector2i(CELL_PX, 1)), STAND)
		elif not thin:
			var corner := at + Vector2i(maxi(side.x, 0), maxi(side.y, 0)) * (CELL_PX - 1)
			image.fill_rect(Rect2i(corner, Vector2i(1, CELL_PX) if side.x != 0 else Vector2i(CELL_PX, 1)), EDGE)


func _drawn_solid(layout: LevelLayout, x: int, y: int) -> bool:
	return _solid(layout, x, y) or _secret_walls.any(func(wall: Rect2i) -> bool: return wall.has_point(Vector2i(x, y)))


static func _solid(layout: LevelLayout, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= layout.width or y >= layout.height:
		return true
	var terrain := layout.cell(x, y)
	return terrain == "#" or terrain == "="


func _destination_name(portal: PortalData) -> String:
	if portal == null or not maps.areas.has(portal.target_level):
		return ""
	return (maps.areas[portal.target_level]["data"] as LevelData).display_name_for(language)


## 畫面外的出口或目標：貼在視窗左右邊緣，寫出名稱與方向。
func _edge_label(point: Vector2, text: String, color: Color) -> void:
	var left := point.x < _view.get_center().x
	var label := _label("◀ " + text if left else text + " ▶", Vector2.ZERO, color)
	var width := label.get_minimum_size().x
	label.position = Vector2(_view.position.x + 2 if left else _view.end.x - width - 2, clampf(point.y, _view.position.y + 8, _view.end.y - 8) - label.get_minimum_size().y * 0.5)


# ---------------------------------------------------------------------------
# 世界地圖
# ---------------------------------------------------------------------------

func _world_map() -> void:
	_city = city_map()
	if _city != null:
		_city_map()
	else:
		_block_map()
	world_kinds["player"] = maps.areas.has(player_path)
	world_kinds["goal"] = maps.areas.has(goal.get("level", ""))
	for key: String in state.activated:
		if maps.areas.has(key.get_slice("@", 0)):
			world_kinds["booth"] = true
	for color in _line_colors:
		world_kinds["open" if color == WORLD_OPEN else "blocked" if color == WORLD_BLOCKED else "unknown"] = true


## 這一章的城市示意圖；有關卡沒擺上去時記錄錯誤，退回方塊排法。
func city_map() -> CityMap:
	if maps == null or maps.areas.is_empty():
		return null
	var city := CityMap.for_chapter((maps.areas.values()[0]["data"] as LevelData).chapter)
	if city == null:
		return null
	var missing := city.missing(maps.areas.keys())
	if missing.is_empty():
		return city
	push_error("[QuestMapCanvas] %s 沒有擺這些關卡：%s" % [CityMap.PATH, missing])
	return null


## 和這一關畫在同一個地方的關卡（沒有示意圖時只有它自己）。
func same_place(level_path: String) -> PackedStringArray:
	var index := _city.place_of(level_path) if _city != null else -1
	return _city.places[index]["levels"] if index >= 0 else PackedStringArray([level_path])


## 從這裡過不去的路要先做什麼（只說看過的門）。
func blocked_reasons(level_path: String) -> PackedStringArray:
	var here := same_place(level_path)
	var reasons := PackedStringArray()
	for origin in here:
		if not maps.areas.has(origin):
			continue
		for edge in maps.edges(origin):
			var portal := edge["resource"] as PortalData
			if portal.target_level in here or not maps.areas.has(portal.target_level) or not state.knows(origin, edge["cell"]) or QuestMapIndex.portal_is_open(portal, flags):
				continue
			var reason := portal.locked_text_for(language)
			if not reason in reasons:
				reasons.append(reason)
	return reasons


## 城市示意圖：去過的地方是實線方塊；看過門的是虛線、名字淡淡的；完全不知道的不畫。
func _city_map() -> void:
	var factor := minf(size.x / _city.size.x, size.y / _city.size.y)
	_city_rect = Rect2((size - _city.size * factor) * 0.5, _city.size * factor)
	_city_visited.clear()
	_city_shown.clear()
	var centers: Dictionary = {}
	for level_path: String in maps.areas:
		centers[level_path] = Vector2.ZERO
	var states := _world_connection_states(centers)
	var named := named_neighbors(states, state.explored, player_path)
	for index in _city.places.size():
		_city_place(index, factor, named)
	for link in _city.links:
		if not link["a"] in _city_shown or not link["b"] in _city_shown:
			continue
		var color := _city_link_color(link, states)
		var line := PackedVector2Array()
		for point: Vector2 in link["line"]:
			line.append(_city_rect.position + point * factor)
		_lines.append(line)
		_line_colors.append(color)
	if _city_view == null:
		_city_view = QuestMapCityView.new()
		add_child(_city_view)
	_city_view.show_city(_city, _city_rect, _city_shown.duplicate(), _city_visited.duplicate(), _city.place_of(player_path), _first_visits(), _lines, _line_colors, _city_light(states))


## 路上的光怎麼走：從她在的地方沿著過得去的路到目標；到不了或沒有目標時，往每一條走得出去的路亮一段。
func _city_light(states: Dictionary) -> Array[PackedVector2Array]:
	var here := _city.place_of(player_path)
	var goal_place := _city.place_of(str(goal.get("level", "")))
	var routes: Dictionary[int, PackedVector2Array] = {here: PackedVector2Array()}
	var near: Array[PackedVector2Array] = []
	var waiting: Array[int] = [here]
	while here >= 0 and not waiting.is_empty():
		var at: int = waiting.pop_front()
		for link in _city.links:
			var next: int = link["b"] if link["a"] == at else link["a"] if link["b"] == at else -1
			if next < 0 or routes.has(next) or not next in _city_shown or _city_link_color(link, states) != WORLD_OPEN:
				continue
			var line: PackedVector2Array = link["line"].duplicate()
			if link["b"] == at:
				line.reverse()
			routes[next] = routes[at] + line
			waiting.append(next)
			if at == here:
				near.append(line)
	if goal_place != here and routes.has(goal_place):
		near.assign([routes[goal_place]])
	return near


## 這次才第一次在地圖上畫成去過的地方；看過就記住，存檔讀回來不會再演一次。
func _first_visits() -> Array[int]:
	var fresh: Array[int] = []
	for index in _city_visited:
		var levels := Array(_city.places[index]["levels"])
		if not levels.any(func(level_path: String) -> bool: return state.lights_seen.has(level_path)):
			fresh.append(index)
		for level_path: String in levels:
			if maps.areas.has(level_path) and (state.explored.has(level_path) or level_path == player_path):
				state.lights_seen[level_path] = true
	return fresh


## 兩個地方之間有好幾個出入口時，有一個過得去就算過得去。
func _city_link_color(link: Dictionary, states: Dictionary) -> Color:
	var result := WORLD_UNKNOWN
	for pair: Array in states:
		var ends := [_city.place_of(pair[0]), _city.place_of(pair[1])]
		if not link["a"] in ends or not link["b"] in ends or states[pair] == WORLD_UNKNOWN:
			continue
		if states[pair] == WORLD_OPEN:
			return WORLD_OPEN
		result = WORLD_BLOCKED
	return result


func _city_place(index: int, factor: float, named: Dictionary) -> void:
	var place := _city.places[index]
	var levels: PackedStringArray = place["levels"]
	var goal_level := str(goal.get("level", ""))
	var current := player_path in levels
	var target := goal_level in levels
	# 按下去開哪一關的地圖：所在的、目標（去過才算）、最後去過的，都沒有就用名字那一關。
	var opens: String = place["named_by"]
	var known := false
	var shown := current or target
	var activated := false
	for level_path in levels:
		if state.explored.has(level_path):
			known = true
			opens = level_path
		shown = shown or named.has(level_path)
		for key: String in state.activated:
			activated = activated or key.begins_with(level_path + "@")
	if state.explored.has(goal_level) and target:
		opens = goal_level
	if current:
		opens = player_path
	if known or current:
		_city_visited.append(index)
	elif not shown:
		return
	_city_shown.append(index)
	var data: LevelData = maps.areas.get(place["named_by"], maps.areas.get(opens, {})).get("data")
	var area_name := data.display_name_for(language) if data != null else ""
	var tooltip := _text(["開啟%s的地圖。", "%sの地図を開きます。", "Open the map of %s."]) % area_name
	if activated:
		tooltip += _text([" 這裡有拿過話筒的電話亭。", " 受話器を取ったことのある電話ボックスがあります。", " There's a phone booth here you've already used."])
	var rect := Rect2(_city_rect.position + place["rect"].position * factor, place["rect"].size * factor)
	# 名字寫在腳下（屋頂寫在上面），按得到的範圍包括名字。
	var above: bool = place["name_above"]
	var width := UiKit.font().get_string_size(area_name, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.caption_size()).x
	var wraps: bool = width > (place["rect"].size.x + CITY_NAME_SPARE) * factor
	var strip := (CITY_NAME + (CITY_NAME_ROW if wraps else 0.0)) * factor
	var picked := rect.grow_side(SIDE_TOP if above else SIDE_BOTTOM, strip)
	var button := _button("area:" + opens, area_name, tooltip, picked.get_center(), picked.size, UiStyle.color(&"accent"))
	_city_place_style(button)
	_city_name(button, area_name, UiStyle.color(&"ink" if known or current else &"muted"), above, activated, target, current, strip, ceilf(width * 0.5) + UiKit.caption_size() if wraps else 0.0)
	button.focus_entered.connect(_city_view_choose.bind(index))
	button.focus_exited.connect(_city_view_choose.bind(-1))
	button.focus_entered.connect(area_focused.emit.bind(opens))
	button.mouse_entered.connect(area_focused.emit.bind(opens))
	button.pressed.connect(area_selected.emit.bind(opens))


func _city_view_choose(index: int) -> void:
	if _city_view != null:
		_city_view.choose(index)


## 一個地方的名字，所在的地方多一行「你在這裡」：◆ 是拿過話筒的電話亭、◎ 是目標。放不下一行就平均分成兩行，不留一個字在第二行。
func _city_name(button: Button, text: String, color: Color, above: bool, booth: bool, target: bool, current: bool, strip: float, wrap_at: float) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 3)
	var parts: Array[Label] = [UiKit.caption(text)]
	parts[0].add_theme_color_override(&"font_color", color)
	if wrap_at > 0.0:
		parts[0].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		parts[0].add_theme_constant_override(&"line_spacing", -3)
		parts[0].custom_minimum_size.x = wrap_at
	if booth:
		parts.push_front(UiKit.caption("◆"))
	if target:
		parts.append(UiKit.caption("◎"))
	for label in parts:
		if label.text != text:
			label.add_theme_color_override(&"font_color", UiStyle.color(&"accent"))
		label.add_theme_color_override(&"font_outline_color", Color(UiStyle.color(&"panel").darkened(0.5), 0.7))
		label.add_theme_constant_override(&"outline_size", 3)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(label)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 1)
	column.add_child(row)
	if current:
		var here := UiKit.caption(_text(["▲ 你在這裡", "▲ 今いる所", "▲ You are here"]))
		here.add_theme_color_override(&"font_color", HERE)
		here.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		here.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(here)
		if above:
			column.move_child(here, 0)
	button.add_child(column)
	column.set_anchors_preset(Control.PRESET_CENTER_TOP if above else Control.PRESET_CENTER_BOTTOM, true)
	column.offset_left = 0.0
	column.offset_right = 0.0
	column.offset_top = strip if above else -strip
	column.offset_bottom = column.offset_top
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN if above else Control.GROW_DIRECTION_END


## 按鈕本身透明，名字由上面的標籤畫；選到時底下一條線，方塊變亮。
func _city_place_style(button: Button) -> void:
	button.clip_text = true
	button.set_meta(UiSelector.UNDERLINE_ONLY, true)
	for state_name in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_disabled_color"]:
		button.add_theme_color_override(state_name, Color.TRANSPARENT)
	button.add_theme_constant_override(&"outline_size", 0)
	for state_name in [&"normal", &"disabled", &"hover", &"pressed", &"hover_pressed"]:
		button.add_theme_stylebox_override(state_name, UiStyle.empty_box())
	var chosen := UiStyle.block(Color.TRANSPARENT, Vector4.ZERO)
	chosen.set_border_width(SIDE_BOTTOM, 2)
	chosen.border_color = UiStyle.color(&"accent")
	button.add_theme_stylebox_override(&"focus", chosen)


func _block_map() -> void:
	var grid := _world_grid()
	if grid.is_empty():
		return
	var avail := size - Vector2(PAD, PAD) * 2
	# 一欄要放得下最長的區域名稱。放不下一行時先把名稱折成兩行（保留出入口的相對方向）；
	# 兩行仍放不下才把整張圖折成幾列（蛇形），因為折列會讓相鄰區域分開、連線變長。
	var name_width := 0.0
	for level_path: String in grid:
		var data: LevelData = maps.areas[level_path]["data"]
		name_width = maxf(name_width, UiKit.font().get_string_size("▲ %s ◆" % data.display_name_for(language), HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.caption_size()).x)
	var single_column := minf(name_width + 26.0, WORLD_NODE.x) + 8.0  # 左邊留圖示的位置
	# 兩行：每行約一半，再留一個字的餘量（中文不一定剛好對半斷開）。
	var double_column := ceilf(name_width * 0.5) + UiKit.caption_size() + 26.0 + 8.0
	var columns := _grid_span(grid).x
	var line_height := UiKit.font().get_height(UiKit.caption_size())
	_wrap_names = false
	# 文字放大時節點跟著長高，不讓按鈕自己撐開而疊到上下列。
	var one_line := maxf(WORLD_NODE.y, line_height + 6.0)
	var node_height := one_line
	if avail.x / columns < single_column:
		# 兩行仍放不下才折列；折列時名稱也折成兩行，能多排幾欄、少折幾段，上下列才不會擠在一起。
		_wrap_names = true
		if avail.x / columns < double_column:
			grid = _fold_grid(grid, maxi(1, floori(avail.x / double_column)))
	grid = _compact_rows(grid)
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-(1 << 20), -(1 << 20))
	for cell: Vector2i in grid.values():
		lo = Vector2i(mini(lo.x, cell.x), mini(lo.y, cell.y))
		hi = Vector2i(maxi(hi.x, cell.x), maxi(hi.y, cell.y))
	var span := Vector2(hi - lo) + Vector2.ONE
	var node_width := minf(WORLD_NODE.x, avail.x / span.x - 8)
	# 節點寬度有上限；最長的名稱（含左邊圖示與兩側留白）放不下一行就折成兩行，不讓按鈕撐寬。
	if name_width + 26.0 > node_width:
		_wrap_names = true
	if _wrap_names:
		node_height = one_line + line_height
	var step := Vector2(avail.x / span.x, minf(avail.y / span.y, node_height * 2.4))
	var top := PAD + (avail.y - step.y * span.y) * 0.5
	var node := Vector2(node_width, node_height)
	var centers: Dictionary = {}
	var occupied: Dictionary = {}
	for level_path: String in grid:
		centers[level_path] = Vector2(PAD, top) + (Vector2(grid[level_path] - lo) + Vector2(0.5, 0.5)) * step
		occupied[grid[level_path]] = true
	var states := _world_connection_states(centers)
	var named := named_neighbors(states, state.explored, player_path)
	for key: Array in states:
		var a: String = key[0]
		var b: String = key[1]
		_lines.append(_world_route(grid[a], grid[b], centers[a], centers[b], step, occupied, _lines.size() + 1))
		_line_colors.append(states[key])
	for level_path: String in centers:
		var data: LevelData = maps.areas[level_path]["data"]
		var known: bool = state.explored.has(level_path)
		var current := level_path == player_path
		var target: bool = goal.get("level", "") == level_path
		var activated_here := false
		for key: String in state.activated:
			if key.begins_with(level_path + "@"):
				activated_here = true
		var shown := known or current or target or named.has(level_path)
		var area_name := data.display_name_for(language) if shown else "？？？"
		var label := ("▲ " if current else "◎ " if target else "") + area_name + (" ◆" if activated_here else "")
		var tooltip := _text(["開啟%s的地圖。", "%sの地図を開きます。", "Open the map of %s."]) % area_name if shown \
			else _text(["還沒去過的區域。", "まだ行っていないエリアです。", "You haven't been here yet."])
		if activated_here:
			tooltip += _text([" 這裡有拿過話筒的電話亭。", " 受話器を取ったことのある電話ボックスがあります。", " There's a phone booth here you've already used."])
		var accent := UiStyle.color(&"accent") if target or current or known else UiStyle.color(&"muted")
		if _wrap_names and UiKit.font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.caption_size()).x + 26.0 > node.x:
			label = label.replace("（", "\n（")  # 要折行時折在括號前，不把括號裡的字拆開
		var button := _button("area:" + level_path, label, tooltip, centers[level_path], node, accent)
		if _wrap_names:
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_world_node_style(button, current, target, known)
		var icon := MapAreaIcon.new()
		icon.kind = MapAreaIcon.kind_for(data) if shown else &""
		icon.color = button.get_theme_color(&"font_color")
		icon.position = Vector2(6, (node.y - MapAreaIcon.SIZE.y) * 0.5)
		button.add_child(icon)
		button.focus_entered.connect(area_focused.emit.bind(level_path))
		button.mouse_entered.connect(area_focused.emit.bind(level_path))
		button.pressed.connect(area_selected.emit.bind(level_path))


## 去過的區域，以及看過通往它的門的相鄰區域才顯示名字；其餘寫「？？？」。
## 只算看過的門（可通行或受阻）：還沒看到的出口若也算相鄰，後面章節才會去的地方（例如天亮後的當舖）會提前露出來。
static func named_neighbors(states: Dictionary, explored: Dictionary, player_path: String) -> Dictionary:
	var named: Dictionary = {}
	for key: Array in states:
		if states[key] == WORLD_UNKNOWN:
			continue
		for side in 2:
			if explored.has(key[side]) or key[side] == player_path:
				named[key[1 - side]] = true
	return named


## Only discovered portals contribute to the link's color. A second route can
## open the same area pair while a different entrance remains blocked.
func _world_connection_states(centers: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for origin: String in centers:
		for edge in maps.edges(origin):
			var portal := edge["resource"] as PortalData
			var target := portal.target_level
			if target == origin or not centers.has(target):
				continue
			var pair := [origin, target] if origin < target else [target, origin]
			var previous: Color = result.get(pair, WORLD_UNKNOWN)
			if previous != WORLD_OPEN and state.knows(origin, edge["cell"]):
				result[pair] = WORLD_OPEN if QuestMapIndex.portal_is_open(portal, flags) else WORLD_BLOCKED
			else:
				result[pair] = previous
	return result


## 世界地圖的連線：同一列或同一欄、中間沒有其他區域時直接連；否則沿區域之間的空隙走直角
## （先到起點旁的列間空隙，再到終點旁的欄間空隙），線不會穿過別的區域框。lane 讓共用空隙的線錯開幾個像素。
static func _world_route(from: Vector2i, to: Vector2i, a: Vector2, b: Vector2, step: Vector2, occupied: Dictionary, lane: int) -> PackedVector2Array:
	if from.y == to.y and not _occupied_between(from, to, Vector2i(signi(to.x - from.x), 0), occupied):
		return PackedVector2Array([a, b])
	if from.x == to.x and not _occupied_between(from, to, Vector2i(0, signi(to.y - from.y)), occupied):
		return PackedVector2Array([a, b])
	var offset := float(posmod(lane, WORLD_LANES) - WORLD_LANES / 2) * WORLD_LANE_GAP
	var dir_y := signf(b.y - a.y) if not is_equal_approx(a.y, b.y) else -1.0
	var gap_y := a.y + dir_y * step.y * 0.5 + offset
	var dir_x := signf(b.x - a.x) if not is_equal_approx(a.x, b.x) else 1.0
	var gap_x := b.x - dir_x * step.x * 0.5 + offset
	return PackedVector2Array([a, Vector2(a.x, gap_y), Vector2(gap_x, gap_y), Vector2(gap_x, b.y), b])


static func _occupied_between(from: Vector2i, to: Vector2i, direction: Vector2i, occupied: Dictionary) -> bool:
	var cell := from + direction
	while cell != to:
		if occupied.has(cell):
			return true
		cell += direction
	return false


## 依出入口在區域裡的位置推算相對方向：靠左、靠右的出口往左右放，中段的出口依高低往上下放。
## 位置衝突時沿同方向往外找空格；沒有連到的區域排在最右側。只在開地圖時計算一次。
func _world_grid() -> Dictionary:
	var paths: Array = maps.areas.keys()
	paths.sort()
	if paths.is_empty():
		return {}
	var grid: Dictionary = {}
	var taken: Dictionary = {}
	var start: String = paths[0]
	for level_path: String in paths:
		var level: LevelData = maps.areas[level_path]["data"]
		if level.show_chapter_card:
			start = level_path
			break
	var queue: Array[String] = []
	var pending: Array = [start] + paths
	while not pending.is_empty():
		var root: String = _next_world_root(pending, grid)
		pending.erase(root)
		if grid.has(root):
			continue
		# 只有單向出口、別區走不到的區域（例如序章）：擺在它出口通往的區域旁邊、反方向。
		var origin := Vector2i(0, 0)
		var anchored := false
		for edge in maps.edges(root):
			var target: String = edge["resource"].target_level
			if grid.has(target):
				var direction := -_edge_direction(root, edge)
				origin = grid[target] + direction
				for candidate in _world_candidates(grid[target], direction):
					if not taken.has(candidate):
						origin = candidate
						break
				anchored = true
				break
		if not anchored and not taken.is_empty():
			var right := 0
			for cell: Vector2i in taken:
				right = maxi(right, cell.x)
			origin = Vector2i(right + 1, 0)
		grid[root] = origin
		taken[origin] = root
		queue.append(root)
		while not queue.is_empty():
			var current: String = queue.pop_front()
			for edge in maps.edges(current):
				var target: String = edge["resource"].target_level
				if grid.has(target) or not maps.areas.has(target):
					continue
				var direction := _edge_direction(current, edge)
				var cell: Vector2i = grid[current] + direction
				for candidate in _world_candidates(grid[current], direction):
					if not taken.has(candidate):
						cell = candidate
						break
				grid[target] = cell
				taken[cell] = target
				queue.append(target)
	return grid


## 下一個要排的起點：先選出口通往已排區域的（才能擺在它旁邊），沒有就照原順序。
func _next_world_root(pending: Array, grid: Dictionary) -> String:
	if not grid.is_empty():
		for path: String in pending:
			if grid.has(path):
				continue
			for edge in maps.edges(path):
				if grid.has(edge["resource"].target_level):
					return path
	return pending[0]


## 目標格被占用時依序嘗試的位置：先在同方向旁邊錯開一格（保持相鄰、連線短），再沿同方向往外推。
static func _world_candidates(origin: Vector2i, direction: Vector2i) -> Array[Vector2i]:
	var side := Vector2i(direction.y, direction.x).abs()
	var first := origin + direction
	var result: Array[Vector2i] = [first]
	for k in [1, -1, 2, -2]:
		result.append(first + side * k)
	for k in [2, 3, 4]:
		result.append(origin + direction * k)
	for k in [1, -1]:
		result.append(origin + direction * 2 + side * k)
	return result


static func _grid_span(grid: Dictionary) -> Vector2:
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-(1 << 20), -(1 << 20))
	for cell: Vector2i in grid.values():
		lo = Vector2i(mini(lo.x, cell.x), mini(lo.y, cell.y))
		hi = Vector2i(maxi(hi.x, cell.x), maxi(hi.y, cell.y))
	return Vector2(hi - lo) + Vector2.ONE


## 欄數超過 columns 時，依欄分段往下折：第二段從右往左排，第三段再從左往右（蛇形），段與段之間空一列。
## 拿掉沒有任何節點的列（折列留下的間隔、或區域之間的高低落差），上下順序不變，節點才有足夠的高度。
static func _compact_rows(grid: Dictionary) -> Dictionary:
	var rows: Array[int] = []
	for cell: Vector2i in grid.values():
		if not rows.has(cell.y):
			rows.append(cell.y)
	rows.sort()
	var compact: Dictionary = {}
	for key: String in grid:
		var cell: Vector2i = grid[key]
		compact[key] = Vector2i(cell.x, rows.find(cell.y))
	return compact


static func _fold_grid(grid: Dictionary, columns: int) -> Dictionary:
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-(1 << 20), -(1 << 20))
	for cell: Vector2i in grid.values():
		lo = Vector2i(mini(lo.x, cell.x), mini(lo.y, cell.y))
		hi = Vector2i(maxi(hi.x, cell.x), maxi(hi.y, cell.y))
	if hi.x - lo.x + 1 <= columns:
		return grid
	var band_height := hi.y - lo.y + 2
	var folded: Dictionary = {}
	for key: String in grid:
		var cell: Vector2i = grid[key] - lo
		var band := cell.x / columns
		var column := cell.x % columns
		if band % 2 == 1:
			column = columns - 1 - column
		folded[key] = Vector2i(column, cell.y + band * band_height)
	return folded


## 出入口通往的方向：梯子往上；靠左、靠右的出口往左右。中段的門先看對面那一側的出口（對面靠左，這裡就往右），
## 都看不出來時才依高低往上下放。
func _edge_direction(level_path: String, edge: Dictionary) -> Vector2i:
	var target: String = edge["resource"].target_level
	# 對面爬梯子上來的地方，從這裡看就是往下。
	for back in _back_edges(target, level_path):
		if str(back["resource"].get(&"style")) == "ladder":
			return Vector2i.DOWN
	var own := _clear_direction(level_path, edge)
	if own != Vector2i.ZERO:
		return own
	for back in _back_edges(target, level_path):
		var reverse := _clear_direction(target, back)
		if reverse != Vector2i.ZERO:
			return -reverse
	var layout: LevelLayout = maps.areas[level_path]["layout"]
	var position: Vector2 = edge["position"] / maxf(1.0, float(layout.tile_size))
	return Vector2i.UP if position.y / maxf(1.0, float(layout.height)) < 0.5 else Vector2i.DOWN


func _back_edges(from: String, to: String) -> Array:
	if not maps.areas.has(from):
		return []
	return maps.edges(from).filter(func(back: Dictionary) -> bool: return back["resource"].target_level == to)


## 單看這一側就能確定的方向（梯子、靠邊的出口）；看不出來回傳 ZERO。
func _clear_direction(level_path: String, edge: Dictionary) -> Vector2i:
	if str(edge["resource"].get(&"style")) == "ladder":
		return Vector2i.UP
	var layout: LevelLayout = maps.areas[level_path]["layout"]
	var position: Vector2 = edge["position"] / maxf(1.0, float(layout.tile_size))
	var x := position.x / maxf(1.0, float(layout.width))
	if x < 0.3:
		return Vector2i.LEFT
	if x > 0.7:
		return Vector2i.RIGHT
	return Vector2i.ZERO


func _world_node_style(button: Button, current: bool, target: bool, known: bool) -> void:
	# 沒有框：深底讓連線不會穿過名稱，下緣一條線的亮度表示去過沒有；目標與所在區域是亮綠字。焦點由主題反白。
	# 有彩色背景的樣式把底染成接近背景的顏色（還是不透的），不然每個節點都是一塊黑方框。
	var fill := UiStyle.color(&"panel").darkened(0.4)
	var rest := UiStyle.block(fill.lerp(UiStyle.color(&"glow_c"), 0.09) if UiFx.on() else fill, Vector4(18, 2, 6, 2))
	rest.set_border_width(SIDE_BOTTOM, 2 if current or target else 1)
	rest.border_color = UiStyle.color(&"accent") if current or target else Color(UiStyle.color(&"line"), 0.9 if known else 0.45)
	var active := UiStyle.select_box(Vector4(18, 2, 6, 2))
	for state_name in [&"normal", &"disabled"]:
		button.add_theme_stylebox_override(state_name, rest)
	for state_name in [&"hover", &"focus", &"pressed", &"hover_pressed"]:
		button.add_theme_stylebox_override(state_name, active)
	button.add_theme_color_override(&"font_color", UiStyle.color(&"accent") if current or target else UiStyle.color(&"ink") if known else UiStyle.color(&"muted"))
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.set_text_role(button, &"caption")


# ---------------------------------------------------------------------------
# 共用
# ---------------------------------------------------------------------------

func _label(text: String, center: Vector2, color: Color) -> Label:
	var label := UiKit.caption(text, color)
	label.add_theme_constant_override(&"outline_size", 3)
	label.add_theme_color_override(&"font_outline_color", UiStyle.color(&"panel").darkened(0.5))
	add_child(label)
	var dimensions := label.get_minimum_size()
	label.position = center - Vector2(dimensions.x * 0.5, dimensions.y)
	_labels.append(label)
	return label


func _text(copy: Array) -> String:
	return copy[1] if language == "ja" else copy[2] if language == "en" else copy[0]


func _button(key: String, label: String, tip: String, center: Vector2, dimensions: Vector2, accent: Color) -> Button:
	var button := UiKit.button(label, Callable(), tip)
	button.set_meta(&"nav_key", key)
	button.add_theme_color_override(&"font_color", accent)
	if dimensions.x < 20:
		for state_name in ["normal", "hover", "pressed", "focus"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color(UiStyle.color(&"panel"), 0.92)
			style.set_content_margin_all(0)
			style.set_border_width_all(1 if state_name == "focus" or state_name == "hover" else 0)
			style.border_color = accent
			button.add_theme_stylebox_override(state_name, style)
		UiKit.set_text_role(button, &"caption")
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.position = center - dimensions * 0.5
	button.custom_minimum_size = dimensions
	button.size = dimensions
	# 聚焦時也顯示 tooltip 的同一句話，無需滑鼠。
	button.focus_entered.connect(marker_selected.emit.bind(tip))
	button.mouse_entered.connect(marker_selected.emit.bind(tip))
	add_child(button)
	_fit_marker.call_deferred(button, center, dimensions)
	_markers.append(button)
	return button


func _fit_marker(button: Button, center: Vector2, dimensions: Vector2) -> void:
	if not is_instance_valid(button) or not button.is_inside_tree():
		return
	# 主題的最小尺寸更新會延後；在更新後縮回圖示尺寸，避免沿用 180px 按鈕互相遮住。
	button.reset_size()
	button.size = dimensions
	button.position = center - button.size * 0.5


func _draw() -> void:
	var routes := 0 if world_mode and _city != null else _lines.size()  # 城市示意圖自己畫路
	for i in routes:
		var color := _line_colors[i]
		# 可通行＝實線、受阻＝紅色長虛線加 ×、未確認＝淡的點線；不靠顏色也分得出來。
		if color == WORLD_OPEN:
			draw_polyline(_lines[i], color, 2.0)
		else:
			var points := _lines[i]
			var blocked := color == WORLD_BLOCKED
			for index in range(1, points.size()):
				draw_dashed_line(points[index - 1], points[index], color if blocked else Color(color, 0.6), 1.0, 6.0 if blocked else 1.5)
	# 受阻的 × 在所有連線之後畫，並墊一小塊底色：相鄰區域之間的縫很窄，常和別條路線共用，
	# 不然 × 會被後畫的線蓋過、和穿過的線糊在一起。
	for i in routes:
		var points := _lines[i]
		if _line_colors[i] != WORLD_BLOCKED or points.size() < 2:
			continue
		var at := points.size() / 2
		var mid := points[at - 1].lerp(points[at], 0.5)
		draw_circle(mid, 5.5, UiStyle.color(&"panel").darkened(0.5))
		draw_line(mid + Vector2(-3.5, -3.5), mid + Vector2(3.5, 3.5), WORLD_BLOCKED, 2.0)
		draw_line(mid + Vector2(-3.5, 3.5), mid + Vector2(3.5, -3.5), WORLD_BLOCKED, 2.0)
	if _texture == null:
		return
	draw_texture_rect(_texture, _map_rect, false)
	if _overview.has_area():
		# 整區縮圖與目前視窗框：寬區域一眼看到全貌、主角與目標的相對位置。
		draw_rect(_overview, Color(UiStyle.color(&"panel").darkened(0.5), 0.95))
		draw_texture_rect(_overview_texture, _overview, false, Color(1, 1, 1, 0.8))
		var scale_factor := _overview.size / _map_rect.size
		var visible_map := _view.intersection(_map_rect)
		var window := Rect2(_overview.position + (visible_map.position - _map_rect.position) * scale_factor, visible_map.size * scale_factor)
		draw_rect(window, Color(UiStyle.color(&"ink"), 0.7), false, 1)
