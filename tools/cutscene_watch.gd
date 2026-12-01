extends Node
## 直接看一段或幾段過場：用正式的過場播放器照順序播，照平常的按鍵推進台詞（Enter／空白），播完自動關閉。
## 只播畫面，不寫存檔、不發布故事結果。
## 用法（原生視窗）：
##   godot --path . res://tools/cutscene_watch.tscn -- --scene=<場景 id>[,<場景 id>…]
##   沒給 --scene 或 id 不存在時，印出所有可播的動畫過場 id 後結束。


func _ready() -> void:
	var ids := PackedStringArray()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--scene="):
			ids = argument.trim_prefix("--scene=").split(",", false)
	var playable := _playable_ids()
	var missing := PackedStringArray()
	for id in ids:
		if not playable.has(id):
			missing.append(id)
	if ids.is_empty() or not missing.is_empty():
		if not missing.is_empty():
			push_error("cutscene_watch：找不到動畫過場 %s" % ", ".join(missing))
		print("可播的動畫過場：\n  " + "\n  ".join(playable))
		get_tree().quit(1 if not missing.is_empty() else 0)
		return
	for id in ids:
		var player := CutscenePlayer.new()
		add_child(player)
		player.play(StringName(id), Story._scenes[id])
		while is_instance_valid(player) and player.is_running():
			await get_tree().process_frame
		if is_instance_valid(player):
			player.queue_free()
		await get_tree().create_timer(0.4).timeout
	get_tree().quit()


func _playable_ids() -> PackedStringArray:
	var result := PackedStringArray()
	for id: String in Story.scene_ids():
		var scene: Dictionary = Story._scenes[id]
		if str(scene.get("mode", "")) == "animated" and not bool(scene.get("overlay", false)):
			result.append(id)
	return result
