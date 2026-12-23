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
## 按鍵帽的內距與和文字的間隔；顏色與 HUD 的情境提示按鍵帽一致。
const CAP_PADDING := Vector2(3, 1)
const CAP_GAP := 3.0
const CAP_FILL := Color("20333f")
const CAP_EDGE := Color("6c8997")
## 全像字幕的外觀：文字後面底色的不透明度（HDR 2D 以線性色彩混色，數值要接近 1 看起來才夠深）、兩端淡出的寬度（像素）、角標長度、掃描線間距與深淺。
const PLATE_COLOR := Color("0a141c")
const PLATE_ALPHA := 0.95
const PLATE_WING := 12.0
const PLATE_TICK := 3.0
const SCAN_STEP := 3.0
const SCAN_ALPHA := 0.16
## 展開：整體淡入的前這一段用來把字幕由一條線拉開，文字在後半段才淡入。
const OPEN_PORTION := 0.55
const TEXT_START := 0.4
const MIN_OPEN := 0.12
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

var enabled := true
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
## 被自動錯開時的位移（世界座標；目前、目標；x 橫向，y 往上為負）。
var _nudge := Vector2.ZERO
var _nudge_target := Vector2.ZERO
var _leader: Node2D
var _leader_spans: Array[Vector2] = []
## keycaps 模式的排版（文字或綁定改變時重算）：每段 {text, x, cap}，x 是相對文字框左緣的起點。
var _segments: Array[Dictionary] = []
var _reject_left := 0.0
var _rest_left := 0.0
static var _token_regex: RegEx
## 兩端淡出用的橫向漸層（左透明、右不透明）；所有提示共用一張。
static var _wing_texture: GradientTexture2D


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
		if _cursor.x > 0.0:
			_cursor = Vector2(0.0, _cursor.y + _line_height)
		var cursor := 0
		for found in _token_regex.search_all(sentence):
			_add_segment(sentence.substr(cursor, found.get_start() - cursor), false)
			var action := StringName(found.get_string(1))
			var label := InputBindings.primary_label(action) if InputMap.has_action(action) else found.get_string()
			_add_segment(label, true)
			cursor = found.get_end()
		_add_segment(sentence.substr(cursor), false)
	var width := 0.0
	for segment in _segments:
		width = maxf(width, segment["x"] + segment["w"])
	return Vector2(width, _cursor.y + _line_height)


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


func _add_segment(part: String, cap: bool) -> void:
	if not cap:
		part = part.strip_edges()
		if part.is_empty():
			return
	var tight := _segments.is_empty() or (not cap and "，。；：！？、）".contains(part.left(1)))
	var gap := 0.0 if tight or _cursor.x == 0.0 else CAP_GAP
	var width := _font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x
	if cap:
		width += CAP_PADDING.x * 2.0
	# 句尾只剩一個標點（「。」「！」）時跟著前一段留在同一行，不單獨掉到下一行。
	var trailing_mark := not cap and tight and part.length() <= 1
	if _cursor.x > 0.0 and _cursor.x + gap + width > _layout_width and not trailing_mark:
		_cursor = Vector2(0.0, _cursor.y + _line_height)
		gap = 0.0
	if not cap and width > _layout_width:
		var paragraph := WorldText.paragraph(part, text_kind, _layout_width)
		for i in paragraph.get_line_count():
			var span := paragraph.get_line_range(i)
			var line := part.substr(span.x, span.y - span.x).strip_edges()
			var line_width := _font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x
			_segments.append({"text": line, "cap": false, "x": 0.0, "y": _cursor.y, "w": line_width})
			_cursor.x = line_width
			if i < paragraph.get_line_count() - 1:
				_cursor = Vector2(0.0, _cursor.y + _line_height)
		return
	var start := _cursor.x + gap
	_segments.append({"text": part, "cap": cap, "x": start, "y": _cursor.y, "w": width})
	_cursor.x = start + width


## 目前是否在顯示（含淡入淡出中）；PromptLayout 只處理正在顯示的提示。
func is_showing() -> bool:
	return _layout_allowed and layout_requested()


## 目前的淡入程度與畫面上的字（畫面普查用）。
func display_alpha() -> float:
	return _alpha


func shown_text() -> String:
	return _display_text


## Hidden for lack of space is still eligible for the next layout pass.
func layout_requested() -> bool:
	return _rest_left <= 0.0 and enabled and visible and not _presentation_blocked() and not _display_text.is_empty() \
			and ((_alpha > 0.0 and not _interaction_superseded()) or _player_near())


## 沒被推開時文字框在世界座標的矩形。
func base_rect() -> Rect2:
	return get_global_transform() * _box


## 底板左右淡出的翼在世界座標有多寬：靠畫面邊時連翼一起留在畫面內，看起來才不像被切掉。
func edge_reach() -> float:
	return PLATE_WING * absf(get_global_transform().get_scale().x)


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
	var near := enabled and _player_near()
	if near or _alpha > 0.0:
		PromptLayout.update()
	else:
		_nudge_target = Vector2.ZERO
		if _far_away():
			_rest_left = randf_range(REST_TIME.x, REST_TIME.y)
	var target := 1.0 if near and _layout_allowed else 0.0
	var previous := _alpha
	var previous_nudge := _nudge
	_alpha = 0.0 if not near and previous > 0.0 and _interaction_superseded() else move_toward(_alpha, target, FADE_SPEED * delta)
	if _nudge != _nudge_target:
		if previous <= 0.0 or Settings.get_reduce_ui_motion() or not PromptLayout.can_slide(self, _nudge_target):
			# Pick a safe reading position before fading in; never sweep text through actors.
			_nudge = _nudge_target
		else:
			_nudge = _nudge.move_toward(_nudge_target, NUDGE_SPEED * delta)
	if _alpha != previous or _alpha > 0.0 or _nudge != previous_nudge:
		queue_redraw()
		_leader.queue_redraw()


func _far_away() -> bool:
	var player := _player_ref.get_ref() as Node2D if _player_ref != null else null
	return player != null and player.global_position.distance_squared_to(global_position - offset) > pow(radius + FAR_AWAY, 2.0)


func _presentation_blocked() -> bool:
	return get_tree().paused or GameplayLock.is_locked() or Story.is_cinematic_active() or DialogueLayer.radio_visible()


func _player_near() -> bool:
	# A modal owns interaction; the invitation to start another action should fade
	# out with the normal prompt animation and return after control is released.
	if _presentation_blocked():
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
	var in_reach: bool = reach_check.call() if reach_check.is_valid() \
			else player != null and player.global_position.distance_to(global_position - offset) <= radius
	var wants := in_reach and (not is_instance_valid(interaction_owner) or Story.framing.is_interaction_prompt_target(interaction_owner))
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
	var open := plate_open(_alpha)
	var ink := text_alpha(_alpha)
	_draw_plate(rect, open, _alpha)
	if ink <= 0.0:
		return
	if _paragraph != null:
		_paragraph.draw(get_canvas_item(), rect.position + PADDING, Color(Palette.UI_TEXT, ink))
		return
	for segment in _segments:
		var origin := _text_baseline + nudge + Vector2(segment["x"], segment["y"] + CAP_PADDING.y)
		if segment["cap"]:
			var cap := Rect2(rect.position + PADDING + Vector2(segment["x"], segment["y"]), Vector2(segment["w"], _line_height))
			Keycap.draw(self, cap, segment["text"], _font, _font_size, ink)
			continue
		draw_string(_font, origin, segment["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, Color(Palette.UI_TEXT, ink))


## 字幕展開的程度（0～1）：淡入的前段由一條線拉開。「減少動態」時不展開，直接是整片。
static func plate_open(alpha: float) -> float:
	if Settings.get_reduce_ui_motion():
		return 1.0
	return clampf(MIN_OPEN + (1.0 - MIN_OPEN) * smoothstep(0.0, OPEN_PORTION, alpha), 0.0, 1.0)


## 文字的不透明度：字幕拉開之後才淡入；完全顯示時是 1。「減少動態」時跟著整體淡入。
static func text_alpha(alpha: float) -> float:
	if Settings.get_reduce_ui_motion():
		return clampf(alpha, 0.0, 1.0)
	return smoothstep(TEXT_START, 1.0, alpha)


## 全像字幕的底：中間（文字後面）夠深，兩端淡出；上下細亮線、四個角標與掃描線。open 是垂直展開的程度。
func _draw_plate(rect: Rect2, open: float, alpha: float) -> void:
	var height := maxf(1.0, rect.size.y * open)
	var body := Rect2(rect.position.x, rect.get_center().y - height * 0.5, rect.size.x, height)
	var wing := _wing()
	# 底色比文字早到位：淡入到一半時字後面就已經夠深，文字不會直接壓在亮的場景上。
	var fill := Color(PLATE_COLOR, PLATE_ALPHA * smoothstep(0.0, TEXT_START + 0.1, alpha))
	draw_rect(body, fill)
	draw_texture_rect(wing, Rect2(body.position.x - PLATE_WING, body.position.y, PLATE_WING, height), false, fill)
	draw_texture_rect(wing, Rect2(body.end.x, body.position.y, -PLATE_WING, height), false, fill)
	var y := body.position.y + SCAN_STEP
	var scan := Color(0.0, 0.0, 0.0, SCAN_ALPHA * alpha)
	while y < body.end.y - 1.0:
		draw_line(Vector2(body.position.x, y), Vector2(body.end.x, y), scan, 1.0)
		y += SCAN_STEP
	# 負的寬度＝左右鏡像（右端由不透明淡到透明）。
	# 剛展開的那一瞬間亮線最亮，像投影機剛打亮。
	var edge := Palette.CYAN.lerp(Palette.DANGER, clampf(_reject_left / (REJECT_TIME * (1.0 - REJECT_HOLD)), 0.0, 1.0))
	var line := Color(edge, alpha * lerpf(1.0, 0.6, open))
	for edge_y: float in [body.position.y, body.end.y]:
		draw_line(Vector2(body.position.x, edge_y), Vector2(body.end.x, edge_y), line, 1.0)
		draw_texture_rect(wing, Rect2(body.position.x - PLATE_WING, edge_y - 0.5, PLATE_WING, 1.0), false, line)
		draw_texture_rect(wing, Rect2(body.end.x, edge_y - 0.5, -PLATE_WING, 1.0), false, line)
	var tick := minf(PLATE_TICK, height * 0.5)
	var bright := Color(edge.lightened(0.35), alpha)
	for corner_x: float in [body.position.x, body.end.x]:
		draw_line(Vector2(corner_x, body.position.y), Vector2(corner_x, body.position.y + tick), bright, 1.0)
		draw_line(Vector2(corner_x, body.end.y), Vector2(corner_x, body.end.y - tick), bright, 1.0)


static func _wing() -> GradientTexture2D:
	if _wing_texture == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 0))
		gradient.set_color(1, Color(1, 1, 1, 1))
		_wing_texture = GradientTexture2D.new()
		_wing_texture.gradient = gradient
		_wing_texture.width = 16
		_wing_texture.height = 1
	return _wing_texture


## 被推開的提示：從文字框下緣拉一條細線到自己原本位置下方的小圓點（物件上方），一眼看出它屬於誰。
func _draw_leader() -> void:
	if not _layout_allowed or _alpha <= 0.0 or _nudge.length() < 1.0 or _presentation_blocked():
		return
	var nudge := _local_nudge()
	var from := Vector2(nudge.x, _box.end.y + nudge.y)
	var to := Vector2(0.0, _box.end.y + LEADER_STEM)
	var color := Color(Palette.CYAN, 0.7 * _alpha)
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
