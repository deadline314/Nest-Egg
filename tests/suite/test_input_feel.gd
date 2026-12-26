class_name InputFeelSuite
extends TestSuite
## 輸入手感（NE-145）：緩衝與取消窗口來自資料、壞值退回預設；手把瞄準輔助只給手把、有錐形與距離限制、玩家輸入優先；
## 輸入延遲量測；衝刺提前按會排隊。

func run() -> void:
	await _test_vehicle_hitstop_interaction()
	await _test_vehicle_same_step_stop()
	await preload("res://tests/helpers/vehicle_deferred_input_checks.gd").run(self)
	_test_windows_from_data()
	_test_aim_assist()
	_test_latency()
	_test_mouse_labels()
	_test_generic_face_button_labels()
	_test_localized_controller_directions()
	await _test_controller_flow()
	await _test_paused_controller_notice()
	await _test_controller_ui_flow()
	await _test_start_facing_ignores_a_resting_mouse()
	await _test_shot_uses_current_aim()
	await _test_shot_releases_guard_pose()
	await _test_last_round_flash()
	await _test_dash_buffer()
	await _test_air_jump()


func _test_generic_face_button_labels() -> void:
	var previous := Story.language
	var last_pad := InputBindings.using_gamepad
	var device := InputBindings.active_device
	InputBindings._set_device(true, 999)
	for language: String in ["zh", "ja", "en"]:
		Story.language = language
		var expected := ["A (bottom)", "B (right)", "X (left)", "Y (top)"] if language == "en" else ["A（下）", "B（右）", "X（左）", "Y（上）"]
		var buttons := [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y]
		for index in buttons.size():
			check(InputBindings._button_label(buttons[index]) == expected[index],
					"generic face button uses an unambiguous position in " + language)
		check(InputBindings.joy_label(&"ui_accept") == expected[0] and InputBindings.joy_label(&"ui_cancel") == expected[1],
				"confirm and cancel get their face button labels from the same source in " + language)
		check(InputBindings.primary_label(&"ui_accept") == "A" and Keycap.glyph_count("A") == 1 and Keycap.glyph_count("A/B") == 2
				and Keycap.glyph_count("↑↓") == 1 and Keycap.glyph_count("LB/RB") == 0,
				"on-screen prompts use the short name and draw the position as an icon in " + language)
	Story.language = previous
	InputBindings._set_device(last_pad, device)


func _test_localized_controller_directions() -> void:
	var previous := Story.language
	var last_pad := InputBindings.using_gamepad
	var device := InputBindings.active_device
	InputBindings._set_device(true, 999)
	var labels := {
		"zh": ["十字", "左搖桿", "右搖桿", "Start 選單", "按鈕 63"],
		"ja": ["十字キー", "左スティック", "右スティック", "Start メニュー", "ボタン 63"],
		"en": ["D-pad ", "Left stick ", "Right stick ", "Start menu", "Button 63"],
	}
	var actions: Array[StringName] = [&"ui_up", &"ui_down", &"ui_left", &"ui_right"]
	var arrows := ["↑", "↓", "←", "→"]
	for language: String in labels:
		Story.language = language
		var expected: Array = labels[language]
		for index in actions.size():
			check(InputBindings.joy_label(actions[index]) == expected[0] + arrows[index],
					"controller navigation direction is localized in " + language)
		check(InputBindings.joy_label(&"aim_up") == expected[2] + "↑", "controller vertical aim label is localized in " + language)
		check(InputBindings.joy_label(&"aim_right") == expected[2] + "→", "controller horizontal aim label is localized in " + language)
		check(InputBindings._stick_label(JOY_AXIS_LEFT_Y, 1.0) == expected[1] + "↓", "controller movement axis label is localized in " + language)
		check(InputBindings._button_label(63) == expected[4], "unknown controller button retains a readable label in " + language)
		check(InputBindings.joy_label(&"map") == expected[3] and InputBindings.joy_label(&"quests") == expected[3],
				"unbound journal and map direct controller users to the localized pause menu in " + language)
	Story.language = previous
	InputBindings._set_device(last_pad, device)


func _test_mouse_labels() -> void:
	var previous := Story.language
	var labels := {"zh": ["右鍵", "滾輪↓", "滑鼠 99"], "ja": ["右クリック", "ホイール↓", "マウス 99"],
		"en": ["Right click", "Wheel ↓", "Mouse 99"]}
	for language: String in labels:
		Story.language = language
		check(InputBindings.code_label(-MOUSE_BUTTON_RIGHT) == labels[language][0]
				and InputBindings.code_label(-MOUSE_BUTTON_WHEEL_DOWN) == labels[language][1]
				and InputBindings.code_label(-99) == labels[language][2], "%s labels mouse clicks, wheel and unknown buttons consistently" % language)
	Story.language = previous


func _air_jump_press() -> void:
	Input.action_release(&"jump")
	await physics_frames(2)
	Input.action_press(&"jump")
	await physics_frames(2)


func _test_air_jump() -> void:
	var level := await start_level(PropsSuite.level_data())
	var player := level.player
	await physics_frames(10)
	check(player.is_on_floor() and not player.has_air_jump(), "a fresh run lands without the permanent aerial ability")
	await _air_jump_press()
	check(player.velocity.y < 0.0 and not player._air_jump_used, "the original ground jump does not consume an air jump")
	Input.action_release(&"jump")
	await physics_frames(8)
	var before := player.velocity.y
	await _air_jump_press()
	check(player.velocity.y > before and not player._air_jump_used, "an unearned second jump cannot reset upward velocity")
	Input.action_release(&"jump")
	await physics_frames(90)
	GameState.set_flag(&"ledger_disk_obtained", true, false)
	check(player.has_air_jump(), "the actual persisted disk milestone unlocks aerial movement")
	check(level.hud._hint_template.contains("{jump}") and level.hud._hint_template.contains("再按一次"), "unlock guidance uses the player's current jump binding")
	await _air_jump_press()
	Input.action_release(&"jump")
	await physics_frames(8)
	await _air_jump_press()
	check(player.velocity.y < -player.tuning.jump_velocity * 0.8 and player._air_jump_used, "a separate airborne press performs exactly one new upward impulse")
	Input.action_release(&"jump")
	await physics_frames(2)
	check(player.velocity.y > -player.tuning.jump_velocity * 0.65, "releasing the extra jump retains the original short-hop cut")
	before = player.velocity.y
	await _air_jump_press()
	check(player.velocity.y > before and player._air_jump_used, "a third press cannot create an unlimited air climb")
	Input.action_release(&"jump")
	await physics_frames(90)
	check(player.is_on_floor() and not player._air_jump_used, "real ground contact resets the extra jump")
	await _air_jump_press()
	Input.action_release(&"jump")
	await physics_frames(8)
	player._try_dash(1.0)
	check(player.state == Player.State.DASH and not player._air_jump_used, "air dashing does not consume the separate jump allowance")
	await physics_frames(16)
	await _air_jump_press()
	check(player.velocity.y < 0.0 and player._air_jump_used, "the extra jump remains available after an air dash")
	Input.action_release(&"jump")
	var saved_progress := RunSaveCodec.encode(GameState.story_progress_snapshot())
	GameState.set_flag(&"ledger_disk_obtained", false, false)
	check(not player.has_air_jump(), "the live formal condition remains authoritative when progress is removed")
	var restored := RunSaveCodec.decode(saved_progress)
	check(restored.has("data"), "existing progress serializes with no extra ability field")
	await end_level(level)
	GameState.restore_story_progress(restored.get("data", {}), "test_air_jump", false)
	level = await spawn_level(PropsSuite.level_data())
	check(level.player.has_air_jump() and not level.player._air_jump_used, "rebuilding the player preserves earned progress without a stale airborne counter")
	await end_level(level)


func _test_controller_ui_flow() -> void:
	var probe := ControllerFlowProbe.new()
	await probe.run(runner, check)


## 開場先面向要走的方向（ST-89）：滑鼠停著不轉，走哪邊面哪邊，動了滑鼠才瞄準。
func _test_start_facing_ignores_a_resting_mouse() -> void:
	var level := await start_level(PropsSuite.level_data())
	var player := level.player
	var used_gamepad := AimInput.using_gamepad
	var previous_direction := AimInput._last_stick_dir
	AimInput.using_gamepad = false
	for side: float in [-1.0, 1.0]:
		player.rest_aim(Vector2(side, 0.0))
		await physics_frames(4)
		check(player._aim_resting and player.facing == int(side), "she keeps facing %d at the start while the mouse rests" % int(side))
	Input.action_press(&"move_left")
	await physics_frames(3)
	Input.action_release(&"move_left")
	check(player._aim_resting and player.facing == -1, "walking the other way turns her before she has aimed")
	player._rest_mouse += Vector2(InputBindings.MOUSE_SWITCH_DISTANCE, 0.0)
	player._update_aim(0.0)
	check(not player._aim_resting, "moving the mouse as far as the device switch distance starts the aiming")
	AimInput.using_gamepad = used_gamepad
	AimInput.restore_direction(previous_direction)
	await end_level(level)


func _test_shot_uses_current_aim() -> void:
	var level := await start_level(PropsSuite.level_data())
	var player := level.player
	var previous_direction := AimInput._last_stick_dir
	var weapon := preload("res://data/weapons/railgun.tres")
	player.loadout.reset(weapon)
	AimInput.set_virtual_gamepad(player, true)
	AimInput.restore_direction(Vector2.RIGHT)
	await physics_frames(16)
	var old_muzzle := player.muzzle_position()
	var projectile: Projectile = ProjectilePool._free.back() if not ProjectilePool._free.is_empty() else null
	var ammo := player.loadout.mag_in(player.loadout.active_slot)
	# Aim and fire before the child gets another physics callback.
	AimInput.restore_direction(Vector2.LEFT)
	player._update_aim(0.0)
	player._try_fire()
	var muzzle := player.muzzle_position()
	check(projectile != null and projectile.active and projectile.spec == weapon.projectile
			and player.loadout.mag_in(player.loadout.active_slot) == ammo - 1,
			"the turn fires one live railgun round and uses one unit of ammo")
	check(projectile != null and projectile.global_position.distance_to(muzzle) < 0.001
			and projectile.velocity.x < 0.0 and muzzle.x < player.global_position.x
			and old_muzzle.x > player.global_position.x,
			"the first shot leaves the barrel on the new side before recoil")
	AimInput.set_virtual_gamepad(player, false)
	AimInput.restore_direction(previous_direction)
	await end_level(level)


func _test_last_round_flash() -> void:
	var level := await start_level(PropsSuite.level_data())
	var player := level.player
	var previous_direction := AimInput._last_stick_dir
	var pistol := preload("res://data/weapons/pistol.tres")
	var railgun := preload("res://data/weapons/railgun.tres")
	player.loadout.reset(pistol)
	var slot := player.loadout.equip(railgun)
	player.loadout.set_ammo(slot, 1, 0)
	AimInput.set_virtual_gamepad(player, true)
	AimInput.restore_direction(Vector2.RIGHT)
	await physics_frames(16)
	var projectile: Projectile = ProjectilePool._free.back() if not ProjectilePool._free.is_empty() else null
	var flash := Fx.sprites()
	flash.clear()
	player._try_fire()
	check(player.loadout.active_weapon() == pistol and player.loadout.mag_in(slot) == 0,
			"the last railgun round still returns to the pistol")
	check(projectile != null and projectile.active and projectile.spec == railgun.projectile,
			"the last round is still emitted from the railgun")
	var visual := player._visual
	check(projectile != null and flash.alive_count() > 0
			and flash._pos[0].is_equal_approx(projectile.global_position)
			and is_zero_approx(flash._rot[0]),
			"the visible flash shares the launched round's original barrel and direction")
	AimInput.restore_direction(Vector2.LEFT)
	player._update_aim(0.0)
	visual.firing_muzzle()
	check(projectile != null and player.muzzle_position().distance_to(projectile.global_position) > 10.0
			and flash._pos[0].is_equal_approx(projectile.global_position)
			and is_zero_approx(flash._rot[0]),
			"switching weapons and turning before draw cannot move or redirect the last flash")
	AimInput.set_virtual_gamepad(player, false)
	AimInput.restore_direction(previous_direction)
	await end_level(level)


func _test_shot_releases_guard_pose() -> void:
	var level := await start_level(PropsSuite.level_data())
	var player := level.player
	var previous_direction := AimInput._last_stick_dir
	player.loadout.reset(preload("res://data/weapons/pistol.tres"))
	AimInput.set_virtual_gamepad(player, true)
	AimInput.restore_direction(Vector2.RIGHT)
	Input.action_press(&"block")
	await physics_frames(24)
	var guarded_muzzle := player.muzzle_position()
	var ammo := player.loadout.mag_in(player.loadout.active_slot)
	var projectile: Projectile = ProjectilePool._free.back() if not ProjectilePool._free.is_empty() else null
	Input.action_press(&"shoot")
	player._process_normal(0.0)
	check(player.is_blocking and player.loadout.mag_in(player.loadout.active_slot) == ammo,
			"holding guard still prevents the shot")
	Input.action_release(&"block")
	player._process_normal(0.0)
	Input.action_release(&"shoot")
	var muzzle := player.muzzle_position()
	check(not player.is_blocking and muzzle.x > guarded_muzzle.x + 2.0 and projectile != null
			and projectile.active and projectile.global_position.distance_to(muzzle) < 0.001
			and player.loadout.mag_in(player.loadout.active_slot) == ammo - 1,
			"the shot on the guard-release tick leaves the extended barrel and spends one round")
	AimInput.set_virtual_gamepad(player, false)
	AimInput.restore_direction(previous_direction)
	await end_level(level)


func _joy_motion(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.device = 999  # Synthetic device; never claim a physical controller test.
	event.axis = axis
	event.axis_value = value
	return event


func _joy_button(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = 999
	event.button_index = button
	event.pressed = true
	return event


func _test_controller_flow() -> void:
	var previous_path := Settings.storage_path()
	var previous_gamepad := InputBindings.using_gamepad
	var previous_device := InputBindings.active_device
	var previous_aim := AimInput.using_gamepad
	var test_path := "user://test_controller_options.cfg"
	if FileAccess.file_exists(test_path):
		DirAccess.remove_absolute(test_path)
	Settings.use_storage(test_path)
	InputBindings.reload_from_settings()
	InputBindings._set_device(false)
	_test_controller_prompts()
	_test_controller_options(test_path)
	_test_controller_aim()
	await _test_controller_navigation()
	await _test_controller_interruption()
	Settings.use_storage(previous_path)
	InputBindings.reload_from_settings()
	InputBindings._set_device(previous_gamepad, previous_device)
	AimInput.using_gamepad = previous_aim
	DirAccess.remove_absolute(test_path)
	await runner.get_tree().process_frame


func _test_controller_prompts() -> void:
	InputBindings.observe_device(_joy_motion(JOY_AXIS_RIGHT_X, 0.15))
	check(not InputBindings.using_gamepad, "stick drift inside deadzone does not switch prompts")
	var notifications := [0]
	var changed := func() -> void: notifications[0] += 1
	InputBindings.bindings_changed.connect(changed)
	InputBindings.observe_device(_joy_motion(JOY_AXIS_RIGHT_X, 0.7))
	check(InputBindings.using_gamepad and AimInput.using_gamepad and notifications[0] == 1, "deliberate stick input switches aim and prompts once")
	var legend := InputBindings.format("{jump} {shoot} {ui_accept} {ui_cancel} {inventory_prev_tab} {inventory_next_tab}")
	check(not legend.contains("{") and legend.contains("RT") and legend.contains("LB") and legend.contains("RB"), "UI and fixed-action tokens use controller bindings")
	InputBindings.set_joy_button(&"jump", JOY_BUTTON_X)
	check(InputBindings.primary_label(&"jump").begins_with("X") and InputBindings.primary_label(&"interact").begins_with("A"), "controller rebinding swaps conflicts and refreshes actual prompts")
	check(InputBindings.set_joy_button(&"quests", -1) == &"" and InputBindings.get_joy_button(&"map") == -1, "clearing a controller slot does not swap other unbound actions")
	check(not InputBindings.joy_binding_error(&"map", JOY_BUTTON_X).is_empty(), "an optional shortcut cannot steal jump's only controller button")
	InputBindings.set_joy_button(&"map", JOY_BUTTON_X)
	check(InputBindings.get_joy_button(&"jump") == JOY_BUTTON_X and InputBindings.get_joy_button(&"map") == -1, "rejected controller conflicts preserve essential inputs")
	var old_button := InputBindings.get_joy_button(&"jump")
	InputBindings.set_joy_button(&"jump", JOY_BUTTON_MAX)
	check(InputBindings.get_joy_button(&"jump") == old_button, "invalid controller button indices are rejected")
	check(InputBindings.primary_label(&"map").contains("選單"), "unbound map shortcut directs the controller user to the menu")
	var mouse := InputEventMouseMotion.new()
	mouse.relative = Vector2(0.1, 0)
	InputBindings.observe_device(mouse)
	check(InputBindings.using_gamepad, "subpixel mouse noise does not switch devices")
	mouse.relative = Vector2(10, 0)
	InputBindings.observe_device(mouse)
	check(not InputBindings.using_gamepad and not AimInput.using_gamepad, "mouse movement switches both prompts and aim")
	InputBindings.observe_device(_joy_motion(JOY_AXIS_RIGHT_X, 0.7))
	check(not InputBindings.using_gamepad, "unchanged held stick does not reclaim control after mouse input")
	InputBindings.observe_device(_joy_motion(JOY_AXIS_RIGHT_X, 0.9))
	check(InputBindings.using_gamepad, "a deliberate new stick movement reclaims controller control")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_A
	key.pressed = true
	InputBindings.observe_device(key)
	check(not InputBindings.using_gamepad, "keyboard activity restores keyboard prompts")
	check(InputBindings.primary_label(&"ui_accept") == "Enter" and InputBindings.primary_label(&"jump") == "Space", "keyboard UI and action labels are unchanged by controller rebinding")
	InputBindings.bindings_changed.disconnect(changed)
	InputBindings.reset_to_defaults()
	check(_joy_button(JOY_BUTTON_A).is_action_pressed(&"ui_accept") and not _joy_motion(JOY_AXIS_TRIGGER_RIGHT, 1.0).is_action_pressed(&"ui_accept"), "A confirms menus on any device index; gameplay triggers cannot accidentally confirm")
	check(_joy_motion(JOY_AXIS_LEFT_Y, 1.0).is_action_pressed(&"ui_down") and _joy_button(JOY_BUTTON_DPAD_DOWN).is_action_pressed(&"ui_down"), "analog and digital menu navigation are both mapped on any device index")


func _test_controller_options(path: String) -> void:
	InputBindings.set_aim_deadzone(0.2)
	InputBindings.set_invert_aim_y(true)
	InputBindings.set_vibration_strength(0.25)
	check(InputBindings.filtered_aim(Vector2(0.1, 0.1)) == Vector2.ZERO, "radial deadzone suppresses diagonal stick drift")
	check(InputBindings.filtered_aim(Vector2(0.6, 0.8)).is_equal_approx(Vector2(0.6, -0.8)), "full-scale radial input stays normalized and Y inversion is applied once")
	check(InputBindings.vibration_for(0.8, 0.4).is_equal_approx(Vector2(0.2, 0.1)), "vibration strength scales both motors")
	Settings.save_now()
	Settings.use_storage(path)
	InputBindings.reload_from_settings()
	check(is_equal_approx(InputBindings.get_aim_deadzone(), 0.2) and InputBindings.get_invert_aim_y() and is_equal_approx(InputBindings.get_vibration_strength(), 0.25), "controller options survive a settings reload")
	InputBindings.set_vibration_strength(0.0)
	check(InputBindings.vibration_for(1.0, 1.0) == Vector2.ZERO, "zero vibration eliminates haptics without altering gameplay input")
	InputBindings.set_aim_deadzone(0.99)
	check(is_equal_approx(InputBindings.get_aim_deadzone(), 0.6) and is_equal_approx(InputMap.action_get_deadzone(&"aim_up"), 0.6), "aim deadzone range and InputMap stay synchronized")
	Settings.set_value("controller", "aim_deadzone", "broken")
	Settings.set_value("controller", "invert_aim_y", 7)
	Settings.set_value("controller", "vibration_strength", NAN)
	InputBindings.reload_from_settings()
	check(is_equal_approx(InputBindings.get_aim_deadzone(), 0.3) and not InputBindings.get_invert_aim_y() and is_equal_approx(InputBindings.get_vibration_strength(), 1.0), "malformed controller preferences use safe defaults")


func _test_controller_aim() -> void:
	var node := Node2D.new()
	runner.add_child(node)
	InputBindings.set_aim_deadzone(0.2)
	InputBindings.set_invert_aim_y(true)
	InputBindings.observe_device(_joy_button(JOY_BUTTON_X))
	Input.action_press(&"aim_down", 1.0)
	var origin := Vector2(100, 100)
	var direction := AimInput.direction_from(node, origin, Vector2.RIGHT)
	check(direction.y < -0.99, "synthetic stick aim observes the configured vertical inversion")
	Input.action_release(&"aim_down")
	check(AimInput.direction_from(node, origin, Vector2.RIGHT).y < -0.99, "neutral stick retains its last aim direction")
	Input.action_press(&"aim_right", 1.0)
	var mouse := InputEventMouseMotion.new()
	mouse.relative = Vector2(10, 0)
	InputBindings.observe_device(mouse)
	direction = AimInput.direction_from(node, origin, Vector2.LEFT)
	check(not AimInput.using_gamepad and direction.x < 0.0, "held right-stick action cannot override a later mouse source")
	InputBindings.clear_held_inputs()
	InputBindings.set_invert_aim_y(false)
	Input.action_press(&"aim_right")
	AimInput.set_virtual_gamepad(node, true)
	check(AimInput.direction_from(node, origin, Vector2.LEFT).x > 0.99 and not AimInput.using_gamepad and not InputBindings.using_gamepad, "virtual tool aim is node-scoped and does not alter recent real devices")
	AimInput.set_virtual_gamepad(node, false)
	check(AimInput.direction_from(node, origin, Vector2.LEFT).x < 0.0, "clearing a tool override restores the recent mouse source")
	InputBindings.clear_held_inputs()
	var layer := CanvasLayer.new()
	layer.transform = Transform2D(Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	runner.add_child(layer)
	var hidden := Node2D.new()
	layer.add_child(hidden)
	check(AimInput.direction_from(hidden, origin, Vector2.UP) == Vector2.UP, "singular canvas safely retains fallback aim without mouse inversion")
	check(AimInput.target_point(hidden, origin, Vector2.UP) == origin + Vector2.UP * 72.0, "singular canvas safely retains a fallback crosshair without mouse inversion")
	# 負控制已驗完；queue_free 延後執行前，不把奇異畫布留給下一個 UI 輸入事件求逆。
	layer.transform = Transform2D.IDENTITY
	layer.queue_free()
	node.queue_free()


func _test_paused_controller_notice() -> void:
	var original := Story.language
	var level := await start_level(PropsSuite.level_data())
	var pause := level._pause_menu
	pause.open()
	await frames(3)
	var copy := {
		"zh": "手把斷線了，請先用鍵盤。",
		"ja": "コントローラーが切れました。キーボードで操作してください。",
		"en": "Controller disconnected. Use the keyboard for now.",
	}
	var same_banner: UiBanner
	for language: String in copy:
		Story.set_language(language)
		pause._actions["menu"].grab_focus()
		InputBindings._set_device(true, 519)
		Input.action_press(&"shoot")
		await frames(2)
		var focused := runner.get_viewport().gui_get_focus_owner()
		InputBindings._on_joy_connection_changed(519, false)
		var notice: UiBanner = InputBindings._disconnect_notice
		await frames(2)
		if same_banner == null:
			same_banner = notice
		check(notice == same_banner and notice._label.text == copy[language],
				"%s reuses the localized device banner with the open menu" % language)
		check((notice.get_parent() as CanvasLayer).layer > pause.layer
				and notice.mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_DISABLED,
				"the banner is visible above the modal without intercepting pointer input")
		check(runner.get_tree().paused and runner.get_viewport().gui_get_focus_owner() == focused
				and not InputBindings.is_controller_interrupted() and not Input.is_action_pressed(&"shoot"),
				"the open pause keeps focus while lost device inputs are released")
		check(pause._menu_hints.is_visible_in_tree()
				and not pause._menu_hints.get_global_rect().intersects(notice.get_global_rect()),
				"the localised fallback does not cover the longest pause focus help")
	InputBindings._dismiss_disconnect_notice()
	check(InputBindings._disconnect_notice == null and not PromptLayout._obstacles.has(same_banner),
			"dismissal releases the global notice and its prompt layout obstacle")
	Story.set_language(original)
	pause.close()
	await end_level(level)


func _test_controller_interruption() -> void:
	var device_snapshot: Dictionary[int, bool] = InputBindings._connected_joypads.duplicate()
	InputBindings._connected_joypads.clear()
	var player := Node2D.new()
	runner.add_child(player)
	player.add_to_group(&"player")
	InputBindings.observe_device(_joy_button(JOY_BUTTON_X))
	Input.action_press(&"shoot")
	Input.action_press(&"jump")
	InputBindings._on_joy_connection_changed(123, false)
	check(not InputBindings.is_controller_interrupted(), "disconnecting an inactive controller does not pause")
	InputBindings._on_joy_connection_changed(999, false)
	check(InputBindings.is_controller_interrupted() and runner.get_tree().paused and GameplayLock.is_locked(), "disconnecting the active controller protects live gameplay")
	check(not Input.is_action_pressed(&"shoot") and not Input.is_action_pressed(&"jump"), "disconnect releases held gameplay actions")
	var prompt := InputBindings._recovery_prompt
	check(is_instance_valid(prompt) and prompt.is_visible_in_tree(), "disconnect has a persistent visible recovery prompt")
	await runner.get_tree().process_frame
	await runner.get_tree().process_frame
	check(runner.get_viewport().gui_get_focus_owner() == prompt.resume_button and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "recovery owns visible focus and exposes the mouse")
	Input.parse_input_event(_joy_button(JOY_BUTTON_B))
	Input.parse_input_event(_joy_motion(JOY_AXIS_LEFT_Y, 0.8))
	await runner.get_tree().process_frame
	check(InputBindings.is_controller_interrupted() and runner.get_viewport().gui_get_focus_owner() == prompt.resume_button, "cancel and stick motion cannot resume or escape recovery focus")
	var available_text: String = prompt.copy("手把可用", "コントローラーが使えます", "Controller ready")
	InputBindings._on_joy_connection_changed(997, true)
	InputBindings._on_joy_connection_changed(998, true)
	InputBindings._on_joy_connection_changed(998, false)
	check(prompt._title.text == available_text and InputBindings.is_controller_interrupted(),
		"unplugging the last added pad keeps recovery ready when another is still connected")
	var pad_confirm := InputBindings.primary_label(&"ui_accept")
	var keyboard_confirm := InputBindings.code_label(InputBindings.UI_ACTIONS[&"ui_accept"][0])
	check(prompt._legend.text.contains(pad_confirm) and prompt._legend.text.contains(keyboard_confirm),
		"recovery labels both confirm inputs before a player chooses which to use")
	InputBindings._on_joy_connection_changed(997, false)
	InputBindings._on_joy_connection_changed(999, true)
	check(InputBindings.is_controller_interrupted(), "reconnecting alone does not resume gameplay")
	check(prompt._title.text == available_text, "recovery visibly acknowledges a usable controller")
	InputBindings._on_joy_connection_changed(999, false)
	check(InputBindings.is_controller_interrupted() and InputBindings._recovery_prompt == prompt and prompt._title.text == prompt.copy("手把斷線了", "コントローラーが切れました", "Controller disconnected"), "repeated disconnect keeps one prompt and one pause")
	Input.parse_input_event(_joy_button(JOY_BUTTON_A))
	await runner.get_tree().process_frame
	await runner.get_tree().process_frame
	check(not runner.get_tree().paused and not GameplayLock.is_locked() and not Input.is_action_pressed(&"jump"), "deliberate confirmation resumes without leaking a jump")
	check(InputBindings._recovery_prompt == null and InputBindings._recovery_layer == null and not is_instance_valid(prompt), "confirmation removes recovery UI without leaving an input blocker")
	var confirm_release := _joy_button(JOY_BUTTON_A)
	confirm_release.pressed = false
	Input.parse_input_event(confirm_release)
	runner.get_tree().paused = true
	InputBindings._on_joy_connection_changed(999, false)
	check(runner.get_tree().paused and not InputBindings.is_controller_interrupted(), "a pre-existing modal pause remains owned by its screen")
	runner.get_tree().paused = false
	Input.action_press(&"shoot")
	InputBindings._on_focus_exited()
	check(not Input.is_action_pressed(&"shoot"), "focus loss clears held actions")
	InputBindings.observe_device(_joy_button(JOY_BUTTON_X))
	InputBindings._on_joy_connection_changed(999, false)
	await runner.get_tree().process_frame
	await runner.get_tree().process_frame
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ENTER
	key.keycode = KEY_ENTER
	key.pressed = true
	Input.parse_input_event(key)
	await runner.get_tree().process_frame
	check(not InputBindings.is_controller_interrupted() and not runner.get_tree().paused and not InputBindings.using_gamepad, "keyboard confirmation resumes and restores keyboard prompts")
	check(not Input.is_action_pressed(&"jump") and not Input.is_action_pressed(&"interact"), "keyboard confirmation does not leak gameplay actions")
	key.pressed = false
	Input.parse_input_event(key)
	# 恢復不得放掉別人的暫停；按鈕也必須能用真實滑鼠事件操作。
	InputBindings.observe_device(_joy_button(JOY_BUTTON_X))
	InputBindings._on_joy_connection_changed(999, false)
	await runner.get_tree().process_frame
	await runner.get_tree().process_frame
	prompt = InputBindings._recovery_prompt
	var other_lock := GameplayLock.acquire(player)
	var point: Vector2 = prompt.resume_button.get_global_rect().get_center()
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = prompt.get_viewport().get_final_transform() * point
	mouse.pressed = true
	Input.parse_input_event(mouse)
	await runner.get_tree().process_frame
	mouse = mouse.duplicate()
	mouse.pressed = false
	Input.parse_input_event(mouse)
	await runner.get_tree().process_frame
	await runner.get_tree().process_frame
	check(not InputBindings.is_controller_interrupted() and InputBindings._recovery_prompt == null, "mouse can deliberately activate recovery")
	check(runner.get_tree().paused and GameplayLock.held_only_by(other_lock), "recovery releases only its own lock")
	check(not Input.is_action_pressed(&"shoot"), "mouse recovery does not leak a shot")
	GameplayLock.release(other_lock)
	InputBindings.observe_device(_joy_button(JOY_BUTTON_X))
	InputBindings._on_joy_connection_changed(999, false)
	player.free()
	await runner.get_tree().process_frame
	check(not InputBindings.is_controller_interrupted() and not GameplayLock.is_locked() and InputBindings._recovery_layer == null, "removing the interrupted player releases the prompt and its pause")
	InputBindings._connected_joypads = device_snapshot


func _test_controller_navigation() -> void:
	var column := VBoxContainer.new()
	runner.add_child(column)
	var buttons: Array[Button] = []
	for index in 3:
		var button := Button.new()
		button.text = "Navigation %d" % index
		column.add_child(button)
		buttons.append(button)
	for index in 3:
		buttons[index].focus_neighbor_bottom = buttons[(index + 1) % 3].get_path()
	await runner.get_tree().process_frame
	buttons[0].grab_focus()
	InputBindings.clear_held_inputs()
	InputBindings._input(_joy_motion(JOY_AXIS_LEFT_Y, 0.8))
	await runner.get_tree().process_frame
	await runner.get_tree().process_frame
	check(runner.get_viewport().gui_get_focus_owner() == buttons[1], "analog menu direction moves focus once")
	InputBindings._input(_joy_motion(JOY_AXIS_LEFT_Y, 0.9))
	await runner.get_tree().process_frame
	check(runner.get_viewport().gui_get_focus_owner() == buttons[1], "axis motion noise does not rapidly advance menu selection")
	InputBindings._on_navigation_repeat()
	await runner.get_tree().process_frame
	check(runner.get_viewport().gui_get_focus_owner() == buttons[2], "held analog direction repeats through the shared timer")
	InputBindings._input(_joy_motion(JOY_AXIS_LEFT_Y, 0.0))
	check(InputBindings._navigation_action == &"" and InputBindings._navigation_timer.is_stopped(), "neutral analog stick stops menu repeat")
	InputBindings.clear_held_inputs()
	column.free()


func _test_windows_from_data() -> void:
	var errors: PackedStringArray = InputFeel.validate()
	check(errors.is_empty(), "input feel data has no errors: %s" % ", ".join(errors))
	for key in InputFeel.KNOWN_BUFFERS:
		check(InputFeel.window(key, -1.0) >= 0.0, "window %s is defined in data" % key)
	check(is_equal_approx(MeleeData.buffer_time(), InputFeel.window("melee_buffer", 0.0)), "the melee buffer comes from the input data")
	check(InputFeel.window("test_no_such_window", 0.07) == 0.07, "a missing window falls back to the given default")


func _targets(positions: Array) -> Array:
	var nodes: Array = []
	for pos: Vector2 in positions:
		var node := Node2D.new()
		runner.get_tree().root.add_child(node)
		node.global_position = pos
		nodes.append(node)
	return nodes


func _free(nodes: Array) -> void:
	for node: Node in nodes:
		node.queue_free()


func _test_aim_assist() -> void:
	var origin := Vector2(0.0, 0.0)
	# 目標在搖桿方向微偏處（敵人瞄點是腳底往上 20）：往目標拉一點。
	var near := _targets([Vector2(200.0, 20.0 + 14.0)])
	var pulled := InputFeel.assist(origin, Vector2.RIGHT, near, 0.0, true)
	var target_angle := Vector2(200.0, 14.0).angle()
	check(pulled.angle() > 0.0 and pulled.angle() < target_angle + 0.001, "the assist pulls the aim toward a target inside the cone (%.3f of %.3f rad)" % [pulled.angle(), target_angle])
	# 只給手把。
	check(InputFeel.assist(origin, Vector2.RIGHT, near, 0.0, false) == Vector2.RIGHT, "the mouse is never assisted")
	# 錐形與距離之外不拉。
	var outside := _targets([Vector2(200.0, 20.0 + 120.0), Vector2(900.0, 20.0)])
	check(InputFeel.assist(origin, Vector2.RIGHT, outside, 0.0, true) == Vector2.RIGHT, "targets outside the cone or too far away do not pull")
	# 玩家輸入優先：搖桿快速轉動時輔助關閉。
	check(InputFeel.assist(origin, Vector2.RIGHT, near, 99.0, true) == Vector2.RIGHT, "fast stick turns switch the assist off")
	# 拉力有上限：最多只拉到目標，而且遠小於整個錐形。
	var assisted_angle := absf(pulled.angle())
	check(assisted_angle <= absf(target_angle) and assisted_angle >= 0.0, "the assist never overshoots the target")
	check(InputFeel.assist(origin, Vector2.ZERO, near, 0.0, true) == Vector2.ZERO, "no stick input means no assist")
	_free(near)
	_free(outside)


func _test_latency() -> void:
	InputFeel.reset_latency()
	check(InputFeel.resolve(&"shoot") == -1.0, "resolving an action that was never pressed gives nothing")
	InputFeel.mark(&"shoot")
	OS.delay_msec(5)
	var elapsed := InputFeel.resolve(&"shoot")
	check(elapsed >= 4.0 and elapsed < 500.0 and is_equal_approx(InputFeel.last_ms, elapsed), "the latency is the time from the press to the effect (%.1f ms)" % elapsed)
	check(InputFeel.samples == 1 and is_equal_approx(InputFeel.average_ms, elapsed), "the running average follows the samples")
	check(Feel.read_counters().has("input_latency_ms"), "the diagnostics expose the input latency")
	InputFeel.reset_latency()


func _test_dash_buffer() -> void:
	var level := await start_level(PropsSuite.level_data())
	var player := level.player
	await physics_frames(10)
	player._dash_cooldown_left = 0.08
	player._try_dash(1.0)
	check(player.state != Player.State.DASH and player._dash_buffer_left > 0.0, "a dash pressed during the cooldown is queued")
	await physics_frames(12)
	check(player._dash_buffer_left == 0.0 and (player.state == Player.State.DASH or player._dash_cooldown_left > 0.0), "the queued dash fires when the cooldown ends")
	await physics_frames(3)
	await end_level(level)


func _vehicle_press() -> void:
	Input.action_press(&"interact")
	await frames(2)
	Input.action_release(&"interact")
	await frames(1)


func _test_vehicle_hitstop_interaction() -> void:
	var language := Story.language
	Story.language = "en"
	var level := await start_level(load("res://data/levels/level_01.tres") as LevelData)
	for node in level.find_children("*", "", true, false):
		if node is Enemy:
			node.set_physics_process(false)
	var player := level.player
	var vehicle: Vehicle
	for node in runner.get_tree().get_nodes_in_group(&"vehicles"):
		if level.is_ancestor_of(node):
			vehicle = node
			break
	check(vehicle != null, "hitstop input uses a real authored vehicle")
	if vehicle == null:
		Story.language = language
		await end_level(level)
		return
	check(vehicle._prompt._display_text == "%s Ride the Bulwark MK-II" % InputBindings.primary_label(&"interact"),
			"the real vehicle uses its localized name and current boarding key")
	Fx.thaw_all()
	player.global_position = vehicle.global_position + Vector2(-8, -2)
	player.velocity = Vector2.ZERO
	Fx.freeze([player], 0.08)
	var until: int = Fx._frozen[player][0]
	await _vehicle_press()
	check(player.state == Player.State.MOUNTED and vehicle.driver == player, "polling interaction mounts the real vehicle while its player is locally stopped")
	check(level.hud._gauges.vehicle_visible and level.hud._gauges.vehicle_label == "Mech", "active vehicle durability uses the selected locale")
	var banner := level.hud.toast_banner
	check(banner._label.text == "Riding the Bulwark MK-II. %s to get off" % InputBindings.primary_label(&"interact"),
			"mounting displays the actual dismount action in English")
	var used_gamepad := InputBindings.using_gamepad
	var active_device := InputBindings.active_device
	InputBindings._set_device(not used_gamepad, 999 if not used_gamepad else -1)
	check(banner._label.text == "Riding the Bulwark MK-II. %s to get off" % InputBindings.primary_label(&"interact"),
			"the already visible dismount banner updates when the input device changes")
	InputBindings._set_device(used_gamepad, active_device)
	check(player.process_mode == Node.PROCESS_MODE_DISABLED and Fx._frozen.has(player) and int(Fx._frozen[player][0]) == until, "accepting the command preserves the actor stop and its original deadline")
	if player.state != Player.State.MOUNTED:
		player.mount_vehicle(vehicle)  # Setup for the independent exit case; the failed mount above remains failed.
	Fx.freeze([vehicle], 0.08)
	await _vehicle_press()
	check(player.state == Player.State.MOUNTED and vehicle.driver == player, "local stop never bypasses the existing mount input grace")
	Fx.thaw_all()
	await frames(24)
	Fx.freeze([player, vehicle], 0.08)
	var press := InputEventAction.new()
	press.action = &"interact"
	press.pressed = true
	Input.parse_input_event(press)
	Input.flush_buffered_events()
	await frames(2)
	check(player.state == Player.State.NORMAL and vehicle.driver == null, "public event interaction exits an actually stopped vehicle after grace")
	if player.state == Player.State.MOUNTED:
		player.dismount_vehicle(false)  # Independent hold/pause cases still run after a failed exit.

	Fx.thaw_all()
	await frames(24)
	player.global_position = vehicle.global_position + Vector2(-8, -2)
	player.velocity = Vector2.ZERO
	await frames(3)
	check(player.state == Player.State.NORMAL and vehicle.driver == null, "holding the same interaction cannot mount again after exit cooldown expires")
	var release := press.duplicate() as InputEventAction
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	await frames(2)
	var lock := GameplayLock.acquire(level)
	await _vehicle_press()
	GameplayLock.release(lock)
	await frames(3)
	check(player.state == Player.State.NORMAL and vehicle.driver == null, "an interaction during pause and gameplay lock never executes on return")
	var mode := player.process_mode
	player.process_mode = Node.PROCESS_MODE_DISABLED
	Fx.freeze([player], 0.08)
	await _vehicle_press()
	check(player.state == Player.State.NORMAL and vehicle.driver == null, "an independently disabled player never gains input through an FX stop")
	Fx.thaw_all()
	player.process_mode = mode
	player.global_position = vehicle.global_position + Vector2(-100, -2)
	player.velocity = Vector2.ZERO
	Fx.freeze([player], 0.08)
	await _vehicle_press()
	check(player.state == Player.State.NORMAL and vehicle.driver == null, "local stop preserves the authored mount distance")
	Fx.thaw_all()
	Input.action_release(&"interact")
	Story.language = language
	await end_level(level)


## Combat can stop actors after the early input poll but before their simulation.
class VehicleStepStop extends Node:
	var actors: Array = []
	var stopped := false

	func _ready() -> void:
		process_physics_priority = -50

	func _physics_process(_delta: float) -> void:
		if not stopped and Input.is_action_pressed(&"interact"):
			stopped = true
			# This fixture tests ordering. Each case thaws explicitly before returning.
			Fx.freeze(actors, 2.0)


func _test_vehicle_same_step_stop() -> void:
	var level := await start_level(load("res://data/levels/level_01.tres") as LevelData)
	for node in level.find_children("*", "", true, false):
		if node is Enemy:
			node.set_physics_process(false)
	var player := level.player
	var vehicle: Vehicle
	for node in runner.get_tree().get_nodes_in_group(&"vehicles"):
		if level.is_ancestor_of(node):
			vehicle = node
			break
	check(vehicle != null, "same-step stop uses the authored vehicle")
	if vehicle == null:
		await end_level(level)
		return
	Fx.thaw_all()
	player.global_position = vehicle.global_position + Vector2(-8, -2)
	player.velocity = Vector2.ZERO
	await frames(2)
	var stop := VehicleStepStop.new()
	stop.actors = [player, vehicle]
	level.add_child(stop)
	Input.action_press(&"interact")
	await frames(1)
	Input.action_release(&"interact")
	await frames(2)
	check(stop.stopped and Fx.is_frozen(player) and Fx.is_frozen(vehicle), "same-step command keeps both actual actors stopped")
	check(player.state == Player.State.MOUNTED and vehicle.driver == player, "interaction survives a stop between input polling and actor simulation")
	stop.queue_free()
	Fx.thaw_all()
	if player.state != Player.State.MOUNTED:
		player.mount_vehicle(vehicle)  # The independent exit case retains the failed mount above.
	await frames(24)
	stop = VehicleStepStop.new()
	stop.actors = [player, vehicle]
	level.add_child(stop)
	Input.action_press(&"interact")
	await frames(1)
	Input.action_release(&"interact")
	await frames(2)
	check(stop.stopped and Fx.is_frozen(player) and Fx.is_frozen(vehicle), "same-step exit preserves both actor stops")
	check(player.state == Player.State.NORMAL and vehicle.driver == null, "exit survives a stop between input polling and vehicle simulation")
	Fx.thaw_all()
	Input.action_release(&"interact")
	await end_level(level)
