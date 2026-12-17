class_name PuzzleRoomData
extends Resource
## 謎題房：關卡裡一段用機關擋住的路，要想一下順序才過得去。寫在 LevelData.puzzle_rooms，不佔地圖字元。
## 完成條件：solve_states 裡列的頻道開關全部是指定的狀態（空的就是走到 end_cell_x 右邊）。完成時發出 open_channel，
## 給一次 reward_credits。reset_channel 的開關一拉，房間裡的機關回到玩家進房時的樣子。玩家在房裡卡住 hint_seconds 秒
## 還沒解開，提示一句 hint。完成與否存進檢查點；機關各自的狀態由它們自己存。

@export var id: StringName = &"puzzle_room"
## 進房時提示一次的目標（一句話）。
@export var goal: String = ""
@export var localized_goals: Dictionary[String, String] = {}
## 卡住一段時間後才出現的提示（一句話，講方向不講答案）。
@export var hint: String = ""
@export var localized_hints: Dictionary[String, String] = {}
## 房間的範圍（格，含兩端）。範圍內的機關會被重置。
@export var start_cell_x: int = 0
@export var end_cell_x: int = 0
## 完成條件：頻道 → 那個頻道的開關要是開（true）還是關（false）。
@export var solve_states: Dictionary[StringName, bool] = {}
## 完成時啟動的頻道（通常是出口的閘門）；空白代表不發。
@export var open_channel: StringName = &""
## 拉這個頻道的開關就重置房間；空白代表沒有重置開關。
@export var reset_channel: StringName = &""
@export_range(10.0, 600.0) var hint_seconds: float = 45.0
@export_range(0, 500) var reward_credits: int = 0


func goal_for(language: String) -> String:
	return StoryLocale.optional_text(localized_goals, language, goal)


func hint_for(language: String) -> String:
	return StoryLocale.optional_text(localized_hints, language, hint)


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("謎題房缺少 id")
	if start_cell_x < 0 or end_cell_x <= start_cell_x:
		problems.append("謎題房 %s 的範圍無效（%d～%d 格）" % [id, start_cell_x, end_cell_x])
	if not is_finite(hint_seconds) or hint_seconds < 10.0:
		problems.append("謎題房 %s 的提示等待時間無效（%s 秒，至少 10）" % [id, hint_seconds])
	if solve_states.has(reset_channel) and reset_channel != &"":
		problems.append("謎題房 %s 的重置開關 %s 不能也是完成條件" % [id, reset_channel])
	if open_channel != &"" and solve_states.has(open_channel):
		problems.append("謎題房 %s 的出口頻道 %s 不能也是完成條件" % [id, open_channel])
	for text_pair: Array in [[goal, localized_goals, "目標"], [hint, localized_hints, "提示"]]:
		if str(text_pair[0]).is_empty():
			problems.append("謎題房 %s 缺少%s" % [id, text_pair[2]])
			continue
		for language in ["ja", "en"]:
			if str((text_pair[1] as Dictionary).get(language, "")).strip_edges().is_empty():
				problems.append("謎題房 %s 的%s缺少 %s 譯文" % [id, text_pair[2], language])
	return problems


## 關卡裡接不上的頻道：完成條件與重置要有那個頻道的開關，出口要有那個頻道的機關（閘門、輸送帶…）。
## switch_channels／mechanism_channels：關卡圖例裡開關的頻道、所有機關的頻道（頻道 → true）。
func channel_problems(switch_channels: Dictionary, mechanism_channels: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	for channel: StringName in solve_states:
		if not switch_channels.has(channel):
			problems.append("謎題房 %s 的完成條件 %s 在這一區沒有開關" % [id, channel])
	if reset_channel != &"" and not switch_channels.has(reset_channel):
		problems.append("謎題房 %s 的重置頻道 %s 在這一區沒有開關" % [id, reset_channel])
	if open_channel != &"" and not mechanism_channels.has(open_channel):
		problems.append("謎題房 %s 的出口頻道 %s 在這一區沒有機關可以打開" % [id, open_channel])
	return problems
