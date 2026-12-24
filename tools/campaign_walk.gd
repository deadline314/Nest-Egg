extends Node
## 規則層的整場走查：godot --headless --path . res://tools/campaign_walk.tscn -- [--seeds=20] [--first=1] [--steps=250] [--skip|--esc] [--quests] [--goal=旗標] [--journal]
## --quests：只照主線任務的標記走，列出指引斷掉的地方。--skip：開著「略過過場動畫」；--esc：一半的過場按 Esc。
## 每個種子從新遊戲開始亂走 steps 步，再把到得了的地方做完，看走不走得到 goal。走法與限制見 tests/helpers/campaign_walk.gd。

const GOAL := &"ch6_counter_care_done"


func _ready() -> void:
	var seeds := int(_value("--seeds=", "20"))
	var first := int(_value("--first=", "1"))
	var steps := int(_value("--steps=", "250"))
	var goal := StringName(_value("--goal=", String(GOAL)))
	var failed := 0
	var silent: Dictionary[String, int] = {}
	var gaps: Dictionary[String, int] = {}
	var endings: Dictionary[String, int] = {}
	for walk_seed in range(first, first + seeds):
		var walk := CampaignWalk.new()
		walk.viewing = CampaignWalk.Viewing.SETTING if _has("--skip") else CampaignWalk.Viewing.ESC if _has("--esc") else CampaignWalk.Viewing.WATCH
		walk.begin(walk_seed)
		var ok := false
		if _has("--quests"):
			ok = walk.follow_quests(goal)
			for gap: String in walk.guidance:
				gaps[gap] = gaps.get(gap, 0) + 1
		else:
			walk.wander(steps, goal)
			ok = walk.finish(goal)
		var ending := "%s／%s" % [GameState.get_flag(&"ch6_roof_end", "還沒到"), "轉接" if walk.has(&"ali_call_relayed") else "留線"]
		if ok:
			endings[ending] = endings.get(ending, 0) + 1
		for key: String in walk.silent:
			silent[key] = silent.get(key, 0) + 1
		if ok and walk.problems.is_empty() and not _has("--journal"):
			continue
		failed += 0 if ok else 1
		print("[seed %d] %s，停在 %s，信用點 %d" % [walk_seed, "到得了" if ok else "卡住", walk.level.get_file(), Progression.credits])
		for problem in walk.problems.slice(0, 6):
			print("  問題：", problem)
		if not ok:
			print("  還沒做完的主線：", walk.open_main_steps())
		if _has("--journal") or not ok:
			print("  最後幾步：", " / ".join(walk.journal.slice(-3000 if _has("--journal") else -12)))
	print("按了沒有反應的人與物：", silent)
	print("走完的組合 (屋頂／電話)：", endings)
	for gap in gaps:
		print("指引：", gap, " x", gaps[gap])
	print("[campaign_walk] %d 個種子，%d 個卡住" % [seeds, failed])
	get_tree().quit(1 if failed > 0 else 0)


func _value(prefix: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback


func _has(name: String) -> bool:
	return OS.get_cmdline_user_args().has(name)
