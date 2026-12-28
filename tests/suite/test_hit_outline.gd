class_name HitOutlineSuite
extends EnemySuiteBase
## 受擊範圍貼合外型（NE-599）：每種敵人在幾個姿勢下，畫面和判定差多少；子彈擦身而過、打到腿、一格飛很遠、
## 爆炸、丟東西與碰撞傷害，都要真的碰到身體才算。

const Checks := preload("res://tests/helpers/hit_outline_checks.gd")
const Builder := preload("res://tools/art/build_hit_shapes.gd")
const MAX_OUTSIDE := 0.03  ## 離身體 1.5 像素以上還打得中的面積，占身體的比例
const MAX_INSIDE := 0.05  ## 身體上打不中的面積
const BATCH := 12


func run() -> void:
	_test_heights()
	_test_fighters_reach_her()
	_test_shapes_are_fresh()
	await _test_every_enemy()
	await _test_near_misses()
	await _test_fast_shot()
	await _test_blast_and_contact()


## 換過零件圖卻忘了重跑產生工具時，判定還停在舊圖上：逐片重算一次比對。
func _test_shapes_are_fresh() -> void:
	var saved := RigLibrary.load_json(BodyOutline.SHAPES)
	var wanted := Builder.textures()
	var stale := PackedStringArray()
	for path: String in wanted:
		var entry: Dictionary = saved.get(path.trim_prefix("res://"), {})
		if entry.get("shapes") != JSON.parse_string(JSON.stringify(Builder._shapes(path, wanted[path]))):
			stale.append(path)
	check(wanted.size() > 100 and stale.is_empty(), "the hit shapes match the current art (run tools/art/build_hit_shapes.tscn): %s" % ", ".join(stale))


func _test_every_enemy() -> void:
	await open_level(3.0)
	level.player.process_mode = Node.PROCESS_MODE_DISABLED
	var ids: Array[String] = []
	for file in DirAccess.get_files_at("res://data/enemies"):
		ids.append(file.trim_suffix(".remap"))
	for from in range(0, ids.size(), BATCH):
		var batch: Array[Enemy] = []
		for i in range(from, mini(from + BATCH, ids.size())):
			batch.append(spawn("res://data/enemies/" + ids[i], 14.0 + (i - from) * 4.0))
		await physics_frames(20)
		_check_batch(batch, "standing")
		for enemy in batch:
			enemy.health.setup(9999, 0.0)
			enemy.hurtbox.receive(hit(3, true, enemy.global_position + Vector2(-60, -20)))
		await physics_frames(5)
		_check_batch(batch, "hit")
		await physics_frames(40)
		_check_batch(batch, "moving")
		for enemy in batch:
			enemy.set_physics_process(false)
			if enemy.rig != null:
				enemy._rig_input.velocity = Vector2.ZERO
				enemy._rig_input.crouching = true
				enemy._rig_input.aim_dir = Vector2(enemy.facing, -0.5).normalized()
				for frame in 30:
					enemy.rig.animate(1.0 / 60.0, enemy._rig_input)
		_check_batch(batch, "crouching and aiming up")
		for enemy in batch:
			enemy.queue_free()
		await physics_frames(2)
	await end_level(level)


func _check_batch(batch: Array[Enemy], pose: String) -> void:
	for enemy in batch:
		check(enemy.hurtbox.outline != null, "%s is hit by its outline, not by a box" % enemy.data.id)
		if enemy.hurtbox.outline == null:
			continue
		var now := Checks.measure(enemy)
		if now.is_empty():
			continue  # 埋在地下、還沒現身
		check(now["outside"] <= MAX_OUTSIDE and now["inside"] <= MAX_INSIDE,
				"%s %s: hits outside the body %.1f%%, misses on the body %.1f%% (after new art run tools/art/build_hit_shapes.tscn)" % [enemy.data.id, pose, now["outside"] * 100.0, now["inside"] * 100.0])


## 站著不動的敵人（骨架停在現在的姿勢）。
func _still(x_tile: float, path := GRUNT_PATH) -> Enemy:
	var enemy := spawn(path, x_tile)
	enemy.data = enemy.data.duplicate()
	enemy.data.detect_range = 0.0
	enemy.health.setup(9999, 0.0)
	await physics_frames(12)
	enemy.set_physics_process(false)
	await physics_frames(1)
	return enemy


## 穿過長方形但沒碰到身體的不算；往旁邊移到身體上就算。頭頂上面一點點飛過也不算。
func _test_near_misses() -> void:
	await open_level(3.0)
	level.player.process_mode = Node.PROCESS_MODE_DISABLED
	for path: String in ["res://data/enemies/slasher.tres"]:   # 彎著腰的刀手：頭的後上方空著一大塊；其他人幾乎填滿長方形
		var enemy := await _still(20.0, path)
		var line := Checks.near_miss(enemy)
		check(line[2] > 6.0, "%s: a shot can cross %.0f px of the old box without touching the body" % [enemy.data.id, line[2]])
		var before := enemy.health.current
		var way: Vector2 = line[1]
		shoot_from(line[0] - way * 80.0, way)
		await physics_frames(14)
		check(enemy.health.current == before, "%s: that shot does not hurt (%d -> %d)" % [enemy.data.id, before, enemy.health.current])
		var on_body := enemy.hurtbox.closest_point(line[0])
		shoot_from(on_body + (on_body - line[0]).normalized() * 2.0 - way * 80.0, way)
		await physics_frames(14)
		check(enemy.health.current < before, "%s: moved over onto the body, the same shot hurts" % enemy.data.id)
		before = enemy.health.current
		shoot_from(Vector2(enemy.global_position.x - 90.0, enemy.hurtbox.outline.bounds().position.y - 1.0), Vector2.RIGHT)
		await physics_frames(18)
		check(enemy.health.current == before, "%s: a shot just above the head misses" % enemy.data.id)
		enemy.queue_free()
		await physics_frames(2)
	await end_level(level)


## 一格飛得比身體還遠的子彈也不會穿過去，火花在身體上。
func _test_fast_shot() -> void:
	await open_level(3.0)
	level.player.process_mode = Node.PROCESS_MODE_DISABLED
	var enemy := await _still(20.0)
	var spec := (load(RIFLE_SHOT_PATH) as ProjectileSpec).duplicate() as ProjectileSpec
	spec.speed = 9000.0
	var chest := enemy.rig.bone(&"chest").global_position
	var at: Array[Vector2] = []
	var note := func(where: Vector2, _killed: bool) -> void: at.append(where)
	EventBus.hit_confirmed.connect(note)
	ProjectilePool.spawn(spec, chest + Vector2(-90, 0), Vector2.RIGHT, Combat.Team.PLAYER)
	await physics_frames(4)
	EventBus.hit_confirmed.disconnect(note)
	check(enemy.health.current < 9999, "a shot that crosses the whole body in one step still hits")
	check(at.size() == 1 and enemy.hurtbox.outline.distance_to(at[0]) < 1.5, "the spark sits on the body: %s" % [at])
	await end_level(level)


func _test_blast_and_contact() -> void:
	await open_level(3.0)
	level.player.process_mode = Node.PROCESS_MODE_DISABLED
	var enemy := await _still(20.0)
	var outline := enemy.hurtbox.outline
	var edge := outline.bounds()
	# 爆炸邊緣停在身體外 8 像素：框碰得到，身體碰不到。
	var from := Vector2(edge.position.x - 40.0, edge.position.y)
	var gap := outline.distance_to(from)
	for far: bool in [true, false]:
		var before := enemy.health.current
		var blast := Explosion.new()
		blast.team = Combat.Team.PLAYER
		blast.damage = 5
		blast.radius = gap - 8.0 if far else gap + 2.0
		blast.position = from
		level.add_child(blast)
		await physics_frames(4)
		check((enemy.health.current == before) == far, "a blast %s" % ("that ends short of the body does nothing" if far else "that reaches the body hurts"))
	var player := level.player
	player.global_position = Vector2(edge.position.x - 60.0, FLOOR_Y)
	# 伸到長方形外面的手腳也找得到：爆炸和近戰找人的範圍都要包住整個外形。
	var tip := Rect2(edge.position.x - 1.0, edge.position.y, 3.0, edge.size.y)
	check(player._query_hurtboxes(tip.get_center(), tip.size).has(enemy.hurtbox), "a blade that reaches only his front hand finds him")
	await physics_frames(2)
	check(enemy._spares_hidden_player(player.hurtbox), "standing apart is not touching")
	player.global_position = enemy.global_position
	await physics_frames(2)
	check(not enemy._spares_hidden_player(player.hurtbox) or not enemy.is_engaged(), "standing inside the body is touching")
	await end_level(level)


## 大人站在一起要像同一個尺寸的人：沒有人比一般大人矮一成半以上（小孩另外算）。
func _test_heights() -> void:
	const CHILDREN: Array[String] = ["wataru", "xiaowei"]
	var tall: Dictionary[String, float] = {}
	for id in DirAccess.get_directories_at("res://art/characters"):
		var height := RigLibrary.standing_height(id)
		if height > 0.0 and id not in CHILDREN:
			tall[id] = height
	var sorted := tall.values()
	sorted.sort()
	var usual: float = sorted[sorted.size() / 2]
	for id in tall:
		check(tall[id] >= usual * 0.86, "%s stands as tall as other grown people (%.1f of %.1f)" % [id, tall[id], usual])


## 會動手的大人站直至少和穿靴子的凜一樣高（NE-654）；裁是女性，和她差不多就好。
func _test_fighters_reach_her() -> void:
	var her := RigLibrary.standing_height("rin")
	for file in ResourceLoader.list_directory("res://data/enemies"):
		var data := load("res://data/enemies/" + file) as EnemyData if file.ends_with(".tres") else null
		if data != null and not data.rig_skin.is_empty():
			var height := RigLibrary.standing_height(data.rig_skin)
			check(height >= her * (0.97 if data.rig_skin == "atropos" else 0.995), "%s stands as tall as she does (%.1f of %.1f)" % [data.id, height, her])
