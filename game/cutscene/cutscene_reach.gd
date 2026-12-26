class_name CutsceneReach
extends RefCounted
## 一隻手的舞台接觸；每個演員重用兩份，沒有接觸指令時不執行 IK。

const HANDS: PackedStringArray = ["front", "back"]
const DEFAULT_TIME := 0.35
const MAX_TIME := 5.0
const MAX_COORDINATE := 8192.0

var hand: StringName
var target := Vector2.ZERO
var angle := 0.0
var weight := 0.0
var _wanted := 0.0
var _duration := DEFAULT_TIME
var _reported := false
var _from_target := Vector2.ZERO
var _to_target := Vector2.ZERO
var _from_angle := 0.0
var _to_angle := 0.0
var _elapsed := 0.0
var _actor_space := false
var _from_turns := false  ## 轉身了、還沒跟著骨架換邊的起點與終點
var _to_turns := false
var _binding: StagePropBinding
var _binding_angle := 0.0
var _lean_share := 1.0  ## 上身可以讓開多少：摸自己時不讓，頭和脖子會跟著退，永遠讓不夠
var _contact_offset: Variant = null
var _from_offset: Variant = null  ## 還在從上一個抓點換過來：握點跟著進度慢慢移，手腕才不會憑空跳一下（NE-530）
var _offset := Vector2.ZERO  ## 這一格真正用的握點
var _follow_rotation := false
var _grip := false
var _via := false  ## 只是經過這一點，到了也不合手
var _over_face := false
var _open_early := false  ## 攤開手伸給人：手一離開身側就換好手形，收回到身側才換回來
const OPEN_EARLY := 0.3
var _shut := false  ## 手指已經合起來：碰到東西那一刻才合，收手那一刻張開
var _published := false
## 提著東西（space: carry）：手垂在身側、跟著肩膀走，不是舞台上的定點（NE-585）。
var _carry := false
var _was_carry := false
var _load := 0.0
var _slip := 0.0  ## 翻面那一格手還在原來那一側，慢慢盪到新的一側
const DEFAULT_LOAD := 0.4
## 抱在胸前（space: chest）：手跟著胸口移動和前傾，走路時東西不會離開身體或自己上下晃（NE-695）。to 從腰的關節量，x 往前、y 往下。
var _hug := Vector2.INF
var _hug_angle := 0.0
const SLIP_SPEED := 9.0


func _init(which: StringName) -> void:
	hand = which


static func problem(step: Dictionary) -> String:
	if not step.get("hand") is String or not HANDS.has(step["hand"]):
		return "reach hand must be front or back"
	if step.has("release") and not step["release"] is bool:
		return "reach release must be boolean"
	if step.has("wait") and not step["wait"] is bool:
		return "reach wait must be boolean"
	if step.has("via") and not step["via"] is bool:
		return "reach via must be boolean"
	if step.has("grip"):
		if not step["grip"] is bool:
			return "reach grip must be boolean"
		if step.get("release", false):
			return "release retains its grip until the hand returns"
		if step["grip"] and step.has("contact"):
			return "closed grip uses its registered palm point, not a resting-hand source pixel"
	if step.has("open_early") and (not step["open_early"] is bool or not step.get("grip", false)):
		return "reach open_early must be boolean and requires grip: true"
	if step.has("shape") and (not step["shape"] is String or not step.get("grip", false)):
		return "reach shape names a way of gripping and requires grip: true"
	if step.get("space", "stage") not in ["stage", "actor", "prop", "part", "carry", "chest"]:
		return "reach space must be stage, actor, prop, part, carry or chest"
	if step.get("space", "stage") == "prop" and (not step.get("prop") is String or not String(step["prop"]).is_valid_identifier()):
		return "reach prop space requires a named stage prop"
	if step.get("space", "stage") == "part":
		for key: String in ["target_actor", "part"]:
			if not step.get(key) is String or not String(step[key]).is_valid_identifier():
				return "reach part space requires a named target_actor and registered part"
	if step.has("offset"):
		if step.get("space", "stage") != "part":
			return "reach offset requires part space"
		var offset: Variant = step["offset"]
		if not offset is Array or offset.size() != 2:
			return "reach offset must be a two-number stage offset"
		for value: Variant in offset:
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or absf(float(value)) > MAX_COORDINATE:
				return "reach offset must contain finite stage coordinates within ±8192"
	if step.has("follow_rotation") and not step["follow_rotation"] is bool:
		return "reach follow_rotation must be boolean"
	if step.get("follow_rotation", false) and step.get("space", "stage") not in ["prop", "part"]:
		return "reach follow_rotation requires prop or part space"
	if step.has("contact"):
		var point: Variant = step["contact"]
		if not point is Array or point.size() != 2:
			return "reach contact must be a two-number hand-source point"
		for value: Variant in point:
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or float(value) < 0.0 or float(value) > MAX_COORDINATE:
				return "reach contact must contain finite hand-source pixels within 0..8192"
	for key: String in ["time", "angle"]:
		if step.has(key) and (typeof(step[key]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(step[key]))):
			return "reach %s must be finite" % key
	var duration := float(step.get("time", DEFAULT_TIME))
	if duration < 0.0 or duration > MAX_TIME:
		return "reach time must be 0..5 seconds"
	if step.has("load"):
		if step.get("space", "stage") != "carry" or typeof(step["load"]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(step["load"])) or float(step["load"]) < 0.0 or float(step["load"]) > 1.0:
			return "reach load must be 0..1 in carry space"
	if not step.get("release", false) and step.get("space", "stage") != "carry":
		var point: Variant = step.get("to")
		if not point is Array or point.size() != 2:
			return "reach to must be a two-number stage point"
		for value: Variant in point:
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or absf(float(value)) > MAX_COORDINATE:
				return "reach to must contain finite stage coordinates within ±8192"
	return ""


func configure(step: Dictionary, actor_position := Vector2.ZERO) -> void:
	_from_turns = _from_turns and weight > 0.0
	_to_turns = _from_turns and step.get("release", false)
	_published = false
	_binding = null
	_duration = float(step.get("time", DEFAULT_TIME))
	_was_carry = _carry and weight > 0.0
	_carry = step.get("space", "stage") == "carry" and not step.get("release", false)
	_load = float(step.get("load", DEFAULT_LOAD)) if _carry else _load
	_slip = 0.0 if not _was_carry else _slip
	_hug = Vector2.INF
	_wanted = 0.0 if step.get("release", false) else 1.0
	if _wanted > 0.0:
		_grip = bool(step.get("grip", _grip if weight > 0.0 else false))
		_via = bool(step.get("via", false))
		_open_early = bool(step.get("open_early", false))
		_over_face = step.get("part", "") == "head"  # 擦頭髮、摸臉：手本來就要到頭上
		_shut = _shut and _grip and weight > 0.0  # 已經握著的，拿去別的地方途中不鬆手
		var previous_stage_point := target + actor_position if _actor_space else target
		_actor_space = _carry or step.get("space", "stage") in ["actor", "chest"]
		if step.get("space", "stage") == "chest":
			_hug = Vector2(step["to"][0], step["to"][1])
			_hug_angle = float(step.get("angle", 0.0))
		_to_target = previous_stage_point - actor_position if _carry else Vector2(step["to"][0], step["to"][1])
		_to_angle = PI * 0.5 if _carry else float(step.get("angle", 0.0))  # 提著時手掌朝下
		_from_target = (previous_stage_point - actor_position if _actor_space else previous_stage_point) if weight > 0.0 else _to_target
		_from_angle = angle if weight > 0.0 else _to_angle
		_elapsed = 0.0
		target = _from_target
		angle = _from_angle
	else:
		# 路徑走到一半就收手時，從當下接觸點放開，不能繼續追尚未到達的目標。
		_shut = _shut and _open_early
		_keep_offset()
		_from_target = target
		_to_target = target
		_from_angle = angle
		_to_angle = angle
		_elapsed = 0.0
	_reported = false
	if _duration == 0.0:
		weight = _wanted
		target = _to_target
		angle = _to_angle
		_shut = _shut or (closing() and not _via)


func apply(actor: CutsceneActor, delta: float) -> void:
	follow_turn(0.0 if _actor_space else actor.position.x)
	var parent := actor.get_parent() as Node2D
	if _binding != null:
		var point := _binding.stage_point(parent)
		var direction := _binding.stage_angle(parent)
		if point.is_finite() and is_finite(direction):
			_to_target = point
			_to_angle = direction + _binding_angle if _follow_rotation else _binding_angle
		else:
			_binding = null
			configure({"release": true, "time": DEFAULT_TIME})
			if not _reported:
				push_warning("[CutsceneReach] %s/%s lost its prop contact; returning to original animation" % [actor.actor_id, hand])
				_reported = true
	var lean_share := 0.0 if _binding != null and _binding.belongs_to(actor) else 1.0
	_lean_share = lean_share if weight <= 0.0 else move_toward(_lean_share, lean_share if _wanted > 0.0 else _lean_share, delta / maxf(_duration, 0.0001))
	_elapsed = minf(_duration, _elapsed + delta)
	var progress := smoothstep(0.0, 1.0, _elapsed / maxf(_duration, 0.0001)) if _duration > 0.0 else 1.0
	if _carry:
		var hang := actor.carry_point(hand, _contact_offset)
		if hang.is_finite():
			var pivot := actor.shoulder_point(hand) + actor.palm_drop(hand, _contact_offset)  # 手腕繞著肩膀盪，手掌始終朝下
			# 轉身那幾格人會變窄：在骨架自己的比例裡盪，手臂才不會被算得比實際長
			var squash := actor.rig.scale.abs().max(Vector2.ONE * 0.01)
			_to_target = pivot + ((hang + Vector2(_slip, 0.0) - pivot) / squash).normalized() * ((hang - pivot) / squash).length() * squash
			_slip *= exp(-SLIP_SPEED * delta)
			if weight <= 0.0:
				_from_target = _to_target
	var hugged := _hug.is_finite()
	if hugged:
		_to_target = actor.chest_point(_hug)
		_to_angle = actor.chest_angle(_hug_angle)
		if weight <= 0.0:
			_from_target = _to_target
			_from_angle = _to_angle
	target = _from_target.lerp(_to_target, progress)
	if (_carry or _was_carry) and progress < 1.0:
		target = _swing_path(actor, progress)
	elif _actor_space and not _carry:
		target = actor.tucked_in(hand, target + actor.body_ride(hand) * (1.0 - progress if hugged else 1.0))
	angle = lerp_angle(_from_angle, _to_angle, progress)
	weight = move_toward(weight, _wanted, delta / maxf(_duration, 0.0001))
	_shut = _shut or (closing() and settled() and not _via)
	if _open_early:
		_shut = weight >= OPEN_EARLY
	if weight <= 0.0:
		_published = true
		return
	if parent == null or actor.rig == null:
		return
	_step_offset(actor, progress)
	var direction := parent.global_transform.basis_xform(Vector2.from_angle(angle))
	var stage_point := actor.position + target if _actor_space else target
	var placed := actor.rig.place_hand(hand, parent.to_global(stage_point), direction.angle(), smoothstep(0.0, 1.0, weight), contact_offset(), actor.reach_lean_limit() * _lean_share, _over_face)
	# 手伸出去時身體可能還在彎下去：到位了還搆不到才算擺錯
	if not placed and settled() and not _reported:
		push_warning("[CutsceneReach] %s/%s cannot reach stage point %s; keeping original arm pose" % [actor.actor_id, hand, stage_point])
		_reported = true
	_published = true


## 舞台持物完成變換後只重新讀取依賴點；elapsed/weight 不前進。
## place_hand 會沿既有 refresh_limbs 同步實際繪製網格，不只移動手骨。
func refresh_binding(actor: CutsceneActor) -> void:
	if _binding != null and active():
		apply(actor, 0.0)


func bind_to(binding: StagePropBinding, angle_offset: float, follow_rotation := false) -> void:
	_binding = binding
	_binding_angle = angle_offset
	_follow_rotation = follow_rotation


## 要在 configure 之後呼叫：手已經伸出去時，從現在的握點慢慢換過去。
func set_contact_offset(value: Variant) -> void:
	_from_offset = _offset if weight > 0.0 and _duration > 0.0 else null
	_contact_offset = value


func contact_offset() -> Variant:
	return _contact_offset if _from_offset == null else _offset


func _step_offset(actor: CutsceneActor, progress: float) -> void:
	var whole: Vector2 = actor.rig.hand_grip_offset(&"hand_front" if hand == &"front" else &"hand_back") if _contact_offset == null else _contact_offset
	if _from_offset == null or progress >= 1.0:
		_from_offset = null
		_offset = whole
	else:
		_offset = (_from_offset as Vector2).lerp(whole, progress)


## 換到一半就收手：停在現在的握點。
func _keep_offset() -> void:
	if _from_offset != null:
		_contact_offset = _offset
		_from_offset = null


## 提著東西的程度（0 沒有、1 完全垂在身側）；放到桌上的途中慢慢變 0。
func carrying() -> float:
	if not (_carry or _was_carry) or weight <= 0.0:
		return 0.0
	var progress := smoothstep(0.0, 1.0, _elapsed / maxf(_duration, 0.0001))
	return (progress if _carry else 1.0 - progress) if _carry != _was_carry else 1.0


## 提著的東西有多重，乘上提著的程度。
func carried_load() -> float:
	return _load * carrying()


## 手臂從身側舉到前面（或放下來）是繞著肩膀走弧線，不是兩點之間直直滑過去。
func _swing_path(actor: CutsceneActor, progress: float) -> Vector2:
	var pivot := actor.shoulder_point(hand)
	if not _actor_space:
		pivot += actor.position
	var from := _from_target - pivot
	var to := _to_target - pivot
	if from.length_squared() < 1.0 or to.length_squared() < 1.0:
		return _from_target.lerp(_to_target, progress)
	return pivot + Vector2.from_angle(lerp_angle(from.angle(), to.angle(), progress)) * lerpf(from.length(), to.length(), progress)


func active() -> bool:
	return weight > 0.0 or _wanted > 0.0


## 手扶著舞台上的東西（不是自己拿著的）。
func bound() -> bool:
	return _binding != null and active()


## 手到位了還搆不到劇本指定的點（擺錯了，畫面上手會停在原本的姿勢）。
func missed() -> bool:
	return _reported


## 正要去握、或已經握著。
func closing() -> bool:
	return _grip and _wanted > 0.0


## 張著手伸過去，碰到東西才合起來，放開的那一刻就張開；不會握著空拳伸過去、收回來。
func gripping() -> bool:
	return _shut


func settled() -> bool:
	return _wanted == 1.0 and weight >= 1.0 and _elapsed >= _duration


## A consumed pose, including zero-time requests and release back to animation.
func complete() -> bool:
	return _published and _elapsed >= _duration and weight == _wanted


## 人轉身時，跟著身體的手（拿著的東西）一起換到另一側，不會留在背後。
## 等骨架翻面的那一格（下一次套用）才換，不會先換手再轉身。
func turn_around() -> void:
	if _carry:
		_slip = 2.0 * target.x
		_from_turns = not _from_turns
		return
	if _actor_space:
		_from_turns = not _from_turns
		_to_turns = not _to_turns


## axis：人在目標那個座標系裡的 x。
func follow_turn(axis: float) -> void:
	if _from_turns:
		_from_target.x = 2.0 * axis - _from_target.x
		_from_angle = PI - _from_angle
	if _to_turns:
		_to_target.x = 2.0 * axis - _to_target.x
		_to_angle = PI - _to_angle
	_from_turns = false
	_to_turns = false


func keep_with_body(actor_position: Vector2) -> void:
	if _carry or _hug.is_finite():
		return
	if not _actor_space:
		target -= actor_position
	_actor_space = true
	_binding = null
	_from_target = target
	_to_target = target
	_from_angle = angle
	_to_angle = angle
	_to_turns = _from_turns
	_keep_offset()
	_elapsed = _duration
