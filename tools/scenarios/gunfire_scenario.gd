class_name GunfireScenario
extends ScenarioBase
## 截圖情境（NE-579、NE-580）：主角在正式關卡裡用真的射擊鍵開槍，連續影格裁出槍口到目標那一段，拼成一張接觸表；
## 接著讓一隻敵人瞄準、鎖定、開火，同樣拼成一張。影格要固定間隔，所以一定要加 --fixed-fps 60：
##   godot --path . --fixed-fps 60 res://tools/screenshot.tscn -- --out=<資料夾> --scenario=gunfire --size=1920x1080
##     [--place=關卡檔:欄[:列]] [--weapons=rifle,spread] [--enemies=grunt] [--frames=8] [--every=1] [--target=<敵人檔>|none] [--reach=9] [--low] [--reduce-flashes] [--compare-beam] [--blasts=64,40] [--dodge=0.27]
## --dodge：看到鎖定之後過幾秒往後衝刺，確認來得及躲。
## --blasts：在前方引爆這些半徑的爆炸，拍起爆後第 1、4、9、16…格。--compare-beam：每種敵人再拍一次關掉瞄準光束的，確認只靠姿勢、紅點與槍口也分得出三個階段。
## 錄短片時改用引擎的 --write-movie，並加 --no-sheets。

const TILE := 16.0
const CROP := Vector2i(900, 420)
## 爆炸要連地面與整團煙一起拍到。
const BLAST_CROP := Vector2i(1200, 640)
const COLUMNS := 2

var _place := "ch1_street:40"
var _weapons: PackedStringArray = ["rifle"]
var _enemies: PackedStringArray = ["grunt"]
var _crop := CROP
var _frames := 8
var _every := 1
var _target := "sweeper"
var _reach := 9.0
var _sheets := true
var _compare_beam := false
var _blasts: PackedStringArray = []
var _dodge := -1.0
var _seconds := 1.0
var _floor := FLOOR_Y
var _x := 0.0


func run() -> void:
	_read_arguments()
	seed(579)
	await _open()
	for id in _weapons:
		await _shoot_with(id)
	for id in _enemies:
		await _watch_enemy(id)
		if _compare_beam:
			TelegraphFx.beams_hidden = true
			await _watch_enemy(id)
			TelegraphFx.beams_hidden = false
	_crop = BLAST_CROP
	for radius in _blasts:
		await _stand()
		var at := Vector2(_x + _reach * TILE, _floor - 8.0)
		Fx.explosion(at, float(radius), 0, Combat.Team.PLAYER, &"gunfire_scenario")
		await _sheet("blast_%s" % radius, at + Vector2(0.0, 20.0 - _crop.y * 0.5 / _pixels()), 1, true)
		await wait(1.5)
	Input.action_release(&"shoot")
	Input.action_release(&"aim_right")
	Settings.set_light_quality(LightQuality.DEFAULT_TIER)
	await finish()


func _read_arguments() -> void:
	Settings.use_storage("user://gunfire-scenario-settings.cfg")  # 不碰玩家的設定檔
	for argument in OS.get_cmdline_user_args():
		var pair := argument.trim_prefix("--").split("=", true, 1)
		var value := pair[1] if pair.size() > 1 else ""
		match pair[0]:
			"place": _place = value
			"weapons": _weapons = value.split(",", false)
			"enemies": _enemies = value.split(",", false)
			"frames": _frames = maxi(1, int(value))
			"every": _every = maxi(1, int(value))
			"target": _target = value
			"reach": _reach = float(value)
			"seconds": _seconds = float(value)
			"blasts": _blasts = value.split(",", false)
			"compare-beam": _compare_beam = true
			"dodge": _dodge = float(value)
			"no-sheets": _sheets = false
			"low": Settings.set_light_quality(LightQuality.Tier.LOW)
			"reduce-flashes": Settings.set_reduce_flashes(true)


func _open() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var parts := _place.split(":")
	level = Level.new()
	level.configure(load("res://data/levels/%s.tres" % parts[0]) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	AimInput.set_virtual_gamepad(player, true)
	level.hud.visible = false
	Story._layer.offset = Vector2(0.0, -4000.0)  # 對講機的字幕會擋住畫面
	var column := int(parts[1]) if parts.size() > 1 else 20
	_x = (float(column) + 0.5) * TILE
	var row := int(parts[2]) if parts.size() > 2 else floori(player.global_position.y / TILE) - 3
	_floor = level._layout.floor_below(column, row)
	await clear_enemies()
	await _stand()
	await wait(TITLE_CARD_TIME)


func _stand() -> void:
	player.teleport_to(Vector2(_x, _floor))
	player.velocity = Vector2.ZERO
	AimInput._last_stick_dir = Vector2.RIGHT
	snap_camera()
	await settle(20)


func _shoot_with(id: String) -> void:
	var path := "res://data/weapons/%s.tres" % id
	if not ResourceLoader.exists(path):
		path = "res://data/weapons/melee/%s.tres" % id
	player.loadout.select(player.loadout.equip(load(path) as WeaponData))
	player.loadout.refill_all()
	await _stand()
	var enemy: Enemy
	if _target != "none":
		enemy = spawn_enemy("res://data/enemies/%s.tres" % _target, _x / TILE + _reach, _floor)
		enemy.health.setup(999, 0.0)
		enemy.set_physics_process(false)
	await wait(0.8)
	Input.action_press(&"shoot")
	if _sheets:
		await _sheet("shot_%s" % id, player.global_position + Vector2(CROP.x * 0.5 / _pixels() - 40.0, -28.0))
	else:
		await wait(_seconds)
	Input.action_release(&"shoot")
	await wait(0.6)
	if is_instance_valid(enemy):
		enemy.queue_free()
	await settle(3)


## 敵人從右邊過來瞄準主角；接觸表涵蓋整段預警到子彈飛出去。
func _watch_enemy(id: String) -> void:
	await _stand()
	var enemy := spawn_enemy("res://data/enemies/%s.tres" % id, _x / TILE + _reach, _floor)
	enemy.facing = -1
	var left := 10.0
	while is_instance_valid(enemy) and not _is_warning(enemy) and left > 0.0:
		await get_tree().physics_frame
		left -= get_physics_process_delta_time()
	if not is_instance_valid(enemy) or not _is_warning(enemy):
		failures += 1
		push_error("[GunfireScenario] %s 沒有在時間內開始預警" % id)
		return
	if _dodge >= 0.0:
		_dash_after_lock(enemy)
	if _sheets:
		await _sheet("warn_%s%s" % [id.get_file(), "_no_beam" if TelegraphFx.beams_hidden else ""], player.global_position + Vector2(_reach * TILE * 0.5, -28.0), maxi(_every, roundi(60.0 * maxf(0.4, enemy.data.telegraph_time) / _frames)))
	else:
		await wait(2.0)
	if is_instance_valid(enemy):
		enemy.queue_free()
	await wait(1.6)  # 飛在半空的子彈打完，下一次才是乾淨的開頭


func _dash_after_lock(enemy: Enemy) -> void:
	while is_instance_valid(enemy) and not enemy._aim_locked:
		await get_tree().physics_frame
	for i in roundi(_dodge * 60.0):
		await get_tree().physics_frame
	var before := player.health.current
	player._try_dash(-1.0)
	await wait(0.4)
	print("dodge %.2f s after the lock: %s" % [_dodge, "safe" if player.health.current == before else "hit"])


func _is_warning(enemy: Enemy) -> bool:
	return enemy.is_telegraphing() or enemy.telegraph_fx().is_showing()


func _pixels() -> float:
	return get_viewport().get_final_transform().x.x * get_viewport().get_canvas_transform().x.x


## slowing：間隔越拉越長（第 1、4、9、16…格），一張就看完爆炸從閃光到煙散。
func _sheet(file_name: String, centre: Vector2, every := 0, slowing := false) -> void:
	every = _every if every <= 0 else every
	var sheet: Image
	for i in _frames:
		for step in (1 + i * 2 if slowing else every):
			await get_tree().process_frame
		var image := get_viewport().get_texture().get_image()
		var screen := get_viewport().get_final_transform() * (get_viewport().get_canvas_transform() * centre)
		var from := Vector2i(clampi(int(screen.x) - _crop.x / 2, 0, image.get_width() - _crop.x), clampi(int(screen.y) - _crop.y / 2, 0, image.get_height() - _crop.y))
		# 先裁再轉色彩空間：整張畫面逐點轉換要一秒以上。
		var part := preload("res://tools/viewport_capture.gd").encode(image.get_region(Rect2i(from, _crop)), get_viewport().use_hdr_2d)
		if sheet == null:
			sheet = Image.create(_crop.x * COLUMNS, _crop.y * ceili(float(_frames) / COLUMNS), false, part.get_format())
		sheet.blit_rect(part, Rect2i(Vector2i.ZERO, _crop), Vector2i((i % COLUMNS) * _crop.x, (i / COLUMNS) * _crop.y))
	var path := out_dir.path_join(file_name + ".png")
	if sheet.save_png(path) != OK:
		failures += 1
		push_error("[GunfireScenario] 無法儲存接觸表 %s" % path)
	print("saved %s" % path)
