class_name StagePropHold
extends RefCounted
## 道具留在舞台，只追真實掌心；保留舞台基底，轉身不把壺鏡像翻成倒置。

const CONTACT_TOLERANCE := 0.25

var prop_id := ""
var _sprite: WeakRef
var _actor: WeakRef
var _hand: StringName
var _source_point := Vector2.ZERO
var _basis := Transform2D.IDENTITY
var _held_scale := 1.0  ## 拿起來時圖的縮放；換狀態時圖的解析度可能不同
var _original_z := 0
var _original_relative := true
var _follow_rotation := false
var _turning: Array[Tween] = []  ## 拿著的東西正在轉的動畫，和手同一個時鐘往前走
var turn := 0.0  ## 在手指間轉了多少（弧度，舞台方向）；只給不跟手腕轉的握法
var _hand_bone: WeakRef
var _hand_start_angle := 0.0
var _bound_rig: WeakRef
var _bound_material: Material
var _original_material: Material
var _original_tint := Color.WHITE


func setup(id: String, sprite: StageLayers._Sprite, actor: CutsceneActor, hand: StringName, point: Vector2, stage: Node2D, follow_rotation := false, hang := Vector2.INF, in_place := false, over_hand := false) -> String:
	if not is_instance_valid(sprite) or not is_instance_valid(actor) or actor.rig == null or not is_instance_valid(stage) or not stage.is_inside_tree():
		return "hold requires a live stage sprite and rigged actor"
	if not actor.hand_target_settled(hand):
		return "hold requires a settled hand contact"
	if not point.is_finite() or sprite.texture == null or sprite.texture.get_width() <= 0:
		return "hold requires a finite source point and texture"
	if not is_equal_approx(float(sprite.get_meta(&"parallax", 1.0)), 1.0):
		return "a parallax decoration cannot be held"
	var local := sprite.source_point(point)
	var palm := actor.hand_contact_global(hand)
	if not local.is_finite() or not palm.is_finite():
		return "hold point is outside the prop or hand geometry"
	if not stage.global_transform.is_finite() or absf(stage.global_transform.determinant()) < 0.000001:
		return "hold stage transform is singular"
	if stage.to_local(sprite.to_global(local)).distance_to(stage.to_local(palm)) > CONTACT_TOLERANCE:
		return "hand must physically touch the prop before holding it"
	_basis = stage.global_transform.affine_inverse() * sprite.global_transform
	_basis.origin = Vector2.ZERO
	if not _basis.is_finite() or absf(_basis.determinant()) < 0.000001:
		return "hold prop transform is singular"
	if follow_rotation:
		var wrist := actor.rig.bone(&"hand_front" if hand == &"front" else &"hand_back")
		if wrist == null:
			return "rotating hold requires a live hand bone"
		var direction := stage.global_transform.affine_inverse().basis_xform(wrist.global_transform.x)
		if not direction.is_finite() or direction.length_squared() < 0.000001:
			return "rotating hold hand transform is singular"
		_hand_bone = weakref(wrist)
		_hand_start_angle = direction.angle()
	_follow_rotation = follow_rotation
	if hang.is_finite():
		var mass := _basis.basis_xform(sprite.source_point(hang) - local)
		_sway_length = maxf(1.0, mass.length())
		_upright = mass.y < 0.0
	prop_id = id
	_sprite = weakref(sprite)
	_actor = weakref(actor)
	_hand = hand
	_source_point = point
	_held_scale = sprite.nominal_scale()
	_original_z = sprite.z_index
	_original_relative = sprite.z_as_relative
	if sprite.physical_surface():
		_original_material = sprite.material
		_original_tint = sprite.self_modulate
		if sprite.swaying():
			sprite.material = null
		if not actor.rig.bind_attachment(sprite, _original_tint):
			sprite.material = _original_material
			return "held physical prop has an incompatible appearance material"
		_bound_rig = weakref(actor.rig)
		_bound_material = sprite.material
	if not in_place:  # in_place：東西還插在桶子裡，只是扶著它；搬到手的圖層會整支跳到桶子前面
		sprite.z_as_relative = false
		sprite.z_index = WorldLayers.stage_actor_z(actor.layer_slot) + (actor.rig.hand_draw_z(hand) + 1 if over_hand else actor.rig.held_draw_z(hand))  # over_hand：從後面托著，東西蓋住手（捏著的拇指再蓋回來）
	actor.keep_hand_with_body(hand)
	return ""


## 提在手上的東西（hang＝重心在來源圖的哪裡）是一個掛在手上的擺：手先走，它晚一點跟上，人停了再晃一兩下。
## 重心在手上方的（撐開的傘）一樣慢半拍，往反方向歪，歪得少一點。
const SWAY_FREQUENCY := 1.25  ## 每秒晃幾下（約 15 公分長的擺）
const SWAY_DAMPING := 0.2
const SWAY_AIR := 0.3  ## 走動時一直落後手一點點
const SWAY_LIMIT := 0.2
const SWAY_STEP := 1.0 / 120.0
var _sway_length := 0.0  ## 握點到重心多遠（舞台單位），0＝不晃
var _upright := false  ## 重心在握點上方
const UPRIGHT_SWAY := 0.5
var _bob := NAN  ## 重心現在的水平位置
var _bob_speed := 0.0
var _pivot := 0.0


func _sway(pivot: float, delta: float) -> float:
	if is_nan(_bob):
		_bob = pivot
		_pivot = pivot
	var speed := (pivot - _pivot) / delta if delta > 0.0 else 0.0
	var pull := pow(TAU * SWAY_FREQUENCY, 2.0)
	var drag := 2.0 * SWAY_DAMPING * TAU * SWAY_FREQUENCY
	var left := minf(delta, 0.1)
	while left > 0.0:
		var h := minf(left, SWAY_STEP)
		_pivot += speed * h
		_bob_speed += (pull * (_pivot - _bob) - drag * (_bob_speed - speed + SWAY_AIR * _bob_speed)) * h
		_bob += _bob_speed * h
		left -= h
	_pivot = pivot
	return SWAY_LIMIT * tanh((pivot - _bob) / _sway_length / SWAY_LIMIT)


## 這一格要歪多少（弧度）：重心永遠落在手走過來的那一側，所以在手上方的要往反方向轉。
func _lean(pivot: float, delta: float, carried: float) -> float:
	return _sway(pivot, delta) * (-UPRIGHT_SWAY if _upright else carried)


## 轉動由手推進：手用畫面的時間、動畫預設用物理的時間，電腦忙的時候手到了、東西還差一點沒轉完。
func drive(tween: Tween) -> void:
	tween.pause()
	_turning.append(tween)
	# 轉完的那一格 custom_step 還是回傳 true，要靠訊號馬上拿掉；綁編號而不是 tween 本身，免得它抓著自己不放
	tween.finished.connect(_turned.bind(tween.get_instance_id()), CONNECT_ONE_SHOT)


func _turned(id: int) -> void:
	for index in range(_turning.size() - 1, -1, -1):
		if _turning[index].get_instance_id() == id:
			_turning.remove_at(index)


func _advance_turning(delta: float) -> void:
	for index in range(_turning.size() - 1, -1, -1):
		if index >= _turning.size():
			continue  # 轉完的訊號可能讓別人在這一格就放下東西
		var tween := _turning[index]
		if tween.is_valid() and tween.custom_step(delta):
			continue
		tween.kill()
		_turning.remove_at(index)


func update(stage: Node2D, delta := 0.0) -> bool:
	_advance_turning(delta)
	var sprite := _sprite.get_ref() as StageLayers._Sprite if _sprite != null else null
	var actor := _actor.get_ref() as CutsceneActor if _actor != null else null
	if not is_instance_valid(sprite) or not is_instance_valid(actor) or actor.rig == null or sprite.texture == null or sprite.texture.get_width() <= 0 or not is_instance_valid(stage):
		release()
		return false
	if sprite.is_queued_for_deletion() or actor.is_queued_for_deletion() or not stage.is_inside_tree():
		release()
		return false
	if _bound_rig != null and _bound_rig.get_ref() != actor.rig:
		release()
		return false
	var palm := actor.hand_contact_global(_hand)
	var local := sprite.source_point(_source_point)
	if not palm.is_finite() or not local.is_finite() or not stage.global_transform.is_finite() or absf(stage.global_transform.determinant()) < 0.000001:
		release()
		return false
	var ratio := sprite.nominal_scale() / _held_scale
	var stage_inverse := stage.global_transform.affine_inverse()
	var basis_x := _basis.x * ratio
	var basis_y := _basis.y * ratio
	if _follow_rotation:
		var wrist := _hand_bone.get_ref() as Node2D if _hand_bone != null else null
		if not is_instance_valid(wrist) or wrist.is_queued_for_deletion():
			release()
			return false
		var direction := stage_inverse.basis_xform(wrist.global_transform.x)
		if not direction.is_finite() or direction.length_squared() < 0.000001:
			release()
			return false
		var delta_angle := wrapf(direction.angle() - _hand_start_angle, -PI, PI)
		basis_x = basis_x.rotated(delta_angle)
		basis_y = basis_y.rotated(delta_angle)
	elif turn != 0.0:
		basis_x = basis_x.rotated(turn)
		basis_y = basis_y.rotated(turn)
	if _sway_length > 0.0:
		var swing := _lean((stage_inverse * palm).x, delta, actor.carrying(_hand))
		basis_x = basis_x.rotated(swing)
		basis_y = basis_y.rotated(swing)
	var transform := Transform2D(basis_x, basis_y, Vector2.ZERO)
	transform.origin = stage_inverse * palm - transform.basis_xform(local)
	sprite.global_transform = stage.global_transform * transform
	return true


## 要在舞台上轉到 angle，turn 該是多少（從拿起來那一刻的角度算，可以超過半圈）。
func turn_for(angle: float) -> float:
	return angle - _basis.get_rotation()


func follows_hand() -> bool:
	return _follow_rotation


func holder() -> CutsceneActor:
	return _actor.get_ref() as CutsceneActor if _actor != null else null


func owns_actor(actor: CutsceneActor) -> bool:
	return _actor != null and _actor.get_ref() == actor


func owns_hand(actor: CutsceneActor, hand: StringName) -> bool:
	return owns_actor(actor) and _hand == hand


func release() -> void:
	for tween in _turning:
		if tween.is_valid():
			tween.play()  # 放下以後沒有手帶著，自己轉完
	_turning.clear()
	var sprite := _sprite.get_ref() as StageLayers._Sprite if _sprite != null else null
	if is_instance_valid(sprite):
		if _bound_rig != null:
			var rig := _bound_rig.get_ref() as CharacterRig
			var restore := sprite.material == _bound_material
			if is_instance_valid(rig):
				rig.unbind_attachment(sprite)
			if restore:
				sprite.material = _original_material
				sprite.self_modulate = _original_tint
		sprite.z_index = _original_z
		sprite.z_as_relative = _original_relative
	_bound_rig = null
	_bound_material = null
	_original_material = null
