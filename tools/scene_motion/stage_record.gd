extends Node
## 過場舞台自己的動態（BG-113）：不放演員與台詞，每個舞台停幾秒，看熱氣、燈籠、霓虹怎麼動。配 Godot 的錄影一起用：
##   godot --path . --write-movie <out.avi> --fixed-fps 30 res://tools/scene_motion/stage_record.tscn -- --stages=ch2_rent_window,ch4_pawnshop_return --seconds=8
## 只有開發工具用，不進遊戲。

func _ready() -> void:
	var stages := PackedStringArray()
	var seconds := 8.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stages="):
			stages = arg.trim_prefix("--stages=").split(",", false)
		elif arg.begins_with("--seconds="):
			seconds = float(arg.trim_prefix("--seconds="))
	for id in stages:
		if not StageLibrary.exists(StringName(id)):
			push_error("[stage_record] 沒有舞台 %s" % id)
			continue
		var stage := StageLibrary.build(StringName(id))
		add_child(stage)
		for i in int(seconds * 60.0):
			await get_tree().physics_frame
		stage.queue_free()
		await get_tree().process_frame
	get_tree().quit()
