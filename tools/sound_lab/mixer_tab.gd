class_name SoundLabMixerTab
extends ScrollContainer
## 實驗室分頁四：混音與診斷。各匯流排的音量與靜音（和設定頁同一份）、即時音量表、同時發聲數與被丟棄數、
## 音效來源統計（檔案或合成音）、缺檔與缺預聽檔的數量。

var lab: SoundLab
var _meters: Dictionary = {}
var _diag: Label
var _refresh_left := 0.0


func _init(p_lab: SoundLab) -> void:
	lab = p_lab
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED


func _ready() -> void:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(box)
	box.add_theme_constant_override(&"separation", 14)
	for entry in Settings.AUDIO_BUSES:
		var bus: StringName = entry["bus"]
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 16)
		box.add_child(row)
		var label := SoundLabTheme.label(entry["label"])
		label.custom_minimum_size = Vector2(80, 0)
		row.add_child(label)
		var slider := SoundLabTheme.slider(0, 100, 5, entry["tooltip"])
		var percent := SoundLabTheme.label("")
		percent.custom_minimum_size = Vector2(48, 0)
		slider.value_changed.connect(func(v: float) -> void:
			percent.text = "%d%%" % int(v)
			Settings.set_volume(bus, v / 100.0))
		slider.set_value_no_signal(roundf(Settings.get_volume(bus) * 100.0))
		percent.text = "%d%%" % int(slider.value)
		row.add_child(slider)
		row.add_child(percent)
		var mute := CheckBox.new()
		mute.text = "靜音"
		mute.tooltip_text = "暫時靜音，不存檔"
		mute.toggled.connect(func(on: bool) -> void: AudioServer.set_bus_mute(AudioServer.get_bus_index(bus), on))
		row.add_child(mute)
		var meter := ProgressBar.new()
		meter.min_value = -60.0
		meter.max_value = 0.0
		meter.show_percentage = false
		meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		meter.custom_minimum_size = Vector2(240, 12)
		meter.tooltip_text = "現在的音量"
		row.add_child(meter)
		_meters[bus] = meter
	box.add_child(SoundLabTheme.rule())
	_diag = SoundLabTheme.paragraph("")
	box.add_child(_diag)
	update_diagnostics()


func _process(delta: float) -> void:
	for bus: StringName in _meters.keys():
		var index := AudioServer.get_bus_index(bus)
		if index >= 0:
			(_meters[bus] as ProgressBar).value = maxf(AudioServer.get_bus_peak_volume_left_db(index, 0), AudioServer.get_bus_peak_volume_right_db(index, 0))
	_refresh_left -= delta
	if _refresh_left <= 0.0 and is_visible_in_tree():
		_refresh_left = 0.5
		update_diagnostics()


func update_diagnostics() -> String:
	var counts: Dictionary = Sfx.source_counts()
	var missing_previews := 0
	for id: String in lab.catalog.assets.keys():
		missing_previews += 0 if lab.catalog.has_preview(id) else 1
	_diag.text = "同時發聲 %d／%d　被丟棄 %d　音效來源：檔案 %d、合成音 %d、載入失敗 %d　缺預聽檔 %d／%d" % [
			Sfx.voices_playing(), Sfx.VOICES, Sfx.dropped_count, int(counts["file"]), int(counts["synth"]), int(counts["failed"]), missing_previews, lab.catalog.assets.size()]
	return _diag.text
