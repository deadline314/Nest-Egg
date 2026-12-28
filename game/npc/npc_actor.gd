class_name NpcActor
extends Area2D
## 場景人物：站在關卡裡，玩家靠近會顯示提示，按互動鍵開始對話（遊戲暫停、用對話框演出），說完可以給補給、信用點或收集品。
## 人物不受傷，也不會被敵人當成目標：沒有受擊盒、不在 enemies 群組。原點在腳底。
## 談過幾次與已領的獎勵跟著檢查點存檔（WorldState）：回溯後人物與玩家的信用點、補給一起還原，所以不會多領。

## 互動距離（玩家與人物的水平距離）：提示出現的範圍與按互動鍵有效的範圍用同一個數字，看得到提示就一定能互動。
## 場景裡所有人物所在的群組（地圖氣泡找講者用）。
const GROUP := &"npc_actors"
const INTERACT_RANGE := 48.0
const PLAYER_HALF_WIDTH := 6.0
const REACH := Vector2(2.0 * (INTERACT_RANGE - PLAYER_HALF_WIDTH), 56)
const PROMPT_RADIUS := INTERACT_RANGE
## 沒有骨架外觀（記號、剪影）時的提示文字與泡泡位置；有骨架外觀時依實際頭頂高度排（_fit_to_figure）。
const PROMPT_OFFSET := Vector2(0, -78)
const BUBBLE_POS := Vector2(0, -48)
## 出現條件改變時淡入淡出的秒數。
const PRESENCE_FADE := 0.6
## 走進來的速度（像素／秒）：上了年紀的人慢慢走。
const ENTER_SPEED := 44.0
## 轉身時手上的東西跟著手多久（轉身本身約 0.4 秒，手再晚一點才停）。
const TURN_CARRY := 0.9
const HELD_SWAY := 0.05  ## 走路時手上的東西晃多少（弧度）
## 捧起來以前，東西擺在桌上的哪裡（從捧著的位置算）。
const ON_TABLE := Vector2(4.0, 2.4)
## 泡泡底邊離頭頂、提示文字底邊離泡泡頂的距離。
const BUBBLE_GAP := 4.0
const LABEL_GAP := 4.0
const BUBBLE_SIZE := Vector2(16, 10)
static var _bubble_shape := PackedVector2Array([
	Vector2(0, 2), Vector2(2, 0), Vector2(14, 0), Vector2(16, 2),
	Vector2(16, 7), Vector2(14, 9), Vector2(9, 9), Vector2(6, 11),
	Vector2(6, 9), Vector2(2, 9), Vector2(0, 7),
])
## 物件上的反光：四個尖角的小光點（單位大小，畫的時候才縮放），離底邊多高、多久亮一次、暗的時候與最亮的時候多大。
static var _glint_shape := PackedVector2Array([
	Vector2(0, -1), Vector2(0.14, -0.14), Vector2(1, 0), Vector2(0.14, 0.14),
	Vector2(0, 1), Vector2(-0.14, 0.14), Vector2(-1, 0), Vector2(-0.14, -0.14),
])
const GLINT_AT := Vector2(0.0, -17.0)
## 反光最多離互動點多遠：再遠就看不出是同一件事。
const GLINT_REACH := Vector2(26.0, 72.0)
const GLINT_SECONDS := 2.6
const GLINT_SIZE := Vector2(1.6, 4.5)
## 其他提示文字要避開的人物範圍的半寬（高度到對話泡泡頂為止）。
const FIGURE_HALF_WIDTH := 12.0
const BUBBLE_BOB := 1.5
const TALK_COOLDOWN := 0.5
## 人物對話時兩人之間至少要隔這麼遠（像素），否則兩個角色疊在一起看不出誰是誰；站太近時主角會退開一步。
const TALK_SPACING := 26.0
## 退開時要確認腳下還有地面：從新位置往下找地面的距離。
const TALK_FLOOR_PROBE := 6.0
const SILHOUETTE_SCALE := 0.6

var data: NpcData
## 反光畫在哪裡（相對互動點）；關卡依擺設給。
var mark_at := GLINT_AT
var cell := Vector2i.ZERO
## 這個人物已經談過幾次。
var talk_count := 0
## 已領過獎勵的對話（NpcData.talks 的位置）。
var claimed: Dictionary[int, bool] = {}

var _actor: CutsceneActor
## 專門畫的姿勢圖（NpcData.figure）；有它就沒有 _actor。
var _figure: StillFigure
var _prompt: WorldPrompt
var _bubble_pos := BUBBLE_POS
## 頭上的對話泡泡畫在自己的節點上：它是提示不是身體，不能跟著人在牆上投影（BG-141）。
var _bubble: Node2D
var _player_in_range := false
var _prompt_player: Player
var _talking := false
var _presentation_index := -1
var _durable_completed := false
var _cooldown := 0.0
var _time := 0.0
## 走近反應與聽到聲響的反應（NE-240）；只有有骨架的人物才有。
var awareness: NpcAwareness
var _looking := false
## 依 NpcData 的出現條件目前是否在地圖上。
var _present := true
## 演出要走到旁邊動手的人物與機關：站在另一層樓不能開始（走不過去）。
var _needs_same_floor := false
var _local_available := true
var _fade: Tween
## 正在走進來（NpcData.enter_from_x）：人物離站位還有多遠（像素）；0＝已經站定。
var _entering := 0.0
var _stroll_x := NAN
var _carrying := 0.0
var _stroll_speed := ENTER_SPEED
## 正在忙別的事（例如收帳那一圈）：站著也不能搭話。
var occupied := false:
	set(value):
		occupied = value
		if is_inside_tree() and not is_strolling():
			_set_reachable(_present and not occupied)
var _shadow: ContactShadow
## 提示目前是否換成「戰鬥中不能交談」（NE-432）；只用來在切換時改一次提示，互動本身每次都即時判斷。
var _combat_prompt_shown := false
## 「打完再來聊」還要在畫面上留幾秒：說完就收，按了互動鍵才再說一次，不在戰鬥中一直掛著（NE-706）。
var _combat_prompt_left := 0.0


func configure(p_data: NpcData, p_cell: Vector2i) -> void:
	data = p_data
	cell = p_cell


func _ready() -> void:
	if data == null:
		push_error("[NpcActor] 格 %s 的人物沒有指定 NpcData，已移除。" % [cell])
		queue_free()
		return
	_needs_same_floor = WorldPropAction.acts_beside(data.resource_path)
	for problem in data.validate():
		push_error("[NpcActor] 格 %s：%s" % [cell, problem])
	if data.talks.is_empty() and not data.bystander:
		queue_free()
		return
	position.x += data.offset_x
	collision_layer = 0
	collision_mask = Layers.PLAYER
	monitorable = false
	var shape := RectangleShape2D.new()
	shape.size = REACH
	var shape_node := CollisionShape2D.new()
	shape_node.shape = shape
	shape_node.position = Vector2(0, -REACH.y * 0.5)
	add_child(shape_node)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	if data.kind == NpcData.Kind.PERSON or not data.rig_id.is_empty():
		_build_visual()
		if _figure != null:
			_shadow = ContactShadow.attach(_figure, (_figure.front - _figure.back) * 0.5)
			_shadow.position.x = (_figure.front + _figure.back) * 0.5
		elif (data.kind == NpcData.Kind.PERSON or _actor != null) and not data.window.has_area():
			_shadow = ContactShadow.attach(self, FIGURE_HALF_WIDTH)
	_bubble = Node2D.new()
	_bubble.add_to_group(WallShadows.SKIPPED_GROUP)
	_bubble.draw.connect(_draw_bubble)
	add_child(_bubble)
	_prompt = WorldPrompt.new()
	_prompt.text = data.prompt_text(Story.language)
	_prompt.radius = PROMPT_RADIUS
	_prompt.offset = PROMPT_OFFSET
	_prompt.reach_check = _prompt_reach
	_prompt.interaction_owner = self
	add_child(_prompt)
	PromptLayout.add_obstacle(self, prompt_obstacle_rect)
	if not data.bystander:  # 補光是「這個人可以找」的記號；路人只吃場景的光
		# 物件的光是那個菱形記號發出來的：範圍小、跟著記號，牆上才不會多出一團沒有來源的青光（BG-140）。
		var person := data.kind == NpcData.Kind.PERSON
		var light := LightKit.create_point_light(Palette.NEON_YELLOW, 56.0, 0.35, false) if person else LightKit.create_point_light(Palette.CYAN, 26.0, 0.3, false)
		light.position = Vector2(0, -24 if person else -17)
		add_child(light)
	add_to_group(WorldState.GROUP)
	add_to_group(GROUP)
	Story.framing.register_target(self)
	if _figure != null:
		_place_cues(_figure.top)
	elif _actor != null and _actor.rig != null:
		_fit_to_figure()
	_local_available = not data.start_locked_locally
	_present = _local_available and data.should_spawn()
	_apply_presence(false)
	Story.scene_finished.connect(_on_story_scene_finished)
	if data.kind == NpcData.Kind.PERSON:
		Settings.display_changed.connect(_refresh_talk_cue)
	if data.spawn_requires_flag != &"" or data.spawn_unless_flag != &"" or data.hand_rests_flag != &"":
		GameState.flag_changed.connect(_on_flag_changed)


## 出現條件的旗標由世界事件直接寫入時（例如序章訓練站）當場換位，不等劇情播完。
func _on_flag_changed(flag: StringName, _value: Variant) -> void:
	if flag == data.hand_rests_flag:
		_take_up()
	if flag == data.spawn_requires_flag or flag == data.spawn_unless_flag:
		_refresh_presence()


## 劇情進度改變出現條件時淡入或淡出（例如阿梨收店）；不在地圖上時不能互動、不擋提示。
func _on_story_scene_finished(_scene: StringName) -> void:
	_refresh_presence()


func _refresh_presence() -> void:
	var present := _local_available and data.should_spawn()
	if present != _present:
		_present = present
		_apply_presence(true)


func set_local_available(available: bool) -> void:
	_local_available = available
	_refresh_presence()


func is_present() -> bool:
	return _present


func _apply_presence(animate: bool) -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	var walks := data.enter_from_x != 0.0 and _actor != null and _actor.rig != null
	if animate and is_inside_tree() and walks and _present:
		visible = true
		modulate.a = 1.0
		_start_entering()
		return
	_finish_entering()
	_set_reachable(_present and not occupied)
	if not animate or walks or not is_inside_tree():
		visible = _present
		modulate.a = 1.0
		return
	visible = true
	modulate.a = 0.0 if _present else 1.0
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 1.0 if _present else 0.0, PRESENCE_FADE)
	if not _present:
		_fade.tween_callback(hide)


func _set_reachable(reachable: bool) -> void:
	set_deferred(&"monitoring", reachable)
	if not reachable:
		_player_in_range = false
		Music.set_safe(self, false)
	if is_instance_valid(_prompt):
		_prompt.enabled = reachable


## 從 data.enter_from_x 走到站位：身體與影子一起移動，走路的腳步由骨架照實際位移算。
func _start_entering() -> void:
	_set_reachable(false)
	_entering = data.enter_from_x
	set_process(true)
	for rest in _rests():
		_actor.set_hand_target({"hand": rest.hand, "release": true, "time": 0.2})
	_actor.set_loop(&"")
	_actor.set_pose(&"walk")
	_actor.face(-1 if _entering > 0.0 else 1)
	_place_figure(_entering)
	queue_redraw()


func _step_entering(delta: float) -> void:
	_entering = move_toward(_entering, 0.0, ENTER_SPEED * delta)
	_place_figure(_entering)
	if _entering == 0.0:
		_finish_entering()
		_set_reachable(true)
		queue_redraw()


func _finish_entering() -> void:
	_entering = 0.0
	if _actor == null or _actor.position.x == 0.0 and _actor.pose != &"walk":
		return
	_place_figure(0.0)
	_actor.set_pose(data.current_pose(GameState.has_flag))
	_actor.set_loop(data.current_loop(GameState.has_flag), data.loop_scale)
	_actor.face(data.facing)
	_rest_hands()


func _place_figure(x: float) -> void:
	_actor.position.x = x
	if _shadow != null:
		_shadow.position.x = x


## 走到另一個位置再停下來（陪玩家走一段路的人）；走路時不能搭話。backwards：臉不轉過去，倒退著走。
func stroll_to(x: float, speed := ENTER_SPEED * 1.5, backwards := false) -> void:
	_stroll_speed = speed
	if _actor == null or _actor.rig == null or not _present or is_entering() or absf(x - global_position.x) < 2.0:
		return
	if is_nan(_stroll_x):
		_set_reachable(false)
		_actor.set_loop(&"")
		_actor.set_pose(&"walk")
	_stroll_x = x
	set_process(true)
	queue_redraw()
	if not backwards:
		_actor.face(1 if x > global_position.x else -1)


func _step_stroll(delta: float) -> void:
	if _actor.turning():
		return  # 先轉過來再邁步，不會倒著走
	var from := global_position.x
	global_position.x = move_toward(from, _stroll_x, _stroll_speed * delta)
	_actor.carried(Vector2(global_position.x - from, 0.0))
	_sway_held()
	if is_equal_approx(global_position.x, _stroll_x):
		halt()


## 走路時手上的傘、外套繞著握的地方晃，比腳步晚一點，不會像貼在手上（NE-530）。
func _sway_held() -> void:
	var walker := _actor.rig.animator as NpcAnimator
	if walker == null:
		return
	for rest in _rests():
		var held := _actor.get_node_or_null("Held_%s" % rest.hand) as Node2D
		if held != null:
			held.rotation = lerpf(held.rotation, HELD_SWAY * sin(2.0 * walker.step_phase() - 1.1), 0.2)


## 用走的最快多快；再快就變成小跑。
func walk_speed() -> float:
	return _actor.walk_speed() if _actor != null else INF


## 現在朝哪邊（-1 左、1 右）。
func looks() -> int:
	return _actor.facing if _actor != null else data.facing


## 走到一半站住。
func halt() -> void:
	if not is_strolling():
		return
	_stroll_x = NAN
	_finish_entering()
	_set_reachable(not occupied)
	queue_redraw()


## 轉身。
func turn(direction: int) -> void:
	if _actor != null and _actor.facing != direction:
		_actor.face(direction)


## 轉身，手上的東西一起換邊：撐著傘、捧著外套的人用這個，傘才不會留在背後。
func turn_holding(direction: int) -> void:
	turn(direction)
	_carrying = TURN_CARRY
	process_priority = 1   # 等身體這一格轉完，東西才擺上去；畫面跑得慢也不會離手
	set_process(true)


## 正在轉身：手會自己換到另一邊，傘和外套每一格跟著手掌，圖在身體翻面那一格左右翻過來。
func _carry_along(delta: float) -> void:
	_carrying -= delta
	for rest in _rests():
		var held := _actor.get_node_or_null("Held_%s" % rest.hand) as Node2D
		if held != null:
			held.position = _actor.to_local(palm(rest.hand))
			held.scale.x = rest.texture_scale * float(data.facing * (-_actor.facing if _actor.turning() else _actor.facing))


## 把一樣東西交到他手上（跟著身體的圖層與光）；位置由拿著它的玩法每一影格擺。
func give(item: Sprite2D, hand: StringName) -> void:
	if _actor == null or _actor.rig == null:
		return
	if item.get_parent() != null:
		item.get_parent().remove_child(item)
	_actor.add_child(item)
	item.z_index = _held_z(hand, _actor.rig.held_draw_z(hand) - 1)
	_actor.rig.bind_attachment(item)


## 手一直用這種握法合著（character.json 的 grip_shapes），手臂照樣跟著動作走；收手（reach 的 release）才張開。
func close_hand(hand: StringName, shape: StringName) -> void:
	if _actor == null or _actor.rig == null or not _actor.keep_closed(hand, shape):
		push_warning("[NpcActor] %s 的 %s 手沒有握法 %s，維持原本的手。" % [data.id, hand, shape])


## 捏著的東西夾在同一隻手的兩張圖中間；其他握法照 otherwise。
func _held_z(hand: StringName, otherwise: int) -> int:
	return _actor.rig.hand_draw_z(hand) + 1 if _actor.rig.hand_wraps(hand) else otherwise


## 把一直拿在手上的東西收起來（空出手接別的東西）。
func stow_held(hand: StringName) -> void:
	var bone := _actor.rig.bone(StringName("hand_%s" % hand)) if _actor != null and _actor.rig != null else null
	if bone != null and bone.has_node("Held_%s" % hand):
		(bone.get_node("Held_%s" % hand) as CanvasItem).hide()


## 掌心現在在哪裡（世界座標）；沒有骨架時是 INF。
func palm(hand: StringName) -> Vector2:
	return _actor.hand_contact_global(hand) if _actor != null else Vector2.INF


## 身前的一點現在在哪裡（世界座標）：從腰量 [前方, 下方]，跟著上身；沒有骨架時是 INF。
func chest_spot(offset: Vector2) -> Vector2:
	return (_actor.get_parent() as Node2D).to_global(_actor.chest_point(offset)) if _actor != null and _actor.rig != null else Vector2.INF


## 一個關節現在在哪裡（世界座標）；沒有這根骨頭時是腳下的位置。
func joint(bone_name: StringName) -> Vector2:
	var bone := _actor.rig.bone(bone_name) if _actor != null and _actor.rig != null else null
	return bone.global_position if bone != null else global_position


## 現在面向哪一邊。
func facing_now() -> int:
	return _actor.facing if _actor != null else data.facing


## 身上的一塊零件（換鞋子這種演出用）；沒有就回傳 null。
func contact_part(part_name: StringName) -> Sprite2D:
	return _actor.rig.contact_part(part_name) if _actor != null and _actor.rig != null else null


## 手邊的事（NE-588 芷姐幫忙送飯）：伸手扶住東西，或換一個循環、做一個手勢；都空白＝回到平常。
func reach(step: Dictionary) -> bool:
	return _actor != null and _actor.set_hand_target(step)


## 這隻手往 point 伸，最遠到哪裡（都從他腳下算）。
func within_reach(hand: StringName, point: Vector2, palm := 0.0) -> Vector2:
	return _actor.within_reach(hand, point, palm) if _actor != null else point


func act(gesture: StringName, loop: StringName = &"") -> void:
	if _actor == null:
		return
	_actor.set_loop(loop if loop != &"" or gesture != &"" else data.current_loop(GameState.has_flag), data.loop_scale)
	if gesture == &"":
		_actor.release_gesture()
	else:
		_actor.play_gesture(gesture, true)


## 演出中不做自己的小動作（搓手、揉脖子）：手要留給演出用。
func hold_still() -> void:
	if _actor != null:
		_actor.set_idle_actions(false, false)


## 放下手邊的事，自然站著（跟人走路的時候）。
func stand_easy() -> void:
	if _actor != null:
		_actor.set_loop(&"")
		_actor.release_gesture()


## 穿上或拿掉身上的一件東西（例如下班脫圍裙）；沒有這塊零件就不動。
func show_part(part_name: StringName, on: bool) -> void:
	if _actor != null and _actor.rig != null:
		_actor.rig.show_part(part_name, on)


## 把這個人的幾片零件單獨排到 other 前面（under：後面）；other 給 null 就放回去（CutsceneActor.set_parts_over）。
func set_parts_over(names: PackedStringArray, other: NpcActor, under := false) -> void:
	if _actor != null:
		_actor.set_parts_over(names, other._actor if other != null else null, under)


## 站著、走著都彎著背、低著頭（x 背、y 頭，弧度）。
func bow(amount: Vector2) -> void:
	if _actor != null:
		_actor.set_bow(amount)


## 扶著 other 走：步子一樣大，左右腳錯開。
func walk_in_step(other: NpcActor) -> void:
	if _actor != null:
		_actor.set_in_step(other._actor)


## 站著時兩隻腳各踩在哪裡（前腳、後腳的世界座標）；空的＝照姿勢資料站。
func plant_feet(marks := PackedVector2Array()) -> void:
	if _actor != null:
		_actor.set_foot_marks(marks)


func is_turning() -> bool:
	return _actor != null and _actor.turning()


func is_strolling() -> bool:
	return not is_nan(_stroll_x)


func is_entering() -> bool:
	return _entering != 0.0


## 等骨架擺好第一個姿勢後量頭頂高度，把泡泡與提示文字排在頭頂上方（站、蹲、靠牆各自對得上，不蓋到臉）。
func _fit_to_figure() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(_actor) or _actor.rig == null or not _actor.rig.has_bone(&"head"):
		return
	var skin := RigLibrary.character(data.rig_id)
	var head_def: Dictionary = (skin.get("textures", {}) as Dictionary).get("head", {})
	if head_def.is_empty():
		push_warning("[NpcActor] %s 的外觀沒有 head 貼圖，提示維持預設位置。" % data.id)
		return
	var above_pivot := RigLibrary.vec2(head_def.get("pivot")).y * float(skin.get("texture_scale", 0.25)) * float(skin.get("scale", 1.0))
	var head_top := -to_local(_actor.rig.bone(&"head").global_position).y + above_pivot
	if head_top > 0.0:
		_place_cues(head_top)


func _place_cues(head_top: float) -> void:
	_bubble_pos = Vector2(0.0, -(head_top + BUBBLE_GAP) - BUBBLE_SIZE.y * 0.2)
	var bubble_top := _bubble_pos.y - BUBBLE_SIZE.y * 0.8 - BUBBLE_BOB
	_prompt.offset = Vector2(0.0, bubble_top - LABEL_GAP - WorldPrompt.PADDING.y)
	_prompt.position = _prompt.offset
	_refresh_talk_cue()


## 人物（含頭上的對話泡泡）在世界座標的範圍：附近其他物件的提示文字會自動避開，不蓋住人物的臉。
func prompt_obstacle_rect() -> Rect2:
	var top := _bubble_pos.y - BUBBLE_SIZE.y * 0.8 - BUBBLE_BOB
	return Rect2(global_position + Vector2(-FIGURE_HALF_WIDTH, top), Vector2(FIGURE_HALF_WIDTH * 2.0, -top))


## 有骨架外觀就用骨架，沒有就用講者的頭像做剪影（兩者都沒有時只畫一個記號）。
func _build_visual() -> void:
	if not data.figure.is_empty():
		_figure = StillFigure.new()
		if _figure.setup(data.figure):
			_figure.scale.x = data.facing
			add_child(_figure)
			return
		_figure.free()
		_figure = null
	var wanted := data.current_rig(GameState.has_flag)
	var rig_id := wanted if ResourceLoader.exists(RigLibrary.CHARACTER_PATH % wanted) else ""
	if data.kind == NpcData.Kind.OBJECT and rig_id.is_empty():
		push_warning("[NpcActor] %s 格 %s 的調查外觀無法載入：%s" % [data.id, cell, wanted])
		return
	var portrait := str(Story.speaker(data.speaker).get("portrait", ""))
	_actor = CutsceneActor.new()
	_stand_place().add_child(_actor)
	if not _actor.setup(data.id, rig_id, portrait, 1.0 if not rig_id.is_empty() else SILHOUETTE_SCALE, ""):
		_actor.queue_free()
		_actor = null
		return
	# This actor lives on the level canvas, unlike independent cutscene actors.
	_actor.stand_in_level()
	if _actor.rig != null:
		_actor.rig.use_level_lighting = true
		_actor.rig.light_gain = data.light_gain
	_actor.set_pose(data.current_pose(GameState.has_flag))
	_actor.set_loop(data.current_loop(GameState.has_flag), data.loop_scale)
	_actor.face(data.facing)
	if data.expression != &"" and not _actor.set_expression(data.expression):
		push_warning("[NpcActor] %s 的外觀 %s 沒有表情 %s，維持平常的臉。" % [data.id, data.rig_id, data.expression])
	_rest_hands()
	_actor.warm_up(data.start_phase)
	if data.kind == NpcData.Kind.PERSON and not rig_id.is_empty():
		awareness = NpcAwareness.new(_actor, data)
		EventBus.world_noise.connect(_on_world_noise)


## 人站在哪個節點底下：窗口後面的人只露出窗洞裡的部分。
func _stand_place() -> Node:
	if not data.window.has_area():
		return self
	var opening := Control.new()
	opening.position = data.window.position
	opening.size = data.window.size
	opening.clip_contents = true
	opening.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(opening)
	var room := Node2D.new()
	room.position = -data.window.position - Vector2(0.0, data.window_rise)
	opening.add_child(room)
	return room


## 現在手上該有什麼（還沒拿到就是空的）。
func _rests() -> Array[NpcHandRest]:
	return data.current_rests(GameState.has_flag)


## 在玩家眼前拿到東西：東西先擺在面前的桌上，轉回自己的方向、伸手捧起來。
func _take_up() -> void:
	if _actor == null or _actor.rig == null or _entering != 0.0 or is_strolling() or _rests().is_empty():
		return
	_actor.face(data.facing)  # 剛才可能正轉頭跟主角說話；手的位置不跟著面向翻
	_actor.set_loop(data.current_loop(GameState.has_flag), data.loop_scale)
	_rest_hands(0.0, 0.45)
	var lift := create_tween()
	lift.tween_interval(0.9)
	lift.tween_method(_rest_hands, 0.0, 1.0, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 把手放到資料指定的位置，手上的東西掛在同一點、畫在手的正後面（NpcHandRest）。lifted 是從桌上捧起來多少。
func _rest_hands(lifted := 1.0, time := 0.0) -> void:
	if _rests().is_empty() or _actor.rig == null:
		return
	_actor.set_idle_actions(false, true)  # 手有事的人不做撥頭髮、揉脖子這類小動作
	for rest in _rests():
		if rest.follows_hand:
			_put_in_hand(rest)
			continue
		var at := rest.at + ON_TABLE * (1.0 - lifted)
		var step := rest.reach_step()
		step["to"] = [at.x, at.y]
		step["time"] = time
		if not _actor.set_hand_target(step):
			push_error("[NpcActor] %s 格 %s 的 %s 手放不到 %s，改用原本的站姿。" % [data.id, cell, rest.hand, rest.at])
			continue
		if rest.texture == null:
			continue
		if _actor.has_node("Held_%s" % rest.hand):
			(_actor.get_node("Held_%s" % rest.hand) as Node2D).position = at
			continue
		var held := _held_sprite(rest)
		held.position = at
		held.z_index = _held_z(rest.hand, _actor.rig.hand_draw_z(rest.hand) - 1)
		_actor.add_child(held)
		_actor.rig.bind_attachment(held)


## 東西掛在手的骨頭上：手怎麼動、人往哪邊轉都跟著。
func _put_in_hand(rest: NpcHandRest) -> void:
	var bone_name := StringName("hand_%s" % rest.hand)
	var bone := _actor.rig.bone(bone_name)
	if bone == null:
		push_error("[NpcActor] %s 格 %s 的骨架沒有 %s，%s 不顯示。" % [data.id, cell, bone_name, rest.texture.resource_path])
		return
	if bone.has_node("Held_%s" % rest.hand):
		return
	var held := _held_sprite(rest)
	if rest.shape != &"":
		close_hand(rest.hand, rest.shape)
	held.position = _actor.rig.closed_grip_offset(rest.hand) if rest.shape != &"" else _actor.rig.hand_grip_offset(bone_name)
	held.rotation = rest.angle
	held.z_index = _held_z(rest.hand, _actor.rig.hand_draw_z(rest.hand) - 1)
	bone.add_child(held)
	_actor.rig.bind_attachment(held)


func _held_sprite(rest: NpcHandRest) -> Sprite2D:
	var held := Sprite2D.new()
	held.name = "Held_%s" % rest.hand
	held.texture = rest.texture
	held.region_enabled = rest.region.has_area()
	held.region_rect = rest.region
	held.centered = false
	held.offset = -rest.grip
	held.scale = Vector2.ONE * rest.texture_scale
	held.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	return held


## 路人現在沒有話可說：不顯示提示與泡泡，也不轉身。
func is_silent() -> bool:
	return data.bystander and current_talk_index() < 0


## 走路跟著畫面更新：腳步是照兩次更新之間的位移算的，跟著物理更新會有一格沒動，那一格就站直了。
func _process(delta: float) -> void:
	if _carrying > 0.0 and _actor != null and _actor.rig != null:
		_carry_along(delta)
		if _carrying <= 0.0:
			process_priority = 0
	if _entering != 0.0:
		_step_entering(delta)
	elif is_strolling():
		_step_stroll(delta)
	elif _carrying <= 0.0:
		set_process(false)


## 新的區域畫面還沒淡入：手上在做的事先做到一半，不要揭開後手才抬起來。
func arrive() -> void:
	if _actor != null and _actor.rig != null and not _actor.rig.out_of_view(CutsceneActor.UNSEEN_MARGIN):
		_actor.warm_up(1.0)


## 正在演路上的小戲（StreetAct）：面向和手都聽小戲的，不轉頭看主角、不自己回去做事。
var acting := false


func _physics_process(delta: float) -> void:
	_time += delta
	_cooldown = maxf(0.0, _cooldown - delta)
	_combat_prompt_left -= delta
	_refresh_combat_prompt()
	if _entering != 0.0 or is_strolling():
		return
	if _actor != null and data.kind == NpcData.Kind.PERSON:
		_actor.set_listening(_player_in_range and not _talking and not is_silent() and (awareness == null or not awareness.is_cowering()))
	if awareness != null and not acting:
		var player := get_tree().get_first_node_in_group(&"player") as Node2D
		if awareness.step(delta, global_position, player.global_position if player != null else Vector2.INF, _talking):
			awareness.react(_reaction_context())
		var look := awareness.look_direction()
		if data.pause_work_near_player:
			var working := not _player_in_range and not _talking and look == 0 and not awareness.is_cowering()
			_actor.set_loop(data.current_loop(GameState.has_flag) if working else &"", data.loop_scale)
			if working and _actor.facing != data.facing:
				_actor.face(data.facing)
		if data.bystander:
			pass  # 排隊的人聽到聲響只縮一下，不離開自己的方向
		elif look != 0 and not _talking:
			_actor.face(look)
		elif _looking and not _player_in_range:
			_actor.face(data.facing)  # 看完聲音來源，轉回原本的方向
		_looking = look != 0
	if _player_in_range and not acting and not is_silent() and (awareness == null or awareness.look_direction() == 0 or _talking):
		_face_player()
	if _player_in_range:
		if _cooldown <= 0.0 and not _talking and not get_tree().paused and Input.is_action_just_pressed(&"interact") \
				and Story.framing.is_interaction_target(self):
			_talk()
		elif _speaks_first():
			_talk()
		elif _combat_prompt_shown and not get_tree().paused and Input.is_action_just_pressed(&"interact") and _can_explain():
			_refuse()
	var marks := _marks_visible()
	if marks != _marks_shown or (marks and (_shows_object_marker() or (_shows_first_talk_cue() and not Settings.get_reduce_ui_motion()))):
		_marks_shown = marks
		queue_redraw()


## 挑走近反應用的讀取函式（與挑對話同一套條件來源）。
func _reaction_context() -> Dictionary:
	return {"talks": talk_count, "seen": Story.was_seen, "deaths": GameState.deaths, "flag": GameState.has_flag, "item": StoryItems.owns}


func _on_world_noise(world_position: Vector2, loudness: float) -> void:
	if awareness != null and is_inside_tree():
		awareness.hear(global_position, world_position, loudness, _talking)


func _face_player() -> void:
	if _actor == null or data.kind != NpcData.Kind.PERSON or data.hands_are_fixed(GameState.has_flag):
		return  # 手扶著扶手、撐著傘的人不轉身：手的位置不跟著翻，轉過去手臂會反折到背後（NE-570）
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if player != null and absf(player.global_position.x - global_position.x) > 4.0:
		_actor.face(1 if player.global_position.x > global_position.x else -1)


## 現在要說的是哪一段（沒有可用的回傳 -1）。
func current_talk_index() -> int:
	return data.pick_talk(talk_count, Story.was_seen, GameState.deaths, GameState.has_flag, StoryItems.owns)


func preview_available() -> bool:
	if data == null or data.kind != NpcData.Kind.PERSON or not _present or _talking or _cooldown > 0.0:
		return false
	var index := current_talk_index()
	return index >= 0 and Story.has_scene(data.talks[index].scene) and Story.scene_mode(data.talks[index].scene) == Story.MODE_DIALOGUE


func _prompt_available() -> bool:
	return _present and _player_in_range and not _talking and not is_silent() and is_instance_valid(_prompt_player) and not _prompt_player.is_dead() \
			and _prompt_player.state != Player.State.MOUNTED and not _prompt_player.is_on_phone() and not _prompt_player.pushing_cart \
			and (not _needs_same_floor or absf(_prompt_player.global_position.y - global_position.y) <= WorldPropAction.ROUTE_STEP + 1.0)


## 玩家主動按互動鍵能不能開始對話。戰鬥中不行，而且不佔用互動鍵：旁邊的拾取物與門照常可用。
## 劇情強制開始的對話（_talk、resume_presentation）不經過這裡，不受戰鬥影響。
func interaction_available() -> bool:
	return _prompt_available() and _cooldown <= 0.0 and current_talk_index() >= 0 and not in_combat_nearby()


## 附近有已經發現主角的敵人（NE-432）：沿用背景音樂切戰鬥曲與靠近人物時畫面收邊用的同一個判斷。
## 主角不在交談範圍內時不查，免得每個人物每格都掃一次敵人。
func in_combat_nearby() -> bool:
	return _player_in_range and Music.engaged_enemies() > 0


## 提示的顯示條件：平常就是能不能交談；戰鬥中換成說明，但旁邊有拾取物或門佔用互動鍵時讓給它們；打頭目時不出字。
func _prompt_reach() -> bool:
	if not _prompt_available():
		return false
	return not _combat_prompt_shown or _combat_prompt_left > 0.0 and _can_explain()


func _can_explain() -> bool:
	return _prompt_available() and not HudRules.boss_fight and Story.framing.interaction_prompt_target() == null


## 戰鬥中按了互動鍵：一聲短的拒絕音，說明輕晃一下，讓玩家不用讀字也知道「現在不行」。
func _refuse() -> void:
	UiCue.fire(&"ui_denied")
	_combat_prompt_left = HudRules.timing("board_taught_seconds")
	_prompt.reject()


func _refresh_combat_prompt() -> void:
	var blocked := not _talking and in_combat_nearby()
	if blocked == _combat_prompt_shown or not is_instance_valid(_prompt):
		return
	_combat_prompt_shown = blocked
	_combat_prompt_left = HudRules.timing("board_taught_seconds")
	_prompt.text = data.combat_prompt_text(Story.language) if blocked else data.prompt_text(Story.language)
	# 說明不是邀請：不綁互動對象，才不會因為「這個人物不能互動」而被收起來。
	_prompt.interaction_owner = null if blocked else self


## 這一段要不要等她按鍵：她站在地上走近、旁邊沒有人在打的時候，對方先開口。
func _speaks_first() -> bool:
	var index := current_talk_index()
	return index >= 0 and data.talks[index].speaks_first and not get_tree().paused and not Story.is_cinematic_active() \
			and interaction_available() and _prompt_player.is_on_floor()


## 開始對話：說完記下次數並發放獎勵。可用於測試直接呼叫。
func _talk() -> bool:
	if _talking or not _local_available:
		return false
	var index := current_talk_index()
	if index < 0:
		return false
	var talk := data.talks[index]
	if talk.resume_scene != &"" and Story.cancels_on_skip(talk.resume_scene) and Story.scene_available(talk.resume_scene) \
			and can_resume_presentation(talk.resume_scene, index):
		return await _present_talk(index, talk.resume_scene, false)
	var flag := data.keep_talking_flag
	var waiting := flag != &"" and not GameState.has_flag(flag)
	var completed := await _present_talk(index, talk.scene, talk.once)
	if completed and waiting and GameState.has_flag(flag) and is_inside_tree():
		_talk.call_deferred()   # 這一刻結果還在存，馬上開口會被擋掉；同一格的最後再接，畫面不會跳回店裡
	return completed


func _present_talk(index: int, scene: StringName, once: bool) -> bool:
	if _talking:
		return false
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if player == null or player.is_dead() or player.state == Player.State.MOUNTED or player.is_on_phone():
		return false
	Story.framing.interaction_started(self)
	var camera: LevelCamera = null
	if data.kind == NpcData.Kind.PERSON:
		_space_player(player)
		camera = _frame_talk(player)
	_talking = true
	queue_redraw()  # The world is about to pause for the dialogue.
	_presentation_index = index
	_durable_completed = false
	_prompt.hide()  # gameplay暫停後WorldPrompt不會再淡出，先同步隱藏避免重複互動提示。
	if _actor != null:
		_actor.set_talking(true)
	var completed := await Story.play_and_wait(scene, once,
		{"framing_source": "person" if data.kind == NpcData.Kind.PERSON else "object", "source_id": state_key(), "talk_index": index})
	var settled := _durable_completed
	_durable_completed = false
	_presentation_index = -1
	_talking = false
	if is_instance_valid(camera):
		camera.release_presentation_focus(self)
	queue_redraw()
	if is_instance_valid(_prompt):
		_prompt.show()
	if _actor != null and is_instance_valid(_actor):
		_actor.set_talking(false)
		refresh_pose()
	if not is_inside_tree() or not completed:
		return false
	if settled:
		return true
	talk_count += 1
	_cooldown = TALK_COOLDOWN
	if is_instance_valid(player):
		_give_reward(index, player)
	return true


## Main may include only a reward-free, currently owned presentation in its
## durable result. Preparation is pure; the waiter must never settle it twice.
func prepare_story_completion(index: int) -> Dictionary:
	if not _talking or _durable_completed or index != _presentation_index or data == null or index < 0 or index >= data.talks.size() or data.talks[index].has_reward():
		return {}
	var before: Dictionary = capture_state()
	var after := before.duplicate(true)
	after["talks"] = talk_count + 1
	return {"before": before, "after": after}


## Validated by the Main owner immediately before its callback-free install.
func install_story_completion(prepared: Dictionary) -> void:
	talk_count = prepared["after"]["talks"]
	queue_redraw()
	_cooldown = TALK_COOLDOWN
	_durable_completed = true


## 主角站得太近（兩個角色疊在一起）時往自己那一側退到 TALK_SPACING；背後是牆或沒有地面就留在原地。
func _space_player(player: Player) -> void:
	var dx := player.global_position.x - global_position.x
	if absf(dx) >= TALK_SPACING or not player.is_on_floor():
		return
	var side := 1.0 if dx >= 0.0 else -1.0
	var shift := Vector2(side * TALK_SPACING - dx, 0.0)
	if player.test_move(player.global_transform, shift):
		return
	var landing := player.global_transform.translated(shift)
	if not player.test_move(landing, Vector2(0.0, TALK_FLOOR_PROBE)):
		return
	player.global_position += shift
	player.velocity.x = 0.0
	_face_player()


## 交談時主角轉身面向對方、鏡頭對準兩人中間：平常朝向與前瞻都跟著準星，準星在另一側就會背對著人講話、把對方推出畫面。
func _frame_talk(player: Player) -> LevelCamera:
	var dx := global_position.x - player.global_position.x
	if absf(dx) > 1.0:
		player.facing = 1 if dx > 0.0 else -1
	var camera := get_viewport().get_camera_2d() as LevelCamera
	if camera == null or not camera.acquire_presentation_focus(self, camera.dialogue_point(player.global_position.x + dx * 0.5, player.global_position.y)):
		return null
	return camera


## 續玩必須經真正人物的結算路徑；來源與目前可用場景不符時不猜測或發獎勵。
func can_resume_presentation(scene: StringName, index := -1) -> bool:
	if data.start_locked_locally and not _local_available:
		return false
	if index < 0:
		index = current_talk_index()
	return not _talking and index >= 0 and index < data.talks.size() and Story.is_npc_presentation(data, index, scene)


func resume_presentation(scene: StringName, index := -1) -> bool:
	if index < 0:
		index = current_talk_index()
	if not can_resume_presentation(scene, index):
		return false
	return await _present_talk(index, scene, false)


## 發放這一段對話的獎勵（每一段只領一次）。補給帶滿時整份先保留，下次再說話時補領。
func _give_reward(index: int, player: Player) -> void:
	var talk := data.talks[index]
	if claimed.has(index) or not talk.has_reward():
		return
	if talk.consumable != null and player.consumables.is_full(talk.consumable):
		EventBus.toast_requested.emit(StoryLocale.optional_text({"ja": "%sはもう持てない（最大%s）。使ってから、また来て。", "en": "You can't carry another %s (max %s). Use some and come back."},
				Story.language, "%s已經帶滿 %s了，先用掉再回來拿。") % [talk.consumable.display_name_for(Story.language), talk.consumable.limit_text(Story.language)])
		return
	claimed[index] = true
	var parts := PackedStringArray()
	if talk.credits > 0:
		parts.append(NoticeText.of(&"credits_up") % Progression.add_credits(talk.credits))
	if talk.consumable != null and player.consumables.add(talk.consumable):
		parts.append(talk.consumable.display_name_for(Story.language))
	if talk.story_item != null and StoryItems.acquire(talk.story_item.id, false):
		parts.append(StoryItems.acquire_message(talk.story_item))
	var text := talk.reward_text_for(Story.language) if not talk.reward_text.is_empty() else ("，" if Story.language == "zh" else "、" if Story.language == "ja" else ", ").join(parts)
	if not text.is_empty():
		EventBus.toast_requested.emit(text)
		Sfx.play(&"pickup", -6.0)


func _on_body_entered(body: Node2D) -> void:
	if Pickup.resolve_player(body) != null:
		_prompt_player = Pickup.resolve_player(body)
		_player_in_range = true
		if data.kind != NpcData.Kind.OBJECT and not data.bystander:
			Music.set_safe(self, true)  # 場景人物旁是安全區，背景音樂放輕


func _on_body_exited(body: Node2D) -> void:
	if Pickup.resolve_player(body) != null:
		_player_in_range = false
		Music.set_safe(self, false)


func _shows_first_talk_cue() -> bool:
	return data.kind == NpcData.Kind.PERSON and talk_count == 0 and not _talking and not is_silent()


func _refresh_talk_cue() -> void:
	if _shows_first_talk_cue():
		queue_redraw()


## 頭上的記號（畫面普查用）：可交談的泡泡、可調查的菱形；沒有時是空字串。
func census_mark() -> String:
	if not _marks_visible():
		return ""
	if data.kind == NpcData.Kind.OBJECT:
		return "inspect_mark" if _shows_object_marker() else ""
	return "talk_cue" if _shows_first_talk_cue() else ""


var _marks_shown := true


## 頭上的記號只在主角走近時畫、戰鬥中不畫（精簡模式，NE-510）：遠處的泡泡與菱形只是雜訊，走近才需要知道能互動。
## 人正在走或在忙別的事（不能搭話）、主角推著車騰不出手、或地圖上的字幕還在說話時也不畫。
func _marks_visible() -> bool:
	if _entering != 0.0 or occupied or is_strolling() or Story.framing.scope_count() > 0 or (data.kind == NpcData.Kind.PERSON and Story.bubbles_showing()):
		return false
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if player is Player and (player as Player).pushing_cart:
		return false
	var radius := float(HudRules.value("world_marks_radius"))
	if radius <= 0.0:
		return true
	if HudRules.in_combat():
		return false
	return player != null and player.global_position.distance_squared_to(global_position) <= radius * radius


func _shows_object_marker() -> bool:
	return data.kind == NpcData.Kind.OBJECT and _figure == null and (_actor == null or _actor.rig == null or data.window.has_area())


func _draw() -> void:
	var marks := _marks_visible()
	if data.kind == NpcData.Kind.OBJECT:
		if marks and not _talking and _shows_object_marker():
			_draw_object_marker()
		return
	# 還沒說過話：頭上有個對話泡泡。沒有任何外觀時畫一個站著的記號。
	if _actor == null:
		draw_rect(Rect2(-6, -34, 12, 34), Color(Palette.UI_PANEL, 0.9))
		draw_rect(Rect2(-6, -34, 12, 34), Palette.CYAN_DIM, false, 1.0)
	if _bubble != null:  # 沒有對話的人物在 _ready 就移除了
		_bubble.queue_redraw()


func _draw_bubble() -> void:
	if data.kind == NpcData.Kind.OBJECT or not _marks_visible() or not _shows_first_talk_cue():
		return
	var bob := 0.0 if Settings.get_reduce_ui_motion() else sin(_time * 3.0) * BUBBLE_BOB
	_bubble.draw_set_transform(_bubble_pos + Vector2(-BUBBLE_SIZE.x * 0.5, -BUBBLE_SIZE.y * 0.8 + bob))
	_bubble.draw_colored_polygon(_bubble_shape, UiStyle.color(&"panel"))
	_bubble.draw_polyline(_bubble_shape, UiStyle.color(&"line"), 0.65)
	_bubble.draw_line(_bubble_shape[-1], _bubble_shape[0], UiStyle.color(&"line"), 0.65)
	for i in 3:
		_bubble.draw_circle(Vector2(4.0 + i * 4.0, 4.5), 0.78, UiStyle.color(&"accent"))


func _draw_object_marker() -> void:
	draw_marker(self, _time, mark_at)


## 互動點說的是哪一件擺設：同一欄裡最小的那一件（桌上的箱子優先於桌子），反光落在它的正中間；沒有擺設就用預設高度。
static func mark_point(feet: Vector2, props: Array[Rect2]) -> Vector2:
	var best := Rect2()
	for rect in props:
		var middle := feet.y - rect.get_center().y
		if feet.x < rect.position.x or feet.x > rect.end.x or middle < 0.0 or middle > GLINT_REACH.y:
			continue
		if not best.has_area() or rect.get_area() < best.get_area():
			best = rect
	if not best.has_area():
		return GLINT_AT
	var offset := best.get_center() - feet
	return Vector2(clampf(offset.x, -GLINT_REACH.x, GLINT_REACH.x), offset.y)


## 可以調查或使用的東西：東西上面一小點反光，隔幾秒亮一下（櫃台也用同一個）。亮青色菱形留給敵人的終結技（NE-622）。
static func draw_marker(canvas: CanvasItem, time: float, center := GLINT_AT) -> void:
	var beat := 0.5 if Settings.get_reduce_flashes() else pow(0.5 + 0.5 * sin(time * TAU / GLINT_SECONDS), 4.0)
	var color := UiStyle.color(&"accent").lerp(Color.WHITE, 0.6)
	var size := lerpf(GLINT_SIZE.x, GLINT_SIZE.y, beat)
	canvas.draw_texture_rect(LightKit.soft_texture(), Rect2(center - Vector2.ONE * size * 1.8, Vector2.ONE * size * 3.6), false, Color(color, 0.12 + 0.28 * beat))
	canvas.draw_set_transform(center, 0.0, Vector2.ONE * size)
	canvas.draw_colored_polygon(_glint_shape, Color(color, 0.55 + 0.45 * beat))
	canvas.draw_set_transform(Vector2.ZERO)


# ---------------------------------------------------------------------------
# 檢查點存檔（WorldState）
# ---------------------------------------------------------------------------

func state_key() -> String:
	return "npc:%s@%d,%d" % [data.id, cell.x, cell.y]


func capture_state() -> Variant:
	var claimed_list: Array = []
	for index in claimed:
		claimed_list.append(index)
	return {"talks": talk_count, "claimed": claimed_list, "reacted": awareness.capture() if awareness != null else []}


func restore_state(state: Variant) -> void:
	claimed.clear()
	talk_count = 0
	queue_redraw()
	if typeof(state) != TYPE_DICTIONARY:
		return
	talk_count = maxi(0, int((state as Dictionary).get("talks", 0)))
	if awareness != null:
		awareness.restore((state as Dictionary).get("reacted", []))
	var raw: Variant = (state as Dictionary).get("claimed", [])
	if typeof(raw) == TYPE_ARRAY:
		for index: Variant in raw:
			claimed[int(index)] = true


## 依旗標回到該有的姿勢（演出取消時回到原本的站姿；結果保存後換成新的姿勢）。
func refresh_pose() -> void:
	if _actor != null and is_instance_valid(_actor) and data != null:
		var wanted := data.current_pose(GameState.has_flag)
		if _actor.pose != wanted:
			_actor.set_pose(wanted)


## 演出中暫時換姿勢（地圖動作「扶人坐下」用）；不寫旗標，演出結束後由 refresh_pose 依旗標決定。
func present_pose(pose: StringName) -> bool:
	if _actor == null or not is_instance_valid(_actor) or _actor.rig == null:
		return false
	_actor.set_pose(pose)
	return true


## 演出中換一張固定的臉（外觀 eye_states.expressions 裡的名稱）；沒有這張臉就維持原樣並回傳 false。
func present_expression(expression: StringName) -> bool:
	return _actor != null and is_instance_valid(_actor) and _actor.set_expression(expression)


## 骨架某根骨頭在世界的位置（沒有骨架或沒有這根骨頭時回傳 INF）。
func bone_global(bone_name: StringName) -> Vector2:
	if _actor == null or not is_instance_valid(_actor) or _actor.rig == null or not _actor.rig.has_bone(bone_name):
		return Vector2.INF
	return _actor.rig.bone(bone_name).global_position

