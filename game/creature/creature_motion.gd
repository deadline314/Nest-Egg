class_name CreatureMotion
extends RefCounted
## 零件式生物的四足動作層（NE-532）：只有生物定義檔有 "motion" 段才建立，其他零件式生物完全不變。
## 做四件事，都在 PartCreature 算完通道（各零件的角度與位移）之後疊上去：
## 1. 脊椎：身體圖改成兩根骨頭（胸、臀）的網格，中段平滑過渡；前腳、頭、砲塔掛胸，後腳、尾掛臀。
##    胸與臀可以各自起伏、轉動（狀態通道用虛擬零件名 chest／hip 的 rot、x、y），撲出去伸展、落地收縮。
## 2. 腳踩實地：狀態的 plant（0～1）＝腳要不要踩在地上。踩地時用兩骨 IK 把每隻腳放到地面（後腳的小腿與蹠一起當一節），
##    身體壓低、後仰、扭動時腿自己彎，腳掌放平、不陷地也不浮空。
## 3. 步態：依速度在走（側對步序）、小跑（對角）、奔跑（有騰空）之間混合；相位用走過的距離累加，踩地的腳鎖在原地不滑，
##    肩與臀各自起伏、奔跑時脊椎伸縮。速度很慢時腳慢慢收回站姿。
## 4. 次要動態：尾巴、砲塔是跟著軀幹加速度晃的彈簧（有延遲、有餘勢、停下後衰減）；轉身用窄化翻面，不是一格瞬間翻過去。
##    bends：把一個零件的圖換成網格，從中段彎（彈簧驅動），一片尾板就多一節。
##    steady：頸抵銷胸的步態起伏，頭比肩穩。turn_lead：轉身時頭先翻過去、身體再跟上；翻面那一格彈簧歸零，不會被速度變號甩一下。
##    spine.waist：再多一節腰（身體圖變成胸、腰、臀三節）；步態的 arch 讓腰拱起，胸與臀照弧長靠近，背不會被拉長。
##    步態的 hop／hop_at 是一圈只騰空一次的高低，flex_at 是脊椎在一圈的哪裡最彎，toe 是擺盪時腳掌往下垂多少（弧度）。
##    land 是從空中落地那一刻把相位放在一圈的哪裡（前腳剛踩下），落地接著跑時腳步不會踩錯拍。
##    legs 的 fold：腿收短時中節（後腿的蹠、前腿的腕）跟著折多少，不會整條小腿像一根棍子。
##    狀態的 plant 可以分 {front, rear}，plant_after 是進狀態後幾秒那一組腳才開始踩地，plant_rate 是換過去多快。
##    狀態的 brace：從空中落地用前腳撐住，數字是落腳點比站姿往前多少；身體滑過去時前腳留在原地，這段時間不邁步。
## 規則與數字的來源見 design/12-cast-redraw/WATCHDOG_MOTION.md。

const TAU_F := TAU
## 腳收回站姿的速度門檻（像素／秒）：低於它步態淡出。
const SETTLE_SPEED := 8.0
const PLANT_BLEND := 10.0
## 腳從「不踩地」（空中）換成「踩地」的速度（每秒走完幾次）：用緩入緩出的斜坡，起步速度是 0，腳不會一格跳到地上。
const PLANT_RATE := 4.0
const GAIT_BLEND := 6.0
## 轉身時最窄只到原寬的這個比例就翻過去（太窄會變成一條紙片）。
const TURN_MIN_WIDTH := 0.4

var host: PartCreature
var _legs: Array[Dictionary] = []
var _gaits: Array[Dictionary] = []
var _gait_weights := PackedFloat32Array()
var _phase := 0.0
var _plant := 1.0  # 前後腳平均踩得多實
var _plant_ramps := {"front": 1.0, "rear": 1.0}
var _plants := {"front": 1.0, "rear": 1.0}
## 狀態指定的站位（腳相對站姿往前後移多少）：front／rear 兩組，平滑跟過去。
var _braced := -1.0  ## 落地之後身體已經滑過前腳多遠；負的＝不是從空中落地
var _stance := {"front": Vector2.ZERO, "rear": Vector2.ZERO}
var _move := 0.0
var _spine := {}
var _springs: Array[Dictionary] = []
var _prev_speed := 0.0
var _turn_time := 0.0
var _turn := 1.0
var _face := 0
## 轉身時先翻過去的零件（頭）：{part, speed}，以及它自己的翻面進度。
var _lead := {}
var _lead_turn := 1.0
## 抵銷胸部步態起伏的零件（頸）：{part, ratio}。
var _steady := {}
var _skip_accel := true
## IK 搆不到目標（被夾到最長或最短）的累計格數（量測用）。
var _clamps := 0
## 虛擬零件（chest、waist、hip）目前的通道值：{名稱: {rot, x, y}}；PartCreature 把指向它們的通道寫進來。
var virtual := {"chest": {"rot": 0.0, "x": 0.0, "y": 0.0}, "waist": {"rot": 0.0, "x": 0.0, "y": 0.0}, "hip": {"rot": 0.0, "x": 0.0, "y": 0.0}}


## 依定義檔的 motion 段建立；資料不完整時記錄錯誤並回傳 null（生物照舊用原本的動作）。
static func create(owner: PartCreature, config: Dictionary, path: String) -> CreatureMotion:
	var motion := CreatureMotion.new()
	motion.host = owner
	if not motion._setup(config, path):
		return null
	return motion


func _setup(config: Dictionary, path: String) -> bool:
	_turn_time = clampf(float(config.get("turn_time", 0.0)), 0.0, 0.6)
	var spine: Variant = config.get("spine", {})
	if spine is Dictionary and not (spine as Dictionary).is_empty():
		if not _build_spine(spine as Dictionary, path):
			return false
	for entry: Variant in config.get("gaits", []):
		if entry is Dictionary:
			var g := entry as Dictionary
			_gaits.append({"name": str(g.get("name", "")), "until": float(g.get("until", INF)), "stride": maxf(4.0, float(g.get("stride", 30.0))),
					"duty": clampf(float(g.get("duty", 0.6)), 0.2, 0.9), "lift": float(g.get("lift", 3.0)), "bob": float(g.get("bob", 0.0)),
					"flex": float(g.get("flex", 0.0)), "flex_at": float(g.get("flex_at", 0.0)), "arch": float(g.get("arch", 0.0)),
					"hop": float(g.get("hop", 0.0)), "hop_at": float(g.get("hop_at", 0.0)), "toe": float(g.get("toe", 0.0)), "land": float(g.get("land", -1.0)), "crouch": float(g.get("crouch", 0.0)),
					"center": {"front": float((g.get("center", {}) as Dictionary).get("front", 0.0)), "rear": float((g.get("center", {}) as Dictionary).get("rear", 0.0))},
					"phases": g.get("phases", {})})
	_gait_weights.resize(_gaits.size())
	if not _gaits.is_empty():
		_gait_weights[0] = 1.0
	for entry: Variant in config.get("legs", []):
		if not (entry is Dictionary):
			continue
		var leg := _build_leg(entry as Dictionary, path)
		if leg.is_empty():
			return false
		_legs.append(leg)
	for key: String in ["springs", "bends"]:
		for entry: Variant in config.get(key, []):
			if not (entry is Dictionary):
				continue
			var s := entry as Dictionary
			if not host._by_name.has(str(s.get("part", ""))):
				RigLibrary.report_once("creature_motion_%s:%s:%s" % [key, path, s.get("part", "")], "[CreatureMotion] %s 的 motion.%s 指向不存在的零件「%s」" % [path, key, s.get("part", "")])
				continue
			var spring := {"part": int(host._by_name[str(s["part"])]), "freq": maxf(0.5, float(s.get("freq", 4.0))), "damp": clampf(float(s.get("damp", 0.4)), 0.05, 2.0),
					"gain": float(s.get("gain", 0.002)), "limit": float(s.get("limit", 0.5)), "kick": float(s.get("kick", 0.0)), "angle": 0.0, "vel": 0.0}
			if key == "bends" and not _build_bend(spring, s, path):
				continue
			_springs.append(spring)
	for key: String in ["steady", "turn_lead"]:
		var entry: Variant = config.get(key, {})
		if entry is Dictionary and not (entry as Dictionary).is_empty():
			var part_name := str((entry as Dictionary).get("part", ""))
			if not host._by_name.has(part_name):
				RigLibrary.report_once("creature_motion_%s:%s" % [key, path], "[CreatureMotion] %s 的 motion.%s 指向不存在的零件「%s」" % [path, key, part_name])
				continue
			var value := {"part": int(host._by_name[part_name]), "ratio": clampf(float((entry as Dictionary).get("ratio", 0.6)), 0.0, 1.0),
					"speed": clampf(float((entry as Dictionary).get("speed", 2.0)), 1.0, 4.0)}
			if key == "steady":
				_steady = value
			else:
				_lead = value
	return true


# ---------------------------------------------------------------------------
# 脊椎
# ---------------------------------------------------------------------------

func _build_spine(config: Dictionary, path: String) -> bool:
	var body_name := str(config.get("part", "body"))
	if not host._by_name.has(body_name):
		RigLibrary.report_once("creature_motion_spine:" + path, "[CreatureMotion] %s 的 motion.spine 指向不存在的零件「%s」" % [path, body_name])
		return false
	var body: Dictionary = host._parts[int(host._by_name[body_name])]
	var joint: Node2D = body["joint"]
	var sprite := body["sprite"] as Sprite2D
	var chest_at := RigLibrary.vec2(config.get("chest"), Vector2(20, 0))
	var hip_at := RigLibrary.vec2(config.get("hip"), Vector2(-16, 0))
	var nodes := {}
	for side: String in ["chest", "hip"]:
		var node := Node2D.new()
		node.name = "Spine" + side.capitalize()
		node.position = chest_at if side == "chest" else hip_at
		joint.add_child(node)
		nodes[side] = node
		for part_name: Variant in config.get(side + "_parts", []):
			if not host._by_name.has(str(part_name)):
				RigLibrary.report_once("creature_motion_spine_part:%s:%s" % [path, part_name], "[CreatureMotion] %s 的 motion.spine.%s_parts 有不存在的零件「%s」" % [path, side, part_name])
				continue
			var part: Dictionary = host._parts[int(host._by_name[str(part_name)])]
			var child: Node2D = part["joint"]
			child.reparent(node, false)
			part["rest_pos"] = (part["rest_pos"] as Vector2) - node.position
			child.position = part["rest_pos"]
	# 腰在臀到胸之間的哪裡（0～1）；0＝沒有腰，兩節直接過渡。
	var waist := clampf((RigLibrary.vec2(config["waist"]).x - hip_at.x) / (chest_at.x - hip_at.x), 0.1, 0.9) if config.has("waist") and chest_at.x > hip_at.x else 0.0
	_spine = {"chest": nodes["chest"], "hip": nodes["hip"], "chest_at": chest_at, "hip_at": hip_at, "waist": waist, "mesh": null, "key": Vector4.INF, "lift": INF}
	if sprite != null and sprite.texture != null:
		_spine["mesh"] = _build_body_mesh(body, sprite, chest_at, hip_at, int(config.get("cols", 12)), int(config.get("rows", 6)))
	return true


## 把身體的 Sprite2D 換成同一張圖的網格（Polygon2D）：頂點依 x 在臀與胸之間平滑分配權重。
func _build_body_mesh(body: Dictionary, sprite: Sprite2D, chest_at: Vector2, hip_at: Vector2, cols: int, rows: int) -> Polygon2D:
	var mesh := _mesh_from_sprite(body, sprite, cols, rows)
	var rest := mesh.polygon
	var weights := PackedFloat32Array()
	var waist := float(_spine["waist"])
	for p in rest:
		weights.append(smoothstep(hip_at.x + 4.0, chest_at.x - 4.0, p.x) if waist <= 0.0 else clampf((p.x - hip_at.x) / (chest_at.x - hip_at.x), 0.0, 1.0))
	_spine["rest"] = rest
	_spine["weights"] = weights
	return mesh


## 零件的 Sprite2D 換成同一張圖的格狀網格（Polygon2D，頂點在零件關節座標），材質、顏色、圖層照舊。
static func _mesh_from_sprite(part: Dictionary, sprite: Sprite2D, cols: int, rows: int) -> Polygon2D:
	var size := sprite.texture.get_size()
	var mesh := Polygon2D.new()
	mesh.name = sprite.name
	mesh.texture = sprite.texture
	mesh.material = sprite.material
	mesh.self_modulate = sprite.self_modulate
	mesh.z_index = sprite.z_index
	var uvs := PackedVector2Array()
	var rest := PackedVector2Array()
	cols = clampi(cols, 2, 32)
	rows = clampi(rows, 1, 16)
	for j in rows + 1:
		for i in cols + 1:
			var uv := Vector2(size.x * i / cols, size.y * j / rows)
			uvs.append(uv)
			rest.append((uv + sprite.offset) * sprite.scale)
	var polygons: Array = []
	for j in rows:
		for i in cols:
			var a := j * (cols + 1) + i
			polygons.append(PackedInt32Array([a, a + 1, a + cols + 2]))
			polygons.append(PackedInt32Array([a, a + cols + 2, a + cols + 1]))
	mesh.uv = uvs
	mesh.polygon = rest
	mesh.polygons = polygons
	var joint: Node2D = part["joint"]
	joint.add_child(mesh)
	joint.move_child(mesh, sprite.get_index())
	sprite.get_parent().remove_child(sprite)
	sprite.queue_free()
	part["sprite"] = mesh
	return mesh


## bends：零件的圖換成網格，沿關節到 tip 的方向，from（0～1）之後的部分繞彎點轉彈簧的角度（彎點附近平滑過渡）。
func _build_bend(spring: Dictionary, config: Dictionary, path: String) -> bool:
	var part: Dictionary = host._parts[int(spring["part"])]
	var sprite := part["sprite"] as Sprite2D
	var tip := RigLibrary.vec2(config.get("tip"), Vector2.ZERO)
	if sprite == null or sprite.texture == null or tip.length_squared() < 1.0:
		RigLibrary.report_once("creature_motion_bend:%s:%s" % [path, part["name"]], "[CreatureMotion] %s 的 motion.bends「%s」沒有貼圖或 tip 太短，這節不彎" % [path, part["name"]])
		return false
	var mesh := _mesh_from_sprite(part, sprite, 4, 8)
	var from := clampf(float(config.get("from", 0.4)), 0.05, 0.95)
	var weights := PackedFloat32Array()
	for p in mesh.polygon:
		weights.append(smoothstep(from - 0.12, from + 0.12, p.dot(tip) / tip.length_squared()))
	spring["mesh"] = mesh
	spring["rest"] = mesh.polygon
	spring["weights"] = weights
	spring["pivot"] = tip * from
	spring["drawn"] = 0.0
	return true


func _apply_spine(gait_bob: Vector2, flex: float, arch: float) -> void:
	if _spine.is_empty():
		return
	var chest: Node2D = _spine["chest"]
	var hip: Node2D = _spine["hip"]
	var c: Dictionary = virtual["chest"]
	var h: Dictionary = virtual["hip"]
	chest.position = (_spine["chest_at"] as Vector2) + Vector2(float(c["x"]), float(c["y"]) + gait_bob.x)
	chest.rotation = float(c["rot"]) + flex * 0.5
	hip.position = (_spine["hip_at"] as Vector2) + Vector2(float(h["x"]), float(h["y"]) + gait_bob.y)
	hip.rotation = float(h["rot"]) - flex * 0.5
	var lift := arch - float(virtual["waist"]["y"])
	if lift > 0.0 and float(_spine["waist"]) > 0.0:
		# 背拱起來時胸和臀靠近：弧長不變，身體就不會被拉長（弧長約等於弦長加 8h²／3c）。
		var closer := 4.0 * lift * lift / (3.0 * maxf(4.0, (_spine["chest_at"] as Vector2).x - (_spine["hip_at"] as Vector2).x))
		chest.position.x -= closer
		hip.position.x += closer
	var mesh := _spine["mesh"] as Polygon2D
	if mesh == null:
		return
	var key := Vector4(chest.rotation, hip.rotation, chest.position.y - hip.position.y, chest.position.x - hip.position.x)
	if key.is_equal_approx(_spine["key"]) and is_equal_approx(lift, float(_spine["lift"])):
		return  # 脊椎（胸與臀的相對位置）沒變就不重算網格
	_spine["key"] = key
	_spine["lift"] = lift
	var rest: PackedVector2Array = _spine["rest"]
	var weights: PackedFloat32Array = _spine["weights"]
	var chest_t := Transform2D(chest.rotation, chest.position)
	var hip_t := Transform2D(hip.rotation, hip.position)
	var chest_at: Vector2 = _spine["chest_at"]
	var hip_at: Vector2 = _spine["hip_at"]
	var out := PackedVector2Array()
	out.resize(rest.size())
	var waist := float(_spine["waist"])
	if waist > 0.0:
		_bend_three(out, rest, weights, chest_t, hip_t, waist, lift)
		mesh.polygon = out
		return
	for i in rest.size():
		var v := rest[i]
		out[i] = (hip_t * (v - hip_at)).lerp(chest_t * (v - chest_at), weights[i])
	mesh.polygon = out


## 胸、腰、臀三節：每一欄頂點沿一條平滑的背走。兩端照胸與臀的位置和角度，中間照腰的高低，欄位永遠垂直於背，不會折出角。
func _bend_three(out: PackedVector2Array, rest: PackedVector2Array, weights: PackedFloat32Array, chest_t: Transform2D, hip_t: Transform2D, waist: float, lift: float) -> void:
	var chest_at: Vector2 = _spine["chest_at"]
	var hip_at: Vector2 = _spine["hip_at"]
	var line := chest_t.origin - hip_t.origin
	var length := (chest_at - hip_at).length()
	# 三次曲線的兩端切線：身體原本的方向轉過胸、臀的角度。
	var from := hip_t.x * length
	var to := chest_t.x * length
	var turned := angle_difference((chest_at - hip_at).angle(), 0.0)
	from = from.rotated(-turned)
	to = to.rotated(-turned)
	for i in rest.size():
		var t := weights[i]
		var v := rest[i]
		if t <= 0.0:
			out[i] = hip_t * (v - hip_at)
			continue
		if t >= 1.0:
			out[i] = chest_t * (v - chest_at)
			continue
		var t2 := t * t
		var t3 := t2 * t
		var spot := hip_t.origin + line * (3.0 * t2 - 2.0 * t3) + from * (t3 - 2.0 * t2 + t) + to * (t3 - t2)
		var way := line * (6.0 * t - 6.0 * t2) + from * (3.0 * t2 - 4.0 * t + 1.0) + to * (3.0 * t2 - 2.0 * t)
		# 腰的拱：在腰那裡最高，到胸和臀都回到 0，斜率也是 0。
		var side := t / waist if t < waist else (1.0 - t) / (1.0 - waist)
		var hump := side * side * (3.0 - 2.0 * side)
		var slope := 6.0 * side * (1.0 - side) * (1.0 / waist if t < waist else -1.0 / (1.0 - waist))
		spot.y -= lift * hump
		way.y -= lift * slope
		var along := hip_at.lerp(chest_at, t)
		out[i] = spot + way.normalized().rotated(turned).orthogonal() * -(v.y - along.y)


# ---------------------------------------------------------------------------
# 腿：IK 與步態
# ---------------------------------------------------------------------------

func _build_leg(config: Dictionary, path: String) -> Dictionary:
	var names := PackedStringArray()
	for key: String in ["upper", "lower", "mid", "foot"]:
		var value := str(config.get(key, ""))
		if key != "mid" and not host._by_name.has(value):
			RigLibrary.report_once("creature_motion_leg:%s:%s" % [path, value], "[CreatureMotion] %s 的 motion.legs 有不存在的零件「%s」（%s）" % [path, value, key])
			return {}
		names.append(value if host._by_name.has(value) else "")
	var leg := {"upper": int(host._by_name[names[0]]), "lower": int(host._by_name[names[1]]), "mid": int(host._by_name[names[2]]) if names[2] != "" else -1,
			"foot": int(host._by_name[names[3]]), "phases": config.get("phases", {}), "home": Vector2.ZERO, "bend": 1.0, "fold": float(config.get("fold", 0.0)), "toe": 0.0,
			"group": "rear" if names[0].contains("rear") or (names[2] != "" and not names[0].contains("front")) else "front"}
	# 站姿時腳掌關節在生物座標的位置（所有通道為 0），與膝／肘在哪一側（決定 IK 往哪邊彎）。
	var root_t := _to_host(_joint(leg["upper"]).get_parent())
	var upper := _rest_t(leg["upper"])
	var lower := _rest_t(leg["lower"])
	var foot_t := lower * (_rest_t(leg["mid"]) if leg["mid"] >= 0 else Transform2D.IDENTITY) * _rest_t(leg["foot"])
	var shoulder := (root_t * upper).origin
	var knee := (root_t * upper * lower).origin
	var foot := (root_t * upper * foot_t).origin
	leg["home"] = foot
	# 膝／肘往哪一側彎：兩個解都算，取跟原圖站姿的膝蓋位置比較近的那個。
	var a_vec := (_rest_t(leg["lower"])).origin
	var b_vec := ((_rest_t(leg["mid"]) if leg["mid"] >= 0 else Transform2D.IDENTITY) * _rest_t(leg["foot"])).origin
	var best := INF
	for bend: float in [1.0, -1.0]:
		var solved := _solve_knee(shoulder, foot, a_vec, b_vec, bend)
		if solved.distance_to(knee) < best:
			best = solved.distance_to(knee)
			leg["bend"] = bend
	return leg


## 兩骨 IK 的膝蓋位置（root 到 target，上段 a_vec、下段 b_vec，bend 選邊）。
static func _solve_knee(root: Vector2, target: Vector2, a_vec: Vector2, b_vec: Vector2, bend: float) -> Vector2:
	var a := a_vec.length()
	var b := b_vec.length()
	var d := target - root
	var dist := clampf(d.length(), absf(a - b) * 1.02 + 0.01, (a + b) * 0.999)
	var cos_a := clampf((a * a + dist * dist - b * b) / (2.0 * a * dist), -1.0, 1.0)
	return root + Vector2.from_angle(d.angle() + bend * acos(cos_a)) * a


func _joint(index: int) -> Node2D:
	return host._parts[index]["joint"]


func _rest_t(index: int) -> Transform2D:
	if index < 0:
		return Transform2D.IDENTITY
	var part: Dictionary = host._parts[index]
	return Transform2D(float(part["rest_rot"]), part["rest_pos"])


## 某個節點到生物（host）座標的變換。
func _to_host(node: Node) -> Transform2D:
	var t := Transform2D.IDENTITY
	var n := node
	while n != null and n != host:
		if n is Node2D:
			t = (n as Node2D).transform * t
		n = n.get_parent()
	return t


## 每影格：PartCreature 算完通道之後呼叫。forward＝面向前方的速度（像素／秒，往後退是負的）；
## since 是進這個狀態幾秒；state_def 是目前狀態的定義（plant：腳要不要踩地 0～1，沒寫是 1；stance：{front: [dx, dy], rear: [dx, dy]} 腳的站位）。
func apply(delta: float, forward: float, state_def: Dictionary, since := INF) -> void:
	var wanted: Variant = state_def.get("plant", 1.0)
	var after: Dictionary = state_def.get("plant_after", {})
	for group: String in ["front", "rear"]:
		if since >= float(after.get(group, 0.0)):
			var on := clampf(float((wanted as Dictionary).get(group, 1.0) if wanted is Dictionary else wanted), 0.0, 1.0)
			_plant_ramps[group] = move_toward(float(_plant_ramps[group]), on, float(state_def.get("plant_rate", PLANT_RATE)) * delta)
			_plants[group] = smoothstep(0.0, 1.0, float(_plant_ramps[group]))
	var was_in_air := _plant <= 0.0
	_plant = (float(_plants["front"]) + float(_plants["rear"])) * 0.5
	var stance: Variant = state_def.get("stance", {})
	var k := 1.0 - exp(-PLANT_BLEND * delta)
	for group: String in ["front", "rear"]:
		var want := RigLibrary.vec2((stance as Dictionary).get(group), Vector2.ZERO) if stance is Dictionary else Vector2.ZERO
		_stance[group] = (_stance[group] as Vector2).lerp(want, k)
	var speed := absf(forward)
	if since <= delta * 1.5:
		_braced = 0.0 if state_def.has("brace") and was_in_air else -1.0
	if state_def.has("brace") and _braced >= 0.0:  # 前腳撐在落地的那一點，身體往前滑過去；不邁步
		_braced += absf(forward) * delta
		_stance["front"] = Vector2(float(state_def["brace"]) - _braced, 0.0)
		speed = 0.0
		_move = 0.0
	_move = lerpf(_move, smoothstep(0.0, SETTLE_SPEED, speed), 1.0 - exp(-GAIT_BLEND * delta))
	_blend_gaits(speed, delta)
	var stride := 0.0
	var bob := 0.0
	var flex := 0.0
	var crouch := 0.0
	var moving := _move * _plant
	for g in _gaits.size():
		stride += _gait_weights[g] * float(_gaits[g]["stride"])
		bob += _gait_weights[g] * float(_gaits[g]["bob"])
		crouch += _gait_weights[g] * float(_gaits[g]["crouch"])
	if was_in_air and _plant > 0.0 and not _gaits.is_empty() and float(_gaits[-1]["land"]) >= 0.0:
		_phase = float(_gaits[-1]["land"])  # 從空中落地：從前腳剛踩下的那一刻接著跑
	if stride > 0.0:
		_phase = fposmod(_phase + forward * delta / stride, 1.0)
	var arch := 0.0
	var hop := 0.0
	for g in _gaits.size():
		var gait: Dictionary = _gaits[g]
		var bent := sin(TAU_F * (_phase - float(gait["flex_at"])))
		flex += _gait_weights[g] * float(gait["flex"]) * bent
		arch += _gait_weights[g] * float(gait["arch"]) * (bent if bent > 0.0 else bent * 0.35)  # 拱得起來，往下塌不了多少
		hop -= _gait_weights[g] * float(gait["hop"]) * cos(TAU_F * (_phase - float(gait["hop_at"])))
	# 肩與臀各自起伏（每圈兩次、相差四分之一圈）；奔跑時脊椎在後腳蹬地時伸展、前腳落地後收縮。
	# 走得越快身體壓得越低（腿多彎一點，步子才跨得開）：crouch 加在胸與臀。
	var wave := Vector2(bob * sin(TAU_F * 2.0 * _phase), bob * sin(TAU_F * 2.0 * (_phase + 0.25))) * moving
	var gait_bob := wave + Vector2.ONE * (crouch + hop) * moving
	_apply_spine(gait_bob, flex * moving, arch * moving)
	if not _steady.is_empty():
		_joint(_steady["part"]).position.y -= wave.x * float(_steady["ratio"])
	if not _lead.is_empty():
		# 頭的寬度相對身體：身體還沒翻、頭已經翻過去時是負的（頭朝新方向）。
		var lead_width := _lead_turn if absf(_lead_turn) > TURN_MIN_WIDTH else TURN_MIN_WIDTH * signf(float(_face))
		_joint(_lead["part"]).scale.x *= lead_width / host.scale.x
	for leg in _legs:
		if float(_plants[leg["group"]]) > 0.001:
			_solve_leg(leg)
	_apply_springs(delta, forward)


func _blend_gaits(speed: float, delta: float) -> void:
	if _gaits.is_empty():
		return
	var pick := _gaits.size() - 1
	for g in _gaits.size():
		if speed < float(_gaits[g]["until"]):
			pick = g
			break
	var k := 1.0 - exp(-GAIT_BLEND * delta)
	for g in _gaits.size():
		_gait_weights[g] = lerpf(_gait_weights[g], 1.0 if g == pick else 0.0, k)


## 這隻腳在步態裡的目標（相對站姿，生物座標，x 正＝前方）。
func _gait_offset(leg: Dictionary) -> Vector2:
	var offset := Vector2.ZERO
	var heaviest := -1.0
	var toe := 0.0
	for g in _gaits.size():
		var w := _gait_weights[g]
		if w <= 0.001:
			continue
		var gait: Dictionary = _gaits[g]
		var duty := float(gait["duty"])
		var reach := duty * float(gait["stride"])
		var q := fposmod(_phase + float((gait["phases"] as Dictionary).get(_leg_key(leg), 0.0)), 1.0)
		var o := Vector2(float((gait["center"] as Dictionary)[leg["group"]]), 0.0)  # 這個步態裡腳的落點中心（站姿往前多少）
		if w > heaviest:
			heaviest = w
			leg["planted"] = q < duty or _move < 0.5
		if q < duty:
			o.x += reach * (0.5 - q / duty)  # 踩地：腳鎖在世界座標（相對身體往後移，速度剛好等於前進速度）
		else:
			var s := (q - duty) / (1.0 - duty)
			o.x += reach * (-0.5 + s)
			o.y = -float(gait["lift"]) * sin(PI * s)
			toe += float(gait["toe"]) * sin(PI * s) * w
		offset += o * w
	leg["toe"] = toe * _move
	return offset * _move


func _leg_key(leg: Dictionary) -> String:
	return str(host._parts[int(leg["foot"])]["name"])


## 兩骨 IK：把腳掌關節放到目標，膝／肘照站姿那一側彎；腳掌轉回水平。結果依 plant 和通道算出的角度混合。
func _solve_leg(leg: Dictionary) -> void:
	var upper := _joint(leg["upper"])
	var lower := _joint(leg["lower"])
	var foot := _joint(leg["foot"])
	var mid := _joint(leg["mid"]) if int(leg["mid"]) >= 0 else null
	var parent := upper.get_parent() as Node2D
	var parent_to_host := _to_host(parent)
	var to_parent := parent_to_host.affine_inverse()
	var target_host := (leg["home"] as Vector2) + _gait_offset(leg) + (_stance[leg["group"]] as Vector2)
	var w := float(_plants[leg["group"]])
	if w < 1.0:  # 正在落地：姿勢把腳伸到地面以下時，腳停在地面，不穿下去
		var drawn := _to_host(foot).origin
		if drawn.y > (leg["home"] as Vector2).y:
			target_host = Vector2(lerpf(drawn.x, target_host.x, w), (leg["home"] as Vector2).y)
			w = 1.0
	var target := to_parent * target_host
	var root := upper.position
	var a_vec := lower.position
	if mid != null and float(leg["fold"]) != 0.0:
		# 腿收得越短，中節折得越多；先折再解，腳還是準準落在目標上。
		var reach := a_vec.length() + (mid.position + foot.position.rotated(mid.rotation)).length()
		mid.rotation += float(leg["fold"]) * clampf(1.0 - (target - root).length() / reach, 0.0, 0.6) * float(_plants[leg["group"]])
	var b_vec := (mid.transform * foot.position) if mid != null else foot.position
	var a := a_vec.length()
	var b := b_vec.length()
	var d := target - root
	var dist := clampf(d.length(), absf(a - b) * 1.02 + 0.01, (a + b) * 0.999)
	if not is_equal_approx(dist, d.length()):
		_clamps += 1
	var cos_a := clampf((a * a + dist * dist - b * b) / (2.0 * a * dist), -1.0, 1.0)
	var upper_angle := d.angle() + float(leg["bend"]) * acos(cos_a)
	var upper_rot := upper_angle - a_vec.angle()
	var knee := root + a_vec.rotated(upper_rot)
	var lower_rot := (target - knee).angle() - upper_rot - b_vec.angle()
	upper.rotation = lerp_angle(upper.rotation, upper_rot, w)
	lower.rotation = lerp_angle(lower.rotation, lower_rot, w)
	# 腳掌放平：抵銷上面各節的轉動（父節點本身的傾斜也一起抵銷），保留通道給的翻腳。
	var chain := upper.rotation + lower.rotation + (mid.rotation if mid != null else 0.0)
	var parent_tilt := parent_to_host.get_rotation()
	var flat := float(host._parts[int(leg["foot"])]["rest_rot"]) - chain - parent_tilt + float(leg["toe"])
	foot.rotation = lerp_angle(foot.rotation, flat, w)


# ---------------------------------------------------------------------------
# 次要動態與轉身
# ---------------------------------------------------------------------------

## 尾巴、砲塔：角度彈簧，目標是軀幹加速度的反方向（加速時往後甩），停下後自己衰減。
func _apply_springs(delta: float, forward: float) -> void:
	var accel := 0.0 if _skip_accel else (forward - _prev_speed) / maxf(delta, 0.0001)
	_skip_accel = false
	_prev_speed = forward
	for spring in _springs:
		var w := TAU_F * float(spring["freq"])
		var target := clampf(-accel * float(spring["gain"]), -float(spring["limit"]), float(spring["limit"]))
		var vel := float(spring["vel"]) + (w * w * (target - float(spring["angle"])) - 2.0 * float(spring["damp"]) * w * float(spring["vel"])) * delta
		var angle := float(spring["angle"]) + vel * delta
		spring["vel"] = vel
		spring["angle"] = angle
		if spring.has("mesh"):
			_bend_mesh(spring, angle)
		else:
			_joint(spring["part"]).rotation += angle


## 彎點之後的頂點繞彎點轉 angle（依權重）；角度沒變（差不到 0.002 弧度）就不重算。
static func _bend_mesh(spring: Dictionary, angle: float) -> void:
	if absf(angle - float(spring["drawn"])) < 0.002:
		return
	spring["drawn"] = angle
	var rest: PackedVector2Array = spring["rest"]
	var weights: PackedFloat32Array = spring["weights"]
	var pivot: Vector2 = spring["pivot"]
	var out := PackedVector2Array()
	out.resize(rest.size())
	for i in rest.size():
		out[i] = pivot + (rest[i] - pivot).rotated(angle * weights[i])
	(spring["mesh"] as Polygon2D).polygon = out


## 受擊：每個彈簧多一個角速度（往受力方向），之後由彈簧自己晃回來。
func impulse(dir: float, strength := 1.0) -> void:
	for spring in _springs:
		spring["vel"] = float(spring["vel"]) + dir * strength * float(spring.get("kick", 0.0))


func is_turning() -> bool:
	return not is_equal_approx(_turn, float(_face)) or not is_equal_approx(_lead_turn, float(_face))


## 轉身：scale.x 在 turn_time 內從一邊經過窄化翻到另一邊（turn_time 0＝瞬間翻面）。
func turn_scale(face: int, delta: float) -> float:
	if face != _face:
		# 翻面：面向座標的速度變號，彈簧與加速度從頭算，不然尾巴會被「瞬間反向加速」甩一大下。
		if _face != 0:
			for spring in _springs:
				spring["angle"] = 0.0
				spring["vel"] = 0.0
		_skip_accel = true
		_face = face
	if _turn_time <= 0.0:
		_turn = float(face)
		_lead_turn = _turn
		return _turn
	_lead_turn = move_toward(_lead_turn, float(face), 2.0 * float(_lead.get("speed", 1.0)) * delta / _turn_time)
	_turn = move_toward(_turn, float(face), 2.0 * delta / _turn_time)
	return _turn if absf(_turn) > TURN_MIN_WIDTH else TURN_MIN_WIDTH * signf(float(face))


## 彈簧目前的角度（測試用：停下後要衰減）。
func spring_angles() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for spring in _springs:
		out.append(float(spring["angle"]))
	return out


## 這隻腳現在是不是踩地期（以權重最大的步態為準；停下來時都算踩地）。
func is_planted(foot_name: String) -> bool:
	for leg in _legs:
		if _leg_key(leg) == foot_name:
			return bool(leg.get("planted", true))
	return true


func clamp_frames() -> int:
	return _clamps


func plant_weight() -> float:
	return _plant


func gait_weights() -> PackedFloat32Array:
	return _gait_weights
