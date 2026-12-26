class_name TelegraphFx
extends Node2D
## 戰鬥中會發光的東西（NE-580）：雷射瞄準、光點、槍口充能、面罩反光、電弧、震起的地面、火焰、刀光、震波、護罩。
## 敵人的預警、機關、主角的招式都用這一個，不自己畫線。擁有者在自己的物理格裡呼叫 beam／glint 等，
## 這個節點（子節點，跟在敵人之後處理）把這一格要的畫出來；下一格沒再呼叫就消失，所以狀態怎麼切換都不會留下殘影，
## 頓幀凍結敵人時也會停在當下。全部敵人共用一個材質，畫幾十個只多幾個四邊形。

const SHADER := preload("res://game/fx/telegraph/telegraph.gdshader")
const BEAM_HALF := 6.0
const DOT_BASE := 10000.0
const SPOT_BASE := 17000.0
const GLINT_BASE := 20000.0
const ARC_BASE := 30000.0
const GROUND_BASE := 40000.0
const FLAME_BASE := 50000.0
const HOT_BASE := 52000.0
const CURTAIN_BASE := 55000.0
const SWEEP_BASE := 57000.0
const SLASH_BASE := 60000.0
const SHELL_BASE := 80000.0
const CONE_BASE := 90000.0
const POOL_BASE := 95000.0
## 雷射落點的半徑（像素）；落在牆面、地面時沿著法線壓扁，像一片光貼在上面。
const SPOT_SIZE := 5.0
const SPOT_FLAT := 0.42
const HOT_HALF := 9.0
const SWEEP_HALF := 11.0
const SWEEP_AHEAD := 14.0
const ARC_HALF := 9.0
## 震起的灰最高到小腿一半，站在裡面不會被蓋住。
const GROUND_HEIGHT := 10.0
const MAX_QUADS := 48

## 檢查用：關掉瞄準光束，只看姿勢、紅點與槍口能不能分出三個階段。
static var beams_hidden := false

static var _shared: ShaderMaterial
static var _paint_quad := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
static var _paint_uv := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
static var _paint_tint := PackedColorArray([Color.WHITE])

var _corners := PackedVector2Array()  # 每塊 4 點，世界座標
var _uvs := PackedVector2Array()
var _tints := PackedColorArray()
var _count := 0
var _shown := 0
var _glints_from := 0  # 第幾個物理格之後反光才再出現
var _quad := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _quad_uv := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _quad_color := PackedColorArray([Color.WHITE])


func _init() -> void:
	_corners.resize(MAX_QUADS * 4)
	_uvs.resize(MAX_QUADS * 4)
	_tints.resize(MAX_QUADS)
	name = "TelegraphFx"
	z_as_relative = false
	z_index = WorldLayers.ABOVE_CHARACTERS
	light_mask = 0


func _ready() -> void:
	material = shared_material()


## 掛在 parent 底下的一個，給敵人以外的擁有者用（主角、機關）。
static func attach(parent: Node) -> TelegraphFx:
	var fx := TelegraphFx.new()
	parent.add_child(fx)
	return fx


## 畫質與減少閃爍改變時更新共用材質；環境亮度在每個擁有者第一次預警時更新（換關卡之後）。
static func shared_material() -> ShaderMaterial:
	if _shared == null:
		_shared = ShaderMaterial.new()
		_shared.shader = SHADER
		Settings.display_changed.connect(_refresh_shared)
	_refresh_shared()
	return _shared


static func _refresh_shared() -> void:
	_shared.set_shader_parameter(&"detail", 0.0 if LightQuality.tier() == LightQuality.Tier.LOW else 1.0)
	_shared.set_shader_parameter(&"flash", Settings.flash_scale())
	_shared.set_shader_parameter(&"shade", GunFx.ambient_shade())


## 雷射瞄準：光路本身幾乎看不見，只有灰塵、煙、雨滴穿過時亮一下；真正要讀的是落點的紅點與槍口的光。
## lock 0＝還在追著瞄，1＝鎖定、馬上開火（槍口開始聚光）。落點由呼叫端用 spot() 放。
func beam(from: Vector2, to: Vector2, lock: float, color := Palette.DANGER) -> void:
	if from.distance_squared_to(to) < 1.0:
		return
	if not beams_hidden:
		_ray(from, to, Color(color, clampf(lock, 0.0, 1.0)))
	if lock > 0.0:
		charge(from, lock, color)


## 會傷人的高能光流（雷射柵欄、掃描光）：燒著灰往外竄，粗細一直在變。amount 0～1；0.5 以下是還沒出招，只有發射口漏光、一路上的灰被點亮。
func hot_beam(from: Vector2, to: Vector2, amount: float, color := Palette.DANGER, landed := true) -> void:
	_strip(from, to, HOT_HALF, HOT_BASE, amount, color)
	if landed:
		spot(to, from.direction_to(to) * -1.0, amount, color)
	if amount > 0.0:
		charge(from, amount, color, 6.0 + 4.0 * amount)


## 一整面往前推的光幕（回收燈幕）：front 是前緣的 x，從 top 到 bottom，往後（左）拖 width。
func curtain(front: float, top: float, bottom: float, width: float, amount: float, color: Color) -> void:
	var middle := front - width * 0.5
	_strip(Vector2(middle, top), Vector2(middle, bottom), width * 0.5, CURTAIN_BASE, amount, color)


## 掃過去的一小片光（守門人的掃描臂）：tail 到 front 是現在亮著的那一段，前緣前面的灰先被照亮，後面淡掉。
func sweep(tail: Vector2, front: Vector2, amount: float, color := Palette.DANGER) -> void:
	_strip(tail, front + tail.direction_to(front) * SWEEP_AHEAD, SWEEP_HALF, SWEEP_BASE, amount, color)


## 雷射落點。normal 是表面朝外的方向（貼著牆面、地面壓扁）；落在人身上給 ZERO（一小點圓的）。
func spot(at: Vector2, normal: Vector2, lock: float, color := Palette.DANGER, size := SPOT_SIZE) -> void:
	if normal == Vector2.ZERO:
		_square(at, size * 0.62, SPOT_BASE, Color(color, lock))
		return
	var along := normal.orthogonal() * size
	var out := normal * size * SPOT_FLAT
	_push(at - along + out, at + along + out, at + along - out, at - along - out,
			Vector2(SPOT_BASE - 1.0, -1.0), Vector2(SPOT_BASE + 1.0, -1.0), Vector2(SPOT_BASE + 1.0, 1.0), Vector2(SPOT_BASE - 1.0, 1.0), Color(color, lock))


func _ray(from: Vector2, to: Vector2, tint: Color) -> void:
	var length := from.distance_to(to)
	if length < 1.0:
		return
	var along := (to - from) / length
	var side := along.orthogonal() * BEAM_HALF
	_push(from + side, to + side, to - side, from - side, Vector2(0.0, -1.0), Vector2(length, -1.0), Vector2(length, 1.0), Vector2(0.0, 1.0), tint)


## 槍口或砲口充能：越接近開火越大越白。
func charge(at: Vector2, amount: float, color := Palette.DANGER, size := 6.0) -> void:
	_square(at, size * lerpf(0.4, 1.0, amount * amount), DOT_BASE, Color(color, amount))


## 面罩、鏡頭、刀刃本身亮起來：告訴玩家「這一隻要動手了」。amount 0～1；眼睛用小的（6 左右），輪廓才看得清楚。
func glint(at: Vector2, amount: float, color := Palette.WARNING, size := 13.0) -> void:
	if Engine.get_physics_frames() < _glints_from:
		return
	_square(at, size, GLINT_BASE, Color(color, clampf(amount, 0.0, 1.0)))


## 電弧：兩點之間跳動的電。amount 0～1，越大越亮、分岔越多。
func arc(from: Vector2, to: Vector2, amount: float, color := Palette.CYAN, spread := ARC_HALF) -> void:
	_strip(from, to, spread, ARC_BASE, amount, color)


## 地面：打擊會落到的範圍，塵土與碎石先震起來。from、to 是地面上的兩端，寬度要等於實際受傷的範圍。
func ground(from: Vector2, to: Vector2, amount: float, color := Palette.WARNING) -> void:
	if from.x > to.x:
		ground(to, from, amount, color)
		return
	var length := from.distance_to(to)
	if length < 1.0:
		return
	var up := Vector2(0.0, -GROUND_HEIGHT)
	var tint := Color(color, floorf(length) + clampf(amount, 0.0, 0.99))
	_push(from + up, to + up, to + Vector2(0.0, 1.5), from + Vector2(0.0, 1.5), Vector2(GROUND_BASE, 1.0), Vector2(GROUND_BASE + length, 1.0),
			Vector2(GROUND_BASE + length, -0.1), Vector2(GROUND_BASE, -0.1), tint)


## 噴出的火焰：half 是最寬處的半高（像素）。
func flame(from: Vector2, to: Vector2, amount: float, half := 12.0) -> void:
	_strip(from, to, half, FLAME_BASE, amount, Color.WHITE)


## 刀光：center 是揮動的中心，edge 是刀鋒現在的方向，sweep 是已經掃過的角度（弧度，正負決定往哪一邊揮），left 是還剩多少 0～1。
func slash(center: Vector2, edge: float, sweep: float, radius: float, left: float, color := Palette.CYAN) -> void:
	var along := Vector2.from_angle(edge) * radius
	var side := along.orthogonal() * (1.0 if sweep >= 0.0 else -1.0)  # 殘影在刀鋒後面
	var tint := Color(color, floorf(clampf(rad_to_deg(absf(sweep)), 1.0, 340.0)) + clampf(left, 0.0, 0.99))
	_oriented(center, along, side, SLASH_BASE, tint)


## 能量護罩：包住身體的一層薄膜，half 是橫向與直向的半徑。
func shell(at: Vector2, half: Vector2, amount: float, color := Palette.CYAN) -> void:
	_oriented(at, Vector2(half.x, 0.0), Vector2(0.0, half.y), SHELL_BASE, Color(color, clampf(amount, 0.0, 1.0)))


## 搜尋的光錐：從 from 往 to 照，half_angle 是半角；normal 是照到的表面朝外的方向（ZERO＝沒照到東西），表面上會有一塊亮。
func cone(from: Vector2, to: Vector2, half_angle: float, normal: Vector2, amount: float, color: Color) -> void:
	var length := from.distance_to(to)
	if length < 1.0:
		return
	var along := (to - from) / length
	var half := length * tan(half_angle)
	var left := _cone_edge(from, to, along.rotated(-half_angle), normal)
	var right := _cone_edge(from, to, along.rotated(half_angle), normal)
	var tint := Color(color, clampf(amount, 0.0, 1.0))
	_push(from, left, right, from, _cone_uv(Vector2.ZERO, along, length, half), _cone_uv(left - from, along, length, half),
			_cone_uv(right - from, along, length, half), _cone_uv(Vector2.ZERO, along, length, half), tint)
	if normal != Vector2.ZERO:
		_oriented(to, normal.orthogonal() * left.distance_to(right) * 0.55, normal * 4.0, POOL_BASE, tint)


## 光錐的邊碰到表面的點：斜著照地面時兩邊一長一短，不會穿進地面。
func _cone_edge(from: Vector2, to: Vector2, direction: Vector2, normal: Vector2) -> Vector2:
	var reach := from.distance_to(to)
	var facing := direction.dot(normal)
	if facing < -0.05:
		reach = clampf((to - from).dot(normal) / facing, reach * 0.6, reach * 1.6)
	return from + direction * reach


func _cone_uv(offset: Vector2, along: Vector2, length: float, half: float) -> Vector2:
	return Vector2(CONE_BASE + offset.dot(along) / length * 1000.0, along.cross(offset) / half)


func _oriented(at: Vector2, x_axis: Vector2, y_axis: Vector2, base: float, tint: Color) -> void:
	_push(at - x_axis - y_axis, at + x_axis - y_axis, at + x_axis + y_axis, at - x_axis + y_axis,
			Vector2(base - 1000.0, -1.0), Vector2(base + 1000.0, -1.0), Vector2(base + 1000.0, 1.0), Vector2(base - 1000.0, 1.0), tint)


func _strip(from: Vector2, to: Vector2, half: float, base: float, amount: float, color: Color) -> void:
	var length := from.distance_to(to)
	if length < 1.0:
		return
	var side := (to - from).orthogonal() / length * half
	_push(from + side, to + side, to - side, from - side, Vector2(base, -1.0), Vector2(base + length, -1.0), Vector2(base + length, 1.0), Vector2(base, 1.0),
			Color(color, floorf(length) + clampf(amount, 0.0, 0.99)))


## 給自己畫光束的節點用（主角的雷射瞄準器）：節點要先套 shared_material()，座標是節點自己的。tint.a 是鎖定的程度。
static func paint_beam(item: CanvasItem, from: Vector2, to: Vector2, tint: Color, landed := false) -> void:
	var side := (to - from).normalized().orthogonal() * BEAM_HALF
	var length := from.distance_to(to)
	_paint_quad[0] = from + side
	_paint_quad[1] = to + side
	_paint_quad[2] = to - side
	_paint_quad[3] = from - side
	_paint_uv[0] = Vector2(0.0, -1.0)
	_paint_uv[1] = Vector2(length, -1.0)
	_paint_uv[2] = Vector2(length, 1.0)
	_paint_uv[3] = Vector2(0.0, 1.0)
	_paint_tint[0] = tint
	item.draw_primitive(_paint_quad, _paint_tint, _paint_uv)
	if landed:
		for i in 4:
			var corner := Vector2(-1.0 if i == 0 or i == 3 else 1.0, -1.0 if i < 2 else 1.0)
			_paint_quad[i] = to + corner * SPOT_SIZE * 0.8
			_paint_uv[i] = Vector2(SPOT_BASE + corner.x, corner.y)
		item.draw_primitive(_paint_quad, _paint_tint, _paint_uv)


## 給自己管理電弧壽命的節點用（Fx 的電弧池）；規則同 paint_beam，amount 是亮度 0～1。shape 大於 0 就固定成那一種形狀，0 是自己一直換。
static func paint_arc(item: CanvasItem, from: Vector2, to: Vector2, amount: float, color: Color, spread := ARC_HALF, shape := 0) -> void:
	var length := from.distance_to(to)
	if length < 1.0 or amount <= 0.0:
		return
	var side := (to - from).orthogonal() / length * spread
	_paint_quad[0] = from + side
	_paint_quad[1] = to + side
	_paint_quad[2] = to - side
	_paint_quad[3] = from - side
	var pin := shape * 4.0
	_paint_uv[0] = Vector2(ARC_BASE, pin - 1.0)
	_paint_uv[1] = Vector2(ARC_BASE + length, pin - 1.0)
	_paint_uv[2] = Vector2(ARC_BASE + length, pin + 1.0)
	_paint_uv[3] = Vector2(ARC_BASE, pin + 1.0)
	_paint_tint[0] = Color(color, floorf(length) + clampf(amount, 0.0, 0.99))
	item.draw_primitive(_paint_quad, _paint_tint, _paint_uv)


## 身上的反光熄掉幾個物理格（挨刀時用）：頓幀會把上一格的光停在半空，身體和槍卻已經被打開了；那一刻只留刀碰到的地方有光。
func hide_glints(ticks: int) -> void:
	_glints_from = Engine.get_physics_frames() + ticks
	for quad in _shown:
		if absf(_uvs[quad * 4].x - GLINT_BASE) < 2.0:
			_tints[quad].a = 0.0
	queue_redraw()


## 出招取消：這一格的預警全部熄掉，頓幀才不會把它停在身上。
func put_out() -> void:
	_count = 0
	_shown = 0
	queue_redraw()


func is_showing() -> bool:
	return _shown > 0


func _square(at: Vector2, half: float, base: float, tint: Color) -> void:
	_push(at + Vector2(-half, -half), at + Vector2(half, -half), at + Vector2(half, half), at + Vector2(-half, half),
			Vector2(base - 1.0, -1.0), Vector2(base + 1.0, -1.0), Vector2(base + 1.0, 1.0), Vector2(base - 1.0, 1.0), tint)


func _push(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, tint: Color) -> void:
	if _count >= MAX_QUADS:
		return
	var i := _count * 4
	_corners[i] = a
	_corners[i + 1] = b
	_corners[i + 2] = c
	_corners[i + 3] = d
	_uvs[i] = ua
	_uvs[i + 1] = ub
	_uvs[i + 2] = uc
	_uvs[i + 3] = ud
	_tints[_count] = tint
	_count += 1


## 不等下一格，現在就換成剛剛呼叫的內容：頓幀會馬上凍住擁有者，命中那一刻的刀光不能等解凍才出現。
func show_now() -> void:
	_physics_process(0.0)


func _physics_process(_delta: float) -> void:
	if _count == 0 and _shown == 0:
		return
	_shown = _count
	_count = 0
	queue_redraw()


func _draw() -> void:
	if _shown == 0:
		return
	draw_set_transform_matrix(get_global_transform().affine_inverse())
	for quad in _shown:
		for corner in 4:
			_quad[corner] = _corners[quad * 4 + corner]
			_quad_uv[corner] = _uvs[quad * 4 + corner]
		_quad_color[0] = _tints[quad]
		draw_primitive(_quad, _quad_color, _quad_uv)
