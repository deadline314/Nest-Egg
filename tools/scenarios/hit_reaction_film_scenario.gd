class_name HitReactionFilmScenario
extends ScenarioBase
## 中招反應的逐格近照（NE-598）：每個敵人依序被打頭、胸、腿、背後、連續三下，每格存一張。停頓改用格數算，拍得慢也不會跳格。
## 用法：godot --fixed-fps 60 res://tools/screenshot.tscn -- --out=<資料夾> --scenario=hit_reaction_film [--enemies=grunt,heavy_gunner] [--cases=head,body] [--legacy]
## --clip：不存逐格圖，照正常速度演完每一種，配 --write-movie <檔案.avi> 錄成短片；--zoom= 鏡頭拉多近。
## --legacy：用原本的反應（新舊對照）。檔名 <敵人>_<情況>_<第幾格>.png；圖拼成一張用 tools/scenarios/hit_reaction_sheet.py。

const LEVEL := "res://tools/dev_jump/heavy_shot_level.tres"
const FLOOR := 352.0
const HOME := 330.0
const CARGO := 480.0  # 右邊那疊貨的左緣
const ZOOM := 4.0
const BOX := Vector2(86.0, 78.0)  # 拍多大一塊（世界像素）
const SHOTS := [-1, 0, 1, 2, 3, 4, 6, 8, 11, 14, 18, 23, 28, 34, 42]
## 每一下：[第幾格, 部位高度（身高比例）, 從正面, 力道, 擊退, 揮砍方向]
const CASES := {
	"light": [[0, 0.6, true, 1.0, 40.0, 0.0]],
	"flinch": [[0, 0.6, true, 4.5, 60.0, 0.0]],
	"head": [[0, 0.92, true, 6.0, 180.0, 0.0]],
	"body": [[0, 0.62, true, 6.0, 180.0, 0.0]],
	"leg": [[0, 0.2, true, 6.0, 180.0, 0.0]],
	"back": [[0, 0.62, false, 6.0, 180.0, 0.0]],
	"slash": [[0, 0.62, true, 4.5, 180.0, 1.0]],
	"blocked": [[0, 0.62, true, 4.5, 180.0, 1.0]],
	"combo": [[0, 0.62, true, 6.0, 180.0, 1.0], [13, 0.62, true, 6.0, 180.0, -1.0], [28, 0.62, true, 7.5, 260.0, 1.0]],
}
## 被霰彈槍重彈轟到貨箱上：從離貨箱這麼遠的地方起飛。
const WALL_FROM := 52.0
const WALL_SHOTS := [-1, 0, 2, 5, 8, 10, 12, 14, 16, 18, 21, 25, 30, 38, 60]
const CLIP_ZOOM := 3.0
const CLIP_FRAMES := 74
const COMBO_SHOTS := [0, 1, 3, 6, 10, 13, 14, 16, 19, 24, 28, 29, 31, 35, 42]

var _held := {}
var _camera: Camera2D


func run() -> void:
	var legacy := OS.get_cmdline_user_args().has("--legacy")
	var enemies := _list("--enemies=", "grunt,heavy_gunner")
	var cases := _list("--cases=", ",".join(PackedStringArray(CASES.keys() + ["wall", "wall_back"])))
	get_window().content_scale_size = get_window().size
	Enemy.activation_culling_enabled = false
	Settings.set_skip_cutscenes(true)
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	while not level.is_initialized():
		await get_tree().process_frame
	player = level.player
	player.visible = false
	player.teleport_to(Vector2(120.0, FLOOR))
	level.hud.visible = false
	_camera = Camera2D.new()
	_camera.zoom = Vector2.ONE * ZOOM
	add_child(_camera)
	_camera.make_current()
	var clip := OS.get_cmdline_user_args().has("--clip")
	for id in enemies:
		for name in cases:
			await _film(id, name, legacy, clip)
	await finish()


func _list(flag: String, fallback: String) -> PackedStringArray:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(flag):
			return arg.trim_prefix(flag).split(",", false)
	return fallback.split(",", false)


## 停頓原本用時鐘算；拍片時一格要好幾十毫秒，改成數格子。
func _process(_delta: float) -> void:
	for key: Variant in Fx._frozen.keys():
		if not _held.has(key):
			_held[key] = maxi(1, roundi((int(Fx._frozen[key][0]) - Time.get_ticks_msec()) * 0.06))
		_held[key] -= 1
		Fx._frozen[key][0] = 1 << 60 if _held[key] > 0 else 0
	for key: Variant in _held.keys():
		if not Fx._frozen.has(key):
			_held.erase(key)


func _film(id: String, name: String, legacy: bool, clip: bool) -> void:
	await clear_enemies()
	var wall := name.begins_with("wall")
	var enemy := spawn_enemy("res://data/enemies/%s.tres" % id, (CARGO - WALL_FROM if wall else HOME) / 16.0, FLOOR)
	enemy.data = enemy.data.duplicate()
	enemy.data.detect_range = 0.0
	enemy.data.attack_range = 0.0
	enemy.data.move_speed = 0.01  # 0 會被當成固定在地上、轟不動
	enemy.health.setup(9999, 0.0)
	enemy.facing = 1 if name == "wall_back" else -1
	if legacy:
		enemy._rig_input.hit_profile = &""
	_camera.global_position = enemy.global_position + Vector2(26.0 if wall else 6.0, -30.0 - maxf(0.0, enemy.data.body_size.y - 46.0))
	if clip:
		_camera.zoom = Vector2.ONE * float(_list("--zoom=", str(CLIP_ZOOM))[0])
	for i in 20 if clip else 42:
		await get_tree().process_frame
	var hits: Array = CASES.get(name, [])
	var shots: Array = COMBO_SHOTS if name == "combo" else (WALL_SHOTS if wall else SHOTS)
	var images: Array[Image] = []
	if clip:
		shots = [CLIP_FRAMES]
	if shots[0] < 0:
		images.append(await _shot())
	for frame in int(shots[-1]) + 1:
		if wall and frame == 0:
			_launch(enemy)
		for hit: Array in hits:
			if hit[0] == frame:
				_strike(enemy, hit, name != "blocked")
		if OS.is_stdout_verbose() or OS.get_cmdline_user_args().has("--trace"):
			print("TRACE %s f%d stun %.3f t %.1f out %.1f floor %s frozen %s y %.1f" % [name, frame, enemy._stun_left, enemy.rig.animator.reaction._t, enemy.rig.animator.reaction._out, enemy.is_on_floor(), Fx._frozen.has(enemy), enemy.global_position.y])
		if shots.has(frame) and not clip:
			images.append(await _shot())
		else:
			await get_tree().process_frame
	for i in images.size():
		preload("res://tools/viewport_capture.gd").encode(images[i], get_viewport().use_hdr_2d).save_png(out_dir.path_join("%s_%s_%02d.png" % [id, name, i]))
	print("FILMED %s %s" % [id, name])


func _shot() -> Image:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var size := Vector2i(BOX * ZOOM * float(image.get_height()) / get_viewport().get_visible_rect().size.y)
	var at := (image.get_size() - size) / 2
	return image.get_region(Rect2i(at, size))


func _strike(enemy: Enemy, hit: Array, pierce: bool) -> void:
	var way := -float(enemy.facing) * (1.0 if hit[2] else -1.0)
	var info := DamageInfo.create(1, Combat.Team.PLAYER, &"scenario", Vector2(way * float(hit[4]), -60.0))
	info.impact = hit[3]
	info.swing = hit[5]
	info.ignore_invulnerability = true
	info.contact_point = enemy.global_position + Vector2(-way * enemy.data.body_size.x * 0.5, -enemy.data.body_size.y * float(hit[1]))
	info.bypass_guard = pierce  # 重裝正面有裝甲，不破甲看到的是被擋下的樣子
	enemy.hurtbox.receive(info)
	Feel.play(&"player_melee_hit", {"targets": [enemy], "dir": Vector2(way, 0.0), "origin": info.contact_point})


func _launch(enemy: Enemy) -> void:
	var info := DamageInfo.create(1, Combat.Team.PLAYER, &"scenario", Vector2(200.0, 0.0))
	info.impact = 8.0
	info.launch = LaunchData.new()
	info.ignore_invulnerability = true
	info.contact_point = enemy.global_position + Vector2(-enemy.data.body_size.x * 0.5, -enemy.data.body_size.y * 0.6)
	info.bypass_guard = true
	enemy.hurtbox.receive(info)
	Feel.play(&"player_melee_hit", {"targets": [enemy], "dir": Vector2.RIGHT, "origin": info.contact_point})
