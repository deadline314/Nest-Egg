class_name HairStrand
extends RefCounted
## 一束會自己跟上的頭髮（馬尾）。頭髮的骨頭只決定「想垂在哪裡」，髮束分成幾節去追：每一節跟著上一節走，
## 根部硬、髮尾軟，所以跑、跳、轉身、停下時一節比一節晚到，停下後還會盪一下。髮尾分成三綹，各自的快慢差一點點。
## 整束共用一條平滑的曲線，每張圖都照這條曲線彎，圖和圖之間不會折出角。設定寫在骨架的 "strand"（見 DEFAULTS）。

const LOCKS := 3
const LOCK_PACE: Array[float] = [0.82, 1.0, 1.2]  ## 三綹各自的快慢
const LOCK_PHASE: Array[float] = [-1.0, 0.0, 0.9]
const ACROSS := 5
const MAX_STEP := 1.0 / 70.0
const SPEED_SMOOTH := 22.0  ## 根部的速度先抹平再算加速度，走路的小顛簸才不會變成抖
const MAX_SPEED := 420.0
const MAX_PULL := 2600.0
const DEFAULTS := {
	"bones": [],  ## 頭髮的骨頭，由根往尾兩根
	"parts": [],  ## 照這條曲線彎的零件
	"length": 16.0,  ## 整束多長（骨架像素）
	"joints": 8,  ## 幾節
	"split": 4,  ## 第幾節以後分成三綹
	"root_hz": 4.5, "tip_hz": 1.25,  ## 根部、髮尾每秒擺幾下（越小越軟）
	"damping": 0.3,  ## 1＝不會盪過頭
	"inertia": 0.03,  ## 身體加速時往後甩多少
	"wind": 0.11, "wind_rate": 1.7,  ## 微風：髮尾的幅度（弧度）與快慢
	"forward": 0.3, "back": 1.0,  ## 髮尾最多比骨頭要它去的方向往前、往後多少（弧度）
	"bend": 0.34,  ## 相鄰兩節最多折多少（弧度）
	"turn": 5.0,  ## 轉身時髮尾甩出去的速度（弧度／秒）
}

var pieces: Array[Piece] = []

var _tune: Dictionary
var _root: Bone2D
var _next: Bone2D
var _count := 0
var _parent := PackedInt32Array()
var _along := PackedFloat32Array()  ## 每一節在整束的哪裡（0＝根、1＝尾）
var _share := PackedFloat32Array()  ## 每一節聽第二根骨頭多少
var _stiffness := PackedFloat32Array()
var _drag := PackedFloat32Array()
var _phase := PackedFloat32Array()
var _angle := PackedFloat32Array()  ## 每一節現在的方向（骨架座標，0＝朝下，正＝往身後）
var _speed := PackedFloat32Array()
var _goal := PackedFloat32Array()
var _shown := PackedFloat32Array()
var _rows := 0
var _center := PackedVector2Array()  ## 三綹各自每一像素的中線（根骨座標）
var _side := PackedVector2Array()  ## 同一點橫向的單位向量
var _smooth := Vector2.ZERO
var _last_root := Vector2.INF
var _time := 0.0
var _fresh := true


## 設定壞掉就回傳 null 並指出位置，頭髮照舊跟著骨頭整片轉。
static func create(config: Variant, bones: Dictionary, where: String) -> HairStrand:
	if config == null:
		return null
	if not config is Dictionary:
		push_warning("[HairStrand] %s 的 strand 要是字典" % where)
		return null
	var tune := DEFAULTS.duplicate()
	for key: Variant in config:
		var known: Variant = DEFAULTS.get(key)
		if known == null:
			push_warning("[HairStrand] %s 的 strand.%s 不是已知欄位" % [where, key])
		elif known is Array:
			tune[key] = config[key]
		elif not (config[key] is float or config[key] is int) or not is_finite(float(config[key])) or float(config[key]) < 0.0:
			push_warning("[HairStrand] %s 的 strand.%s 要是 0 以上的數字，改用 %s" % [where, key, known])
		else:
			tune[key] = float(config[key])
	var names: Variant = tune["bones"]
	if not names is Array or (names as Array).size() != 2 or not bones.has(StringName(str(names[0]))) or not bones.has(StringName(str(names[1]))) \
			or not tune["parts"] is Array or float(tune["length"]) < 4.0 or int(tune["split"]) < 1 or int(tune["joints"]) <= int(tune["split"]) or float(tune["root_hz"]) <= 0.0 or float(tune["tip_hz"]) <= 0.0:
		push_warning("[HairStrand] %s 的 strand 要有兩根存在的骨頭、length 4 以上、joints 比 split 多" % where)
		return null
	return HairStrand.new(tune, bones[StringName(str(names[0]))], bones[StringName(str(names[1]))])


func _init(tune: Dictionary, root: Bone2D, next: Bone2D) -> void:
	_tune = tune
	_root = root
	_next = next
	var joints := int(tune["joints"])
	var split := int(tune["split"])
	var knee := next.position.length() / float(tune["length"])  # 第二根骨頭在整束的哪裡
	for lock in LOCKS:
		for joint in range(0 if lock == 0 else split, joints):
			var along := (joint + 0.5) / joints
			var own := smoothstep(float(split) / joints, 1.0, along)
			var hz := lerpf(tune["root_hz"], tune["tip_hz"], pow(along, 0.6)) * lerpf(1.0, LOCK_PACE[lock], own)
			_parent.append(split - 1 if joint == split else _parent.size() - 1)
			_along.append(along)
			_share.append(smoothstep(knee * 0.4, minf(1.0, knee * 1.6), along))
			_stiffness.append(pow(TAU * hz, 2.0))
			_drag.append(2.0 * TAU * hz * float(tune["damping"]))
			_phase.append(-along * 3.4 + own * LOCK_PHASE[lock])
	_count = _parent.size()
	_angle.resize(_count)
	_speed.resize(_count)
	_goal.resize(_count)
	_shown.resize(_count)
	_rows = ceili(tune["length"]) + 1
	_center.resize(_rows * LOCKS)
	_side.resize(_rows * LOCKS)


func takes(part_name: String) -> bool:
	return part_name in _tune["parts"]


## 做出照這條曲線彎的一張圖；rest＝這張圖靜止時在根骨座標裡的位置（貼圖像素扣掉支點 → 骨架像素）。
func add_piece(texture: Texture2D, size: Vector2, pivot: Vector2, rest: Transform2D) -> Piece:
	var piece := Piece.new()
	piece.scale = rest.get_scale()
	piece.setup_strand(texture, size, pivot, rest, self)
	pieces.append(piece)
	return piece


## 掛在哪根骨頭底下。
func host() -> Bone2D:
	return _root


## 直接回到骨頭要它去的樣子，不留餘勢（重生、換位置）。
func settle() -> void:
	_fresh = true


## 轉身：頭先轉過去，髮尾晚一步才跟上。
func turn() -> void:
	_fresh = false
	for i in _count:
		_speed[i] += float(_tune["turn"]) * _along[i]


## velocity：身體的速度，x 正＝面向的方向。calm：不吹風（躺著）。
func step(delta: float, velocity: Vector2, calm := false) -> void:
	var angle := 0.0
	var root := Vector2.ZERO
	var bone: Node = _root
	while bone is Bone2D:
		angle += (bone as Bone2D).rotation
		root = (bone as Bone2D).transform * root
		bone = bone.get_parent()
	for i in _count:
		_goal[i] = angle + _next.rotation * _share[i]
	if _fresh or delta <= 0.0:
		if _fresh:
			_fresh = false
			_smooth = velocity
			for i in _count:
				_angle[i] = _goal[i]
				_speed[i] = 0.0
		_last_root = root
	else:
		var moving := (velocity + (root - _last_root) / delta).limit_length(MAX_SPEED)
		_last_root = root
		var pull := ((moving - _smooth) * SPEED_SMOOTH).limit_length(MAX_PULL) * float(_tune["inertia"])
		_smooth += (moving - _smooth) * (1.0 - exp(-SPEED_SMOOTH * delta))
		var rush := minf(absf(_smooth.x) / 200.0, 1.5)
		_time += delta * float(_tune["wind_rate"]) * (1.0 + rush * 3.0)
		var wind := 0.0 if calm else float(_tune["wind"]) * (1.0 + rush * 0.6)
		var steps := ceili(delta / MAX_STEP)
		var dt := delta / steps
		for n in steps:
			_advance(dt, pull, wind)
	_shape(angle)


func _advance(dt: float, pull: Vector2, wind: float) -> void:
	var forward: float = _tune["forward"]
	var back: float = _tune["back"]
	for i in _count:
		var up := _parent[i]
		var along := _along[i]
		var goal := _goal[i]
		var target := goal + (sin(_time + _phase[i]) + 0.6 * sin(_time * 0.43 + _phase[i] * 0.7)) * wind * along
		if up >= 0:
			target += _angle[up] - _goal[up]
		var now := _angle[i]
		var speed := _speed[i]
		speed += ((target - now) * _stiffness[i] - speed * _drag[i] + (pull.x * cos(now) + pull.y * sin(now)) * along) * dt
		now += speed * dt
		var low := goal - forward * along
		var high := goal + back * along
		if now < low or now > high:  # 往前最多到這裡，才不會甩過臉
			now = clampf(now, low, high)
			speed *= 0.5
		_angle[i] = now
		_speed[i] = speed


## 三綹的中線：每一節的方向在節和節之間慢慢轉過去，不會折出角。
func _shape(root_angle: float) -> void:
	var bend: float = _tune["bend"]
	for i in _count:
		var up := _parent[i]
		var from := _shown[up] if up >= 0 else root_angle
		var turn_by := _angle[i] - from
		_shown[i] = from + bend * tanh(turn_by / bend)
	var joints := int(_tune["joints"])
	var split := int(_tune["split"])
	var per_row := joints / float(_rows - 1)
	for lock in LOCKS:
		var first := lock * _rows
		var skip := lock * (joints - split)  # 分出來的那幾節在陣列裡往後多少
		var at := Vector2.ZERO
		for row in _rows:
			var here := clampf(row * per_row - 0.5, 0.0, joints - 1.0)
			var joint := int(here)
			var after := mini(joint + 1, joints - 1)
			var a := _shown[joint + (skip if joint >= split else 0)]
			var b := _shown[after + (skip if after >= split else 0)]
			var side := Vector2.from_angle(lerpf(a, b, here - joint) - root_angle)
			if row > 0:
				var middle := (side + _side[first + row - 1]) * 0.5
				at += Vector2(-middle.y, middle.x)
			_center[first + row] = at
			_side[first + row] = side
	for piece in pieces:
		piece.follow(_center, _side, _rows)


## 一張圖：橫的五欄，直的每一像素一列。
class Piece extends RigPartMesh:
	var _row := PackedInt32Array()
	var _off := PackedVector2Array()  ## 每個頂點離那一列中線多遠（x 橫向、y 沿著頭髮）
	var _reach := 0.0

	func setup_strand(p_texture: Texture2D, size: Vector2, pivot: Vector2, rest: Transform2D, strand: HairStrand) -> void:
		texture = p_texture
		pivot_offset = -pivot
		var top := (rest * -pivot).y
		var bottom := (rest * (size - pivot)).y
		var heights := PackedFloat32Array([top])
		for y in range(ceili(top + 0.3), ceili(bottom - 0.3)):
			heights.append(y)
		heights.append(bottom)
		var back := rest.affine_inverse()
		var uvs := PackedVector2Array()
		for height in heights:
			var row := clampi(roundi(height), 0, strand._rows - 1)
			for column in ACROSS:
				var x := (rest * (Vector2(size.x * column / (ACROSS - 1), 0.0) - pivot)).x
				_row.append(row)
				_off.append(Vector2(x, height - row))
				uvs.append(back * Vector2(x, height) + pivot)
				_rest_local.append(Vector2(x, height) / scale)
				_reach = maxf(_reach, Vector2(x, maxf(height, float(strand._rows))).length())
		for r in heights.size() - 1:
			for c in ACROSS - 1:
				var i := r * ACROSS + c
				_triangles.append_array([i, i + 1, i + ACROSS + 1, i, i + ACROSS + 1, i + ACROSS])
		uv = uvs
		polygon = _rest_local
		_share_triangles()
		_deformed = _rest_local.duplicate()
		draw.connect(_draw_shape)

	func follow(center: PackedVector2Array, side: PackedVector2Array, rows: int) -> void:
		var out := _deformed
		var size := scale
		for i in _row.size():
			var lock := i % ACROSS  # 五欄：三綹各一欄，中間兩欄各跟左右一半
			var a := _row[i] + (lock >> 1) * rows
			var off := _off[i]
			var across := side[a]
			var at := center[a] + across * off.x + Vector2(-across.y, across.x) * off.y
			if lock & 1:
				a += rows
				across = side[a]
				at = (at + center[a] + across * off.x + Vector2(-across.y, across.x) * off.y) * 0.5
			out[i] = at / size
		_deformed = out
		_send_shape()

	func refresh(_root_moves := false) -> void:
		pass

	func follow_bones(_root_moves: bool) -> void:
		pass

	func draw_area() -> Rect2:
		return Rect2(Vector2.ZERO, Vector2.ZERO).grow(_reach / scale.x)
