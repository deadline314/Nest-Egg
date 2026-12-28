class_name CutsceneActor
extends Node2D
## 過場裡的角色。有骨架外觀（art/characters/<kind>/）就用骨架（與遊戲內同一套動畫）；
## 沒有骨架的角色用頭像做剪影，輕微呼吸起伏。座標是舞台座標，原點在腳底。

## 舞台陰影：腳印半寬（演員縮放前的像素）、倒地時放寬的倍率、腳底可以比地面線低多少仍算著地。
const STAGE_SHADOW_HALF_WIDTH := 11.0
const STAGE_SHADOW_LYING := 2.4
const STAGE_SHADOW_SINK := 4.0
## 腳底那片的深淺：舞台的地板比關卡亮，用關卡的深度會變成一塊黑。
const STAGE_FOOT_ALPHA := 0.6
## 舞台上身體的淡影、往背光側那一道的深淺與長度（相對於關卡的）：每一場都用同一組，站著的人不會一個淡、一個黑成一團。
const STAGE_BODY_ALPHA := 0.4
const STAGE_LEAN_ALPHA := 0.45
const STAGE_LEAN_LENGTH := 0.5
## 影子從鞋底往後、往前各散開多少（演員自己的像素）；舞台的地板比這還窄時照舞台的（stage_floor）。
const STAGE_SHADOW_REACH := Vector2(3.0, 3.5)
## 身體貼著地面的姿勢：影子是整個身體一片，不分兩隻腳。
const LYING_POSES: Array[StringName] = [&"dead", &"lie", &"lie_pillow", &"lie_hurt", &"carried"]
const POSES: PackedStringArray = ["idle", "walk", "run", "crouch", "aim_up", "block", "dead", "jump", "sit", "lean", "squat", "stoop", "read", "wave", "listen", "rest", "kneel", "low_kneel", "kneel_both", "lie", "lie_pillow", "lie_hurt", "slump", "carried", "half_squat"]
const BREATH_PERIOD := 3.2
const ENTER_SETTLE := 1.0  ## 登場前先走這麼久，姿勢、裙襬與頭髮都擺定
const MAX_PHASE := 10.0
const WARM_UP_STEP := 0.1

## 過場演員與 NPC 走路的腳步（BG-132）：比玩家小，跟著腳下的地面。
const FOOTSTEP_DB := -6.0
const CLOSE_ARMS := 1.7  ## 兩人的站位相距幾條手臂以內算貼近（含對方半個身體）

var _slipped := {}  ## 正在穿脫的零件：零件 -> [位置, 角度, 圖層]
var actor_id: StringName = &""
## 劇本裡講話的人（章節 speakers 的 id）：說這個人的台詞時，這個演員會點頭比手勢。沒有指定就用 actor_id。
var speaker_id: StringName = &""
var _pose_revision := 0
var pose: StringName = &"idle":
	set(value):
		pose = value
		_pose_revision += 1
## 舞台上這個演員用的圖層組（見 WorldLayers.stage_actor_z）。
var layer_slot := 0
## 地面線（舞台座標的腳底 y；NAN＝沒有登記）：從坐姿站起來時，腳要落回這條線（坐在桌上、箱子上的演員不會站起來浮在半空）。
var ground_y := NAN
## 站在關卡裡（不是過場舞台）的演員：腳要踩到那一關的斜坡（BG-164）。
var on_level := false
## 舞台上可以站的那一面的後緣與前緣（舞台 y，StageLibrary 交進來）；影子不畫到外面。沒有登記就不限制。
var stage_floor := Vector2(-INF, INF)
## 站起來落回地面的速度（舞台像素／秒）與是否正在落下。骨架在做「起身」切換時，落下跟著起身的進度走（NE-250：
## 上身前傾、腳收回、骨盆升起的同時身體落到地面，而不是先瞬間掉到地上再慢慢站起來）；沒有切換（例如直接走開）時用固定速度。
const SETTLE_SPEED := 160.0
var _settling := false
var _settle_from := 0.0
var _settle_synced := false
var _settle_wait := 0
var facing := 1
var rig: CharacterRig
## 舞台自己的燈（影子往背光側拖）；由舞台在演員進場時交進來。
var stage_lights: Array[PointLight2D] = []
var _shadow_feet := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
var _drawn_lean := Vector2.ZERO
var _drawn_feet := Vector2.ZERO
var _input := RigInput.new()
var _portrait: Sprite2D
var _t := 0.0
var _last_position := Vector2.ZERO
var _position_known := false
var _listen_flag := false
var _shadow_pose: StringName = &""
var _reaches: Array[CutsceneReach] = [CutsceneReach.new(&"front"), CutsceneReach.new(&"back")]
var _kept_closed: Array[StringName] = []  ## 照動作擺也一直合著的手（keep_closed）
var reach_speed := 1.0
## A move temporarily owns body/reach updates on its configured Tween clock.
var _stage_move_token := 0
var _stage_move_reset_token := 0
var _stage_move_active := false
var _stage_move_physics := false
var _stage_move_render_credit := 0.0
var _stage_move_passive_pose := -1


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_input.on_floor = true


## kind 是骨架外觀 id；找不到時用 portrait（圖片路徑）做剪影，兩者都沒有回傳 false。
func setup(id: StringName, kind: String, portrait_path: String, unit_scale: float, weapon: String) -> bool:
	_reset_stage_move_clock()
	actor_id = id
	scale = Vector2.ONE * unit_scale
	if kind != "" and not RigLibrary.character(kind).is_empty():
		rig = CharacterRig.new()
		rig.use_level_lighting = false
		add_child(rig)
		if rig.setup(kind, "npc"):
			# 過場放大後發光層收斂（縮放 1 不變，1.9 約 0.83，3.4 約 0.62）；鞋底的光保留，不比臉亮。
			rig.stage_glow_scale = clampf(1.15 / sqrt(maxf(unit_scale, 0.01)), 0.5, 1.0)
			rig.set_weapon(weapon)
			rig.footstep_db = FOOTSTEP_DB
			_input.two_handed = weapon != ""
			return true
		rig.queue_free()
		rig = null
	var tex := RigLibrary.optional_texture(portrait_path)
	if tex == null:
		return false
	_portrait = Sprite2D.new()
	_portrait.texture = tex
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait.centered = true
	var height := 64.0
	_portrait.scale = Vector2.ONE * (height / maxf(1.0, float(tex.get_height())))
	_portrait.position = Vector2(0, -height * 0.5)
	add_child(_portrait)
	return true


## 文字框要避開的身高（舞台座標，含縮放與姿勢，NE-492）：和靜態檢查（CutsceneChecker.settled_states）同一個算法；頭像剪影回傳 0（不檢查）。
func reading_height() -> float:
	if rig == null:
		return 0.0
	return RigLibrary.standing_height(rig.skin_id) * absf(scale.y) * float(CutsceneChecker.POSE_HEIGHT.get(String(pose), 1.0))


## 外套穿著還是脫下來了（actor 步驟的 jacket_off_flag：那個旗標成立就不穿，和關卡裡的她一致）。
func wear_jacket(worn: bool) -> void:
	for part: CanvasItem in _slipped:
		var home: Array = _slipped[part]
		part.set(&"position", home[0])
		part.set(&"rotation", home[1])
		part.z_index = home[2]
	_slipped.clear()
	if rig != null:
		rig.wear_outer_layer(worn)


## 衣服正在脫或正在穿（NE-709）：指定的零件離開原本的位置 to（那根骨頭的座標、骨架像素）、轉 angle；
## tween 是 null 就馬上到。z 可以把它排到身體後面。wear_jacket 一叫就全部歸位。回傳找不到的零件。
func slip_parts(names: PackedStringArray, to: Vector2, angle: float, tween: Tween, time: float, z: Variant = null) -> PackedStringArray:
	var missing := names.duplicate()
	for part: CanvasItem in (rig.get("_parts") if rig != null else []):
		if not names.has(String(part.name)):
			continue
		missing.erase(String(part.name))
		if not _slipped.has(part):
			_slipped[part] = [part.get(&"position"), part.get(&"rotation"), part.z_index]
		var home: Array = _slipped[part]
		part.visible = true
		if z != null:
			part.z_index = int(z)
		if tween == null:
			part.set(&"position", home[0] + to)
			part.set(&"rotation", home[1] + angle)
		else:
			tween.tween_property(part, "position", home[0] + to, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tween.tween_property(part, "rotation", home[1] + angle, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return missing


func hide_parts(names: PackedStringArray) -> void:
	for part in names:
		rig.show_part(StringName(part), false)


## 衣服照血量破，和關卡裡、選單裡的她一樣（NE-666）。
func wear_by_health(ratio: float) -> void:
	if rig != null:
		rig.wear_by_health(ratio)


func configure_seat(sag: Variant) -> void:
	if typeof(sag) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(sag)) or float(sag) < 0.0 or float(sag) > 0.9:
		push_error("[CutsceneActor] %s 的 seat_sag 必須是 0..0.9 的有限數字，沿用原坐姿" % actor_id)
		return
	if rig == null or not rig.animator is NpcAnimator:
		push_error("[CutsceneActor] %s 沒有可校準坐位的 NPC 骨架，沿用原姿勢" % actor_id)
		return
	(rig.animator as NpcAnimator).seated_sag = float(sag)


## 把指定零件（含同名的姿勢專屬替身）排到 target 這個人所有零件的前面（under：後面）；target 為 null 時放回原本的圖層。
## 例如從背後環過來的手，只有前臂與手在對方前面。過場演員與關卡裡的人都能用：比的是實際畫出來的層。回傳找不到的零件名稱。
func set_parts_over(names: PackedStringArray, target: CutsceneActor, under := false) -> PackedStringArray:
	var missing := PackedStringArray()
	if rig == null:
		return names
	var chosen: Array[CanvasItem] = []
	for part_name in names:
		var found := false
		for part: CanvasItem in rig.get("_parts"):
			var base := str(part.name).get_slice("__", 1) if str(part.name).begins_with("Pose_") else str(part.name)
			if base == part_name:
				chosen.append(part)
				found = true
		if not found:
			missing.append(part_name)
	var lowest := 1 << 20
	var highest := -lowest
	for part in chosen:
		if not part.has_meta(&"layer_z"):
			part.set_meta(&"layer_z", part.z_index)
		lowest = mini(lowest, int(part.get_meta(&"layer_z")))
		highest = maxi(highest, int(part.get_meta(&"layer_z")))
	var between := WorldLayers.drawn_z(target) - WorldLayers.drawn_z(self) if target != null else 0
	for part in chosen:
		var own := int(part.get_meta(&"layer_z"))
		if target == null:
			part.z_index = own
		elif under:
			part.z_index = between + WorldLayers.CHARACTER_MIN_Z - 1 + (own - highest)
		else:
			# 最低的那一片落在對方最上面的零件之上一格，其餘照原本的相對順序往上排
			part.z_index = between + WorldLayers.CHARACTER_MAX_Z + 1 + (own - lowest)
	return missing


func set_pose(new_pose: StringName) -> void:
	var was_seated := pose == &"sit"
	pose = new_pose
	# 從坐姿換成站、走、跑…：位置還在座位的高度，要落回地面線，不能浮空。
	if was_seated and new_pose != &"sit" and not is_nan(ground_y) and absf(position.y - ground_y) > 0.5:
		_settling = true
		_settle_from = position.y
		_settle_synced = false
		_settle_wait = 1


## 正在從座位的高度落回地面線。
func settling() -> bool:
	return _settling


## 被動搬移只持有開始前的臥姿代次；再次死亡/改姿勢會使舊搬移失效。
func pose_revision() -> int:
	return _pose_revision


## 沒事時做不做角色自己的小動作（actor 步驟的 fidget: true 才做；過場裡的動作由劇本安排，預設不做）。
## hands_still：說話時也不比手勢，只點頭（手上有事或很重的戲）。
## arms_down：說話時手臂也不往前抬。
func set_idle_actions(fidget: bool, hands_still: bool, arms_down := false) -> void:
	_input.npc_fidget = fidget
	_input.npc_still = hands_still
	_input.npc_arms_down = arms_down


## 專屬工作循環（art/rigs/npc_animations.json 的 loops，空字串＝沒有）；scale 放大縮小幅度。
## 身體彎著、頭低著，站著與走路都一樣（x 背、y 頭，弧度，正＝往前往下）；慢慢彎過去。
func set_bow(bow: Vector2) -> void:
	_input.npc_bow = bow


## 走路時和 other 用一樣大的步子、左右腳錯開（扶著人走）；null＝照自己的步子。
func set_in_step(other: CutsceneActor) -> void:
	_input.in_step_with = other.rig.animator as NpcAnimator if other != null and other.rig != null else null


## 兩隻腳各踩在哪裡（前腳、後腳的世界座標）；空的＝照姿勢資料站。
func set_foot_marks(marks: PackedVector2Array) -> void:
	_input.foot_marks.clear()
	for mark in marks:
		_input.foot_marks.append((mark - global_position) * Vector2(_shown_facing, 1.0))


func set_loop(loop_name: StringName, scale := 1.0) -> void:
	_input.npc_loop = loop_name
	_input.npc_loop_scale = scale


## 做一個手勢或小動作（art/rigs/npc_animations.json 的 gestures，NE-250）；沒有骨架、不是 NPC 動畫器或手勢不存在時回傳 false。
func play_gesture(gesture_name: StringName, hold_until_release := false) -> bool:
	return rig != null and rig.animator is NpcAnimator and (rig.animator as NpcAnimator).play_gesture(gesture_name, hold_until_release)


## 換成固定表情（角色外觀 eye_states.expressions 裡的名稱；空字串＝回到平常）。沒有骨架或沒有這個表情時回傳 false。
func set_expression(expression_name: StringName) -> bool:
	return rig != null and rig.set_expression(expression_name)


## 指定呼吸方式（空字串＝依姿勢、表情與剛才有沒有跑自動決定）；名稱不存在時由 BodyMotion 記錄並照平靜的呼吸。
func set_breath(style: StringName) -> void:
	_input.npc_breath = style


## 提早結束正在做的指定手勢（從目前位置收回）。
func release_gesture() -> void:
	if rig != null and rig.animator is NpcAnimator:
		(rig.animator as NpcAnimator).release_gesture()


## 手沒有伸向哪裡、照動作擺的時候也一直合著（拿著簿子站著、抱一疊傳單）。沒有這種握法時回傳 false。
func keep_closed(hand: StringName, shape: StringName) -> bool:
	if rig == null or not rig.has_hand_grip(hand) or not rig.set_hand_shape(hand, shape):
		return false
	if hand not in _kept_closed:
		_kept_closed.append(hand)
	return true


## 指定一隻手的舞台接觸或收回；資料錯誤不改變目前接觸。
func set_hand_target(step: Dictionary, binding: StagePropBinding = null) -> bool:
	var issue := CutsceneReach.problem(step)
	if not issue.is_empty() or rig == null:
		return false
	if turning():
		_flip()  # 手的目標照新的方向寫：手要動之前先翻過去
	var reach := _reaches[0 if step["hand"] == "front" else 1]
	var grip := bool(step.get("grip", reach.gripping()))
	if not step.get("release", false) and grip and (not rig.has_hand_grip(StringName(step["hand"])) or step.has("contact")):
		return false
	if step.get("space", "stage") in ["prop", "part"] and binding == null and not step.get("release", false):
		return false
	if step.get("grip", false) and not rig.set_hand_shape(StringName(step["hand"]), StringName(str(step.get("shape", "")))):
		return false
	var resolved := step
	var angle_offset := float(step.get("angle", 0.0))
	if step.get("space", "stage") in ["prop", "part"] and not step.get("release", false):
		var parent := get_parent() as Node2D
		var point := binding.stage_point(parent)
		var direction := binding.stage_angle(parent)
		if not point.is_finite() or not is_finite(direction):
			return false
		resolved = step.duplicate()
		resolved["space"] = "stage"
		resolved["to"] = [point.x, point.y]
		resolved["angle"] = direction + angle_offset if step.get("follow_rotation", false) else angle_offset
		resolved.erase("prop")
	var contact: Variant = null
	if step.has("contact") and not step.get("release", false):
		contact = rig.hand_source_point(StringName(step["hand"]), Vector2(step["contact"][0], step["contact"][1]))
		if not (contact as Vector2).is_finite():
			return false
	elif grip and not step.get("release", false):
		contact = rig.closed_grip_offset(StringName(step["hand"]))  # 手還張著就照握住時的位置伸過去，合起來時手腕不動
	reach.configure(resolved, position)
	if step.get("release", false):
		_kept_closed.erase(StringName(step["hand"]))
	else:
		reach.set_contact_offset(contact)
		reach.bind_to(binding, angle_offset, bool(step.get("follow_rotation", false)))
	return true


## 說話中（點頭與手勢）。
func set_talking(value: bool, close := false, voice: LineSpeech = null) -> void:
	_input.talking = value
	_input.npc_close = close
	_voice = voice if value else null


## 正在說的那句話；嘴跟著它動（NE-696），和頭像同一個快慢。
var _voice: LineSpeech
var _mouth := 0.0


func _move_mouth(delta: float) -> void:
	var wanted := _voice.mouth() if _voice != null and not Settings.get_reduce_ui_motion() else 0.0
	if wanted != _mouth and rig != null:
		_mouth = move_toward(_mouth, wanted, delta / SpeakerPortraits.MOUTH_TIME)
		rig.open_mouth(_mouth)


## 對方是不是就在面前、手一伸直就會碰到。
func faces_within_reach(other: CutsceneActor) -> bool:
	if rig == null or not rig.has_bone(&"hand_front"):
		return false
	var arm := (rig.rest(&"arm_front_lower").length() + rig.rest(&"hand_front").length() * 1.6) * absf(rig.global_scale.x)
	var gap := (other.global_position.x - global_position.x) * facing
	return gap > 0.0 and gap < arm * CLOSE_ARMS


func hand_targets_active() -> bool:
	return _reaches[0].active() or _reaches[1].active()


func hand_target_settled(hand: StringName) -> bool:
	return (hand == &"front" or hand == &"back") and _reaches[0 if hand == &"front" else 1].settled()


func hand_target_complete(hand: StringName) -> bool:
	return (hand == &"front" or hand == &"back") and _reaches[0 if hand == &"front" else 1].complete()


func hand_contact_global(hand: StringName) -> Vector2:
	if rig == null or (hand != &"front" and hand != &"back"):
		return Vector2.INF
	var bone_name := &"hand_front" if hand == &"front" else &"hand_back"
	var wrist := rig.bone(bone_name)
	if wrist == null:
		return Vector2.INF
	var offset: Variant = _reaches[0 if hand == &"front" else 1].contact_offset()
	return wrist.to_global(rig.hand_grip_offset(bone_name) if offset == null else offset)


## 手掌的位置，從腳底中點量。
func hand_contact_local(hand: StringName) -> Vector2:
	return to_local(hand_contact_global(hand))


## 手垂在身側提東西時，手的接觸點在哪裡（以演員腳底為原點的舞台座標）；跟著肩膀，不是固定點。
func carry_point(hand: StringName, contact: Variant) -> Vector2:
	var animator := rig.animator as NpcAnimator if rig != null else null
	if animator == null:
		return Vector2.INF
	var bone_name := &"hand_front" if hand == &"front" else &"hand_back"
	return _from_rig(animator.hanging_hand(hand, rig.hand_grip_offset(bone_name) if contact == null else contact))


## 手掌朝下時，接觸點在手腕下方多遠。
func palm_drop(hand: StringName, contact: Variant) -> Vector2:
	var grip: Vector2 = rig.hand_grip_offset(&"hand_front" if hand == &"front" else &"hand_back") if contact == null else contact
	return _from_rig(grip.rotated(PI * 0.5)) - _from_rig(Vector2.ZERO)


func shoulder_point(hand: StringName) -> Vector2:
	var animator := rig.animator as NpcAnimator if rig != null else null
	return _from_rig(animator.shoulder_of(hand)) if animator != null else Vector2.ZERO


## 這隻手往 point 伸：太遠就停在同樣高度伸得到的地方，手肘留一點彎。palm 是掌心比手腕多伸出去多遠。
func within_reach(hand: StringName, point: Vector2, palm := 0.0) -> Vector2:
	if rig == null:
		return point
	var chain: Array = HumanoidAnimator.ARM_CHAINS[0 if hand == &"front" else 1]
	var arm := (rig.rest(chain[1]).length() + rig.rest(chain[2]).length()) * absf(rig.scale.y * scale.y) * REACH_BENT + palm
	var animator := rig.animator as NpcAnimator
	if animator == null:
		return point
	var shoulder := _from_rig(animator.shoulder_of(hand, true)) - body_ride(hand)  # 走路的起伏之後才加到手上，先扣掉
	var away := point - shoulder
	away.y = clampf(away.y, -arm, arm)
	var across := sqrt(arm * arm - away.y * away.y)
	return shoulder + Vector2(clampf(away.x, -across, across), away.y)


## 走路時身體隨步伐起伏多少：手端在身前的東西跟著身體動，不會釘在空中。
func body_ride(_hand: StringName) -> Vector2:
	var animator := rig.animator as NpcAnimator if rig != null else null
	return Vector2(animator.ride.x * rig.scale.x, animator.ride.y * rig.scale.y) * scale if animator != null else Vector2.ZERO


## 胸口前面的一點：從腰的關節量，x 往面向的那一側、y 往下，上身前傾時跟著轉（骨架的單位）。
func chest_point(offset: Vector2) -> Vector2:
	var animator := rig.animator as HumanoidAnimator if rig != null else null
	return _from_rig(animator.bone_pos(&"chest") + offset.rotated(_trunk_lean(animator))) if animator != null else Vector2.ZERO


## 手掌朝哪：angle 照面向右算，加上上身前傾的角度。
func chest_angle(angle: float) -> float:
	var animator := rig.animator as HumanoidAnimator if rig != null else null
	var turned := angle + (_trunk_lean(animator) if animator != null else 0.0)
	return turned if _shown_facing > 0 else PI - turned


func _trunk_lean(animator: HumanoidAnimator) -> float:
	return (animator.bone_pos(&"neck") - animator.bone_pos(&"chest")).angle() + PI * 0.5


## 轉身時拿在身前的手先收到胸口，翻面後再伸到新的一側；手不會從背後或頭上繞過去，東西也不會跳到另一邊。
func tucked_in(hand: StringName, point: Vector2) -> Vector2:
	if rig == null or rig.turn_width >= 1.0:
		return point
	var chain: Array = HumanoidAnimator.ARM_CHAINS[0 if hand == &"front" else 1]
	var arm := (rig.rest(chain[1]).length() + rig.rest(chain[2]).length()) * absf(rig.scale.y * scale.y)
	return point.lerp(Vector2(0.0, maxf(point.y, shoulder_point(hand).y + arm * TUCK)), inverse_lerp(1.0, TURN_WIDTH, rig.turn_width))


## 這隻手提著東西的程度（0～1）。
func carrying(hand: StringName) -> float:
	return _reaches[0 if hand == &"front" else 1].carrying()


func _from_rig(point: Vector2) -> Vector2:
	if not point.is_finite():
		return Vector2.INF
	return (get_parent() as Node2D).to_local(rig.to_global(point)) - position


func keep_hand_with_body(hand: StringName) -> void:
	if hand == &"front" or hand == &"back":
		_reaches[0 if hand == &"front" else 1].keep_with_body(position)


## 聆聽中（微微偏頭）。
func set_listening(value: bool) -> void:
	_listen_flag = value


func face(direction: int) -> void:
	var before := facing
	facing = 1 if direction >= 0 else -1
	if facing == _shown_facing:
		if facing != before:  # 轉到一半又轉回來
			_turn_t = INF
			_head_first(false)
			if rig != null:
				rig.turn_width = 1.0
				_keep_feet_down()
	elif not _turns_in_view():
		_flip()
	elif facing != before:
		_turn_t = 0.0
		_plant_feet()
	if _portrait != null:
		_portrait.flip_h = facing < 0


## 轉身（NE-585）：側面圖只有一張，翻面那一格藏在動作裡——頭先轉過去，身體沉一點、收窄一點，最窄的那格翻面，再張開。
const TURN_LEAD := 0.15
const TURN_TAIL := 0.22
const TURN_HEAD := 0.07  ## 頭比身體早多久
const TURN_WIDTH := 0.74
const TUCK := 0.55  ## 轉到正面那一刻，拿著東西的手收到肩膀下方多遠（手臂長的幾倍）：再近手肘會折起來
const TURNING_POSES: Array[StringName] = [&"idle", &"walk", &"run", &"listen", &"wave", &"kneel_both", &"squat", &"half_squat", &"stoop"]
## 兩腳中間不在原點上的姿勢：照原點翻面，腳會跳到另一邊，所以繞著兩隻鞋底的中間轉（ST-92）。
## 站著的不在這裡：骨架翻面時會把兩隻腳留在原地，再一腳一腳踏回站姿（NpcAnimator）。雙膝跪著的也不在：重量在臀部下面，身體留在原地、小腿換邊才對。
const FEET_PIVOT_POSES: Array[StringName] = [&"squat", &"half_squat", &"stoop"]
var _pivot_x := NAN        ## 轉的時候兩腳中間停在舞台的哪裡
var _pivot_pose := &""
var _pivot_rest := NAN     ## 上次轉完停在哪裡：沒有離開過就照原路轉回來，來回轉不會越站越偏
var _pivot_ahead := 0.0    ## 兩腳中間在原點前面多遠
var _shown_facing := 1  ## 畫面上現在朝哪邊；facing 是劇本要他朝哪邊
var _turn_t := INF


## 演員站的節點自己移動了 step：位置沒有變，腳還是要跟著走這一段（NE-587）。
func carried(step: Vector2) -> void:
	_last_position -= step


## 還沒翻到新的那一面。
func turning() -> bool:
	return _shown_facing != facing


func _turns_in_view() -> bool:
	return rig != null and _position_known and is_inside_tree() and is_processing() and rig.animator is NpcAnimator \
			and (pose in TURNING_POSES or pose == &"sit" and not (rig.animator as NpcAnimator).posture_ready(pose))  # 走到椅子前才要坐：邊轉邊坐下


func _flip() -> void:
	_shown_facing = facing
	_head_first(false)
	for reach: CutsceneReach in _reaches:
		reach.turn_around()


func _head_first(value: bool) -> void:
	if rig != null and rig.has_bone(&"head"):
		rig.bone(&"head").scale.x = -1.0 if value else 1.0


func _plant_feet() -> void:
	if pose not in FEET_PIVOT_POSES or pose == _pivot_pose and position.x == _pivot_rest and not is_nan(_pivot_x):
		return
	_pivot_pose = pose
	_pivot_ahead = (feet_middle() - position.x) * _shown_facing
	_pivot_x = position.x + _pivot_ahead * _shown_facing


## 兩隻鞋底的中間在舞台的哪裡。
func feet_middle() -> float:
	var feet := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
	if not ShadowPaint.feet_of(rig, self, feet):
		return position.x
	return position.x + (feet[0].x + feet[1].x) * 0.5 * scale.x


## 身體繞著兩腳翻過去；已經換成走路就不管了。
func _keep_feet_down() -> void:
	if is_nan(_pivot_x) or _stage_move_active or pose not in FEET_PIVOT_POSES:
		_pivot_x = NAN
		return
	var x := _pivot_x - _pivot_ahead * _shown_facing * rig.turn_width
	_last_position.x += x - position.x
	position.x = x
	_pivot_rest = position.x


func _step_turn(delta: float) -> void:
	if _turn_t == INF:
		return
	_turn_t += delta
	if turning() and (_turn_t >= TURN_LEAD or not _turns_in_view()):
		_flip()
	if turning():
		_head_first(_turn_t >= TURN_LEAD - TURN_HEAD)
	if _turn_t >= TURN_LEAD + TURN_TAIL:
		_turn_t = INF
		rig.turn_width = 1.0
		_keep_feet_down()
		return
	var closed := smoothstep(0.0, TURN_LEAD, _turn_t) if _turn_t < TURN_LEAD else 1.0 - smoothstep(TURN_LEAD, TURN_LEAD + TURN_TAIL, _turn_t)
	rig.turn_width = lerpf(1.0, TURN_WIDTH, closed)
	_keep_feet_down()


## 這個人在舞台上最快走多快（像素／秒）：再快就是跑了。
func walk_speed() -> float:
	var animator := rig.animator as NpcAnimator if rig != null else null
	return animator.walk_speed() * absf(scale.x) * rig.body_scale() if animator != null else INF


func holding_stage() -> bool:
	return _reaches[0].bound() or _reaches[1].bound()


func _process(delta: float) -> void:
	_move_mouth(delta)
	if _stage_move_active:
		_stage_move_render_credit = 0.0
		return
	var credit := _stage_move_render_credit
	var step_delta := maxf(0.0, delta - credit)
	_stage_move_render_credit = 0.0
	if in_level and rig != null:
		_waited += step_delta
		var step := _level_step()
		if _waited < step:
			if _eased:
				rig.show_between(minf(1.0, (_waited + step_delta) / _span))
			return
		step_delta = _waited
		_waited = 0.0
		rig.pause_limbs(not holding_stage())
		_step_stage_actor(step_delta)
		var idles := step == CALM_STEP or step == SLOW_STEP
		var change := rig.pose_change() / step_delta
		_slow = change < SLOW_SPEED
		_span = SLOW_STEP if _slow else CALM_STEP
		_eased = idles and change >= STILL_SPEED
		if _eased:
			rig.show_between(minf(1.0, delta / _span))
		rig.pause_limbs(false)
	elif step_delta > 0.0 or credit == 0.0:
		_advance_stage_actor(step_delta)


## 站在關卡裡的人（NE-581）：姿勢用自己的更新率，不跟著螢幕更新率跑。閒著的時候一秒算 30 次，動得慢時 20 次，中間的畫面用前後兩次的姿勢內插補滿；
## 畫面外只偶爾動一次，讓做到一半的動作有頭有尾。說話與手在動的時候一秒 60 次；走動與轉身每格都算。
const LEVEL_STEP := 0.9 / 60.0  ## 比一格 60 FPS 短一點，計時有誤差也不會漏一格
const CALM_STEP := 0.9 / 30.0
const HIDDEN_STEP := 0.5
const LEVEL_MARGIN := 0.1  ## 進到畫面以前就恢復，看不到補上的那一下
const SLOW_STEP := 0.9 / 20.0
const SLOW_SPEED := 0.5  ## 轉得最快的骨頭每秒不到這麼多弧度，就算動得慢
const STILL_SPEED := 0.06  ## 不到這個速度，兩次姿勢之間差不到十分之一個像素，不必內插
var in_level := false
var _waited := 0.0
var _slow := false
var _span := CALM_STEP  ## 這次的姿勢要分多久補滿
var _eased := false


func _level_step() -> float:
	if not _position_known or position != _last_position or _settling or _turn_t != INF:
		return 0.0  # 走動與轉身跟著畫面：腳才不會在地上滑
	if _waited < LEVEL_STEP or _input.talking:
		return LEVEL_STEP
	for reach: CutsceneReach in _reaches:
		if reach.active() and not reach.complete():
			return LEVEL_STEP
	if rig.out_of_view(LEVEL_MARGIN):
		return HIDDEN_STEP
	return _span


## 從這裡開始用關卡的更新率；每個人錯開，才不會一群人都擠在同一格算。
func stand_in_level() -> void:
	in_level = true
	_waited = randf() * CALM_STEP


## 登場前先讓待機動作走 seconds 秒（actor 步驟的 phase）：同時登場的一群人，呼吸、重心與小動作才不會同一個拍子。
func warm_up(seconds: float) -> void:
	if rig == null:
		return
	for i in ceili(clampf(seconds, 0.0, MAX_PHASE) / WARM_UP_STEP):
		_advance_stage_actor(WARM_UP_STEP)


## 登場時手已經放在定位（零秒的伸手）：時間不往前走，只把手和手指擺好。
func settle_hands() -> void:
	_advance_stage_actor(0.0)


const UNSEEN_STEP := 1.0 / 15.0  ## 畫面外站著的人多久動一次就好
const UNSEEN_MARGIN := 0.35  ## 離畫面邊緣多遠才算看不到（畫面寬高的比例）
var _unseen_time := 0.0


## 站在畫面外、沒有在走也沒有拿東西的人，不必每格算呼吸與小動作。
func _can_rest_unseen(velocity: Vector2) -> bool:
	return velocity.is_zero_approx() and not (_settling or turning() or hand_targets_active()) and rig.out_of_view(UNSEEN_MARGIN)


func _advance_stage_actor(delta: float) -> void:
	if rig != null:
		rig.pause_limbs(not holding_stage())  # 手扶著身體上的一點時，途中就要讀得到現在的網格
	_step_stage_actor(delta)
	if rig != null:
		rig.pause_limbs(false)


func _step_stage_actor(delta: float) -> void:
	_t += delta
	if _settling:
		var progress := (rig.animator as NpcAnimator).posture_progress() if rig != null and rig.animator is NpcAnimator else 1.0
		if progress < 1.0:
			_settle_synced = true
			position.y = lerpf(_settle_from, ground_y, progress)
		elif _settle_synced or _settle_wait <= 0:
			position.y = move_toward(position.y, ground_y, SETTLE_SPEED * delta)
		else:
			_settle_wait -= 1  # 骨架下一格才開始起身切換：先等一格，免得先掉一點再被拉回
		_settling = not is_equal_approx(position.y, ground_y)
	if rig != null:
		# Stage translation and enlarged actors must use the same space as the leg solver.
		var velocity := (position - _last_position) / maxf(delta * absf(scale.x) * rig.body_scale(), 0.0001) if _position_known else Vector2.ZERO
		_step_turn(delta)
		_apply_pose(velocity)
		_input.hand_grip_front = _reaches[0].gripping() or &"front" in _kept_closed
		_input.hand_grip_back = _reaches[1].gripping() or &"back" in _kept_closed
		_input.closing = Vector2(_reaches[0].closing(), _reaches[1].closing())
		_input.carry = Vector2(_reaches[0].carried_load(), _reaches[1].carried_load())
		_unseen_time += delta
		if not _can_rest_unseen(velocity) or _unseen_time >= UNSEEN_STEP:
			rig.animate(_unseen_time, _input)
			_unseen_time = 0.0
		for reach: CutsceneReach in _reaches:
			reach.apply(self, delta * reach_speed)
		_match_both_hands()
	elif _portrait != null:
		_portrait.position.y = -32.0 + sin(_t * TAU / BREATH_PERIOD) * 0.8
	if position != _last_position or pose != _shadow_pose or _shadow_changed():
		_shadow_pose = pose
		queue_redraw()
	_last_position = position
	_position_known = true


## 伸手差一點搆不到時上身可以往前傾多少（弧度）；躺著、靠著、被抬著的人身體有東西托著，不傾。
## 跪著的人臀部坐在腳跟上，去扶地上或面前的人時整個上身往前俯，可以傾得多一些。
const REACH_LEAN := 0.35
const REACH_BENT := 0.92  ## 手伸到最遠時用到手臂長度的幾成
const KNEEL_REACH_LEAN := 0.8
func reach_lean_limit() -> float:
	if pose in [&"kneel", &"low_kneel", &"kneel_both"]:
		return KNEEL_REACH_LEAN
	return 0.0 if pose in [&"lean", &"rest", &"lie", &"lie_pillow", &"lie_hurt", &"carried", &"dead"] else REACH_LEAN


## 最後接觸階段不重播動畫；失效/停用演員也不能被最後階段重新啟動。
func refresh_bound_contacts() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or not can_process() or not is_processing() or pose == &"dead" or rig == null:
		return
	for reach: CutsceneReach in _reaches:
		reach.refresh_binding(self)
	_match_both_hands()


## 一隻手伸出去會帶著上身傾，另一隻手跟著離開它扶著的地方：前手、後手照新的肩膀位置各再對一次。
func _match_both_hands() -> void:
	if _reaches[0].active() and _reaches[1].active():
		_reaches[0].apply(self, 0.0)
		if _reaches[1].weight >= 1.0:  # 還在伸的手不用：套兩次會比排好的時間快
			_reaches[1].apply(self, 0.0)


## 舞台上腳下的影子（只有登記了地面線的舞台才畫）：和關卡同一套規則（ShadowPaint），只是地板有透視，用四邊都軟的 pool——每隻腳一片深影、整個身體一片淡影，
## 加上往舞台燈光背面拖出去的一道；離地越高越散越淡。關卡裡的人物由 ContactShadow 依實際地形處理。
func _draw() -> void:
	if is_nan(ground_y) or scale.y <= 0.0:
		return
	var drop := (ground_y - position.y) / scale.y
	if drop < -STAGE_SHADOW_SINK or drop > ContactShadow.MAX_DROP:
		return
	var height := clampf(drop / ContactShadow.MAX_DROP, 0.0, 1.0)
	var lying := pose in LYING_POSES
	var half := STAGE_SHADOW_HALF_WIDTH * (STAGE_SHADOW_LYING if lying else 1.0) * lerpf(1.0, ContactShadow.HEIGHT_SPREAD, height)
	var strength := pow(1.0 - height, 1.5)
	var grounded := clampf(1.0 - absf(drop) / ContactShadow.LIFT_FADE, 0.0, 1.0)
	var reach := shadow_reach(ground_y, stage_floor, scale.y)
	var lean := _stage_lean()
	if lean.y > 0.0:
		ShadowPaint.pool(self, 0.0, signf(lean.x) * half + lean.x * STAGE_LEAN_LENGTH, drop, reach, STAGE_LEAN_ALPHA * lean.y * grounded, true)
	# 坐著的人身體的影子在椅子底下，已經畫在舞台上了；只有踩在地上的腳有影子。
	if pose != &"sit":
		ShadowPaint.pool(self, -half, half, drop, reach, (ContactShadow.BODY_ALPHA if lying else STAGE_BODY_ALPHA) * strength)
	if not lying and ShadowPaint.feet_of(rig, self, _shadow_feet):
		for foot in _shadow_feet:
			ShadowPaint.pool(self, foot.x - ShadowPaint.FOOT_HALF, foot.x + ShadowPaint.FOOT_HALF, drop, reach,
					STAGE_FOOT_ALPHA * grounded * ShadowPaint.foot_weight(foot.y))


## 影子從 ground 這條線往後、往前各能散開多少（演員自己的像素），不超出舞台登記的地板範圍。
## 站在範圍以外的人（遠處另一層樓）照平常的大小。
static func shadow_reach(ground: float, stage_range: Vector2, actor_scale: float) -> Vector2:
	if ground < stage_range.x or ground > stage_range.y:
		return STAGE_SHADOW_REACH
	return Vector2(ground - stage_range.x, stage_range.y - ground).max(Vector2(0.5, 0.5)).min(STAGE_SHADOW_REACH * actor_scale) / actor_scale


## 站在原地換腳、舞台的燈變亮變暗時，影子也要跟著重畫。
func _shadow_changed() -> bool:
	if is_nan(ground_y):
		return false
	var lean := _stage_lean()
	var changed := not lean.is_equal_approx(_drawn_lean)
	_drawn_lean = lean
	if ShadowPaint.feet_of(rig, self, _shadow_feet):
		var feet := _shadow_feet[0] + _shadow_feet[1]
		changed = changed or feet.distance_squared_to(_drawn_feet) > 0.25
		if changed:
			_drawn_feet = feet
	return changed


## 舞台上最亮的那盞燈把影子拖向哪裡（舞台的燈由 StageLibrary 交進來；沒有燈的舞台只有腳下的影子）。
func _stage_lean() -> Vector2:
	var best := Vector2.ZERO
	for light in stage_lights:
		if is_instance_valid(light) and light.enabled:
			var pull := ShadowPaint.lean(light.position, light.texture_scale * LightKit.TEXTURE_SIZE * 0.5, light.energy, Vector2(position.x, ground_y))
			if pull.y > best.y:
				best = pull
	return best


func _apply_pose(velocity: Vector2) -> void:
	_input.facing = _shown_facing
	_input.aim_dir = Vector2(float(_shown_facing), 0.0)
	_input.velocity = Vector2.ZERO
	_input.on_floor = true
	_input.stage_grounded = not _settling and is_finite(ground_y) and is_equal_approx(position.y, ground_y) \
		and (pose == &"walk" or pose == &"run" or pose == &"idle")
	_input.read_floor(global_position, on_level)
	_input.crouching = false
	_input.blocking = false
	_input.dead = false
	_input.npc_pose = &"stand"
	_input.waving = false
	_input.listening = _listen_flag
	match pose:
		# 臥、被托抱、半蹲、單膝跪（kneel 上身直立、low_kneel 前傾去碰地上的人，NE-507）、雙膝跪坐（臀部落在腳跟，NE-585）、
		# 坐在地上背靠著東西（slump，ST-70）：NPC 動畫器的姿勢，跟坐、靠同一套切換。
		&"sit", &"lean", &"rest", &"read", &"lie", &"lie_pillow", &"lie_hurt", &"slump", &"carried", &"half_squat", &"kneel", &"low_kneel", &"kneel_both":
			_input.npc_pose = pose
		&"squat":
			_input.npc_pose = &"crouch"
		# 過場的彎腰（撿東西、拿起放在低處的物件）：和戰鬥的單膝跪姿（crouch）分開（NE-531）。
		&"stoop":
			_input.npc_pose = &"stoop"
		&"wave":
			_input.waving = true
		&"listen":
			_input.listening = true
		&"walk", &"run":
			_input.velocity = Vector2(velocity.x, 0.0)
		&"crouch":
			_input.crouching = true
		&"aim_up":
			_input.aim_dir = Vector2(float(facing), -1.0).normalized()
		&"block":
			_input.blocking = true
		&"dead":
			_input.dead = true
		&"jump":
			_input.on_floor = false
			_input.velocity = Vector2(60.0 * facing, -120.0)


func begin_stage_move(physics_clock: bool, passive_pose := -1) -> int:
	_stage_move_token += 1
	_stage_move_active = true
	_stage_move_physics = physics_clock
	_stage_move_render_credit = 0.0
	_stage_move_passive_pose = passive_pose
	_last_position = position
	_position_known = true
	return _stage_move_token


func is_stage_moving() -> bool:
	return _stage_move_active


func stage_move_current(token: int) -> bool:
	return _stage_move_active and token == _stage_move_token


func stage_move_superseded(token: int) -> bool:
	return token > _stage_move_reset_token and token < _stage_move_token


func consume_stage_move(token: int, point: Vector2, delta: float) -> bool:
	if not stage_move_current(token) or not point.is_finite() or not is_finite(delta) or delta <= 0.0:
		return false
	if not is_inside_tree() or is_queued_for_deletion() or not is_processing() or not can_process():
		return false
	if _stage_move_passive_pose >= 0:
		if pose != &"dead" or pose_revision() != _stage_move_passive_pose:
			return false
	elif pose == &"dead":
		return false
	position = point
	_advance_stage_actor(delta)
	if _stage_move_physics:
		_stage_move_render_credit += delta
	return true


func end_stage_move(token: int, completed := false) -> void:
	if token != _stage_move_token:
		return
	_stage_move_active = false
	_stage_move_passive_pose = -1
	# Physics samples already consumed part/all of the next render callback's interval.
	# Idle samples are published after that callback, so its next interval is wholly new.
	if not completed or not _stage_move_physics:
		_stage_move_render_credit = 0.0
	_last_position = position
	_position_known = true


func _reset_stage_move_clock() -> void:
	_stage_move_token += 1
	_stage_move_reset_token = _stage_move_token
	_stage_move_active = false
	_stage_move_physics = false
	_stage_move_passive_pose = -1
	_stage_move_render_credit = 0.0
	_position_known = false


func _exit_tree() -> void:
	_reset_stage_move_clock()
