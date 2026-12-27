class_name WorldPrompt
extends Node2D
## 世界提示（遊戲內的 Hover 說明）：玩家靠近時在物件上方展開一行重點說明，離開時收回。
## 外觀是從物件投出來的全像字幕（NE-390）：底色只在文字後面夠深、往兩端淡出，上下各一條會淡出的細亮線，
## 兩端有角標並疊上掃描線；出現時由一條線展開。沒有實心方塊的硬邊。
## 可掛在任何物件下重複使用（道具、載具、檢查點、教學看板）。
## 文字可用 {動作} 佔位符（例如 "{interact} 搭乘"），會自動顯示玩家目前設定的按鍵；切換鍵鼠與手把時跟著換。
## keycaps = true 時，佔位符畫成按鍵帽（教學用：一眼看出要按哪個鍵），其餘提示維持純文字。
## 錨在世界、大小在螢幕（NE-493）：位置跟著物件，字級、寬度與內距是畫面像素（WorldText），不隨鏡頭倍率變大變小。

const TEXT_LAYOUT = preload("res://game/level/world_text_layout.gd")

const FADE_SPEED := 6.0
## 不同種類的提示搶名額時，種類比距離重要：每一級差這麼遠（世界像素）。
const LANE_GAP := 10000.0
## 被推開時移動的速度（像素／秒）：提示是滑到新位置，不是跳過去。
const NUDGE_SPEED := 240.0
const PADDING := Vector2(5, 3)
const LEADER_DOT := 1.5
## 指向線的終點在文字框原位下緣再往下幾像素（人物頭頂與文字之間）。
const LEADER_STEM := 5.0
## 按鍵塊的內距與和文字的間隔。
const CAP_PADDING := Vector2(3, 1)
const CAP_GAP := 4.0
## 暗暈往外淡出的寬度：靠畫面邊時連它一起留在畫面內，看起來才不像被切掉。
const SHADE_REACH := 8.0
## detail 那一行用哪一類的字級。
const MINOR := &"detail"
const TOKEN_PATTERN := "\\{([a-z_0-9]+)\\}"
## 被拒絕的回饋（NE-432）：按了互動鍵但現在不能做時，文字框左右輕晃、邊線短暫轉成警示色。「減少動態」時只變色。
const REJECT_TIME := 0.4
## 警示色維持滿的時間比例，之後才淡回原色（中途混色會變灰，看不出是警示）。
const REJECT_HOLD := 0.6
const REJECT_SHAKE := 2.0
const REJECT_SWINGS := 3.0
## 沒有展開、玩家又在範圍外這麼遠（像素）的提示，隔一小段時間才看一次（NE-581）；快走到時已經恢復每格更新。
const FAR_AWAY := 160.0
const REST_TIME := Vector2(0.06, 0.12)  ## 秒；取亂數，一張地圖的提示才不會擠在同一格

@export var text: String = "":
	set(value):
		text = value
		_refresh_text()
## 說明下面另起一行的補充（撿到武器時的特殊攻擊，NE-694）：字小一號、暗一階，寫法和 text 一樣。
var detail := "":
	set(value):
		detail = value
		_refresh_text()
@export var radius: float = 48.0
@export var offset: Vector2 = Vector2(0, -34)
## 佔位符畫成按鍵帽（NE-511 起所有提示都是，鍵鼠與手把同一個樣子）；關掉時退回純文字。
@export var keycaps := true:
	set(value):
		keycaps = value
		_refresh_text()
## 哪一類世界文字（WorldText.KINDS）：決定字體角色、最大寬度與行數。
@export var text_kind: StringName = &"prompt":
	set(value):
		text_kind = value
		_refresh_text()

var enabled := true:
	set(value):
		if enabled and not value:
			_learn()  # 物件用掉了（鏈條射斷、收音機響了）：玩家已經會了
		enabled = value
## 同一句話每位玩家只看一次（NE-625）：填這句話的中文原文，讀完或自己做到之後不再出現；空白＝每次都出現。
var once := ""
## 只看一次的提示在畫面上最多留幾倍的「讀完」時間：一直待在旁邊也會收掉。
const ONCE_STAY := 2.0
## 看得到的時間一路累加：被別的提示蓋掉再出來，不從頭算。
var _read := 0.0
## 這個提示是不是「在講話」的文字（教學看板）：是的話要和氣泡輪流，只在拿到發言時展開（TextTraffic，NE-491）。
## 平常是按鍵提示；沒有寫按鍵、也不屬於互動對象的，就是物件的小提示（kind），有更重要的字時先不出。
var voice: int = TextTraffic.Voice.INTERACTION
## 提示出現的條件。物件有自己的「按互動鍵有效」判斷時指定它（看到提示就一定按得動）；
## 沒指定就用「玩家在 radius 內」。
var reach_check: Callable
## 同一個互動鍵的提示只能由目前選到的物件顯示。
var interaction_owner: Node2D
var _alpha := 0.0
var _font: Font
var _player_ref: WeakRef
var _display_text := ""
## 文字框（以提示原點為準）的矩形；文字或字型改變時重算，不在每影格量字。
var _box := Rect2()
var _text_baseline := Vector2.ZERO
var _paragraph: TextParagraph
var _layout_width := -1.0
var _font_size := 11
## 一個畫面像素等於多少父節點單位（WorldText.fit 每格更新）。
var _unit := 1.0
var _cursor := Vector2.ZERO
var _line_height := 0.0
var _layout_allowed := true
## 上一格還想出現；不想出現卻還沒淡完的，就是正在讓給下一句（is_leaving）。
var _wanted := false
## 被自動錯開時的位移（世界座標；目前、目標；x 橫向，y 往上為負）。
var _nudge := Vector2.ZERO
var _nudge_target := Vector2.ZERO
var _leader: Node2D
var _leader_spans: Array[Vector2] = []
## keycaps 模式的排版（文字或綁定改變時重算）：每段 {text, x, cap}，x 是相對文字框左緣的起點。
var _segments: Array[Dictionary] = []
var _reject_left := 0.0
var _answer_left := 0.0
var _asking := ""
var _rest_left := 0.0
static var _token_regex: RegEx


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	LightKit.mark_emissive(self)
	# 絕對圖層：提示掛在角色、檢查點、拾取物底下，但一律畫在所有角色與前景之上，不跟著主人的圖層組。
	z_as_relative = false
	z_index = WorldLayers.WORLD_PROMPTS
	_font = WorldText.font(text_kind)
	position = offset
	_unit = WorldText.fit(self)
	_refresh_text()
	InputBindings.bindings_changed.connect(_refresh_text)
	Settings.display_changed.connect(_refresh_text)
	_font.changed.connect(_refresh_text)
	# 指向物件的細線畫在所有提示框的後面，不會被別的提示蓋住框、也不蓋住字。
	_leader = Node2D.new()
	_leader.z_index = -1
	_leader.draw.connect(_draw_leader)
	add_child(_leader)
	PromptLayout.register(self)
	_process(0.0)


func _exit_tree() -> void:
	PromptLayout.unregister(self)
	PromptLayout.release_interaction(self)
	TextTraffic.release(self)


func _refresh_text() -> void:
	_display_text = InputBindings.format(text) if is_inside_tree() else text
	_segments.clear()
	if not is_inside_tree():
		_layout_width = -1.0
		return
	_font = WorldText.font(text_kind)
	if _font != null:
		_layout_width = WorldText.max_width(text_kind)
		_font_size = WorldText.font_size(text_kind)
		var size: Vector2
		if keycaps and is_inside_tree():
			_paragraph = null
			size = _layout_keycaps()
		else:
			_paragraph = WorldText.paragraph(_display_text, text_kind, _layout_width)
			size = _paragraph.get_size()
		size.y = maxf(size.y, _font.get_ascent(_font_size) + _font.get_descent(_font_size))
		_box = Rect2(Vector2(-size.x * 0.5, -size.y) - PADDING, size + PADDING * 2.0)
		_text_baseline = _box.position + PADDING + Vector2(0, _font.get_ascent(_font_size))
		PromptLayout.invalidate()
	queue_redraw()


func _layout_keycaps() -> Vector2:
	if _token_regex == null:
		_token_regex = RegEx.create_from_string(TOKEN_PATTERN)
	_cursor = Vector2.ZERO
	_line_height = _font.get_ascent(_font_size) + _font.get_descent(_font_size) + CAP_PADDING.y * 2.0
	# 教學看板有兩句以上時，每句從新的一行開始，不讓自動換行把按鍵帽或句號切到下一行（ST-66）。
	for sentence in sentences(text):
		_add_sentence(sentence, false)
	if not detail.is_empty():
		_add_sentence(detail, true)
	var width := 0.0
	for segment in _segments:
		width = maxf(width, segment["x"] + segment["w"])
	return Vector2(width, _cursor.y + _line_height)


func _add_sentence(sentence: String, minor: bool) -> void:
	if _cursor.x > 0.0:
		_cursor = Vector2(0.0, _cursor.y + _line_height)
	var cursor := 0
	for found in _token_regex.search_all(sentence):
		_add_segment(sentence.substr(cursor, found.get_start() - cursor), false, minor)
		var action := StringName(found.get_string(1))
		var label := InputBindings.primary_label(action) if InputMap.has_action(action) else found.get_string()
		_add_segment(label, true, minor)
		cursor = found.get_end()
	_add_segment(sentence.substr(cursor), false, minor)


## 把提示切成句子：中文與日文在「。！？」之後、英文在「. ! ?」加空白之後；最後一句之後不切。
static func sentences(source: String) -> PackedStringArray:
	var result := PackedStringArray()
	var start := 0
	var i := 0
	while i < source.length():
		var ch := source[i]
		var cut := -1
		if "。！？".contains(ch):
			cut = i + 1
		elif ".!?".contains(ch) and i + 1 < source.length() and source[i + 1] == " ":
			cut = i + 1
		if cut > 0:
			var rest := source.substr(cut).strip_edges()
			if not rest.is_empty():
				result.append(source.substr(start, cut - start).strip_edges())
				start = cut
		i += 1
	var tail := source.substr(start).strip_edges()
	if not tail.is_empty() or result.is_empty():
		result.append(tail)
	return result


func _add_segment(part: String, cap: bool, minor := false) -> void:
	if not cap:
		part = part.strip_edges()
		if part.is_empty():
			return
	var tight := _segments.is_empty() or (not cap and "，。；：！？、）".contains(part.left(1)))
	var gap := 0.0 if tight or _cursor.x == 0.0 else CAP_GAP
	if minor and not cap:
		_add_wrapped(part, MINOR, _cursor.x + gap)  # 太長就在按鍵右邊換行，按鍵不會自己占一行
		return
	var width := _font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x if not cap else Keycap.size_of(part).x
	# 句尾只剩一個標點（「。」「！」）時跟著前一段留在同一行，不單獨掉到下一行。
	var trailing_mark := not cap and tight and part.length() <= 1
	if _cursor.x > 0.0 and _cursor.x + gap + width > _layout_width and not trailing_mark:
		_cursor = Vector2(0.0, _cursor.y + _line_height)
		gap = 0.0
	if not cap and width > _layout_width:
		_add_wrapped(part, text_kind, 0.0)
		return
	var start := _cursor.x + gap
	_segments.append({"text": part, "cap": cap, "x": start, "y": _cursor.y, "w": width, "size": _font_size, "color": &"ink"})
	_cursor.x = start + width


## 一段字從 left 開始排，放不下就換行。
func _add_wrapped(part: String, wording: StringName, left: float) -> void:
	var font_size := WorldText.font_size(wording)
	var paragraph := WorldText.paragraph(part, wording, _layout_width - left)
	if paragraph.has_meta(WorldText.CUT):
		part = part.insert(paragraph.get_meta(WorldText.CUT), "\n")  # 段落在標點後面多加了換行，照同一串字切
	for i in paragraph.get_line_count():
		if i > 0:
			_cursor.y += _line_height
		var span := paragraph.get_line_range(i)
		var line := part.substr(span.x, span.y - span.x).strip_edges()
		var width := _font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		_segments.append({"text": line, "cap": false, "x": left, "y": _cursor.y, "w": width, "size": font_size, "color": &"muted" if wording == MINOR else &"ink"})
		_cursor.x = left + width


## 目前是否在顯示（含淡入淡出中）；PromptLayout 只處理正在顯示的提示。
func is_showing() -> bool:
	return _layout_allowed and layout_requested()


## 不再需要、正在淡出（下一句等它收完才出來，淡完之前它還占著位置）。
func is_leaving() -> bool:
	return not _wanted and _alpha > 0.0 and visible and can_process()


## 這一句最低可以放到哪裡（世界座標）：物件與主角之中比較低的那一個，再往下就離開可走的地方了。
func floor_y() -> float:
	var player := _player_ref.get_ref() as Node2D if _player_ref != null else null
	var own := (global_position - offset).y
	return maxf(own, player.global_position.y) if player != null else own


## 目前的淡入程度與畫面上的字（畫面普查用）。
func display_alpha() -> float:
	return _alpha


func shown_text() -> String:
	return (_display_text + "\n" + InputBindings.format(detail)).strip_edges()


## Hidden for lack of space is still eligible for the next layout pass.
func layout_requested() -> bool:
	return _rest_left <= 0.0 and enabled and visible and not _already_known() and not _display_text.is_empty() \
			and ((_alpha > 0.0 and not _interaction_superseded() and not _presentation_blocked()) or _player_near())


## 沒被推開時文字框在世界座標的矩形。
func base_rect() -> Rect2:
	return get_global_transform() * _box


## 暗暈在世界座標往外多寬。
func edge_reach() -> float:
	return SHADE_REACH * absf(get_global_transform().get_scale().x)


## 世界座標的錯開位移換成本地（畫面像素）。
func _local_nudge() -> Vector2:
	return get_global_transform().affine_inverse().basis_xform(_nudge)


func set_nudge_target(value: Vector2, allowed := true) -> void:
	_nudge_target = value
	_layout_allowed = allowed
	if not allowed:
		_alpha = 0.0
		queue_redraw()
		_leader.queue_redraw()


## 玩家按了互動鍵但現在不能做：提示輕晃一下並短暫轉成警示色。聲音由呼叫的一方決定。
func reject() -> void:
	_reject_left = REJECT_TIME
	queue_redraw()


## 按了以後的回答（門被什麼鎖住）：同一個位置換成這一句，過幾秒換回平常的提示。
func answer(line: String, seconds: float) -> void:
	if line.is_empty():
		return
	if _answer_left <= 0.0:
		_asking = text
	_answer_left = seconds
	text = line
	reject()


func is_rejecting() -> bool:
	return _reject_left > 0.0


## 晃動的水平位移（像素）：由強到弱來回幾次。
func _reject_offset() -> float:
	if _reject_left <= 0.0 or Settings.get_reduce_ui_motion():
		return 0.0
	var t := 1.0 - _reject_left / REJECT_TIME
	return sin(t * TAU * REJECT_SWINGS) * REJECT_SHAKE * (1.0 - t)


func _process(delta: float) -> void:
	if _rest_left > 0.0:
		_rest_left -= delta
		if _rest_left > 0.0 and _reject_left <= 0.0 and _far_away():
			return
		_rest_left = 0.0  # 玩家被移到附近（傳送、讀檔）時當格就醒，不等休息結束
	if _reject_left > 0.0:
		_reject_left = maxf(0.0, _reject_left - delta)
		queue_redraw()
	if _answer_left > 0.0:
		_answer_left -= delta
		if _answer_left <= 0.0:
			text = _asking
	var unit := WorldText.fit(self)
	if not is_equal_approx(unit, _unit):
		_unit = unit
		PromptLayout.invalidate()
	var suspended := _presentation_blocked()
	visible = not suspended
	if suspended:
		# Never retain a stale invitation through a modal or another reading surface.
		_alpha = 0.0
		_nudge_target = Vector2.ZERO
		return
	var near := enabled and not _display_text.is_empty() and not _already_known() and _player_near(false) and not _out_of_shot()
	if near and not once.is_empty() and _alpha >= 0.99:
		_read += delta
		if _read >= HudRules.timing("hint_read_seconds"):
			_learn()
	_wanted = near
	if near or _alpha > 0.0:
		PromptLayout.update()
	else:
		_nudge_target = Vector2.ZERO
		if _far_away():
			_rest_left = randf_range(REST_TIME.x, REST_TIME.y)
	# 前一句還沒淡完，這一句先等：畫面上不會同時有兩句半透明的提示。
	var target := 1.0 if near and _layout_allowed and (_alpha > 0.0 or not PromptLayout.any_leaving()) else 0.0
	var previous := _alpha
	var previous_nudge := _nudge
	_alpha = 0.0 if not near and previous > 0.0 and _interaction_superseded() else move_toward(_alpha, target, FADE_SPEED * delta)
	if _alpha <= 0.0 and _already_known():
		_read = 0.0
	if _nudge != _nudge_target:
		if previous <= 0.0 or Settings.get_reduce_ui_motion() or not PromptLayout.can_slide(self, _nudge_target):
			# Pick a safe reading position before fading in; never sweep text through actors.
			_nudge = _nudge_target
		else:
			_nudge = _nudge.move_toward(_nudge_target, NUDGE_SPEED * delta)
	if _alpha != previous or _alpha > 0.0 or _nudge != previous_nudge:
		queue_redraw()
		_leader.queue_redraw()


func _learn() -> void:
	if not once.is_empty():
		HudRules.mark_taught(teach_id(once))


## 看過了；正在讀的那一次不中途收掉。
func _already_known() -> bool:
	return not once.is_empty() and _alpha <= 0.0 and HudRules.taught(teach_id(once))


## 只看一次的提示：讀完就收、打起來就收（NE-706）；打鬥中才用得到的動作（KEY_MOVE）不算。
func _said_enough() -> bool:
	return not once.is_empty() and voice != TextTraffic.Voice.KEY_MOVE and (HudRules.in_combat() or _read >= HudRules.timing("board_taught_seconds") * ONCE_STAY)


## 教過的記號：用中文原文（不分語言）當作「同一件事」。
static func teach_id(source: String) -> String:
	return "board/%d" % hash(source)


func _far_away() -> bool:
	var player := _player_ref.get_ref() as Node2D if _player_ref != null else null
	return player != null and player.global_position.distance_squared_to(global_position - offset) > pow(radius + FAR_AWAY, 2.0)


func _presentation_blocked() -> bool:
	return get_tree().paused or GameplayLock.is_locked() or Story.is_cinematic_active() or DialogueLayer.radio_visible()


## 鏡頭正帶去看別的地方（例如頭目的樣子）：不在畫面裡的東西不把提示黏在畫面邊上。
func _out_of_shot() -> bool:
	var camera := get_viewport().get_camera_2d() as LevelCamera
	return camera != null and camera.is_looking_away_from(global_position)


## blocked：畫面是不是被別的東西佔著；這一格已經確認沒有時傳 false，不必再問一次。
func _player_near(blocked := _presentation_blocked()) -> bool:
	# A modal owns interaction; the invitation to start another action should fade
	# out with the normal prompt animation and return after control is released.
	if blocked:
		return false
	var player: Node2D = _player_ref.get_ref() as Node2D if _player_ref != null else null
	if player == null:
		player = get_tree().get_first_node_in_group(&"player") as Node2D
		if player != null:
			_player_ref = weakref(player)
	# 倒下之後死亡畫面接手；不要再對倒地的主角邀請移動、跳躍或互動。
	if player != null and player.has_method(&"is_dead") and player.call(&"is_dead"):
		return false
	# 站著看頭目登場時不能操作，也不提示操作。
	if player != null and player.has_method(&"is_watching") and player.call(&"is_watching"):
		return false
	if _answer_left > 0.0:
		return PromptLayout.claim_interaction(self, -1.0) and TextTraffic.claim(self, kind())
	# 手上舉著東西時只教怎麼丟；地上東西的說明等手空了再出（NE-612）。
	if text_kind == &"pickup" and (HudRules.boss_fight or player is Player and (player as Player).carry.held != null):
		return false
	var in_reach: bool = reach_check.call() if reach_check.is_valid() \
			else player != null and player.global_position.distance_to(global_position - offset) <= radius
	var wants := in_reach and not _said_enough() and (not is_instance_valid(interaction_owner) or Story.framing.is_interaction_prompt_target(interaction_owner))
	var lane := kind()
	if not wants:
		PromptLayout.release_interaction(self)
		TextTraffic.release(self)
		return false
	if TextTraffic.PROMPTS.has(lane):
		# 選到的互動對象永遠優先；其餘依距離排隊，只有最近的幾個展開（NE-510）。
		var selected := is_instance_valid(interaction_owner) and Story.framing.interaction_prompt_target() == interaction_owner
		var anchor := global_position - offset
		var distance := -1.0 if selected else (player.global_position.distance_to(anchor) if player != null else radius)
		if not PromptLayout.claim_interaction(self, distance + float(HudRules.text_rank(TextTraffic.NAMES[lane])) * LANE_GAP):
			TextTraffic.release(self)
			return false
	return TextTraffic.claim(self, lane)


## 這個提示是哪一種文字（TextTraffic.Voice）。
func kind() -> int:
	if voice == TextTraffic.Voice.INTERACTION and interaction_owner == null and not text.contains("{"):
		return TextTraffic.Voice.OBJECT_HINT
	return voice


## 正在讓位給對話、還沒淡完：對話等它收掉才開口，兩段字不會疊著出現。
func is_clearing_for_speech() -> bool:
	return _alpha > 0.05 and visible and not TextTraffic.beside_speech(kind())


func _interaction_superseded() -> bool:
	if not is_instance_valid(interaction_owner):
		return false
	var selected := Story.framing.interaction_prompt_target()
	return is_instance_valid(selected) and selected != interaction_owner


func _draw() -> void:
	if not _layout_allowed or _alpha <= 0.0 or _display_text.is_empty() or _font == null or _presentation_blocked():
		return
	var nudge := _local_nudge() + Vector2(_reject_offset(), 0.0)
	var rect := Rect2(_box.position + nudge, _box.size)
	UiStyle.shade(self, rect, _alpha)
	if _paragraph != null:
		_paragraph.draw(get_canvas_item(), rect.position + PADDING, Color(UiStyle.color(&"ink"), _alpha))
		return
	for segment in _segments:
		var origin := _text_baseline + nudge + Vector2(segment["x"], segment["y"] + CAP_PADDING.y)
		if segment["cap"]:
			var extent := Vector2(segment["w"], Keycap.size_of(segment["text"]).y)
			var cap := Rect2(rect.position + PADDING + Vector2(segment["x"], segment["y"] + (_line_height - extent.y) * 0.5), extent)
			# 按了沒用時，按鍵短暫轉紅。
			var fill := UiStyle.color(&"accent").lerp(UiStyle.color(&"danger"), clampf(_reject_left / (REJECT_TIME * (1.0 - REJECT_HOLD)), 0.0, 1.0))
			Keycap.draw(self, cap, segment["text"], _alpha, 12.0, fill)
			continue
		draw_string(_font, origin, segment["text"], HORIZONTAL_ALIGNMENT_LEFT, -1,
				segment["size"], Color(UiStyle.color(segment["color"]), _alpha))


## 被推開的提示：從文字框邊緣拉一條細線到自己原本位置下方的小圓點（物件上方），一眼看出它屬於誰。
func _draw_leader() -> void:
	if voice == TextTraffic.Voice.NONE or voice == TextTraffic.Voice.BOARD:
		return  # 跟著主角的讀數（挑戰倒數）與教學提示不屬於哪個物件，不用指回去
	if not _layout_allowed or _alpha <= 0.0 or _nudge.length() < 1.0 or _presentation_blocked():
		return
	var nudge := _local_nudge()
	var to := Vector2(0.0, _box.end.y + LEADER_STEM)
	# 從文字框離目標最近的邊出發，線才不會橫過自己的字；目標被字蓋住就不畫。
	var from := to.clamp(_box.position + nudge, _box.end + nudge)
	if from == to:
		return
	var color := Color(UiStyle.color(&"accent"), 0.7 * _alpha)
	# Clip in the real leader Node's world frame. Frobenius norm bounds a
	# transformed half-pixel stroke, including nonuniform scale/skew.
	var transform := _leader.global_transform
	if not is_finite(transform.determinant()) or is_zero_approx(transform.determinant()):
		_leader.draw_circle(to, LEADER_DOT, color)
		return
	var stroke_radius := 0.5 * sqrt(transform.x.length_squared() + transform.y.length_squared())
	var span_count := PromptLayout.leader_segments(_leader.to_global(from), _leader.to_global(to), _leader_spans, stroke_radius)
	for i in range(0, span_count, 2):
		_leader.draw_line(_leader.to_local(_leader_spans[i]), _leader.to_local(_leader_spans[i + 1]), color, 1.0)
	# The authored target remains visible, even when every line span is hidden.
	_leader.draw_circle(to, LEADER_DOT, color)
