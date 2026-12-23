class_name ChargedShotData
extends Resource
## 槍的「按住再放開」那一發（NE-593）。WeaponData.charged 有填、而且玩家買了 upgrade 這項技巧才會生效。
## 蓄力那一發本身也是一份 WeaponData（子彈、耗彈、後座、槍口、震動、間隔），開火走同一條路。

## 解鎖它的技巧（data/upgrades 的 id，效果是 GUN_TECHNIQUE）。
@export var upgrade: StringName = &""
@export var shot: WeaponData
## 按住多久才算蓄好（秒）。不能比這把槍的射擊間隔短，不然放開時上一發的間隔還沒過、打不出去。
@export var hold_time: float = 0.56
## 蓄好之後走路的速度倍率。
@export_range(0.1, 1.0) var move_scale: float = 0.55


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if upgrade == &"":
		errors.append("charged/upgrade missing")
	if not is_finite(hold_time) or hold_time < 0.1 or hold_time > 5.0:
		errors.append("charged/hold_time must be finite in 0.1–5")
	if not is_finite(move_scale) or move_scale < 0.1 or move_scale > 1.0:
		errors.append("charged/move_scale outside 0.1–1")
	if shot == null:
		errors.append("charged/shot missing")
	elif shot.charged != null or shot.is_melee():
		errors.append("charged/shot must be a plain gun shot")
	else:
		for problem in shot.validate():
			errors.append("charged/shot " + problem)
	return errors
