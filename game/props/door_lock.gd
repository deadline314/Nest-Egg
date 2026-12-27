class_name DoorLock
extends Node2D
## 掛在門上的鎖頭（BG-165）：拉門、被打到就晃；挨一槍或一刀就斷，掉在地上。原點是鎖環勾住的地方。
## 只有真的打得斷的門才掛這個，玩家看到鎖頭就知道有辦法。

signal snapped

const TEXTURE := "res://art/environment/scene_props/door_parts/door_parts__padlock.png"
## 鎖頭多高（世界像素），鎖環勾點在圖上的哪裡（比例）；打得到的範圍比圖大一點。
const HEIGHT := 8.0
const HOOK := Vector2(0.5, 0.1)
const REACH := 3.0
const FALL := 520.0

var broken := false
var _sprite: Sprite2D
var _kick: SwayKick


func _ready() -> void:
	var texture := RigLibrary.optional_texture(TEXTURE)
	if texture == null:
		push_error("[DoorLock] 找不到鎖頭的圖：%s" % TEXTURE)
		return
	_sprite = Sprite2D.new()
	_sprite.texture = texture
	_sprite.centered = false
	_sprite.scale = Vector2.ONE * HEIGHT / texture.get_height()
	_sprite.offset = -HOOK * texture.get_size()
	add_child(_sprite)
	var area := (_sprite.transform * _sprite.get_rect()).grow(REACH)
	_kick = SwayKick.attach(self, [_sprite], area, 1.0)
	_kick.swing_from(self, Vector2.ZERO, HEIGHT)


## 拉門的力道帶著它甩。
func tug(amount: float) -> void:
	if not broken and _kick != null:
		_kick.push(amount)


## 子彈、刀碰到（SwayKick.touch 呼叫）。
func grazed(at: Vector2, along: Vector2, _blade := false) -> void:
	if broken:
		return
	Fx.sparks(at, Color(1.0, 0.86, 0.6), 7, 150.0, 0.25, -along.normalized(), 1.4)
	Sfx.play(&"chain_snap", -4.0, 0.05)
	EventBus.world_noise.emit(global_position, 0.6)
	_drop(signf(along.x))
	snap()


## 斷掉（讀檔時直接不見）。
func snap(instant := false) -> void:
	broken = true
	if _kick != null:
		_kick.collision_layer = 0
		_kick.set_process(false)
	if instant:
		hide()
	snapped.emit()


## 掉到門前的地上，彈一下躺平。
func _drop(side: float) -> void:
	if _sprite == null:
		return
	var floor_y := float(get_meta(&"floor_y", global_position.y + 20.0)) - HEIGHT * 0.3
	var drop := maxf(floor_y - global_position.y, 1.0)
	var fall := sqrt(2.0 * drop / FALL)
	var tween := create_tween()
	tween.tween_property(self, ^"global_position:y", floor_y, fall).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(self, ^"global_position:x", global_position.x + side * 5.0, fall)
	tween.parallel().tween_property(self, ^"rotation", side * 1.2, fall)
	tween.tween_callback(Sfx.play.bind(&"impact_metal", -10.0, 0.1))
	tween.tween_property(self, ^"global_position:y", floor_y - 3.0, 0.08).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, ^"global_position:y", floor_y, 0.08).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(self, ^"rotation", side * PI * 0.5, 0.08)
