extends Node
## 地圖線的新路線實走（NE-419、NE-423、NE-450、NE-451、NE-452）：在正式關卡裡用真的「跳」與「左右移動」輸入，一階一階走完新路線，
## 確認每一階都站得上去、獎勵真的被撿到、最後能走回地面（不卡在平台邊緣）。裂縫牆用真的開槍打開。
## 用法：godot --headless --fixed-fps 60 --path . res://tools/route_walk_probe.tscn [-- --route=ch3_office_hall]
## 每條路線一行 PASS／FAIL，有失敗以代碼 1 結束。新路線加在 ROUTES：
##   start：起點站立格；steps：[站立格, 要不要跳, 說明, 助跑到第幾欄才起跳（跳過缺口用，可省略）]；reward：拿到後信用點要增加；break_wall：先往右打開裂縫牆（break_left 往左）；
##   level：同一區第二條路線用另一個鍵時寫關卡 id（省略就是鍵）；latch：走完後在門閂那一側拉開這一欄的門閂門，再走 back 回到起點那一側。

const ROUTES := {
	"ch2_ledger_front": {"start": Vector2i(50, 19), "reward": true, "break_wall": true, "steps": [
		[Vector2i(61, 19), false, "裂縫牆後的暗櫃"], [Vector2i(50, 19), false, "走回帳房門前"]]},
	"ch4_factory_approach": {"start": Vector2i(30, 19), "reward": false, "steps": [
		[Vector2i(40, 17), true, "維修架的第一階"], [Vector2i(45, 15), true, "第二階"], [Vector2i(50, 13), true, "守衛頭頂的維修架"],
		[Vector2i(58, 13), false, "走過守衛頭頂"], [Vector2i(64, 19), false, "從維修架右端落到守衛背後"]]},
	"ch1_stall": {"start": Vector2i(28, 19), "reward": true, "steps": [
		[Vector2i(32, 15), true, "凳子堆旁的矮雨棚"], [Vector2i(40, 12), true, "出口頂上的鐵皮棚"],
		[Vector2i(43, 12), false, "野貓角落的信用點"], [Vector2i(46, 19), false, "從棚子右端落回巷口"]]},
	"ch3_office_hall": {"start": Vector2i(47, 19), "reward": true, "steps": [
		[Vector2i(50, 16), true, "右段的矮台"], [Vector2i(44, 13), true, "空調維修廊"],
		[Vector2i(18, 13), false, "維修廊左端的信用點"], [Vector2i(9, 19), false, "從左端落回取件格旁（NE-430 的踏板在 11～13 欄）"]]},
	"ch3_clinic": {"start": Vector2i(93, 19), "reward": true, "break_wall": true, "steps": [
		[Vector2i(101, 19), false, "裂縫牆後的備品間"], [Vector2i(90, 19), false, "走回往門禁大廳的門"]]},
	# NE-456：門閂門擋住的平地（從另一側閂著），先從上層越過、拉開門閂，再從平地走回去。
	"ch3_clinic_latch": {"level": "ch3_clinic", "start": Vector2i(40, 19), "reward": false, "latch": 47, "back": Vector2i(40, 19), "steps": [
		[Vector2i(44, 16), true, "閱覽桌右邊的矮台"], [Vector2i(48, 13), true, "窗前維修道"], [Vector2i(56, 19), false, "從門頂越過、落到工作廊"]]},
	"ch3_showroom_latch": {"level": "ch3_showroom", "start": Vector2i(46, 19), "reward": false, "latch": 53, "back": Vector2i(46, 19), "steps": [
		[Vector2i(50, 16), true, "靜窗旁的矮台"], [Vector2i(55, 13), true, "遮陽簾維修道"], [Vector2i(60, 19), false, "從門頂越過、落到晚窗前"]]},
	# NE-458：港區街道的秘密房挖進路障高台的東側牆面，裂縫牆在牆面上（站在碼頭路往左打）。
	"ch1_street": {"start": Vector2i(185, 51), "reward": true, "break_wall": true, "break_left": true, "steps": [
		[Vector2i(179, 51), false, "高台牆面裡的小房間"], [Vector2i(188, 51), false, "走回碼頭路"]]},
	# NE-460：廣場的維修升降台（升降梯第一次出現）：站上去等它升到頂，跨一步到維修盒的平台。
	"ch3_plaza": {"start": Vector2i(70, 35), "reward": false, "steps": [
		[Vector2i(70, 29), false, "站在升降台上（進區時停在底端）、等它升到頂"], [Vector2i(75, 29), false, "跨到維修盒的平台"]]},
	"ch4_nursing_ward": {"start": Vector2i(33, 19), "reward": true, "steps": [
		[Vector2i(35, 17), true, "收音座左邊的矮台"], [Vector2i(42, 15), true, "靠窗的收音座"],
		[Vector2i(50, 11), true, "備品頂架"], [Vector2i(54, 11), false, "頂架盡頭的信用點"], [Vector2i(58, 19), false, "落回內廊門旁"]]},
	# NE-637：開場的屋頂。照正常走法跳過巷子、下到巷底；早跳會落在對面牆外的支架上；掉進巷子爬得回來。
	"ch1_opening_roof": {"start": Vector2i(9, 23), "reward": true, "steps": [
		[Vector2i(17, 21), true, "冷氣管"], [Vector2i(30, 21), true, "機房旁的踏板"], [Vector2i(38, 19), true, "機房頂"], [Vector2i(47, 23), false, "巷子前"],
		[Vector2i(62, 26), false, "跳過巷子", 51.2], [Vector2i(85, 24), true, "收帳人那頭的冷氣管"], [Vector2i(106, 30), false, "外牆第一段踏板"],
		[Vector2i(112, 34), false, "第二段"], [Vector2i(108, 37), false, "第三段"], [Vector2i(128, 41), false, "排水口"], [Vector2i(140, 41), false, "當舖後門"]]},
	"ch1_opening_roof_ledge": {"level": "ch1_opening_roof", "start": Vector2i(47, 23), "reward": false, "steps": [
		[Vector2i(58, 29), false, "差一點，落在支架上", 49.6], [Vector2i(61, 26), true, "從支架跳上屋頂"]]},
	"ch1_opening_roof_fall": {"level": "ch1_opening_roof", "start": Vector2i(50, 23), "reward": false, "steps": [
		[Vector2i(56, 41), false, "掉進巷子"], [Vector2i(55, 38), true, "踏板"], [Vector2i(53, 35), true, "踏板"], [Vector2i(55, 31), true, "踏板"],
		[Vector2i(53, 27), true, "踏板"], [Vector2i(50, 23), true, "爬回屋頂"]]},
	"ch4_factory_roof": {"start": Vector2i(33, 19), "reward": true, "steps": [
		[Vector2i(38, 15), true, "欄杆後的踏階"], [Vector2i(43, 12), true, "冷卻機維修平台"],
		[Vector2i(46, 12), false, "平台上的信用點"], [Vector2i(51, 19), false, "從平台右端落回屋頂"]]},
}
const STEP_FRAMES := 240

var _failures := 0
var _only := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--route="):
			_only = arg.trim_prefix("--route=")
	_run.call_deferred()


func _run() -> void:
	Story.auto_skip = true
	for level_id: String in ROUTES:
		if _only.is_empty() or _only == level_id:
			await _walk(level_id, ROUTES[level_id])
	print("ROUTE_WALK failures=%d" % _failures)
	await AudioRelease.settle(get_tree())
	get_tree().quit(1 if _failures > 0 else 0)


func _walk(level_id: String, route: Dictionary) -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load("res://data/levels/%s.tres" % str(route.get("level", level_id))) as LevelData)
	add_child(level)
	await _frames(30)
	level._next_story_trigger = level._layout.story_triggers.size()
	# 這是走路線的檢查，不是戰鬥：敵人先移走，免得被打退干擾。
	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	var player: Player = level.player
	player.health.setup(9999, 0.0)
	var tile := float(level._layout.tile_size)
	var start: Vector2i = route["start"]
	player.global_position = Vector2((start.x + 0.5) * tile, (start.y + 1) * tile)
	player.velocity = Vector2.ZERO
	await _frames(20)
	var credits_before := Progression.credits
	if route.get("break_wall", false):
		await _break_wall(level, player, &"aim_left" if route.get("break_left", false) else &"aim_right")
	var ok := true
	for step: Array in route["steps"]:
		if not await _drive(level, step[0], step[1], step[3] if step.size() > 3 else INF):
			_fail("%s：走不到「%s」%s（主角停在 %s，%s，%s）" % [level_id, step[2], step[0], _cell_of(player, tile), player.global_position,
					"站在地上" if player.is_on_floor() else "在空中"])
			ok = false
			break
	if ok and route.has("latch"):
		ok = await _open_latch(level, int(route["latch"]), route["back"])
		if not ok:
			_fail("%s：在第 %d 欄拉不開門閂，或拉開後走不回 %s（主角停在 %s）" % [level_id, route["latch"], route["back"], _cell_of(player, tile)])
	if ok and route.get("reward", false) and Progression.credits <= credits_before:
		_fail("%s：走完路線但信用點沒有增加（%d）" % [level_id, Progression.credits])
		ok = false
	if ok:
		print("PASS %s：%s（信用點 %d → %d）" % [level_id, " → ".join(route["steps"].map(func(s: Array) -> String: return s[2])),
				credits_before, Progression.credits])
	_release_all()
	level.queue_free()
	await _frames(4)


## 往右（break_left 時往左）瞄準連開槍，直到前面的裂縫牆被打破（最多約 6 秒）。
func _break_wall(level: Level, player: Player, aim: StringName) -> void:
	var walls := func() -> int:
		var count := 0
		for node in level.find_children("*", "Breakable", true, false):
			if (node as Breakable).data.look == BreakableData.Look.WALL:
				count += 1
		return count
	var before: int = walls.call()
	AimInput.set_virtual_gamepad(player, true)   # 瞄準跟搖桿走，不跟（不存在的）滑鼠
	_set_input(aim, true)
	for i in 30:
		_set_input(&"shoot", true)
		await _frames(6)
		_set_input(&"shoot", false)
		await _frames(6)
		if walls.call() < before:
			break
	_set_input(aim, false)
	AimInput.set_virtual_gamepad(player, false)


static func _drive(level: Level, cell: Vector2i, jump: bool, takeoff := INF) -> bool:
	var tile := float(level._layout.tile_size)
	var goal := Vector2((cell.x + 0.5) * tile, (cell.y + 1) * tile)
	var player: Player = level.player
	var reached := false
	var hold := 0
	for frame in STEP_FRAMES:
		var offset := goal.x - player.global_position.x
		_set_input(&"move_left", offset < -4.0)
		_set_input(&"move_right", offset > 4.0)
		# 跳：只在站在地上、還比目標低的時候起跳，按到開始往下掉才放（跳滿高度），落地後再按下一次。
		if jump and hold == 0 and player.is_on_floor() and player.global_position.y > goal.y + 2.0 and absf(offset) < 7.0 * tile:
			hold = 1
		elif hold == 0 and player.is_on_floor() and player.global_position.x >= takeoff * tile:
			hold = 1
			takeoff = INF
		elif hold > 0 and hold > 3 and player.velocity.y >= 0.0:
			hold = 0
		elif hold > 0:
			hold += 1
		_set_input(&"jump", hold > 0)
		await level.get_tree().physics_frame
		if frame > 3 and absf(offset) <= 4.0 and player.is_on_floor() and absf(player.global_position.y - goal.y) < 2.0:
			reached = true
			break
	_release_all()
	await level.get_tree().physics_frame
	return reached


## 門閂門：先確認從起點那一側是關著的，走到門閂那一側的門邊按真的互動鍵拉開，再沿平地走回 back。
func _open_latch(level: Level, column: int, back: Vector2i) -> bool:
	var door: Gate
	for node in level.find_children("*", "Gate", true, false):
		if (node as Gate).data.is_latch_door() and (node as Gate).cell.x == column:
			door = node
	if door == null or door.is_open:
		return false
	if not await _drive(level, Vector2i(column + 1, back.y), false):
		return false
	for frame in 30:
		_set_input(&"interact", frame % 10 < 2)
		await get_tree().physics_frame
		if door.is_open:
			break
	_set_input(&"interact", false)
	return door.is_open and await _drive(level, back, false)


func _cell_of(player: Player, tile: float) -> Vector2i:
	return Vector2i(int(player.global_position.x / tile), int(player.global_position.y / tile) - 1)


static func _set_input(action: StringName, active: bool) -> void:
	if active and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not active and Input.is_action_pressed(action):
		Input.action_release(action)


static func _release_all() -> void:
	for action in [&"jump", &"move_left", &"move_right", &"shoot", &"aim_right", &"aim_left"]:
		_set_input(action, false)


func _fail(message: String) -> void:
	_failures += 1
	print("FAIL %s" % message)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
