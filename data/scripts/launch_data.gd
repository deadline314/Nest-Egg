class_name LaunchData
extends Resource
## 把人轟飛的力道（NE-593）：子彈（ProjectileSpec.launch）帶著它，被打中的敵人就整個人飛出去。
## 擊退本身傷害不高，威力來自撞上牆、撞上別人與摔下去。飛行的規則在 LaunchedBody。

## 飛出去的速度與往上抬的速度（像素／秒）。
@export var speed: float = 430.0
@export var lift: float = 150.0
## 撞牆、撞到別人、摔下去各受多少傷害；摔超過 fall_height 像素才算摔傷。
@export var wall_damage: int = 5
@export var body_damage: int = 4
@export var fall_damage: int = 4
@export var fall_height: float = 72.0
## 撞到別人之後，自己剩多少速度；被撞的人用這個速度飛出去。
@export_range(0.0, 1.0) var pass_on: float = 0.7
## 沒有倒下的人落地後站不起來多久（秒）。
@export var down_time: float = 1.1
## 轟不飛的人（重裝、頭目）：後退的速度、停頓多久，以及隔多久才會再被打斷一次（秒）。
@export var shove_speed: float = 190.0
@export var shove_time: float = 0.45
@export var shove_interval: float = 6.0


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for field: String in ["speed", "lift", "fall_height", "down_time", "shove_speed", "shove_time", "shove_interval"]:
		var value := float(get(field))
		if not is_finite(value) or value < 0.0 or value > 2000.0:
			errors.append("launch/%s must be finite in 0–2000" % field)
	for field: String in ["wall_damage", "body_damage", "fall_damage"]:
		if int(get(field)) < 0 or int(get(field)) > 1000:
			errors.append("launch/%s outside 0–1000" % field)
	if not is_finite(pass_on) or pass_on < 0.0 or pass_on > 1.0:
		errors.append("launch/pass_on outside 0–1")
	return errors
