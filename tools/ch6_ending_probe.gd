extends "res://tools/ch6_lamp_bed_probe.gd"
## ST-72: chapter six from the names film in the yard (6.07) to the last booth (6.12) in one save, through Main, nothing set in between.
## After every result the run goes back to the main menu and continues, and exactly one main goal must be showing until the chapter ends.
## The interrupted run plays with "skip cutscenes" turned on; --keep-line watches everything.
## At the end every finished cutscene of the chapter is replayed and must change nothing that is saved.
## --mode=write, then --mode=continue in a second process with the same --save-dir.

const RAIN := &"ch6_ali_rain_arrival_resolved"
const BOOTH_LEVEL := PHONE_ALLEY
const STUDIO := "res://data/levels/ch6_recording_booth.tres"
const HAT_ASKED := &"ch6_su_hat_asked"
const HAT_FOUND := &"ch6_su_hat_found"
const HAT_TOLD := &"ch6_su_hat_told"
const HAT_SU := &"ch6_su_hat"
const REGISTER := &"ch6_ward_register"
const CARD_SEEN := &"ch6_unmooring_card_seen"


func _ready() -> void:
	Settings.use_storage("user://ch6-ending-probe-settings.cfg")
	super._ready()


func _write() -> void:
	Settings.set_skip_cutscenes(not _keep)
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in [REQUESTED, APPROACHED, GAUGE, DIVERTED, DRAINED, POWERED, MET, TRIAL, DECIDED, ROOF]:
		GameState.set_flag(flag)
	GameState.set_flag(RELAYED, not _keep)
	GameState.set_flag(RAIN, not _keep)
	GameState.set_flag(&"ch6_roof_end", "refused")
	_finish_chapter_five()
	for flag: StringName in [ANSWERED, ARRIVED]:   # 第五章的任務清單也讀這兩個，還沒發生
		GameState.world_flags.erase(String(flag))
	StoryItems.acquire(ORIGINAL)
	Progression.credits = PRICE + 250
	var store := _main.get("_run_store") as RunSaveStore
	_check(store.write(RunSnapshot.capture(YARD, {"position": [START.x, START.y], "health": 4, "world": {}, "loadout": {}}), true),
			"prepared a test save in the yard, down from the roof")
	if not await _resume_to(YARD):
		return
	await _drive([], func() -> bool: return GameState.has_flag(SETTLED))
	_check_done([SETTLED])
	if not await _portal(&"relay_overpass", OVERPASS) or not await _portal(&"overpass_plaza", PLAZA):
		return
	await _service(INTERCOM)
	await _service(WOMAN)
	if not await _reload(PLAZA):
		return
	_check_next("ch6_booth_call")
	if not await _portal(&"plaza_phone", BOOTH_LEVEL):
		return
	await _service(BOOTH, ["answer"], &"", BOOTH_OFFSET)
	_check_done([ANSWERED])
	if not await _reload(BOOTH_LEVEL):
		return
	_check_next("ch6_go_home")
	if not await _portal(&"phone_plaza", PLAZA) or not await _portal(&"plaza_pawnshop", NIGHT_SHOP):
		return
	_check_done([ARRIVED])
	_check_next("ch6_bath_care")
	await _service(&"ch6_old_k_shop")
	if not await _portal(&"pawnshop_bath", BATH):
		return
	await _service(&"ch6_bath_stool")
	await _service(&"ch6_bath_rack")
	await _walk_in(&"ch6_old_k_bath")
	if not await _reload(BATH):
		return
	_check_next("ch6_bath_care")
	await _service(&"ch6_old_k_bath", ["care"])
	_check_done([CARED])
	if not await _portal(&"bath_pawnshop", NIGHT_SHOP) or not await _reload(NIGHT_SHOP):
		return
	_check_next("ch6_counter_care")
	await _service(AFTER, ["look"])
	_check_done([SEATED])
	await _drive([], func() -> bool: return GameState.has_flag(CARD_SEEN))   # 結尾和章末畫面接著播
	await _settle(30)
	_check(_controls_back(), "after the last shot the player walks again")
	if not await _reload(NIGHT_SHOP):
		return
	_check_next("")
	await _seated_only_now()
	if not await _portal(&"pawnshop_plaza", PLAZA):
		return
	await _drive([], func() -> bool: return GameState.has_flag(CONNECTED))
	_check_done([CONNECTED])
	_check_booth_goal("active")
	if not await _to_yard():
		return
	await _service(BOOTH_PHONE)
	_check_done([REGISTERED])
	_check_booth_goal("completed")
	await _dial()
	if not await _ask_about_hat():
		return
	if not await _travel_to(PHONE_ALLEY, HERE) or not await _travel_to(NIGHT_WARD, TO_WARD):
		return
	await _ward()
	await _service(REGISTER)
	_check_done([HAT_FOUND])
	_check(_played.has("ch6_t_register_search_%s" % ("scarf" if _keep else "plain")), "she knows the bed number only if she has seen the scarf")
	if not await _travel_to(PHONE_ALLEY, TO_ALLEY) or not await _tell_su() or not await _travel_to(PHONE_ALLEY, HERE):
		return
	_check_next("")
	await _replay_all(store)


## 帽子支線（NE-574）：沒問過蘇，名冊查不到人；聽過廣播、聽過「名字要問過本人」的存檔，蘇那一場的話不一樣。
func _ask_about_hat() -> bool:
	if not await _travel_to(PHONE_ALLEY, HERE) or not await _travel_to(NIGHT_WARD, TO_WARD):
		return false
	await _service(REGISTER)
	_check(_played.has("ch6_t_register_closed") and not GameState.has_flag(HAT_FOUND), "the register gives no name before Wake has asked")
	if not await _travel_to(PHONE_ALLEY, TO_ALLEY) or not await _to_studio():
		return false
	for flag: StringName in [&"sq4_broadcast_heard", &"ch4_voice_demo_read", &"ch4_ward_scarf_seen"]:
		GameState.set_flag(flag, _keep)
	await _service(HAT_SU)
	_check_done([HAT_ASKED])
	_check(_played.has("ch6_t_hat_ask_heard_consent" if _keep else "ch6_t_hat_ask_new_plain"), "Wake answers what the player already knows")
	return await _travel_to(YARD, &"recording_relay")


func _to_studio() -> bool:
	return await _travel_to(YARD, THERE) and await _travel_to(STUDIO, &"relay_recording")


func _tell_su() -> bool:
	if not await _to_studio():
		return false
	await _service(HAT_SU)
	_check_done([HAT_TOLD])
	await _service(HAT_SU)
	_check(_played.has("ch6_t_hat_told"), "Wake keeps the cap and mends it")
	return await _travel_to(YARD, &"recording_relay")


## 病床支線：留線只讀得到她睡在哪裡，轉接要查床位、問照護者、付錢。
func _ward() -> void:
	var before := Progression.credits
	await _service(BED_PHONE)
	if not _keep:
		await _service(BED_PHONE)
		await _service(CAREGIVER)
		await _service(BED_PHONE, ["pay"])
	_check(GameState.has_flag(ASKED) and GameState.has_flag(MOVED) != _keep and before - Progression.credits == (0 if _keep else PRICE),
			"the side story of the bed ends once: %d" % (before - Progression.credits))


func _continue() -> void:
	if not await _resume_to(PHONE_ALLEY):
		return
	_check(_finals().all(func(flag: StringName) -> bool: return GameState.has_flag(flag)) and _played.is_empty(),
			"a cold load at the end keeps every result and replays nothing: %s" % [_played])
	_check_next("")


func _finals() -> Array:
	return [SETTLED, ANSWERED, ARRIVED, CARED, SEATED, CONNECTED, REGISTERED, ASKED, HAT_TOLD]


## 回主選單再按繼續：存到的東西都在，看過的不會自己再演。
func _reload(path: String) -> bool:
	var before := _result_snapshot((_main.get("_run_store") as RunSaveStore).read())
	_main.call("_on_level_menu_requested", weakref(_level))
	await _settle(30)
	var seen := _played.size()
	if not await _resume_to(path):
		return false
	var after := _result_snapshot((_main.get("_run_store") as RunSaveStore).read())
	_check(after["flags"] == before["flags"] and after["items"] == before["items"] and after["progression"] == before["progression"],
			"going to the menu and back changes no result in %s" % path.get_file())
	_check(_played.size() == seen, "nothing replays after loading %s: %s" % [path.get_file(), _played.slice(seen)])
	return true


func _check_done(flags: Array) -> void:
	var saved: Dictionary = (_main.get("_run_store") as RunSaveStore).read()["story"]["flags"]
	for flag: StringName in flags:
		_check(GameState.has_flag(flag) and saved.get(String(flag)) == true, "%s is reached and saved" % flag)


## 第六章同一時間只有一個主線目標，而且做得到（擋住的不算）；空字串＝主線走完了。
func _check_next(expected: String) -> void:
	var catalog := QuestMapState.for_run().catalog_for_chapter(&"ch6_unmooring", QuestMapIndex.for_chapter(&"ch6_unmooring"))
	var open: Array[String] = []
	for quest in catalog.list_for("ch6_unmooring", "all", false, GameState.world_flags):
		if quest["kind"] == "main" and QuestCatalog.status(quest, GameState.world_flags) == "active":
			open.append(String(quest["id"]))
	_check(catalog.issues.is_empty() and open == ([expected] if expected != "" else [] as Array[String]), "the goal is %s: %s" % [expected if expected != "" else "none, the chapter is over", open])


## 拍照只在有畫面時才做。
func _capture(name: String) -> void:
	if DisplayServer.get_name() != "headless":
		super._capture(name)


func _controls_back() -> bool:
	return not GameplayLock.is_locked() and not get_tree().paused and not Story.is_cinematic_active()


func _seated_only_now() -> void:
	_check_old_k(COUNTER)
	var falls := _played.count(String(FALL))
	await _service(COUNTER)
	_check(_played.count(String(FALL)) == falls and _played.has("ch6_t_counter_fall_now"), "he does not fall again")


## 圖鑑重看：這一章看過的每一場都重播一次，旗標、物品、信用點都不能動。
func _replay_all(store: RunSaveStore) -> void:
	var before := _result_snapshot(store.read())
	var flags := GameState.world_flags.duplicate(true)
	var progress := Progression.snapshot()
	var count := 0
	for id: String in Story._scenes:
		if not id.begins_with("ch6_") or not Story.can_replay(StringName(id)):
			continue
		if not Story.replay(StringName(id)):
			_check(false, "cannot replay %s" % id)
			continue
		count += 1
		await _settle(20)
		Story.stop_replay()
		for i in 300:
			if not Story.is_replaying():
				break
			await _settle(1)
		_check(not Story.is_replaying() and _controls_back(), "%s hands control back after the replay" % id)
	_check(count > 5 and GameState.world_flags == flags and Progression.snapshot() == progress and _result_snapshot(store.read()) == before,
			"replaying %d scenes gives nothing again" % count)
