class_name AreaFilmSuite
extends EnemySuiteBase
## 第一次進新區域（NE-638）：大區短片只演一次、可以跳過、演完貨櫃就在關卡擺它的地方、鏡頭交還時不跳；
## 「減少動態」不走鏡頭；小區拉遠時玩家照常走。

const WAREHOUSE := "res://data/levels/ch1_warehouse.tres"
const STALL := "res://data/levels/ch1_stall.tres"
const LOADING := "res://data/levels/ch2_loading.tres"
const MARKET := "res://data/levels/ch2_market.tres"
const EDGE := "res://data/levels/ch3_glass_edge.tres"
const PUMP := "res://data/levels/ch3_pump.tres"
const GRAY := "res://data/levels/ch5_gray_path.tres"
const PLAZA := "res://data/levels/ch6_harbor_plaza.tres"
const STREET := "res://data/levels/ch1_street.tres"
const FACTORY := "res://data/levels/ch4_factory_loading.tres"
const HEAD_TOP := 12.0  ## 頭頂比頭的骨頭高多少
const BOX := &"dock_warehouse__closed_container"


var _drawn := -1


func run() -> void:
	AreaFilm.enabled = true
	_test_data()
	_test_curve()
	await _test_film()
	await _test_skip()
	await _test_other_door()
	await _test_story_takes_over()
	await _test_reduced()
	await _test_flood()
	await _test_market()
	await _test_lift()
	await _test_pump()
	await _test_arms()
	await _test_passage()
	await _test_tower()
	await _test_crash()
	await _test_glance()
	AreaFilm.enabled = false
	await _test_from_booth()


## 死掉以後從電話亭重來：短片留在地圖上的東西（會抓人的手臂）要照樣在，不然那一區的玩法就不見了。
func _test_from_booth() -> void:
	var data := load(FACTORY) as LevelData
	GameState.start_new_run(GameState.difficulties[1])
	GameState.set_flag(StringName(AreaFilm.SEEN % data.id))
	GameState.current_level_path = data.resource_path
	GameState.set_checkpoint(LevelBuilder.parse(data).checkpoints[0], {})
	var level := await spawn_level(data)
	await frames(4)
	check(level._from_checkpoint and level.has_node(^"FactoryArms"), "starting again at a booth, the arms are there")
	await end_level(level)


## 慢的機器一次會走好幾個物理格才畫一次；跟著畫面走的東西（手上的傘、肩上的人）只在剛畫完那一格量。
func _drew_since() -> bool:
	var now := Engine.get_process_frames()
	var fresh := now != _drawn
	_drawn = now
	return fresh


func _test_data() -> void:
	var bank: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/audio/sound_bank.json"))["sounds"]
	for file in DirAccess.get_files_at(AreaFilm.DIR):
		var id := file.get_basename()
		var spec := AreaFilm.read(AreaFilm.DIR + "/" + file)
		check(not spec.is_empty(), "%s loads" % id)
		check(GameState.flag_defaults.get(AreaFilm.SEEN % id) is bool, "%s: having seen it is a declared flag" % id)
		check(ResourceLoader.exists("res://data/levels/%s.tres" % id), "%s is a real area" % id)
		var sounds: Array = spec.get("sounds", []).duplicate()
		for actor: Dictionary in spec.get("actors", []):
			sounds.append_array(actor["part"].get("sounds", []))
			check(ResourceLoader.exists("res://data/enemies/%s.tres" % actor["enemy"]), "%s films a real enemy" % id)
		for row: Array in sounds:
			check(bank.has(row[1]), "%s uses a sound that exists: %s" % [id, row[1]])
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AreaFilm.DIR + "/ch1_warehouse.json"))
	for broken: Array in [["kind", "movie"], ["length", 90.0], ["camera", [[0.0, "rin"]]], ["sounds", [[2.0, "growl", 0.0], [1.0, "growl", 0.0]]], ["still", {}], ["slings", {"from": 9.0, "to": 0.0, "until": 1.0}], ["actors", [{"enemy": "watchdog", "at": 14.0, "part": {"kind": "cameo", "length": 5.0}}]]]:
		var bad := good.duplicate(true)
		bad[broken[0]] = broken[1]
		check(AreaFilm.problem_in(bad).contains(broken[0]), "a wrong %s is named: %s" % [broken[0], AreaFilm.problem_in(bad)])
	var adrift := good.duplicate(true)
	adrift["props"][0]["path"][-1][1] = 5.0
	check(AreaFilm.problem_in(adrift).contains("props"), "a prop has to end where the level puts it")
	var dry := good.duplicate(true)
	dry["flood"] = {"door": 20.0, "at": 9.0, "close": 3.0, "ground": 36.0}
	check(AreaFilm.problem_in(dry).contains("flood"), "the flood door cannot close before it opens")
	var unpaid := (JSON.parse_string(FileAccess.get_file_as_string(AreaFilm.DIR + "/ch2_market.json")) as Dictionary)
	unpaid["rent"]["stops"][0].erase("payer")
	check(AreaFilm.problem_in(unpaid).contains("rent"), "a stall where nobody pays is named")
	var still := (JSON.parse_string(FileAccess.get_file_as_string(AreaFilm.DIR + "/ch3_pump.json")) as Dictionary)
	still["pump"].erase("flag")
	check(AreaFilm.problem_in(still).contains("pump"), "a pump that nothing can turn on is named")
	check(AreaFilm.problem_in([]) != "", "a list is not a film")


func _test_curve() -> void:
	var rows := [[0.0, 0.0], [1.0, 10.0], [2.0, 10.0], [3.0, 40.0]]
	check(AreaFilm.sample(rows, 1, 1.0) == 10.0 and AreaFilm.sample(rows, 1, 9.0) == 40.0 and AreaFilm.sample(rows, 1, -1.0) == 0.0, "the curve passes through its rows and rests on the ends")
	check(is_equal_approx(AreaFilm.sample(rows, 1, 1.5), 10.0), "and never overshoots a flat stretch")


func _enter(path: String, portal: StringName) -> AreaFilm:
	GameState.start_new_run(GameState.difficulties[1])
	return await _enter_again(path, portal)


func _enter_again(path: String, portal: StringName) -> AreaFilm:
	GameState.pending_portal = portal
	level = await spawn_level(load(path) as LevelData)
	return level.get_node_or_null(^"AreaFilm") as AreaFilm


func _box_is_home() -> bool:
	var box := PropNode.find(level.get_tree(), BOX)
	return box != null and box.global_position.is_equal_approx(box.home) and box.rotation == 0.0


func _test_film() -> void:
	var film := await _enter(WAREHOUSE, &"wh_street")
	check(film != null, "the first visit to the warehouse plays its film")
	if film == null:
		return
	var player := level.player
	var stood := player.global_position.x
	var jump := 0.0
	var last := level.camera.get_screen_center_position()
	var dog_out := 0.0
	var tight := false
	var dog: Watchdog = null
	for node in level.get_tree().get_nodes_in_group(&"enemies"):
		if (node as Enemy).data.id == &"watchdog":
			dog = node
	var dog_home := dog.global_position.x
	check(not _box_is_home(), "the container starts up on the crane")
	var box := PropNode.find(level.get_tree(), BOX)
	var sling := PropNode.find(level.get_tree(), &"dock_warehouse__sling_lying")
	var pickups := level.find_children("*", "Pickup", true, false)
	check(not dog.shutter._drum_stands.visible, "the drum under the hanging door is out of the way of the container")
	check(not sling.visible, "the sling is still holding the container, not lying on its roof")
	check(not pickups.is_empty() and not pickups.any(func(item: Pickup) -> bool: return item.visible), "nothing to pick up lies about while it plays")
	var in_front := true
	var clear := INF
	var looked := false
	var under_it := false
	var marker := level.get_tree().get_first_node_in_group(LocationMarker.GROUP) as LocationMarker
	check(marker == null or not marker.left_side, "the place name is on the other side from her")
	var hint: CanvasItem = film._hint.get_child(1)
	check(not level.hud.visible and player.is_watching(), "nothing to press and no HUD while it plays")
	Input.action_press(&"move_right")
	for i in 1200:
		await physics_frames(1)
		if not is_instance_valid(film) or film._over:
			break
		jump = maxf(jump, level.camera.get_screen_center_position().distance_to(last))
		last = level.camera.get_screen_center_position()
		dog_out = maxf(dog_out, dog_home - dog.global_position.x)
		tight = tight or dog.chain.taut
		for node in level.get_tree().get_nodes_in_group(&"enemies"):
			var guard := node as Enemy
			if guard.data.id == &"sweeper" and film.time < 8.7 and absf(guard.global_position.x - box.to_global(box.data.size * 0.5).x) < box.data.size.x * 0.5:
				var under := box.to_local(guard.global_position)
				under_it = under_it or film.time > 8.4
				clear = minf(clear, guard.rig.bone(&"head").global_position.y - HEAD_TOP - box.to_global(Vector2(under.x, box.data.size.y)).y)
				looked = looked or guard.entrance != null and guard.entrance.is_cameo() and absf(guard.velocity.x) < 1.0
		in_front = in_front and box.z_index >= WorldLayers.FRONT_PROPS
		if i == 240:
			check(hint.modulate.a == 0.0, "the skip hint fades out after two seconds")
			var press := InputEventKey.new()
			press.pressed = true
			(hint.find_children("*", "SkipHint", true, false)[0] as SkipHint)._input(press)
		elif i == 250:
			check(hint.modulate.a == 1.0, "and any key brings it back")
	Input.action_release(&"move_right")
	check(not is_instance_valid(film) or film._over, "it ends by itself")
	check(absf(player.global_position.x - stood) < 1.0, "she stands still and watches")
	var spent := Time.get_ticks_usec()
	await physics_frames(2)
	spent = Time.get_ticks_usec() - spent
	check(jump < 24.0, "the camera never leaps (%.1f px in one frame)" % jump)
	check(level.camera.get_screen_center_position().distance_to(last) < 6.0 * maxf(1.0, spent / 50000.0), "and hands over without a jump")   # 電腦忙到一格拖很久時，鏡頭一次走完那段時間該走的路
	check(_box_is_home(), "the container stays where the level has it")
	check(in_front and box.z_index < WorldLayers.FRONT_PROPS, "it passes in front of everyone, and only then goes back behind them")
	check(clear > 0.0 and clear < 40.0, "the container never touches the guards it passes over (%.1f px)" % clear)
	check(not under_it, "nobody stands where it comes down")
	check(looked, "they stop and look up while it goes by")
	check(sling.visible and pickups.all(func(item: Variant) -> bool: return not is_instance_valid(item) or (item as Pickup).visible), "the sling lies on its roof and the pickups are back")
	check(dog.shutter._drum_stands.visible, "the drum stands under the hanging door again")
	check(Lamp.flicker_hold < 0.0, "the bad lamps flicker again")
	check(level.hud.visible and not player.is_watching(), "control comes back at once")
	check(tight and dog_out > 100.0 and absf(dog.global_position.x - dog_home) < 1.0, "the dog ran to the end of its chain and went back (%.0f)" % dog_out)
	check(dog.fsm.is_in(&"dormant") and dog.entrance == null and not EnemyEntrance.seen(&"watchdog"), "and still sleeps until she meets it")
	check(player.health.current == player.health.max_health, "nobody got hurt")
	await end_level(level)
	check(AreaFilm.seen(&"ch1_warehouse"), "the save remembers it")
	film = await _enter_again(WAREHOUSE, &"wh_street")
	check(film == null and _box_is_home(), "coming back plays nothing, the container is there")
	await end_level(level)


func _test_skip() -> void:
	var film := await _enter(WAREHOUSE, &"wh_street")
	await physics_frames(150)
	var press := InputEventAction.new()
	press.action = &"ui_cancel"
	press.pressed = true
	film._input(press)
	check(film._over and _box_is_home(), "skipping puts everything in place")
	check(not level.player.is_watching() and level.hud.visible, "and gives control back at once")
	await physics_frames(3)
	check(level.camera.global_position.distance_to(level.camera.rest_point()) < 40.0, "the camera is back behind her")
	await frames(2)
	var marker := level.get_tree().get_first_node_in_group(LocationMarker.GROUP) as LocationMarker
	check(marker != null and not marker.screen_rect().intersects(HudInstruments.WEAPON_AREA), "the place name leaves the corner the ammunition comes back to")
	await end_level(level)


## 第一次進來、但走的不是會演短片的那扇門：儀表一直都在，地名不能放右下角。
func _test_other_door() -> void:
	var film := await _enter("res://data/levels/ch6_harbor_plaza.tres", &"plaza_overpass")
	await frames(2)
	var marker := level.get_tree().get_first_node_in_group(LocationMarker.GROUP) as LocationMarker
	check(film == null and marker != null and marker.left_side, "without the film the place name keeps to its own corner")
	await end_level(level)


func _test_story_takes_over() -> void:
	var film := await _enter(WAREHOUSE, &"wh_street")
	await physics_frames(20)
	EventBus.cinematic_started.emit()
	check(film._over and not level.player.is_watching(), "a story scene takes the stage back")
	await end_level(level)


func _test_reduced() -> void:
	Settings.set_reduce_ui_motion(true)
	var film := await _enter(WAREHOUSE, &"wh_street")
	var spots := {}
	var clearest := 1.0
	for i in 900:
		await physics_frames(1)
		if not is_instance_valid(film) or film._over:
			break
		spots[level.camera.global_position.snappedf(0.5)] = true
		clearest = minf(clearest, film._cover.color.a)
	check(clearest == 0.0, "the black cover opens fully and never brightens the picture (%.2f)" % clearest)
	check(spots.size() == 1, "with reduced motion the camera stays on one spot (%d)" % spots.size())
	check(_box_is_home(), "and the container still lands")
	await end_level(level)
	check(await _enter(STALL, _first_portal(STALL)) == null, "a small area does not pull the view back either")
	await end_level(level)
	Settings.set_reduce_ui_motion(false)


## 水把門衝開、退掉；跳過或再來一次，地上都是同一批紙箱，門是關的，水不留著。
func _test_flood() -> void:
	var film := await _enter(LOADING, &"loading_market")
	check(film != null, "the first visit to the loading yard plays its film")
	if film == null:
		return
	var flood := level.get_node_or_null(^"FilmFlood") as FilmFlood
	check(flood != null and flood._doors != null, "the big door on the wall is the one that opens")
	var health := level.player.health.current
	var widest := 0.0
	var wet := 0.0
	var dry_feet := true
	for i in 1200:
		await physics_frames(1)
		if not is_instance_valid(film) or film._over:
			break
		widest = maxf(widest, flood.opened())
		wet = maxf(wet, flood._water.depth_at(flood._middle))
		dry_feet = dry_feet and flood._water.depth_at(level.player.global_position.x) <= 0.0
	check(widest >= 1.0 and wet > 20.0, "the door flies open and the water comes out (%.2f, %.0f px)" % [widest, wet])
	check(dry_feet, "it runs out before it reaches her")
	var deep := flood._water.depth_at(flood._middle + 200.0)
	check(deep > 1.0 and deep < 5.0 and level.player.health.current == health, "a thin sheet of water stays and nobody got hurt (%.1f px)" % deep)
	check(flood._plate == level._back_wall.plate and flood._plate != null, "the door that slides is the one painted on the wall")
	var left := flood.resting_places()
	check(left.size() == FilmFlood.STAY, "the cartons stay on the ground")
	await end_level(level)
	film = await _enter_again(LOADING, &"loading_market")
	flood = level.get_node_or_null(^"FilmFlood") as FilmFlood
	check(film == null and flood != null and flood.resting_places() == left and is_equal_approx(flood._water.depth_at(flood._middle + 200.0), deep), "coming back, the same cartons and the same water are there")
	Input.action_press(&"move_right")
	var waded := false
	for i in 150:
		await physics_frames(1)
		waded = waded or flood._wading and level.player.surface_override == &"wet"
	check(waded and level.player.velocity.x > level.player.tuning.run_speed * 0.8, "she runs through it at full speed, her steps sound wet")
	Input.action_release(&"move_right")
	await physics_frames(60)
	var strayed := 0.0
	for carton in flood._cartons:
		strayed = maxf(strayed, absf(float(carton["to"]) - float(carton["home"])))
	check(strayed > 1.0 and strayed < FilmFlood.STRAY * 2.0, "running through them kicks them a little (%.0f px)" % strayed)
	await end_level(level)
	film = await _enter(LOADING, &"loading_market")
	await physics_frames(260)
	var press := InputEventAction.new()
	press.action = &"ui_cancel"
	press.pressed = true
	film._input(press)
	flood = level.get_node_or_null(^"FilmFlood") as FilmFlood
	check(film._over and flood.resting_places() == left and is_equal_approx(flood._water.depth_at(flood._middle + 200.0), deep), "skipping in the middle of the wave leaves the same")
	await end_level(level)


## 攤子一間一間亮；收帳人每一間都拿到錢、記完帳、走開，那一間才暗。演完和跳過都回到平常。
func _test_market() -> void:
	var film := await _enter(MARKET, &"market_gate")
	check(film != null and film._rent != null, "the first visit to the market plays its film")
	if film == null or film._rent == null:
		return
	var rent := film._rent
	var walker := rent._npc
	var home := rent._home
	var stops: Array = rent._film["stops"]
	var lit := {}
	var paid := {}
	var early := ""
	for i in 1700:
		await physics_frames(1)
		if not is_instance_valid(film) or film._over:
			break
		for shop: Dictionary in film._shops._shops:
			if not lit.has(shop["at"]) and film._shops.lit(shop) >= 1.0:
				lit[shop["at"]] = film.time
		for n in stops.size():
			var held: Dictionary = rent._held.get(rent._money(n), {})
			if held.get("who") == walker:
				paid[n] = true
			for shop: Dictionary in film._shops._shops:
				if shop["at"] == stops[n]["shop"] and shop["dark"] < INF and not paid.has(n):
					early = "shop %d" % shop["at"]
	var times := lit.values()
	var steps := range(1, times.size()).map(func(n: int) -> float: return times[n] - times[n - 1])
	check(lit.size() == stops.size() and lit.keys() == _sorted(lit.keys()) and steps.min() > 0.4, "the shops light up one after another, left to right (%s)" % [times])
	check(paid.size() == stops.size() and early == "", "he is paid at all %d stalls before each goes dark (%d, %s)" % [stops.size(), paid.size(), early])
	check(not is_instance_valid(rent) or rent._darkened == stops.size(), "every stall has gone dark by the end")
	await physics_frames(3)
	check(is_instance_valid(walker) and is_equal_approx(walker.global_position.x, home) and not walker.occupied, "he ends up where the map has him")
	check(level.find_child("FilmRent", true, false) == null and level.get_tree().get_nodes_in_group(NpcActor.GROUP).all(func(who: NpcActor) -> bool: return not String(who.data.id).begins_with("film_") or who.is_queued_for_deletion()), "nothing made for the film is left")
	await end_level(level)
	film = await _enter(MARKET, &"market_gate")
	await physics_frames(500)
	walker = film._rent._npc
	home = film._rent._home
	var press := InputEventAction.new()
	press.action = &"ui_cancel"
	press.pressed = true
	film._input(press)
	await physics_frames(30)
	check((not is_instance_valid(film) or film._over) and is_equal_approx(walker.global_position.x, home) and not walker.occupied, "skipping halfway puts him back too")
	await end_level(level)


func _sorted(list: Array) -> Array:
	var copy := list.duplicate()
	copy.sort()
	return copy


## 電梯穿過雲上來：只有搭電梯進來才演；演完、跳過，關卡的燈、鏡頭邊界與她身上的顏色都回到平常。
func _test_lift() -> void:
	check(await _enter(EDGE, &"edge_show") == null, "coming in by another door there is no lift ride")
	await end_level(level)
	var film := await _enter(EDGE, &"edge_lift")
	check(film != null and film._lift != null, "the first lift ride up to the glass edge is shown")
	if film == null or film._lift == null:
		return
	var lift := film._lift
	var entry := level.portal(&"edge_lift")
	check(lift.drop() > 500.0 and not level.camera.limit_enabled and entry.door_openness() == 0.0, "the ride starts far below the level, its door shut")
	var last := lift.drop()
	var steady := true
	var met := false
	var toward_sun := true
	var highest := 0.0
	var dark := true
	var spill := true
	var tucked := true
	for i in 1300:
		await physics_frames(1)
		if not is_instance_valid(film) or film._over:
			break
		highest = maxf(highest, lift._through())
		steady = steady and lift.drop() <= last and last - lift.drop() < 12.0 and (lift.drop() == 0.0 or is_equal_approx(level.player._visual.position.y, lift.drop()))
		last = lift.drop()
		toward_sun = toward_sun and level.player.facing > 0
		var share := _light_share(level.player)
		tucked = tucked and (entry.door_openness() == 0.0 or entry.door_openness() > 0.9 or level.player.global_position.y + level.player._visual.position.y < entry.sill_y())
		if entry.door_openness() == 0.0:
			dark = dark and share == 0.0 and not entry.state_marks()["lamp_leak"]
		elif lift._arrived:
			spill = spill and absf(share - entry.door_openness()) < 0.15
		met = met or (last == 0.0 and entry.door_openness() > 0.9)
	check(highest >= 1.0, "it comes out above the clouds")
	check(toward_sun, "she looks out at the city and the sun, never at the wall")
	check(steady and met, "one ride all the way up: nothing jumps, and the door opens once it has stopped")
	check(dark, "nothing she carries shines or casts a shadow through the shut lift door")
	check(tucked, "her glowing soles stay behind the door leaves while they part")
	check(spill, "her light comes out only as far as the door has opened")
	_check_after_ride("after the ride")
	await end_level(level)
	film = await _enter(EDGE, &"edge_lift")
	await physics_frames(200)
	film.finish()
	_check_after_ride("skipped in the rain")
	await end_level(level)


## 泵室的水與葉輪平常就在；短片把水抽掉又灌回來，演完、跳過都是滿的，轉過排水輪才真的退下去。
func _test_pump() -> void:
	var film := await _enter(PUMP, &"pump_plaza")
	var sump := level.get_node_or_null(^"PumpSump") as PumpSump
	check(film != null and sump != null, "the first visit to the pump room plays its film")
	if film == null or sump == null:
		return
	var full := sump.surface_y()
	var health := level.player.health.current
	var lowest := full
	var fastest := 0.0
	for i in 1300:
		await physics_frames(1)
		if not is_instance_valid(film) or film._over:
			break
		lowest = maxf(lowest, sump.surface_y())
		fastest = maxf(fastest, sump._speed)
	check(lowest > full + 32.0 and fastest > 1.0, "the wheel turns and the whole sump drops (%.0f px, %.1f turns a second)" % [lowest - full, fastest])
	check(is_equal_approx(sump.surface_y(), full) and sump._speed == 0.0 and level.player.health.current == health, "the water is back, the wheel stands still and nobody got hurt")
	await end_level(level)
	film = await _enter_again(PUMP, &"pump_plaza")
	sump = level.get_node_or_null(^"PumpSump") as PumpSump
	check(film == null and sump != null and is_equal_approx(sump.surface_y(), full), "coming back, the sump is full and there is no film")
	GameState.set_flag(&"ch3_pump_low")
	await frames(400)
	check(is_equal_approx(sump.surface_y(), float(sump._spec["low"]) * PumpSump.TILE) and sump._speed == 0.0, "turning the drain wheel lets the water down and the pump stops again (%.0f)" % sump.surface_y())
	await end_level(level)
	film = await _enter(PUMP, &"pump_plaza")
	await physics_frames(420)
	film.finish()
	sump = level.get_node_or_null(^"PumpSump") as PumpSump
	check(is_equal_approx(sump.surface_y(), full) and sump._speed == 0.0 and level.find_children("PumpSump*", "PumpSump", true, false).size() == 1, "skipping with the sump half empty leaves it full")
	await end_level(level)


## 舊廠的機械臂平常就掛著：短片裡燈從左亮到右、手臂跟著醒，一起看她；演完燈全亮，走過去頭會跟著轉，開槍會縮。
func _test_arms() -> void:
	var film := await _enter(FACTORY, &"loading_approach")
	var arms := level.get_node_or_null(^"FactoryArms") as FactoryArms
	check(film != null and arms != null and arms._arms.size() >= 24, "the first visit to the factory wakes a room full of arms")
	if film == null or arms == null:
		return
	check(arms._lamps.all(func(lamp: Lamp) -> bool: return lamp.dimmer == 0.0), "it starts in the dark")
	var in_order := true
	var watching := false
	for i in 1300:
		await physics_frames(1)
		if not is_instance_valid(film) or film._over:
			break
		for a in arms._lamps:
			for b in arms._lamps:
				in_order = in_order and (a.position.x >= b.position.x or a.dimmer >= b.dimmer)
		if film.time > 8.6 and film.time < 8.7:
			watching = arms._arms.all(func(arm: Dictionary) -> bool: return signf(arm["pose"].z) == signf(level.player.global_position.x - arm["at"].x))
	check(in_order, "the lamps come on from the door inwards")
	check(watching, "and then every head is turned to her")
	check(arms._lamps.all(func(lamp: Lamp) -> bool: return lamp.dimmer == 1.0) and not arms._beam.visible, "afterwards the lights stay on and nobody scans her")
	# 演完只剩會抓人的那兩支會動（NE-707）：看不見的地方少掉一半，留下的關燈、不跟著她轉頭。
	level.player.global_position.x = 41.0 * 16.0
	_idle(arms, 240)
	arms._clear_spares()
	var left := arms._arms.filter(func(each: Dictionary) -> bool: return not each["gone"])
	check(left.size() < arms._arms.size() and left.all(func(each: Dictionary) -> bool: return each["eye"] == 0.0), "afterwards there are fewer arms, all with their lights off (%d of %d)" % [left.size(), arms._arms.size()])
	var arm: Dictionary = left.filter(func(each: Dictionary) -> bool: return each["at"].x > level.player.global_position.x + 60.0)[0]
	level.player.global_position.x = arm["at"].x - 90.0
	_idle(arms, 60)
	var before := float(arm["pose"].z)
	level.player.global_position.x = arm["at"].x + 90.0
	_idle(arms, 60)
	check(absf(before - float(arm["pose"].z)) < 0.2, "walking past, the head stays where it is (%.2f, %.2f)" % [before, arm["pose"].z])
	var calm: Vector3 = arm["pose"]
	EventBus.player_shot.emit(level.player.global_position)
	_idle(arms, 6)
	check(calm.distance_to(arm["pose"]) > 0.1, "a shot makes it flinch")
	await end_level(level)
	film = await _enter(FACTORY, &"loading_approach")
	arms = level.get_node_or_null(^"FactoryArms") as FactoryArms
	await physics_frames(120)
	film.finish()
	check(arms._lamps.all(func(lamp: Lamp) -> bool: return lamp.dimmer == 1.0), "skipping in the dark puts the lights on")
	await end_level(level)


## 沒有畫面的測試裡沒有東西算在畫面內，直接推動平常的動作。
func _idle(arms: FactoryArms, steps: int) -> void:
	for i in steps:
		for bay in arms._bays:
			arms._move(bay, 1.0 / 60.0)


## 港區廣場：喇叭本來沒電，閃電打中塔之後遠的先亮、廣場最後亮；念到一半斷掉。隊伍轉身看，手上的傘跟著手；平常打雷也會打在塔上。
## 收帳的卡車撞穿攤子（港區街道）：車到了才壞、東西都停在地上、演完是壞的、再走進來也是壞的。
func _test_crash() -> void:
	var good: Dictionary = AreaFilm.read(AreaFilm.DIR + "/ch1_street.json")["crash"]
	for broken: Array in [["truck", [[3.0, 9.0], [2.0, 4.0]]], ["stalls", [{"art": "nothing", "col": 3.0, "wide": 9.0}]], ["sign", 999.0], ["pieces", [{"part": "nothing"}]]]:
		var bad := good.duplicate(true)
		bad[broken[0]] = broken[1]
		check(StreetCrash.problem_in(bad).contains(broken[0]), "a wrong %s is named: %s" % [broken[0], StreetCrash.problem_in(bad)])
	var film := await _enter(STREET, &"street_home")
	var crash := level.get_node_or_null(^"StreetCrash") as StreetCrash
	check(film != null and crash != null, "the first visit to the street has the stalls")
	if film == null or crash == null:
		return
	await physics_frames(5)
	check(crash._stalls.all(func(stall: Dictionary) -> bool: return not crash._broken(stall)) and crash.sign_power() == 1.0, "the stalls stand and the sign is lit before the truck comes")
	var in_time := true
	var tucked := 0.0
	var early := false
	for i in 1300:
		await physics_frames(1)
		if not is_instance_valid(film) or film._over:
			break
		tucked = maxf(tucked, level.player.buffeted.y)
		early = early or level.player.buffeted != Vector2.ZERO and crash.truck_at(crash._time) > level.player.global_position.x + StreetCrash.BUFFET.x
		for stall in crash._stalls:
			var edge: float = stall["x"] + float(stall["wide"]) * 0.5
			var ahead := crash.truck_at(crash._time) - edge
			in_time = in_time and (absf(ahead) < 6.0 or crash._broken(stall) == (ahead < 0.0))
	check(in_time, "each stall breaks when the bumper reaches it")
	check(tucked == 1.0 and not early and level.player.buffeted == Vector2.ZERO, "she shrinks back as the truck goes past, not before, and stands up again after")
	_check_wreck(crash, "after the film")
	check(crash._truck == null or not is_instance_valid(crash._truck) or crash._truck.is_queued_for_deletion(), "the truck is gone")
	var shoe: Dictionary = crash._pieces.filter(func(piece: Dictionary) -> bool: return piece.get("kick", false))[0]
	var before: float = shoe["end"]
	level.player.global_position = Vector2(before - 3.0, crash._road)
	level.player.velocity = Vector2(140.0, 0.0)
	crash._kick(level.player, 0.016)
	var kicked := level.player.is_on_floor()
	await physics_frames(20)
	check(not kicked or float(shoe["end"]) > before, "a small thing on the ground is kicked along")
	await end_level(level)
	film = await _enter_again(STREET, &"street_home")
	crash = level.get_node_or_null(^"StreetCrash") as StreetCrash
	check(film == null and crash != null, "on a later visit the film does not play again")
	if crash != null:
		_check_wreck(crash, "on a later visit")
	await end_level(level)


func _check_wreck(crash: StreetCrash, when: String) -> void:
	check(crash._stalls.all(func(stall: Dictionary) -> bool: return crash._broken(stall)), "the stalls are wrecked %s" % when)
	var worst := 0.0
	for piece in crash._pieces:
		var there := crash._place(piece)
		var size: Vector2 = piece["size"]
		var half := (absf(cos(there[1])) * size.y + absf(sin(there[1])) * size.x) * 0.5
		if not piece.has("rest"):
			worst = maxf(worst, absf(crash._road - (there[0] as Vector2).y - half))
	check(worst < 1.0, "everything lies on the ground %s (%.1f px)" % [when, worst])
	check(crash.sign_power() == 0.0, "the sign is dark %s" % when)


func _test_tower() -> void:
	var film := await _enter(PLAZA, &"plaza_phone")
	var tower := level.get_node_or_null(^"StationTower") as StationTower
	check(film != null and tower != null and is_instance_valid(tower._tower_lamps), "the first visit to the plaza has the tower and its speakers")
	if film == null or tower == null:
		return
	await physics_frames(5)
	check(tower._lamps.all(func(lamp: Dictionary) -> bool: return tower._power(lamp) == 0.0), "the speakers start without power")
	var line: Array = film._people.map(func(person: Dictionary) -> NpcActor: return person["actor"])
	var outward := true
	var struck := false
	var worst := 0.0
	var turned := false
	for i in 1300:
		await physics_frames(1)
		if not is_instance_valid(film) or film._over:
			break
		struck = struck or tower._struck >= 0.0
		for j in range(1, tower._lamps.size()):
			outward = outward and (film.time > tower._spec["cut"] or tower._power(tower._lamps[j - 1]) >= tower._power(tower._lamps[j]))
		if film.time > 11.5 and film.time < 12.0:
			turned = line.all(func(npc: NpcActor) -> bool: return npc.facing_now() == 1)
		var drawn := _drew_since()
		for npc: NpcActor in line:
			var held := npc._actor.get_node_or_null(^"Held_front") as Node2D
			if drawn and held != null and film.time > 8.0:
				worst = maxf(worst, held.global_position.distance_to(npc.palm(&"front")))
	check(line.size() == 5 and struck and turned, "lightning hits the tower and all five in the queue turn to the speaker")
	check(outward, "the power reaches the far speakers first and the plaza last")
	check(worst < 1.0, "the umbrella and the coat stay in the hand while turning (%.1f px)" % worst)
	check(line.all(func(npc: NpcActor) -> bool: return npc.facing_now() == -1), "afterwards the queue faces the kiosk again")
	check(tower._lamps.all(func(lamp: Dictionary) -> bool: return tower._power(lamp) == 1.0) and tower._tower_lamps.modulate.a == 1.0, "and the speakers have power")
	tower.strike()
	check(tower._struck >= 0.0 and not tower._branches.is_empty(), "later lightning can hit the tower again")
	await end_level(level)


## 灰道：從第一格起燈就全關著，前面的人肩上都有人，最後一個空著手停下來，把燈籠掛上鐵柵；燈籠之後一直在，隔一陣子有一個人走過去。
func _test_passage() -> void:
	var film := await _enter(GRAY, &"gray_archive")
	var passage := level.get_node_or_null(^"GrayPassage") as GrayPassage
	check(film != null and passage != null, "the first visit to the gray road shows the passage behind the bars")
	if film == null or passage == null:
		return
	await physics_frames(5)
	check(passage._row.size() == GrayPassage.CARRIERS + 1 and passage._row.slice(0, -1).all(func(one: Dictionary) -> bool: return one["rider"] != null) and passage._row[-1]["rider"] == null, "everyone carries someone, except the last")
	check(not passage._lantern.visible, "the lantern is not on the bars yet")
	var lit := func() -> float: return passage._sensors._lamps.map(func(lamp: Lamp) -> float: return lamp.dimmer).max()
	var brightest: float = lit.call()
	var under := true
	var quiet := false
	var stopped := false
	var off_shoulder := 0.0
	for i in 1300:
		await physics_frames(1)
		if not is_instance_valid(film) or film._over:
			break
		brightest = maxf(brightest, lit.call())
		quiet = quiet or Music.current_cue() == &""
		stopped = stopped or passage._row[-1].has("stopped") and not passage._hung
		var drawn := _drew_since()
		for one in passage._row:
			var rider: CharacterRig = one["rider"]
			if drawn and rider != null and rider.visible and film.time > 3.0:
				off_shoulder = maxf(off_shoulder, rider.bone(&"hip").global_position.distance_to((one["porter"] as HaulPorter).shoulder()))
				under = under and _far_arm_is_under(one["porter"], rider)
	check(brightest == 0.0 and quiet, "every lamp is off from the first frame to the last, and there is no music")
	check(under, "the far arm of the one carrying is behind the one carried, and his body and near arm are in front")
	check(off_shoulder < 1.0, "the ones being carried stay on the shoulder (%.1f px)" % off_shoulder)
	check(stopped and passage._lantern.visible, "the last one stops and leaves his lantern on the bars")
	check(passage._row.is_empty() and lit.call() == 0.0 and Music.current_cue() != &"", "afterwards the music is back, the row is gone and only the lantern is lit (%d in the row, %s, %s)" % [passage._row.size(), passage._sensors._levels, Music.current_cue()])
	var near: Lamp = passage._sensors._lamps.reduce(func(a: Lamp, b: Lamp) -> Lamp: return a if a.global_position.x < b.global_position.x else b)
	level.player.global_position.x = near.global_position.x - 30.0
	await physics_frames(20)
	check(near.dimmer == 1.0 and passage._sensors._lamps.all(func(lamp: Lamp) -> bool: return lamp == near or lamp.dimmer == 0.0), "the lamp she walks up to comes on, the ones further on stay off (%s)" % [passage._sensors._levels])
	level.player.global_position.x = near.global_position.x + 130.0
	await physics_frames(60 * 7)
	check(is_equal_approx(near.dimmer, SensorLamps.LOW), "behind her it sinks to a low light, not to black")
	EventBus.player_shot.emit(passage._lantern.global_position + Vector2(60.0, 0.0))
	await physics_frames(12)
	check(absf(passage._swing) > 0.01, "a shot makes the lantern swing")
	await end_level(level)
	film = await _enter(GRAY, &"gray_phone")
	passage = level.get_node_or_null(^"GrayPassage") as GrayPassage
	check(film == null and passage != null and passage._lantern.visible, "coming back, the lantern is still there and nothing plays")
	check(passage._sensors._lamps.all(func(lamp: Lamp) -> bool: return lamp.dimmer > SensorLamps.LOW - 0.01), "on a later visit the lamps wait at their low light")
	passage._add_walker(GrayPassage.COAT, GrayPassage.PEOPLE[0], 0.0)
	passage._place(passage._row[0], 13.0 * 16.0, true)
	for i in 400:
		if passage._row.is_empty():
			break
		await physics_frames(1)
	check(passage._row.is_empty(), "now and then one of them walks past and is gone again")
	await end_level(level)


func _far_arm_is_under(porter: HaulPorter, rider: CharacterRig) -> bool:
	var low := INF
	var high := -INF
	for row: Array in rider.body_items():
		low = minf(low, rider.z_index + (row[0] as CanvasItem).z_index)
		high = maxf(high, rider.z_index + (row[0] as CanvasItem).z_index)
	for row: Array in porter.actor.rig.body_items():
		var z := porter.z_index + (row[0] as CanvasItem).z_index
		if String(row[1]) in ["arm_back_upper", "arm_back_lower", "hand_back"]:
			if z >= low:
				return false
		elif z <= high:
			return false
	return true


## 她身上所有光與影子裡透得最多的那一個（0～1）；各走各的就回傳 -1。
func _light_share(player: Player) -> float:
	var weapon := player.loadout.active_weapon()
	var shares: Array[float] = [player._light.color.b / Palette.CYAN.b, player._contact_shadow.self_modulate.a, player._visual._blade_light.share, player._weapon_light.share]
	if weapon != null and weapon.has_light():
		shares.append(player._weapon_light._light.color.g / weapon.light_color.g)
	for share in shares:
		if absf(share - shares[0]) > 0.01:
			return -1.0
	return shares[0]


func _check_after_ride(when: String) -> void:
	check(is_equal_approx(_light_share(level.player), 1.0) and level.player._visual.visibility_layer & WallShadows.CASTER_LAYER != 0, "%s, her light and shadow are back to normal" % when)
	var key := level._lighting.key_light
	check(level.camera.limit_enabled and level.player.modulate == Color.WHITE and not level.player.gun_lowered and level.player._visual.position.y == 0.0 and level.player.z_index == WorldLayers.PLAYER_Z, "%s, camera, colours and gun are back to normal" % when)
	check(not is_instance_valid(key) or key.modulate.a == 1.0, "%s, the sun of the level shines" % when)


func _first_portal(path: String) -> StringName:
	for resource: Resource in (load(path) as LevelData).legend.values():
		if resource is PortalData:
			return (resource as PortalData).id
	return &""


func _test_glance() -> void:
	var film := await _enter(STALL, _first_portal(STALL))
	check(film != null, "the first visit to a small area looks at the whole place")
	if film == null:
		return
	var widest := 1.0
	var start := level.player.global_position.x
	var way := &"move_right" if level.player.facing > 0 else &"move_left"
	Input.action_press(way)
	var seconds := 0.0
	while is_instance_valid(film) and seconds < 8.0:
		await physics_frames(1)
		seconds += 1.0 / 60.0
		widest = minf(widest, level.camera.zoom.x / level.camera.tuning.zoom)
	Input.action_release(way)
	check(absf(level.player.global_position.x - start) > 30.0, "she keeps walking meanwhile")
	check(widest < 0.8, "the view opens up (%.2f)" % widest)
	check(seconds > 3.0 and seconds < 4.2, "for three to four seconds (%.1f)" % seconds)
	await physics_frames(5)
	check(level.camera.zoom.x / level.camera.tuning.zoom > 0.98, "and is back to normal after")
	await end_level(level)
