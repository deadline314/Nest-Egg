class_name MapBubbles
extends Node2D
## 地圖上的對話氣泡（ST-12）：講話的人頭上冒出一行短句，不鎖操作、不暫停、不改鏡頭，自己消失。
## 規格（見 .claude/skills/chapter-design）：每句 ≤ 30 字；同屏 1 個（NE-491：文字的交通管制，和教學看板輪流講話，見 TextTraffic），新的出現時舊的淡出；顯示時間 1.2 秒 + 0.1 秒 × 字數（上限 4.2 秒）；
## 戰鬥中只用 bark（≤ 16 字）。講者不在地圖上時（廣播裡的聲音）改用通訊面板，不會憑空冒出氣泡。
## 說話聲與逐字淡入（design/23-dialogue-voice）：每個正在講的氣泡有自己的 LineSpeech（兩個人同時講不互相蓋掉），
## 字依說話的時鐘一個個淡入；每個字的位置在排版時算一次存起來，之後每格只改透明度。戰鬥喊話（ch*_k_ 場景）短而快。
## 錨在世界、大小在螢幕（NE-493）：氣泡跟著講者（世界座標），字級、寬度、內距與尾巴是畫面像素（WorldText 的 addressed／ambient），不隨鏡頭倍率變大變小。
##
## 由 Level 建立並登記給 Story（Story.set_bubble_host）；劇本的 mode 為 bubbles 的場景交給它播。
## 氣泡跟著講者移動；來源宣告離場即取消該次對話。沒有在場介面的已釋放錨點仍保留最後位置閱讀。

## 一個場景的最後一句收起來之後發出。
signal scene_finished(scene_id: StringName)
## 精確取消原請求，不把來源離場當作讀完或發布故事結果。
signal scene_cancelled(scene_id: StringName, request: int)

const TEXT_LAYOUT = preload("res://game/level/world_text_layout.gd")

const MAX_VISIBLE := 1
const HOLD_BASE := 1.2
const HOLD_PER_CHAR := 0.1
const HOLD_MAX := 4.2
const FADE_IN := 0.12
const FADE_OUT := 0.3
## 內距與指向線是畫面像素。
const PADDING := Vector2(6, 3)
## 氣泡底邊離講者腳底的高度（站立的人頭頂上方）。
const HEAD_HEIGHT := 52.0
const STACK_GAP := 3.0
const TAIL := 4.0
const NAME_GAP := 4.0
## 樣子（NE-592）：字後面一片暗暈，一條細線指向講者；路人閒聊比對主角說的話更小、更窄、更淡（可以不讀；寬度與字級見 WorldText）。
const AMBIENT_ALPHA := 0.72
## 氣泡被擠開後離講者頭頂太遠（水平超過這麼多，或掉到頭頂以下）就先不顯示、等有位置再出來，不飛到別的地方。
const MAX_DRIFT := 56.0
## 等位置最多等多久（秒）：路人閒聊超過就安靜結束；對凜說的話等兩倍久後退回避讓後的位置照常顯示。場景不會因為一直沒有位置而卡住。
const DEFER_MAX := 6.0

## 講者 id -> 世界裡的 Node2D（講者在地圖上時回傳它，不在回傳 null）。由 Level 指定。
var anchor_resolver: Callable

var _font: Font
## 還沒開始顯示的句子：{ id, line, last }。
var _queue: Array[Dictionary] = []
## 正在顯示（含淡入淡出）的氣泡。
var _active: Array[Dictionary] = []
var _batch_serial := 0
var _absent_batches: Dictionary = {}
var crosshair: Crosshair
var _layout_frame := -1
var _layout_entries: Array[Dictionary] = []
var _layout_rects: Array[Rect2] = []
var _aim_clearance_rects: Array[Rect2] = []
var _layout_obstacles: Array[Rect2] = []
## 同時在講的人（最多 SPEAKERS 個）各用一個。
const SPEAKERS := 2
## 路人閒聊的說話聲比對主角說的話小。
const AMBIENT_VOICE_DB := -6.0
## 凜正在跟蹤、偷聽的人帶著這個記號：他的話是這一段的重點，字照對凜說的話那樣大。
const LISTENED := &"listened_to"
## 不是人物、也會說話的東西：放進這個群組，並用 VOICE_OF 記下它是哪一位講者。
const VOICES := &"bubble_voices"
const VOICE_OF := &"voice_of"
## 說話的東西不在畫面裡：這個記號是它在哪一邊（-1 左、1 右），0 是看得到。看不到人的話要寫出是誰說的。
const VOICE_SIDE := &"voice_side"
## 人在門後面、看不到，但聲音的位置在畫面裡：一樣要寫出是誰說的。
const VOICE_NAMED := &"voice_named"
## 把人在別處的聲音傳過來的東西（終端、對講機）：本人在另一層樓的時候，話從它這裡出來。
const VOICE_CARRIED := &"voice_carried"
## 演出裡說話的人：鏡頭移到別的東西上，他的話留在畫面邊緣，看得到講完。
const HEARD_AWAY := &"heard_away"
const AWAY_EDGE := 24.0
const READ_TAIL := 0.9
var _speeches: Array[LineSpeech] = []


func _ready() -> void:
	# Continue observing modal ownership while the world is paused, without
	# consuming an unseen line's reading time or reporting its completion.
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = WorldLayers.MAP_BUBBLES
	_font = UiKit.font()
	_font.changed.connect(_invalidate_layout)
	Settings.display_changed.connect(_invalidate_layout)
	LightKit.mark_emissive(self)
	for i in SPEAKERS:
		var speech := LineSpeech.new()
		add_child(speech)
		_speeches.append(speech)
	set_process(false)


## 排入一個場景的句子（lines 是 Story.resolved_lines 的結果，含 speaker 與 text）。
func show_lines(scene_id: StringName, lines: Array[Dictionary], request := 0) -> void:
	if lines.is_empty():
		scene_finished.emit(scene_id)
		return
	_batch_serial += 1
	# 有凜參與的、敵人說的（是當下要應付的事，NE-583）、她正在偷聽的人說的，是對她說的話；其餘是路人自己的閒聊（優先順序較低、樣子更小更淡）。
	var addressed := lines.any(_matters_to_rin)
	var voice: int = TextTraffic.Voice.ADDRESSED if addressed else TextTraffic.Voice.AMBIENT
	# 對她說的話排到還在等的路人閒聊前面：戰鬥中閒聊會一直等到打完，不能把後面的話一起擋住。
	var at := _queue.size()
	if addressed:
		while at > 0 and int(_queue[at - 1]["voice"]) == TextTraffic.Voice.AMBIENT:
			at -= 1
	for i in lines.size():
		var target := _anchor_of(str(lines[i].get("speaker", "")))
		# Optional pure presence interface; Callable binds weakly to its original
		# source. Plain anchors and already-freed last positions keep legacy reading.
		var presence := Callable(target, &"is_present") if target != null and target.has_method(&"is_present") else Callable()
		_queue.insert(at + i, {"id": scene_id, "line": lines[i], "last": i == lines.size() - 1, "batch": _batch_serial, "request": request, "presence": presence, "voice": voice})
	set_process(true)


func _matters_to_rin(line: Dictionary) -> bool:
	var speaker := str(line.get("speaker", ""))
	var who := _anchor_of(speaker)
	return speaker == "rin" or who is Enemy or (who != null and who.has_meta(LISTENED))


## 這些句子的講者是不是全都在地圖上（是才用氣泡，否則整段改用通訊面板）。
func can_show_all(lines: Array[Dictionary]) -> bool:
	for line in lines:
		if _anchor_of(str(line.get("speaker", ""))) == null:
			return false
	return true


## 這幾個場景的話已經過時：還在排隊的不出，正在顯示的立刻收掉。
func drop(ids: Array) -> void:
	var stale := {}
	for entry: Dictionary in _queue + _active:
		if ids.has(String(entry["id"])):
			stale[entry["batch"]] = {"id": entry["id"], "request": entry["request"]}
	_cancel_batches(stale)


## 目前同時存在的氣泡數（測試與診斷用）。
func visible_count() -> int:
	return _active.size()


## 目前畫面上的台詞（畫面普查用）。
func shown_lines() -> PackedStringArray:
	var out := PackedStringArray()
	for bubble in _active:
		if not bool(bubble.get("leaving", false)):
			out.append(str(bubble.get("text", "")))
	return out


func is_busy() -> bool:
	return not _queue.is_empty() or not _active.is_empty()


static func hold_time(text: String) -> float:
	return minf(HOLD_MAX, HOLD_BASE + HOLD_PER_CHAR * float(text.length()))


func _anchor_of(speaker_id: String) -> Node2D:
	if not anchor_resolver.is_valid():
		return null
	var node: Variant = anchor_resolver.call(speaker_id)
	return node as Node2D if is_instance_valid(node) else null


func _exit_tree() -> void:
	# 關卡結束時還沒播完的場景一併結束，等著它的流程（Story.play_and_wait）不會卡住。
	TextTraffic.release(self)
	for id in _pending_scene_ids():
		scene_finished.emit(id)
	_queue.clear()
	_active.clear()


func _pending_scene_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry in _queue + _active:
		if bool(entry.get("last", false)) and not ids.has(entry["id"]):
			ids.append(entry["id"])
	return ids


func _process(delta: float) -> void:
	_layout_frame = -1
	_cancel_absent_sources()
	var suspended := get_tree().paused or GameplayLock.is_locked() or Story.is_cinematic_active() or DialogueLayer.radio_visible()
	visible = not suspended
	if suspended:
		return
	# 交通管制：要講話就提出要求；沒輪到（理論上氣泡優先於看板，不會發生）就先不出下一句。
	var granted := true
	if is_busy():
		var voice := _current_voice()
		# 戰鬥中不出現非戰鬥資訊（NE-510）：路人閒聊的下一句等交戰結束再說，等的時候也不佔發言；對凜說的話照常。
		if voice == TextTraffic.Voice.AMBIENT and HudRules.in_combat():
			TextTraffic.release(self)
			granted = false
		else:
			granted = TextTraffic.claim(self, voice)
			# 要讓位的提示淡完才開口，兩段字不疊著出現（NE-591）。
			if granted and _active.is_empty() and voice == TextTraffic.Voice.ADDRESSED and PromptLayout.clearing_for_speech():
				granted = false
	else:
		TextTraffic.release(self)
	_layout_boxes()
	for bubble in _active:
		# 等位置的氣泡不消耗閱讀時間；路人閒聊等超過 DEFER_MAX 就安靜地結束（沒顯示也不補）。
		if bool(bubble.get("deferred", false)):
			bubble["waited"] = float(bubble.get("waited", 0.0)) + delta
			if int(bubble.get("voice", 0)) == TextTraffic.Voice.AMBIENT and float(bubble["waited"]) > DEFER_MAX:
				bubble["age"] = float(bubble["hold"])
		else:
			bubble["age"] = float(bubble["age"]) + delta
			var speech: LineSpeech = bubble.get("speech")
			if speech != null and not bool(bubble["leaving"]):
				speech.tick(delta)
			_move_mouth(bubble, delta)
	if granted:
		_start_next()
	_retire_finished(delta)
	# 前一句在這一格淡完：下一句同一格接上，不多等一格。
	if granted:
		_start_next()
	if not is_busy():
		set_process(false)
	queue_redraw()


## 說話的頭目嘴跟著字動，和過場同一個快慢；話收掉時閉上。機器說的話不算他說的（講者不是他自己的 id）。
func _move_mouth(bubble: Dictionary, delta: float, shut := false) -> void:
	var who := (bubble["target"] as WeakRef).get_ref() as Enemy
	if who == null or who.rig == null or bubble["speaker"] != String(who.data.id):
		return
	var speech: LineSpeech = bubble.get("speech")
	var wanted := speech.mouth() if speech != null and not shut and not bool(bubble["leaving"]) and not Settings.get_reduce_ui_motion() else 0.0
	var now := float(bubble.get("mouth", 0.0))
	if wanted != now or shut:
		bubble["mouth"] = 0.0 if shut else move_toward(now, wanted, delta / SpeakerPortraits.MOUTH_TIME)
		who.rig.open_mouth(bubble["mouth"])


## 目前在講（或下一句要講）的優先順序。
func _current_voice() -> int:
	if not _active.is_empty():
		return int(_active.back().get("voice", TextTraffic.Voice.AMBIENT))
	if not _queue.is_empty():
		return int(_queue.front().get("voice", TextTraffic.Voice.AMBIENT))
	return TextTraffic.Voice.NONE


func _source_is_absent(entry: Dictionary) -> bool:
	var presence: Callable = entry.get("presence", Callable())
	if not presence.is_valid():
		return false
	var present: Variant = presence.call()
	return present is bool and not present


func _has_absent_active() -> bool:
	for bubble in _active:
		if _source_is_absent(bubble):
			return true
	return false


## Admission belongs to the caller; a valid false result withdraws only this
## original batch. Query once per original request, outside the frame loop.
func cancel_unavailable(available: Callable) -> void:
	if not available.is_valid():
		return
	var cancelled := {}
	var checked := {}
	for entries: Array[Dictionary] in [_queue, _active]:
		for entry: Dictionary in entries:
			var batch: int = entry["batch"]
			if not checked.has(batch):
				var admitted: Variant = available.call(entry["id"], entry["request"])
				checked[batch] = not (admitted is bool and not admitted)
			if not checked[batch]:
				cancelled[batch] = {"id": entry["id"], "request": entry["request"]}
	_cancel_batches(cancelled)


func _cancel_absent_sources() -> void:
	_absent_batches.clear()
	for entry in _queue:
		if _source_is_absent(entry):
			_absent_batches[entry["batch"]] = {"id": entry["id"], "request": entry["request"]}
	for bubble in _active:
		if _source_is_absent(bubble):
			_absent_batches[bubble["batch"]] = {"id": bubble["id"], "request": bubble["request"]}
	_cancel_batches(_absent_batches)


## 戰鬥中的短喊話（場景 id 是 ch<章>_k_…）。
static func is_bark(scene_id: StringName) -> bool:
	var id := String(scene_id)
	var cut := id.find("_k_")
	return id.begins_with("ch") and cut > 2 and id.substr(2, cut - 2).is_valid_int()


func _free_speech() -> LineSpeech:
	for speech in _speeches:
		var busy := false
		for bubble in _active:
			if bubble.get("speech") == speech:
				busy = true
				break
		if not busy:
			return speech
	return null


func _release_bounds(bubble: Dictionary) -> void:
	_move_mouth(bubble, 0.0, true)
	var speech: LineSpeech = bubble.get("speech")
	if speech != null:
		speech.stop()
		bubble.erase("speech")
	bubble["rect"] = Rect2()
	var owner: Node = bubble["bounds_owner"]
	if is_instance_valid(owner):
		# Reading geometry must leave synchronously, before deferred Node deletion.
		PromptLayout.remove_obstacle(owner)
		owner.queue_free()


func _cancel_batches(cancelled: Dictionary) -> void:
	if cancelled.is_empty():
		return
	_queue = _queue.filter(func(entry: Dictionary) -> bool: return not cancelled.has(entry["batch"]))
	var kept: Array[Dictionary] = []
	for bubble in _active:
		if cancelled.has(bubble["batch"]):
			_release_bounds(bubble)
		else:
			kept.append(bubble)
	_active = kept
	_layout_frame = -1
	PromptLayout.invalidate()
	queue_redraw()
	set_process(is_busy())
	# Install the remaining queues and retire scratch data before callbacks.
	# A resumed waiter may enqueue another same-id request; preserve that work.
	var notifications := cancelled.values()
	cancelled.clear()
	for entry: Dictionary in notifications:
		scene_cancelled.emit(entry["id"], entry["request"])


## 最新的一個氣泡顯示滿時間後，下一句才出來；超過同屏上限就讓最舊的先淡出。
func _start_next() -> void:
	if _queue.is_empty():
		return
	var newest: Dictionary = _active.back() if not _active.is_empty() else {}
	if not newest.is_empty() and float(newest["age"]) < float(newest["hold"]):
		return
	var entry: Dictionary = _queue.pop_front()
	var line: Dictionary = entry["line"]
	var speaker_id := str(line.get("speaker", ""))
	var target := _anchor_of(speaker_id)
	if target == null:
		# 講者剛好離開了地圖：略過這一句，不卡住場景。
		if bool(entry["last"]):
			scene_finished.emit(entry["id"])
		return
	var text := str(line.get("text", ""))
	# 同屏上限已滿：先讓舊的淡出，等它完全消失再出下一句（兩個氣泡不會同時在畫面上）。
	if _active.size() >= MAX_VISIBLE:
		for old: Dictionary in _active:
			if not bool(old["leaving"]):
				old["leaving"] = true
				old["leave_age"] = 0.0
		_queue.push_front(entry)
		return
	var bubble := {
		"id": entry["id"], "speaker": speaker_id, "last": entry["last"], "batch": entry["batch"], "request": entry["request"], "presence": entry["presence"], "text": text, "name": str(line.get("name", "")), "color": line.get("color", Color.WHITE),
		"target": weakref(target), "pos": target.global_position, "age": 0.0, "hold": hold_time(text), "leaving": false, "leave_age": 0.0,
		"voice": entry.get("voice", TextTraffic.Voice.AMBIENT), "deferred": false,
	}
	var speech := _free_speech()
	if speech != null:
		speech.say(line, &"bark" if is_bark(entry["id"]) else &"bubble")
		speech.extra_gain_db = AMBIENT_VOICE_DB if int(bubble["voice"]) == TextTraffic.Voice.AMBIENT else 0.0
		bubble["speech"] = speech
		# 閱讀時間從字出完才開始算。
		if speech.delivery != null:
			bubble["hold"] = maxf(float(bubble["hold"]), speech.delivery.duration + LineSpeech.FADE_TIME + READ_TAIL)
	# Each bubble owns its obstacle; normal tree teardown removes it.
	var bounds := Node.new()
	add_child(bounds)
	bubble["bounds_owner"] = bounds
	_active.append(bubble)
	PromptLayout.add_obstacle(bounds, func() -> Rect2:
		if _source_is_absent(bubble):
			return Rect2()
		_layout_boxes()
		return bubble.get("rect", Rect2()), true)


func _retire_finished(delta: float) -> void:
	var kept: Array[Dictionary] = []
	var finished: Array[StringName] = []
	for bubble in _active:
		if not bool(bubble["leaving"]) and float(bubble["age"]) >= float(bubble["hold"]):
			bubble["leaving"] = true
			bubble["leave_age"] = 0.0
		if bool(bubble["leaving"]):
			bubble["leave_age"] = float(bubble["leave_age"]) + delta
			if float(bubble["leave_age"]) >= FADE_OUT:
				_release_bounds(bubble)
				if bool(bubble["last"]):
					finished.append(bubble["id"])
				continue
		kept.append(bubble)
	_active = kept

	for id: StringName in finished:
		scene_finished.emit(id)

# ---------------------------------------------------------------------------
# 繪製
# ---------------------------------------------------------------------------

func _invalidate_layout() -> void:
	_layout_frame = -1
	PromptLayout.invalidate()
	for bubble in _active:
		bubble.erase("paragraph")
	queue_redraw()


func _layout_boxes() -> void:
	var frame := Engine.get_process_frames()
	if frame == _layout_frame and not _has_absent_active():
		return
	_layout_frame = frame
	var suspended := get_tree().paused or GameplayLock.is_locked() or Story.is_cinematic_active() or DialogueLayer.radio_visible()
	var camera_rect := _visible_world_rect()
	var unit := WorldText.unit(self)
	var tail := TAIL * unit
	var stack_offset := {}
	_layout_entries.clear()
	_layout_rects.clear()
	for i in range(_active.size() - 1, -1, -1):
		var bubble := _active[i]
		var target: Node2D = (bubble["target"] as WeakRef).get_ref() as Node2D
		if target != null:
			bubble["pos"] = target.global_position
			if target.has_meta(HEARD_AWAY):
				_keep_in_view(bubble, target, camera_rect)
		bubble["rect"] = Rect2()
		if suspended or _source_is_absent(bubble) or not camera_rect.grow(32.0).has_point(bubble["pos"]):
			continue
		var kind := kind_of(bubble)
		var font_size := WorldText.font_size(kind)
		if not bubble.has("paragraph") or bubble.get("font_size", -1) != font_size:
			bubble["paragraph"] = WorldText.paragraph(str(bubble["text"]), kind)
			bubble["glyphs"] = glyph_layout(bubble["paragraph"])
			bubble["font_size"] = font_size
		bubble["unit"] = unit
		var key := str((bubble["pos"] as Vector2).round())
		var lift := float(stack_offset.get(key, 0.0))
		var paragraph: TextParagraph = bubble["paragraph"]
		var size := (paragraph.get_size() + PADDING * 2.0) * unit
		var anchor: Vector2 = bubble["pos"] + Vector2(0.0, -HEAD_HEIGHT - lift)
		var box := Rect2(anchor + Vector2(-size.x * 0.5, -size.y - tail), size)
		box.position.x = clampf(box.position.x, camera_rect.position.x + 4.0, camera_rect.end.x - size.x - 4.0)
		box.position.y = clampf(box.position.y, camera_rect.position.y + 4.0, camera_rect.end.y - size.y - 4.0)
		bubble["rect"] = box
		_layout_entries.append(bubble)
		_layout_rects.append(box)
		stack_offset[key] = lift + size.y + STACK_GAP + tail
	if _layout_rects.is_empty():
		return
	# Aiming stays a second pass here so a crowded ambient caption retains its original place.
	PromptLayout.collect_obstacles_except(self, _layout_obstacles, crosshair)
	var bounds := camera_rect.grow(-4.0)
	var nudges := PromptLayout.solve(_layout_rects, _layout_obstacles, STACK_GAP, bounds)
	for i in _layout_entries.size():
		_layout_entries[i]["rect"] = Rect2(_layout_rects[i].position + nudges[i], _layout_rects[i].size) if PromptLayout._fits[i] != 0 else Rect2()
		_defer_if_drifted(_layout_entries[i], _layout_rects[i], i, bounds)
	if PromptLayout._fits.has(0) or not is_instance_valid(crosshair):
		return
	var aim_bounds := crosshair.prompt_obstacle_rect()
	if not aim_bounds.has_area():
		return
	var overlaps := false
	_aim_clearance_rects.clear()
	for bubble in _layout_entries:
		var rect: Rect2 = bubble["rect"]
		_aim_clearance_rects.append(rect)
		overlaps = overlaps or rect.intersects(aim_bounds)
	if not overlaps:
		return
	# Use the reading rows already placed around actors, leaving the original layout when no row fits.
	_layout_obstacles.append(aim_bounds)
	nudges = PromptLayout.solve(_aim_clearance_rects, _layout_obstacles, STACK_GAP, bounds, true)
	if not PromptLayout._fits.has(0):
		for i in _layout_entries.size():
			_layout_entries[i]["rect"] = Rect2(_aim_clearance_rects[i].position + nudges[i], _aim_clearance_rects[i].size)
			_defer_if_drifted(_layout_entries[i], _layout_rects[i], i, bounds)


func _keep_in_view(bubble: Dictionary, target: Node2D, view: Rect2) -> void:
	var at: Vector2 = bubble["pos"]
	var outside := not view.grow(32.0).has_point(at)
	if outside:
		bubble["pos"] = at.clamp(view.position + Vector2.ONE * AWAY_EDGE, view.end - Vector2.ONE * AWAY_EDGE)
	target.set_meta(VOICE_SIDE, int(signf(at.x - (bubble["pos"] as Vector2).x)) if outside else 0)


## 被擠到離講者太遠（或頭頂以下）時，先在講者頭頂往上、再在頭的兩側找一個不壓到別的東西的位置；
## 都沒有就先不顯示，等有位置再出來。尾巴永遠指得到講者。
func _defer_if_drifted(bubble: Dictionary, natural: Rect2, index: int, bounds: Rect2) -> void:
	var box: Rect2 = bubble.get("rect", Rect2())
	if box.has_area() and not _drifted(bubble, box):
		bubble["deferred"] = false
		return
	for candidate in _near_candidates(natural):
		if bounds.encloses(candidate) and not _blocked(candidate, index):
			bubble["rect"] = candidate
			bubble["deferred"] = false
			return
	# 等太久（玩家一直站在擠的地方）：路人閒聊本來就可以不讀，安靜地過去；對凜說的話等兩倍久後退回避讓後的位置照常顯示。
	var waited := float(bubble.get("waited", 0.0))
	if int(bubble.get("voice", 0)) == TextTraffic.Voice.ADDRESSED and waited > DEFER_MAX * 2.0 and box.has_area():
		bubble["deferred"] = false
		return
	bubble["rect"] = Rect2()
	bubble["deferred"] = true


func _drifted(bubble: Dictionary, box: Rect2) -> bool:
	var head: Vector2 = bubble["pos"] + Vector2(0.0, -HEAD_HEIGHT)
	return absf(box.get_center().x - head.x) > MAX_DRIFT + box.size.x * 0.5 or box.position.y > head.y


## 地圖 JSON 的 voices：[{"cell": [欄, 列], "speaker": 講者 id}]，門後面看不到的人從那一格說話（NE-606）。壞掉的項目記錄後略過。
static func voices_from_layout(value: Variant, layout: LevelLayout, where: String) -> Array[Node2D]:
	var voices: Array[Node2D] = []
	for entry: Variant in (value if value is Array else []):
		var cell: Variant = entry.get("cell") if entry is Dictionary else null
		if not cell is Array or (cell as Array).size() != 2 or str(entry.get("speaker", "")).is_empty():
			push_error("[MapBubbles] %s 的 voices 有一項不是 {cell: [欄, 列], speaker: 講者}，略過：%s" % [where, entry])
			continue
		var voice := Node2D.new()
		voice.position = layout.cell_to_feet(int(cell[0]), int(cell[1]))
		voice.set_meta(LISTENED, true)
		voice.set_meta(VOICE_NAMED, true)
		voice.set_meta(VOICE_OF, str(entry["speaker"]))
		voice.add_to_group(VOICES)
		voices.append(voice)
	return voices


## 頭頂正上方往上疊（越過跟著主角的 HUD 與提示），再試頭的左右兩側。
func _near_candidates(natural: Rect2) -> Array[Rect2]:
	var result: Array[Rect2] = []
	var lift := 0.0
	while lift <= MAX_DRIFT * 1.5:
		result.append(Rect2(natural.position - Vector2(0.0, lift), natural.size))
		lift += 4.0
	var side := natural.size.x * 0.5 + 18.0
	for dy: float in [natural.size.y * 0.5, 0.0, -natural.size.y * 0.5]:
		for dx: float in [side, -side]:
			result.append(Rect2(natural.position + Vector2(dx, dy), natural.size))
	return result


func _blocked(candidate: Rect2, index: int) -> bool:
	for obstacle in _layout_obstacles:
		if obstacle.grow(PromptLayout.OBSTACLE_MARGIN).intersects(candidate):
			return true
	for j in _layout_entries.size():
		if j != index:
			var other: Rect2 = _layout_entries[j].get("rect", Rect2())
			if other.has_area() and other.grow(STACK_GAP).intersects(candidate):
				return true
	return false

func _draw() -> void:
	if _font == null or DialogueLayer.radio_visible():
		return
	_layout_boxes()
	for bubble in _active:
		var box: Rect2 = bubble.get("rect", Rect2())
		if not box.has_area():
			continue
		var ambient := int(bubble.get("voice", 0)) == TextTraffic.Voice.AMBIENT
		var alpha := _alpha_of(bubble) * (AMBIENT_ALPHA if ambient else 1.0)
		var unit := float(bubble.get("unit", 1.0))
		# 字與暗暈在畫面像素的座標裡畫（字在螢幕上的大小固定）。
		draw_set_transform(box.position, 0.0, Vector2.ONE * unit)
		UiStyle.shade(self, Rect2(Vector2.ZERO, box.size / unit), alpha)
		draw_set_transform_matrix(Transform2D.IDENTITY)
		# 指向線：從最靠近講者的那一邊到講者頭頂，看得出是誰在講；講者在畫面外就朝那一邊畫，上面寫名字。
		var target: Node2D = (bubble["target"] as WeakRef).get_ref() as Node2D
		var away := int(target.get_meta(VOICE_SIDE, 0)) if target != null else 0
		var line_ink := Color(UiStyle.color(&"accent"), 0.7 * alpha)
		if away != 0:
			var edge := Vector2(box.end.x if away > 0 else box.position.x, box.get_center().y)
			draw_line(edge, edge + Vector2(away * TAIL * 2.0 * unit, 0.0), line_ink, unit)
			draw_set_transform(box.position, 0.0, Vector2.ONE * unit)
			draw_string(_font, Vector2(PADDING.x, -NAME_GAP), str(bubble["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, WorldText.font_size(&"ambient"), Color(UiStyle.color(&"accent"), alpha))
		else:
			if target != null and target.has_meta(VOICE_NAMED):
				draw_set_transform(box.position, 0.0, Vector2.ONE * unit)
				draw_string(_font, Vector2(PADDING.x, -NAME_GAP), str(bubble["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, WorldText.font_size(&"ambient"), Color(UiStyle.color(&"accent"), alpha))
				draw_set_transform_matrix(Transform2D.IDENTITY)
			var head: Vector2 = bubble["pos"] + Vector2(0.0, -HEAD_HEIGHT + 2.0)
			var tip := Vector2(clampf(head.x, box.position.x + 6.0 * unit, box.end.x - 6.0 * unit), box.end.y)
			draw_line(tip, head if head.y > tip.y + 2.0 * unit else tip + Vector2(0.0, TAIL * unit), line_ink, unit)
		draw_set_transform(box.position, 0.0, Vector2.ONE * unit)
		var paragraph: TextParagraph = bubble["paragraph"]
		var origin := PADDING
		var ink := Color(UiStyle.color(&"ink"), alpha)
		var speech: LineSpeech = bubble.get("speech")
		if speech != null and speech.delivery != null and not speech.is_text_complete() and bubble.has("glyphs"):
			_draw_revealing(bubble["glyphs"], speech, origin, ink)
		else:
			paragraph.draw(get_canvas_item(), origin, ink)
		draw_set_transform_matrix(Transform2D.IDENTITY)


## 逐字淡入：每個字的透明度跟著說話的時鐘，從下方 1.5 像素升到定位（減少介面動態時不升）。
func _draw_revealing(glyphs: Dictionary, speech: LineSpeech, origin: Vector2, ink: Color) -> void:
	var server := TextServerManager.get_primary_interface()
	var canvas := get_canvas_item()
	var times := speech.delivery.times
	var reduce := Settings.get_reduce_ui_motion()
	var rise := 0.0 if reduce else RevealLabel.RISE
	var fade := 0.0 if reduce else LineSpeech.FADE_TIME
	var positions: PackedVector2Array = glyphs["pos"]
	var chars: PackedInt32Array = glyphs["char"]
	var indices: PackedInt32Array = glyphs["index"]
	var sizes: PackedInt32Array = glyphs["size"]
	var fonts: Array = glyphs["font"]
	for g in positions.size():
		var c := chars[g]
		var age := speech.clock - (times[c] if c < times.size() else 0.0)
		if age < 0.0:
			continue
		var a := 1.0 if fade <= 0.0 else clampf(age / fade, 0.0, 1.0)
		var eased := a * a * (3.0 - 2.0 * a)
		server.font_draw_glyph(fonts[g], canvas, sizes[g], origin + positions[g] + Vector2(0.0, (1.0 - eased) * rise), indices[g], Color(ink, ink.a * eased))


## 排好的段落裡每個字的位置（畫面像素，基線）、字形編號、字型與對應的字元位置。排版時算一次。
static func glyph_layout(paragraph: TextParagraph) -> Dictionary:
	var server := TextServerManager.get_primary_interface()
	var positions := PackedVector2Array()
	var indices := PackedInt32Array()
	var chars := PackedInt32Array()
	var sizes := PackedInt32Array()
	var fonts: Array[RID] = []
	var y := 0.0
	var cut := int(paragraph.get_meta(WorldText.CUT, -1))
	for line in paragraph.get_line_count():
		var rid := paragraph.get_line_rid(line)
		y += server.shaped_text_get_ascent(rid)
		var x := 0.0
		for glyph: Dictionary in server.shaped_text_get_glyphs(rid):
			var advance := float(glyph.get("advance", 0.0))
			for r in int(glyph.get("repeat", 1)):
				var font: RID = glyph.get("font_rid", RID())
				if font.is_valid() and int(glyph.get("start", 0)) != cut:
					positions.append(Vector2(x, y) + (glyph.get("offset", Vector2.ZERO) as Vector2))
					indices.append(int(glyph.get("index", 0)))
					chars.append(int(glyph.get("start", 0)) - (1 if cut > 0 and int(glyph.get("start", 0)) > cut else 0))  # 換行是後來加的，字的順序照原句
					sizes.append(int(glyph.get("font_size", 0)))
					fonts.append(font)
				x += advance
		y += server.shaped_text_get_descent(rid) + paragraph.line_spacing
	return {"pos": positions, "index": indices, "char": chars, "size": sizes, "font": fonts}



## 氣泡是哪一類世界文字：有凜參與的是對她說的話，其餘是路人閒聊。
static func kind_of(bubble: Dictionary) -> StringName:
	return &"ambient" if int(bubble.get("voice", 0)) == TextTraffic.Voice.AMBIENT else &"addressed"


func _alpha_of(bubble: Dictionary) -> float:
	var fade_in := clampf(float(bubble["age"]) / FADE_IN, 0.0, 1.0)
	var fade_out := 1.0 - clampf(float(bubble["leave_age"]) / FADE_OUT, 0.0, 1.0) if bool(bubble["leaving"]) else 1.0
	return fade_in * fade_out


## 目前鏡頭看得到的世界範圍（氣泡不會被推出畫面外）。
func _visible_world_rect() -> Rect2:
	var viewport := get_viewport()
	if viewport == null:
		return Rect2(-100000, -100000, 200000, 200000)
	return TEXT_LAYOUT.world_rect(viewport)
