class_name JanusGantry
extends Node2D
## 守門人的門禁門架（NE-608）：罩住他的那台機器。這裡管它長什麼樣子、橫桿與盾架抬到哪裡、擋不擋人；
## 什麼時候抬、部位壞了會怎樣由 JanusBoss 決定。原點是他腳下的地面，面向右為準，翻面由 facing 決定。
## 後面那層（柱子、座位）畫在他身後，前面那層（盾架、橫桿、掃描臂、玻璃）畫在他身前。

const ART := "res://art/weapons/janus_gantry/%s.png"
## 圖的密度：每個世界像素八個圖像素。
const DENSITY := 0.125
const HALF := 38.0
const TOP := 116.0
const ROLL_HOME_WAIT := 1.7
const ROLL_HOME_TIME := 2.6
## 他坐在椅子上時，骨架比地面高、比門架中線往後這麼多。
const SEAT := Vector2(-9.0, -21.0)
const BAR_PIVOT := Vector2(30.0, -34.0)
const BAR_LENGTH := 78.0
## 掃描臂掛在前柱上，沿著柱子上下滑，永遠水平伸著；從轉軸到鏡頭這麼長。
const ARM_X := 29.0
const ARM_LENGTH := 35.0
## 平常不用時停在這麼高。
const ARM_HOME := 44.0
const SHIELD_AT := Vector2(41.0, -4.0)
const HATCH_AT := Vector2(-29.0, -63.0)
const LUNCH_AT := Vector2(-10.5, -42.5)
const COMM_AT := Vector2(-6.0, -TOP)
const LIFT := 62.0
const ARM_SPEED := 90.0
const SAG := 0.13
const STEEL := Color("4a4f57")
const DARK := Color("1c2026")

var facing := 1
## 0＝橫桿放平、盾架在地上、蓋板關著；1＝全部抬起來。
var lift := 0.0
## 背後蓋板掀開多少。
var hatch := 0.0
var lunchbox := false
var scan_height := 26.0
## 掃描臂現在滑到多高；壞掉之後垂下來的角度（往下為正）。
var arm_height := ARM_HOME
var arm := 0.0
var bolts := 2
var shield_down := false
var bar_gone := false
var scanner_gone := false
var comm_gone := false
var glass_cracked := false
var powered := true
var shake := 0.0

var _back: Node2D
var _barrier: StaticBody2D
var _barrier_shape: CollisionShape2D
var _textures: Dictionary[String, Texture2D] = {}
var _time := 0.0
var _swing := 0.0
var _last_lift := 0.0


func _ready() -> void:
	_back = Node2D.new()
	_back.name = "Back"
	_back.show_behind_parent = true
	_back.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_back.draw.connect(_draw_back)
	get_parent().add_child(_back)
	get_parent().move_child(_back, 0)
	_barrier = StaticBody2D.new()
	_barrier.name = "Barrier"
	_barrier.collision_layer = Layers.PLATFORM  # 只擋走路的人，子彈照樣打得到零件
	_barrier.collision_mask = 0
	_barrier_shape = CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(HALF * 2.0, TOP)
	_barrier_shape.shape = box
	_barrier_shape.position = Vector2(0.0, -TOP * 0.5)
	_barrier.add_child(_barrier_shape)
	add_child(_barrier)
	(get_parent() as CollisionObject2D).add_collision_exception_with(_barrier)


## 現在擋不擋人；裡面還有人的時候先不擋，不把人夾在機器裡。
func block(on: bool, player: Player) -> void:
	var inside := player != null and absf(player.global_position.x - global_position.x) < HALF + 8.0 and player.global_position.y > global_position.y - TOP
	_barrier_shape.set_deferred(&"disabled", not on or (inside and _barrier_shape.disabled))


## 他出來以後機器熄著燈留下來，橫桿停在抬起的位置。home_x：煞車鬆了，等他走開就沿著軌道滑回那裡，不擋著櫃檯。
func stay_behind(home_x := NAN) -> void:
	var boss := get_parent() as Node2D
	var stand := Node2D.new()
	stand.name = "ParkedGantry"
	stand.position = boss.position
	stand.z_index = boss.z_index
	powered = false
	shake = 0.0
	_barrier_shape.set_deferred(&"disabled", true)
	boss.get_parent().add_child(stand)
	_back.reparent(stand, false)
	reparent(stand, false)
	stand.move_child(_back, 0)
	if is_nan(home_x):
		_set_lift(1.0)
		return
	Sfx.play(&"gate_bar_up", -6.0)
	create_tween().tween_method(_set_lift, lift, 1.0, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	stand.create_tween().tween_property(stand, "position:x", home_x, ROLL_HOME_TIME).set_delay(ROLL_HOME_WAIT).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _set_lift(value: float) -> void:
	lift = value
	queue_redraw()
	_back.queue_redraw()


func is_blocking() -> bool:
	return not _barrier_shape.disabled


func holds(point: Vector2) -> bool:
	return absf(point.x - global_position.x) < HALF + 8.0 and point.y > global_position.y - TOP and point.y < global_position.y + 8.0


func tick(delta: float) -> void:
	_time += delta
	shake *= exp(-7.0 * delta)
	# 橫桿甩到頂會彈一下，再慢慢停。
	var speed := (lift - _last_lift) / maxf(delta, 0.0001)
	_last_lift = lift
	_swing = lerpf(_swing, clampf(speed * 0.03, -0.12, 0.12), minf(1.0, delta * 9.0))
	arm_height = move_toward(arm_height, ARM_HOME if scanner_gone else scan_height, ARM_SPEED * delta)
	arm = lerpf(arm, 1.2 if scanner_gone else 0.0, minf(1.0, delta * 8.0))
	queue_redraw()
	_back.queue_redraw()


func mirror(at: Vector2) -> Vector2:
	return Vector2(at.x * facing, at.y)


func scan_point() -> Vector2:
	return global_position + mirror(arm_point(1.0))


## 掃描臂上的一點：0＝柱子上的轉軸，1＝鏡頭。
func arm_point(along: float) -> Vector2:
	return Vector2(ARM_X, -arm_height) + Vector2.from_angle(arm) * ARM_LENGTH * along


func comm_point() -> Vector2:
	return global_position + mirror(COMM_AT)


func bar_angle() -> float:
	return -lift * PI * 0.47 + _swing


func _texture(id: String) -> Texture2D:
	if not _textures.has(id):
		_textures[id] = RigLibrary.optional_texture(ART % id)
	return _textures[id]


## 一個零件：at 是圖上 grip 那一點（0～1）落在哪裡；沒有圖就用同樣大小的鋼片頂著。
func _piece(canvas: CanvasItem, id: String, at: Vector2, size: Vector2, grip: Vector2, angle := 0.0, tint := Color.WHITE) -> void:
	canvas.draw_set_transform(mirror(at) + Vector2(sin(_time * 61.0) * shake, 0.0), angle * facing, Vector2(facing, 1.0))
	var texture := _texture(id)
	if texture != null:
		var real := texture.get_size() * DENSITY
		canvas.draw_texture_rect(texture, Rect2(-real * grip, real), false, tint)
	else:
		var box := Rect2(-size * grip, size)
		canvas.draw_rect(box, STEEL * tint)
		canvas.draw_rect(box.grow(-1.0), DARK * tint, false, 1.0)
	canvas.draw_set_transform(Vector2.ZERO)


func _dim() -> Color:
	return Color.WHITE if powered else Color(0.62, 0.62, 0.66)


func _draw_back() -> void:
	_piece(_back, "gantry", Vector2.ZERO, Vector2(76.0, TOP), Vector2(0.5, 1.0), 0.0, _dim())


func _draw() -> void:
	var dim := _dim()
	if not comm_gone:
		_piece(self, "comm", COMM_AT, Vector2(20.0, 18.0), Vector2(0.5, 1.0), 0.0, dim)
	_piece(self, "glass_cracked" if glass_cracked else "glass", Vector2(2.0, -60.0), Vector2(34.0, 44.0), Vector2(0.5, 0.5), 0.0, Color(dim, 0.9))
	if lunchbox:
		_piece(self, "lunchbox", LUNCH_AT, Vector2(13.0, 8.0), Vector2(0.5, 1.0))
	# 背後：螺栓在蓋板底下，蓋板跟著橫桿掀開。
	for i in bolts:
		_piece(self, "bolt", bolt_at(i), Vector2(8.0, 8.0), Vector2(0.5, 0.5), 0.0, dim)
	_piece(self, "hatch", HATCH_AT, Vector2(18.0, 24.0), Vector2(0.5, 0.0), hatch * 2.3, dim)
	if not bar_gone:
		_piece(self, "weight", Vector2(-24.0, -88.0 + 46.0 * lift), Vector2(14.0, 18.0), Vector2(0.5, 0.0), 0.0, dim)
	if not shield_down:
		var sag := SAG * (2 - bolts)
		_piece(self, "shield", SHIELD_AT + Vector2(0.0, -LIFT * lift), Vector2(14.0, 52.0), Vector2(0.5, 1.0), sag, dim)
	if not bar_gone:
		_piece(self, "bar", BAR_PIVOT, Vector2(BAR_LENGTH, 8.0), Vector2(0.051, 0.5), bar_angle(), dim)
	_piece(self, "scanner_broken" if scanner_gone else "scanner", arm_point(0.0), Vector2(40.0, 12.0), Vector2(0.128, 0.5), arm, dim)


static func bolt_at(index: int) -> Vector2:
	return Vector2(-29.0, -44.0 - 13.0 * index)
