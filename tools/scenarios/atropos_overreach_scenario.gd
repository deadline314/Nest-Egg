class_name AtroposOverreachScenario
extends ScenarioBase
## NE-557：裁的突刺撲空與清掃帶，在正式的第四章清掃工作廊拍。
## 1. 他出突刺時玩家用真的衝刺鍵往後閃：他撲空往前踉蹌、胸口亮橙色，一發子彈打胸口。
## 2. 玩家站在白線另一側引他突刺過來：他停在白線上，白線生效掃到他、倒地。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=atropos_overreach

const LEVEL := "res://data/levels/ch4_factory_cleaning.tres"
const SHOT := "res://data/projectiles/pistol_shot.tres"
const TILE := 16.0


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	AimInput.set_virtual_gamepad(player, true)
	level._next_story_trigger = level._layout.story_triggers.size()
	var boss: PatternBoss
	var lane: FactorySweepLane
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is PatternBoss and (node as Enemy).data.id == &"atropos":
			boss = node
	for node in level.find_children("*", "FactorySweepLane", true, false):
		if (node.get(&"_profile") as MechanismData).id == &"ch4_arena_lower_sweep":
			lane = node
	if boss == null or lane == null:
		failures += 1
		push_error("[AtroposOverreachScenario] %s 找不到裁或下層白線（裁 %s、白線 %s）" % [LEVEL, boss, lane])
		await finish()
		return
	var floor_y := boss.global_position.y

	# 一、撲空：玩家站在他前面四格，他出突刺時往後衝刺閃開。
	player.global_position = Vector2(boss.global_position.x - 4.0 * TILE, floor_y)
	snap_camera()
	boss.call(&"_wake")
	await _until(func() -> bool: return boss.fsm.is_in(&"idle"), 6.0)
	await _lunge(boss)
	await wait(0.45)
	capture("NE-557-1-windup")
	await _until(func() -> bool: return boss.fsm.is_in(&"act"), 2.0)
	Input.action_press(&"move_left")
	Input.action_press(&"dash")
	await wait(0.05)
	Input.action_release(&"dash")
	await wait(0.18)
	Input.action_release(&"move_left")
	capture("NE-557-2-lunge")
	await _until(func() -> bool: return not boss.fsm.is_in(&"act"), 2.0)
	var missed: bool = boss.fsm.is_in(&"yanked") and boss.get(&"_stagger_pose") == &"whiff"
	await wait(0.25)
	capture("NE-557-3-overreach")
	var chest := _part(boss, &"chest")
	var before := boss.health.current
	boss.health.damaged.connect(func(info: DamageInfo) -> void: print("ATROPOS hit part=%s amount=%d weak=%s" % [info.part, info.amount, info.weak_hit]))

	if chest != null:
		ProjectilePool.spawn(load(SHOT) as ProjectileSpec, player.global_position + Vector2(10.0, -30.0), Vector2.RIGHT, Combat.Team.PLAYER)
	await _until(func() -> bool: return boss.health.current < before, 0.4)
	capture("NE-557-4-chest-hit")
	print("ATROPOS whiff: missed=%s chest_open=%s health %d -> %d player=%d" % [missed, boss.is_part_open(&"chest"), before, boss.health.current, player.health.current])
	if not missed:
		failures += 1
		push_error("[AtroposOverreachScenario] 閃開後裁應該撲空失衡")

	# 二、清掃帶：玩家站在白線左邊，他從右邊突刺過來停在白線上，白線生效掃到他。
	await _until(func() -> bool: return boss.fsm.is_in(&"idle"), 3.0)
	var lane_x := lane.global_position.x
	boss.global_position.x = lane_x + 10.0 * TILE
	boss.velocity = Vector2.ZERO
	player.global_position = Vector2(lane_x - 10.0 * TILE, floor_y)
	player.velocity = Vector2.ZERO
	snap_camera()
	await _until(func() -> bool: return lane.get(&"_state") == FactorySweepLane.State.RECOVERING, 8.0)
	await _until(func() -> bool: return lane.get(&"_state") == FactorySweepLane.State.WARNING, 8.0)
	await _lunge(boss)
	await wait(0.1)
	capture("NE-557-5-lure")
	await _until(func() -> bool: return lane.get(&"_state") == FactorySweepLane.State.LIVE, 3.0)
	before = boss.health.current
	await wait(0.05)
	capture("NE-557-6-swept")
	await wait(0.3)
	capture("NE-557-7-down")
	var swept: bool = boss.health.current < before and boss.fsm.is_in(&"yanked")
	print("ATROPOS sweep: boss_x=%.0f lane=[%.0f,%.0f] health %d -> %d state=%s pose=%s" % [boss.global_position.x, lane_x - 6.0 * TILE, lane_x + 6.0 * TILE, before, boss.health.current, boss.fsm.current, boss.get(&"_stagger_pose")])
	if not swept:
		failures += 1
		push_error("[AtroposOverreachScenario] 白線生效時裁在線上，應該受傷倒地")
	await finish()


func _lunge(boss: PatternBoss) -> void:
	boss.facing = 1 if player.global_position.x > boss.global_position.x else -1
	boss.set(&"_move_id", &"lane_lunge")
	# 他可能正在預兆轟炸（同一個狀態不會重新進入），換成突刺時把那輪的落點收掉。
	boss.set(&"_marks", PackedVector2Array())
	boss.fsm.transition(&"windup")


func _until(done: Callable, limit: float) -> void:
	var left := limit
	while left > 0.0 and not done.call():
		await get_tree().physics_frame
		left -= 1.0 / Engine.physics_ticks_per_second


func _part(boss: PatternBoss, id: StringName) -> Hurtbox:
	for box: Hurtbox in boss.hurtbox.parts:
		if box.part_id == id:
			return box
	return null
