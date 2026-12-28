class_name WaistLantern
extends Node2D
## 凜借走的燈籠（NE-614 第五章）：掛在腰後，跟著走路晃，真的照得到旁邊。吹熄的時候拿到嘴邊吹一口氣；過一陣子燈芯自己又燒起來。

const ART := preload("res://art/props/bian_carry/lantern.png")
const TALL := 12.0
## 木把扣在腰帶上：離骨盆多遠（面向右）。
const BELT := Vector2(-3.4, -5.0)
## 拿到臉前面多遠。
const MOUTH := Vector2(10.0, 3.0)
const REACH := 66.0
const ENERGY := 1.5
const LIT := Color(1.08, 0.9, 0.68)
const DARK := Color(0.36, 0.35, 0.37)
const RAISE := 0.2
const PUFF_AT := 0.27
const LOWER := 0.42
const DONE := 0.62
const HAND: StringName = &"back"
## 在前手和身體之間。
const LAYER := 5

var lit := true
var _player: Player
var _lamp: Sprite2D
var _light: PointLight2D
var _glow := 1.0
var _swing := 0.0
var _speed := 0.0
var _blowing := -1.0


static func lamp_sprite() -> Sprite2D:
	var lamp := Sprite2D.new()
	lamp.texture = ART
	lamp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	lamp.scale = Vector2.ONE * TALL / ART.get_height()
	lamp.offset = Vector2(0.0, ART.get_height() * 0.465)   # 原點在木把
	LightKit.mark_emissive(lamp)
	lamp.modulate = LIT
	var flame := Sprite2D.new()   # 紙透出來的火光；吹熄就沒有
	flame.name = "Flame"
	flame.texture = LightKit.soft_texture()
	flame.scale = Vector2(6.5, 9.0) / flame.texture.get_size() / lamp.scale
	flame.position.y = ART.get_height() * 0.6
	flame.material = LightKit.additive_emissive_material()
	flame.self_modulate = Color(1.0, 0.72, 0.36, 0.26)
	lamp.add_child(flame)
	return lamp


static func hang_on(player: Player) -> WaistLantern:
	var lantern := WaistLantern.new()
	lantern._player = player
	player.add_child(lantern)
	return lantern


func _ready() -> void:
	name = "WaistLantern"
	process_priority = 60   # 排在骨架之後
	process_physics_priority = 60
	z_index = LAYER
	_lamp = lamp_sprite()
	add_child(_lamp)
	_light = LightKit.create_point_light(HaulPorter.LANTERN_COLOR, REACH, ENERGY)
	add_child(_light)


func blow() -> void:
	_blowing = 0.0


func light() -> void:
	if not lit:
		lit = true
		Sfx.play(&"flame", -14.0)


func _physics_process(delta: float) -> void:
	var rig: CharacterRig = (_player._visual as PlayerVisual).rig
	if rig == null or not rig.has_bone(&"hip"):
		return
	var side := float(_player.facing)
	var push := clampf(-_player.velocity.x * 0.0035, -0.6, 0.6) + clampf(_player.velocity.y * 0.0006, -0.2, 0.2) * side
	_speed += ((push - _swing) * 90.0 - _speed * 7.0) * delta
	_swing += _speed * delta
	var belt := rig.bone(&"hip").global_position + Vector2(BELT.x * side, BELT.y)
	var at := belt
	if _blowing >= 0.0:
		var before := _blowing
		_blowing += delta
		var up := smoothstep(0.0, RAISE, _blowing) * (1.0 - smoothstep(LOWER, DONE, _blowing))
		at = belt.lerp(rig.bone(&"head").global_position + Vector2(MOUTH.x * side, MOUTH.y), up)
		rig.place_hand(HAND, at, Vector2(side, -0.2).angle(), up)
		var palm := rig.hand_contact_global(HAND)
		if palm.is_finite():
			at = at.lerp(palm, up)
		if before < PUFF_AT and _blowing >= PUFF_AT:
			lit = false
			Sfx.play(&"brush_cloth", -10.0)
			Fx.smoke(at + Vector2(0.0, TALL * 0.2), 2, 5.0, 0.7, 24.0, Color(0.62, 0.62, 0.64, 0.4))
		if _blowing >= DONE:
			_blowing = -1.0
	_glow = move_toward(_glow, 1.0 if lit else 0.0, delta * (2.2 if lit else 9.0))
	_lamp.global_position = at
	_lamp.rotation = _swing
	_lamp.modulate = DARK.lerp(LIT, _glow)
	(_lamp.get_node(^"Flame") as Sprite2D).modulate.a = _glow
	_light.global_position = at + Vector2(0.0, TALL * 0.7).rotated(_swing)
	_light.energy = ENERGY * _glow * (0.96 + 0.04 * sin(Time.get_ticks_msec() * 0.011))
