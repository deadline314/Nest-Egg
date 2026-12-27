class_name Portal
extends Area2D
## 出入口節點（PortalData 的實體）：互動或走進去就請求切換區域。原點在底邊中點。
## 玩家從這裡出現時（entry）暫時不觸發，等他離開一次再啟用，避免來回彈跳。
## 缺旗標或沒有目標的門只顯示提示文字，不會切換。
## 門（style "door"）由門框與門板兩張圖組成（DoorLooks，依區域換材質），門板開關有過程；狀態用燈號加形狀表示（BG-84）：
## 能進＝燈亮、燈下一個往內的箭頭；鎖住＝紅燈、門板上一道橫閂；劇情還沒到＝燈熄、門縫上貼一條封條。
## 別的系統（敵人從門裡走出來）用 open_door()、close_door()、door_openness() 操作門板，不影響能不能通行。

signal used(portal: Portal)
## 門板開始打開（true）或關上（false）。
signal door_moved(opening: bool)

## 街口路牌的大小（世界像素），和反光漆在暗處留多少亮度。
const EXIT_SIGN_SIZE := Vector2(17.0, 30.0)
const EXIT_PAINT_GLOW := 0.3
const LOCAL_REPLAY_GROUP := &"local_replay_active"
const PROMPT_LOCKED_RADIUS := 56.0
const LOCKED_TOAST_COOLDOWN := 1.2
const REPLAY_UNAVAILABLE_TEXT := {
	"zh": "回憶讀不到，等一下再試。",
	"en": "The memory couldn't load. Try again in a moment.",
	"ja": "回想を読み込めませんでした。少し待ってから、もう一度お試しください。",
}
const CINEMATIC_PREVIEW_COPY := {
	"zh": "前面會有一段劇情。",
	"en": "There's a story scene up ahead.",
	"ja": "この先で物語が進みます。",
}
## 門貼圖上狀態燈燈座的位置與大小（占門寬、門高的比例）：對應 cel_fixtures.py 的 door()。
const DOOR_LAMP := Rect2(0.0, 0.5 / 48.0, 4.0 / 28.0, 2.0 / 48.0)
## 梯子貼圖上扶手外緣的位置（占梯寬的比例）：對應 cel_fixtures.py 的 ladder()。
const LADDER_RAIL_EDGE := 2.5 / 20.0
## 從門縫漏出來的屋裡燈光。
const LEAK := Color("ffca85")
## 門板開或關要幾秒（緩入緩出）；推開時門板最後剩幾成寬、暗到幾成（轉進門裡、背光）。
const DOOR_TIME := 0.38
const SWING_MIN_WIDTH := 0.22
const SWING_SHADE := 0.62
## 往外推的窗扇與蓋板最多轉幾度（弧度）。
const OUT_ANGLE := deg_to_rad(125.0)
const STATE_OPEN := &"open"
const STATE_LOCKED := &"locked"
const STATE_STORY := &"story"
## 鎖住的門被試著打開時，門框晃動的秒數與幅度（像素），以及附近的人會轉頭看的聲響大小（NE-240：不會嚇到人）。
const RATTLE_TIME := 0.35
## 哪一種門板打起來不是鐵的。
const DOOR_KIND := {"wood": &"wood", "office": &"glass"}
const RATTLE_PX := 1.2
const RATTLE_NOISE := 0.35
## 把手在門板圖上的哪裡（比例；沒寫 handle 的門用這個，門軸在右邊的左右相反）。
const HANDLE := Vector2(0.8, 0.476)
const LIT_ROOM := 4.0
## 手扶在門上最低離地多高。
const GRIP_HEIGHT := 35.0
const HAND_OPEN_TIME := 0.62
## 從另一頭進來：門開著多久才在身後關上。
const ARRIVE_CLOSE := 0.5

## 門可以進的時候狀態燈的顏色與亮度；照成過場底圖時會換（底圖存不下超過 1 的亮度，太亮會變成白的）。
var open_color := Palette.NEON_YELLOW
var mark_glow := 1.6
## 往門裡走的小箭頭是給玩家看的指引；照成過場底圖時關掉。
var show_arrow := true
var data: PortalData
## 還鎖著的時候由誰說一句，代替鎖住的提示字（OpeningErrand 換好電池後設定）。
var refusal_scene := &""
var cell := Vector2i.ZERO
## 所在區域的 id（關卡在加進場景樹之前設定），決定門的材質。
var area_id := ""

var _player_in_range := false
## data.shut_channel 正開著：門鎖上，不掛提示；按互動照樣會說明打不開。
var _shut := false
## false＝剛從這裡出現，玩家離開前不觸發。
var _armed := true
## 街口路牌的箭頭指哪裡：-1 左、1 右、0 往裡面走（離地圖兩側都遠的巷子）。由關卡依位置決定。
var heading := 0
var _time := 0.0
var _toast_left := 0.0
var _rattle_left := 0.0
var _prompt: WorldPrompt
var _cinematic_notice: WorldPrompt
var _preview_valid := false
var _replay_pending := false
var _replay_input_frame := -2
var _local_replay: CanvasLayer
## 門或梯子的貼圖（墊在後面的子節點）；讀不到貼圖時是 null，改用簡單畫法。
var _art: Sprite2D
var _art_origin := Vector2.ZERO
## 門的外觀（DoorLooks）；空字典＝舊的簡單畫法。門板、門洞（本地座標）、門板開度。
var _look: Dictionary = {}
var _leaf: Sprite2D
var _swing: _SwingLeaf
var _inside: _DoorInside
var _decor: _DoorDecor
var _opening := Rect2()
## 門框（或整座梯子、電梯）畫在哪裡；走得過去時門板平常開幾成（窗、柵門）；兩片門的另一片。
var _frame := Rect2()
var _rest := 0.0
var _leaf_pair: Sprite2D
var _door_open := 0.0
var _door_target := 0.0
## 凜正在用手開這扇門（DoorAct）；鎖著的門被拉扯的力道 -1～1。
var _act: DoorAct
var _pull := 0.0
## 要爬的出入口：地上的艙蓋、牆上的爬梯（DoorLooks 的 shaft）、窗戶。
var _shaft: ServiceShaft
var _window: WindowClimb


func configure(p_data: PortalData, p_cell: Vector2i) -> void:
	data = p_data
	cell = p_cell


func _ready() -> void:
	if data == null:
		push_error("[Portal] 未指定 PortalData，已移除。")
		queue_free()
		return
	for problem in data.validate():
		push_error("[Portal] %s" % problem)
	LightKit.mark_emissive(self)
	collision_layer = 0
	collision_mask = Layers.PLAYER
	monitorable = false
	var shape := RectangleShape2D.new()
	shape.size = Vector2(data.width, data.height)
	var shape_node := CollisionShape2D.new()
	shape_node.shape = shape
	shape_node.position = Vector2(0, -data.height * 0.5)
	add_child(shape_node)
	if data.shut_channel != &"":
		EventBus.mechanism_toggled.connect(_on_mechanism_toggled)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_prompt = WorldPrompt.new()
	_prompt.text = data.default_prompt(Story.language)
	_prompt.radius = maxf(PROMPT_LOCKED_RADIUS, data.width * 0.5 + 24.0)
	_prompt.reach_check = func() -> bool: return interaction_available() and not _shut
	_prompt.interaction_owner = self
	_prompt.offset = Vector2(0, -data.height - 10.0)
	add_child(_prompt)
	if data.cinematic_preview_scene != &"":
		var target := load(data.target_level) as LevelData if ResourceLoader.exists(data.target_level) else null
		_preview_valid = target != null and target.intro_scene == data.cinematic_preview_scene \
			and Story.has_scene(data.cinematic_preview_scene) \
			and Story.scene_mode(data.cinematic_preview_scene) in [Story.MODE_CINEMATIC, Story.MODE_ANIMATED] \
			and Story.uses_cinematic_framing(data.cinematic_preview_scene)
		if not _preview_valid:
			push_error("[Portal] %s 的電影預告 %s 必須對應目標區域的正式intro：%s" % [data.id, data.cinematic_preview_scene, data.target_level])
		else:
			_cinematic_notice = WorldPrompt.new()
			_cinematic_notice.text = CINEMATIC_PREVIEW_COPY.get(Story.language, CINEMATIC_PREVIEW_COPY[StoryLocale.SOURCE_LANGUAGE])
			_cinematic_notice.offset = Vector2(-20, -data.height - 10)
			_cinematic_notice.reach_check = func() -> bool:
				return preview_available() and not _player_in_range and Story.framing.selected_target() == self
			add_child(_cinematic_notice)
	if data.mode == PortalData.Mode.INTERACT or _preview_valid:
		Story.framing.register_target(self)
	var frame_top_left := Vector2(-data.width * 0.5, -float(data.height))
	_frame = Rect2(frame_top_left, Vector2(data.width, data.height))
	if data.style == "ladder":
		_art = FixtureArt.attach(self, &"ladder_segment", frame_top_left, Vector2(data.width, data.height), true)
		_react(Rect2(frame_top_left, Vector2(data.width, data.height)), &"metal", null, [_art])
	elif data.style == "door":
		_build_door()
		_prompt.offset.y = minf(_prompt.offset.y, _frame.position.y - 6.0)
	elif data.style == "road":
		_build_exit_sign()
	elif data.style != "hidden":
		_art = FixtureArt.attach(self, &"door_steel", frame_top_left, Vector2(data.width, data.height))
	if data.style != "road":
		_art_origin = _frame.position
	if data.style != "road" and data.style != "hidden":
		var radius := 70.0
		var energy := 0.5
		var at := Vector2(0, -data.height * 0.5)
		if not _look.is_empty():
			# 門楣的燈往下照在門板上緣（暗處也讀得出門板），劇情還沒到的熄燈只留很淡的環境光。
			radius = _frame.size.y * 0.62
			energy = 0.25 if door_state() == STATE_STORY else 0.65
			at = _frame.position + (_look["lamp"] as Vector2) * _frame.size + Vector2(0, 3.0)
		var light := LightKit.create_point_light(_accent(), radius, energy, false)
		light.position = at
		add_child(light)


## 街口沒有門框，立一塊小路牌（BG-148）：箭頭指向離開的方向。反光漆在暗處留一點亮度，被槍燈照到才真的亮。
func _build_exit_sign() -> void:
	var id := &"exit_sign_ahead" if heading == 0 else &"exit_sign_side"
	var top_left := Vector2(-EXIT_SIGN_SIZE.x * 0.5, -EXIT_SIGN_SIZE.y)
	_art = FixtureArt.attach(self, id, top_left, EXIT_SIGN_SIZE)
	_art_origin = top_left
	var paint := FixtureArt.attach(self, StringName(String(id) + "_paint"), top_left, EXIT_SIGN_SIZE)
	if _art != null:
		_art.flip_h = heading < 0
	_react(Rect2(top_left, Vector2(EXIT_SIGN_SIZE.x, EXIT_SIGN_SIZE.x)), &"metal", _art, [_art, paint])
	if paint != null:
		paint.flip_h = heading < 0
		paint.modulate.a = EXIT_PAINT_GLOW
		LightKit.mark_emissive(paint)


## 玩家從這個出入口出現：離開一次之前不觸發。
func disarm() -> void:
	# Local playback has no automatic entry or reciprocal destination.
	if data == null or data.local_replay.is_empty():
		_armed = false


## 這個點是否落在出入口的觸發範圍（範圍以腳下為底、往上 height）；margin 給角色身體寬度。
func contains_point(point: Vector2, margin := 8.0) -> bool:
	if data == null:
		return false
	return Rect2(position + Vector2(-data.width * 0.5, -data.height), Vector2(data.width, data.height)).grow(margin).has_point(point)


func is_armed() -> bool:
	return _armed


## 現在能不能通行（旗標滿足、有目標）。
func is_open() -> bool:
	if data == null or _shut:
		return false
	if not data.local_replay.is_empty():
		return data.can_replay_locally(GameState.has_flag(data.requires_flag))
	return data.can_travel(GameState.get_flag(data.requires_flag, false))


## 正被機關關住 (打鬥中的門)。
func is_shut() -> bool:
	return _shut


func preview_available() -> bool:
	return _preview_valid and _armed and is_open() and not Story.was_seen(data.cinematic_preview_scene)


func interaction_available() -> bool:
	return not is_instance_valid(_act) and _armed and _player_in_range and data.mode == PortalData.Mode.INTERACT and (is_open() or not data.hidden_until_open)


func _on_mechanism_toggled(channel: StringName, active: bool) -> void:
	if channel != data.shut_channel or active == _shut:
		return
	_shut = active
	Sfx.play(DoorLooks.sound(_look.get("sounds", {}), "locked", &"switch"), -8.0, 0.08)


## 嘗試使用：可通行就發出 used，否則顯示鎖住的提示。回傳是否通行。
func try_use() -> bool:
	if not is_open():
		if _toast_left <= 0.0:
			var reason := data.locked_text_for(Story.language)
			if refusal_scene != &"":
				_toast_left = LOCKED_TOAST_COOLDOWN
				Story.play(refusal_scene, false)
			elif not reason.is_empty():
				_toast_left = LOCKED_TOAST_COOLDOWN
				EventBus.toast_requested.emit(reason)
		if data.mode == PortalData.Mode.INTERACT and _rattle_left <= 0.0:
			# 門把轉不動：門框晃一下、喀一聲，附近的人轉頭看
			_rattle_left = 0.0 if is_instance_valid(_act) else RATTLE_TIME
			Sfx.play(DoorLooks.sound(_look.get("sounds", {}), "locked", &"switch"), -8.0, 0.08)
			EventBus.world_noise.emit(global_position + Vector2(0.0, -data.height * 0.5), RATTLE_NOISE)
		return false
	if not data.local_replay.is_empty():
		if _replay_pending or is_instance_valid(_local_replay) or get_tree().paused or Engine.get_physics_frames() <= _replay_input_frame + 1:
			return false
		_replay_pending = true
		add_to_group(LOCAL_REPLAY_GROUP)
		_open_local_replay.call_deferred()
		return true
	if _preview_valid:
		Story.framing.interaction_started(self)
	open_door()
	used.emit(self)
	return true


## 她伸手開門；做不到的時候（在空中、手上有東西）和沒有門板的出入口直接用。
func _use_by_hand(player: Player) -> void:
	var door: Node2D = _shaft if _shaft != null else (_window if _window != null else (self if _leaf != null else null))
	if door == null or not data.local_replay.is_empty() or not DoorAct.can_act(player):
		try_use()
		return
	_act = DoorAct.start(door, player, is_open(), try_use, door != self or _shown_open() < 0.5)


## 玩家從另一頭過來：門開著，走出來以後在身後關上。
func arrive(player: Player) -> void:
	disarm()
	if _shaft != null and is_open():
		_act = _shaft.arrive(player)
	elif _window != null and is_open():
		_act = _window.arrive(player)
	elif _leaf != null:
		open_door(true)
		get_tree().create_timer(ARRIVE_CLOSE, false).timeout.connect(close_door)


# --- DoorAct 問的 ---------------------------------------------------------

func act_grip() -> Vector2:
	if (_look["button"] as Vector2).is_finite():
		return to_global(_frame.position + (_look["button"] as Vector2) * _frame.size)
	var handle: Vector2 = _look["handle"] if (_look["handle"] as Vector2).is_finite() else (HANDLE if int(_look.get("hinge", -1)) < 0 else Vector2(1.0 - HANDLE.x, HANDLE.y))
	# 有的門把畫得比垂下來的手還低：改扶同一邊的門緣，不為了它蹲下去。
	handle.y = minf(handle.y, (-GRIP_HEIGHT - _opening.position.y) / _opening.size.y)
	if _look.get("motion") == "slide":
		return to_global(_opening.position + handle * _opening.size + Vector2(int(_look["hinge"]) * _opening.size.x * _shown_open() + _pull * RATTLE_PX, 0.0))
	var quad := swing_quad()
	return to_global(quad[0].lerp(quad[1], handle.x).lerp(quad[3].lerp(quad[2], handle.x), handle.y) + Vector2(_pull * RATTLE_PX, 0.0))


## 站在門會打開的那一側。
func act_side() -> int:
	return -int(_look.get("hinge", -1))


func act_seconds() -> float:
	return HAND_OPEN_TIME


func act_work(t: float) -> void:
	if t > 0.0:
		_move_door(1.0, false)
	_door_open = t
	_place_leaf()


func act_pull(amount: float) -> void:
	_pull = amount
	_place_leaf()


func act_through() -> Vector2:
	return Vector2(0.4, to_global(_opening.get_center()).x)


func act_lit() -> bool:
	return _look.get("inside") != null or is_instance_valid(_inside) and _inside.bright > 1.0


func act_cancel() -> void:
	_pull = 0.0
	close_door()
	_place_leaf()


func _open_local_replay() -> void:
	_replay_pending = false
	if not is_inside_tree() or is_queued_for_deletion() or get_tree().paused or not is_open():
		remove_from_group(LOCAL_REPLAY_GROUP)
		return
	var source := load(data.local_replay) as PackedScene if ResourceLoader.exists(data.local_replay, "PackedScene") else null
	var instance := source.instantiate() if source != null else null
	_local_replay = instance as CanvasLayer
	if _local_replay == null:
		remove_from_group(LOCAL_REPLAY_GROUP)
		if instance != null:
			instance.free()
		push_warning("[Portal] %s 的現地回放載入失敗：%s" % [data.id, data.local_replay])
		EventBus.toast_requested.emit(REPLAY_UNAVAILABLE_TEXT.get(Story.language, REPLAY_UNAVAILABLE_TEXT["zh"]))
		return
	# The final interact was consumed by the replay. Do not use it to reopen the door.
	_local_replay.tree_exiting.connect(_on_local_replay_closed, CONNECT_ONE_SHOT)
	add_child(_local_replay)


func _on_local_replay_closed() -> void:
	remove_from_group(LOCAL_REPLAY_GROUP)
	_replay_input_frame = Engine.get_physics_frames()


## 門板的動畫是純外觀，跟著畫面更新走（不靠物理影格）。
func _process(delta: float) -> void:
	var rest: float = _rest_target()
	if is_instance_valid(_act):
		return   # 門板跟著她的手走
	if not is_equal_approx(_door_open, _door_target) or not is_equal_approx(_rest, rest):
		_door_open = move_toward(_door_open, _door_target, delta / DOOR_TIME)
		_rest = move_toward(_rest, rest, delta / DOOR_TIME)
		_place_leaf()


func _physics_process(delta: float) -> void:
	_time += delta
	_toast_left = maxf(0.0, _toast_left - delta)
	_rattle_left = maxf(0.0, _rattle_left - delta)
	if interaction_available() \
			and Input.is_action_just_pressed(&"interact") and not get_tree().paused \
			and Story.framing.is_interaction_target(self):
		var player := get_tree().get_first_node_in_group(&"player") as Player
		if player != null and not player.is_dead():
			_use_by_hand(player)
	if data != null and RenderLoad.in_view(self, float(data.width + data.height)):
		queue_redraw()


func _on_body_entered(body: Node2D) -> void:
	if Pickup.resolve_player(body) == null:
		return
	_player_in_range = true
	if _armed and data.mode == PortalData.Mode.WALK:
		try_use()


func _on_body_exited(body: Node2D) -> void:
	if Pickup.resolve_player(body) == null:
		return
	_player_in_range = false
	_armed = true


## 鎖門晃動目前的水平位移（像素），沒在晃時為 0。
func _rattle_offset() -> float:
	if _rattle_left <= 0.0:
		return 0.0
	return RATTLE_PX * (_rattle_left / RATTLE_TIME) * sin(_rattle_left * 90.0)


# ---------------------------------------------------------------------------
# 門（BG-84）
# ---------------------------------------------------------------------------

## 門框墊在最後面（門洞在圖裡畫成暗的），門板蓋在門洞上，橫閂與封條在門板前面；狀態燈由自己（自發光）畫。
func _build_door() -> void:
	_look = DoorLooks.look(String(data.look)) if data.look != &"" else {}
	if _look.is_empty():
		if data.look != &"":
			push_error("[Portal] %s 的門 %s 指定的外觀「%s」不能用，改用這一區的外觀。" % [area_id, data.id, data.look])
		_look = DoorLooks.for_exit(area_id, data.id)
	if _look.is_empty():
		_art = FixtureArt.attach(self, &"door_steel", _frame.position, _frame.size)
		return
	if _look["shaft"] != "":
		_shaft = ServiceShaft.create(self, _look)
		_frame = _shaft.frame()
		add_child(_shaft)
		return
	if _look["size"] != Vector2.ZERO:
		_frame = Rect2(Vector2(-_look["size"].x * 0.5, -_look["size"].y - _look["lift"]), _look["size"])
	var top_left := _frame.position
	var size := _frame.size
	if _look["leaf"] == null:
		# 梯子、柵門貨梯：整座就是一張圖，沒有門板。
		_opening = _frame
		_art = _sprite(_look["frame"], _frame, "DoorFrame")
		_react(_frame, &"metal", null, [_art])
		_place_leaf()
		return
	var boxy: bool = _look["size"] == Vector2.ZERO   # 窗、電梯、檢修口的外形不是整塊長方形：描邊和影子會變成浮著的方框
	if boxy:
		var shadow := _DoorShadow.new()
		shadow.rect = Rect2(top_left, size)
		shadow.show_behind_parent = true
		add_child(shadow)
	_art = _sprite(_look["frame"], Rect2(top_left, size), "DoorFrame")
	var opening: Rect2 = _look["opening"]
	_opening = Rect2(top_left + opening.position * size, opening.size * size)
	_show_inside()
	_hang_leaf(null)
	if _look["motion"] == "out":
		_window = WindowClimb.create(self)
		add_child(_window)
	_decor = _DoorDecor.new()
	_decor.owner_portal = self
	add_child(_decor)
	if boxy:
		var rim := _DoorRim.new()
		rim.rect = Rect2(top_left, size)
		LightKit.mark_emissive(rim)
		add_child(rim)
	_place_leaf()
	_react(_opening, DOOR_KIND.get(str(_look["id"]), &"metal"), _leaf, [_leaf])


func _show_inside() -> void:
	if _look["inside"] != null:
		# 樓梯、井道、廚房、巷子深處：門洞裡看得到的畫面，自己帶光。
		LightKit.mark_emissive(_sprite(_look["inside"], _opening, "DoorInside"))
	else:
		# 門洞裡面（門框圖的門洞是平的黑）：往內漸暗的牆、往裡延伸的地板、另一側漏出目的地區域的光色。
		_inside = _DoorInside.new()
		_inside.owner_portal = self
		# 只漏「一點」那一區的光：往灰色收一半，飽和的霓虹色才不會把門洞塗成一片色塊。
		_inside.tint = _destination_tint().lerp(Color(0.78, 0.78, 0.8), 0.5)
		if _look["lit"] != Color.BLACK:
			_inside.tint = _look["lit"]
			_inside.bright = LIT_ROOM
		_inside.show_behind_parent = true
		LightKit.mark_emissive(_inside)
		add_child(_inside)


## 會動的門板。material 是門畫在擺設上時擺設自己的材質，門板才和它同一個顏色。
func _hang_leaf(skin: Material) -> void:
	_leaf = _sprite(_look["leaf"], _opening, "DoorLeaf")
	_leaf.material = skin
	if _look["motion"] == "part":
		_leaf_pair = _sprite(_look["leaf"], _opening, "DoorLeafPair")
	_rest = _rest_target()
	if _look["motion"] in ["swing", "out"]:
		_swing = _SwingLeaf.new()
		_swing.owner_portal = self
		_swing.material = skin
		_swing.show_behind_parent = true
		add_child(_swing)


## 門就畫在場景擺設上（屋頂樓梯間、貨梯、播音室）：從那張圖切出門板來動。鏡像擺的不處理，照舊只有互動範圍。
func fit_prop(prop: PropNode) -> void:
	if not _look.is_empty() or prop.flip or prop.data == null or prop._sprite == null:
		return
	_look = DoorLooks.on_prop(prop.data.id)
	if _look.is_empty() or _look["leaf"] == null:
		_look = {}
		return
	_look["leaf"] = prop._sprite.texture
	_frame = Rect2(prop.global_position - global_position, prop.data.size)
	var opening: Rect2 = _look["opening"]
	_opening = Rect2(_frame.position + opening.position * _frame.size, opening.size * _frame.size)
	_look["leaf_region"] = Rect2(opening.position * prop._sprite.texture.get_size(), opening.size * prop._sprite.texture.get_size())
	_show_inside()
	_hang_leaf(prop._sprite.material)
	for part: CanvasItem in [_leaf, _swing]:
		if part != null:
			part.self_modulate = prop.modulate
	_place_leaf()


## 被打到：門板、梯子、路牌留下痕跡、抖一下（NE-662）。
func _react(area: Rect2, kind: StringName, art: Sprite2D, shaken: Array[Sprite2D]) -> void:
	StruckLook.attach(self, area, kind, art, shaken)


func _sprite(texture: Texture2D, rect: Rect2, node_name: String) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = node_name
	sprite.texture = texture
	sprite.centered = false
	sprite.show_behind_parent = true
	sprite.position = rect.position
	sprite.scale = rect.size / texture.get_size()
	add_child(sprite)
	return sprite


## 門洞裡漏出來的光色：目的地區域色彩腳本的主光色；沒有目的地（鎖死的門）或沒寫時用這一區的，再沒有用暖白。
func _destination_tint() -> Color:
	var target_id := ""
	if data != null and not data.target_level.is_empty():
		target_id = data.target_level.get_file().get_basename()
	for area in [target_id, area_id]:
		var entry := ColorScript.entry_for(StringName(area)) if not area.is_empty() else {}
		if entry.get("key") is Color:
			return entry["key"]
	return Color(1.0, 0.86, 0.66)


## 門的狀態：能進、鎖住（沒有目的地）、劇情還沒到（有目的地但旗標未成立）。
func door_state() -> StringName:
	if data == null:
		return STATE_LOCKED
	if is_open():
		return STATE_OPEN
	return STATE_LOCKED if data.local_replay.is_empty() and data.is_locked_door() else STATE_STORY


## 打開門板（玩家通過、或別的系統要讓人從門裡走出來）。「減少動態」或 instant 時直接到位。
func open_door(instant := false) -> void:
	_move_door(1.0, instant)


func close_door(instant := false) -> void:
	_move_door(0.0, instant)


## 門板目前開了幾成（0 關、1 全開）。
func door_openness() -> float:
	return _door_open


## 走得過去時平常就開著的幾成（窗扇推著、柵門掛在一邊）；還不能走就關好。
func _rest_target() -> float:
	return float(_look.get("rest", 0.0)) if not _look.is_empty() and is_open() else 0.0


## 畫面上門板開幾成。
func _shown_open() -> float:
	return smoothstep(0.0, 1.0, maxf(_door_open, _rest))


func is_door_open() -> bool:
	return _door_target >= 1.0


func _move_door(target: float, instant: bool) -> void:
	if is_equal_approx(_door_target, target) and (not instant or is_equal_approx(_door_open, target)):
		return
	_door_target = target
	if instant or Settings.get_reduce_ui_motion() or not is_inside_tree():
		_door_open = target
	elif _leaf != null:
		# 開門、關門的聲音跟著門的外觀（木門、鋼門、側滑門）；沒有外觀的舊門用開關聲。
		Sfx.play(DoorLooks.sound(_look.get("sounds", {}), "open" if target > 0.5 else "close", &"switch"), -6.0, 0.06)
	_place_leaf()
	door_moved.emit(target > 0.5)


## 門板的位置：推開是往門軸那一側收窄並變暗（轉進門裡），側滑是整片滑進門軸那一側的牆裡（門洞外的部分裁掉）。
func _place_leaf() -> void:
	if _leaf == null:
		if _art != null and _look.get("shut_frame") != null:
			_art.texture = _look["frame"] if is_open() else _look["shut_frame"]
		return
	var t := _shown_open()
	var hinge: int = _look.get("hinge", -1)
	var source: Rect2 = _look["leaf_region"]
	var base := _opening.size / source.size
	_leaf.region_enabled = true
	if _leaf_pair != null:
		# 兩片往兩邊滑進門框：各露出靠中間的那一段。
		var shown := maxf(0.01, _opening.size.x * 0.5 * (1.0 - t))
		var texels := shown * source.size.x / _opening.size.x
		for half: Sprite2D in [_leaf, _leaf_pair]:
			half.region_enabled = true
			half.scale = base
			half.visible = shown > 0.2
		_leaf.region_rect = Rect2(source.position + Vector2(source.size.x * 0.5 - texels, 0.0), Vector2(texels, source.size.y))
		_leaf.position = _opening.position
		_leaf_pair.region_rect = Rect2(source.position + Vector2(source.size.x * 0.5, 0.0), Vector2(texels, source.size.y))
		_leaf_pair.position = Vector2(_opening.end.x - shown, _opening.position.y)
	elif _look.get("motion") == "slide":
		var shift := _opening.size.x * t
		var visible_w := _opening.size.x - shift
		var texel := source.size.x / _opening.size.x
		if hinge < 0:
			_leaf.region_rect = Rect2(source.position + Vector2(shift * texel, 0.0), Vector2(maxf(0.01, visible_w * texel), source.size.y))
			_leaf.position = _opening.position
		else:
			_leaf.region_rect = Rect2(source.position, Vector2(maxf(0.01, visible_w * texel), source.size.y))
			_leaf.position = _opening.position + Vector2(shift, 0.0)
		_leaf.scale = base
		_leaf.visible = visible_w > 0.2
	else:
		# 關著時是平的門板；推開時換成有透視的梯形（_SwingLeaf），貼到門軸那一側的內牆。
		_leaf.region_rect = source
		_leaf.scale = base
		_leaf.position = _opening.position
		_leaf.visible = t <= 0.001
		if _swing != null:
			_swing.visible = t > 0.001
			_swing.queue_redraw()
	_leaf.position.x += _pull * RATTLE_PX   # 鎖著被拉：只有門板在框裡晃
	if _decor != null:
		_decor.queue_redraw()


## 推開的門板四個角（本地座標；門軸那一側的邊不動，自由邊往裡轉，透視上變短、往門軸靠）。
func swing_quad() -> PackedVector2Array:
	var t := _shown_open()
	var hinge: int = _look.get("hinge", -1)
	var o := _opening
	var hinge_x := o.position.x if hinge < 0 else o.end.x
	if _look.get("motion") == "out":
		# 往外推開：自由邊朝鏡頭過來（變高），推過九十度就靠在門軸外側的牆上。
		var angle := t * OUT_ANGLE
		var tip := hinge_x - hinge * o.size.x * cos(angle)
		var grow := o.size.y * 0.1 * sin(angle)
		if hinge < 0:
			return PackedVector2Array([o.position, Vector2(tip, o.position.y - grow), Vector2(tip, o.end.y + grow * 0.5), Vector2(o.position.x, o.end.y)])
		return PackedVector2Array([Vector2(tip, o.position.y - grow), Vector2(o.end.x, o.position.y), o.end, Vector2(tip, o.end.y + grow * 0.5)])
	var free_x := lerpf(o.end.x if hinge < 0 else o.position.x, hinge_x - hinge * o.size.x * SWING_MIN_WIDTH, t)
	var shrink := o.size.y * 0.09 * t
	if hinge < 0:
		return PackedVector2Array([o.position, Vector2(free_x, o.position.y + shrink), Vector2(free_x, o.end.y - shrink * 0.5), Vector2(o.position.x, o.end.y)])
	return PackedVector2Array([Vector2(free_x, o.position.y + shrink), Vector2(o.end.x, o.position.y), o.end, Vector2(free_x, o.end.y - shrink * 0.5)])


## 狀態的形狀記號（自動檢查用）：每種狀態除了燈色，還有一樣只有它有的形狀。
func state_marks() -> Dictionary:
	var state := door_state()
	return {"lamp_lit": state != STATE_STORY, "lamp_red": state == STATE_LOCKED, "arrow": state == STATE_OPEN,
		"lamp_leak": state == STATE_OPEN and _shown_open() < 0.01 and (_look.is_empty() or _look["leaf"] != null),
		"bar": state == STATE_LOCKED and _door_target < 0.5, "seal": state == STATE_STORY and _door_target < 0.5}


## 門框上的狀態燈與箭頭（自發光）。
func _draw_door_state(shake: float) -> void:
	var lamp: Vector2 = _frame.position + (_look["lamp"] as Vector2) * _frame.size
	var marks := state_marks()
	var r := maxf(1.4, data.width * 0.055)
	if marks["lamp_leak"]:
		_draw_door_leak()
	if _look["has_lamp"]:   # 窗、巷口、梯子上沒有燈座：看得到裡面就是能走
		var color := Color(0.16, 0.16, 0.18, 0.9)
		if marks["lamp_lit"]:
			color = LightKit.glow(Palette.DANGER.darkened(0.1) if marks["lamp_red"] else open_color, mark_glow)
		draw_rect(Rect2(lamp - Vector2(r * 1.4, r * 0.7), Vector2(r * 2.8, r * 1.4)), color)
	if marks["arrow"] and show_arrow:
		# 燈下一個往下指的小箭頭（往門裡走），慢慢起伏、不閃。
		var bob := 0.0 if Settings.get_reduce_ui_motion() else 0.8 * sin(_time * 2.2)
		var y := lamp.y + r * 1.6 + bob
		draw_polyline(PackedVector2Array([Vector2(lamp.x - r * 1.3, y), Vector2(lamp.x, y + r * 1.2), Vector2(lamp.x + r * 1.3, y)]),
			Color(LightKit.glow(UiStyle.color(&"accent"), minf(1.2, mark_glow)), 0.8), 0.8)


## 能進去的門從縫裡漏光（BG-165）：底下一條亮縫、門把那一側一條細的，門前地上一小片。遠遠就分得出哪扇是活的。
func _draw_door_leak() -> void:
	var warm := LightKit.glow(LEAK, minf(1.1, mark_glow))
	var left := _opening.position.x + 0.8
	var right := _opening.end.x - 0.8
	var bottom := _opening.end.y
	draw_rect(Rect2(left, bottom - 1.1, right - left, 1.1), warm)
	var free_edge := right if int(_look.get("hinge", -1)) < 0 else left - 0.6
	# 門邊那一條往上越來越淡：光從地上那道縫來。
	var top := _opening.position.y + _opening.size.y * 0.2
	draw_polygon(PackedVector2Array([Vector2(free_edge, top), Vector2(free_edge + 0.5, top), Vector2(free_edge + 0.5, bottom), Vector2(free_edge, bottom)]),
		PackedColorArray([Color(warm, 0.0), Color(warm, 0.0), Color(warm, 0.65), Color(warm, 0.65)]))
	# 正中間最亮，往兩邊和往前淡掉。
	var gone := Color(LEAK, 0.0)
	draw_polygon(PackedVector2Array([Vector2(left - 5.0, bottom), Vector2((left + right) * 0.5, bottom), Vector2(right + 5.0, bottom), Vector2(right + 9.0, bottom + 9.0), Vector2(left - 9.0, bottom + 9.0)]),
		PackedColorArray([gone, Color(LEAK, 0.5), gone, gone, gone]))


func _accent() -> Color:
	if (data.local_replay.is_empty() and data.is_locked_door()) or (data.requires_flag != &"" and not GameState.has_flag(data.requires_flag)):
		return Palette.DANGER.darkened(0.2)
	return Palette.NEON_YELLOW if data.style == "door" else Palette.CYAN


func _draw() -> void:
	if data == null:
		return
	var half := data.width * 0.5
	var top := -float(data.height)
	var accent := _accent()
	var shake := _rattle_offset()
	if shake != 0.0:
		draw_set_transform(Vector2(shake, 0.0))
	if _art != null and data.style != "road":
		# 門與梯子的貼圖是子節點，跟著框一起晃
		_art.position = _art_origin + Vector2(shake, 0.0)
	match data.style:
		"ladder":
			if _art != null:
				# 梯子本體是貼圖；扶手外側留一條淡淡的亮線，暗處也看得出這裡可以爬。
				var edge := Color(accent, 0.55)
				var rail_x := data.width * LADDER_RAIL_EDGE
				draw_line(Vector2(-half + rail_x, 0.0), Vector2(-half + rail_x, top), edge, 1.0)
				draw_line(Vector2(half - rail_x, 0.0), Vector2(half - rail_x, top), edge, 1.0)
				return
			var rail := Color(accent, 0.9)
			draw_line(Vector2(-half + 3.0, 0.0), Vector2(-half + 3.0, top), rail, 1.5)
			draw_line(Vector2(half - 3.0, 0.0), Vector2(half - 3.0, top), rail, 1.5)
			var y := -4.0
			while y > top:
				draw_line(Vector2(-half + 3.0, y), Vector2(half - 3.0, y), Color(accent, 0.7), 1.0)
				y -= 8.0
		"hidden":
			pass  # 門就是擺設本身，只留互動範圍與提示
		"road":
			pass  # 街口只有一塊小路牌（子節點）
		_:
			if _shaft != null:
				return
			if not _look.is_empty():
				_draw_door_state(shake)
				return
			if _art != null:
				# 門框頂端的狀態燈：上鎖是紅色，可以進去是黃色。
				var lamp := Vector2(data.width * DOOR_LAMP.size.x, data.height * DOOR_LAMP.size.y)
				draw_rect(Rect2(Vector2(-lamp.x * 0.5, top + data.height * DOOR_LAMP.position.y), lamp), LightKit.glow(accent, 1.8))
				return
			var frame := Rect2(-half, top, data.width, data.height)
			draw_rect(frame, Color(0.03, 0.04, 0.06, 0.55))
			draw_rect(frame, LightKit.glow(accent, 1.2), false, 1.5)
			draw_line(Vector2(0.0, top + 3.0), Vector2(0.0, -3.0), Color(accent, 0.25), 1.0)


## 門框在牆上的陰影與門洞的深度：外框四周一圈很淡的暗（門框嵌進牆），不受光的平面。
class _DoorShadow:
	extends Node2D

	var rect := Rect2()

	func _draw() -> void:
		# 由外往內疊三圈，越貼近門框越暗（門框嵌進牆的接縫與陰影）。
		for i in 3:
			var grow := 3.0 - float(i)
			draw_rect(Rect2(rect.position + Vector2(-grow, -grow * 0.5), rect.size + Vector2(grow * 2.0, grow * 0.5)), Color(0, 0, 0, 0.16))


## 門板前面的東西（受光，和門板一起被燈照）：鎖住時的橫閂與托架、劇情還沒到時的封條。
class _DoorDecor:
	extends Node2D

	const STEEL := Color("5b6470")
	const STEEL_DARK := Color("272c33")
	## 舊牛皮紙色：暗的鋼門上比門板亮，亮的毛玻璃門上比門板暗，兩邊都分得出來。
	const PAPER := Color("a8916a")
	const STAMP := Color("9c2f2a")
	## 托架與封條的大小（世界像素）。
	const BRACKET := Vector2(3.04, 6.4)
	const SEAL := Vector2(8.0, 9.0)

	var owner_portal: Portal

	func _draw() -> void:
		if owner_portal == null or owner_portal.data == null:
			return
		var marks := owner_portal.state_marks()
		var opening := owner_portal._opening
		if marks["bar"]:
			# 一道橫在門板中段的鋼閂，兩端落進門框上的托架（托架的缺口朝門）。
			var y := opening.position.y + opening.size.y * 0.52
			var bracket := FixtureArt.texture(&"door_bar_bracket")
			if bracket != null:
				draw_texture_rect(bracket, Rect2(opening.position.x - BRACKET.x, y - BRACKET.y * 0.5, BRACKET.x, BRACKET.y), false)
				draw_texture_rect(bracket, Rect2(opening.end.x, y - BRACKET.y * 0.5, -BRACKET.x, BRACKET.y), false)
			if bracket == null or not FixtureArt.draw_bar(self, &"door_bar", Rect2(opening.position.x - 2.2, y - 1.6, opening.size.x + 4.4, 3.2), 2.0):
				_draw_plain_bar(opening, y)
		if marks["seal"]:
			# 封條：兩條交叉貼在門板與門框之間的紙條，交叉處一個紅色印章（沒有字）。
			var hinge: int = owner_portal._look.get("hinge", -1)
			var edge := opening.position.x if hinge > 0 else opening.end.x
			var center := Vector2(edge, opening.position.y + opening.size.y * 0.48)
			var seal := FixtureArt.texture(&"door_seal")
			if seal != null:
				draw_texture_rect(seal, Rect2(center - SEAL * 0.5, SEAL), false)
			else:
				_draw_plain_seal(center)

	## 圖讀不到時的簡單畫法。
	func _draw_plain_bar(opening: Rect2, y: float) -> void:
		var bar := Rect2(opening.position.x - 2.0, y - 1.6, opening.size.x + 4.0, 3.2)
		draw_rect(bar.grow(0.6), STEEL_DARK)
		draw_rect(bar, STEEL)
		for x in [opening.position.x - 2.5, opening.end.x - 0.5]:
			draw_rect(Rect2(x, y - 3.2, 3.0, 6.4), STEEL_DARK)

	func _draw_plain_seal(center: Vector2) -> void:
		for tilt in [-1.0, 1.0]:
			draw_line(center + Vector2(-3.2, -3.6 * tilt), center + Vector2(3.2, 3.6 * tilt), PAPER, 1.9)
		draw_circle(center, 0.9, STAMP)


## 門框的受光邊（自發光）：外緣一圈很淡的冷白線，左上（迎光）較亮、右邊較淡，暗處或深色背景前也看得出門框的輪廓。
class _DoorRim:
	extends Node2D

	const RIM := Color(0.78, 0.86, 1.0, 0.4)

	var rect := Rect2()

	func _draw() -> void:
		var r := rect
		draw_line(r.position + Vector2(0.4, 1.0), Vector2(r.position.x + 0.4, r.end.y - 1.0), RIM, 0.6)
		draw_line(r.position + Vector2(1.0, 0.4), Vector2(r.end.x - 1.0, r.position.y + 0.4), RIM, 0.6)
		draw_line(Vector2(r.end.x - 0.4, r.position.y + 1.0), Vector2(r.end.x - 0.4, r.end.y - 1.0), Color(RIM, 0.22), 0.5)


## 門洞裡面（自發光，不受外面的燈影響）：門框圖的門洞是平的黑，這裡畫出往內漸暗的空間：天花板、兩側內牆、地板往裡延伸一段、最裡面的牆；
## 門軸對面那一側的內牆漏出目的地區域的光色。關著時被門板蓋住。
class _DoorInside:
	extends Node2D

	var owner_portal: Portal
	var tint := Color(1.0, 0.86, 0.66)
	## 裡面開著燈時亮幾倍。
	var bright := 1.0

	func _draw() -> void:
		if owner_portal == null:
			return
		var o := owner_portal._opening
		var depth := o.size.x * 0.24
		var back := Rect2(o.position + Vector2(depth, depth * 0.7), o.size - Vector2(depth * 2.0, depth * 0.7 + depth * 0.45))
		var shade := func(k: float) -> Color: return Color(tint.r * k * bright, tint.g * k * bright, tint.b * k * 1.05 * bright)
		var dark: Color = shade.call(0.07)
		draw_rect(o, dark)
		var hinge: int = owner_portal._look.get("hinge", -1)
		var tl := o.position
		var tr := Vector2(o.end.x, o.position.y)
		var bl := Vector2(o.position.x, o.end.y)
		var br := o.end
		var btl := back.position
		var btr := Vector2(back.end.x, back.position.y)
		var bbl := Vector2(back.position.x, back.end.y)
		var bbr := back.end
		# 天花板最暗；地板近處被另一邊的燈照亮、往裡變暗；兩側內牆：門軸對面那一側漏進目的地的光（近亮遠暗），另一側暗；最裡面的牆是中間調。
		draw_polygon(PackedVector2Array([tl, tr, btr, btl]), PackedColorArray([dark, dark, dark, dark]))
		var floor_near: Color = shade.call(0.2)
		var floor_far: Color = shade.call(0.09)
		draw_polygon(PackedVector2Array([bl, br, bbr, bbl]), PackedColorArray([floor_near, floor_near, floor_far, floor_far]))
		var wall: Color = shade.call(0.1)
		var lit_near: Color = shade.call(0.17)
		var lit_far: Color = shade.call(0.08)
		var left_lit := hinge > 0
		draw_polygon(PackedVector2Array([tl, btl, bbl, bl]), PackedColorArray([lit_near if left_lit else wall, lit_far if left_lit else wall, lit_far if left_lit else wall, lit_near if left_lit else wall]))
		draw_polygon(PackedVector2Array([tr, btr, bbr, br]), PackedColorArray([lit_near if not left_lit else wall, lit_far if not left_lit else wall, lit_far if not left_lit else wall, lit_near if not left_lit else wall]))
		draw_rect(back, shade.call(0.075))
		# 地板與內牆交界一條淡亮線（地板往裡延伸），亮的那一側內牆和最裡面的牆交界也一條。
		draw_line(bbl, bbr, Color(shade.call(0.28), 0.7), 0.5)
		var lit_edge_x := back.position.x if left_lit else back.end.x
		draw_line(Vector2(lit_edge_x, back.position.y), Vector2(lit_edge_x, back.end.y), Color(shade.call(0.2), 0.6), 0.5)


## 推開的門板：有透視的梯形（受光），門軸那一側的邊不動，越開越暗（轉進門裡、背光）。
class _SwingLeaf:
	extends Node2D

	var owner_portal: Portal

	func _draw() -> void:
		if owner_portal == null or owner_portal._leaf == null:
			return
		var t := owner_portal._shown_open()
		if t <= 0.001:
			return
		var quad := owner_portal.swing_quad()
		var hinge: int = owner_portal._look.get("hinge", -1)
		var shade := lerpf(1.0, SWING_SHADE, t) if owner_portal._look.get("motion") != "out" else 0.86
		var c := Color(shade, shade, shade * 1.04)
		var source: Rect2 = owner_portal._look["leaf_region"]
		var whole := owner_portal._leaf.texture.get_size()
		var from := source.position / whole
		var to := source.end / whole
		var uvs := PackedVector2Array([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)])
		draw_polygon(quad, PackedColorArray([c, c, c, c]), uvs, owner_portal._leaf.texture)
		# 門板的厚度：自由邊一條暗線。
		var free_top := quad[1] if hinge < 0 else quad[0]
		var free_bottom := quad[2] if hinge < 0 else quad[3]
		draw_line(free_top, free_bottom, Color(0.05, 0.05, 0.07, 0.9), 0.8)
