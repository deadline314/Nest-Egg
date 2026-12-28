class_name CutscenePlayer
extends CanvasLayer
## 過場動畫播放器：依資料檔的步驟（scene、camera、actor、move、say、fx、title…）逐步演出。
## 演出時暫停遊戲，結束後還原暫停狀態與滑鼠模式。Esc 跳過整段；確認鍵／射擊／點擊推進台詞。
## 任何壞掉的步驟只記錄「場景 id 第 n 步」的錯誤並略過，不會卡住遊戲。
##
## 步驟一覽見 CutsceneChecker.STEP_FIELDS；資料格式說明在 design/10-presentation/DESIGN.md。

signal finished(scene_id: StringName)

const LAYER := UiLayers.CUTSCENE
const SCREEN := Vector2(640, 360)
const CENTER := Vector2(320, 180)
const NOISE_SHADER := "res://ui/transition/transition.gdshader"
const TITLE_FADE := 0.5
const DocumentReader := preload("res://ui/inventory/document_reader.gd")
const InventoryLabels := preload("res://ui/inventory/inventory_labels.gd")
const ChoicePanel := preload("res://game/cutscene/cutscene_choice_panel.gd")
## 文字框擠不下時鏡頭讓位的時間（秒，NE-492）。
const ROOM_CAMERA_TIME := 0.35
## 最重要的那一句（ST-93）：慢慢靠近、講完停一下、退回來各幾秒。
const CLOSER_TIME := 1.8
const CLOSER_HOLD := 0.5
const CLOSER_BACK_TIME := 0.9
## 效果層（色調、閃光、雜訊、淡入淡出、黑邊、字幕、對話）的 z_index 起點，需高於任何角色零件。
const EFFECT_Z := 200
## 按鍵提示（press 步驟）在畫面上的高度：下黑邊上面一點。
const PRESS_Y := 292.0
## 過場閃電預設的距離（公里）：雷聲約 3 秒後到。
const LIGHTNING_KM := 1.0

var _shoot_press := preload("res://ui/analog_press_edge.gd").new()

var scene_id: StringName = &""
## 播放速度倍率（測試用；1 = 正常）。
var speed := 1.0
## 本段跳過（Esc 或設定要求）。
var skipping := false
## 走路前等演員站好的時限（秒，真實時間，不受 speed 影響；最長的姿勢切換是 1.7 秒）：超過就放到地板線繼續播，不讓玩家卡在過場裡。
var stand_timeout := 5.0
## 玩家主動按了略過（與 end 步驟或播完不同；接續的場景據此一併略過）。
var user_skipped := false
var steps_run := 0

var cam_pos: Vector2 = CENTER:
	set(value):
		cam_pos = value
		_apply_camera()
var cam_zoom: float = 1.0:
	set(value):
		cam_zoom = maxf(0.1, value)
		_apply_camera()

var _steps: Array = []
var _handlers: Dictionary[String, Callable] = {}
var _stage: StageLibrary.Stage
var _stage_holder: Node2D
## 舞台背景圖的範圍：文字框讓位時鏡頭不能拍到它以外（NE-492）。
var _stage_art := TextBoxPlacement.DEFAULT_ART
var _actors: Dictionary[StringName, CutsceneActor] = {}
var _root: Control
var _dialogue: CutsceneDialogue
var _fade: ColorRect
var _initial_cover_pending := false
## 換場景的淡入：畫面一開始變亮，人就要在場上。淡入進行中先執行緊接著的登場步驟，其他步驟等淡入完才開始（總長不變）。
var _reveal: Tween
## 最近一次有人登場是哪一格。登場那一格裡零秒的伸手馬上擺好，不等下一格：切鏡後第一個看得見的格子，人、手和手上的東西就都在定位。
var _entered_on := -1
var _tint: ColorRect
var _flash: ColorRect
## 舞台的閃電（BG-102）：和關卡同一套時間結構，只亮舞台的天空層；-1＝沒有在閃。
var _bolt := LightningBolt.new()
var _bolt_time := -1.0
var _bolt_rng := RandomNumberGenerator.new()
## 還沒傳到的雷聲：剩幾秒（過場自己的時鐘，遊戲暫停時照走；-1＝沒有）、音量、音高。
var _thunder_left := -1.0
var _thunder_db := 0.0
var _thunder_pitch := 1.0
## 滴水（NE-685）：跨舞台一直滴，直到劇本叫它停。_drip_wait 是離下一滴還有幾秒、_drip_land 是這一滴還有幾秒落地（-1＝沒有）。
const DRIP_GAP := Vector2(0.75, 1.55)
var _drip_sound: StringName = &""
var _drip_near: StringName = &""  ## 這一滴也落在畫面上的水窪裡時，再疊上這個很近的聲音
var _drip_db := 0.0
var _drip_wait := -1.0
var _drip_land := -1.0
var _drip_seen := false
var _drip_rng := RandomNumberGenerator.new()
var _noise: ColorRect
var _center_text: Label
var _center_sub: Label
var _narration: Label
var _skip_hint: Label
## 「Escape 跳過」平常不顯示：按了任何鍵、手把鍵或滑鼠鍵之後才淡入，停一會兒再淡出（電影化過場的慣例，畫面上不常駐操作字）。
const SKIP_HINT_HOLD := 3.0
const SKIP_HINT_FADE := 0.25
var _skip_hint_left := 0.0
var _advance_requested := false
var _shake := 0.0
var _shake_time := 0.0
var _running := false
var _lock_token := 0
var _framing_token := 0
var _tweens: Array[Tween] = []
## 疊加模式：不蓋黑底、不放舞台，直接在遊戲畫面上演出（右臂雜訊、警報等短演出）。
var _overlay_mode := false
## 目前執行的步驟位置（錯誤訊息用）與下一步是否也是台詞（決定要不要收起對話框）。
var _current_where := ""
var _next_is_say := false
var _cam_tween: Tween  ## 正在移動的鏡頭；下一個鏡頭指令來了就停，不會兩個一起拉
var _choice: ChoicePanel
var _choice_reader: DocumentReader
var _choice_map: QuestMapScreen
var _choice_options: Array[Dictionary] = []
## 目前的選擇步驟（含 default）；沒有選擇時為空。
var _choice_step: Dictionary = {}
var _chosen := -1
var _pending_steps: Array = []
var _playable: CutscenePlayable   ## 正在玩的那一段（play 步驟）
var _skip_defaults_pending := false
var _skip_defaults_request := 0
var _skip_defaults_payload: Dictionary = {}



func _init() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 20 # Actor 0 → held prop 10 → 相依接觸 20，各階段只發布一次。
	_handlers = {
		"scene": _do_scene, "letterbox": _do_letterbox, "camera": _do_camera, "actor": _do_actor,
		"pose": _do_pose, "gesture": _do_gesture, "move": _do_move, "face": _do_face, "remove": _do_remove, "say": _do_say,
		"narrate": _do_narrate, "title": _do_title, "fx": _do_fx, "sfx": _do_sfx, "wait": _do_wait,
		"fade": _do_fade, "transition": _do_transition, "end": _do_end,
		"choice": _do_choice, "branch": _do_branch,
		"prop": _do_prop,
		"reach": _do_reach,
		"prop_move": _do_prop_move, "prop_hold": _do_prop_hold,
		"prop_release": _do_prop_release, "prop_visible": _do_prop_visible,
		"part_layer": _do_part_layer, "part_slip": _do_part_slip,
		"world_action": _do_world_action,
		"play": _do_play, "film": _do_film, "press": _do_press, "part": _do_part, "part_done": _do_part_done,
	}


func is_running() -> bool:
	return _running


func _do_world_action(step: Dictionary) -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Player
	var action := WorldPropAction.new()
	var id: Variant = step.get("id")
	var presentation_only: bool = id is String and WorldPropAction.is_presentation_only(id)
	var valid := _overlay_mode and id is String and player != null and player.interaction != null and player.interaction.active
	if valid:
		player._visual.clear_interaction_action()
		valid = action.start(id, player, String(scene_id))
	if not valid:
		action.close()
		_world_action_failed(action.error, action.failure_hint, presentation_only)
		return
	player._visual.interaction_action = action
	while _running and not skipping and not action.done and is_inside_tree():
		await get_tree().process_frame
	if not _running or skipping:
		action.close()
	elif action.failed:
		if presentation_only and is_instance_valid(player):
			player._visual.clear_interaction_action()
		_world_action_failed(action.error, action.failure_hint, presentation_only)


func _world_action_failed(reason: String, hint: StringName, presentation_only: bool) -> void:
	if presentation_only:
		push_warning("[Cutscene] %s optional world action unavailable: %s" % [_current_where, reason])
		return
	push_warning("[Cutscene] %s world action cancelled: %s" % [_current_where, reason])
	Story.reset_active_presentation(&"world_action_unavailable")
	if _running:
		cancel()
	var copy := {"zh":"暫時無法完成互動，請稍後再試。", "ja":"今はできません。少し待ってから、もう一度お試しください。", "en":"You can't do that right now. Try again in a moment."}
	if hint == &"stance":
		copy = {"zh":"請站穩並放下手上物品，再試一次。", "ja":"平らな所に立ち、手の物を置いてから、もう一度お試しください。", "en":"Stand still, put down what you're holding, and try again."}
	elif hint == &"route":
		copy = {"zh":"前方受阻，換個站位再試。", "ja":"前がふさがっています。別の場所に立ってください。", "en":"Something's in the way. Try standing somewhere else."}
	EventBus.toast_requested.emit(copy.get(Story.language, copy["zh"]))


## 開始播放。scene 是場景資料（含 steps）。
func play(id: StringName, scene: Dictionary) -> void:
	if _running or not is_inside_tree():
		push_warning("[Cutscene] 播放器已在播放或不在場景樹中：%s" % id)
		return
	_shoot_press.sync()
	_drip_wait = -1.0
	_drip_land = -1.0
	scene_id = id
	var raw: Variant = scene.get("steps", [])
	_steps = raw.duplicate(true) if typeof(raw) == TYPE_ARRAY else []
	_overlay_mode = bool(scene.get("overlay", false))
	var silence: Variant = scene.get("silence_music", false)
	if silence is bool and silence:
		add_to_group(Music.SILENCE_GROUP)
	var ambience: Variant = scene.get("ambience_only", "")
	if ambience is String and not ambience.is_empty():
		Ambience.restrict_layers(self, StringName(ambience))
	_build_ui()
	if not _overlay_mode:
		_framing_token = Story.framing.acquire(self)
		add_to_group(UiLayers.HIDES_LEVEL_GROUP)
	Story.framing.safe_rect_changed.connect(_layout_safe_rect)
	InputBindings.bindings_changed.connect(_refresh_skip_hint)
	_layout_safe_rect(Story.framing.safe_rect())
	EventBus.cinematic_started.emit()
	_lock_token = GameplayLock.acquire(self, Input.MOUSE_MODE_HIDDEN)
	Fx.reset_time()
	_running = true
	_run.call_deferred()


## 跳到結尾。
func skip() -> void:
	if Story.choice_save_pending():
		return
	user_skipped = true
	skipping = true
	_advance_requested = true


## 正在執行的步驟的下一步在 _steps 裡的位置（目前這一步是 _step_at - 1）。
var _step_at := 0


func _run() -> void:
	if not _running or not is_inside_tree():
		return
	var index := 0
	while index < _steps.size():
		var raw: Variant = _steps[index]
		index += 1
		if skipping:
			await _resolve_skip_defaults({"scene": {"steps": _steps.slice(index - 1)}})
			if not _running or not is_inside_tree():
				return
			break
		if typeof(raw) != TYPE_DICTIONARY:
			push_error("[Cutscene] 場景 %s 第 %d 步不是物件，已略過" % [scene_id, index])
			continue
		var step: Dictionary = raw
		var kind := str(step.get("do", ""))
		if kind == "end":
			break
		var handler: Callable = _handlers.get(kind, Callable())
		if not handler.is_valid():
			push_error("[Cutscene] 場景 %s 第 %d 步的動作「%s」不存在，已略過" % [scene_id, index, kind])
			continue
		if _reveal != null and not _is_entrance(step):
			await _wait_tween(_reveal)
			_reveal = null
			if not _running or not is_inside_tree():
				return
		_current_where = "場景 %s 第 %d 步（%s）" % [scene_id, index, kind]
		_step_at = index
		_next_is_say = index < _steps.size() and typeof(_steps[index]) == TYPE_DICTIONARY \
				and str((_steps[index] as Dictionary).get("do", "")) == "say"
		await handler.call(step)
		if not _running or not is_inside_tree():
			return
		if not _pending_steps.is_empty():
			for offset in _pending_steps.size():
				_steps.insert(index + offset, _pending_steps[offset])
			_pending_steps.clear()
		steps_run += 1
	if _reveal != null:
		await _wait_tween(_reveal)
	await _finish()


## 登場：不花時間、只決定人一出現時在哪裡、手上拿著什麼的步驟。走路、開門、換姿勢、說話都不算，照舊等淡入完。
static func _is_entrance(step: Variant) -> bool:
	if not step is Dictionary:
		return false
	var kind := str(step.get("do", ""))
	match kind:
		"actor", "prop_hold":
			return true
		"reach", "prop_move":
			return is_zero_approx(float(step.get("time", 1.0)))
		"letterbox":
			return not bool(step.get("wait", false))   # 不等待的黑邊步驟什麼都不做，不能擋在人登場之前
	return false



func _finish() -> void:
	if not _running:
		return
	for tween in _tweens:
		if tween != null and tween.is_valid():
			tween.kill()
	_running = false
	_root.visible = false
	_show_level()
	# 過場在雷聲傳到之前結束：雷聲照樣響（接在畫面後面），不被吞掉。
	if _thunder_left >= 0.0 and not skipping:
		_play_thunder()
	Ambience.release_layers(self)
	if is_in_group(Music.SILENCE_GROUP):
		remove_from_group(Music.SILENCE_GROUP)
	Transition.abort_owned(self)
	GameplayLock.release(_lock_token)
	_lock_token = 0
	Story.framing.release(_framing_token)
	_framing_token = 0
	finished.emit(scene_id)
	queue_free()


func _exit_tree() -> void:
	# 過場結束：舞台的整張背景圖沒有人在用了，放掉（BG-32）。
	TextureRelease.request()
	Ambience.release_layers(self)
	_running = false
	skipping = true
	Transition.abort_owned(self)
	Story.framing.release(_framing_token)
	GameplayLock.release(_lock_token)
	for tween in _tweens:
		if tween != null and tween.is_valid():
			tween.kill()


## 中止不等同跳過：不套用尚未做出的選項、旗標或完成事件。
func cancel() -> void:
	_running = false
	skipping = true
	_advance_requested = true
	Ambience.release_layers(self)
	if is_in_group(Music.SILENCE_GROUP):
		remove_from_group(Music.SILENCE_GROUP)
	Transition.abort_owned(self)
	for tween in _tweens:
		if tween != null and tween.is_valid():
			tween.kill()
	GameplayLock.release(_lock_token)
	_lock_token = 0
	Story.framing.release(_framing_token)
	_framing_token = 0
	if is_instance_valid(_root):
		_root.hide()
	_show_level()
	queue_free()


## 過場的畫面收掉的同一刻，底下的關卡要重新畫出來。
func _show_level() -> void:
	if is_in_group(UiLayers.HIDES_LEVEL_GROUP):
		remove_from_group(UiLayers.HIDES_LEVEL_GROUP)


# ---------------------------------------------------------------------------
# 輸入
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	AimInput.observe(event)
	var shoot_pressed := _shoot_press.is_action_pressed(event, &"shoot")
	if not _running:
		return
	if event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton):
		_skip_hint_left = SKIP_HINT_HOLD
	if is_instance_valid(_choice_map):
		return
	if is_instance_valid(_choice_reader):
		if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause"):
			_choice_reader.dismissed.emit()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"ui_up", true) or event.is_action_pressed(&"ui_down", true):
			_choice_reader.scroll(1 if event.is_action_pressed(&"ui_down", true) else -1)
			get_viewport().set_input_as_handled()
		return
	if choice_active():
		if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause"):
			if _choice_step.get("cancel_choice_on_back", false) == true:
				Story.cancel_active_choice(self)
			else:
				skip()
			get_viewport().set_input_as_handled()
		return  # focused buttons handle keyboard, controller and pointer confirmation
	if event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel"):
		skip()
		get_viewport().set_input_as_handled()
	elif _playable != null:
		get_viewport().set_input_as_handled()   # 走路與互動由那一段自己讀，這裡只是不讓底下的關卡收到
	elif _pressing and event.is_action_pressed(&"interact"):
		_advance_requested = true
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_accept") or shoot_pressed or event.is_action_pressed(&"jump") \
			or (event.is_action_pressed(&"interact") and _overlay_mode and _dialogue.visible \
				and Story.current_presentation_context().get("framing_source") == "object") \
			or (event is InputEventMouseButton and event.is_pressed() and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT):
		if _dialogue.visible and not _dialogue.is_complete():
			_dialogue.complete()
		else:
			_advance_requested = true
		get_viewport().set_input_as_handled()
	else:
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# 介面
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiKit.theme()
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.0 if _overlay_mode else 1.0)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.z_index = WorldLayers.STAGE_BACK - 100  # 舞台背景各層在 STAGE_BACK，黑底要再低一點才不會蓋住它們
	_root.add_child(backdrop)
	_stage_holder = Node2D.new()
	_root.add_child(_stage_holder)
	# 疊在舞台上的效果層（由下到上）：色調、閃光、雜訊、黑邊、淡入淡出、對話。
	_tint = _overlay(Color(0, 0, 0, 0))
	_flash = _overlay(Color(1, 1, 1, 0))
	_noise = _make_noise_rect()
	_initial_cover_pending = not _overlay_mode
	_fade = _overlay(Color(0, 0, 0, 1.0 if _initial_cover_pending else 0.0))
	# 章名與地點用時刻標題的字體（NE-422）。
	_center_text = UiKit.with_role_font(UiKit.label("", UiKit.FS_DISPLAY, UiStyle.color(&"ink"), HORIZONTAL_ALIGNMENT_CENTER), &"display") as Label
	_center_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_center_text.offset_top = -12
	_center_text.language = Story.language
	_center_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_center_text.modulate.a = 0.0
	_root.add_child(_center_text)
	# 副標用亮字加一圈淡淡的暗邊：夜景與霧裡都讀得出來，不加黑底（BG-116）
	_center_sub = UiKit.heavy(UiKit.label("", UiKit.FS_BODY, UiStyle.color(&"ink"), HORIZONTAL_ALIGNMENT_CENTER))
	_add_dark_rim(_center_sub)
	_center_sub.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center_sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_center_sub.offset_top = 36
	_center_sub.modulate.a = 0.0
	_root.add_child(_center_sub)
	# 旁白是要讀的句子，自己一個內文標籤：和章名共用的話，像素大字會把內文字級蓋掉（ST-89）
	_narration = UiKit.label("", UiKit.FS_BODY)
	_narration.add_theme_font_override(&"font", UiStyle.strong_font())
	_add_dark_rim(_narration)
	_narration.language = Story.language
	_narration.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_narration.modulate.a = 0.0
	_root.add_child(_narration)
	_dialogue = CutsceneDialogue.new()
	_root.add_child(_dialogue)
	_skip_hint = UiKit.label("", UiKit.FS_BODY, UiStyle.color(&"muted"), HORIZONTAL_ALIGNMENT_RIGHT)
	KeyLegend.attach_key(_skip_hint, &"ui_cancel", true)  # 和「繼續」同樣的按鍵帽，暗一階
	_refresh_skip_hint()
	_skip_hint.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_skip_hint.offset_left = -110
	_skip_hint.offset_right = -10
	_skip_hint.offset_top = 6
	_skip_hint.modulate.a = 0.0
	_root.add_child(_skip_hint)
	# 角色骨架的零件有自己的 z_index，會畫在同層的淡入淡出、黑邊與對話之上；效果層一律拉高。
	var z := EFFECT_Z
	for child in _root.get_children():
		if child != _stage_holder and child != _root.get_child(0):
			(child as CanvasItem).z_index = z
			z += 1
	_isolate_ui_lighting(_root)


## The stage's CanvasModulate and local lights share this canvas with dialogue.
## UI stays unshaded; the physical stage branch and custom FX shaders stay owned.
func _isolate_ui_lighting(node: Node) -> void:
	if node == _stage_holder:
		return
	if node is CanvasItem:
		LightKit.mark_emissive(node)
	# Scrollbars are internal children, and need the same UI lighting as their panel.
	for child: Node in node.get_children(true):
		_isolate_ui_lighting(child)


func _overlay(color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(rect)
	return rect


func _make_noise_rect() -> ColorRect:
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.visible = false
	var shader := load(NOISE_SHADER) as Shader
	if shader != null:
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter(&"kind", int(Transition.Kind.GLITCH))
		material.set_shader_parameter(&"accent", UiStyle.color(&"accent"))
		material.set_shader_parameter(&"aspect", SCREEN.x / SCREEN.y)
		rect.material = material
	_root.add_child(rect)
	return rect


func _apply_camera() -> void:
	if _stage_holder == null:
		return
	_stage_holder.scale = Vector2.ONE * cam_zoom
	_stage_holder.position = get_viewport().get_visible_rect().size * 0.5 - cam_pos * cam_zoom + _shake_offset()
	if _stage != null:
		_stage.apply_parallax(cam_pos)


## 文字框不蓋住講者（NE-492）：對話框（下或上）與選擇框（四個角）挑不蓋住在場演員臉與上半身的位置；
## 目前的位置還可以就不換（不跳來跳去）。allow_camera 時（一句台詞或一個選擇剛出現）都蓋到就讓鏡頭讓位。
## 算法和靜態檢查共用（TextBoxPlacement、CutsceneChecker.text_box_problems）。
func _place_text_boxes(allow_camera: bool) -> void:
	if _stage_holder == null or not is_instance_valid(_root):
		return
	var screen := get_viewport().get_visible_rect().size
	var safe := Story.framing.safe_rect()
	var actors := _reading_actors()
	var protected := TextBoxPlacement.protected_rects(actors, cam_pos, cam_zoom, screen)
	if is_instance_valid(_choice) and _choice.is_visible_in_tree():
		var choices := _choice.candidate_rects()
		var pick := TextBoxPlacement.first_free(choices, protected, safe, _choice.corner)
		if pick < 0 and allow_camera:
			pick = _make_room(actors, screen, safe, choices)
		if pick >= 0:
			_choice.use_corner(pick)
		return
	if not _dialogue.is_visible_in_tree():
		return
	var boxes := _dialogue.box_candidates()
	var slot := TextBoxPlacement.first_free(boxes, protected, safe, 1 if _dialogue.at_top else 0)
	if slot < 0 and allow_camera:
		slot = _make_room(actors, screen, safe, boxes)
	if slot >= 0:
		_dialogue.set_at_top(slot == 1)


func _make_room(actors: Array[Dictionary], screen: Vector2, safe: Rect2, candidates: Array[Rect2]) -> int:
	var room := TextBoxPlacement.make_room(actors, cam_pos, cam_zoom, screen, safe, candidates, _stage_art)
	if not bool(room["ok"]):
		return -1
	var target_pos: Vector2 = room["cam"]
	var target_zoom: float = room["zoom"]
	if Settings.get_reduce_ui_motion() or skipping:
		cam_pos = target_pos
		cam_zoom = target_zoom
		_apply_camera()
	else:
		var tween := _new_tween()
		tween.set_parallel(true)
		tween.tween_property(self, "cam_pos", target_pos, ROOM_CAMERA_TIME).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		tween.tween_property(self, "cam_zoom", target_zoom, ROOM_CAMERA_TIME).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	return int(room["index"])


## 在場、看得到的演員：舞台座標的腳底與文字框要避開的身高。
func _reading_actors() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id: StringName in _actors:
		var actor := _actors[id]
		if is_instance_valid(actor) and actor.is_visible_in_tree():
			result.append({"id": String(id), "feet": _stage_holder.to_local(actor.global_position), "tall": actor.reading_height()})
	return result


func _shake_offset() -> Vector2:
	if _shake <= 0.01:
		return Vector2.ZERO
	return Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake


func _process(delta: float) -> void:
	if not _running:
		return
	_fade_skip_hint(delta)
	if not skipping:
		_place_text_boxes(false)
		for id: StringName in _actors:
			var actor := _actors[id]
			if is_instance_valid(actor) and actor.hand_targets_active():
				actor.refresh_bound_contacts()
		if _stage != null:
			_stage.follow_hands()
	if _shake_time > 0.0:
		_shake_time -= delta
		if _shake_time <= 0.0:
			_shake = 0.0
		_apply_camera()
	if _bolt_time >= 0.0:
		_bolt_time += delta * speed
		var done := _bolt_time >= _bolt.duration or skipping
		if is_instance_valid(_stage):
			_stage.set_lightning(0.0 if done else _bolt.level_at(_bolt_time) * _bolt.strength, _bolt.sky_x)
		if done:
			_bolt_time = -1.0
	if _thunder_left >= 0.0:
		_thunder_left -= delta * speed
		if _thunder_left < 0.0:
			_play_thunder()
	_step_drip(delta * speed)


## 一滴落地的那一刻才出聲；停了以後，已經落下的那一滴還是會落完。
func _step_drip(delta: float) -> void:
	if _drip_land >= 0.0:
		_drip_land -= delta
		if _drip_land < 0.0 and not skipping:
			Sfx.play(_drip_sound, _drip_db)
			if _drip_seen and _drip_near != &"":
				Sfx.play(_drip_near)
	if _drip_wait >= 0.0:
		_drip_wait -= delta
		if _drip_wait < 0.0:
			_drip_wait = _drip_rng.randf_range(DRIP_GAP.x, DRIP_GAP.y)
			_drip_land = _stage.drip() if is_instance_valid(_stage) else 0.0
			_drip_seen = _drip_land > 0.0


func _new_tween() -> Tween:
	var tween := create_tween()
	tween.set_speed_scale(speed)
	_tweens.append(tween)
	return tween


## 等待秒數；被跳過時立刻返回。
func _wait_time(seconds: float) -> void:
	var left := seconds
	while left > 0.0 and not skipping and _running:
		await get_tree().process_frame
		left -= get_process_delta_time() * speed


func _wait_tween(tween: Tween) -> void:
	while tween.is_valid() and not skipping and _running:
		await get_tree().process_frame


func _need_actor(step: Dictionary) -> CutsceneActor:
	var id := StringName(str(step.get("id", "")))
	var actor: CutsceneActor = _actors.get(id)
	if actor == null:
		push_error("[Cutscene] %s：找不到角色「%s」，已略過" % [_current_where, id])
	return actor


static func _vec(value: Variant, fallback: Vector2) -> Vector2:
	return StageLayers.vec2_of(value, fallback)


# ---------------------------------------------------------------------------
# 步驟
# ---------------------------------------------------------------------------

func _prop_action_node(step: Dictionary) -> Node2D:
	var issue := CutscenePropAction.problem(step)
	if not issue.is_empty():
		push_error("[Cutscene] %s: %s" % [_current_where, issue])
		return null
	var node := _stage.prop_node(step["id"]) if _stage != null else null
	if node == null:
		push_error("[Cutscene] %s: prop unavailable: %s" % [_current_where, step["id"]])
	return node


func _do_prop_visible(step: Dictionary) -> void:
	if _prop_action_node(step) != null:
		_stage.set_prop_visible(step["id"], step["visible"])


func _do_prop_release(step: Dictionary) -> void:
	if _prop_action_node(step) == null:
		return
	if not _stage.release_prop(step["id"]):
		push_error("[Cutscene] %s: prop is not held: %s" % [_current_where, step["id"]])
	elif not skipping and not _script_sfx_nearby():
		CutsceneFoley.play_prop(str(step["id"]))


func _do_prop_hold(step: Dictionary) -> void:
	if _prop_action_node(step) == null:
		return
	var actor := _actors.get(StringName(step["actor"])) as CutsceneActor
	var take := func() -> String:
		return _stage.hold_prop(step["id"], actor, StringName(step["hand"]), _vec(step["point"], Vector2.INF), bool(step.get("follow_rotation", false)), _vec(step.get("hang"), Vector2.INF), bool(step.get("in_place", false)), bool(step.get("over_hand", false)))
	var issue: String = take.call()  # 手已經碰到就馬上握住；多等一格，東西會先蓋住手
	if not issue.is_empty():
		await get_tree().process_frame  # 先讓最後一次接觸 IK 完成，才核對真實握點。
		if not _running or skipping:
			return
		issue = take.call()
	if not issue.is_empty():
		push_error("[Cutscene] %s: %s" % [_current_where, issue])
	elif not _script_sfx_nearby():
		CutsceneFoley.play_prop(str(step["id"]))


## 劇本在這一步的前後一步已經手寫音效時，自動的小動作聲不重複播（BG-133）。
func _script_sfx_nearby() -> bool:
	for at in [_step_at - 2, _step_at]:
		if at >= 0 and at < _steps.size() and typeof(_steps[at]) == TYPE_DICTIONARY and str((_steps[at] as Dictionary).get("do", "")) == "sfx":
			return true
	return false


func _do_prop_move(step: Dictionary) -> void:
	var node := _prop_action_node(step)
	if node == null:
		return
	var hold := _stage.prop_hold(step["id"])
	# 拿著的東西位置跟手走，但可以在手指間轉（筷子尖轉向嘴邊）。
	if hold != null and (step.has("to") or hold.follows_hand()):
		push_error("[Cutscene] %s: held prop transform is driven by its hand" % _current_where)
		return
	if step.has("to") and node is StageLayers._Sprite and node.anchored():
		push_error("[Cutscene] %s: anchored part can rotate but cannot leave its hinge" % _current_where)
		return
	var target := node.position
	if step.has("to"):
		var parent := node.get_parent() as Node2D
		if parent == null or not parent.global_transform.is_finite() or absf(parent.global_transform.determinant()) < 0.000001:
			push_error("[Cutscene] %s: prop parent transform is singular" % _current_where)
			return
		target = parent.to_local(_stage.to_global(_vec(step["to"], node.position)))
	var duration := float(step.get("time", CutscenePropAction.DEFAULT_TIME))
	if duration == 0.0:
		if step.has("to"):
			node.position = target
		if step.has("open") and node is StageLayers._Sprite:
			node.openness = float(step["open"])
		if step.has("angle") and hold == null:
			node.rotation = float(step["angle"])
		elif hold != null:
			hold.turn = hold.turn_for(float(step["angle"]))
		return
	var tween := _new_tween()
	tween.bind_node(node)
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_parallel(true)
	# linear：和演員的 move 同一條時間曲線（演員推著、拉著道具一起走時才不會一前一後）
	var trans := Tween.TRANS_LINEAR if step.get("ease", "smooth") == "linear" else Tween.TRANS_SINE
	if step.has("to"):
		tween.tween_property(node, "position", target, duration).set_trans(trans).set_ease(Tween.EASE_IN_OUT)
	if step.has("open") and node is StageLayers._Sprite:
		tween.tween_property(node, "openness", float(step["open"]), duration).set_trans(trans).set_ease(Tween.EASE_IN_OUT)
	if step.has("angle"):
		var angle := float(step["angle"])
		var turning := tween.tween_property(node, "rotation", angle, duration) if hold == null else tween.tween_property(hold, "turn", hold.turn_for(angle), duration)
		turning.set_trans(trans).set_ease(Tween.EASE_IN_OUT)
	var carried := hold if hold != null else _stage.prop_hold(str(node.get_meta(&"parent_prop", "")))
	if carried != null:
		carried.drive(tween)
	if step.get("wait", true):
		await _wait_tween(tween)
		if _running and not skipping:
			await get_tree().process_frame  # 下一步收手前，讓演員看見控制桿的最後姿態。


func _live_step_actor(reference: WeakRef, id: StringName, passive_pose := -1) -> CutsceneActor:
	if not _running or skipping or not is_inside_tree():
		return null
	var actor := reference.get_ref() as CutsceneActor
	if actor == null or actor.is_queued_for_deletion() or not actor.is_inside_tree() or not actor.can_process() or _actors.get(id) != actor:
		return null
	if passive_pose >= 0:
		if actor.pose != &"dead" or actor.pose_revision() != passive_pose:
			return null
	elif actor.pose == &"dead":
		return null
	return actor


func _do_reach(step: Dictionary) -> void:
	var issue := CutsceneReach.problem(step)
	if not issue.is_empty():
		push_error("[Cutscene] %s: %s" % [_current_where, issue])
		return
	var actor := _need_actor(step)
	if actor == null:
		return
	var binding: StagePropBinding
	if step.get("space", "stage") == "part" and not step.get("release", false):
		var target := _actors.get(StringName(step["target_actor"])) as CutsceneActor
		var part := target.rig.contact_surface(StringName(step["part"])) if target != null and target.rig != null else null
		var source := _vec(step["to"], Vector2.INF)
		var offset := _vec(step.get("offset", [0, 0]), Vector2.INF)
		var point := Vector2.INF
		if part is RigPartMesh:
			binding = StagePropBinding.mesh_part(part as RigPartMesh, source, offset)
			point = binding.stage_point(actor.get_parent() as Node2D)
		elif part is Sprite2D:
			point = CharacterRig.part_source_point(part as Sprite2D, source)
			binding = StagePropBinding.new(part, point, offset)
		if not point.is_finite():
			push_error("[Cutscene] %s: reach target actor/part or source point unavailable: %s/%s" % [_current_where, step["target_actor"], step["part"]])
			return
		issue = _stage.held_contact_problem(actor, StringName(step["hand"]), part) if _stage != null else ""
		if not issue.is_empty():
			push_error("[Cutscene] %s: %s" % [_current_where, issue])
			return
	if step.get("space", "stage") == "prop" and not step.get("release", false):
		var node := _stage.prop_node(step["prop"]) if _stage != null else null
		if node == null:
			push_error("[Cutscene] %s: reach prop unavailable: %s" % [_current_where, step["prop"]])
			return
		issue = _stage.held_contact_problem(actor, StringName(step["hand"]), node)
		if not issue.is_empty():
			push_error("[Cutscene] %s: %s" % [_current_where, issue])
			return
		binding = StagePropBinding.new(node, _vec(step["to"], Vector2.INF))
		var point := binding.stage_point(actor.get_parent() as Node2D)
		var direction := binding.stage_angle(actor.get_parent() as Node2D)
		if not point.is_finite() or not is_finite(direction):
			push_error("[Cutscene] %s: reach point outside prop geometry: %s" % [_current_where, step["prop"]])
			return
	if not actor.set_hand_target(step, binding):
		push_error("[Cutscene] %s: reach requires a rigged actor and a valid point in its visible hand texture" % _current_where)
		return
	actor.reach_speed = speed
	if _entered_on == Engine.get_process_frames() and is_zero_approx(float(step.get("time", CutsceneReach.DEFAULT_TIME))):
		actor.settle_hands()
		_stage.follow_hands()
	if step.get("wait", true):
		await _wait_hand_contact(weakref(actor), actor.actor_id, StringName(step["hand"]))


func _wait_hand_contact(reference: WeakRef, id: StringName, hand: StringName) -> void:
	while _running and not skipping and is_inside_tree():
		var actor := _live_step_actor(reference, id)
		if actor == null or not actor.is_processing() or not is_instance_valid(actor.rig):
			push_warning("[Cutscene] %s: reach actor %s/%s cannot update; cancelling presentation" % [_current_where, id, hand])
			cancel()
			return
		if actor.hand_target_complete(hand):
			return
		await get_tree().process_frame
		if not is_instance_valid(self):
			return


func _do_prop(step: Dictionary) -> void:
	if _stage == null or not _stage.set_prop_state(str(step.get("id", "")), str(step.get("state", ""))):
		push_error("[Cutscene] %s: prop state unavailable: %s/%s" % [_current_where, step.get("id", ""), step.get("state", "")])
		return
	var time := float(step.get("time", 0.0))
	if time <= 0.0:
		return
	# 分格的狀態照時間一格一格換；back 倒著播（拿下來就是披上去倒過來）
	var back := bool(step.get("back", false))
	_stage.show_prop_progress(1.0 if back else 0.0, step["id"])
	var tween := _new_tween()
	tween.bind_node(_stage)
	tween.tween_method(_stage.show_prop_progress.bind(str(step["id"])), 1.0 if back else 0.0, 0.0 if back else 1.0, time)
	if step.get("wait", true):
		await _wait_tween(tween)


func _do_scene(step: Dictionary) -> void:
	var id := StringName(str(step.get("id", "")))
	var stage_exists := StageLibrary.exists(id)
	if not stage_exists:
		var fallback := "保留原本的舞台" if _stage != null else "使用空白舞台"
		push_error("[Cutscene] %s：場景「%s」不存在，%s" % [_current_where, id, fallback])
		if _stage != null:
			return
	if _stage != null:
		_stage.queue_free()
		_actors.clear()
	_dialogue.set_cast(SpeakerPortraits.cast_of(_steps))
	_stage = StageLibrary.build(id) if stage_exists else StageLibrary.Stage.new()
	_stage_art = TextBoxPlacement.stage_art(StageLibrary.definition(id)) if stage_exists else TextBoxPlacement.DEFAULT_ART
	var initial_states: Variant = step.get("prop_states", {})
	if initial_states is Dictionary and initial_states.size() <= 8:
		for prop: Variant in initial_states:
			if not prop is String or not initial_states[prop] is String or not _stage.set_prop_state(prop, initial_states[prop]):
				push_error("[Cutscene] %s: initial prop state unavailable: %s" % [_current_where, prop])
	else:
		push_error("[Cutscene] %s: prop_states must be an object with at most eight entries" % _current_where)
	var prop_issue := _stage.initial_props(step.get("props", {}))
	if not prop_issue.is_empty():
		push_error("[Cutscene] %s: %s" % [_current_where, prop_issue])
	_stage_holder.add_child(_stage)
	_stop_camera()
	cam_pos = _vec(step.get("pos"), _stage.default_camera_pos)
	cam_zoom = float(step.get("zoom", _stage.default_camera_zoom))
	_apply_camera()
	# Only the first real stage can reveal the player's opening cover.
	var reveal_initial := stage_exists and _initial_cover_pending
	if stage_exists:
		_initial_cover_pending = false
	var fade_value: Variant = step.get("fade", 0.5 if _fade.color.a > 0.5 else 0.0)
	var fade_in := float(fade_value)
	if fade_in > 0.0:
		# 後面接著人登場才先放行；沒有人登場的場景照舊在這一步等淡入完。
		if _step_at < _steps.size() and _is_entrance(_steps[_step_at]):
			_reveal = _start_fade({"to": 0.0, "time": fade_in})
		else:
			await _do_fade({"to": 0.0, "time": fade_in})
	elif reveal_initial and step.has("fade") and typeof(fade_value) in [TYPE_INT, TYPE_FLOAT] and fade_in == 0.0:
		_fade.color.a = 0.0


func _do_letterbox(step: Dictionary) -> void:
	# 舊腳本命令保留等待語義；正式演出整段維持共用21:9，普通overlay FX不因這步取得畫幅。
	if bool(step.get("wait", false)):
		await _wait_time(float(step.get("time", 0.4)))


func _do_camera(step: Dictionary) -> void:
	var time := float(step.get("time", 0.0))
	var target_pos := _vec(step.get("pos"), cam_pos)
	var target_zoom := float(step.get("zoom", cam_zoom))
	_glide_camera(target_pos, target_zoom, time)
	if time > 0.0 and bool(step.get("wait", false)):
		await _wait_tween(_cam_tween)


func _stop_camera() -> void:
	if _cam_tween != null and _cam_tween.is_valid():
		_cam_tween.kill()


func _glide_camera(target_pos: Vector2, target_zoom: float, time: float) -> void:
	_stop_camera()
	if time <= 0.0:
		cam_pos = target_pos
		cam_zoom = target_zoom
		return
	_cam_tween = _new_tween().set_parallel(true)
	_cam_tween.tween_property(self, "cam_pos", target_pos, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_property(self, "cam_zoom", target_zoom, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 這一句最重要（say 的 closer，ST-93）：鏡頭慢慢靠近說話的人。回傳原本的鏡頭，講完退回去用；沒有靠近就回傳空的。
func _step_closer(step: Dictionary) -> Dictionary:
	if step.get("closer") != true or skipping or Settings.get_reduce_ui_motion():
		return {}
	var speaker := StringName(str(step.get("speaker", "")))
	var found := _reading_actors().filter(func(entry: Dictionary) -> bool: return _speaks_as(StringName(entry["id"]), speaker))
	if found.is_empty():
		push_error("[Cutscene] %s：鏡頭要靠近「%s」，但是舞台上沒有這個人，鏡頭不動" % [_current_where, speaker])
		return {}
	var home := {"pos": cam_pos, "zoom": cam_zoom}
	var near := TextBoxPlacement.closer(found[0], cam_pos, cam_zoom, get_viewport().get_visible_rect().size, _stage_art)
	_glide_camera(near["cam"], near["zoom"], CLOSER_TIME)
	return home


## 講完停一下再退回原位；還沒靠到就被按過去的，直接退。
func _step_back(home: Dictionary) -> void:
	if home.is_empty():
		return
	_dialogue.hide_box()
	if not _cam_tween.is_running():
		await _wait_time(CLOSER_HOLD)
	_glide_camera(home["pos"], home["zoom"], 0.0 if skipping else CLOSER_BACK_TIME)


func _do_actor(step: Dictionary) -> void:
	var id := StringName(str(step.get("id", "")))
	if _stage == null:
		push_error("[Cutscene] %s：角色「%s」沒有舞台可放置，已略過" % [_current_where, id])
		return
	var actor := CutsceneActor.new()
	var ok := actor.setup(id, str(step.get("kind", "")), str(step.get("portrait", "")),
			float(step.get("scale", 1.0)), str(step.get("weapon", "")))
	if not ok:
		push_error("[Cutscene] %s：角色「%s」沒有可用的外觀或頭像，已略過" % [_current_where, id])
		actor.free()
		return
	actor.position = _vec(step.get("pos"), CENTER)
	actor.face(int(step.get("facing", 1)))
	actor.set_pose(StringName(str(step.get("pose", "idle"))))
	_apply_expression(actor, step)
	_apply_breath(actor, step)
	if step.has("seat_sag"):
		actor.configure_seat(step["seat_sag"])
	# Distant figures (far roofs, crowds) read as background: darken the whole actor, not the stage light.
	if step.has("shade"):
		var shade := clampf(float(step["shade"]), 0.1, 1.0) if typeof(step["shade"]) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(step["shade"])) else 1.0
		actor.modulate = Color(shade, shade, shade)
	actor.set_loop(StringName(str(step.get("loop", ""))), float(step.get("loop_scale", 1.0)))
	actor.set_idle_actions(bool(step.get("fidget", false)), bool(step.get("hands_still", false)), bool(step.get("arms_down", false)))
	if step.has("jacket_off_flag"):
		actor.wear_jacket(not GameState.has_flag(StringName(str(step["jacket_off_flag"]))))
	_apply_jacket(actor, step)
	if step.get("kind") == PlayerVisual.SKIN_ID:
		var player := get_tree().get_first_node_in_group(&"player") as Player
		if player != null and not player.is_dead():
			actor.wear_by_health(player.health.ratio())
	if step.has("soles_lit") and actor.rig != null:
		actor.rig.set_soles_lit(step["soles_lit"] == true)
	if actor.rig != null:
		for part: String in step.get("off", []):   # 這一場已經脫掉的（阿梨走出店門就沒穿圍裙）
			actor.rig.show_part(part, false)
	actor.speaker_id = StringName(str(step.get("speaker", id)))
	actor.ground_y = float(step["ground"]) if step.has("ground") else _stage.floor_y
	var slot := _actor_slot(id, step)
	actor.layer_slot = slot
	actor.z_index = WorldLayers.stage_actor_z(slot)
	if _actors.has(id):
		_stage.release_actor_props(_actors[id])
		_actors[id].queue_free()
	_actors[id] = actor
	_stage.actors.add_child(actor)
	# 登場那一格就已經坐好、跪好，不會從站著甩進姿勢
	actor.warm_up(maxf(float(step.get("phase", 0.0)), CutsceneActor.ENTER_SETTLE))
	_entered_on = Engine.get_process_frames()


## 演員用的圖層組：每個演員佔自己的一組，兩個人重疊（走過、並肩）時零件不會互相穿插。
## step 的 layer 指定第幾組（數字大的在前面）；沒指定時重新登場的演員沿用原本的組，新演員接在最後（後登場的在前面）。
func _actor_slot(id: StringName, step: Dictionary) -> int:
	var slot := int(step.get("layer", -1))
	if slot < 0:
		var existing := _actors.get(id) as CutsceneActor
		slot = existing.layer_slot if existing != null else _actors.size()
	if slot >= WorldLayers.MAX_STAGE_ACTORS:
		push_warning("[Cutscene] %s：演員「%s」超過 %d 組圖層，與最後一組共用。" % [_current_where, id, WorldLayers.MAX_STAGE_ACTORS])
	return slot


func _do_pose(step: Dictionary) -> void:
	var actor := _need_actor(step)
	if actor != null:
		var before := actor.pose
		actor.set_pose(StringName(str(step.get("pose", "idle"))))
		if not skipping and not _script_sfx_nearby():
			CutsceneFoley.play_pose(before, actor.pose)
		if step.has("loop"):
			actor.set_loop(StringName(str(step.get("loop", ""))), float(step.get("loop_scale", 1.0)))
		_apply_expression(actor, step)
		_apply_breath(actor, step)
		_apply_jacket(actor, step)
		_apply_layer(actor, step)


## actor／pose 步驟可帶 "jacket"：外套穿著（true）還是脫下來了（false）。沒寫就不動。
func _apply_jacket(actor: CutsceneActor, step: Dictionary) -> void:
	if step.has("jacket"):
		actor.wear_jacket(bool(step["jacket"]))


## pose／move 步驟可帶 "layer"：人繞到家具或別人的前面、後面。要在兩者不重疊的時候換，不然畫面會跳。
func _apply_layer(actor: CutsceneActor, step: Dictionary) -> void:
	if step.has("layer"):
		actor.layer_slot = _actor_slot(actor.actor_id, step)
		actor.z_index = WorldLayers.stage_actor_z(actor.layer_slot)


## actor／pose 步驟可帶 "expression"：換成角色的固定表情（例如受傷時閉眼、嘴抿著），空字串＝回到平常。沒寫就不動。
func _apply_expression(actor: CutsceneActor, step: Dictionary) -> void:
	if not step.has("expression"):
		return
	var expression_name := StringName(str(step["expression"]))
	if not actor.set_expression(expression_name):
		push_warning("[Cutscene] %s: %s 沒有表情 %s，維持原本的臉" % [_current_where, actor.actor_id, expression_name])


## actor／pose 步驟可帶 "breath"：指定呼吸方式（art/rigs/body_model.json 的 breath.styles，例如 tense），空字串＝依姿勢與表情自動。沒寫就不動。
func _apply_breath(actor: CutsceneActor, step: Dictionary) -> void:
	if step.has("breath"):
		actor.set_breath(StringName(str(step["breath"])))


## 兩個人疊在一起的戲（托人、扶人、抓手腕）：整個人一組的圖層不夠時，把指定的零件排到另一個演員前面。
## {"do": "part_layer", "id": 誰, "parts": [零件名稱], "over": 排到誰前面（空字串＝放回自己那一組）}。零件之間的前後順序不變。
func _do_part_layer(step: Dictionary) -> void:
	var actor := _need_actor(step)
	if actor == null:
		return
	var over := StringName(str(step.get("over", "")))
	var target := _actors.get(over) as CutsceneActor if over != &"" else null
	if over != &"" and target == null:
		push_error("[Cutscene] %s: part_layer 的 over 找不到演員 %s" % [_current_where, over])
		return
	var missing := actor.set_parts_over(PackedStringArray(step.get("parts", [])), target)
	if not missing.is_empty():
		push_error("[Cutscene] %s: %s 沒有零件 %s" % [_current_where, actor.actor_id, ", ".join(missing)])


## 穿脫衣服（NE-709）：衣服的幾片離開或回到身上原本的位置。hide＝到了以後收起來（那一片已經換成手上的那件）。
func _do_part_slip(step: Dictionary) -> void:
	var actor := _need_actor(step)
	if actor == null:
		return
	var time := float(step.get("time", 0.0))
	var tween: Tween = null
	if time > 0.0:
		tween = _new_tween()
		tween.bind_node(actor)
		tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tween.set_parallel(true)
	var names := PackedStringArray(step.get("parts", []))
	var missing := actor.slip_parts(names, _vec(step.get("to"), Vector2.ZERO), float(step.get("angle", 0.0)), tween, time, step.get("z"))
	if not missing.is_empty():
		push_error("[Cutscene] %s: %s 沒有零件 %s" % [_current_where, actor.actor_id, ", ".join(missing)])
		if tween != null and missing.size() == names.size():
			tween.kill()
			return
	if bool(step.get("hide", false)):
		if tween == null:
			actor.hide_parts(names)
		else:
			tween.chain().tween_callback(actor.hide_parts.bind(names))
	if tween != null and bool(step.get("wait", true)):
		await _wait_tween(tween)


## 一個手勢或小動作（art/rigs/npc_animations.json 的 gestures）：講話時指一下、聳肩、點頭。不等它做完。
func _do_gesture(step: Dictionary) -> void:
	var actor := _need_actor(step)
	if actor != null and not actor.play_gesture(StringName(str(step.get("name", "")))):
		push_warning("[Cutscene] %s: %s 做不了手勢 %s（沒有 NPC 動畫器或手勢不存在）" % [_current_where, actor.actor_id, step.get("name", "")])


## 說話中的演員（id 與講者相同）點頭比手勢，其他人安靜聆聽。傳空字串＝大家都不說話。
func _set_talkers(speaker_id: StringName) -> void:
	for id: StringName in _actors.keys():
		var actor := _actors[id] as CutsceneActor
		if is_instance_valid(actor):
			var talks := _speaks_as(id, speaker_id)
			actor.set_talking(talks, talks and _someone_in_reach(actor), _dialogue.speech())
			actor.set_listening(speaker_id != &"" and not talks)


func _speaks_as(id: StringName, speaker_id: StringName) -> bool:
	return speaker_id != &"" and (id == speaker_id or _actors[id].speaker_id == speaker_id)


func _someone_in_reach(actor: CutsceneActor) -> bool:
	for other: Variant in _actors.values():
		if other != actor and is_instance_valid(other) and (other as CutsceneActor).visible and actor.faces_within_reach(other):
			return true
	return false


func _do_face(step: Dictionary) -> void:
	var actor := _need_actor(step)
	if actor != null:
		actor.face(int(step.get("dir", 1)))
		while is_instance_valid(actor) and actor.turning() and _running and not skipping:
			await get_tree().process_frame


func _do_remove(step: Dictionary) -> void:
	var actor := _need_actor(step)
	if actor != null:
		if _stage != null:
			_stage.release_actor_props(actor)
		_actors.erase(actor.actor_id)
		actor.queue_free()


func _live_move_actor(reference: WeakRef, id: StringName, passive_pose := -1) -> CutsceneActor:
	return _live_step_actor(reference, id, passive_pose)


## 可以開始走了：站姿切換做完，而且不在落回地面的途中。只看「還在不在落」，不比對 y 和地板線：
## 本來就站著的人 y 差幾像素時沒有任何東西會去改它，比對就會永遠等下去。
func _standing_ready(actor: CutsceneActor) -> bool:
	if not is_instance_valid(actor.rig) or not actor.rig.animator is NpcAnimator:
		return true # Portraits/non-posture actors retain their existing move path.
	var animation := actor.rig.animator as NpcAnimator
	if not animation.posture_active():
		return true # No active NPC posture (e.g. armed); do not wait forever.
	return animation.posture_ready(&"stand") and not actor.settling()


func _do_move(step: Dictionary) -> void:
	var actor := _need_actor(step)
	if actor == null:
		return
	var job: Dictionary = step.duplicate(true)
	var reference: WeakRef = weakref(actor)
	if bool(step.get("wait", true)):
		await _move_job(reference, actor.actor_id, job)
	else:
		_move_job(reference, actor.actor_id, job)


func _move_job(reference: WeakRef, id: StringName, step: Dictionary) -> void:
	var move_pose := StringName(str(step.get("pose", "walk")))
	var then_pose := StringName(str(step.get("then", "idle")))
	var passive_pose := -1
	if move_pose == &"dead" and then_pose == &"dead":
		var original := reference.get_ref() as CutsceneActor
		if not is_instance_valid(original) or original.pose != &"dead":
			if _running and not skipping and bool(step.get("wait", true)):
				cancel()
			return
		passive_pose = original.pose_revision()
	var actor := _live_move_actor(reference, id, passive_pose)
	if actor == null:
		if _running and not skipping and bool(step.get("wait", true)):
			cancel()
		return
	if move_pose in [&"walk", &"run"] and actor.pose not in [&"walk", &"run"] and not _standing_ready(actor):
		if not actor.is_processing():
			if bool(step.get("wait", true)):
				cancel()
			return
		actor.set_pose(&"idle")
		var where := _current_where
		var waited := 0.0
		while actor != null and not _standing_ready(actor):
			if waited >= stand_timeout:
				if actor.pose != &"idle":
					push_warning("[Cutscene] %s：演員「%s」還沒起步就被後面的步驟換成姿勢 %s，這次走路作廢" % [where, id, actor.pose])
					return
				push_error("[Cutscene] %s：演員「%s」等了 %.1f 秒還沒站好（y %.1f，地板線 %.1f），直接放到地板線繼續播" % [where, id, waited, actor.position.y, actor.ground_y])
				if is_finite(actor.ground_y):
					actor.position.y = actor.ground_y
				break
			if not actor.is_processing():
				if bool(step.get("wait", true)):
					cancel()
				return
			await get_tree().process_frame
			if not is_instance_valid(self):
				return
			waited += get_process_delta_time()
			actor = _live_move_actor(reference, id)
	if actor == null:
		if _running and not skipping and bool(step.get("wait", true)):
			cancel()
		return
	var target := _vec(step.get("to"), actor.position)
	# facing：被打退、往後倒時身體不轉向（ST-69）；沒寫就面向移動方向
	if step.has("facing"):
		actor.face(1 if int(step["facing"]) >= 0 else -1)
	elif absf(target.x - actor.position.x) > .5:
		actor.face(1 if target.x > actor.position.x else -1)
	_apply_layer(actor, step)
	# 先轉過身再邁步；轉身的時間算在這段路裡，到的時候不變
	var turned := 0.0
	while actor.turning() and _running and not skipping:
		await get_tree().process_frame
		if not is_instance_valid(self):
			return
		turned += get_process_delta_time() * speed
		actor = _live_move_actor(reference, id, passive_pose)
		if actor == null:
			if _running and not skipping and bool(step.get("wait", true)):
				cancel()
			return
	actor.set_pose(move_pose)
	if passive_pose >= 0:
		passive_pose = actor.pose_revision()
	var physics_clock := passive_pose >= 0 or actor.hand_targets_active()
	var tween := _new_tween()
	tween.bind_node(actor)
	if physics_clock:
		tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	var duration := maxf(.01, float(step.get("time", 1.0)) - turned)
	if move_pose == &"walk" and not actor.holding_stage():
		duration = maxf(duration, walk_time(absf(target.x - actor.position.x) / maxf(1.0, actor.walk_speed())))
	var publication := preload("res://game/cutscene/cutscene_move_clock.gd").new(self, actor, target, duration, speed, physics_clock, passive_pose, bool(step.get("ground_follows", false)), _move_ease(actor, move_pose, step, duration))
	tween.tween_method(publication.publish, 0.0, 1.0, duration)
	tween.tween_callback(publication.complete.bind(then_pose))
	while tween.is_valid() and publication.active():
		await get_tree().process_frame
		if not is_instance_valid(self):
			publication.stop()
			return
	if not publication.finished:
		if tween.is_valid():
			tween.kill()
		var superseded: bool = publication.superseded()
		publication.stop()
		if not superseded and _running and not skipping and bool(step.get("wait", true)):
			cancel()


## 走路起步與停下要多久才到平常的速度（秒），最多佔全程的幾成。
const WALK_EASE := 0.35
const WALK_EASE_SHARE := 0.22


## 走這段路連起步與停下至少要幾秒；seconds 是一直用最快的走法要多久。
## 劇本給的時間不夠時就晚一點到，不會為了準時邁出腿搆不到的步子；真的要趕路的寫 pose: run。
static func walk_time(seconds: float) -> float:
	return minf(seconds + WALK_EASE, seconds / (1.0 - WALK_EASE_SHARE))


## 走、跑的人起步加速、停下減速；手扶著擔架、門這類舞台上的東西時等速，才跟得上它。
func _move_ease(actor: CutsceneActor, move_pose: StringName, step: Dictionary, duration: float) -> float:
	if move_pose not in [&"walk", &"run"] or actor.holding_stage():
		return 0.0
	return minf(WALK_EASE_SHARE, WALK_EASE / duration)


## 說話聲用的資訊（design/23-dialogue-voice）：講者、劇本檔名、音檔名與語氣（配音清單裡有的話）。
func _voice_of(step: Dictionary, speaker: Dictionary) -> Dictionary:
	var source := Story.voice_source(scene_id)
	var voice := {"speaker": str(step.get("speaker", "")), "chapter": source, "formal": bool(speaker.get("formal", false))}
	var listed := VoiceLines.entry(source, String(scene_id), str(step.get("text", "")))
	if not listed.is_empty():
		voice["vo"] = listed["audio"]
		voice["tone"] = listed["tone"]
	return voice


func _do_say(step: Dictionary) -> void:
	var speaker := Story.speaker(str(step.get("speaker", "")), str(step.get("mood", "")))
	_set_talkers(StringName(str(step.get("speaker", ""))))
	_advance_requested = false
	_dialogue.show_line(speaker, str(step.get("text", "")), str(step.get("style", "normal")), _voice_of(step, speaker))
	var home := _step_closer(step)
	_place_text_boxes(home.is_empty())   # 靠近的位置已經算好不會蓋到人，不用再讓位
	var auto := float(step.get("auto", 0.0))
	var waited := 0.0
	while not skipping and _running:
		await get_tree().process_frame
		if _dialogue.is_complete():
			waited += get_process_delta_time() * speed
			if _advance_requested or (auto > 0.0 and waited >= auto):
				break
		else:
			_advance_requested = false
	_advance_requested = false
	if not _next_is_say:
		_dialogue.hide_box()
		_set_talkers(&"")
	await _step_back(home)


func _do_narrate(step: Dictionary) -> void:
	var lines: Array = step.get("lines", [])
	var hold := float(step.get("time", 2.2))
	var text := "\n".join(PackedStringArray(lines.map(func(l: Variant) -> String: return str(l))))
	_place_narration(step.get("at", []))
	_narration.add_theme_color_override(&"font_color", StageLayers.color_of(step.get("color", "#9fd6e4")))
	_narration.text = UiKit.keep_phrases(text)
	_narration.visible_ratio = 0.0
	_narration.modulate.a = 1.0
	var type_time := maxf(0.4, float(text.length()) * 0.05)
	var tween := _new_tween()
	tween.tween_property(_narration, "visible_ratio", 1.0, type_time)
	await _wait_tween(tween)
	await _wait_time(hold)
	var out := _new_tween()
	out.tween_property(_narration, "modulate:a", 0.0, 0.4)
	await _wait_tween(out)


## at：[左緣, 上緣, 最寬]，畫面像素，靠左排；沒寫就放在畫面正中央。
func _place_narration(at: Array) -> void:
	_narration.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var placed := at.size() == 3
	_narration.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if placed else HORIZONTAL_ALIGNMENT_CENTER
	_narration.vertical_alignment = VERTICAL_ALIGNMENT_TOP if placed else VERTICAL_ALIGNMENT_CENTER
	if placed:
		_narration.offset_left = float(at[0])
		_narration.offset_top = float(at[1])
		_narration.offset_right = float(at[0]) + float(at[2]) - SCREEN.x


static func _add_dark_rim(label: Label) -> void:
	label.add_theme_color_override(&"font_outline_color", Color(0.02, 0.02, 0.06, 0.65))
	label.add_theme_constant_override(&"outline_size", 4)


func _do_title(step: Dictionary) -> void:
	var hold := float(step.get("time", 2.5))
	var color := StageLayers.color_of(step.get("color", "#ff2e88"))
	UiKit.apply_role_font(_center_text, &"display")
	_center_text.add_theme_font_size_override(&"font_size", UiKit.FS_TITLE if bool(step.get("small", false)) else UiKit.FS_DISPLAY)
	_center_text.add_theme_color_override(&"font_color", LightKit.glow(color, 1.4))
	_center_text.text = str(step.get("text", ""))
	_center_text.visible_ratio = 1.0
	_center_sub.text = str(step.get("sub", ""))
	# x：標題與副標往左（負）或右移幾個畫面像素，讓字落在舞台安靜的那一塊，不壓到焦點（BG-116）
	var shift := float(step.get("x", 0.0))
	for label: Control in [_center_text, _center_sub]:
		label.offset_left = shift
		label.offset_right = shift
	var tween_in := _new_tween().set_parallel(true)
	tween_in.tween_property(_center_text, "modulate:a", 1.0, TITLE_FADE)
	tween_in.tween_property(_center_sub, "modulate:a", 1.0, TITLE_FADE)
	await _wait_tween(tween_in)
	await _wait_time(hold)
	var tween_out := _new_tween().set_parallel(true)
	tween_out.tween_property(_center_text, "modulate:a", 0.0, TITLE_FADE)
	tween_out.tween_property(_center_sub, "modulate:a", 0.0, TITLE_FADE)
	await _wait_tween(tween_out)
	for label: Control in [_center_text, _center_sub]:
		label.offset_left = 0.0
		label.offset_right = 0.0


func _do_fx(step: Dictionary) -> void:
	var time := float(step.get("time", 0.5))
	var reduced := Settings.get_reduce_flashes()
	match str(step.get("kind", "")):
		"shake":
			_shake = float(step.get("strength", 4.0))
			_shake_time = time
		"flash":
			_pulse(_flash, StageLayers.color_of(step.get("color", "#ffffff")), 0.35 if reduced else 1.0, time)
		"lightning":
			_strike(step, reduced)
		"noise":
			_pulse_noise(time, reduced)
		"tint":
			var color := StageLayers.color_of(step.get("color", "#ff0033"))
			var target := Color(color, float(step.get("alpha", 0.25)))
			var tween := _new_tween()
			tween.tween_property(_tint, "color", target, time)
		"rain":
			var on := bool(step.get("on", true))
			for group: Node2D in [_stage.back, _stage.front]:
				for layer in group.get_children():
					if str(layer.get_meta(&"kind", "")) == "rain":
						layer.visible = on
		"vignette":
			pass
		# 開始滴水、換音量（離得多近），或停下來（on: false）
		"drip":
			if bool(step.get("on", true)):
				_drip_sound = StringName(str(step.get("sound", _drip_sound)))
				_drip_near = StringName(str(step.get("near", _drip_near)))
				_drip_db = float(step.get("volume", _drip_db))
				if _drip_wait < 0.0:
					_drip_wait = 0.0
			else:
				_drip_wait = -1.0
		# 舞台燈光換狀態（舞台檔的 light_states，NE-508）
		"lights":
			if _stage == null or not _stage.set_light_state(str(step.get("state", "")), time):
				push_error("[Cutscene] %s: stage light state unavailable: %s" % [_current_where, step.get("state", "")])
	if bool(step.get("wait", false)):
		await _wait_time(time)


## 舞台的閃電：預閃、主閃、再閃、餘光，只亮天空層（不用全畫面白色疊層）；雷聲依距離延遲（km，預設 1 公里約 3 秒）。
## near＝近處的落雷（雷聲緊跟著、比較響）；「減少閃光」時是單峰、較暗的閃。
func _strike(step: Dictionary, reduced: bool) -> void:
	var near := bool(step.get("near", false))
	_bolt.plan(_bolt_rng, LightningBolt.Kind.NEAR if near else LightningBolt.Kind.FAR, reduced)
	var km: Variant = step.get("km", 0.25 if near else LIGHTNING_KM)
	_bolt.set_distance(float(km) if km is float or km is int else 1.0)
	_bolt_time = 0.0
	if _thunder_left >= 0.0:
		_play_thunder()  # 前一道的雷還沒到就又打一道：先讓前一道響
	if _bolt.thunder_delay >= 0.0:
		_thunder_left = _bolt.thunder_delay
		_thunder_db = LightingController.NEAR_THUNDER_DB if near else -10.0
		_thunder_pitch = 1.0 if near else 0.85


func _play_thunder() -> void:
	_thunder_left = -1.0
	Sfx.play(&"thunder", _thunder_db, 0.0, 0, _thunder_pitch)


## 閃光：瞬間升到 amount 再淡出。
func _pulse(rect: ColorRect, color: Color, amount: float, time: float) -> void:
	rect.color = Color(color, amount)
	var tween := _new_tween()
	tween.tween_property(rect, "color:a", 0.0, time).set_ease(Tween.EASE_OUT)


func _pulse_noise(time: float, reduced: bool) -> void:
	if reduced or _noise.material == null:
		_pulse(_flash, Color.WHITE, 0.2, time)
		return
	var material := _noise.material as ShaderMaterial
	_noise.visible = true
	material.set_shader_parameter(&"seed", randf() * 10.0)
	var tween := _new_tween()
	tween.tween_method(func(v: float) -> void:
		material.set_shader_parameter(&"progress", v)
		material.set_shader_parameter(&"time_s", Time.get_ticks_msec() * 0.001), 0.6, 0.0, time)
	tween.tween_callback(_noise.hide)


func _do_sfx(step: Dictionary) -> void:
	Sfx.play(StringName(str(step.get("id", ""))), float(step.get("volume", -4.0)), float(step.get("jitter", 0.0)))


## after：先等這個人走到定位。前面的台詞被快速按過時，手才不會在他還在走的時候就伸出去。
const ARRIVE_TIMEOUT := 6.0


func _do_wait(step: Dictionary) -> void:
	var walker := _need_actor({"id": step["after"]}) if step.has("after") else null
	var waited := 0.0
	while _running and not skipping and is_instance_valid(walker) and walker.is_stage_moving() and waited < ARRIVE_TIMEOUT:
		await get_tree().process_frame
		waited += get_process_delta_time()
	await _wait_time(float(step.get("time", 0.5)))


func _do_fade(step: Dictionary) -> void:
	var tween := _start_fade(step)
	if bool(step.get("wait", true)):
		await _wait_tween(tween)


func _start_fade(step: Dictionary) -> Tween:
	# A scripted fade owns the cover once it starts, including when it keeps it opaque.
	_initial_cover_pending = false
	var color := StageLayers.color_of(step.get("color", "#000000"))
	var target := float(step.get("to", 0.0))
	var time := float(step.get("time", 0.6))
	_fade.color = Color(color, _fade.color.a)
	var tween := _new_tween()
	tween.tween_property(_fade, "color:a", target, time)
	return tween


func _do_transition(step: Dictionary) -> void:
	var kind: int = Transition.kind_from_name(str(step.get("kind", "fade")))
	if kind < 0:
		push_error("[Cutscene] %s：轉場「%s」不存在，已略過" % [_current_where, step.get("kind", "")])
		return
	var time := float(step.get("time", -1.0))
	if str(step.get("mode", "cover")) == "reveal":
		await Transition.reveal(kind, time)
	else:
		await Transition.cover(kind, time, Vector2(0.5, 0.5), "", self)


func _do_end(_step: Dictionary) -> void:
	skipping = true


func choice_active() -> bool:
	return is_instance_valid(_choice) and _choice.visible and _chosen < 0


func choose(index: int) -> bool:
	if not choice_active() or index < 0 or index >= _choice_options.size():
		return false
	if not Story.apply_choice(_choice_options[index], choose.bind(index)):
		return false
	_chosen = index
	_choice.hide()
	return true


func skipped_defaults_pending() -> bool:
	return _running and skipping and _skip_defaults_pending


func _resolve_skip_defaults(payload: Dictionary) -> void:
	_skip_defaults_payload = payload
	_skip_defaults_request = Story.current_presentation_request()
	_skip_defaults_pending = true
	_retry_skipped_choices()
	# Never retry IO on every frame. Only the original modal can call retry.
	while _running and _skip_defaults_pending:
		await get_tree().process_frame
	_skip_defaults_payload = {}
	_skip_defaults_request = 0


func _retry_skipped_choices() -> void:
	if not skipped_defaults_pending():
		return
	var current := Story._current_cinematic
	var request := Story.current_presentation_request()
	# Replays and standalone previews have no Story request. They still need to
	# finish ordinary skips, including an empty tail after a natural `end` step.
	var standalone := _skip_defaults_request == 0 and request == 0 and current == &""
	if not standalone and (current != scene_id or request != _skip_defaults_request):
		cancel() # Retire only this stale player, never a newer Story presentation.
		return
	var accepted: bool
	if _skip_defaults_payload.has("option"):
		accepted = Story.apply_choice(_skip_defaults_payload["option"], _retry_skipped_choices)
	else:
		accepted = Story.apply_default_choices(_skip_defaults_payload.get("scene", {}), _retry_skipped_choices)
	if accepted:
		_skip_defaults_pending = false


## 選項下面的說明；選了會扣款的，再列一行身上的信用點。
func _option_note(option: Dictionary) -> String:
	var note := str(option.get("explanation", ""))
	if Story.price_of(StringName(str(option.get("target", "")))) > 0:
		note += ("" if note.is_empty() else "\n") + "%s　%d" % [InventoryLabels.get_text(&"credits"), Progression.credits]
	return note


func _do_choice(step: Dictionary) -> void:
	_choice_options = StoryRules.options(step, GameState.has_flag, StoryItems.owns)
	_choice_step = step
	if _choice_options.is_empty():
		push_warning("[Cutscene] %s 沒有可用選項，已略過" % _current_where)
		return
	_chosen = -1
	_choice = ChoicePanel.new(str(step.get("text", "請選擇接下來的行動。")), Story.language)
	_choice.middle = step.get("middle", false) == true
	_choice.z_index = EFFECT_Z + 20
	_root.add_child(_choice)
	for i in _choice_options.size():
		var option := _choice_options[i]
		_choice.add_row(str(option.get("text", "繼續")), _option_note(option), choose.bind(i))
	_add_choice_references(step)
	_refresh_skip_hint()
	_skip_hint.hide()
	_isolate_ui_lighting(_choice)
	_choice.layout_safe_rect(Story.framing.safe_rect())
	_choice.focus_first_row()
	# 換行後的面板大小要一兩格才排好；排好之後才決定放哪、需不需要鏡頭讓位。
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(_choice):
		_place_text_boxes(true)
	var mouse_mode := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	while _chosen < 0 and not skipping and _running:
		await get_tree().process_frame
	if not _running:
		return
	var option := _choice_options[_chosen] if _chosen >= 0 else StoryRules.default_option(step, _choice_options)
	if _chosen < 0:
		await _resolve_skip_defaults({"option": option})
		if not _running:
			return
	if option.get("steps") is Array:
		_pending_steps = option.steps.duplicate(true)
	if is_instance_valid(_choice_reader):
		_choice_reader.queue_free()
		_choice_reader = null
	if is_instance_valid(_choice_map):
		_choice_map.queue_free()
		_choice_map = null
	_choice.queue_free()
	_choice = null
	_choice_step = {}
	_refresh_skip_hint()
	_skip_hint.show()
	Input.mouse_mode = mouse_mode


func _add_choice_references(step: Dictionary) -> void:
	var ids: Variant = step.get("reference_items", [])
	if not ids is Array or ids.size() > 3:
		push_warning("[Cutscene] %s 的選擇證據必須是物品 id 清單（最多三份）" % _current_where)
		return
	var references: Array[StoryItemData] = []
	for id: Variant in ids:
		if not (id is String or id is StringName):
			push_warning("[Cutscene] %s 有無效的證據 id：%s" % [_current_where, str(id)])
			continue
		var item := StoryItems.find(StringName(id))
		if item == null or item.body_text().is_empty():
			push_warning("[Cutscene] %s 找不到證據「%s」的全文" % [_current_where, str(id)])
			continue
		if StoryItems.owns(item.id) and not references.has(item):
			references.append(item)
	if references.is_empty():
		return
	var title := "查看證據"
	match Story.language:
		"ja": title = "証拠を見る"
		"en": title = "Look at the evidence"
	_choice.add_reference_heading(title)
	for item: StoryItemData in references:
		var button := _choice.add_row(item.title_text(), item.description_text(), Callable())
		button.pressed.connect(_open_choice_reference.bind(item, button))


func _open_choice_reference(item: StoryItemData, anchor: Button) -> void:
	if not choice_active() or is_instance_valid(_choice_reader):
		return
	_choice.hide()
	var reader := DocumentReader.new()
	_choice_reader = reader
	reader.z_index = EFFECT_Z + 21
	reader.return_label = "返回對帳"
	match Story.language:
		"ja": reader.return_label = "帳合わせに戻る"
		"en": reader.return_label = "Back to the books"
	_root.add_child(reader)
	reader.dismissed.connect(func() -> void:
		if _choice_reader != reader:
			return
		reader.queue_free()
		_choice_reader = null
		if is_instance_valid(_choice):
			_choice.show()
			if is_instance_valid(anchor):
				anchor.grab_focus())
	_isolate_ui_lighting(reader)
	_layout_safe_rect(Story.framing.safe_rect())
	reader.show_document(item.title_text(), item.body_text())
	_offer_reference_map(reader, item)


func _offer_reference_map(reader: DocumentReader, item: StoryItemData) -> void:
	if item.source_actor == &"":
		return
	var node := get_tree().get_first_node_in_group(&"player")
	while node != null and not node is Level:
		node = node.get_parent()
	var level := node as Level
	if level == null or not is_instance_valid(level.hud) or level.hud.quest_guidance == null:
		return
	var location := level.hud.quest_guidance.maps.source_location(item.source_actor)
	if location.is_empty():
		push_warning("[Cutscene] %s 找不到 %s 的證據來源：%s" % [_current_where, item.id, item.source_actor])
		return
	var label := "在地圖查看來源"
	var title := "%s的來源"
	match Story.language:
		"ja":
			label = "手に入れた場所を地図で見る"
			title = "%sを手に入れた場所"
		"en":
			label = "See where you found it"
			title = "Where you found %s"
	reader.add_source_action(label, _show_reference_map.bind(level, location, title % item.title_text()))


func _show_reference_map(level: Level, location: Dictionary, title: String) -> void:
	if is_instance_valid(_choice_map) or not is_instance_valid(_choice_reader) or not is_instance_valid(level):
		return
	var map := QuestMapScreen.for_level(level)
	if map == null:
		return
	_choice_map = map
	map.z_index = EFFECT_Z + 22
	map.start_page = "region"
	map.reference_location = location
	map.reference_label = title
	map.closed.connect(func() -> void: _choice_map = null)
	UiOverlay.open(_root, map)
	_isolate_ui_lighting(map)


# ---------------------------------------------------------------------------
# 玩家操作的段落（ST-83）
# ---------------------------------------------------------------------------

## 分段：做完就記下 done 旗標，離開或讀檔後再回來從下一段接著演。回看時整場重演，不看也不寫旗標。
func _do_part(step: Dictionary) -> void:
	var done := StringName(str(step.get("done", "")))
	if GameState.has_flag(done) and not _replaying():
		return
	_pending_steps = (step.get("steps", []) as Array).duplicate(true)
	_pending_steps.append({"do": "part_done", "done": done})


func _do_part_done(step: Dictionary) -> void:
	if not _replaying():
		GameState.set_flag(step["done"])


func _replaying() -> bool:
	return Story.is_replay_player(self)


## 人走動時，滴水聽起來有多近。
func set_drip_volume(db: float) -> void:
	_drip_db = db


## 交給玩家操作的一段（CutscenePlayable）；略過、中斷時一起收掉。
func _do_play(step: Dictionary) -> void:
	var game := CutscenePlayable.open(self, step)
	if game == null:
		return
	add_child(game)
	if not game.begin():
		push_error("[Cutscene] %s：「%s」開不起來，已略過" % [_current_where, step.get("game", "")])
		game.free()
		return
	_playable = game
	while _running and not skipping and not game.finished:
		await get_tree().process_frame
	if is_instance_valid(game):
		game.close()
		game.queue_free()
	_playable = null


const FILM_DRIFT := 0.12          ## 聲音和畫面差超過這麼多秒，聲音就跳到畫面的位置
const SETTLE_FRAMES := 8    ## 動畫淡掉之前，底下的關卡先跑幾格


## 播一支畫好的動畫（ST-89）。略過、重看、遮住關卡都用過場原本的；字幕畫在動畫裡。沒有聲音檔就照時間播。
func _do_film(step: Dictionary) -> void:
	var film := Film.open(str(step.get("id", "")))
	if film == null:
		return
	film.scale = Vector2.ONE * (SCREEN.x / FilmShot.FRAME.x)
	film.position = (_root.size - SCREEN) * 0.5
	_root.add_child(film)
	_root.move_child(film, _stage_holder.get_index() + 1)
	_stage_holder.hide()   # 舞台上的人各有圖層，不藏起來會疊在動畫前面
	_fade.color.a = 0.0
	_initial_cover_pending = false
	if film.bar > 0.0 and _framing_token != 0:
		Story.framing.release(_framing_token)   # 動畫有自己的黑邊，不再蓋一層
		_framing_token = 0
	var sound := AudioStreamPlayer.new()
	sound.bus = &"SFX"
	if ResourceLoader.exists(film.sound):
		sound.stream = load(film.sound)
	add_child(sound)
	film.show_at(0.0)
	while _running and not skipping and Transition.covers_loading():
		await get_tree().process_frame   # 載入的轉場還蓋著：停在第一格，揭開了才開始
	if sound.stream != null and is_equal_approx(speed, 1.0):
		sound.play()
	var time := 0.0
	while _running and not skipping and time < film.length():
		film.show_at(time)
		await get_tree().process_frame
		time += get_process_delta_time() * speed
		if sound.playing and absf(sound.get_playback_position() - time) > FILM_DRIFT:
			sound.seek(time)   # 以畫面為準：音效裝置停住時動畫照樣播得完
	if _running and not skipping and film.leave > 0.0:
		_show_level()
		(_root.get_child(0) as CanvasItem).hide()
		# 關卡進來之後一格都還沒跑過：先放開，在動畫底下跑幾格（房子、雨、她的站姿就位），淡出時看到的才是玩的時候的樣子。
		GameplayLock.release(_lock_token)
		_lock_token = 0
		for frame in SETTLE_FRAMES:
			await get_tree().process_frame
		var leave := _new_tween()
		leave.tween_property(film, "modulate:a", 0.0, film.leave)
		await _wait_tween(leave)
	elif _running and not skipping:
		_fade.color.a = 1.0   # 動畫自己暗下來了，接著暗，後面的舞台不會閃一下
	sound.queue_free()
	film.queue_free()
	_stage_holder.show()


var _pressing := false


## 等玩家按一下互動鍵才往下演；text 是按下去會做的事。
func _do_press(step: Dictionary) -> void:
	var hint := UiKit.heading(InputBindings.format("{interact} " + str(step.get("text", ""))), UiStyle.color(&"ink"), HORIZONTAL_ALIGNMENT_CENTER)
	KeyLegend.attach_key(hint, &"interact")
	add_hud(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint.offset_top = PRESS_Y - SCREEN.y
	_advance_requested = false
	_pressing = true
	while _running and not skipping and not _advance_requested and is_equal_approx(speed, 1.0):
		await get_tree().process_frame
	_pressing = false
	_advance_requested = false
	if is_instance_valid(hint):
		hint.queue_free()


# 給可操作段落用的：舞台、演員、鏡頭範圍、不擋操作的台詞。

func stage() -> StageLibrary.Stage:
	return _stage


func actor_named(id: StringName) -> CutsceneActor:
	return _actors.get(id)


## 背景圖蓋得到的範圍（舞台座標）。
func stage_rect() -> Rect2:
	return _stage_art


func to_screen(point: Vector2) -> Vector2:
	return _stage_holder.position + point * _stage_holder.scale


func add_hud(node: Control) -> void:
	node.z_index = _fade.z_index - 1   # 淡出時跟畫面一起黑掉
	_root.add_child(node)
	_isolate_ui_lighting(node)


## 邊走邊說的台詞：不等玩家按鍵，出完字由叫的人決定什麼時候收（hush）。
func speak(step: Dictionary) -> void:
	var id := str(step.get("speaker", ""))
	var speaker := Story.speaker(id, str(step.get("mood", "")))
	_set_talkers(StringName(id))
	_dialogue.waits = false
	_dialogue.show_line(speaker, str(step.get("text", "")), str(step.get("style", "normal")), _voice_of(step, speaker))


func line_done() -> bool:
	return _dialogue.is_complete()


func hush() -> void:
	_dialogue.waits = true
	_dialogue.hide_box()
	_set_talkers(&"")


func cover(amount: float, time: float) -> void:
	await _wait_tween(_start_fade({"to": amount, "time": time}))


func shake(strength: float, time: float) -> void:
	if not Settings.get_reduce_ui_motion():
		_shake = strength
		_shake_time = time


func _do_branch(step: Dictionary) -> void:
	var key := "steps" if StoryRules.eligible(step, GameState.has_flag, StoryItems.owns) else "else_steps"
	var raw: Variant = step.get(key, [])
	if raw is Array:
		_pending_steps = raw.duplicate(true)


func _layout_safe_rect(rect: Rect2) -> void:
	if not is_instance_valid(_root):
		return
	_dialogue.layout_safe_rect(rect)
	_apply_camera()
	_skip_hint.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_skip_hint.position = Vector2(maxf(8, rect.end.x - 120), rect.position.y + 6)
	_skip_hint.size = Vector2(110, 18)
	if is_instance_valid(_choice):
		_choice.layout_safe_rect(rect)
	if is_instance_valid(_choice_reader):
		_choice_reader.offset_left = rect.position.x + 24
		_choice_reader.offset_top = rect.position.y + 16
		_choice_reader.offset_right = rect.end.x - _root.size.x - 24
		_choice_reader.offset_bottom = rect.end.y - _root.size.y - 16


func _fade_skip_hint(delta: float) -> void:
	if not is_instance_valid(_skip_hint):
		return
	_skip_hint_left = maxf(0.0, _skip_hint_left - delta)
	var target := 1.0 if _skip_hint_left > 0.0 else 0.0
	_skip_hint.modulate.a = target if Settings.get_reduce_ui_motion() else move_toward(_skip_hint.modulate.a, target, delta / SKIP_HINT_FADE)


func _refresh_skip_hint() -> void:
	if is_instance_valid(_skip_hint):
		var returns: bool = Story.cancels_on_skip(scene_id) or _choice_step.get("cancel_choice_on_back", false) == true
		var hint := UiKit.cinematic_skip_hint(Story.language, &"ui_cancel", returns)
		_skip_hint.text = hint
		if is_instance_valid(_choice):
			_choice.set_back_hint(hint)
