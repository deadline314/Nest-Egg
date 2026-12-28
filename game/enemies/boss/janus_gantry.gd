class_name JanusGantry
extends Node2D
## 守門人的門禁門架（NE-608）：罩住他的那台機器。這裡管它長什麼樣子、橫桿與盾架抬到哪裡、擋不擋人；
## 什麼時候抬、部位壞了會怎樣由 JanusBoss 決定。原點是他腳下的地面，面向右為準，翻面由 facing 決定。
## 後面那層（柱子、底盤、兩側夾臂、椅子）畫在他身後，前面那層（鏈條與配重、拉桿、盾架、橫桿、掃描臂）畫在他身前。
## 每個零件的位置先由 _place() 算進 parts，畫圖照著 parts 畫，接點的測試（JanusJointChecks）也量同一份。
## 圖由 art_src/weapons/janus_gantry/ 的 build_machine.py（門架與會動的節）、build_chain.py（鏈條、拉桿，NE-692）產生。

const ART := "res://art/weapons/janus_gantry/%s.png"
## 圖的密度：每個世界像素八個圖像素。
const DENSITY := 0.125
const HALF := 38.0
const TOP := 116.0
const ROLL_HOME_WAIT := 1.7
const ROLL_HOME_TIME := 2.6
## 他坐在椅子上時，骨架比地面高、比門架中線往後這麼多。
const SEAT := Vector2(-9.0, -21.0)
## 零件的原點（接在別人身上的那一點）在圖上的像素，和 build_machine.py 印出來的一樣。
const ORIGIN: Dictionary[StringName, Vector2] = {
	&"beam": Vector2(408.0, 44.0), &"hang_outer": Vector2(56.0, 64.0), &"hang_mid": Vector2(28.0, 216.0), &"hang_inner": Vector2(14.0, 216.0),
	&"arm_block": Vector2(46.0, 52.0), &"arm_axle": Vector2(34.0, 34.0), &"arm_outer": Vector2(0.0, 38.0), &"arm_mid": Vector2(192.0, 26.0), &"arm_inner": Vector2(180.0, 59.0),
	&"scan_rail": Vector2(38.0, 424.0), &"scan_block": Vector2(56.0, 56.0), &"bar_seat": Vector2(120.0, 48.0), &"shield_shoe": Vector2(64.0, 23.0), &"gland": Vector2(11.0, 18.0)}
const BAR_PIVOT := Vector2(37.0, -34.0)
const BAR_LENGTH := 78.0
## 掃描臂的滑座夾在前柱的滑軌上，沿著軌上下滑，永遠水平伸著；從轉軸到鏡頭這麼長。
const ARM_X := 27.5
const ARM_LENGTH := 35.0
## 平常不用時停在這麼高。
const ARM_HOME := 44.0
const SHIELD_AT := Vector2(41.0, 0.0)
## 盾架靠上下兩個夾座抱著前柱滑（離盾架底邊的位置）；掉了一根螺栓就以下面那個為軸歪著。
const SHIELD_SHOES: Array[Vector2] = [Vector2(-6.2, -14.4), Vector2(-6.2, -37.9)]
const HATCH_AT := Vector2(-29.0, -63.0)
const SHEET_AT := Vector2(-3.6, -48.0)
const LUNCH_AT := Vector2(-10.5, -42.5)
## 頂梁上的接線盒：通訊器坐在上面，扯掉以後三條線從盒子上的線頭垂下來（每條的根部、線頭落點）。
const COMM_AT := Vector2(-4.0, -TOP - 5.4)
const WIRES: Array[Array] = [[Vector2(-10.0, -121.6), Vector2(-15.0, -111.0)], [Vector2(-4.0, -121.6), Vector2(1.5, -106.0)], [Vector2(1.5, -121.6), Vector2(12.0, -112.0)]]
const LIFT := 62.0
const ARM_SPEED := 90.0
const SAG := 0.13
## 門架圖從這一列分成兩截：上面是柱子與頂梁，起步煞車時整個前後晃；下面是底盤與柱腳的座，一直貼著軌道。
const SPLIT := 838.0
## 兩根柱子和椅子的撐腳往下插進座裡一截，車身晃的時候接縫不會露出來（圖上從第幾像素、多寬）。
const LEGS: Array[Vector2] = [Vector2(104.0, 83.0), Vector2(202.0, 17.0), Vector2(558.0, 74.0)]
const LEG_LENGTH := 26.0
## 椅子單獨一張：夾臂從它後面過去。
const SEAT_ORIGIN := Vector2(304.0, 928.0)
const PITCH_PIVOT := Vector2(0.0, -17.0)
const WHEELS: Array[float] = [-25.2, -12.1, 11.75, 24.9]
const WHEEL_Y := -5.2
const WHEEL_RADIUS := 4.8
## 他坐的地方正中間：鏡頭看這裡，機器說話的字也從這裡出來。
const CABIN_AT := Vector2(0.5, -60.0)
## 拉橫桿的鏈條：從橫桿轉軸往上，繞過頂梁下的滑輪，另一頭吊著配重。橫桿抬起來配重就下來。
const PULLEY_AT := Vector2(20.0, -94.0)
const PULLEY_RADIUS := 4.75
const CHAIN_WIDTH := 2.75
## 兩節鏈條一循環（build_chain.py 的 LINK × 2）。
const CHAIN_LOOP := 52.0
const WEIGHT_X := 14.6
const WEIGHT_HIGH := -84.0
const WEIGHT_TRAVEL := 40.0
## 橫桿斷了，配重掉到底盤上。
const WEIGHT_REST := -36.0
const WEIGHT_PULL := 700.0
## 斷掉的鏈條垂下來多長：橫桿那頭、配重那頭。
const SLACK: Array[float] = [31.0, 17.0]
## 他手邊的拉桿：往自己這邊拉，橫桿就抬起來。手握著的時候拉桿跟著手；手離開了照橫桿的高度自己停在哪裡。
const LEVER_AT := Vector2(-3.0, -17.5)
const LEVER_TILT: Array[float] = [-0.11, -0.4]
## 握把離底座多遠到多遠、拉桿最多往前與往後扳到哪裡：手在這裡面才算握著。
const LEVER_GRIP: Array[float] = [22.0, 30.0]
const LEVER_SWING: Array[float] = [0.02, -0.6]
## 底盤前後那兩塊橘色是燈：前、後各一。
const LAMPS: Array[Vector2] = [Vector2(35.2, -11.2), Vector2(-35.2, -11.2)]
const LAMP_REACH: Array[float] = [120.0, 70.0]
const LAMP_COLOR := Color("ffb060")
const LAMP_ENERGY := 0.55
const LAMP_CONE := 30.0
const SCAN_LAMP := Color("ff9a3c")
const STEEL := Color("4a4f57")
## 橫桿斷掉後留在轉軸上的那一截（圖上到第幾像素），斷口照 BAR_TEETH 參差不齊。
const BAR_STUMP := 204.0
const BAR_TEETH: Array[float] = [4.0, -20.0, -6.0, -24.0, 2.0, -13.0, 16.0]
const STUMP_HANG := 0.16  # 只歪一點：垂太低會被掃描臂整個擋住
## 維修蓋後面：深色的洞、兩顆咬在一起的齒輪。
const GEARS: Array[Array] = [[Vector2(-29.5, -55.5), 5.0, 10], [Vector2(-27.5, -46.6), 3.6, 7]]
const GEAR_SPEED := 2.6
const OIL := Color(0.075, 0.06, 0.05, 0.85)
## 油從螺栓孔往下流，最長流到這裡，要這麼多秒。
const RUN_LENGTH := 26.0
const RUN_TIME := 9.0
const DARK := Color("1c2026")

var facing := 1
## 0＝橫桿放平、盾架在地上、蓋板關著；1＝全部抬起來。
var lift := 0.0
## 背後蓋板掀開多少。
var hatch := 0.0
var lunchbox := false
var scan_height := 26.0
## 掃描臂現在滑到多高；壞掉之後垂下來的角度（往下為正）。
var arm_height := ARM_HOME
var arm := 0.0
var bolts := 2
var shield_down := false
var bar_gone := false
var scanner_gone := false
var comm_gone := false
## 維修蓋掉了：看得到裡面在轉的齒輪。
var hatch_gone := false
## 他把叫號的單子拿起來看。
var sheet := false
## 他在單子上幫人寫了名字。
var sheet_signed := false
var powered := true
var shake := 0.0
## 上半截往前傾多少（弧度）、輪子轉了多少、前後兩盞燈各亮多少；由 JanusWorks 每格算。
var pitch := 0.0
var wheel_turn := 0.0
var lamps: Array[float] = [1.0, 1.0]
## 配重的上緣現在多高。
var weight_y := WEIGHT_HIGH
## 他的手掌在哪裡（這個節點自己的座標）；看不到手就是 INF。
var hand := Vector2.INF
var lever := LEVER_TILT[0]
## 拉桿卡死了：手怎麼拉都不動。
var lever_jammed := false
## 掃描臂的馬達正在出力多少：抖動與轉軸上的燈跟著它。
var motor := 0.0
## 兩側的夾臂，和每個零件現在的位置（機器自己的座標，面向右）。
var arms := JanusArms.new()
var parts: Dictionary[StringName, Transform2D] = {}

var _back: Node2D
var _barrier: StaticBody2D
var _barrier_shape: CollisionShape2D
var _textures: Dictionary[String, Texture2D] = {}
var _time := 0.0
var _swing := 0.0
var _gear := 0.0
var _runs: Array[float] = [0.0, 0.0]
var _last_lift := 0.0
var _weight_speed := 0.0
var _glow: Node2D
var _lights: Node2D
var _shafts: Array[LightShaft] = []
var _bulbs: Array[PointLight2D] = []


func _ready() -> void:
	_back = Node2D.new()
	_back.name = "Back"
	_back.show_behind_parent = true
	_back.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_back.draw.connect(_draw_back)
	get_parent().add_child(_back)
	get_parent().move_child(_back, 0)
	_barrier = StaticBody2D.new()
	_barrier.name = "Barrier"
	_barrier.collision_layer = Layers.PLATFORM  # 只擋走路的人，子彈照樣打得到零件
	_barrier.collision_mask = 0
	_barrier_shape = CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(HALF * 2.0, TOP)
	_barrier_shape.shape = box
	_barrier_shape.position = Vector2(0.0, -TOP * 0.5)
	_barrier.add_child(_barrier_shape)
	add_child(_barrier)
	(get_parent() as CollisionObject2D).add_collision_exception_with(_barrier)
	_build_lights()
	refresh()


func _build_lights() -> void:
	_lights = Node2D.new()
	_lights.name = "Lights"
	add_child(_lights)
	for i in LAMPS.size():
		var aim := Vector2.RIGHT if i == 0 else Vector2.LEFT
		var bulb := LightKit.create_point_light(LAMP_COLOR, LAMP_REACH[i], LAMP_ENERGY)
		bulb.position = LAMPS[i]
		_lights.add_child(bulb)
		_bulbs.append(bulb)
		var shaft := LightShaft.new()
		shaft.position = LAMPS[i]
		shaft.color = LAMP_COLOR
		shaft.length = LAMP_REACH[i] * 0.8
		shaft.half_width = shaft.length * tan(deg_to_rad(LAMP_CONE * 0.5))
		shaft.source_half_width = 3.0
		shaft.halo_radius = 9.0
		shaft.crisp = false
		shaft.direction = aim
		_lights.add_child(shaft)
		_shafts.append(shaft)
	# 燈面自己是亮的，不吃房間的光。
	_glow = Node2D.new()
	_glow.name = "Glow"
	var material_add := CanvasItemMaterial.new()
	material_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material_add.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_glow.material = material_add
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	_place_lights()


func _place_lights() -> void:
	_lights.scale.x = facing
	for i in LAMPS.size():
		var level := lamps[i] if powered else 0.0
		_bulbs[i].energy = LAMP_ENERGY * level
		_bulbs[i].enabled = level > 0.01
		_shafts[i].intensity = level
	_glow.queue_redraw()


func _draw_glow() -> void:
	if not powered:
		return
	for i in LAMPS.size():
		_shine(LAMPS[i], Vector2(9.0, 13.0), Color(LAMP_COLOR, 0.75 * lamps[i]))
	if not scanner_gone:
		_shine(_tilted(arm_point(0.0)), Vector2(13.0, 13.0), Color(SCAN_LAMP, 0.9 * motor))


func _shine(at: Vector2, size: Vector2, color: Color) -> void:
	if color.a > 0.01:
		_glow.draw_texture_rect(LightKit.soft_texture(), Rect2(mirror(at) - size * 0.5, size), false, color)


## 現在擋不擋人；裡面還有人的時候先不擋，不把人夾在機器裡。
func block(on: bool, player: Player) -> void:
	var inside := player != null and absf(player.global_position.x - global_position.x) < HALF + 8.0 and player.global_position.y > global_position.y - TOP
	_barrier_shape.set_deferred(&"disabled", not on or (inside and _barrier_shape.disabled))


## 他出來以後機器熄著燈留下來，橫桿停在抬起的位置。home_x：煞車鬆了，等他走開就沿著軌道滑回那裡，不擋著櫃檯。
func stay_behind(home_x := NAN) -> void:
	var boss := get_parent() as Node2D
	var stand := Node2D.new()
	stand.name = "ParkedGantry"
	stand.position = boss.position
	stand.z_index = WorldLayers.CHARACTERS_BOTTOM - 1  # 停下來就是擺設：他和別人都從機器前面走過去
	powered = false
	shake = 0.0
	_barrier_shape.set_deferred(&"disabled", true)
	boss.get_parent().add_child(stand)
	_back.reparent(stand, false)
	reparent(stand, false)
	stand.move_child(_back, 0)
	if is_nan(home_x):
		_set_lift(1.0)
		return
	Sfx.play(&"gate_bar_up", -6.0)
	create_tween().tween_method(_set_lift, lift, 1.0, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	stand.create_tween().tween_property(stand, "position:x", home_x, ROLL_HOME_TIME).set_delay(ROLL_HOME_WAIT).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _set_lift(value: float) -> void:
	lift = value
	_move_weight(0.0)
	_place_lights()
	refresh()


func is_blocking() -> bool:
	return not _barrier_shape.disabled


func holds(point: Vector2) -> bool:
	return absf(point.x - global_position.x) < HALF + 8.0 and point.y > global_position.y - TOP and point.y < global_position.y + 8.0


func tick(delta: float) -> void:
	_time += delta
	shake *= exp(-7.0 * delta)
	# 橫桿甩到頂會彈一下，再慢慢停。
	var speed := (lift - _last_lift) / maxf(delta, 0.0001)
	_last_lift = lift
	_swing = lerpf(_swing, clampf(speed * 0.03, -0.12, 0.12), minf(1.0, delta * 9.0))
	var arm_was := arm_height
	arm_height = move_toward(arm_height, ARM_HOME if scanner_gone else scan_height, ARM_SPEED * delta)
	motor = move_toward(motor, 1.0 if arm_height != arm_was and powered else 0.0, delta * (12.0 if arm_height != arm_was else 1.6))
	_move_weight(delta)
	_move_lever(delta)
	_place_lights()
	if powered:
		_gear += GEAR_SPEED * (1.0 + 2.0 * motor + absf(speed)) * delta
	for i in 2 - bolts:
		_runs[i] = minf(1.0, _runs[i] + delta / RUN_TIME)
	arm = lerpf(arm, 1.2 if scanner_gone else 0.0, minf(1.0, delta * 8.0))
	refresh()


## 有東西動了：重新算每個零件的位置，再畫。
func refresh() -> void:
	_place()
	queue_redraw()
	_back.queue_redraw()


func _place() -> void:
	var frame := _frame()
	parts[&"base"] = Transform2D.IDENTITY
	parts[&"frame"] = frame
	for which: int in [-1, 1]:
		arms.place(which, frame, parts)
	parts[&"scan_rail"] = frame * Transform2D(0.0, Vector2(ARM_X, -1.5))
	parts[&"scan_block"] = frame * Transform2D(0.0, Vector2(ARM_X, -arm_height))
	parts[&"scanner"] = frame * Transform2D(arm, arm_point(0.0))
	parts[&"bar_seat"] = frame * Transform2D(0.0, BAR_PIVOT)
	parts[&"bar"] = frame * Transform2D(bar_angle(), BAR_PIVOT)
	var hinge := SHIELD_SHOES[0]
	var shield := frame * Transform2D(0.0, SHIELD_AT + Vector2(0.0, -LIFT * lift) + hinge) * Transform2D(SAG * (2 - bolts), Vector2.ZERO) * Transform2D(0.0, -hinge)
	parts[&"shield"] = shield
	parts[&"shoe_low"] = shield * Transform2D(0.0, SHIELD_SHOES[0])
	parts[&"shoe_high"] = shield * Transform2D(0.0, SHIELD_SHOES[1])
	parts[&"hatch"] = frame * Transform2D(hatch * 2.3, HATCH_AT)
	parts[&"comm"] = frame * Transform2D(0.0, COMM_AT)
	parts[&"weight"] = frame * Transform2D(0.0, Vector2(WEIGHT_X, weight_y))


## 手是不是握在拉桿上。
func holds_lever() -> bool:
	var reach := _hand_from_lever()
	return reach.is_finite() and reach.length() == clampf(reach.length(), LEVER_GRIP[0], LEVER_GRIP[1]) and _tilt_to(reach) == clampf(_tilt_to(reach), LEVER_SWING[1], LEVER_SWING[0])


func _hand_from_lever() -> Vector2:
	return _frame().affine_inverse() * mirror(hand) - LEVER_AT if hand.is_finite() else Vector2.INF


func _tilt_to(reach: Vector2) -> float:
	return Vector2.UP.angle_to(reach)


func _move_lever(delta: float) -> void:
	var held := holds_lever()
	var goal := LEVER_TILT[0] if lever_jammed else _tilt_to(_hand_from_lever()) if held else lerpf(LEVER_TILT[0], LEVER_TILT[1], lift)
	lever = lerpf(lever, goal, 1.0 - exp(-(40.0 if held else 12.0) * delta))


func mirror(at: Vector2) -> Vector2:
	return Vector2(at.x * facing, at.y)


func scan_point() -> Vector2:
	return global_position + mirror(arm_point(1.0))


## 掃描臂上的一點：0＝柱子上的轉軸，1＝鏡頭。
func arm_point(along: float) -> Vector2:
	return Vector2(ARM_X, -arm_height) + Vector2.from_angle(arm) * ARM_LENGTH * along


func comm_point() -> Vector2:
	return global_position + mirror(COMM_AT)


## 配重跟著橫桿走；橫桿斷了就掉到底盤上。
func _move_weight(delta: float) -> void:
	if not bar_gone:
		weight_y = WEIGHT_HIGH + WEIGHT_TRAVEL * lift
		return
	if weight_y >= WEIGHT_REST:
		return
	_weight_speed += WEIGHT_PULL * delta
	weight_y = minf(WEIGHT_REST, weight_y + _weight_speed * delta)
	if weight_y >= WEIGHT_REST:
		shake = maxf(shake, 1.6)
		Sfx.play(&"load_land", -5.0)
		Fx.shards(global_position + mirror(Vector2(WEIGHT_X, -18.0)), STEEL, 4, 60.0, 0.5, 1.2)


## 讀檔回來橫桿已經斷了：配重早就在底盤上。
func settle_weight() -> void:
	weight_y = WEIGHT_REST


func bar_angle() -> float:
	return -lift * PI * 0.47 + _swing


func _texture(id: String) -> Texture2D:
	if not _textures.has(id):
		_textures[id] = RigLibrary.optional_texture(ART % id)
	return _textures[id]


## 上半截上的一點現在在哪裡（跟著前後晃）。
func _tilted(at: Vector2) -> Vector2:
	return _frame() * at


func _frame() -> Transform2D:
	return Transform2D(pitch, PITCH_PIVOT) * Transform2D(0.0, -PITCH_PIVOT)


func _mirrored() -> Transform2D:
	return Transform2D(Vector2(facing, 0.0), Vector2.DOWN, Vector2(sin(_time * 61.0) * shake, 0.0))


## 他坐的位置與跟著車身傾的角度（已經照面向翻好）。
func seat_transform() -> Transform2D:
	return Transform2D(pitch * facing, mirror(_tilted(SEAT)))


## 照 parts 算好的位置畫一個零件；原點不在 ORIGIN 裡的圖用 grip（0～1）。
func _put(canvas: CanvasItem, id: StringName, texture_id: StringName, tint: Color, grip := Vector2.INF, nudge := Vector2.ZERO) -> void:
	var texture := _texture(texture_id)
	if texture == null:
		return
	var size := texture.get_size()
	var origin: Vector2 = ORIGIN.get(texture_id, Vector2.ZERO) if grip == Vector2.INF else size * grip
	canvas.draw_set_transform_matrix(_mirrored() * Transform2D(0.0, nudge) * parts[id])
	canvas.draw_texture_rect(texture, Rect2(-origin * DENSITY, size * DENSITY), false, tint)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


## 一條管線：黑邊、顏色、上緣一道亮。a、d 是兩頭，b、c 是彎的方向。
static func tube(canvas: CanvasItem, a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color, width := 0.9) -> void:
	var line := PackedVector2Array()
	for i in 17:
		line.append(a.bezier_interpolate(b, c, d, i / 16.0))
	canvas.draw_polyline(line, Color(DARK, color.a), width + 0.8, true)
	canvas.draw_polyline(line, color, width, true)
	canvas.draw_polyline(Transform2D(0.0, Vector2(0.0, -width * 0.25)) * line, color.lightened(0.25), width * 0.3, true)


## 掛在上半截的一個零件：at 是圖上 grip 那一點（0～1）落在哪裡；沒有圖就用同樣大小的鋼片頂著。
func _piece(canvas: CanvasItem, id: String, at: Vector2, size: Vector2, grip: Vector2, angle := 0.0, tint := Color.WHITE) -> void:
	canvas.draw_set_transform_matrix(_mirrored() * _frame() * Transform2D(angle, at))
	var texture := _texture(id)
	if texture != null:
		var real := texture.get_size() * DENSITY
		canvas.draw_texture_rect(texture, Rect2(-real * grip, real), false, tint)
	else:
		var box := Rect2(-size * grip, size)
		canvas.draw_rect(box, STEEL * tint)
		canvas.draw_rect(box.grow(-1.0), DARK * tint, false, 1.0)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


func _dim() -> Color:
	return Color.WHITE if powered else Color(0.62, 0.62, 0.66)


func _draw_back() -> void:
	var dim := _dim()
	for which: int in [-1, 1]:  # 伸縮樑套在頂梁裡：先畫，被束環蓋住
		_put(_back, JanusArms.NAMES[which][JanusArms.BEAM], &"beam", dim)
	var texture := _texture("gantry")
	if texture == null:
		_piece(_back, "gantry", Vector2.ZERO, Vector2(76.0, TOP), Vector2(0.5, 1.0), 0.0, dim)
		return
	var size := texture.get_size()
	var upper := Rect2(0.0, 0.0, size.x, SPLIT)
	var base := Rect2(0.0, SPLIT, size.x, size.y - SPLIT)
	var corner := Vector2(-size.x * 0.5, -size.y) * DENSITY
	_back.draw_set_transform_matrix(_mirrored() * _frame())
	for leg in LEGS:
		_back.draw_texture_rect_region(texture, Rect2(corner + Vector2(leg.x, SPLIT - 2.0) * DENSITY, Vector2(leg.y, LEG_LENGTH) * DENSITY), Rect2(leg.x, SPLIT - LEG_LENGTH, leg.y, LEG_LENGTH), dim)
	_back.draw_texture_rect_region(texture, Rect2(corner, upper.size * DENSITY), upper, dim)
	_back.draw_set_transform_matrix(_mirrored())
	_back.draw_texture_rect_region(texture, Rect2(corner + Vector2(0.0, SPLIT * DENSITY), base.size * DENSITY), base, dim)
	var wheel := _texture("wheel")
	if wheel != null:
		var round_size := wheel.get_size() * DENSITY
		for x in WHEELS:
			_back.draw_set_transform_matrix(_mirrored() * Transform2D(wheel_turn, Vector2(x, WHEEL_Y)))
			_back.draw_texture_rect(wheel, Rect2(-round_size * 0.5, round_size), false, dim)
	_back.draw_set_transform_matrix(Transform2D.IDENTITY)
	_draw_bolt_holes(_back)
	if hatch_gone:
		_draw_inside(_back)
	for which: int in [-1, 1]:
		_draw_arm(which, dim)
	var chair := _texture("seat")
	if chair != null:
		_back.draw_set_transform_matrix(_mirrored() * _frame())
		_back.draw_texture_rect(chair, Rect2(-SEAT_ORIGIN * DENSITY, chair.get_size() * DENSITY), false, dim)
		_back.draw_set_transform_matrix(Transform2D.IDENTITY)


## 一側的夾臂，從裡面的一節往外蓋。
func _draw_arm(which: int, tint: Color) -> void:
	var names: Array = JanusArms.NAMES[which]
	_put(_back, names[JanusArms.HANG_INNER], &"hang_inner", tint)
	_put(_back, names[JanusArms.HANG_MID], &"hang_mid", tint)
	_put(_back, names[JanusArms.HANG_OUTER], &"hang_outer", tint)
	_put(_back, names[JanusArms.BLOCK], &"arm_block", tint)
	_put(_back, names[JanusArms.ARM_INNER], &"arm_inner", tint)
	_put(_back, names[JanusArms.ARM_MID], &"arm_mid", tint)
	_put(_back, names[JanusArms.ARM_OUTER], &"arm_outer", tint)
	_put(_back, names[JanusArms.AXLE], &"arm_axle", tint)
	arms.draw_hose(_back, which, _mirrored() * parts[names[JanusArms.ARM_OUTER]], tint, sin(_time * 2.3 + which) * 0.8)


func _draw() -> void:
	var dim := _dim()
	if comm_gone:
		_draw_torn_wires()
	else:
		_put(self, &"comm", &"comm", dim, Vector2(0.5, 1.0))
	_draw_chain(dim)
	_piece(self, "lever", LEVER_AT, Vector2(3.0, 29.0), Vector2(0.5, 0.95), lever, dim)
	if sheet:
		_draw_sheet(dim)
	if lunchbox:
		_piece(self, "lunchbox", LUNCH_AT, Vector2(13.0, 8.0), Vector2(0.5, 1.0))
	# 背後：螺栓在蓋板底下，蓋板跟著橫桿掀開。
	for i in range(2 - bolts, 2):  # 下面那顆先掉
		_piece(self, "bolt", bolt_at(i), Vector2(8.0, 8.0), Vector2(0.5, 0.5), 0.0, dim)
	if not hatch_gone:
		_put(self, &"hatch", &"hatch", dim, Vector2(0.5, 0.0))
	if not shield_down:
		_put(self, &"shoe_high", &"shield_shoe", dim)
		_put(self, &"shoe_low", &"shield_shoe", dim)
		_put(self, &"shield", &"shield", dim, Vector2(0.5, 1.0))
	# 橫桿的軸承座鎖在前柱上；掃描砲走自己的滑軌，兩個不共用一根軸。
	_put(self, &"bar_seat", &"bar_seat", dim)
	_put(self, &"scan_rail", &"scan_rail", dim)
	if not bar_gone:
		_put(self, &"bar", &"bar", dim, Vector2(0.051, 0.5))
	else:
		_draw_bar_stump(dim)
	var buzz := Vector2(sin(_time * 90.0), cos(_time * 73.0)) * 0.35 * motor
	_put(self, &"scan_block", &"scan_block", dim, Vector2.INF, buzz)
	_put(self, &"scanner", &"scanner_broken" if scanner_gone else &"scanner", dim, Vector2(0.128, 0.5), buzz)


## 鏈條、滑輪、配重。橫桿還在：兩邊都拉直，跟著橫桿捲。橫桿斷了：配重掉在底盤上，兩截鏈條垂著晃。
func _draw_chain(tint: Color) -> void:
	var rattle := sin(_time * 47.0) * minf(shake, 1.0) * 0.4
	var turn := (weight_y - WEIGHT_HIGH) / PULLEY_RADIUS
	var near := PULLEY_AT + Vector2(-PULLEY_RADIUS, 0.0)
	var far := PULLEY_AT + Vector2(PULLEY_RADIUS, 0.0)
	if bar_gone:
		_draw_slack(far, SLACK[0], 0.0, tint)
		_draw_slack(near, SLACK[1], 1.3, tint)
	else:
		_draw_links(far, BAR_PIVOT + Vector2(-3.2, -2.0) + Vector2(rattle, 0.0), (WEIGHT_HIGH - weight_y) / DENSITY, tint)
		_draw_links(near, Vector2(WEIGHT_X + rattle, weight_y + 2.0), (weight_y - WEIGHT_HIGH) / DENSITY, tint)
	_piece(self, "weight", Vector2(WEIGHT_X + (0.0 if bar_gone else rattle), weight_y), Vector2(14.0, 18.0), Vector2(0.5, 0.0), 0.05 if bar_gone else 0.0, tint)
	_piece(self, "wheel", PULLEY_AT, Vector2(9.5, 9.5), Vector2(0.5, 0.5), -turn, tint)
	_piece(self, "pulley_hanger", PULLEY_AT, Vector2(5.0, 9.5), Vector2(0.5, 0.816), 0.0, tint)


## 一段拉直的鏈條；scroll：整條往下捲了多少圖像素。
func _draw_links(from: Vector2, to: Vector2, scroll: float, tint: Color) -> void:
	var texture := _texture("chain")
	var along := to - from
	draw_set_transform_matrix(_mirrored() * _frame() * Transform2D(along.angle() - PI * 0.5, from))
	var size := Vector2(CHAIN_WIDTH, along.length())
	if texture == null:
		draw_rect(Rect2(-size.x * 0.25, 0.0, size.x * 0.5, size.y), STEEL * tint)
	else:
		draw_texture_rect_region(texture, Rect2(Vector2(-size.x * 0.5, 0.0), size), Rect2(0.0, fposmod(-scroll, CHAIN_LOOP), texture.get_width(), size.y / DENSITY), tint)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## 斷掉垂著的一截：越下面晃得越開，機器一震就晃大一點。
func _draw_slack(from: Vector2, length: float, phase: float, tint: Color) -> void:
	var sway := 0.05 + 0.12 * minf(shake, 1.5) + absf(_swing)
	var at := from
	for i in 4:
		var next := at + Vector2.DOWN.rotated(sin(_time * 2.6 + phase - i * 0.5) * sway * (0.5 + 0.5 * i)) * length * 0.25
		_draw_links(at, next, -length * 0.25 * i / DENSITY, tint)
		at = next


## 橫桿斷在轉軸前面一點：剩下的一截垂著，機器一震就跟著晃。
func _draw_bar_stump(tint: Color) -> void:
	var texture := _texture("bar")
	if texture == null:
		return
	var size := texture.get_size()
	var outline := PackedVector2Array([Vector2.ZERO])
	for i in BAR_TEETH.size():
		outline.append(Vector2(BAR_STUMP + BAR_TEETH[i], size.y * i / (BAR_TEETH.size() - 1)))
	outline.append(Vector2(0.0, size.y))
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for at in outline:
		points.append((at - Vector2(size.x * 0.051, size.y * 0.5)) * DENSITY)
		uvs.append(at / size)
	draw_set_transform_matrix(_mirrored() * _frame() * Transform2D(STUMP_HANG + _swing + sin(_time * 9.0) * 0.05 * minf(shake, 1.0), BAR_PIVOT))
	draw_colored_polygon(points, tint, uvs, texture)
	# 斷口翻出來的鐵皮：一道深色，裡面一道亮邊。
	var torn := points.slice(1, points.size() - 1)
	draw_polyline(torn, DARK * tint, 0.9)
	draw_polyline(Transform2D(0.0, Vector2(-0.6, 0.0)) * torn, STEEL.lightened(0.35) * tint, 0.35)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## 螺栓打掉留下的孔，油順著柱子往下流，越流越長、越往下越細。
func _draw_bolt_holes(canvas: CanvasItem) -> void:
	canvas.draw_set_transform_matrix(_mirrored() * _frame())
	for i in 2 - bolts:
		var at := bolt_at(i)
		var low := RUN_LENGTH * (1.0 if i == 0 else 0.62) * _runs[i]
		if low > 1.0:
			var end := at + Vector2(0.3, low)
			canvas.draw_polyline(PackedVector2Array([at, at + Vector2(-0.4, low * 0.35), at + Vector2(0.5, low * 0.7), end]), OIL, 0.9, true)
			canvas.draw_circle(end, 0.85, OIL, true, -1.0, true)
		canvas.draw_circle(at, 2.7, STEEL.darkened(0.25))
		canvas.draw_circle(at + Vector2(0.2, 0.2), 1.9, Color(0.03, 0.03, 0.035))
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


## 手上那張單子：折過的紙，幾條看不清楚的線。
func _draw_sheet(tint: Color) -> void:
	draw_set_transform_matrix(_mirrored() * _frame() * Transform2D(-0.35, SHEET_AT))
	draw_colored_polygon(PackedVector2Array([Vector2(-3.4, -4.4), Vector2(0.4, -4.9), Vector2(3.5, -4.2), Vector2(3.2, 3.6), Vector2(2.2, 4.5), Vector2(-3.0, 4.2)]), Color("cfc8b4") * tint)
	draw_polyline(PackedVector2Array([Vector2(0.4, -4.8), Vector2(0.1, 0.0), Vector2(0.3, 4.3)]), Color(0.45, 0.42, 0.36, 0.45), 0.5, true)
	if sheet_signed:
		draw_polyline(PackedVector2Array([Vector2(-2.2, 3.3), Vector2(-1.5, 2.5), Vector2(-1.2, 3.4), Vector2(-0.5, 2.6), Vector2(-0.1, 3.3), Vector2(0.9, 2.8), Vector2(1.7, 3.0)]), Color("1d2a4a"), 0.55, true)
	for i in 4:
		draw_line(Vector2(-2.3, -2.8 + 1.6 * i), Vector2(1.9 - 0.7 * (i % 2), -2.9 + 1.6 * i), Color(0.3, 0.29, 0.27, 0.6), 0.45, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_inside(canvas: CanvasItem) -> void:
	canvas.draw_set_transform_matrix(_mirrored() * _frame())
	# 開口有一圈鐵邊，右下被扯歪；裡面是後板、兩條肋、一束管線，再來才是齒輪。
	var dim := _dim()
	_plate(canvas, PackedVector2Array([Vector2(-36.4, -61.0), Vector2(-35.2, -62.6), Vector2(-23.6, -62.8), Vector2(-21.9, -61.0), Vector2(-22.2, -47.5), Vector2(-20.6, -43.4), Vector2(-23.0, -39.8), Vector2(-34.8, -39.6), Vector2(-36.8, -41.6)]), DARK * dim)
	_plate(canvas, PackedVector2Array([Vector2(-35.9, -60.9), Vector2(-34.9, -62.0), Vector2(-23.9, -62.2), Vector2(-22.4, -60.8), Vector2(-22.7, -47.5), Vector2(-21.2, -43.4), Vector2(-23.3, -40.3), Vector2(-34.6, -40.1), Vector2(-36.2, -41.8)]), STEEL.lightened(0.12) * dim)
	_plate(canvas, PackedVector2Array([Vector2(-35.2, -60.6), Vector2(-24.2, -61.6), Vector2(-23.1, -60.2), Vector2(-23.4, -46.8), Vector2(-22.4, -43.2), Vector2(-24.2, -41.0), Vector2(-34.2, -40.8), Vector2(-35.5, -42.4)]), DARK.lightened(0.05) * dim)
	for y: float in [-57.4, -44.4]:
		canvas.draw_rect(Rect2(-35.0, y, 11.8, 1.1), STEEL.darkened(0.3) * dim)
	for i in 3:
		canvas.draw_polyline(PackedVector2Array([Vector2(-34.2 + 0.9 * i, -60.2), Vector2(-34.4 + 1.1 * i, -52.0), Vector2(-33.4 + 0.8 * i, -46.5), Vector2(-34.0 + 1.3 * i, -41.2)]), [Color("5b3527"), Color("2c3a44"), Color("6a5a34")][i] * dim, 0.6, true)
	for i in GEARS.size():
		var spin := _gear if i == 0 else -_gear * float(GEARS[0][2]) / float(GEARS[1][2]) + 0.3
		_draw_gear(canvas, GEARS[i][0], GEARS[i][1], GEARS[i][2], spin)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_gear(canvas: CanvasItem, at: Vector2, radius: float, teeth: int, spin: float) -> void:
	var rim := PackedVector2Array()
	for i in teeth:
		for step: Array in [[0.0, 0.8], [0.22, 1.0], [0.5, 1.0], [0.72, 0.8]]:
			rim.append(at + Vector2.from_angle(spin + TAU * (i + step[0]) / teeth) * radius * step[1])
	var steel := STEEL.lightened(0.24) * _dim()
	canvas.draw_colored_polygon(rim, steel)
	rim.append(rim[0])
	canvas.draw_polyline(rim, DARK, 0.6, true)
	for i in 3:
		canvas.draw_circle(at + Vector2.from_angle(spin + TAU * i / 3.0) * radius * 0.48, radius * 0.15, DARK, true, -1.0, true)
	canvas.draw_circle(at, radius * 0.2, DARK, true, -1.0, true)


## 一片鐵皮，邊上補一條細線，斜邊才不會有鋸齒。
func _plate(canvas: CanvasItem, points: PackedVector2Array, color: Color) -> void:
	canvas.draw_colored_polygon(points, color)
	points.append(points[0])
	canvas.draw_polyline(points, color, 0.25, true)


## 通訊器扯掉之後：三條線從接線盒的線頭彎出來垂著晃，斷口露出銅線。
func _draw_torn_wires() -> void:
	var dim := _dim()
	for i in WIRES.size():
		var from: Vector2 = WIRES[i][0]
		var tip: Vector2 = WIRES[i][1] + Vector2(sin(_time * (1.7 + 0.3 * i) + i * 2.0) * 1.2 + _swing * 20.0, 0.0)
		draw_set_transform_matrix(_mirrored() * _frame())
		tube(self, from, from + Vector2((i - 1) * 2.0, -6.0), Vector2(lerpf(from.x, tip.x, 0.9), from.y - 4.0), tip, Color("2c2d32") * dim, 0.75)
		draw_line(tip, tip + Vector2((i - 1) * 0.5, 1.8), Color("a5673f") * dim, 0.5)
		var gland := _texture("gland")
		if gland != null:
			draw_texture_rect(gland, Rect2(from - Vector2(1.375, 1.4), gland.get_size() * DENSITY), false, dim)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## 一個零件現在畫在哪裡（世界座標、圖的像素），給掉下來的碎件接手用。
func piece_transform(at: Vector2, angle := 0.0) -> Transform2D:
	return global_transform * _mirrored() * _frame() * Transform2D(angle, at) * Transform2D(0.0, Vector2.ONE * DENSITY, 0.0, Vector2.ZERO)


## 零件掉下來：從原來的地方接著翻滾落地。grip 是圖上哪一點（0～1）在 at；from_x 之前的那截留在機器上。
func shed(id: String, at: Vector2, grip: Vector2, velocity: Vector2, angle := 0.0, from_x := 0.0) -> void:
	var texture := _texture(id)
	if texture == null:
		return
	var size := texture.get_size()
	var region := Rect2(from_x, 0.0, size.x - from_x, size.y) if from_x > 0.0 else Rect2()
	var middle := Vector2((from_x + size.x) * 0.5, size.y * 0.5)
	var source := piece_transform(at, angle) * Transform2D(0.0, middle - size * grip)
	var piece := RigDebris.spawn(texture, source, Vector2(-(size.x - from_x) * 0.5, -size.y * 0.5), Vector2(velocity.x * facing, velocity.y), _dim(), 1.0, -1.0, light_mask, region)
	if piece != null and Fx.add_world_node(piece):
		piece.lie_flat(true)


static func bolt_at(index: int) -> Vector2:
	return Vector2(-29.0, -44.0 - 13.0 * index)
