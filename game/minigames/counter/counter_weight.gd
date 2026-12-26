class_name CounterWeight
extends Node2D
## 櫃台上拿得起來的東西（茶杯、印章、鈴）。原點是底面的中心：放在哪裡就壓在哪裡。

const RISE := 15.0

## 圖佔的範圍（自己的座標）。
var box := Rect2(-20, -40, 40, 50)
## 手正停在它上面。
var near := false
var _texture: Texture2D
var _base := 0.0
var _up := 0.0
var _goal := 0.0
var _sound := &""


## base：底面的半高，和寬度的比例；圖的下緣在底面中心再往下這麼多。
func setup(texture: Texture2D, width: float, base: float, p_sound: StringName) -> void:
	_texture = texture
	_sound = p_sound
	_base = width * base
	if texture != null:
		var size := Vector2(width, width * texture.get_height() / texture.get_width())
		box = Rect2(Vector2(-width * 0.5, _base - size.y), size)


func lift(up: bool) -> void:
	_goal = 1.0 if up else 0.0


func sound() -> void:
	Sfx.play(&"equip_heavy", -20.0)
	if _sound != &"":
		Sfx.play(_sound, -16.0)


func gap_to(at: Vector2) -> float:
	var inside := box.grow(-4.0)
	inside.position += global_position
	return at.distance_to(at.clamp(inside.position, inside.end))


func _process(delta: float) -> void:
	_up = lerpf(_up, _goal, 1.0 - exp(-(16.0 if _goal > 0.0 else 26.0) * delta))
	queue_redraw()


func _draw() -> void:
	if _texture == null:
		return
	var soft := LightKit.soft_texture()
	var spread := Vector2(box.size.x * (1.25 + 0.25 * _up), box.size.x * (0.62 + 0.12 * _up))
	draw_texture_rect(soft, Rect2(Vector2(5.0 + 9.0 * _up, 4.0 + 7.0 * _up) - spread * 0.5, spread), false, Color(0, 0, 0, 0.85 - 0.35 * _up))
	draw_texture_rect(soft, Rect2(Vector2(1.0 + 8.0 * _up, 1.0 + 6.0 * _up) - spread * 0.42, spread * 0.84), false, Color(0, 0, 0, 0.8 * (1.0 - _up)))
	var grown := box.grow(box.size.x * 0.03 * _up)
	grown.position.y -= RISE * _up
	draw_texture_rect(_texture, grown, false, Color.WHITE.lightened(0.0) * (1.12 if near else 1.0))
