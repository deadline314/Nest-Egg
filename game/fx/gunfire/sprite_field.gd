class_name SpriteField
extends Node2D
## 有貼圖的特效場（NE-579）：槍口火焰、煙、塵土、水花、彈殼、碎塊、彈孔。一個節點、一張圖集、固定容量的環形緩衝，滿了蓋掉最舊的；
## 不生成節點、不逐格配置。與 ParticleField 的分工：那邊是大量的柔光小點，這邊是數量少、有形狀的貼圖。
## 每一格至少會被畫出一次：剛生成的那一格不扣時間，掉格時也看得到槍口火焰。

## 槍口火的根部往槍管裡退幾像素：槍口最外面那一圈是黑的，剛好停在邊上會像隔著一條縫（NE-699）。
const FLAME_ROOT := 2.6
const BOUNCE := 0.34
const SLIDE := 0.45
## 落地後慢到這個速度就停住。
const REST_SPEED := 26.0
## 圓團的底邊離中心多遠（寬度的倍數），轉斜時再多一點：量自圖集裡爆炸煙團的輪廓。
const PUFF_BOTTOM := 0.38
const PUFF_TILT := 0.2

var _capacity := 256
var _index := PackedInt32Array()
var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
var _life := PackedFloat32Array()
var _max_life := PackedFloat32Array()
var _size0 := PackedVector2Array()
var _size1 := PackedVector2Array()
var _col0 := PackedColorArray()
var _col1 := PackedColorArray()
var _rot := PackedFloat32Array()
var _spin := PackedFloat32Array()
var _gravity := PackedFloat32Array()
var _drag := PackedFloat32Array()
var _hold := PackedFloat32Array()
## 會落地的東西（彈殼、碎塊）的地面高度；INF＝不落地。
var _floor := PackedFloat32Array()
var _grounded := PackedByteArray()
var _born := PackedByteArray()
## 貼著會動的東西（槍口火焰的根部跟著槍口）：畫的當下才問位置，永遠不會慢一格。沒有就是空的 Callable。
var _follow: Array[Callable] = []
var _cursor := 0
var _span := 0
var _alive := 0
## 靜止的層（彈孔）不必每格重畫：只有顏色正在變的時候才畫。
var _still := false
var _texture: Texture2D


func _init(capacity := 256, still := false) -> void:
	_capacity = maxi(1, capacity)
	_still = still
	_index.resize(_capacity)
	_pos.resize(_capacity)
	_vel.resize(_capacity)
	_life.resize(_capacity)
	_max_life.resize(_capacity)
	_size0.resize(_capacity)
	_size1.resize(_capacity)
	_col0.resize(_capacity)
	_col1.resize(_capacity)
	_rot.resize(_capacity)
	_spin.resize(_capacity)
	_gravity.resize(_capacity)
	_drag.resize(_capacity)
	_hold.resize(_capacity)
	_floor.resize(_capacity)
	_grounded.resize(_capacity)
	_born.resize(_capacity)
	_follow.resize(_capacity)


func _ready() -> void:
	_texture = GunfireAtlas.texture()
	var canvas_material := CanvasItemMaterial.new()
	canvas_material.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	canvas_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = canvas_material
	light_mask = 0
	set_process(false)


## 圖集裡有這個名稱才畫得出來；沒有就回傳 false，呼叫端改用柔光特效。
## size 是寬度（世界像素），高度照貼圖比例；size1 是結束時的寬度。顏色可大於 1（發光），alpha 是遮蓋的程度。
## grounded：at 是底邊的中間，變大時只往上與兩側長，不會垂到地面以下（貼地的灰塵）。
## grounded 再給 floor_y：會飛也會轉的圓團（爆炸的火與煙），變大時整團被地面頂起來，不會蓋到地面以下。
func emit(cell: StringName, at: Vector2, velocity: Vector2, life: float, size0: float, size1: float, col0: Color, col1: Color,
		rotation := 0.0, spin := 0.0, gravity := 0.0, drag := 0.0, hold := 0.0, floor_y := INF, flip := false, squash := 1.0, follow := Callable(), variant := -1, grounded := false) -> bool:
	var index := GunfireAtlas.pick(cell, variant)
	if index < 0 or _texture == null:
		return false
	var i := _cursor
	_cursor = (_cursor + 1) % _capacity
	_span = mini(_capacity, _span + 1)
	if _life[i] <= 0.0:
		_alive += 1
	var region := GunfireAtlas.region(index).size
	var ratio := region.y / region.x * squash * (-1.0 if flip else 1.0)
	_index[i] = index
	_pos[i] = at
	_vel[i] = velocity
	_life[i] = life
	_max_life[i] = maxf(0.001, life)
	_size0[i] = Vector2(size0, size0 * ratio)
	_size1[i] = Vector2(size1, size1 * ratio)
	_col0[i] = col0
	_col1[i] = col1
	_rot[i] = rotation
	_spin[i] = spin
	_gravity[i] = gravity
	_drag[i] = drag
	_hold[i] = clampf(hold, 0.0, 0.98)
	_floor[i] = floor_y
	_grounded[i] = 1 if grounded else 0
	_born[i] = 1
	_follow[i] = follow
	set_process(true)
	queue_redraw()
	return true


## 預乘混合用的顏色：opacity 同時決定亮度與遮蓋；glow 只加亮，不影響遮蓋。
static func premultiplied(color: Color, opacity: float, glow := 1.0) -> Color:
	var light := opacity * glow
	return Color(color.r * light, color.g * light, color.b * light, opacity)


func alive_count() -> int:
	return _alive


func capacity() -> int:
	return _capacity


func clear() -> void:
	_life.fill(0.0)
	_alive = 0
	_span = 0
	_cursor = 0
	queue_redraw()


func _process(delta: float) -> void:
	var alive := 0
	var changing := false
	var first := _cursor - _span
	for step in _span:
		var i := first + step
		if i < 0:
			i += _capacity
		if _life[i] <= 0.0:
			continue
		if _born[i] == 1:
			_born[i] = 0  # 剛生成的這一格先畫出來再開始倒數
			alive += 1
			changing = true
			continue
		_life[i] -= delta
		if _life[i] <= 0.0:
			changing = true
			continue
		alive += 1
		if _still:
			changing = changing or 1.0 - _life[i] / _max_life[i] >= _hold[i]
			continue
		_step(i, delta)
	_alive = alive
	while _span > 0 and _life[posmod(_cursor - _span, _capacity)] <= 0.0:
		_span -= 1
	if not _still or changing:
		queue_redraw()
	if alive == 0:
		set_process(false)


func _step(i: int, delta: float) -> void:
	var v := _vel[i]
	if v == Vector2.ZERO and _gravity[i] == 0.0:
		return
	v.y += _gravity[i] * delta
	v *= maxf(0.0, 1.0 - _drag[i] * delta)
	var at := _pos[i] + v * delta
	if at.y >= _floor[i]:
		at.y = _floor[i]
		v = Vector2(v.x * SLIDE, -v.y * BOUNCE)
		_spin[i] *= -0.4
		if absf(v.y) < REST_SPEED:
			# 停住：躺平在地上，之後只剩淡出。
			v = Vector2.ZERO
			_gravity[i] = 0.0
			_spin[i] = 0.0
			_rot[i] = 0.0 if cos(_rot[i]) >= 0.0 else PI
	_vel[i] = v
	_pos[i] = at
	_rot[i] += _spin[i] * delta


func _draw() -> void:
	if _alive <= 0 or _texture == null:
		return
	var first := _cursor - _span
	for step in _span:  # 由舊到新，新的畫在上面
		var i := first + step
		if i < 0:
			i += _capacity
		if _life[i] <= 0.0:
			continue
		var age := 1.0 - _life[i] / _max_life[i]
		var fade := ParticleField.fade_ratio(age, _hold[i])
		var color := _col0[i].lerp(_col1[i], fade)
		if color.a <= 0.003 and color.get_luminance() <= 0.003:
			continue
		var size := _size0[i].lerp(_size1[i], 1.0 - (1.0 - age) * (1.0 - age))
		var index := _index[i]
		var root := 0.0
		if _follow[i].is_valid():
			_pos[i] = _follow[i].call()
			root = FLAME_ROOT
		var upright := size.y >= 0.0
		var at := _pos[i]
		var puff := _grounded[i] == 1 and _floor[i] < INF
		if puff:
			at.y = minf(at.y, _floor[i] - size.x * (PUFF_BOTTOM + PUFF_TILT * absf(sin(_rot[i]))))
		draw_set_transform(at, _rot[i], Vector2(1.0, 1.0 if upright else -1.0))
		size.y = absf(size.y)
		var corner := -GunfireAtlas.anchor(index) * size - Vector2(root, 0.0)
		if _grounded[i] == 1 and not puff:
			corner.y = -size.y if upright else 0.0
		draw_texture_rect_region(_texture, Rect2(corner, size), GunfireAtlas.region(index), color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
