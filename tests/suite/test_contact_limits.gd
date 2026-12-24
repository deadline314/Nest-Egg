class_name ContactLimitsSuite
extends TestSuite
# changed-test-inputs: data/story/*.json data/npcs/*.tres data/cutscene/stages/*.json data/cutscene/prop_handling.json art/rigs/*.json art/motion/*.json game/cutscene/*.gd game/rig/npc_animator.gd game/rig/humanoid_animator.gd tools/scene_motion/contact_survey.*
## 過場裡人和東西的接觸（NE-530、NE-531）：把有坐、有伸手、有傘的每一場照劇本播一遍，逐格量
## 臀部對座面、腳對地面、掌心對握點、傘的角度與傘面對頭頂、放著的東西底下有沒有東西撐。
## 用獨立程序跑 tools/scene_motion/contact_survey.tscn（固定 60 格，不受電腦快慢影響）。沒過會印場次、步驟、誰、差多少。

const SURVEY := "res://tools/scene_motion/contact_survey.tscn"


func run() -> void:
	var output: Array = []
	var args := PackedStringArray(["--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"), SURVEY, "--", "--wrong"])
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var scenes := -1
	var caught := 0
	for line: String in "\n".join(PackedStringArray(output)).split("\n"):
		if line.begins_with("CONTACT_OVER") and scenes < 0:
			check(false, line.strip_edges())
		elif line.begins_with("CONTACT_SURVEY_DONE"):
			scenes = int(line.get_slice("scenes=", 1).get_slice(" ", 0))
		elif line.begins_with("CONTACT_CAUGHT"):  # 故意擺錯，同一支檢查要抓得出來
			caught += 1
			check(line.begins_with("CONTACT_CAUGHT yes"), "misplaced on purpose and reported: %s" % line.get_slice(" ", 2).strip_edges())
		elif line.begins_with("SCRIPT ERROR") or line.begins_with("ERROR: [Cutscene") or line.begins_with("ERROR: [contact_survey"):
			check(false, line.strip_edges())
	check(code == 0 and scenes > 100, "contact survey plays every cutscene with sitting, reaching or an umbrella (%d scenes, exit %d)" % [scenes, code])
	check(caught >= 6, "the misplaced cases were played (%d)" % caught)
