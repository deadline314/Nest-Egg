class_name FilmRunnersScenario
extends ScenarioBase
## 開場動畫屋頂追逐的收帳人（ST-89）：把遊戲裡的骨架跑一個步伐週期，拍成 12 格的圖。
## 影片每一格只由時間算出來，不能放會自己跑的骨架，所以先拍好。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=film_runners

const RUNNERS := [["collector_gunner", "pistol", 74.0], ["collector_brute", "", 68.0]]   ## [外觀, 槍, 一個來回跑多遠]
const FRAMES := 12
const CELL := Vector2i(420, 440)
const SCALE := 6.0
const SPEED := 160.0
## 收帳人在遊戲裡只會走；跑的步態借棘的，只在拍這張圖時用。
const RUN_FROM := "thorn"


func run() -> void:
	for runner: Array in RUNNERS:
		var port := SubViewport.new()
		port.size = CELL
		port.transparent_bg = true
		port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(port)
		var holder := Node2D.new()
		holder.position = Vector2(CELL.x * 0.5, CELL.y - 24.0)
		holder.scale = Vector2.ONE * SCALE
		port.add_child(holder)
		_lend_run(runner[0], runner[2])
		var rig := CharacterRig.new()
		holder.add_child(rig)
		if not rig.setup(runner[0], ""):
			failures += 1
			continue
		rig.set_weapon(runner[1])
		var input := RigInput.new()
		input.facing = 1
		input.on_floor = true
		input.velocity = Vector2(SPEED, 0)
		input.run_speed = SPEED
		input.aim_dir = Vector2.RIGHT
		input.relaxed = false
		for warm in 240:
			rig.animate(1.0 / 120.0, input)
		var cycle := float(runner[2]) / SPEED
		var sheet := Image.create(CELL.x * FRAMES / 2, CELL.y * 2, false, Image.FORMAT_RGBA8)
		for frame in FRAMES:
			await settle(2)
			await RenderingServer.frame_post_draw
			var shot := preload("res://tools/viewport_capture.gd").image(port)
			shot.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(frame % 6 * CELL.x, frame / 6 * CELL.y))
			for step in 8:
				rig.animate(cycle / FRAMES / 8.0, input)
		var path := out_dir.path_join("%s_run.png" % runner[0])
		print("saved %s (%s) cycle=%.3f" % [path, error_string(sheet.save_png(path)), cycle])
		port.queue_free()


func _lend_run(skin: String, stride: float) -> void:
	var own := HumanoidAnimator._shared_motion(skin)
	var lent := HumanoidAnimator._shared_motion(RUN_FROM)
	for part: String in ["move", "arms", "torso", "grounding"]:
		own[part] = lent[part].duplicate(true) if lent[part] is Dictionary else lent[part]
	own["move"]["stride"] = stride
