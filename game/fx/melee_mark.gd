class_name MeleeMark
extends Node2D
## 每把近戰武器打在人身上留下自己的痕跡（NE-679）：cut 燒紅的切口慢慢變暗、dots 兩個小洞、welt 一條彎的鞭痕，掛在打中的那根骨頭上；
## through 碎屑從背後噴出去、dust 錘下去往兩邊擠出來的灰。武器資料的 mark 決定用哪一種，新武器只加資料。
## 切口照揮到那一刻的刀身方向畫，那個方向放不下就換成朝身體裡；長度量身體現在的外形，不會畫到身體外面。臉上不畫。

const KINDS: PackedStringArray = ["cut", "dots", "welt", "through", "dust"]
const LONGEST := {"cut": 10.0, "welt": 12.0}
const SHORTEST := 4.0
## 燒焦的邊有多寬，發紅的芯占幾成。
const HALF_WIDTH := {"cut": 0.55, "dots": 0.6, "welt": 0.42}
const CORE := 0.5
const HOT_TIME := {"cut": 1.5, "dots": 0.45, "welt": 0.5}
const STAY := 5.0  ## 燒黑的痕跡留幾秒，最後一秒淡掉
const MOST := 6  ## 全場最多幾道，超過就收掉最舊的
const BODY_DEPTH := 44.0  ## 找背後的出口時最多往前走幾像素
const OVER_PARTS := 11  ## 身上的零件是 1～10 層
const BURNT := Color(0.07, 0.05, 0.055)
const HOT := Color(1.35, 0.5, 0.16)
const COOL := Color(0.5, 0.05, 0.03)

static var _alive: Array[MeleeMark] = []
static var _glow: CanvasItemMaterial

var _kind := "cut"
var _shapes: Array[PackedVector2Array] = []
var _cores: Array[PackedVector2Array] = []
var _hot := HOT
var _time := 0.0


## at 是碰到身體的點，along 是刀身的方向，travel 是揮過去的方向；surface 是打在什麼材質上（碎屑的顏色）。
static func leave(kind: String, enemy: Enemy, at: Vector2, along: Vector2, travel: Vector2, surface: StringName, color: Color, cloth: Color) -> void:
	var body: Array[PackedVector2Array] = enemy.edges()
	match kind:
		"through":
			var exit := at + travel * reach(body, at, travel, BODY_DEPTH)
			HitFeedback.spill(surface, exit, travel, 5, cloth)
			if HitFeedback.throws_sparks(surface):
				Fx.sparks(exit, color, 2, 300.0, 0.18, travel, 0.5, 120.0)
			return
		"dust":
			for side: float in [-1.0, 1.0]:
				HitFeedback.spill(surface, at, travel.orthogonal() * side - travel * 0.35, 2, cloth)
			return
	if enemy.rig == null or enemy.hurtbox.outline == null:
		return
	var bone := enemy.hurtbox.outline.bone_at(at)
	if not enemy.rig.has_bone(bone):
		return
	if surface == &"flesh" and bone == &"head":
		return
	var mark := MeleeMark.new()
	mark._kind = kind
	if kind == "dots":
		var gap := along.orthogonal() * 1.7
		for middle: Vector2 in [at + along * 1.6 + gap, at + along * 1.6 - gap]:
			mark._add(middle - along * 0.8, middle + along * 0.8, 0.0)
	else:
		var length := 0.0
		for way: Vector2 in [along, -along, (along * signf(along.dot(travel) + 0.001) + travel).normalized(), travel]:
			var room := reach(body, at, way, LONGEST[kind])
			if room > length + 2.0:
				length = room
				along = way
		if length < SHORTEST:
			mark.free()
			return
		mark._add(at, at + along * length, 1.6 if kind == "welt" else 0.35)
	if kind == "welt":
		mark._hot = Color(color.r, color.g, color.b) * 1.1
	var host := enemy.rig.bone(bone)
	mark.z_index = OVER_PARTS
	mark.material = _unlit()
	host.add_child(mark)
	for shapes: Array[PackedVector2Array] in [mark._shapes, mark._cores]:
		for i in shapes.size():
			shapes[i] = host.global_transform.affine_inverse() * shapes[i]
	_alive = _alive.filter(func(old: Variant) -> bool: return is_instance_valid(old))
	_alive.append(mark)
	if _alive.size() > MOST:
		(_alive.pop_front() as MeleeMark).queue_free()


## 一道痕跡：燒焦的邊，和裡面比較短、比較細的芯。
func _add(from: Vector2, to: Vector2, bow: float) -> void:
	var half: float = HALF_WIDTH[_kind]
	_shapes.append(_lens(from, to, half, bow))
	_cores.append(_lens(from.lerp(to, 0.08), from.lerp(to, 0.86), half * CORE, bow * 0.94))


## 燒紅的部分自己發光，暗處也看得到。
static func _unlit() -> CanvasItemMaterial:
	if _glow == null:
		_glow = CanvasItemMaterial.new()
		_glow.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _glow


## 從 at 沿著 dir 走，走到身體外面為止有多遠。
static func reach(body: Array[PackedVector2Array], at: Vector2, dir: Vector2, most: float) -> float:
	var inside := 0.0
	var step := 1.0
	while step <= most:
		var point := at + dir * step
		if body.any(func(shape: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(point, shape)):
			inside = step
		elif step - inside > 3.0:
			break
		step += 1.0
	return inside


## 兩頭尖、中間寬的一條；bow 是中間往旁邊彎幾像素。
static func _lens(from: Vector2, to: Vector2, half: float, bow: float) -> PackedVector2Array:
	var side := from.direction_to(to).orthogonal()
	var result := PackedVector2Array([from])
	for way: float in [1.0, -1.0]:
		for i: int in ([1, 2, 3] if way > 0.0 else [3, 2, 1]):
			var t := i * 0.25
			result.append(from.lerp(to, t) + side * (bow + way * half) * (1.0 if i == 2 else 0.72))
		if way > 0.0:
			result.append(to)
	return result


func _process(delta: float) -> void:
	_time += delta
	if _time >= STAY:
		queue_free()
		return
	if _time < float(HOT_TIME[_kind]) + 0.1 or _time > STAY - 1.0:
		queue_redraw()


func _draw() -> void:
	var fade := clampf(STAY - _time, 0.0, 1.0)
	var heat := clampf(1.0 - _time / float(HOT_TIME[_kind]), 0.0, 1.0)
	for shape in _shapes:
		draw_colored_polygon(shape, Color(BURNT, 0.85 * fade))
	if heat > 0.0:
		for core in _cores:
			draw_colored_polygon(core, Color(COOL.lerp(_hot, heat * heat), minf(1.0, heat * 3.0)))
