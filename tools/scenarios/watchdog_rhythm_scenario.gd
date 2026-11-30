class_name WatchdogRhythmScenario
extends ScenarioBase
## 看門狗的節奏、轉換與環境（NE-483）：正式第一章碼頭倉庫，每一招拍預兆、出手、收招三格以上，兩次階段轉換各拍四格，
## 吊掛貨箱砸中與第三階段衝撞撞上落地的貨箱各拍一串。招式由狀態機觸發，動作、判定、特效都是正式程式；
## 只有「玩家站哪裡」與「頭目血量」由情境安排（傷害走真的受擊框）；玩家站在看懂預兆的人會站的地方（鍊子線外、離開紅圈與陰影、站上落地的貨箱）。
## 貨箱用一發真的子彈射斷。鏡頭倍率是遊戲的，只把畫面中心放在玩家與看門狗中間，兩個都入鏡。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=/絕對路徑 --scenario=watchdog_rhythm

const LEVEL := "res://data/levels/ch1_warehouse.tres"
const PISTOL := "res://data/projectiles/pistol_shot.tres"
## 拍攝時的遊戲速度（慢下來才拍得到預兆與出手的中間）。
const SLOW := 0.25

var _dog: PatternBoss
var _crate: SuspendedLoad


func run() -> void:
	seed(483)  # 固定種子：每次重拍同一場（NE-484 逐格查過曝）
	Enemy.activation_culling_enabled = false
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(9999, 0.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is PatternBoss:
			_dog = node
		else:
			node.queue_free()
	for node in get_tree().get_nodes_in_group(SuspendedLoad.GROUP):
		var load_node := node as SuspendedLoad
		if _dog != null and absf(load_node.global_position.x - _dog.anchor().x) < 120.0:
			_crate = load_node
	if _dog == null or _crate == null:
		push_error("[WatchdogRhythm] 倉庫裡找不到看門狗或地盤裡的吊掛貨箱")
		failures += 1
		await finish()
		return
	var left := _dog.anchor().x - _dog.pattern.leash_length
	var right := _dog.anchor().x + _dog.pattern.leash_length
	_stand(left - 30.0)
	await wait(TITLE_CARD_TIME)
	_dog.call(&"_wake")
	await _until(&"idle", 4.0)
	await _game(0.6)
	Engine.time_scale = SLOW
	await _shot("NE-483-p1-overview")

	# 撲咬：預兆（地上紅線到鍊子盡頭）→ 撲出去 → 被扯回、背部發橙光。
	await _strike(&"lunge", left - 14.0, "NE-483-lunge", [0.55, -1.0])
	await _until(&"yanked", 3.0)
	await _game(0.05)
	await _shot("NE-483-lunge-3-yanked")
	# 吊掛貨箱：牠被扯回時正好在貨箱底下。
	# 玩家站上鍊子線外的貨櫃頂（三格高），從高處射斷吊鏈，子彈從牠頭上越過。
	_stand(left - 40.0, true, -48.0)
	await _game(0.08)
	_shoot_at(_crate.cargo_center() + Vector2(0, -12))
	await _game(0.12)
	await _shot("NE-483-crate-1-falling")
	await _until_landed(2.0)
	await _game(0.08)
	await _shot("NE-483-crate-2-hit")
	await _game(0.6)
	await _shot("NE-483-crate-3-down")
	await _until(&"idle", 6.0)

	# 點射：瞄準線跟著玩家 → 鎖定變亮 → 三發沿鎖定的線。
	await _strike(&"burst", right + 40.0, "NE-483-burst", [0.3, 0.92])
	await _until(&"act", 2.0)
	await _game(0.2)
	await _shot("NE-483-burst-3-fire")
	await _until(&"idle", 4.0)
	# 吠叫：頭部感測器打開 → 左右震波。
	await _strike(&"bark", _dog.global_position.x + 40.0, "NE-483-bark", [0.5, -1.0])
	await _game(0.2)
	await _shot("NE-483-bark-3-waves")
	await _until(&"idle", 4.0)

	# 第一次轉換（60%）：砲塔在這一刻炸掉、停 1.6 秒、提示新招。
	_stand(right + 50.0)
	await _until(&"idle", 4.0)
	_dog.hurtbox.receive(_damage(int(_dog.health.max_health * 0.42)))
	await _shift_strip("NE-483-shift2", [0.05, 0.35, 0.9, 1.5])
	await _until(&"idle", 4.0)
	await _game(0.4)
	await _shot("NE-483-p2-overview")
	# 第二階段的連段：飛彈紅圈 → 玩家走出紅圈 → 落下 → 接撲咬。
	await _strike(&"siege", right - 20.0, "NE-483-siege", [0.5])
	_stand(right + 44.0, false)
	await _until(&"act", 2.0)
	await _game(0.03)
	await _shot("NE-483-siege-2-act")
	await _until(&"recover", 2.0)
	await _game(0.05)
	await _shot("NE-483-siege-3-blast")
	await _until(&"windup", 2.0)
	await _game(0.3)
	await _shot("NE-483-siege-4-lunge")
	await _until(&"idle", 5.0)

	# 第二次轉換（30%）：鍊子拉直 → 繃斷 → 項圈上垂著一截斷鍊。
	_stand(left - 26.0)
	await _until(&"idle", 4.0)
	_dog.hurtbox.receive(_damage(_dog.health.current - int(_dog.health.max_health * 0.27)))
	await _shift_strip("NE-483-shift3", [0.2, 0.5, 1.0, 1.7])
	await _until(&"idle", 4.0)
	await _game(0.3)
	await _shot("NE-483-p3-overview")
	# 衝撞：路徑一路畫到落地的貨箱（黃樁）→ 衝過去 → 撞上暈倒。
	_dog.global_position.x = _dog.anchor().x + 24.0
	await _strike(&"rampage", _crate.global_position.x, "NE-483-rampage", [0.6, -1.0], -_crate.size_px.y)
	await _until(&"yanked", 3.0)
	await _game(0.05)
	await _shot("NE-483-rampage-3-crash")
	await _game(0.7)
	await _shot("NE-483-rampage-4-dazed")
	await _until(&"idle", 6.0)
	# 跳壓：落點陰影 → 空中 → 落地震波。
	await _strike(&"pounce", right + 30.0, "NE-483-pounce", [0.6])
	_stand(right + 130.0, false)
	await _until(&"act", 2.0)
	await _game(0.08)
	await _shot("NE-483-pounce-2-act")
	await _game(0.25)
	await _shot("NE-483-pounce-3-air")
	await _until(&"yanked", 3.0)
	await _game(0.05)
	await _shot("NE-483-pounce-4-land")
	await _until(&"idle", 4.0)
	# 身體撞上玩家（NE-484 查白色過曝）：玩家站在衝撞路徑上不閃，從出手起逐格拍 14 格並量亮度。
	_dog.global_position.x = right - 10.0
	_stand(right - 96.0)
	await settle(2)
	_dog.set("_move_id", &"rampage")
	_dog.fsm.transition(&"windup")
	await _until(&"act", 3.0)
	for i in 14:
		await get_tree().physics_frame
		await _shot("NE-484-contact-%02d" % i, true)
	await _until(&"idle", 6.0)
	# 夾在牠與牆之間（NE-483 第一次拍到大塊白色的情形）：玩家站在隔牆前 30 像素，看門狗從西邊衝撞撞牆。
	var wall := _bulkhead_x()
	_dog.global_position.x = wall - 170.0
	_stand(wall - 30.0)
	await settle(2)
	_dog.set("_move_id", &"rampage")
	_dog.fsm.transition(&"windup")
	await _until(&"act", 3.0)
	for i in 30:
		for k in 2:
			await get_tree().physics_frame
		await _shot("NE-484-pinned-%02d" % i, true)
	Engine.time_scale = 1.0
	await finish()


## 安排玩家位置、叫出指定招式：拍預兆的兩個時間點（預兆進度 0～1；負數＝出手開始後 0.08 秒）。
func _strike(id: StringName, player_x: float, prefix: String, moments: Array, lift := 0.0) -> void:
	_stand(player_x, true, lift)
	await settle(2)
	_dog.set("_move_id", id)
	_dog.fsm.transition(&"windup")
	var seconds := _dog.telegraph_seconds(id)
	var index := 1
	for moment: float in moments:
		if moment >= 0.0:
			while _dog.fsm.is_in(&"windup") and _dog.fsm.time_in_state < seconds * moment:
				await get_tree().physics_frame
		else:
			await _until(&"act", 2.0)
			await _game(0.08)
		await _shot("%s-%d-%s" % [prefix, index, "windup" if moment >= 0.0 else "act"])
		index += 1


## 階段轉換的連續畫面（轉換開始後的秒數）。
func _shift_strip(prefix: String, moments: Array) -> void:
	await _until(&"phase_shift", 2.0)
	var index := 1
	for moment: float in moments:
		while _dog.fsm.is_in(&"phase_shift") and _dog.fsm.time_in_state < moment:
			await get_tree().physics_frame
		await _shot("%s-%d" % [prefix, index])
		index += 1


## 玩家站到 x（lift：站在多高的東西上，負的往上）；snap＝鏡頭立刻到位（拍攝途中移動玩家時不跳）。
## 看門狗右邊關著的隔牆（往東找第一面牆）。
func _bulkhead_x() -> float:
	var ray := PhysicsRayQueryParameters2D.create(Vector2(_dog.anchor().x, _dog.anchor().y - 24.0), Vector2(_dog.anchor().x + 600.0, _dog.anchor().y - 24.0), Layers.WORLD)
	var hit := _dog.get_world_2d().direct_space_state.intersect_ray(ray)
	return (hit["position"] as Vector2).x if not hit.is_empty() else _dog.anchor().x + 240.0


func _stand(x: float, snap := true, lift := 0.0) -> void:
	player.global_position = Vector2(x, _dog.anchor().y + lift)
	player.velocity = Vector2.ZERO
	player.facing = 1 if _dog.global_position.x >= x else -1
	if snap:
		_frame()


## 鏡頭中心放在玩家與看門狗中間（遊戲倍率不變）。
func _frame() -> void:
	var camera := get_viewport().get_camera_2d() as LevelCamera
	if camera == null:
		return
	var point := Vector2((player.global_position.x + _dog.global_position.x) * 0.5, _dog.anchor().y - 56.0)
	camera.release_presentation_focus(self)
	camera.acquire_presentation_focus(self, point)
	camera.global_position = point


func _shot(file_name: String, keep_frame := false) -> void:
	if not keep_frame:
		_frame()
		await settle(2)
	else:
		await RenderingServer.frame_post_draw
	capture(file_name)
	_measure(file_name)


## 亮度量測（NE-484）：看門狗（與玩家）外觀範圍內，線性 HDR 值三個色版都 > 0.92（全白）與任一色版 > 0.92（洗白）的像素比例。
## 每張印一行 JSON：{"shot", "white", "washed", "pixels"}。
func _measure(file_name: String) -> void:
	var raw := get_viewport().get_texture().get_image()
	var to_screen := get_viewport().get_final_transform() * get_viewport().get_canvas_transform()
	var region := to_screen * _dog.prompt_obstacle_rect()
	if file_name.contains("contact"):
		region = region.merge(to_screen * player.prompt_obstacle_rect())
	region = region.intersection(Rect2(Vector2.ZERO, Vector2(raw.get_width(), raw.get_height())))
	var white := 0
	var washed := 0
	var total := 0
	for y in range(int(region.position.y), int(region.end.y), 2):
		for x in range(int(region.position.x), int(region.end.x), 2):
			var c := raw.get_pixel(x, y)
			total += 1
			if minf(c.r, minf(c.g, c.b)) > 0.92:
				white += 1
			if maxf(c.r, maxf(c.g, c.b)) > 0.92:
				washed += 1
	print("METRIC %s" % JSON.stringify({"shot": file_name, "white": snappedf(float(white) / maxi(1, total), 0.0001), "washed": snappedf(float(washed) / maxi(1, total), 0.0001), "pixels": total}))


## 從玩家胸口朝目標射一發真的手槍子彈。
func _shoot_at(target: Vector2) -> void:
	var origin := player.global_position + Vector2(0, -22)
	ProjectilePool.spawn(load(PISTOL) as ProjectileSpec, origin, (target - origin).normalized(), Combat.Team.PLAYER)


func _damage(amount: int) -> DamageInfo:
	var info := DamageInfo.create(maxi(1, amount), Combat.Team.PLAYER, &"scenario")
	info.bypass_guard = true
	info.ignore_invulnerability = true
	return info


## 等遊戲時間經過 seconds 秒（受 time_scale 影響）。
func _game(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await get_tree().physics_frame
		left -= get_physics_process_delta_time()


func _until(state: StringName, seconds: float) -> void:
	var left := seconds
	while not _dog.fsm.is_in(state) and left > 0.0:
		await get_tree().physics_frame
		left -= get_physics_process_delta_time()


func _until_landed(seconds: float) -> void:
	var left := seconds
	while (_crate.is_hanging() or _crate.drop_height() > 0.0) and left > 0.0:
		await get_tree().physics_frame
		left -= get_physics_process_delta_time()
