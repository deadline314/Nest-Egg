class_name ThrowablesSuite
extends EnemySuiteBase
## 可撿取投擲物與油桶（NE-254）：資料、真正的按鍵撿起／丟出／放下、命中敵人、落地、油桶的引信與連鎖、
## 高低地形（丟上單向平台、撞牆不穿過）、與衝刺／射擊不互相卡住、重進區域不累積、第一章的擺放。
## 場地見 EnemySuiteBase：地面第 20 列、牆在欄 30～31、單向平台欄 50～56（第 16 列）。

const DIR := "res://data/throwables"
const CRATE := "res://data/throwables/crate_small.tres"
const BARREL := "res://data/throwables/fuel_barrel.tres"
const PIPE := "res://data/throwables/pipe.tres"


func run() -> void:
	_test_data()
	await _test_pick_throw_hit()
	await _test_miss_lands_and_rests()
	await _test_barrel_fuse_and_chain()
	await _test_thrown_barrel_explodes_on_contact()
	await _test_terrain()
	await _test_collision_order()
	await _test_initial_target_overlap()
	await _test_initial_overlap_wall()
	await _test_barrel_aim_priority()
	await _test_pickup_prompt_target()
	await _test_drop_near_switch()
	await _test_drop_near_vehicle()
	await _test_drop_near_phone()
	await _test_pickup_terrain_reach()
	await _test_rotated_centers()
	await _test_preview_matches_first_contact()
	await _test_drop_terrain()
	await _test_no_input_conflicts()
	await _test_weapon_changes_during_carry()
	await _test_gamepad_events()
	await _test_chapter_one_placement()


func _test_pickup_prompt_target() -> void:
	await open_level(10.0)
	var near := _place(CRATE, 10.7)
	var other := _place(PIPE, 9.0)
	var unsettled := _place(PIPE, 10.0, FLOOR_Y - 15.0)
	unsettled.set_physics_process(false)
	await physics_frames(4)
	await _wait_for_prompt_frame()
	check(near._prompt._player_near(), "the actual nearest pickup offers its interaction")
	check(not other._prompt._player_near(), "a second nearby pickup does not compete with the actual interaction target")
	check(not unsettled._prompt._player_near(), "an unsettled object never invites a pickup that the real handler rejects")
	place_player(9.0)
	await physics_frames(2)
	await _wait_for_prompt_frame()
	check(other._prompt._player_near() and not near._prompt._player_near(), "moving to the other object transfers the prompt to the actual pickup target")
	await _press(&"interact")
	await _clear_notice()
	check(level.player.carry.held == other and not near._prompt._player_near(), "the real interact key picks the advertised object and suppresses other pickup invitations")
	check(not other._prompt._player_near(), "the drop hint waits while she is still being shown how to throw")
	await _finish_throw_hint()
	check(other._prompt._player_near() and other._prompt.text == "{interact} 放下", "the held object offers the drop action")
	await end_level(level)


## Prompt arbitration caches one result per process frame, including catch-up physics ticks.
func _wait_for_prompt_frame() -> void:
	var prompt_frame := Engine.get_process_frames()
	while Engine.get_process_frames() == prompt_frame:
		await runner.get_tree().process_frame


## 公告亮著時按鍵提示讓位（NE-591）；要檢查提示屬於誰之前先收掉公告。
func _clear_notice() -> void:
	level.hud._dismiss_toast(level.hud.toast_banner.shown_text())
	await _wait_for_prompt_frame()
	await _wait_for_prompt_frame()


## 「往準星丟出」說完以後才提示放下（NE-612）。
func _finish_throw_hint() -> void:
	level.player.carry._phase_t = PlayerCarry.HINT_SECONDS + 0.1
	await _wait_for_prompt_frame()


func _test_drop_near_switch() -> void:
	await open_level(10.0)
	var crate := _place(CRATE, 10.0)
	await physics_frames(4)
	check(await _pick_up(crate), "the real interact key picks up the crate before reaching the switch")
	var data := MechanismData.new()
	data.hint = "{interact} 拉下"
	var lever := ChannelSwitch.new()
	lever.configure(data, Vector2i(14, 20))
	lever.position = Vector2(14 * 16.0, FLOOR_Y)
	level._entities.add_child(lever)
	place_player(14.7)
	await _aim(Vector2.RIGHT)
	await physics_frames(3)
	check(lever.interaction_available() and not lever._prompt._player_near(), "the reachable switch yields its prompt to the held object")
	level.hud.show_toast("關卡提示")
	await _press(&"interact")
	check(level.hud.toast_banner._label.text == "關卡提示", "putting an object down leaves the newer world notice visible")
	check(crate.state == Throwable.State.REST and not lever.active, "the drop press cannot toggle the switch")
	place_player(13.4)
	await physics_frames(6)
	check(lever.interaction_available() and level.player.carry.nearest_pickable() == null, "the second press starts within switch reach and outside crate reach")
	await _press(&"interact")
	check(lever.active and not level.player.carry.is_holding(), "the next press can still toggle the switch from outside pickup reach")
	place_player(14.7)
	await physics_frames(25)
	await _clear_notice()
	check(lever.interaction_available() and level.player.carry.nearest_pickable() == crate, "the lever-side position is within reach of both interactions")
	check(lever._prompt._player_near() and not crate._prompt._player_near(), "only the nearer switch offers its prompt")
	await _press(&"interact")
	check(not lever.active and not level.player.carry.is_holding(), "a press near the switch only toggles it")
	place_player(15.15)
	await physics_frames(25)
	await _clear_notice()
	check(lever.interaction_available() and level.player.carry.nearest_pickable() == crate, "the crate-side position is also within reach of both interactions")
	check(crate._prompt._player_near() and not lever._prompt._player_near(), "only the nearer crate offers a pickup prompt")
	await _press(&"interact")
	check(not lever.active and level.player.carry.held == crate, "a press near the crate only picks it up")
	await _release_aim()
	await end_level(level)


func _test_drop_near_vehicle() -> void:
	await open_level(10.0)
	var crate := _place(CRATE, 10.0)
	await physics_frames(4)
	check(await _pick_up(crate), "the original pickup keeps the crate before approaching the vehicle")
	check(level.hud.toast_banner._label.text.contains("往準星丟出"), "the first pickup still explains how to throw")
	var vehicle := Vehicle.new()
	vehicle.configure(load("res://data/vehicles/bulwark.tres"))
	vehicle.position = Vector2(14.0 * 16.0, FLOOR_Y)
	level._entities.add_child(vehicle)
	place_player(14.0 - 20.0 / 16.0)
	await _aim(Vector2.LEFT)
	await physics_frames(6)
	await _clear_notice()
	check(not crate._prompt._player_near(), "one hint at a time: how to throw comes before how to drop")
	level.player.carry._phase_t = PlayerCarry.HINT_SECONDS + 0.1
	check(crate._prompt._player_near() and not vehicle._prompt._player_near(), "the drop affordance supersedes boarding")
	await _press(&"interact")
	check(crate.state == Throwable.State.REST and vehicle.driver == null, "dropping the crate never boards the vehicle")
	check(level.hud.toast_banner._label.text.is_empty(), "dropping an object withdraws the pickup tutorial immediately")

	place_player(14.0 + 38.0 / 16.0)
	await physics_frames(4)
	await runner.get_tree().process_frame
	check(not vehicle._prompt._player_near(), "out-of-range vehicles reject their boarding hint")

	var tuning := level.player.tuning
	level.player.tuning = tuning.duplicate()
	level.player.tuning.mount_range = 72.0
	var parked := vehicle.global_position
	vehicle.global_position = level.player.global_position + Vector2(0.0, -60.0)
	check(Story.framing.is_interaction_target(vehicle), "a vehicle's tuned reach applies beyond the height of an ordinary prompt")
	vehicle.global_position = parked
	level.player.tuning = tuning

	place_player(14.0 + 12.0 / 16.0)
	await physics_frames(6)
	await runner.get_tree().process_frame
	check(vehicle._prompt._player_near(), "the boarding hint appears inside the actual mount range")
	await _press(&"interact")
	check(vehicle.driver == level.player, "a separate press within range still boards")
	await _release_aim()
	await end_level(level)


func _test_drop_near_phone() -> void:
	await open_level(10.0)
	GameState.clear_checkpoint()
	var crate := _place(CRATE, 10.0)
	await physics_frames(4)
	check(await _pick_up(crate), "the crate is held before reaching the phone booth")
	var booth := Checkpoint.new()
	booth.position = Vector2(14.0 * 16.0, FLOOR_Y)
	level._entities.add_child(booth)
	place_player(14.0 - 6.0 / 16.0)
	await _aim(Vector2.RIGHT)
	await physics_frames(6)
	await _clear_notice()
	await _finish_throw_hint()
	check(booth.interaction_available() and crate._prompt._player_near() and not booth._prompt._player_near(),
		"the held crate owns the prompt beside the reachable phone")
	await _press(&"interact")
	await runner.get_tree().process_frame
	check(crate.state == Throwable.State.REST and not booth.is_calling() and not GameState.has_checkpoint,
		"one press drops the crate without dialing or saving")
	check(booth.can_dial(), "once the crate is down, the nearer phone owns the next action")
	await _press(&"interact")
	check(booth.is_calling() and level.player.is_on_phone() and not level.player.carry.is_holding(),
		"a separate press starts only the phone call")
	await _release_aim()
	await end_level(level)


## 同一格內的薄牆與受擊框必須依真正碰撞先後處理，不能隔牆命中。
func _test_collision_order() -> void:
	await open_level(10.0)
	level.player.set_physics_process(false)
	for direction in [-1.0, 1.0]:
		for hz in [30.0, 60.0]:
			for enemy_first in [false, true]:
				var wall := StaticBody2D.new()
				wall.collision_layer = Layers.WORLD
				wall.collision_mask = 0
				wall.position = Vector2(400, 280)
				var shape := CollisionShape2D.new()
				var rectangle := RectangleShape2D.new()
				rectangle.size = Vector2(3, 60)
				shape.shape = rectangle
				wall.add_child(shape)
				level.add_child(wall)
				var target := Node2D.new()
				target.position = Vector2(400 + direction * (9.0 if not enemy_first else -21.0), 280)
				level.add_child(target)
				var health := HealthComponent.new()
				target.add_child(health)
				health.setup(20, 0.0)
				var box := Hurtbox.new()
				target.add_child(box)
				box.setup(Combat.Team.ENEMY, health, Vector2(8, 20))
				var pipe := _place(PIPE, 0.0, 282.5)
				pipe.position.x = 400 - direction * (36.0 if enemy_first else 12.5)
				pipe.set_physics_process(false)
				await physics_frames(2)
				pipe.launch(pipe.global_position, Vector2(direction * pipe.data.throw_speed, 0), Combat.Team.PLAYER)
				pipe._fly(1.0 / hz)
				check((health.current < 20) == enemy_first,
						"throw sweep respects first collision: direction %s, %s Hz, enemy_first %s, hp %s" % [direction, hz, enemy_first, health.current])
				check(direction * (pipe.global_position.x - 400) < 0.0, "throw remains on near side of wall")
				pipe.queue_free()
				target.queue_free()
				wall.queue_free()
				await physics_frames(2)
	await end_level(level)


## A close target may already overlap the rotating prop at the start of a flight step.
func _test_initial_target_overlap() -> void:
	await open_level(10.0)
	level.player.set_physics_process(false)
	for direction: float in [-1.0, 1.0]:
		for path: String in [PIPE, CRATE, BARREL]:
			for overlapping: bool in [false, true]:
				var item := _place(path, 25.0, 200.0)
				item.set_physics_process(false)
				var target := Node2D.new()
				target.position = item.world_center() + Vector2(0 if overlapping else direction * 80, 0)
				level.add_child(target)
				var health := HealthComponent.new()
				target.add_child(health)
				health.setup(20, 0)
				var box := Hurtbox.new()
				target.add_child(box)
				box.setup(Combat.Team.ENEMY, health, Vector2(8, 10))
				await physics_frames(2)
				var query := PhysicsShapeQueryParameters2D.new()
				query.shape = item._sweep_shape
				query.transform = Transform2D(0, item.world_center())
				query.collision_mask = Layers.ENEMY_HURTBOX
				query.collide_with_areas = true
				query.collide_with_bodies = false
				var touches_target := level.get_world_2d().direct_space_state.intersect_shape(query).any(func(hit: Dictionary) -> bool: return hit["collider"] == box)
				check(touches_target == overlapping, "actual shapes confirm initial target overlap: %s %s %s" % [direction, path, overlapping])
				var step := 1.0 / 60.0
				item.launch(item.global_position, Vector2(direction * 200, -item.data.gravity * step), Combat.Team.PLAYER)
				item.rotation = -item._spin * step
				item._fly(step)
				var gone := item.state == Throwable.State.GONE
				if path == PIPE and overlapping:
					var first_health := health.current
					item._fly(step)
					check(health.current == first_health, "remaining overlap cannot damage the same target twice")
				await physics_frames(3)
				check((health.current < 20) == overlapping, "flight hits initial overlap without inventing distant contact: %s %s %s hp %s" % [direction, path, overlapping, health.current])
				check(gone == (overlapping and path != PIPE), "initial overlap preserves each prop's break/explosion rule: %s %s %s" % [direction, path, overlapping])
				if is_instance_valid(item): item.queue_free()
				target.queue_free()
				await physics_frames(3)
	await end_level(level)


## Held placement or rotation can overlap a thin wall: the far side must stay protected.
func _test_initial_overlap_wall() -> void:
	await open_level(10.0)
	level.player.set_physics_process(false)
	for direction: float in [-1.0, 1.0]:
		for wall_between: bool in [false, true]:
			var wall := StaticBody2D.new()
			wall.collision_layer = Layers.WORLD
			wall.position = Vector2(400, 280)
			var wall_shape := CollisionShape2D.new()
			var rectangle := RectangleShape2D.new()
			rectangle.size = Vector2(3, 60)
			wall_shape.shape = rectangle
			wall.add_child(wall_shape)
			level.add_child(wall)
			var target := Node2D.new()
			target.position = Vector2(400 + direction * (3 if wall_between else -5), 280)
			level.add_child(target)
			var health := HealthComponent.new()
			target.add_child(health)
			health.setup(20, 0)
			var box := Hurtbox.new()
			target.add_child(box)
			box.setup(Combat.Team.ENEMY, health, Vector2(2, 10))
			var item := _place(PIPE, 0, 282.5)
			item.position.x = 400 - direction * 4
			item.set_physics_process(false)
			await physics_frames(2)
			var step := 1.0 / 60.0
			item.launch(item.global_position, Vector2(direction * 200, -item.data.gravity * step), Combat.Team.PLAYER)
			item.rotation = -item._spin * step
			item._fly(step)
			check((health.current < 20) == not wall_between, "initial contact respects wall side: direction %s wall_between %s hp %s" % [direction, wall_between, health.current])
			item.queue_free()
			target.queue_free()
			wall.queue_free()
			await physics_frames(3)
	await end_level(level)


## 油桶位於明確瞄準射線上時，不被後面的敵人搶走；不是自動吸向油桶。
func _test_barrel_aim_priority() -> void:
	await open_level(10.0)
	level.player.set_physics_process(false)
	var previous_gamepad := AimInput.using_gamepad
	var origin := Vector2(1120, 100)
	var enemy := Node2D.new()
	enemy.position = origin + Vector2(200, -10)
	level.add_child(enemy)
	enemy.add_to_group(&"enemies")
	var barrel := _place(BARREL, 0, 119)
	barrel.position.x = origin.x + 120
	barrel.set_physics_process(false)
	InputBindings.clear_held_inputs()
	_joy_axis(JOY_AXIS_RIGHT_X, 0.0)
	_joy_axis(JOY_AXIS_RIGHT_Y, 0.0)
	await physics_frames(3)
	_joy_axis(JOY_AXIS_RIGHT_X, 1.0)
	AimInput.using_gamepad = true
	AimInput.restore_direction(Vector2.RIGHT)
	Input.flush_buffered_events()
	for i in 8:
		if Input.get_vector(&"aim_left", &"aim_right", &"aim_up", &"aim_down").is_equal_approx(Vector2.RIGHT):
			break
		await runner.get_tree().process_frame
	check(Input.get_vector(&"aim_left", &"aim_right", &"aim_up", &"aim_down").is_equal_approx(Vector2.RIGHT), "synthetic right-stick event really enters the configured action map: %s" % Input.get_vector(&"aim_left", &"aim_right", &"aim_up", &"aim_down"))
	var ordinary := InputFeel.assist(origin, Vector2.RIGHT, [enemy], 0.0, true)
	check(ordinary.y < -0.001, "control enemy genuinely pulls ordinary gamepad aim upward")
	var actual := AimInput.direction_from(level.player, origin, Vector2.RIGHT)
	check(actual.is_equal_approx(Vector2.RIGHT), "a directly aimed barrel before the enemy retains the raw stick direction")
	var wall := StaticBody2D.new()
	wall.collision_layer = Layers.WORLD
	wall.collision_mask = 0
	wall.position = origin + Vector2(60, 0)
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(3, 40)
	shape.shape = rectangle
	wall.add_child(shape)
	level.add_child(wall)
	await physics_frames(2)
	check(AimInput.direction_from(level.player, origin, Vector2.RIGHT).is_equal_approx(ordinary), "a wall hides the barrel from aim protection")
	wall.queue_free()
	await physics_frames(2)
	barrel.position.x = origin.x + 240
	await physics_frames(2)
	check(AimInput.direction_from(level.player, origin, Vector2.RIGHT).is_equal_approx(ordinary), "a barrel beyond the chosen enemy does not suppress enemy assistance")
	barrel.position = origin + Vector2(120, 80)
	await physics_frames(2)
	check(AimInput.direction_from(level.player, origin, Vector2.RIGHT).is_equal_approx(ordinary), "a barrel outside the original ray does not attract or suppress aim")
	barrel.position = origin + Vector2(120, 19)
	barrel.pick_up()
	await physics_frames(2)
	check(AimInput.direction_from(level.player, origin, Vector2.RIGHT).is_equal_approx(ordinary), "a held barrel is excluded from aim protection")
	barrel.put_down(origin + Vector2(120, 19))
	await physics_frames(2)
	actual = AimInput.direction_from(level.player, origin, Vector2.RIGHT)
	for i in 2:
		shoot_from(origin, actual)
		await physics_frames(12)
	check(barrel.is_fuse_lit(), "real player projectiles ignite the directly aimed barrel while an enemy competes for assistance")
	_joy_axis(JOY_AXIS_RIGHT_X, 0.0)
	InputBindings.clear_held_inputs()
	AimInput.using_gamepad = previous_gamepad
	enemy.queue_free()
	await end_level(level)


func _test_data() -> void:
	var cards := {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/codex/defeat_cards.json"))
	for card: Dictionary in (parsed as Dictionary).get("cards", []):
		cards[str(card.get("id", ""))] = true
	var files := DirAccess.get_files_at(DIR)
	check(files.size() >= 4, "there are several kinds of throwable (%d)" % files.size())
	for file in files:
		if not file.ends_with(".tres"):
			continue
		var data := load(DIR.path_join(file)) as ThrowableData
		check(data != null and data.validate().is_empty(), "%s is valid: %s" % [file, data.validate() if data != null else "not ThrowableData"])
		if data != null and data.is_explosive():
			check(cards.has(String(data.source_id)), "%s's explosion has a defeat card (%s)" % [file, data.source_id])
	var light := load(CRATE) as ThrowableData
	var heavy := load(BARREL) as ThrowableData
	check(light.throw_speed > heavy.throw_speed and light.gravity < heavy.gravity and light.carry_speed_scale > heavy.carry_speed_scale,
			"weight matters: the barrel flies slower, drops faster and slows the carrier")

	for id: String in ["crate_small", "pipe", "concrete_chunk", "fuel_barrel"]:
		var item := load("%s/%s.tres" % [DIR, id]) as ThrowableData
		for language: String in ["ja", "en"]:
			var hint := item.hint_for(language)
			check(hint != item.hint and hint.contains("{interact}"), "%s retains the pickup binding in %s" % [id, language])
	var custom := ThrowableData.new()
	check(custom.hint_for("ja") == custom.hint, "legacy throwable without a translation uses its source hint")
	custom.localized_hints["ja"] = "拾う"
	check(custom.hint_for("ja") == custom.hint, "a translation without the required action keeps the source binding")
	custom.localized_hints["en"] = "{interact} Pick up"
	custom.hint = ""
	check(custom.hint_for("en").is_empty(), "an intentionally disabled pickup hint stays disabled")


func _place(path: String, x_tile: float, y := FLOOR_Y) -> Throwable:
	var item := Throwable.new()
	item.configure(load(path) as ThrowableData)
	item.position = Vector2(x_tile * 16.0, y)
	level._entities.add_child(item)
	return item


func _press(action: StringName) -> void:
	Input.action_press(action)
	await physics_frames(1)
	Input.action_release(action)
	await physics_frames(1)


## 用手把右搖桿瞄準（無頭環境讀不到有效的滑鼠位置）。
func _aim(direction: Vector2) -> void:
	AimInput.set_virtual_gamepad(level.player, true)
	for pair: Array in [[&"aim_right", maxf(0.0, direction.x)], [&"aim_left", maxf(0.0, -direction.x)], [&"aim_down", maxf(0.0, direction.y)], [&"aim_up", maxf(0.0, -direction.y)]]:
		if float(pair[1]) > 0.01:
			Input.action_press(pair[0], float(pair[1]))
		else:
			Input.action_release(pair[0])
	await physics_frames(3)


func _release_aim() -> void:
	for action: StringName in [&"aim_left", &"aim_right", &"aim_up", &"aim_down"]:
		Input.action_release(action)
	AimInput.set_virtual_gamepad(level.player, false)


func _pick_up(item: Throwable) -> bool:
	await _press(&"interact")
	for i in 40:
		if level.player.carry.phase == PlayerCarry.Phase.HOLDING:
			break
		await physics_frames(1)
	return level.player.carry.is_holding() and level.player.carry.held == item


## 撿起（動作、舉在頭上、拋物線預覽）→ 往準星丟 → 打中敵人：傷害、擊退、命中回饋；木箱撞到就碎。
func _test_pick_throw_hit() -> void:
	await open_level(10.0)
	var player := level.player
	var crate := _place(CRATE, 11.0)
	var grunt := spawn(GRUNT_PATH, 22.0)
	grunt.set_physics_process(false)
	await physics_frames(3)
	check(player.carry.nearest_pickable() == crate, "the crate at the player's feet can be picked up")
	var initial_offset := crate.global_position - player.global_position
	await _press(&"interact")
	check(player.carry.phase == PlayerCarry.Phase.LIFTING and player.carry.pose() == PlayerCarry.POSE_LIFT, "pressing interact starts the lift pose")
	await physics_frames(1)
	var lift_progress := player.carry.pose_progress()
	var overhead := Vector2(2.0 * player.facing, -PlayerCarry.HOLD_HEIGHT)
	var expected := player.global_position + initial_offset.lerp(overhead, ease(lift_progress, -2.0))
	check(lift_progress > 0.0 and crate.global_position.distance_to(expected) < 0.05,
			"the first lift movement starts at the actual crate instead of a fixed point in front of the player")
	for i in 40:
		if player.carry.phase == PlayerCarry.Phase.HOLDING:
			break
		await physics_frames(1)
	check(player.carry.is_holding() and player.carry.held == crate, "after the lift the crate is held")
	check(crate.global_position.y < player.global_position.y - 40.0, "it is carried overhead (%.0f above the feet)" % (player.global_position.y - crate.global_position.y))
	await _aim(Vector2(1, -0.12).normalized())
	await physics_frames(2)
	check(player.carry._preview.size() > 3 and player.carry._preview_land != Vector2.INF, "holding shows the throw arc and landing point")
	var ammo := player.loadout.mag_in(player.loadout.active_slot)
	var before := grunt.health.current
	await _press(&"shoot")
	check(player.carry.pose() == PlayerCarry.POSE_THROW and crate.state == Throwable.State.FLYING, "shoot throws it with the throw pose")
	check(player.loadout.mag_in(player.loadout.active_slot) == ammo, "throwing does not fire the gun")
	for i in 90:
		if not is_instance_valid(crate):
			break
		await physics_frames(1)
	check(grunt.health.current < before, "the thrown crate hurts the enemy (%d -> %d)" % [before, grunt.health.current])
	check(not is_instance_valid(crate), "a crate breaks when it hits")
	_release_aim()
	await end_level(level)


## 丟空：落地彈一下後躺好，還能再撿；不會卡進地面。
func _test_miss_lands_and_rests() -> void:
	await open_level(10.0)
	var pipe := _place(PIPE, 11.0)
	await physics_frames(3)
	await _pick_up(pipe)
	await _aim(Vector2(1, -0.5).normalized())
	await _press(&"shoot")
	for i in 240:
		if pipe.state == Throwable.State.REST and pipe.is_on_floor():
			break
		await physics_frames(1)
	await physics_frames(10)
	check(pipe.state == Throwable.State.REST and absf(pipe.global_position.y - FLOOR_Y) < 2.0, "a missed throw lands on the floor and rests (y %.1f)" % pipe.global_position.y)
	check(pipe.global_position.x > 12.0 * 16.0, "it flew forward (x %.0f)" % pipe.global_position.x)
	level.player.global_position.x = pipe.global_position.x
	await physics_frames(2)
	check(level.player.carry.nearest_pickable() == pipe, "it can be picked up again")
	_release_aim()
	await end_level(level)


## 油桶被子彈打壞：先燒引信（有預兆、不會立刻炸），再爆炸傷到敵人與附近的玩家；旁邊的油桶被炸到也會點燃、晚一點才爆。
func _test_barrel_fuse_and_chain() -> void:
	await open_level(10.0)
	var player := level.player
	var first := _place(BARREL, 40.0)
	var second := _place(BARREL, 42.5)
	var grunt := spawn(GRUNT_PATH, 41.0)
	grunt.set_physics_process(false)
	place_player(44.0)
	player.set_physics_process(false)
	for i in 300:  # 等開場的無敵時間過去
		if not player.health.is_invulnerable():
			break
		await physics_frames(1)
	var grunt_before := grunt.health.current
	var player_before := player.health.current
	var order: Array[String] = []
	first.finished.connect(func(_t: Throwable) -> void: order.append("first"))
	second.finished.connect(func(_t: Throwable) -> void: order.append("second"))
	for i in 2:
		shoot_from(first.world_center() + Vector2(-60, 0), Vector2.RIGHT)
		await physics_frames(6)
	check(first.is_fuse_lit() and is_instance_valid(first), "a shot barrel lights its fuse instead of blowing up at once")
	for i in 120:
		if order.size() >= 2:
			break
		await physics_frames(1)
	check(order == ["first", "second"], "the blast sets off the neighbour after its own fuse: %s" % [order])
	await physics_frames(4)  # 爆炸在下一個物理影格才結算傷害
	check(grunt.health.current < grunt_before, "the blast hurts the enemy")
	check(player.health.current < player_before, "the blast hurts a player standing too close")
	player.set_physics_process(true)
	await end_level(level)


## 丟出的油桶撞到敵人立刻爆炸。
func _test_thrown_barrel_explodes_on_contact() -> void:
	await open_level(10.0)
	var barrel := _place(BARREL, 11.0)
	var grunt := spawn(GRUNT_PATH, 18.0)
	grunt.set_physics_process(false)
	await physics_frames(3)
	await _pick_up(barrel)
	check(level.player.carry.speed_scale() < 0.7, "a heavy barrel slows the carrier")
	await _aim(Vector2(1, -0.25).normalized())
	var before := grunt.health.current
	var blasts_before: Vector2 = Fx.get("_last_blast_position")
	await _press(&"shoot")
	var blast_at := Vector2.INF
	for i in 120:
		if not is_instance_valid(barrel):
			break
		blast_at = barrel.world_center()
		await physics_frames(1)
	await physics_frames(4)
	check(not is_instance_valid(barrel) and grunt.health.current < before, "a thrown barrel explodes on the enemy (%d -> %d)" % [before, grunt.health.current])
	# 爆炸畫面走全遊戲共用的火球（NE-95），不是油桶自己的一套。
	var blast: Vector2 = Fx.get("_last_blast_position")
	check(blast != blasts_before and blast.distance_to(blast_at) < 24.0, "the barrel blast is drawn by the shared fireball at the barrel (%s, barrel %s)" % [blast, blast_at])
	_release_aim()
	await end_level(level)


## 高低地形：往斜上丟能落到單向平台上；往牆丟不會穿過去；往下丟落在腳邊的地上。
func _test_terrain() -> void:
	await open_level(46.0)
	var player := level.player
	var crate := _place(PIPE, 46.0)
	await physics_frames(3)
	await _pick_up(crate)
	await _aim(Vector2(0.55, -1.0).normalized())
	await _press(&"shoot")
	for i in 240:
		if crate.state == Throwable.State.REST and crate.is_on_floor():
			break
		await physics_frames(1)
	await physics_frames(10)
	var on_platform := absf(crate.global_position.y - 16.0 * 16.0) < 2.0 and crate.global_position.x > 50.0 * 16.0 and crate.global_position.x < 57.0 * 16.0
	check(on_platform, "an upward throw lands on the one-way platform above (%s)" % crate.global_position)
	place_player(34.0)
	var wall := _place(PIPE, 34.0)
	await physics_frames(3)
	await _pick_up(wall)
	await _aim(Vector2(-1, -0.05).normalized())
	await _press(&"shoot")
	for i in 180:
		if wall.state == Throwable.State.REST:
			break
		await physics_frames(1)
	await physics_frames(10)
	check(wall.global_position.x > 32.0 * 16.0 - 1.0, "a throw into the wall does not pass through it (x %.0f)" % wall.global_position.x)
	check(wall.state == Throwable.State.REST and absf(wall.global_position.y - FLOOR_Y) < 2.0, "it drops to the floor in front of the wall")
	# 從高處平台（欄 62～65，第 12 列）往下丟：落到下面的地上。
	place_player(63.5, 12.0 * 16.0)
	var chunk := _place(PIPE, 63.5, 12.0 * 16.0)
	await physics_frames(5)
	await _pick_up(chunk)
	await _aim(Vector2(0.6, 0.8).normalized())
	await _press(&"shoot")
	for i in 240:
		if chunk.state == Throwable.State.REST and chunk.is_on_floor():
			break
		await physics_frames(1)
	await physics_frames(10)
	check(absf(chunk.global_position.y - FLOOR_Y) < 2.0 and chunk.global_position.x > 65.0 * 16.0, "a downward throw from the high ledge lands on the floor below (%s)" % chunk.global_position)
	_release_aim()
	player.velocity = Vector2.ZERO
	await end_level(level)


## 不互相卡住：拿著時射擊鍵只丟不開槍；衝刺會先放下再衝；放下後可以正常開槍；受傷會放下。
func _test_no_input_conflicts() -> void:
	await open_level(10.0)
	var player := level.player
	var crate := _place(CRATE, 11.0)
	await physics_frames(3)
	await _pick_up(crate)
	var x_before := player.global_position.x
	Input.action_press(&"move_right")
	await _press(&"dash")
	Input.action_release(&"move_right")
	await physics_frames(10)
	check(not player.carry.is_holding() and crate.state == Throwable.State.REST, "dashing puts the crate down")
	check(player.global_position.x > x_before + 20.0, "and the dash still happens (%.0f -> %.0f)" % [x_before, player.global_position.x])
	player.global_position.x = crate.global_position.x
	await physics_frames(20)
	await _pick_up(crate)
	await _press(&"interact")
	check(not player.carry.is_holding() and crate.state == Throwable.State.REST, "interact puts it down")
	await physics_frames(20)
	var ammo := player.loadout.mag_in(player.loadout.active_slot)
	await _press(&"shoot")
	check(player.loadout.mag_in(player.loadout.active_slot) == ammo - 1, "with empty hands the gun fires again")
	player.global_position.x = crate.global_position.x
	await physics_frames(20)
	await _pick_up(crate)
	player.health.grant_invulnerability(0.0)
	player.hurtbox.receive(hit_player())
	await physics_frames(2)
	check(not player.carry.is_holding(), "getting hit drops what you carry")
	await end_level(level)


func _test_weapon_changes_during_carry() -> void:
	await open_level(10.0)
	var player := level.player
	var visual := player._visual
	var loadout := player.loadout
	var rifle_slot := loadout.equip(load("res://data/weapons/rifle.tres") as WeaponData)
	var melee_slot := loadout.equip(load("res://data/weapons/melee/melee_blade.tres") as WeaponData)
	for dispatch_event: bool in [false, true]:
		place_player(10.0)
		var crate := _place(CRATE, 11.0)
		loadout.select(Loadout.PRIMARY)
		var ammo := loadout.mag_in(Loadout.PRIMARY)
		loadout.consume_ammo()
		check(loadout.start_reload(), "start reloading before grabbing the crate")
		await physics_frames(3)
		check(await _pick_up(crate), "pick up the crate while the original reload runs")
		for i in 60:
			if not player.is_reloading():
				break
			await physics_frames(1)
		check(loadout.mag_in(Loadout.PRIMARY) == ammo and not visual.rig.weapon_root().visible, "reload finishes without replacing the carried prop")
		check(not player._weapon_light.is_lit(), "the carried prop leaves the holstered pistol lamp off")
		loadout.select(rifle_slot)
		check(loadout.active_slot == rifle_slot and not visual.rig.weapon_root().visible, "rifle selection updates the loadout without drawing it during carry")
		loadout.select(melee_slot)
		await physics_frames(2)
		check(loadout.active_slot == melee_slot and not visual.melee_held().visible, "melee selection stays invisible during carry")
		if dispatch_event:
			_shoot_event(true)
		else:
			Input.action_press(&"shoot")
		await physics_frames(5)
		check(player.carry.phase == PlayerCarry.Phase.THROWING and player.carry.holds_back_shoot(),
				"the throw press reaches the carried-crate path (event=%s)" % dispatch_event)
		check(not player.melee.is_active() and is_zero_approx(player.melee.commands.remaining())
				and is_zero_approx(player.melee.buffer_left),
				"the throw press neither starts nor queues melee (event=%s)" % dispatch_event)
		if dispatch_event:
			_shoot_event(false)
		else:
			Input.action_release(&"shoot")
		loadout.select(Loadout.PRIMARY)
		check(not visual.rig.weapon_root().visible, "the selected gun stays away during the throw pose")
		await physics_frames(20)
		check(player.carry.phase == PlayerCarry.Phase.NONE and visual.rig.weapon_root().visible and loadout.mag_in(Loadout.PRIMARY) == ammo,
				"the selected gun returns when the throw ends without an extra shot")
		check(player._weapon_light.is_lit(), "the selected gun lamp returns after the throw pose")
	await physics_frames(60)
	place_player(10.0)
	var next_crate := _place(CRATE, 11.0)
	loadout.select(melee_slot)
	await physics_frames(3)
	await _press(&"shoot")
	check(player.melee.is_active(), "a new attack still starts after throwing and releasing")
	await _press(&"interact")
	check(player.carry.held == next_crate and not player.melee.is_active() and player.melee.cooldown_left > 0.0,
			"pickup ends the previous swing while preserving its recovery time")
	await end_level(level)


func hit_player() -> DamageInfo:
	var info := DamageInfo.create(1, Combat.Team.ENEMY, &"test")
	info.ignore_invulnerability = true
	info.bypass_guard = true
	return info


## Consume synthetic events before counting physics ticks, including catch-up batches.
func _shoot_event(pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = &"shoot"
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _joy_button(button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 999  # 合成的裝置編號；這不是實體手把的驗收。
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _joy_axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 999
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _joy_tap(button: JoyButton) -> void:
	_joy_button(button, true)
	await physics_frames(2)
	_joy_button(button, false)
	await physics_frames(2)


## 扳機按住幾格再放開：真人按一下會跨好幾個影格，丟出後還按著的那幾格不能變成開槍。
func _joy_trigger(axis: JoyAxis) -> void:
	_joy_axis(axis, 1.0)
	await physics_frames(8)
	_joy_axis(axis, 0.0)
	await physics_frames(2)


func _place_at_feet() -> Throwable:
	return _place(CRATE, (level.player.global_position.x + 4.0) / 16.0)


func _joy_pick_up(item: Throwable) -> bool:
	await _joy_tap(InputBindings.get_joy_button(&"interact") as JoyButton)
	for i in 40:
		if level.player.carry.phase == PlayerCarry.Phase.HOLDING:
			break
		await physics_frames(1)
	return level.player.carry.is_holding() and level.player.carry.held == item


## 手把這條路（NE-254）：送真正的手把按鍵與搖桿事件，經過按鍵綁定才變成動作——X 撿起、右搖桿瞄準、RT 丟出、
## X 放下；拿著時按近戰（Y）與格擋（LT）會先放下再照常出招、舉盾；提示換成手把的按鍵名。
## 這是合成事件，只證明綁定與流程；實體手把的手感仍要人拿著手把確認。
func _test_gamepad_events() -> void:
	var previous_gamepad := InputBindings.using_gamepad
	var previous_device := InputBindings.active_device
	var previous_aim := AimInput.using_gamepad
	await open_level(10.0)
	var player := level.player
	var pipe := _place(PIPE, 11.0)
	var grunt := spawn(GRUNT_PATH, 19.0)  # 照這個角度丟，22 格會先落地
	grunt.set_physics_process(false)
	await physics_frames(3)
	var toasts: Array[String] = []
	var on_toast := func(text: String) -> void: toasts.append(text)
	EventBus.toast_requested.connect(on_toast)
	check(await _joy_pick_up(pipe), "the gamepad interact button picks the pipe up")
	check(InputBindings.using_gamepad, "a real gamepad button switches prompts to the gamepad")
	var shoot_label := InputBindings.primary_label(&"shoot")
	var interact_label := InputBindings.primary_label(&"interact")
	var displayed := level.hud.toast_banner._label.text
	check(toasts.size() == 1, "picking up the pipe requests the carry hint once")
	check(shoot_label.contains("RT") and displayed.contains(shoot_label) and displayed.contains(interact_label)
			and not displayed.contains("{"), "the displayed carry hint names the gamepad buttons (%s)" % displayed)
	check(InputBindings.format(pipe.data.hint).contains(interact_label), "the pick-up prompt names the gamepad interact button")
	_joy_axis(JOY_AXIS_RIGHT_X, 1.0)
	_joy_axis(JOY_AXIS_RIGHT_Y, -0.12)
	await physics_frames(4)
	check(player.aim_dir.x > 0.9 and player.carry._preview.size() > 3, "the right stick aims the throw arc")
	var ammo := player.loadout.mag_in(player.loadout.active_slot)
	var before := grunt.health.current
	await _joy_trigger(JOY_AXIS_TRIGGER_RIGHT)
	check(level.hud.toast_banner._label.text.is_empty(), "throwing an object withdraws the gamepad pickup tutorial")
	check(pipe.state == Throwable.State.FLYING and player.loadout.mag_in(player.loadout.active_slot) == ammo,
			"the right trigger throws instead of firing (state %d, ammo %d -> %d)" % [pipe.state, ammo, player.loadout.mag_in(player.loadout.active_slot)])
	for i in 90:
		if grunt.health.current < before:
			break
		await physics_frames(1)
	check(grunt.health.current < before, "the pipe thrown with the gamepad hurts the enemy (%d -> %d)" % [before, grunt.health.current])
	await _joy_trigger(JOY_AXIS_TRIGGER_RIGHT)
	check(player.loadout.mag_in(player.loadout.active_slot) == ammo - 1, "after letting go, the next trigger pull fires the gun again")
	_joy_axis(JOY_AXIS_RIGHT_X, 0.0)
	_joy_axis(JOY_AXIS_RIGHT_Y, 0.0)
	# 拿著時近戰：先放下，這一下近戰照常揮出去。
	var crate := _place_at_feet()
	await physics_frames(20)
	check(await _joy_pick_up(crate), "a second object can be picked up with the gamepad")
	await _joy_tap(InputBindings.get_joy_button(&"melee") as JoyButton)
	check(not player.carry.is_holding() and crate.state == Throwable.State.REST, "melee on the gamepad puts the crate down")
	var swung := false
	for i in 30:
		swung = swung or player.is_melee_swinging()
		await physics_frames(1)
	check(swung, "and the melee swing still happens")
	for i in 90:
		if not player.is_melee_swinging() and not player.is_melee_locked():
			break
		await physics_frames(1)
	# 拿著時格擋：先放下，盾照常舉起來。（剛才放下的木箱可能被那一下近戰打碎，換一個新的。）
	crate = _place_at_feet()
	await physics_frames(20)
	check(await _joy_pick_up(crate), "the crate can be picked up again")
	_joy_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await physics_frames(6)
	check(not player.carry.is_holding() and crate.state == Throwable.State.REST, "guard on the gamepad puts the crate down")
	check(player.is_blocking, "and the guard is raised while the trigger is held")
	_joy_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await physics_frames(6)
	# X 放下。
	if not is_instance_valid(crate) or crate.state != Throwable.State.REST:
		crate = _place_at_feet()
	else:
		crate.global_position = Vector2(level.player.global_position.x + 4.0, FLOOR_Y)
	await physics_frames(20)
	check(await _joy_pick_up(crate), "and once more")
	await _joy_tap(InputBindings.get_joy_button(&"interact") as JoyButton)
	check(not player.carry.is_holding() and crate.state == Throwable.State.REST, "the gamepad interact button puts it down")
	EventBus.toast_requested.disconnect(on_toast)
	InputBindings._set_device(previous_gamepad, previous_device)
	AimInput.using_gamepad = previous_aim
	await end_level(level)


## 第一章：至少兩個區域擺了可投擲物與油桶；離出入口夠遠（互動鍵不會撿錯）；數量在上限內；重進區域不累積。
func _test_chapter_one_placement() -> void:
	var areas_with_items := 0
	for path in ["res://data/levels/ch1_street.tres", "res://data/levels/ch1_warehouse.tres"]:
		var data := load(path) as LevelData
		var layout := LevelBuilder.parse(data)
		var items := 0
		var barrels := 0
		var portals: Array[float] = []
		for spawn in layout.spawns:
			if spawn["resource"] is PortalData:
				portals.append((spawn["position"] as Vector2).x)
		for spawn in layout.spawns:
			var res: Resource = spawn["resource"]
			if res is ThrowableData:
				items += 1
				barrels += 1 if (res as ThrowableData).is_explosive() else 0
				var x := (spawn["position"] as Vector2).x
				for portal_x in portals:
					check(absf(x - portal_x) > 48.0, "%s: throwable at x %.0f is clear of the doorway at %.0f" % [data.id, x, portal_x])
		check(items <= Level.MAX_THROWABLES, "%s stays under the throwable cap (%d)" % [data.id, items])
		if items > 0 and barrels > 0:
			areas_with_items += 1
	check(areas_with_items >= 2, "chapter 1 has throwables and barrels in at least two areas (%d)" % areas_with_items)
	# 地圖字元全章通用（由產生器 tools/level/build_ch1.py 登記）：同一個字元在每個區域都是同一種東西，投擲物不能借用別的字元。
	var meaning: Dictionary = {}
	for file in DirAccess.get_files_at("res://data/levels"):
		if not (file.begins_with("ch1_") and file.ends_with(".tres")):
			continue
		var area := load("res://data/levels/" + file) as LevelData
		for c: String in area.legend:
			var res: Resource = area.legend[c]
			if res == null or res.resource_path.is_empty() or res.resource_path.contains("::"):
				continue  # 出入口是各區域自己的內嵌資源，只比對共用的資源檔
			if not meaning.has(c):
				meaning[c] = res.resource_path
			check(meaning[c] == res.resource_path, "%s: map character '%s' means %s here but %s elsewhere" % [file, c, res.resource_path, meaning[c]])
	# 重進同一個區域：數量跟地圖一樣，不會越來越多。
	var warehouse := load("res://data/levels/ch1_warehouse.tres") as LevelData
	level = await start_level(warehouse)
	var first := runner.get_tree().get_nodes_in_group(Throwable.GROUP).size()
	await end_level(level)
	level = await spawn_level(warehouse)
	var second := runner.get_tree().get_nodes_in_group(Throwable.GROUP).size()
	check(first > 0 and first == second, "re-entering the warehouse places the same number of throwables (%d, %d)" % [first, second])
	await end_level(level)


## Nearby objects behind solid terrain are not an interaction target.
func _test_pickup_terrain_reach() -> void:
	for direction in [-1.0, 1.0]:
		await open_level(10.0)
		var player := level.player
		player.set_physics_process(false)
		var hidden := _place(CRATE, 10.0 + direction * 1.25)
		var accessible := _place(PIPE, 10.0 - direction * 1.5)
		var wall := StaticBody2D.new()
		wall.collision_layer = Layers.WORLD
		wall.collision_mask = 0
		wall.position = player.global_position + Vector2(direction * 10, -24)
		var collision := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(3, 48)
		collision.shape = shape
		wall.add_child(collision)
		level.add_child(wall)
		await physics_frames(4)
		check(hidden.can_pick_up() and accessible.can_pick_up(), "reach fixture has two settled pickups")
		check(player.carry.nearest_pickable() == accessible, "solid wall excludes closer pickup, direction %s" % direction)
		check(not hidden._prompt._player_near() and accessible._prompt._player_near(), "only reachable pickup advertises interaction, direction %s" % direction)
		accessible.queue_free()
		await physics_frames(2)
		check(player.carry.nearest_pickable() == null and not hidden._prompt._player_near(), "wall alone leaves no valid pickup, direction %s" % direction)
		player.set_physics_process(true)
		await _press(&"interact")
		check(not player.carry.is_holding() and hidden.state == Throwable.State.REST, "real interaction cannot pick through solid wall, direction %s" % direction)
		if player.carry.is_holding():
			player.carry.put_down()
		hidden.global_position = Vector2((10.0 + direction * 1.25) * 16, FLOOR_Y)
		hidden.velocity = Vector2.ZERO
		shape.size = Vector2(3, 12)
		wall.position.y = FLOOR_Y - 6
		await physics_frames(4)
		check(player.carry.nearest_pickable() == hidden and hidden._prompt._player_near(), "a low obstacle below the reach line does not suppress the pickup, direction %s" % direction)
		check(await _pick_up(hidden), "real input can pick over a low obstacle, direction %s" % direction)
		if player.carry.is_holding():
			player.carry.put_down()
		hidden.global_position = Vector2((10.0 + direction * 1.25) * 16, FLOOR_Y)
		hidden.velocity = Vector2.ZERO
		wall.queue_free()
		await physics_frames(4)
		check(player.carry.nearest_pickable() == hidden and hidden._prompt._player_near(), "removing wall restores pickup and prompt, direction %s" % direction)
		check(await _pick_up(hidden), "unblocked object remains usable through real input, direction %s" % direction)
		await end_level(level)


## Dropping uses the same body shape and terrain as flight; a nearby wall cannot swallow a held prop.
func _test_drop_terrain() -> void:
	for direction: float in [-1.0, 1.0]:
		for path: String in [CRATE, PIPE]:
			for damage_drop: bool in [false, true]:
				await open_level(10.0)
				var player := level.player
				var item := _place(path, 10.5)
				await physics_frames(4)
				check(await _pick_up(item), "drop fixture uses real pickup")
				await _aim(Vector2(direction, 0))
				var wall := StaticBody2D.new()
				wall.collision_layer = Layers.WORLD
				wall.collision_mask = 0
				wall.position = player.global_position + Vector2(direction * 14.0, -48.0)
				var shape := CollisionShape2D.new()
				var rectangle := RectangleShape2D.new()
				rectangle.size = Vector2(3, 96)
				shape.shape = rectangle
				wall.add_child(shape)
				level.add_child(wall)
				await physics_frames(3)
				var near_edge := direction * wall.global_position.x - 1.5
				if damage_drop:
					player.health.grant_invulnerability(0)
					player.hurtbox.receive(hit_player())
				else:
					await _press(&"interact")
				check(not player.carry.is_holding() and item.state == Throwable.State.REST, "blocked drop releases normally, %s %s %s" % [direction, path, damage_drop])
				check(direction * item.global_position.x + item.data.size.x * .5 < near_edge, "drop cannot enter or cross wall, %s %s %s" % [direction, path, damage_drop])
				await physics_frames(45)
				check(direction * item.global_position.x + item.data.size.x * .5 < near_edge and item.is_on_floor(), "released prop settles on original side, %s %s %s" % [direction, path, damage_drop])
				_release_aim()
				await end_level(level)
	await open_level(10.0)
	var item := _place(CRATE, 10.5)
	await physics_frames(4)
	check(await _pick_up(item), "open drop fixture uses real pickup")
	level.player.facing = 1
	var expected := level.player.global_position + Vector2(14, -2)
	level.player.carry.put_down()
	check(item.global_position.is_equal_approx(expected), "unobstructed drop preserves original exact placement")
	await end_level(level)


class FlightContactTrace extends Throwable:
	var contact := Vector2.INF
	func _bounce(collision: KinematicCollision2D) -> void:
		contact = collision.get_position()
		velocity = Vector2.ZERO


## Predict terrain with the same shape, spin and fixed integration as an actual first collision.
func _test_preview_matches_first_contact() -> void:
	var original_hz := Engine.physics_ticks_per_second
	for hz: int in [30, 60]:
		for direction: float in [-1.0, 1.0]:
			for path: String in [CRATE, PIPE, BARREL]:
				for edge_obstacle: bool in [false, true]:
					await open_level(10.0)
					var player := level.player
					var item := _place(path, 10.5)
					await physics_frames(4)
					check(await _pick_up(item), "trajectory fixture uses actual pickup")
					await _aim(Vector2(direction, 0))
					var obstacle: StaticBody2D
					if edge_obstacle:
						obstacle = StaticBody2D.new()
						obstacle.collision_layer = Layers.WORLD
						obstacle.collision_mask = 0
						obstacle.position = player.carry.hold_point() + Vector2(direction * 60, 14)
						var shape := CollisionShape2D.new()
						var rectangle := RectangleShape2D.new()
						rectangle.size = Vector2(4, 10)
						shape.shape = rectangle
						obstacle.add_child(shape)
						level.add_child(obstacle)
					await physics_frames(2)
					Engine.physics_ticks_per_second = hz
					var position_before := item.global_transform
					player.carry._update_preview()
					check(item.global_transform.is_equal_approx(position_before) and item.state == Throwable.State.HELD, "prediction does not move or release the held item")
					var predicted := player.carry._preview_land
					var trace := FlightContactTrace.new()
					trace.configure(load(path))
					level._entities.add_child(trace)
					trace.launch(player.carry.hold_point(), player.carry.launch_velocity(Vector2(direction, 0)), Combat.Team.PLAYER)
					trace.set_physics_process(false)
					for step in hz * 2:
						trace._fly(1.0 / hz)
						if trace.contact != Vector2.INF: break
					check(trace.contact != Vector2.INF, "actual flight finds first terrain contact")
					if edge_obstacle:
						check(absf(trace.contact.x - obstacle.position.x) <= 3 and absf(trace.contact.y - obstacle.position.y) <= 7, "edge fixture actually contacts the arranged obstacle first")
					check(predicted != Vector2.INF and predicted.distance_to(trace.contact) <= 2, "preview matches real first contact within 2px: %s Hz dir %s %s edge %s predicted %s actual %s" % [hz, direction, path, edge_obstacle, predicted, trace.contact])
					Engine.physics_ticks_per_second = original_hz
					_release_aim()
					await end_level(level)


class CenterContactTrace extends Throwable:
	var contact_center := Vector2.INF
	var physical_center := Vector2.INF
	func _bounce(_collision: KinematicCollision2D) -> void:
		contact_center = world_center()
		for child in get_children():
			if child is CollisionShape2D: physical_center = child.global_position
		velocity = Vector2.ZERO


## Actual collision-shape coordinates are the reference, not a second center formula.
func _test_rotated_centers() -> void:
	await open_level(10.0)
	for path: String in [CRATE, PIPE, BARREL]:
		var item := _place(path, 25, 200)
		item.set_physics_process(false)
		for angle: float in [0.0, PI * .5, PI, PI * 1.5]:
			item.rotation = angle
			for child in item.get_children():
				if child is CollisionShape2D:
					check(item.world_center().distance_to(child.global_position) < .001, "rotated center matches real shape: %s angle %s" % [path, angle])
		item.queue_free()
	await end_level(level)
	for direction: float in [-1.0, 1.0]:
		for actual_contact: bool in [false, true]:
			await open_level(10.0)
			var target := Node2D.new()
			target.position = Vector2(400 + direction * 16, 200 + (4 if actual_contact else -4))
			level.add_child(target)
			var health := HealthComponent.new()
			target.add_child(health)
			health.setup(10, 0)
			var box := Hurtbox.new()
			target.add_child(box)
			box.setup(Combat.Team.ENEMY, health, Vector2(2, 1))
			var item := _place(PIPE, 25, 200)
			item.set_physics_process(false)
			var step := .1
			item.launch(Vector2(400, 200), Vector2(direction * 200, -item.data.gravity * step), Combat.Team.PLAYER)
			item.rotation = PI
			await physics_frames(2)
			var query := PhysicsShapeQueryParameters2D.new()
			for child in item.get_children():
				if child is CollisionShape2D:
					query.shape = child.shape
					query.transform = child.global_transform
			query.motion = Vector2(direction * 20, 0)
			query.collision_mask = Layers.ENEMY_HURTBOX
			query.collide_with_areas = true
			query.collide_with_bodies = false
			var fractions := level.get_world_2d().direct_space_state.cast_motion(query)
			check((fractions[1] < 1) == actual_contact, "independent actual shape confirms hit/miss fixture")
			item.rotation = PI - direction * 6 * step
			item._fly(step)
			check(health.current == (7 if actual_contact else 10), "rotated flight hits its real body, not old ghost center: dir %s actual %s health %s" % [direction, actual_contact, health.current])
			await end_level(level)
	for direction: float in [-1.0, 1.0]:
		await open_level(10.0)
		var barrel := _place(BARREL, 10.5)
		await physics_frames(4)
		check(await _pick_up(barrel), "blast preview fixture uses actual pickup")
		await _aim(Vector2(direction, 0))
		level.player.carry._update_preview()
		var predicted: Variant = level.player.carry.get("_preview_blast_center")
		var trace := CenterContactTrace.new()
		trace.configure(load(BARREL))
		level._entities.add_child(trace)
		trace.launch(level.player.carry.hold_point(), level.player.carry.launch_velocity(Vector2(direction, 0)), Combat.Team.PLAYER)
		trace.set_physics_process(false)
		for step in Engine.physics_ticks_per_second * 2:
			trace._fly(1.0 / Engine.physics_ticks_per_second)
			if trace.physical_center != Vector2.INF: break
		check(trace.physical_center != Vector2.INF, "barrel reaches real first terrain collision")
		check(trace.contact_center.distance_to(trace.physical_center) < .001, "actual blast origin matches the rotating body center")
		var point: Vector2 = predicted if typeof(predicted) == TYPE_VECTOR2 else Vector2.INF
		check(point != Vector2.INF and point.distance_to(trace.physical_center) < .001, "displayed blast radius uses the real impact center")
		_release_aim()
		await end_level(level)
