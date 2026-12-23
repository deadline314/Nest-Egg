extends ScenarioBase
## 走完一般流程看不到的介面（NE-592）：主選單、難度、覆寫存檔、三種「先停下來處理」的畫面、閱讀文件、章末、結算、
## 第四章「最後一個週日」回憶。和 ui_pages、ui_samples、minigame 合起來就是全部的介面。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=ui_rest [--lang=en]

const Reader := preload("res://ui/inventory/document_reader.gd")
const Replay := preload("res://game/cutscene/local_replay/last_sunday.tscn")
const PROMPTS := {
	"radio_save": preload("res://ui/radio_save_prompt.gd"),
	"destination_save": preload("res://ui/destination_save_prompt.gd"),
	"controller": preload("res://ui/controller_recovery_prompt.gd"),
	"overwrite": preload("res://ui/run_overwrite_prompt.gd"),
}


func run() -> void:
	var original := preload("res://tools/scenarios/ui_clutter_scenario.gd").isolate_settings("user://ui-audit-settings.cfg")
	var menu := MainMenu.new()
	add_child(menu)
	await wait(1.6)
	capture("rest_menu")
	menu._show_page(menu._difficulty_page)
	menu._cards[1].grab_focus()
	await wait(0.6)
	capture("rest_difficulty")
	for id: String in PROMPTS:
		var prompt := (PROMPTS[id] as GDScript).new() as Control
		menu._ui.add_child(prompt)
		await wait(0.3)
		capture("rest_" + id)
		prompt.queue_free()
	menu._difficulty_page.hide()
	var reader := Reader.new()
	menu._ui.add_child(reader)
	var paper := load("res://data/story_items/ch4_original_ledger_copy.tres") as StoryItemData
	reader.show_document(paper.title_text(), paper.body_text())
	await wait(0.3)
	capture("rest_document")
	menu.queue_free()
	await settle(3)
	var victory := VictoryScreen.new()
	victory.chapter = &"ch1_kasa"
	add_child(victory)
	await wait(3.0)
	capture("rest_victory")
	victory.queue_free()
	await settle(3)
	await _sunday()
	await finish()
	Settings.use_storage(original)


func _sunday() -> void:
	var memory: CanvasLayer = Replay.instantiate()
	add_child(memory)
	for i in 600:
		await settle(1)
		if memory._beat == memory.Beat.PLACE_NOTE:
			break
	await wait(0.6)
	capture("rest_sunday_walk")
	await _walk(memory, memory._goal)
	capture("rest_sunday_prompt")
	memory._interact()
	await wait(0.6)
	capture("rest_sunday_talk")
	# 走完病房，看工廠那一半。
	for i in 12:
		if memory._beat == memory.Beat.WARD_EXIT:
			break
		memory._interact()
		await wait(0.3)
	await _walk(memory, memory._exit)
	memory._interact()
	for i in 600:
		await settle(1)
		if memory._beat == memory.Beat.RELEASE_LEVER:
			break
	await _walk(memory, memory._goal)
	capture("rest_sunday_factory")
	memory.queue_free()
	await settle(3)


func _walk(memory: CanvasLayer, target: Vector2) -> void:
	for i in 1800:
		if memory._stage.is_near(target):
			break
		memory._stage.advance_movement(signf(target.x - memory._stage.get_node("Egret").position.x), 1.0 / 60.0)
		await settle(1)
	await wait(0.4)
