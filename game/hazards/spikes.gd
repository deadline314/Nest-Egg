class_name Spikes
extends Node2D
## 尖刺：接觸受傷並往上彈開。rect 為像素範圍（尖刺貼在格子底部）。

const DAMAGE := 1
const HEIGHT_RATIO := 0.5
## 一條地刺貼圖大約多寬（像素）。
const STRIP_WIDTH := 48.0
const KNOCKBACK := Vector2(90, -260)

var rect := Rect2()


func setup(p_rect: Rect2) -> void:
	rect = p_rect


func _ready() -> void:
	LightKit.mark_emissive(self)
	position = rect.position
	var height := rect.size.y * HEIGHT_RATIO
	var hitbox := ContactHitbox.new()
	add_child(hitbox)
	hitbox.setup(Combat.Team.ENEMY, DAMAGE, &"spikes", Vector2(rect.size.x - 2.0, height - 2.0),
			Vector2(rect.size.x * 0.5, rect.size.y - height * 0.5))
	hitbox.knockback_override = KNOCKBACK


func _draw() -> void:
	var height := rect.size.y * HEIGHT_RATIO
	var count := maxi(1, roundi(rect.size.x / STRIP_WIDTH))
	var width := rect.size.x / count
	for i in count:
		GearArt.fit(self, &"spikes", Rect2(i * width, rect.size.y - height, width, height + 1.0))
