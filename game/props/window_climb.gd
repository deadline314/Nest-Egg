class_name WindowClimb
extends Node2D
## 從窗戶翻過去（BG-165）：手撐著窗框、一腳踩上窗台、彎腰鑽進去；從另一頭過來就倒著做。原點是地面中點，由 Portal 擺放。

const CLIMB_SECONDS := 0.62
const TELL := 0.8
const OUT_SECONDS := 0.7
## 踩上窗台以後身體往裡面去：暗到幾成、淡掉多少。
const INSIDE := Color(0.32, 0.36, 0.45, 0.0)
const FOOT_SPREAD := 5.0

var _portal: Portal


static func create(portal: Portal) -> WindowClimb:
	var climb := WindowClimb.new()
	climb.name = "WindowClimb"
	climb._portal = portal
	return climb


func _sill() -> float:
	return _portal._opening.end.y


# --- DoorAct 問的 ---------------------------------------------------------

## 撐在窗框靠她那一側、離窗台一截的地方。
func act_grip() -> Vector2:
	var opening := _portal._opening
	return to_global(Vector2(opening.position.x + 1.0, lerpf(opening.position.y, opening.end.y, 0.45)))


func act_side() -> int:
	return -1


func act_seconds() -> float:
	return 0.35


func act_work(t: float) -> void:
	_portal.act_work(t)


func act_pull(amount: float) -> void:
	_portal.act_pull(amount)


func act_through() -> Vector2:
	return Vector2(0.95, to_global(_portal._opening.get_center()).x)


func act_cancel() -> void:
	_portal.act_cancel()


func act_leave(player: Player, t: float) -> bool:
	_climb(player, t / CLIMB_SECONDS)
	return t >= CLIMB_SECONDS * TELL


func act_arrive(player: Player, t: float) -> float:
	_climb(player, 1.0 - t)
	return NAN


func act_release(player: Player) -> void:
	player.show_lower(0.0)
	player._visual.modulate = Color.WHITE


func arrive(player: Player) -> DoorAct:
	return DoorAct.arrive(self, player, OUT_SECONDS)


## t：0 站在窗前，0.35 前腳踩上窗台，0.75 整個人蹲在窗台上，1 在裡面看不見了。
func _climb(player: Player, t: float) -> void:
	t = clampf(t, 0.0, 1.0)
	var sill := _sill()
	player.facing = 1
	player.show_lower(sill * smoothstep(0.3, 0.75, t))
	player._visual.modulate = Color.WHITE.lerp(INSIDE, smoothstep(0.55, 0.95, t))
	var rig := (player._visual as PlayerVisual).rig
	if rig == null:
		return
	var bent := smoothstep(0.1, 0.6, t)
	rig.bow(0.8 * bent, -0.2 * bent, 9.0 * bent + 9.0 * smoothstep(0.4, 0.75, t))
	var ground := player.global_position
	for foot: Array in [[&"front", 0.0, 0.35], [&"back", 0.45, 0.78]]:
		var up := smoothstep(foot[1], foot[2], t)
		var x := FOOT_SPREAD if foot[0] == &"front" else -FOOT_SPREAD
		rig.place_foot(foot[0], ground + Vector2(x, sill * up - sin(up * PI) * 5.0 - 3.0), 0.0)
	var opening := _portal._opening
	var grip := to_global(Vector2(opening.end.x - 1.0, lerpf(opening.position.y, opening.end.y, 0.4)))
	var shoulder := rig.bone(&"arm_front_upper").global_position
	rig.place_hand(&"front", shoulder + (grip - shoulder).limit_length(rig.arm_length(&"front") - 1.6), 0.0, bent * (1.0 - smoothstep(0.85, 1.0, t)), null, 0.2)
