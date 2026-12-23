extends RefCounted
## 把一個昏過去的人揹在背上（ST-84）：她的胸口貼著他的背，近側的手從他肩膀往前垂，大腿夾在他腰側，他的手從下面托著。
## 她的零件掛在他的胸口骨頭上，所以跟著他起伏；頭、手、小腿再各自慢半拍。每一格在演員的動作算完之後叫一次 pose()。
##
## 位置都用圖上的像素（tools/assets/build_flood_carried.py 切出來的五件同一個畫布）：畫布怎麼擺進骨架由 CANVAS_AT、CANVAS_SCALE 決定，
## 各零件的轉軸與他手掌托的地方寫在圖上，零件怎麼動，手就跟到哪裡。

const ART := "res://art/environment/stages/flood_memory_carried__%s.png"
const CANVAS_AT := Vector2(-15.6, -54.6)    ## 畫布左上角在骨架的位置（骨架像素，面向右、他前傾 LEAN 時）
const CANVAS_SCALE := 0.1125                ## 她坐著從頭到臀約 25 個骨架像素，他站著 56
## 零件：掛在誰底下、畫在哪一層、轉軸（圖上的像素）、平常的角度。
## 他的上身是 1、頭 5、近側的上臂 8、手 10：她的身體在他背後，頭、手和腿在他身前。
const PARTS := {
	&"body": ["", 0, Vector2(100.0, 100.0), 0.0],
	&"leg": ["", 6, Vector2(90.0, 193.3), 0.0],
	&"head": ["", 6, Vector2(104.7, 87.3), 0.0],
	&"arm": ["", 9, Vector2(100.0, 90.7), -1.0],
	&"forearm": [&"arm", 0, Vector2(125.3, 137.3), 1.05],
}
const PALMS := {"front": Vector2(141.3, 201.3), "back": Vector2(141.3, 201.3)}   ## 他的手掌托在她大腿下面（圖上的像素）
const PALM_ANGLE := -0.25
const PALM := Vector2(2.6, 0.0)             ## 手掌心在手骨底下的位置

const LEAN := 0.42           ## 上身前傾（弧度，約 24 度）
const HEAD_UP := 0.3         ## 頭抬回來看路
const KNEES := 2.2           ## 膝蓋彎下去，骨盆低多少
const SLIDE := Vector2(-0.4, 2.6)   ## slip 是 1 時她滑下來多少
const FOLLOW := 7.0          ## 頭、手、腿追上他的快慢（每秒）；越小越慢半拍
const NOD := 0.07            ## 他起伏一個骨架像素，她的頭點多少（弧度）
const DANGLE := 0.11

var _rig: CharacterRig
var _seat: Node2D
var _parts: Dictionary[StringName, Sprite2D] = {}
var _home := Vector2.ZERO
var _trailing := NAN         ## 慢半拍的胸口高度
var _sway := 0.0
var _clock := 0.0
var _leaned := INF           ## 上次擺完時胸口的角度


## 掛上去；缺圖或這副骨架沒有胸口就回傳 false。
func mount(rig: CharacterRig) -> bool:
	var chest := rig.bone(&"chest")
	if chest == null:
		return false
	_rig = rig
	_seat = Node2D.new()
	for id: StringName in PARTS:
		var path: String = ART % id
		if not ResourceLoader.exists(path):
			push_error("[Piggyback] 找不到 %s" % path)
			_seat.free()
			return false
		var entry: Array = PARTS[id]
		var part := Sprite2D.new()
		part.texture = load(path)
		part.centered = false
		part.offset = -(entry[2] as Vector2)
		part.rotation = entry[3]
		part.z_index = entry[1]
		part.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		if entry[0]:
			part.position = (entry[2] as Vector2) - (PARTS[entry[0]][2] as Vector2)
			_parts[entry[0]].add_child(part)
		else:
			part.position = (entry[2] as Vector2) * CANVAS_SCALE
			part.scale = Vector2.ONE * CANVAS_SCALE
			_seat.add_child(part)
		_parts[id] = part
	# 站著前傾 LEAN 時畫布該在哪裡，換算成胸口骨頭底下的位置
	var at := rig.rest(&"hip") + rig.rest(&"chest")
	_home = (CANVAS_AT - at).rotated(-LEAN)
	_seat.position = _home
	_seat.rotation = -LEAN
	chest.add_child(_seat)
	return true


func unmount() -> void:
	if is_instance_valid(_seat):
		_seat.queue_free()


## slip 0～1 她往下滑多少；brace 再往前壓多少（弧度）；grab 0～1 近側的手離開她的腿、伸到 rope（骨架座標）。
func pose(delta: float, slip: float, brace := 0.0, grab := 0.0, rope := Vector2.ZERO) -> void:
	var chest := _rig.bone(&"chest")
	if chest.rotation == _leaned:
		return   # 這一格他的動作沒有重算（畫面外），不能再疊一次
	_bend_knees()
	chest.rotation += LEAN + brace
	_leaned = chest.rotation
	_rig.bone(&"head").rotation -= HEAD_UP + brace
	_seat.position = _home + SLIDE.rotated(-LEAN) * slip
	_follow(delta)
	for which: String in PALMS:
		var away := smoothstep(0.0, 1.0, grab) if which == "front" else 0.0
		var angle := PALM_ANGLE * (1.0 - away)
		var at := _palm_at(which).lerp(rope, away)
		_reach(_chain("arm", which, "hand"), at - PALM.rotated(angle), angle, 1.0)
	_rig.refresh_limbs(true)


## 他的手掌離她大腿下緣多遠（骨架像素）；測試與檢查用。
func palm_gap(which: String) -> float:
	return _palm_at(which).distance_to(_to_skeleton(_rig.bone(StringName("hand_" + which)).to_global(PALM)))


func _palm_at(which: String) -> Vector2:
	var leg := _parts[&"leg"]
	return _to_skeleton(leg.to_global((PALMS[which] as Vector2) + leg.offset))


func _chain(limb: String, side: String, end: String) -> Array[StringName]:
	return [StringName("%s_%s_upper" % [limb, side]), StringName("%s_%s_lower" % [limb, side]), StringName("%s_%s" % [end, side])]


## 頭、手、小腿慢半拍：追著他胸口的高度，差多少就晃多少。
func _follow(delta: float) -> void:
	_clock += delta
	var height := _to_skeleton(_rig.bone(&"chest").global_position).y
	if is_nan(_trailing):
		_trailing = height
	var behind := clampf(height - _trailing, -2.0, 2.0)
	_trailing = lerpf(_trailing, height, 1.0 - exp(-FOLLOW * delta))
	_sway = lerpf(_sway, behind, 1.0 - exp(-FOLLOW * 1.5 * delta))
	var breath := sin(_clock * 1.7) * 0.012
	_turn(&"head", _sway * NOD + breath)
	_turn(&"arm", _sway * NOD)
	_turn(&"forearm", _sway * DANGLE + sin(_clock * 2.3) * 0.03)   # 前臂鬆鬆垂著，晃得最多
	_turn(&"leg", -_sway * NOD * 0.5)


func _turn(id: StringName, angle: float) -> void:
	_parts[id].rotation = float(PARTS[id][3]) + angle


## 骨盆放低，兩隻腳留在原地：膝蓋自己彎。
func _bend_knees() -> void:
	var feet: Dictionary[String, Vector2] = {}
	var angles: Dictionary[String, float] = {}
	for side: String in ["front", "back"]:
		var foot := _rig.bone(StringName("foot_" + side))
		feet[side] = _to_skeleton(foot.global_position)
		angles[side] = _angle(foot)
	_rig.bone(&"hip").position.y += KNEES
	for side: String in feet:
		_reach(_chain("leg", side, "foot"), feet[side], angles[side], -1.0)


## 兩段骨頭伸到 target（骨架座標）；side 是中間那個關節凸向哪一邊（1 往後，手肘；-1 往前，膝蓋）。
func _reach(chain: Array[StringName], target: Vector2, end_angle: float, side: float) -> void:
	var upper := _rig.bone(chain[0])
	var lower := _rig.bone(chain[1])
	var end := _rig.bone(chain[2])
	var a := lower.position.length()
	var b := end.position.length()
	var root := _to_skeleton(upper.global_position)
	var line := target - root
	var span := clampf(line.length(), absf(a - b) + 0.05, a + b - 0.05)
	var bend := acos(clampf((a * a + span * span - b * b) / (2.0 * a * span), -1.0, 1.0))
	var upper_angle := line.angle() + bend * side
	var joint := root + Vector2.from_angle(upper_angle) * a
	var lower_angle := (root + line.normalized() * span - joint).angle()
	# 骨頭沒轉時指向正下方
	upper.rotation = angle_difference(_angle(upper.get_parent() as Node2D), upper_angle - PI * 0.5)
	lower.rotation = angle_difference(upper_angle, lower_angle)
	end.rotation = angle_difference(lower_angle - PI * 0.5, end_angle)


func _to_skeleton(point: Vector2) -> Vector2:
	return (_rig.bone(&"hip").get_parent() as Node2D).to_local(point)


func _angle(node: Node2D) -> float:
	var skeleton := _rig.bone(&"hip").get_parent() as Node2D
	return 0.0 if node == skeleton else (skeleton.global_transform.affine_inverse() * node.global_transform).get_rotation()
