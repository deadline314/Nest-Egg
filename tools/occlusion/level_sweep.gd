extends RefCounted
## 關卡的遮擋掃描（NE-550）：載入正式關卡，主角沿每一條可以站的地面每隔 step 格站一次，量主角被什麼蓋住；
## 載入時就在場上的場景人物與敵人各量一次（主角站在旁邊 3 格，鏡頭跟著主角）。
## NE-551：每 POSE_SAMPLE 個站位多量一次蹲下、一次跳到最高點；互動物與拾取物（門、存檔點、提示、補給、可破壞物）
## 自己也量一次，看有沒有被前景、擺設蓋住。梯子是傳送門（不是攀爬狀態），以物件與梯腳的站位量。
## 停住畫面的安全做法（其他探針照用）：先把角色與會生東西的節點設成 PROCESS_MODE_DISABLED（遭遇區的觸發區也關掉），
## 之後才把 Engine.time_scale 設成 0。倍率 0 時還在跑物理的 CharacterBody2D 會在 move_and_slide() 裡除以 0、每格刷 NaN 警告。
## 識別色：世界底下每一個直接子節點、每個實體、每件擺設（PropNode）各一個編號；角色（玩家、敵人、場景人物）各一個。
## 介面、提示、對話氣泡、雨、霧、後製、光不算擋住（藏起來）；WorldEnvironment 量的時候拿掉（色調與泛光會改掉識別色）。

const IdPass := preload("res://tools/occlusion/id_pass.gd")
const Metrics := preload("res://tools/occlusion/metrics.gd")
const ACTOR_BASE := 1  # 角色與物件靠藍色值分開，編號不會撞；一關最多 238 個角色
const PLAYER_ID := 250
const OBJECT_ID := 240
## 每幾個站姿站位抽一個量蹲下與跳到最高點（4＝25%）。
const POSE_SAMPLE := 4
## 載入後先走幾個物理步才開始量（240＝遊戲時間 4 秒）。
const WARM_UP_STEPS := 240
## 敵人與場景人物放開幾個物理步擺好姿勢（30＝遊戲時間半秒）。
const POSE_STEPS := 30
## 時限（實際時間）：一個站位或一關超過就記成失敗、跳過，繼續下一個；整輪結束碼非零。卡住時不會一直佔著 GPU。
const SPOT_LIMIT_MS := 30000
const LEVEL_LIMIT_MS := 600000
## 會互動、會撿、會讀的物件（含子類別）。
const INTERACTABLE_CLASSES: PackedStringArray = ["Checkpoint", "HintSign", "Pickup", "Portal", "Gate", "Breakable", "Lift", "MechanismSwitch",
		"PowerSwitch", "ChannelSwitch", "ShopStation", "TrainingStation", "WeaponGrantStation", "DecoyRadio", "Throwable", "SteamValve", "Conveyor"]
## 這些節點畫的是提示、介面或天氣，不是會擋住人的東西。
## WallShadows 只是把牆壓暗的漸層，不是擋在前面的東西。
const IGNORED_CLASSES: PackedStringArray = ["WorldPrompt", "MapBubbles", "RainLayer", "FogLayer", "FacadeHaze", "WetGround", "LightingController", "WallShadows", "SteamWisp"]

var _probe: Node
var _overlay_saved := {}
var _tree: SceneTree


func _init(probe: Node) -> void:
	_probe = probe
	_tree = probe.get_tree()


static func level_ids(wanted: PackedStringArray) -> PackedStringArray:
	var result := PackedStringArray()
	for file in DirAccess.get_files_at("res://data/levels"):
		var name := file.trim_suffix(".remap")
		if not name.ends_with(".tres"):
			continue
		var id := name.get_basename()
		if wanted.has("all") or wanted.has(id):
			result.append(id)
	return result


func run(levels: PackedStringArray, column_step: int) -> void:
	var ids := level_ids(levels)
	print("OCCLUSION levels=%d step=%d" % [ids.size(), column_step])
	for id in ids:
		await _sweep(id, column_step)


func _frames(n: int) -> void:
	for i in n:
		await _tree.process_frame


func _sweep(level_id: String, column_step: int) -> void:
	var data := load("res://data/levels/%s.tres" % level_id) as LevelData
	if data == null:
		push_error("occlusion_probe：讀不到關卡 %s" % level_id)
		return
	GameState.start_new_run(GameState.difficulties[1])
	for scene_id: String in Story.scene_ids():
		Story._seen[StringName(scene_id)] = true
	var copy := data.duplicate() as LevelData
	copy.announce_area = false
	var level := Level.new()
	level.configure(copy)
	# 敵人與場景人物一出生就停住，等關卡全部建好再一起放開固定的步數（讓姿勢擺出來），然後再停住。
	# 建關卡花幾格每次不一樣；各自先走幾步的話，每次停的位置都不同。之後才生出來的也一樣先停著。
	_births = 0
	_tree.node_added.connect(_freeze_newborn)
	_tree.root.add_child(level)
	while level.is_building_entry():
		await _tree.process_frame
	await _frames(25)
	if is_instance_valid(level.player):
		seed(hash(level_id))
		for node in _stop_everyone(level):
			node.process_mode = Node.PROCESS_MODE_INHERIT
		for i in POSE_STEPS:
			await _tree.physics_frame
		_stop_everyone(level)
	if not is_instance_valid(level.player):
		_tree.node_added.disconnect(_freeze_newborn)
		push_error("occlusion_probe：%s 沒有主角" % level_id)
		level.queue_free()
		await _frames(3)
		return
	level.hud.visible = false
	level.player.health.setup(999, 0.0)
	# 瞄準固定朝右：平常跟著真的滑鼠游標，游標在哪裡就擺什麼姿勢，同一個站位每次量到的都不一樣。
	# 主角不會被打到：陷阱、漏停的敵人打中時會把主角打飛，那個站位就量不到，而且打不打得中每次不一樣。
	level.player.hurtbox.enabled = false
	level.player.health.damaged.connect(func(info: DamageInfo) -> void:
		if info.source_id != &"pit":  # 掉進坑裡是站位本身的問題，另外記在 skipped
			_probe.failures.append("%s 主角在量測中被 %s 打中（%s）：結果會跟著時機變，要找出是誰還在動" % [level_id, info.source_id, level.player.global_position.round()]))
	level.player.health.died.connect(func(info: DamageInfo) -> void:
		_probe.failures.append("%s 主角在量測中死亡（%s，%s）：這一關後面的站位沒量" % [level_id, info.source_id, level.player.global_position.round()]))
	for pit: Node in level.find_children("*", "", true, false):
		if pit is FloodPit:
			pit.process_mode = Node.PROCESS_MODE_DISABLED  # 蹲進深水會直接淹死（不管無敵），之後的站位就全部量不到
	AimInput.set_virtual_gamepad(level.player, true)
	AimInput.restore_direction(Vector2.RIGHT)
	# 拾取物、出入口不感應主角：不然主角先走過一遍就把拾取物撿光，輪到量它們時已經不在了。
	for node: Node in level.find_children("*", "", true, false):
		if node is Area2D and _interactable(node):
			(node as Area2D).set_deferred(&"monitoring", false)
	# 遭遇區不能被主角走進去觸發：增援生出來會一直跑物理，量測時遊戲時間是 0，敵人算出 NaN、每格刷警告，
	# 整個掃描慢到像卡死還一直佔著 GPU（2026-12-02 地圖線的全量就這樣卡了一個半小時）。增援改由下面的波次量測自己生。
	for zone: Node in level.find_children("*", "", true, false):
		if zone is EncounterZone:
			zone.process_mode = Node.PROCESS_MODE_DISABLED
			var area: Area2D = (zone as EncounterZone)._area
			if area != null:
				area.set_deferred(&"monitoring", false)
	var others: Array[Node2D] = []
	for node in _stop_everyone(level):
		if node.is_visible_in_tree():
			others.append(node)
	# 暖身：載入用了幾格每次不一樣，主角的姿勢平滑要幾秒才會收斂到同一個樣子；先讓遊戲時間走固定的長度再開始量。
	for i in WARM_UP_STEPS:
		await _tree.physics_frame
	var layout: LevelLayout = level._layout
	var spots: Array[Dictionary] = []
	for x in range(1, layout.width - 1, column_step):
		for y in range(3, layout.height):
			var c := layout.cell(x, y)
			if (c == "#" or c == "=") and not _blocked(layout, x, y - 1) and not _blocked(layout, x, y - 2) and not _blocked(layout, x, y - 3):
				spots.append({"kind": "walk", "pos": Vector2(x * layout.tile_size + 8.0, y * layout.tile_size)})
	var standing := spots.size()
	for i in range(0, standing, POSE_SAMPLE):
		for pose in ["crouch", "jump"]:
			spots.append({"kind": pose, "pos": spots[i]["pos"]})
	for node: Node in level.find_children("*", "", true, false):
		if node is Node2D and _interactable(node) and (node as Node2D).is_visible_in_tree():
			spots.append({"kind": "object", "node": node, "pos": (node as Node2D).global_position})
	for node in others:
		spots.append({"kind": "npc" if node is NpcActor else "enemy", "node": node, "pos": node.global_position})
	var flagged := 0
	var level_start := Time.get_ticks_msec()
	for spot in spots:
		if level.player.is_dead():
			break
		if Time.get_ticks_msec() - level_start > LEVEL_LIMIT_MS:
			_probe.failures.append("%s 超過一關的時限 %d 秒，剩下的站位沒量" % [level_id, LEVEL_LIMIT_MS / 1000])
			break
		var spot_start := Time.get_ticks_msec()
		flagged += 1 if await _measure_spot(level, level_id, spot) else 0
		if Time.get_ticks_msec() - spot_start > SPOT_LIMIT_MS:
			_probe.failures.append("%s %s @%s 量一個站位花了 %d 秒（上限 %d）" % [level_id, spot["kind"], spot["pos"], (Time.get_ticks_msec() - spot_start) / 1000, SPOT_LIMIT_MS / 1000])
	# 觸發後才出現的增援（EncounterZone 的 reinforcements）：用遊戲的生成器在同一個生成點生出真的敵人，量完就移除。
	for zone: Node in level.find_children("*", "", true, false):
		if not zone is EncounterZone or (zone as EncounterZone).data == null:
			continue
		var encounter := zone as EncounterZone
		for i in encounter.data.reinforcements.size():
			var enemy_data: EnemyData = encounter.data.reinforcements[i]
			if enemy_data == null:
				continue
			var x := encounter._zone.position.x + EncounterZone.SIDE_MARGIN if i % 2 == 0 else encounter._zone.end.x - EncounterZone.SIDE_MARGIN
			var enemy := level._spawn_reinforcement(enemy_data, encounter.global_position + Vector2(x, -2.0))
			if enemy == null:
				continue
			enemy.process_mode = Node.PROCESS_MODE_INHERIT  # 出生時被停住了：放開幾步擺好姿勢再停
			for step in POSE_STEPS:
				await _tree.physics_frame
			enemy.process_mode = Node.PROCESS_MODE_DISABLED
			if Time.get_ticks_msec() - level_start <= LEVEL_LIMIT_MS:
				flagged += 1 if await _measure_spot(level, level_id, {"kind": "wave", "node": enemy, "pos": enemy.global_position}) else 0
			spots.append({"kind": "wave"})
			enemy.queue_free()
			await _frames(2)
	print("%s %s spots=%d flagged=%d" % ["FLAG" if flagged > 0 else "ok  ", level_id, spots.size(), flagged])
	_tree.node_added.disconnect(_freeze_newborn)
	level.queue_free()
	await _frames(4)


static func _blocked(layout: LevelLayout, x: int, y: int) -> bool:
	return layout.cell(x, y) == "#"


## 每個敵人用自己的亂數出生（第幾個出生決定），前面量過哪些關卡、建關卡花幾格都不影響牠。
static var _births := 0
static func _freeze_newborn(node: Node) -> void:
	if node is Enemy or node is NpcActor:
		_births += 1
		seed(hash("birth|%d" % _births))
		node.process_mode = Node.PROCESS_MODE_DISABLED


## 停住所有敵人與場景人物（看不見的也停：埋伏、畫面外先藏起來的），回傳它們。
static func _stop_everyone(level: Level) -> Array[Node2D]:
	var stopped: Array[Node2D] = []
	for node: Node in level.find_children("*", "", true, false):
		if node is Enemy or node is NpcActor:
			node.process_mode = Node.PROCESS_MODE_DISABLED
			stopped.append(node as Node2D)
	return stopped


func _measure_spot(level: Level, level_id: String, spot: Dictionary) -> bool:
	seed(hash("%s|%s|%s" % [level_id, spot["kind"], spot["pos"]]))  # 每個站位各自的亂數：前面哪裡多用了一次，不影響後面
	var player := level.player
	var spot_node: Variant = spot.get("node", player)
	if not is_instance_valid(spot_node):
		return false  # 敵人或 NPC 在前面的量測中被移除了
	var target := spot_node as Node2D
	player.process_mode = Node.PROCESS_MODE_INHERIT
	var is_object := not (target == player or WorldLayers.is_character(target))
	# 量別人時主角停在它左邊 3 格：主角固定朝右，鏡頭會往右多看 136 像素，站右邊的話目標會掉出畫面左緣。
	var stand: Vector2 = spot["pos"] + (Vector2(-48.0, 0.0) if target != player else Vector2.ZERO)
	player.global_position = stand + Vector2(0, -2.0)
	AimInput.restore_direction(Vector2.RIGHT)
	player.velocity = Vector2.ZERO
	var camera := _probe.get_viewport().get_camera_2d() as LevelCamera
	# 等主角落地、站穩（跑跳的姿勢與移動殘影都停下來），最多 40 格；站不住的位置不量。
	var steady := 0
	if target != player:
		# 量別人或物件：主角只負責把鏡頭帶過去，停在旁邊就好，不必站得住（飛在空中的敵人、高處的拾取物才量得到）。
		player.process_mode = Node.PROCESS_MODE_DISABLED
		for i in 12:
			await _tree.physics_frame
			if camera != null:
				camera.snap_to_target()
		steady = 12
	for i in 40 if target == player else 0:
		await _tree.physics_frame  # 等物理步，不等畫面格：畫面格和機器快慢有關，量到的站位會不一樣多
		player.velocity.x = 0.0
		if camera != null:
			camera.snap_to_target()
		steady = steady + 1 if player.is_on_floor() else 0
		if steady >= 12:
			break
	if target == player and (steady < 12 or player.global_position.distance_to(stand) > 10.0):
		player.process_mode = Node.PROCESS_MODE_DISABLED
		_probe.skipped.append("%s %s @%s：站不穩（連續著地 %d 格、離站位 %s、速度 %s、狀態 %s）" % [level_id, spot["kind"], stand, steady, (player.global_position - stand).round(), player.velocity.round(), Player.State.keys()[player.state]])
		return false
	if not await _strike_pose(player, str(spot["kind"]), camera):
		_release_pose()
		player.process_mode = Node.PROCESS_MODE_DISABLED
		_probe.skipped.append("%s %s @%s：姿勢擺不出來" % [level_id, spot["kind"], stand])
		return false
	player.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(2)
	Engine.time_scale = 0.0
	var viewport := _probe.get_viewport()
	if OS.get_cmdline_user_args().has("--overlay") and not _overlay_saved.has(level_id):
		_overlay_saved[level_id] = true  # 開發用深度疊圖的截圖（NE-553 驗收用），每關一張
		var overlay: Node = (load("res://tools/occlusion/depth_overlay.gd") as GDScript).new()
		_tree.root.add_child(overlay)
		(await IdPass.frame(viewport)).save_png(_probe.out_dir.path_join("%s-overlay.png" % level_id))
		overlay.free()
	var frame := await IdPass.frame(viewport)
	var pass_ := IdPass.new()
	var envs: Array[Array] = []
	for node: Node in _tree.root.find_children("*", "WorldEnvironment", true, false):
		envs.append([node, (node as WorldEnvironment).environment])
		(node as WorldEnvironment).environment = null
	for layer: Node in _tree.root.find_children("*", "CanvasLayer", true, false):
		pass_.hide_layer(layer as CanvasLayer)
	var characters: Array[Node2D] = [player]
	for node: Node in level.find_children("*", "", true, false):
		if (node is Enemy or node is NpcActor) and (node as Node2D).is_visible_in_tree():
			node.process_mode = Node.PROCESS_MODE_DISABLED  # 後來才出現的也停住（見 _sweep 的遭遇區說明）
			characters.append(node as Node2D)
	var registered := _occluders(level)
	if is_object:
		registered.erase(target)
	var stops := {}
	for node in registered:
		stops[node] = true
	for node in characters:
		stops[node] = true
	for child in level.get_children():
		if child is CanvasItem and child != level._world:
			pass_.hide(child as CanvasItem)
	for i in registered.size():
		if _ignored(registered[i]):
			pass_.hide(registered[i])
		else:
			pass_.mark(registered[i], i + 1, false, stops)
	var target_id := OBJECT_ID if is_object else 0
	if is_object:
		pass_.mark(target, OBJECT_ID, true, stops)
	# 提示、氣泡、天氣：不論掛在誰底下都藏起來，而且停住（它們每格會自己改回顯示）。
	var paused: Array[Array] = []
	for node: Node in level.find_children("*", "", true, false):
		if node is CanvasItem and _ignored(node as CanvasItem):
			paused.append([node, node.process_mode])
			node.process_mode = Node.PROCESS_MODE_DISABLED
			pass_.hide(node as CanvasItem)
	for i in characters.size():
		var id := PLAYER_ID if characters[i] == player else ACTOR_BASE + i
		if characters[i] == target:
			target_id = id
		pass_.mark(characters[i], id, true, stops)
	var ids := await IdPass.render(viewport)
	var swung := await _swung(pass_, viewport)
	# 罩住檢查：只畫比所有角色高的物件（前景擺設、前景、近前景），玻璃淡色也算。
	var veil_hidden: Array[CanvasItem] = []
	for node: CanvasItem in registered + characters:
		if is_instance_valid(node) and node.visible and not _in_front(node):
			veil_hidden.append(node)
			node.visible = false
	pass_.set_cut(IdPass.VEIL_CUT)
	var veil := await IdPass.render(viewport)
	pass_.set_cut(IdPass.CUT)
	for node in veil_hidden:
		if is_instance_valid(node):
			node.visible = true
	var shown: Array[CanvasItem] = []
	for node in registered:
		if is_instance_valid(node) and node.visible:
			shown.append(node)
			node.visible = false
	for node in characters:
		if node != target and node.visible:
			shown.append(node)
			node.visible = false
	# 物件單獨畫時背景透明：外框直接用 get_used_rect（不在腳本裡逐像素掃）。
	var clear_bg := viewport.transparent_bg
	viewport.transparent_bg = is_object or clear_bg
	var solo := await IdPass.render(viewport)
	viewport.transparent_bg = clear_bg
	# 物件的範圍直接取它自己在單獨圖裡的像素（_draw 畫的、偏移很大的圖片都準）；自己沒有畫面的（外觀畫在別的節點）不量。
	var object_box := solo.get_used_rect() if is_object else Rect2i()
	for node in shown:
		if is_instance_valid(node):
			node.visible = true
	var bounds := Rect2i(Vector2i.ZERO, ids.get_size())
	var rect := (object_box if is_object else _rect(target, viewport)).intersection(bounds)
	if is_object and not rect.has_area():
		_probe.skipped.append("%s object %s：沒有量到畫面（%s）" % [level_id, _name(target as CanvasItem), "在畫面外" if not Rect2(Vector2.ZERO, viewport.get_visible_rect().size).has_point(target.get_global_transform_with_canvas().origin) else "自己沒有畫東西，外觀畫在別的節點"])
	var record := {}
	if rect.size.x > 0 and rect.size.y > 0:
		var result := Metrics.measure(solo, ids, rect, target_id)
		result["veil"] = Metrics.measure(solo, veil, rect, target_id)
		if not is_object:
			result["limbs"] = Metrics.judge_limbs(solo, ids, result, target_id, _probe.rules)
		record = _record(level_id, spot, target, registered, characters, result)
		for extreme_ids: Image in swung:
			var swing_result := Metrics.measure(solo, extreme_ids, rect, target_id)
			swing_result["veil"] = result["veil"]
			_probe.merge_swung(record, _record(level_id, spot, target, registered, characters, swing_result))
		if not (record["issues"] as Array).is_empty() or _probe.images == "all":
			var marked := frame.duplicate()
			Metrics.highlight(solo, ids, rect, target_id, marked)
			if _probe.images != "none":
				frame.save_png(_probe.out_dir.path_join(record["image"] + ".png"))
				marked.save_png(_probe.out_dir.path_join(record["image"] + "-mask.png"))
	pass_.restore()
	for entry in paused:
		if is_instance_valid(entry[0]):
			(entry[0] as Node).process_mode = entry[1]
	_release_pose()
	for entry in envs:
		if is_instance_valid(entry[0]):
			(entry[0] as WorldEnvironment).environment = entry[1]
	Engine.time_scale = 1.0
	player.process_mode = Node.PROCESS_MODE_DISABLED
	if record.is_empty():
		return false
	_probe.records.append(record)
	for issue: Dictionary in record["issues"]:
		if not issue.has("excepted"):
			return true
	return false


## 場上有會擺動的擺設時，多畫擺到最左、最右的兩張識別色圖（NE-552：取擺動的最大範圍）。
static func _swung(pass_: IdPass, viewport: Viewport) -> Array[Image]:
	var images: Array[Image] = []
	if pass_.has_sway():
		for extreme in [-1.0, 1.0]:
			pass_.set_extreme(extreme)
			images.append(await IdPass.render(viewport))
		pass_.set_extreme(0.0)
	return images


## 擺出要量的姿勢：蹲下（按住下）、跳到最高點（按住跳，往上的速度降到接近 0 時停住）。站姿什麼都不做。
func _strike_pose(player: Player, kind: String, camera: LevelCamera) -> bool:
	if kind == "crouch":
		Input.action_press(&"move_down")
		for i in 12:
			await _tree.physics_frame
		return player.is_crouching
	if kind == "jump":
		Input.action_press(&"jump")
		for i in 90:
			await _tree.physics_frame
			if camera != null:
				camera.snap_to_target()
			if not player.is_on_floor() and player.velocity.y >= -10.0:
				return true
		return false
	return true


func _release_pose() -> void:
	Input.action_release(&"move_down")
	Input.action_release(&"jump")


## 關卡內容的指紋（關卡資料＋版面檔）：改過就和例外記的不一樣（NE-552）。
static var _fingerprints := {}
static func _fingerprint(level_id: String) -> String:
	if not _fingerprints.has(level_id):
		var path := "res://data/levels/%s.tres" % level_id
		var text := FileAccess.get_file_as_string(path)
		var data := load(path) as LevelData
		if data != null and not data.layout_path.is_empty():
			text += FileAccess.get_file_as_string(data.layout_path)
		_fingerprints[level_id] = text.sha1_text().substr(0, 12)
	return _fingerprints[level_id]


static func _interactable(node: Node) -> bool:
	var script := node.get_script() as Script
	while script != null:
		if INTERACTABLE_CLASSES.has(String(script.get_global_name())):
			return true
		script = script.get_base_script()
	return false


## 整個畫在所有角色後面的物件（z 範圍整個低於角色圖層）。
static func _behind(node: CanvasItem) -> bool:
	if not is_instance_valid(node) or WorldLayers.is_character(node):
		return false
	var span := WorldLayers.drawn_z_range(node)
	return span.x <= span.y and span.y < WorldLayers.CHARACTER_MIN_Z


## 畫在所有角色前面的物件（z 範圍整個高於角色圖層）。
static func _in_front(node: CanvasItem) -> bool:
	if WorldLayers.is_character(node):
		return false
	var span := WorldLayers.drawn_z_range(node)
	return span.x <= span.y and span.x > WorldLayers.CHARACTERS_TOP


func _ignored(node: CanvasItem) -> bool:
	if node.name == &"Fx" or node.name == &"Projectiles":
		return true  # 特效與子彈容器：移動殘影、火花、飛行中的子彈，一下就消失，不是擋住人的東西
	var script := node.get_script() as Script
	return script != null and IGNORED_CLASSES.has(String(script.get_global_name()))


## 會擋住人的候選：世界底下的直接子節點（實體容器除外）、每一個實體、每一件擺設。
func _occluders(level: Level) -> Array[CanvasItem]:
	var result: Array[CanvasItem] = []
	var entities := level._entities
	for child in level._world.get_children():
		if child is CanvasItem and child != entities:
			result.append(child as CanvasItem)
	if entities != null:
		for child in entities.get_children():
			if child is CanvasItem and not WorldLayers.is_character(child):
				result.append(child as CanvasItem)
	for node in _tree.get_nodes_in_group(PropNode.GROUP):
		if node is CanvasItem and level.is_ancestor_of(node) and not result.has(node):
			result.append(node as CanvasItem)
	return result


func _rect(target: Node2D, viewport: Viewport) -> Rect2i:
	return _probe._actor_rect(target, viewport)


func _record(level_id: String, spot: Dictionary, target: Node2D, registered: Array[CanvasItem], characters: Array[Node2D], result: Dictionary) -> Dictionary:
	var pos: Vector2 = spot["pos"]
	var label := "%s-%s-x%d-y%d" % [level_id, spot["kind"], int(pos.x), int(pos.y)]
	var occluders: Array[Dictionary] = []
	for key: int in result["occluders"]:
		var entry: Dictionary = result["occluders"][key]
		var info := {"count": entry["count"], "region": Array(entry["region"] as PackedInt32Array)}
		if key == 0:
			info["name"] = "沒有登記的畫面"
		elif int(entry["mark"]) == IdPass.ACTOR_MARK:
			info["name"] = "角色"
			info["actor"] = true
		else:
			info["name"] = _name(registered[IdPass.layer_index(key)])
		occluders.append(info)
	var record := {"mode": "level", "level": level_id, "fingerprint": _fingerprint(level_id), "spot": label, "kind": spot["kind"], "actor": _name(target as CanvasItem) if spot["kind"] == "object" else String(target.name),
			"x": pos.x, "y": pos.y, "column": int(pos.x / 16.0), "total": result["total"], "region_total": Array(result["region_total"] as PackedInt32Array),
			"layer_ratio": snappedf(Metrics.layer_ratio(result), 0.001), "occluders": occluders, "issues": [], "image": label}
	var found: Array[Dictionary] = []
	if spot["kind"] == "object":
		found = Metrics.judge_object(result, _probe.rules)
	else:
		found = Metrics.judge(result, _probe.rules)
		found.append_array(Metrics.judge_veil(result["veil"], result, _probe.rules))
		found.append_array(result.get("limbs", []))
	for issue in found:
		var key := int(issue["key"])
		var layer := IdPass.layer_index(key)
		if layer >= 0 and _behind(registered[layer]):
			continue  # 整個畫在角色後面的東西（背牆）擋不到人：只是兩次渲染邊緣差幾個像素
		if layer >= 0:
			issue["occluder"] = _name(registered[layer])
		issue.erase("key")
		issue["value"] = snappedf(float(issue["value"]), 0.001)
		var reason: String = _probe.excepted(record, issue)
		if not reason.is_empty():
			issue["excepted"] = reason
		(record["issues"] as Array).append(issue)
	return record


static func _name(node: CanvasItem) -> String:
	var script := node.get_script() as Script
	var kind := String(script.get_global_name()) if script != null else node.get_class()
	var extra := ""
	if node is PropNode and (node as PropNode).data != null:
		extra = " %s" % (node as PropNode).data.id
	return "%s（%s%s，z %d）" % [node.name, kind, extra, node.z_index]
