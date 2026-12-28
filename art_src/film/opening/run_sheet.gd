extends Node2D
## 開場追逐那一鏡的收帳人（ST-89）：用遊戲的骨架跑一個完整的步伐，畫成一張 6×4 格的圖。
##   python tools/comfyui/gpu_lock.py -- <godot> --path . res://art_src/film/opening/run_sheet.tscn -- --out=<png 絕對路徑>
## 印出 SPAN＝一個步伐前進幾像素（圖上的像素），LAMP＝每一格槍口的位置，AIM＝每一格槍指的角度。
## 跑法借主角的（騰空、後踢、往前壓），步幅照腿長縮放。

const SKIN := "collector_gunner"
const CELL := Vector2i(420, 440)
const FEET := Vector2(210, 416)
const COUNT := 24
const COLUMNS := 6
const TALL := 330.0        ## 畫面上站直多高
const SPEED := 150.0

func _ready() -> void:
	var out := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	var view := SubViewport.new()
	view.size = CELL
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var holder := Node2D.new()
	holder.position = FEET
	view.add_child(holder)
	var rig := CharacterRig.new()
	holder.add_child(rig)
	if not rig.setup(SKIN):
		get_tree().quit(1)
		return
	rig.set_weapon("pistol")
	var legs := absf(rig.rest(&"hip").y)
	var hers: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/motion/rin.json"))
	var motion: Dictionary = rig.animator._motion.duplicate(true)
	for part: String in ["move", "torso"]:
		(motion[part] as Dictionary).merge(hers[part], true)
	var stride := float(hers["move"]["stride"]) * legs / 27.0
	motion["move"]["stride"] = stride
	motion["move"]["stride_exp"] = 0.0
	motion["move"]["chest_lean"] = 0.28
	motion["move"]["hip_tilt"] = 0.12
	rig.animator._motion = motion
	rig.animator._free_run = Vector3(0.35, -1.4, 0.65)      # 空著的那隻手跟步子前後擺
	rig._anchor_pos += Vector2(1.0, 4.0)      # 槍放低、伸出去，不貼臉
	rig._anchor_reach += 7.0
	var zoom := TALL / (legs * 1.92)
	holder.scale = Vector2.ONE * zoom
	var input := RigInput.new()
	input.velocity = Vector2(SPEED, 0)
	input.run_speed = SPEED
	input.two_handed = false
	input.stage_grounded = true
	var sheet := Image.create(CELL.x * COLUMNS, CELL.y * COUNT / COLUMNS, false, Image.FORMAT_RGBA8)
	var lamps: Array[Vector2] = []
	var aims: Array[float] = []
	var step := stride / SPEED / COUNT       # 一格幾秒
	for i in COUNT * 7:
		# 手跟著步子上下甩，槍口的燈就跟著晃
		var beat := TAU * 2.0 * float(i) / COUNT
		var aim := 0.02 + 0.13 * sin(beat) + 0.05 * sin(beat * 0.5 + 0.8)
		input.aim_dir = Vector2.from_angle(aim)
		rig.animate(step, input)
		if i < COUNT * 6:
			continue
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var k := i - COUNT * 6
		var cell := view.get_texture().get_image()
		cell.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(cell, Rect2i(Vector2i.ZERO, CELL), Vector2i(k % COLUMNS, k / COLUMNS) * CELL)
		lamps.append((view.canvas_transform * rig.muzzle_global() - FEET).round())
		aims.append(snappedf(aim, 0.01))
	print("SPAN ", snappedf(stride * zoom, 0.1), "\nLAMP ", lamps, "\nAIM ", aims)
	sheet.save_png(out)
	get_tree().quit()
