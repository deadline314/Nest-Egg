class_name MeleeHeld
extends Node2D
## 手上的近戰武器（NE-275）：握在拳頭裡、有自己的重量。
##
## 握：握把對在掌心（骨架的握點），這個節點排在前手的後面、手臂的前面，所以握拳的手指會蓋在握把上。
## 拿：不出招時每把武器有自己的拿法（朝哪裡、跟著手臂晃多少），不是筆直沿著前臂垂下來；
##     尖端與握把尾端都不會低於腳下的地面，太低就把武器抬起來，鞭子的細線只畫到地面為止。
## 揮：出招時武器的方向以前臂為準，但不是和前臂綁死——武器的角度用一個有阻尼的彈簧去追目標：
##     手臂突然加速時刀尖落在後面（拖曳），手臂停下時多甩過去一點再回來（跟隨）。重的武器彈簧軟、拖得多。
## 每把武器的數字在 data/weapon_art/melee.json 的 hold（見 MeleeArt.hold_spec）；沒寫的武器用下面的預設。
## 鞭類武器（NE-276）：握把照上面的方式握，鞭身是一條一直在模擬的軟繩（SoftWhip），從握把的出線口接出去；
##     出招時不換畫法，只給鞭梢一個沿著招式路徑走的目標點去拉它。
##
## 發布當格可見輪廓與前後格掃掠供近戰模組判斷接觸；招式窗口、射程與傷害仍由模組的資料控制。

## 預設拿法（朝右時的角度，弧度；0 是水平朝前、正的是往下）。second 是另一隻手握在離握把多遠的地方（世界像素，0＝單手）；
## give 是刺進身體時柄可以在手裡往後滑多少，不夠的由手臂往回收。
const DEFAULT := {"carry": 0.5, "couple": 0.3, "freq": 8.0, "damp": 0.6, "lag": 0.5, "swing": 0.0, "second": 0.0, "give": 0.0}
## 尖端離地面至少留這麼多（世界像素）。
const FLOOR_MARGIN := 1.5
## 出招時武器最低的角最多陷進地面幾像素。
const SWING_SINK := 2.0
## 躍起再扎下來的招式：看得到的刃尖要插進地裡這麼多（打得到的長度比圖長一成多，另外補回來）。
const PLANT_SINK := 8.0
## 彈簧每一小步最多走多少相位（弧度）。
const SPRING_STEP := 0.25
## 進出招式時「拿法」與「跟著前臂」之間的過渡速度（每秒）。
const BLEND_SPEED := 14.0
## 整條鞭子是武器標示長度的幾倍：拿在手上就這麼長，不收不放（NE-653），平常拖在地上。
const WHIP_LENGTH := 1.24
## 招式一開始，鞭梢的目標點離出線口多遠（像素）。
const WHIP_HANG := 30.0
## 鞭身發光的上限（鞭身會甩過主角的頭頂，太亮會讓頭部的全白比例超標）。
const WHIP_GLOW_MAX := 1.3
## 出招時鞭梢的目標點繞一圈的角度（朝右空間，弧度；正的是往下）：從垂著、往後、過頭頂、到前方。
const WHIP_SWEEP_FROM := PI * 0.5
const WHIP_SWEEP_TO := TAU
## 往後帶到哪裡（身後略高）、在前搖的哪個比例帶到、帶到時鞭梢離手多遠（佔要打的距離）。
const WHIP_SWEEP_BACK := PI * 1.15
const WHIP_SWEEP_UNDER := PI * 0.8
const WHIP_BACK_AT := 0.45
const WHIP_BACK_SHARE := 0.62
## 鞭梢的拉力（每個小步往目標靠近的比例）：往後帶時輕、甩出去到出招時重。
const WHIP_PULL_BACK := 0.08
const WHIP_PULL_THROW := 0.24
## 從頭頂甩的招式，目標點在前搖的幾倍時間才到最遠點：大於 1 就是出招那一刻還在往前甩，鞭梢最快的一格落在打出去的時候，
## 不是越過頭頂的時候（NE-533）。
const WHIP_ARRIVE := 1.3
const WHIP_OVER_LIFT := 0.06  # 從頭頂帶過去時離手遠一點，鞭身才撐得開，不會在頭上打結
const WHIP_IN_FRONT := 0.5  # 鞭梢往前的距離超過高低差的幾成，算還在前面
const WHIP_SIDE_LIFT := 0.13  # whip_arc "side" 經過身旁時稍微抬高，鞭身才不會在原地對折
## 招式進度裡「往後帶」結束、開始甩出去的時間點（前搖佔 0～0.4，出招 0.4～0.7）。
const WHIP_THROW_AT := 0.16
const WHIP_ACTIVE_FROM := 0.4
## 用鞭子格擋：鞭梢繞著握把轉圈的半徑、每秒幾弧度、拉力；完美格擋的反擊圈放大幾倍。
const WHIP_LASH_REACH := 60.0
const WHIP_LASH_BY := 0.4  # 前幾成的時間就甩到底，剩下的停在那裡
const WHIP_LASH_PULL := 0.42
## 子彈碰到鞭身的那條線：離出線口多遠、上下各多長；捲住之後就在這裡繞半圈。
const WHIP_CATCH_AHEAD := 26.0
const WHIP_CATCH_HALF := 18.0
const WHIP_THROW_REACH := 74.0
## 捲住東西時：多用力黏著；纏在上面幾圈。
const WHIP_GRIP_PULL := 0.9
const WHIP_COILS := 3
const WHIP_COIL_NEAR := 5.0  # 鞭梢真的到了才畫圈
## 反擊的前幾成繞完半圈、到第幾成甩到最遠；圓心在胸口前面多遠。
const WHIP_CIRCLE_BY := 0.45
const WHIP_THROWN_BY := 0.75
const WHIP_CIRCLE_AHEAD := 42.0
const WHIP_CIRCLE_UP := 0.85  # 圓心在幾成身高：她繞圈時壓得很低，再低子彈會碰到地板
const WHIP_CIRCLE_HALF := 14.0
const WHIP_ACTIVE_TO := 0.7
const WHIP_HOLD_FROM := 0.45  # 甩到底之後鞭身停一拍（吃掉慣性），鞭梢才不會彈回來像又甩了一次
const WHIP_HOLD_DRAG := 0.3
## 前手沿著桿子滑過去多快（世界像素／秒）。
const SLIDE_SPEED := 260.0
const GUARD_TURN := 42.0  ## 舉起來格擋時最多轉多快（弧度／秒）：從垂著的姿勢架起來也要看得到刀經過的路，不能跳過去。
## 雙手招式時後手離前手至少多遠（世界像素，一個拳頭）。
const SECOND_MIN := 5.0
const SECOND_SLIDE := 2.5
## 後手握在桿尾那一段時，離桿的末端至少留多少（世界像素）。
const SECOND_TAIL_MARGIN := 2.0
## 握把很短的武器（長刀）做雙手招式時，後手疊在前手後面這麼遠（世界像素）。
const SECOND_STACKED := -2.5
const SECOND_STEP := 0.5
## 搆不到的點的懲罰（比任何搆得到的點都差）。
const OUT_OF_REACH := 1000.0

## 這一個物理影格武器轉了多少（弧度）。
var turned := 0.0
## 招式裡自己轉身（NE-653）：武器比胸口多轉了多少（弧度）；角度照沒轉來算，畫的時候才收短。
var turn := 0.0
## 平常畫在哪一層（和前手同一層）。
var layer := 0:
	set(value):
		layer = value
		z_index = value
## 前手現在該沿著桿子往刃尖的方向移幾像素（MeleeMove 的 slide）。
var slide := 0.0
## 錘頭被活塞推出去幾像素（外觀資料的 hold.ram 寫了活塞與錘頭在圖上的哪裡才會動）。
var ram := 0.0
var _contact_sweep = preload("res://core/melee_contact_sweep.gd").new()

## 武器正從身體後面經過（招式的 behind）。
var behind := false
var _visual: PlayerVisual
## 轉身到正面時武器在畫面上至少還有這麼長（比例）。
const TURN_MIN_LENGTH := 0.3
const SPIN_LAYER_FROM := 0.3
const SPIN_IN_FRONT := 6

var _weapon: WeaponData
var _spec: Dictionary = DEFAULT
## 掌心到兩端多遠；手沿著桿子移的時候跟著變。
var _tip := 0.0
var _butt := 0.0
var _slide := 0.0
## 武器最粗的地方的一半（錘頭很厚：中心線在地面以上不夠，整個錘頭都要在地面以上）。
var _half_width := 0.0
## 朝右空間裡武器現在的角度與角速度。
var _angle := 0.0
var _speed := 0.0
var _swing_blend := 0.0
var _facing := 0
var _settled := false
var _second_along := NAN
var _origin := Vector2.ZERO
var _direction := Vector2.RIGHT
var _reach := -1.0
## 轉身途中武器朝鏡頭，畫面上變短的比例。
var _shortened := 1.0
var _whip_waits := false
var _whip_from := Vector2.ZERO  # 蓄力開始時鞭梢在哪個方向（面向右算）、多遠
var _from_front := false  # 這一次蓄力開始時鞭梢在前面
var _windup_of: Dictionary
var _windup_at := 0.0
var _lash_from := Vector2.ZERO
## 鞭梢現在纏在哪裡（世界座標）；沒纏住東西是 INF。
var _coil := Vector2.INF
var _ground_ray := PhysicsRayQueryParameters2D.new()
var _coil_axis := Vector2.RIGHT
var _shown := false
var _whip: SoftWhip
var _base_sprite: ReflectiveBase
var _base_scale := Vector2.ONE
var _emission: Emission
## 活塞與錘頭：錘頭推出去時才從整支武器的圖分開畫。
var _ram_rod: Sprite2D
var _ram_head: Sprite2D
## 刺中之後插在誰身上（NE-677）；伸進身體的那一截另外用一張圖畫，排在那個人後面。
var _bite := MeleeBite.new()
var _buried: ReflectiveBase
var _buried_glow: Emission
var _split := false
var _shown_tip := INF
## 轉身橫斬的熱痕畫在身體前面幾層（零件是 1～10）。
const WAKE_IN_FRONT := 12
## 刀背散熱孔燒到第幾格（0～1，NE-655）：連段每多一下多亮幾格，收尾之後一口氣散掉。只有外觀資料寫了 vents（孔在圖上從哪到哪，比例）的武器有。
var _heat := 0.0
var _vent_left := 0.0
const HEAT_UP := 7.0
const HEAT_DOWN := 0.9
## 沒燒到的孔平常只有一點暗紅；燒到的亮度。
const VENT_COLD := 0.12
const VENT_HOT := 1.5
const VENT_SECONDS := 0.42
const VENT_EVERY := 0.05
## 往身體前面多留這麼多給後面那一截畫，斜斜的身體邊緣才不會露出切口（世界像素）。
const BURY_EARLY := 4.0


## A real Sprite transform supplies the normal basis. The parent draws only glow.
class ReflectiveBase extends Sprite2D:
	var held: MeleeHeld

	func _draw() -> void:
		if texture == null and held._shown and held._weapon != null:
			var inverse := global_transform.affine_inverse()
			MeleeArt.draw(self, inverse * held._origin, inverse.basis_xform(held._direction).normalized(), held._weapon, 1.0, 1.0, held._reach, MeleeArt.REFLECTIVE)


## 刃上的光：自己帶著武器的變換，和刀身一起被內插；畫在父節點上會比刀身快一格，揮快時光和刀分家。
class Emission extends Node2D:
	var held: MeleeHeld
	var part := Vector2(0.0, 1.0)

	func _draw() -> void:
		if not held._shown or held._weapon == null or held._draws_whip():
			return
		var vents := held._vents()
		if vents.y > 0.0:
			var lit := lerpf(vents.x, vents.y, held._heat)
			for band: Vector3 in [Vector3(part.x, minf(part.y, lit), VENT_HOT), Vector3(maxf(part.x, lit), part.y, VENT_COLD)]:
				if band.y > band.x:
					MeleeArt.draw(self, Vector2.ZERO, Vector2.RIGHT, held._weapon, band.z, 1.0, held._reach, MeleeArt.EMISSION, Vector2(band.x, band.y))
		else:
			MeleeArt.draw(self, Vector2.ZERO, Vector2.RIGHT, held._weapon, held._glow(), 1.0, held._reach, MeleeArt.EMISSION, part)


func setup(visual: PlayerVisual) -> void:
	_visual = visual
	LightKit.mark_emissive(self)
	_base_sprite = _add_base("ReflectiveBase")
	for part_name: String in ["RamRod", "RamHead"]:
		var part := Sprite2D.new()
		part.name = part_name
		part.centered = false
		part.region_enabled = true
		part.visible = false
		part.show_behind_parent = part_name == "RamRod"
		part.use_parent_material = true
		_base_sprite.add_child(part)
	_ram_rod = _base_sprite.get_node("RamRod")
	_ram_head = _base_sprite.get_node("RamHead")
	_emission = _add_emission("Emission")
	_buried = _add_base("Buried")
	_buried_glow = _add_emission("BuriedGlow")
	for piece: Node2D in [_buried, _buried_glow]:
		piece.z_as_relative = false
		piece.modulate.a = 0.0  # 不用 visible：隱藏的節點不會跟著重設內插，開始畫的第一格會落在別的地方
	_buried.region_enabled = true


func _add_base(title: String) -> ReflectiveBase:
	var sprite := ReflectiveBase.new()
	sprite.name = title
	sprite.held = self
	sprite.centered = false
	sprite.show_behind_parent = true
	add_child(sprite)
	_visual.rig.bind_attachment(sprite)
	return sprite


func _add_emission(title: String) -> Emission:
	var glow := Emission.new()
	glow.name = title
	glow.held = self
	LightKit.mark_emissive(glow)
	add_child(glow)
	return glow


## 每個物理影格在骨架動完之後呼叫：更新握點、武器的角度與要不要畫。
func update(delta: float, path: PackedFloat32Array, path_weight := 1.0, ready_angle := NAN) -> void:
	_shown = _visual.shows_melee_weapon()
	visible = _shown
	if not _shown:
		_contact_sweep.clear()
		_bite.clear()
		_settled = false
		if _whip != null:
			_whip.clear()
		return
	var player := _visual.player
	var rig := _visual.rig
	var weapon := player.loadout.active_weapon()
	if weapon != _weapon:
		_adopt(weapon)
	_shift_grip(move_toward(_slide, slide, SLIDE_SPEED * delta) if _settled else slide)
	var hand := rig.bone(&"hand_front")
	var forearm := rig.bone(&"arm_front_lower")
	_origin = hand.global_transform * rig.hand_grip_offset(&"hand_front")
	var facing := 1 if player.facing >= 0 else -1
	var along := hand.global_position - forearm.global_position
	# 一律換到「朝右」的空間裡算角度，朝左時左右對調。
	var arm_angle := Vector2(along.x * facing, along.y).angle()
	var in_move := not player.melee_pose().is_empty()
	var swing_direction := arm_angle
	if not path.is_empty():
		swing_direction = path[0] + path[2]
		_swing_blend = path_weight
	else:
		_swing_blend = move_toward(_swing_blend, 1.0 if in_move else 0.0, delta * BLEND_SPEED)
	var carry := float(_spec["carry"]) + float(_spec["couple"]) * angle_difference(PI * 0.5, arm_angle)
	if is_finite(ready_angle):
		carry = ready_angle
	var target := lerp_angle(carry, swing_direction + float(_spec["swing"]), smoothstep(0.0, 1.0, _swing_blend))
	var fresh := not _settled  # 剛拿出來或換了一把
	var before := _angle
	var placed := fresh or facing != _facing
	if placed:
		_second_along = NAN
		# 剛拿出來、或轉身：直接到位，不要掃過半圈。
		_angle = target
		_speed = 0.0
		_settled = true
		_facing = facing
	elif turn != 0.0:
		_angle = wrapf(target, -PI, PI)
		_speed = 0.0
	else:
		_follow(target, delta)
		if player.is_blocking:
			_angle = rotate_toward(before, _angle, GUARD_TURN * delta)
	turned = absf(angle_difference(before, _angle))
	_reach = -1.0
	if _swing_blend < 1.0:
		_keep_above_floor(player.global_position.y - FLOOR_MARGIN)
	elif not _is_whip() and not player.melee.attack.get("aim_follow", false):  # 跟著準星的招式可以從平台往下打
		_stop_at_floor(player.global_position.y + (PLANT_SINK if player.melee.attack.has("hop") else SWING_SINK))
	_point(cos(turn))
	var drawn: Array[Node2D] = [_base_sprite, _emission, _buried, _buried_glow]
	var was: Array[Transform2D] = [_base_sprite.transform, _emission.transform, _buried.transform, _buried_glow.transform]
	_update_base()
	if placed:
		for node in drawn:
			node.reset_physics_interpolation()  # 不從原圖大小內插過來，不然會閃一格巨大的武器
	elif was[0].determinant() * _base_sprite.transform.determinant() < 0.0:
		# 圖上下翻面的那一格：從翻好面的上一格接過來。直接內插會壓扁；直接到位，刀會比手早一格。
		for i in drawn.size():
			var now := drawn[i].transform
			drawn[i].transform = Transform2D(was[i].x, -was[i].y, was[i].origin)
			drawn[i].reset_physics_interpolation()
			drawn[i].transform = now
	if weapon.melee_shape == "whip":
		_whip_waits = rig.turn != null and rig.turn.upper_turning() and not player.melee.is_active()
		if not _whip_waits:
			_step_whip(delta, player, facing)
	elif _whip != null:
		_whip.clear()
	if turn == 0.0:
		_capture_contact()
	_warm(delta)
	queue_redraw()


func _vents() -> Vector2:
	return MeleeArt.art(_weapon).get("vents", Vector2.ZERO)


## 散熱孔跟著連段一格一格燒起來；整套打完、刀收回來之後從孔裡往上冒一陣熱氣，刀跟著涼下來。
func _warm(delta: float) -> void:
	var vents := _vents()
	if vents.y <= 0.0:
		_heat = 0.0
		_vent_left = 0.0
		return
	var melee := _visual.player.melee
	if melee.is_active():
		var done := float(melee.index + 1) / maxi(1, melee.chain.size()) if melee.index >= 0 else 1.0
		_heat = move_toward(_heat, maxf(_heat, done), HEAT_UP * delta)
		_vent_left = VENT_SECONDS if done >= 1.0 and melee.index >= 0 else 0.0
	elif _vent_left <= 0.0:
		_heat = move_toward(_heat, 0.0, HEAT_DOWN * delta)
	else:
		if _vent_left == VENT_SECONDS:
			Sfx.play(&"steam_burst", -20.0)
		var before := _vent_left
		_vent_left -= delta
		if int(before / VENT_EVERY) != int(_vent_left / VENT_EVERY):
			_let_heat_out(vents)


## 一口熱氣：貼著刀背冒出來，往上散掉。
func _let_heat_out(vents: Vector2) -> void:
	var field := Fx.sprites()
	if field == null or LightQuality.tier() == LightQuality.Tier.LOW:
		return
	var along := lerpf(vents.x, vents.y, randf()) * _base_length() - (MeleeArt.art(_weapon)["grip"] as Vector2).x
	field.emit(&"smoke", _art_origin() + _direction * along * _shortened, Vector2(randf_range(-4.0, 4.0), randf_range(-30.0, -18.0)), randf_range(0.5, 0.8), 2.0, randf_range(8.0, 13.0),
			SpriteField.premultiplied(Color(1.0, 0.97, 1.0), 0.5), SpriteField.premultiplied(Color(0.9, 0.9, 1.0), 0.0), randf() * TAU, randf_range(-0.8, 0.8), -6.0, 1.2)


func _base_length() -> float:
	return (MeleeArt.art(_weapon)["size"] as Vector2).x


## 前手沿著桿子移動：掌心還在手裡，桿子往後退 to 像素。
func _shift_grip(to: float) -> void:
	var by := to - _slide
	_slide = to
	_tip -= by
	_butt += by


## 後手離前手最遠多遠：前手往前移時跟著往前握，最遠到柄的盡頭（hold.shaft，沒寫就是平常握的地方）。
func _second_reach() -> float:
	return minf(float(_spec["second"]), float(_spec.get("shaft", _spec["second"])) - _slide)


## 圖的握把（沒有移手時就是掌心）在哪裡（世界座標）。
func _art_origin() -> Vector2:
	return _origin - _direction * _slide * _shortened


## 照角度與橫向比例（轉身時收短，負的＝換邊）算出畫面上的指向與長度。
func _point(width: float) -> void:
	var seen := Vector2(cos(_angle) * width, sin(_angle))
	_shortened = 1.0 if width == 1.0 else maxf(seen.length(), TURN_MIN_LENGTH)
	_direction = (seen.normalized() if seen.length() > 0.05 else Vector2.DOWN) * Vector2(_facing, 1.0)


## 轉身途中（NE-590）武器跟著畫面上的手：指向依上半身的轉角收短、換邊。角度的紀錄不變，下一格照常算。
func follow_turn(delta: float) -> void:
	var rig := _visual.rig
	if _shown and rig.turn != null and (rig.turn.upper_width() < 1.0 or rig.turn.upper_tilt() != 0.0 or turn != 0.0):
		_origin = rig.bone(&"hand_front").global_transform * rig.hand_grip_offset(&"hand_front")
		_point(cos(rig.turn.upper_angle() + turn))
		_direction = _direction.rotated(rig.turn.upper_tilt() * rig.facing)
		_update_base()
		queue_redraw()
	z_index = layer + (-RigTurn.BEHIND_BODY if behind else _turned_layer(rig.turn))
	if _whip_waits:
		_whip_waits = false
		_step_whip(delta, _visual.player, _facing)
	if turn != 0.0:
		_capture_contact()  # 招式裡整圈轉身：照轉完的樣子，看得到的武器掃到哪裡就打到哪裡


func _capture_contact() -> void:
	if _visual.player.melee.is_active():
		_contact_sweep.capture(_weapon, draw_transform(), _facing, _whip, global_transform, _visual.player.melee.set_in_use.contact_span(_visual.player.melee.attack))
	else:
		_contact_sweep.clear()


## 招式裡整圈轉身時，手在胸前：背對鏡頭就被身體擋住，正面就在身體前面。
func _turned_layer(rig_turn: RigTurn) -> int:
	if rig_turn == null or not rig_turn.is_spinning():
		return 0
	if rig_turn.faces_away():
		return -RigTurn.BEHIND_BODY
	return SPIN_IN_FRONT if sin(rig_turn.upper_angle()) > SPIN_LAYER_FROM else 0


## 這把武器的軟鞭身（不是鞭類或還沒拿出來時是 null 或還沒垂好）。
func whip() -> SoftWhip:
	return _whip


## 鞭身的一步：握把釘在出線口；出招時鞭梢的目標點從垂著的位置往後、過頭頂、到招式的最遠點，拉力隨進度加重，收招放開。
func _step_whip(delta: float, player: Player, facing: int) -> void:
	if _whip == null:
		_whip = SoftWhip.new()
	_whip.floor_y = _ground_under(player) - 0.5
	var nozzle := _origin + _direction * _tip
	var rope := _weapon.melee_length * WHIP_LENGTH
	var target := nozzle
	var pull := 0.0
	var guard := player.melee.guard
	_coil = Vector2.INF
	_whip.smear(guard.part == MeleeGuard.Part.COUNTER)
	if guard.is_shown() and guard.part != MeleeGuard.Part.LOWER:
		var at := _lash_point(guard, nozzle, player, facing)
		if _coil.is_finite():
			_whip.step(delta, nozzle, _direction, rope, at, WHIP_GRIP_PULL, WHIP_HOLD_DRAG, true)
			return
		var still := guard.part == MeleeGuard.Part.RAISE and guard.progress > MeleeGuard.RAISED * WHIP_LASH_BY
		_whip.step(delta, nozzle, _direction, rope, at, WHIP_LASH_PULL, WHIP_HOLD_DRAG if still or guard.part == MeleeGuard.Part.COUNTER else 0.0)
		return
	var progress := player.melee_pose_progress() if not player.melee_pose().is_empty() else -1.0
	var swinging_back := false
	if player.whip_catch.is_wrapped():  # 捲住了：繃在兩個人中間
		_strain(delta, player.whip_catch)
		return
	if progress >= 0.0 and progress < WHIP_ACTIVE_TO and not player._melee_attack.get("yank", false):
		var attack: Dictionary = player._melee_attack
		var aim: Vector2 = player._melee_direction(attack)
		var chest := player.global_position + Vector2(0.0, -Player.BODY_SIZE.y * 0.55)
		var reach_point := chest + aim * float(attack["range"])
		reach_point.y = minf(reach_point.y, _whip.floor_y)  # 往下瞄時鞭梢落在地上，不往地裡拉
		var full := nozzle.distance_to(reach_point)
		var aim_angle := Vector2(aim.x * facing, aim.y).angle()
		var again := _again(attack, progress)
		if again >= 0.0:
			# 第二下：從最遠點往下繞回身後，再從下方抽出去，和第一下在身前交叉。
			swinging_back = true
			var back := smoothstep(0.0, WHIP_BACK_AT, again)
			var out := smoothstep(WHIP_BACK_AT, 1.0, again)
			var turn := lerpf(lerpf(aim_angle, WHIP_SWEEP_UNDER, back), aim_angle, out)
			target = nozzle + Vector2(cos(turn) * facing, sin(turn)) * full * lerpf(lerpf(1.0, WHIP_BACK_SHARE, back), 1.0, out * out)
			pull = WHIP_PULL_THROW
		elif progress >= WHIP_ACTIVE_FROM:
			target = reach_point
			pull = WHIP_PULL_THROW
		else:
			# 目標點：先往後帶（垂著 → 身後略高，半徑短，鞭身拖在身後），再甩出去（過頭頂到前方，半徑最後才放長到要打的距離）。
			# 以前半徑和角度一起放長，經過頭頂時鞭身整條豎直衝上天（NE-533）。
			var u := progress / WHIP_ACTIVE_FROM
			var back := smoothstep(0.0, WHIP_BACK_AT, u)
			# 招式資料 whip_arc "under"（反手）：往後帶到身後低處，再從下方甩到前方；預設 "over" 從頭頂甩。
			# 從下方甩的路比較短，目標點到前搖結束才到位，鞭梢才不會在出招前就甩直。
			var way := str(attack.get("whip_arc", "over"))
			var under := way == "under"
			var tip_at := (_whip.tip() - nozzle) * Vector2(facing, 1.0)
			if _windup_of != player._melee_attack or progress < _windup_at:  # 鞭梢還在前面：從頭頂帶到背後。從下面繞的話，鞭身會在她面前包成一個圈
				_from_front = not under and tip_at.x > absf(tip_at.y) * WHIP_IN_FRONT
				_windup_of = player._melee_attack
				_whip_from = Vector2(WHIP_SWEEP_FROM, WHIP_HANG) if under else Vector2(wrapf(tip_at.angle(), -PI * 0.5, PI * 1.5), clampf(tip_at.length(), WHIP_HANG, full))
			_windup_at = progress
			var start := _whip_from.x  # 從鞭梢現在的地方開始帶，不然第一格會先往手上縮
			var behind := WHIP_SWEEP_BACK - TAU if _from_front else WHIP_SWEEP_BACK
			var throw := smoothstep(WHIP_BACK_AT, WHIP_ARRIVE if way == "over" else 1.0, u)
			var sweep := lerpf(lerpf(start, WHIP_SWEEP_UNDER if under else behind, back),
					aim_angle if under else WHIP_SWEEP_TO + aim_angle - (TAU if _from_front else 0.0), throw)
			if way == "side":  # 平著從身後直直抽到前面，不繞圈
				sweep = lerpf(start, behind, back)
			var radius := lerpf(lerpf(_whip_from.y, full * WHIP_BACK_SHARE, back) + (sin(back * PI) * full * WHIP_OVER_LIFT if _from_front else 0.0), full, throw * throw * throw)
			target = nozzle + Vector2(cos(sweep) * facing, sin(sweep)) * radius
			if way == "side":
				target = (nozzle + Vector2(cos(sweep) * facing, sin(sweep)) * lerpf(_whip_from.y, full * WHIP_BACK_SHARE, back)).lerp(reach_point, throw * throw)
				target.y -= sin(throw * PI) * full * WHIP_SIDE_LIFT
			pull = WHIP_PULL_BACK if u < WHIP_THROW_AT / WHIP_ACTIVE_FROM else lerpf(WHIP_PULL_BACK, WHIP_PULL_THROW,
					smoothstep(WHIP_THROW_AT / WHIP_ACTIVE_FROM, 1.0, u))
	var held: bool = progress >= WHIP_HOLD_FROM and progress < WHIP_ACTIVE_TO and not swinging_back and not player._melee_attack.get("yank", false)  # 拉完放手就讓它掉下去
	_whip.step(delta, nozzle, _direction, rope, target, pull, WHIP_HOLD_DRAG if held else 0.0)


## 她腳下的地面。跳起來時要往下找，不能拿腳底當地面：鞭子會平躺在半空中。
func _ground_under(player: Player) -> float:
	if player.is_on_floor():
		return player.global_position.y
	_ground_ray.from = player.global_position
	_ground_ray.to = player.global_position + Vector2(0.0, _weapon.melee_length * WHIP_LENGTH)  # 比鞭子還低的地面碰不到，不用找
	_ground_ray.collision_mask = Layers.SOLID
	var hit := player.get_world_2d().direct_space_state.intersect_ray(_ground_ray)
	return float(hit["position"].y) if not hit.is_empty() else _ground_ray.to.y


## 鞭身繃在握把和捲住的地方之間。
func _strain(delta: float, holding: WhipCatch) -> void:
	var nozzle := _origin + _direction * _tip
	_coil = holding.snag_point()
	_coil_axis = holding.snag_axis()
	_whip.step(delta, nozzle, _direction, _weapon.melee_length * WHIP_LENGTH, _coil, WHIP_GRIP_PULL, WHIP_HOLD_DRAG, true)


## 命中停頓中（Fx 每個畫面影格）：被捲住的人已經開始變姿勢，鞭子跟著他，圈不會留在半空。
func present_frozen(delta: float, holding: WhipCatch) -> void:
	if _shown and _draws_whip() and holding.is_wrapped():
		_strain(delta, holding)
		queue_redraw()


## 有兩段判定的招式：第一段結束到第二段開始之間走到哪裡（0～1）；不在這一段是 -1。
func _again(attack: Dictionary, progress: float) -> float:
	var hits := MeleeMove.hits(attack)
	if hits.size() < 2 or progress < WHIP_ACTIVE_FROM:
		return -1.0
	var u := inverse_lerp(float(hits[0]["at"]) + float(hits[0]["length"]), float(hits[1]["at"]), (progress - WHIP_ACTIVE_FROM) / (WHIP_ACTIVE_TO - WHIP_ACTIVE_FROM) * float(attack["active"]))
	return u if u >= 0.0 and u < 1.0 else -1.0


## 格擋的那一鞭鞭梢該在哪（NE-654）：甩直 → 捲住後繞半圈（人的話黏在他身上往回拉）→ 順勢丟出去。
func _lash_point(guard: MeleeGuard, nozzle: Vector2, player: Player, facing: int) -> Vector2:
	var aim := player.aim_dir
	if guard.part != MeleeGuard.Part.COUNTER:
		var out := minf(guard.progress / (MeleeGuard.RAISED * WHIP_LASH_BY), 1.0)
		var angle := lerp_angle(PI * 0.5, Vector2(aim.x * facing, aim.y).angle(), 1.0 - (1.0 - out) * (1.0 - out))
		_lash_from = nozzle + Vector2(cos(angle) * facing, sin(angle)) * lerpf(WHIP_HANG, WHIP_LASH_REACH, out * out)
		return _lash_from
	var u := inverse_lerp(MeleeGuard.STRUCK, MeleeGuard.COUNTER, guard.progress)
	if is_instance_valid(player.whip_catch.snagged):  # 捲到人：黏在他手上往回扯，扯完就鬆開垂下來
		if u >= WhipCatch.THROW_AT:
			return _lash_from.lerp(nozzle + Vector2(facing * 14.0, 30.0), 0.2)
		_coil = player.whip_catch.snag_point()
		_coil_axis = player.whip_catch.snag_axis()
		_lash_from = _coil
		return _coil
	if u < WhipCatch.THROW_AT:
		# 圓心在胸前固定的地方：手會壓得很低，跟著手的話子彈會被甩到地板上。
		var half := minf(u / WHIP_CIRCLE_BY, 1.0)
		var turn := -PI * 0.5 - PI * half * half * (3.0 - 2.0 * half)
		var middle := player.global_position + Vector2(0.0, -Player.BODY_SIZE.y * WHIP_CIRCLE_UP) + aim * WHIP_CIRCLE_AHEAD
		var circle := middle + Vector2(cos(turn) * facing, sin(turn)) * WHIP_CIRCLE_HALF
		_lash_from = _lash_from.lerp(circle, minf(half * 4.0, 1.0))
		if u < WHIP_CIRCLE_BY:
			return _lash_from
	var thrown := clampf(inverse_lerp(WHIP_CIRCLE_BY, WHIP_THROWN_BY, u), 0.0, 1.0)
	return _lash_from.lerp(nozzle + aim * WHIP_THROW_REACH, thrown * thrown * (3.0 - 2.0 * thrown))


## 雙手武器另一隻手要握的地方（世界座標）；現在沒有在畫、或單手武器不在做雙手招式時回傳 false。
func has_second_grip() -> bool:
	return _shown and _settled and (float(_spec["second"]) != 0.0 or _visual.player.melee.two_handed_now())


## 後手固定握在前手後面多遠（負的，世界像素）；握把上可以滑的武器是 0。
func fixed_second() -> float:
	return minf(0.0, float(_spec.get("second", 0.0)))


func second_grip() -> Vector2:
	if float(_spec["second"]) <= 0.0:
		# 負的＝後手握在前手後面這麼遠的柄上（雙手刀的柄尾）；0＝兩個拳頭疊在一起。
		return _origin + _direction * _shortened * (float(_spec["second"]) if float(_spec["second"]) < 0.0 else SECOND_STACKED)
	return _origin + _direction * _shortened * (_second_along if is_finite(_second_along) else _second_reach())


## 雙手招式時後手在桿上的握點：桿上離 shoulder（後肩）在 [near, far]（手臂搆得到）之內、距離最接近 ideal（手肘自然彎著）的一點；
## 範圍內都沒有點時取離範圍最近的一點（交給手臂 IK 判斷握不握得到）。
## 可以握的地方是前手往刃尖方向「一個拳頭」到外觀資料的 second，以及前手往桿尾方向那一段（長柄的戰戟：刺擊時後手握在桿尾）；
## 握把離桿尾不到兩個拳頭的武器（錘）只有前面那一段。每半個像素試一次（最多幾十次，只在雙手招式時算）。
func second_grip_near(shoulder: Vector2, ideal := 0.0, near := 0.0, far := INF, shaft_side := 0) -> Vector2:
	var second := _second_reach()
	if float(_spec["second"]) <= 0.0:
		return second_grip()
	var best := -SECOND_MIN if shaft_side < 0 else minf(SECOND_MIN, second)
	var best_error := INF
	var tail_end := _butt - SECOND_TAIL_MARGIN
	var s := -tail_end if tail_end >= SECOND_MIN else best
	var has_preference := is_finite(_second_along)
	if has_preference:
		var remembered := s + roundf((_second_along - s) / SECOND_STEP) * SECOND_STEP
		if remembered >= s and remembered <= second + 0.001 and absf(remembered) >= SECOND_MIN - 0.001 \
				and (shaft_side == 0 or signf(remembered) == shaft_side) \
				and absf(remembered - _second_along) <= SECOND_STEP * 0.1:
			var point := _origin + _direction * remembered * _shortened
			var distance := shoulder.distance_to(point)
			# A reachable point this close to the previous grip outranks its neighbours.
			if distance >= near and distance <= far and absf(distance - ideal) < OUT_OF_REACH:
				return point
	while s <= second + 0.001:
		if (shaft_side == 0 or signf(s) == shaft_side) and (absf(s) >= SECOND_MIN - 0.001 or s == minf(SECOND_MIN, second)):
			var distance := shoulder.distance_to(_origin + _direction * s * _shortened)
			var outside := maxf(near - distance, distance - far)
			var error := absf(distance - ideal) if outside <= 0.0 else OUT_OF_REACH + outside
			if outside <= 0.0 and has_preference:
				error = absf(s - _second_along) + absf(distance - ideal) * 0.01
			if error < best_error:
				best_error = error
				best = s
		s += SECOND_STEP
	return _origin + _direction * best * _shortened


## 上一格後手握著的桿上那一點（世界座標）；還沒握過、或握在 shaft_side 指定的另一側時回傳 Vector2.INF。
func remembered_second_grip(shaft_side := 0) -> Vector2:
	if not is_finite(_second_along) or (shaft_side != 0 and signf(_second_along) != shaft_side):
		return Vector2.INF
	return _origin + _direction * _second_along * _shortened


## 後手沿著桿子滑到離前手 along 的地方，一格最多滑 SECOND_SLIDE。
func second_grip_at(along: float) -> Vector2:
	var from := _second_along if is_finite(_second_along) and signf(_second_along) == signf(along) else signf(along) * SECOND_MIN
	return _origin + _direction * move_toward(from, along, SECOND_SLIDE) * _shortened


func remember_second_grip(point: Vector2) -> void:
	_second_along = (point - _origin).dot(_direction) / _shortened


## 武器最遠的一點（世界座標）：刃尖或錘頭；鞭子是鞭梢。量「畫面上的武器打得到多遠」用。
func tip_point() -> Vector2:
	if _whip != null and _whip.is_laid():
		return _whip.tip()
	return draw_transform() * Vector2(_tip + _slide, 0.0)


## 桿尾（世界座標）。
func butt_point() -> Vector2:
	return _origin - _direction * _butt * _shortened


## 這一招打人的那一頭：刃尖，或寫了 butt 的桿尾。
func striking_end(def: Dictionary) -> Vector2:
	return butt_point() if def.get("butt", false) else tip_point()


## 畫面上看到的刃尖（世界座標）。tip_point 是算打得到多遠用的，比圖長一成多；火花、擋子彈要貼著看得到的刀身。
func drawn_tip() -> Vector2:
	return _origin + _direction * reach_of_blade()


## 握把到看得到的刃尖有多長（世界像素）。
func reach_of_blade() -> float:
	return minf(_tip * _shortened, _shown_tip)


## 架著的時候擋得到子彈的那一段（世界座標）：整支武器從柄尾到刃尖；鞭子是身前鞭梢掃過的那一條線；
## 錘頭立在身前當盾的，是錘頭的那一面。
func guard_from() -> Vector2:
	var screen := float(_visual.player.melee.guard.move.get("screen", 0.0))
	if screen > 0.0:
		return _origin + Vector2(0.0, -screen)
	if _shields_with_head():
		return drawn_tip() + _direction.orthogonal() * _half_width
	return drawn_tip() + _catch_line(-1.0) if _is_whip() else butt_point()


func guard_to() -> Vector2:
	var screen := float(_visual.player.melee.guard.move.get("screen", 0.0))
	if screen > 0.0:
		return _origin + Vector2(0.0, screen)
	if _shields_with_head():
		return drawn_tip() - _direction.orthogonal() * _half_width
	return drawn_tip() + _catch_line(1.0) if _is_whip() else drawn_tip()


func _catch_line(side: float) -> Vector2:
	var aim := _visual.player.aim_dir
	return aim * WHIP_CATCH_AHEAD + Vector2.DOWN * WHIP_CATCH_HALF * side


func _shields_with_head() -> bool:
	return _visual.player.melee.guard.is_shown() and _visual.player.melee.guard.move.has("ram")


## 握把的位置與刃尖的方向（世界座標）：origin 是掌心，x 軸指向刃尖。
func hold() -> Transform2D:
	return Transform2D(_direction, _direction.orthogonal(), _origin)


## Exact transform used by MeleeArt.draw, including mirrored artwork and canvas squash.
func draw_transform() -> Transform2D:
	var inverse := global_transform.affine_inverse()
	var along := inverse.basis_xform(_direction).normalized()
	return global_transform * MeleeArt.draw_transform(inverse * _art_origin(), along, not MeleeArt.art(_weapon).is_empty()) * Transform2D(0.0, Vector2(_shortened, 1.0), 0.0, Vector2.ZERO)


## 刺中 body（blocked＝被裝甲擋下）：從這一格起，尖端停在他身上。回傳從哪裡刺進去（世界座標），找不到是 INF 的點。
func stop_in(body: Hurtbox, blocked := false) -> Vector2:
	_bite.take(body, blocked)
	var at := MeleeBite.surface(body, _origin, _direction, _tip * _shortened)
	return _origin + _direction * at if is_finite(at) else Vector2.INF


## 這一格的判定都算完之後呼叫：插在身上的武器退到身體表面，伸進去的那一截排到後面。只改畫面，下一格從骨架重新算起。swinging_on＝已經在演不是刺的招式。
func settle(delta: float, swinging_on := false) -> void:
	if not _shown or _is_whip():
		return
	if swinging_on:
		_bite.let_go()
	_bite.tick(delta, _origin, _direction, _tip * _shortened, _visual.player.melee.is_active())
	var moved := _draw_back(_bite.back) if _bite.back > 0.0 else 0.0
	if moved == 0.0 and not _bite.is_in_body() and not _split:
		return
	_update_base()
	_bury(_bite.enters + moved, _bite.stop + moved)


## 武器沿著柄退 distance；回傳真的退了多少。
func _draw_back(distance: float) -> float:
	var before := _origin
	var slid := minf(distance, float(_spec["give"]))
	var rig := _visual.rig
	if distance - slid > 0.1 and rig.animator != null and rig.animator.pull_front_hand(rig.to_local(_origin - _direction * (distance - slid)), _angle):
		rig.refresh_limbs()
		_origin = rig.bone(&"hand_front").global_transform * rig.hand_grip_offset(&"hand_front")
	_origin -= _direction * slid
	return (before - _origin).dot(_direction)


## 從握把往尖端 from 之後的那一截排到被刺中的人後面，只畫到 to；切口藏在身體裡，看不到。
func _bury(from: float, to: float) -> void:
	var texture := _base_sprite.texture
	var split := texture != null and _bite.is_in_body()
	if split:
		_base_sprite.region_enabled = true  # 每次重放刀身都會關掉（活塞）
	if split != _split:
		_split = split
		_buried.modulate.a = float(split)
		_buried_glow.modulate.a = float(split)
		_emission.part = Vector2(0.0, 1.0)
		if split:
			_buried.texture = texture  # 位置照樣從上一格補間過來：直接到位的話，手還沒到，刀會離開手一格
	_shown_tip = minf(_tip * _shortened, to) if split else INF
	if not split:
		return
	var size := texture.get_size()
	var at := clampf((_butt + (from - BURY_EARLY) / _shortened) / (_butt + _tip), 0.0, 1.0)
	var end := clampf((_butt + to / _shortened) / (_butt + _tip), at, 1.0)
	_base_sprite.region_rect = Rect2(0.0, 0.0, size.x * at, size.y)
	_buried.region_rect = Rect2(size.x * at, 0.0, size.x * (end - at), size.y)
	_buried.offset = _base_sprite.offset + Vector2(size.x * at, 0.0)
	_buried.z_index = _bite.z
	_emission.part.y = at
	_buried_glow.part = Vector2(at, end)
	_buried_glow.z_index = _bite.z
	_buried_glow.queue_redraw()


func contact_sweep() -> RefCounted:
	return _contact_sweep


func contact_point(box: Hurtbox, from_fraction := 0.0, to_fraction := 1.0) -> Vector2:
	return _contact_sweep.contact(box, from_fraction, to_fraction)


## 刀身現在朝哪裡（世界座標，握把到刀尖）。
func blade_direction() -> Vector2:
	return _direction


## 武器現在比「該在的方向」落後多少（弧度，朝右空間；量測與測試用）。
func lag_from(target_angle: float) -> float:
	return angle_difference(target_angle, _angle)


func angle() -> float:
	return _angle if turn == 0.0 else Vector2(cos(_angle) * cos(turn), sin(_angle)).angle()


func _adopt(weapon: WeaponData) -> void:
	_weapon = weapon
	_second_along = NAN
	_spec = DEFAULT.duplicate()
	_spec.merge(MeleeArt.hold_spec(weapon), true)
	var entry := MeleeArt.art(weapon)
	_base_sprite.texture = entry.get("lit_texture")
	if entry.is_empty():
		_tip = weapon.melee_length
		_butt = 5.0
		_half_width = 1.5
		_ram_head.texture = null
	else:
		_base_scale = (entry["size"] as Vector2) / _base_sprite.texture.get_size()
		_base_sprite.offset = -(entry["grip"] as Vector2) / _base_scale
		_tip = float((entry["size"] as Vector2).x) - float((entry["grip"] as Vector2).x)
		_butt = float((entry["grip"] as Vector2).x)
		_half_width = float((entry["size"] as Vector2).y) * 0.5
		_ram_head.texture = _base_sprite.texture if _spec.get("ram") is Array else null
	_slide = 0.0
	_settled = false


func _update_base() -> void:
	var down := Vector2(-_direction.y, _direction.x) * (-1.0 if _direction.x < 0.0 else 1.0)
	_emission.transform = global_transform.affine_inverse() * Transform2D(_direction * _shortened, down, _art_origin())
	_emission.queue_redraw()
	if _base_sprite.texture == null:
		_base_sprite.transform = Transform2D.IDENTITY
		_base_sprite.queue_redraw()
		return
	_base_sprite.transform = global_transform.affine_inverse() * Transform2D(_direction * _base_scale.x * _shortened, down * _base_scale.y, _art_origin())
	_buried.transform = _base_sprite.transform  # 沒畫的時候也跟著：開始畫的那一格才不會從別的地方滑過來
	_buried_glow.transform = _emission.transform
	_show_ram()


## 錘頭推出去：桿子只畫到活塞為止，活塞那一截拉長，錘頭整塊往前移。數字是圖上的橫向像素 [活塞從, 活塞到, 錘頭從]。
func _show_ram() -> void:
	var out := ram > 0.0 and _ram_head.texture != null
	var shown := out and not _ram_head.visible
	_base_sprite.region_enabled = out
	_ram_rod.visible = out
	_ram_head.visible = out
	if not out:
		return
	var cut: Array = _spec["ram"]
	var size := _base_sprite.texture.get_size()
	var push := ram / _base_scale.x
	_ram_rod.self_modulate = _base_sprite.self_modulate
	_ram_head.self_modulate = _base_sprite.self_modulate
	_base_sprite.region_rect = Rect2(0.0, 0.0, float(cut[2]), size.y)
	_ram_head.region_rect = Rect2(float(cut[2]), 0.0, size.x - float(cut[2]), size.y)
	_ram_head.position = _base_sprite.offset + Vector2(float(cut[2]) + push, 0.0)
	_ram_rod.texture = _base_sprite.texture
	_ram_rod.region_rect = Rect2(float(cut[0]), 0.0, float(cut[1]) - float(cut[0]), size.y)
	_ram_rod.position = _base_sprite.offset + Vector2(float(cut[0]), 0.0)
	_ram_rod.scale.x = (float(cut[2]) + push - float(cut[0])) / _ram_rod.region_rect.size.x
	if shown:  # 剛出現的那一格不從原點內插過來，不然錘頭會閃在她手邊
		_ram_head.reset_physics_interpolation()
		_ram_rod.reset_physics_interpolation()


## 軟鞭是直接畫的，不會被插補：畫面更新比物理快時，每個畫面都要照插補的位置重畫。
func _process(_delta: float) -> void:
	if _shown and _whip != null and _whip.is_laid():
		queue_redraw()


## 有阻尼的彈簧：角度追目標；落後超過上限就拉住（不讓刀甩到身體後面去）。
func _follow(target: float, delta: float) -> void:
	var omega := TAU * float(_spec["freq"])
	# 彈簧硬（匕首 14 Hz）時一個物理影格一步會算到發散、每一格左右跳：切成小步，每步不超過 0.25 弧度的相位。
	var steps := maxi(1, ceili(omega * delta / SPRING_STEP))
	var step := delta / float(steps)
	for i in steps:
		var error := angle_difference(_angle, target)
		_speed += (omega * omega * error - 2.0 * float(_spec["damp"]) * omega * _speed) * step
		_angle = wrapf(_angle + _speed * step, -PI, PI)
	var limit := float(_spec["lag"]) * (1.0 - 0.9 * _visual.meeting())  # 接武器的那幾格要馬上到位
	var behind := angle_difference(target, _angle)
	if absf(behind) > limit:
		_angle = wrapf(target + signf(behind) * limit, -PI, PI)
		_speed = 0.0


## 不出招時武器的兩端都要在地面以上：太低就往水平的方向抬；鞭子的細線另外只畫到地面。
func _keep_above_floor(floor_y: float) -> void:
	var room := floor_y - _origin.y - _half_width
	if room <= 0.0:
		return
	var rise := sin(_angle)
	if _tip > 0.0 and rise * _tip > room:
		var limit := asin(clampf(room / _tip, -1.0, 1.0))
		_angle = limit if cos(_angle) >= 0.0 else PI - limit
		_speed = minf(_speed, 0.0) if cos(_angle) >= 0.0 else maxf(_speed, 0.0)
	elif _butt > 0.0 and -rise * _butt > room:
		var limit := -asin(clampf(room / _butt, -1.0, 1.0))
		_angle = limit if cos(_angle) >= 0.0 else -PI - limit
		_speed = 0.0
	if _weapon != null and _weapon.melee_shape == "whip" and sin(_angle) > 0.05:
		_reach = clampf((floor_y - _origin.y - 1.0) / sin(_angle), _tip, _weapon.melee_length)


## 出招時錘頭或刃尖碰到地面就停在地面上（照最低的那個角算），不穿進去。
func _stop_at_floor(floor_y: float) -> void:
	var room := (floor_y - _origin.y) / absf(global_transform.get_scale().y)
	if room <= 0.0 or _tip * sin(_angle) + _half_width * absf(cos(_angle)) <= room:
		return
	var limit := asin(clampf(room / Vector2(_tip, _half_width).length(), -1.0, 1.0)) - atan2(_half_width, _tip)
	_angle = limit if cos(_angle) >= 0.0 else PI - limit


## 命中頓幀：這一格的鞭子在定住之前就畫好了（畫在兩格之間），身體卻停在這一格的終點，所以定住時重畫一次。
func _notification(what: int) -> void:
	if what == NOTIFICATION_DISABLED:
		queue_redraw()


## 這裡只畫軟鞭（握把是圖，鞭身自己畫）；其他武器的光在 Emission，刀身在 ReflectiveBase。
func _draw() -> void:
	if not _shown or _weapon == null or not _draws_whip():
		return
	var inverse := global_transform.affine_inverse()
	inverse.origin += inverse.basis_xform(_visual.drawn_offset())
	MeleeArt.draw(self, inverse * _origin, inverse.basis_xform(_direction).normalized(), _weapon, _glow(), 1.0, 0.0, MeleeArt.EMISSION)
	_whip.draw(self, inverse, _weapon.color, minf(_glow(), WHIP_GLOW_MAX), _visual.drawn_fraction())
	if _coil.is_finite() and _whip.held_point().distance_to(_coil) < WHIP_COIL_NEAR:
		_draw_coil(inverse)


## 鞭梢纏在他手上的那幾圈（只畫看得到的那一面），順著他的前臂排。
func _draw_coil(to_local: Transform2D) -> void:
	var along := to_local.basis_xform(_coil_axis)
	var color := LightKit.glow(_weapon.color.lerp(Color.WHITE, 0.3), minf(_glow(), WHIP_GLOW_MAX))
	var ring_size := _visual.player.whip_catch.ring_size()
	var arc := PackedVector2Array()
	arc.resize(7)
	for ring in WHIP_COILS:
		var middle := to_local * _coil + along * (float(ring) - (WHIP_COILS - 1) * 0.5) * 1.3
		for i in arc.size():
			var turn := PI * float(i) / (arc.size() - 1)
			arc[i] = middle + along.orthogonal() * cos(turn) * ring_size.x + along * sin(turn) * ring_size.y
		draw_polyline(arc, SoftWhip.INK, SoftWhip.TIP_WIDTH + SoftWhip.INK_WIDTH)
		draw_polyline(arc, color, SoftWhip.TIP_WIDTH)


func _is_whip() -> bool:
	return _weapon != null and _weapon.melee_shape == "whip"


func _draws_whip() -> bool:
	return _is_whip() and _whip != null and _whip.is_laid()


func _glow() -> float:
	return PlayerVisual.MELEE_GLOW_SWING if _visual.player.is_melee_swinging() else PlayerVisual.MELEE_GLOW
