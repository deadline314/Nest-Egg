class_name QuestMapIndex
extends RefCounted
## 從真實 LevelData / LevelLayout 建立只讀索引與路線，不載入關卡節點。

const LevelCatalog := preload("res://core/navigation/level_resource_index.gd")
const AREA_DIRECTORY := LevelCatalog.DIRECTORY
const Metadata := preload("res://core/navigation/quest_map_metadata.gd")

static var _chapters: Dictionary = {}
static var _guidance: QuestMapIndex
static var _guidance_chapter: StringName


static func for_chapter(chapter: StringName) -> QuestMapIndex:
	if not _chapters.has(chapter):
		var index := QuestMapIndex.new()
		index.load_chapter(chapter)
		_chapters[chapter] = index
	return _chapters[chapter]


## Save validation only needs authored geometry for the areas the slot refers to.
static func for_navigation_restore(raw: Variant, chapters: Array[StringName]) -> QuestMapIndex:
	var index := QuestMapIndex.new()
	if not raw is Dictionary or raw.get("version") != QuestMapState.VERSION or not raw.get("layout_revisions", {}) is Dictionary:
		return index
	var paths: Dictionary[String, bool] = {}
	var explored: Variant = raw.get("explored", {})
	if explored is Dictionary:
		for path: Variant in explored:
			if path is String and explored[path] is Dictionary:
				paths[path] = true
	var activated: Variant = raw.get("activated", {})
	if activated is Dictionary:
		for key: Variant in activated:
			if key is String:
				paths[key.get_slice("@", 0)] = true
	if paths.is_empty():
		return index
	# Visit the authored directory, so arbitrary slot references cannot expand the load.
	for file: String in ResourceLoader.list_directory(AREA_DIRECTORY):
		var path := AREA_DIRECTORY.path_join(file)
		if not file.ends_with(".tres") or not paths.has(path):
			continue
		var data := RunSaveCodec.resource(path, "level", AREA_DIRECTORY + "/") as LevelData
		if data != null and chapters.has(data.chapter):
			index.add_area(data)
	return index


static func for_guidance(chapter: StringName) -> QuestMapIndex:
	if _guidance == null or _guidance_chapter != chapter:
		prepare_chapter(chapter, Callable())
	return _guidance


## Keep only the current chapter's HUD index. Audit tools can still inspect full LevelData.
static func prepare_chapter(chapter: StringName, checkpoint: Callable) -> void:
	if _guidance != null and _guidance_chapter == chapter:
		return
	var index := QuestMapIndex.new()
	await index.load_guidance(chapter, checkpoint)
	_guidance = index
	_guidance_chapter = chapter


var areas: Dictionary = {}
var checkpoint_keys := PackedStringArray()
var parse_count := 0


func load_chapter(chapter: StringName, checkpoint := Callable()) -> void:
	areas.clear()
	checkpoint_keys.clear()
	for path in LevelCatalog.chapter_paths(chapter):
		var data := LevelCatalog.load_level(path)
		if data != null and data.chapter == chapter:
			add_area(data)
		if checkpoint.is_valid():
			await checkpoint.call()


func load_guidance(chapter: StringName, checkpoint := Callable()) -> void:
	var metadata: Metadata = load(Metadata.PATH) as Metadata if ResourceLoader.exists(Metadata.PATH) else null
	var issue := "讀不到" if metadata == null else metadata.validation_error()
	if not issue.is_empty():
		push_warning("[QuestMapIndex] %s：%s，改由關卡建立地圖。" % [Metadata.PATH, issue])
		await load_chapter(chapter, checkpoint)
		return
	for path: String in LevelCatalog.chapter_paths(chapter):
		var data: LevelData = metadata.levels.get(path)
		if data == null or data.chapter != chapter:
			push_warning("[QuestMapIndex] %s 缺少 %s，改由關卡建立地圖。" % [Metadata.PATH, path])
			data = LevelCatalog.load_level(path)
		if data != null and data.chapter == chapter:
			add_area(data, path)
		if checkpoint.is_valid():
			await checkpoint.call()


func add_area(data: LevelData, path := "") -> void:
	if path.is_empty():
		path = data.resource_path
	if areas.has(path):
		return
	var layout := LevelBuilder.parse(data)
	parse_count += 1
	if not layout.is_valid():
		return
	var markers: Array[Dictionary] = []
	var locks := Checkpoint.locks_from_layout(data.load_layout_value("locked_checkpoints"), layout, path) if not layout.checkpoints.is_empty() else {}
	for position in layout.checkpoints:
		var checkpoint := _marker("checkpoint", "在這裡啟用復原點。", position, data.tile_size)
		if locks.has(position):
			checkpoint["flag"] = locks[position]
		markers.append(checkpoint)
		checkpoint_keys.append("%s@%d,%d" % [path, int(position.x / data.tile_size), int(position.y / data.tile_size)])
	for position in layout.health_pickups:
		markers.append(_marker("pickup", "這裡有回復生命的道具。", position, data.tile_size))
	for spawn in layout.spawns:
		var resource: Resource = spawn["resource"]
		if resource is MechanismData and resource.is_retired_arena_gate():
			continue
		var marker := _marker("", "", spawn["position"], data.tile_size)
		marker["resource"] = resource
		marker["cell"] = spawn["cell"]
		if resource is PortalData:
			marker["kind"] = "exit"
			marker["text"] = InputBindings.format(resource.default_prompt())
		elif resource is ShopData:
			marker["kind"] = "shop"
			marker["text"] = "可以在%s買補給、改裝武器。" % resource.display_name
		elif resource is MechanismData and resource.kind == MechanismData.Kind.GATE:
			marker["kind"] = "gate"
			marker["text"] = resource.hint if not resource.hint.is_empty() else "查看%s的開啟方法。" % resource.display_name
		elif resource is WeaponData or resource is WeaponGrantData or resource is ConsumableData or resource is StoryItemData or resource is CreditPileData:
			marker["kind"] = "pickup"
			marker["text"] = "這裡可以撿到%s。" % ("信用點" if resource is CreditPileData else (resource.weapon.display_name if resource is WeaponGrantData else resource.display_name))
		elif resource is BreakableData and resource.look == BreakableData.Look.WALL:
			marker["kind"] = "secret_wall"
			marker["text"] = resource.hint
		if marker["kind"] != "":
			markers.append(marker)
	areas[path] = {"data": data, "layout": layout, "markers": markers}


static func _marker(kind: String, text: String, position: Vector2, tile: int) -> Dictionary:
	return {"kind": kind, "text": text, "position": position, "cell": Vector2i(int(position.x / tile), int(ceilf(position.y / tile)) - 1)}


func source_location(id: StringName) -> Dictionary:
	for path: String in areas:
		var layout: LevelLayout = areas[path]["layout"]
		for spawn: Dictionary in layout.spawns:
			var actor := spawn["resource"] as NpcData
			if actor != null and actor.id == id:
				var cell: Vector2i = spawn["cell"]
				return {"level": path, "cell": [cell.x, cell.y]}
	return {}


## 一區現在通往別區的出口；後來改通別處的門（PortalData.later）給的是 flags 當下的那一份。
func edges(path: String, flags: Dictionary = GameState.world_flags) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for marker: Dictionary in areas.get(path, {}).get("markers", []):
		if marker["kind"] != "exit":
			continue
		var portal := (marker["resource"] as PortalData).current(flags)
		if not areas.has(portal.target_level) or _not_there_yet(portal, flags):
			continue
		if portal != marker["resource"]:
			marker = marker.duplicate()
			marker["resource"] = portal
		result.append(marker)
	return result


## 從 from 到 to 現在走不走得到 (只走打開的門)。
func has_open_route(from: String, to: String, flags: Dictionary) -> bool:
	return from == to or not _first_exit(from, to, flags, false).is_empty()


## 優先走可通行路線；若沒有則指出第一個鎖住的出口，讓玩家看得到原因。
func next_exit(from: String, to: String, flags: Dictionary, allow_locked := false) -> Dictionary:
	var exit := _first_exit(from, to, flags, allow_locked)
	return exit if allow_locked or not exit.is_empty() else _first_exit(from, to, flags, true)


func _first_exit(from: String, to: String, flags: Dictionary, allow_locked: bool) -> Dictionary:
	if from == to or not areas.has(from) or not areas.has(to):
		return {}
	var queue: Array[String] = [from]
	var first: Dictionary = {from: {}}
	while not queue.is_empty():
		var path: String = queue.pop_front()
		for marker in edges(path, flags):
			var portal := marker["resource"] as PortalData
			if not allow_locked and not portal_is_open(portal, flags):
				continue
			if first.has(portal.target_level):
				continue
			first[portal.target_level] = marker if path == from else first[path]
			if portal.target_level == to:
				return first[to]
			queue.append(portal.target_level)
	return {}


static func portal_is_open(portal: PortalData, flags: Dictionary) -> bool:
	var key := String(portal.requires_flag)
	return portal.can_travel(flags.get(key, GameState.flag_defaults.get(key, false)))


## 旗標成立以前還不存在的出入口（登記過的電話亭才有的線路）：不標、也不拿來指路。
static func _not_there_yet(portal: PortalData, flags: Dictionary) -> bool:
	return portal.hidden_until_open and not portal_is_open(portal, flags)


func marker_text(marker: Dictionary, flags: Dictionary, language := StoryLocale.SOURCE_LANGUAGE) -> String:
	var resource: Resource = marker.get("resource")
	if resource is PortalData:
		var portal := (resource as PortalData).current(flags)
		if not portal_is_open(portal, flags):
			return portal.locked_text_for(language)
		var target: LevelData = areas.get(portal.target_level, {}).get("data")
		if target != null:
			return _marker_copy(["從這裡去%s。", "ここから%sへ行けます。", "This leads to %s."], language) % PlaceNames.place(target, language)
		return InputBindings.format(portal.default_prompt(language))
	if resource is ShopData:
		return _marker_copy(["可以在%s買補給、改裝武器。", "%sで補給品を買ったり、武器を改造したりできます。", "Buy supplies and upgrade weapons at %s."], language) % resource.display_name_for(language)
	if resource is MechanismData and resource.kind == MechanismData.Kind.GATE and resource.hint.is_empty():
		return _marker_copy(["查看%s的開啟方法。", "%sの開け方を見ます。", "See how to open %s."], language) % resource.display_name_for(language)
	if resource is MechanismData and not resource.hint.is_empty():
		return InputBindings.format(resource.hint_for(language))
	match marker.get("kind", ""):
		"checkpoint":
			return _marker_copy(["在這裡啟用復原點。", "ここでチェックポイントを使えるようにします。", "Turn on the checkpoint here."], language)
		"pickup":
			if resource == null:
				return _marker_copy(["這裡有回復生命的道具。", "ここに回復アイテムがあります。", "There's a healing item here."], language)
			var name: String = _marker_copy(["信用點", "クレジット", "credits"], language) if resource is CreditPileData else (resource.weapon.display_name_for(language) if resource is WeaponGrantData and resource.weapon != null else resource.title_text() if resource is StoryItemData else resource.display_name_for(language))
			return _marker_copy(["這裡可以撿到%s。", "ここで%sが拾えます。", "You can pick up %s here."], language) % name
	return InputBindings.format(str(marker["text"]))


## 現在還不該標出來的標記（NE-433）：章節武器取得在劇情旗標成立前（不提前劇透）與拿走之後不標；還沒登記的電話亭與它的線路也不標（NE-572）。
static func hides_marker(marker: Dictionary, flags: Dictionary, world: Dictionary = {}) -> bool:
	if marker.has("flag") and not flags.get(String(marker["flag"]), false):
		return true
	if marker.get("resource") is PortalData:
		return _not_there_yet((marker["resource"] as PortalData).current(flags), flags)
	var grant := marker.get("resource") as WeaponGrantData
	if grant == null:
		return false
	if grant.requires_flag != &"" and not bool(flags.get(String(grant.requires_flag), false)):
		return true
	var cell: Vector2i = marker["cell"]
	return world.get("weapon_grant@%d,%d" % [cell.x, cell.y], false) == true


static func _marker_copy(copy: Array, language: String) -> String:
	return copy[1] if language == "ja" else copy[2] if language == "en" else copy[0]


## 探索只揭露玩家周圍可見的格子，實心地形與未破壞的秘密牆會遮擋視線。
func visible_cells(path: String, position: Vector2, world: Dictionary, radius := 8) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not areas.has(path):
		return result
	var layout: LevelLayout = areas[path]["layout"]
	var origin := Vector2i(position / layout.tile_size)
	var blockers := secret_walls(path, world)
	for y in range(maxi(0, origin.y - radius), mini(layout.height, origin.y + radius + 1)):
		for x in range(maxi(0, origin.x - radius), mini(layout.width, origin.x + radius + 1)):
			var cell := Vector2i(x, y)
			if Vector2(cell - origin).length() <= radius and _line_visible(layout, origin, cell, blockers):
				result.append(cell)
	return result


## 這一區還沒打破的秘密牆占住的格子。
func secret_walls(path: String, world: Dictionary) -> Array[Rect2i]:
	var walls: Array[Rect2i] = []
	for marker: Dictionary in areas[path]["markers"]:
		if marker["kind"] != "secret_wall":
			continue
		var cell: Vector2i = marker["cell"]
		if world.get("breakable@%d,%d" % [cell.x, cell.y], false) == true:
			continue
		var dims: Vector2i = marker["resource"].size_tiles
		walls.append(Rect2i(cell - Vector2i(dims.x / 2, dims.y - 1), dims))
	return walls


static func _line_visible(layout: LevelLayout, from: Vector2i, to: Vector2i, blockers: Array[Rect2i]) -> bool:
	var count := maxi(absi(to.x - from.x), absi(to.y - from.y))
	for i in range(1, count):
		var point := Vector2i(Vector2(from).lerp(Vector2(to), float(i) / count).round())
		if layout.cell(point.x, point.y) == "#" or blockers.any(func(rect: Rect2i) -> bool: return rect.has_point(point)):
			return false
	return true
