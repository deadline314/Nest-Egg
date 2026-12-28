class_name PropsSuite
extends TestSuite
## 可破壞物與環境機關（NE-30）：破壞與掉落、油桶爆炸、開關與閘門、升降梯、電力與熄燈、檢查點還原。

## 地圖與字元對照也給截圖工具使用（tools/screenshot.gd 的 props 情境）。
const MAP_PATH := "res://tests/fixtures/props_map.json"
const CRATE_PATH := "res://data/props/crate.tres"
const BARREL_PATH := "res://data/props/barrel.tres"
const GLASS_PATH := "res://data/props/glass_wall.tres"
const LIFT_PATH := "res://data/props/lift.tres"
const GATE_PATH := "res://data/props/gate_a.tres"
const SWITCH_PATH := "res://data/props/switch_a.tres"
const POWER_PATH := "res://data/props/power_switch.tres"
const GRUNT_PATH := "res://data/enemies/grunt.tres"
const SUSPENDED_PATH := "res://data/props/suspended_crate.tres"
const SUSPENDED_MAP := "res://tests/fixtures/suspended_map.json"
const VALVE_PATH := "res://data/props/steam_valve.tres"
const VALVE_MAP := "res://tests/fixtures/steam_valve_map.json"
const LAMP_MAP := "res://tests/fixtures/shootable_lamp_map.json"
const CABLE_PATH := "res://data/props/live_cable.tres"
const CABLE_MAP := "res://tests/fixtures/live_cable_map.json"
const CONVEYOR_PATH := "res://data/props/conveyor.tres"
const CONVEYOR_MAP := "res://tests/fixtures/conveyor_map.json"
const RADIO_PATH := "res://data/props/decoy_radio.tres"
const RADIO_MAP := "res://tests/fixtures/decoy_radio_map.json"
const WALKWAY_PATH := "res://data/props/crumbling_walkway.tres"
const WALKWAY_MAP := "res://tests/fixtures/crumbling_walkway_map.json"
const HIDING_PATH := "res://data/props/hiding_spot.tres"
const HIDING_MAP := "res://tests/fixtures/hiding_spot_map.json"
const LATCH_PATH := "res://data/props/latch_door.tres"
const LATCH_MAP := "res://tests/fixtures/latch_door_map.json"
const PUZZLE_MAP := "res://tests/fixtures/puzzle_room_map.json"


func run() -> void:
	_test_data()
	_test_caption()
	_test_breakable_cues()
	_test_mechanism_translations()
	await _test_fixture_states()
	await _test_breakables()
	await _test_barrel_explosion()
	await _test_switch_and_gate()
	await _test_lift()
	await _test_power_and_lighting()
	await _test_checkpoint_restore()
	await _test_suspended_load()
	await _test_steam_valve()
	await _test_shootable_lamp()
	await _test_live_cable()
	await _test_conveyor()
	await _test_belt_cargo()
	await _test_decoy_radio()
	await _test_crumbling_walkway()
	await _test_hiding_spot()
	await _test_latch_door()
	await _test_latch_door_persists()
	await _test_latch_door_main_routes()
	await _test_doors()
	await _test_weapon_grant()
	_test_weapon_grant_marker()
	_test_line_hidden_until_open()
	_test_guard_pierce()
	await _test_weapon_grant_main_routes()
	await _test_puzzle_room()
	_test_mechanic_placements()
	await _test_hazard_avoidance()
	await _test_steam_blocks_sight()
	await _test_crate_cover()
	await _test_staged_entrance()
	_test_patched_umbrella()
	await _test_drink_machine()


func _test_mechanism_translations() -> void:
	var legacy := MechanismData.new()
	legacy.hint = "舊提示"
	check(legacy.hint_for("ja") == "舊提示" and legacy.start_text_for("en").is_empty(),
		"legacy hints fall back to source and silent events stay silent")
	legacy.localized_hints["en"] = "Fallback"
	check(legacy.hint_for("ja") == "Fallback" and legacy.hint_for("zh") == "舊提示",
		"an absent Japanese translation falls back to English while Chinese uses its source")
	var warehouse := load("res://data/props/ch1_enc_warehouse_walkway.tres") as MechanismData
	for language: String in ["en", "ja"]:
		var warning := str(warehouse.localized_start_text.get(language, ""))
		check(warning not in ["", warehouse.start_text] and warehouse.start_text_for(language) == warning,
			"warehouse encounter has a localized warning in " + language)


## Formal views follow real health/power/motion; presentation cannot change collision or restoration.
func _test_fixture_states() -> void:
	for look: int in FixtureArt.BREAKABLE_BODIES:
		var id := FixtureArt.breakable_body(look)
		check(FixtureArt.missing_parts(FixtureArt.body_parts(id)).is_empty(), "all destructible states are packaged: %s" % id)
	for kind: int in FixtureArt.MECHANISM_PARTS:
		check(FixtureArt.missing_parts(FixtureArt.MECHANISM_PARTS[kind]).is_empty(), "all mechanism parts are packaged: %s" % kind)
	check(FixtureArt.missing_parts(FixtureArt.DOOR_PARTS).is_empty(), "the bar and brackets of a locked door are packaged")
	for look: int in ThrowableData.Look.values():
		if look != ThrowableData.Look.OWN:
			var body := FixtureArt.throwable_body(look)
			check(body != &"" and FixtureArt.missing_parts([body]).is_empty(), "everything Rin can throw has a picture: %s" % ThrowableData.Look.find_key(look))
	check(FixtureArt.missing_parts([&"test_missing_prop_fixture"]) == PackedStringArray([FixtureArt.FOLDER + "test_missing_prop_fixture.png"]),
		"the audit retains an exact missing path instead of declaring every fixture complete")
	var level := await start_level(level_data())
	var crate := _find_at(level, Breakable, 10) as Breakable
	check(crate._body_art != null and (crate._body_art.texture.get_size() * crate._body_art.scale).is_equal_approx(crate.size_px),
		"crate art matches its original collision size")
	var sweep_cover := Breakable.new()
	sweep_cover.configure(load("res://data/props/ch4_work_test_cover.tres") as BreakableData, Vector2i(60, 20), 16)
	crate.get_parent().add_child(sweep_cover)
	await frames(1)
	check(not sweep_cover.is_player_breakable() and not sweep_cover.cue_marks().values().any(func(v: bool) -> bool: return v),
		"a cover only the cleaning sweep can erase carries no breakable cues (BG-87)")
	sweep_cover.queue_free()
	var shape := crate._shape_node.shape as RectangleShape2D
	var original_size := shape.size
	_hit(crate, 1)
	check(crate._body_art.texture == FixtureArt.texture(&"breakable_crate_damaged") and shape.size == original_size,
		"real damage switches art without changing collision")
	_hit(crate, 99)
	await frames(3)
	var rubble := crate.get_parent().get_node_or_null("FixtureRubble") as Sprite2D
	check(rubble != null and rubble.texture == FixtureArt.texture(&"breakable_crate_broken") and crate.is_broken,
		"real destruction displays bounded rubble while the original object stays broken")
	var restored := Breakable.new()
	restored.configure(crate.data, Vector2i(100, 20), 16)
	crate.get_parent().add_child(restored)
	var children_before := restored.get_parent().get_child_count()
	restored.restore_state(true)
	await frames(2)
	check(restored.is_broken and restored._look.stage == 3 and restored._shape_node.disabled and restored.get_parent().get_child_count() == children_before,
		"checkpoint restoration shows the remains directly without emitting debris or replaying rewards")
	var glass_image := FixtureArt.texture(&"breakable_glass").get_image()
	if glass_image.is_compressed():
		glass_image.decompress()
	var alpha := glass_image.get_pixel(glass_image.get_width() / 2, glass_image.get_height() / 2).a
	check(alpha > 0.0 and alpha < 0.5, "the glass pane remains genuinely translucent")
	var lift := _find_all(level, Lift)[0] as Lift
	check(lift._art != null and (lift._art.texture.get_size() * lift._art.scale).is_equal_approx(Vector2(lift._width, Lift.PLATFORM_THICKNESS)),
		"the lift deck aligns with the standable surface")
	var rail_origin := lift._rails.global_position
	lift._enabled = true
	lift._wait_left = 0.0
	await frames(12)
	check(lift.position.y < lift._start_y and lift._rails.global_position == rail_origin
		and lift._rails._left != null and lift._rails._right != null,
		"the textured platform moves along stationary textured rails")
	var power := _find_all(level, PowerSwitch)[0] as PowerSwitch
	check(power._art_off.visible and not power._art_on.visible and power._art_off.texture == FixtureArt.texture(&"power_switch_off"),
		"power has its own mounted artwork and a visible initial state")
	power.toggle()
	check(power.active and power._art_on.visible and not power._art_off.visible and power._status_color() == Palette.DANGER,
		"real power cutoff changes lever and lamp immediately")
	power.restore_state(false)
	check(not power.active and power._art_off.visible and not power._art_on.visible, "restoring power also restores the visible lever")
	var body := Throwable.new()
	body.configure(load("res://data/throwables/fuel_barrel.tres"))
	level._entities.add_child(body)
	check(body._body_art != null and body._body_art.texture == FixtureArt.texture(&"breakable_barrel"),
		"throwable fuel uses the same drum identity without changing its rules")
	var hit := DamageInfo.create(body.data.max_health, Combat.Team.PLAYER, &"test")
	hit.ignore_invulnerability = true
	body.hurtbox.receive(hit)
	check(body.is_fuse_lit() and body._body_art.texture == FixtureArt.texture(&"breakable_barrel_damaged"),
		"a real hit starts the original fuse and damaged appearance")
	var flashes_before := Settings.get_reduce_flashes()
	Settings.set_reduce_flashes(true)
	var fuse_before := body._fuse_left
	check(is_equal_approx(body.fuse_light_energy(), 2.0) and is_equal_approx(body._fuse_left, fuse_before),
		"reduced flashes gives a steady warning without advancing or disabling the fuse")
	Settings.set_reduce_flashes(flashes_before)
	# Missing cached art takes the same safe branch used after a loader refusal.
	var original := FixtureArt.texture(&"breakable_crate")
	FixtureArt._cache[&"breakable_crate"] = null
	var fallback := Breakable.new()
	fallback.configure(crate.data, Vector2i(101, 20), 16)
	level._entities.add_child(fallback)
	check(fallback._body_art == null and fallback.health != null and not fallback.is_broken,
		"a texture refusal keeps the original functional simple body")
	FixtureArt._cache[&"breakable_crate"] = original
	await runner.get_tree().create_timer(0.8).timeout
	check(not is_instance_valid(rubble), "rubble is released after its short presentation lifetime")
	await end_level(level)


## 測試用關卡：地圖在 tests/fixtures/props_map.json，字元對照見 _legend()。
static func level_data() -> LevelData:
	var data := LevelData.new()
	data.id = &"props_test"
	data.layout_path = MAP_PATH
	data.legend = _legend()
	return data


static func _legend() -> Dictionary[String, Resource]:
	return {
		"a": load(CRATE_PATH), "b": load(BARREL_PATH), "g": load(GRUNT_PATH), "w": load(GLASS_PATH),
		"s": load(SWITCH_PATH), "G": load(GATE_PATH), "L": load(LIFT_PATH), "p": load(POWER_PATH),
	}


func _find_all(level: Level, type: Script) -> Array[Node]:
	var result: Array[Node] = []
	_collect(level, type, result)
	return result


func _collect(node: Node, type: Script, result: Array[Node]) -> void:
	for child in node.get_children():
		if child.get_script() == type:
			result.append(child)
		_collect(child, type, result)


func _find_at(level: Level, type: Script, column: int) -> Node:
	for node in _find_all(level, type):
		if node.cell.x == column:
			return node
	return null


func _hit(target: Breakable, amount: int, source := Combat.Team.PLAYER) -> void:
	var info := DamageInfo.create(amount, source, &"test")
	info.ignore_invulnerability = true
	target.hit_by_projectile(info)


## BG-83：每一份可破壞物資料（每一種外觀與大小）都帶三個記號；損壞越重裂縫越長、牆快破時缺塊透光；拿掉記號時檢查會失敗。
func _test_breakable_cues() -> void:
	var dir := DirAccess.open("res://data/props")
	var checked := 0
	for file in dir.get_files():
		if not file.ends_with(".tres"):
			continue
		var item := load("res://data/props/" + file) as BreakableData
		if item == null or not item.sweep_result.is_empty():
			continue  # 清掃帶抹掉的掩體玩家打不破，不帶記號（下面另外檢查）
		checked += 1
		var size := Vector2(item.size_tiles) * 16.0
		var wall := item.look == BreakableData.Look.WALL
		var looks: Array[BreakableLook] = []
		for stage in 3:
			looks.append(BreakableLook.build(size, wall, Vector2i(7, 3), stage))
		var marks := looks[0].marks()
		check(marks["crack"] and marks["crumbs"] and marks["chips"], "breakable %s carries all three cues: %s" % [file, marks])
		var reach: Array = looks.map(func(l: BreakableLook) -> float: return l.crack_length())
		check(reach[1] > reach[0] and reach[2] > reach[1] and looks[1].cracks.size() > looks[0].cracks.size(), "breakable %s cracks grow with damage: %s" % [file, reach])
		var main := looks[2].crack_widths[0]
		check(main.x <= 1.0 and main.y < main.x and looks[2].crack_widths.back().x <= BreakableLook.HAIR_WIDTH + 0.01, "breakable %s cracks are thin, taper and branch into hairlines" % file)
		if wall:
			check(looks[0].holes.is_empty() and looks[2].holes.size() == 2, "wall %s only shows light through missing blocks when failing" % file)
	check(checked >= 4, "every player-breakable data file is checked (%d)" % checked)
	# 拿掉任一個記號，檢查就要抓到。
	var stripped := BreakableLook.build(Vector2(16, 48), true, Vector2i.ZERO, 0)
	stripped.crumbs.clear()
	check(not stripped.marks()["crumbs"], "a breakable without crumbs fails the cue check")
	stripped = BreakableLook.build(Vector2(16, 48), true, Vector2i.ZERO, 0)
	stripped.chips.clear()
	check(not stripped.marks()["chips"], "a breakable without a chipped outline fails the cue check")
	stripped = BreakableLook.build(Vector2(16, 48), true, Vector2i.ZERO, 0)
	stripped.cracks.clear()
	check(not stripped.marks()["crack"], "a breakable without a crack fails the cue check")
	# 反過來：不可破壞的場景擺設不畫這組記號，名字也不暗示打得破（裂、破口、可破壞）。
	check(FileAccess.get_file_as_string("res://game/level/environment/prop_node.gd").find("BreakableLook") < 0, "scenery props never draw the breakable cues")
	var misleading: Array[String] = []
	for pack in DirAccess.get_directories_at("res://data/environment/scene_props"):
		if pack.ends_with("_parts"):
			continue  # 門與可破壞物的零件圖（door_parts、breakable_parts）是固定物件的來源，不是擺在地圖上的場景擺設
		for file in DirAccess.get_files_at("res://data/environment/scene_props/" + pack):
			if file.ends_with(".tres") and (file.contains("crack") or file.contains("breakable") or file.contains("breach")):
				misleading.append(pack + "/" + file)
	check(misleading.is_empty(), "no scenery prop is named like a breakable: %s" % [misleading])
	# 任意寬高、接天花板（BG-85）：接天花板的牆頂端不缺角（缺角在露在外面的一側），打破後天花板也垂下一截；兩側都貼牆時缺角在補板上。
	for size in [Vector2(16, 160), Vector2(48, 96), Vector2(32, 32)]:
		var sealed := BreakableLook.build(size, true, Vector2i(3, 9), 0, {"ceiling": true, "left": false, "right": true}, "bead", 4)
		var top_chip := false
		for point in sealed.chips[0]:
			top_chip = top_chip or point.y <= -size.y + 0.01
		check(sealed.marks().values().all(func(v: bool) -> bool: return v) and not top_chip and sealed.chips[0][0].x <= -size.x * 0.5 + 0.01,
			"a %s wall sealing to the ceiling keeps all cues and chips its open side" % size)
		check(sealed.fasteners.size() == 4 and sealed.patch_rect().size.y >= minf(24.0, size.y - 8.0) - 0.01, "a welded patch has its four rivets and a usable height (%s)" % size)
		var walled := BreakableLook.build(size, true, Vector2i(3, 9), 0, {"ceiling": true, "left": true, "right": true})
		check(walled.marks()["chips"], "a wall boxed in on all sides still shows a chipped corner on its patch (%s)" % size)
		check(not BreakableLook.remains(size, true, Vector2i(3, 9), {"ceiling": true}).stub_top.is_empty(), "a broken ceiling-high wall leaves a stub hanging from the ceiling (%s)" % size)
	var remains := BreakableLook.remains(Vector2(16, 48), true, Vector2i.ZERO)
	var tallest := 0.0
	for point in remains.stub:
		tallest = maxf(tallest, -point.y)
	check(remains.stub.size() >= 6 and tallest <= BreakableLook.BLOCK_H * 2.0 + 0.01 and remains.crumbs.size() >= 10,
		"a broken wall leaves a low ragged stub and a rubble pile")


## 看板上的字由遊戲畫（BG-140）：重生看板的字放得進板子；空行或超出範圍會被指出來。
func _test_caption() -> void:
	var board := load("res://data/environment/scene_props/harbor_street/harbor_street__rebirth_billboard.tres") as PropData
	check(board != null and not board.caption.is_empty() and board.caption_problem().is_empty(), "the rebirth billboard's words fit on the board")
	var bad := board.duplicate() as PropData
	bad.caption_rect = Rect2(bad.size.x - 2.0, 0.0, 20.0, 20.0)
	check(not bad.caption_problem().is_empty(), "words outside the board are reported")
	bad = board.duplicate() as PropData
	bad.caption = PackedStringArray(["再來一次", ""])
	check(not bad.caption_problem().is_empty(), "an empty line on a board is reported")


func _test_data() -> void:
	for path in [CRATE_PATH, BARREL_PATH, GLASS_PATH]:
		var item := load(path) as BreakableData
		check(item != null, "breakable loads: %s" % path)
		if item != null:
			check(item.validate().is_empty(), "breakable valid: %s %s" % [path, item.validate()])
			check(not item.hint.is_empty(), "breakable has a hint: %s" % path)
			check(item.hint_for("en") != item.hint and item.hint_for("ja") != item.hint, "a breakable hint is available in all three languages: %s" % path)
	for path in [LIFT_PATH, GATE_PATH, SWITCH_PATH, POWER_PATH]:
		var mechanism := load(path) as MechanismData
		check(mechanism != null, "mechanism loads: %s" % path)
		if mechanism != null:
			check(mechanism.validate().is_empty(), "mechanism valid: %s %s" % [path, mechanism.validate()])
			check(not mechanism.hint.is_empty(), "mechanism has a hint: %s" % path)
	check((load(GATE_PATH) as MechanismData).channel == (load(SWITCH_PATH) as MechanismData).channel, "switch and gate share a channel")
	check(DefeatCodex.has_card(&"explosive_barrel"), "codex has the explosive barrel card")
	# 資料驗證會抓到壞資料。
	var bad := BreakableData.new()
	bad.max_health = 0
	bad.drop_chance = 0.5
	check(bad.validate().size() >= 2, "invalid breakable data is reported")
	var bad_switch := MechanismData.new()
	bad_switch.kind = MechanismData.Kind.SWITCH
	check(not bad_switch.validate().is_empty(), "switch without channel is reported")


func _test_breakables() -> void:
	var level := await start_level(level_data())
	var crate := _find_at(level, Breakable, 10) as Breakable
	check(crate != null, "crate spawned from the map")
	if crate == null:
		await end_level(level)
		return
	var wall := _find_at(level, Breakable, 30) as Breakable
	check(wall != null and wall.size_px.y > crate.size_px.y, "glass wall is taller than a crate")
	check((crate.collision_layer & Layers.WORLD) != 0 and not crate._shape_node.disabled, "crate blocks movement")
	# 敵方傷害打不壞（箱子是掩體）；玩家傷害逐步破壞。
	_hit(crate, 1, Combat.Team.ENEMY)
	check(crate.health.current == crate.data.max_health, "enemy attacks do not damage crates")
	_hit(crate, 1)
	check(crate.health.current == crate.data.max_health - 1 and not crate.is_broken, "player hit damages the crate")
	check(crate._look.stage == 1 and crate.cue_marks().values().all(func(v: bool) -> bool: return v), "the first hit moves the crate to its damaged stage and it keeps all cues")
	var broke: Array[Breakable] = []
	crate.broken.connect(func(b: Breakable) -> void: broke.append(b))
	_hit(crate, 99)
	await frames(3)
	check(crate.is_broken and broke.size() == 1, "crate breaks and reports once")
	check(crate._shape_node.disabled and not crate.hurtbox.enabled and crate._body_art != null and not crate._body_art.visible and crate._look.stub.is_empty() and crate._look.crumbs.size() >= 3,
		"broken crate stops blocking and leaves only a pile of splinters (BG-83)")
	_hit(crate, 99)
	await frames(2)
	check(broke.size() == 1, "a broken crate cannot break twice")
	# 玩家的子彈能打壞玻璃牆；敵人的子彈被擋下（掩體）。
	var spec := load("res://data/projectiles/pistol_shot.tres") as ProjectileSpec
	var before := wall.health.current
	ProjectilePool.spawn(spec, wall.world_center() + Vector2(-40, 0), Vector2.RIGHT, Combat.Team.PLAYER)
	await frames(12)
	check(wall.health.current < before, "a player bullet damages the glass wall")
	var enemy_spec := load("res://data/projectiles/grunt_shot.tres") as ProjectileSpec
	var wall_health := wall.health.current
	ProjectilePool.spawn(enemy_spec, wall.world_center() + Vector2(-40, 0), Vector2.RIGHT, Combat.Team.ENEMY)
	await frames(12)
	check(wall.health.current == wall_health, "enemy bullets are stopped without damaging the wall")
	# 掉落只由位置決定：同一個箱子每次掉一樣的東西。
	var roll_a := crate.roll_drop()
	var roll_b := crate.roll_drop()
	check(roll_a["resource"] == roll_b["resource"] and roll_a["health"] == roll_b["health"], "drops are deterministic per position")
	await end_level(level)


func _test_barrel_explosion() -> void:
	var level := await start_level(level_data())
	var player := level.player
	var barrel := _find_at(level, Breakable, 20) as Breakable
	var grunt: Enemy = null
	for node in level.get_tree().get_nodes_in_group(&"enemies"):
		grunt = node as Enemy
	check(barrel != null and grunt != null, "barrel and grunt spawned")
	if barrel == null or grunt == null:
		await end_level(level)
		return
	# 把玩家放在爆炸範圍外，先確認敵人受傷、玩家不受傷。
	player.global_position = Vector2(8 * 16, 19 * 16)
	var grunt_before := grunt.health.current
	var player_before := player.health.current
	_hit(barrel, 99)
	await frames(40)
	check(barrel.is_broken, "barrel breaks")
	check(grunt.health.current < grunt_before or grunt.health.is_dead, "barrel explosion hurts nearby enemies")
	check(player.health.current == player_before, "player outside the blast is unharmed")
	await end_level(level)

	# 玩家站在旁邊會被炸傷，死因是油桶。
	level = await start_level(level_data())
	player = level.player
	barrel = _find_at(level, Breakable, 20) as Breakable
	player.global_position = barrel.global_position + Vector2(-20, 0)
	var before := player.health.current
	_hit(barrel, 99)
	await frames(40)
	check(player.health.current < before or player.is_dead(), "barrel explosion hurts the player standing next to it")
	await end_level(level)


func _test_switch_and_gate() -> void:
	var level := await start_level(level_data())
	var channel_switch := _find_at(level, ChannelSwitch, 36) as ChannelSwitch
	var gate := _find_at(level, Gate, 40) as Gate
	check(channel_switch != null and gate != null, "switch and gate spawned")
	if channel_switch == null or gate == null:
		await end_level(level)
		return
	check(not gate.is_open and not gate._shape_node.disabled, "gate starts closed and solid")
	level.player.global_position = channel_switch.global_position + Vector2(0, -2)
	await frames(6)
	check(channel_switch._player_in_range, "player in range of the switch")
	await runner._press_action(&"interact")
	await frames(4)
	check(channel_switch.active and gate.is_open, "interact flips the switch and opens its gate")
	await frames(3)
	check(gate._shape_node.disabled, "open gate stops blocking")
	await runner._press_action(&"interact")
	await frames(4)
	check(channel_switch._cooldown >= 0.0, "switch has a toggle cooldown")
	await end_level(level)


func _test_lift() -> void:
	var level := await start_level(level_data())
	var lift := _find_at(level, Lift, 50) as Lift
	check(lift != null, "lift spawned")
	if lift == null:
		await end_level(level)
		return
	var start_y := lift.position.y
	check((lift.collision_layer & Layers.PLATFORM) != 0, "lift is a one-way platform")
	await physics_frames(int((lift.data.wait_time + 0.6) * 60.0))
	check(lift.position.y < start_y, "lift rises after waiting")
	check(lift.position.y >= start_y - lift.data.travel_tiles * 16.0 - 0.5, "lift stays within its travel")
	await end_level(level)


func _test_power_and_lighting() -> void:
	var previous_language := Story.language
	Story.language = "en"
	var level := await start_level(level_data())
	var power_switch := _find_at(level, PowerSwitch, 56) as PowerSwitch
	var fence := _find_all(level, LaserFence)[0] as LaserFence
	var lift := _find_at(level, Lift, 50) as Lift
	var grid: PowerGrid = level._power_grid
	check(power_switch != null and fence != null and grid != null, "power switch, fence and grid exist")
	if power_switch == null or fence == null or grid == null:
		await end_level(level)
		Story.language = previous_language
		return
	var notices: Array[String] = []
	var record := func(text: String) -> void: notices.append(text)
	EventBus.toast_requested.connect(record)
	var using_gamepad := InputBindings.using_gamepad
	var device_before := InputBindings.active_device
	InputBindings._set_device(false, -1)
	check(power_switch._prompt._display_text.begins_with(InputBindings.primary_label(&"interact") + " Cut the power"),
		"powered switch uses the localized action and the keyboard binding")
	InputBindings._set_device(true, 0)
	check(power_switch._prompt._display_text.begins_with(InputBindings.primary_label(&"interact") + " Cut the power"),
		"the visible power prompt refreshes when the active device changes")
	InputBindings._set_device(using_gamepad, device_before)
	check(grid.has_zone(power_switch.data.channel), "power switch registers its zone")
	check(PowerGrid.is_powered(fence), "fence is powered at the start")
	level.player.global_position = power_switch.global_position + Vector2(0, -2)
	await frames(6)
	await runner._press_action(&"interact")
	await frames(6)
	check(not grid.is_zone_powered(power_switch.data.channel), "interact cuts the power")
	check(power_switch._prompt.text.begins_with("{interact} Turn the power back on") and notices.has("The power's off."),
		"after the interaction the hover offers restoration and the toast reports the outage")
	check(not PowerGrid.is_powered(fence) and not fence.is_on(), "cut power switches the laser fence off")
	check(not PowerGrid.is_powered(lift) or lift.global_position.x < 48 * 16.0, "lift in the cut zone loses power")
	check(level._lighting.has_override(&"power_%s" % power_switch.data.channel), "cut power darkens the area (lighting override)")
	# 重新啟動後恢復。
	await physics_frames(30)
	await runner._press_action(&"interact")
	await frames(6)
	check(grid.is_zone_powered(power_switch.data.channel), "interact restores the power")
	check(PowerGrid.is_powered(fence), "restored power turns the fence back on")
	await physics_frames(int((PowerGrid.BLACKOUT_FADE_OUT + 0.4) * 60.0))
	check(not level._lighting.has_override(&"power_%s" % power_switch.data.channel), "restored power clears the blackout")
	check(power_switch._prompt.text.begins_with("{interact} Cut the power") and notices.has("The power's back on."),
		"restoring power changes the hover back and reports the restoration")
	var before_restore := notices.size()
	power_switch.restore_state(true)
	check(power_switch._prompt.text.begins_with("{interact} Turn the power back on") and notices.size() == before_restore,
		"checkpoint restoration refreshes the resulting hover silently")
	EventBus.toast_requested.disconnect(record)
	await end_level(level)
	Story.language = previous_language


func _test_checkpoint_restore() -> void:
	var data := level_data()
	var level := await start_level(data)
	var crate := _find_at(level, Breakable, 10) as Breakable
	var channel_switch := _find_at(level, ChannelSwitch, 36) as ChannelSwitch
	var gate := _find_at(level, Gate, 40) as Gate
	var checkpoint: Checkpoint = null
	for node in _find_all(level, Checkpoint):
		checkpoint = node as Checkpoint
	check(checkpoint != null, "checkpoint exists in the props map")
	_hit(crate, 99)
	channel_switch.toggle()
	await frames(4)
	level.player.global_position = checkpoint.global_position
	await physics_frames(20)
	PadInput.press(&"interact")  # 電話亭要按互動鍵撥號
	await physics_frames(2)
	PadInput.release(&"interact")
	await physics_frames(110)
	check(GameState.has_checkpoint and GameState.checkpoint_world.size() >= 3, "checkpoint stores the world state (%d entries)" % GameState.checkpoint_world.size())
	check(GameState.checkpoint_world.get(crate.state_key()) == true, "snapshot records the broken crate")
	await end_level(level)

	# 重生（關卡重建）：箱子仍是破的、開關仍啟動、閘門仍打開。
	level = await spawn_level(data)
	crate = _find_at(level, Breakable, 10) as Breakable
	channel_switch = _find_at(level, ChannelSwitch, 36) as ChannelSwitch
	gate = _find_at(level, Gate, 40) as Gate
	check(crate.is_broken and crate._shape_node.disabled and not crate._body_art.visible and crate._look.stage == 3, "broken crate stays broken after respawning and shows its remains")
	check(channel_switch.active and gate.is_open, "switch and gate state restored after respawning")
	var barrel := _find_at(level, Breakable, 20) as Breakable
	check(not barrel.is_broken, "untouched barrel is intact after respawning")
	# 沒有檢查點時（重新開始）全部回到初始狀態。
	await end_level(level)
	level = await start_level(data)
	crate = _find_at(level, Breakable, 10) as Breakable
	check(not crate.is_broken, "a fresh run starts with everything intact")
	await end_level(level)
	# 損毀的快照不會讓關卡崩潰：未知的 key 被忽略。
	GameState.set_checkpoint(Vector2(80, 300), {}, {"breakable@999,999": true, "gate@1,1": "garbage"})
	level = await spawn_level(data)
	check(is_instance_valid(level.player), "level builds even with a stale or garbage world snapshot")
	await end_level(level)
	GameState.clear_checkpoint()


## 吊掛貨箱（NE-397）：吊著時不擋路、打到就砸下來傷害底下的敵人、不傷玩家也不卡住玩家、落地後是掩體、狀態跟著檢查點、資料有檢查。
func _test_suspended_load() -> void:
	var load_data := load(SUSPENDED_PATH) as SuspendedLoadData
	check(load_data != null and load_data.validate().is_empty(), "the suspended crate data is valid: %s" % [load_data.validate() if load_data != null else ["missing"]])
	if load_data == null:
		return
	check(load_data.hint_for("en").contains("shoot") and not load_data.hint_for("ja").is_empty() and load_data.hint_for("zh") == load_data.hint,
			"the hint is available in all three languages")
	var bad := SuspendedLoadData.new()
	bad.hang_tiles = 2
	bad.hint = "只有中文"
	check(bad.validate().size() >= 3, "a load that hangs too low or lacks translations is reported")

	var data := LevelData.new()
	data.id = &"suspended_test"
	data.layout_path = SUSPENDED_MAP
	data.legend = {"Q": load_data, "g": load(GRUNT_PATH)}
	var level := await start_level(data)
	var loads := _find_all(level, SuspendedLoad)
	check(loads.size() == 1, "the map character spawns one suspended crate")
	if loads.is_empty():
		await end_level(level)
		return
	var crate := loads[0] as SuspendedLoad
	var tile := 16.0
	check(crate.is_hanging() and is_equal_approx(crate.drop_height(), load_data.hang_tiles * tile), "it starts hanging %d tiles above the floor" % load_data.hang_tiles)
	check(crate._shape_node.disabled and crate.hurtbox.enabled, "while hanging it blocks nothing but can be shot")
	check(is_equal_approx(crate._anchor_height, 11.0 * tile), "the chain reaches the ceiling above it (%.0f px)" % crate._anchor_height)
	check(crate.capture_state() == false and crate.state_key() == "suspended@14,19", "a hanging crate saves as not fallen")
	var enemy: Enemy
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		enemy = node as Enemy
	check(enemy != null, "an enemy stands beside the landing spot")
	if enemy == null:
		await end_level(level)
		return
	enemy.set_physics_process(false)
	enemy.set_process(false)
	var enemy_health := enemy.health.current
	var player := level.player
	player.set_physics_process(false)
	player.global_position = crate.global_position + Vector2(-3.0, 0.0)  # 玩家站在正下方（略偏左，會被推向沒有敵人的那一側）
	var player_health := player.health.current
	# 敵方的子彈打不動它。
	crate.hurtbox.receive(DamageInfo.create(3, Combat.Team.ENEMY, &"test_enemy_shot"))
	check(crate.is_hanging(), "enemy fire does not release the crate")
	# 鏈條與橘色扣環也打得到（NE-623）：真的子彈飛過貨箱上面的鏈條，沒有碰到貨箱。
	var chain := crate.hurtbox.parts[0]
	check(crate._shackle.visible and crate.hurtbox.parts.size() == 1, "the chain has an orange shackle and can be hit on its own")
	chain.receive(DamageInfo.create(3, Combat.Team.ENEMY, &"test_enemy_shot"))
	check(crate.is_hanging(), "enemy fire on the chain does not release the crate either")
	var pistol := load("res://data/weapons/pistol.tres") as WeaponData
	WeaponSystem.fire(pistol, crate._shackle.global_position + Vector2(-60.0, 0.0), Vector2.RIGHT, Combat.Team.PLAYER)
	for i in 20:
		if not crate.is_hanging():
			break
		await physics_frames(1)
	check(crate.state == SuspendedLoad.State.FALLING and not crate.hurtbox.enabled and not chain.enabled, "a player bullet through the shackle drops the crate")
	await runner.get_tree().physics_frame
	check(crate.drop_height() == crate._hang_height, "the crate hangs in the air for a moment before it falls")
	var shortest := 1.0
	for i in 20:
		await physics_frames(1)
		shortest = minf(shortest, crate.chain_stretch())
	check(shortest < 0.95, "without the weight the chain jumps up")
	check(not crate._shackle.visible, "the shackle is gone once it is shot off")
	for i in 180:
		if crate.state == SuspendedLoad.State.LANDED:
			break
		await physics_frames(1)
	await physics_frames(3)
	check(crate.state == SuspendedLoad.State.LANDED and is_zero_approx(crate.drop_height()), "the crate falls to the floor")
	check(not crate._shape_node.disabled, "once landed it is solid cover")
	check(not is_instance_valid(enemy) or enemy.health.current <= enemy_health - mini(load_data.drop_damage, enemy_health),
			"the enemy below takes the drop damage")
	check(player.health.current == player_health, "the player is never hurt by a crate they dropped (%d -> %d)" % [player_health, player.health.current])
	check(absf(player.global_position.x - crate.global_position.x) >= crate.size_px.x * 0.5 + SuspendedLoad.SHOVE_MARGIN - 0.5,
			"a player standing underneath is pushed clear instead of being trapped inside")
	check(crate.capture_state() == true, "a fallen crate saves as fallen")
	crate.release()
	check(crate.state == SuspendedLoad.State.LANDED, "a landed crate cannot be released again")
	var brittle := SuspendedLoad.new()
	brittle.configure(load("res://data/props/suspended_crate_brittle.tres") as SuspendedLoadData, Vector2i(5, 19), 16, 176.0)
	brittle.position = crate.position + Vector2(-90.0, 0.0)
	level._entities.add_child(brittle)
	brittle.release()
	await physics_frames(90)
	check(brittle.state == SuspendedLoad.State.LANDED and brittle._shape_node.disabled and not brittle._cargo.visible, "a brittle crate falls apart and leaves the way open")
	await end_level(level)

	var restored_level := await start_level(data)
	var again := _find_all(restored_level, SuspendedLoad)
	if not again.is_empty():
		var restored := again[0] as SuspendedLoad
		var survivor_health := -1
		for node in runner.get_tree().get_nodes_in_group(&"enemies"):
			(node as Enemy).set_physics_process(false)
			survivor_health = (node as Enemy).health.current
		restored.restore_state(true)
		await physics_frames(3)
		check(restored.state == SuspendedLoad.State.LANDED and not restored._shape_node.disabled, "restoring a checkpoint puts the fallen crate back on the floor")
		for node in runner.get_tree().get_nodes_in_group(&"enemies"):
			check((node as Enemy).health.current == survivor_health, "restoring does not replay the drop damage")
	await end_level(restored_level)


## 蒸汽閥（NE-398）：射中閥門噴出蒸汽牆，牆在時雙方子彈都打不穿、角色走得過去；時間到散掉、冷卻後才能再用；敵人打不開；資料有檢查。
func _test_steam_valve() -> void:
	var valve_data := load(VALVE_PATH) as SteamValveData
	check(valve_data != null and valve_data.validate().is_empty(), "the steam valve data is valid: %s" % [valve_data.validate() if valve_data != null else ["missing"]])
	if valve_data == null:
		return
	check(not valve_data.hint_for("en").is_empty() and not valve_data.hint_for("ja").is_empty(), "the valve hint is available in all three languages")
	var bad := SteamValveData.new()
	bad.texture = "res://art/environment/test_missing_prop_valve.png"
	bad.screen_seconds = NAN
	bad.hint = "只有中文"
	check(bad.validate().size() >= 3, "a valve with missing art, broken timing or missing translations is reported")

	var data := LevelData.new()
	data.id = &"steam_valve_test"
	data.layout_path = VALVE_MAP
	data.legend = {"V": valve_data}
	var level := await start_level(data)
	var valves := _find_all(level, SteamValve)
	check(valves.size() == 1, "the map character spawns one steam valve")
	if valves.is_empty():
		await end_level(level)
		return
	var valve := valves[0] as SteamValve
	check(valve.is_ready_to_vent() and not valve._screen.is_blocking(), "the valve starts ready with no steam")
	valve.hurtbox.receive(DamageInfo.create(2, Combat.Team.ENEMY, &"test_enemy_shot"))
	check(valve.is_ready_to_vent(), "enemy fire cannot open the valve")
	valve.hurtbox.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"test_player_shot"))
	await physics_frames(2)
	check(valve.is_venting() and valve._screen.is_blocking(), "a player hit opens the valve and raises the steam screen")
	check(valve.health.current == valve.health.max_health, "the valve itself is never worn down")
	var rect := valve.screen_rect()
	check(rect.position.x > valve.global_position.x and rect.size.y >= 48.0, "the screen stands beside the valve, tall enough to cover a standing body")

	# 子彈從兩邊打進蒸汽都會被吃掉；穿牆的子彈不受影響。
	var spec := load("res://data/projectiles/collector_shot.tres") as ProjectileSpec if ResourceLoader.exists("res://data/projectiles/collector_shot.tres") else null
	if spec == null:
		for file in DirAccess.get_files_at("res://data/projectiles"):
			var candidate := load("res://data/projectiles".path_join(file)) as ProjectileSpec
			if candidate != null and not candidate.passes_walls and candidate.gravity == 0.0:
				spec = candidate
				break
	check(spec != null, "a straight bullet spec exists for the screen check")
	if spec != null:
		var middle := rect.get_center()
		for team: Combat.Team in [Combat.Team.PLAYER, Combat.Team.ENEMY]:
			var bullet := ProjectilePool.spawn(spec, middle + Vector2(-60.0, 0.0), Vector2.RIGHT, team) as Projectile
			var crossed := false
			for i in 30:
				await physics_frames(1)
				if not bullet.active:
					break
				crossed = crossed or bullet.global_position.x > rect.end.x + 2.0
			check(not crossed and not bullet.active, "a %s bullet stops inside the steam" % ("player" if team == Combat.Team.PLAYER else "enemy"))
	# 角色穿得過去：蒸汽不在角色會撞到的層。
	check((valve._screen.collision_layer & (Layers.SOLID | Layers.PLAYER | Layers.ENEMY)) == 0 and level.player.collision_mask & Layers.SCREEN == 0,
			"bodies walk straight through the steam")

	valve.vent()
	check(valve.is_venting(), "hitting the valve again while venting changes nothing")
	await runner.get_tree().create_timer(valve_data.screen_seconds + 0.2).timeout
	await physics_frames(2)
	check(valve.state == SteamValve.State.COOLING and not valve._screen.is_blocking() and is_zero_approx(valve.screen_opacity()),
			"the steam clears after its time and the valve cools down")
	check(not valve.vent(), "a cooling valve cannot be opened")
	valve.hurtbox.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"test_player_shot"))
	check(valve._look.is_processing() or Settings.get_reduce_ui_motion(), "but a hit still shakes it")
	await runner.get_tree().create_timer(valve_data.cooldown_seconds + 0.2).timeout
	check(valve.is_ready_to_vent() and not valve.is_processing(), "after cooling the valve is ready again and idle")
	await end_level(level)


## 可以射暗的燈（NE-399）：只有標記的區域可以射；射暗後燈下變暗，沒察覺的敵人看不遠、察覺後照常；敵人打不到燈；狀態跟著檢查點。
func _test_shootable_lamp() -> void:
	var plain := LevelData.new()
	plain.id = &"lamp_plain_test"
	plain.layout_path = LAMP_MAP
	plain.legend = {"g": load(GRUNT_PATH)}
	var plain_level := await start_level(plain)
	var plain_lamps := _find_all(plain_level, Lamp)
	check(plain_lamps.size() == 1 and not (plain_lamps[0] as Lamp).shootable and (plain_lamps[0] as Lamp)._hurtbox == null
			and not (plain_lamps[0] as Lamp).is_in_group(WorldState.GROUP), "areas that do not opt in keep ordinary lamps")
	await end_level(plain_level)

	var data := LevelData.new()
	data.id = &"lamp_shoot_test"
	data.layout_path = LAMP_MAP
	data.legend = {"g": load(GRUNT_PATH)}
	data.shootable_lamps = true
	var level := await start_level(data)
	var lamps := _find_all(level, Lamp)
	check(lamps.size() == 1, "the test map has one lamp")
	if lamps.is_empty():
		await end_level(level)
		return
	var lamp := lamps[0] as Lamp
	check(lamp.shootable and lamp._hurtbox != null and lamp._prompt != null, "lamps in an opted-in area can be shot and explain how")
	var under := Vector2(lamp.global_position.x, lamp.floor_y - 2.0)
	check(not Lamp.in_shot_out_dark(under), "nothing is dark before a lamp is shot out")
	var enemy: Enemy
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		enemy = node as Enemy
	check(enemy != null, "an enemy watches the lamp-lit floor")
	if enemy == null:
		await end_level(level)
		return
	enemy.set_physics_process(false)
	var player := level.player
	player.set_physics_process(false)
	var reach := absf(enemy.global_position.x - under.x) + 4.0
	player.global_position = under
	check(enemy._can_see_target(reach), "an unaware enemy sees the player standing in the light")
	lamp._hurtbox.receive(DamageInfo.create(1, Combat.Team.ENEMY, &"test_enemy_shot"))
	check(not lamp.shot_out, "enemy fire cannot shoot out a lamp")
	lamp._hurtbox.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"test_player_shot"))
	await physics_frames(2)
	check(lamp.shot_out and not lamp._light.enabled and not lamp.is_processing(), "a player hit shoots the lamp out")
	check(is_zero_approx(lamp.light_at(under)), "a shot-out lamp lights nothing")
	check(Lamp.in_shot_out_dark(under), "the floor under it is now dark")
	check(not Lamp.in_shot_out_dark(under + Vector2(lamp.light_radius, 0.0)), "the dark area ends near the lamp's old light")
	check(not enemy._can_see_target(reach), "an unaware enemy cannot see the player hiding in the new dark at the same distance")
	check(enemy._can_see_target(reach * Lamp.DARK_SIGHT_SCALE * 0.8) or enemy.global_position.distance_to(under) > reach * Lamp.DARK_SIGHT_SCALE,
			"close up the enemy still sees the player")
	enemy.raise_alert(under, 3.0)
	check(enemy._can_see_target(reach), "an alerted enemy sees into the dark as usual")
	check(lamp.capture_state() == true, "a shot-out lamp saves as shot out")
	lamp.shoot_out(true)
	check(lamp.shot_out, "shooting an already dark lamp changes nothing")
	await end_level(level)
	check(not Lamp.in_shot_out_dark(under), "leaving the area clears the dark list")

	var restored_level := await start_level(data)
	var again := _find_all(restored_level, Lamp)
	if not again.is_empty():
		var restored := again[0] as Lamp
		restored.restore_state(true)
		check(restored.shot_out and not restored._light.enabled, "restoring a checkpoint keeps the lamp dark")
	await end_level(restored_level)


## 斷電纜（NE-400）：射斷後預警、通電；水裡的敵人與玩家都會觸電、格擋擋不住、跳起來不會；時間到就停、只能用一次；敵人打不斷；有敗北卡片。
func _test_live_cable() -> void:
	var cable_data := load(CABLE_PATH) as LiveCableData
	check(cable_data != null and cable_data.validate().is_empty(), "the live cable data is valid: %s" % [cable_data.validate() if cable_data != null else ["missing"]])
	if cable_data == null:
		return
	check(not cable_data.hint_for("en").is_empty() and not cable_data.hint_for("ja").is_empty(), "the cable hint is available in all three languages")
	var cards: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/codex/defeat_cards.json"))
	var has_card := false
	for card: Dictionary in cards.get("cards", []):
		has_card = has_card or card.get("id") == String(cable_data.source_id)
	check(has_card, "dying to the shock has its own defeat card")
	var bad := LiveCableData.new()
	bad.live_seconds = NAN
	bad.source_id = &""
	check(bad.validate().size() >= 2, "broken timing or a missing death cause is reported")

	var data := LevelData.new()
	data.id = &"live_cable_test"
	data.layout_path = CABLE_MAP
	data.legend = {"K": cable_data, "g": load(GRUNT_PATH)}
	var level := await start_level(data)
	var cables := _find_all(level, LiveCable)
	check(cables.size() == 1, "the map character spawns one live cable")
	if cables.is_empty():
		await end_level(level)
		return
	var cable := cables[0] as LiveCable
	check(cable.state == LiveCable.State.HANGING and not cable.is_live(), "the cable starts hanging and the water is safe")
	var enemy: Enemy
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		enemy = node as Enemy
	check(enemy != null and cable.shock_rect().has_point(enemy.global_position + Vector2(0.0, -1.0)), "an enemy stands in the puddle")
	if enemy == null:
		await end_level(level)
		return
	enemy.set_physics_process(false)
	var player := level.player
	player.set_physics_process(false)
	player.global_position = cable.global_position + Vector2(-20.0, 0.0)  # 玩家也站在水裡
	player.health.setup(20, 0.0)
	var enemy_before := enemy.health.current
	cable.hurtbox.receive(DamageInfo.create(1, Combat.Team.ENEMY, &"test_enemy_shot"))
	check(cable.state == LiveCable.State.HANGING and cable._shackle.visible, "enemy fire cannot cut the cable")
	cable.hurtbox.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"test_player_shot"))
	check(cable.state == LiveCable.State.WARNING and not cable._hit_players.active, "a player hit cuts the cable and the water warns before going live")
	check(not cable._shackle.visible, "the orange shackle comes off with the cable")
	await runner.get_tree().create_timer(cable_data.warning_seconds + 0.25).timeout
	await physics_frames(3)
	check(cable.is_live(), "after the warning the water is live")
	check(not is_instance_valid(enemy) or enemy.health.current < enemy_before, "the enemy standing in the water is shocked")
	check(player.health.current < 20, "the player standing in the water is shocked too")
	enemy.health.setup(20, 0.0)
	await physics_frames(20)
	check(enemy.health.current >= 20 - cable_data.damage, "the current hurts an enemy in beats, not on every frame (%d left)" % enemy.health.current)
	# 跳起來（腳離開水面）就不會觸電。
	# 每一格都把主角留在水面上方、速度歸零：負載高時等重疊消失要好幾格，主角會趁這段時間掉回水裡被電到（測試本身不穩）。
	var air := cable.global_position + Vector2(-20.0, -LiveCable.SHOCK_HEIGHT - 10.0)
	var hold_in_air := func() -> void:
		player.global_position = air
		player.velocity = Vector2.ZERO
	hold_in_air.call()
	# 等觸電範圍真的不再和玩家重疊才開始量（負載高時，前幾格還在水裡的重疊會晚幾格才消失）。
	for i in 12:
		await physics_frames(1)
		hold_in_air.call()
		if not cable._hit_players.overlaps_area(player.hurtbox):
			break
	await physics_frames(1)
	hold_in_air.call()
	player.health.setup(20, 0.0)
	for i in 4:
		await physics_frames(1)
		hold_in_air.call()
	check(player.health.current == 20, "a player in the air above the water is not shocked")
	check(cable._hit_players.bypass_guard and cable._hit_enemies.bypass_guard, "guarding cannot block the current")
	await runner.get_tree().create_timer(cable_data.live_seconds + 0.2).timeout
	await physics_frames(2)
	check(cable.state == LiveCable.State.SPENT and not cable._hit_players.active and not cable._hit_enemies.active, "the current stops after its time")
	player.health.setup(20, 0.0)
	player.global_position = cable.global_position
	await physics_frames(4)
	check(player.health.current == 20, "the spent puddle is just water")
	check(not cable.cut(), "a spent cable cannot be cut again")
	await end_level(level)


## 輸送帶（NE-401）：站在上面的人被帶走、撞牆不穿；射馬達反轉、有冷卻、敵人打不轉；方向跟著檢查點。
func _test_conveyor() -> void:
	var belt_data := (load(CONVEYOR_PATH) as ConveyorData).duplicate() as ConveyorData
	belt_data.speed = -absf(belt_data.speed)
	belt_data.cargo = &""
	check(belt_data != null and belt_data.validate().is_empty(), "the conveyor data is valid: %s" % [belt_data.validate() if belt_data != null else ["missing"]])
	if belt_data == null:
		return
	check(not belt_data.hint_for("en").is_empty() and not belt_data.hint_for("ja").is_empty(), "the conveyor hint is available in all three languages")
	var bad := ConveyorData.new()
	bad.speed = 0.0
	bad.hint = "x"
	check(bad.validate().size() >= 2, "a stopped belt or a missing translation is reported")

	var data := LevelData.new()
	data.id = &"conveyor_test"
	data.layout_path = CONVEYOR_MAP
	data.legend = {"K": belt_data}
	var level := await start_level(data)
	var belts := _find_all(level, Conveyor)
	check(belts.size() == 1, "the map character spawns one conveyor")
	if belts.is_empty():
		await end_level(level)
		return
	var belt := belts[0] as Conveyor
	var rect := belt.belt_rect()
	check(is_equal_approx(rect.position.x, 5.0 * 16.0) and is_equal_approx(rect.size.x, belt_data.length_tiles * 16.0), "the belt starts at the left edge of its cell and spans its length: %s" % rect)
	var player := level.player
	var start_x := rect.position.x + rect.size.x * 0.5
	player.global_position = Vector2(start_x, rect.end.y)
	await physics_frames(30)
	check(player.global_position.x < start_x - 8.0, "a player standing on the belt is carried along its direction: %.1f -> %.1f" % [start_x, player.global_position.x])
	belt.hurtbox.receive(DamageInfo.create(1, Combat.Team.ENEMY, &"test_enemy_shot"))
	check(not belt.is_reversed(), "enemy fire cannot reverse the belt")
	belt.hurtbox.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"test_player_shot"))
	check(belt.is_reversed() and belt.speed > 0.0, "hitting the motor reverses the belt")
	check(not belt.reverse(), "the motor has a cooldown so a burst does not flip it back")
	var mid_x := player.global_position.x
	await physics_frames(30)
	check(player.global_position.x > mid_x + 8.0, "after reversing the player is carried the other way")
	# 帶子只在腳底踩在帶面上時才推：被推到端點就停下來，不會一路推出去。
	belt.restore_state(false)
	check(not belt.is_reversed() and belt.speed < 0.0, "the direction is restored from a checkpoint")
	check(belt.capture_state() == false and belt.state_key().begins_with("conveyor@"), "the direction is saved under a stable key")
	player.global_position = Vector2(rect.position.x + 2.0, rect.end.y)
	await physics_frames(90)
	check(player.global_position.x > rect.position.x - 4.0 and player.global_position.x <= rect.position.x + 1.0, "the belt stops carrying at its end: %.1f" % player.global_position.x)
	# 跳起來（不在地面上）就不會被帶走。
	player.global_position = Vector2(start_x, rect.end.y - 40.0)
	player.velocity = Vector2.ZERO
	var air_x := player.global_position.x
	await physics_frames(3)
	check(absf(player.global_position.x - air_x) < 1.0, "a player in the air is not carried")
	await end_level(level)


## 夾在輸送帶上的單子（NE-613）：跟著帶子走、從底下繞回來；射馬達讓它往回走；追上就拿到，之後帶子空著轉。
func _test_belt_cargo() -> void:
	StoryItems.reset_run()
	var level := await start_level(load("res://data/levels/ch4_factory_relay.tres") as LevelData)
	for enemy in runner.get_tree().get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	await physics_frames(3)
	var belt := _find_all(level, Conveyor)[0] as Conveyor
	var list := belt._cargo
	check(is_instance_valid(list) and list.item.id == &"ch4_ward_list", "the ward list rides on the belt")
	var from := list.global_position.x
	await physics_frames(30)
	check(list.global_position.x > from + 10.0, "it is carried away from the way in: %.0f -> %.0f" % [from, list.global_position.x])
	belt._cargo_at = belt.length + 5.0
	await physics_frames(2)
	check(not list.visible and not list.monitoring, "under the belt it can be neither seen nor taken")
	belt._cargo_at = belt.length + Conveyor.UNDER - 1.0
	await physics_frames(4)
	check(list.visible and list.global_position.x < belt.global_position.x + 8.0, "it comes round at the start again")
	belt._cargo_at = belt.length * 0.5
	belt.hurtbox.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"test_player_shot"))
	await physics_frames(2)
	from = list.global_position.x
	await physics_frames(20)
	check(list.global_position.x < from, "with the motor shot it comes back")
	level.player.global_position = list.global_position
	level.player.velocity = Vector2.ZERO
	await physics_frames(8)
	check(StoryItems.owns(&"ch4_ward_list") and not is_instance_valid(belt._cargo), "catching up with it is enough to take it")
	await end_level(level)
	StoryItems.reset_run()


## 會塌的走道：站上去的那一片抖一下就掉、一路跑過去就不會掉；敵人站上去也一樣；空出來之後補回（有人在上方時先不補）；
## 重來（檢查點重建）時一律完整；「減少介面動態」時不抖但照樣會塌。
func _test_crumbling_walkway() -> void:
	var walkway_data := load(WALKWAY_PATH) as CrumblingWalkwayData
	check(walkway_data != null and walkway_data.validate().is_empty(), "the crumbling walkway data is valid: %s" % [walkway_data.validate() if walkway_data != null else ["missing"]])
	if walkway_data == null:
		return
	check(not walkway_data.hint_for("en").is_empty() and not walkway_data.hint_for("ja").is_empty(), "the walkway hint is available in all three languages")
	var bad := CrumblingWalkwayData.new()
	bad.length_tiles = 1
	bad.warn_seconds = NAN
	bad.hint = "x"
	check(bad.validate().size() >= 3, "a too-short walkway, broken timing or a missing translation is reported: %s" % [bad.validate()])
	check(walkway_data.segment_count() == ceili(float(walkway_data.length_tiles) / float(walkway_data.segment_tiles)), "the walkway is split into pieces of the given length")

	var data := LevelData.new()
	data.id = &"crumbling_walkway_test"
	data.layout_path = WALKWAY_MAP
	data.legend = {"K": walkway_data}
	var level := await start_level(data)
	var walkways := _find_all(level, CrumblingWalkway)
	check(walkways.size() == 1, "the map character spawns one crumbling walkway")
	if walkways.is_empty():
		await end_level(level)
		return
	var walkway := walkways[0] as CrumblingWalkway
	var player := level.player
	player.health.setup(999, 0.0)
	var first := walkway.segment_rect(0)
	check(is_equal_approx(first.position.x, 10.0 * 16.0) and is_equal_approx(walkway.deck_top(), 15.0 * 16.0), "the deck starts at the left edge of its cell, level with the top of that cell: %s" % first)
	var top := walkway.deck_top()
	await physics_frames(2)
	SwayKick.graze(level.get_world_2d().direct_space_state, Vector2(first.get_center().x, top - 20.0), Vector2(first.get_center().x, top + 20.0))
	check(walkway._knock[0] > 0.0 and is_zero_approx(walkway._knock[1]) and walkway.segment_state(0) == CrumblingWalkway.Piece.INTACT,
			"a bullet knocks the piece it hits, and that piece still holds")

	# 站著不動：那一片先預警（還站得住），過了預警時間掉下去，人跟著掉。
	var stand := walkway.segment_rect(3)
	player.global_position = Vector2(stand.get_center().x, top)
	player.velocity = Vector2.ZERO
	await physics_frames(6)
	check(walkway.segment_state(3) == CrumblingWalkway.Piece.WARNING and absf(player.global_position.y - top) < 2.0, "the piece under a standing player warns first and still holds: state %d, feet %.1f" % [walkway.segment_state(3), player.global_position.y])
	check(walkway.segment_state(2) == CrumblingWalkway.Piece.INTACT and walkway.segment_state(4) == CrumblingWalkway.Piece.INTACT, "only the piece being stood on crumbles")
	await physics_frames(int(walkway_data.warn_seconds * 60.0) + 20)
	check(walkway.segment_state(3) == CrumblingWalkway.Piece.FALLEN, "the piece falls after the warning time")
	check(player.global_position.y > top + 24.0, "a player who stays still falls with it: feet %.1f, deck %.1f" % [player.global_position.y, top])

	# 補回：上方有人時先不補，人離開才補；補回後又站得住。
	player.set_physics_process(false)
	player.global_position = Vector2(stand.get_center().x, top - 20.0)
	await physics_frames(int(walkway_data.respawn_seconds * 60.0) + 20)
	check(walkway.segment_state(3) == CrumblingWalkway.Piece.FALLEN, "a fallen piece does not return while someone is right above it")
	player.global_position = Vector2(stand.get_center().x, top + 60.0)
	await physics_frames(30)
	check(walkway.is_solid(3), "the piece returns once the space above it is clear")
	await physics_frames(int(CrumblingWalkway.RETURN_SECONDS * 60.0) + 4)
	check(walkway.segment_state(3) == CrumblingWalkway.Piece.INTACT, "the returned piece is whole again")
	player.set_physics_process(true)

	# 一路往右跑：從左邊的平台跑到右邊的平台，不會掉下去；走過的片在身後一片片塌掉。
	player.global_position = Vector2(4.0 * 16.0, top)
	player.velocity = Vector2.ZERO
	await physics_frames(4)
	var fell := [0]
	walkway.segment_fell.connect(func(_index: int) -> void: fell[0] += 1)
	PadInput.press(&"move_right")
	var lowest := top
	var frames_left := 320
	while frames_left > 0 and player.global_position.x < 26.0 * 16.0:
		await physics_frames(1)
		lowest = maxf(lowest, player.global_position.y)
		frames_left -= 1
	PadInput.release(&"move_right")
	check(player.global_position.x >= 26.0 * 16.0 and lowest < top + 3.0, "running straight across reaches the far side without falling: x %.1f, lowest feet %.1f" % [player.global_position.x, lowest])
	var warned := 0
	for i in walkway.segment_count():
		warned += 1 if walkway.segment_state(i) != CrumblingWalkway.Piece.INTACT else 0
	await physics_frames(int(walkway_data.warn_seconds * 60.0) + 10)
	check(warned >= walkway.segment_count() - 1 and fell[0] >= walkway.segment_count() - 1, "the pieces crumble behind the runner (%d warned, %d fell of %d)" % [warned, fell[0], walkway.segment_count()])

	# 敵人站上去也會塌，敵人跟著掉下去。
	await physics_frames(int((walkway_data.respawn_seconds + CrumblingWalkway.RETURN_SECONDS) * 60.0) + 30)
	player.set_physics_process(false)
	player.global_position = Vector2(36.0 * 16.0, top - 200.0)  # 敵人看不到
	var enemy := level._spawn_reinforcement(load(GRUNT_PATH) as EnemyData, Vector2(walkway.segment_rect(5).get_center().x, top))
	var enemy_piece := walkway.segment_at(enemy.global_position.x) if enemy != null else -1
	var enemy_lowest := top
	for i in int(walkway_data.warn_seconds * 60.0) + 60:
		await physics_frames(1)
		if enemy != null and is_instance_valid(enemy):
			enemy_lowest = maxf(enemy_lowest, enemy.global_position.y)
	check(enemy != null and enemy_piece >= 0 and walkway.segment_state(enemy_piece) == CrumblingWalkway.Piece.FALLEN, "an enemy standing on the walkway makes it crumble too")
	check(enemy_lowest > top + 24.0, "the enemy falls with the piece: lowest feet %.1f, deck %.1f, now %s" % [enemy_lowest, top, enemy.global_position if enemy != null and is_instance_valid(enemy) else "gone"])
	player.set_physics_process(true)

	# 「減少介面動態」：不抖，但照樣預警、照樣塌。
	var old_motion := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	await physics_frames(int((walkway_data.respawn_seconds + CrumblingWalkway.RETURN_SECONDS) * 60.0) + 30)
	var still_piece := walkway.segment_rect(1)
	player.global_position = Vector2(still_piece.get_center().x, top)
	player.velocity = Vector2.ZERO
	var max_shake := 0.0
	for i in 12:
		await physics_frames(1)
		max_shake = maxf(max_shake, absf(walkway.shake_offset(1)))
	check(walkway.segment_state(1) == CrumblingWalkway.Piece.WARNING and max_shake == 0.0, "with reduced motion the warning piece does not shake but still warns")
	await physics_frames(int(walkway_data.warn_seconds * 60.0) + 10)
	check(walkway.segment_state(1) == CrumblingWalkway.Piece.FALLEN, "with reduced motion the piece still falls")
	Settings.set_reduce_ui_motion(old_motion)
	check(not walkway.is_in_group(WorldState.GROUP), "the walkway is not part of the checkpoint snapshot")

	# 從檢查點重來：關卡重建，走道一律是完整的（存檔來回）。
	GameState.set_checkpoint(Vector2(4.0 * 16.0, top), {}, {})
	await end_level(level)
	level = await spawn_level(data)
	walkway = _find_all(level, CrumblingWalkway)[0] as CrumblingWalkway
	var whole := true
	for i in walkway.segment_count():
		whole = whole and walkway.segment_state(i) == CrumblingWalkway.Piece.INTACT and walkway.is_solid(i)
	check(whole, "after respawning from a checkpoint every piece is back")
	check(absf(level.player.global_position.x - 4.0 * 16.0) < 2.0, "the player respawns at the checkpoint on the near side")
	await end_level(level)
	GameState.clear_checkpoint()

## 可躲藏的位置：蹲在簾子後面，還沒進入戰鬥的敵人看不到（從面前走過去也一樣）；站起來或蹲在簾子外面就看得到；
## 已經在戰鬥的敵人照常看得到。沒有狀態要存，重建關卡後不留下舊的登記。
func _test_hiding_spot() -> void:
	var spot_data := load(HIDING_PATH) as HidingSpotData
	check(spot_data != null and spot_data.validate().is_empty(), "the hiding spot data is valid: %s" % [spot_data.validate() if spot_data != null else ["missing"]])
	if spot_data == null:
		return
	check(not spot_data.hint_for("en").is_empty() and not spot_data.hint_for("ja").is_empty(), "the hiding spot hint is available in all three languages")
	var bad := HidingSpotData.new()
	bad.width_tiles = 1
	bad.height_tiles = 9
	bad.hint = "x"
	check(bad.validate().size() >= 3, "a too-narrow or too-tall spot, or a missing translation, is reported: %s" % [bad.validate()])

	var data := LevelData.new()
	data.id = &"hiding_spot_test"
	data.layout_path = HIDING_MAP
	data.legend = {"K": spot_data}
	var level := await start_level(data)
	var spots := _find_all(level, HidingSpot)
	check(spots.size() == 1 and HidingSpot._spots.size() == 1, "the map character spawns one hiding spot and registers it once")
	if spots.is_empty():
		await end_level(level)
		return
	var spot := spots[0] as HidingSpot
	var player := level.player
	player.health.setup(999, 0.0)
	var floor_y := spot.global_position.y
	var inside_x := spot.global_position.x + spot.width * 0.5
	check(is_equal_approx(spot.global_position.x, 20.0 * 16.0), "the alcove starts at the left edge of its cell: %.1f" % spot.global_position.x)
	await physics_frames(2)
	var mid := Vector2(inside_x, floor_y - 20.0)
	SwayKick.graze(level.get_world_2d().direct_space_state, mid + Vector2(-60.0, 0.0), mid + Vector2(60.0, 0.0))
	check(spot._sway > 0.5, "a bullet through the curtain makes the strips swing the way it flew")

	# 站在簾子裡：還藏不住。蹲下：藏好了。
	player.global_position = Vector2(inside_x, floor_y)
	player.velocity = Vector2.ZERO
	await physics_frames(4)
	check(not HidingSpot.conceals(player), "standing inside the alcove does not hide the player")
	var heard: Array[StringName] = []
	var listen := func(sound: StringName) -> void: heard.append(sound)
	Sfx.sound_played.connect(listen)
	PadInput.press(&"move_down")
	await physics_frames(4)
	Sfx.sound_played.disconnect(listen)
	check(player.is_crouching and HidingSpot.conceals(player) and spot.is_hiding_player(), "crouching behind the curtain hides the player")
	check(heard.count(HidingSpot.CURTAIN_SOUND) == 1, "slipping behind the curtain rustles the strips once (%s)" % [heard])
	check(player.is_concealed() and player._visual.modulate.r < 0.7, "the hidden player's neon and light are dimmed")

	# 蹲在凹室邊上：慢慢挪進來，腳不會露在簾子外（NE-594）。
	player.global_position.x = spot.global_position.x + HidingSpot.EDGE_MARGIN + 1.0
	await physics_frames(30)
	check(player.global_position.x >= spot.global_position.x + HidingSpot.FRONT_REACH - 0.5, "crouching at the edge tucks the whole body behind the curtain (%.1f px in)" % (player.global_position.x - spot.global_position.x))
	player.global_position.x = inside_x
	await physics_frames(2)

	# 還沒發現玩家的敵人從面前走過去：看不到、不進入戰鬥。
	var enemy := level._spawn_reinforcement(load(GRUNT_PATH) as EnemyData, Vector2(inside_x + 90.0, floor_y))
	if enemy == null:
		check(false, "the hiding fixture spawns a patrolling enemy")
		PadInput.release(&"move_down")
		await end_level(level)
		return
	enemy.facing = -1
	enemy.fsm.transition(&"patrol")
	await physics_frames(2)
	check(not enemy._can_see_target(enemy.data.detect_range), "a relaxed enemy facing the curtain cannot see the crouching player")
	var passed := false
	var engaged := false
	for i in 240:
		await physics_frames(1)
		engaged = engaged or enemy.is_engaged()
		passed = passed or enemy.global_position.x < inside_x - 24.0
	check(passed and not engaged and player.health.current == 999 and player.is_crouching, "a patrolling enemy walks right past (and through) the hidden player without noticing or bumping into him (passed %s, engaged %s, health %d)" % [passed, engaged, player.health.current])

	# 站起來就看得到。
	PadInput.release(&"move_down")
	enemy.global_position = Vector2(inside_x + 60.0, floor_y)
	enemy.facing = -1
	await physics_frames(4)
	check(not HidingSpot.conceals(player) and enemy._can_see_target(enemy.data.detect_range), "standing up in the alcove makes the player visible again")
	check(not player.is_concealed() and is_equal_approx(player._visual.modulate.r, 1.0), "standing up restores the player's colours")

	# 蹲在簾子外面：藏不住。
	enemy.fsm.transition(&"patrol")
	player.global_position = Vector2(spot.global_position.x - 40.0, floor_y)
	PadInput.press(&"move_down")
	await physics_frames(4)
	check(player.is_crouching and not HidingSpot.conceals(player), "crouching outside the curtain does not hide the player")

	# 巡邏的看守（back_sight_scale < 1）背後只看得到近處：跟在後面一段距離不會被發現；太近或面對面就看得到。
	# 一般敵人（預設 1）前後一樣。
	PadInput.release(&"move_down")
	await physics_frames(3)
	var reach := enemy.data.detect_range
	check(is_equal_approx(enemy.data.back_sight_scale, 1.0), "ordinary enemies see the same distance behind them by default")
	enemy.facing = 1
	enemy.global_position = Vector2(player.global_position.x + reach * 0.6, floor_y)
	check(enemy._can_see_target(reach), "an ordinary enemy still notices a player behind it")
	var watcher := level._spawn_reinforcement(load("res://data/enemies/ch2_escort.tres") as EnemyData, Vector2(inside_x + 400.0, floor_y))
	if watcher != null:
		var watch_reach := watcher.data.detect_range
		check(watcher.data.back_sight_scale < 1.0, "the loading-bay escorts are back-blind watchers (%.2f)" % watcher.data.back_sight_scale)
		watcher.facing = 1
		watcher.global_position = Vector2(player.global_position.x + watch_reach * 0.6, floor_y)
		check(not watcher._can_see_target(watch_reach), "a patrolling watcher does not notice a player well behind its back")
		watcher.global_position = Vector2(player.global_position.x + watch_reach * watcher.data.back_sight_scale * 0.5, floor_y)
		check(watcher._can_see_target(watch_reach), "a patrolling watcher still notices a player right behind it")
		watcher.facing = -1
		watcher.global_position = Vector2(player.global_position.x + watch_reach * 0.6, floor_y)
		check(watcher._can_see_target(watch_reach), "facing the player, the watcher sees the same distance")
		watcher.queue_free()
	else:
		check(false, "the watcher enemy spawns")
	PadInput.press(&"move_down")
	await physics_frames(3)

	# 已經在戰鬥（被警報引來）的敵人照常看得到。
	player.global_position = Vector2(inside_x, floor_y)
	await physics_frames(4)
	enemy.global_position = Vector2(inside_x + 60.0, floor_y)
	enemy.raise_alert(player.global_position, 3.0)
	check(HidingSpot.conceals(player) and enemy.is_engaged() and enemy._can_see_target(enemy.data.detect_range), "an enemy already in the fight still sees the player behind the curtain")
	PadInput.release(&"move_down")

	# 「減少介面動態」：人穿過簾子時條簾不晃。
	enemy.queue_free()
	var old_motion := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	player.global_position = Vector2(spot.global_position.x - 20.0, floor_y)
	PadInput.press(&"move_right")
	var max_drift := 0.0
	for i in 30:
		await physics_frames(1)
		max_drift = maxf(max_drift, absf(spot.strip_offset(3)))
	PadInput.release(&"move_right")
	check(max_drift == 0.0, "with reduced motion the strip curtain does not sway")
	Settings.set_reduce_ui_motion(old_motion)
	player.global_position = Vector2(spot.global_position.x - 20.0, floor_y)
	PadInput.press(&"move_right")
	max_drift = 0.0
	for i in 30:
		await physics_frames(1)
		max_drift = maxf(max_drift, absf(spot.strip_offset(3)))
	PadInput.release(&"move_right")
	check(max_drift > 0.2, "walking through the curtain makes the strips sway (%.2f px)" % max_drift)

	# 從檢查點重來：關卡重建，舊的登記被清掉、新的一處登記一次，玩家站著就沒有藏著。
	GameState.set_checkpoint(Vector2(3.5 * 16.0, floor_y), {}, {})
	await end_level(level)
	check(HidingSpot._spots.is_empty(), "leaving the level clears the hiding spot registry")
	level = await spawn_level(data)
	check(HidingSpot._spots.size() == 1 and not HidingSpot.conceals(level.player), "after respawning there is exactly one hiding spot and the player starts out in the open")
	await end_level(level)
	GameState.clear_checkpoint()

func _latch_doors(level: Level) -> Array[Gate]:
	var doors: Array[Gate] = []
	for node in level._entities.get_children():
		if node is Gate and (node as Gate).data.is_latch_door():
			doors.append(node)
	return doors


## 拉開的門閂門在正式區域裡永久開著（NE-430 補修）：離區再回、死亡重來、存檔讀檔都維持。
func _test_latch_door_persists() -> void:
	for path in ["res://data/levels/ch3_office_hall.tres", "res://data/levels/ch3_clinic.tres", "res://data/levels/ch3_showroom.tres"]:
		var data := load(path) as LevelData
		var level := await start_level(data)
		var doors := _latch_doors(level)
		check(not doors.is_empty(), "%s has a latch door" % path)
		if doors.is_empty():
			await end_level(level)
			continue
		var key := doors[0].state_key()
		check(doors[0].open_latch(), "%s: the latch slides open" % path)
		# 離開區域再回來。
		var portal: Portal = level._portals.values()[0]
		var portal_id := portal.data.id
		level._on_portal_used(portal)
		await end_level(level)
		GameState.pending_portal = portal_id
		level = await spawn_level(data)
		check(_door_open(level, key), "%s: the latch door stays open after leaving and coming back" % path)
		# 死亡重來（檢查點在拉開之前）。
		var lethal := DamageInfo.create(9999, Combat.Team.ENEMY, &"test")
		lethal.ignore_invulnerability = true
		level.player.health.take_damage(lethal)
		await frames(6)
		await end_level(level)
		GameState.pending_portal = &""
		level = await spawn_level(data)
		check(_door_open(level, key), "%s: the latch door stays open after dying and respawning" % path)
		# 存檔讀檔：整份存檔經過清理再套回。
		var saved := RunSnapshot.capture(path, level.run_snapshot())
		await end_level(level)
		var prepared := RunSnapshot.prepare(saved)
		check(not prepared.has("error"), "%s: the run save is valid: %s" % [path, prepared.get("error", "")])
		if not prepared.has("error"):
			RunSnapshot.apply(prepared["data"], false)
			level = Level.new()
			level.configure(data)
			level.configure_resume(prepared["data"].get("runtime", {}))
			runner.get_tree().root.add_child(level)
			await frames(3)
			check(_door_open(level, key), "%s: the latch door stays open after saving and loading" % path)
			await end_level(level)


const ROUTE_CHECKS := preload("res://tests/helpers/destination_save_checks.gd")


## 走真正的 Main 路由與存檔寫入：拉開 → 經出入口離開 → 回來；拉開 → 死亡重來；拉開 → 讀存檔。
func _test_latch_door_main_routes() -> void:
	var auto := Story.auto_skip
	Story.auto_skip = true
	var path := "res://data/levels/ch3_office_hall.tres"
	var data := load(path) as LevelData
	var directory := "user://ne430-latch-route"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var level := await start_level(data)
	GameState.story_autosave = false
	var doors := _latch_doors(level)
	if doors.is_empty():
		check(false, "the office hall has its latch door")
		await end_level(level)
		return
	var key := doors[0].state_key()
	doors[0].open_latch()
	var main = ROUTE_CHECKS.RouteMain.new()
	main._active_run = true
	main._run_store = RunSaveStore.new(directory.path_join("route.json"))
	main._run_store.validator = RunSnapshot.prepare
	# 離開：經出入口到下一區，再從那一區的出入口回來。
	var out: Portal
	for portal: Portal in level._portals.values():
		if ResourceLoader.exists(portal.data.target_level) and portal.data.target_level != path:
			out = portal
			break
	main._screen = level
	main._level_path = path
	var next_path := out.data.target_level
	level._on_portal_used(out)
	await main._on_area_requested(next_path)
	await frames(2)
	check(main.loaded == [next_path], "the real area route loads the next area")
	await end_level(level)
	var other := await _spawn_from_main(main, load(next_path) as LevelData)
	var back: Portal
	for portal: Portal in other._portals.values():
		if portal.data.target_level == path:
			back = portal
	check(back != null, "the next area has a way back to the office hall")
	if back != null:
		main._screen = other
		main._level_path = next_path
		main.loaded.clear()
		other._on_portal_used(back)
		await main._on_area_requested(path)
		await frames(2)
		await end_level(other)
		level = await _spawn_from_main(main, data)
		check(_door_open(level, key), "real route: the latch door stays open after leaving and coming back")
		# 死亡重來：走 Main 的重來路由。
		main._screen = level
		main._level_path = path
		main.loaded.clear()
		level.player.health.kill(null)
		await frames(8)
		await main._on_retry_requested(level)
		await frames(2)
		await end_level(level)
		level = await _spawn_from_main(main, data)
		check(_door_open(level, key), "real route: the latch door stays open after dying and respawning")
		# 讀存檔：用真正的寫入與讀取，像冷啟動繼續遊戲。
		main._screen = level
		main._level_path = path
		main._save_run(true)
		await frames(2)
		var saved: Dictionary = main._run_store.read()
		await end_level(level)
		check(not saved.is_empty(), "the real writer produced a readable save")
		if not saved.is_empty():
			RunSnapshot.apply(saved, false)
			main._resume_runtime = saved.get("runtime", {})
			level = await _spawn_from_main(main, data)
			check(_door_open(level, key), "real route: the latch door stays open after continuing from the save")
			await end_level(level)
	else:
		await end_level(other)
	main._screen = null
	main.free()
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	Story.auto_skip = auto


const RIFLE_AREA := "res://data/levels/ch1_vault.tres"
const RIFLE_GRANT := "res://data/weapon_grants/ch1_rifle.tres"
const SHOTGUN_GRANT := "res://data/weapon_grants/ch2_shotgun.tres"
const MED_PATH_PROPS := "res://data/consumables/med_injector.tres"


func _grant_station(level: Level) -> WeaponGrantStation:
	for node in level._entities.get_children():
		if node is WeaponGrantStation and not node.is_queued_for_deletion():
			return node
	return null


func _has_rifle(level: Level) -> bool:
	return is_instance_valid(level.player) and level.player.loadout.find_slot(&"rifle") >= 0


func _stand_at_station(level: Level, station: WeaponGrantStation) -> void:
	level.player.global_position = station.global_position + Vector2(-10.0, -1.0)
	level.player.velocity = Vector2.ZERO
	await physics_frames(6)


## 章節武器取得（NE-433）：資料、旗標前架上沒有槍、按互動鍵拿起、回饋、彈藥、退回之前的檢查點也還在。
func _test_weapon_grant() -> void:
	var grant := load(RIFLE_GRANT) as WeaponGrantData
	check(grant != null and grant.validate().is_empty() and grant.weapon.id == &"rifle" and grant.requires_flag == &"watchdog_defeated" and grant.mount != null,
			"the chapter one rifle grant is valid data: %s" % [grant.validate() if grant != null else ["missing"]])
	var broken := WeaponGrantData.new()
	broken.id = &"broken_grant"
	check(broken.validate().size() == 1 and broken.validate()[0].contains("broken_grant"), "a grant without a weapon is reported by name")
	var shotgun := load(SHOTGUN_GRANT) as WeaponGrantData
	check(shotgun != null and shotgun.validate().is_empty() and shotgun.weapon.id == &"spread", "the chapter two shotgun grant is valid data")
	for pair: Array in [["res://data/weapon_grants/ch3_laser.tres", &"laser"], ["res://data/weapon_grants/ch4_railgun.tres", &"railgun"]]:
		var later := load(pair[0]) as WeaponGrantData
		check(later != null and later.validate().is_empty() and later.weapon.id == pair[1], "%s is valid grant data" % pair[0])
	var railgun := load("res://data/weapons/railgun.tres") as WeaponData
	check(railgun.recoil > (load("res://data/weapons/pistol.tres") as WeaponData).recoil and railgun.magazine_size + railgun.max_reserve <= 12,
			"the railgun pays for piercing shields: it kicks the player back and carries at most twelve rounds")
	check(Loadout.slot_limit() == 6, "the weapon bar has six slots from the player tuning data")
	var auto := Story.auto_skip
	Story.auto_skip = true
	var data := load(RIFLE_AREA) as LevelData
	var level := await start_level(data)
	var station := _grant_station(level)
	check(station != null and station.grant == grant, "the deep warehouse places the rifle on its rack")
	if station == null:
		await end_level(level)
		Story.auto_skip = auto
		return
	check(level.hud.weapon_bar.row_count() == 6 and is_equal_approx(level.hud.weapon_bar.position.y + WeaponBar.height_for(6), Hud.WEAPON_BAR_BOTTOM),
			"the HUD keeps room for six weapon rows ending at the usual bottom margin")
	check(level.hud.weapon_bar.shown_rows() == 1, "only the owned pistol row is shown, with no empty slots listed")
	# 看門狗倒下之前：架上沒有槍、按互動鍵沒有作用。記一個拿到之前的檢查點。
	GameState.set_checkpoint(level.player.global_position, level.player.checkpoint_snapshot(), {}, Progression.snapshot())
	await _stand_at_station(level, station)
	await _press_interact()
	check(station.is_waiting() and not station._gun.visible and not station.interaction_available() and not _has_rifle(level),
			"before the watchdog falls the rack is empty and nothing can be taken")
	# 看門狗倒下：槍出現在架上，走近按互動鍵才拿起（不是走過去就吸進來）。
	GameState.set_flag(&"watchdog_defeated")
	await physics_frames(2)
	check(station._gun.visible and station._light.visible and station.interaction_available(), "once the watchdog is down the rifle waits on the lit rack")
	check(not _has_rifle(level), "standing at the rack does not take the rifle by itself")
	var noises: Array[float] = []
	var listen := func(_at: Vector2, loudness: float) -> void: noises.append(loudness)
	EventBus.world_noise.connect(listen)
	await _press_interact()
	EventBus.world_noise.disconnect(listen)
	check(noises.is_empty(), "taking a gun off the rack makes no noise that enemies can hear")
	var slot := level.player.loadout.find_slot(&"rifle")
	check(slot == 1 and level.player.loadout.active_slot == slot, "pressing interact takes the rifle into the second slot and switches to it")
	check(station.taken and not station._gun.visible and not station.interaction_available(), "the rack is empty after taking the rifle")
	check(level.player._visual.is_checking_weapon(), "Rin gives the new rifle a short check")
	check(level.hud.weapon_bar.is_announcing() and level.hud.weapon_bar.hint_text() == InputBindings.format(grant.hint_for(Story.language)),
			"the new slot lights up with the switching hint beside it")
	check(level.hud.weapon_bar.shown_rows() == 2 and is_equal_approx(level.hud.weapon_bar.row_y(slot), WeaponBar.height_for(6) - WeaponBar.height_for(1)),
			"the rifle's row appears at the bottom of the weapon bar")
	check(not level.hud.weapon_bar.is_hint_visible(), "the hint waits a moment to pick a free spot before it is drawn")
	var spots: Array[Rect2] = [Rect2(0, 0, 10, 10), Rect2(0, -20, 10, 10)]
	check(WeaponBar.pick_hint_spot(spots, func(spot: Rect2) -> bool: return spot.position.y == 0.0) == spots[1],
			"a spot covered by a world prompt is skipped for the next free one")
	check(WeaponBar.pick_hint_spot(spots, func(_spot: Rect2) -> bool: return true) == spots[0], "when every spot is covered the first one is used")
	await runner.get_tree().create_timer(WeaponBar.HINT_LEAD + 0.1).timeout
	check(level.hud.weapon_bar.is_hint_visible() and level.hud.weapon_bar.hint_world_rect().has_area(), "after the short lead the hint appears in the spot it picked")
	await frames(40)
	check(not level.player._visual.is_checking_weapon(), "the check ends within half a second")
	# 彈藥：用完可以換回手槍，電話亭補滿。
	var rifle := level.player.loadout.weapon_in(slot)
	level.player.loadout.set_ammo(slot, 0, 0)
	check(not level.player.loadout.can_select(slot), "an empty rifle cannot be selected")
	level.player.loadout.cycle(1)
	check(level.player.loadout.active_slot == Loadout.PRIMARY, "an empty rifle cycles back to the pistol")
	level.player.loadout.refill_all()
	check(level.player.loadout.reserve_in(slot) == rifle.max_reserve and level.player.loadout.mag_in(slot) == rifle.magazine_size, "a phone booth refill restores the rifle's ammo")
	# 從暫停選單回到拿到之前的檢查點：架子記得槍已經拿走，裝備卻從檢查點還原，所以步槍要寫進檢查點。
	level._request_retry()
	await frames(2)
	await end_level(level)
	level = await spawn_level(data)
	station = _grant_station(level)
	check(_has_rifle(level), "retrying from the pause menu to a checkpoint from before the pickup keeps the rifle")
	check(station != null and station.taken and not station._gun.visible, "the rack stays empty after the pause-menu retry")
	# 死在拿到之前的檢查點：重來後步槍還在。
	level.player.health.kill(null)
	await frames(8)
	await end_level(level)
	level = await spawn_level(data)
	check(_has_rifle(level), "dying back to a checkpoint from before the pickup keeps the rifle")
	check(_grant_station(level) != null and _grant_station(level).taken, "the rack stays empty after respawning")
	await end_level(level)
	GameState.clear_checkpoint()
	Story.auto_skip = auto


## 破甲等級（NE-433）：子彈資料的等級帶進每一發的傷害資訊；手槍 0、雷射 1、軌道砲 2（比較在敵人線的受擊盒）。
func _test_guard_pierce() -> void:
	for pair: Array in [["res://data/weapons/pistol.tres", 0], ["res://data/weapons/rifle.tres", 0], ["res://data/weapons/spread.tres", 0],
			["res://data/weapons/laser.tres", 1], ["res://data/weapons/railgun.tres", 2]]:
		var weapon := load(pair[0]) as WeaponData
		var shot := Projectile.new()
		shot.spec = weapon.projectile
		var info := shot._make_damage()
		check(info.guard_pierce == int(pair[1]), "%s shots carry pierce level %d (%d)" % [weapon.id, pair[1], info.guard_pierce])
		shot.free()


## 任務地圖：章節武器取得在旗標成立前不標（不劇透），拿走之後也不標（NE-433）。
func _test_weapon_grant_marker() -> void:
	var grant := load(RIFLE_GRANT) as WeaponGrantData
	var marker := {"kind": "pickup", "resource": grant, "cell": Vector2i(10, 48)}
	check(QuestMapIndex.hides_marker(marker, {}), "the rifle is not marked before the watchdog falls")
	check(not QuestMapIndex.hides_marker(marker, {"watchdog_defeated": true}), "the rifle is marked once it waits on the rack")
	check(QuestMapIndex.hides_marker(marker, {"watchdog_defeated": true}, {"weapon_grant@10,48": true}), "the rifle is not marked after it was taken")
	check(not QuestMapIndex.hides_marker({"kind": "pickup", "resource": load(MED_PATH_PROPS), "cell": Vector2i(1, 1)}, {}), "other pickups keep their markers")


## 登記過的電話亭才有的線路（NE-572）：旗標成立以前地圖不標、不拿來指路、走過去也沒有互動；擺設畫好的亭子不標成復原點。
func _test_line_hidden_until_open() -> void:
	const YARD := "res://data/levels/ch6_broadcast_outside.tres"
	const ALLEY := "res://data/levels/ch5_phone_alley.tres"
	const FLAG := "ch6_b10_registered"
	var index := QuestMapIndex.new()
	for path: String in [YARD, ALLEY]:
		index.add_area(load(path))
	check(index.next_exit(ALLEY, YARD, {}, true).is_empty() and index.edges(YARD, {}).is_empty(), "a line that is not registered is no way at all")
	check(not index.next_exit(ALLEY, YARD, {FLAG: true}).is_empty() and index.edges(YARD, {FLAG: true}).size() == 1, "the registered line leads to the yard")
	for path: String in [YARD, ALLEY]:
		for marker: Dictionary in index.areas[path]["markers"]:
			var portal := marker.get("resource") as PortalData
			if marker["kind"] != "checkpoint" and (portal == null or not portal.hidden_until_open or String(portal.requires_flag) != FLAG):
				continue
			check(QuestMapIndex.hides_marker(marker, {}) and not QuestMapIndex.hides_marker(marker, {FLAG: true}), "%s in %s is marked once it is registered" % [marker["kind"], path.get_file()])
	var locked := PortalData.new()
	locked.target_level = ALLEY
	locked.requires_flag = &"test_line_unregistered"
	var portal := Portal.new()
	portal.configure(locked, Vector2i.ZERO)
	portal._player_in_range = true
	check(portal.interaction_available(), "an ordinary locked door still answers")
	locked.hidden_until_open = true
	check(not portal.interaction_available(), "a hidden line does not")
	portal.free()


## 走真正的 Main 路由：拿到步槍 → 離開倉庫深處再回來 → 死亡重來 → 存檔讀檔，步槍都還在、架上不再有槍（NE-433）。
func _test_weapon_grant_main_routes() -> void:
	var auto := Story.auto_skip
	Story.auto_skip = true
	var data := load(RIFLE_AREA) as LevelData
	var directory := "user://ne433-grant-route"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var level := await start_level(data)
	GameState.story_autosave = false
	GameState.set_flag(&"watchdog_defeated")
	var station := _grant_station(level)
	if station == null:
		check(false, "the deep warehouse places the rifle on its rack")
		await end_level(level)
		Story.auto_skip = auto
		return
	await _stand_at_station(level, station)
	check(station.take(level.player) and _has_rifle(level), "the rifle is taken before the route checks")
	var main = ROUTE_CHECKS.RouteMain.new()
	main._active_run = true
	main._run_store = RunSaveStore.new(directory.path_join("route.json"))
	main._run_store.validator = RunSnapshot.prepare
	var out: Portal
	for portal: Portal in level._portals.values():
		if ResourceLoader.exists(portal.data.target_level) and portal.data.target_level != RIFLE_AREA:
			out = portal
			break
	var next_path := out.data.target_level
	main._screen = level
	main._level_path = RIFLE_AREA
	level._on_portal_used(out)
	await main._on_area_requested(next_path)
	await frames(2)
	await end_level(level)
	var other := await _spawn_from_main(main, load(next_path) as LevelData)
	check(_has_rifle(other), "real route: the rifle comes along to the next area")
	var back: Portal
	for portal: Portal in other._portals.values():
		if portal.data.target_level == RIFLE_AREA:
			back = portal
	if back != null:
		main._screen = other
		main._level_path = next_path
		other._on_portal_used(back)
		await main._on_area_requested(RIFLE_AREA)
		await frames(2)
		await end_level(other)
		level = await _spawn_from_main(main, data)
		check(_has_rifle(level) and _grant_station(level).taken, "real route: back in the deep warehouse the rifle is kept and the rack is empty")
		main._screen = level
		main._level_path = RIFLE_AREA
		level.player.health.kill(null)
		await frames(8)
		await main._on_retry_requested(level)
		await frames(2)
		await end_level(level)
		level = await _spawn_from_main(main, data)
		check(_has_rifle(level) and _grant_station(level).taken, "real route: the rifle is kept after dying and respawning")
		main._screen = level
		main._level_path = RIFLE_AREA
		main._save_run(true)
		await frames(2)
		var saved: Dictionary = main._run_store.read()
		await end_level(level)
		if not saved.is_empty():
			RunSnapshot.apply(saved, false)
			main._resume_runtime = saved.get("runtime", {})
			level = await _spawn_from_main(main, data)
			check(_has_rifle(level) and _grant_station(level).taken, "real route: the rifle is kept after continuing from the save")
			await end_level(level)
		else:
			check(false, "the real writer produced a readable save")
	else:
		check(false, "the next area has a way back to the deep warehouse")
		await end_level(other)
	main._screen = null
	main.free()
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	GameState.clear_checkpoint()
	Story.auto_skip = auto


func _spawn_from_main(main: Node, data: LevelData) -> Level:
	var level := Level.new()
	level.configure(data)
	if not main._resume_runtime.is_empty():
		level.configure_resume(main._resume_runtime)
		main._resume_runtime = {}
	runner.get_tree().root.add_child(level)
	await frames(3)
	return level


func _door_open(level: Level, key: String) -> bool:
	for door in _latch_doors(level):
		if door.state_key() == key:
			return door.is_open
	return false


func _press_interact() -> void:
	PadInput.press(&"interact")
	await physics_frames(2)
	PadInput.release(&"interact")
	await physics_frames(2)


## 門閂門（NE-430）：只有門閂那一側拉得開，另一側只有提示；打開後一直開著，跟著檢查點；資料不合理時指出是哪一項。
func _test_latch_door() -> void:
	var door_data := load(LATCH_PATH) as MechanismData
	check(door_data != null and door_data.validate().is_empty() and door_data.is_latch_door(), "the latch door data is valid: %s" % [door_data.validate() if door_data != null else ["missing"]])
	if door_data == null:
		return
	var bad := MechanismData.new()
	bad.id = &"bad_latch"
	bad.kind = MechanismData.Kind.SWITCH
	bad.channel = &"x"
	bad.latch_side = 1
	check(not bad.validate().is_empty(), "a latch on something that is not a gate is reported")
	var mute := door_data.duplicate() as MechanismData
	mute.latch_blocked_text = ""
	check(not mute.validate().is_empty(), "a latch door without its far-side text is reported")
	check((load(GATE_PATH) as MechanismData).latch_side == 0, "ordinary gates have no latch")

	var data := LevelData.new()
	data.id = &"latch_door_test"
	data.layout_path = LATCH_MAP
	data.legend = {"L": door_data}
	var level := await start_level(data)
	var door := _find_at(level, Gate, 20) as Gate
	check(door != null and not door.is_open, "the latch door starts closed")
	if door == null:
		await end_level(level)
		return
	var player := level.player
	var floor_y := door.global_position.y
	# 另一側（左邊）：只有提示，按互動鍵沒有作用。
	player.global_position = Vector2(door.global_position.x - 24.0, floor_y)
	await physics_frames(4)
	check(not door.interaction_available() and door._prompt.text == door_data.latch_blocked_text_for(Story.language), "from the far side the door only says it is latched from the other side")
	await _press_interact()
	check(not door.is_open, "pressing interact on the far side does nothing")
	check(door._prompt.is_rejecting(), "the far-side press gets the shared refusal feedback")
	# 門閂那一側（右邊）：拉開。
	player.global_position = Vector2(door.global_position.x + 24.0, floor_y)
	await physics_frames(4)
	check(door.interaction_available() and door._prompt.text == door_data.hint_for(Story.language), "on the latch side the prompt offers to slide the latch")
	await _press_interact()
	check(door.is_open and not door.interaction_available(), "sliding the latch opens the door for good")
	check(WorldState.capture(runner.get_tree()).get(door.state_key()) == true, "the open latch door is part of the checkpoint snapshot")
	# 從檢查點重來：門還開著，可以從左邊直接走過去。
	GameState.set_checkpoint(Vector2(3.5 * 16.0, floor_y), {}, WorldState.capture(runner.get_tree()))
	await end_level(level)
	level = await spawn_level(data)
	door = _find_at(level, Gate, 20) as Gate
	check(door.is_open, "after respawning the latch door stays open as a shortcut")
	level.player.global_position = Vector2(door.global_position.x - 40.0, floor_y)
	PadInput.press(&"move_right")
	await physics_frames(40)
	PadInput.release(&"move_right")
	check(level.player.global_position.x > door.global_position.x + 8.0, "the player walks straight through the opened shortcut")
	await end_level(level)
	GameState.clear_checkpoint()

static func _puzzle_data(solve: Dictionary[StringName, bool]) -> PuzzleRoomData:
	var room := PuzzleRoomData.new()
	room.id = &"puzzle_test"
	room.hint = "兩個開關都要拉。"
	room.localized_hints = {"en": "Both levers matter.", "ja": "両方のレバーが必要。"}
	room.start_cell_x = 5
	room.end_cell_x = 30
	room.solve_states = solve
	room.reset_channel = &"b"
	room.cue_group = MechanismSwitch.GROUP
	room.recovery = PuzzleRoomData.Recovery.RESET_SWITCH
	room.hint_seconds = 10.0
	room.text_hint_seconds = 5.0
	room.reward_credits = 30
	return room


static func _puzzle_level(room: PuzzleRoomData) -> LevelData:
	var lever_c := MechanismData.new()
	lever_c.id = &"switch_c"
	lever_c.kind = MechanismData.Kind.SWITCH
	lever_c.channel = &"c"
	var data := LevelData.new()
	data.id = &"puzzle_room_test"
	data.layout_path = PUZZLE_MAP
	data.legend = {"s": load(SWITCH_PATH), "G": load(GATE_PATH), "r": load("res://data/props/switch_b.tres"), "c": lever_c}
	data.puzzle_rooms = [room]
	return data


## 謎題房：進房提示目標、卡住一段時間才提示方向、達到完成條件才解開並只給一次獎勵、重置開關讓機關回到進房時的樣子、
## 解開的狀態跟著檢查點；資料不合理時指出是哪一項。
func _test_puzzle_room() -> void:
	var bad := PuzzleRoomData.new()
	bad.end_cell_x = 0
	bad.hint_seconds = NAN
	bad.hint = "x"
	bad.reset_channel = &"a"
	bad.solve_states = {&"a": true}
	var bad_problems := "；".join(bad.validate())
	check(bad.validate().size() >= 5 and bad_problems.contains("cue_group") and bad_problems.contains("recovery"),
			"a broken range, timing, overlapping reset channel, missing translation, missing world cue or missing dead-end rule is reported: %s" % bad_problems)
	var stays := _puzzle_data({&"a": true})
	stays.recovery = PuzzleRoomData.Recovery.PARTS_STAY
	check("".join(stays.validate()).contains("recovery_note"), "a room that keeps its parts must say why they cannot be lost")
	stays.reset_channel = &""
	stays.recovery = PuzzleRoomData.Recovery.RESET_SWITCH
	check("".join(stays.validate()).contains("reset_channel"), "a room that relies on a reset switch must name its channel")
	var room := _puzzle_data({&"a": true, &"c": true})
	check(room.validate().is_empty(), "the test puzzle room data is valid: %s" % [room.validate()])
	var unwired := _puzzle_data({&"zz": true})
	unwired.open_channel = &"nowhere"
	var wiring := unwired.channel_problems({&"a": true, &"b": true}, {&"a": true, &"b": true})
	check(wiring.size() == 2 and wiring[0].contains("puzzle_test") and wiring[0].contains("zz") and wiring[1].contains("nowhere"),
			"a room whose condition or exit channel has no switch or gate in the area names the room and the channel: %s" % [wiring])
	# 第一章倉庫深處的儲物間（第一個正式的謎題房）：資料合理、頻道在那一區都接得上。
	var vault := load("res://data/levels/ch1_vault.tres") as LevelData
	var vault_switches := {}
	var vault_channels := {}
	for resource: Variant in vault.legend.values():
		if resource is MechanismData and (resource as MechanismData).channel != &"":
			vault_channels[(resource as MechanismData).channel] = true
			if (resource as MechanismData).kind == MechanismData.Kind.SWITCH:
				vault_switches[(resource as MechanismData).channel] = true
	check(vault.puzzle_rooms.size() == 1, "the chapter-one vault has its storeroom puzzle room")
	for vault_room in vault.puzzle_rooms:
		var vault_problems := vault_room.validate()
		vault_problems.append_array(vault_room.channel_problems(vault_switches, vault_channels))
		check(vault_problems.is_empty(), "the vault storeroom room data is valid and wired: %s" % [vault_problems])
	var data := _puzzle_level(room)
	var toasts: Array[String] = []
	var record := func(text: String) -> void: toasts.append(text)
	EventBus.toast_requested.connect(record)
	var level := await start_level(data)
	var rooms := runner.get_tree().get_nodes_in_group(PuzzleRoom.GROUP)
	check(rooms.size() == 1, "the level spawns its puzzle room")
	if rooms.is_empty():
		EventBus.toast_requested.disconnect(record)
		await end_level(level)
		return
	var puzzle := rooms[0] as PuzzleRoom
	var lever_a := _find_at(level, ChannelSwitch, 8) as ChannelSwitch
	var lever_c := _find_at(level, ChannelSwitch, 12) as ChannelSwitch
	var reset_lever := _find_at(level, ChannelSwitch, 16) as ChannelSwitch
	var gate := _find_at(level, Gate, 22) as Gate
	var player := level.player
	player.set_physics_process(false)

	# 進房：不跳字（目標由房裡的東西與機關自己的提示交代）。
	player.global_position = Vector2(10.0 * 16.0, 20.0 * 16.0)
	await physics_frames(3)
	check(toasts.is_empty(), "entering the room shows no text: %s" % [toasts])

	# 只拉一個開關：還沒解開；重置後開關與閘門回到進房時的樣子。
	lever_a.toggle()
	await physics_frames(3)
	check(gate.is_open and not puzzle.is_solved, "one lever alone opens its gate but does not solve the room")
	reset_lever.toggle()
	await physics_frames(3)
	check(not lever_a.active and not gate.is_open and not puzzle.is_solved, "the reset lever puts the levers and gates back as they were on entry")

	# 卡住一段時間：先是房裡的開關亮一下（不出字），再過一段時間才出一句文字。
	check(not puzzle.hint_shown() and not puzzle.cue_shown(), "no hint before the player has been stuck for a while")
	await physics_frames(int(room.hint_seconds * 60.0) + 10)
	check(puzzle.cue_shown() and not puzzle.hint_shown() and float(lever_c.get(&"_nudge")) > 0.0,
			"after the set time the levers in the room light up first, without text")
	await physics_frames(int(room.text_hint_seconds * 60.0) + 10)
	check(puzzle.hint_shown() and toasts.has(room.hint), "only after the second wait does the one-line hint appear")

	# 兩個開關都拉：解開、給一次獎勵；再拉重置不會把解開的房間關回去。
	var before := Progression.credits
	lever_a.toggle()
	lever_c.toggle()
	await physics_frames(3)
	check(puzzle.is_solved and Progression.credits == before + room.reward_credits, "meeting every condition solves the room and pays once: %d -> %d" % [before, Progression.credits])
	check(not puzzle.reset(), "a solved room cannot be reset")
	check(WorldState.capture(runner.get_tree()).get(puzzle.state_key()) == true, "the solved state is part of the checkpoint snapshot")

	# 從檢查點重來：解開的狀態還在，不會再給一次獎勵。
	GameState.set_checkpoint(Vector2(4.0 * 16.0, 20.0 * 16.0), {}, WorldState.capture(runner.get_tree()))
	await end_level(level)
	level = await spawn_level(data)
	var respawn_credits := Progression.credits
	puzzle = runner.get_tree().get_nodes_in_group(PuzzleRoom.GROUP)[0] as PuzzleRoom
	gate = _find_at(level, Gate, 22) as Gate
	level.player.set_physics_process(false)
	level.player.global_position = Vector2(10.0 * 16.0, 20.0 * 16.0)
	await physics_frames(5)
	check(puzzle.is_solved and gate.is_open and Progression.credits == respawn_credits, "after respawning the room stays solved, its gate stays open and nothing is paid again (solved %s, gate %s, credits %d -> %d)" % [puzzle.is_solved, gate.is_open, respawn_credits, Progression.credits])
	await end_level(level)
	GameState.clear_checkpoint()

	# 沒有開關條件的房間：走過終點就算解開。
	var reach_room := _puzzle_data({})
	reach_room.reset_channel = &""
	reach_room.recovery = PuzzleRoomData.Recovery.PARTS_STAY
	reach_room.recovery_note = "沒有會用掉的東西。"
	level = await start_level(_puzzle_level(reach_room))
	puzzle = runner.get_tree().get_nodes_in_group(PuzzleRoom.GROUP)[0] as PuzzleRoom
	level.player.set_physics_process(false)
	level.player.global_position = Vector2(10.0 * 16.0, 20.0 * 16.0)
	await physics_frames(3)
	check(not puzzle.is_solved, "a reach-the-end room is not solved while the player is still inside")
	level.player.global_position = Vector2(32.0 * 16.0, 20.0 * 16.0)
	await physics_frames(3)
	check(puzzle.is_solved, "walking past the end solves a room without lever conditions")
	await end_level(level)
	EventBus.toast_requested.disconnect(record)
	await _test_vault_cache_no_dead_end()
	await _test_mezz_storeroom()


## 第一章倉庫的儲物間（NE-473）不會卡死：落地的貨箱打不壞、推不動、留在開關下方；檢查點（存檔與死亡重生共用）還原後
## 貨箱仍在地上、房間沒解開時還能上去；解開之後回來，房間、閘門與貨箱都保持原樣。
func _test_vault_cache_no_dead_end() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var vault := load("res://data/levels/ch1_vault.tres") as LevelData
	var level := await start_level(vault)
	var crate := _vault_crate()
	check(crate != null and crate.is_hanging(), "the storeroom crate hangs at column 110")
	if crate == null:
		await end_level(level)
		return
	var spot := crate.global_position
	crate.nudge()
	check(float(crate.get(&"_nudge")) > 0.0, "the hanging crate can be nudged as the room's first hint")
	crate.release()
	for i in 90:
		await physics_frames(1)
		if not crate.is_hanging() and crate.drop_height() <= 0.0:
			break
	check(crate.state == SuspendedLoad.State.LANDED, "the shot crate lands")
	await physics_frames(2)
	var shape := crate.get_child(0) as CollisionShape2D
	crate.release()  # 再打一次：已經落地就不做事
	await physics_frames(2)
	check(crate.state == SuspendedLoad.State.LANDED and not crate.hurtbox.enabled and crate is StaticBody2D and not shape.disabled
			and crate.global_position == spot,
			"the landed crate cannot be shot apart or pushed: it stays a solid block under the ledge (hurtbox %s, solid %s, moved %s)"
			% [crate.hurtbox.enabled, not shape.disabled, crate.global_position - spot])
	# 倉庫是持久區域：死亡或離開時把世界狀態存進本輪（存檔也存這一份）。
	level.call(&"_save_area_state", 0.0)
	await end_level(level)
	level = await spawn_level(vault)
	crate = _vault_crate()
	var room := runner.get_tree().get_nodes_in_group(PuzzleRoom.GROUP)[0] as PuzzleRoom
	check(crate != null and crate.state == SuspendedLoad.State.LANDED and not room.is_solved,
			"after dying or leaving and coming back the crate is still on the floor and the room is still open to solve")
	# 解開後回來：房間、閘門、貨箱都保持原樣。
	var lever: MechanismSwitch
	var gate: Gate
	for node in runner.get_tree().get_nodes_in_group(WorldState.GROUP):
		if node is MechanismSwitch and (node as MechanismSwitch).data.channel == &"vault_cache_lever":
			lever = node
		elif node is Gate and (node as Gate).data.channel == &"vault_cache":
			gate = node
	lever.toggle()
	await physics_frames(3)
	check(room.is_solved and gate.is_open, "pulling the lever solves the room and opens the gate")
	level.call(&"_save_area_state", 0.0)
	await end_level(level)
	level = await spawn_level(vault)
	await physics_frames(3)
	room = runner.get_tree().get_nodes_in_group(PuzzleRoom.GROUP)[0] as PuzzleRoom
	crate = _vault_crate()
	gate = null
	for node in runner.get_tree().get_nodes_in_group(WorldState.GROUP):
		if node is Gate and (node as Gate).data.channel == &"vault_cache":
			gate = node
	check(room.is_solved and gate != null and gate.is_open and crate.state == SuspendedLoad.State.LANDED,
			"coming back after solving keeps the room solved, the gate open and the crate on the floor")
	await end_level(level)


## 第三章夾層的斷電停梯謎題房（NE-563）：資料合理、接線完整；掛牆電箱射得到也打不壞；有電時門鎖著、斷電就開、
## 升降梯停在原地，再射一次電回來、門鎖上、升降梯從原地繼續；只斷電不算解開，拉開備品櫃才算，旗標點亮備品室的燈，
## 重新進場仍是解開的、門跟著電力走（不存開關狀態）。
func _test_mezz_storeroom() -> void:
	var lock_on_switch := MechanismData.new()
	lock_on_switch.id = &"bad_lock"
	lock_on_switch.kind = MechanismData.Kind.SWITCH
	lock_on_switch.channel = &"x"
	lock_on_switch.power_lock = true
	var shoot_gate := MechanismData.new()
	shoot_gate.id = &"bad_shoot"
	shoot_gate.kind = MechanismData.Kind.GATE
	shoot_gate.channel = &"x"
	shoot_gate.shootable = true
	check(not lock_on_switch.validate().is_empty() and not shoot_gate.validate().is_empty(),
			"a power lock outside a gate, or a shootable gate, is reported: %s %s" % [lock_on_switch.validate(), shoot_gate.validate()])
	GameState.start_new_run(GameState.difficulties[1])
	var mezz := load("res://data/levels/ch3_mezzanine.tres") as LevelData
	var switches := {}
	var channels := {}
	for resource: Variant in mezz.legend.values():
		if resource is MechanismData and (resource as MechanismData).channel != &"":
			channels[(resource as MechanismData).channel] = true
			if (resource as MechanismData).kind == MechanismData.Kind.SWITCH:
				switches[(resource as MechanismData).channel] = true
	check(mezz.puzzle_rooms.size() == 1, "the chapter-three mezzanine has its storeroom puzzle room")
	for room_data in mezz.puzzle_rooms:
		var problems := room_data.validate()
		problems.append_array(room_data.channel_problems(switches, channels))
		check(problems.is_empty(), "the mezzanine storeroom room data is valid and wired: %s" % [problems])
	var level := await start_level(mezz)
	var parts := _storeroom_parts(level)
	check(parts.size() == 5, "the mezzanine spawns the storeroom room, lift, breaker, cabinet and door: %s" % [parts.keys()])
	if parts.size() != 5:
		await end_level(level)
		return
	var room := parts["room"] as PuzzleRoom
	var lift := parts["lift"] as Lift
	var breaker := parts["breaker"] as MechanismSwitch
	var door := parts["door"] as Gate
	await physics_frames(30)
	check(not door.is_open, "with power the storeroom door is locked")
	var emergency: Lamp
	for node in level.find_children("*", "Lamp", true, false):
		if (node as Lamp).emergency:
			emergency = node
	check(emergency != null and emergency.light_at(emergency.global_position) == 0.0,
			"the storeroom's battery emergency light stays dark while the power is on")
	var hurtbox: Hurtbox
	for child in breaker.get_children():
		if child is Hurtbox:
			hurtbox = child
	check(hurtbox != null, "the breaker can be shot")
	if hurtbox == null:
		await end_level(level)
		return
	hurtbox.receive(DamageInfo.create(3, Combat.Team.PLAYER, &"test"))
	await physics_frames(3)
	var held := lift.global_position.y
	await physics_frames(30)
	check(breaker.active and door.is_open and is_equal_approx(lift.global_position.y, held) and is_instance_valid(breaker),
			"shooting the breaker cuts the power: the door opens and the lift holds still (%.1f -> %.1f)" % [held, lift.global_position.y])
	check(not room.is_solved, "cutting the power alone does not solve the room")
	check(emergency != null and emergency.light_at(emergency.global_position) > 0.0,
			"cutting the power turns the storeroom's emergency light on")
	var shadows := door.find_children("*", "LightOccluder2D", false, false)
	check(shadows.size() == 1 and not (shadows[0] as LightOccluder2D).visible,
			"the open door casts no shadow, so the emergency light reaches the shaft through the doorway")
	# 復電時有人站在門口：門不關、人不會卡進門板；人離開門口才關上。
	var player := level.player
	player.global_position = door.global_position + Vector2(0, -1)
	player.velocity = Vector2.ZERO
	await physics_frames(30)
	hurtbox.receive(DamageInfo.create(3, Combat.Team.PLAYER, &"test"))
	await physics_frames(10)
	check(not breaker.active and door.is_open and player.global_position.distance_to(door.global_position) < 12.0,
			"restoring power with the player in the doorway leaves the door open and the player where they stood (open %s, moved %s)"
			% [door.is_open, player.global_position - door.global_position])
	player.global_position = door.global_position + Vector2(64, -1)
	await physics_frames(10)
	check(not door.is_open, "once the player leaves the doorway the door locks again")
	(parts["cabinet"] as MechanismSwitch).toggle()
	await physics_frames(3)
	check(room.is_solved and GameState.get_flag(&"ch3_mezz_storeroom_open") == true, "opening the spares cabinet solves the room and lights the storeroom")
	level.call(&"_save_area_state", 0.0)
	await end_level(level)
	level = await spawn_level(mezz)
	await physics_frames(5)
	parts = _storeroom_parts(level)
	check(parts.size() == 5 and (parts["room"] as PuzzleRoom).is_solved and not (parts["door"] as Gate).is_open,
			"coming back keeps the room solved and the door follows the restored power")
	await end_level(level)


func _storeroom_parts(level: Level) -> Dictionary:
	var parts := {}
	for node in runner.get_tree().get_nodes_in_group(PuzzleRoom.GROUP):
		if (node as PuzzleRoom).data.id == &"ch3_mezz_storeroom":
			parts["room"] = node
	for node in level.find_children("*", "", true, false):
		if node is Lift and (node as Lift).data.id == &"mezz_storeroom_lift":
			parts["lift"] = node
		elif node is MechanismSwitch and (node as MechanismSwitch).data.id in [&"mezz_storeroom_breaker", &"mezz_storeroom_cabinet"]:
			parts["breaker" if (node as MechanismSwitch).data.id == &"mezz_storeroom_breaker" else "cabinet"] = node
		elif node is Gate and (node as Gate).data != null and (node as Gate).data.id == &"mezz_storeroom_door":
			parts["door"] = node
	return parts


func _vault_crate() -> SuspendedLoad:
	for node in runner.get_tree().get_nodes_in_group(SuspendedLoad.GROUP):
		if (node as SuspendedLoad).cell.x == 110:
			return node
	return null

## 誘餌收音機（NE-404）：射中才播、敵人打不開；範圍內沒發現玩家的敵人走過去盯著看、看不到背後；被打就醒；播完就壞。
func _test_decoy_radio() -> void:
	var radio_data := load(RADIO_PATH) as DecoyRadioData
	check(radio_data != null and radio_data.validate().is_empty(), "the decoy radio data is valid: %s" % [radio_data.validate() if radio_data != null else ["missing"]])
	if radio_data == null:
		return
	check(not radio_data.hint_for("en").is_empty() and not radio_data.hint_for("ja").is_empty(), "the radio hint is available in all three languages")
	var bad := DecoyRadioData.new()
	bad.play_seconds = NAN
	bad.hint = "x"
	check(bad.validate().size() >= 2, "broken timing or a missing translation is reported")

	var data := LevelData.new()
	data.id = &"decoy_radio_test"
	data.legend = {"K": radio_data, "g": load(GRUNT_PATH)}
	data.layout_path = RADIO_MAP
	var level := await start_level(data)
	var radios := _find_all(level, DecoyRadio)
	check(radios.size() == 1, "the map character spawns one decoy radio")
	var enemy: Enemy
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		enemy = node as Enemy
	if radios.is_empty() or enemy == null:
		await end_level(level)
		return
	var radio := radios[0] as DecoyRadio
	var player := level.player
	player.set_physics_process(false)
	player.global_position = enemy.global_position + Vector2(0.0, -400.0)  # 遠在上方，敵人看不到
	enemy.fsm.transition(&"patrol")  # 開場時可能已經瞄過玩家；讓它回到還沒發現的狀態
	await physics_frames(2)
	check(not enemy.is_engaged(), "the enemy starts unaware")
	radio.hurtbox.receive(DamageInfo.create(1, Combat.Team.ENEMY, &"test_enemy_shot"))
	check(not radio.is_playing(), "enemy fire does not start the radio")
	radio.hurtbox.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"test_player_shot"))
	check(radio.is_playing() and radio._hop > 0.0, "a player hit starts the radio and makes it jump")
	await frames(3)
	check(enemy.is_lured(), "an unaware enemy in range is drawn to the radio")
	var start_gap := absf(radio.global_position.x - enemy.global_position.x)
	await runner.get_tree().create_timer(1.5).timeout
	var gap := absf(radio.global_position.x - enemy.global_position.x)
	check(gap < start_gap - 20.0, "the lured enemy walks toward the radio: %.0f -> %.0f px" % [start_gap, gap])
	var front := 1 if radio.global_position.x > enemy.global_position.x else -1
	check(enemy.facing == front, "the lured enemy faces the radio")
	# 背後的人看不到，面前的看得到（看到之後就不再被吸引）。
	player.global_position = enemy.global_position + Vector2(-front * 40.0, 0.0)
	check(not enemy._can_see_target(400.0), "a lured enemy cannot see the player right behind it")
	check(enemy.is_lured(), "standing behind does not break the lure")
	enemy.health.damaged.emit(DamageInfo.create(1, Combat.Team.PLAYER, &"test_poke"))
	check(not enemy.is_lured(), "getting hit snaps the enemy out of it")
	player.global_position = enemy.global_position + Vector2(0.0, -400.0)
	check(not enemy.lure_to(radio.global_position, 2.0), "an enemy that was just hit is not fooled by the radio")
	enemy._alert_left = 0.0  # 找了一陣子沒找到人
	check(enemy.lure_to(radio.global_position, 2.0), "a relaxed enemy can be lured again while the radio plays")
	player.global_position = enemy.global_position + Vector2(front * 300.0, 0.0)
	check(not enemy._can_see_target(400.0) and enemy.is_lured(), "a distracted enemy only sees half as far in front")
	player.global_position = enemy.global_position + Vector2(front * 40.0, 0.0)
	check(enemy._can_see_target(400.0) and not enemy.is_lured(), "a player close in front is seen and ends the lure")
	await runner.get_tree().create_timer(radio_data.play_seconds).timeout
	check(radio.state == DecoyRadio.State.SPENT and not radio.play(), "the radio breaks after playing and cannot be used again")
	await end_level(level)


## 環境機關擺進各章（NE-405 起）：每一處都在預期的區域與格子，資源路徑正確；新章節的擺放加在 EXPECTED。
func _test_mechanic_placements() -> void:
	const EXPECTED := [
		# [區域, 機關資源, 地圖格]
		["res://data/levels/ch2_loading.tres", "res://data/props/suspended_crate_low.tres", Vector2i(73, 35)],
		["res://data/levels/ch2_market_gate.tres", "res://data/props/live_cable.tres", Vector2i(40, 35)],
		["res://data/levels/ch2_market_gate.tres", "res://data/props/live_cable_quiet.tres", Vector2i(65, 35)],   # 同一句提示只在第 40 欄那條（NE-462）
		["res://data/levels/ch3_pump.tres", "res://data/props/decoy_radio.tres", Vector2i(37, 35)],
		["res://data/levels/ch3_mezzanine.tres", "res://data/props/decoy_radio_quiet.tres", Vector2i(61, 35)],   # 提示只在泵室那一台（NE-462）
		["res://data/levels/ch3_mezzanine.tres", "res://data/props/live_cable.tres", Vector2i(63, 35)],
		["res://data/levels/ch4_factory_relay.tres", "res://data/props/conveyor.tres", Vector2i(13, 19)],
		["res://data/levels/ch4_factory_relay.tres", "res://data/props/live_cable.tres", Vector2i(32, 19)],
		["res://data/levels/ch4_factory_relay.tres", "res://data/story_items/ch4_ward_list.tres", Vector2i(14, 19)],
		["res://data/levels/ch1_vault.tres", "res://data/story_items/ch1_dock_hook.tres", Vector2i(121, 48)],   # 開了儲物間才拿得到（NE-613）
		["res://data/levels/ch3_mezzanine.tres", "res://data/story_items/ch3_blue_slippers.tres", Vector2i(34, 21)],
		["res://data/levels/ch1_rooftop.tres", "res://data/props/crumbling_walkway.tres", Vector2i(16, 44)],
		["res://data/levels/ch2_loading.tres", "res://data/props/hiding_spot.tres", Vector2i(7, 35)],
		["res://data/levels/ch3_office_hall.tres", "res://data/props/latch_door.tres", Vector2i(32, 19)],
	]
	for entry: Array in EXPECTED:
		var level := load(entry[0]) as LevelData
		var found := false
		if level != null:
			for spawn: Dictionary in LevelBuilder.parse(level).spawns:
				var res: Resource = spawn["resource"]
				found = found or (res.resource_path == entry[1] and spawn["cell"] == entry[2])
		check(found, "%s has %s at %s" % [entry[0].get_file(), entry[1].get_file(), entry[2]])
	# 第四章中繼區的組合（NE-407）：輸送帶把人送到馬達那一端，那一端要落在電纜積水裡。
	var belt := load(CONVEYOR_PATH) as ConveyorData
	var cable := load(CABLE_PATH) as LiveCableData
	var belt_end := (13.0 + belt.length_tiles) * 16.0
	var puddle_center := (32.0 + 0.5) * 16.0
	check(absf(belt_end - puddle_center) < cable.water_width * 0.5 - 8.0, "the belt delivers riders into the relay puddle: end %.0f, puddle %.0f±%.0f" % [belt_end, puddle_center, cable.water_width * 0.5])


## 敵人避開通電的積水（NE-408）：預警與通電期間巡邏的敵人走到水邊就回頭、不會踩進去；水用完之後範圍撤掉。
func _test_hazard_avoidance() -> void:
	check(not HazardZones.blocks(Vector2(123.0, 456.0)), "no hazard zones are registered outside a live puddle")
	var data := LevelData.new()
	data.id = &"hazard_avoidance_test"
	data.layout_path = CABLE_MAP
	data.legend = {"K": load(CABLE_PATH), "g": load(GRUNT_PATH)}
	var level := await start_level(data)
	var cables := _find_all(level, LiveCable)
	var enemy: Enemy
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		enemy = node as Enemy
	if cables.is_empty() or enemy == null:
		check(false, "the hazard fixture has a cable and an enemy")
		await end_level(level)
		return
	var cable := cables[0] as LiveCable
	var player := level.player
	player.set_physics_process(false)
	player.global_position = cable.global_position + Vector2(0.0, -400.0)  # 敵人看不到
	var rect := cable.shock_rect()
	enemy.global_position = Vector2(rect.end.x + 40.0, cable.global_position.y)
	enemy.facing = -1  # 往水的方向巡邏
	enemy.fsm.transition(&"patrol")
	cable.hurtbox.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"test_player_shot"))
	check(HazardZones.blocks(cable.global_position + Vector2(0.0, -1.0)), "a cut cable marks its puddle as dangerous from the warning on")
	var stepped_in := false
	var turned := false
	var health_before := enemy.health.current
	var timer := runner.get_tree().create_timer(2.5)
	while timer.time_left > 0.0:
		await physics_frames(1)
		if not is_instance_valid(enemy):
			break
		stepped_in = stepped_in or rect.has_point(enemy.global_position + Vector2(0.0, -1.0))
		turned = turned or enemy.facing == 1
	check(not stepped_in, "a patrolling enemy does not walk into the live puddle")
	check(turned, "the patrolling enemy turns back at the water's edge")
	check(is_instance_valid(enemy) and enemy.health.current == health_before, "the enemy that stayed out of the water is never shocked")
	await runner.get_tree().create_timer(LiveCable.ARC_EVERY + (load(CABLE_PATH) as LiveCableData).live_seconds).timeout
	check(cable.state == LiveCable.State.SPENT and not HazardZones.blocks(cable.global_position + Vector2(0.0, -1.0)), "the spent puddle is no longer marked dangerous")
	await end_level(level)
	check(not HazardZones.blocks(cable.global_position if is_instance_valid(cable) else Vector2.ZERO), "leaving the level clears the hazard zones")


## 蒸汽擋住敵人的視線（NE-409）：隔著蒸汽看不到玩家、不會開槍，但會往玩家那一頭推進；蒸汽散了就照常看得到。
func _test_steam_blocks_sight() -> void:
	var data := LevelData.new()
	data.id = &"steam_sight_test"
	data.layout_path = VALVE_MAP
	data.legend = {"V": load(VALVE_PATH)}
	var level := await start_level(data)
	var valves := _find_all(level, SteamValve)
	if valves.is_empty():
		check(false, "the steam sight fixture has a valve")
		await end_level(level)
		return
	var valve := valves[0] as SteamValve
	var enemy := level._create_enemy(load(GRUNT_PATH) as EnemyData)
	var rect := valve.screen_rect()
	enemy.position = Vector2(rect.end.x + 90.0, valve.global_position.y)
	level._entities.add_child(enemy)
	var player := level.player
	player.set_physics_process(false)
	player.global_position = Vector2(rect.position.x - 60.0, valve.global_position.y)
	await physics_frames(2)
	enemy.set_physics_process(false)  # 只看視線判斷，先不讓它自己動
	check(enemy._can_see_target(400.0), "with no steam the enemy sees the player across the valve")
	valve.hurtbox.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"test_player_shot"))
	await physics_frames(3)
	check(valve._screen.is_blocking(), "the steam screen is up")
	check(not enemy._can_see_target(400.0), "the enemy cannot see the player through the steam")
	check(enemy.is_alerted(), "losing sight to steam sends the enemy toward the player's side")
	var start_x := enemy.global_position.x
	enemy.fsm.transition(&"patrol")
	enemy.set_physics_process(true)
	await runner.get_tree().create_timer(1.0).timeout
	check(is_instance_valid(enemy) and enemy.global_position.x < start_x - 10.0, "the enemy pushes toward the player instead of standing still: %.0f -> %.0f" % [start_x, enemy.global_position.x if is_instance_valid(enemy) else -1.0])
	await end_level(level)


## 落地的貨箱當掩護（NE-415）：清掃兵跑到貨箱後面蹲下（身體判定剛好到箱頂、子彈打不到），冷卻好了站起來越過箱頂開槍；
## 玩家繞到同一側就離開掩體；貨箱被移除就不再登記。
func _test_crate_cover() -> void:
	CoverSpots.clear()
	var owner := RefCounted.new()
	CoverSpots.register(owner, Rect2(100, 68, 32, 32))  # 地面 y=100
	var spot := CoverSpots.spot_behind(Vector2(200, 100), 0.0, 150.0)
	check(spot.get("x") == 144.0 and spot.get("top") == 68.0, "the cover spot is on the far side of the crate from the threat: %s" % spot)
	check(CoverSpots.spot_behind(Vector2(200, 100), 300.0, 150.0).is_empty(), "no cover when the threat is on the same side")
	check(CoverSpots.spot_behind(Vector2(200, 100), 116.0, 150.0).is_empty(), "no cover when the threat stands over the crate")
	check(CoverSpots.spot_behind(Vector2(200, 60), 0.0, 150.0).is_empty(), "no cover on a different floor")
	check(CoverSpots.spot_behind(Vector2(400, 100), 0.0, 150.0).is_empty(), "no cover beyond reach")
	check(CoverSpots.spot_behind(Vector2(50, 100), 300.0, 150.0).get("x") == 88.0, "the spot flips with the threat side")
	CoverSpots.unregister(owner)
	check(CoverSpots.is_empty(), "unregistering removes the cover")

	var data := LevelData.new()
	data.id = &"crate_cover_test"
	data.layout_path = SUSPENDED_MAP
	data.legend = {"Q": load(SUSPENDED_PATH), "g": load(GRUNT_PATH)}
	var level := await start_level(data)
	var loads := _find_all(level, SuspendedLoad)
	var gunner: Enemy
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		gunner = node as Enemy
	if loads.is_empty() or gunner == null:
		check(false, "the cover map has a crate and a gunner")
		await end_level(level)
		return
	var crate := loads[0] as SuspendedLoad
	var floor_y := crate.global_position.y
	var top := floor_y - crate.size_px.y
	var player := level.player
	player.set_physics_process(false)
	player.health.setup(999, 0.0)
	player.global_position = Vector2(crate.global_position.x - 180.0, floor_y)
	gunner.global_position = Vector2(crate.global_position.x + 90.0, floor_y)
	check(CoverSpots.is_empty(), "a hanging crate is not cover")
	crate.restore_state(true)
	check(not CoverSpots.is_empty(), "a landed crate registers as cover")
	gunner.raise_alert(player.global_position, 8.0)
	var ducked := false
	var peek_y := INF
	var back := false
	for i in 360:
		await runner.get_tree().physics_frame
		if gunner.fsm.is_in(&"cover") and gunner.get("_ducked") == true:
			if not ducked:
				ducked = true
				var edge := crate.global_position.x + crate.size_px.x * 0.5
				check(absf(gunner.global_position.x - edge - CoverSpots.SIDE_MARGIN) <= 6.0, "the gunner crouches right behind the crate (%.0f px from its edge)" % (gunner.global_position.x - edge))
				check(gunner.hurtbox._shape.size.y <= crate.size_px.y + 0.5, "crouched, its body reaches no higher than the crate top (%.0f px)" % gunner.hurtbox._shape.size.y)
			elif peek_y < INF:
				back = true
				break
		if gunner.fsm.is_in(&"aim"):
			peek_y = minf(peek_y, gunner.call("_peek_origin").y)
	check(ducked, "the gunner takes cover behind the landed crate")
	check(peek_y < top, "it rises and fires from above the crate top (%.0f < %.0f)" % [peek_y, top])
	check(back, "after firing it ducks behind the crate again")
	# 蹲著時，從玩家的高度打過去的子彈被貨箱擋下。
	var before := gunner.health.current
	var spec := (load(GRUNT_PATH) as EnemyData).projectile
	ProjectilePool.spawn(spec, player.global_position + Vector2(10.0, -20.0), Vector2.RIGHT, Combat.Team.PLAYER, 1.0)
	await physics_frames(30)
	check(gunner.health.current == before, "a shot at body height hits the crate, not the crouched gunner")
	# 玩家繞到同一側：不再算掩護，離開掩體。
	player.global_position = Vector2(gunner.global_position.x + 120.0, floor_y)
	await physics_frames(6)
	check(not gunner.fsm.is_in(&"cover") and gunner.get("_ducked") == false and is_equal_approx(gunner.hurtbox._shape.size.y, gunner.data.body_size.y),
			"flanked, it leaves cover and stands up (%s)" % gunner.fsm.current)
	crate.queue_free()
	await physics_frames(2)
	check(CoverSpots.is_empty(), "a removed crate no longer counts as cover")
	await end_level(level)


## 劇情旗標成立後才登場的敵人（NE-457）：第四章裝卸帶的擲彈兵在清掃示範完成之前不在；示範在這一趟完成、
## 主角走近上層貨門時才從門裡走出來站上砲位；之後重進區域（讀檔、死亡重來）直接在砲位上。
func _test_staged_entrance() -> void:
	var loading := load("res://data/levels/ch4_factory_loading.tres") as LevelData
	var flag := &"ch4_demo_cover_cleared"
	var mortars := func() -> Array[Enemy]:
		var found: Array[Enemy] = []
		for node in runner.get_tree().get_nodes_in_group(&"enemies"):
			if node is Enemy and (node as Enemy).data.id == &"mortar" and not (node as Enemy)._dying:
				found.append(node)
		return found
	var level := await start_level(loading)
	await frames(30)
	var player := level.player
	player.health.setup(999, 0.0)
	var tile := float(level._layout.tile_size)
	var y := player.global_position.y
	check(mortars.call().is_empty() and level.find_children("*", "StagedEntrance", true, false).size() == 1,
			"before the sweep demonstration the loading bay has no grenadier, only its staged entrance")
	player.teleport_to(Vector2(71.5 * tile, y))
	GameState.set_flag(flag, true)
	await physics_frames(5)
	check(mortars.call().is_empty(), "finishing the demonstration far from the door does not make the grenadier appear off screen")
	var door := level._portal_at(Vector2i(44, 13))
	check(door != null and door.door_openness() < 0.01, "the upper door starts closed")
	player.teleport_to(Vector2(30.5 * tile, y))
	await physics_frames(3)
	check(door != null and door.is_door_open() and mortars.call().is_empty(), "walking toward the upper door opens it before anyone steps out")
	var appeared: Array[Enemy] = []
	for i in 120:
		appeared = mortars.call()
		if not appeared.is_empty():
			break
		await physics_frames(1)
	check(appeared.size() == 1 and absf(appeared[0].position.x - 44.5 * tile) < 6.0 and appeared[0].modulate.a < 1.0 and door.door_openness() > 0.97,
			"once the door is open the grenadier comes out of it (%s)" % [appeared.map(func(e: Enemy) -> Vector2: return e.position)])
	await physics_frames(int((StagedEntrance.STEP_SECONDS + 0.3) * Engine.physics_ticks_per_second))
	appeared = mortars.call()
	check(appeared.size() == 1 and appeared[0].position.x >= 45.5 * tile - 4.0 and is_equal_approx(appeared[0].modulate.a, 1.0),
			"the grenadier steps from the door onto its post (%s)" % [appeared.map(func(e: Enemy) -> Vector2: return e.position)])
	check(not door.is_door_open(), "the door closes behind the grenadier")
	await end_level(level)
	level = await spawn_level(loading)
	await frames(30)
	appeared = mortars.call()
	door = level._portal_at(Vector2i(44, 13))
	check(appeared.size() == 1 and absf(appeared[0].position.x - 45.5 * tile) < 6.0 and level.find_children("*", "StagedEntrance", true, false).is_empty()
			and door != null and door.door_openness() < 0.01,
			"after the demonstration a reload puts the grenadier straight on its post behind a closed door")
	await end_level(level)
	var broken := StagedEntrance.parse([{"cell": [1, 2]}, "x"], "test_staged_bad")
	check(broken.is_empty(), "malformed staged entries are skipped so the enemy spawns as usual")


## 出口的樣子（BG-165）：表上每個出口都真的存在、畫得出來；兩頭都是門的，用同一張框和同一片門板（同一扇窗、同一座電梯）。
func _test_exit_looks() -> void:
	var exits := DoorLooks.exits()
	check(exits.size() > 50, "the exits table is loaded (%d)" % exits.size())
	for key: String in exits:
		var here := _exit_portal(key)
		check(here != null and here.style == "door" and not DoorLooks.look(exits[key]).is_empty(), "exit %s exists, is drawn as an exit and has the look %s" % [key, exits[key]])
		if here == null:
			continue
		var there_key := "%s.%s" % [here.target_level.get_file().get_basename(), here.target_portal]
		var there := _exit_portal(there_key)
		if there == null or there.style != "door":
			continue   # 另一頭是畫在牆上或擺設裡的出入口
		var a := DoorLooks.for_exit(key.get_slice(".", 0), here.id)
		var b := DoorLooks.for_exit(there_key.get_slice(".", 0), there.id)
		# 門裡面那一側可以有自己的門框（home_stairs_in），門板要是同一片。
		var same_frame: bool = a["frame"] == b["frame"] or String(a["id"]).trim_suffix("_in") == String(b["id"]).trim_suffix("_in")
		check(same_frame and a["leaf"] == b["leaf"], "%s and %s are the two sides of one thing: %s, %s" % [key, there_key, a["id"], b["id"]])


func _exit_portal(key: String) -> PortalData:
	var path := "res://data/levels/%s.tres" % key.get_slice(".", 0)
	if not ResourceLoader.exists(path):
		return null
	for entry: Variant in (load(path) as LevelData).legend.values():
		if entry is PortalData and (entry as PortalData).id == StringName(key.get_slice(".", 1)):
			return entry
	return null


## BG-84：每一種門的外觀讀得到、每個有門的區域都分得到一種；三種狀態各有一個只有它有的形狀記號；
## 門板開關給別的系統用（開、關、開度、訊號），「減少動態」時直接到位；閘門與門閂門也一樣。
func _test_doors() -> void:
	DoorLooks.reload()
	for look_id in DoorLooks.ids():
		var look := DoorLooks.look(look_id)
		check(not look.is_empty(), "door look %s loads its frame and leaf" % look_id)
		if look.is_empty():
			continue
		var opening: Rect2 = look["opening"]
		check(look["leaf"] == null or opening.position.x > 0.0 and opening.position.y > 0.0 and opening.end.x < 1.0 and opening.end.y <= 1.0 and opening.size.x > 0.15 and opening.size.y > 0.5,
			"door look %s has its doorway inside the frame: %s" % [look_id, opening])
		for key in ["open", "close", "locked"]:
			var sound: StringName = DoorLooks.sound(look["sounds"], key, &"")
			check(sound != &"" and Sfx.has_sound(sound), "door look %s has its own %s sound: %s" % [look_id, key, sound])
	_test_exit_looks()
	check(DoorLooks.look("wood")["sounds"].get("open") != DoorLooks.look("steel")["sounds"].get("open"), "wood and steel doors sound different")
	var stuck := {}
	for look_id in ["wood", "steel", "office", "lane", "siding", "window_in", "lift", "floor_hatch"]:
		stuck[DoorLooks.look(look_id)["sounds"]["locked"]] = true
	stuck[DoorLooks.gate_sounds("shutter").get("locked")] = true
	check(stuck.size() == 9, "nine kinds of door each refuse with their own sound: %s" % [stuck.keys()])
	for part_id in ["shutter", "bulkhead"]:
		check(not DoorLooks.part(part_id).is_empty(), "gate parts %s load" % part_id)
		var move: StringName = DoorLooks.sound(DoorLooks.gate_sounds(part_id), "move", &"")
		check(move != &"" and Sfx.has_sound(move), "gate parts %s have a move sound: %s" % [part_id, move])
	check(DoorLooks.sound(DoorLooks.gate_sounds("bulkhead"), "latch", &"") == &"latch_bolt", "latch doors sound their bolt")
	for area in ["ch1_pawnshop", "ch3_office_hall", "ch1_warehouse", "ch4_factory_work", "ch6_recording_booth"]:
		check(not DoorLooks.for_area(area).is_empty(), "area %s gets a door look" % area)
	check(DoorLooks.for_area("ch1_pawnshop")["id"] == "wood" and DoorLooks.for_area("ch3_office_hall")["id"] == "office" and DoorLooks.for_area("ch1_warehouse")["id"] == "steel",
		"door looks follow the area")
	var level := await start_level(level_data())
	# 單扇門可以指定外觀（NE-462）：寫了就用那一扇的，寫錯的退回區域的外觀。
	for case: Array in [[&"old_iron", "old_iron"], [&"no_such_look", "steel"]]:
		var gate_data := PortalData.new()
		gate_data.id = StringName("ne462_" + String(case[0]))
		gate_data.width = 28
		gate_data.height = 56
		gate_data.look = case[0]
		var gate := Portal.new()
		gate.configure(gate_data, Vector2i(10, 10))
		gate.area_id = "ch1_warehouse"
		gate.position = Vector2(600, 300)
		level.add_child(gate)
		await frames(1)
		check(gate._look.get("id") == case[1], "a door with look %s gets %s (%s)" % [case[0], case[1], gate._look.get("id")])
		gate.queue_free()
	var family_exit := (load("res://data/levels/ch2_ledger_office.tres") as LevelData)
	var family_look := &""
	for key: String in family_exit.legend:
		var entry: Variant = family_exit.legend[key]
		if entry is PortalData and (entry as PortalData).id == &"office_family":
			family_look = (entry as PortalData).look
	var road := PortalData.new()
	road.id = &"bg148_road"
	road.style = "road"
	var street := Portal.new()
	street.configure(road, Vector2i(10, 10))
	level.add_child(street)
	check(street._art == null and street._kerb_light != null and not street._kerb_light.visible, "a street exit has a lamp in the ground instead of a sign, dark while it leads nowhere")
	street.queue_free()
	check(family_look == &"old_iron", "the ledger office's family exit is the S13 stage's old iron door (%s)" % family_look)
	var doors := {}
	for state: StringName in [Portal.STATE_OPEN, Portal.STATE_LOCKED, Portal.STATE_STORY]:
		var data := PortalData.new()
		data.id = StringName("bg84_" + String(state))
		data.width = 32
		data.height = 68
		if state != Portal.STATE_LOCKED:
			data.target_level = "res://data/levels/ch1_street.tres"
		if state == Portal.STATE_STORY:
			data.requires_flag = &"bg84_story_not_yet"
		var portal := Portal.new()
		portal.configure(data, Vector2i(10, 10))
		portal.area_id = "ch4_factory_work"
		portal.position = Vector2(200 + doors.size() * 60, 300)
		level.add_child(portal)
		doors[state] = portal
	await frames(2)
	var marks := {}
	for state: StringName in doors:
		var portal: Portal = doors[state]
		check(portal.door_state() == state and portal._leaf != null and portal._art != null, "door %s builds a frame and a leaf and reports its state" % state)
		marks[state] = portal.state_marks()
	var stairs := PortalData.new()   # 打完清理隊長才上得去的樓梯：燈到那時候才亮（BG-165）
	stairs.id = &"arena_office"
	stairs.target_level = "res://data/levels/ch4_factory_office.tres"
	stairs.requires_flag = &"bg84_stairs_not_yet"
	var stairwell := Portal.new()
	stairwell.area_id = "ch4_factory_cleaning"
	stairwell.configure(stairs, Vector2i(10, 10))
	level.add_child(stairwell)
	await frames(2)
	var shut_light := stairwell._view.modulate.get_luminance() if stairwell._view != null else -1.0
	GameState.set_flag(&"bg84_stairs_not_yet")
	await motion(0.05)
	check(shut_light >= 0.0 and shut_light < 0.15 and stairwell._view.modulate == Color.WHITE, "a stairwell stays dark until the way up is open (%.2f, then %s)" % [shut_light, stairwell._view.modulate])
	GameState.set_flag(&"bg84_stairs_not_yet", false)
	stairwell.queue_free()
	check(_door_marks_distinct(marks), "the door states can be told apart without colour: %s" % [marks])
	check(marks[Portal.STATE_OPEN]["lamp_leak"] and not marks[Portal.STATE_LOCKED]["lamp_leak"] and not marks[Portal.STATE_STORY]["lamp_leak"], "only a door you can go through lets light out under it")
	var stripped := marks.duplicate(true)
	stripped[Portal.STATE_LOCKED]["bar"] = false
	check(not _door_marks_distinct(stripped), "a locked door without its bar fails the state check")
	# 開與關：給別的系統用，有過程；減少動態時直接到位。
	var door: Portal = doors[Portal.STATE_LOCKED]
	var moved: Array[bool] = []
	door.door_moved.connect(func(opening: bool) -> void: moved.append(opening))
	Settings.set_reduce_ui_motion(false)
	door.open_door()
	await runner.get_tree().create_timer(Portal.DOOR_TIME * 0.4).timeout
	check(door.is_door_open() and door.door_openness() > 0.0 and door.door_openness() < 1.0 and moved == [true], "open_door animates the leaf and reports it: %.2f" % door.door_openness())
	await runner.get_tree().create_timer(Portal.DOOR_TIME + 0.3).timeout
	var quad := door.swing_quad()
	check(is_equal_approx(door.door_openness(), 1.0) and not door._leaf.visible and door._swing.visible and absf(quad[1].x - quad[0].x) < door._opening.size.x * 0.5 and quad[1].y > quad[0].y,
		"the leaf swings in towards its hinge in perspective: %s" % [quad])
	check(not door.state_marks()["bar"], "an opened door no longer shows its bar")
	Settings.set_reduce_ui_motion(true)
	door.close_door()
	check(is_equal_approx(door.door_openness(), 0.0) and not door.is_door_open() and moved == [true, false], "reduce motion closes the door at once")
	door.open_door(true)
	check(is_equal_approx(door.door_openness(), 1.0), "an instant open lands fully open")
	Settings.set_reduce_ui_motion(false)
	# 閘門：同樣的介面，開了換成黃燈加箭頭。
	var gate_data := load(GATE_PATH) as MechanismData
	var gate := Gate.new()
	gate.configure(gate_data, Vector2i(30, 10), 16)
	gate.position = Vector2(500, 300)
	level.add_child(gate)
	await frames(2)
	check(gate._housing != null and gate._curtain != null and gate._bar != null, "a gate builds its housing, curtain and bottom bar")
	check(gate.state_marks()["lamp_red"] and not gate.state_marks()["arrow"], "a closed gate shows a red lamp")
	gate.open()
	await runner.get_tree().create_timer(1.0 / Gate.SLIDE_SPEED + 0.3).timeout
	check(gate.is_open and is_equal_approx(gate.openness(), 1.0) and gate.state_marks()["arrow"] and not gate._curtain.visible, "an opened gate rolls its curtain into the housing and shows the arrow")
	gate.close(true)
	check(not gate.is_open and is_equal_approx(gate.openness(), 0.0), "an instant close drops the gate at once")
	var latch := Gate.new()
	latch.configure(load(LATCH_PATH) as MechanismData, Vector2i(40, 10), 16)
	latch.position = Vector2(560, 300)
	level.add_child(latch)
	await frames(2)
	check(latch._slab != null and latch._bolt != null and latch.state_marks()["bolt"], "a latch door shows a slab and its bolt on the latch side")
	var bolt_left := latch._bolt.position.x
	var bolt_right := bolt_left + latch._bolt.texture.get_size().x * latch._bolt.scale.x
	var half := latch._size.x * 0.5
	check(bolt_right > half + 1.0 if latch.data.latch_side > 0 else bolt_left < -half - 1.0, "the bolt sticks out past the door edge on the latch side: %.1f..%.1f" % [bolt_left, bolt_right])
	latch.open()
	await runner.get_tree().create_timer(1.0 / Gate.SLIDE_SPEED + 0.3).timeout
	check(not latch._bolt.visible and not latch._bolt_bracket.visible and latch._bolt_keeper.visible, "the bolt goes up with the door and the strike plate stays on the frame")
	await end_level(level)


## 不看燈色，三種狀態的記號組合彼此不同（劇情還沒到的門是「什麼記號都沒有」）。
static func _door_marks_distinct(marks: Dictionary) -> bool:
	var seen := {}
	for state: StringName in marks:
		var own: Dictionary = marks[state]
		seen[own.keys().filter(func(key: String) -> bool: return own[key] and not key.begins_with("lamp"))] = true
	return seen.size() == marks.size()


## 補過的黑傘（NE-559）：三種樣子都有圖，手握的地方在原點，傾斜時傘面跟著走，收起來變短。
func _test_patched_umbrella() -> void:
	var umbrella := PatchedUmbrella.new()
	runner.add_child(umbrella)
	for look: StringName in PatchedUmbrella.LOOKS:
		umbrella.state = look
		var ids: Array = PatchedUmbrella.LOOKS[look][0]
		check(umbrella._parts.size() == ids.size(), "the patched umbrella shows every layer when %s" % look)
		for part in umbrella._parts:
			check(part.texture != null and part.texture.get_width() > 32, "the patched umbrella has art when %s" % look)
	umbrella.state = &"closed"
	var closed_reach := umbrella.tip().distance_to(umbrella.global_position)
	umbrella.state = &"open"
	check(umbrella.tip().distance_to(umbrella.global_position) > closed_reach, "the open umbrella reaches further than the closed one")
	umbrella.rotation = PI * 0.5
	check(umbrella.canopy().x > umbrella.global_position.x + 20.0, "tilting the handle takes the canopy with it (%.1f)" % umbrella.canopy().x)
	umbrella.free()


## 牆整張重畫過的關卡，擺設用同一組數字調色（BG-156）：換圖、壞掉之後還是同一個樣子，離開那一關就照原圖。
func _test_wall_tone() -> void:
	var prop := PropNode.new()
	prop.setup(PropLibrary.find_in(DrinkMachine.PROP, PackedStringArray([PropLibrary.DEFAULT_DIR])), Vector2.ZERO, false)
	runner.add_child(prop)
	var toned := func() -> Vector4: return (prop._sprite.material as ShaderMaterial).get_shader_parameter(&"wall_tone")
	PropNode.set_tone({"top": 0.8, "colour": 0.6, "dirt": 1.0, "keep": {String(DrinkMachine.PROP): 0.5}})
	prop.redraw_art("#tone_test", func(_image: Image) -> void: pass)
	check((toned.call() as Vector4).is_equal_approx(Vector4(0.8, 0.6, 1.0, 0.5)), "a redrawn prop keeps the tone of a painted wall: %s" % toned.call())
	prop.hang_loose()
	check((toned.call() as Vector4).x > 0.0, "a prop shot off its rope keeps the tone")
	PropNode.set_tone({})
	check((toned.call() as Vector4).x == 0.0, "a level with small wall pictures shows props as they are drawn")
	prop.free()


## 販賣機（NE-682）：付錢、少一罐、補一格；錢不夠不動；被打斷也不白付；賣完燈滅，讀回來一樣。
func _test_drink_machine() -> void:
	var level := await start_level(NewEnemiesSuite.arena_data())
	var player := level.player
	var data := PropLibrary.find_in(DrinkMachine.PROP, PackedStringArray([PropLibrary.DEFAULT_DIR]))
	var prop := level._place_prop(data, player.global_position - Vector2(data.size.x * 0.5, data.size.y), false, true)
	await physics_frames(3)
	var machine := level.find_children("*", "DrinkMachine", true, false)[0] as DrinkMachine
	var table := DrinkMachine.table()
	var price := int(table["price"])
	var full := machine.left
	var injector := ConsumableBag.find(&"med_injector")
	check(price * injector.heal_amount < injector.price * int(table["heal"]) and full * price < 200, "a drink is cheaper than medicine and there are only a few: %d x %d" % [full, price])
	for language: String in ["zh", "ja", "en"]:
		check(str(table["prompt"].get(language, "")).contains(str(price)), "the prompt names the real price in %s" % language)
	Progression.reset_run()
	player.health.setup(6, 0.0)
	player.health.current = 1
	check(machine.interaction_available() and not machine.buy(player) and machine.left == full, "without money nothing happens")
	Progression.add_credits(price * full)
	var art := prop._sprite.texture
	var heard: Array[StringName] = []
	var listen := func(id: StringName) -> void: heard.append(id)
	Sfx.sound_played.connect(listen)
	check(machine.buy(player), "with money she buys one")
	_test_wall_tone()
	await runner.get_tree().create_timer(DrinkMachine.DONE + DrinkMachine.WALK_MAX + 0.6).timeout
	check(not machine.buying() and machine.left == full - 1 and Progression.credits == price * (full - 1) and player.health.current == 1 + int(table["heal"]),
			"one can, one payment, one cell of health: left %d, credits %d, health %d" % [machine.left, Progression.credits, player.health.current])
	Sfx.sound_played.disconnect(listen)
	check(heard.filter(func(id: StringName) -> bool: return String(id).begins_with("vend_")) == [&"vend_pay", &"vend_can_drop", &"vend_can_open", &"vend_drink", &"vend_can_empty"],
			"paying, the can falling, the tab, drinking and the empty can are heard once each, in order: %s" % [heard])
	check(prop._sprite.texture != art, "the shelf shows one can less")
	check(not player.is_noncombat_room() and is_nan(player.cart_drive), "she can move and shoot again")
	machine.buy(player)
	machine._walk = -1.0
	await runner.get_tree().create_timer(DrinkMachine.PRESS + 0.2).timeout
	player.health.damaged.emit(DamageInfo.create(0, Combat.Team.ENEMY, &"test_poke"))
	check(not machine.buying() and player.health.current == 1 + 2 * int(table["heal"]) and not player._avoidance_held, "being hit frees her and the paid drink still counts")
	machine.restore_state(0)
	check(prop.is_out() and not machine.interaction_available() and machine.capture_state() == 0, "sold out: the light is off and it cannot be used")
	Progression.reset_run()
	await end_level(level)
