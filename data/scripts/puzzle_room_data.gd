class_name PuzzleRoomData
extends Resource
## 謎題房：關卡裡一段用機關擋住的路，要想一下順序才過得去。寫在 LevelData.puzzle_rooms，不佔地圖字元。
## 完成條件：solve_states 裡列的頻道開關全部是指定的狀態（空的就是走到 end_cell_x 右邊）。完成時發出 open_channel，
## 給一次 reward_credits。進房不跳字；目標由房裡的東西與機關自己的提示交代。
## 提示分兩層（都必填）：卡住 hint_seconds 秒，房裡 cue_group 的東西先晃一下、亮一下（世界裡的暗示，之後每隔一段時間再一次）；
## 再過 text_hint_seconds 秒還沒解，才出一句文字 hint。
## 不能卡死（必填 recovery）：RESET_SWITCH＝有重置開關（reset_channel）把房裡機關放回這一次進房時的樣子；
## PARTS_STAY＝解謎要用的東西用了也不會不見（recovery_note 寫為什麼，例如落地的貨箱打不壞也推不動）。

enum Recovery { UNSET, RESET_SWITCH, PARTS_STAY }

@export var id: StringName = &"puzzle_room"
## 第二層提示：一句話，講方向不講答案。
@export var hint: String = ""
@export var localized_hints: Dictionary[String, String] = {}
## 第一層提示：房裡哪一種東西（節點群組）會晃一下或亮一下；那些東西要有 nudge()。
@export var cue_group: StringName = &""
@export var recovery: Recovery = Recovery.UNSET
## recovery 是 PARTS_STAY 時，寫明為什麼用掉的東西不會讓房間卡死。
@export_multiline var recovery_note: String = ""
@export var start_cell_x: int = 0
@export var end_cell_x: int = 0
## 完成條件：頻道 → 那個頻道的開關要是開（true）還是關（false）。
@export var solve_states: Dictionary[StringName, bool] = {}
## 完成時啟動的頻道（通常是出口的閘門）；空白代表不發。
@export var open_channel: StringName = &""
## 拉這個頻道的開關就重置房間；空白代表沒有重置開關。
@export var reset_channel: StringName = &""
@export_range(10.0, 600.0) var hint_seconds: float = 45.0
## 第一層提示之後再等多久才出文字。
@export_range(5.0, 600.0) var text_hint_seconds: float = 30.0
@export_range(0, 500) var reward_credits: int = 0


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
	if not is_finite(text_hint_seconds) or text_hint_seconds < 5.0:
		problems.append("謎題房 %s 的文字提示等待時間無效（%s 秒，至少 5）" % [id, text_hint_seconds])
	if cue_group == &"":
		problems.append("謎題房 %s 沒寫第一層提示（cue_group：房裡哪一種東西會晃一下或亮一下）" % id)
	match recovery:
		Recovery.UNSET:
			problems.append("謎題房 %s 沒寫不能卡死的規則（recovery）" % id)
		Recovery.RESET_SWITCH:
			if reset_channel == &"":
				problems.append("謎題房 %s 的 recovery 是重置開關，卻沒有 reset_channel" % id)
		Recovery.PARTS_STAY:
			if recovery_note.strip_edges().is_empty():
				problems.append("謎題房 %s 的 recovery 是「東西用了不會不見」，卻沒寫 recovery_note 說明為什麼" % id)
	if hint.is_empty():
		problems.append("謎題房 %s 缺少提示" % id)
	else:
		for language in ["ja", "en"]:
			if str(localized_hints.get(language, "")).strip_edges().is_empty():
				problems.append("謎題房 %s 的提示缺少 %s 譯文" % [id, language])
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
