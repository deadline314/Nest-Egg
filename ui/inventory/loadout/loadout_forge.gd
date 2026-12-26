class_name LoadoutForge
extends Node2D
## 店裡重鑄一把近戰武器（NE-655）：燒紅 → 敲開 → 再打兩下，樣子在第二下換成新的 → 淬火 → 散熱孔從頭亮到尾。
## 掛在 LoadoutGun 底下，座標就是大圖的像素；換圖由舞台做，這裡只說什麼時候。

signal reshaped
signal finished

const HEAT_UP := 1.2
## 三下鎚子；第一下敲開，第二下換成新的樣子，第三下合起來。
const STRIKES: Array[float] = [1.25, 1.9, 2.4]
const QUENCH := 2.75
const LENGTH := 4.0
const SHAKE := 3.2
const GLOW := "res://art/items/menu/%s_glow.png"
const SOUND := &"forge_blade"

var _t := 0.0
var _at := 0  # 敲到第幾下
var _gun: LoadoutGun
var _sparks := CPUParticles2D.new()
var _steam := ColorRect.new()
var _halo := Sprite2D.new()  # 燒紅的刀照在後面的光
var _glow: Texture2D
var _vents := Vector2.ZERO


func _init(gun: LoadoutGun) -> void:
	_gun = gun
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.explosiveness = 0.96
	_sparks.amount = 34
	_sparks.lifetime = 0.55
	_sparks.local_coords = true
	_sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_sparks.damping_min = 40.0
	_sparks.damping_max = 240.0
	_sparks.direction = Vector2.UP
	_sparks.spread = 74.0
	_sparks.texture = _dot()
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	fade.colors = PackedColorArray([Color(1.0, 0.86, 0.6), Color(1.0, 0.45, 0.14), Color(0.35, 0.05, 0.02, 0.0)])
	_sparks.color_ramp = fade
	var cloud := ShaderMaterial.new()
	cloud.shader = preload("res://ui/inventory/loadout/loadout_steam.gdshader")
	var noise := NoiseTexture2D.new()
	noise.width = 128
	noise.height = 128
	noise.seamless = true
	noise.noise = FastNoiseLite.new()
	(noise.noise as FastNoiseLite).frequency = 0.025
	cloud.set_shader_parameter(&"noise", noise)
	_steam.material = cloud
	_steam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_halo.texture = _dot()
	_halo.show_behind_parent = true
	_halo.modulate = Color(0, 0, 0, 0)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_halo.material = add
	show_behind_parent = false
	add_child(_halo)
	add_child(_steam)
	add_child(_sparks)


func _ready() -> void:
	_place()
	if Sfx.has_sound(SOUND):
		Sfx.play(SOUND, 0.0, 0.0)


static func _dot() -> GradientTexture2D:
	var soft := Gradient.new()
	soft.offsets = PackedFloat32Array([0.0, 0.3, 0.6, 1.0])
	soft.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0)])
	var dot := GradientTexture2D.new()
	dot.gradient = soft
	dot.width = 32
	dot.height = 32
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	return dot


## 兩張大圖的像素數不一樣，全部照圖的長度算，換圖前後大小才一致。
func _place() -> void:
	var size := _gun.size()
	var blade := _gun.span(&"blade")
	_steam.position = Vector2(blade.position.x - size.x * 0.03, blade.get_center().y - size.x * 0.17)
	_steam.size = Vector2(blade.size.x + size.x * 0.06, size.x * 0.19)
	_sparks.gravity = Vector2(0, size.x * 0.9)
	_sparks.initial_velocity_min = size.x * 0.08
	_sparks.initial_velocity_max = size.x * 0.52
	_sparks.emission_rect_extents = Vector2(size.x * 0.025, size.y * 0.12)
	_sparks.scale_amount_max = size.x / 2900.0
	_sparks.scale_amount_min = _sparks.scale_amount_max * 0.3
	_halo.position = blade.get_center()
	_halo.scale = Vector2(blade.size.x * 1.5, blade.size.x * 0.42) / 32.0
	var path := GLOW % _gun.look()
	_glow = load(path) if ResourceLoader.exists(path) else null
	_vents = _gun.vents()


## 鏡頭這一格往下震多少（畫面單位）。
func jolt() -> float:
	if _at == 0:
		return 0.0
	var since := _t - STRIKES[_at - 1]
	return SHAKE * exp(-since * 13.0) * cos(since * 46.0)


func skip() -> void:
	if _at < 2:
		reshaped.emit()
	_t = LENGTH
	_end()


func _process(delta: float) -> void:
	_t += delta
	if _at < STRIKES.size() and _t >= STRIKES[_at]:
		_at += 1
		_strike()
	var heat := smoothstep(0.0, HEAT_UP, _t) if _t < QUENCH else 1.0 - smoothstep(QUENCH, QUENCH + 0.8, _t)
	var flash := exp(-(_t - STRIKES[_at - 1]) * 9.0) if _at > 0 else 0.0
	_gun.heat(heat, flash)
	_halo.modulate = Color(1.0, 0.3, 0.08, heat * 0.12 + flash * 0.1)
	var opened := smoothstep(STRIKES[0], STRIKES[0] + 0.1, _t) * (1.0 - smoothstep(STRIKES[2] - 0.12, STRIKES[2], _t))
	_gun.pry(opened * 0.55)
	var cloud := _steam.material as ShaderMaterial
	cloud.set_shader_parameter(&"clock", _t)
	cloud.set_shader_parameter(&"amount", smoothstep(QUENCH, QUENCH + 0.18, _t) * (1.0 - smoothstep(QUENCH + 0.45, LENGTH, _t)))
	queue_redraw()
	if _t >= LENGTH:
		_end()


func _strike() -> void:
	if _at == 2:
		reshaped.emit()
		_place()
	var blade := _gun.span(&"blade")
	_sparks.position = Vector2(blade.position.x + blade.size.x * [0.12, 0.48, 0.3][_at - 1], blade.get_center().y)
	_sparks.restart()
	if not Sfx.has_sound(SOUND):
		Sfx.play(&"mat_metal", 2.0, 0.04, 0, [0.7, 0.8, 0.92][_at - 1])
		if _at == STRIKES.size():
			get_tree().create_timer(QUENCH - STRIKES[-1]).timeout.connect(Sfx.play.bind(&"steam_burst", -6.0))


## 淬火之後散熱孔從護手往刀尖亮過去，再暗下來。
func _draw() -> void:
	if _glow == null or _t < QUENCH + 0.35 or _vents.y <= 0.0:
		return
	var run := clampf((_t - QUENCH - 0.35) / 0.45, 0.0, 1.0)
	var from := _vents.x * _gun.size().x
	var region := Rect2(from, 0.0, (_vents.y - _vents.x) * _gun.size().x * run, _gun.size().y)
	draw_texture_rect_region(_glow, region, region, Color(1, 1, 1, 1.0 - smoothstep(LENGTH - 0.4, LENGTH, _t)))


func _end() -> void:
	if is_queued_for_deletion():
		return
	set_process(false)
	_gun.heat(0.0, 0.0)
	_gun.pry(0.0)
	queue_free()
	finished.emit()
