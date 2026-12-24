class_name LiveArcsScenario
extends ThornFightScenario
## 棘的屋頂上會動的電（NE-652）：他站到遠處不動，主角拿熱刃砍天線、砍接線箱，再看召雷前線圈愈跳愈密。
## 用法：python tools/remote_run.py movie --scenario=live_arcs --seconds=22 [-- --scenario=live_arcs --calm --quality=low]
## --measure 不演，只量線圈一直跳（每秒十次，比召雷前還密）比不跳多花幾毫秒；要用真的顯示卡跑。
## --calm 開減少閃光，--low 用低階光影；每一段開始的影片秒數印在輸出裡，剪短片用。

const BLADE := "res://data/weapons/melee/melee_blade.tres"

var _look := Vector2.INF


func _play() -> void:
	var args := OS.get_cmdline_user_args()
	var calm := Settings.get_reduce_flashes()
	var tier := Settings.get_light_quality()
	Settings.set_reduce_flashes(args.has("--calm"))
	if args.has("--low"):
		Settings.set_light_quality(LightQuality.Tier.LOW)
	var thorn := _boss as ThornBoss
	thorn.set_physics_process(false)
	thorn.global_position.x = 70.0 * TILE
	player.health.setup(999, 0.0)
	player.health._guarded_left = 999.0  # 積水通電的傷害紅屏會蓋住要看的電
	player.loadout.select(player.loadout.equip(load(BLADE) as WeaponData))
	if args.has("--measure"):
		await _measure(_prop(&"broadcast_roof__magnet_coil"))
		Settings.set_reduce_flashes(calm)
		Settings.set_light_quality(tier)
		return
	var antenna := thorn.antennas
	await _stand(antenna.foot(2).x - 34.0, antenna.latch_point(2), "antenna")
	await wait(0.8)
	await _cut()
	await wait(1.3)
	await _cut()
	await wait(1.2)
	var box := _prop(&"broadcast_roof__sparking_box")
	await _stand(box.global_position.x - 24.0, box.to_global(box.data.size * Vector2(0.5, 0.3)), "box")
	(box.get_node(^"PropImpact") as PropImpact).stir()
	await wait(0.8)
	await _cut()
	await wait(1.8)
	var coil := _prop(&"broadcast_roof__magnet_coil")
	antenna.set_raised(0, true)
	await _stand(coil.global_position.x + coil.data.size.x + 6.0, coil.global_position, "coil")
	thorn.storm._dimming = true
	thorn.storm._done = false
	thorn.storm.call_down(2.4)
	for i in 210:
		thorn.storm.advance(get_physics_process_delta_time())
		await get_tree().physics_frame
	print("[live_arcs] end %.2f" % (Engine.get_process_frames() / 30.0))
	Settings.set_reduce_flashes(calm)
	Settings.set_light_quality(tier)


## 站到 x，看著 at；鏡頭直接跳過去。
func _stand(x: float, at: Vector2, title: String) -> void:
	_look = at
	player.global_position = Vector2(x, (_boss as ThornBoss).antennas.foot(0).y - 2.0)
	player.velocity = Vector2.ZERO
	await settle(20)
	snap_camera()
	await settle(4)
	print("[live_arcs] %s %.2f" % [title, Engine.get_process_frames() / 30.0])


## 停、跳交替各八輪，取每一格時間的中位數；機器忙的時候兩邊一起慢，差值才可信。
func _measure(coil: PropNode) -> void:
	await _stand(coil.global_position.x + coil.data.size.x + 6.0, coil.global_position, "measure")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var impact := coil.get_node(^"PropImpact") as PropImpact
	var view := get_viewport().get_viewport_rid()
	var frames := {false: [], true: []}
	var gpu := {false: [], true: []}
	for turn in 16:
		var on := turn % 2 == 1
		await wait(0.6)  # 上一輪的餘光退掉
		var next := 0
		var last := Time.get_ticks_usec()
		var until := last + 1500000
		while last < until:
			if on and last >= next:
				impact.crackle()
				if randf() < 0.15:
					PropImpact.strike(coil.global_position, coil.global_position + Vector2(40.0, 60.0), 1.0)  # 會照亮四周的那一種
				next = last + 100000
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			frames[on].append((now - last) / 1000.0)
			gpu[on].append(RenderingServer.viewport_get_measured_render_time_gpu(view))
			last = now
	for on: bool in [false, true]:
		(frames[on] as Array).sort()
		(gpu[on] as Array).sort()
		var count: int = frames[on].size()
		print("[live_arcs] arcs %s: frames %d, median %.2f ms, p95 %.2f ms, gpu median %.2f ms" % ["on" if on else "off", count, frames[on][count / 2], frames[on][int(count * 0.95)], gpu[on][count / 2]])


func _cut() -> void:
	_set_action(&"melee", true)
	await wait(0.05)
	_set_action(&"melee", false)


func _aim_at() -> Vector2:
	return _look if _look.is_finite() else super()


func _prop(id: StringName) -> PropNode:
	for node in get_tree().get_nodes_in_group(PropNode.GROUP):
		if (node as PropNode).data.id == id:
			return node as PropNode
	push_error("[live_arcs] 屋頂上沒有 %s" % id)
	return null
