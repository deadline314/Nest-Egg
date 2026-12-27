class_name CounterWeight
extends Node2D
## 櫃台上拿得起來的東西（茶杯、印章、鈴）。原點是底面的中心：放在哪裡就壓在哪裡。
## 拿起來先往一邊傾再離開桌面；放下時一邊先碰到，晃一下才停。茶會晃、鈴會自己響一聲、印章壓紙時平躺。

const RISE := 17.0
## 離開桌面以前先傾多少（弧度）。
const TIP := 0.15
## 印章平躺時轉多少：靠底座的邊和握把的頭撐著。
const LAID := 1.36

## 圖佔的範圍（自己的座標）。
var box := Rect2(-20, -40, 40, 50)
## 手正停在它上面。
var near := false
## 輕重（0～1）：越輕越容易被紙推開。
var heft := 1.0
var wet := false
## 手抓在哪裡（站著的時候，自己的座標）、手指要張多開。
var hold := Vector2(0, -34)
var spread := 0.0
var _lies := false
var _texture: Texture2D
var _base := 0.0
var _size := Vector2(40, 50)
var _up := 0.0
var _goal := 0.0
var _since := 1.0
var _sound := &""
## 晃：角度和速度。
var _rock := 0.0
var _rock_speed := 0.0
## 平躺的角度：0 站著。
var _lay := 0.0
var _lay_goal := 0.0
var _slide := Vector2.ZERO
var _ring := 0.0
## 茶面的斜度。
var _slosh := 0.0
var _slosh_speed := 0.0
var _last := Vector2.INF
var _pace := Vector2.ZERO


## base：底面的半高，和寬度的比例；圖的下緣在底面中心再往下這麼多。
func setup(texture: Texture2D, entry: Dictionary) -> void:
	_texture = texture
	_sound = StringName(str(entry.get("sound", "")))
	heft = float(entry.get("heft", 1.0))
	wet = bool(entry.get("wet", false))
	_lies = bool(entry.get("lies", false))
	var width := float(entry["width"])
	_base = width * float(entry["base"])
	if texture != null:
		_size = Vector2(width, width * texture.get_height() / texture.get_width())
	var grip: Array = entry.get("grip", [0.0, -34.0, 0.0])
	hold = Vector2(grip[0], grip[1])
	spread = float(grip[2])
	_fit_box()


func _fit_box() -> void:
	box = Transform2D(_lay_goal, Vector2.ZERO) * Rect2(Vector2(-_size.x * 0.5, _base - _size.y), _size)


## 手抓的那一點現在在哪裡（父節點座標）。
func hold_at() -> Vector2:
	return transform * (_frame() * hold)


func lift(up: bool) -> void:
	_goal = 1.0 if up else 0.0
	_since = 0.0
	if up:
		_rock_speed = 0.0


## 壓在紙角上：side 是往外的那一邊（-1 左、1 右），0 是放回桌面上。
func settle(side: float) -> void:
	_lay_goal = LAID * side if _lies else 0.0
	_fit_box()


## 底面碰到桌面的那一刻。
func land() -> void:
	_rock = TIP * 0.7
	_rock_speed = 0.0
	_ring = 1.0
	_slosh_speed += 9.0
	Sfx.play(&"equip_heavy", -20.0 - 6.0 * (1.0 - heft))
	if _sound != &"":
		Sfx.play(_sound, -16.0)


## 手放得太快，紙彈回來把它推開一點。
func shove(by: Vector2) -> void:
	_slide = by
	_rock_speed += signf(by.x) * 3.2


func rattle() -> void:
	_rock_speed += 2.2
	_slosh_speed += 5.0


func gap_to(at: Vector2) -> float:
	var inside := box.grow(-4.0)
	inside.position += global_position
	return at.distance_to(at.clamp(inside.position, inside.end))


func _process(delta: float) -> void:
	delta = minf(delta, 1.0 / 20.0)
	_since += delta
	# 先傾 0.1 秒才離開桌面。
	var rising := _goal if _goal < 0.5 or _since > 0.1 else 0.0
	_up = lerpf(_up, rising, 1.0 - exp(-(13.0 if _goal > 0.0 else 30.0) * delta))
	_lay = lerp_angle(_lay, _lay_goal, 1.0 - exp(-15.0 * delta))
	_pace = (position - _last) / delta if _last.is_finite() else Vector2.ZERO
	_last = position
	# 拿著的時候往一邊垂，跟著手甩一點；放在桌上就晃到停。
	var rest := TIP + clampf(_pace.x * 0.0009, -0.16, 0.16) if _goal > 0.5 else 0.0
	for unused in 2:
		_rock_speed += ((rest - _rock) * 330.0 - _rock_speed * (24.0 if _goal > 0.5 else 13.0)) * delta * 0.5
		_rock += _rock_speed * delta * 0.5
		_slosh_speed += ((-_pace.x * 0.0016 if _goal > 0.5 else 0.0) * 120.0 - _slosh * 120.0 - _slosh_speed * 3.4) * delta * 0.5
		_slosh = clampf(_slosh + _slosh_speed * delta * 0.5, -1.0, 1.0)
	_ring = move_toward(_ring, 0.0, delta * 1.6)
	var moved := _slide * (1.0 - exp(-11.0 * delta))
	position += moved
	_slide -= moved
	queue_redraw()


## 圖怎麼擺：傾的時候繞著底面的邊轉，不是繞著中心。
func _frame() -> Transform2D:
	var lying := absf(_lay) / LAID
	var edge := Vector2(signf(_rock) * _size.x * 0.42 * (1.0 - lying), 0.0)
	var turn := _lay + _rock * (1.0 - 0.55 * lying)
	var shake := Vector2(sin(_since * 210.0) * 0.55 * _ring * _ring, 0.0) if _sound != &"" else Vector2.ZERO
	# 站著時底面的前緣比中心低；平躺時整根靠在桌上。
	var down := Vector2(0.0, -_size.x * 0.10 * lying)
	return Transform2D(turn, edge - edge.rotated(_rock * (1.0 - lying)) + Vector2(0.0, -RISE * _up) + shake + down)


func _draw() -> void:
	if _texture == null:
		return
	var soft := LightKit.soft_texture()
	var lying := absf(_lay) / LAID
	# 影子：貼著桌面時又窄又深，離開桌面就變遠變淡。平躺的東西影子是長的。
	var middle := Vector2(_size.y * 0.32 * signf(_lay) * lying, 0.0)
	var foot := Vector2(lerpf(_size.x, _size.y * 0.95, lying), maxf(_base * 2.6, _size.x * 0.5))
	var cast := foot * (1.35 + 0.35 * _up)
	draw_texture_rect(soft, Rect2(middle + Vector2(5.0, 5.0).lerp(Vector2(20.0, 17.0), _up) - cast * 0.5, cast), false, Color(0, 0, 0, lerpf(0.75, 0.34, _up)))
	for unused in 2:
		draw_texture_rect(soft, Rect2(middle + Vector2(1.0, 2.0) - foot * 0.58, foot * 1.16), false, Color(0, 0, 0, 0.85 * (1.0 - _up)))
	draw_set_transform_matrix(_frame())
	draw_texture_rect(_texture, Rect2(Vector2(-_size.x * 0.5, _base - _size.y), _size).grow(_size.x * 0.03 * _up), false, Color.WHITE * (1.12 if near else 1.0))
	if wet and absf(_slosh) > 0.02:
		_draw_tea()


## 茶面斜一下：一邊高、一邊低，亮的那一條跟著走。
func _draw_tea() -> void:
	var unit := _size.x / 320.0
	var top := Vector2(-_size.x * 0.5, _base - _size.y)
	var center := top + Vector2(161, 128) * unit
	var reach := Vector2(116, 40) * unit
	var strength := minf(1.0, absf(_slosh) * 4.0)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in 28:
		var a := TAU * i / 28.0
		points.append(center + Vector2(cos(a) * reach.x, sin(a) * reach.y - cos(a) * _slosh * reach.y * 0.5))
		colors.append(Color(0.24, 0.12, 0.06, strength).lerp(Color(0.13, 0.055, 0.03, strength), 0.5 + 0.5 * sin(a)))
	draw_polygon(points, colors)
	var bright := PackedVector2Array()
	for i in 9:
		var a := PI * (1.15 + 0.07 * i - _slosh * 0.35)
		bright.append(center + Vector2(cos(a) * reach.x * 0.9, sin(a) * reach.y * 0.86 - cos(a) * _slosh * reach.y * 0.5))
	draw_polyline(bright, Color(0.75, 0.52, 0.32, 0.55 * strength), 0.7, true)
