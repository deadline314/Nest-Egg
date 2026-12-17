class_name PuzzleRoom
extends Node
## 謎題房：關卡裡一段用機關擋住、要想一下順序才過得去的路（資料見 PuzzleRoomData，寫在 LevelData.puzzle_rooms）。
## 進房不跳字；房裡的頻道開關達到 solve_states（或走過終點）就算解開：發出 open_channel、給一次信用點（有獎勵才出字，
## 沒獎勵時閘門打開的聲音與畫面就是回饋）。拉重置開關（reset_channel）時，房裡會存檔的機關回到這一次進房時的樣子。
## 卡住 hint_seconds 秒：房裡 cue_group 的東西晃一下（每 CUE_REPEAT 秒再一次）；再過 text_hint_seconds 秒才出一句文字。
## 解開與否存進檢查點；機關各自的狀態由它們自己存。

signal solved(room: PuzzleRoom)

const GROUP := &"puzzle_rooms"
const SOLVED_TEXT := {"zh": "機關解開了（+%d 信用點）", "ja": "仕掛けを解いた（+%d クレジット）", "en": "Puzzle solved (+%d credits)"}
## 第一層提示之後，每隔幾秒再晃一次。
const CUE_REPEAT := 20.0
const RESET_TEXT := {"zh": "機關回到原位。", "ja": "仕掛けが元に戻った。", "en": "The mechanisms are back where they started."}

var data: PuzzleRoomData
var is_solved := false

var _tile := 16.0
var _inside := false
var _stuck := 0.0
var _hinted := false
var _cued := false
var _next_cue := 0.0
## 這一次進房時房裡會存檔的機關狀態（state_key → 狀態）；重置用。
var _snapshot: Dictionary = {}
var _player_ref := PlayerRef.new()


func configure(p_data: PuzzleRoomData, tile_size: int) -> void:
	data = p_data
	_tile = float(tile_size)


func _ready() -> void:
	if data == null:
		push_error("[PuzzleRoom] 未指定 PuzzleRoomData，已移除。")
		queue_free()
		return
	add_to_group(GROUP)
	add_to_group(WorldState.GROUP)
	EventBus.mechanism_toggled.connect(_on_channel_toggled)


func contains_x(x: float) -> bool:
	return x >= float(data.start_cell_x) * _tile and x < float(data.end_cell_x + 1) * _tile


## 卡住多久了（秒，測試用）。
func stuck_seconds() -> float:
	return _stuck


func hint_shown() -> bool:
	return _hinted


## 第一層提示（世界裡的暗示）出過了沒。
func cue_shown() -> bool:
	return _cued


func _physics_process(delta: float) -> void:
	var player := _player_ref.get_player(get_tree())
	if player == null:
		return
	var inside := contains_x(player.global_position.x)
	if inside and not _inside:
		_snapshot = _capture_room()  # 每一次進房都重記：重置回到「這一次」進房時的樣子
	_inside = inside
	if is_solved:
		return
	if data.solve_states.is_empty() and player.global_position.x >= float(data.end_cell_x + 1) * _tile:
		_solve()
		return
	if not inside:
		return
	_stuck += delta
	if _stuck >= data.hint_seconds and _stuck >= _next_cue:
		_next_cue = _stuck + CUE_REPEAT
		_cued = true
		if _nudge_cues() == 0 and not _hinted:
			push_error("[PuzzleRoom] 謎題房 %s 的 cue_group「%s」在房裡沒有能提示的東西，直接出文字提示" % [data.id, data.cue_group])
			_show_text_hint()
	if not _hinted and _stuck >= data.hint_seconds + data.text_hint_seconds:
		_show_text_hint()


func _show_text_hint() -> void:
	_hinted = true
	EventBus.toast_requested.emit(data.hint_for(Story.language))


## 第一層提示：房裡 cue_group 的東西各晃一下；回傳有幾個。
func _nudge_cues() -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group(data.cue_group):
		var placed := node as Node2D
		if placed != null and placed.has_method(&"nudge") and contains_x(placed.global_position.x):
			placed.call(&"nudge")
			count += 1
	return count


func _on_channel_toggled(channel: StringName, _active: bool) -> void:
	if channel == &"":
		return
	if channel == data.reset_channel:
		reset()
	elif not is_solved and data.solve_states.has(channel):
		_check_solved.call_deferred()  # 開關的狀態在發訊號之後才算完全套用


func _check_solved() -> void:
	if is_solved or data.solve_states.is_empty():
		return
	var states := _switch_states()
	for channel: StringName in data.solve_states:
		if bool(states.get(channel, false)) != data.solve_states[channel]:
			return
	_solve()


## 房裡（與房外同頻道）的開關目前的狀態：頻道 → 是否啟動。
func _switch_states() -> Dictionary:
	var states := {}
	for node in get_tree().get_nodes_in_group(WorldState.GROUP):
		var lever := node as MechanismSwitch
		if lever != null and lever.data != null and data.solve_states.has(lever.data.channel):
			states[lever.data.channel] = bool(states.get(lever.data.channel, false)) or lever.active
	return states


func _solve() -> void:
	is_solved = true
	_stuck = 0.0
	if data.open_channel != &"":
		EventBus.mechanism_toggled.emit(data.open_channel, true)
	if data.reward_credits > 0:
		var gained := Progression.add_credits(data.reward_credits)
		EventBus.toast_requested.emit(_text(SOLVED_TEXT) % gained)
		Sfx.play(&"pickup", -4.0)
	solved.emit(self)


## 房裡會存檔的機關回到這一次進房時的樣子。已經解開或還沒進過房就不做事；回傳有沒有重置。
func reset() -> bool:
	if is_solved or _snapshot.is_empty():
		return false
	for node in _room_nodes():
		var key: String = node.call(&"state_key")
		if _snapshot.has(key):
			node.call(&"restore_state", _snapshot[key])
	# 開關靜默還原不會通知閘門；照開關的狀態重新通知一次，閘門與輸送帶才會跟著回去。
	for node in _room_nodes():
		var lever := node as MechanismSwitch
		if lever != null and lever.data != null and lever.data.channel != data.reset_channel:
			EventBus.mechanism_toggled.emit(lever.data.channel, lever.active)
	EventBus.toast_requested.emit(_text(RESET_TEXT))
	return true


func _capture_room() -> Dictionary:
	var snapshot := {}
	for node in _room_nodes():
		snapshot[node.call(&"state_key")] = node.call(&"capture_state")
	return snapshot


## 房間範圍裡會存檔的機關（不含謎題房自己與重置開關）。
func _room_nodes() -> Array[Node]:
	var nodes: Array[Node] = []
	for node in get_tree().get_nodes_in_group(WorldState.GROUP):
		var placed := node as Node2D
		if placed == null or node == self or not node.has_method(&"state_key") or not node.has_method(&"restore_state"):
			continue
		var lever := node as MechanismSwitch
		if lever != null and lever.data != null and lever.data.channel == data.reset_channel:
			continue
		if contains_x(placed.global_position.x):
			nodes.append(node)
	return nodes


func _text(table: Dictionary) -> String:
	return table.get(Story.language, table["zh"])


# 檢查點狀態（WorldState）：解開了沒。
func state_key() -> String:
	return "puzzle@%s" % data.id


func capture_state() -> Variant:
	return is_solved


func restore_state(saved: Variant) -> void:
	is_solved = saved == true
