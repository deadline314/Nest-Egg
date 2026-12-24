class_name DialogueVoiceSuite
extends TestSuite
## 角色說話的演出（NE-540～543，design/23-dialogue-voice）：每個講者拿得到聲音設定、資料錯時退回預設、
## 語氣欄位合法、說話的時鐘（問句上揚、喊、低語、標點停頓）、略過／暫停時停聲、兩個人同時說話、
## 字出現時不跳行、文字速度與減少動態、真人語音的替換、遊戲裡的音檔名和配音清單一致。

const VO_ROOT := "user://test_audio_voice_vo"


func run() -> void:
	VoiceBank.synchronous = true
	_test_faces()
	_test_every_speaker_has_a_voice()
	_test_bad_voice_data_falls_back()
	_test_tone_fields()
	_test_delivery_timing_and_intonation()
	_test_synth_levels_and_distinct_voices()
	await _test_speech_stops_and_overlaps()
	await _test_reveal_keeps_line_breaks()
	_test_runtime_names_match_vo_list()
	await _test_voice_over_replacement()
	_test_voice_over_files_are_named()
	_test_reveal_cost()
	await _test_dialogue_layer_voice()
	VoiceBank.synchronous = false


## 每句可以指定一張臉（ST-95）；那張圖不在就用原本的，劇本照樣能播。
func _test_faces() -> void:
	check(Story.portrait_for("res://art/portraits/guest.png", "chen") == "res://art/portraits/guest_chen.png", "a line can ask for another picture of the speaker")
	check(Story.portrait_for("res://art/portraits/rin.png", "no_such_face") == "res://art/portraits/rin.png", "a missing face falls back to the usual one")
	check(Story.portrait_for("", "relaxed") == "" and Story.speaker("rin", "no_such_face") == Story.speaker("rin"), "someone without a picture, or with a missing one, still talks")
	var lines := Story._resolve_lines([{"speaker": "rin", "text": "……", "mood": "no_such_face"}])
	check(lines.size() == 1 and lines[0]["portrait"] == Story.speaker("rin")["portrait"], "the dialogue box gets a picture for every line")


## 每個有台詞的講者都拿得到聲音設定：設定檔裡的用設定、沒有的依名字算穩定預設、不唸的沒有聲音。
func _test_every_speaker_has_a_voice() -> void:
	VoiceProfile.reset()
	var missing: Array[String] = []
	for id: Variant in Story.speaker_ids():
		var speaker := str(id)
		var profile := VoiceProfile.for_speaker(speaker, bool(Story.speaker(speaker).get("formal", false)))
		if VoiceProfile.is_voiced(speaker) and profile == null:
			missing.append(speaker)
		if not VoiceProfile.is_voiced(speaker) and profile != null:
			missing.append(speaker + "（不該有聲音）")
	check(missing.is_empty(), "every speaker with lines gets a voice and unvoiced readers stay silent: %s" % [missing])
	check(VoiceProfile.load_errors.is_empty(), "voices.json loads without errors: %s" % [VoiceProfile.load_errors])
	for id in ["rin", "old_k", "egret", "lamp", "ali", "linden", "su", "ye"]:
		check(VoiceProfile.for_speaker(id).authored, "main cast %s has an authored voice" % id)
	check(VoiceProfile.for_speaker("lamp").channel == "radio", "Lamp always talks through the earpiece")
	var a := VoiceProfile.fallback("test_audio_stranger_a")
	var a2 := VoiceProfile.fallback("test_audio_stranger_a")
	var b := VoiceProfile.fallback("test_audio_stranger_b")
	check(a.synth_key() == a2.synth_key() and a.synth_key() != b.synth_key(), "fallback voices are stable per id and differ between ids")
	check(VoiceProfile.for_speaker("label") == null and VoiceProfile.for_speaker("") == null, "labels and empty speakers have no voice")
	check(VoiceProfile.fallback("test_audio_pa", true).machine >= 0.6, "formal speakers without a voice get the machine voice")


## 資料錯時記錄錯誤（指出講者與欄位）並用預設值，不崩潰。
func _test_bad_voice_data_falls_back() -> void:
	VoiceProfile.reset({"test_audio_voice_bad": {"f0": "high", "range": 99, "bogus": 1, "ending": "up", "channel": "phone"},
		"test_audio_voice_list": [1, 2]})
	var bad := VoiceProfile.for_speaker("test_audio_voice_bad")
	var listed := VoiceProfile.for_speaker("test_audio_voice_list")
	var errors := "\n".join(VoiceProfile.load_errors)
	check(bad != null and is_equal_approx(bad.f0, 160.0) and is_equal_approx(bad.range_st, 12.0) and bad.ending == "fall" and bad.channel == "",
		"bad fields fall back to defaults or are clamped")
	check(errors.contains("test_audio_voice_bad") and errors.contains("f0") and errors.contains("range") and errors.contains("bogus")
		and errors.contains("ending") and errors.contains("channel"), "each bad field is reported with the speaker and field: %s" % errors)
	check(listed != null and errors.contains("test_audio_voice_list"), "a non-object entry falls back to the stable default")
	VoiceProfile.reset()


## 語氣欄位：合法值通過、錯的值與不認得的欄位被指出；配音清單裡每一句的語氣都合法。
func _test_tone_fields() -> void:
	var errors := VoiceTone.validate({"emotion": "joy", "intensity": 5, "volume": "quiet", "pace": "fast", "contour": "question", "mood": 1}, "test_audio_voice_tone")
	var text := "\n".join(errors)
	check(errors.size() == 4 and text.contains("joy") and text.contains("5") and text.contains("quiet") and text.contains("mood"), "invalid tone values are named: %s" % text)
	check(VoiceTone.validate({"emotion": "tease", "intensity": 2, "volume": "shout", "pace": "slow", "contour": "trailing", "note": "笑著"}).is_empty(), "valid tone passes")
	var bad_lines: Array[String] = []
	var tagged := 0
	for file in DirAccess.get_files_at(VoiceLines.LINES_DIR):
		if not file.ends_with(".json"):
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(VoiceLines.LINES_DIR + "/" + file))
		for scene: Variant in (data["scenes"] as Dictionary):
			for row: Variant in data["scenes"][scene]:
				tagged += 1
				var issues := VoiceTone.validate(row[4], "%s %s" % [file, row[0]])
				if not issues.is_empty():
					bad_lines.append(issues[0])
	check(tagged > 1000 and bad_lines.is_empty(), "every listed line (%d) has a valid tone: %s" % [tagged, bad_lines.slice(0, 3)])
	var q := VoiceTone.infer("你要去碼頭嗎？")
	var shout := VoiceTone.infer("快跑！", "")
	var trailing := VoiceTone.infer("我……算了……")
	check(q.contour == "question" and shout.contour == "exclaim" and shout.volume == "loud" and trailing.contour == "trailing", "punctuation infers question, exclaim and trailing")
	check(VoiceTone.infer("小聲點。", "whisper").volume == "whisper", "cutscene whisper style becomes a whisper")


## 說話的時鐘：標點停頓、問句句尾上揚、喊比較大聲、低語比較慢；不是字的位置不響。
func _test_delivery_timing_and_intonation() -> void:
	var rin := VoiceProfile.for_speaker("rin")
	var plain := VoiceTone.new()
	var line := "今晚去碼頭，把盤拿出來。"
	var d := LineDelivery.build(line, "zh", rin, plain, &"dialogue")
	var comma := line.find("，")
	var step := d.times[1] - d.times[0]
	check(d.times[comma + 1] - d.times[comma] > step * 2.0, "a comma adds a pause after it")
	check(d.pitch[comma] <= LineDelivery.SILENT and d.pitch[0] > LineDelivery.SILENT, "punctuation is silent, characters speak")
	check(is_equal_approx(d.times[line.length() - 1] - d.times[line.length() - 2], step), "the closing full stop adds no pause")
	var question := VoiceTone.new()
	question.contour = "question"
	var asked := LineDelivery.build("你要去碼頭嗎", "zh", rin, question, &"dialogue")
	var told := LineDelivery.build("你要去碼頭嗎", "zh", rin, plain, &"dialogue")
	check(asked.pitch[5] > told.pitch[5] + 3.0 and asked.pitch[5] > asked.pitch[3], "a question rises at the end (%.1f vs %.1f)" % [asked.pitch[5], told.pitch[5]])
	var shout := VoiceTone.new()
	shout.volume = "shout"
	var whisper := VoiceTone.new()
	whisper.volume = "whisper"
	var loud := LineDelivery.build(line, "zh", rin, shout, &"dialogue")
	var soft := LineDelivery.build(line, "zh", rin, whisper, &"dialogue")
	check(loud.gain[2] > d.gain[2] + 4.0 and soft.gain[2] < d.gain[2] - 6.0, "shouting is louder and whispering softer")
	check(soft.duration > d.duration * 1.15 and loud.duration < d.duration, "whispers are slower and shouts faster")
	var bark := LineDelivery.build(line, "zh", rin, plain, &"bark")
	check(bark.duration < d.duration * 0.7, "combat calls are short and fast")
	var en := LineDelivery.build("Tonight you go to the dock warehouse and get the disk.", "en", rin, plain, &"dialogue")
	var zh := LineDelivery.build("今晚去碼頭倉庫把資料盤拿出來。", "zh", rin, plain, &"dialogue")
	check(absf(en.duration - zh.duration) < zh.duration * 0.6, "the same line takes a similar time in English and Chinese (%.2f / %.2f)" % [en.duration, zh.duration])
	var syllables := 0
	for i in en.text.length():
		if en.pitch[i] > LineDelivery.SILENT:
			syllables += 1
	check(syllables >= 10 and syllables <= 20, "English speaks per vowel group, not per letter (%d)" % syllables)
	var slow := LineDelivery.build(line, "zh", rin, plain, &"dialogue", 0)
	var fast := LineDelivery.build(line, "zh", rin, plain, &"dialogue", 2)
	check(slow.duration > d.duration and fast.duration < d.duration, "the text speed setting changes the pace")


## 每個角色的聲音數字分得開；音量對齊目標、不超過峰值。
func _test_synth_levels_and_distinct_voices() -> void:
	var samples := VoiceSynth.render(VoiceProfile.for_speaker("rin"), VoiceSynth.variant_spec(0))
	var peak := 0.0
	for v in samples:
		peak = maxf(peak, absf(v))
	check(absf(VoiceSynth.rms_db(samples) - VoiceSynth.TARGET_RMS_DB) < 0.5 and peak <= VoiceSynth.PEAK + 0.001, "a syllable sits at the target loudness with headroom")
	var bank := VoiceBank.get_bank(VoiceProfile.for_speaker("old_k"))
	check(bank.size() == VoiceSynth.VARIANTS and (bank[0] as AudioStreamWAV).get_length() > 0.1, "a speaker's bank has every syllable")
	var whisper := VoiceBank.get_bank(VoiceProfile.for_speaker("old_k"), true)
	check(whisper.size() == VoiceSynth.VARIANTS / 2, "whispers have their own breathy bank")
	var cast: Array[VoiceProfile] = []
	for id in ["rin", "old_k", "egret", "lamp", "ali", "linden", "su", "ye", "system"]:
		cast.append(VoiceProfile.for_speaker(id))
	var closest := INF
	for i in cast.size():
		for j in range(i + 1, cast.size()):
			var a := cast[i]
			var b := cast[j]
			# 距離：基頻差（半音）、共振峰差（%）、速度差、機器感差，各自換成相近的尺度。
			var distance := absf(12.0 * log(a.f0 / b.f0) / log(2.0)) + absf(a.formant - b.formant) * 40.0 + absf(a.rate - b.rate) * 10.0 + absf(a.machine - b.machine) * 10.0 + absf(a.breath - b.breath) * 8.0
			closest = minf(closest, distance)
	check(closest >= 2.0, "every pair of main voices differs (closest distance %.1f)" % closest)


## 略過時停聲、沒有推進（暫停）時停聲、兩個人同時說話兩邊都響。
func _test_speech_stops_and_overlaps() -> void:
	var a := LineSpeech.new()
	var b := LineSpeech.new()
	runner.add_child(a)
	runner.add_child(b)
	a.begin("小鬼，今晚去碼頭倉庫，把保險箱裡那片資料盤拿出來。", "egret", VoiceTone.new(), &"dialogue", {"setting_speed": 1})
	b.begin("那老頭永遠在吃飯。", "old_k", VoiceTone.new(), &"bubble", {"setting_speed": 1})
	var both := false
	for i in 30:
		a.tick(0.03)
		b.tick(0.03)
		both = both or (a.is_speaking() and b.is_speaking())
		await runner.get_tree().process_frame
	check(both, "two people talking at once are both heard")
	a.finish()
	await runner.get_tree().create_timer(0.08, true, false, true).timeout
	check(not a.is_speaking() and a.is_text_complete() and a.revealed_count() == a.delivery.text.length(), "skipping shows the whole line and stops the voice")
	b.begin("外面的水又漲了，走路看著點喔。", "old_k", VoiceTone.new(), &"dialogue", {"setting_speed": 1})
	b.tick(0.05)
	b.tick(0.05)
	for i in 3:
		await runner.get_tree().process_frame
	check(not b.is_speaking() and not b.is_text_complete(), "a speaker that is not advanced (paused) goes quiet and keeps its place")
	var radio := LineSpeech.new()
	runner.add_child(radio)
	radio.begin("耳機聽得到嗎？", "lamp", VoiceTone.new(), &"radio", {"setting_speed": 1})
	check(radio.radio and radio._players[0].bus == LineSpeech.RADIO_BUS and AudioServer.get_bus_index(LineSpeech.RADIO_BUS) >= 0, "Lamp's voice goes through the earpiece filter bus")
	var instant := LineSpeech.new()
	runner.add_child(instant)
	instant.begin("立即出現。", "rin", VoiceTone.new(), &"dialogue", {"setting_speed": LineDelivery.SPEED_INSTANT})
	check(instant.instant_text and instant.is_text_complete() and instant.revealed_count() == 5, "instant text shows the whole line at once")
	var silent := LineSpeech.new()
	runner.add_child(silent)
	silent.begin("封條還在，沒有人動過。", "label", VoiceTone.new(), &"dialogue", {"setting_speed": 1})
	silent.tick(0.5)
	check(not silent.is_speaking() and silent.delivery != null, "unvoiced readers keep the reveal timing without a voice")
	for node in [a, b, radio, instant, silent]:
		node.queue_free()


## 字出現時不跳行：淡入到一半與全部出現時每個字在同一行；減少介面動態時不位移不漸。
func _test_reveal_keeps_line_breaks() -> void:
	var label := RevealLabel.make(12)
	label.custom_minimum_size = Vector2(160, 0)
	label.size = Vector2(160, 40)
	runner.add_child(label)
	var speech := LineSpeech.new()
	runner.add_child(speech)
	var line := "Once you have it, leave by the warehouse's upper exit. That road runs straight to the drop locker."
	label.show_line(line)
	speech.begin(line, "", VoiceTone.new(), &"dialogue", {"setting_speed": 1, "language": "en"})
	speech.tick(0.6)
	label.follow(speech)
	await runner.get_tree().process_frame
	var partial: Array[int] = []
	for i in line.length():
		partial.append(label.get_character_line(i))
	check(label.visible_ratio > 0.1 and label.visible_ratio < 0.9 and not label.was_forced(), "the line is partly revealed")
	speech.finish()
	label.follow(speech)
	await runner.get_tree().process_frame
	var full: Array[int] = []
	for i in line.length():
		full.append(label.get_character_line(i))
	check(partial == full and label.get_line_count() >= 3, "words keep their line while appearing (%d lines)" % label.get_line_count())
	check(label.text == line and label.visible_ratio == 1.0 and label.is_revealed(), "the label keeps the plain line and ends fully shown")
	label.show_line(line)
	label.visible_ratio = 1.0
	check(label.was_forced(), "an outside full reveal is recognised")
	var before := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	label.show_line("減少動態。")
	check(label._fx.rise == 0.0 and label._fx.fade == 0.0, "reduce motion turns off the rise and the fade")
	Settings.set_reduce_ui_motion(before)
	# 句尾黏住的字：可見字數跟著說話的時鐘走，最後一個字出現前不會提早露出。
	var joined := "聽老K說需要什麼，再到浴室幫他。"
	label.show_line(joined)
	speech.begin(joined, "", VoiceTone.new(), &"dialogue", {"setting_speed": 1, "language": "zh"})
	var steps_match := true
	for frame in 2000:
		speech.tick(1.0 / 60.0)
		label.follow(speech)
		if speech.is_text_complete():
			break
		steps_match = steps_match and label.get_parsed_text().left(label.visible_characters).replace(UiKit.WORD_JOINER, "") == joined.left(speech.revealed_count())
	check(steps_match and label.is_revealed() and label.get_parsed_text().replace(UiKit.WORD_JOINER, "") == joined, "a line with a kept tail still appears character by character")
	label.queue_free()
	speech.queue_free()


## 遊戲裡每句算出來的音檔名和配音清單（tsv）一致；過場與對話、通訊、氣泡都拿得到。
func _test_runtime_names_match_vo_list() -> void:
	VoiceLines.reset()
	var checked := 0
	var wrong: Array[String] = []
	for chapter in ["ch1_kasa", "ch2_heron", "ch3_clearwater", "ch4_hollow"]:
		var path := "res://design/13-story-v2/vo/%s.tsv" % chapter
		if not FileAccess.file_exists(path):
			continue
		var rows := FileAccess.get_file_as_string(path).split("\n", false)
		var header := rows[0].trim_prefix("﻿").split("\t")
		var audio_col := header.find("音檔名")
		var scene_col := header.find("場景")
		var text_col := header.find("台詞")
		for r in range(1, rows.size()):
			var cells := rows[r].split("\t")
			var hit := VoiceLines.entry(chapter, cells[scene_col], cells[text_col])
			checked += 1
			if hit.get("audio", "") != cells[audio_col]:
				wrong.append("%s %s" % [chapter, cells[audio_col]])
	check(checked > 900 and wrong.is_empty(), "every line in the voice lists maps back to its audio name (%d): %s" % [checked, wrong.slice(0, 3)])
	var radio := Story.resolved_lines(&"ch1_g06_lamp")
	check(not radio.is_empty() and radio[0].get("vo") == "ch1_g06_lamp_01" and radio[0].get("chapter") == "ch1_kasa"
		and (radio[0].get("tone") as Dictionary).get("emotion") == "warm", "radio lines carry their audio name and tagged tone")
	var player := CutscenePlayer.new()
	player.scene_id = &"ch1_t_egret_1"
	var voice := player._voice_of({"speaker": "egret", "text": "小鬼，碼頭倉庫的保險箱裡有一片資料盤。妳今晚幫我拿出來，我給妳八百。"}, Story.speaker("egret"))
	check(voice.get("vo") == "ch1_t_egret_1_01" and voice.get("speaker") == "egret", "cutscene lines carry their audio name")
	player.free()


## 真人語音：放一個檔，那一句播檔、字跟著音檔長度；其他句照舊；拿掉後恢復；壞檔退回電子音。
func _test_voice_over_replacement() -> void:
	VoiceLines.reset()
	VoiceLines.vo_root = VO_ROOT
	var folder := VO_ROOT + "/zh/ch1_kasa"
	DirAccess.make_dir_recursive_absolute(folder)
	var fake := VoiceSynth.to_stream(PackedFloat32Array())
	var tone := PackedFloat32Array()
	tone.resize(VoiceSynth.MIX_RATE * 2)
	for i in tone.size():
		tone[i] = sin(float(i) * 0.05) * 0.2
	fake = VoiceSynth.to_stream(tone)
	fake.save_to_wav(folder + "/ch1_g06_lamp_01.wav")
	var lines := Story.resolved_lines(&"ch1_g06_lamp")
	var speech := LineSpeech.new()
	runner.add_child(speech)
	speech.say(lines[0], &"radio", true)
	check(speech._vo_active and speech._vo.playing and absf(speech.delivery.duration - 2.0 * 0.85) < 0.05,
		"a dropped-in voice file plays and the text follows its length (%.2f s)" % speech.delivery.duration)
	speech.say(lines[1], &"radio", true)
	check(not speech._vo_active and speech.delivery.duration < 1.0, "the next line without a file stays synthetic")
	DirAccess.remove_absolute(folder + "/ch1_g06_lamp_01.wav")
	VoiceLines.reset()
	VoiceLines.vo_root = VO_ROOT
	speech.say(lines[0], &"radio", true)
	check(not speech._vo_active, "removing the file brings the synthetic voice back")
	var broken := FileAccess.open(folder + "/ch1_g06_lamp_02.ogg", FileAccess.WRITE)
	broken.store_string("test_audio_voice_broken")
	broken.close()
	check(VoiceLines.vo_stream("ch1_kasa", "ch1_g06_lamp_02", "zh") == null, "a broken voice file falls back to the synthetic voice")
	DirAccess.remove_absolute(folder + "/ch1_g06_lamp_02.ogg")
	VoiceLines.reset()
	speech.queue_free()
	await runner.get_tree().process_frame


## 對話框：開口有聲音、按鍵整句出現且停聲；通訊框走耳機。
func _test_dialogue_layer_voice() -> void:
	var layer: DialogueLayer = Story._layer
	var lines: Array[Dictionary] = Story.resolved_lines(&"ch1_t_oldk_1")
	layer.start_cinematic(&"test_audio_voice_dialogue", lines)
	for i in 12:
		await runner.get_tree().process_frame
	check(layer._speech.delivery != null and layer._text.visible_ratio > 0.0 and layer._text.visible_ratio < 1.0, "the dialogue box reveals with the voice clock")
	check(layer._speech.is_speaking() or layer._speech._last_syllable > -INF, "the dialogue box speaks")
	layer.advance()
	await runner.get_tree().create_timer(0.08, true, false, true).timeout
	check(layer._text.visible_ratio == 1.0 and layer._cinematic_index == 0 and not layer._speech.is_speaking(), "the first press shows the line and stops the voice")
	layer.finish_cinematic()
	await runner.get_tree().process_frame


## 放進 audio/vo/ 的真人語音檔名都對得到配音清單的音檔名（打錯字的檔永遠不會被播到）。
func _test_voice_over_files_are_named() -> void:
	var stray: Array[String] = []
	var root := "res://audio/vo"
	if not DirAccess.dir_exists_absolute(root):
		check(true, "no voice-over files yet")
		return
	for lang in DirAccess.get_directories_at(root):
		for chapter in DirAccess.get_directories_at(root.path_join(lang)):
			for file in DirAccess.get_files_at(root.path_join(lang).path_join(chapter)):
				if not file.get_extension() in VoiceLines.EXTENSIONS:
					continue
				var known := false
				var listed := VoiceLines._chapter(chapter)
				for scene: String in listed:
					for hit: Array in (listed[scene] as Dictionary).values():
						known = known or hit[0] == file.get_basename()
				if not known:
					stray.append("%s/%s/%s" % [lang, chapter, file])
	check(stray.is_empty(), "every voice-over file matches an audio name in the voice lists: %s" % [stray])


## 每格的成本：一句長句從頭到尾的推進＋文字更新（不含繪製），印出來寫在票上；開口時算時間表一次。
func _test_reveal_cost() -> void:
	var label := RevealLabel.make(12)
	label.size = Vector2(500, 60)
	runner.add_child(label)
	var speech := LineSpeech.new()
	runner.add_child(speech)
	var text := "拿到之後走樓上的出口，出去就會看到一個交接櫃。妳把盤放進去就好，不要帶著它到處跑。"
	label.show_line(text)
	speech.begin(text, "egret", VoiceTone.new(), &"dialogue", {"setting_speed": 0, "language": "zh"})
	var frames := 0
	var started := Time.get_ticks_usec()
	while not speech.is_text_complete() and frames < 2000:
		speech.tick(1.0 / 60.0)
		label.follow(speech)
		frames += 1
	var per_frame := float(Time.get_ticks_usec() - started) / maxf(1.0, float(frames))
	started = Time.get_ticks_usec()
	for i in 100:
		LineDelivery.build(text, "zh", VoiceProfile.for_speaker("egret"), VoiceTone.new(), &"dialogue")
	var per_line := float(Time.get_ticks_usec() - started) / 100.0
	print("VOICE_BENCH per_frame_us=%.1f frames=%d build_line_us=%.1f" % [per_frame, frames, per_line])
	check(per_frame < 300.0 and per_line < 2000.0, "speaking costs little per frame (%.0f µs) and per line (%.0f µs)" % [per_frame, per_line])
	speech.stop()
	label.queue_free()
	speech.queue_free()
