extends GunfireScenario
## 量敵人身上有多亮（NE-595）：每一種敵人站在面前，主角用步槍連射，記下連射中最亮的一格與命中那一格，
## 印出臉（沒有頭的整隻一起算）超過 0.95 的像素佔幾成；超過 5% 就算不合格，結束碼不是 0。
##   --scenario=body_light [--only=yong,janus] [--level=關卡檔 --spot=<那一關裡的敵人 id>] [--reach=5]
## 預設在第一章倉庫看門狗站的地方：槍口燈、警示紅燈和環境補光疊得最多。
const TOO_BRIGHT := 0.95
const ALLOWED := 0.05
const FRAMES := 40

var _only: PackedStringArray = []
var _spot := &"watchdog"
var _spot_at := Vector2.INF
var _stand_in: EnemyData


func run() -> void:
	_place = "ch1_warehouse"
	_reach = 5.0
	_read_arguments()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			_only = argument.trim_prefix("--only=").split(",", false)
		elif argument.begins_with("--level="):
			_place = argument.trim_prefix("--level=")
		elif argument.begins_with("--spot="):
			_spot = StringName(argument.trim_prefix("--spot="))
	Enemy.activation_culling_enabled = false
	seed(595)
	await _open()
	if not _spot_at.is_finite():
		push_error("[BodyLight] %s 裡找不到 %s" % [_place, _spot])
		failures += 1
		await finish()
		return
	for actor in get_tree().get_nodes_in_group(NpcActor.GROUP):
		actor.queue_free()
	player.loadout.select(player.loadout.equip(load("res://data/weapons/rifle.tres") as WeaponData))
	var over := 0
	if _only.is_empty():
		for file in DirAccess.get_files_at("res://data/enemies"):
			_only.append(file.trim_suffix(".remap").get_basename())
	for id in _only:
		if await _measure(id) > ALLOWED:
			over += 1
	print("BODYLIGHT over=%d" % over)
	failures += over
	await finish()


## 清場前先記下那一隻站的地方，之後每一種都站在那裡量。
func clear_enemies() -> void:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not _spot_at.is_finite() and (node as Enemy).data.id == _spot:
			_spot_at = (node as Enemy).global_position
			_floor = _spot_at.y
			_x = _spot_at.x - _reach * TILE
	await super()


func _measure(id: String) -> float:
	await clear_enemies()
	player.loadout.refill_all()
	await _stand()
	var enemy := spawn_enemy(_data_of(id), _x / TILE + _reach, _floor)
	enemy.global_position = _spot_at
	enemy.facing = -1
	enemy.health.setup(99999, 0.0)
	await wait(0.6)
	for frame in 400:  # 躲在下面的先等牠出來
		if enemy.hurtbox.enabled:
			break
		await get_tree().physics_frame
	var foot := enemy.global_position
	enemy.set_physics_process(false)
	Input.action_press(&"shoot")
	var worst := {"fire": -1.0, "hit": -1.0}
	var kept := {}
	for frame in FRAMES:
		enemy.global_position = foot
		var struck := frame % 14 == 13
		if struck:  # 有盾、有鎖的也要量到命中那一格，所以直接打一下
			var info := DamageInfo.create(1, Combat.Team.PLAYER, &"body_light", Vector2(60.0, 0.0))
			if enemy.hurtbox.outline != null:
				info.contact_point = enemy.hurtbox.outline.closest_point(foot + Vector2(-20.0, -30.0))
			enemy.health.take_damage(info)
		await RenderingServer.frame_post_draw
		var picture := get_viewport().get_texture().get_image()
		var share := _bright_share(enemy, picture)
		var kind := "hit" if struck else "fire"
		if share > worst[kind]:
			worst[kind] = share
			kept[kind] = picture
	Input.action_release(&"shoot")
	for kind: String in kept:
		_save(kept[kind], "%s_%s" % [id, kind], enemy)
	print("BODYLIGHT %s fire=%.3f hit=%.3f%s" % [id, worst["fire"], worst["hit"], "" if maxf(worst["fire"], worst["hit"]) <= ALLOWED else " OVER"])
	return maxf(worst["fire"], worst["hit"])


## 沒有這個敵人時，用守衛的資料穿上同名角色的外觀（量人物用，例如 guest_chen）。
func _data_of(id: String) -> String:
	var path := "res://data/enemies/%s.tres" % id
	if not ResourceLoader.exists(path):
		_stand_in = (load("res://data/enemies/grunt.tres") as EnemyData).duplicate()
		_stand_in.rig_skin = StringName(id)
		_stand_in.take_over_path(path)
	return path


func _to_screen() -> Transform2D:
	return get_viewport().get_final_transform() * get_viewport().get_canvas_transform()


func _bright_share(enemy: Enemy, picture: Image) -> float:
	var shapes := _head_shapes(enemy)
	var turn := _to_screen()
	var bright := 0
	var total := 0
	var seen := {}
	for shape in shapes:
		var on := turn * shape
		var box := Rect2(on[0], Vector2.ZERO)
		for point in on:
			box = box.expand(point)
		for y in range(maxi(0, int(box.position.y)), mini(picture.get_height(), int(box.end.y) + 1)):
			for x in range(maxi(0, int(box.position.x)), mini(picture.get_width(), int(box.end.x) + 1)):
				var at := Vector2i(x, y)
				if seen.has(at) or not Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), on):
					continue
				seen[at] = true
				total += 1
				var c := picture.get_pixel(x, y)
				if Color(clampf(c.r, 0.0, 1.0), clampf(c.g, 0.0, 1.0), clampf(c.b, 0.0, 1.0)).linear_to_srgb().get_luminance() > TOO_BRIGHT:
					bright += 1
	return float(bright) / maxf(1.0, total)


## 頭的外形；沒有頭的整隻一起算，沒有外形資料的（借外觀的替身）用頭那片圖的四個角。
func _head_shapes(enemy: Enemy) -> Array[PackedVector2Array]:
	var shapes: Array[PackedVector2Array] = []
	if enemy.hurtbox.outline == null:
		var head := enemy.rig.find_children("head", "Sprite2D", true, false)[0] as Sprite2D
		var box := head.get_rect()
		shapes.append(head.global_transform * PackedVector2Array([box.position, box.position + Vector2(box.size.x, 0.0), box.end, box.position + Vector2(0.0, box.size.y)]))
		return shapes
	for part in enemy.hurtbox.outline._parts:
		if part.bone == &"head" and part.box == null and part.node.is_visible_in_tree():
			shapes.append_array(part.world())
	return shapes if not shapes.is_empty() else enemy.hurtbox.outline.shapes()


func _save(picture: Image, called: String, enemy: Enemy) -> void:
	var body := enemy.hurtbox.outline.bounds() if enemy.hurtbox.outline != null else Rect2(enemy.global_position - Vector2(24.0, 72.0), Vector2(48.0, 74.0))
	var box := (_to_screen() * body).grow(24.0)
	var room := Rect2i(box).intersection(Rect2i(Vector2i.ZERO, picture.get_size()))
	if room.has_area():
		preload("res://tools/viewport_capture.gd").encode(picture.get_region(room), get_viewport().use_hdr_2d).save_png(out_dir.path_join("light_%s.png" % called))
