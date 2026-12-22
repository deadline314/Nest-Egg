extends ScenarioBase
## 截圖情境（NE-540）：聲音實驗室的「角色說話」分頁，自動輪播中拍兩張（燈的通訊、老 K 的對話）。
## 用法：screenshot.tscn -- --out=<資料夾> --scenario=sound_lab_voice

func run() -> void:
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var lab := SoundLab.new()
	lab.doc_path = "user://scenario_placements.md"
	lab.review_path = "user://scenario_review.json"
	lab.layout_path = "user://scenario_layout.cfg"
	DirAccess.copy_absolute(ProjectSettings.globalize_path(PlacementDoc.PATH), ProjectSettings.globalize_path(lab.doc_path))
	add_child(lab)
	await lab.stage().wait_ready()
	lab.tabs.current_tab = lab.tabs.get_tab_idx_from_control(lab.voice_tab)
	await wait(0.5)
	lab.voice_tab.play_speaker("lamp")
	await wait(1.2)
	capture("lab_voice_lamp")
	lab.voice_tab.play_speaker("old_k")
	await wait(0.9)
	capture("lab_voice_old_k")
	lab.voice_tab.stop()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(lab.doc_path))
	await finish()
