class_name SoundLabScenario
extends ScenarioBase
## 截圖情境（NE-166、NE-576）：開音效實驗室，拍主流程（聽、標記、備註、篩選）、畫面舞台、換彈時間軸與其他分頁。
## 用法：screenshot.tscn -- --out=<資料夾> --scenario=sound_lab [--size=寬x高]

const DOC := "user://scenario_placements.md"
const LAYOUT := "user://scenario_layout.cfg"
const REVIEW := "user://scenario_review.json"


var lab: SoundLab


func run() -> void:
	# 實驗室用視窗的實際解析度（獨立開啟時它自己會這樣設），文字才讀得清楚。
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	lab = SoundLab.new()
	lab.doc_path = DOC
	lab.layout_path = LAYOUT
	lab.review_path = REVIEW
	_clean()
	DirAccess.copy_absolute(ProjectSettings.globalize_path(PlacementDoc.PATH), ProjectSettings.globalize_path(DOC))
	add_child(lab)
	await lab.stage().wait_ready()
	await wait(1.0)
	var slots := lab.slots_tab
	# 主流程：兩個標可以、一個要再換並寫備註，停在第四個播放中。
	slots.open_slot("P-WPN-001")
	slots.handle_key(KEY_1)
	slots.handle_key(KEY_1)
	slots.handle_key(KEY_2)
	slots._note.text = "太薄，尾音太短"
	slots._submit_note()
	await wait(0.12)
	capture("lab_main")
	slots.play_active_in_stage()
	await wait(0.8)
	capture("lab_main_stage")
	lab.dock.stop()
	slots._result_tabs.current_tab = 1
	await wait(0.2)
	capture("lab_search")
	slots._result_tabs.current_tab = 2
	slots.list.set_show(SoundLabSlotList.Show.REDO)
	slots.select_slot(slots.list.shown[0])
	await wait(0.2)
	capture("lab_redo_details")
	slots.list.set_show(SoundLabSlotList.Show.ALL)
	# 新舊對照：換過的位置，切到舊的那一邊播放中。
	slots._result_tabs.current_tab = 0
	await _capture_old("P-WPN-006", "lab_old_new")
	# 情境：手槍換彈執行中，時間軸展開。
	lab.tabs.current_tab = lab.tabs.get_tab_idx_from_control(lab.scenes_tab)
	lab.scenes_tab.select_scene("wpn_reload_pistol")
	lab.dock.play_scene("wpn_reload_pistol")
	await wait(0.9)
	capture("lab_scenes_reload")
	lab.dock.stop()
	for entry: Array in [[lab.live_tab, "lab_live"], [lab.music_tab, "lab_music"], [lab.mixer_tab, "lab_mixer"], [lab.voice_tab, "lab_voice"]]:
		lab.tabs.current_tab = lab.tabs.get_tab_idx_from_control(entry[0])
		if entry[0] == lab.music_tab:
			lab.music_tab.select_cue("calm_rooftop")
		await wait(0.3)
		capture(entry[1])
	# 雨聲放最後：它換了光影，之後的情境要先重建場地。
	lab.tabs.current_tab = lab.tabs.get_tab_idx_from_control(slots)
	await _capture_old("P-AMB-001", "lab_old_new_rain")
	await lab.open_apply_panel()
	await wait(0.3)
	capture("lab_apply")
	_clean()
	await finish()


func _capture_old(slot_id: String, file: String) -> void:
	lab.slots_tab.open_slot(slot_id)
	lab.slots_tab.play_active_in_stage()
	await wait(0.6)
	lab.dock.stop()
	lab.slots_tab.deck.play("old")
	await wait(0.12)
	capture(file)
	lab.slots_tab.deck.stop()


func _clean() -> void:
	for path: String in [DOC, LAYOUT, REVIEW]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
