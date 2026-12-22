class_name TelegraphFx
extends Node2D
## 一個敵人的發光預警（NE-580）：雷射瞄準、光點、槍口充能、面罩反光。敵人在自己的物理格裡呼叫 beam／glint，
## 這個節點（子節點，跟在敵人之後處理）把這一格要的畫出來；下一格沒再呼叫就消失，所以狀態怎麼切換都不會留下殘影，
## 頓幀凍結敵人時也會停在當下。全部敵人共用一個材質，畫幾十個只多幾個四邊形。

const SHADER := preload("res://game/fx/telegraph/telegraph.gdshader")
const BEAM_HALF := 6.0
const DOT_BASE := 10000.0
const GLINT_BASE := 20000.0
const DOT_SIZE := 7.0
const MAX_QUADS := 12

static var _shared: ShaderMaterial
static var _paint_quad := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
static var _paint_uv := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
static var _paint_tint := PackedColorArray([Color.WHITE])

var _corners := PackedVector2Array()  # 每塊 4 點，世界座標
var _uvs := PackedVector2Array()
var _tints := PackedColorArray()
var _count := 0
var _shown := 0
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


## 畫質與減少閃爍改變時更新共用材質。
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


## 雷射瞄準：from 到 to 一條光，兩端各一個光點。lock 0＝還在追著瞄（斷續、細、暗），1＝鎖定、馬上開火（整條、粗、白）。
func beam(from: Vector2, to: Vector2, lock: float, color := Palette.DANGER, landed := true) -> void:
	var length := from.distance_to(to)
	if length < 1.0:
		return
	var along := (to - from) / length
	var side := along.orthogonal() * BEAM_HALF
	_push(from + side, to + side, to - side, from - side, Vector2(0.0, -1.0), Vector2(length, -1.0), Vector2(length, 1.0), Vector2(0.0, 1.0), Color(color, lock))
	if landed:
		_square(to, DOT_SIZE * lerpf(0.75, 1.15, lock), DOT_BASE, Color(color, lock))
	if lock > 0.0:
		charge(from, lock, color)


## 槍口或砲口充能：越接近開火越大越白。
func charge(at: Vector2, amount: float, color := Palette.DANGER, size := 6.0) -> void:
	_square(at, size * lerpf(0.4, 1.0, amount * amount), DOT_BASE, Color(color, amount))


## 面罩、鏡頭、刀刃反光：告訴玩家「這一隻要動手了」。amount 0～1。
func glint(at: Vector2, amount: float, color := Palette.WARNING, size := 13.0) -> void:
	_square(at, size, GLINT_BASE, Color(color, clampf(amount, 0.0, 1.0)))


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
			_paint_quad[i] = to + corner * DOT_SIZE * 0.7
			_paint_uv[i] = Vector2(DOT_BASE + corner.x, corner.y)
		item.draw_primitive(_paint_quad, _paint_tint, _paint_uv)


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
