class_name TitleRin
extends HdPortrait
## 主選單屋頂上的凜（NE-674）：遊戲裡的骨架，穿著目前的衣服、拿著目前的槍。
## 動作寫在 data/ui/title_scene.json 的 acts：每一格只說「槍在哪、另一隻手在哪、頭朝哪、什麼姿勢」，
## 中間用彈簧追過去，所以隨時可以改做別的（貨船來了、按了繼續），不會跳一下。
## 槍的位置以前肩為準、骨架單位，x 往面向的方向；角度 0＝朝前、90＝朝下。

signal landed_beyond

const RIM := preload("res://ui/title/title_figure.gdshader")
const BOX := Vector2(150, 112)
## 腳在框裡的位置（比例）。
const FEET := Vector2(0.5, 0.82)
## 站著是骨架 58 單位高，畫面上約 50。
const UNIT := 0.86
const RUN_SPEED := 104.0
const JUMP := Vector2(74.0, -128.0)
const GRAVITY := 330.0
const BREEZE := 0.34
## 彈簧：每秒幾弧度、阻尼比。頭先動、手晚一點到。
const FOLLOW := {&"gun_x": 9.0, &"gun_y": 8.5, &"gun_a": 8.0, &"fore": 9.0, &"slung": 13.0, &"bolt": 11.0, &"head": 7.0, &"chest": 6.0, &"shield": 9.0}
const DAMPING := 0.82
const LONG_GUN := 17.0
## 槍收在背上的位置（相對胸骨）與方向；角度接著「甩過肩」的角度往下轉。
const BACK_AT := Vector2(-5.6, -7.5)
const BACK_ANGLE := deg_to_rad(-264.0)
const HELD_Z := 7
const BACK_Z := -1

## 平常的站姿：重心在後腳，前腳往前放鬆。
const STANCE := &"stand_easy"

enum Leaving { NO, RISE, BACK, RUN, LEAP, GONE }

## 屋頂上站的地方（場景座標，腳底）。
var home := Vector2(336.7, 287.4)
var at := home
var day := 1.0
var spot := 0.0
var leaving := Leaving.NO
var acts: Array = []
var holds: Dictionary = {}
var act := &""

var _material := ShaderMaterial.new()
var _values: Dictionary[StringName, float] = {}
var _speeds: Dictionary[StringName, float] = {}
var _wanted: Dictionary[StringName, float] = {}
var _keys: Array = []
var _key := 0
var _act_time := 0.0
var _rest := 5.0
var _last := &""
var _leave_time := 0.0
var _fall := Vector2.ZERO
var _gun_length := 0.0
var _clock := 0.0
var _pocket := Vector2.ZERO


func _init() -> void:
	size = BOX
	_material.shader = RIM


func _ready() -> void:
	super._ready()
	set_picture_material(_material)
	if _rig == null:
		return
	_rig.enable_turn()
	_input.npc_fidget = false
	_input.npc_pose = STANCE
	_input.breeze = 0.0 if Settings.get_reduce_ui_motion() else BREEZE
	var pocket: Array = (holds.get("pocket", {}) as Dictionary).get("gun", [4.0, 8.5])
	_pocket = Vector2(float(pocket[0]), float(pocket[1]))
	_rest_values()
	for key: StringName in FOLLOW:
		_values[key] = _wanted[key]
		_speeds[key] = 0.0
	place(home)


## 目前的武器；沒有槍（或圖不見了）就空手站著。
func carry(visual_id: String) -> void:
	if _rig == null:
		return
	_rig.set_weapon(visual_id)
	var gun := _rig.weapon_def()
	_gun_length = 0.0 if gun.is_empty() else (RigLibrary.vec2(gun.get("muzzle")) - RigLibrary.vec2(gun.get("grip"))).length() * _rig.weapon_scale()
	_input.hand_grip_front = _gun_length > 0.0
	_static_pose_ready = false


func place(feet: Vector2) -> void:
	at = feet
	position = feet - BOX * FEET
	frame(BOX * FEET, UNIT)


## 做一個動作；名字空的就自己挑一個跟上次不同的。手上沒有長槍時，要長槍的動作不挑。
func play(id: StringName = &"") -> bool:
	if leaving != Leaving.NO:
		return false
	var pool: Array = []
	var total := 0.0
	for entry: Dictionary in acts:
		if id == &"":
			var weight := float(entry.get("weight", 0.0))
			if weight <= 0.0 or StringName(str(entry["id"])) == _last or (entry.get("needs", "") == "long" and _gun_length < LONG_GUN) or (entry.get("needs", "") == "gun" and _gun_length <= 0.0):
				continue
			pool.append(entry)
			total += weight
		elif StringName(str(entry["id"])) == id:
			pool = [entry]
			break
	if pool.is_empty():
		if id == &"" and _last != &"":   # 只剩剛做過的那一個能做，就再做一次
			_last = &""
			return play()
		_rest = 10.0
		return false
	var pick: Dictionary = pool[0]
	var roll := randf() * total
	for entry: Dictionary in pool:
		roll -= float(entry.get("weight", 0.0))
		if roll <= 0.0:
			pick = entry
			break
	act = StringName(str(pick["id"]))
	_last = act
	_keys = pick["keys"]
	_key = 0
	_act_time = 0.0
	return true


## 一開始就蹲著（不是蹲下去），after 秒後站起來；站好以後照平常挑動作。
func wake(after: float) -> void:
	if _rig == null:
		return
	act = &"wake"
	_keys = [{"t": after, "head": -12}, {"t": after + 1.1, "pose": String(STANCE)}, {"t": after + 1.6, "hold": "low"}, {"t": after + 3.4, "head": 0}, {"t": after + 4.0, "end": true}]
	_key = 0
	_act_time = 0.0
	_input.npc_pose = &"crouch"
	_hold("knee")
	_wanted[&"head"] = deg_to_rad(-20.0)
	for key: StringName in FOLLOW:
		_values[key] = _wanted[key]
		_speeds[key] = 0.0


## 站起來、退幾步、往光那邊跑、跳下屋頂。
func leave() -> void:
	if leaving != Leaving.NO:
		return
	if _rig == null:
		landed_beyond.emit()
		return
	_end_act()
	leaving = Leaving.RISE
	_leave_time = 0.0 if _input.npc_pose == STANCE else -0.45


func come_back() -> void:
	leaving = Leaving.NO
	z_index = 0
	visible = true
	_input.velocity = Vector2.ZERO
	_input.on_floor = true
	_input.two_handed = false
	face(1)
	place(home)


## 現在該不該挑新動作由場景決定；飛船經過時不挑。
func is_free() -> bool:
	return act == &"" and leaving == Leaving.NO


func wait(seconds: float) -> void:
	_rest = seconds


func _rest_values() -> void:
	for key: StringName in FOLLOW:
		_wanted[key] = 0.0
	_hold("low")


func _hold(id: String) -> void:
	var hold: Dictionary = holds.get(id, {})
	var gun: Array = hold.get("gun", [1.5, 18.0])
	_wanted[&"gun_x"] = float(gun[0])
	_wanted[&"gun_y"] = float(gun[1])
	_wanted[&"gun_a"] = deg_to_rad(float(hold.get("angle", 66.0)))


func _end_act() -> void:
	act = &""
	_keys = []
	_input.npc_pose = STANCE
	_rest_values()


func _step_act(delta: float) -> void:
	if act == &"":
		_rest -= delta
		if _rest <= 0.0 and leaving == Leaving.NO:
			play()
		return
	_act_time += delta
	while _key < _keys.size() and _act_time >= float((_keys[_key] as Dictionary).get("t", 0.0)):
		var key: Dictionary = _keys[_key]
		_key += 1
		if key.has("hold"):
			_hold(str(key["hold"]))
		if key.has("pose"):
			_input.npc_pose = StringName(str(key["pose"]))
		for channel: StringName in [&"fore", &"slung", &"bolt", &"shield"]:
			if key.has(channel):
				_wanted[channel] = float(key[channel])
		for channel: StringName in [&"head", &"chest"]:
			if key.has(channel):
				_wanted[channel] = deg_to_rad(float(key[channel]))
		if key.get("end", false):
			_end_act()
			_rest = randf_range(6.0, 13.0)
			return


func _step_springs(delta: float) -> void:
	var steps := maxi(1, ceili(delta * 120.0))
	var dt := delta / steps
	for key: StringName in FOLLOW:
		var w := float(FOLLOW[key])
		for i in steps:
			_speeds[key] += ((_wanted[key] - _values[key]) * w * w - _speeds[key] * 2.0 * DAMPING * w) * dt
			_values[key] += _speeds[key] * dt


func _step_leave(delta: float) -> void:
	_leave_time += delta
	match leaving:
		Leaving.RISE:
			if _leave_time >= 0.12:
				face(-_run_way())
				_go(Leaving.BACK)
		Leaving.BACK:   # 轉身退出助跑的距離
			_input.velocity = Vector2(-_run_way() * RUN_SPEED * 0.72 * smoothstep(0.1, 0.35, _leave_time), 0.0)
			if absf(at.x - home.x) > 46.0:
				face(_run_way())
				_go(Leaving.RUN)
		Leaving.RUN:
			_input.velocity = Vector2(_run_way() * RUN_SPEED * lerpf(0.2, 1.25, smoothstep(0.08, 0.5, _leave_time)), 0.0)
			if (at.x - home.x) * _run_way() > -4.0:
				_fall = Vector2(_run_way() * JUMP.x, JUMP.y)
				_input.on_floor = false
				_go(Leaving.LEAP)
		Leaving.LEAP:
			_fall.y += GRAVITY * delta
			_input.velocity = _fall
			if _fall.y > 0.0:
				z_index = -2   # 往下掉的時候在屋頂後面
			if at.y > home.y + 60.0:
				visible = false
				_go(Leaving.GONE)
				landed_beyond.emit()
	if leaving != Leaving.GONE:
		place(at + _input.velocity * delta)


func _go(next: Leaving) -> void:
	leaving = next
	_leave_time = 0.0


## 往左跑：裂縫的光在她左後方。
func _run_way() -> int:
	return -1


func _process(delta: float) -> void:
	if _rig == null or not is_visible_in_tree():
		return
	_material.set_shader_parameter(&"day", day)
	_material.set_shader_parameter(&"spot", spot)
	_material.set_shader_parameter(&"edge", maxf(1.0, float(_viewport.size.y) / size.y * 0.34) if _viewport != null else 1.0)
	_layout()
	frame(BOX * FEET, UNIT)  # 視窗大小變了，腳底與倍率要重算
	if Settings.get_reduce_ui_motion() and leaving == Leaving.NO:
		if not _static_pose_ready:
			_end_act()
			for key: StringName in FOLLOW:
				_values[key] = _wanted[key]
			_draw_pose(0.0)
			_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
			_static_pose_ready = true
		return
	_static_pose_ready = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_clock += delta
	_step_act(delta)
	if leaving != Leaving.NO:
		_step_leave(delta)
	_step_springs(delta)
	_input.breeze = BREEZE * (1.0 + 0.45 * sin(_clock * 0.7) * sin(_clock * 0.31 + 1.0))
	_draw_pose(delta)


func _draw_pose(delta: float) -> void:
	_rig.animate(delta, _input)
	var moving := _input.velocity.length() > 1.0 or not _input.on_floor
	if not moving:
		_rig.bow(_values[&"chest"], _values[&"head"])
	_place_gun(moving)
	if _rig.turn != null:
		_rig.present_turn(delta, _input, &"stand" if not moving else &"run")


## 前手握著槍（或把槍收到背上、手插進外套口袋），後手扶護木、拉槍機或擋光。跑起來時槍壓低在身側，後手自己擺。
func _place_gun(moving: bool) -> void:
	var animator := _rig.animator
	if animator == null:
		return
	var shoulder := animator.bone_pos(&"arm_front_upper")
	var angle := _values[&"gun_a"]
	var grip := shoulder + Vector2(_values[&"gun_x"], _values[&"gun_y"])
	var root := _rig.weapon_root()
	var gun := _rig.weapon_def()
	var slung := clampf(_values[&"slung"], 0.0, 1.0)
	_input.hand_grip_front = not gun.is_empty() and slung < 0.4
	if not gun.is_empty() or slung > 0.0:
		_rig.place_hand(&"front", _rig.skeleton_to_global(grip), _world_angle(angle), 1.0, null, 0.0, true)
	if not gun.is_empty():
		root.visible = true
		root.z_index = HELD_Z if slung < 0.5 else BACK_Z
		root.global_position = _rig.hand_contact_global(&"front").lerp(_rig.skeleton_to_global(animator.bone_pos(&"chest") + BACK_AT), slung)
		root.rotation = lerpf(angle, BACK_ANGLE + _values[&"chest"], slung)
	var hand := _rig._visible_hand_sprite(&"front")
	if hand != null:   # 手伸進口袋：到了袋口就看不到
		var into := (Vector2(_values[&"gun_x"], _values[&"gun_y"]) - _pocket).length() if slung > 0.9 else INF
		hand.self_modulate.a = smoothstep(0.8, 2.4, into)
	if moving:
		return
	var weight := 0.0
	var target := Vector2.ZERO
	var hand_angle := 0.0
	if not gun.is_empty():
		var scale := _rig.weapon_scale()
		var from := RigLibrary.vec2(gun.get("grip"))
		var fore := grip + ((RigLibrary.vec2(gun.get("foregrip")) - from) * scale).rotated(angle)
		var bolt := grip + (Vector2(from.x * 0.25, -from.y * 0.35) * scale).rotated(angle)
		for spot_at: Array in [[&"fore", fore], [&"bolt", bolt]]:
			var w := clampf(_values[spot_at[0]], 0.0, 1.0)
			weight += w
			target += (spot_at[1] as Vector2) * w
			hand_angle += angle * w
	if weight > 0.01:
		_rig.place_hand(&"back", _rig.skeleton_to_global(target / weight), _world_angle(hand_angle / weight), minf(weight, 1.0), null, 0.0, true)
	var shield := clampf(_values[&"shield"], 0.0, 1.0)
	if shield > 0.01:   # 手從胸前抬上來，不是往前甩出去
		var raised := smoothstep(0.15, 1.0, shield)
		var before := animator.bone_pos(&"arm_back_upper") + Vector2(7.0, 5.0)
		_rig.place_hand(&"back", _rig.skeleton_to_global(before.lerp(animator.bone_pos(&"head") + Vector2(10.6, -2.9), raised)), _world_angle(lerpf(-0.5, -2.05, raised)), minf(shield * 4.0, 1.0), null, 0.0, true)


func _world_angle(angle: float) -> float:
	return (_rig.skeleton_to_global(Vector2.from_angle(angle)) - _rig.skeleton_to_global(Vector2.ZERO)).angle()
