extends Node
## 過場舞台自己的動態（BG-113）：不放演員與台詞，每個舞台停幾秒，看熱氣、燈籠、霓虹怎麼動。配 Godot 的錄影一起用：
##   godot --path . --write-movie <out.avi> --fixed-fps 30 res://tools/scene_motion/stage_record.tscn -- --stages=ch2_rent_window,ch4_pawnshop_return --seconds=8
##   --scenes=ch2_t_s03_tea：改成照劇本真的播一場（演員、鏡頭、台詞），台詞講完停一秒自動往下，遇到選項就停；每場最多 --seconds 秒。
##   --draft=<json>：播一份還沒進劇本的草稿（{"steps": [...]}），用來只看一小段、把鏡頭拉近。
## 只有開發工具用，不進遊戲。

func _ready() -> void:
	var stages := PackedStringArray()
	var scenes := PackedStringArray()
	var seconds := 8.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stages="):
			stages = arg.trim_prefix("--stages=").split(",", false)
		elif arg.begins_with("--scenes="):
			scenes = arg.trim_prefix("--scenes=").split(",", false)
		elif arg.begins_with("--draft="):
			var draft: Variant = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--draft=")))
			if draft is Dictionary:
				await _play_steps(&"draft", draft, seconds)
			else:
				push_error("[stage_record] 讀不到草稿 %s" % arg)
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
	for id in scenes:
		await _play(id, seconds)
	get_tree().quit()


func _play(id: String, seconds: float) -> void:
	if not Story.has_scene(StringName(id)):
		push_error("[stage_record] 沒有過場 %s" % id)
		return
	await _play_steps(StringName(id), Story._scenes[id], seconds)


func _play_steps(id: StringName, scene: Dictionary, seconds: float) -> void:
	var player := CutscenePlayer.new()
	add_child(player)
	player.play(id, scene)
	var read := 0
	for i in int(seconds * 60.0):
		await get_tree().physics_frame
		if not is_instance_valid(player) or not player.is_running():
			break
		read = read + 1 if player._dialogue.visible and player._dialogue.is_complete() else 0
		if read >= 60:
			read = 0
			player._advance_requested = true
	if is_instance_valid(player):
		if player.is_running():
			player.cancel()
		player.queue_free()
	await get_tree().process_frame
