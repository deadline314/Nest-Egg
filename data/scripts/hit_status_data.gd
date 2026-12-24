class_name HitStatusData
extends Resource
## 打中之後沾在身上的狀態（NE-641）：槍、近戰、身上的改裝共用這一份，怎麼作用由 StatusEffects 決定。

enum Kind { BURN, SHOCK }

@export var kind: Kind = Kind.BURN
@export var seconds: float = 3.0
## 整段時間總共扣多少血，平均分。
@export var damage: int = 0
## 停下來幾秒：燒是停下來拍火，電是機器停住；0＝不停。
@export var stop_time: float = 0.0
## 子彈飛超過多遠就不再附帶（像素）；0＝不限。
@export var reach: float = 0.0
## 被盾擋下時還剩幾成時間；0＝擋下就沒有。
@export_range(0.0, 1.0) var through_guard: float = 0.0
## 電會跳到多遠以內的另一台機器；0＝不跳。
@export var jump: float = 0.0
## 站在雨裡的人也會被電停。
@export var wet_people: bool = false


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if kind < Kind.BURN or kind > Kind.SHOCK:
		errors.append("status/kind unknown")
	for field: String in ["seconds", "stop_time", "reach", "through_guard", "jump"]:
		var value := float(get(field))
		if not is_finite(value) or value < 0.0 or value > {"seconds": 30.0, "stop_time": 5.0, "reach": 4096.0, "through_guard": 1.0, "jump": 512.0}[field]:
			errors.append("status/%s outside its range" % field)
	if seconds <= 0.0 or damage < 0 or damage > 100:
		errors.append("status needs seconds above 0 and damage in 0–100")
	return errors
