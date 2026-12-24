class_name HitScar
extends RefCounted
## 身上中彈的地方留下的樣子（NE-658）：布料往身體裡凹一下再彈回來，子彈留一個小破口；護甲留一道順著彈道的短刮痕。
## 畫在那片圖自己的著色器裡（character_light 的 dent），跟著身體動，不會畫到身體外面。
## ponytail: 每片圖只記得最後一處；要同時留好幾處再改成陣列。

## 布料凹多深、多寬，破口多大；刮痕多長、多寬（世界像素）。
const DEPTH := 2.4
const REACH := 4.5
const TEAR := 0.9
const SCRAPE := Vector2(2.5, 0.5)
const IN_TIME := 0.03
const OUT_TIME := 0.45


static func press_cloth(enemy: Enemy, info: DamageInfo) -> void:
	for node in _place(enemy, info, DEPTH):
		_press(node, info)


static func _press(node: CanvasItem, info: DamageInfo) -> void:
	var size: float = node.get_meta(&"dent_size")
	var tear := TEAR * size if info.is_projectile else 0.0  # 刀子有自己的切口
	var bend := func(amount: float) -> void: node.set_instance_shader_parameter(&"dent_shape", Vector3(REACH * size, tear, amount))
	var tween := node.create_tween()
	node.set_meta(&"dent", tween)
	tween.tween_method(bend, 0.0, 1.0, IN_TIME)
	tween.tween_method(bend, 1.0, 0.0, OUT_TIME).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


static func scrape_armor(enemy: Enemy, info: DamageInfo) -> void:
	if not info.is_projectile:
		return
	for node in _place(enemy, info, 1.0):
		var size: float = node.get_meta(&"dent_size")
		node.set_instance_shader_parameter(&"dent_shape", Vector3(SCRAPE.x * size, -SCRAPE.y * size, 0.0))


## 找出打中哪片圖的哪裡，把位置和方向交給著色器；push 是往身體裡推幾個世界像素。回傳設定好的圖；沒有外形資料就是空的。
static func _place(enemy: Enemy, info: DamageInfo, push: float) -> Array[CanvasItem]:
	var skin := enemy.hurtbox.outline.skin_at(info.contact_point, info.bone) if enemy.hurtbox.outline != null and info.contact_point.is_finite() and not info.over_time else {}
	if skin.is_empty():
		return []
	var nodes: Array[CanvasItem] = [skin["node"]]
	nodes.append_array(skin["also"])
	var way := info.knockback.normalized() if info.knockback != Vector2.ZERO else Vector2(-enemy.facing, 0.0)
	for node in nodes:
		# 再往身體裡一個世界像素，看貼圖上走到哪裡：方向與倍率一起量到。
		var at := BodyOutline.pixel_at(node, info.contact_point)
		var inward := BodyOutline.pixel_at(node, info.contact_point + way) - at
		if node.has_meta(&"dent"):
			(node.get_meta(&"dent") as Tween).kill()
		node.set_meta(&"dent_size", inward.length())
		node.set_instance_shader_parameter(&"dent", Vector4(at.x + inward.x, at.y + inward.y, inward.x * push, inward.y * push))
	return nodes
