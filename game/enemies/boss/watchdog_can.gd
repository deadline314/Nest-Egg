class_name WatchdogCan
extends Node2D
## 倉庫地上的空罐（NE-650）：看門狗瞎了之後，風把它吹倒，牠先聽到，衝過去一口咬扁。原點在罐底的地面。

enum State { STANDING, FALLING, BITTEN, FLAT }

const ART := "res://art/props/watchdog/can_%s.png"
const HEIGHT := 13.0
const FALL_TIME := 0.34
## 倒下去之後彈一下、晃幾下。
const ROCK := 0.22
const ROCK_TIME := 0.6
## 咬在嘴裡多久才掉下來。
const IN_MOUTH := 0.8
## 咬住的地方在罐子中間，不是罐底。
const HELD_BELOW := 4.0
const DROP_PULL := 620.0
## 牠擋在前面，罐子在牠的影子裡：演出時從牆縫漏一點光到地上。
const GLINT := Color(0.72, 0.82, 0.95)
const GLINT_ENERGY := 1.1
const GLINT_RADIUS := 46.0
const GLINT_IN := 0.4

var state := State.STANDING
var _standing: Texture2D
var _flat: Texture2D
var _time := 0.0
var _side := 1.0
var _mouth := Callable()
## 咬扁之後離地多高、掉多快。
var _lift := 0.0
var _speed := 0.0
var _glint: PointLight2D


func _init() -> void:
	z_index = WorldLayers.CHARACTERS_BOTTOM - 1


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_standing = LitTextures.load_texture(ART % "standing")
	_flat = LitTextures.load_texture(ART % "flat")
	set_physics_process(false)


## 地上那一點光慢慢亮起來。
func light_up() -> void:
	if _glint != null:
		return
	_glint = LightKit.create_point_light(GLINT, GLINT_RADIUS, 0.0, false, false)
	_glint.position = Vector2(0.0, -20.0)
	add_child(_glint)
	create_tween().tween_property(_glint, "energy", GLINT_ENERGY, GLINT_IN)


## 被風吹倒，往 side 那一邊倒。
func tip(side: float) -> void:
	if state != State.STANDING:
		return
	state = State.FALLING
	_side = side
	_time = 0.0
	set_physics_process(true)


## 被咬住：mouth 回傳嘴在哪裡（世界座標）。
func bite(mouth: Callable) -> void:
	state = State.BITTEN
	_mouth = mouth
	_time = 0.0
	_speed = 0.0
	z_index = WorldLayers.CHARACTERS_TOP
	set_physics_process(true)


## 直接是扁的，躺在地上。
func flatten() -> void:
	state = State.FLAT
	_lift = 0.0
	if _glint != null:
		_glint.queue_free()
		_glint = null
	z_index = WorldLayers.CHARACTERS_BOTTOM - 1
	set_physics_process(false)
	queue_redraw()


func _physics_process(delta: float) -> void:
	_time += delta
	match state:
		State.FALLING:
			if _time > FALL_TIME + ROCK_TIME:
				set_physics_process(false)
		State.BITTEN:
			if _time < IN_MOUTH:
				var at: Vector2 = _mouth.call()
				_lift = maxf(0.0, global_position.y - at.y - HELD_BELOW)
				global_position.x = at.x
			else:
				_speed += DROP_PULL * delta
				_lift -= _speed * delta
				if _lift <= 0.0:
					Sfx.play(&"can_tip", -8.0, 0.06, 0, 0.85)
					flatten()
	queue_redraw()


func _angle() -> float:
	if state == State.STANDING:
		return 0.0
	if _time < FALL_TIME:
		return _side * PI * 0.5 * pow(_time / FALL_TIME, 2.4)
	var rest := clampf((_time - FALL_TIME) / ROCK_TIME, 0.0, 1.0)
	return _side * (PI * 0.5 - ROCK * absf(sin(rest * PI * 3.0)) * (1.0 - rest))


func _draw() -> void:
	var squashed := state == State.BITTEN or state == State.FLAT
	var picture := _flat if squashed else _standing
	if picture == null:
		return
	var size := picture.get_size() * HEIGHT / float(_standing.get_height())
	if squashed:
		draw_texture_rect(picture, Rect2(Vector2(-size.x * 0.5, -_lift - size.y), size), false)
		return
	# 以倒下去那一側的底邊為軸。
	draw_set_transform(Vector2(_side * size.x * 0.5, 0.0), _angle())
	draw_texture_rect(picture, Rect2(Vector2(-size.x * 0.5 - _side * size.x * 0.5, -size.y), size), false)
	draw_set_transform(Vector2.ZERO)
