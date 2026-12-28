class_name RungClimber
extends Node2D
## 背對鏡頭爬梯子的凜（NE-614 之後的待看第 46 項）：一套背面的零件，手和腳直接對準橫桿，一步一格、左右輪流。
## 每一步：腳先踩上下一根、身體推上去、重心換到那隻腳，手再往上抓。倒著走就是往下爬。
## 圖從 art_src/characters/rin_climb/cut.py 切出來；原點放在梯子正中間的地面，由 ServiceShaft 帶著走。

const DIR := "res://art/characters/rin/climb/"
## 圖上幾像素是世界的一像素。底下的長度都用圖上的像素，原點是踩著的那根橫桿正中間，y 往下。
const PX := 21.6
const HIP := Vector2(13.0, -658.0)
const CHEST := Vector2(1.0, -773.0)
const SHOULDER := Vector2(80.0, -205.0)
const THIGH_ROOT := Vector2(54.0, -24.0)
const PELVIS_PIN := Vector2(0.0, -112.0)
const NECK := Vector2(10.0, -249.0)
const FOOT_X := 83.0
const HAND_X := 134.0
const ANKLE := 150.0
const THIGH := 285.0
const SHIN := 235.0
## 手臂伸直多長（上臂、前臂）；肘和膝往外張開幾成（其餘朝著梯子，看起來變短）。
const ARM := 340.0
const UPPER_ARM := 168.0
const LOWER_ARM := 178.0
const OUT := 0.5
## 重心左右換多寬、骨盆和肩膀跟著斜幾弧度。
const SWAY := 13.0
const HIP_TILT := 0.05
const ROLL := 0.035
## 手比腳高幾根。
const HAND_ABOVE := 5
## 長條圖上關節在幾成的地方。
const JOINT := {&"sleeve": 0.66, &"leg": 0.567, &"leg_gun": 0.567}
## 會發光的零件（鞋底、褲邊）另外有一張 _glow。
const GLOWING: Array[StringName] = [&"pelvis", &"boot"]
const PARTS: Array[StringName] = [&"head", &"torso", &"pelvis", &"sleeve", &"arm_skin", &"arm_metal", &"leg", &"leg_gun", &"boot"]
## 前臂的圖：手抓的地方到手肘的方向。
const FOREARM := {&"arm_skin": Vector2(-22.0, 175.0), &"arm_metal": Vector2(60.0, 163.0)}
## 前臂露在袖口外面的那一截多長。
const BARE_FOREARM := 112.0
## 站在地上時手垂在哪裡。
const HANGING := Vector2(128.0, -585.0)

## 往上爬了幾格；整數的那一刻兩隻腳各踩一根。
var up := 0.0
## 0＝站在地上面對梯子，1＝手腳都上了梯子。
var on := 1.0
## 第 n 根橫桿離原點多高（世界像素）。
var rung_height := func(n: float) -> float: return n * 10.0
## 手改扶兩側的立柱，人往下手就一手一手往下換，最後按在井口的邊框上：手在肩膀高度 h 時該放的位置（離中心多遠、離地多高，世界像素）；空的＝抓橫桿。
var rail := Callable()

var _art: Dictionary[StringName, Texture2D] = {}
var _pin: Dictionary[StringName, Vector2] = {}
var _glow := Node2D.new()


func _init() -> void:
	add_child(_glow)


## 圖少了就回傳 null（原因記在錯誤裡），呼叫的人照舊只移動身體。
static func create(rig: CharacterRig) -> RungClimber:
	var climber := RungClimber.new()
	climber.name = "RungClimber"
	var table: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "cut.json"))
	for part in PARTS:
		var path := DIR + part + ".png"
		if not table is Dictionary or not (table as Dictionary).has(String(part)) or not ResourceLoader.exists(path):
			push_error("[RungClimber] 爬梯子的零件不能用：%s" % path)
			climber.free()
			return null
		climber._art[part] = load(path)
		var pin: Array = table[String(part)]["pivot"]
		climber._pin[part] = Vector2(pin[0], pin[1])
	for part in GLOWING:
		climber._art[StringName(part + "_glow")] = RigLibrary.optional_texture(DIR + part + "_glow.png")
	climber._glow.draw.connect(climber._draw_glow)
	climber._glow.material = CharacterRig._glow_material()
	if rig != null:
		rig.bind_attachment(climber)
	return climber


func show_at(p_up: float, p_on := 1.0) -> void:
	up = p_up
	on = p_on
	queue_redraw()
	_glow.queue_redraw()


## 這一刻身體的每個關節在哪裡；畫圖和測試都用它。
func pose() -> Dictionary:
	var s := floorf(up)
	var f := up - s
	var right_moves := posmod(int(s), 2) == 0
	var stand := 1.0 if right_moves else -1.0   # 重心原本在要動的那隻腳上
	var rise := smoothstep(0.12, 0.88, f)
	var base := Vector2(0.0, _level(s + rise))
	var shift := stand * (1.0 - 2.0 * smoothstep(0.0, 0.4, f)) * on
	var tilt := -stand * (1.0 - 2.0 * smoothstep(0.1, 0.7, f)) * HIP_TILT * on
	var roll := stand * (1.0 - 2.0 * smoothstep(0.4, 0.95, f)) * ROLL * on
	var hip := base + Vector2(HIP.x + shift * SWAY, HIP.y)
	var chest := base + Vector2(CHEST.x + shift * SWAY * 0.25, CHEST.y)
	var result := {"hip": hip, "tilt": tilt, "chest": chest, "roll": roll}
	for side: float in [-1.0, 1.0]:
		var mine := (side > 0.0) == right_moves
		var step := smoothstep(0.0, 0.5, f) if mine else 0.0
		var reach := smoothstep(0.3, 0.88, f) if mine else 0.0
		# 腳
		var air := sin(PI * step)
		var foot := Vector2(side * (FOOT_X + 22.0 * air), _level(s + (2.0 * step if mine else 1.0)) - 14.0 * air)
		foot = Vector2(side * FOOT_X, _level(s)).lerp(foot, on)
		var root := hip + Vector2(side * THIGH_ROOT.x, THIGH_ROOT.y).rotated(tilt)
		var lean := 0.0
		var ankle := Vector2.ZERO
		var knee := Vector2.ZERO
		for i in 3:
			ankle = foot + Vector2(0.0, -ANKLE).rotated(lean)
			knee = _bend(root, ankle, Vector2(side, 0.0), THIGH, SHIN, OUT)
			lean = clampf(atan2(knee.x - ankle.x, ankle.y - knee.y) * 0.6, -0.22, 0.22)
		# 手
		var shoulder := chest + Vector2(side * SHOULDER.x, SHOULDER.y).rotated(roll)
		air = sin(PI * reach)
		var grip := Vector2(side * (HAND_X + 20.0 * air), _level(s + HAND_ABOVE + (2.0 * reach if mine else 1.0)) - 16.0 * air)
		var hanging := base + Vector2(side * HANGING.x, HANGING.y)
		if rail.is_valid():
			# 抓定一個點不動，輪到這隻手才換到下一個點
			var hold := _hold(s).lerp(_hold(s + 2.0), reach) if mine else _hold(s + 1.0)
			grip = Vector2(side * (hold.x * PX + 24.0 * air), -hold.y * PX)
			# 還搆不到就先垂著，搆得到才伸過去
			grip = hanging.lerp(grip, 1.0 - smoothstep(ARM * 0.95, ARM * 1.2, shoulder.distance_to(grip)) if grip.y > shoulder.y else 1.0)
		grip = hanging.lerp(grip, smoothstep(0.0, 1.0, on)) + Vector2(side * 46.0 * sin(PI * on), 0.0)
		grip = shoulder + (grip - shoulder).limit_length(ARM)
		var high := clampf((shoulder.y - grip.y) / 330.0, -1.0, 1.0)
		var elbow := shoulder + Vector2(side * (98.0 - 30.0 * high + 18.0 * sin(PI * maxf(high, 0.0))), 72.0 - 229.0 * high)
		if high < 0.0:   # 手在肩膀下面：手肘垂著
			elbow = shoulder + Vector2(side * 98.0, 72.0).lerp(Vector2(side * 60.0, 160.0), -high)
		if rail.is_valid():
			elbow = _bend(shoulder, grip, Vector2(side * 0.4, 1.0), UPPER_ARM, LOWER_ARM, 1.0)
		result[side] = {"root": root, "knee": knee, "ankle": ankle, "foot": foot, "lean": lean, "shoulder": shoulder, "elbow": elbow, "grip": grip, "high": maxf(high, 0.0)}
	return result


## 第 n 次換手時抓哪裡：照身體在那附近時肩膀的高度。
func _hold(n: float) -> Vector2:
	return rail.call((-_level(n - 0.4) - CHEST.y - SHOULDER.y) / PX)


## 第 n 根橫桿在圖上的 y；身體在兩根之間就內插。
func _level(n: float) -> float:
	var low := floorf(n)
	return -lerpf(rung_height.call(low), rung_height.call(low + 1.0), n - low) * PX


## 兩段的中間關節在哪裡；往 way 那一邊彎，out 是看得見的彎度。
func _bend(root: Vector2, end: Vector2, way: Vector2, upper: float, lower: float, out: float) -> Vector2:
	var span := end - root
	var length := maxf(span.length(), 1.0)
	var along := span / length
	var across := Vector2(-along.y, along.x)
	if across.dot(way) < 0.0:
		across = -across
	var x := (length * length + upper * upper - lower * lower) / (2.0 * length) if length > absf(upper - lower) else length * upper / (upper + lower)
	return root + along * x + across * sqrt(maxf(upper * upper - x * x, 0.0)) * out


func _draw() -> void:
	var body := pose()
	for side: float in [-1.0, 1.0]:
		var limb: Dictionary = body[side]
		_strip(&"leg_gun" if side > 0.0 else &"leg", limb["root"], limb["knee"], limb["ankle"], side < 0.0, 0.35)
		_piece(&"boot", limb["foot"], limb["lean"], side < 0.0)
	_piece(&"pelvis", body["hip"] + PELVIS_PIN.rotated(body["tilt"]), body["tilt"])
	for side: float in [-1.0, 1.0]:
		var limb: Dictionary = body[side]
		var part: StringName = &"arm_metal" if side > 0.0 else &"arm_skin"
		var fore: Vector2 = limb["grip"] - limb["elbow"]
		_piece(part, limb["grip"], angle_difference((FOREARM[part] as Vector2).angle(), (-fore).angle()))
		_strip(&"sleeve", limb["shoulder"], limb["elbow"], limb["elbow"] + fore.normalized() * maxf(20.0 + 38.0 * float(limb["high"]), fore.length() - BARE_FOREARM), side > 0.0, 0.45)
	_piece(&"torso", body["chest"], body["roll"])
	_piece(&"head", body["chest"] + NECK.rotated(body["roll"]), -0.6 * float(body["roll"]))


func _draw_glow() -> void:
	var body := pose()
	for side: float in [-1.0, 1.0]:
		_piece(&"boot_glow", body[side]["foot"], body[side]["lean"], side < 0.0, _glow)
	_piece(&"pelvis_glow", body["hip"] + PELVIS_PIN.rotated(body["tilt"]), body["tilt"], false, _glow)


func _piece(part: StringName, at: Vector2, angle: float, mirrored := false, on_item: Node2D = self) -> void:
	if _art[part] == null:
		return
	var flip := Vector2(-1.0 if mirrored else 1.0, 1.0)
	on_item.draw_set_transform_matrix(Transform2D(angle, flip / PX, 0.0, at / PX))
	on_item.draw_texture(_art[part], -_pin[StringName(String(part).trim_suffix("_glow"))])
	on_item.draw_set_transform_matrix(Transform2D.IDENTITY)


## 拉直的長條圖沿著「根部→關節→末端」的圓滑曲線畫；上段和下段各自按長度伸縮。
func _strip(part: StringName, root: Vector2, joint: Vector2, end: Vector2, mirrored: bool, roundness: float) -> void:
	var up_to := root.direction_to(joint)
	var onward := joint.direction_to(end)
	var r := minf(root.distance_to(joint), joint.distance_to(end)) * roundness
	var a := joint - up_to * r
	var b := joint + onward * r
	var path := PackedVector2Array()
	for i in 4:
		path.append(root.lerp(a, i / 4.0))
	for i in 11:
		var t := i / 10.0
		path.append(a.lerp(joint, t).lerp(joint.lerp(b, t), t))
	for i in 4:
		path.append(b.lerp(end, (i + 1) / 4.0))
	const MIDDLE := 9
	var along := PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		along.append(along[i - 1] + path[i].distance_to(path[i - 1]))
	var size := _art[part].get_size()
	var left := _pin[part].x
	var turn := -1.0 if mirrored else 1.0
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in path.size():
		var way := path[maxi(i - 1, 0)].direction_to(path[mini(i + 1, path.size() - 1)])
		var side := Vector2(way.y, -way.x) * turn
		points.append((path[i] - side * left) / PX)
		points.append((path[i] + side * (size.x - left)) / PX)
		var share: float = JOINT[part]
		var v := along[i] / maxf(along[MIDDLE], 0.01) * share if i <= MIDDLE else lerpf(share, 1.0, (along[i] - along[MIDDLE]) / maxf(along[-1] - along[MIDDLE], 0.01))
		uvs.append(Vector2(0.0, v))
		uvs.append(Vector2(1.0, v))
		if i > 0:
			var k := i * 2
			indices.append_array([k - 2, k - 1, k, k - 1, k + 1, k])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, points, PackedColorArray([Color.WHITE]), uvs, PackedInt32Array(), PackedFloat32Array(), _art[part].get_rid())
