class_name SpilledWater
extends LiveWater
## 機器漏在地上的一灘水（NE-649）：慢慢攤開，過一陣子乾掉。平常踩過去沒事；通電時站在裡面的人不分敵我都會觸電。

const GROW_SECONDS := 0.7
const FADE_SECONDS := 1.6

var _age := 0.0
var _lasts := 0.0


static func spill(parent: Node, at: Vector2, p_width: float, seconds: float, damage: int, enemy_damage: int) -> SpilledWater:
	var water := SpilledWater.new()
	water._lasts = seconds
	water.z_index = WorldLayers.ENTITY_BEHIND
	water.scale.x = 0.05
	parent.add_child(water)
	water.global_position = at
	water.setup(p_width, damage, &"live_cable")
	water.hit_enemies.damage = enemy_damage
	return water


## 再淋到一次：從現在起重新算。
func top_up(seconds: float) -> void:
	_lasts = maxf(_lasts, _age + seconds)


## 提早開始乾。
func dry_up() -> void:
	_lasts = minf(_lasts, _age + FADE_SECONDS)


func _process(delta: float) -> void:
	super(delta)
	_age += delta
	scale.x = clampf(_age / GROW_SECONDS, 0.05, 1.0)
	modulate.a = 1.0 if is_live() else clampf((_lasts - _age) / FADE_SECONDS, 0.0, 1.0)
	if _age >= _lasts and not is_live():
		queue_free()
