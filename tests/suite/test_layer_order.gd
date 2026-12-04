class_name LayerOrderSuite
extends TestSuite
## 圖層順序：角色後側的手腳零件（z 最低 -9）不能被背景蓋住。關卡的背牆、地形、裝飾與背景道具、導軌，
## 以及過場舞台的背景各層，都要排在所有角色零件之下；舞台的前景各層排在其上。

const LEVEL_PATHS: Array[String] = ["res://data/levels/level_01.tres", "res://data/levels/level_02.tres", "res://data/levels/ch1_pawnshop.tres", "res://data/levels/ch1_booth_alley.tres"]


func run() -> void:
	_test_character_z_range()
	_test_stage_layers()
	_test_depth_declarations()
	_test_limb_cut()
	_test_sway_shaders_registered()
	_test_layer_keys()
	await _test_actor_layers()
	for path in LEVEL_PATHS:
		await _test_level_scenery(path)
	await _test_level_actor_groups()


## 真實的角色資料沒有超出登記的 z 範圍（超出的話背景的排法要跟著改）。
func _test_character_z_range() -> void:
	var lowest := 0
	var highest := 0
	var count := 0
	for dir in DirAccess.get_directories_at("res://art/characters"):
		var path := "res://art/characters/%s/character.json" % dir
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		for part: Variant in (parsed as Dictionary).get("parts", []):
			if typeof(part) == TYPE_DICTIONARY:
				lowest = mini(lowest, int((part as Dictionary).get("z", 0)))
				highest = maxi(highest, int((part as Dictionary).get("z", 0)))
				count += 1
	check(count > 100, "the character data was read (%d parts)" % count)
	check(lowest >= WorldLayers.CHARACTER_MIN_Z and highest <= WorldLayers.CHARACTER_MAX_Z, "every character part is inside the registered z range (%d to %d)" % [lowest, highest])
	check(WorldLayers.SCENERY_MAX < WorldLayers.CHARACTER_MIN_Z and WorldLayers.STAGE_BACK < WorldLayers.CHARACTER_MIN_Z, "scenery is registered below the lowest character part")
	check(WorldLayers.STAGE_FRONT > WorldLayers.CHARACTER_MAX_Z and WorldLayers.STAGE_FRONT < CutscenePlayer.EFFECT_Z, "the stage foreground is above the characters and below the effect layers")
	check(WorldLayers.BACK_WALL < WorldLayers.RAILS and WorldLayers.RAILS < WorldLayers.DECOR and WorldLayers.DECOR < WorldLayers.PROPS and WorldLayers.PROPS < WorldLayers.TERRAIN, "the scenery keeps its back-to-front order")


func _test_stage_layers() -> void:
	var stage := StageLibrary.build(&"test_room")
	check(stage.back.z_index < WorldLayers.CHARACTER_MIN_Z, "the stage background layers are below every actor part (%d)" % stage.back.z_index)
	check(stage.front.z_index > WorldLayers.CHARACTER_MAX_Z, "the stage foreground layers are above every actor part (%d)" % stage.front.z_index)
	stage.free()


## 深度宣告（NE-551，LAYER_ORDER.md §3）：blocked 格式正確、站在區間裡的演員會被報出來、前景程式形狀沒寫 traces 的數量不再增加。
const UNTRACED_FRONT_BASELINE := 0  # 2026-12-01 起 13 筆，NE-551 第二段補完 traces 後為 0；只准減少


func _test_depth_declarations() -> void:
	var untraced := 0
	var bad_stages := PackedStringArray()
	for id in StageLibrary.ids():
		if not StageLibrary.depth_problems(id).is_empty():
			bad_stages.append("%s: %s" % [id, StageLibrary.depth_problems(id)])
		untraced += StageLibrary.untraced_front(id).size()
	check(bad_stages.is_empty(), "every stage's depth declarations are well formed: %s" % [bad_stages])
	check(untraced <= UNTRACED_FRONT_BASELINE, "untraced program-drawn foreground shapes do not grow (%d, baseline %d)" % [untraced, UNTRACED_FRONT_BASELINE])
	check(StageLibrary.untraced_front(&"ch3_office_hall").is_empty(), "the office corridor declares what every foreground shape traces")
	StageLibrary._cache[&"test_bad_blocked"] = {"blocked": [{"x": [5, 1], "keep_clear": "edge"}, "x"]}
	var problems := StageLibrary.depth_problems(&"test_bad_blocked")
	StageLibrary._cache.erase(&"test_bad_blocked")
	check(problems.size() == 4 and problems[0].contains("test_bad_blocked") and problems[0].contains("第 1 筆"), "a malformed blocked entry names the stage and entry: %s" % [problems])
	var rin_tall := RigLibrary.standing_height("rin") * 2.95
	var k_tall := RigLibrary.standing_height("old_k") * 2.4
	check(not CutsceneChecker.blocked_issue(&"ch3_office_hall", {"feet": Vector2(560, 300), "tall": rin_tall}).is_empty(), "standing on the glass-door junction is reported")
	check(CutsceneChecker.blocked_issue(&"ch3_office_hall", {"feet": Vector2(594, 300), "tall": rin_tall}).is_empty(), "standing wholly in front of the door is fine")
	check(not CutsceneChecker.blocked_issue(&"ch3_office_hall", {"feet": Vector2(420, 285), "tall": k_tall}).is_empty(), "a mullion on an actor's centre line is reported")
	check(CutsceneChecker.blocked_issue(&"ch3_office_hall", {"feet": Vector2(440, 285), "tall": k_tall}).is_empty(), "moving off the mullion clears it")
	check(CutsceneChecker.blocked_issue(&"ch3_office_hall", {"feet": Vector2(420, 300), "tall": k_tall}).is_empty(), "a blocked line only applies on its own floor")
	var lean_wall := CutsceneChecker.blocked_issue(&"ch3_office_hall", {"feet": Vector2(529, 300), "tall": rin_tall * 0.95, "pose": "lean"})
	check(lean_wall.contains("空間不夠"), "leaning on the 18-pixel wall between the post and the door gap is too narrow for the pose: %s" % lean_wall)
	check(CutsceneChecker.blocked_issue(&"ch3_office_hall", {"feet": Vector2(560, 300), "tall": rin_tall * 0.95, "pose": "lean"}).contains("lean"), "the 9dea3591a lean by the door frame is reported")


## 遮擋檢查的「只切掉中間一截」（NE-552）：桿子橫過手臂中段要判出；手伸到鍋子後面、只有指尖被擋不能判出。
## 用假的識別色圖算，不需要顯示卡。
func _test_limb_cut() -> void:
	var metrics: GDScript = load("res://tools/occlusion/metrics.gd")
	var body := Rect2i(20, 20, 40, 100)   # 上半身
	var arm := Rect2i(60, 40, 60, 12)     # 往右伸出去的手臂
	var middle := _limb_codes(metrics, [body, arm], Rect2i(84, 30, 12, 30))
	var tip := _limb_codes(metrics, [body, Rect2i(60, 60, 40, 12)], Rect2i(68, 50, 50, 40))
	check(middle.has("limb_cut_arm"), "a bar across the middle of an arm is reported: %s" % [middle])
	check(not tip.has("limb_cut_arm"), "a hand reaching behind a pot is not a cut limb: %s" % [tip])


## 有擺幅（amplitude）又隨時間動的場景著色器，都要決定遮擋檢查怎麼量：擺到兩端（SWAY_SHADERS）或只量靜止（REST_SHADERS）。
## 近前景的 near_silhouette 漏登記過；算式放在 .gdshaderinc 裡的也算。
func _test_sway_shaders_registered() -> void:
	var constants := (load("res://tools/occlusion/id_pass.gd") as GDScript).get_script_constant_map()
	var known: PackedStringArray = constants["SWAY_SHADERS"] + constants["REST_SHADERS"]
	var folder := "res://game/level/environment/"
	var include := RegEx.create_from_string("#include \"([^\"]+)\"")
	var missing := PackedStringArray()
	var moving := 0
	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".gdshader"):
			continue
		var code := FileAccess.get_file_as_string(folder + file)
		for found in include.search_all(code):
			code += FileAccess.get_file_as_string(found.get_string(1))
		if code.contains("TIME") and code.contains("amplitude"):
			moving += 1
			if not known.has(file):
				missing.append(file)
	check(moving >= 5 and missing.is_empty(), "every swaying environment shader is registered with the occlusion check (%d found, missing %s)" % [moving, missing])


## 一關的擺設加實體會超過 255 件：編號要能來回換算，而且不會和角色撞在一起（NE-552：舊版超過的都被當成同一件）。
func _test_layer_keys() -> void:
	var id_pass: GDScript = load("res://tools/occlusion/id_pass.gd")
	var actor: int = id_pass.get_script_constant_map()["ACTOR_MARK"]
	var seen := {}
	var wrong := PackedInt32Array()
	for index in 2000:
		var key: int = id_pass.call("layer_key", index)
		if int(id_pass.call("layer_index", key)) != index or seen.has(key) or key >> 8 == actor:
			wrong.append(index)
		seen[key] = true
	var pass_: RefCounted = id_pass.new()
	var still: ShaderMaterial = pass_.call("_material", 5, 0, 128)
	var swaying: ShaderMaterial = pass_.call("_sway_material", 5, 0, 128, Vector2(2.0, 0.0))
	var expected: Color = id_pass.call("_id_color", 5, 0, 128)
	check(still.get_shader_parameter("id_color") == expected and swaying.get_shader_parameter("id_color") == expected and float(swaying.get_shader_parameter("cut")) > 0.0,
			"a swaying prop is drawn in its own id colour (%s, %s, expected %s)" % [still.get_shader_parameter("id_color"), swaying.get_shader_parameter("id_color"), expected])
	check(wrong.is_empty() and int(id_pass.call("layer_index", (actor << 8) | 5)) == -1, "two thousand props keep separate ids in the occlusion check (wrong: %s)" % [wrong.slice(0, 5)])


func _limb_codes(metrics: GDScript, parts: Array, occluder: Rect2i) -> Array:
	var solo := Image.create(160, 160, false, Image.FORMAT_RGBA8)
	for part: Rect2i in parts:
		solo.fill_rect(part, Color8(200, 2, 255))  # 編號 200、軀幹、角色
	var ids := solo.duplicate() as Image
	ids.fill_rect(occluder, Color8(1, 0, 128))    # 第 1 層、物件
	var result: Dictionary = metrics.call("measure", solo, ids, Rect2i(0, 0, 160, 160), 200)
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/staging/occlusion_rules.json"))
	return (metrics.call("judge_limbs", solo, ids, result, 200, rules) as Array).map(func(issue: Dictionary) -> String: return issue["code"])


## 過場裡每個演員的零件圖層範圍互不重疊（走過、並肩時衣服不會一半在前一半在後），而且都夾在舞台背景與前景之間。
func _test_actor_layers() -> void:
	var scene := {"mode": "animated", "steps": [
		{"do": "scene", "id": "test_room", "fade": 0.0},
		{"do": "actor", "id": "a", "kind": "rin", "pos": [100, 290]},
		{"do": "actor", "id": "b", "kind": "old_k", "pos": [120, 290]},
		{"do": "actor", "id": "c", "kind": "nurse", "pos": [140, 290]},
		{"do": "actor", "id": "a", "kind": "rin", "pos": [100, 290]},
		{"do": "wait", "time": 30.0}]}
	check(CutsceneChecker.validate("test_layers", scene, {}).is_empty(), "the actor scene passes the checker: %s" % [CutsceneChecker.validate("test_layers", scene, {})])
	var bad := {"mode": "animated", "steps": [{"do": "scene", "id": "test_room"}, {"do": "actor", "id": "a", "kind": "rin", "pos": [1, 1], "layer": 99}]}
	check(not CutsceneChecker.validate("test_bad_layer", bad, {}).is_empty(), "a layer group outside the registered range is reported")
	var player := CutscenePlayer.new()
	player.speed = 1.0
	runner.add_child(player)
	player.play(&"test_layers", scene)
	await frames(6)
	var ranges: Array[Vector2i] = []
	for id: StringName in [&"a", &"b", &"c"]:
		var actor := player._actors.get(id) as CutsceneActor
		if actor == null or actor.rig == null:
			check(false, "actor %s exists with a skeleton" % id)
			continue
		var low := 1 << 30
		var high := -(1 << 30)
		for sprite in actor.rig.find_children("*", "Sprite2D", true, false):
			var z := _effective_z(sprite as CanvasItem)
			low = mini(low, z)
			high = maxi(high, z)
		ranges.append(Vector2i(low, high))
	check(ranges.size() == 3, "all three actors were built")
	for i in ranges.size():
		check(ranges[i].x > WorldLayers.STAGE_BACK and ranges[i].y < WorldLayers.STAGE_FRONT, "actor %d stays between the stage background and foreground (%s)" % [i, ranges[i]])
		for j in range(i + 1, ranges.size()):
			check(ranges[i].y < ranges[j].x or ranges[j].y < ranges[i].x, "actors %d and %d do not interleave their parts (%s, %s)" % [i, j, ranges[i], ranges[j]])
	check((player._actors[&"a"] as CutsceneActor).layer_slot == 0, "an actor that is placed again keeps its layer group")
	player.queue_free()
	await frames(2)


## 節點實際的 z：沿著祖先把「相對」的 z_index 加起來。
func _effective_z(item: CanvasItem) -> int:
	var total := 0
	var node: Node = item
	while node is CanvasItem:
		total += (node as CanvasItem).z_index
		if not (node as CanvasItem).z_as_relative:
			break
		node = node.get_parent()
	return total


func _test_level_scenery(path: String) -> void:
	var level := await start_level(load(path) as LevelData)
	var world := level.get_node("World")
	var lowest_character := WorldLayers.CHARACTER_MIN_Z
	var bad := PackedStringArray()
	var scenery := 0
	for node in world.get_children():
		var item := node as CanvasItem
		if item == null:
			continue
		var is_scenery := node is BackWall or node is Terrain or node.name == "Terrain"
		if is_scenery:
			scenery += 1
			if item.z_index >= lowest_character:
				bad.append("%s（%d）" % [node.name, item.z_index])
	check(scenery >= 2, "%s: the back wall and the terrain were found" % path.get_file())
	check(bad.is_empty(), "%s: the back wall and terrain are below the lowest character part: %s" % [path.get_file(), ", ".join(bad)])
	var player := level.get_node_or_null("World/Entities/Player")
	var rig_min := 0
	if player != null:
		for sprite in player.find_children("*", "Sprite2D", true, false):
			rig_min = mini(rig_min, (sprite as Sprite2D).z_index)
	check(player == null or rig_min >= WorldLayers.CHARACTER_MIN_Z, "%s: the player's lowest part (%d) is not below the registered minimum" % [path.get_file(), rig_min])
	# 深度疊圖（F7）：主角要塗成角色的顏色，不會跟著裝它的容器變成別的顏色（NE-553）。
	if player != null:
		var overlay: Node = (load("res://tools/occlusion/depth_overlay.gd") as GDScript).new()
		level.add_sibling(overlay)
		var sprites := player.find_children("*", "Sprite2D", true, false).filter(func(n: Node) -> bool: return (n as CanvasItem).material is ShaderMaterial)
		var tints := {}
		for sprite: Node in sprites:
			var tint: Variant = ((sprite as CanvasItem).material as ShaderMaterial).get_shader_parameter("tint")
			if tint != null:
				tints[tint] = true
		check(tints.keys() == [overlay.get_script().get_script_constant_map()["ACTOR"]], "%s: the depth overlay paints the player as a character (%s)" % [path.get_file(), tints.keys()])
		overlay.free()
	# 看板、檢查點、出入口、開關這類實體排在角色零件之下，角色站在它們前面時不會「後腳在後、前腳在前」。
	var offenders := PackedStringArray()
	var signs := 0
	for node in level.get_node("World/Entities").get_children():
		var item := node as CanvasItem
		if item == null or WorldLayers.is_character(node):
			continue
		signs += 1 if node is HintSign else 0
		if item.z_index == 0:
			offenders.append(node.name)
	check(offenders.is_empty(), "%s: no entity sits in the middle of the character layers: %s" % [path.get_file(), ", ".join(offenders)])
	# 非角色的實體、世界的每一層都不落在角色圖層組的範圍裡（要嘛全在所有角色之下，要嘛全在之上）。
	var inside := PackedStringArray()
	for node in level.get_node("World/Entities").get_children() + world.get_children():
		if node is CanvasItem and not WorldLayers.is_character(node) and node != level.get_node("World/Entities"):
			var span := WorldLayers.drawn_z_range(node as CanvasItem)
			if span.x <= span.y and span.y >= WorldLayers.CHARACTERS_BOTTOM and span.x <= WorldLayers.CHARACTERS_TOP:
				inside.append("%s[%d..%d]" % [node.name, span.x, span.y])
	check(inside.is_empty(), "%s: nothing but characters is drawn inside the character layer groups: %s" % [path.get_file(), ", ".join(inside)])
	# 看板的圖層要有一塊實際驗到：電話亭巷的備份看板是資訊減法後第一章保留的三塊之一（NE-510／NE-462，當舖的看板已拿掉）。
	if path.contains("ch1_booth_alley"):
		check(signs > 0, "%s: the level has a hint sign to check" % path.get_file())
	await end_level(level)


## NE-402：關卡裡每個角色佔一整組圖層，兩個角色重疊時一定是整個在前或整個在後；玩家永遠最前；
## 其他角色的組在活著時不變（別人離開也不跳動）；組數用完不出錯、共用最後一組；
## 子彈、特效、雨、前景擺設、前景層、提示與對話氣泡在所有角色之上，接觸陰影與地面霧在所有角色之下，光源照得到最上面一層。
func _test_level_actor_groups() -> void:
	check(WorldLayers.CHARACTERS_BOTTOM > WorldLayers.ENTITY_BEHIND and WorldLayers.CHARACTERS_BOTTOM > WorldLayers.SCENERY_MAX, "the lowest character group is above the entities and scenery that sit behind characters")
	var above := [WorldLayers.KEY_LIGHT_FRONT, WorldLayers.ABOVE_CHARACTERS, WorldLayers.NEAR_FOREGROUND, WorldLayers.PROJECTILES, WorldLayers.STEAM_SCREEN, WorldLayers.FX, WorldLayers.FRONT_PROPS, WorldLayers.FOREGROUND, WorldLayers.WORLD_PROMPTS, WorldLayers.MAP_BUBBLES]
	for i in above.size():
		check(int(above[i]) > WorldLayers.CHARACTERS_TOP and int(above[i]) <= WorldLayers.WORLD_TOP, "overlay layer %d (%d) is above every character part" % [i, above[i]])
		if i > 0:
			check(int(above[i]) > int(above[i - 1]), "overlay layers keep their order (%d > %d)" % [above[i], above[i - 1]])
	check(WorldLayers.WORLD_TOP < RenderingServer.CANVAS_ITEM_Z_MAX, "the top world layer fits in the canvas z range")
	check(WorldLayers.FOG > WorldLayers.TERRAIN and WorldLayers.FOG < WorldLayers.CHARACTERS_BOTTOM, "ground fog sits over terrain but under every character, telegraph and effect (BG-78)")
	# BG-103：遠、中層的雨在所有角色後面；近層在角色前面，但頭頂標記、子彈、蒸汽、特效、提示、對話氣泡都在任何一層雨之上。
	check(WorldLayers.RAIN_FAR < WorldLayers.CHARACTERS_BOTTOM and WorldLayers.RAIN_FAR > WorldLayers.TERRAIN, "far and mid rain fall behind every character, in front of the terrain")
	check(WorldLayers.RAIN_SHEET < WorldLayers.BACK_WALL, "the distant rain sheet sits behind the facades")
	check(WorldLayers.RAIN_NEAR > WorldLayers.CHARACTERS_TOP, "near rain falls in front of the characters")
	for layer: int in [WorldLayers.ABOVE_CHARACTERS, WorldLayers.PROJECTILES, WorldLayers.STEAM_SCREEN, WorldLayers.FX, WorldLayers.WORLD_PROMPTS, WorldLayers.MAP_BUBBLES]:
		check(layer > WorldLayers.RAIN_NEAR and layer > WorldLayers.RAIN_FAR and layer > WorldLayers.RAIN_SHEET, "layer %d (markers, bullets, telegraphs, prompts) is above every rain layer" % layer)
	var light := LightKit.create_point_light(Color.WHITE, 40.0, 1.0)
	check(light.range_z_min <= WorldLayers.CHARACTERS_BOTTOM and light.range_z_max >= WorldLayers.WORLD_TOP, "scene lights reach every character group and overlay (%d..%d)" % [light.range_z_min, light.range_z_max])
	light.free()

	var level := await start_level(load("res://data/levels/level_01.tres") as LevelData)
	var entities := level.get_node("World/Entities")
	var player := level.player
	var grunt := load("res://data/enemies/grunt.tres") as EnemyData
	# 三個敵人與一個場景人物疊在玩家身上。
	var crowd: Array[Node2D] = []
	for i in 3:
		var enemy := level._create_enemy(grunt)
		enemy.position = player.position + Vector2(4 * i, 0)
		entities.add_child(enemy)
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
		crowd.append(enemy)
	var npc := NpcActor.new()
	npc.configure(load("res://data/npcs/ah_po.tres") as NpcData, Vector2i.ZERO)
	npc.position = player.position + Vector2(-4, 0)
	entities.add_child(npc)
	crowd.append(npc)
	await frames(4)
	var characters: Array[CanvasItem] = []
	for node in entities.get_children():
		if WorldLayers.is_character(node):
			characters.append(node as CanvasItem)
	check(characters.size() >= 5, "the level has the player and at least four other characters (%d)" % characters.size())
	var ranges: Array[Vector2i] = []
	for node in characters:
		ranges.append(WorldLayers.drawn_z_range(node))
	var player_range := WorldLayers.drawn_z_range(player)
	var interleaved := PackedStringArray()
	for i in characters.size():
		check(ranges[i].x >= WorldLayers.CHARACTERS_BOTTOM and ranges[i].y <= WorldLayers.CHARACTERS_TOP, "%s stays inside the character layers (%s)" % [characters[i].name, ranges[i]])
		if characters[i] != player:
			check(ranges[i].y < player_range.x, "the player is drawn in front of %s (%s < %s)" % [characters[i].name, ranges[i], player_range])
		for j in range(i + 1, characters.size()):
			if not (ranges[i].y < ranges[j].x or ranges[j].y < ranges[i].x):
				interleaved.append("%s%s/%s%s" % [characters[i].name, ranges[i], characters[j].name, ranges[j]])
	check(interleaved.is_empty(), "no two characters interleave their parts: %s" % ", ".join(interleaved))
	# 圖層固定：別的角色離開不會讓剩下的人換組；新來的拿空出來的最低組。
	var kept := crowd[2].z_index
	var freed := crowd[0].z_index
	crowd[0].queue_free()
	await frames(2)
	check(crowd[2].z_index == kept, "a character keeps its layer group when another one leaves (%d)" % crowd[2].z_index)
	var late := level._create_enemy(grunt)
	entities.add_child(late)
	late.process_mode = Node.PROCESS_MODE_DISABLED
	check(late.z_index == freed, "a new character takes the lowest free group (%d, freed %d)" % [late.z_index, freed])
	# 用完所有組：不出錯，多出來的共用最後一組，玩家仍在最前面。
	var flood: Array[Node] = []
	for i in WorldLayers.LEVEL_ACTOR_SLOTS + 2:
		var enemy := level._create_enemy(grunt)
		enemy.position = Vector2(-400, 0)
		entities.add_child(enemy)
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
		flood.append(enemy)
	var last := WorldLayers.level_actor_z(WorldLayers.LEVEL_ACTOR_SLOTS - 1)
	check((flood[flood.size() - 1] as CanvasItem).z_index == last, "characters beyond the group limit share the last group (%d)" % (flood[flood.size() - 1] as CanvasItem).z_index)
	check(player.z_index == WorldLayers.PLAYER_Z and WorldLayers.level_actor_z(WorldLayers.LEVEL_ACTOR_SLOTS - 1) + WorldLayers.CHARACTER_MAX_Z < WorldLayers.PLAYER_Z + WorldLayers.CHARACTER_MIN_Z, "the player stays in front of the last shared group")
	for node in flood:
		node.queue_free()
	await frames(2)
	# 接觸陰影在所有角色之下；提示框在所有角色之上；前景擺設在所有角色之上且不透明。
	var shadows := 0
	for node in level.find_children("*", "Node2D", true, false):
		if not node is ContactShadow:
			continue
		shadows += 1
		check((node as CanvasItem).z_index < WorldLayers.CHARACTERS_BOTTOM and not (node as CanvasItem).z_as_relative, "contact shadow %s is below every character" % node.name)
	check(shadows > 0, "the level has contact shadows to check")
	var prompts := level.find_children("*", "Node2D", true, false).filter(func(node: Node) -> bool: return node is WorldPrompt)
	check(not prompts.is_empty(), "the level has world prompts to check")
	for node in prompts:
		check(not (node as CanvasItem).z_as_relative and (node as CanvasItem).z_index == WorldLayers.WORLD_PROMPTS, "prompt %s is drawn above every character" % node.name)
	var front := 0
	for node in level.get_tree().get_nodes_in_group(PropNode.GROUP):
		var prop := node as PropNode
		if prop.data.layer == PropData.Layer.FRONT:
			front += 1
			check(prop.z_index == WorldLayers.FRONT_PROPS and is_equal_approx(prop.modulate.a, 1.0), "front prop %s is above every character and opaque" % prop.data.id)
	check(front > 0, "the level has front props to check")
	await end_level(level)
