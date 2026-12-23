class_name SoundLabMusicTab
extends HBoxContainer
## 實驗室分頁：音樂與環境音。左欄列出所有曲子；中欄播放選中的那首、跳到結尾前幾秒聽迴圈接縫、調音量與淡入淡出，
## 下面是它的備選曲目，可試聽、選用（寫回位置清單文件）；右欄查某個光影區段與狀態會播哪首，並試聽那一區的環境音。

const SEAM_LEAD := 5.0
const STATE_NAMES := {"calm": "平靜", "safe": "安全區", "combat": "戰鬥", "boss": "頭目", "boss_2": "頭目第二階段", "boss_3": "頭目第三階段"}
## 光影設定 id → 中文名稱。
const ZONE_NAMES_PATH := "res://tools/sound_lab/zone_names.json"

var lab: SoundLab
var _cue_list: ItemList
var _candidate_list: ItemList
var _candidate_note: Label
var _note_base := ""
var _sting_row: HBoxContainer
var _start_spin: SpinBox
var _info: Label
var _zone: OptionButton
var _state: OptionButton
var _resolved: Label
var _ambience_zone: OptionButton
var _ambience_info: Label
var _volume: HSlider
var _title: Label
var _track: Label
var _cue_volume: HSlider
var _fade_in: HSlider
var _fade_out: HSlider


func _init(p_lab: SoundLab) -> void:
	lab = p_lab


func _ready() -> void:
	add_theme_constant_override(&"separation", 24)
	_cue_list = ItemList.new()
	_cue_list.custom_minimum_size = Vector2(270, 0)
	_cue_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cue_list.tooltip_text = "雙擊播放"
	_cue_list.item_selected.connect(func(_i: int) -> void: _load_cue_values())
	_cue_list.item_activated.connect(func(_i: int) -> void: play_selected())
	add_child(_cue_list)
	for cue: Variant in Music.cue_ids():
		_cue_list.add_item(str(slot_for_cue(str(cue)).get("name", cue)))
		_cue_list.set_item_metadata(_cue_list.item_count - 1, str(cue))
		_cue_list.set_item_tooltip(_cue_list.item_count - 1, str(cue))
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(middle)
	_build_player(middle)
	_build_candidates(middle)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(300, 0)
	add_child(right)
	_build_simulator(right)
	if _cue_list.item_count > 0:
		_cue_list.select(0)
		_load_cue_values()


func _build_player(box: Control) -> void:
	_title = SoundLabTheme.heading("")
	box.add_child(_title)
	_track = SoundLabTheme.paragraph("")
	box.add_child(_track)
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_child(SoundLabTheme.button("▶ 播放", play_selected, "播放這首曲子", SoundLabTheme.PRIMARY))
	row.add_child(_button("聽接縫", seek_to_seam, "從結尾前 5 秒開始播"))
	row.add_child(_button("停止", func() -> void: Music.stop(0.5), "淡出停止"))
	_info = SoundLabTheme.paragraph("")
	_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_info)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override(&"h_separation", 12)
	grid.add_theme_constant_override(&"v_separation", 6)
	box.add_child(grid)
	_cue_volume = _slider(grid, "音量", -24.0, 12.0, 0.5, "%+.1f dB", "拖動立刻改變音量")
	_fade_in = _slider(grid, "淡入", 0.0, 10.0, 0.1, "%.1f 秒", "淡入的秒數")
	_fade_out = _slider(grid, "淡出", 0.0, 10.0, 0.1, "%.1f 秒", "淡出的秒數")
	_volume = _slider(grid, "試聽音量", -24.0, 6.0, 0.5, "%+.1f dB", "只改現在播放的音量，不存檔")
	row = HBoxContainer.new()
	box.add_child(row)
	row.add_child(_button("看差異", func() -> void: save_cue(true), "列出和資料檔不同的數值"))
	row.add_child(_button("儲存", func() -> void: save_cue(false), "寫進資料檔"))
	for slider: HSlider in [_cue_volume, _fade_in, _fade_out]:
		slider.value_changed.connect(func(_v: float) -> void: _apply_cue_values())
	_volume.value_changed.connect(func(v: float) -> void: Music.player().set_volume(v, 0.1))
	box.add_child(SoundLabTheme.rule())


func _build_candidates(box: Control) -> void:
	box.add_child(SoundLabTheme.section("備選曲目"))
	_candidate_note = SoundLabTheme.paragraph("")
	box.add_child(_candidate_note)
	_candidate_list = ItemList.new()
	_candidate_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_candidate_list.tooltip_text = "雙擊試聽前 60 秒"
	_candidate_list.item_activated.connect(func(_i: int) -> void: audition_candidate())
	_candidate_list.item_selected.connect(func(_i: int) -> void: _update_note())
	box.add_child(_candidate_list)
	_sting_row = HBoxContainer.new()
	_sting_row.visible = false
	box.add_child(_sting_row)
	_sting_row.add_child(SoundLabTheme.label("從第幾秒開始"))
	_start_spin = SpinBox.new()
	_start_spin.min_value = 0.0
	_start_spin.max_value = 600.0
	_start_spin.step = 0.5
	_start_spin.tooltip_text = "短曲從原曲的這一秒開始取"
	_start_spin.value_changed.connect(func(_v: float) -> void: _update_note())
	_sting_row.add_child(_start_spin)
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_child(_button("試聽", audition_candidate, "播放選中的備選曲目"))
	row.add_child(_button("選用", pick_candidate, "把這首曲子換成選中的"))
	row.add_child(_button("停止試聽", func() -> void: lab.audition.stop(), "停止備選曲目"))


func _build_simulator(box: Control) -> void:
	box.add_child(SoundLabTheme.section("這個狀態會播哪首"))
	_zone = OptionButton.new()
	_zone.tooltip_text = "選地圖上的區域"
	_fill_zones(_zone)
	box.add_child(_zone)
	_state = OptionButton.new()
	_state.tooltip_text = "選遊戲狀態"
	for state in Music.STATES:
		_state.add_item(STATE_NAMES.get(str(state), str(state)))
	box.add_child(_state)
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_child(_button("查詢", simulate, "找出會播的曲子"))
	row.add_child(_button("查詢並播放", func() -> void: simulate(true), "找到後直接播放"))
	_resolved = SoundLabTheme.paragraph("", SoundLabTheme.ink(), SoundLabTheme.BODY)
	box.add_child(_resolved)
	box.add_child(SoundLabTheme.rule())
	box.add_child(SoundLabTheme.section("環境音"))
	_ambience_zone = OptionButton.new()
	_ambience_zone.tooltip_text = "選地圖上的區域"
	_fill_zones(_ambience_zone)
	box.add_child(_ambience_zone)
	row = HBoxContainer.new()
	box.add_child(row)
	row.add_child(_button("▶ 播放", play_ambience, "播放這一區的環境音"))
	row.add_child(_button("停止", func() -> void: Ambience.stop_all(0.5), "淡出停止"))
	_ambience_info = SoundLabTheme.paragraph("")
	box.add_child(_ambience_info)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		show_now_playing()


## 一列「名稱、滑桿、數值」。
func _slider(grid: GridContainer, title: String, low: float, high: float, step: float, format: String, tip: String) -> HSlider:
	grid.add_child(SoundLabTheme.label(title))
	var slider := SoundLabTheme.slider(low, high, step, tip)
	var value := SoundLabTheme.label("")
	value.custom_minimum_size = Vector2(76, 0)
	slider.set_value_no_signal(clampf(0.0, low, high))
	value.text = format % slider.value
	slider.value_changed.connect(func(v: float) -> void: value.text = format % v)
	slider.set_meta(&"refresh", func() -> void: value.text = format % slider.value)
	grid.add_child(slider)
	grid.add_child(value)
	return slider


func _load_cue_values() -> void:
	_fill_candidates()
	var def := Music.cue_def(StringName(selected_cue()))
	var track_id := str(def.get("track", ""))
	_title.text = str(slot_for_cue(selected_cue()).get("name", selected_cue()))
	_track.text = "%s，來自 %s" % [track_id, Music.track_def(StringName(track_id)).get("pack", "未登記的來源")]
	for pair: Array in [[_cue_volume, "volume_db", 0.0], [_fade_in, "fade_in", 1.5], [_fade_out, "fade_out", 1.5]]:
		(pair[0] as HSlider).set_value_no_signal(float(def.get(pair[1], pair[2])))
		(pair[0] as HSlider).get_meta(&"refresh").call()


## 拖動滑桿：立刻改記憶體中的 cue 資料（下一次播放生效；正在播這個 cue 的音量也跟著動）。
func _apply_cue_values() -> void:
	var cue := selected_cue()
	var def: Variant = Music._cues.get(cue)
	if typeof(def) != TYPE_DICTIONARY:
		return
	(def as Dictionary)["volume_db"] = _cue_volume.value
	(def as Dictionary)["fade_in"] = _fade_in.value
	(def as Dictionary)["fade_out"] = _fade_out.value
	if Music.current_cue() == StringName(cue):
		var track := Music.track_def(StringName(str((def as Dictionary).get("track", ""))))
		Music.player().set_volume(_cue_volume.value + float(track.get("volume_db", 0.0)), 0.1)
	lab.notify("「%s」音量 %+.1f dB、淡入 %.1f、淡出 %.1f 秒，還沒存。" % [_title.text, _cue_volume.value, _fade_in.value, _fade_out.value])


func save_cue(dry_run: bool) -> Dictionary:
	var cue := selected_cue()
	if cue.is_empty():
		lab.notify("先選一首曲子。")
		return {}
	var changes := [
		{"path": ["cues", cue, "volume_db"], "value": _cue_volume.value},
		{"path": ["cues", cue, "fade_in"], "value": _fade_in.value},
		{"path": ["cues", cue, "fade_out"], "value": _fade_out.value}]
	var result := AudioDataWriter.apply(Music.PATH, changes, dry_run)
	if not (result["errors"] as PackedStringArray).is_empty():
		lab.notify("沒有寫入：" + "；".join(result["errors"]))
	elif (result["diff"] as PackedStringArray).is_empty():
		lab.notify("和資料檔一樣，沒有差異")
	else:
		lab.notify(("（預覽）" if dry_run else "已儲存，備份在 %s：" % result["backup"]) + "；".join(result["diff"]))
	return result


func selected_cue() -> String:
	var picked := _cue_list.get_selected_items()
	return str(_cue_list.get_item_metadata(picked[0])) if not picked.is_empty() else ""


func select_cue(cue: String) -> void:
	for i in _cue_list.item_count:
		if str(_cue_list.get_item_metadata(i)) == cue:
			_cue_list.select(i)
			_load_cue_values()


## 選中 cue 的曲子對應的位置登記（BGM 域、target 是曲目 id）；沒有登記回傳空字典。
func slot_for_cue(cue: String) -> Dictionary:
	var track := str(Music.cue_def(StringName(cue)).get("track", ""))
	for slot: Dictionary in lab.catalog.slots_in("BGM"):
		if str(slot["target"]) == track:
			return slot
	return {}


## 這個 cue 的備選曲目編號（不論有沒有預聽檔）。
func candidate_ids(cue: String) -> PackedStringArray:
	var result := PackedStringArray()
	for aid: String in slot_for_cue(cue).get("candidates", []):
		result.append(aid)
	return result


## 預聽檔補齊後重新列出備選曲目。
func refresh() -> void:
	_fill_candidates()


func _fill_candidates() -> void:
	_candidate_list.clear()
	var cue := selected_cue()
	var slot := slot_for_cue(cue)
	if slot.is_empty():
		_candidate_note.text = "這首曲子沒有位置登記，所以沒有備選。"
		return
	var planned := lab.doc.planned(str(slot["id"]))
	var sting := is_sting(slot)
	_sting_row.visible = sting
	if sting:
		_start_spin.set_value_no_signal(lab.doc.planned_start(str(slot["id"])))
	var hidden := 0
	for aid in candidate_ids(cue):
		if not lab.catalog.has_preview(aid):
			hidden += 1
			continue
		var tag := "（目前）" if (slot["current"] as Array).has(aid) else ""
		var taken := range_text(aid, lab.doc.planned_start(str(slot["id"]))) if sting and planned.has(aid) else ""
		_candidate_list.add_item("%s%s%s%s" % ["★ " if planned.has(aid) else "", tag, lab.asset_line(aid), taken])
		_candidate_list.set_item_metadata(_candidate_list.item_count - 1, aid)
		var a := lab.catalog.asset(aid)
		_candidate_list.set_item_tooltip(_candidate_list.item_count - 1, "%s／%s
%s" % [a.get("pack", ""), a.get("file", ""), a.get("desc", "")])
	_note_base = "%d 首可以試聽" % _candidate_list.item_count
	if hidden > 0:
		_note_base += "，還有 %d 首沒有預聽檔" % hidden
	_update_note()


## 備選說明；短曲位置多一句「選中曲目會取用的範圍」。
func _update_note() -> void:
	var text := _note_base
	if _sting_row.visible:
		var aid := selected_candidate()
		var taken := range_text(aid, _start_spin.value) if not aid.is_empty() else ""
		text += "；短曲取用範圍：" + (taken.trim_prefix("（").trim_suffix("）") if not taken.is_empty() else "先選一首曲子")
	_candidate_note.text = text


static func is_sting(slot: Dictionary) -> bool:
	return str(slot.get("target", "")).ends_with("_sting")


## 短曲從 start 秒起取用的範圍，例如「（取第 30–42 秒）」；曲子不比取用長度長就是整首，回傳空字串。
func range_text(asset_id: String, start: float) -> String:
	var length := float(lab.catalog.asset(asset_id).get("dur", 0.0))
	if length <= PlacementDoc.STING_SECONDS and start <= 0.0:
		return ""
	return "（取第 %s–%s 秒）" % [PlacementDoc.seconds_text(start), PlacementDoc.seconds_text(minf(length, start + PlacementDoc.STING_SECONDS))]


func selected_candidate() -> String:
	var picked := _candidate_list.get_selected_items()
	return str(_candidate_list.get_item_metadata(picked[0])) if not picked.is_empty() else ""


func audition_candidate() -> bool:
	var aid := selected_candidate()
	if aid.is_empty():
		lab.notify("先選一首備選曲目。")
		return false
	Music.stop(0.3)
	if _sting_row.visible:
		return lab.audition_asset(aid, _start_spin.value, PlacementDoc.STING_SECONDS)
	return lab.audition_asset(aid)


## 把選中的備選曲目設成這個位置的預計使用（只改位置清單文件那一格）。
func pick_candidate() -> bool:
	var aid := selected_candidate()
	var slot := slot_for_cue(selected_cue())
	if aid.is_empty() or slot.is_empty():
		lab.notify("先選一首備選曲目。")
		return false
	var start := _start_spin.value if is_sting(slot) else 0.0
	if not lab.doc.set_planned(str(slot["id"]), PackedStringArray([aid]), start):
		lab.notify("沒有寫進位置清單文件（%s），原因在執行紀錄裡。" % slot["id"])
		return false
	lab.notify("%s：挑了 %s%s" % [slot["name"], aid, range_text(aid, start) if is_sting(slot) else ""])
	lab.slots_tab.list.update_slot(str(slot["id"]))
	lab.update_progress()
	_fill_candidates()
	return true


func play_selected() -> bool:
	var cue := selected_cue()
	if cue.is_empty():
		lab.notify("先選一首曲子。")
		return false
	var played := Music.play_cue(StringName(cue), true)
	lab.notify("播放「%s」" % _title.text if played else "放不出「%s」，原因在執行紀錄裡。" % _title.text)
	return played


## 把正在播的音樂跳到結尾前幾秒，聽迴圈接縫。
func seek_to_seam() -> bool:
	var stream := Music.player().current_stream()
	if stream == null or not Music.is_playing():
		lab.notify("先播放一首曲子。")
		return false
	Music.player().seek(maxf(0.0, stream.get_length() - SEAM_LEAD))
	lab.notify("跳到結尾前 %.0f 秒。" % SEAM_LEAD)
	return true


func show_now_playing() -> void:
	if not Music.is_playing() or Music.player().current_stream() == null:
		_info.text = ""
		return
	_info.text = "正在播 %s　%.0f／%.0f 秒" % [slot_for_cue(str(Music.current_cue())).get("name", Music.current_cue()), Music.player().playback_position(), Music.player().current_stream().get_length()]


func simulate(play := false) -> StringName:
	var cue := Music.resolve_cue(&"", StringName(str(_zone.get_selected_metadata())), StringName(str(Music.STATES[_state.selected])), true)
	_resolved.text = str(slot_for_cue(str(cue)).get("name", cue)) if cue != &"" else "沒有音樂"
	if play and cue != &"":
		Music.play_cue(cue)
	return cue


func play_ambience() -> void:
	var zone := StringName(str(_ambience_zone.get_selected_metadata()))
	Ambience.set_zone(zone)
	var names := PackedStringArray()
	var sound_names := {}
	for slot: Dictionary in lab.catalog.slots_in("AMB"):
		sound_names[str(slot["target"])] = str(slot["name"])
	for layer: Dictionary in Ambience.layers_for(zone):
		names.append("%s（%+.0f dB）" % [sound_names.get(str(layer.get("sound", "")), layer.get("sound", "")), float(layer.get("volume_db", 0.0))])
	_ambience_info.text = "、".join(names) if not names.is_empty() else "這一區沒有環境音。"


## 區域選單：顯示中文名稱，光影設定的 id 放在 metadata 與滑鼠說明；沒登記名稱的顯示 id。
func _fill_zones(option: OptionButton) -> void:
	var names: Dictionary = AudioData.read_root(ZONE_NAMES_PATH, "SoundLab", PackedStringArray(["zones"])).get("zones", {})
	for zone in _zone_ids():
		option.add_item(str(names.get(zone, zone)))
		option.set_item_metadata(option.item_count - 1, zone)
		option.set_item_tooltip(option.item_count - 1, zone)


func _zone_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for file in DirAccess.get_files_at("res://data/lighting"):
		if file.ends_with(".tres"):
			ids.append(file.trim_suffix(".tres"))
	ids.sort()
	return ids


func _button(text: String, action: Callable, tip: String) -> Button:
	return SoundLabTheme.button(text, action, tip)
