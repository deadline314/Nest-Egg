extends SceneTree
## 把聲音實驗室「角色說話」的每一句離線算成 WAV（和遊戲裡同一份時鐘、同一套音節與變調，不經過音效卡），
## 給 tools/audio/voice_report.py 量基頻、音域、速度並畫頻譜圖（NE-540）。耳機的句子在報告裡套濾波。
## 用法：godot --headless --path . -s res://tools/voice_render.gd -- --out=<絕對資料夾>

const FPS := 60.0
const Demo := preload("res://tools/sound_lab/voice_demo.gd")


func _init() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	if out.is_empty():
		push_error("[VoiceRender] 要給 --out=<資料夾>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	var meta: Array = []
	for i in Demo.LINES.size():
		var row: Array = Demo.LINES[i]
		var speaker := str(row[0])
		var tone := VoiceTone.from_dict(row[2])
		var kind := StringName(str(row[3]))
		var profile := VoiceProfile.for_speaker(speaker, speaker == "voice")
		var samples := render(str(row[1]), profile, tone, kind)
		var file := "%02d_%s.wav" % [i, speaker]
		VoiceSynth.to_stream(samples).save_to_wav(out.path_join(file))
		meta.append({"file": file, "speaker": speaker, "text": row[1], "kind": row[3], "radio": kind == &"radio" or profile.channel == "radio",
			"f0": profile.f0, "range": profile.range_st, "rate": profile.rate, "formant": profile.formant, "machine": profile.machine, "breath": profile.breath,
			"tone": tone.to_dict()})
	var f := FileAccess.open(out.path_join("voices.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, " "))
	f.close()
	print("[VoiceRender] %d 句寫到 %s" % [meta.size(), out])
	quit(0)


## 一句話的聲音：照 LineSpeech 的規則（每格推進、音節最短間隔、跳過一格內擠在一起的字）把音節變調後疊起來。
static func render(text: String, profile: VoiceProfile, tone: VoiceTone, kind: StringName) -> PackedFloat32Array:
	var d := LineDelivery.build(text, "zh", profile, tone, kind, 1)
	var bank := VoiceSynth.render_bank(profile, tone.volume == "whisper")
	var out := PackedFloat32Array()
	out.resize(int((d.duration + 0.6) * VoiceSynth.MIX_RATE))
	var clock := 0.0
	var next := 0
	var last := -INF
	var n := text.length()
	while next < n:
		clock += 1.0 / FPS
		while next < n and d.times[next] <= clock:
			var i := next
			next += 1
			if d.pitch[i] <= LineDelivery.SILENT + 1.0 or clock - last < d.min_gap:
				continue
			if next < n and d.times[next] <= clock and d.pitch[next] > LineDelivery.SILENT + 1.0:
				continue
			_mix(out, bank[d.variant[i] % bank.size()], int(clock * VoiceSynth.MIX_RATE), pow(2.0, d.pitch[i] / 12.0), db_to_linear(d.gain[i]))
			last = clock
	return out


static func _mix(out: PackedFloat32Array, stream: AudioStreamWAV, at: int, ratio: float, gain: float) -> void:
	var data := stream.data
	var count := data.size() / 2
	var pos := 0.0
	var k := at
	while pos < count - 1 and k < out.size():
		var j := int(pos)
		var frac := pos - float(j)
		var a := float(data.decode_s16(j * 2)) / 32767.0
		var b := float(data.decode_s16(j * 2 + 2)) / 32767.0
		out[k] += lerpf(a, b, frac) * gain
		pos += ratio
		k += 1
