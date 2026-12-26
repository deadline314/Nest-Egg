class_name MeleeFx
extends RefCounted
## 近戰的特效配方（命中、揮擊瞬間、終結技）：依招式資料的 impact_fx 分三種——
## slash 斬擊（火花與小星芒）、pierce 刺擊（細長的火花）、crush 重擊（較大的火花；錘頭砸到地面時另有裂開的地面，見 SlamFx）。
## 全部只呼叫 Fx 的共用特效，數量與亮度吃 Fx 的克制係數，不配置新節點。

const KINDS: PackedStringArray = ["slash", "pierce", "crush"]


## 命中：at 是命中位置，direction 是揮擊方向，heavy 是重擊（硬直以上），share 是火花留幾成（砍進肉裡幾乎沒有火花）。
## marked：這把武器另外留下自己的痕跡（MeleeMark），火花減半、不加星芒，讓痕跡看得清楚。
static func hit(at: Vector2, direction: Vector2, color: Color, kind: StringName, heavy: bool, share := 1.0, marked := false) -> void:
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector2.RIGHT
	if marked:
		Fx.sparks(at, color, ceili(3 * share), 280.0, 0.2, dir, 0.6 if kind == &"pierce" else 1.4, 240.0)
		return
	match kind:
		&"crush":
			Fx.sparks(at, color, ceili((11 if heavy else 8) * share), 260.0, 0.3, dir, 1.5, 320.0)
			Fx.flare(at, color, 26.0, 0.09)
		&"pierce":
			Fx.sparks(at, color, ceili(6 * share), 340.0, 0.22, dir, 0.6, 80.0)
			Fx.flare(at, color, 16.0, 0.07)
		_:
			Fx.sparks(at, color, ceili(7 * share), 260.0, 0.25, dir, 1.7, 260.0)
			Fx.flare(at, color, 22.0 if heavy else 15.0, 0.08)


## 揮擊的瞬間（命中與否都會播）：鞭子甩到頂端的爆響。origin 是身體中心。
static func swing(origin: Vector2, direction: Vector2, reach: float, color: Color, lash: bool) -> void:
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector2.RIGHT
	if lash:
		crack(origin + dir * reach, dir, color)


## 鞭梢炸一聲：揮空時在最遠的地方，重抽打中時在他身上。
static func crack(at: Vector2, dir: Vector2, color: Color) -> void:
	Fx.flare(at, color, 20.0, 0.09)
	Fx.sparks(at, color, 4, 200.0, 0.2, dir, 1.0, 0.0)


## 終結技：沿著交叉的兩刀噴出去的火花與星芒。
static func finisher(target: Vector2, color: Color) -> void:
	Fx.flare(target, Palette.WHITE, 36.0, 0.12)
	for cut: Vector2 in [Vector2(1.0, 0.85), Vector2(-1.0, 0.85), Vector2(1.0, -0.85), Vector2(-1.0, -0.85)]:
		Fx.sparks(target, color, 5, 380.0, 0.26, cut.normalized(), 0.28, 120.0)
