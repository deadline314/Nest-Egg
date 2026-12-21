class_name ThornSuite
extends EnemySuiteBase
## 守衛長棘（NE-560）在正式第六章屋頂上的行為：只用走與跑兩段速度、跨得過天線座與屋脊、肩撞往門的方向推、
## 撞上屋脊會跪下露出胸口、玩家離開就回到原位、重試時從滿血重來。

const TILE := 16.0
const FLOOR := 320.0

var _level: Level
var _boss: ThornBoss


func run() -> void:
	await _open()
	_test_spawn()
	await _test_gait_and_post()
	await _test_ridge_crash()
	await _test_shove_push()
	await _test_fall()
	await end_level(_level)
	await _open()
	_test_spawn()  # 門外重試：打到一半的那一場不留下來
	await end_level(_level)


func _open() -> void:
	var fight: Dictionary = {}
	for entry in BossJump.load_fights():
		if entry["id"] == "thorn":
			fight = entry
	check(not fight.is_empty(), "the boss shortcut list has Thorn")
	_level = await start_level(load(str(fight["level"])) as LevelData)
	check(_thorns().is_empty(), "the shipped roof does not place Thorn yet")
	_boss = BossJump.spawn_unplaced(_level, fight) as ThornBoss
	_level.player.health.setup(50, 0.1)
	await physics_frames(4)


func _thorns() -> Array[Node]:
	return _level.get_tree().get_nodes_in_group(&"enemies").filter(func(node: Node) -> bool: return node is ThornBoss)


func _test_spawn() -> void:
	check(_thorns().size() == 1 and _boss.health.current == _boss.health.max_health, "one Thorn stands on the roof at full health")
	check(absf(_boss.global_position.x - 37.5 * TILE) < 1.0 and _boss.is_on_floor(), "he stands at his post (%s)" % _boss.global_position)


func _place(x_tile: float) -> void:
	_level.player.teleport_to(Vector2(x_tile * TILE, FLOOR))
	_level.player.velocity = Vector2.ZERO


## 玩家站到椅子那側：他跑過去，跨過 32 像素高的屋脊；玩家退到門邊：他回到原位。全程沒有停在半蹲的中間速度。
func _test_gait_and_post() -> void:
	_place(25.0)
	check(await wait_state(_boss, &"idle", 240), "Thorn wakes when the player comes near")
	var normal := _boss.data
	_boss.data = normal.duplicate() as EnemyData
	_boss.data.attack_cooldown = 1000.0  # 這一段只看走位，不讓他出手
	_place(57.0)
	var fastest := 0.0
	var between := 0
	var longest := 0
	for goal: float in [57.0, 12.0]:
		_place(goal)
		for i in 900:
			await physics_frames(1)
			var speed := absf(_boss.velocity.x)
			fastest = maxf(fastest, speed)
			between = between + 1 if speed >= 55.0 and speed <= 75.0 else 0
			longest = maxi(longest, between)
			if speed == 0.0 and i > 60 and _boss.is_on_floor():
				break
		if goal == 57.0:
			check(_boss.global_position.x > 49.0 * TILE, "he runs over the ridge after a player near the chair (%s)" % _boss.global_position)
	check(absf(_boss.global_position.x - 37.5 * TILE) < 10.0, "he walks back to his post when the player leaves (%s)" % _boss.global_position)
	check(absf(fastest - 92.0) < 1.0, "his run is 92 px/s (%.1f)" % fastest)
	check(longest <= 6, "he passes through the squatting speeds without staying (%d frames)" % longest)
	_boss.data = normal


## 玩家站在屋脊前面、在他衝出來時離開：他撞上去跪下，胸口打得到，站起來就收起。
func _test_ridge_crash() -> void:
	_boss.global_position = Vector2(41.0 * TILE, FLOOR)
	_place(47.0)
	check(await wait_state(_boss, &"act", 400), "he shoves at a player in reach")
	check(not _boss.is_part_open(&"chest"), "his chest is covered while he charges")
	_place(57.0)
	check(await wait_state(_boss, &"yanked", 120) and _boss.is_part_open(&"chest"), "charging into the ridge drops him to one knee with the chest open")
	check(await wait_state(_boss, &"idle", 200) and not _boss.is_part_open(&"chest"), "the chest is covered again once he stands up")


## 玩家站在他右邊被撞到：扣一點血，往門的方向（左）推開。
func _test_shove_push() -> void:
	_boss.global_position = Vector2(34.0 * TILE, FLOOR)
	_place(39.0)
	var before := _level.player.health.current
	var start := _level.player.global_position.x
	var damaged := false
	for i in 400:
		await physics_frames(1)
		if _level.player.health.current < before:
			damaged = true
			break
	await physics_frames(30)
	check(damaged and _level.player.health.current == before - 1, "a shove costs one point (%d -> %d)" % [before, _level.player.health.current])
	check(_level.player.global_position.x < start - 30.0, "a shove always pushes towards the door (%.0f -> %.0f)" % [start, _level.player.global_position.x])


## 倒下：血條收起，人留在地上，這一場不會因此直接結束章節。
func _test_fall() -> void:
	var closed: Array[bool] = []
	var defeated: Array[bool] = []
	var on_closed := func() -> void: closed.append(true)
	var on_defeated := func(_id: Variant = null) -> void: defeated.append(true)
	EventBus.boss_bar_closed.connect(on_closed)
	EventBus.boss_defeated.connect(on_defeated)
	_boss.hurtbox.receive(lethal())
	await physics_frames(120)
	check(_boss.is_dying() and closed.size() >= 1, "he falls and his health bar closes")
	check(defeated.is_empty(), "his fall does not end the chapter by itself")
	EventBus.boss_bar_closed.disconnect(on_closed)
	EventBus.boss_defeated.disconnect(on_defeated)
