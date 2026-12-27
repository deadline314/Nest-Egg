class_name FactoryPress
extends Node2D
## 舊廠的沖壓機（NE-707）：擺設本來就在那裡，這裡只讓壓頭會動。手臂把敵人放上去，壓頭砸下來。

const PROP := &"abandoned_factory__press_machine"
## 圖上（比例）：壓頭那一塊，壓頭上緣露出來的拉桿，砧座的頂面。
const RAM := Rect2(0.372, 0.324, 0.288, 0.22)
const ROD := Rect2(0.455, 0.3, 0.12, 0.03)
const ANVIL := 0.672
const RAISED := -0.09                        ## 平常抬多高、砸下來多低（圖高的比例）
const DOWN := 0.085
const LIES := 12.0                           ## 人躺在砧座上：腳底的位置比砧座低一點
const WAIT := 0.28                           ## 手臂先讓開
const FALL_TIME := 0.09
const HOLD_TIME := 0.4
const RISE_TIME := 0.9
const DAMAGE := 60
const SOURCE := &"factory_press"

var middle := Vector2.ZERO
var _box := Rect2()
var _texture: Texture2D
var _at := RAISED
var _time := 0.0
var _under: Enemy


## 第 column 欄附近的那一台；找不到就記下來，手臂改成把人丟到旁邊。
static func take_over(level: Level, column: float) -> FactoryPress:
	for node: Node in level.get_tree().get_nodes_in_group(PropNode.GROUP):
		var prop := node as PropNode
		if prop.data.id == PROP and absf(prop.global_position.x - column * 16.0) < 32.0:
			var press := FactoryPress.new()
			press._box = Rect2(prop.global_position, prop.data.size)
			press.middle = prop.global_position + prop.data.size * Vector2(RAM.get_center().x, ANVIL) + Vector2(0.0, LIES)
			press._texture = LitTextures.load_texture(prop.data.texture)
			prop.redraw_art("#no_ram", func(image: Image) -> void:
				image.fill_rect(Rect2i(Rect2(RAM.position * Vector2(image.get_size()), RAM.size * Vector2(image.get_size()))), Color(0, 0, 0, 0)))
			level.add_child(press)
			return press
	push_error("[FactoryPress] 第 %.0f 欄找不到 %s，手臂改成把人丟到旁邊。" % [column, PROP])
	return null


func _ready() -> void:
	z_as_relative = false
	z_index = WorldLayers.ABOVE_CHARACTERS
	set_physics_process(false)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func slam(enemy: Enemy) -> void:
	_under = enemy
	_time = -WAIT
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	var before := _time
	_time += delta
	if _time < FALL_TIME:
		_at = lerpf(RAISED, DOWN, pow(maxf(0.0, _time) / FALL_TIME, 2.0))
		if before < 0.0 and _time >= 0.0:
			Sfx.play(&"gate_bar_down", 0.0)
		if is_instance_valid(_under) and not _under.is_dying():
			_under.hang(true)
			_under.global_position = _under.global_position.move_toward(middle, 240.0 * delta)
			_under.velocity = Vector2.ZERO
	elif before < FALL_TIME:
		_at = DOWN
		_hit()
	elif _time > FALL_TIME + HOLD_TIME:
		_at = move_toward(_at, RAISED, (DOWN - RAISED) / RISE_TIME * delta)
		if _at == RAISED:
			set_physics_process(false)
	queue_redraw()


func _hit() -> void:
	Sfx.play_named(&"melee_maul_hit_heavy", 0.0, 0.62)
	Sfx.play(&"gate_clamp_shut", 0.0)
	var at := middle - Vector2(0.0, 6.0)
	Fx.sparks(at, Palette.WHITE, 12, 170.0, 0.3, Vector2.UP)
	for side: float in [-1.0, 1.0]:
		Fx.smoke(at + Vector2(side * 16.0, 4.0), 4, 8.0, 0.8, 22.0, LaunchedBody.DUST)
	Feel.play(&"wall_slam", {"targets": [], "dir": Vector2.DOWN, "origin": at})
	if is_instance_valid(_under) and not _under.is_dying():
		_under.hang(false)
		var info := DamageInfo.create(DAMAGE, Combat.Team.PLAYER, SOURCE, Vector2(40.0, 0.0))
		info.origin = middle - Vector2(20.0, 30.0)
		info.ignore_invulnerability = true
		info.bypass_guard = true
		_under.health.take_damage(info)
	_under = null


func _draw() -> void:
	var size := _texture.get_size()
	var drop := Vector2(0.0, _at * _box.size.y)
	if _at > RAISED:   # 拉桿跟著伸長
		var rod := Rect2(_box.position + ROD.position * _box.size + Vector2(0.0, ROD.size.y * _box.size.y * 0.5), Vector2(ROD.size.x * _box.size.x, 0.0))
		rod.size.y = _box.position.y + RAM.position.y * _box.size.y + drop.y - rod.position.y + 1.0
		if rod.size.y > 0.0:
			draw_texture_rect_region(_texture, rod, Rect2(ROD.position * size, ROD.size * size))
	# 抬起來的時候，上半截縮進橫樑後面：只畫露在外面的部分。
	var hidden := maxf(0.0, -_at)
	var part := Rect2(RAM.position + Vector2(0.0, hidden), RAM.size - Vector2(0.0, hidden))
	draw_texture_rect_region(_texture, Rect2(_box.position + part.position * _box.size + drop, part.size * _box.size), Rect2(part.position * size, part.size * size))
