extends PartReaction
## 靠它撐在上面的東西壞了：掉下來，砸到下面的人；落地就摔爛。
## 怎麼掉是牠自己的 wreck（art/creatures/<id>.json），這裡的 wreck 寫和平常被打死有什麼不同：
## 井道蝙蝠機剩一邊翅膀在拍，斜著滑下去；探照無人機先往壞的那一側沉；吊軌砲先剩一個夾子掛著晃。


func _begin(info: DamageInfo) -> void:
	_finish()
	enemy.fall_apart.call_deferred(rule.get("wreck", {}), info)


func _tick(_delta: float) -> void:
	pass
