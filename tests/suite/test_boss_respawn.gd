class_name BossRespawnSuite
extends TestSuite
## 頭目戰前的存檔點（NE-461）：每場頭目戰入口前有電話亭、重生點不在頭目的注意範圍裡、頭目後面的亭子在頭目倒下前鎖著。
## 先掃所有戰役關卡（BossRespawnAudit），再用三個故意放錯的反例確認檢查抓得到，最後在真的倉庫裡死一次，
## 確認登記的是門口那座、不是隔牆後面那座，鎖著的亭子不能撥、頭目倒下後亮起來。

const WAREHOUSE := "res://data/levels/ch1_warehouse.tres"
const CLEANING := "res://data/levels/ch4_factory_cleaning.tres"
const DOG_FLAG := &"watchdog_defeated"


func run() -> void:
	_test_campaign()
	_test_controls()
	await _test_warehouse_registration()


func _test_campaign() -> void:
	var result := BossRespawnAudit.run()
	var bosses := PackedStringArray()
	for row: Dictionary in result["rows"]:
		bosses.append(String(row["boss"]))
	print("[BossRespawn]\n" + BossRespawnAudit.format(result))
	for id in ["watchdog", "ch1_inspector", "yong", "janus", "atropos"]:
		check(bosses.has(id), "the audit covers %s (%s)" % [id, bosses])
	check((result["problems"] as Array).is_empty(), "every boss fight has a booth before its arena and none inside or past it:\n%s" % BossRespawnAudit.format(result))


## 反例：拿掉鎖、把亭子搬進地盤、拿走工作廊入口的亭子，各自要被抓到。
func _test_controls() -> void:
	var warehouse := load(WAREHOUSE) as LevelData
	var layout := LevelBuilder.parse(warehouse)
	var locks := Checkpoint.locks_from_layout(warehouse.load_layout_value("locked_checkpoints"), layout, warehouse.id)
	check(locks.size() == 1 and locks.values()[0] == DOG_FLAG, "the gate-hall booth waits for the watchdog (%s)" % locks)
	var none: Array[Dictionary] = []
	check(_codes(BossRespawnAudit.audit_area(warehouse, layout, {}, none)).has("booth_past_boss"), "an unlocked booth behind the watchdog is caught")
	var crowded := LevelBuilder.parse(warehouse)
	crowded.checkpoints.append(crowded.cell_to_feet(50, 48))
	check(_codes(BossRespawnAudit.audit_area(warehouse, crowded, locks, none)).has("booth_in_notice"), "a booth inside the watchdog's reach is caught")
	var cleaning := load(CLEANING) as LevelData
	var bare := LevelBuilder.parse(cleaning)
	bare.checkpoints.clear()
	check(_codes(BossRespawnAudit.audit_area(cleaning, bare, {}, none)).has("no_booth_before"), "a boss area with no booth before it is caught")


func _codes(result: Dictionary) -> PackedStringArray:
	var codes := PackedStringArray()
	for problem: Dictionary in result["problems"]:
		codes.append(problem["code"])
	return codes


## 真的倉庫：第一次死在看門狗旁邊登記門口那座；隔牆後那座沒通電、不能撥，頭目倒下的旗標成立後亮起。
func _test_warehouse_registration() -> void:
	var level := await start_level(load(WAREHOUSE) as LevelData)
	var booths: Array[Checkpoint] = []
	for node in level.find_children("*", "Checkpoint", true, false):
		booths.append(node as Checkpoint)
	booths.sort_custom(func(a: Checkpoint, b: Checkpoint) -> bool: return a.position.x < b.position.x)
	check(booths.size() == 2, "the warehouse has the door booth and the gate-hall booth (%d)" % booths.size())
	if booths.size() == 2:
		var door := booths[0]
		var gate := booths[1]
		check(door.is_powered() and not gate.is_powered(), "only the door booth is powered while the watchdog is up")
		level.player.global_position = gate.global_position + Vector2(-Checkpoint.STAND_DISTANCE, 0)
		await physics_frames(4)
		check(not gate.interaction_available() and not gate.start_call(level.player), "the gate-hall booth cannot be dialed before the watchdog falls")
		level.player.global_position = Vector2(58.5 * 16.0, door.global_position.y)
		GameState.clear_checkpoint()
		check(level._register_nearest_checkpoint() and GameState.checkpoint_position.distance_to(door.global_position) < 1.0,
				"dying at the watchdog registers the door booth (%s)" % GameState.checkpoint_position)
		GameState.set_flag(DOG_FLAG, true, false)
		await frames(2)
		check(gate.is_powered(), "the gate-hall booth powers on once the watchdog is down")
		GameState.clear_checkpoint()
		level.player.global_position = Vector2(120.0 * 16.0, door.global_position.y)
		check(level._register_nearest_checkpoint() and GameState.checkpoint_position.distance_to(gate.global_position) < 1.0,
				"after the watchdog, a death at the flood pit registers the gate-hall booth")
	await end_level(level)
