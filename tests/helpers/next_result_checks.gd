extends RefCounted
## 章末畫面播過之後，下一個結果存得進去 (ST-85)：真的 Main 存檔、讀回來，再跟真的人物互動，由正式的結果流程寫檔。
## 沒登記的旗標會讓整份結果被拒；旗標由遊戲自己寫，這裡不代寫。

class SaveMain extends "res://game/main.gd":
	func _ready() -> void:
		pass


## person：互動的對象；choice：對話停在選項時選第幾個（-1＝沒有選項）；flag：存檔裡要出現的結果。
static func run(s: TestSuite, level: Level, person: StringName, choice: int, flag: StringName, carried: StringName) -> void:
	var before_auto := Story.auto_skip
	var before_owner: Node = Story.result_completion
	var before_save := GameState.story_autosave
	Story.auto_skip = false
	GameState.story_autosave = false
	Story.reset_active_presentation(&"test_setup")
	var directory := "user://st85-next-result"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var main := SaveMain.new()
	main._active_run = true
	main._screen = level
	main._level_path = level.data.resource_path
	main._run_store = RunSaveStore.new(directory.path_join("%s.json" % level.data.id))
	main._run_store.validator = RunSnapshot.prepare
	var owner := preload("res://game/story_result_completion.gd").new()
	owner.main = main
	main._result_completion = owner
	main.add_child(owner)
	s.runner.get_tree().root.add_child(main)
	s.check(main._run_store.write(RunSnapshot.capture(main._level_path, level.run_snapshot()), true), "%s: the save after the end card is written" % level.data.id)
	var loaded := main._run_store.read()
	s.check(loaded.get("story", {}).get("flags", {}).get(String(carried)) == true, "%s: that save remembers %s" % [level.data.id, carried])
	RunSnapshot.apply(loaded, false)
	var actor: NpcActor
	for node: Node in level._entities.get_children():
		if node is NpcActor and node.data.id == person and node.is_present():
			actor = node
	s.check(actor != null and not GameState.has_flag(flag), "%s: %s is there to be asked" % [level.data.id, person])
	if actor != null:
		actor._talk()
		var give_up := Time.get_ticks_msec() + 90000   # 用秒數算：快的機器幾秒就跑完幾千格，對話還沒走完
		var i := -1
		while Time.get_ticks_msec() < give_up:
			i += 1
			var player: CutscenePlayer = Story._player if is_instance_valid(Story._player) else null
			if is_instance_valid(owner._prompt) or (not actor._talking and i > 5):
				break
			if player != null and player.choice_active():
				player.choose(choice)
			elif choice < 0 and player != null and player.is_running() and not player.skipping and i % 30 == 20:   # 有選項的確認場景跳過就是取消，要一句一句按
				Story.skip_cinematic()
			elif player != null and player.is_running() and player._dialogue.visible:
				player._dialogue.complete()
				player._advance_requested = true
			await s.frames(1)
		s.check(not is_instance_valid(owner._prompt) and main._run_store.read().get("story", {}).get("flags", {}).get(String(flag)) == true,
				"%s: after the end card %s can still be saved" % [level.data.id, flag])
	Story.reset_active_presentation(&"test_cleanup")
	main._screen = null
	main.queue_free()
	await s.frames(2)
	Story.result_completion = before_owner if is_instance_valid(before_owner) else null
	Story.auto_skip = before_auto
	GameState.story_autosave = before_save
