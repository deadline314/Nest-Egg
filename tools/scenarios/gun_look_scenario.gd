class_name GunLookScenario
extends PartTrialScenario
## 能換零件的槍拿在手上的樣子（NE-641）：每個有圖的零件、換彈時拉護木、換重彈、打光子彈、蹲著、朝上朝下、朝左，各裁一格放大排在一起。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<資料夾> --scenario=gun_look --size=1920x1080 [--gun=spread] [--place=ch1_warehouse:30]
const CELL := Vector2i(300, 190)  # 1920x1080 的像素
const ZOOM := 2
const SHEET_COLUMNS := 3

var _cells: Array[Image] = []


func run() -> void:
	setup_stage()
	_note.hide()
	var gun := "spread"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gun="): gun = a.trim_prefix("--gun=")
	await _enter()
	_veil.color.a = 0.0
	var weapon := load("res://data/weapons/%s.tres" % gun) as WeaponData
	Progression.reset_run()
	player.loadout.select(player.loadout.equip(weapon))
	var slot := player.loadout.active_slot
	await wait(0.8)
	await _cell("bare")
	await capture("gun_look_wide")
	for id: String in RigLibrary.weapon(weapon.visual_id).get("parts", {}):
		var part := PartCatalog.find(StringName(id))
		PartShop.grant(part.id)
		PartShop.fit(part.owner, part.slot, part.id)
		await wait(0.9)
		await _cell(id)
		PartShop.fit(part.owner, part.slot, &"")
	# 全部裝上，看彼此有沒有壓到。
	for id: String in RigLibrary.weapon(weapon.visual_id).get("parts", {}):
		PartShop.fit(weapon.id, PartCatalog.find(StringName(id)).slot, StringName(id))
	await wait(1.5)
	await _cell("all")
	for part_slot in PartData.GUN_SLOTS:
		PartShop.fit(weapon.id, part_slot, &"")
	player.loadout.set_ammo(slot, 0, 24)
	await wait(0.2)
	await _cell("empty")
	player.loadout.start_reload()
	while player.loadout.reload_progress() < 0.73: await get_tree().physics_frame
	await _cell("reload")
	await wait(1.0)
	if weapon.charged != null:
		Input.action_press(&"shoot")
		for at: float in [0.15, 0.5]:
			while player.charged.progress() < at: await get_tree().physics_frame
			await _cell("charge_%.2f" % at)
		Input.action_release(&"shoot")
		await wait(1.0)
	Input.action_press(&"crouch")
	await wait(0.6)
	await _cell("crouch")
	Input.action_release(&"crouch")
	for aim: Vector2 in [Vector2(1, -1), Vector2(1, 1), Vector2.LEFT]:
		AimInput._last_stick_dir = aim.normalized()
		await wait(0.8)
		await _cell(str(aim))
	var sheet := Image.create(CELL.x * ZOOM * SHEET_COLUMNS, CELL.y * ZOOM * ceili(float(_cells.size()) / SHEET_COLUMNS), false, _cells[0].get_format())
	for i in _cells.size():
		sheet.blit_rect(_cells[i], Rect2i(Vector2i.ZERO, CELL * ZOOM), Vector2i(i % SHEET_COLUMNS, i / SHEET_COLUMNS) * CELL * ZOOM)
	if sheet.save_png(out_dir.path_join("gun_look.png")) != OK:
		failures += 1
		push_error("[GunLookScenario] 無法儲存 %s" % out_dir.path_join("gun_look.png"))
	AimInput.set_virtual_gamepad(player, false)
	await finish()


func _cell(what: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var centre := get_viewport().get_final_transform() * (get_viewport().get_canvas_transform() * (player.global_position + Vector2(8.0 * player.facing, -30.0)))
	var from := Vector2i(centre).clamp(CELL / 2, image.get_size() - CELL / 2) - CELL / 2
	var part := preload("res://tools/viewport_capture.gd").encode(image.get_region(Rect2i(from, CELL)), get_viewport().use_hdr_2d)
	part.resize(CELL.x * ZOOM, CELL.y * ZOOM, Image.INTERPOLATE_LANCZOS)
	_cells.append(part)
	print("LOOK %d %s muzzle=%s" % [_cells.size(), what, player._visual.muzzle_global() - player.global_position])
