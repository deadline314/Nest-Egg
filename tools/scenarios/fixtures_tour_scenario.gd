extends ScenarioBase
## 門與可破壞物巡覽（BG-83、BG-84）：每個區域找出出入口的門、閘門與門閂門、可破壞物、章節新槍的架子（grant）、會反應的機關（帶電電纜、蒸汽閥、吊掛貨箱、可射暗的燈）、可以撿起來丟的東西（多拍一張拿在手上的），
## 主角站在旁邊當比例尺，各拍一張遊戲倍率、一張放大三倍。印出每一件的種類、位置與截圖名。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=fixtures_tour [--areas=a,b] [--kinds=breakable,gate,door,...] [--sequence] [--reduce-motion]
## --props=<擺設 id>,…：加拍這幾件擺設；--flags=<旗標>,…：先讓這些劇情旗標成立（劇情之後才出現的東西）。
## --sequence：可破壞物另外放大連拍「完好 → 第一下 → 打到一半 → 破開（碎塊飛、落地、停住）」；門、閘門、門閂門連拍打開的過程；
## --reduce-motion 打開「減少動態」；--legacy-doors 讓門與閘門退回 BG-84 之前的畫法（拍修前用）。

const ZOOM := 3.0
## 每個區域每種最多拍幾件（同一種重複的不必每件都拍）。
const PER_KIND := 2
var _sequence := false
var _flags: Array[StringName] = []
var _props: PackedStringArray = []
const AREAS := ["ch1_street", "ch1_warehouse", "ch2_market_gate", "ch2_loading", "ch3_office_hall", "ch3_clinic", "ch4_factory_work"]


func run() -> void:
	Settings.use_storage("user://screenshot-probe-settings.cfg")
	Settings.set_reduce_ui_motion(OS.get_cmdline_user_args().has("--reduce-motion"))
	Settings.set_reduce_flashes(true)
	Story.auto_skip = true
	for id: String in Story.scene_ids():
		Story._seen[StringName(id)] = true
	var areas: Array = AREAS.duplicate()
	var kinds: Array = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--areas="):
			areas = Array(arg.trim_prefix("--areas=").split(",", false))
		elif arg.begins_with("--kinds="):
			kinds = Array(arg.trim_prefix("--kinds=").split(",", false))
		elif arg.begins_with("--props="):
			_props = arg.trim_prefix("--props=").split(",", false)
		elif arg.begins_with("--flags="):
			for flag in arg.trim_prefix("--flags=").split(",", false):
				_flags.append(StringName(flag))
		elif arg == "--sequence":
			_sequence = true
		elif arg == "--legacy-doors":
			DoorLooks._loaded = true
			DoorLooks._data = {}
	var total := 0
	for area: String in areas:
		total += await _tour(area, kinds)
	print("FIXTURES_TOUR areas=%d shots=%d failures=%d" % [areas.size(), total, failures])
	await finish()


func _tour(area: String, kinds: Array) -> int:
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in _flags:
		GameState.set_flag(flag, true, false)
	level = Level.new()
	level.configure(load("res://data/levels/%s.tres" % area) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	level._next_story_trigger = level._layout.story_triggers.size()
	await clear_enemies()
	snap_camera()
	await wait(TITLE_CARD_TIME)
	while UiLayers.presentation_busy(get_tree()):
		await get_tree().process_frame
	var targets := _targets(kinds)
	var camera := level.camera
	camera.set_physics_process(false)
	camera.position_smoothing_enabled = false
	camera.offset = Vector2.ZERO
	var base_zoom := camera.zoom
	var shots := 0
	for target: Dictionary in targets:
		var node: Node2D = target["node"]
		var center: Vector2 = target["center"]
		if node is WeaponGrantStation:
			# 拍架上有槍的樣子：先讓劇情旗標成立。
			var station := node as WeaponGrantStation
			if station.grant.requires_flag != &"":
				GameState.set_flag(station.grant.requires_flag, true, false)
			station._apply_state(false)
		# 主角站在物件左邊、同一層地面（物件原點多半在底邊中點）。
		player.global_position = Vector2(center.x - target["half_width"] - 26.0, node.global_position.y - 2.0)
		player.velocity = Vector2.ZERO
		player.visible = true
		var name := "%s-%s-%d" % [area, target["kind"], int(node.global_position.x / 16.0)]
		print("FIXTURE %s %s at %s (%s)" % [name, target["kind"], node.global_position, target["label"]])
		camera.zoom = base_zoom
		camera.global_position = center
		camera.reset_smoothing()
		await settle(8)
		capture(name + "-game")
		level.hud.visible = false
		var limits := [camera.limit_left, camera.limit_top, camera.limit_right, camera.limit_bottom]
		camera.limit_left = -100000
		camera.limit_top = -100000
		camera.limit_right = 100000
		camera.limit_bottom = 100000
		camera.zoom = base_zoom * ZOOM
		camera.global_position = center
		camera.reset_smoothing()
		await settle(8)
		capture(name + "-zoom")
		if _sequence and node is Breakable:
			await _damage_sequence(node as Breakable, name)
		elif _sequence and (node is Portal or node is Gate):
			await _open_sequence(node, name)
		elif node is Throwable:
			await _held(node as Throwable, name, camera)
		camera.limit_left = limits[0]
		camera.limit_top = limits[1]
		camera.limit_right = limits[2]
		camera.limit_bottom = limits[3]
		level.hud.visible = true
		shots += 1
	level.queue_free()
	await settle(4)
	return shots


## 這一關裡要拍的東西：[{node, kind, center, half_width, label}]，每種最多 PER_KIND 件。
func _targets(kinds: Array) -> Array:
	var found: Array = []
	var count := {}
	for node in level.find_children("*", "", true, false):
		var entry := _describe(node)
		if entry.is_empty() or (not kinds.is_empty() and not kinds.has(entry["kind"]) and not _props.has(entry["kind"])):
			continue
		var kind: String = entry["kind"]
		if int(count.get(kind, 0)) >= PER_KIND:
			continue
		count[kind] = int(count.get(kind, 0)) + 1
		entry["node"] = node
		found.append(entry)
	return found


func _describe(node: Node) -> Dictionary:
	if node is Breakable and (node as Breakable).data != null:
		var b := node as Breakable
		# 高的牆（接天花板）把鏡頭對在人的高度：補過的那一塊與裂縫在那裡。
		return {"kind": "breakable", "center": b.global_position + Vector2(0, -minf(b.size_px.y, 72.0) * 0.55), "half_width": b.size_px.x * 0.5, "label": String(b.data.id)}
	if node is Gate and (node as Gate).data != null and node.visible:
		var g := node as Gate
		return {"kind": "latch" if g.data.is_latch_door() else "gate", "center": g.global_position + Vector2(0, -g._size.y * 0.5), "half_width": g._size.x * 0.5, "label": String(g.data.id)}
	if node is Portal and (node as Portal).data != null and (node as Portal).data.style == "door":
		var p := node as Portal
		return {"kind": "door", "center": p.global_position + Vector2(0, -p.data.height * 0.5), "half_width": p.data.width * 0.5, "label": String(p.data.id) if "id" in p.data else ""}
	if node is PropNode and (node as PropNode).data != null and _props.has(String((node as PropNode).data.id)):
		var prop := node as PropNode
		return {"kind": String(prop.data.id), "center": prop.global_position + Vector2(0, -16), "half_width": prop.data.size.x * 0.5, "label": prop.data.display_name}
	if node is Throwable and (node as Throwable).data != null:
		var t := node as Throwable
		return {"kind": String(t.data.id), "center": t.global_position + Vector2(0, -16), "half_width": t.data.size.x * 0.5, "label": t.data.display_name}
	if node is WeaponGrantStation:
		return {"kind": "grant", "center": (node as Node2D).global_position + Vector2(0, -30), "half_width": 22.0, "label": String((node as WeaponGrantStation).grant.id)}
	if node is LiveCable:
		return {"kind": "cable", "center": (node as Node2D).global_position + Vector2(0, -24), "half_width": 16.0, "label": ""}
	if node is SteamValve:
		return {"kind": "valve", "center": (node as Node2D).global_position + Vector2(0, -24), "half_width": 12.0, "label": ""}
	if node is SuspendedLoad:
		return {"kind": "suspended", "center": (node as Node2D).global_position + Vector2(0, 24), "half_width": 16.0, "label": ""}
	if node is Lamp and (node as Lamp).shootable:
		return {"kind": "lamp", "center": (node as Node2D).global_position + Vector2(0, 30), "half_width": 10.0, "label": ""}
	return {}


## 放大連拍一件可破壞物的損壞過程（真的造成傷害，走正式的受傷與破壞流程）。
func _damage_sequence(target: Breakable, name: String) -> void:
	var max_health := target.data.max_health
	_hit(target, 1)
	await settle(3)
	capture(name + "-seq1-first-hit")
	await wait(1.6)
	capture(name + "-seq2-damaged")
	_hit(target, maxi(0, target.health.current - int(floor(max_health * 0.5))))
	await wait(1.6)
	capture(name + "-seq3-failing")
	_hit(target, target.health.current)
	for frames in [3, 8, 16]:
		await settle(frames)
		capture("%s-seq4-break-%02d" % [name, frames])
	await wait(2.5)
	capture(name + "-seq5-remains")


func _hit(target: Breakable, amount: int) -> void:
	if amount <= 0:
		return
	var info := DamageInfo.create(amount, Combat.Team.PLAYER, &"fixtures_tour")
	target.hit_by_projectile(info)


## 主角撿起來拿在手上的樣子（放大）。
func _held(item: Throwable, name: String, camera: Camera2D) -> void:
	player.global_position = Vector2(item.global_position.x - 8.0, item.global_position.y - 2.0)
	await wait(0.3)
	player.carry.pick(item)
	await wait(item.data.lift_time + 0.5)
	camera.global_position = player.global_position + Vector2(0, -42)
	camera.reset_smoothing()
	await settle(4)
	capture(name + "-held")
	if player.carry.is_holding():
		player.carry.put_down()
	else:
		failures += 1
		push_error("[FixturesTour] %s 拿不起來" % name)


## 放大連拍門打開的過程（用給別的系統的介面：Portal.open_door、Gate.open）。截圖本身會卡住畫面，所以每張之間用實際時間等，
## 時間軸是「截圖前等的秒數」累加，不是開門後的絕對時間。
func _open_sequence(node: Node, name: String) -> void:
	if node is Portal:
		(node as Portal).open_door()
	else:
		(node as Gate).open()
	var waited := 0.0
	for step in [0.05, 0.08, 0.08, 0.1, 0.5]:
		await wait(step)
		waited += step
		capture("%s-open-%03d" % [name, int(waited * 1000.0)])
