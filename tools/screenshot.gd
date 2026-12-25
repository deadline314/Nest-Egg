extends Node
## 開發工具：自動擷取遊戲畫面（檢查美術、光影、UI 排版用）。
## 用法：godot res://tools/screenshot.tscn -- --out=/絕對路徑/資料夾 [--scenario=名稱]
## 情境：all（預設）、stages、hud、spots（--scenario=spots:關卡檔:名稱）、reactions（--scenario=reactions:關卡id:欄，NE-240 人物反應）、environment、cutscene、screens、flow、transition、ui、settings、mouse_aim、block、story、story_ch2、portraits、rin_damage、rin_fit、rin_light、rin_perf、cast_lineup、chapter2、collectibles、progression、supply、reclaimer、props、new_enemies、dynamic_hud、weapons、reload、consumables、story_items、inventory、lighting、postfx、brightness、quality、combat_light、normals、npc、death、menus
## 需要可渲染的環境（有 GPU 或軟體 Vulkan / OpenGL）。

const LEVEL_PATH := "res://data/levels/level_01.tres"

var _out_dir := "user://screenshots"
var _scenario := "all"
## --brightness=0..1：拍攝時暫時調整亮度設定（看材質細節用；結束後還原）。-1 代表不動。
## --hurtboxes：畫出敵人的部位受擊框（核對判定與畫面是否對齊）。
var _brightness := -1.0
var _gamepad := false  # --gamepad：拍照前把目前裝置設成手把，檢查按鍵提示（NE-229）
var _legacy_exposure := false
## --without=節點名稱：spots 情境每個點多拍一張把所有同名節點藏起來的畫面（同一格鏡頭的有／無對照）。
var _without_node := ""
var _scripted_aim_actor: WeakRef


func _set_scripted_aim(player: Player, enabled: bool) -> void:
	if enabled and not is_instance_valid(player):
		push_error("[Screenshot] Scripted aim requires a live player.")
		return
	if is_instance_valid(player):
		AimInput.set_virtual_gamepad(player, enabled)
	_scripted_aim_actor = weakref(player) if enabled else null
	if enabled:
		Input.action_press(&"aim_right")
	else:
		Input.action_release(&"aim_right")


func _exit_tree() -> void:
	if _scripted_aim_actor != null:
		var actor := _scripted_aim_actor.get_ref() as Player
		if is_instance_valid(actor):
			AimInput.set_virtual_gamepad(actor, false)
	Input.action_release(&"aim_right")


var _flags: PackedStringArray = []


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
		elif arg.begins_with("--scenario="):
			_scenario = arg.trim_prefix("--scenario=")
		elif arg.begins_with("--flags="):
			_flags = arg.trim_prefix("--flags=").split(",", false)  # 氣泡情境：開局後先寫入這些故事旗標，拍有條件的回訪
		elif arg.begins_with("--brightness="):
			_brightness = float(arg.trim_prefix("--brightness="))
		elif arg == "--font=pixel":
			UiKit.style_override = "pixel"  # 介面字型改回像素字（NE-215 修前畫面；不改使用者的設定檔）
			UiKit.apply_font_style()
		elif arg.begins_with("--font-body="):
			UiKit.face_override["zh"] = arg.trim_prefix("--font-body=")  # 換字型比較（NE-555）：繁中與英文內文改用這個字檔
			UiKit.apply_font_style()
		elif arg.begins_with("--font-body-ja="):
			UiKit.face_override["ja"] = arg.trim_prefix("--font-body-ja=")
			UiKit.apply_font_style()
		elif arg.begins_with("--font-face="):
			var face := arg.trim_prefix("--font-face=").split(":", true, 1)  # 角色:字檔，例如 title:D:/a.ttf
			UiKit.face_override[face[0]] = face[1]
			UiKit.apply_font_style()
		elif arg.begins_with("--lang="):
			Story.set_language(arg.trim_prefix("--lang="))  # 只改這次執行的語言，不寫設定檔
		elif arg == "--reduced-effects":  # 減少閃光、關掉震動、光影最低檔：看戰鬥還讀不讀得懂（NE-241；不碰玩家的設定檔）
			Settings.use_storage("user://screenshot-reduced-effects.cfg")
			Settings.set_reduce_flashes(true)
			Settings.set_feel_scale("shake", 0.0)
			Settings.set_light_quality(LightQuality.Tier.LOW)
		elif arg == "--sound-log":
			add_child(preload("res://tools/sound_log.gd").new())  # 錄影時記下每一個音效響在第幾格
		elif arg == "--legacy-exposure":
			_legacy_exposure = true  # 修正前的曝光設定：玩家的光固定 0.75、泛光不限亮度（NE-213 修前畫面）
		elif arg == "--rigid":
			CharacterRig.force_rigid_limbs = true  # 角色維持剛體零件（NE-204 修前畫面）
		elif arg.begins_with("--without="):
			_without_node = arg.trim_prefix("--without=")
		elif arg == "--gamepad":
			_gamepad = true
			# 情境裡模擬的按鍵會把裝置切回鍵盤；每一格都換回手把。
			get_tree().process_frame.connect(func() -> void:
				if not InputBindings.using_gamepad:
					InputBindings._set_device(true, 0))
		elif arg.begins_with("--boss-trace="):
			var trace := BossTrace.new()
			trace.path = arg.trim_prefix("--boss-trace=")
			add_child(trace)
		elif arg == "--hurtboxes":
			Enemy.debug_hurtboxes = true  # 開發檢查：畫出敵人的部位受擊框（黃＝弱點、青＝一般部位）
		elif arg.begins_with("--text-scale="):
			# 文字放大檢查（NE-228）：改用獨立設定檔，不寫進玩家的設定。
			Settings.use_storage("user://screenshot-probe-settings.cfg")
			Settings.set_ui_text_scale(float(arg.trim_prefix("--text-scale=")))
		elif arg.begins_with("--size="):
			var dims := arg.trim_prefix("--size=").split("x")
			if dims.size() == 2 and int(dims[0]) >= 640 and int(dims[1]) >= 360:
				get_window().size = Vector2i(int(dims[0]), int(dims[1]))
				DisplayMode.ensure_scaling(get_window())
			else:
				push_error("[screenshot] --size 格式是 寬x高，且不小於 640x360：%s" % arg)
	if DirAccess.make_dir_recursive_absolute(_out_dir) != OK:
		push_error("[Screenshot] 無法建立截圖資料夾：%s" % _out_dir)
		get_tree().quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	add_child(LightKit.create_environment())
	# 劇情演出會暫停遊戲並蓋住畫面；只有 story 情境需要拍到演出。
	Story.auto_skip = _scenario != "story" and _scenario != "story_ch2"
	if _scenario == "item_icons":
		await _run_item_icons()
		get_tree().quit()
		return
	if _scenario == "item_inventory":
		await _run_item_inventory()
		get_tree().quit()
		return
	if _scenario in ["chapter_roster", "strike_placement", "part_trial", "part_show", "gun_look"]:
		var capture_scenario: Node = load("res://tools/scenarios/%s_scenario.gd" % _scenario).new()
		capture_scenario.out_dir = _out_dir
		add_child(capture_scenario)
		await capture_scenario.run()
		get_tree().quit()
		return
	if _scenario == "story_features":
		await StoryFeaturesScenario.run(self)
		get_tree().quit()
		return
	if _scenario.begins_with("spots"):
		if _brightness >= 0.0:
			Settings.set_brightness(_brightness)
		await _run_spots()
		if _brightness >= 0.0:
			Settings.set_brightness(Settings.BRIGHTNESS_DEFAULT)
		get_tree().quit()
		return
	if _scenario.begins_with("place:"):
		await _run_place()
		get_tree().quit()
		return
	if _scenario.begins_with("dressing:"):
		await _run_dressing()
		get_tree().quit()
		return
	if _scenario.begins_with("respawn:"):
		await _run_respawn()
		get_tree().quit()
		return
	if _scenario.begins_with("reactions:"):
		await _run_reactions()
		get_tree().quit()
		return
	if _scenario.begins_with("arena"):
		await _run_arena()
		get_tree().quit()
		return
	if _scenario.begins_with("bubbles"):
		await _run_bubbles()
		get_tree().quit()
		return
	if _scenario.begins_with("exposure_light"):
		await _run_exposure_light()
		get_tree().quit()
		return
	if _scenario.begins_with("exposure_lamp@"):
		await _run_exposure_lamp()
		get_tree().quit()
		return
	if _scenario.begins_with("exposure_play@"):
		await _run_exposure_play()
		get_tree().quit()
		return
	if _scenario.begins_with("exposure_states@"):
		await _run_exposure_states()
		get_tree().quit()
		return
	if _scenario.begins_with("exposure_sweep@"):
		await _run_exposure_sweep()
		get_tree().quit()
		return
	if _scenario.begins_with("exposure@"):
		await _run_exposure_at()
		get_tree().quit()
		return
	if _scenario.begins_with("exposure"):
		await _run_exposure()
		get_tree().quit()
		return
	if _scenario == "pawn":
		await _run_pawn()
		get_tree().quit()
		return
	if _scenario == "hud":
		await _run_hud()
		get_tree().quit()
		return
	if _scenario == "environment":
		await _run_environment()
		get_tree().quit()
		return
	if _scenario == "stages":
		await _run_stages()
		get_tree().quit()
		return
	if _scenario == "overlays":
		await _run_overlays()
		get_tree().quit()
		return
	if _scenario.begins_with("cutscenes"):
		await _run_cutscenes(_scenario.split(":")[1] if _scenario.contains(":") else "")
		get_tree().quit()
		return
	if _scenario == "cutscene":
		await _run_cutscene()
		get_tree().quit()
		return
	if _scenario == "screens":
		await _run_screens()
		get_tree().quit()
		return
	if _scenario == "fonts":
		await _run_fonts()
		get_tree().quit()
		return
	if _scenario == "flow":
		await _run_flow()
		get_tree().quit()
		return
	if _scenario == "transition":
		await _run_transition()
		get_tree().quit()
		return
	if _scenario == "ui":
		await _run_ui()
		get_tree().quit()
		return
	if _scenario == "settings":
		await _run_settings()
		get_tree().quit()
		return
	if _scenario == "lab_music":
		await _run_lab_music()
		get_tree().quit()
		return
	if _scenario == "lab_sting":
		await _run_lab_music("victory", "lab_sting")
		get_tree().quit()
		return
	if _scenario == "lab_guns":
		await _run_lab_guns()
		get_tree().quit()
		return
	if _scenario == "lab_compare":
		await _run_lab_compare()
		get_tree().quit()
		return
	if _scenario == "lab_voice":
		await _run_lab_voice()
		get_tree().quit()
		return
	if _scenario == "lab_sources":
		await _run_lab_sources()
		get_tree().quit()
		return
	if _scenario == "lab_apply":
		await _run_lab_apply()
		get_tree().quit()
		return
	if _scenario == "lab_live":
		await _run_lab_live()
		get_tree().quit()
		return
	if _scenario == "lab_footsteps":
		await _run_lab_live("lab_footsteps")
		get_tree().quit()
		return
	if _scenario == "lab_clip":
		await _run_lab_clip()
		get_tree().quit()
		return
	if _scenario == "menus":
		await _run_menus()
		get_tree().quit()
		return
	if _scenario == "story":
		await _run_story()
		get_tree().quit()
		return
	if _scenario == "story_ch2":
		await _run_story_ch2()
		get_tree().quit()
		return
	if _scenario == "portraits":
		await _run_portraits()
		get_tree().quit()
		return
	if _scenario == "new_enemies":
		await _run_new_enemies()
		get_tree().quit()
		return
	if _scenario == "chapter2":
		await _run_chapter2()
		get_tree().quit()
		return
	if _scenario == "reclaimer":
		await _run_reclaimer()
		get_tree().quit()
		return
	if _scenario == "supply":
		await _run_supply()
		get_tree().quit()
		return
	if _scenario == "progression":
		await _run_progression()
		get_tree().quit()
		return
	if _scenario == "collectibles":
		await _run_collectibles()
		get_tree().quit()
		return
	if _scenario == "props":
		await _run_props()
		get_tree().quit()
		return
	if _scenario == "hint_boards":
		await _run_hint_boards()
		get_tree().quit()
		return
	if _scenario == "block":
		await _run_block()
		get_tree().quit()
		return
	if _scenario == "item_text_languages":
		await _run_item_text_languages()
		get_tree().quit()
		return
	if _scenario == "arm_shield":
		await _run_block("none")
		await _run_block("all")
		get_tree().quit()
		return
	if _scenario == "normals":
		await _run_normals()
		get_tree().quit()
		return
	if _scenario == "combat_light":
		await _run_combat_light()
		get_tree().quit()
		return
	if _scenario == "quality":
		await _run_quality()
		get_tree().quit()
		return
	if _scenario == "brightness":
		await _run_brightness()
		get_tree().quit()
		return
	if _scenario == "postfx":
		await _run_postfx()
		get_tree().quit()
		return
	if _scenario == "lighting":
		await _run_lighting()
		get_tree().quit()
		return
	if _scenario == "inventory":
		await _run_inventory()
		get_tree().quit()
		return
	if _scenario == "story_items":
		await _run_story_items()
		get_tree().quit()
		return
	if _scenario == "consumables":
		await _run_consumables()
		get_tree().quit()
		return
	if _scenario == "reload":
		await _run_reload()
		get_tree().quit()
		return
	if _scenario == "weapons":
		await _run_weapons()
		get_tree().quit()
		return
	if _scenario == "dynamic_hud":
		await _run_dynamic_hud()
		get_tree().quit()
		return
	if _scenario == "mouse_aim":
		await _run_mouse_aim()
		get_tree().quit()
		return
	if _scenario == "npc":
		await NpcScenario.run(self)
		get_tree().quit()
		return
	if _scenario == "home_papers":
		await HomePapersScenario.run(self)
		get_tree().quit()
		return
	if _scenario == "death_states":
		await DeathScenario.run_states(self)
		get_tree().quit()
		return
	if _scenario == "death":
		await DeathScenario.run(self)
		get_tree().quit()
		return
	if EnemyScenarios.has_scenario(_scenario):
		var failures := await EnemyScenarios.run(self, _scenario, _out_dir)
		await AudioRelease.settle(get_tree())
		get_tree().quit(1 if failures > 0 else 0)
		return
	var menu := MainMenu.new()
	add_child(menu)
	await _settle(30)
	_capture("01_main_menu")
	menu.queue_free()

	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	await _shoot_at(player, Vector2(250, 240), 25)
	_capture("02_rooftop")
	await _shoot_at(player, Vector2(1480, 320), 40)
	_capture("03_neon_market")
	await _shoot_at(player, Vector2(2780, 320), 20)
	_capture("04_freight_yard")
	await _shoot_at(player, Vector2(4180, 320), 20)
	_capture("05_facility")
	player.global_position = Vector2(5040, 300)
	await _wait(2.5)
	Input.action_press(&"shoot")
	await _settle(25)
	_capture("06_boss")
	Input.action_release(&"shoot")
	var info := DamageInfo.create(999, Combat.Team.ENEMY, &"boss_fan")
	info.ignore_invulnerability = true
	player.health.take_damage(info)
	await _wait(1.8)
	_capture("07_death_card")
	get_tree().quit()


## 劇情：開場過場、章節標題、通訊、頭目登場、結尾、章節結束。
func _run_story() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _wait(1.0)
	for i in 2:
		Story._layer.advance()
		Story._layer.advance()
	await _wait(0.8)
	_capture("story_prologue")
	Story.skip_cinematic()
	await _wait(1.2)
	_capture("story_chapter_title")
	var player := level.player
	player.health.setup(999, 0.0)
	player.global_position = Vector2(level._layout.story_triggers[7]["x"] + 30.0, 320)
	level_camera_snap()
	await _wait(1.6)
	_capture("story_radio")
	player.global_position = Vector2(level._layout.arena_x + 80.0, 300)
	await _wait(2.0)
	Story._layer.advance()
	await _wait(0.6)
	_capture("story_boss_intro")
	Story.skip_cinematic()
	await _wait(1.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy.data.is_boss:
			var lethal := DamageInfo.create(9999, Combat.Team.PLAYER, &"test")
			lethal.ignore_invulnerability = true
			lethal.bypass_guard = true
			enemy.health.take_damage(lethal)
	await _wait(4.6)
	for i in 4:
		Story._layer.advance()
		Story._layer.advance()
	await _wait(1.0)
	_capture("story_epilogue")
	Story.skip_cinematic()
	await _wait(1.5)
	_capture("story_chapter_end")


## 第二章劇情：在第一章場景上播放第二章的過場與章節卡，檢查講者、頭像與文字。
## 凜說話的對話框：無線電（芽先說、凜回答）停在凜的那一句，檢查對話頭像。
func _run_portraits() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _wait(0.5)
	Story.skip_cinematic()
	await _wait(0.5)
	Story.play(&"radio_start", false)
	await _wait(5.6)  # 芽的第一句顯示並停留完，換凜回答
	_capture("portrait_radio")


func _run_story_ch2() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _wait(0.5)
	Story.skip_cinematic()
	for id in [&"prologue"]:
		Story._seen[id] = true
	await _wait(0.5)
	Story.play(&"c2_prologue")
	await _wait(0.5)
	for i in 2:
		Story._layer.advance()
		Story._layer.advance()
	await _wait(0.8)
	_capture("story2_prologue")
	Story.skip_cinematic()
	await _wait(0.5)
	Story.play(&"c2_boss_intro")
	await _wait(0.5)
	for i in 2:
		Story._layer.advance()
		Story._layer.advance()
	await _wait(0.8)
	_capture("story2_boss_intro")
	Story.skip_cinematic()
	await _wait(0.5)
	Story.play(&"c2_radio_voice")
	await _wait(2.0)
	_capture("story2_voice")
	# 進場的地點標示（NE-421 起取代疊在畫面上的章節標題）。
	level._show_location()
	await _wait(1.6)
	_capture("story2_place")


## 第二章關卡：逐區段拍攝（升降井入口、升降井、夾層區、電力室、轉運站）與幾個關鍵場景。
func _run_chapter2() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load("res://data/levels/level_02.tres"))
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(9999, 0.0)
	for id: String in Story.scene_ids():
		if id.begins_with("c2_radio_"):
			Story._seen[StringName(id)] = true
	var layout: LevelLayout = level._layout
	var spots := [
		["ch2_s1_shaft_entrance", 12, 19], ["ch2_s1_barrel", 24, 19], ["ch2_s1_lift", 60, 19],
		["ch2_s2_gate", 87, 13], ["ch2_s2_slashers", 100, 13], ["ch2_s2_lift_tall", 127, 13],
		["ch2_s3_residential", 150, 19], ["ch2_s3_stalkers", 170, 19],
		["ch2_s4_power", 223, 19], ["ch2_s4_medics", 245, 19],
		["ch2_s5_station", 282, 19],
	]
	for spot: Array in spots:
		player.global_position = Vector2((spot[1] + 0.5) * layout.tile_size, (spot[2] + 1) * layout.tile_size - 2.0)
		player.velocity = Vector2.ZERO
		level_camera_snap()
		await _wait(1.6)
		_capture(spot[0])


## 第二章頭目「回收員」：每個招式的預兆與效果（衝刺路線、瞬移圓圈、電軌預警與通電、硬直核心）。
func _run_reclaimer() -> void:
	var data := NewEnemiesSuite.arena_data()
	var zone := LightingZone.new()
	zone.start_tile = 0
	zone.profile = load("res://data/lighting/hangar.tres")
	data.lighting_zones = [zone]
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(data)
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(9999, 0.0)
	var floor_y := 20 * 16.0
	player.global_position = Vector2(26 * 16.0, floor_y)
	level_camera_snap()
	var boss := level._create_enemy(load("res://data/enemies/reclaimer.tres") as EnemyData)
	boss.position = Vector2(42 * 16.0, floor_y)
	boss.call(&"set_arena", Rect2(8 * 16.0, 0.0, 50 * 16.0, 23 * 16.0))
	level._entities.add_child(boss)
	await _wait(2.0)
	_capture("reclaimer_idle")
	boss.fsm.transition(&"dash_windup")
	await _wait(0.5)
	_capture("reclaimer_dash_windup")
	while not boss.fsm.is_in(&"dash_recover"):
		await _wait(0.03)
	await _wait(0.15)
	_capture("reclaimer_recover")
	while not boss.fsm.is_in(&"idle"):
		await _wait(0.05)
	boss.fsm.transition(&"blink_out")
	await _wait(0.4)
	_capture("reclaimer_blink_marker")
	while not boss.fsm.is_in(&"blink_aim"):
		await _wait(0.03)
	await _wait(0.3)
	_capture("reclaimer_blink_aim")
	while not boss.fsm.is_in(&"idle"):
		await _wait(0.05)
	player.global_position = Vector2(boss._rails[4].rect.get_center().x, floor_y)
	level_camera_snap()
	boss.fsm.transition(&"rail_windup")
	while boss._rails.all(func(r: ElectricRail) -> bool: return r.state == ElectricRail.State.IDLE):
		await _wait(0.03)
	await _wait(0.4)
	_capture("reclaimer_rail_warning")
	while not boss._rails.any(func(r: ElectricRail) -> bool: return r.is_live()):
		await _wait(0.03)
	await _wait(0.2)
	_capture("reclaimer_rail_live")
	boss.health.take_damage(DamageInfo.create(boss.health.max_health / 2 + 1, Combat.Team.PLAYER, &"test"))
	await _wait(0.6)
	_capture("reclaimer_phase_two")


## 義體能力與補給點：背包義體頁、補給點貨架、電磁脈衝與超頻的畫面。
func _run_supply() -> void:
	var data := NewEnemiesSuite.arena_data()
	var zone := LightingZone.new()
	zone.start_tile = 0
	zone.profile = load("res://data/lighting/facility.tres")
	data.lighting_zones = [zone]
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(data)
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	var floor_y := 20 * 16.0
	player.global_position = Vector2(12 * 16.0, floor_y)
	level_camera_snap()
	Progression.add_credits(420)
	var station := ShopStation.new()
	station.configure(load("res://data/shops/supply.tres"), Vector2i(14, 19))
	station.position = Vector2(14 * 16.0 + 8.0, floor_y)
	level._entities.add_child(station)
	await _wait(1.0)
	_capture("supply_station")
	station._open()
	await _wait(0.9)
	_capture("supply_shop")
	station._screen.close()
	var inventory: InventoryScreen = level._inventory
	inventory.open()
	var body := inventory._pages[inventory.page_index(LoadoutPage)] as LoadoutPage
	inventory.select_tab(inventory.page_index(LoadoutPage))
	body._pick_spot(&"back")
	await _wait(0.9)
	_capture("supply_cyber_locked")
	Progression.unlock_ability(Progression.ability_catalog()[0])
	body.activate()
	await _wait(0.6)
	_capture("supply_cyber_unlocked")
	inventory.close()
	await _wait(0.3)
	# 電磁脈衝：三隻敵人在身邊。
	for x in [18.0, 21.0]:
		var enemy := level._create_enemy(load("res://data/enemies/grunt.tres") as EnemyData)
		enemy.position = Vector2(x * 16.0, floor_y)
		level._entities.add_child(enemy)
	var spec := load("res://data/projectiles/grunt_shot.tres") as ProjectileSpec
	ProjectilePool.spawn(spec, player.global_position + Vector2(70, -24), Vector2.LEFT, Combat.Team.ENEMY)
	await _wait(0.4)
	player.cyber.charge = 100.0
	player.cyber.try_activate()
	await _wait(0.18)
	_capture("supply_emp")
	await _wait(1.0)
	_capture("supply_emp_stunned")


## 成長系統：HUD 的信用點、背包改裝頁（金額不足、買得起、買完後）。
func _run_progression() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	player.global_position = Vector2(14 * 16.0, 14 * 16.0)
	level_camera_snap()
	player.loadout.equip(load("res://data/weapons/rifle.tres"))
	Progression.add_credits(85)
	await _wait(1.0)
	_capture("progress_hud")
	var inventory: InventoryScreen = level._inventory
	inventory.open()
	var tab := inventory.page_index(LoadoutPage)
	inventory.select_tab(tab)
	await _wait(0.9)
	_capture("progress_upgrades_poor")
	Progression.add_credits(400)
	inventory._pages[tab].refresh()
	await _wait(0.5)
	_capture("progress_upgrades_rich")
	inventory._pages[tab].activate()
	await _wait(0.6)
	_capture("progress_upgrades_bought")
	inventory.close()


## 背景故事收集：第一章的裂縫牆與隱藏房間、撿取提示、背包裡閱讀文件與收集進度。
func _run_collectibles() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	for id: String in Story.scene_ids():
		if id.begins_with("radio_"):
			Story._seen[StringName(id)] = true
	var floor_y := 20 * 16.0
	player.global_position = Vector2(30 * 16.0, floor_y)
	level_camera_snap()
	await _wait(1.2)
	_capture("collect_wall")
	var wall: Breakable = null
	var stack: Array[Node] = [level]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Breakable and (node as Breakable).data.look == BreakableData.Look.WALL:
			wall = node
			break
		stack.append_array(node.get_children())
	wall.hit_by_projectile(DamageInfo.create(99, Combat.Team.PLAYER, &"shot"))
	await _wait(0.8)
	_capture("collect_room_open")
	player.global_position = Vector2(35.0 * 16.0, floor_y)
	level_camera_snap()
	Input.action_press(&"move_right")
	await _wait(0.8)
	Input.action_release(&"move_right")
	_capture("collect_pickup_toast")
	StoryItems.acquire(&"doc_sky_flyer", false)
	StoryItems.acquire(&"doc_cargo_manifest", false)
	var inventory: InventoryScreen = level._inventory
	inventory.open()
	var story_tab := inventory.page_index(StoryItemsPage)
	inventory.select_tab(story_tab)
	await _wait(0.9)
	inventory._pages[story_tab]._select(inventory._pages[story_tab]._entries.size() - 1)
	await _wait(0.6)
	_capture("collect_inventory")
	inventory.close()


## 第二章新敵人：切割者的蓄力與撲擊、迷彩獵手（暗處隱形／燈下現形）、維修機的光束與護盾、精銳保全。
func _run_new_enemies() -> void:
	var data := NewEnemiesSuite.arena_data()
	var zone := LightingZone.new()
	zone.start_tile = 0
	zone.profile = load("res://data/lighting/facility.tres")
	data.lighting_zones = [zone]
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(data)
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	var floor_y := 20 * 16.0
	player.global_position = Vector2(12 * 16.0, floor_y)
	level_camera_snap()
	var slasher := _spawn_enemy(level, "res://data/enemies/slasher.tres", 22.0)
	while not slasher.fsm.is_in(&"windup"):
		await _wait(0.05)
	await _wait(0.3)
	_capture("enemies2_slasher_windup")
	while not slasher.fsm.is_in(&"leap"):
		await _wait(0.03)
	await _wait(0.12)
	_capture("enemies2_slasher_leap")
	slasher.queue_free()
	# 兩隻迷彩獵手：右邊那隻站在燈下現形，左邊那隻在暗處隱形。
	var hidden := _spawn_enemy(level, "res://data/enemies/stalker.tres", 16.5)
	var lit := _spawn_enemy(level, "res://data/enemies/stalker.tres", 24.0)
	for e in [hidden, lit]:
		e.set_physics_process(false)
	var lamp := LightKit.create_point_light(Color(1.0, 0.85, 0.6), 110.0, 1.6, false)
	lamp.global_position = lit.global_position + Vector2(0, -40)
	level.add_child(lamp)
	player.global_position = Vector2(8 * 16.0, floor_y)
	level_camera_snap()
	for step in 40:
		await _wait(0.05)
		hidden._update_visibility(0.05)
		lit._update_visibility(0.05)
		hidden.queue_redraw()
		lit.queue_redraw()
	_capture("enemies2_stalker_cloak")
	hidden.queue_free()
	lit.queue_free()
	lamp.queue_free()
	# 維修機替保全加護盾。
	var grunt := _spawn_enemy(level, "res://data/enemies/grunt.tres", 26.0)
	var elite := _spawn_enemy(level, "res://data/enemies/elite_grunt.tres", 30.0)
	var drone := _spawn_enemy(level, "res://data/enemies/repair_drone.tres", 28.0)
	drone.position.y = floor_y - 70.0
	player.global_position = Vector2(14 * 16.0, floor_y)
	level_camera_snap()
	for e in [grunt, elite]:
		e.set_physics_process(false)
	while not drone.fsm.is_in(&"channel"):
		await _wait(0.05)
		grunt.queue_redraw()
		elite.queue_redraw()
	await _wait(0.5)
	_capture("enemies2_repair_beam")
	while grunt.shield == 0 and elite.shield == 0:
		await _wait(0.05)
	for i in 6:
		await _wait(0.1)
		grunt.queue_redraw()
		elite.queue_redraw()
	_capture("enemies2_shielded")


func _spawn_enemy(level: Level, path: String, x_tile: float) -> Enemy:
	var enemy := level._create_enemy(load(path) as EnemyData)
	enemy.position = Vector2(x_tile * 16.0, 20 * 16.0)
	level._entities.add_child(enemy)
	return enemy


## 可破壞物與環境機關：用測試地圖（tests/fixtures/props_map.json）拍破壞、爆炸、閘門、升降梯與斷電。
func _run_props() -> void:
	var data := PropsSuite.level_data()
	var zone := LightingZone.new()
	zone.start_tile = 0
	zone.profile = load("res://data/lighting/facility.tres")
	data.lighting_zones = [zone]
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(data)
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	var feet := 19 * 16.0
	player.global_position = Vector2(12 * 16.0, feet)
	level_camera_snap()
	await _wait(1.5)
	_capture("props_overview")
	# 玻璃牆：連打幾槍。
	var wall := _prop_at(level, Breakable, 30)
	var barrel := _prop_at(level, Breakable, 20)
	var info := DamageInfo.create(2, Combat.Team.PLAYER, &"shot")
	wall.hit_by_projectile(info)
	await _wait(0.4)
	_capture("props_glass_cracked")
	wall.hit_by_projectile(DamageInfo.create(9, Combat.Team.PLAYER, &"shot"))
	await _wait(0.25)
	_capture("props_glass_broken")
	# 油桶：爆炸瞬間。
	player.global_position = Vector2(14 * 16.0, feet)
	level_camera_snap()
	barrel.hit_by_projectile(DamageInfo.create(9, Combat.Team.PLAYER, &"shot"))
	await _wait(0.34)
	_capture("props_barrel_blast")
	await _wait(1.0)
	# 開關與閘門。
	var channel_switch := _prop_at(level, ChannelSwitch, 36)
	player.global_position = Vector2(36 * 16.0, feet)
	level_camera_snap()
	await _wait(1.0)
	_capture("props_gate_closed")
	channel_switch.toggle()
	await _wait(1.2)
	_capture("props_gate_open")
	# 升降梯：站上去。
	var lift := _prop_at(level, Lift, 50)
	player.global_position = lift.global_position + Vector2(0, -2)
	level_camera_snap()
	await _wait(2.6)
	_capture("props_lift")
	# 電力開關：斷電。
	var power_switch := _prop_at(level, PowerSwitch, 56)
	player.global_position = Vector2(55 * 16.0, feet)
	level_camera_snap()
	await _wait(1.0)
	_capture("props_power_on")
	power_switch.toggle()
	await _wait(2.5)
	_capture("props_power_cut")


func _prop_at(level: Level, type: Script, column: int) -> Node:
	var stack: Array[Node] = [level]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node.get_script() == type and node.get("cell") != null and (node.get("cell") as Vector2i).x == column:
			return node
		stack.append_array(node.get_children())
	return null


## 格擋：舉盾、完美格擋反彈、護盾能量條。
## arm_parts：""＝原本的格擋截圖；"none"／"all"＝臂盾零件對照（NE-269），多拍一張舉盾中，檔名加上後綴，跑完移除關卡。
func _run_block(arm_parts := "") -> void:
	GameState.start_new_run(GameState.difficulties[1])
	if arm_parts == "all":
		Progression.add_credits(5000)
		for part in Progression.arm_shield_catalog():
			Progression.buy_arm_shield_part(part)
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	player.global_position = Vector2(340, 320)
	# 清掉場上敵人，只留一個標靶，讓畫面只呈現格擋本身。
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	var dummy_data := load("res://data/enemies/grunt.tres") as EnemyData
	var dummy := dummy_data.behavior.new() as Enemy
	dummy.configure(dummy_data)
	dummy.position = player.global_position + Vector2(150, 0)
	player.get_parent().add_child(dummy)
	dummy.set_physics_process(false)
	level_camera_snap()
	await _settle(10)
	var screen := get_viewport().get_canvas_transform() * (player.global_position + Vector2(90, -16))
	Input.warp_mouse(screen * (Vector2(get_window().size) / get_viewport().get_visible_rect().size))
	await _settle(4)
	var spec := load("res://data/projectiles/grunt_shot.tres") as ProjectileSpec
	# 先擋一發消耗能量，再在完美格擋時間窗內反彈一發。
	Input.action_press(&"block")
	await _wait(0.3)
	ProjectilePool.spawn(spec, player.aim_origin() + Vector2(16, 0), Vector2.LEFT, Combat.Team.ENEMY)
	await _wait(0.2)
	Input.action_release(&"block")
	await _settle(2)
	var suffix := "" if arm_parts.is_empty() else "_" + arm_parts
	if not arm_parts.is_empty():
		Input.action_press(&"block")
		await _wait(0.35)
		_capture("block_hold" + suffix)
		Input.action_release(&"block")
		await _settle(2)
	Input.action_press(&"block")
	ProjectilePool.spawn(spec, player.aim_origin() + Vector2(14, -1), Vector2.LEFT, Combat.Team.ENEMY)
	await _settle(3)
	_capture("block_parry" + suffix)
	await _wait(0.12)
	_capture("block_reflect" + suffix)
	Input.action_release(&"block")
	if not arm_parts.is_empty():
		level.queue_free()
		await _settle(3)


## 法線貼圖：凜旁邊放一盞暖色燈，對照高品質（法線貼圖＋輪廓光）與低品質（平面貼圖）。
func _run_normals() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	for id: String in Story.scene_ids():
		if id.begins_with("radio_"):
			Story._seen[StringName(id)] = true
	var layout: LevelLayout = level._layout
	player.global_position = Vector2(20 * layout.tile_size + 8.0, layout.surface_heights[20] - 2.0)
	level_camera_snap()
	_set_scripted_aim(player, true)
	var torch := LightKit.create_point_light(Color(1.0, 0.62, 0.3), 170.0, 1.8, false, false)
	torch.global_position = player.global_position + Vector2(-70, -40)
	level.add_child(torch)
	await _wait(4.6)
	_capture("normals_high")
	Settings.set_light_quality(LightQuality.Tier.LOW)
	await _wait(0.5)
	_capture("normals_low")
	Settings.set_light_quality(LightQuality.DEFAULT_TIER)
	_set_scripted_aim(player, false)


## 戰鬥光影：爆炸閃光、閃電、低血量暗角、敵人攻擊預兆的紅光。
func _run_combat_light() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	for id: String in Story.scene_ids():
		if id.begins_with("radio_"):
			Story._seen[StringName(id)] = true
	var layout: LevelLayout = level._layout
	player.global_position = Vector2(30 * layout.tile_size + 8.0, layout.surface_heights[30] - 2.0)
	level_camera_snap()
	_set_scripted_aim(player, true)
	await _wait(4.6)
	_capture("combat_calm")
	Fx.explosion(player.global_position + Vector2(130, -10), 44.0, 0, Combat.Team.ENEMY, &"test")
	await _wait(0.06)
	_capture("combat_explosion")
	await _wait(0.8)
	level._lighting._lightning_gap = 0.0
	level._lighting.strike()
	await _wait(0.05)
	_capture("combat_lightning")
	await _wait(1.5)
	var dummy_data := load("res://data/enemies/grunt.tres") as EnemyData
	var dummy := dummy_data.behavior.new() as Enemy
	dummy.configure(dummy_data)
	dummy.position = player.global_position + Vector2(140, 0)
	player.get_parent().add_child(dummy)
	await _settle(4)
	dummy._start_telegraph(2.0)
	await _wait(0.35)
	_capture("combat_telegraph")
	dummy.queue_free()
	EventBus.player_health_changed.emit(1, 6)
	await _wait(1.4)
	_capture("combat_low_health")
	EventBus.player_health_changed.emit(6, 6)
	_set_scripted_aim(player, false)


## 光影品質：霓虹市集在高／低品質的對照、停電時場景燈熄滅，以及設定畫面的光影品質選項。
func _run_quality() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	for id: String in Story.scene_ids():
		if id.begins_with("radio_"):
			Story._seen[StringName(id)] = true
	var layout: LevelLayout = level._layout
	player.global_position = Vector2(115 * layout.tile_size + 8.0, layout.surface_heights[115] - 2.0)
	level_camera_snap()
	_set_scripted_aim(player, true)
	await _wait(4.6)
	_capture("quality_high")
	Settings.set_light_quality(LightQuality.Tier.LOW)
	await _wait(0.5)
	_capture("quality_low")
	Settings.set_light_quality(LightQuality.DEFAULT_TIER)
	await _wait(0.3)
	# 停電：供電下降，各盞燈依序熄滅。
	EventBus.lighting_override_requested.emit(&"blackout", load("res://data/lighting/blackout.tres"), 2.0)
	await _wait(0.9)
	_capture("quality_power_down")
	await _wait(1.6)
	_capture("quality_blackout")
	EventBus.lighting_override_cleared.emit(&"blackout", 0.5)
	_set_scripted_aim(player, false)
	var settings := SettingsScreen.new()
	var layer := CanvasLayer.new()
	layer.layer = 70
	add_child(layer)
	layer.add_child(settings)
	settings._tabs.current_tab = 2
	await _settle(10)
	_capture("quality_settings")


## 亮度設定：停電走廊在亮度 0%、50%（設計值）、100% 的對照，以及設定畫面的亮度滑桿。
func _run_brightness() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	for id: String in Story.scene_ids():
		if id.begins_with("radio_"):
			Story._seen[StringName(id)] = true
	var layout: LevelLayout = level._layout
	player.global_position = Vector2(275 * layout.tile_size + 8.0, layout.checkpoints[3].y - 2.0)
	level_camera_snap()
	_set_scripted_aim(player, true)
	await _wait(4.6)
	for value in [0.0, 0.5, 1.0]:
		Settings.set_brightness(value)
		await _wait(0.4)
		_capture("brightness_%d" % int(value * 100.0))
	Settings.set_brightness(Settings.BRIGHTNESS_DEFAULT)
	_set_scripted_aim(player, false)
	var settings := SettingsScreen.new()
	var layer := CanvasLayer.new()
	layer.layer = 70
	add_child(layer)
	layer.add_child(settings)
	settings._tabs.current_tab = 2
	await _settle(10)
	_capture("brightness_settings")


## 後製：同一個畫面開啟與關閉後製的對照，以及暫停選單（介面不受後製影響）。
func _run_postfx() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	for id: String in Story.scene_ids():
		if id.begins_with("radio_"):
			Story._seen[StringName(id)] = true
	var layout: LevelLayout = level._layout
	player.global_position = Vector2(115 * layout.tile_size + 8.0, layout.surface_heights[115] - 2.0)
	level_camera_snap()
	_set_scripted_aim(player, true)
	await _wait(4.6)
	_capture("postfx_on")
	level._post.visible = false
	await _settle(4)
	_capture("postfx_off")
	level._post.visible = true
	level._pause_menu.open()
	await _wait(0.4)
	_capture("postfx_menu")
	level._pause_menu.close()
	_set_scripted_aim(player, false)


## 光影：第一章五個區段各一張（環境光、光池、霧、背景），以及停電覆蓋。
func _run_lighting() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	# 直接傳送會連續觸發沿路的通訊，先標記為看過。
	for id: String in Story.scene_ids():
		if id.begins_with("radio_"):
			Story._seen[StringName(id)] = true
	# 每個區段取中段的一欄，站在該欄的地面上。
	var layout: LevelLayout = level._layout
	var spots := {}
	for entry in [["rooftop", 30], ["market", 115], ["freight", 200], ["facility", 252], ["corridor", 275], ["hangar", 330]]:
		var tile: int = entry[1]
		spots[entry[0]] = Vector2(tile * layout.tile_size + 8.0, layout.surface_heights[tile] - 2.0)
	# 設施入口是室內，最上面的「地面」是天花板，改用檢查點的高度。
	for name in ["facility", "corridor", "hangar"]:
		spots[name].y = layout.checkpoints[3].y - 2.0
	_set_scripted_aim(player, true)
	for zone in spots:
		player.global_position = spots[zone]
		level_camera_snap()
		await _wait(4.6 if zone == "rooftop" else 1.4)
		_capture("lighting_" + zone)
		if zone == "market":
			# 停電事件：暫時覆蓋成幾乎全黑，再淡回區段光影。
			EventBus.lighting_override_requested.emit(&"blackout", load("res://data/lighting/blackout.tres"), 0.3)
			await _wait(1.0)
			_capture("lighting_blackout")
			EventBus.lighting_override_cleared.emit(&"blackout", 0.3)
			await _wait(0.6)
	_set_scripted_aim(player, false)


## 背包：武器與彈藥、消耗品（使用醫療針）、劇情道具（NEW）、角色狀態，以及開啟動畫的中途畫面。
func _run_inventory() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	player.global_position = Vector2(330, 320)
	level_camera_snap()
	for path in ["res://data/weapons/smg.tres", "res://data/weapons/spread.tres", "res://data/weapons/laser.tres"]:
		player.loadout.equip(load(path))
	player.loadout.select(1)
	for i in 14:
		player.loadout.consume_ammo()
	player.loadout.select(0)
	player.consumables.add(ConsumableBag.find(&"med_injector"))
	player.consumables.add(ConsumableBag.find(&"med_injector"))
	var info := DamageInfo.create(3, Combat.Team.ENEMY, &"test")
	info.ignore_invulnerability = true
	player.health.take_damage(info)
	GameState.kills = 17
	GameState.finishers = 3
	GameState.run_time = 312.4
	await _wait(0.5)
	var inventory: InventoryScreen = level._inventory
	inventory.open()
	await _wait(0.07)
	_capture("inventory_opening")
	await _wait(0.8)
	_capture("inventory_weapons")
	var consumables_tab := inventory.page_index(ConsumablesPage)
	inventory.select_tab(consumables_tab)
	await _wait(0.6)
	_capture("inventory_consumables")
	inventory._pages[consumables_tab].activate()
	await _wait(0.2)
	_capture("inventory_use")
	inventory.select_tab(inventory.page_index(StoryItemsPage))
	await _wait(0.6)
	_capture("inventory_story")
	inventory.select_tab(inventory.page_index(StatusPage))
	await _wait(0.9)
	_capture("inventory_status")
	var portrait: HdPortrait = (inventory._pages[inventory.page_index(StatusPage)] as StatusPage)._portrait
	print("PORTRAIT logical=%s target=%s stretch=%s image=%s" % [portrait.size, portrait._viewport.size, get_viewport().get_stretch_transform().get_scale(), get_viewport().get_texture().get_image().get_size()])
	inventory.close()


## 教學看板（NE-556）：第一章每塊看板各拍一張，玩家站在看板旁、文字展開後。
func _run_hint_boards() -> void:
	Story.auto_skip = true  # 進區域時的無線電先略過，看板是最低優先、有人講話時不展開
	GameState.start_new_run(GameState.difficulties[1])
	for path in ["res://data/levels/ch1_booth_alley.tres", "res://data/levels/ch1_street.tres"]:
		var level := Level.new()
		level.configure(load(path))
		add_child(level)
		await _settle(20)
		for node in get_tree().get_nodes_in_group(&"enemies"):
			node.queue_free()
		var signs := level.find_children("*", "HintSign", true, false)
		for i in signs.size():
			Story._layer.cancel_radio()
			level.player.global_position = (signs[i] as Node2D).global_position + Vector2(-28.0, 0.0)
			level_camera_snap()
			await _wait(0.3)
			Story._layer.cancel_radio()
			await _wait(1.6)
			_capture("hint_board_%s_%d" % [path.get_file().get_basename(), i])
		level.queue_free()
		await _settle(4)


## 劇情道具：開場過場結束後取得委託單的提示、擊敗頭目取得資料碎片的提示、四個道具圖示。
func _run_story_items() -> void:
	Story.auto_skip = false
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _wait(1.0)
	Story.skip_cinematic()
	await _wait(0.9)
	_capture("story_items_order")
	var player := level.player
	player.health.setup(999, 0.0)
	# 直接傳送到戰場會連續觸發沿路的通訊，先標記為看過，避免通訊框蓋住提示。
	for id: String in Story.scene_ids():
		if id.begins_with("radio_"):
			Story._seen[StringName(id)] = true
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	player.global_position = Vector2(level._layout.arena_x + 80.0, 300)
	await _wait(2.0)
	Story.skip_cinematic()
	await _wait(1.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy.data.is_boss:
			var lethal := DamageInfo.create(9999, Combat.Team.PLAYER, &"test")
			lethal.ignore_invulnerability = true
			lethal.bypass_guard = true
			enemy.health.take_damage(lethal)
	# 等頭目倒下、取得資料碎片後，拍下提示。
	for i in 120:
		if StoryItems.owns(&"nest07_shard"):
			break
		await _wait(0.1)
	await _wait(0.4)
	_capture("story_items_shard")
	level.queue_free()
	await _settle(2)
	await _capture_item_sheet()


## 四個劇情道具圖示放大 4 倍排開（最近鄰），確認放大後依然銳利。
func _capture_item_sheet() -> void:
	var layer := CanvasLayer.new()
	var root := UiKit.full_rect_root(layer)
	add_child(layer)
	var backdrop := ColorRect.new()
	backdrop.color = Palette.BG_FAR
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)
	var row := HBoxContainer.new()
	row.position = Vector2(40, 90)
	row.add_theme_constant_override(&"separation", 24)
	root.add_child(row)
	for item in StoryItems.catalog():
		var column := VBoxContainer.new()
		column.custom_minimum_size = Vector2(112, 0)
		row.add_child(column)
		var icon := TextureRect.new()
		icon.texture = ItemIcons.item(item.icon)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.custom_minimum_size = Vector2(ItemIcons.ICON_SIZE * 4)
		column.add_child(icon)
		column.add_child(UiKit.label(item.display_name, 11, item.color, HORIZONTAL_ALIGNMENT_CENTER))
	await _settle(4)
	_capture("story_items_icons")
	layer.queue_free()


## ST-8：逐項檢查實際詳情底板；不新增道具、旗標或地圖配置。
func _run_item_icons() -> void:
	var keys := ["med_injector", "shield_cell", "ch1_data_disk", "ch1_grey_cloth", "doc_flyer", "doc_notice", "doc_log", "doc_news", "doc_stub", "credits_small", "credits_large", "boat_coin", "pistol", "mono_dagger"]
	var labels := ["醫療針", "護盾電池", "資料盤", "灰布角", "回音派傳單", "收帳通知單", "水閘維修日誌", "港區日報", "當票存根", "信用點・小疊", "信用點・大疊", "船錢硬幣", "手槍", "單分子匕首"]
	for page in ceili(keys.size() / 6.0):
		var layer := CanvasLayer.new()
		add_child(layer)
		var root := UiKit.full_rect_root(layer)
		var background := ColorRect.new()
		background.color = Palette.BG_FAR
		background.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.add_child(background)
		root.add_child(UiKit.label("第一章道具・高清詳情 %d" % (page + 1), 16))
		for cell in 6:
			var index := page * 6 + cell
			if index >= keys.size(): break
			var plate := TextureRect.new()
			root.add_child(plate)
			plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			plate.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			plate.position = Vector2(96 + (cell % 3) * 166, 40 + (cell / 3) * 152)
			plate.size = Vector2(96, 96)
			plate.texture = ItemIcons.item_hd(keys[index])
			var label := UiKit.label(labels[index], 11)
			label.position = plate.position + Vector2(0, 108)
			root.add_child(label)
		await _settle(4)
		_capture("item_icons_%d" % (page + 1))
		layer.queue_free()
		await _settle(2)


## 劇情文件的三語（ST-21）：背包劇情道具頁選同一份文件，中文、日文、英文各拍一張。
func _run_item_text_languages() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load("res://data/levels/ch1_pawnshop.tres"))
	add_child(level)
	await _settle(30)
	for id: StringName in [&"ch3_tour_card", &"ch1_market_summary"]:
		StoryItems.acquire(id, false)
	var original := Story.language
	var inventory: InventoryScreen = level._inventory
	for language in ["zh", "ja", "en"]:
		Story.language = language
		inventory.open()
		await _wait(0.4)
		var index := inventory.page_index(StoryItemsPage)
		inventory.select_tab(index)
		var page := inventory._pages[index] as CardListPage
		page.refresh()
		for selection in page._entries.size():
			if page._entries[selection].id == &"ch1_market_summary":
				page._select(selection)
		await _wait(0.4)
		_capture("item_text_%s" % language)
		inventory.close()
		await _wait(0.3)
	Story.language = original


func _run_item_inventory() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load("res://data/levels/ch1_pawnshop.tres"))
	add_child(level)
	await _settle(30)
	level.player.loadout.equip(load("res://data/weapons/melee/melee_dagger.tres"))
	for key in [&"med_injector", &"shield_cell"]:
		level.player.consumables.add(ConsumableBag.find(key))
	for item in StoryItems.catalog():
		if item.chapter == &"ch1_kasa" or item.icon in ["ch1_data_disk", "ch1_grey_cloth"]:
			StoryItems.acquire(item.id, false)
	Progression.add_credits(123)
	var inventory: InventoryScreen = level._inventory
	inventory.open()
	await _wait(0.5)
	for page_type in [ConsumablesPage, StoryItemsPage]:
		var index := inventory.page_index(page_type)
		inventory.select_tab(index)
		var page := inventory._pages[index] as CardListPage
		for selection in page._entries.size():
			var entry: InventoryEntry = page._entries[selection]
			if entry.detail_key.is_empty(): continue
			page._select(selection)
			await _wait(0.4)
			_capture("item_inventory_%d_%d" % [index, selection])
	inventory.close()


## 消耗品：屋頂上的醫療針與拾取提示、撿起後的 HUD 數量、受傷後快速使用。
func _run_consumables() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	_set_scripted_aim(player, true)
	player.global_position = Vector2(760, 240)
	level_camera_snap()
	await _wait(4.5)
	_capture("consumables_pickup")
	player.global_position = Vector2(808, 240)
	await _wait(0.6)
	player.consumables.add(ConsumableBag.find(&"shield_cell"))
	var info := DamageInfo.create(3, Combat.Team.ENEMY, &"test")
	info.ignore_invulnerability = true
	player.health.take_damage(info)
	await _wait(0.8)
	player.use_consumable(&"med_injector")
	await _wait(0.12)
	_capture("consumables_use")
	_set_scripted_aim(player, false)


## 換彈：手槍彈匣偏低的換彈提示、打空後自動換彈（槍口壓低、彈藥環顯示進度）。
func _run_reload() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	player.global_position = Vector2(330, 320)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	level_camera_snap()
	_set_scripted_aim(player, true)
	await _wait(4.5)
	for i in 10:
		player.loadout.consume_ammo()
	await _wait(0.3)
	_capture("reload_low")
	player.loadout.consume_ammo()
	player.loadout.consume_ammo()
	await _wait(0.45)
	_capture("reload_progress")
	_set_scripted_aim(player, false)


## 武器陣容：每把玩家武器各開火一段時間，拼成一張 4×2 的總覽圖。
func _run_weapons() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	player.global_position = Vector2(330, 320)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	level_camera_snap()
	_set_scripted_aim(player, true)
	# 等章節標題淡出。
	await _wait(4.5)
	var ids := ["pistol", "smg", "rifle", "spread", "launcher", "laser", "railgun"]
	var sheet := Image.create(1280, 360, false, Image.FORMAT_RGBA8)
	sheet.fill(Color.BLACK)
	for i in ids.size():
		player.loadout.equip(load("res://data/weapons/%s.tres" % ids[i]))
		await _settle(4)
		Input.action_press(&"shoot")
		await _wait(0.35)
		var shot := get_viewport().get_texture().get_image()
		Input.action_release(&"shoot")
		shot.convert(Image.FORMAT_RGBA8)
		# 以角色為中心裁一塊，縮成 1/4 格。
		var center := get_viewport().get_canvas_transform() * (player.global_position + Vector2(70, -26))
		var scale := float(shot.get_width()) / get_viewport().get_visible_rect().size.x
		var crop := Rect2i(Vector2i((center * scale) - Vector2(240, 135)), Vector2i(480, 270)).intersection(Rect2i(Vector2i.ZERO, shot.get_size()))
		var tile := shot.get_region(crop)
		tile.resize(320, 180)
		sheet.blit_rect(tile, Rect2i(Vector2i.ZERO, tile.get_size()), Vector2i((i % 4) * 320, (i / 4) * 180))
		await _wait(0.4)
	_set_scripted_aim(player, false)
	var path := _out_dir.path_join("weapons_roster.png")
	print("saved %s (%s)" % [path, error_string(sheet.save_png(path))])


## 動態 HUD：受傷彈出（殘影碎裂）、低血量常駐、破防、彈藥環低彈藥。
func _run_dynamic_hud() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	player.global_position = Vector2(330, 320)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	level_camera_snap()
	# 用右搖桿瞄準，不受系統滑鼠位置影響。
	_set_scripted_aim(player, true)
	await _wait(3.5)
	_capture("dynamic_hud_idle")
	var info := DamageInfo.create(2, Combat.Team.ENEMY, &"test")
	info.ignore_invulnerability = true
	player.health.take_damage(info)
	await _wait(0.12)
	_capture("dynamic_hud_hit")
	await _wait(0.6)
	player.health.take_damage(info)
	player.loadout.equip(load("res://data/weapons/spread.tres"))
	Input.action_press(&"shoot")
	await _wait(1.6)
	Input.action_release(&"shoot")
	await _wait(0.6)
	_capture("dynamic_hud_low")
	Input.action_press(&"block")
	var spec := load("res://data/projectiles/grunt_shot.tres") as ProjectileSpec
	await _wait(0.3)
	player.guard = 1.0
	ProjectilePool.spawn(spec, player.aim_origin() + Vector2(16, 0), Vector2.LEFT, Combat.Team.ENEMY)
	await _wait(0.25)
	_capture("dynamic_hud_break")
	Input.action_release(&"block")
	_set_scripted_aim(player, false)


## 滑鼠瞄準：準星、擴散、命中標記、武器欄。
func _run_mouse_aim() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	player.health.setup(999, 0.0)
	for path in ["res://data/weapons/spread.tres", "res://data/weapons/laser.tres"]:
		player.loadout.equip(load(path))
	player.loadout.select(0)
	player.global_position = Vector2(330, 320)
	level_camera_snap()
	await _settle(10)
	# 準星放在角色右上方（敵人方向），按住射擊。
	var screen := get_viewport().get_canvas_transform() * (player.global_position + Vector2(110, -40))
	Input.warp_mouse(screen * (Vector2(get_window().size) / get_viewport().get_visible_rect().size))
	await _settle(4)
	Input.action_press(&"shoot")
	await _settle(14)
	_capture("mouse_aim_firing")
	Input.action_release(&"shoot")
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	var settings := SettingsScreen.new()
	layer.add_child(settings)
	settings._tabs.current_tab = 1
	await _settle(10)
	_capture("mouse_bindings")


func _run_settings() -> void:
	var settings := SettingsScreen.new()
	add_child(settings)
	await _settle(20)
	_capture("settings_audio")
	settings._tabs.current_tab = 1
	await _settle(10)
	settings._begin_capture(&"jump", 1)
	await _settle(10)
	_capture("settings_bindings")
	settings._cancel_capture()
	settings._tabs.current_tab = 2
	await _settle(10)
	_capture("settings_display")
	settings.queue_free()


## 音效實驗室的背景音樂分頁：選一個 cue，列出它那首曲子的備選曲目；lab_sting 是通關短曲，選一首長曲並設起點。
func _run_lab_music(cue := "calm_rooftop", shot := "lab_music") -> void:
	# 實驗室單獨開啟時用視窗的實際解析度（遊戲本身是 640×360 放大），拍攝也照這樣。
	var scale_mode_before := get_window().content_scale_mode
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var lab := SoundLab.new()
	lab.stage_enabled = false
	add_child(lab)
	await _settle(20)
	lab.tabs.current_tab = lab.tabs.get_tab_idx_from_control(lab.music_tab)
	lab.music_tab.select_cue(cue)
	if shot == "lab_sting":
		var list: ItemList = lab.music_tab._candidate_list
		for i in list.item_count:
			if float(lab.catalog.asset(str(list.get_item_metadata(i))).get("dur", 0.0)) > 60.0:
				list.select(i)
				break
		lab.music_tab._start_spin.value = 16.0
	await _settle(10)
	lab.music_tab.scroll_vertical = int(lab.music_tab._candidate_list.position.y) - 120
	await _settle(10)
	_capture(shot)
	lab.queue_free()
	get_window().content_scale_mode = scale_mode_before


## 音效實驗室的位置與備選分頁：突擊步槍位置，並排顯示「遊戲現在用」與「預計換成」。
func _run_lab_compare() -> void:
	var scale_mode_before := get_window().content_scale_mode
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var lab := SoundLab.new()
	lab.stage_enabled = false
	add_child(lab)
	await _settle(20)
	lab.slots_tab.select_slot("P-WPN-002")
	await _settle(10)
	_capture("lab_compare")
	lab.queue_free()
	get_window().content_scale_mode = scale_mode_before


## 音效實驗室的位置與備選分頁：玩家受傷位置，備選裡的女性人聲。
func _run_lab_voice() -> void:
	var scale_mode_before := get_window().content_scale_mode
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var lab := SoundLab.new()
	lab.stage_enabled = false
	add_child(lab)
	await _settle(20)
	lab.slots_tab.select_slot("P-CHR-001")
	await _settle(10)
	var list: ItemList = lab.slots_tab._candidate_list
	for i in list.item_count:
		if str(lab.catalog.asset(str(list.get_item_metadata(i))).get("pack", "")).contains("voice-female-pain"):
			list.select(i)
			list.ensure_current_is_visible()
			break
	await _settle(10)
	_capture("lab_voice")
	lab.queue_free()
	get_window().content_scale_mode = scale_mode_before


## 音效實驗室的位置與備選分頁：打中弱點位置，備選裡新增的爆頭 Freesound 音效。
func _run_lab_sources() -> void:
	var scale_mode_before := get_window().content_scale_mode
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var lab := SoundLab.new()
	lab.stage_enabled = false
	add_child(lab)
	await _settle(20)
	lab.slots_tab.select_slot("P-ENV-018")
	await _settle(10)
	var list: ItemList = lab.slots_tab._candidate_list
	for i in list.item_count:
		if str(lab.catalog.asset(str(list.get_item_metadata(i))).get("pack", "")).contains("fs_cc0-phone-ring"):
			list.select(i)
			list.item_selected.emit(i)
			break
	await _settle(10)
	_capture("lab_sources")
	lab.queue_free()
	get_window().content_scale_mode = scale_mode_before


## 音效實驗室的「套用到遊戲」面板：用真實的套用工具列出會改的位置（--dry-run，不會改任何檔案）。
func _run_lab_apply() -> void:
	var scale_mode_before := get_window().content_scale_mode
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var lab := SoundLab.new()
	lab.stage_enabled = false
	add_child(lab)
	await _settle(20)
	await lab.open_apply_panel()
	await _settle(20)
	_capture("lab_apply")
	lab.apply_panel.close()
	lab.queue_free()
	get_window().content_scale_mode = scale_mode_before


## 音效實驗室的即時試玩分頁：武器射擊與射速倍率；lab_footsteps 是地面種類（木頭）的腳步。
func _run_lab_live(shot := "lab_live") -> void:
	var scale_mode_before := get_window().content_scale_mode
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var lab := SoundLab.new()
	lab.stage_enabled = false
	add_child(lab)
	await _settle(20)
	lab.tabs.current_tab = lab.tabs.get_tab_idx_from_control(lab.live_tab)
	if shot == "lab_footsteps":  # 地面種類選到木頭，並播一次腳步讓診斷列出實際播的聲音
		var surfaces := Footsteps.surfaces()
		lab.live_tab._surface.select(surfaces.find(&"wood"))
		lab.live_tab.play_footsteps("wood", 6)
	else:
		lab.live_tab._fire_rate.select(3)
	await _settle(10)
	_capture(shot)
	lab.queue_free()
	get_window().content_scale_mode = scale_mode_before


## 音效實驗室的擷取片段介面：用真實的擷取工具打開一個含兩聲槍響的素材（需要 Python 與 ffmpeg 與原始檔）。
func _run_lab_clip() -> void:
	var scale_mode_before := get_window().content_scale_mode
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var lab := SoundLab.new()
	lab.stage_enabled = false
	add_child(lab)
	await _settle(20)
	await lab.open_clip_editor("GUN-0031")
	await _settle(20)
	lab.clip_editor.select_segment(1)
	lab.clip_editor.request_export()
	await _settle(10)
	_capture("lab_clip")
	lab.clip_editor.close()
	lab.queue_free()
	get_window().content_scale_mode = scale_mode_before


## 音效實驗室的位置與備選分頁：選手槍射擊位置，看新增的槍聲備選。
func _run_lab_guns() -> void:
	var scale_mode_before := get_window().content_scale_mode
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var lab := SoundLab.new()
	lab.stage_enabled = false
	add_child(lab)
	await _settle(20)
	lab.slots_tab.select_slot("P-WPN-001")
	await _settle(10)
	var list: ItemList = lab.slots_tab._candidate_list
	for i in list.item_count:  # 捲到新增的 Freesound 槍聲，才看得到它們
		if str(lab.catalog.asset(str(list.get_item_metadata(i))).get("pack", "")).begins_with("fs_"):
			list.select(i)
			list.ensure_current_is_visible()
			break
	await _settle(10)
	_capture("lab_guns")
	lab.queue_free()
	get_window().content_scale_mode = scale_mode_before


## 選單疊放（NE-173）：關卡中章節標題卡 → 暫停選單 → 設定，與主選單的難度頁、設定。
func _run_menus() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(30)
	level._pause_menu.open()
	await _wait(0.6)
	_capture("menus_pause_over_card")
	level._pause_menu._open_settings()
	await _wait(0.6)
	_capture("menus_pause_settings")
	level._pause_menu.close()
	level.queue_free()
	await _settle(4)
	var menu := MainMenu.new()
	add_child(menu)
	await _settle(30)
	menu._open_difficulty()
	await _wait(0.8)
	_capture("menus_difficulty")
	menu._on_back()
	menu._open_settings()
	await _wait(0.4)
	_capture("menus_main_settings")
	menu.queue_free()


## 戰鬥介面：武器欄（彈種圖示）、彈匣、生命、信用點等，各種狀態。
func _run_hud() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	for id: String in Story.scene_ids():
		Story._seen[StringName(id)] = true
	for weapon_id in ["rifle", "spread", "railgun"]:
		player.loadout.equip(load("res://data/weapons/%s.tres" % weapon_id))
	player.global_position = Vector2(330, 320)
	level_camera_snap()
	_set_scripted_aim(player, true)
	await _wait(1.0)
	_capture("hud_idle")
	player.loadout.select(0)
	Input.action_press(&"shoot")
	await _wait(0.55)
	_capture("hud_firing")
	await _wait(0.5)
	Input.action_release(&"shoot")
	await _wait(0.4)
	_capture("hud_after")
	Input.action_press(&"reload")
	await _wait(0.35)
	Input.action_release(&"reload")
	_capture("hud_reload")
	await _wait(1.6)
	player.loadout.select(1)
	await _wait(0.4)
	_capture("hud_shotgun")
	player.loadout.select(0)
	await _wait(0.5)
	while player.loadout.mag_in(0) > 2:
		player.loadout.consume_ammo()
	await _wait(0.4)
	_capture("hud_low")
	while player.loadout.mag_in(0) > 0:
		player.loadout.consume_ammo()
	await _wait(0.4)
	_capture("hud_empty")
	_set_scripted_aim(player, false)
	level.queue_free()
	await _settle(4)
	await _run_hud_full()


## 戰鬥介面全部元素：頭目血條、信用點、義體電量、橫幅、通訊面板、生命與護盾。
func _run_hud_full() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	var player := level.player
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	for id: String in Story.scene_ids():
		Story._seen[StringName(id)] = true
	player.loadout.equip(load("res://data/weapons/rifle.tres"))
	player.global_position = Vector2(330, 320)
	level_camera_snap()
	Progression.credits = 1280
	Progression.credits_changed.emit(1280, 0)
	EventBus.player_cyber_changed.emit(100.0, true, "EMP", 1.0)
	_set_scripted_aim(player, true)
	EventBus.boss_started.emit("監管者", 100)
	await _wait(0.25)
	_capture("hud_boss_open")
	await _wait(0.5)
	var info := DamageInfo.create(2, Combat.Team.ENEMY, &"test")
	info.ignore_invulnerability = true
	player.health.take_damage(info)
	EventBus.boss_health_changed.emit(62, 100)
	Progression.add_credits(120)
	level.hud.show_toast("取得 醫療針")
	Story._scenes["shot_radio"] = {"mode": "radio", "lines": [{"speaker": "mei", "text": "巷口兩個。你被打到我下個月的薪水就沒了。"}]}
	Story.play(&"shot_radio", false)
	await _wait(0.9)
	_capture("hud_full_a")
	EventBus.boss_health_changed.emit(48, 100)
	await _wait(0.12)
	_capture("hud_boss_phase")
	await _wait(1.0)
	_set_scripted_aim(player, false)
	level.queue_free()
	await _settle(4)


## 關卡各區段實景：--scenario=spots:level_01:before，每個區段停在檢查點／代表位置截圖（隱藏 HUD、清掉敵人）。
func _run_spots() -> void:
	var parts := _scenario.split(":")
	var level_id := parts[1] if parts.size() > 1 else "level_01"
	var tag := parts[2] if parts.size() > 2 else "now"
	# 第四段寫 enemies：敵人照常行動，每個取樣點連拍幾張（拍敵人出手前的預兆用）；主角不會死。
	var keep_enemies := parts.size() > 3 and parts[3] == "enemies"
	var spots: Array = SPOTS.get(level_id, [])
	GameState.start_new_run(GameState.difficulties[1])
	for flag: String in _flags:   # --flags=a,b：拍劇情狀態改變之後的樣子（例如排水後的泵室）
		GameState.set_flag(StringName(flag), true, false)
	var level := Level.new()
	level.configure(load("res://data/levels/%s.tres" % level_id))
	add_child(level)
	await _settle(25)
	level.hud.visible = false
	level.player.health.setup(999, 0.0)
	if keep_enemies:
		level.player.health.grant_invulnerability(100000.0)
	else:
		for node in get_tree().get_nodes_in_group(&"enemies"):
			node.queue_free()
	for id: String in Story.scene_ids():
		Story._seen[StringName(id)] = true
	var layout: LevelLayout = level._layout
	for spot: Array in spots:
		var tile: int = spot[1]
		var y := layout.surface_heights[tile] - 2.0
		if layout.surface_heights[tile] < layout.tile_size * 4.0:
			# 頂上是厚天花板的室內：先穿過實心的天花板，再找下面的地板。
			var row := 4
			while row < layout.height and layout.cell(tile, row) == "#":
				row += 1
			y = layout.floor_below(tile, row) - 2.0
		if spot.size() > 2:
			y = float(int(spot[2]) * layout.tile_size) - 2.0   # 第三欄寫明站在哪一列的地面上（頭上有別的走道或天花板時）
		level.player.global_position = Vector2(tile * layout.tile_size + 8.0, y)
		level.player.velocity = Vector2.ZERO
		var camera := get_viewport().get_camera_2d() as LevelCamera
		var focused := false
		if spot.size() > 3 and camera != null:
			# 第四欄是鏡頭中心的格子 [欄, 列]：上下兩層的高房間，跟著主角的鏡頭對不到要拍的東西時用。
			var cell: Array = spot[3]
			focused = camera.acquire_presentation_focus(self, Vector2((float(cell[0]) + 0.5) * layout.tile_size, float(cell[1]) * layout.tile_size))
		level_camera_snap()
		await _settle(40)
		_capture("spot_%s_%s_%s" % [level_id, spot[0], tag])
		if keep_enemies:
			for shot in 16:
				await _wait(0.3)
				_capture("spot_%s_%s_%s_%d" % [level_id, spot[0], tag, shot])
		if focused:
			camera.release_presentation_focus(self)
		if not _without_node.is_empty():
			var layers := level.find_children(_without_node, "CanvasItem", true, false)
			if layers.is_empty():
				push_error("[Screenshot] --without 找不到節點：%s" % _without_node)
			else:
				for layer: CanvasItem in layers:
					layer.visible = false
				await _settle(2)
				_capture("spot_%s_%s_%s_without" % [level_id, spot[0], tag])
				for layer: CanvasItem in layers:
					layer.visible = true
	level.queue_free()
	await _settle(4)


## 主角曝光量測（NE-213）：--scenario=exposure[:光影預設 id，逗號分隔；沒寫就是全部]。
## 每個光影預設各拍三張（主角隱藏、主角在、主角在但泛光關閉），比對出主角佔的像素：
##   clipped＝主角像素裡幾乎全白（每個色版 > 0.97）的比例；halo＝有泛光時主角影響的像素數 ÷ 關閉泛光時的數量（>1 代表光暈暈到輪廓外）；
##   luma＝主角像素的平均亮度。數字印在輸出裡，截圖存到輸出資料夾。
func _run_exposure() -> void:
	Story.auto_skip = true
	var wanted := PackedStringArray()
	if _scenario.contains(":"):
		wanted = PackedStringArray(_scenario.split(":")[1].split(","))
	var ids: Array[String] = []
	for file in DirAccess.get_files_at("res://data/lighting"):
		if file.ends_with(".tres"):
			var id := file.get_basename()
			if wanted.is_empty() or wanted.has(id):
				ids.append(id)
	ids.sort()
	print("EXPOSURE profile clipped halo luma")
	for id in ids:
		var profile := load("res://data/lighting/%s.tres" % id) as LightingProfile
		var data := NewEnemiesSuite.arena_data()
		var zone := LightingZone.new()
		zone.start_tile = 0
		zone.profile = profile
		data.lighting_zones = [zone]
		GameState.start_new_run(GameState.difficulties[1])
		var level := Level.new()
		level.configure(data)
		add_child(level)
		await _settle(25)
		level.hud.visible = false
		level.player.health.setup(999, 0.0)
		level.player.global_position = Vector2(14 * 16.0, 20 * 16.0)
		level.player.velocity = Vector2.ZERO
		level_camera_snap()
		await _settle(60)
		var stats := await _measure_exposure(level, "exposure_%s" % id)
		print("EXPOSURE %s %.3f %.2f %.2f peak=%.2f fmt=%d fill=%.2f light=%.2f" % [id, stats["clipped"], stats["halo"], stats["luma"], stats["peak"], stats["format"], LightKit.character_fill, LightKit.player_light_energy])
		level.queue_free()
		await _settle(4)


## 主角身邊多一盞固定能量的光（--scenario=exposure_light:能量,能量…，預設 0,1,2,3）：量出各種光能量下主角的曝光，決定能量上限用。
func _run_exposure_light() -> void:
	Story.auto_skip = true
	var energies := PackedStringArray(_scenario.split(":")[1].split(",")) if _scenario.contains(":") else PackedStringArray(["0", "1", "2", "3"])
	for text in energies:
		GameState.start_new_run(GameState.difficulties[1])
		var level := Level.new()
		level.configure(NewEnemiesSuite.arena_data())
		add_child(level)
		await _settle(25)
		level.hud.visible = false
		level.player.health.setup(999, 0.0)
		level.player.global_position = Vector2(14 * 16.0, 20 * 16.0)
		level.player.velocity = Vector2.ZERO
		level_camera_snap()
		var extra := LightKit.create_point_light(Palette.CYAN, 160.0, float(text), false, false)
		extra.position = Vector2(0, -24)
		level.player.add_child(extra)
		var stats := await _measure_exposure(level, "exposure_light_%s" % text)
		print("EXPOSURE light=%s %.3f %.2f %.2f" % [text, stats["clipped"], stats["halo"], stats["luma"]])
		level.queue_free()
		await _settle(4)


## 主角的頭靠近場景燈（跳起來、爬梯子貼著天花板燈）時的曝光（--scenario=exposure_lamp@關卡檔[@燈的編號]；加 --legacy-exposure 看修正前）：
## 把主角放在燈正下方（頭離燈 12／40／80 像素），印出頭部範圍的峰值與接近全白的比例並存圖。
func _run_exposure_lamp() -> void:
	Story.auto_skip = true
	var parts := _scenario.split("@")
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load("res://data/levels/%s.tres" % parts[1]))
	add_child(level)
	await _settle(30)
	level.hud.visible = false
	level.player.health.setup(9999, 0.0)
	var rig: CharacterRig = level.player._visual.rig
	if _legacy_exposure:  # 修正前：零件用預設的受光（光被補光倍率放大、沒有上限）
		for part in rig.find_children("*", "CanvasItem", true, false):
			if (part as CanvasItem).material == rig._light_material:
				(part as CanvasItem).material = null
	var lamps: Array[Node] = level.find_children("*", "Lamp", true, false)
	var wanted := int(parts[2]) if parts.size() > 2 else -1
	level.player.set_physics_process(false)
	var worst := 0.0
	var index := 0
	for lamp: Lamp in lamps:
		if lamp.dead or (wanted >= 0 and index != wanted):
			index += 1
			continue
		for gap in [12.0, 40.0, 80.0]:
			level.player.global_position = lamp.global_position + Vector2(0, gap + 62.0)  # 腳底在燈下方，頭離燈 gap
			level.player.velocity = Vector2.ZERO
			level_camera_snap()
			await _settle(30)
			var image := get_viewport().get_texture().get_image()
			var screen := get_viewport().get_final_transform() * get_viewport().get_canvas_transform()
			var feet := screen * level.player.global_position
			var zoom := screen.get_scale().x
			var rect := Rect2i(Vector2i(feet) - Vector2i(int(14.0 * zoom), int(72.0 * zoom)), Vector2i(int(28.0 * zoom), int(26.0 * zoom)))
			var peak := 0.0
			var white := 0
			var total := 0
			for y in range(maxi(0, rect.position.y), mini(image.get_height(), rect.end.y)):
				for x in range(maxi(0, rect.position.x), mini(image.get_width(), rect.end.x)):
					var c := image.get_pixel(x, y)
					peak = maxf(peak, maxf(c.r, maxf(c.g, c.b)))
					total += 1
					if c.r > 0.92 and c.g > 0.92 and c.b > 0.92:
						white += 1
			var ratio := float(white) / maxf(1.0, float(total))
			worst = maxf(worst, ratio)
			print("LAMP %s#%d gap=%.0f energy=%.2f fill=%.2f head_peak=%.2f white=%.3f" % [parts[1], index, gap, lamp.energy, LightKit.character_fill, peak, ratio])
			_capture("lamp_%d_%d" % [index, int(gap)])
		index += 1
	print("LAMP_WORST %s %.3f" % [parts[1], worst])
	level.queue_free()
	await _settle(4)


## 畫面上以 feet 為準、頭部附近範圍的平均亮度（找出哪個節點造成過曝用）。
func _region_luma(feet: Vector2, zoom: float) -> float:
	var image := get_viewport().get_texture().get_image()
	var rect := Rect2i(Vector2i(feet) - Vector2i(int(14.0 * zoom), int(70.0 * zoom)), Vector2i(int(28.0 * zoom), int(30.0 * zoom)))
	var sum := 0.0
	var count := 0
	for y in range(maxi(0, rect.position.y), mini(image.get_height(), rect.end.y)):
		for x in range(maxi(0, rect.position.x), mini(image.get_width(), rect.end.x)):
			var c := image.get_pixel(x, y)
			sum += c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			count += 1
	return sum / maxf(1.0, float(count))


## 用真的按鍵操作主角一段時間（跑、跳、開槍、衝刺、格擋、近戰輪流），每影格量頭部附近全白的像素比例，把最白的幾格存下來
## （--scenario=exposure_play@關卡檔[@欄]）。用來抓「有時候」才出現的過曝。
func _run_exposure_play() -> void:
	Story.auto_skip = true
	var parts := _scenario.split("@")
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load("res://data/levels/%s.tres" % parts[1]))
	add_child(level)
	await _settle(30)
	level.hud.visible = false
	level.player.health.setup(9999, 0.0)
	var layout: LevelLayout = level._layout
	if parts.size() > 2:
		var tile := int(parts[2])
		level.player.global_position = Vector2(tile * 16.0 + 8.0, layout.floor_below(tile, 4) - 2.0)
	level_camera_snap()
	await _settle(40)
	if _legacy_exposure:
		LightKit.environment().glow_hdr_luminance_cap = 12.0
		level.player._light.energy = LightKit.PLAYER_LIGHT_BASE_ENERGY
		level.player.set_process(true)
	var script := [[&"move_right", &"shoot"], [&"move_right", &"jump", &"shoot"], [&"dash"], [&"block"], [&"melee"], [&"move_left", &"shoot", &"jump"], []]
	var worst: Array = []
	var frame := 0
	for step in script:
		for action in [&"move_right", &"move_left", &"jump", &"shoot", &"dash", &"block", &"melee"]:
			Input.action_release(action)
		for action in step:
			Input.action_press(action)
		for i in 50:
			if _legacy_exposure:
				level.player._light.energy = LightKit.PLAYER_LIGHT_BASE_ENERGY
			await _settle(1)
			frame += 1
			var image := get_viewport().get_texture().get_image()
			var feet := get_viewport().get_final_transform() * get_viewport().get_canvas_transform() * level.player.global_position
			var zoom := (get_viewport().get_final_transform() * get_viewport().get_canvas_transform()).get_scale().x
			var rect := Rect2i(Vector2i(feet) - Vector2i(int(20.0 * zoom), int(80.0 * zoom)), Vector2i(int(40.0 * zoom), int(80.0 * zoom)))
			var white := 0
			var total := 0
			for y in range(maxi(0, rect.position.y), mini(image.get_height(), rect.end.y), 2):
				for x in range(maxi(0, rect.position.x), mini(image.get_width(), rect.end.x), 2):
					var c := image.get_pixel(x, y)
					total += 1
					if c.r > 0.92 and c.g > 0.92 and c.b > 0.92:
						white += 1
			var ratio := float(white) / maxf(1.0, float(total))
			worst.append([ratio, frame, str(step), image])
	worst.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for k in mini(5, worst.size()):
		print("PLAY white=%.3f frame=%d step=%s" % [worst[k][0], worst[k][1], worst[k][2]])
		(worst[k][3] as Image).save_png(_out_dir.path_join("play_%d.png" % k))
	level.queue_free()
	await _settle(4)


## 主角在各種狀態下的曝光（--scenario=exposure_states@關卡檔@欄）：待機、受擊閃白、開槍、衝刺、格擋，各拍一張並印出玩家範圍內的峰值與接近全白的比例。
func _run_exposure_states() -> void:
	Story.auto_skip = true
	var parts := _scenario.split("@")
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load("res://data/levels/%s.tres" % parts[1]))
	add_child(level)
	await _settle(30)
	level.hud.visible = false
	level.player.health.setup(999, 0.0)
	var layout: LevelLayout = level._layout
	var tile := int(parts[2]) if parts.size() > 2 else -1
	if tile >= 0:  # 沒寫欄就留在關卡的起點
		level.player.global_position = Vector2(tile * 16.0 + 8.0, layout.floor_below(tile, 4) - 2.0)
		level.player.velocity = Vector2.ZERO
	level_camera_snap()
	await _settle(60)
	var visual: PlayerVisual = level.player._visual
	var preview_hit := DamageInfo.create(1, Combat.Team.ENEMY, &"exposure_preview")
	preview_hit.knockback = Vector2(-level.player.facing, 0.0)
	for state in ["idle", "hurt", "hurt_late", "fire", "block"]:
		match state:
			"hurt":
				visual.notify_hurt(preview_hit)
				await _settle(1)
			"hurt_late":
				visual.notify_hurt(preview_hit)
				await _settle(3)
			"fire":
				level.player._try_fire()
				await _settle(2)
		await _settle(1)
		var image := get_viewport().get_texture().get_image()
		var feet := get_viewport().get_final_transform() * get_viewport().get_canvas_transform() * level.player.global_position
		var zoom := (get_viewport().get_final_transform() * get_viewport().get_canvas_transform()).get_scale().x
		var rect := Rect2i(Vector2i(feet) - Vector2i(int(36.0 * zoom), int(76.0 * zoom)), Vector2i(int(72.0 * zoom), int(84.0 * zoom)))
		var peak := 0.0
		var near_white := 0
		var total := 0
		for y in range(maxi(0, rect.position.y), mini(image.get_height(), rect.end.y)):
			for x in range(maxi(0, rect.position.x), mini(image.get_width(), rect.end.x)):
				var c := image.get_pixel(x, y)
				var m := maxf(c.r, maxf(c.g, c.b))
				peak = maxf(peak, m)
				total += 1
				if c.r > 0.9 and c.g > 0.9 and c.b > 0.9:
					near_white += 1
		print("STATE %s peak=%.2f white=%.3f fill=%.2f light=%.2f" % [state, peak, float(near_white) / maxf(1.0, float(total)), LightKit.character_fill, LightKit.player_light_energy])
		_capture("state_%s" % state)
	level.queue_free()
	await _settle(4)


## 一整張關卡每隔幾欄量一次（--scenario=exposure_sweep@關卡檔[@間隔欄數]）：找出整張地圖裡最容易過曝的位置，只印曝光比例高的欄與全圖最大值。
func _run_exposure_sweep() -> void:
	Story.auto_skip = true
	var parts := _scenario.split("@")
	var level_id := parts[1]
	var step := int(parts[2]) if parts.size() > 2 else 12
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load("res://data/levels/%s.tres" % level_id))
	add_child(level)
	await _settle(30)
	level.hud.visible = false
	level.player.health.setup(999, 0.0)
	var layout: LevelLayout = level._layout
	var worst := {"clipped": 0.0, "halo": 0.0, "tile": -1}
	for tile in range(6, layout.width - 4, step):
		level.player.global_position = Vector2(tile * 16.0 + 8.0, layout.floor_below(tile, 4) - 2.0)
		level.player.velocity = Vector2.ZERO
		level_camera_snap()
		await _settle(40)
		var stats := await _measure_exposure(level, "exposure_%s_%d" % [level_id, tile])
		print("SWEEP %s@%d clipped=%.3f halo=%.2f luma=%.2f peak=%.2f fmt=%d fill=%.2f light=%.2f" % [level_id, tile, stats["clipped"], stats["halo"], stats["luma"], stats["peak"], stats["format"], LightKit.character_fill, LightKit.player_light_energy])
	level.queue_free()
	await _settle(4)


## 實際關卡裡的某個位置（--scenario=exposure@關卡檔@欄，例如 exposure@ch1_pawnshop@108）：量測主角在那裡的曝光。
func _run_exposure_at() -> void:
	Story.auto_skip = true
	var parts := _scenario.split("@")
	var level_id := parts[1]
	var tile := int(parts[2])
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load("res://data/levels/%s.tres" % level_id))
	add_child(level)
	await _settle(30)
	level.hud.visible = false
	level.player.health.setup(999, 0.0)
	var layout: LevelLayout = level._layout
	level.player.global_position = Vector2(tile * 16.0 + 8.0, layout.floor_below(tile, 4) - 2.0)
	level.player.velocity = Vector2.ZERO
	level_camera_snap()
	await _settle(60)
	var stats := await _measure_exposure(level, "exposure_%s_%d" % [level_id, tile])
	print("EXPOSURE %s@%d %.3f %.2f %.2f" % [level_id, tile, stats["clipped"], stats["halo"], stats["luma"]])
	level.queue_free()
	await _settle(4)


## 拍三張（主角隱藏、主角在、主角在但泛光關閉）並比對，回傳 clipped／halo／luma，同時存下「主角在」的截圖。
func _measure_exposure(level: Level, shot_name: String) -> Dictionary:
	await _settle(60)
	var feet := get_viewport().get_final_transform() * get_viewport().get_canvas_transform() * level.player.global_position
	var zoom := (get_viewport().get_final_transform() * get_viewport().get_canvas_transform()).get_scale().x
	var rect := Rect2i(Vector2i(feet) - Vector2i(int(36.0 * zoom), int(76.0 * zoom)), Vector2i(int(72.0 * zoom), int(84.0 * zoom)))
	level.player.visible = false
	await _settle(4)
	var hidden := get_viewport().get_texture().get_image()
	level.player.visible = true
	await _settle(4)
	var shown := get_viewport().get_texture().get_image()
	_capture(shot_name)
	var env := LightKit.environment()
	var glow_before := env.glow_intensity
	env.glow_intensity = 0.0
	await _settle(4)
	var flat := get_viewport().get_texture().get_image()
	env.glow_intensity = glow_before
	return _exposure_stats(hidden, shown, flat, rect)


func _exposure_stats(hidden: Image, shown: Image, flat: Image, rect: Rect2i) -> Dictionary:
	var changed := 0
	var changed_flat := 0
	var clipped := 0
	var luma_sum := 0.0
	var peak := 0.0
	for y in range(maxi(0, rect.position.y), mini(shown.get_height(), rect.end.y)):
		for x in range(maxi(0, rect.position.x), mini(shown.get_width(), rect.end.x)):
			var base := hidden.get_pixel(x, y)
			var with_player := shown.get_pixel(x, y)
			if absf(with_player.r - base.r) + absf(with_player.g - base.g) + absf(with_player.b - base.b) > 0.06:
				changed += 1
				luma_sum += with_player.r * 0.2126 + with_player.g * 0.7152 + with_player.b * 0.0722
				peak = maxf(peak, maxf(with_player.r, maxf(with_player.g, with_player.b)))
				if with_player.r > 0.97 and with_player.g > 0.97 and with_player.b > 0.97:
					clipped += 1
			var plain := flat.get_pixel(x, y)
			if absf(plain.r - base.r) + absf(plain.g - base.g) + absf(plain.b - base.b) > 0.06:
				changed_flat += 1
	return {"clipped": float(clipped) / maxf(1.0, float(changed)), "halo": float(changed) / maxf(1.0, float(changed_flat)), "luma": luma_sum / maxf(1.0, float(changed)), "peak": peak, "format": shown.get_format()}


## 老K的櫃台（NE-216）：在當舖櫃台旁開啟，依序拍「買補給」「典當」「贖回」「改裝」四個分頁。
func _run_pawn() -> void:
	Story.auto_skip = true
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load("res://data/levels/ch1_pawnshop.tres"))
	add_child(level)
	await _settle(30)
	level.hud.visible = false
	level.player.health.setup(999, 0.0)
	var station: ShopStation = null
	for node in level._entities.get_children():
		if node is ShopStation:
			station = node
	if station == null:
		push_error("[Screenshot] 當舖沒有櫃台")
		level.queue_free()
		return
	level.player.global_position = station.global_position + Vector2(-6.0, 0.0)
	await _settle(40)
	Progression.add_credits(180)
	_capture("pawn_counter")
	station._open()
	await _wait(0.9)
	_capture("pawn_shelf")
	var screen: ShopScreen = station._screen
	(screen._pages[0] as ShopPage)._activate_entry(0)  # 先買一支醫療針，典當分頁才有東西
	screen.select_tab(1)
	await _wait(0.6)
	_capture("pawn_pawn")
	var page: PawnPage = screen._pages[1]
	page._activate_entry(0)
	page.refresh()
	await _wait(0.5)
	_capture("pawn_ticket")
	screen.select_tab(2)
	await _wait(0.6)
	_capture("pawn_workbench")
	screen.close()
	level.queue_free()
	await _settle(4)


## 鎖場遭遇（ST-11）：--scenario=arena:關卡檔:鎖場代號（例如 arena:ch1_street:plaza），把玩家放進範圍，拍鎖場開始與打完兩張。
func _run_arena() -> void:
	var parts := _scenario.split(":")
	var level_id := parts[1] if parts.size() > 1 else "ch1_street"
	var key := parts[2] if parts.size() > 2 else "plaza"
	Story.auto_skip = true
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load("res://data/levels/%s.tres" % level_id))
	add_child(level)
	await _settle(25)
	level.hud.visible = false
	level.player.health.setup(999, 0.0)
	var zone: EncounterZone = null
	for node in level._entities.get_children():
		if node is EncounterZone and String((node as EncounterZone).data.id).ends_with("_" + key):
			zone = node
	if zone == null:
		push_error("[Screenshot] 找不到鎖場 %s" % key)
		level.queue_free()
		return
	level.player.global_position = zone.global_position + Vector2(-zone.data.size_tiles.x * 8.0 + 40.0, -2.0)
	await _settle(40)
	_capture("arena_%s_%s_locked" % [level_id, key])
	var guard := 0
	while zone.state == &"active" and guard < 30:
		for enemy in get_tree().get_nodes_in_group(&"enemies"):
			var lethal := DamageInfo.create(9999, Combat.Team.PLAYER, &"shot")
			lethal.ignore_invulnerability = true
			lethal.bypass_guard = true
			(enemy as Enemy).health.take_damage(lethal)
		await _settle(30)
		guard += 1
	await _settle(40)
	_capture("arena_%s_%s_cleared" % [level_id, key])
	level.queue_free()
	await _settle(4)


## 地圖氣泡（ST-12）：電話亭巷裡凜說兩句，拍下同屏兩個氣泡的樣子。
## 用法：--scenario=bubbles（電話亭巷的範例）或 bubbles:關卡檔:場景id:欄（把玩家放在該欄、播指定的氣泡場景，連拍兩張）。
func _run_bubbles() -> void:
	var parts := _scenario.split(":")
	var level_id := parts[1] if parts.size() > 1 else "ch1_booth_alley"
	var scene_id := parts[2] if parts.size() > 2 else "shot_bubbles"
	Story.auto_skip = false
	GameState.start_new_run(GameState.difficulties[1])
	for flag in _flags:
		GameState.set_flag(StringName(flag), true, false)
	var level := Level.new()
	level.configure(load("res://data/levels/%s.tres" % level_id))
	add_child(level)
	await _settle(30)
	level.hud.visible = false
	if scene_id == "shot_bubbles":
		Story._scenes["shot_bubbles"] = {"mode": "bubbles", "lines": [
			{"speaker": "rin", "text": "電話亭還亮著。"},
			{"speaker": "rin", "text": "先撥一通，再進倉庫。"},
		]}
	if parts.size() > 3:
		level.player.global_position = Vector2(float(parts[3]) * 16.0 + 8.0, level.player.global_position.y)
		await _settle(90)
	Story.reset_progress()  # 走過去時觸發點已經播過一次，重播讓截圖拍得到
	Story.play(StringName(scene_id))
	# 第五段（秒）：等排在前面的氣泡講完再拍，例如走過時先觸發的凜的獨白。
	await _wait(float(parts[4]) if parts.size() > 4 else 0.9)
	_capture("bubble_%s_one" % scene_id)
	await _wait(1.6)
	_capture("bubble_%s_two" % scene_id)
	level.queue_free()
	await _settle(4)


## 室內有天花板的區域（BG-137）在第六段寫從第幾列往下找地面（例如 place:ch6_pawnshop_bath:20:tub::12），不然會站到屋頂上。
## 場景檢查截圖（NE-210）：--scenario=place:關卡id:欄[:標籤[:enemies]]——把主角放在那一欄的地表上拍一張，隱藏介面；最後一段寫 enemies 就保留敵人（凍結不動）。
func _run_place() -> void:
	var parts := _scenario.split(":")
	if parts.size() < 3:
		push_error("[screenshot] place 需要 place:關卡id:欄[:標籤]")
		return
	var level_id := parts[1]
	var tile := int(parts[2])
	var tag := parts[3] if parts.size() > 3 else str(tile)
	var keep_enemies := parts.size() > 4 and parts[4] == "enemies"
	var from_row := int(parts[5]) if parts.size() > 5 else 0
	GameState.start_new_run(GameState.difficulties[1])
	for flag: String in _flags:   # --flags=a,b：拍劇情狀態改變之後的樣子（例如量過之後放下遮陽簾的窗）
		GameState.set_flag(StringName(flag), true, false)
	var level := Level.new()
	level.configure(load("res://data/levels/%s.tres" % level_id))
	add_child(level)
	await _settle(25)
	level.hud.visible = false
	level.player.health.setup(999, 0.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if keep_enemies:
			node.process_mode = Node.PROCESS_MODE_DISABLED
		else:
			node.queue_free()
	var layout: LevelLayout = level._layout
	level.player.global_position = Vector2(tile * layout.tile_size + 8.0, layout.floor_below(tile, from_row) - 2.0)
	level.player.velocity = Vector2.ZERO
	level_camera_snap()
	await _settle(40)
	_capture("place_%s_%s" % [level_id, tag])
	level.queue_free()
	await _settle(4)


## 場景擺設總檢（NE-462）：--scenario=dressing:關卡id:標籤——依手擺擺設的位置分成幾個鏡頭（相近的擺設同一格），
## 主角站在每一格的地上當身高比例尺，清掉敵人、藏起介面，逐格拍 dress_<關卡>_<序號>_<標籤>.png。
## 鏡頭位置存在 <輸出資料夾>/dress_<關卡>_windows.json：檔案已經在就照它拍（修前修後同一格），沒有才依目前的擺設算。
## 一次拍好幾關、直接指定鏡頭中心（單位是格）：dressing:ch2_loading@20,26/56,26+ch2_ali_home@20,11:標籤。中心後面加 ,hide 這一格不畫主角（拼全景用）。
func _run_dressing() -> void:
	var parts := _scenario.split(":")
	if parts.size() < 3:
		push_error("[screenshot] dressing 需要 dressing:關卡id:標籤")
		return
	for entry: String in parts[1].split("+", false):
		var level_id := entry.get_slice("@", 0)
		if not ResourceLoader.exists("res://data/levels/%s.tres" % level_id):
			push_error("[screenshot] dressing 找不到關卡：%s" % level_id)
			continue
		var centres: Array = []
		for spot: String in (entry.get_slice("@", 1).split("/", false) if entry.contains("@") else PackedStringArray()):
			centres.append({"x": float(spot.get_slice(",", 0)) * 16.0, "y": float(spot.get_slice(",", 1)) * 16.0, "hide_player": spot.get_slice(",", 2) == "hide"})
		await _dress_level(level_id, parts[2], centres)


func _dress_level(level_id: String, tag: String, centres: Array) -> void:
	GameState.start_new_run(GameState.difficulties[1])
	for flag: String in _flags:
		GameState.set_flag(StringName(flag), true, false)
	var level := Level.new()
	# 地名標示會蓋在每一格右下角：擺設總檢的圖不要它（只改這次載入的資料，不寫回）。
	var level_data := (load("res://data/levels/%s.tres" % level_id) as LevelData).duplicate()
	level_data.announce_area = false
	level.configure(level_data)
	add_child(level)
	await _settle(25)
	level.hud.visible = false
	level.player.health.setup(999, 0.0)
	# --keep-enemies：留著敵人（看擺設有沒有擋住睡著的頭目之類），預設照舊清掉。
	var keep_enemies := OS.get_cmdline_user_args().has("--keep-enemies")
	if not keep_enemies:
		for node in get_tree().get_nodes_in_group(&"enemies"):
			node.queue_free()
	else:
		for node in get_tree().get_nodes_in_group(&"enemies"):
			print("[dressing] enemy %s @%s" % [node.name, Vector2i((node as Node2D).global_position / level._layout.tile_size)])
	for id: String in Story.scene_ids():
		Story._seen[StringName(id)] = true
	var layout: LevelLayout = level._layout
	# 每盞燈的位置、燈具與是不是壞的（燈風格有壞燈機率）：補光時對照用。
	for lamp in level.find_children("*", "Lamp", true, false):
		var node := lamp as Lamp
		print("[dressing] lamp @%s fixture=%s dead=%s" % [Vector2i(node.global_position / layout.tile_size), node.fixture_id, node.dead])
	var windows_path := _out_dir.path_join("dress_%s_windows.json" % level_id)
	var windows: Array = centres
	if not windows.is_empty():
		pass
	elif FileAccess.file_exists(windows_path):
		windows = JSON.parse_string(FileAccess.get_file_as_string(windows_path))
	else:
		windows = _dressing_windows(level, layout)
		var file := FileAccess.open(windows_path, FileAccess.WRITE)
		file.store_string(JSON.stringify(windows, "  "))
		file.close()
	var camera := get_viewport().get_camera_2d() as LevelCamera
	for index in windows.size():
		var window: Dictionary = windows[index]
		var center := Vector2(float(window["x"]), float(window["y"]))
		var tile := clampi(int(center.x / layout.tile_size), 0, layout.width - 1)
		var floor_y := layout.floor_below(tile, maxi(0, int(center.y / layout.tile_size)))
		level.player.global_position = Vector2(tile * layout.tile_size + 8.0, (floor_y if floor_y < INF else center.y) - 2.0)
		level.player.velocity = Vector2.ZERO
		# 全景（相鄰幾格拼成一張）只留一個主角當比例尺：其他格寫 "hide_player": true。
		level.player.visible = not bool(window.get("hide_player", false))
		level_camera_snap()
		if camera != null:
			# 修前修後要同一格：鏡頭直接放到這一格的中心，不等它慢慢移過去。
			camera.release_presentation_focus(self)
			if not camera.acquire_presentation_focus(self, center):
				push_warning("[screenshot] %s 第 %d 格拿不到鏡頭，畫面可能偏移" % [level_id, index])
			camera.global_position = center
			camera.reset_smoothing()
		await _settle(40)
		# 走進遭遇範圍會叫出敵人：拍之前再清一次，畫面只看擺設（--keep-enemies 時留著）。
		if not keep_enemies:
			for node in get_tree().get_nodes_in_group(&"enemies"):
				node.queue_free()
		await _settle(6)
		print("[dressing] %s #%d @%s：%s" % [level_id, index, center, window.get("props", [])])
		_capture("dress_%s_%02d_%s" % [level_id, index, tag])
	if camera != null:
		camera.release_presentation_focus(self)
	level.queue_free()
	await _settle(4)


## 把手擺擺設分成鏡頭：從最左邊還沒拍到的擺設開始，往右 260、上下 110 像素內的都算同一格（約一個畫面），鏡頭對準它們的範圍中心。
func _dressing_windows(level: Level, layout: LevelLayout) -> Array:
	var dirs := level._prop_dirs()
	var items: Array = []
	for entry in level.data.load_props():
		var prop := PropLibrary.find_in(StringName(str(entry["id"])), dirs)
		var placed := PropPlacement.resolve(entry, prop, layout) if prop != null else {}
		if not placed.is_empty():
			items.append({"id": str(entry["id"]), "x": int(entry["x"]), "center": (placed["rect"] as Rect2).get_center()})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["center"] as Vector2).x < (b["center"] as Vector2).x)
	var windows: Array = []
	var used := {}
	for i in items.size():
		if used.has(i):
			continue
		var anchor: Vector2 = items[i]["center"]
		var box := Rect2(anchor, Vector2.ZERO)
		var names: Array = []
		for j in range(i, items.size()):
			var c: Vector2 = items[j]["center"]
			if used.has(j) or c.x - anchor.x > 260.0 or absf(c.y - anchor.y) > 110.0:
				continue
			used[j] = true
			box = box.expand(c)
			names.append("%s@%d" % [items[j]["id"], items[j]["x"]])
		windows.append({"x": box.get_center().x, "y": box.get_center().y + 20.0, "props": names})
	return windows


## 死後重生的那一格（NE-461）：--scenario=respawn:關卡id:電話亭的欄[:往前走到的欄[:標籤]]——登記那座電話亭、照真的重生流程重建關卡
## （主角出現在亭子旁、亭子顯示已啟動），一般敵人移除、頭目照常運作；給了第二個欄就把主角放到同一層的那一欄再拍一張。
## 檔名 respawn_<關卡>_<標籤>_a／_b。
func _run_respawn() -> void:
	var parts := _scenario.split(":")
	if parts.size() < 3:
		push_error("[screenshot] respawn 需要 respawn:關卡id:欄[:往前走到的欄[:標籤]]")
		return
	var data := load("res://data/levels/%s.tres" % parts[1]) as LevelData
	var column := int(parts[2])
	var ahead := int(parts[3]) if parts.size() > 3 and not parts[3].is_empty() else -1
	var tag := parts[4] if parts.size() > 4 else str(column)
	var layout := LevelBuilder.parse(data)
	var booth := Vector2(-1, -1)
	for pos in layout.checkpoints:
		if int(pos.x / layout.tile_size) == column:
			booth = pos
	if booth.x < 0.0:
		push_error("[screenshot] %s 第 %d 欄沒有電話亭" % [parts[1], column])
		return
	GameState.start_new_run(GameState.difficulties[1])
	GameState.current_level_path = data.resource_path
	GameState.set_checkpoint(booth, {})
	GameState.respawn_pending = true
	var level := Level.new()
	level.configure(data)
	add_child(level)
	await _settle(25)
	level.hud.visible = false
	level.player.health.setup(999, 0.0)
	# 死在頭目手上時，路上的一般敵人早就打倒了（持久世界不重生）：只留頭目，照常運作（離得夠遠就還睡著；醒了畫面上看得出來）。
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy_data: Variant = node.get("data")
		if not (enemy_data is EnemyData and BossRespawnAudit.is_boss(enemy_data)):
			node.queue_free()
	level_camera_snap()
	await _settle(40)
	_capture("respawn_%s_%s_a" % [parts[1], tag])
	if ahead >= 0:
		level.player.global_position = Vector2(ahead * layout.tile_size + 8.0, level.player.global_position.y)
		level.player.velocity = Vector2.ZERO
		level.player.facing = 1
		level_camera_snap()
		await _settle(120)
		for node in get_tree().get_nodes_in_group(&"enemies"):
			if node.has_method(&"is_awake"):
				print("[respawn] %s 第 %d 欄：頭目 %s %s" % [parts[1], ahead, node.get("data").id, "醒著" if node.call(&"is_awake") else "睡著"])
		_capture("respawn_%s_%s_b" % [parts[1], tag])
	level.queue_free()
	await _settle(4)


## 場景人物的反應（NE-240）：--scenario=reactions:關卡id:欄——主角從遠處走到那一欄旁邊，每 0.25 秒拍一張（走近反應）；
## 再在人物旁邊連開三槍（世界聲響），每 0.5 秒拍一張（縮一下→蹲下抱頭→安靜後站起來）。檔名 reactions_<關卡>_<序號>。
func _run_reactions() -> void:
	var parts := _scenario.split(":")
	if parts.size() < 3:
		push_error("[screenshot] reactions 需要 reactions:關卡id:欄")
		return
	var level_id := parts[1]
	var tile := int(parts[2])
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load("res://data/levels/%s.tres" % level_id))
	add_child(level)
	await _settle(25)
	level.hud.visible = false
	level.player.health.setup(999, 0.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	var layout: LevelLayout = level._layout
	var npc: NpcActor = null
	for node in get_tree().get_nodes_in_group(NpcActor.GROUP):
		if (node as NpcActor).cell.x == tile:
			npc = node
	if npc == null:
		push_error("[screenshot] %s 第 %d 欄沒有場景人物" % [level_id, tile])
		level.queue_free()
		return
	var floor_y := npc.global_position.y - 2.0  # 多層地圖：用人物自己的地面，不從地圖頂端找
	level.player.global_position = Vector2((tile - 12) * layout.tile_size + 8.0, floor_y)
	level.player.velocity = Vector2.ZERO
	level_camera_snap()
	await get_tree().create_timer(1.0).timeout
	level.player.global_position = Vector2((tile - 4) * layout.tile_size + 8.0, floor_y)
	level_camera_snap()
	var index := 0
	for i in 6:
		await get_tree().create_timer(0.25).timeout
		_capture("reactions_%s_%02d" % [level_id, index])
		index += 1
	var noise_at := Vector2((tile + 3) * layout.tile_size, floor_y - 20.0)
	for i in 10:
		if i in [0, 3, 6]:
			EventBus.world_noise.emit(noise_at, 1.0)
		await get_tree().create_timer(0.5).timeout
		_capture("reactions_%s_%02d" % [level_id, index])
		index += 1
	for i in 4:
		await get_tree().create_timer(1.0).timeout
		_capture("reactions_%s_%02d" % [level_id, index])
		index += 1
	level.queue_free()
	await _settle(4)


const SPOTS := {
	"level_01": [["s1a", 12], ["s1b", 45], ["s1c", 62], ["s2a", 85], ["s2b", 118], ["s2c", 150], ["s3a", 175], ["s3b", 208], ["s3c", 232], ["s4a", 252], ["s4b", 280], ["s5", 330]],
	"level_02": [["a", 30], ["b", 100], ["c", 175], ["d", 240], ["e", 304], ["f", 350], ["g", 400], ["h", 425], ["i", 455], ["j", 492]],
	"ch1_pawnshop": [["tutorial", 22], ["shop", 44], ["stairs", 106]],
	"ch1_rooftop": [["a", 24], ["b", 60]],
	"ch3_glass_edge": [["a", 14], ["npc", 20], ["b", 30], ["c", 48]],
	"ch3_office_hall": [["gallery", 30], ["reward", 19]],
	"ch3_pump": [["sump", 36, 36, [51, 34]]],
	"ch3_plaza": [["lift", 66, 36, [71, 31]]],
	"ch3_clinic": [["exit", 90], ["storeroom", 100], ["latch", 42, 20, [47, 15]], ["walkway", 49, 14, [49, 12]], ["partition", 92, 20, [95, 15]]],
	"ch3_showroom": [["latch", 48, 20, [53, 15]], ["loft", 55, 14, [55, 12]]],
	"ch4_nursing_ward": [["shelf_doc", 50, 12, [52, 10]], ["shelf", 52]],
	"ch4_factory_roof": [["deck_doc", 42, 13, [44, 11]], ["deck", 44]],
	"ch4_factory_approach": [["gunner", 60, 20, [56, 16]], ["riot", 17, 20, [22, 16]]],
	"ch4_factory_loading": [["grenadier", 28, 20, [35, 15]]],
	"ch2_market_gate": [["caller", 51, 36, [47, 31]]],
	"ch2_ledger_front": [["closet", 58, 20, [56, 16]]],
	"ch4_factory_relay": [["sniper", 61, 20, [66, 14]], ["cable", 80, 20, [86, 16]]],
	"ch1_stall": [["a", 20], ["awning", 41], ["cat_bowl", 39, 13, [41, 11]]],
	"ch1_vault": [["safe", 29, 29, [33, 25]]],
	"ch1_street": [["wall", 33], ["market", 84], ["mid", 130], ["dock", 196], ["secret", 187, 52, [182, 48]]],
	# 天氣（BG-101 起）：雨勢、風向與濕地面的同一格對照。
	"ch1_booth_alley": [["rain", 20]],
	"ch2_harbor_street": [["rain", 20]],
	"ch6_harbor_plaza": [["rain", 20]],
	"ch6_broadcast_outside": [["rain", 20], ["boots", 8], ["ladders", 19, 20]],
	"ch6_recording_booth": [["book", 14], ["slips", 28]],
}


## 環境元件預覽：材質畫廊（15 種地形材質 + 立面）與道具畫廊，逐頁截圖。
func _run_environment() -> void:
	for entry in [["materials", 7], ["props", 9]]:
		var data := EnvGallery.level_data(entry[0])
		GameState.start_new_run(GameState.difficulties[1])
		var level := Level.new()
		level.configure(data)
		add_child(level)
		await _settle(25)
		for page in int(entry[1]):
			level.player.global_position = Vector2(320.0 + page * 640.0, 250.0)
			level_camera_snap()
			await _settle(14)
			_capture("env_%s_%d" % [entry[0], page])
		level.queue_free()
		await _settle(6)


## 所有過場場景（舞台）的預覽：各放幾個角色看構圖。
func _run_stages() -> void:
	var rin := {"do": "actor", "id": "rin", "kind": "rin", "pos": [210, 292], "weapon": "", "scale": 2.0}
	var k := {"do": "actor", "id": "k", "portrait": "res://art/portraits/old_k.png", "pos": [330, 292], "facing": -1, "scale": 1.7}
	var boy := {"do": "actor", "id": "boy", "portrait": "res://art/portraits/wataru.png", "pos": [520, 284], "facing": -1, "scale": 1.0}
	var warden := {"do": "actor", "id": "w", "kind": "warden", "pos": [320, 250], "weapon": "minigun", "scale": 1.8}
	var extras: Dictionary = {
		"old_k_shop": [rin, k, boy], "old_k_shop_dawn": [rin, k],
		"hangar_red": [warden, {"do": "actor", "id": "r", "kind": "rin", "pos": [150, 250], "weapon": "rifle", "scale": 1.8}],
		"terminal_room": [{"do": "actor", "id": "r", "kind": "rin", "pos": [150, 268], "pose": "crouch", "scale": 2.0}],
		"transfer_corridor": [{"do": "actor", "id": "r", "kind": "rin", "pos": [260, 276], "scale": 2.0}],
		"elevator_rise": [{"do": "actor", "id": "r", "kind": "rin", "pos": [320, 340], "scale": 2.0}],
		"white_room": [], "blue_sky_seam": [], "rainy_harbor": [],
	}
	var camera: Dictionary = {"shaft_descent": {"do": "camera", "pos": [320, 40], "zoom": 1.0}}
	var ids: Array = extras.keys() + ["shaft_descent"]
	# --stages=a,b：只拍指定的舞台（不在上面清單裡的舞台不放角色，只看背景與家具）。
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stages="):
			ids = Array(arg.trim_prefix("--stages=").split(",", false))
	for id in ids:
		var steps: Array = [{"do": "scene", "id": id, "fade": 0.01}]
		if camera.has(id):
			steps.append(camera[id])
		steps.append_array(extras.get(id, []))
		steps.append({"do": "wait", "time": 30.0})
		var player := CutscenePlayer.new()
		add_child(player)
		player.play(StringName("preview_" + id), {"steps": steps})
		await _wait(1.6)
		_capture("stage_" + id)
		player.skip()
		await _settle(4)


## 疊加演出（右臂雜訊、燈幕警報）直接蓋在遊戲畫面上：各拍特效瞬間與台詞。
func _run_overlays() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	for entry: Array in [["res://data/levels/level_01.tres", "cut_c8_arm_noise", 260], ["res://data/levels/level_02.tres", "cut_c9_alarm", 60]]:
		var level := Level.new()
		level.configure(load(entry[0]))
		add_child(level)
		await _wait(0.8)
		Story.skip_cinematic()
		level.player.global_position.x = float(entry[2]) * 16.0
		await _wait(0.6)
		var player := CutscenePlayer.new()
		add_child(player)
		var id: String = entry[1]
		player.play(StringName(id), Story._scenes[id])
		for i in 3:
			await _wait(0.45)
			if not is_instance_valid(player) or not player.is_running():
				break
			_capture("overlay_%s_%d" % [id, i])
			player._advance_requested = true
		if is_instance_valid(player) and player.is_running():
			player.skip()
		await _settle(4)
		level.queue_free()
		await _settle(4)


## 逐段播放劇本裡的動畫過場並定時截圖（--scenario=cutscenes:場景id，不指定就全部）。台詞每 INTERVAL 秒自動推進。
func _run_cutscenes(only: String) -> void:
	const INTERVAL := 1.6
	const MAX_FRAMES := 40
	for flag: String in _flags:   # --flags=a,b=值：有條件的分支與穿著
		GameState.set_flag(StringName(flag.get_slice("=", 0)), flag.get_slice("=", 1) if flag.contains("=") else true, false)
	for id: String in Story.scene_ids():
		var scene: Dictionary = Story._scenes[id]
		if str(scene.get("mode", "")) != "animated" or bool(scene.get("overlay", false)):
			continue
		if not only.is_empty() and id != only:
			continue
		var player := CutscenePlayer.new()
		add_child(player)
		player.play(StringName(id), scene)
		var frame := 0
		while is_instance_valid(player) and player.is_running() and frame < MAX_FRAMES:
			await _wait(INTERVAL)
			if not is_instance_valid(player) or not player.is_running():
				break
			_capture("%s_%02d" % [id, frame])
			player._advance_requested = true
			frame += 1
		if is_instance_valid(player) and player.is_running():
			player.skip()
		await _settle(4)


## 過場動畫範例：雨夜沉港舞台、凜（骨架）與老K（剪影）、對話框、標題卡。
func _run_cutscene() -> void:
	var scene := {"steps": [
		{"do": "scene", "id": "rainy_harbor", "fade": 0.3},
		{"do": "letterbox", "on": true, "time": 0.3},
		{"do": "actor", "id": "rin", "kind": "rin", "pos": [210, 292], "weapon": "rifle", "scale": 2.2},
		{"do": "actor", "id": "k", "portrait": "res://art/portraits/old_k.png", "pos": [330, 292], "facing": -1, "scale": 1.6},
		{"do": "camera", "pos": [300, 200], "zoom": 1.15, "time": 2.0},
		{"do": "say", "speaker": "rin", "text": "多少。"},
		{"do": "say", "speaker": "old_k", "text": "你鞋帶散了。", "style": "whisper"},
		{"do": "title", "text": "第一章　雨夜", "sub": "沉港市・下層港區", "time": 4.0},
	]}
	var player := CutscenePlayer.new()
	add_child(player)
	player.play(&"shot", scene)
	await _wait(2.4)
	_capture("cutscene_dialogue")
	var accept := InputEventAction.new()
	accept.action = &"ui_accept"
	accept.pressed = true
	Input.parse_input_event(accept)
	await _wait(1.6)
	_capture("cutscene_whisper")
	Input.parse_input_event(accept)
	await _wait(0.5)
	Input.parse_input_event(accept)
	await _wait(1.6)
	_capture("cutscene_title")
	player.skip()
	await _settle(4)


## 換字型比較（NE-555）：長台詞的對話框、HUD、背包詳情、暫停選單各拍一張；配 --font-body=、--lang= 比較不同字型與語言。
func _run_fonts() -> void:
	var lines := {
		"zh": "水位又上來了。鷺等一下來，有差事——先把鞋帶綁好，0420 號貨櫃別碰。",
		"ja": "水位がまた上がってきた。鷺がもうすぐ来る、仕事だ——靴ひもを結んでおけ。0420番のコンテナには触るな。",
		"en": "The water's rising again. Egret's on her way with a job. Tie your laces, and keep off container 0420.",
	}
	# 讀檔與排版時間：同一段三語台詞，用全新的字檔物件量（不吃快取）。
	var japanese := Story.language == "ja"
	var path: String = UiKit.face_override.get("ja" if japanese else "zh",
		UiKit.JAPANESE_BODY_PATH if japanese else UiKit.FONT_STYLES["smooth"]["path"])
	var started := Time.get_ticks_usec()
	var face := FontFile.new()
	face.data = FileAccess.get_file_as_bytes(path)
	var paragraph := TextParagraph.new()
	for line: String in lines.values():
		paragraph.add_string(line, face, 16)
	paragraph.get_size()
	print("[fonts] %s  %.2f MB  讀檔與排版 %.1f ms" % [path.get_file(), face.data.size() / 1048576.0,
		(Time.get_ticks_usec() - started) / 1000.0])
	var cutscene := CutscenePlayer.new()
	add_child(cutscene)
	cutscene.play(&"shot", {"steps": [
		{"do": "scene", "id": "rainy_harbor", "fade": 0.3},
		{"do": "actor", "id": "k", "portrait": "res://art/portraits/old_k.png", "pos": [330, 292], "facing": -1, "scale": 1.6},
		{"do": "say", "speaker": "old_k", "text": lines.get(Story.language, lines["zh"])},
	]})
	await _wait(6.0)  # 等整句打完
	await _capture("fonts_dialogue")
	cutscene.skip()
	cutscene.queue_free()
	# 劇情選項：用第一章跟阿梨點餐那一題。
	var choice := CutscenePlayer.new()
	add_child(choice)
	choice.play(&"shot_choice", {"steps": [
		{"do": "scene", "id": "rainy_harbor", "fade": 0.3},
		(Story._scenes["ch1_t_ali_1"]["steps"] as Array).filter(func(step: Dictionary) -> bool: return step["do"] == "choice")[0],
	]})
	await _wait(2.5)
	await _capture("fonts_choice")
	choice.skip()
	choice.queue_free()
	await _settle(4)
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	for weapon_id in ["rifle", "spread"]:
		level.player.loadout.equip(load("res://data/weapons/%s.tres" % weapon_id))
	GameState.run_time = 187.4
	Progression.credits = 1280
	await _wait(1.0)
	# 任務列：最容易剩一兩個字換行的兩句目標。
	var row_top := 110.0
	for id: String in ["聽老K說需要什麼，再到浴室幫他。", "回櫃台看老K坐好了沒，陪他坐一會兒。"]:
		var row := QuestGuidance.ObjectiveRow.new()
		row.theme = UiKit.theme()
		row.custom_minimum_size = Vector2(QuestGuidance.TRACKER_WIDTH, 0)
		row.position = Vector2(424, row_top)
		row.label.text = UiKit.keep_tail(id)
		row.set_category("主線任務")
		level.hud.add_child(row)
		row_top += 84.0
	await _wait(0.3)
	await _capture("fonts_hud")
	level._inventory.open()
	await _wait(0.5)
	await _capture("fonts_bag")
	level._inventory.close()
	await _wait(0.4)
	level._pause_menu.open()
	await _wait(0.6)
	await _capture("fonts_pause")
	for page: String in ["quests", "region"]:
		level._pause_menu._open_navigation(page)
		await _wait(0.8)
		await _capture("fonts_" + page)
		level._pause_menu._navigation.queue_free()
		await _settle(2)
	level._pause_menu.close()


## 各介面畫面：主選單、難度、設定、圖鑑、暫停、背包各分頁、死亡、結算。
func _run_screens() -> void:
	var menu := MainMenu.new()
	add_child(menu)
	await _wait(1.2)
	await _capture("screens_menu")
	menu._open_difficulty()
	await _wait(0.9)
	await _capture("screens_difficulty")
	menu.queue_free()
	var settings := SettingsScreen.new()
	add_child(settings)
	await _wait(0.4)
	settings._set_status("音量：整體輸出大小，其他音量都依它換算")
	await _capture("screens_settings")
	settings.queue_free()
	var codex := CodexScreen.new()
	add_child(codex)
	await _wait(0.4)
	await _capture("screens_codex")
	codex.queue_free()

	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(LEVEL_PATH))
	add_child(level)
	await _settle(20)
	GameState.run_time = 187.4
	GameState.deaths = 3
	Progression.credits = 1280
	level._pause_menu.open()
	await _wait(0.6)
	await _capture("screens_pause")
	level._pause_menu.close()
	# 背包：每個分頁各拍一張（文字放大時檢查清單、細節與狀態列）。
	level._inventory.open()
	await _wait(0.5)
	for tab in level._inventory._pages.size():
		level._inventory.select_tab(tab)
		await _wait(0.35)
		await _capture("screens_inventory_%d" % tab)
	level._inventory.close()
	await _wait(0.4)
	# 走真正的死亡流程：主角倒下 → 結算 → 關卡自己開死亡畫面；背景的操作提示與教學看板依死亡狀態收起。
	level.player.health.kill(DamageInfo.create(99, Combat.Team.ENEMY, &"grunt_shot"))
	await _wait(Level.DEATH_SCREEN_DELAY + 0.2)
	var death: DeathScreen = null
	for child in level.get_children():
		if child is DeathScreen:
			death = child
	if death == null:
		push_warning("[screenshot] screens：這次死亡走特殊死亡場景，沒有出現死亡畫面")
	await _capture("screens_death_noise")
	await _wait(1.0)
	await _capture("screens_death")
	level.queue_free()
	await _settle(4)
	GameState.kills = 17
	GameState.finishers = 4
	var victory := VictoryScreen.new()
	victory.chapter = &"chapter_01"
	add_child(victory)
	await _wait(0.8)
	await _capture("screens_victory_partial")
	await _wait(2.0)
	await _capture("screens_victory")
	victory.queue_free()


## 真實流程：主選單 → 開始（掃描線）→ 關卡，確認轉場結束後遊戲恢復運作。
func _run_flow() -> void:
	Transition.instant = false
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await _settle(2)
	while Transition.is_active() or Engine.get_frames_drawn() < 20:
		await _settle(2)
	await _settle(10)
	main._on_start_requested(GameState.difficulties[1])
	await _wait(0.3)
	_capture("flow_scan_mid")
	await _wait(1.0)
	while Transition.is_active():
		await _settle(2)
	print("flow: paused=%s active=%s" % [get_tree().paused, Transition.is_active()])
	_capture("flow_level")
	main.queue_free()


## 六種轉場的中途畫面（固定在 55% 進度，蓋住與揭開各拍一張）。
func _run_transition() -> void:
	var menu := MainMenu.new()
	add_child(menu)
	await _settle(20)
	Transition.instant = false
	Transition._rect.visible = true
	for kind in Transition.Kind.values():
		Transition._configure(kind, Vector2(0.5, 0.55), true)
		Transition._set_progress(0.55, 0.37)
		if kind == Transition.Kind.GLITCH:
			Transition._show_caption("回溯 #3", 0.0)
			await _settle(12)
		await _settle(3)
		_capture("transition_%d_%s" % [kind, Transition.Kind.keys()[kind].to_lower()])
		if kind == Transition.Kind.GLITCH:
			Transition._show_caption("", 0.0)
			await _settle(12)
	Transition._show_caption("", 0.0)
	Transition._rect.visible = false
	menu.queue_free()


## 介面元件展示 + 各畫面截圖。
func _run_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := UiKit.full_rect_root(layer)
	var backdrop := ColorRect.new()
	backdrop.color = Palette.BG_FAR
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)
	var panel := UiPanel.new("元件展示")
	panel.position = Vector2(16, 12)
	panel.custom_minimum_size = Vector2(300, 0)
	root.add_child(panel)
	panel.body.add_child(UiKit.button("開始任務", Callable(), "以選擇的難度開始"))
	var disabled_button := UiKit.button("尚未解鎖", Callable(), "")
	disabled_button.disabled = true
	panel.body.add_child(disabled_button)
	panel.body.add_child(UiDivider.new())
	var bar := SegmentBar.new()
	bar.segments = 12
	panel.body.add_child(bar)
	var shield := SegmentBar.new()
	shield.color = Palette.MAGENTA
	shield.segments = 8
	panel.body.add_child(shield)
	shield.set_ratio(0.6)
	var check := CheckButton.new()
	check.text = "減少閃光"
	check.button_pressed = true
	panel.body.add_child(check)
	var slider := HSlider.new()
	slider.value = 60
	slider.custom_minimum_size = Vector2(200, 14)
	panel.body.add_child(slider)
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(300, 70)
	for tab_name in ["顯示", "音量", "操作"]:
		var tab_page := UiKit.label(tab_name + "頁內容", 11)
		tab_page.name = tab_name
		tabs.add_child(tab_page)
	root.add_child(tabs)
	tabs.position = Vector2(330, 12)
	var banner := UiBanner.new()
	root.add_child(banner)
	banner.position = Vector2(330, 160)
	banner.show_text("取得：醫療包", UiBanner.Kind.ITEM, 5.0)
	var warning := UiBanner.new()
	root.add_child(warning)
	warning.position = Vector2(330, 200)
	warning.show_text("警告：回收部接近", UiBanner.Kind.WARNING, 5.0)
	await _settle(4)
	bar.set_ratio(0.4)
	await _settle(30)
	_capture("ui_kit_showcase")
	layer.queue_free()
	await _settle(2)
	var menu := MainMenu.new()
	add_child(menu)
	await _settle(20)
	_capture("ui_main_menu")
	menu.queue_free()
	var settings := SettingsScreen.new()
	add_child(settings)
	await _settle(20)
	_capture("ui_settings")
	settings.queue_free()
	var codex := CodexScreen.new()
	add_child(codex)
	await _settle(20)
	_capture("ui_codex")
	codex.queue_free()


func _shoot_at(player: Player, position: Vector2, frames: int) -> void:
	player.global_position = position
	level_camera_snap()
	await _settle(15)
	Input.action_press(&"shoot")
	Input.action_press(&"move_right")
	await _settle(frames)
	Input.action_release(&"move_right")


func level_camera_snap() -> void:
	for node in get_tree().get_nodes_in_group(&"player"):
		var camera := get_viewport().get_camera_2d() as LevelCamera
		if camera != null:
			camera.snap_to_target()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _capture(file_name: String) -> void:
	if _gamepad and not InputBindings.using_gamepad:
		# 情境裡模擬的按鍵會把裝置切回鍵盤；拍照前換回手把，等提示重排。
		InputBindings._set_device(true, 0)
		await get_tree().process_frame
		await get_tree().process_frame
	var image := preload("res://tools/viewport_capture.gd").image(get_viewport())
	var path := _out_dir.path_join(file_name + ".png")
	var err := image.save_png(path)
	print("saved %s (%s) fps=%d" % [path, error_string(err), Engine.get_frames_per_second()])
