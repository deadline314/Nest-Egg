class_name ServiceShaft
extends Node2D
## 維修井的兩頭（BG-165）。上面那一頭是地上的機械艙蓋：蹲下轉開轉盤、把蓋子掀起來、人往下沉進去；
## 下面那一頭是牆上的爬梯：手腳輪流踩著橫桿上去。原點是地面中點，由 Portal 擺放，凜的動作由 DoorAct 帶著走。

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
## 井裡的爬梯在右邊的井壁：一根根往下，每根差多少；人離梯子多遠、踩得到的最下面一根、手最高抓到扶手的哪裡。
const STEP_DROP := 11.0
const STEP_SECONDS := 0.2
const BODY_AT := 10.0
const WALL_AT := HATCH_SIZE.x * 0.5 - 4.0
const RIM := HATCH_SIZE.y * (1.0 - SEAM)
const DEEP := 7.0
## 爬到第幾根才換區（最後一隻手快放開）；掀開蓋子之後轉身退到井口幾秒。
const TELL_AT := 5.6
const TURN_SECONDS := 0.42
## 上來時先頂開蓋子幾秒，站上井口以後走開、蓋子落下幾秒。
const PUSH_SECONDS := 0.4
## 上來時先只看到手搭著邊框（身體還在第幾根），停一下才撐起來。
const HANDS_FIRST := 6.0
const HANDS_SECONDS := 0.35
const ASIDE_SECONDS := 0.55
## 兩隻手各自：第幾根到第幾根之間從扶手換到井口邊框、再放開；抓在扶手和邊框的哪裡（離井口中心、離地）。
const HANDS := {&"front": [2.3, 2.7, 5.2, 5.6], &"back": [3.2, 3.6, 6.3, 6.7]}
const ON_RAIL := {&"front": Vector2(HATCH_SIZE.x * 0.5 - 4.5, -33.0), &"back": Vector2(HATCH_SIZE.x * 0.5 - 4.5, -31.0)}
const ON_RIM := {&"front": Vector2(HATCH_SIZE.x * 0.5 - 2.0, -RIM - 0.6), &"back": Vector2(HATCH_SIZE.x * 0.5 - 5.0, -RIM - 0.6)}
## 身子往下時手順著扶手滑下來：身體每下去一像素滑幾像素、最低到離地多高。
const RAIL_SLIDE := 0.85
const RAIL_LOW := -9.0
## 牆上的梯子：橫桿間距、最下面一根離地多高（對應 ladder_segment 的畫法）、多寬；一秒爬幾像素、爬幾秒後換區；站上去時手和腳在第幾根。
const RUNG := 10.0
const RUNG_FROM_TOP := 4.75
const LADDER_WIDTH := 20.0
const CLIMB_SPEED := 62.0
const CLIMB_TELL := 0.7
const CLIMB_IN := 66.0
const HAND_RUNG := 4
const FOOT_RUNG := 0
const HAND_REACH := 8.0
const FOOT_REACH := 4.0
const LAMP := Color("ffca85")

var _portal: Portal
var _down := true
var _climb := 0.0
var _lid: Node2D
var _wheel_turn := 0.0
var _openness := 0.0
var _pull := 0.0
var _glow: PointLight2D


static func create(portal: Portal, look: Dictionary) -> ServiceShaft:
	var shaft := ServiceShaft.new()
	shaft.name = "ServiceShaft"
	shaft._portal = portal
	shaft._down = look["shaft"] == "down"
	shaft._climb = look["climb"]
	shaft._build(look["frame"])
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
	# 走得過去才有光：蓋著的時候從縫裡漏一點，掀開以後從底下照上來。
	_glow.energy = 0.0 if not _portal.is_open() else lerpf(0.35, 0.9, _openness)


func _process(_delta: float) -> void:
	_show()


func _draw() -> void:
	if not _down:
		return
	# 兩支倒 U 的扶手：下去時抓得住，遠遠也看得出這裡有個口。
	for side: float in [-1.0, 1.0]:
		var x := side * (HATCH_SIZE.x * 0.5 - 1.0)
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
	return DoorAct.arrive(self, player, PUSH_SECONDS + HANDS_SECONDS + HANDS_FIRST * STEP_SECONDS + ASIDE_SECONDS if _down else 1.3)


# --- DoorAct 問的 ---------------------------------------------------------

func act_grip() -> Vector2:
	if not _down:
		return to_global(Vector2(LADDER_WIDTH * 0.3 * act_side(), -_rung_height(HAND_RUNG)))
	if _openness > 0.0 or _wheel_turn >= 1.0:
		return _on_lid(HANDLE)
	return _on_lid(WHEEL) + Vector2(sin(_wheel_turn * TAU * 2.0) * SPIN_SWEEP, 0.0) + Vector2(_pull * 1.5, 0.0)


## 鉸鏈在左邊，人站右邊。
func act_side() -> int:
	return 1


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
	return Vector2(0.9 if _down else 0.0, global_position.x + (BODY_AT if _down else HAND_REACH * act_side()))


func act_cancel() -> void:
	_pull = 0.0
	_wheel_turn = 0.0
	_openness = 0.0
	_show()


## 轉身背對井口、扶著扶手一腳一腳踩下去／爬上梯子；快看不見了才換區。
func act_leave(player: Player, t: float) -> bool:
	if not _down:
		_climb_to(player, CLIMB_SPEED * t)
		return t >= CLIMB_TELL
	player.facing = 1
	if t < TURN_SECONDS:
		_grab(player, 0.0, smoothstep(TURN_SECONDS * 0.4, TURN_SECONDS, t))
		return false
	var rung := minf((t - TURN_SECONDS) / STEP_SECONDS, DEEP)
	_on_rungs(player, rung)
	return rung >= TELL_AT


func act_arrive(player: Player, t: float) -> float:
	if not _down:
		player.facing = -act_side()
		_climb_to(player, CLIMB_IN * (1.0 - smoothstep(0.0, 0.8, t)))
		return NAN
	# 從下面把蓋子頂開，手搭上邊框，撐起來跨出井口，往旁邊走開，蓋子才落回去。
	var climbing := HANDS_FIRST * STEP_SECONDS
	var up := PUSH_SECONDS + HANDS_SECONDS   # 從這時開始往上爬
	var out := up + climbing
	var seconds := t * (out + ASIDE_SECONDS)
	player.facing = 1
	var was := _openness
	_openness = smoothstep(0.0, PUSH_SECONDS, seconds) * (1.0 - smoothstep(out + 0.2, out + ASIDE_SECONDS, seconds))
	if was <= 0.0 and _openness > 0.0:
		Sfx.play(&"door_steel_open", -6.0, 0.05)
	elif t >= 1.0 and was > 0.0:
		Sfx.play(&"door_steel_close", -6.0, 0.05)
	_show()
	if seconds < out:
		player.global_position.x = global_position.x + BODY_AT
		var deeper := 1.0 - smoothstep(PUSH_SECONDS - 0.1, up - 0.1, seconds)   # 手從井裡伸上來
		_on_rungs(player, HANDS_FIRST * (1.0 - clampf((seconds - up) / climbing, 0.0, 1.0)) + deeper)
		return NAN
	player.show_lower(-RIM * (1.0 - smoothstep(out, out + 0.2, seconds)))
	_clip(player, false, 0.0)
	return global_position.x + HATCH_SIZE.x * 0.5 + 14.0


func act_release(player: Player) -> void:
	player.show_lower(0.0)
	_clip(player, false, 0.0)
	if not _portal.is_door_open():
		act_cancel()


## 踩到第幾根時身體往下多少：腳先踩穩，身體才跟著下去。
func _sunk(rung: float) -> float:
	return (floorf(rung) + smoothstep(0.35, 1.0, rung - floorf(rung))) * STEP_DROP


## 在井裡的爬梯上：rung 是踩到第幾根（0＝站在井口的邊框上，往下數）。一隻腳先探到下一根踩穩，身體才跟著下去。
func _on_rungs(player: Player, rung: float) -> void:
	var step := floorf(rung)
	var part := rung - step
	var body := _sunk(rung) - RIM
	player.show_lower(body)
	_clip(player, true, global_position.y - RIM)
	_grab(player, rung, 1.0)
	var rig := (player._visual as PlayerVisual).rig
	if rig == null:
		return
	var moving := smoothstep(0.0, 0.5, part)
	for foot: Array in [[&"back", 0], [&"front", 1]]:
		var steps := fposmod(step, 2.0) == float(foot[1])   # 這一步輪到這隻腳
		var level := lerpf(maxf(step - 1.0, 0.0), step + 1.0, moving) if steps else step
		var swing := sin(moving * PI) * 5.0 if steps else 0.0
		rig.place_foot(foot[0], global_position + Vector2(WALL_AT - 3.0 - swing, level * STEP_DROP - RIM - 3.0), 0.1)


## 手先在扶手上，身子下去以後一隻一隻換到井口的邊框，最後才放開。
func _grab(player: Player, rung: float, weight: float) -> void:
	var rig := (player._visual as PlayerVisual).rig
	if rig == null or weight <= 0.0:
		return
	rig.bow(0.3 * weight * (1.0 - smoothstep(0.5, 3.0, rung)), 0.25 * weight)
	for hand: StringName in HANDS:
		var turns: Array = HANDS[hand]
		var rail: Vector2 = ON_RAIL[hand]
		rail.y = minf(rail.y + _sunk(rung) * RAIL_SLIDE, RAIL_LOW)
		var at := global_position + rail.lerp(ON_RIM[hand], smoothstep(turns[0], turns[1], rung))
		var hold := weight * (1.0 - smoothstep(turns[2], turns[3], rung))
		if hold <= 0.0:
			continue
		var shoulder := rig.bone(StringName("arm_%s_upper" % hand)).global_position
		rig.place_hand(hand, shoulder + (at - shoulder).limit_length(rig.arm_length(hand) - 1.6), Vector2(1.0, -0.25).angle(), hold, null, 0.15, true)


## 第幾根橫桿離地多高（梯子從天花板往下畫）。
func _rung_height(index: int) -> float:
	return fposmod(_climb - RUNG_FROM_TOP, RUNG) + index * RUNG


## 身體離地 by 像素：手腳輪流，換手的那一下才離開橫桿。
func _climb_to(player: Player, by: float) -> void:
	player.show_lower(-by)
	_clip(player, true, global_position.y - _climb, true)
	var rig := (player._visual as PlayerVisual).rig
	if rig == null:
		return
	var climbed := by / RUNG
	for limb: Array in [[&"front", 0.0, true], [&"back", 1.0, true], [&"back", 0.0, false], [&"front", 1.0, false]]:
		var turn := (climbed + float(limb[1])) * 0.5
		var on := 2.0 * (floorf(turn) + smoothstep(0.72, 1.0, fposmod(turn, 1.0))) - float(limb[1])
		var hand: bool = limb[2]
		var y := global_position.y - _rung_height(HAND_RUNG if hand else FOOT_RUNG) - on * RUNG
		var x := player.global_position.x + player.facing * (HAND_REACH if hand else FOOT_REACH)
		if hand:
			rig.place_hand(limb[0], Vector2(x, y), Vector2(player.facing, -0.5).angle(), 1.0, null, 0.1)
		else:
			rig.place_foot(limb[0], Vector2(x, y - 3.0), 0.15)


## 只畫地面以上（keep_below：天花板以下）的那一截身體。
func _clip(player: Player, on: bool, line: float, keep_below := false) -> void:
	var item := player.get_canvas_item()   # 她站著不動、只有樣子在移，裁的線才不會跟著晃
	RenderingServer.canvas_item_set_clip(item, on)
	var y := line - player.global_position.y
	RenderingServer.canvas_item_set_custom_rect(item, on, Rect2(-300.0, y if keep_below else y - 600.0, 600.0, 600.0))
