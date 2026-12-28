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
const SWING_MOST := Vector2(-1.3, 0.5)  ## 整束最多往前、往後甩多少（弧度）
const DEFAULTS := {
	"bones": [],  ## 頭髮的骨頭，由根往尾兩根
	"parts": [],  ## 照這條曲線彎的零件
	"length": 16.0,  ## 整束多長（骨架像素）
	"joints": 8,  ## 幾節
	"split": 4,  ## 第幾節以後分成三綹
	"root_hz": 4.5, "tip_hz": 2.2,  ## 根部、髮尾每秒擺幾下（越小越軟）
	"damping": 0.9,  ## 1＝不會盪過頭
	"inertia": 0.02,  ## 身體加速時往後甩多少
	"wind": 0.11, "wind_rate": 1.7,  ## 微風：髮尾的幅度（弧度）與快慢
	"forward": 0.4, "back": 1.0,  ## 髮尾最多比骨頭要它去的方向往前、往後多少（弧度）
	"bend": 0.34,  ## 相鄰兩節最多折多少（弧度）
	"swing": 0.064, "swing_hz": 1.1, "swing_damping": 0.4,  ## 整束像鐘擺：煞車時往前甩多少、每秒擺幾下、多快停住
	"wave": 0.62, "wave_hz": 3.2, "wave_delay": 0.22,  ## 跑起來時從髮根傳到髮尾的波：幅度（弧度）、每秒幾個、髮尾比髮根晚幾秒
	"turn": 5.0,  ## 轉身時整束往後甩出去的速度（弧度／秒）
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
var _swing := Vector2.ZERO  ## 整束現在甩到哪裡、多快（弧度、弧度／秒）
var _wave := 0.0  ## 波現在多大（弧度）、走到哪裡（弧度）
var _wave_at := 0.0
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
	_swing.y += float(_tune["turn"])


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
			_wave = 0.0
			_swing = Vector2.ZERO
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
		# 波跟著速度慢慢長出來；停下後慢一點才消掉，頭髮不會一格變直
		var swell := 0.0 if calm else float(_tune["wave"]) * smoothstep(0.15, 0.75, rush)
		_wave += (swell - _wave) * (1.0 - exp(-(6.0 if swell > _wave else 6.0) * delta))
		_wave_at = fposmod(_wave_at + delta * TAU * float(_tune["wave_hz"]), TAU * 100.0)
		var steps := ceili(delta / MAX_STEP)
		var dt := delta / steps
		for n in steps:
			_sway(dt, pull)
			_advance(dt, pull, wind)
	_shape(angle)


## 整束像鐘擺一樣甩：煞車往前、起跑往後，再盪回來。
func _sway(dt: float, pull: Vector2) -> void:
	var rate := TAU * float(_tune["swing_hz"])
	var push := pull.x / maxf(0.001, float(_tune["inertia"])) * float(_tune["swing"])
	_swing.y += (push - _swing.x * rate * rate - _swing.y * 2.0 * rate * float(_tune["swing_damping"])) * dt
	_swing.x += _swing.y * dt
	if _swing.x < SWING_MOST.x or _swing.x > SWING_MOST.y:
		_swing = Vector2(clampf(_swing.x, SWING_MOST.x, SWING_MOST.y), _swing.y * 0.3)


func _advance(dt: float, pull: Vector2, wind: float) -> void:
	var forward: float = _tune["forward"]
	var back: float = _tune["back"]
	for i in _count:
		var up := _parent[i]
		var along := _along[i]
		var goal := _goal[i] + _swing.x * sqrt(along)
		var target := goal + (sin(_time + _phase[i]) + 0.6 * sin(_time * 0.43 + _phase[i] * 0.7)) * wind * along
		if up >= 0:
			target += _angle[up] - _goal[up] - _swing.x * sqrt(_along[up])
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
	var late := TAU * float(_tune["wave_hz"]) * float(_tune["wave_delay"])
	for i in _count:
		var up := _parent[i]
		var from := _shown[up] if up >= 0 else root_angle
		var along := _along[i]
		var turn_by := _angle[i] + _wave * smoothstep(0.0, 0.45, along) * sin(_wave_at - late * along + _phase[i] * 0.12) - from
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


## 轉身：髮根先轉過去，越靠近髮尾越晚到，途中整束是彎的。width.call(0＝根～1＝尾)＝那一段轉到哪裡（-1＝還在原本那一側、1＝到了）。
## flat 是根骨轉完的樣子，shown 是這一格畫出來的樣子。粗細和長度都不變：轉到正對鏡頭的那一段垂下去，不是縮短。
func show_turned(flat: Transform2D, shown: Transform2D, width: Callable) -> void:
	var back := shown.affine_inverse()
	var hand := signf(flat.determinant() * shown.determinant())
	var center := _center.duplicate()
	var side := _side.duplicate()
	for lock in LOCKS:
		var at := Vector2.ZERO
		for row in _rows:
			var share: float = width.call(float(row) / (_rows - 1))
			var i := lock * _rows + row
			if row > 0:
				var piece_of := flat.basis_xform(_center[i] - _center[i - 1])
				at += _swung(piece_of, share)
			center[i] = back.basis_xform(at)
			var down := flat.basis_xform(side[i].orthogonal() * -1.0)
			side[i] = back.basis_xform(_swung(down, share).orthogonal() * hand).normalized()
	for piece in pieces:
		piece.follow(center, side, _rows)


## 一小段頭髮往旁邊只剩 share，少掉的長度往下垂。
static func _swung(along: Vector2, share: float) -> Vector2:
	var x := along.x * share
	return Vector2(x, sqrt(maxf(0.0, along.length_squared() - x * x)) * (1.0 if along.y >= 0.0 else lerpf(1.0, -1.0, absf(share))))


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
