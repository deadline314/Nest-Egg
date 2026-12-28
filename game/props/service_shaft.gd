class_name ServiceShaft
extends Node2D
## 維修井的兩頭（BG-165）。上面那一頭是地上的機械艙蓋：蹲下轉開轉盤、把蓋子掀起來、人往下沉進去；
## 下面那一頭是牆上的爬梯。上下都是轉過去背對鏡頭，手腳輪流一格一格爬（RungClimber）。原點是地面中點，由 Portal 擺放，凜的動作由 DoorAct 帶著走。

## 艙蓋整件多大（世界像素），圖上從哪裡分成蓋子和底下那圈座（比例），鉸鏈、轉盤、把手在圖上的位置。
const HATCH_SIZE := Vector2(48.0, 10.0)
const SEAM := 0.665
const HINGE := Vector2(0.05, 0.62)
const WHEEL := Vector2(0.493, 0.06)
const HANDLE := Vector2(0.975, 0.45)
const LID_ANGLE := deg_to_rad(-98.0)
const LID_BOUNCE := 0.05
## 開艙蓋的前一段在轉轉盤；手在轉盤上左右擺多寬。
const SPIN_PART := 0.5
const SPIN_SWEEP := 4.5
const HATCH_SECONDS := 1.15
## 兩側的扶手：多高、管子多粗。
const RAIL_HEIGHT := 35.0
const RAIL_WIDTH := 9.0
const RAIL_STEEL := Color("6d747c")
const RAIL_LIT := Color("a9b1b8")
const RAIL_INK := Color("14161b")
## 轉過去背對鏡頭（或轉回來）幾秒、手腳上梯子（或下來）幾秒、爬一格幾秒。
const TURN_SECONDS := 0.32
const MOUNT_SECONDS := 0.4
const STEP_SECONDS := 0.3
## 井裡每一格差多少；扶手抓得到的地方離中心多遠；邊框多高。
const STEP_DROP := 11.0
const RAIL_AT := 15.5
const RIM_HAND := 12.0
const RIM := HATCH_SIZE.y * (1.0 - SEAM)
## 換區以前爬幾格、換區的畫面蓋住以前最多再爬幾格；從另一頭過來時從第幾格開始看得到。
const TELL_AT := 4.0
const DEEP := 7.0
const COME_FROM := 4.0
## 上來時先頂開蓋子幾秒，站上井口以後走開、蓋子落下幾秒。
const PUSH_SECONDS := 0.4
const ASIDE_SECONDS := 0.55
## 牆上的梯子：橫桿間距、最上面一根離頂端多遠（對應 ladder_segment 的畫法）、多寬；伸手先碰第幾根。
const RUNG := 10.0
const RUNG_FROM_TOP := 4.75
const LADDER_WIDTH := 20.0
const HAND_RUNG := 4
const HAND_REACH := 7.0
const LAMP := Color("ffca85")

var _portal: Portal
var _down := true
var _climb := 0.0
var _lid: Node2D
var _wheel_turn := 0.0
var _openness := 0.0
var _pull := 0.0
var _glow: PointLight2D
## 梯子頂端有沒有接到天花板的井口。
var _ring := true
var _climber: RungClimber
## 背對鏡頭之前她面向哪一邊（轉身角度的起點）。轉過去以後一律算面向右，鐵手和槍套才會在她的右邊。
var _turn_from := 0.0
var _leaving := false


static func create(portal: Portal, look: Dictionary) -> ServiceShaft:
	var shaft := ServiceShaft.new()
	shaft.name = "ServiceShaft"
	shaft._portal = portal
	shaft._down = look["shaft"] == "down"
	shaft._climb = look["climb"]
	shaft._build(look["frame"])
	return shaft


## 一座普通的梯子（出入口的 style "ladder"）：沒有井口的座。
static func ladder(portal: Portal, height: float) -> ServiceShaft:
	var shaft := ServiceShaft.new()
	shaft.name = "Ladder"
	shaft._portal = portal
	shaft._down = false
	shaft._climb = height
	shaft._ring = false
	shaft._build(null)
	return shaft


## 提示和燈擺放用的範圍。
func frame() -> Rect2:
	return Rect2(-HATCH_SIZE.x * 0.5, -RAIL_HEIGHT, HATCH_SIZE.x, RAIL_HEIGHT) if _down else Rect2(-LADDER_WIDTH * 0.5, -68.0, LADDER_WIDTH, 68.0)


func _build(texture: Texture2D) -> void:
	show_behind_parent = true
	if _down:
		_part(texture, SEAM, 1.0, self, Vector2(-HATCH_SIZE.x * 0.5, -HATCH_SIZE.y * (1.0 - SEAM)))
		_lid = Node2D.new()
		_lid.position = Vector2(-HATCH_SIZE.x * 0.5, -HATCH_SIZE.y) + HINGE * HATCH_SIZE
		add_child(_lid)
		_part(texture, 0.0, SEAM, _lid, -HINGE * HATCH_SIZE)
	else:
		FixtureArt.attach(self, &"ladder_segment", Vector2(-LADDER_WIDTH * 0.5, -_climb), Vector2(LADDER_WIDTH, _climb), true)
		if not _ring:
			return
		# 天花板的開口：同一圈座，倒過來鎖在天花板下面。
		var ring := _part(texture, SEAM, 1.0, self, Vector2(-HATCH_SIZE.x * 0.5, -_climb))
		ring.flip_v = true
	_glow = LightKit.create_point_light(LAMP, 46.0 if _down else 60.0, 0.0, false)
	_glow.position = Vector2(0.0, -4.0 if _down else -_climb + 6.0)
	add_child(_glow)
	_show()


## 圖上 from～to（高度比例）的那一條。
func _part(texture: Texture2D, from: float, to: float, parent: Node2D, at: Vector2) -> Sprite2D:
	var size := texture.get_size()
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	sprite.region_enabled = true
	sprite.region_rect = Rect2(0.0, size.y * from, size.x, size.y * (to - from))
	sprite.scale = HATCH_SIZE / size
	sprite.position = at
	parent.add_child(sprite)
	return sprite


func _on_lid(point: Vector2) -> Vector2:
	return _lid.to_global((point - HINGE) * HATCH_SIZE)


func _show() -> void:
	if _lid != null:
		_lid.rotation = LID_ANGLE * _openness - 0.02 * maxf(_pull, 0.0)
		_lid.position.y = -HATCH_SIZE.y * (1.0 - HINGE.y) - 0.5 * absf(_pull)
	if _glow == null:
		return
	# 走得過去才有光：蓋著的時候從縫裡漏一點，掀開以後從底下照上來。
	_glow.energy = 0.0 if not _portal.is_open() else lerpf(0.35, 0.9, _openness)


func _process(_delta: float) -> void:
	_show()


func _draw() -> void:
	if not _down:
		return
	# 兩支倒 U 的扶手：下去時抓得住，遠遠也看得出這裡有個口。
	for side: float in [-1.0, 1.0]:
		var x := side * (RAIL_AT + RAIL_WIDTH * 0.5)
		var bend := PackedVector2Array()
		for i in 9:
			var a := PI + PI * i / 8.0
			bend.append(Vector2(x + cos(a) * RAIL_WIDTH * 0.5, -RAIL_HEIGHT + RAIL_WIDTH * 0.5 + sin(a) * RAIL_WIDTH * 0.5))
		bend.insert(0, Vector2(x - RAIL_WIDTH * 0.5, 0.0))
		bend.append(Vector2(x + RAIL_WIDTH * 0.5, 0.0))
		draw_polyline(bend, RAIL_INK, 2.8, true)
		draw_polyline(bend, RAIL_STEEL, 1.6, true)
		draw_polyline(bend.slice(1, 7), RAIL_LIT, 0.5, true)
		for foot: float in [-1.0, 1.0]:
			draw_line(Vector2(x + foot * RAIL_WIDTH * 0.5 - 2.0, -0.7), Vector2(x + foot * RAIL_WIDTH * 0.5 + 2.0, -0.7), RAIL_INK, 1.4)


func arrive(player: Player) -> DoorAct:
	return DoorAct.arrive(self, player, _climb_out_seconds() + (PUSH_SECONDS + ASIDE_SECONDS if _down else 0.0))


# --- DoorAct 問的 ---------------------------------------------------------

func act_grip() -> Vector2:
	if not _down:
		return to_global(Vector2(HAND_REACH * act_side(), -_rung_height(HAND_RUNG)))
	if _openness > 0.0 or _wheel_turn >= 1.0:
		return _on_lid(HANDLE)
	return _on_lid(WHEEL) + Vector2(sin(_wheel_turn * TAU * 2.0) * SPIN_SWEEP, 0.0) + Vector2(_pull * 1.5, 0.0)


## 鉸鏈在左邊，人站右邊。
func act_side() -> int:
	return 1 if _down else -1


func act_seconds() -> float:
	return HATCH_SECONDS if _down else 0.1


func act_work(t: float) -> void:
	if not _down:
		return
	var before := _wheel_turn
	_wheel_turn = minf(t / SPIN_PART, 1.0)
	if before == 0.0 and _wheel_turn > 0.0:
		Sfx.play(&"latch_bolt", -6.0, 0.05)
	var lift := clampf((t - SPIN_PART) / (1.0 - SPIN_PART), 0.0, 1.0)
	if _openness == 0.0 and lift > 0.0:
		Sfx.play(&"door_steel_open", -5.0, 0.05)
	# 一開始很重，過了頂點自己倒過去，碰到底彈一下。
	_openness = lift * lift * (3.0 - 2.0 * lift) + LID_BOUNCE * sin(clampf((lift - 0.8) / 0.2, 0.0, 1.0) * PI)
	_show()


func act_pull(amount: float) -> void:
	_pull = amount
	_show()


func act_through() -> Vector2:
	return Vector2(0.9 if _down else 0.0, global_position.x)


func act_cancel() -> void:
	_pull = 0.0
	_wheel_turn = 0.0
	_openness = 0.0
	_show()


## 轉過去背對鏡頭，手腳上梯子，一格一格爬；快看不見了才換區。
func act_leave(player: Player, t: float) -> bool:
	if not _leaving:
		_leaving = true
		_turn_from = -PI if player.facing < 0 else 0.0
	player.facing = 1
	player.turned_away = true
	if t < TURN_SECONDS:
		_turn_away(player, smoothstep(0.0, 1.0, t / TURN_SECONDS))
		return false
	t -= TURN_SECONDS
	var steps := clampf((t - MOUNT_SECONDS * (0.4 if _down else 1.0)) / STEP_SECONDS, 0.0, DEEP)
	_show_climb(player, -steps if _down else steps, t / MOUNT_SECONDS)
	return steps >= TELL_AT


func act_arrive(player: Player, t: float) -> float:
	var out := _climb_out_seconds()
	var seconds := t * (out + (PUSH_SECONDS + ASIDE_SECONDS if _down else 0.0))
	player.facing = 1
	player.turned_away = true
	if _down:   # 從下面把蓋子頂開，人爬上來，往旁邊走開，蓋子才落回去
		seconds -= PUSH_SECONDS
		var was := _openness
		_openness = smoothstep(-PUSH_SECONDS, 0.0, seconds) * (1.0 - smoothstep(out + 0.2, out + ASIDE_SECONDS, seconds))
		if was <= 0.0 and _openness > 0.0:
			Sfx.play(&"door_steel_open", -6.0, 0.05)
		elif t >= 1.0 and was > 0.0:
			Sfx.play(&"door_steel_close", -6.0, 0.05)
		_show()
	var left := COME_FROM * (1.0 if not _down else DEEP / COME_FROM) - maxf(seconds, 0.0) / STEP_SECONDS
	if seconds < out - TURN_SECONDS:
		player.global_position.x = global_position.x
		var off := (out - TURN_SECONDS - seconds) / MOUNT_SECONDS
		_show_climb(player, maxf(left, 0.0) * (-1.0 if _down else 1.0), off)
		return NAN
	_put_down(player)
	if seconds < out:
		_turn_away(player, 1.0 - smoothstep(0.0, 1.0, (seconds - out + TURN_SECONDS) / TURN_SECONDS))
		return NAN
	return global_position.x + HATCH_SIZE.x * 0.5 + 14.0 if _down else NAN


func _climb_out_seconds() -> float:
	return (DEEP if _down else COME_FROM) * STEP_SECONDS + MOUNT_SECONDS + TURN_SECONDS


func act_release(player: Player) -> void:
	_leaving = false
	_turn_from = 0.0
	player.turned_away = false
	_put_down(player)
	if not _portal.is_door_open():
		act_cancel()


## 第幾根橫桿離地多高（梯子從天花板往下畫）。
func _rung_height(index: int) -> float:
	return fposmod(_climb - RUNG_FROM_TOP, RUNG) + index * RUNG


## 她踩的第 n 格離地多高：0 是地面（井口是邊框），井裡往下每格一樣深。
func _foothold(n: float) -> float:
	if _down:
		return RIM + n * STEP_DROP
	return 0.0 if n <= 0.0 else _rung_height(int(n) - 1)


## 肩膀離地 h 時手扶在哪裡：先是兩側立柱（跟肩膀差不多高），快沉下去了改按在井口的邊框上。
func _handhold(h: float) -> Vector2:
	return Vector2(RAIL_AT, minf(h, RAIL_HEIGHT - 4.0)) if h > 9.0 else Vector2(RIM_HAND, RIM + 0.6)


## 側面轉到背對鏡頭：0＝側面，1＝背對。
func _turn_away(player: Player, amount: float) -> void:
	var visual := player._visual as PlayerVisual
	if visual.rig != null and visual.rig.turn != null:
		visual.rig.present_spin(visual._input, Vector3.ONE * lerpf(_turn_from, -PI * 0.5, amount))


## 背對著爬到第幾格；on 是手腳上梯子幾成。
func _show_climb(player: Player, up: float, on: float) -> void:
	if not is_instance_valid(_climber):
		_climber = RungClimber.create((player._visual as PlayerVisual).rig)
		if _climber == null:
			player.show_lower(-_foothold(up))
			return
		_climber.rung_height = _foothold
		if _down:
			_climber.rail = _handhold
		player.add_child(_climber)
	(player._visual as PlayerVisual).rig.visible = false
	player.show_lower(-_foothold(up))
	_climber.global_position = global_position
	_climber.show_at(up, clampf(on, 0.0, 1.0))
	_clip(player, true, global_position.y - (RIM if _down else _climb), not _down)


func _put_down(player: Player) -> void:
	if is_instance_valid(_climber):
		_climber.queue_free()
		_climber = null
	if (player._visual as PlayerVisual).rig != null:
		(player._visual as PlayerVisual).rig.visible = true
	player.show_lower(0.0)
	_clip(player, false, 0.0)


## 只畫地面以上（keep_below：天花板以下）的那一截身體。
func _clip(player: Player, on: bool, line: float, keep_below := false) -> void:
	var item := player.get_canvas_item()   # 她站著不動、只有樣子在移，裁的線才不會跟著晃
	RenderingServer.canvas_item_set_clip(item, on)
	var y := line - player.global_position.y
	RenderingServer.canvas_item_set_custom_rect(item, on, Rect2(-300.0, y if keep_below else y - 600.0, 600.0, 600.0))
