extends Node
## 畫面成本拆解（NE-581）：在正式關卡的固定位置量 GPU 時間、每影格間隔、繪製次數與顯示記憶體，再把每一類效果關掉、打開緊接著交替量，
## 相減就是那一類的成本。交替量是為了讓別的程式同時在跑時，開與關受到一樣的影響。
## 用法（原生 Forward+，用 tools/comfyui/gpu_lock.py 包住）：
##   godot --path . --resolution 1920x1080 res://tools/render_cost_probe.tscn -- --out=<絕對資料夾> --tag=<名稱>
##     [--scan=ch1_street,ch2_market --step=40]            每隔幾欄量一次，找最重的位置（不拆解）
##     [--spots=ch1_street:120:0,ch4_factory_relay:40:10]  關卡:欄:敵人數（敵人站著、主角連續開火、每秒一次爆炸）
##     [--boom=0.15]  每隔幾秒一次爆炸（預設 1）   [--kills]  每次爆炸打倒最近的一個，再補滿   [--telegraph]  每個敵人同時畫瞄準、落點與地面預警
##     [--quality=high,medium,low] [--only=glow,post] [--pairs=8] [--capture] [--no-breakdown]
##     [--check]  不拆解，逐檔和 data/release/render_budget.json 的顯示卡上限比；超過就以非 0 結束
## 輸出 <tag>-render-cost.json，並逐項印一行。GPU 時間是這台機器的實測；換算到低階顯示卡只能是推估。

const TIERS := {"low": LightQuality.Tier.LOW, "medium": LightQuality.Tier.MEDIUM, "high": LightQuality.Tier.HIGH}
## 類別 → 節點腳本的 class_name。關掉＝不畫也不更新。
const KINDS := {
	"background": ["LevelBackground"], "back_wall": ["BackWall"], "facade_haze": ["FacadeHaze"], "terrain": ["Terrain"], "props": ["PropNode"],
	"light_shafts": ["LightShaft"], "key_light": ["KeyLight"], "fog": ["FogLayer"], "rain": ["RainLayer"], "wet_ground": ["WetGround"],
	"window_rain": ["WindowRain"], "near_foreground": ["NearForeground"], "foreground": ["ForegroundLayer"], "ground_section": ["GroundSection"],
	"contact_shadows": ["ContactShadow", "PropGrounding"], "characters": ["Player", "Enemy", "NpcActor", "Npc"], "hud": ["Hud"],
	"gunfire": ["SpriteField", "ParticleField", "ArcField", "Projectile"], "telegraphs": ["TelegraphFx"],
}
const SPECIAL: Array[String] = ["glow", "post", "lights", "light_shadows", "normal_maps", "wall_shadows"]
## 切換之後先丟掉幾格（GPU 時間晚兩三格才回報）、每一段量幾格。
const SKIP := 6
const WINDOW := 18
const CAPTURE := preload("res://tools/viewport_capture.gd")
const GRUNT := "res://data/enemies/grunt.tres"
const RIFLE := "res://data/weapons/rifle.tres"

var _out := ""
var _tag := "probe"
var _scan: PackedStringArray = []
var _spots: PackedStringArray = []
var _tiers: PackedStringArray = ["high"]
var _only: PackedStringArray = []
var _pairs := 8
var _step := 40
var _capture := false
var _breakdown := true
var _check := false
var _level: Level
var _firing := false
var _shot := 0.0
var _boom := 0.0
var _boom_every := 1.0
var _telegraph := false
var _kills := false
var _warnings: Array[TelegraphFx] = []
## 牆影的輪廓圖重畫一次的顯示卡時間（上一段的中位數）。
var _silhouette_ms := 0.0
var _enemies := 0
var _spawned := 0
var _hidden: Array[CanvasItem] = []
var _shadowed: Array[PointLight2D] = []


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--out": _out = value.replace("\\", "/")
			"--tag": _tag = value
			"--scan": _scan = value.split(",", false)
			"--spots": _spots = value.split(",", false)
			"--quality": _tiers = value.split(",", false)
			"--only": _only = value.split(",", false)
			"--pairs": _pairs = maxi(2, int(value))
			"--step": _step = maxi(4, int(value))
			"--capture": _capture = true
			"--boom": _boom_every = maxf(0.05, float(value))
			"--telegraph": _telegraph = true
			"--kills": _kills = true
			"--no-breakdown": _breakdown = false
			"--check":
				_check = true
				_breakdown = false
	if not _out.is_absolute_path() or DirAccess.make_dir_recursive_absolute(_out) != OK:
		push_error("[RenderCostProbe] --out 必須是可建立的絕對路徑：%s" % _out)
		get_tree().quit(2)
		return
	Settings.use_storage(_out.path_join("%s-settings.cfg" % _tag))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	add_child(LightKit.create_environment())
	_run.call_deferred()


func _run() -> void:
	Story.auto_skip = true
	seed(581)
	var results: Array[Dictionary] = []
	var report := {"tag": _tag, "adapter": RenderingServer.get_video_adapter_name(), "size": [get_window().size.x, get_window().size.y], "results": results}
	for tier in _tiers:
		Settings.set_light_quality(TIERS.get(tier, LightQuality.Tier.HIGH))
		for level_id in _scan:
			if not await _open(level_id):
				continue
			for column in range(6, _level._layout.width - 6, _step):
				var at := await _measure_spot(tier, level_id, column, 0, false)
				if not at.is_empty():
					results.append(at)
			await _close()
		for spot in _spots:
			var parts := spot.split(":")
			if parts.size() < 2 or not await _open(parts[0]):
				continue
			var at := await _measure_spot(tier, parts[0], int(parts[1]), int(parts[2]) if parts.size() > 2 else 0, _breakdown)
			if not at.is_empty():
				results.append(at)
			await _close()
	var file := FileAccess.open(_out.path_join("%s-render-cost.json" % _tag), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  "))
		file.close()
	get_tree().quit(1 if _check and _over_budget(results) else 0)


func _over_budget(results: Array[Dictionary]) -> bool:
	var failed := results.is_empty()
	for at in results:
		for problem in RenderLoad.over_budget(at, RenderLoad.tier_budget(TIERS.get(at["quality"], LightQuality.Tier.HIGH), "gpu")):
			failed = true
			print("OVER %s %s@%d %s" % [at["quality"], at["level"], at["column"], problem])
	print("RENDER_BUDGET %s" % ("over" if failed else "ok"))
	return failed


func _open(level_id: String) -> bool:
	var path := "res://data/levels/%s.tres" % level_id
	if not ResourceLoader.exists(path):
		push_error("[RenderCostProbe] 找不到關卡：%s" % path)
		return false
	GameState.start_new_run(GameState.difficulties[1])
	for id: String in Story.scene_ids():
		Story._seen[StringName(id)] = true
	_level = Level.new()
	_level.configure(load(path) as LevelData)
	add_child(_level)
	for i in 10:
		await get_tree().process_frame
	_level.player.health.setup(99999, 0.0)
	_level.player.health.grant_invulnerability(100000.0)
	_level._next_story_trigger = _level._layout.story_triggers.size()
	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	for overlay in get_tree().get_nodes_in_group(UiLayers.PRESENTATION_GROUP):
		overlay.queue_free()
	return true


func _close() -> void:
	_firing = false
	_warnings.clear()
	_level.queue_free()
	_level = null
	for i in 6:
		await get_tree().process_frame


func _measure_spot(tier: String, level_id: String, column: int, enemies: int, breakdown: bool) -> Dictionary:
	var layout := _level._layout
	var floor_y := layout.floor_below(column, 5)
	if not is_finite(floor_y) or floor_y <= 0.0:
		return {}
	_level.player.global_position = Vector2(column * layout.tile_size + 8.0, floor_y - 2.0)
	_level.player.velocity = Vector2.ZERO
	_level.camera.snap_to_target()
	_enemies = enemies
	_spawned = 0
	_firing = enemies > 0
	_fill_enemies()
	_level._light_budget.refresh()
	var until := Time.get_ticks_msec() + (1500 if breakdown or enemies > 0 else 350)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
	var base := await _sample(60)
	var costs := {}
	print("  SILHOUETTE GPU %.3f ms" % _silhouette_ms)
	var result := {"silhouette_gpu_ms": _silhouette_ms, "quality": tier, "level": level_id, "column": column, "enemies": enemies,
			"gpu_ms": base.x, "frame_ms": base.y, "render_cpu_ms": base.z,
			"draw_calls": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)),
			"video_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
			"load": RenderLoad.measure(_level), "lights": _level._light_budget.active_lights, "shadow_lights": _level._light_budget.active_shadow_lights, "costs": costs}
	print("SPOT %s %s@%d enemies %d | GPU %.3f ms frame %.2f ms render-cpu %.2f ms draws %d video %.0f MB lights %d/%d" % [tier, level_id, column, enemies,
			base.x, base.y, base.z, result["draw_calls"], result["video_mb"], result["lights"], result["shadow_lights"]])
	if _capture:
		CAPTURE.image(get_viewport()).save_png(_out.path_join("%s-%s-%s-%d.png" % [_tag, tier, level_id, column]))
	if not breakdown:
		return result
	_level._light_budget.set_process(false)  # 量的時候啟用哪些燈、哪些有陰影不要變
	for kind: String in SPECIAL + (KINDS.keys() as Array):
		if not _only.is_empty() and not _only.has(kind):
			continue
		var gpu := PackedFloat32Array()
		var frame := PackedFloat32Array()
		var cpu := PackedFloat32Array()
		for pair in _pairs:
			var on := await _sample(WINDOW)
			_toggle(kind, false)
			var off := await _sample(WINDOW)
			_toggle(kind, true)
			gpu.append(on.x - off.x)
			frame.append(on.y - off.y)
			cpu.append(on.z - off.z)
		costs[kind] = {"gpu_ms": _median(gpu), "frame_ms": _median(frame), "render_cpu_ms": _median(cpu)}
		print("  COST %-16s GPU %+.3f ms  render-cpu %+.3f ms  frame %+.2f ms" % [kind, _median(gpu), _median(cpu), _median(frame)])
	_level._light_budget.set_process(true)
	return result


## 丟掉前幾格後量 count 格，回傳中位數（GPU 毫秒、每影格間隔、繪製指令的 CPU 毫秒）。
func _sample(count: int) -> Vector3:
	for i in SKIP:
		await get_tree().process_frame
	var viewports: Array[RID] = [get_viewport().get_viewport_rid()]
	var drawn_silhouette := RID()
	for node: Node in _level.find_children("*", "SubViewport", true, false):
		# 停用的牆影還留著上一次的時間，不能再算一次。
		if node.get_parent() is WallShadows and (node.get_parent() as WallShadows).suspended:
			continue
		RenderingServer.viewport_set_measure_render_time((node as SubViewport).get_viewport_rid(), true)
		viewports.append((node as SubViewport).get_viewport_rid())
		if node.get_parent() is WallShadows:
			drawn_silhouette = (node as SubViewport).get_viewport_rid()
	var gpu := PackedFloat32Array()
	var frame := PackedFloat32Array()
	var cpu := PackedFloat32Array()
	var silhouette := PackedFloat32Array()
	var last := Time.get_ticks_usec()
	for i in count:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frame.append((now - last) / 1000.0)
		last = now
		var gpu_total := 0.0
		var cpu_total := RenderingServer.get_frame_setup_time_cpu()
		for rid in viewports:
			gpu_total += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			cpu_total += RenderingServer.viewport_get_measured_render_time_cpu(rid)
		silhouette.append(RenderingServer.viewport_get_measured_render_time_gpu(drawn_silhouette) if drawn_silhouette.is_valid() else 0.0)
		gpu.append(gpu_total)
		cpu.append(cpu_total)
	_silhouette_ms = _median(silhouette)
	return Vector3(_median(gpu), _median(frame), _median(cpu))


static func _median(values: PackedFloat32Array) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return snappedf(sorted[sorted.size() / 2], 0.001)


func _toggle(kind: String, on: bool) -> void:
	match kind:
		"glow":
			LightKit.environment().glow_enabled = on
		"post":
			_level._post.visible = on
		"lights":
			# 不照任何東西：著色與疊加的成本都省掉，燈本身的狀態不變。
			for light: Node in _level.find_children("*", "PointLight2D", true, false):
				(light as PointLight2D).range_item_cull_mask = 1 if on else 0
		"light_shadows":
			if on:
				for light in _shadowed:
					light.shadow_enabled = true
				_shadowed.clear()
				return
			for light: Node in _level.find_children("*", "PointLight2D", true, false):
				if (light as PointLight2D).shadow_enabled:
					_shadowed.append(light as PointLight2D)
					(light as PointLight2D).shadow_enabled = false
		"normal_maps":
			LitTextures.set_enabled(on and LightQuality.normal_maps())
			_level._lighting._rim_light.visible = on
		"wall_shadows":
			for node: Node in _level.find_children("WallShadows", "", true, false):
				node.set("suspended", not on)
		_:
			_toggle_class(KINDS[kind], on)


## 直接關掉繪圖端的顯示：有些節點每影格會自己改 visible，改節點屬性會被蓋回去。
func _toggle_class(names: Array, on: bool) -> void:
	if on:
		for item in _hidden:
			if is_instance_valid(item):
				RenderingServer.canvas_item_set_visible(item.get_canvas_item(), item.visible)
				item.process_mode = Node.PROCESS_MODE_INHERIT
		_hidden.clear()
		return
	var stack: Array[Node] = [_level]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		var script: Script = node.get_script()
		var matched := false
		while script != null and not matched:
			matched = names.has(String(script.get_global_name()))
			script = script.get_base_script()
		if matched and node is CanvasLayer:
			for child in node.get_children():
				if child is CanvasItem:
					_hide(child as CanvasItem)
		elif matched and node is CanvasItem:
			_hide(node as CanvasItem)
		else:
			stack.append_array(node.get_children())


func _hide(item: CanvasItem) -> void:
	RenderingServer.canvas_item_set_visible(item.get_canvas_item(), false)
	item.process_mode = Node.PROCESS_MODE_DISABLED
	_hidden.append(item)


func _process(delta: float) -> void:
	if not _firing or _level == null or not is_instance_valid(_level.player):
		return
	_shot -= delta
	if _shot <= 0.0:
		_shot = 0.12
		WeaponSystem.fire(load(RIFLE) as WeaponData, _level.player.global_position + Vector2(12.0 * _side(), -34.0),
				Vector2(_side(), 0.0).rotated(randf_range(-0.05, 0.05)), Combat.Team.PLAYER)
	_boom -= delta
	if _boom <= 0.0:
		_boom = _boom_every
		Fx.explosion(_level.player.global_position + Vector2(130.0 * _side(), -10.0), 48.0, 0, Combat.Team.PLAYER, &"render_cost_probe")
		if _kills:
			for enemy: Enemy in get_tree().get_nodes_in_group(&"enemies"):
				if not enemy.is_dying():
					enemy.health.kill(DamageInfo.create(enemy.health.current, Combat.Team.PLAYER, &"render_cost_probe"))
					break
		_fill_enemies()


## 鏡頭看的那一側（1 右、-1 左）：戰鬥要擺在畫面裡，擺到畫面外量到的是 0。
func _side() -> float:
	return -1.0 if _level.camera.get_screen_center_position().x < _level.player.global_position.x else 1.0


## 補到指定的敵人數；敵人站著不動，負載才固定。
func _fill_enemies() -> void:
	var standing := get_tree().get_nodes_in_group(&"enemies").filter(func(enemy: Enemy) -> bool: return not enemy.is_dying()).size()
	for count in range(standing, _enemies):
		var i := _spawned % _enemies  # 打倒的順序和擺的順序一樣，補上的就站在空出來的位置
		_spawned += 1
		var enemy := _level._create_enemy(load(GRUNT) as EnemyData) as Enemy
		enemy.data = enemy.data.duplicate()
		enemy.data.detect_range = 0.0
		enemy.data.attack_range = 0.0
		enemy.data.move_speed = 0.0
		enemy.position = _level.player.global_position + Vector2((50.0 + i * 24.0) * _side(), -2.0)
		_level._entities.add_child(enemy)
		enemy.health.setup(5000, 0.0)
		if _telegraph:
			_warnings.append(TelegraphFx.attach(enemy))


## 每個敵人同時有瞄準、紅點、槍口聚光、眼部反光、地面預警與電弧：比遊戲裡任何一個畫面都重。
func _physics_process(_delta: float) -> void:
	for fx in _warnings:
		if not is_instance_valid(fx) or not fx.can_process():
			continue
		var at := (fx.get_parent() as Node2D).global_position
		var target := _level.player.global_position + Vector2(0.0, -26.0)
		fx.beam(at + Vector2(-14.0 * _side(), -34.0), target, 0.8)
		fx.spot(target, Vector2.ZERO, 0.8)
		fx.glint(at + Vector2(0.0, -46.0), 0.8)
		fx.ground(at + Vector2(-32.0, 0.0), at + Vector2(32.0, 0.0), 0.8)
		fx.arc(at + Vector2(-24.0, -4.0), at + Vector2(24.0, -4.0), 0.8)
