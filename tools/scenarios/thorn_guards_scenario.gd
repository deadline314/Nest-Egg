class_name ThornGuardsScenario
extends ThornFightScenario
## 棘叫人上樓（NE-560 第 4 步）：打到剩一半多一點，他轉頭按住領口、樓梯口的燈亮起，兩名保全從牆外爬上來、翻過屋脊；
## 之後玩家把他們引到雷圈裡。錄法和 thorn_fight 相同。--shots 另外存幾張截圖；--watch 站在樓梯旁看完整個進場。

var _shots := false
var _watch := false


func _play() -> void:
	var thorn := _boss as ThornBoss
	_shots = "--shots" in OS.get_cmdline_user_args()
	player.health.setup(60, 0.6)
	thorn._storm_wait = 1000.0
	_beat = "enter"
	_watch = "--watch" in OS.get_cmdline_user_args()
	await _go(20.0)
	await _until(&"idle", 3.0)
	if _watch:
		player.teleport_to(Vector2(44.5 * TILE, 240.0))  # 站在側道右端往樓梯看
		thorn.global_position = Vector2(41.0 * TILE, 320.0)
	_beat = "hit"
	thorn.health.current = roundi(thorn.health.max_health * 0.56)
	while thorn.phase == 0:
		_shoot()
		await _hold(0.14)
	_beat = "call"
	while thorn.current_move() != &"guards":
		await get_tree().physics_frame
	await _shot(0.45, "call")
	for i in 14:
		await _shot(0.5, "climb_%02d" % i)
	_beat = "storm"
	if _watch:
		return
	await _go(30.0)
	thorn._storm_wait = 0.0
	await _until(&"act", 14.0)
	for i in 10:
		await _shot(0.45, "storm_%02d" % i)


func _aim_at() -> Vector2:
	return Vector2(56.0 * TILE, 270.0) if _watch and _beat == "call" else super._aim_at()


func _shot(after: float, shot: String) -> void:
	await _hold(after)
	if _shots:
		await capture(shot)
