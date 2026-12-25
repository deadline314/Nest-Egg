class_name DrinkMachine
extends Node2D
## 飲料販賣機（NE-682）：付錢 → 掉一罐 → 彎腰拿 → 仰頭喝完補一格 → 空罐丟在地上。
## 架上看得到的罐子就是還剩幾罐，賣完燈就滅；燈被打壞也不能買。罐子不進背包、不能退錢，沒辦法拿來賺錢。
## 價錢、格子的位置與提示在 data/environment/drink_machine.json。

const Labels := preload("res://ui/inventory/inventory_labels.gd")
const PROP: StringName = &"vending_machine"
const TABLE := "res://data/environment/drink_machine.json"
const REACH := Vector2(34, 26)
const PROMPT_RADIUS := 60.0
const PROMPT_ABOVE := 8.0
## 走到按鈕旁邊最久花多久；到不了就在原地伸手。
const WALK_MAX := 1.2
const LEAN := 0.6
const ARM := 14.5
## 嘴在頭骨的哪裡（罐子的中心離嘴還有半罐）。
const MOUTH_AT := Vector2(2.0, -1.4)
const CAN_HEIGHT := 5.4
## 動作的時間點（秒）：按下去、罐子掉下來、拿到、到嘴邊、開始放下、放手。
const PRESS := 0.3
const DROP := 0.75
const TAKE := 1.35
const MOUTH := 2.0
const SIP := MOUTH + 0.18   # 拉環開了才喝
const LOWER := 3.0
const TOSS := 3.35
const DONE := 3.7
const DRINK_TILT := 1.75
const DROP_PULL := 520.0

static var _table: Dictionary = {}

## 還剩幾罐。
var left := 0
var prompt: WorldPrompt
var _prop: PropNode
var _player: Player
var _t := -1.0
var _walk := 0.0
var _healed := false
var _can: Sprite2D


static func table() -> Dictionary:
	if _table.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
		if raw is Dictionary and (raw as Dictionary).has_all(["price", "heal", "cans", "empty", "columns", "rows", "slot", "can", "coin", "chute", "stand", "prompt"]):
			_table = raw
		else:
			push_error("[DrinkMachine] %s 讀不到或缺欄位，販賣機只當擺設" % TABLE)
	return _table


## 讀不到資料時回 null，機器照樣是一般擺設。
static func create(prop: PropNode) -> DrinkMachine:
	if table().is_empty():
		return null
	var machine := DrinkMachine.new()
	machine._prop = prop
	machine.left = (table()["cans"] as Array).size()
	return machine


func _ready() -> void:
	process_physics_priority = 60   # 排在玩家的骨架之後：手才放得到罐子上
	add_to_group(WorldState.GROUP)
	global_position = _prop.global_position + Vector2(_prop.data.size.x * 0.5, _prop.data.size.y)
	prompt = WorldPrompt.new()
	prompt.text = str((_table["prompt"] as Dictionary).get(Story.language, _table["prompt"]["zh"]))
	prompt.radius = PROMPT_RADIUS
	prompt.offset = Vector2(0.0, -_prop.data.size.y - PROMPT_ABOVE)
	prompt.reach_check = interaction_available
	prompt.interaction_owner = self
	add_child(prompt)
	Story.framing.register_target(self)
	_show_stock()


func interaction_available() -> bool:
	if left <= 0 or _t >= 0.0 or not is_instance_valid(_prop) or _prop.is_out():
		return false
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if player == null or player.is_dead() or player.state != Player.State.NORMAL or not player.is_on_floor() or player.is_on_phone() \
			or player.is_noncombat_room() or player.carry.pose() != &"" or player.interaction.active:
		return false
	var off := player.global_position - global_position
	return absf(off.x) <= REACH.x and absf(off.y) <= REACH.y


func preview_available() -> bool:
	return false


func buying() -> bool:
	return _t >= 0.0


func _physics_process(delta: float) -> void:
	if _t >= 0.0:
		_play(delta)
	elif Input.is_action_just_pressed(&"interact") and not get_tree().paused and interaction_available() and Story.framing.is_interaction_target(self):
		buy(get_tree().get_first_node_in_group(&"player") as Player)


func buy(player: Player) -> bool:
	var price := int(_table["price"])
	if not Progression.can_afford(price):
		prompt.reject()
		Sfx.play(&"ui_error", -8.0)
		EventBus.toast_requested.emit(Labels.get_text(&"shop_short") % (price - Progression.credits))
		return false
	_player = player
	_t = 0.0
	_walk = 0.0
	_healed = true   # 還沒付錢，中斷不用補
	_player.set_noncombat_room(true)
	_player.health.damaged.connect(_interrupted)
	return true


func _play(delta: float) -> void:
	if not is_instance_valid(_player) or _player.is_dead() or Story.is_cinematic_active():
		_finish()
		return
	if get_tree().paused:
		return
	if _walk >= 0.0:
		_approach(delta)
		return
	var before := _t
	_t += delta
	if before < PRESS and _t >= PRESS:
		_pay()
	if before < DROP and _t >= DROP:
		Sfx.play(&"vend_can_drop", 0.0, 0.04)
	if before < TAKE and _t >= TAKE:
		_can.show()
	if before < MOUTH and _t >= MOUTH:
		Sfx.play(&"vend_can_open", 0.0, 0.04)
	if before < SIP and _t >= SIP:
		Sfx.play(&"vend_drink", 0.0, 0.03)
	if before < LOWER and _t >= LOWER:
		_heal()
	if before < TOSS and _t >= TOSS:
		_toss()
	if _t >= DONE:
		_finish()
	else:
		_hold()


## 真的走到按鈕旁邊，不是滑過去。
func _approach(delta: float) -> void:
	_walk += delta
	var side := _side()
	var off := _at("coin").x + side * float(_table["stand"]) - _player.global_position.x
	_player.cart_drive = 0.0 if absf(off) < 1.5 else clampf(off / 14.0, -0.5, 0.5)
	if (absf(off) < 1.5 and absf(_player.velocity.x) < 8.0) or _walk > WALK_MAX:
		_walk = -1.0
		_player.cart_drive = NAN
		_player.facing = int(-side)
		_player.set_avoidance_held(true)
		(_player._visual as PlayerVisual)._input.stand_close = true


## 站在按鈕外側，才不會擋住架上的罐子。
func _side() -> float:
	return -1.0 if _prop.flip else 1.0


## 貼圖上的一點在世界的哪裡。
func _at(key: String) -> Vector2:
	var point: Array = _table[key]
	var local := Vector2(point[0], point[1]) * _prop.data.size.x / 238.0
	if _prop.flip:
		local.x = _prop.data.size.x - local.x
	return _prop.to_global(local)


func _pay() -> void:
	if not Progression.spend(int(_table["price"])):
		_finish()
		return
	_healed = false
	var slot := _slot(((_table["cans"] as Array).size() - left))
	_can = _picture(slot)
	left -= 1
	_show_stock()
	Sfx.play(&"vend_pay", 0.0, 0.04)


func _heal() -> void:
	if _healed:
		return
	_healed = true
	_player.health.heal(int(_table["heal"]))


## 被打到、進過場：錢已經付了，這一格照樣補。
func _interrupted(_info: DamageInfo) -> void:
	_finish()


func _finish() -> void:
	_t = -1.0
	if is_instance_valid(_player):
		if not _player.is_dead():
			_heal()
		_player.cart_drive = NAN
		if not _player.is_dead():
			_player.is_crouching = false
			_player.set_avoidance_held(false)
		_player.set_noncombat_room(false)
		var input := (_player._visual as PlayerVisual)._input
		input.stand_close = false
		input.hand_grip_front = false
		if _player.health.damaged.is_connected(_interrupted):
			_player.health.damaged.disconnect(_interrupted)
	if _can != null:
		_toss()
	_player = null


func _exit_tree() -> void:
	if _t >= 0.0:
		_finish()


# --- 手與罐子 ---------------------------------------------------------------

func _hold() -> void:
	var visual := _player._visual as PlayerVisual
	var rig := visual.rig
	if rig == null or not rig.has_bone(&"arm_front_upper") or not rig.has_bone(&"head"):
		return
	var facing := float(_player.facing)
	var chute := _at("chute")
	var head := rig.bone(&"head")
	var mouth := head.global_transform * (MOUTH_AT + Vector2(CAN_HEIGHT * 0.5, 0.0))
	var weight := smoothstep(0.0, PRESS, _t) * (1.0 - smoothstep(TOSS, DONE, _t))
	var target := _at("coin").lerp(chute, smoothstep(PRESS + 0.05, DROP + 0.1, _t))   # 手先往下，身體再跟著蹲，手臂才不會橫過臉
	target = target.lerp(mouth, smoothstep(TAKE + 0.1, MOUTH, _t))
	target = target.lerp(rig.bone(&"arm_front_upper").global_position + Vector2(facing * 9.0, 13.0), smoothstep(LOWER, TOSS, _t))
	if _t > TAKE:   # 站起來時手臂還在半路，先停在搆得到的地方
		var shoulder := rig.bone(&"arm_front_upper").global_position
		target = shoulder + (target - shoulder).limit_length(ARM)
	var stoop := smoothstep(PRESS + 0.2, TAKE - 0.1, _t) * (1.0 - smoothstep(TAKE + 0.1, MOUTH - 0.15, _t))
	_player.is_crouching = _t > PRESS + 0.25 and _t < TAKE + 0.1   # 出口在膝蓋的高度，要蹲下去拿
	rig.bow(0.2 * weight * (1.0 - smoothstep(TAKE, MOUTH - 0.2, _t)) + 0.55 * stoop, -0.25 * stoop - 0.22 * smoothstep(MOUTH, MOUTH + 0.3, _t) * (1.0 - smoothstep(LOWER, TOSS, _t)))
	visual._input.hand_grip_front = _t >= TAKE and _t < TOSS
	rig.place_hand(&"front", target, Vector2(facing, 0.35 * stoop).angle(), weight, null, LEAN if _t < MOUTH - 0.2 else 0.0, _t > MOUTH - 0.4)
	if _can == null or not _can.visible or _t >= TOSS:
		return
	_can.global_position = rig.hand_contact_global(&"front")
	var tipping := smoothstep(MOUTH - 0.2, MOUTH + 0.15, _t) * (1.0 - smoothstep(LOWER, LOWER + 0.2, _t))
	_can.rotation = -facing * DRINK_TILT * tipping


## 罐子掉到地上滾一下，留在那裡。
func _toss() -> void:
	var can := _can
	_can = null
	if not can.visible:
		can.queue_free()
		return
	can.reparent(self)
	can.z_as_relative = false
	can.z_index = WorldLayers.CHARACTERS_BOTTOM - 1
	var side := signf(can.global_position.x - global_position.x)
	var floor_y := global_position.y - CAN_HEIGHT * 0.2
	var time := sqrt(2.0 * maxf(floor_y - can.global_position.y, 1.0) / DROP_PULL)
	var tween := can.create_tween()
	tween.tween_property(can, ^"global_position:y", floor_y, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(can, ^"global_position:x", can.global_position.x + side * 8.0, time)
	tween.parallel().tween_property(can, ^"rotation", side * PI * 0.5, time)
	tween.tween_callback(Sfx.play.bind(&"vend_can_empty", 0.0, 0.06))
	tween.tween_property(can, ^"global_position:x", can.global_position.x + side * 17.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# --- 架上 -------------------------------------------------------------------

## 第幾罐（照賣掉的順序）在貼圖上的格子。
func _slot(index: int) -> Rect2i:
	var at: Array = _table["cans"][index]
	return _cell(int(at[0]), int(at[1]))


static func _cell(row: int, column: int) -> Rect2i:
	var size: Array = _table["slot"]
	return Rect2i(int(_table["columns"][column]), int(_table["rows"][row]), int(size[0]), int(size[1]))


func _picture(slot: Rect2i) -> Sprite2D:
	var inside: Array = _table["can"]
	var region := AtlasTexture.new()
	region.atlas = RigLibrary.texture(_prop.data.texture)
	region.region = Rect2(slot.position.x + inside[0], slot.position.y + inside[1], inside[2], inside[3])
	region.filter_clip = true
	var sprite := Sprite2D.new()
	sprite.texture = region
	sprite.scale = Vector2.ONE * CAN_HEIGHT / float(inside[3])
	sprite.hide()
	# 和近戰武器同一個位置：在手臂前面、握拳的手指後面。
	var rig := (_player._visual as PlayerVisual).rig
	var hand := rig.find_children("hand_front", "Sprite2D", true, false)
	sprite.z_index = (hand[0] as CanvasItem).z_index if not hand.is_empty() else 10
	rig.add_child(sprite)
	rig.move_child(sprite, 0)
	return sprite


## 架上只剩 left 罐：其他格子抄同一層原本就空著的那一格，價錢燈也跟著變紅。
func _show_stock() -> void:
	_prop.redraw_art("#%d" % left, func(image: Image) -> void:
		var source := image.duplicate() as Image
		var shown: Array = (_table["cans"] as Array).slice((_table["cans"] as Array).size() - left)
		for row in (_table["rows"] as Array).size():
			for column in (_table["columns"] as Array).size():
				if not shown.any(func(at: Array) -> bool: return int(at[0]) == row and int(at[1]) == column):
					image.blit_rect(source, _cell(row, int(_table["empty"][row])), _cell(row, column).position))
	if left <= 0:
		var impact := _prop.get_node_or_null(^"PropImpact") as PropImpact
		if impact != null:
			impact.go_dark()
		else:
			_prop.put_out()


func state_key() -> String:
	return "drinks:%d,%d" % [roundi(_prop.home.x), roundi(_prop.home.y)]


func capture_state() -> Variant:
	return left


func restore_state(saved: Variant) -> void:
	if saved is int or saved is float:
		left = clampi(int(saved), 0, (_table["cans"] as Array).size())
		_show_stock()
