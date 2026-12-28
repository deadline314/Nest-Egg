extends Node
## 過場舞台自己的動態（BG-113）：不放演員與台詞，每個舞台停幾秒，看熱氣、燈籠、霓虹怎麼動。配 Godot 的錄影一起用：
##   godot --path . --write-movie <out.avi> --fixed-fps 30 res://tools/scene_motion/stage_record.tscn -- --stages=ch2_rent_window,ch4_pawnshop_return --seconds=8
##   --scenes=ch2_t_s03_tea：改成照劇本真的播一場（演員、鏡頭、台詞），台詞講完停一秒自動往下，遇到選項就停；每場最多 --seconds 秒。
##   --draft=<json>：播一份還沒進劇本的草稿（{"steps": [...]}），用來只看一小段、把鏡頭拉近。
##   --frames=<資料夾>：不用 --write-movie，每格存一張 JPG 再用 ffmpeg 接起來。--write-movie 先壓成 8 位元才轉亮度，暗的畫面會多出一圈圈色階。
##   --zone=basement_amber：放這個光影區段的環境音（玩的時候由關卡放，單獨錄過場時沒有）。
##   --music=ch6_pawnshop：放這個關卡的配樂，理由同上。
##   --flags=a,b：先設好這些旗標（分段的過場從後面的段落開始錄）。可以操作的段落由程式自己走。
## 只有開發工具用，不進遊戲。

## 畫面是線性亮度，存圖要先轉成螢幕的亮度；一格一格在程式裡轉要半秒，交給顯示卡轉。
const TO_SCREEN := "shader_type canvas_item;
render_mode unshaded, blend_disabled;
void fragment() {
	vec3 c = clamp(texture(TEXTURE, UV).rgb, 0.0, 1.0);
	COLOR = vec4(mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c)), 1.0);
}"


func _ready() -> void:
	var stages := PackedStringArray()
	var scenes := PackedStringArray()
	var seconds := 60.0
	CutscenePlayable.autopilot = true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stages="):
			stages = arg.trim_prefix("--stages=").split(",", false)
		elif arg.begins_with("--scenes="):
			scenes = arg.trim_prefix("--scenes=").split(",", false)
		elif arg.begins_with("--flags="):
			for flag in arg.trim_prefix("--flags=").split(",", false):
				GameState.set_flag(StringName(flag))
		elif arg.begins_with("--draft="):
			var draft: Variant = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--draft=")))
			if draft is Dictionary:
				await _play_steps(&"draft", draft, seconds)
			else:
				push_error("[stage_record] 讀不到草稿 %s" % arg)
		elif arg.begins_with("--frames="):
			save_frames(self, arg.trim_prefix("--frames="))
		elif arg.begins_with("--zone="):
			Ambience.set_zone(StringName(arg.trim_prefix("--zone=")))
		elif arg.begins_with("--music="):
			Music.enter_level(StringName(arg.trim_prefix("--music=")))
		elif arg.begins_with("--lang="):
			Story.set_language(arg.trim_prefix("--lang="))   # 只改這次執行的語言，不寫設定檔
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
	Story._current_cinematic = id   # 和遊戲裡一樣，過場時環境音與配樂壓低
	player.play(id, scene)
	var read := 0
	for i in int(seconds * 60.0):
		await get_tree().physics_frame
		if not is_instance_valid(player) or not player.is_running():
			break
		read = read + 1 if player._pressing or (player._dialogue.waits and player._dialogue.visible and player._dialogue.is_complete()) else 0
		if read >= 60:
			read = 0
			player._advance_requested = true
	if is_instance_valid(player):
		if player.is_running():
			player.cancel()
		player.queue_free()
	Story._current_cinematic = &""
	await get_tree().process_frame


## 從現在起每格存一張，直到 holder 離開場景（關卡截圖的情境也用這個錄影）。
static func save_frames(holder: Node, folder: String) -> void:
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		push_error("[stage_record] 建不了資料夾 %s" % folder)
		return
	var shader := Shader.new()
	shader.code = TO_SCREEN
	var picture := TextureRect.new()
	picture.material = ShaderMaterial.new()
	(picture.material as ShaderMaterial).shader = shader
	picture.texture = holder.get_window().get_texture()
	var screen := SubViewport.new()
	screen.size = holder.get_window().size
	screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	screen.add_child(picture)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.size = screen.size
	holder.add_child(screen)
	var count := 0
	while is_instance_valid(holder) and holder.is_inside_tree():
		await RenderingServer.frame_post_draw
		if not is_instance_valid(screen):
			return
		screen.get_texture().get_image().save_jpg(folder.path_join("%05d.jpg" % count), 0.92)
		count += 1
