extends ScenarioBase
## 截圖情境（NE-542）：真人語音的替換。播第一章燈的第一則通訊（兩句），記下每一句有沒有改播音檔、
## 字全部出現花了多久、音檔多長；每句在開口後 1 秒拍一張。放假檔前後各跑一次比對。
## 用法：screenshot.tscn -- --out=<資料夾> --scenario=voice_over [--tag=<名稱>]


func run() -> void:
	await open_arena("")
	var tag := "run"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tag="):
			tag = arg.trim_prefix("--tag=")
	var layer: DialogueLayer = Story._layer
	var lines := Story.resolved_lines(&"ch1_g06_lamp")
	layer.enqueue_radio(&"shot_voice_over", lines)
	for i in lines.size():
		var text := str(lines[i]["text"])
		while layer._radio_speech.delivery == null or layer._radio_speech.delivery.text != text:
			await get_tree().process_frame
		var started := Time.get_ticks_msec()
		var speech := layer._radio_speech
		var vo := speech._vo_active
		var length := speech._vo.stream.get_length() if vo else 0.0
		var shot := false
		while not speech.is_text_complete():
			if not shot and Time.get_ticks_msec() - started > 1000:
				capture("%s_line%d" % [tag, i + 1])
				shot = true
			await get_tree().process_frame
		print("VOICE_OVER %s line=%d audio=%s voice_file=%s file_seconds=%.2f text_seconds=%.2f planned=%.2f" % [
			tag, i + 1, lines[i].get("vo", ""), vo, length, float(Time.get_ticks_msec() - started) / 1000.0, speech.delivery.duration + LineSpeech.FADE_TIME])
		if not shot:
			capture("%s_line%d" % [tag, i + 1])
	layer.cancel_radio()
	await finish()
