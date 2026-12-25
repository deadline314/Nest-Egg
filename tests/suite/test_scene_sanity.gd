# changed-test-inputs: data/cutscene/stages/*.json data/cutscene/stage_proportions.json data/cutscene/stage_plates.json
class_name SceneSanitySuite
extends TestSuite
## 場景合理性檢查（NE-210）：SceneAudit 對假地圖要抓得到問題（懸空、陷進地形、梯子太短、起點走不到的平台、
## 兩端梯子不一樣高、演員飄在舞台地板上），然後對全部真實關卡與過場舞台執行：不能有錯誤。


func run() -> void:
	_test_prop_floor()
	_test_scenery_support()
	_test_booth_poster_support()
	_test_standing()
	_test_ladders()
	_test_reachability()
	_test_capability_reachability()
	_test_links()
	_test_stages()
	_test_stage_fit()
	_test_real_levels()
	_test_real_stages()
	preload("res://tests/helpers/stage_plate_checks.gd").run(self)


func _test_booth_poster_support() -> void:
	var data := load("res://data/levels/ch1_booth_alley.tres") as LevelData
	var layout := LevelBuilder.parse(data)
	var entries := data.load_props()
	var dirs := data.environment.prop_dirs()
	var walls := BackWallGeometry.new()
	walls.setup(layout, hash(data.id), data.environment)
	var found := false
	for entry in entries:
		if str(entry["id"]) != "anchor_phone_booth__poster_wall":
			continue
		found = true
		var prop := PropLibrary.find_in(StringName(entry["id"]), dirs)
		var actual: Rect2 = PropPlacement.resolve(entry, prop, layout)["rect"]
		check(ScenerySupport.check_prop(entry, prop, actual, layout, walls, entries, dirs).is_empty(), "the complete booth poster rests on the actual visible facade")
		var old_entry := entry.duplicate()
		# 舊位置的問題是海報上半截伸出牆頂到天空：放在這一欄牆頂下面 2 格（海報 66 像素高，一定伸出去），牆換高換矮都成立。
		var top_row := int(walls.facade_top[int(entry["x"]) / BackWallGeometry.PANEL_TILES] / layout.tile_size)
		old_entry["y"] = top_row + 2
		var old_rect: Rect2 = PropPlacement.resolve(old_entry, prop, layout)["rect"]
		check(ScenerySupport.check_prop(old_entry, prop, old_rect, layout, walls, entries, dirs) == "prop_wall_missing", "the reported old booth poster position extends into sky and is rejected")
	check(found, "the real booth poster is included in the wall support regression")


func _test_prop_floor() -> void:
	var room := _layout(["######", "#....#", "#....#", "#....#", "######", "######"], Vector2i(2, 3))
	room.tile_size = 16
	room.surface_heights = PackedFloat32Array([0, 0, 0, 0, 0, 0])
	var prop := PropData.new()
	prop.size = Vector2(16, 24)
	var placed := PropPlacement.resolve({"id": "test", "x": 2, "ground": true}, prop, room)
	check(not placed.is_empty() and is_equal_approx((placed["rect"] as Rect2).end.y, 64.0), "ground furniture inside a roofed room stands on the floor, not above the ceiling")
	var floating_data := LevelData.new()
	floating_data.id = &"floating_prop_fixture"
	floating_data.height = 12
	floating_data.environment = load("res://data/environment/themes/chapter1.tres")
	floating_data.layout_path = "res://tests/fixtures/scenery_support_map.json"
	check(_codes(SceneAudit.audit(floating_data, LevelBuilder.parse(floating_data))).has("prop_floating"), "fixed-y furniture floating midway up a room is rejected")


func _test_scenery_support() -> void:
	var room := _layout(["######", "#....#", "#....#", "#....#", "######", "######"])
	room.tile_size = 16
	check(ScenerySupport.has_ceiling(room, Rect2(16, 16, 32, 24)), "a pendant touches the underside of the roof")
	check(not ScenerySupport.has_ceiling(room, Rect2(16, 32, 32, 24)), "a pendant suspended in empty air is rejected")
	check(not ScenerySupport.has_ceiling(room, Rect2(0, 16, 32, 24)), "a pendant embedded inside the side wall is rejected")
	check(ScenerySupport.has_ground(room, Rect2(16, 40, 32, 24)), "furniture contacts the visible floor")
	check(not ScenerySupport.has_ground(room, Rect2(16, 56, 32, 24)), "furniture embedded one cell below the floor is rejected")
	var bridge := _layout(["........", "........", "........", "..#..#.."])
	bridge.tile_size = 16
	check(not ScenerySupport.has_ground(bridge, Rect2(32, 24, 64, 24)), "a wide prop cannot balance over a support gap using only its center")
	ScenerySupport._contacts["fixture_two_feet"] = [[0.0, 0.1], [0.9, 1.0]]
	check(ScenerySupport.has_ground(bridge, Rect2(32, 24, 64, 24), &"fixture_two_feet"), "transparent space between two grounded feet does not require a full platform")
	ScenerySupport._contacts.erase("fixture_two_feet")
	ScenerySupport._contacts["fixture_one_foot"] = [[0.0, 0.1]]
	bridge.rows[3] = "..#....."
	check(ScenerySupport.has_ground(bridge, Rect2(32, 24, 64, 24), &"fixture_one_foot") and not ScenerySupport.has_ground(bridge, Rect2(32, 24, 64, 24), &"fixture_one_foot", true), "flipped art also flips the ground contact footprint")
	ScenerySupport._contacts.erase("fixture_one_foot")
	check(not ScenerySupport.has_ground(room, Rect2(16, -8, 48, 72), &"fire_escape"), "a padded canvas bottom on the floor does not mean the actual ladder touches the floor")
	var ladder := PropLibrary.find_in(&"fire_escape", PackedStringArray([PropLibrary.DEFAULT_DIR]))
	var padded: Rect2 = PropPlacement.resolve({"id": "fire_escape", "x": 1, "ground": true}, ladder, room)["rect"]
	check(is_equal_approx(padded.end.y, 82.5) and ScenerySupport.has_ground(room, padded, &"fire_escape"), "ground placement compensates the ladder's 18.5 px transparent bottom margin")
	check(is_equal_approx(padded.position.y + ladder.platform.position.y, 36.5), "a padded prop's collision platform moves with its sprite placement")
	var walls := BackWallGeometry.new()
	walls.support_rects = [Rect2(0, 0, 32, 32), Rect2(32, 0, 32, 16), Rect2(32, 32, 32, 32)]
	check(walls.covers(Rect2(16, 4, 40, 8)), "adjacent facade modules jointly support a wall sign")
	check(not walls.covers(Rect2(16, 4, 40, 24)), "a sign crossing a changing roof height or a wall hole is rejected")
	check(not walls.covers(Rect2(32, 16, 16, 16)), "a decoration in a wall hole has no support")
	var tall := _layout(["........", "........", "........", "........", "........", "........", "........", "........", "........", "........", "........", "........", "########", "########"])
	tall.tile_size = 16
	tall.covered_columns = PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
	tall.surface_heights = PackedFloat32Array([192, 192, 192, 192, 192, 192, 192, 192])
	walls.setup(tall, 123, load("res://data/environment/themes/chapter1.tres"))
	check(not walls.covers(Rect2(16, 0, 32, 16)), "generated facades do not claim the sky above the actual cap as wall")
	check(walls.covers(Rect2(16, 176, 32, 16)), "generated facade basement supports a sign above the floor")
	var cap: Rect2 = walls.modules[0].back()["rect"]
	check(not walls.covers(Rect2(cap.position, Vector2(16, 1))), "transparent sky and antennas above the opaque roof cap do not support a wall sign")
	check(walls.covers(Rect2(Vector2(cap.position.x, cap.end.y - 1), Vector2(16, 1))), "the actual opaque bottom strip of a roof cap provides support")
	# BG-28：屋頂的裂縫裡看到的是同一棟樓往下延伸的牆，不是遠景。
	var cracked := _layout(["........", "........", "........", "........", "........", "........", "........", "........", "........", "........", "###..###", "###..###", "###..###", "########"])
	cracked.tile_size = 16
	cracked.covered_columns = PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
	cracked.surface_heights = PackedFloat32Array([160, 160, 160, 208, 208, 160, 160, 160])
	var crack_walls := BackWallGeometry.new()
	crack_walls.setup(cracked, 123, load("res://data/environment/themes/ch1_rooftop.tres"))
	check(is_equal_approx(crack_walls.ground[0], 160.0) and is_equal_approx(crack_walls.deep[0], 208.0), "a roof crack is deeper than the roof it cuts")
	check(crack_walls.covers(Rect2(50, 166, 12, 40)) and crack_walls.covers(Rect2(66, 166, 12, 40)), "the building wall continues down inside a roof crack")
	# 單向平台不把整棟樓墊到半空中；舊關卡的主題保留跟著平台長高的規則。
	var walkway := _layout(["........", "........", "........", "........", "========", "........", "........", "........", "........", "........", "........", "........", "########", "########"])
	walkway.tile_size = 16
	walkway.covered_columns = PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
	walkway.surface_heights = PackedFloat32Array([64, 64, 64, 64, 64, 64, 64, 64])
	var grounded := BackWallGeometry.new()
	grounded.setup(walkway, 123, load("res://data/environment/themes/ch1_street.tres"))
	check(is_equal_approx(grounded.ground[0], 192.0) and grounded.covers(Rect2(16, 176, 32, 16)), "buildings stand on solid ground under a high walkway")
	var lifted := BackWallGeometry.new()
	lifted.setup(walkway, 123, load("res://data/environment/themes/chapter1.tres"))
	check(is_equal_approx(lifted.ground[0], 64.0) and is_equal_approx(lifted.deep[0], 192.0) and lifted.covers(Rect2(16, 100, 32, 60)),
			"legacy themes keep buildings on walkways, now filled down to the real ground")
	var crate := PropLibrary.find_in(&"crates_stack", PackedStringArray([PropLibrary.DEFAULT_DIR]))
	var invalid: Array[Dictionary] = [{"id": "crates_stack", "x": 2, "y": 3, "support": "prop", "support_id": "absent", "support_x": 2}]
	check(ScenerySupport.check_prop(invalid[0], crate, Rect2(32, 16, 32, 32), room, walls, invalid, PackedStringArray([PropLibrary.DEFAULT_DIR])) == "prop_anchor_missing", "a tabletop prop must name an existing physical support")
	var anchored := {"kind": "sprite", "path": "res://art/environment/props/terminal_holo.png", "pos": [265, 132.36], "scale": 0.205, "support_rect": [258, 216, 116, 4]}
	check(ScenerySupport.stage_anchor_issue(anchored, {}).is_empty(), "a stage terminal sits on the visible table top")
	anchored["pos"] = [306, 141]
	check(ScenerySupport.stage_anchor_issue(anchored, {}) == "stage_prop_floating", "the previous stage terminal floating past the table edge is rejected")
	anchored.erase("support_rect")
	anchored["support_id"] = "absent"
	check(ScenerySupport.stage_anchor_issue(anchored, {}) == "stage_anchor_missing", "a stage prop cannot cite an absent platform")
	var wide := _layout(["####################", "#..................#", "#..................#", "#..................#", "####################", "####################"])
	wide.tile_size = 16
	var dirs := PackedStringArray(["res://data/environment/scene_props/pawnshop_front"])
	var ledger := PropLibrary.find_in(&"pawnshop_front__locked_ledger_box", dirs)
	var furniture: Array[Dictionary] = [{"id": "pawnshop_front__counter_register", "x": 3, "ground": true}, {"id": "pawnshop_front__locked_ledger_box", "x": 4, "ground": true, "dy": -20, "support": "prop", "support_id": "pawnshop_front__counter_register", "support_x": 3, "support_dy": 16}]
	var ledger_rect: Rect2 = PropPlacement.resolve(furniture[1], ledger, wide)["rect"]
	check(ScenerySupport.check_prop(furniture[1], ledger, ledger_rect, wide, walls, furniture, dirs).is_empty(), "a ledger sits on the counter surface below the register's top")
	ledger_rect.position.y -= 16
	check(ScenerySupport.check_prop(furniture[1], ledger, ledger_rect, wide, walls, furniture, dirs) == "prop_anchor_missing", "the top of a register bounding box is not the counter surface")
	furniture[0].erase("ground")
	furniture[0]["y"] = 2
	ledger_rect.position.y += 16
	check(ScenerySupport.check_prop(furniture[1], ledger, ledger_rect, wide, walls, furniture, dirs) == "prop_anchor_missing", "a floating parent cannot provide support for another prop")


# ---------------------------------------------------------------------------
# 假資料
# ---------------------------------------------------------------------------

## 以字串列建一張假地圖：# 實心、= 平台、^ 尖刺，其餘為空氣；起點在 start（格）。
func _layout(rows: Array[String], start := Vector2i(1, 0)) -> LevelLayout:
	var layout := LevelLayout.new()
	layout.rows = PackedStringArray(rows)
	layout.height = rows.size()
	layout.width = rows[0].length()
	layout.has_player_start = true
	layout.player_start = layout.cell_to_feet(start.x, start.y)
	return layout


func _data(id := "fake") -> LevelData:
	var data := LevelData.new()
	data.id = StringName(id)
	return data


func _enemy(size := Vector2(12, 20), gravity := true) -> EnemyData:
	var enemy := EnemyData.new()
	enemy.id = &"fake_enemy"
	enemy.body_size = size
	enemy.uses_gravity = gravity
	return enemy


func _portal(style: String, height: int, id := "p", width := 20) -> PortalData:
	var portal := PortalData.new()
	portal.id = StringName(id)
	portal.style = style
	portal.height = height
	portal.width = width
	return portal


func _spawn(layout: LevelLayout, res: Resource, cell: Vector2i) -> void:
	layout.spawns.append({"resource": res, "position": layout.cell_to_feet(cell.x, cell.y), "cell": cell})


func _codes(issues: Array[Dictionary]) -> PackedStringArray:
	var codes := PackedStringArray()
	for issue in issues:
		codes.append(issue["code"])
	return codes


# ---------------------------------------------------------------------------
# 站得穩、不陷進地形
# ---------------------------------------------------------------------------

func _test_standing() -> void:
	var layout := _layout([
		".........",
		".........",
		".........",
		".........",
		"##...####",
		"##.......",
	], Vector2i(0, 3))
	_spawn(layout, _enemy(), Vector2i(0, 3))   # 站在地面上
	_spawn(layout, _enemy(), Vector2i(3, 3))   # 下面是空的：懸空
	_spawn(layout, _enemy(Vector2(12, 20), false), Vector2i(3, 2))   # 飛行敵人浮著沒關係
	_spawn(layout, _enemy(Vector2(34, 24)), Vector2i(5, 3))   # 寬 34 的身體貼著右邊的牆：擦邊容許，不算陷進
	var issues := SceneAudit.audit(_data(), layout)
	var floating := issues.filter(func(i: Dictionary) -> bool: return i["code"] == "floating")
	check(floating.size() == 1 and str(floating[0]["where"]).contains("(3,3)"), "an enemy over empty air is reported once (%s)" % [_codes(issues)])
	check(not _codes(issues).has("embedded"), "an enemy brushing a wall by a few pixels is not embedded (%s)" % [_codes(issues)])
	var buried := _layout([
		".........",
		".........",
		"..#......",
		"..#......",
		"#########",
	], Vector2i(0, 3))
	_spawn(buried, _enemy(Vector2(40, 20)), Vector2i(1, 3))
	check(_codes(SceneAudit.audit(_data(), buried)).has("embedded"), "a 40 px wide enemy standing against a wall is embedded in it")
	var spikes := _layout(["....", "....", "^^^^"], Vector2i(0, 1))
	_spawn(spikes, _enemy(), Vector2i(2, 1))
	check(_codes(SceneAudit.audit(_data(), spikes)).has("on_hazard"), "standing on spikes is reported")
	var pit_start := _layout(["...", "...", "..."], Vector2i(1, 1))
	check(_codes(SceneAudit.audit(_data(), pit_start)).has("floating"), "a player start over nothing is reported")


# ---------------------------------------------------------------------------
# 梯子與門
# ---------------------------------------------------------------------------

func _test_ladders() -> void:
	var rows: Array[String] = ["########"]
	for i in 11:
		rows.append("#......#")
	rows.append("########")
	var hall := _layout(rows, Vector2i(1, 11))
	_spawn(hall, _portal("ladder", 48, "short"), Vector2i(3, 11))
	_spawn(hall, _portal("ladder", 176, "full"), Vector2i(5, 11))
	var by_code := {}
	for issue in SceneAudit.audit(_data(), hall):
		by_code[issue["code"]] = str(issue["message"])
	check(by_code.has("ladder_short") and str(by_code["ladder_short"]).contains("short"), "a 3 cell ladder in an 11 cell room is reported (%s)" % [by_code])
	var short_count := SceneAudit.audit(_data(), hall).filter(func(i: Dictionary) -> bool: return i["code"] == "ladder_short").size()
	check(short_count == 1, "the ladder that reaches the ceiling is not reported (%d)" % short_count)
	var low_door := _layout(["....", "....", "####"], Vector2i(0, 1))
	_spawn(low_door, _portal("door", 20, "tiny"), Vector2i(2, 1))
	check(_codes(SceneAudit.audit(_data(), low_door)).has("door_small"), "a door lower than the protagonist is reported")
	var tight_door := _layout(["....", "....", "####"], Vector2i(0, 1))
	_spawn(tight_door, _portal("door", 64, "tight"), Vector2i(2, 1))
	check(_codes(SceneAudit.audit(_data(), tight_door)).has("door_small"), "a drawn door that is not a head taller than the protagonist is reported")
	var hidden := _layout(["....", "....", "####"], Vector2i(0, 1))
	_spawn(hidden, _portal("hidden", 44, "hut"), Vector2i(2, 1))
	check(SceneAudit.audit(_data(), hidden).filter(func(i: Dictionary) -> bool: return i["severity"] == SceneAudit.ERROR).is_empty(), "a hidden portal on the ground is fine")
	# 門要開在牆上（BG-143）：拿掉市集替門排的樓，雨棚上的門後面沒有牆、地面的門站在遠處的樓前。
	var bare := (load("res://data/levels/ch2_market.tres") as LevelData).duplicate() as LevelData
	bare.environment = bare.environment.duplicate() as EnvironmentTheme
	bare.environment.buildings = [] as Array[FacadeBuilding]
	var bare_codes := _codes(SceneAudit.audit(bare, LevelBuilder.parse(bare)))
	check(bare_codes.has("door_no_wall") and bare_codes.has("door_far_wall"), "doors without a wall or in front of a far building are reported (%s)" % [bare_codes])
	# 進得去的出入口不能開在釘死的門前面（BG-165）：把街道的當舖門搬到第一扇釘死的門前。
	var street := load("res://data/levels/ch1_street.tres") as LevelData
	var moved := LevelBuilder.parse(street)
	var walls := BackWallGeometry.new()
	walls.setup(moved, hash(street.id), street.environment)
	check(not walls.barred_doors.is_empty(), "the street has doors nobody can open")
	for spawn in moved.spawns:
		if spawn["resource"] is PortalData and (spawn["resource"] as PortalData).id == &"street_home" and not walls.barred_doors.is_empty():
			spawn["position"] = Vector2(walls.barred_doors[0].get_center().x, walls.barred_doors[0].end.y)
	check(_codes(SceneAudit.audit(street, moved)).has("door_barred"), "a way in painted over a barred door is reported")


# ---------------------------------------------------------------------------
# 可達性
# ---------------------------------------------------------------------------

func _test_reachability() -> void:
	var rows: Array[String] = []
	for i in 14:
		rows.append("....................")
	rows[5] = ".......=.........=....."   # 離地面 8 格：跳不上去的平台（連箱子頂也差 6 格）
	rows[12] = "...#................."    # 一格高的箱子：跳得上去
	rows.append("####################")
	rows.append("####################")
	var layout := _layout(rows, Vector2i(1, 13))
	var seen := SceneAudit.reachable_cells(layout)
	check(seen.has(Vector2i(1, 13)), "the start cell itself is reachable")
	check(seen.has(Vector2i(3, 11)), "a 1 cell crate can be climbed")
	check(not seen.has(Vector2i(7, 4)), "a platform 8 cells above the ground cannot be jumped to")
	var island := _layout(["....", "....", "###.", "...."], Vector2i(0, 1))
	check(SceneAudit.reachable_cells(island).size() >= 1, "an island start still reaches its own ledge")
	var floating := _layout(rows, Vector2i(1, 13))
	_spawn(floating, _portal("door", 44, "high"), Vector2i(7, 4))
	check(_codes(SceneAudit.audit(_data(), floating)).has("unreachable"), "a door on an unreachable platform is reported")



## NE298: late geometry annotations validate one real ability; no blanket skip.
func _test_capability_reachability() -> void:
	var tuning := load("res://data/player/player_tuning.tres") as PlayerTuning
	var rows: Array[String] = []
	for y in 32:
		rows.append(".".repeat(24))
	rows[24] = "#".repeat(24)
	rows[16] = "........====............"
	var layout := _layout(rows, Vector2i(2, 23))
	var target := Vector2i(10, 15)
	var targets: Array[Dictionary] = [{"cell": target, "resource": CreditPileData.new()}]
	var data := _data("late_fixture")
	var issues: Array[Dictionary] = []
	var raw := {"10,15": {"ability": "air_jump", "flag": String(Unlocks.flag_of(&"air_jump"))}}
	var valid := SceneAudit._validate_capability_targets(raw, data, layout, targets, tuning, issues)
	check(issues.is_empty() and valid.has(target), "the actual extra-jump flag can describe a real late pickup")
	check(not SceneAudit.reachable_cells(layout).has(target), "an annotated eight-cell ledge remains unreachable before the ability")
	# NE-462：要空中衝刺才到得了的目標（沒有旗標）：一般跳躍到不了、加上衝刺的水平距離到得了；寫錯成多餘欄位會被擋。
	var dash_rows: Array[String] = []
	for y in 32:
		dash_rows.append(".".repeat(30))
	dash_rows[24] = "#".repeat(30)
	dash_rows[20] = "===" + ".".repeat(10) + "===" + ".".repeat(14)
	var dash_layout := _layout(dash_rows, Vector2i(1, 19))
	var dash_target := Vector2i(14, 19)
	var dash_issues: Array[Dictionary] = []
	var dash_valid := SceneAudit._validate_capability_targets({"14,19": {"ability": "dash"}}, data, dash_layout, [{"cell": dash_target, "resource": CreditPileData.new()}], tuning, dash_issues)
	check(dash_issues.is_empty() and dash_valid.get(dash_target) == "dash", "a dash target needs only its ability")
	var dash_bound := SceneAudit._dash_across_bound(tuning, 16)
	check(dash_bound > SceneAudit.JUMP_ACROSS_CELLS, "the real dash tuning adds horizontal reach (%d cells)" % dash_bound)
	SceneAudit._validate_capability_targets({"14,19": {"ability": "dash", "flag": "x"}}, data, dash_layout, [{"cell": dash_target, "resource": CreditPileData.new()}], tuning, dash_issues)
	check(not dash_issues.is_empty(), "a dash target with an extra field is rejected")
	var bound := SceneAudit._air_jump_bound(tuning, layout.tile_size, layout.height)
	check(bound >= 8 and bound <= layout.height, "the finite actual tuning supplies a bounded extra-jump screen")
	check(SceneAudit._reachable_cells(layout, [], bound, true).has(target), "the late ledge passes the bounded post-ability geometry screen")
	for bad in [
		{"10,15": {"ability": "air_jump", "flag": "unknown_flag"}},
		{"10,15": {"ability": "flight", "flag": String(Unlocks.flag_of(&"air_jump"))}},
		{"10,15": {"ability": "air_jump", "flag": String(Unlocks.flag_of(&"air_jump")), "jump": 999}},
		{"": {"ability": "air_jump", "flag": String(Unlocks.flag_of(&"air_jump"))}},
		{"99,15": {"ability": "air_jump", "flag": String(Unlocks.flag_of(&"air_jump"))}},
		{"11,10": {"ability": "air_jump", "flag": String(Unlocks.flag_of(&"air_jump"))}},
		{"010,15": {"ability": "air_jump", "flag": String(Unlocks.flag_of(&"air_jump"))}}]:
		issues.clear()
		var refused := SceneAudit._validate_capability_targets(bad, data, layout, targets, tuning, issues)
		check(refused.is_empty() and _codes(issues).has("capability_target"), "a malformed or unowned late target is rejected: %s" % bad)
	var portal := _portal("door", 56)
	portal.requires_flag = &"different_condition"
	issues.clear()
	var portal_targets: Array[Dictionary] = [{"cell":target, "resource":portal}]
	check(SceneAudit._validate_capability_targets(raw, data, layout, portal_targets, tuning, issues).is_empty() and not issues.is_empty(), "a return door must use the same actual unlock flag")
	var wall_rows := rows.duplicate()
	for y in 24:
		wall_rows[y] = wall_rows[y].substr(0, 6) + "#" + wall_rows[y].substr(7)
	var wall := _layout(wall_rows, Vector2i(2, 23))
	check(not SceneAudit._reachable_cells(wall, [], bound, true).has(target), "an extra jump does not pass through a full-height wall")
	var high_rows: Array[String] = []
	for y in 32:
		high_rows.append(".".repeat(24))
	high_rows[31] = "#".repeat(24)
	high_rows[6] = "........====............"
	var too_high := _layout(high_rows, Vector2i(2, 30))
	check(not SceneAudit._reachable_cells(too_high, [], bound, true).has(Vector2i(10,5)), "an annotation does not grant unlimited jump height")
	var invalid_tuning := tuning.duplicate(true) as PlayerTuning
	invalid_tuning.gravity = 0.0
	check(SceneAudit._air_jump_bound(invalid_tuning, 16, 32) == 0, "invalid gravity cannot produce an unlimited capability bound")
	var low_roof_rows: Array[String] = []
	for y in 16:
		low_roof_rows.append(".".repeat(24))
	low_roof_rows[9] = "#".repeat(24)
	low_roof_rows[12] = "#".repeat(24)
	var low_roof := _layout(low_roof_rows, Vector2i(2,11))
	check(SceneAudit.reachable_cells(low_roof).has(Vector2i(10,11)), "the retained legacy two-cell model accepts its historical corridor diagnostic")
	check(ceili(Player.BODY_SIZE.y / 16.0) == 3 and not SceneAudit._reachable_cells(low_roof, [], bound, true).has(Vector2i(10,11)), "the new late route refuses a ceiling which clips the actual44px body")


# ---------------------------------------------------------------------------
# 出入口連結
# ---------------------------------------------------------------------------

func _test_links() -> void:
	var a := _layout(["....", "....", "####"], Vector2i(0, 1))
	var b := _layout(["....", "....", "####"], Vector2i(0, 1))
	var up := _portal("ladder", 152, "up")
	up.target_level = "res://b"
	up.target_portal = &"down"
	var down := _portal("ladder", 48, "down")
	down.target_level = "res://a"
	down.target_portal = &"up"
	_spawn(a, up, Vector2i(2, 1))
	_spawn(b, down, Vector2i(2, 1))
	var datas := {"res://a": _data("a"), "res://b": _data("b")}
	var layouts := {"res://a": a, "res://b": b}
	check(_codes(SceneAudit.audit_links(datas, layouts)).has("ladder_pair"), "two ladders of different heights are reported as a pair mismatch")
	down.style = "hidden"
	check(SceneAudit.audit_links(datas, layouts).is_empty(), "a ladder paired with a hidden stairwell door is fine")
	up.target_portal = &"nowhere"
	check(_codes(SceneAudit.audit_links(datas, layouts)).has("portal_link"), "a portal whose other end does not exist is an error")


# ---------------------------------------------------------------------------
# 過場舞台
# ---------------------------------------------------------------------------

func _test_stages() -> void:
	var defs := {"room": {"floor": 300}, "bare": {}, "glass": {"floor": 300, "floors": [270]}}
	var resolve := func(id: String) -> Dictionary: return defs.get(id, {})
	var scenes := {
		"good": {"mode": "animated", "steps": [
			{"do": "scene", "id": "room"},
			{"do": "actor", "id": "a", "kind": "rin", "pos": [100, 302], "scale": 3.0},
			{"do": "actor", "id": "b", "kind": "rin", "pos": [200, 310], "pose": "squat", "scale": 3.1},
			{"do": "move", "id": "a", "to": [180, 298]},
		]},
		"floaty": {"mode": "animated", "steps": [
			{"do": "scene", "id": "room"},
			{"do": "actor", "id": "a", "kind": "k", "pos": [100, 250]},
			{"do": "actor", "id": "b", "kind": "k", "pos": [200, 300]},
			{"do": "move", "id": "b", "to": [220, 340]},
			{"do": "pose", "id": "b", "pose": "sit"},
			{"do": "move", "id": "b", "to": [240, 340]},
		]},
		"big_small": {"mode": "animated", "steps": [
			{"do": "scene", "id": "bare"},
			{"do": "actor", "id": "a", "kind": "nurse", "pos": [100, 250], "scale": 2.0},
			{"do": "actor", "id": "b", "kind": "nurse", "pos": [200, 250], "scale": 3.0},
		]},
		"not_animated": {"mode": "radio", "steps": []},
		# 標了 backdrop 的遠景人物（對面樓頂）不踩舞台地面、不算同尺寸；沒標的同一個人仍然要報。
		"far_roof": {"mode": "animated", "steps": [
			{"do": "scene", "id": "room"},
			{"do": "actor", "id": "far", "kind": "rin", "pos": [100, 120], "scale": 0.6, "backdrop": true},
			{"do": "actor", "id": "near", "kind": "rin", "pos": [200, 300], "scale": 3.0},
		]},
		# 玻璃牆後的室內地面登記在 floors：站在那條線上的人不算浮空。
		"two_floors": {"mode": "animated", "steps": [
			{"do": "scene", "id": "glass"},
			{"do": "actor", "id": "inside", "kind": "k", "pos": [100, 271]},
			{"do": "actor", "id": "outside", "kind": "rin", "pos": [300, 301]},
		]},
	}
	var issues := SceneAudit.audit_stages(scenes, resolve)
	var feet := issues.filter(func(i: Dictionary) -> bool: return i["code"] == "stage_feet")
	check(feet.size() == 2, "an actor floating above the floor and one walking below it are reported, not the seated or squatting ones (%d)" % feet.size())
	check(not str(feet).contains("good"), "a scene with feet on the floor is clean")
	check(not str(feet).contains("two_floors"), "actors on a stage's second floor line (behind the glass) are not floating")
	check(not str(issues).contains("far_roof"), "a declared backdrop figure on a far roof is neither floating nor off-scale")
	var spread := issues.filter(func(i: Dictionary) -> bool: return i["code"] == "stage_scale")
	check(spread.size() == 1 and str(spread[0]["where"]).contains("nurse"), "two nurses at scale 2.0 and 3.0 on one stage are reported")
	var transport := {"supported_dead": {"mode":"animated","steps":[
		{"do":"scene","id":"room"},
		{"do":"actor","id":"patient","kind":"egret","pos":[100,240],"pose":"dead"},
		{"do":"move","id":"patient","to":[150,230],"pose":"dead","then":"dead"},
		{"do":"actor","id":"standing","kind":"rin","pos":[200,250],"pose":"idle"},
		{"do":"move","id":"standing","to":[220,340],"pose":"walk","then":"idle"},
	]}}
	var transported := SceneAudit.audit_stages(transport,resolve)
	var transported_feet := transported.filter(func(i:Dictionary)->bool:return i["code"]=="stage_feet")
	check(transported_feet.size()==2 and not str(transported_feet).contains("patient"),"正式dead臥姿搬移不被當直立腳底，同場idle/walk離地仍維持原兩項錯誤")
	# 躺在升起的擔架上：宣告了支撐物就量到支撐面（擔架位置 + surface），擔架升降時跟著量；沒宣告支撐面的道具要報出來
	defs["ward"] = {"floor": 300, "layers": [{"id": "cot", "pos": [100, 240], "surface": 4}, {"id": "crate", "pos": [300, 280]}]}
	var cot_scenes := {"cot": {"mode": "animated", "steps": [
		{"do": "scene", "id": "ward"},
		{"do": "actor", "id": "patient", "kind": "egret", "pos": [100, 300], "pose": "lie_hurt"},
		{"do": "move", "id": "patient", "to": [110, 250], "pose": "lie_pillow", "then": "lie_pillow", "rests_on": "cot"},
		{"do": "prop_move", "id": "cot", "to": [140, 238]},
		{"do": "prop_move", "id": "cot", "to": [140, 200]},
		{"do": "move", "id": "patient", "to": [150, 300], "pose": "lie_hurt", "then": "lie_hurt"},
		{"do": "move", "id": "sitter", "to": [300, 270], "rests_on": "crate"},
	]}}
	var on_cot := SceneAudit.audit_stages(cot_scenes, resolve)
	var cot_feet := on_cot.filter(func(i: Dictionary) -> bool: return i["code"] == "stage_feet")
	check(cot_feet.size() == 1 and str(cot_feet).contains("cot 移動後") and str(cot_feet).contains("y=250"),
			"a patient resting on a raised cot is measured to its mattress, and only the lift that leaves her behind is reported (%s)" % str(cot_feet))
	check(on_cot.filter(func(i: Dictionary) -> bool: return i["code"] == "stage_support").size() == 1, "rests_on a prop without a declared surface is reported")


# ---------------------------------------------------------------------------
# 真實資料
# ---------------------------------------------------------------------------

## ST-10：舞台物件尺寸相對演員的範圍、家具落地、坐要有座位、站著不和同一層的家具重疊。
func _test_stage_fit() -> void:
	check(StageFitAudit.validate_table().is_empty(), "the stage proportion table is valid: %s" % ", ".join(StageFitAudit.validate_table()))
	# 演員縮放 2.0：舞台上的 H = 58 × 2 = 116。桌子 0.43H ≈ 50、櫃檯 1.0H 太高、板凳 0.27H ≈ 31。
	var def := {"floor": 300, "furniture": [
		{"id": "table", "kind": "table", "rect": [100, 250, 60, 50]},
		{"id": "tall_counter", "kind": "counter", "rect": [200, 184, 80, 116]},
		{"id": "hover_stool", "kind": "seat", "rect": [300, 239, 30, 31]},
		{"id": "bench", "kind": "seat", "rect": [400, 269, 40, 31], "plane": "actor"},
		{"id": "giant", "kind": "counter", "rect": [500, 100, 40, 200], "exempt": "刻意誇張的招牌櫃"},
		{"id": "broken", "kind": "table", "rect": [1, 2]},
	]}
	var issues := StageFitAudit.furniture_issues("cafe", def, 2.0)
	var codes := _codes(issues)
	check(not str(issues).contains("cafe／table"), "a table at 0.43H standing on the floor is fine")
	check(codes.has("stage_furniture_size") and str(issues).contains("tall_counter"), "a counter as tall as the actor is reported with its stage and name")
	check(codes.has("stage_furniture_floating") and str(issues).contains("hover_stool"), "a stool hovering 30 px above the floor is reported")
	check(not str(issues).contains("giant"), "an exempt prop keeps the floor check but skips the size check")
	check(codes.has("stage_fit_invalid") and str(issues).contains("broken"), "a furniture entry without a usable rect is reported, not crashed on")
	# 坐：在板凳上可以；空地上坐著要報；腳比座面高也要報。
	check(StageFitAudit.contact_issues("s", "cafe", def, "凜", "sit", Vector2(420, 290), 2.0).is_empty(), "sitting over a registered seat is fine")
	var floor_sit := StageFitAudit.contact_issues("s", "cafe", def, "凜", "sit", Vector2(600, 300), 2.0)
	check(_codes(floor_sit).has("stage_sit_unsupported") and str(floor_sit).contains("s／cafe"), "sitting on thin air names the scene and stage")
	check(_codes(StageFitAudit.contact_issues("s", "cafe", def, "凜", "sit", Vector2(420, 260), 2.0)).has("stage_sit_unsupported"), "feet above the seat surface are not sitting on it")
	# 站：和同一層的板凳重疊要報；背景的桌子不算；蹲不算。
	check(_codes(StageFitAudit.contact_issues("s", "cafe", def, "凜", "idle", Vector2(420, 300), 2.0)).has("stage_actor_overlap"), "standing inside a bench on the actors' plane is reported")
	check(StageFitAudit.contact_issues("s", "cafe", def, "凜", "idle", Vector2(130, 300), 2.0).is_empty(), "standing in front of a background table is fine")
	check(StageFitAudit.contact_issues("s", "cafe", def, "凜", "squat", Vector2(420, 300), 2.0).is_empty(), "squatting poses are not overlap-checked")
	check(StageFitAudit.contact_issues("s", "old", {}, "凜", "sit", Vector2(0, 0), 2.0).is_empty(), "legacy stages without a floor line are skipped")
	# 擺設：沒登記種類、超出比例、扣掉吊鍊後的本體。
	check(_codes(StageFitAudit.prop_issues("cafe", "no_such_stage_prop", 20.0)).has("stage_prop_unclassified"), "an unclassified stage prop is reported")
	check(StageFitAudit.prop_issues("ch1_dawn_noodle_stall", "dawn_noodle_stall__hanging_lantern", 33.0).is_empty(), "the noodle stall lantern body is inside the lantern range")
	check(_codes(StageFitAudit.prop_issues("ch1_dawn_noodle_stall", "dawn_noodle_stall__hanging_lantern", 33.0 * 2.5)).has("stage_prop_proportion"), "a lantern 2.5 times larger is out of proportion")
	# 整條路：過場步驟裡坐在空地上會被 audit_stages 抓到。
	var scenes := {"sit_air": {"mode": "animated", "steps": [
		{"do": "scene", "id": "cafe"},
		{"do": "actor", "id": "rin", "kind": "rin", "pos": [600, 300], "scale": 2.0, "pose": "sit"},
	]}}
	var resolve := func(_id: String) -> Dictionary: return def
	check(_codes(SceneAudit.audit_stages(scenes, resolve)).has("stage_sit_unsupported"), "audit_stages runs the contact check on cutscene steps")


func _test_real_levels() -> void:
	var paths := SceneAudit.level_paths()
	check(paths.size() >= 10, "every level under data/levels is audited (%d)" % paths.size())
	var datas: Dictionary = {}
	var layouts: Dictionary = {}
	for path in paths:
		var data := load(path) as LevelData
		check(data != null, "level loads: %s" % path)
		if data == null:
			continue
		datas[path] = data
		layouts[path] = LevelBuilder.parse(data)
		if data.id == &"level_01":
			var escapes := 0
			for entry in data.load_props():
				if entry["id"] == "fire_escape":
					var prop := PropLibrary.find_in(&"fire_escape", data.environment.prop_dirs())
					if prop != null and prop.platform.has_area():
						escapes += 1
			check(escapes == 2, "both relocated fire escapes retain their interactive landing platforms")
		var split := SceneAudit.split(SceneAudit.audit(data, layouts[path]))
		for issue: Dictionary in split["errors"]:
			check(false, "scene sanity: %s" % SceneAudit.describe(issue))
		check(split["errors"].is_empty(), "%s has no scene sanity errors" % path.get_file())
		for issue: Dictionary in split["warnings"]:
			check(false, "scene sanity warning (reviewed warnings are marked in the data): %s" % SceneAudit.describe(issue))
	var links := SceneAudit.split(SceneAudit.audit_links(datas, layouts))
	for issue: Dictionary in links["errors"] + links["warnings"]:
		check(false, "scene link: %s" % SceneAudit.describe(issue))
	check(links["errors"].is_empty() and links["warnings"].is_empty(), "portal pairs across all levels are consistent")


func _test_real_stages() -> void:
	for id in StageLibrary.ids():
		var definition := StageLibrary.definition(id)
		for layer: Dictionary in definition.get("layers", []):
			check(ScenerySupport.stage_anchor_issue(layer, definition).is_empty(), "authored stage prop contacts its actual support: %s %s" % [id, layer.get("path", layer.get("kind", ""))])
	var issues := SceneAudit.audit_stages(Story.audit_data()["scenes"], StageLibrary.definition)
	# 舞台上補的擺設（ST-10）：大小要等於擺設的世界尺寸 × 演員縮放，底邊落在地面線上或標明支撐。
	var stall := StageLibrary.definition(&"ch1_dawn_noodle_stall")
	check(SceneAudit.stage_prop_issues("ch1_dawn_noodle_stall", stall, 1.7).is_empty(),
			"the noodle stall's props match the actors' scale and stand on the floor: %s" % [SceneAudit.stage_prop_issues("ch1_dawn_noodle_stall", stall, 1.7)])
	# 燈籠與攤車畫在立繪裡（BG-117），舞台上補的擺設只剩桌子：拿它驗「畫太大」。
	var oversized := stall.duplicate(true)
	for layer: Dictionary in oversized["layers"]:
		if str(layer.get("path", "")).contains("noodle_bowls_table"):
			layer["scale"] = float(layer["scale"]) * 2.5
	var oversized_issues := SceneAudit.stage_prop_issues("ch1_dawn_noodle_stall", oversized, 1.7)
	check(oversized_issues.size() >= 1 and oversized_issues[0]["code"] == "stage_prop_scale", "a table drawn 2.5 times too large is reported: %s" % [oversized_issues])
	var lifted := stall.duplicate(true)
	for layer: Dictionary in lifted["layers"]:
		if str(layer.get("path", "")).contains("noodle_bowls_table"):
			(layer["pos"] as Array)[1] = float(layer["pos"][1]) - 40.0
	var lifted_issues := SceneAudit.stage_prop_issues("ch1_dawn_noodle_stall", lifted, 1.7)
	check(lifted_issues.size() == 1 and lifted_issues[0]["code"] == "stage_prop_floating", "a table hovering above the stage floor is reported: %s" % [lifted_issues])
	var roof := StageLibrary.definition(&"ch2_rooftop_tea")
	check(SceneAudit.stage_prop_issues("ch2_rooftop_tea", roof, 2.2).is_empty(),
			"the cropped tea set uses the five measured rooftop furnishings")
	var missing_support := roof.duplicate(true)
	for layer: Dictionary in missing_support["layers"]:
		if layer.get("id") == "rin_roof_cup":
			layer["furniture_ref"] = "missing"
	check(_codes(SceneAudit.stage_prop_issues("ch2_rooftop_tea", missing_support, 2.2)).has("stage_furniture_reference"),
			"a cropped cup with an unknown furniture reference is still audited")
	for issue in issues:
		check(false, "stage sanity: %s" % SceneAudit.describe(issue))
	check(issues.is_empty(), "every animated scene keeps actors on the stage floor and the same size")
