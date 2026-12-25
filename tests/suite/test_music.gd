class_name MusicSuite
extends EnemySuiteBase
## 背景音樂系統（NE-160）：曲目與 cue 對應、關卡內平靜／戰鬥／頭目切換與遲滯、死亡與選單曲目、
## 暫停與過場的音色、曲目遺失或資料損毀時的容錯、設定選單的音樂音量。
## 缺檔測試的曲目與 id 含 test_audio_，執行器會忽略它的錯誤輸出。

const FIXTURE_OK := "res://tests/fixtures/audio/music_ok.json"
const FIXTURE_BAD := "res://tests/fixtures/audio/music_bad.json"


func run() -> void:
	_test_shipped_data()
	await _test_shipped_boss_flow()
	_test_resolution()
	_test_validation()
	await _test_playback_and_crossfade()
	_test_missing_track()
	await _test_level_flow()
	await _test_death_and_screens()
	await _test_pause_and_cinematic()
	await _test_cinematic_silence()
	_test_beat_math()
	await _test_beat_switch()
	await _test_boss_phases()
	await _test_rival_music()
	_test_hit_duck()
	await _test_recording_clock()
	_test_music_bus()
	_restore()


func _restore() -> void:
	Music.stop(0.0)
	Music.load_data(Music.PATH, true)


func _test_shipped_data() -> void:
	var errors: PackedStringArray = Music.validate()
	check(errors.is_empty(), "shipped music data has no errors: %s" % ", ".join(errors))
	var licenses: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets_src/audio/LICENSES.json"))
	var pipeline: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets_src/audio/pipeline.json"))
	for screen in [&"menu", &"victory", &"death"]:
		check(Music.screen_cue(screen) != &"", "the %s screen has a cue" % screen)
	for file in DirAccess.get_files_at("res://data/lighting"):
		if file.ends_with(".tres"):
			var profile := load("res://data/lighting/" + file) as LightingProfile
			check(Music.resolve_cue(&"", profile.id, &"calm") != &"", "lighting zone %s has calm music" % profile.id)
	# 使用者選定的戰鬥曲（NE-667）：每個關卡與區段開打都是同一首，不輪流。
	for group in ["levels", "zones"]:
		for scope: String in Music._map[group]:
			var level := StringName(scope) if group == "levels" else &""
			var zone := StringName(scope) if group == "zones" else &""
			check(Music._cue_list(Music._map["default"]["combat"]) == [&"combat_alleys"] and Music.resolve_cue(level, zone, &"combat") == &"combat_alleys", "%s fights to the chosen combat track" % scope)
	check(Music.track_def(&"combat_alleys").get("pack") == "mintodog_heavy-boss-battle-2", "the chosen combat track is the one in the game")
	check(Music.resolve_cue(&"", &"hangar", &"boss") != Music.resolve_cue(&"", &"reclaimer_arena", &"boss"), "the two bosses have their own tracks")
	check(Music.resolve_cue(&"", &"clinic_ward", &"safe") != &"" and Music.resolve_cue(&"", &"rooftop", &"safe") != &"", "safe areas have quiet music, everywhere")
	for track_id: String in Music.track_ids():
		var def := Music.track_def(StringName(track_id))
		var stream := load(str(def["file"])) as AudioStream
		check(stream != null and stream.get_length() > 1.0, "track %s loads (%s)" % [track_id, def["file"]])
		if stream != null:
			var sting := track_id.ends_with("_sting")
			check(stream.get_length() <= 30.0 if sting else stream.get_length() >= 30.0, "track %s has a sensible length for a %s (%.0fs)" % [track_id, "sting" if sting else "loop", stream.get_length()])
		check(not str(def.get("pack", "")).is_empty(), "track %s names its license pack" % track_id)
		var pack := str(def.get("pack", ""))
		var registered: Dictionary = licenses.get(pack, {})
		check(str(registered.get("license", "")).begins_with("CC0") and str(def["file"]) in registered.get("outputs", []),
			"track %s points to the CC0 pack registered for its actual output (%s)" % [track_id, pack])
		var source: Dictionary = pipeline.get("music", {}).get(track_id, {})
		check(pack == str(source.get("pack", "")) and str(source.get("file", "")) in registered.get("files_used", []),
			"track %s provenance matches the selected pipeline source" % track_id)
		check(str(def.get("title", "")) == str(registered.get("title", "")), "track %s displays the selected source title" % track_id)


## 用正式關卡的 arena、頭目生成與 zone_changed 驗證串接，避免只測 resolver 假設的區段。
func _test_shipped_boss_flow() -> void:
	for entry in [["level_01", "boss_warden"], ["level_02", "boss_reclaimer"]]:
		level = await start_level(load("res://data/levels/%s.tres" % entry[0]) as LevelData)
		level.player.health.setup(999999, 0.0)
		level.player.global_position = level._layout.boss_spawn["position"]
		level.player.global_position.x = maxf(level.player.global_position.x, level._layout.arena_x + Level.ARENA_TRIGGER_MARGIN + 15.0)
		for i in 180:
			await physics_frames(1)
			if Music._boss:
				break
		check(level._arena_triggered and Music._boss, "%s starts its real boss fight" % entry[0])
		check(Music.current_cue() == StringName(entry[1]), "%s real boss plays %s, got %s in zone %s" % [entry[0], entry[1], Music.current_cue(), Music._zone_id])
		await end_level(level)


func _test_resolution() -> void:
	Music.load_data(FIXTURE_OK, true)
	check(Music.validate().is_empty(), "fixture music data is valid: %s" % ", ".join(Music.validate()))
	check(Music.resolve_cue(&"cover_test", &"zone_x", &"calm") == &"calm_a", "the level's own cue wins over the zone's")
	check(Music.resolve_cue(&"other_level", &"zone_x", &"calm") == &"calm_b", "an unknown level falls back to the zone")
	check(Music.resolve_cue(&"other_level", &"zone_x", &"boss") == &"boss_a", "the zone can give a boss cue")
	check(Music.resolve_cue(&"cover_test", &"zone_x", &"boss") == &"boss_a", "each state looks at the level, then the zone: the zone supplies the missing boss cue")
	check(Music.resolve_cue(&"cover_test", &"nowhere", &"boss") == &"combat_a", "a boss state with no boss cue anywhere falls back to the combat cue")
	check(Music.resolve_cue(&"nowhere", &"nowhere", &"calm") == &"calm_b", "everything unknown falls back to the default")
	check(Music.resolve_cue(&"nowhere", &"nowhere", &"boss") == Music.resolve_cue(&"nowhere", &"nowhere", &"combat"), "a boss state with no boss cue anywhere uses the default combat cue")
	check(Music.resolve_cue(&"nowhere", &"nowhere", &"test_no_such_state") == &"calm_b", "an unknown state is treated like calm")
	var first := Music.resolve_cue(&"x", &"y", &"combat")
	var second := Music.resolve_cue(&"x", &"y", &"combat", true)
	var third := Music.resolve_cue(&"x", &"y", &"combat", true)
	check(first == &"combat_a" and second == &"boss_a" and third == &"combat_a", "a list of cues rotates when entering the state, and wraps around")
	check(Music.resolve_cue(&"x", &"y", &"combat") == third, "without advancing, the same cue is kept")
	check(Music.resolve_cue(&"x", &"y", &"safe") == &"menu_cue", "a safe cue is looked up like the other states")
	check(Music.screen_cue(&"menu") == &"menu_cue" and Music.screen_cue(&"nobody") == &"", "screens map to cues, unknown screens to nothing")


func _test_validation() -> void:
	Music.load_data(FIXTURE_BAD, true)
	var text := "\n".join(Music.validate())
	check(text.contains("t_gone") and text.contains("找不到檔案"), "validation flags a track whose file is missing")
	check(text.contains("t_json") and text.contains("不是音訊檔"), "validation flags a track that is not audio")
	check(text.contains("c_notrack") and text.contains("t_nobody"), "validation flags a cue pointing at a missing track")
	check(text.contains("c_neg") and text.contains("fade_in"), "validation flags a negative fade")
	check(text.contains("lobby"), "validation flags an unknown screen")
	check(text.contains("c_nobody"), "validation flags a screen or state pointing at a missing cue")
	check(text.contains("panic"), "validation flags an unknown state")
	check(text.contains("l1") and text.contains("要是字典"), "validation flags a level entry that is not a dictionary")


func _test_playback_and_crossfade() -> void:
	Music.load_data(FIXTURE_OK, true)
	Music.stop(0.0)
	await frames(2)
	check(Music.play_cue(&"calm_a"), "a cue starts")
	check(Music.current_cue() == &"calm_a" and Music.is_playing(), "the current cue is reported")
	check(not Music.play_cue(&"calm_a"), "the same cue does not restart")
	check(Music.play_cue(&"combat_a"), "another cue crossfades in")
	check(Music.player().voices_playing() == 2, "both tracks play during the crossfade")
	check(Music._positions.has("calm_a"), "the position of the cue we left is remembered so it can resume")
	for i in 20:
		Music.player()._process(0.1)
	check(Music.player().voices_playing() == 1, "the old track stops after the fade")
	check(is_equal_approx(Music.player().target_volume(), -2.0), "the cue's volume applies (%.1f)" % Music.player().target_volume())
	Music.play_cue(&"calm_a")
	check(is_equal_approx(Music.player().target_volume(), -3.0), "the track's own volume adds to the cue's (%.1f)" % Music.player().target_volume())
	Music.stop(0.0)
	for i in 5:
		Music.player()._process(0.1)
	check(not Music.is_playing() and Music.current_cue() == &"", "stop silences the music")


func _test_missing_track() -> void:
	Music.load_data(FIXTURE_BAD, true)
	Music.stop(0.0)
	check(not Music.play_cue(&"c_gone"), "a cue whose track file is missing does not play")
	check(not Music.is_playing(), "a missing track leaves the music silent without crashing")
	check(not Music.play_cue(&"test_audio_no_such_cue"), "an unknown cue is ignored")


func _test_level_flow() -> void:
	Music.load_data(FIXTURE_OK, true)
	await open_level(10.0)
	await frames(3)
	check(Music.current_cue() == &"calm_a", "entering the level plays its calm cue (%s)" % Music.current_cue())
	var enemy := spawn(GRUNT_PATH, 34.0)  # 離玩家約 24 格，在戰鬥偵測範圍內但還沒發現玩家
	await physics_frames(2)
	check(Music.engaged_enemies() == 0, "a patrolling enemy does not count as combat")
	var heard: Array[StringName] = []
	var listen := func(id: StringName) -> void: heard.append(id)
	Sfx.sound_played.connect(listen)
	enemy.raise_alert(level.player.global_position, 5.0)
	_tick_music()
	check(Music.current_state() == &"combat" and Music.current_cue() == &"combat_a", "an alerted enemy nearby switches to the combat cue (%s)" % Music.current_cue())
	await physics_frames(2)
	check(heard.count(&"ch2_radio_static") == 1, "a guard that is alerted calls it in once on the radio (%s)" % [heard])
	enemy.raise_alert(level.player.global_position, 5.0)
	await physics_frames(2)
	check(heard.count(&"ch2_radio_static") == 1, "the alert sound does not repeat while the guard stays engaged (%s)" % [heard])
	Sfx.sound_played.disconnect(listen)
	check(CharacterSounds.name_for(&"drone", &"alert") == &"alert_machine" and CharacterSounds.name_for(&"bomber", &"alert") == &"alert_creature",
		"machines and creatures have their own alert sounds")
	check(CharacterSounds.name_for(&"warden", &"alert") == &"" and CharacterSounds.name_for(&"mimic", &"alert") == &"",
		"bosses and enemies with a scripted reveal make no extra alert sound")
	enemy.hurtbox.receive(lethal())
	await physics_frames(3)
	_tick_music()
	check(Music.current_state() == &"combat", "combat does not end the instant the enemy dies")
	Music._no_enemy_time = Music.COMBAT_EXIT_DELAY - Music.COMBAT_CHECK_INTERVAL
	_tick_music()
	check(Music.current_state() == &"calm" and Music.current_cue() == &"calm_a", "combat ends a few seconds after the last enemy (%s)" % Music.current_cue())
	var booth := Node.new()
	Music.set_safe(booth, true)
	_tick_music()
	check(Music.current_state() == &"safe" and Music.current_cue() == &"menu_cue", "standing in a safe area plays the safe cue (%s)" % Music.current_cue())
	Music.set_safe(booth, false)
	_tick_music()
	check(Music.current_state() == &"calm", "leaving the safe area returns to calm")
	Music.set_safe(booth, true)
	booth.free()
	_tick_music()
	check(Music.current_state() == &"calm", "a safe area that no longer exists counts as left")
	var far := spawn(GRUNT_PATH, 75.0)
	far.raise_alert(level.player.global_position, 5.0)
	_tick_music()
	check(Music.engaged_enemies() == 0 and Music.current_state() == &"calm", "an engaged enemy far away does not trigger combat music")
	far.queue_free()
	EventBus.boss_started.emit("測試頭目", 100)
	check(Music.current_cue() == &"combat_a", "the boss state falls back to the combat cue when the level has no boss cue")
	EventBus.boss_defeated.emit()
	check(Music.current_cue() == &"calm_a", "defeating the boss returns to the calm cue")
	await end_level(level)
	await frames(2)
	check(Music.current_cue() == &"" and not Music.is_playing(), "leaving the level stops the music")


## 直接推進音樂的戰鬥偵測一次（測試不依賴實際影格數）。
func _tick_music() -> void:
	Music._check_left = 0.0
	Music._process(Music.COMBAT_CHECK_INTERVAL)


func _test_death_and_screens() -> void:
	Music.load_data(FIXTURE_OK, true)
	Music.show_menu()
	check(Music.current_cue() == &"menu_cue", "the main menu plays its cue")
	Music.show_victory()
	check(Music.current_cue() == &"sting", "the victory screen plays its sting")
	await open_level(10.0)
	await frames(3)
	EventBus.player_died.emit(&"test")
	check(Music.current_cue() == &"sting", "dying plays the death sting")
	check(not bool(Music.player().current_stream().get("loop")), "a sting is not looped")
	await end_level(level)
	Music.stop(0.0)


func _test_pause_and_cinematic() -> void:
	var music_bus := AudioServer.get_bus_index(&"Music")
	check(AudioServer.get_bus_effect_count(music_bus) >= 2, "the music bus has the pause filter and ducking effects")
	runner.get_tree().paused = true
	Music._update_filters(1.0)
	var state: Dictionary = Music.filter_state()
	check(float(state["cutoff_hz"]) <= Music.PAUSE_CUTOFF_HZ + 1.0 and float(state["duck_db"]) <= Music.PAUSE_DUCK_DB + 0.01, "pausing muffles and lowers the music (%s)" % [state])
	runner.get_tree().paused = false
	Music._update_filters(1.0)
	state = Music.filter_state()
	check(float(state["cutoff_hz"]) >= Music.OPEN_CUTOFF_HZ - 1.0 and float(state["duck_db"]) >= -0.01, "resuming restores the music (%s)" % [state])
	Music._update_filters(0.0)
	check(is_equal_approx(float(Music.filter_state()["cutoff_hz"]), Music.OPEN_CUTOFF_HZ), "no time passing changes nothing")
	# 過場的鎖會讓遊戲停住，但音樂和環境音不能像開了暫停選單一樣變悶；在過場裡真的按暫停才會
	var lock := GameplayLock.acquire(runner)
	Music._update_filters(1.0)
	state = Music.filter_state()
	check(runner.get_tree().paused and float(state["cutoff_hz"]) >= Music.OPEN_CUTOFF_HZ - 1.0 and float(state["duck_db"]) >= -0.01, "a cutscene lock does not muffle the music (%s)" % [state])
	GameplayLock.set_base_paused(true)
	Music._update_filters(1.0)
	check(float(Music.filter_state()["cutoff_hz"]) <= Music.PAUSE_CUTOFF_HZ + 1.0, "pausing on top of a cutscene still muffles the music")
	GameplayLock.set_base_paused(false)
	GameplayLock.release(lock)
	Music._update_filters(1.0)


func _test_cinematic_silence() -> void:
	var original: Dictionary = Story._scenes.get("ch2_t_s13_fall", {})
	check(original.get("silence_music") == true, "Egret's fall opts into silence in the shipped scene")
	var music_gain := Music._filters[&"Music"][1] as AudioEffectAmplify
	var ambience_gain := Music._filters[&"Ambience"][1] as AudioEffectAmplify
	var settings_volume := Settings.get_volume(&"Music")
	var movie := CutscenePlayer.new()
	var second := CutscenePlayer.new()
	runner.add_child(movie)
	runner.add_child(second)
	var quiet := {"overlay": true, "silence_music": true, "steps": [{"do": "wait", "time": 5.0}]}
	movie.play(&"test_quiet_movie", quiet)
	second.play(&"test_second_quiet_movie", quiet)
	Music._update_filters(1.0)
	check(music_gain.volume_linear == 0.0 and ambience_gain.volume_linear > 0.0, "cinematic silence cuts Music while Ambience continues")
	check(Settings.get_volume(&"Music") == settings_volume, "cinematic silence keeps the player volume")
	movie.cancel()
	Music._update_filters(1.0)
	check(music_gain.volume_linear == 0.0, "cancelling one quiet movie leaves the other in control")
	second.skip()
	await frames(3)
	Music._update_filters(1.0)
	check(music_gain.volume_linear > 0.0, "skipping the last quiet movie restores Music")
	movie = CutscenePlayer.new()
	runner.add_child(movie)
	movie.play(&"test_freed_quiet_movie", quiet)
	movie.queue_free()
	await frames(2)
	Music._update_filters(1.0)
	check(music_gain.volume_linear > 0.0, "discarding a quiet movie restores Music")


func _test_beat_math() -> void:
	var track := {"bpm": 120.0, "downbeat": 0.25}
	check(Music.beat_index(track, 0.25) == 0 and Music.beat_index(track, 0.74) == 0 and Music.beat_index(track, 0.76) == 1, "beats are counted from the downbeat")
	check(is_equal_approx(Music.beat_time(track, 4), 2.25), "a beat number gives its time back")
	check(is_equal_approx(Music.bar_start(track, 5.0), 4.25), "a remembered position snaps to the start of its bar (%.2f)" % Music.bar_start(track, 5.0))
	check(Music.bar_start(track, 0.0) == 0.0, "a bar start is never negative")


## 有拍子的曲目換曲要等到下一拍；同一首歌的不同強度沿用播放位置。
func _test_beat_switch() -> void:
	Music.load_data(FIXTURE_OK, true)
	Music.stop(0.0)
	Music._positions.clear()
	Music._tracks["t_a"].merge({"bpm": 60.0}, true)
	Music._tracks["t_b"].merge({"bpm": 60.0}, true)
	Music.play_cue(&"calm_a")
	await frames(2)
	var heard: Array[StringName] = []
	var listen := func(id: StringName) -> void: heard.append(id)
	Music.track_started.connect(listen)
	Music.play_cue(&"combat_a")
	check(Music.current_cue() == &"combat_a" and heard.is_empty(), "the next track waits for the beat")
	Music._pending["beat"] = int(Music._pending["beat"]) - 1
	Music._update_pending()
	check(heard == [&"t_b"] and Music._pending.is_empty(), "the next track starts when the beat arrives (%s)" % [heard])
	Music._tracks["t_a"]["song"] = "s"
	Music._tracks["t_b"]["song"] = "s"
	Music.play_cue(&"calm_a")
	check(heard == [&"t_b", &"t_a"] and Music._pending.is_empty(), "another version of the same song takes over at once, at the same place")
	Music.track_started.disconnect(listen)
	Music.stop(0.0)


## 督察不是頭目，但和他交戰時有自己的曲子：剩一半生命以下換第二段，他倒下、旁邊還有別人就回到一般戰鬥曲。
func _test_rival_music() -> void:
	Music.load_data(Music.PATH, true)
	await open_level(10.0)
	var grunt := spawn(GRUNT_PATH, 34.0)
	var inspector := spawn("res://data/enemies/ch1_inspector.tres", 30.0)
	await physics_frames(2)
	grunt.raise_alert(level.player.global_position, 30.0)
	_tick_music()
	check(Music.current_cue() == &"combat_alleys", "a thug alone gets the ordinary fight music (%s)" % Music.current_cue())
	inspector.raise_alert(level.player.global_position, 30.0)
	_tick_music()
	check(Music.current_state() == &"combat" and Music.current_cue() == &"boss_inspector", "the inspector joining in brings his own music (%s)" % Music.current_cue())
	inspector.health.current = inspector.health.max_health / 2
	_tick_music()
	check(Music.current_cue() == &"boss_inspector_2", "his music changes at half health (%s)" % Music.current_cue())
	inspector.health.current = 0
	_tick_music()
	check(Music.current_cue() == &"combat_alleys", "with him down, the thugs are back to the ordinary fight music (%s)" % Music.current_cue())
	await end_level(level)


func _test_boss_phases() -> void:
	Music.load_data(Music.PATH, true)
	for boss in ["inspector", "watchdog", "yong", "janus", "atropos", "thorn", "warden", "reclaimer"]:
		var first := Music.track_def(StringName("boss_" + boss))
		var second := Music.track_def(StringName("boss_%s_2" % boss))
		check(not first.is_empty() and not second.is_empty() and first.get("pack") == second.get("pack") and first.get("bpm") == second.get("bpm"),
			"%s has a second section of the same piece, at the same tempo" % boss)
	check(Music.resolve_cue(&"ch3_gate_hall", &"", &"boss_2") == &"boss_janus_2" and Music.resolve_cue(&"ch3_gate_hall", &"", &"boss_3") == &"boss_janus_2",
		"a phase without its own music keeps the previous phase's")
	await open_level(10.0)
	Music._level_id = &"ch3_gate_hall"
	EventBus.boss_started.emit("測試頭目", 100)
	check(Music.current_cue() == &"boss_janus", "the boss starts with its own track (%s)" % Music.current_cue())
	Feel.play(Music.PHASE_EVENT)
	check(Music.current_cue() == &"boss_janus_2", "the music changes when the boss changes phase (%s)" % Music.current_cue())
	EventBus.boss_defeated.emit()
	check(Music.current_state() != &"boss", "the boss music ends with the fight")
	await end_level(level)


## 錄影用的時鐘跟著畫面走，慢動作不會讓它變慢：否則影片裡的停頓和壓低音樂會跟遊戲不一樣長。
func _test_recording_clock() -> void:
	check(absi(GameClock.msec() - Time.get_ticks_msec()) <= 1, "the clock is real time when nothing is being recorded")
	var start := GameClock.movie_msec()
	Engine.time_scale = 0.2
	for i in 30:
		await runner.get_tree().physics_frame
	Engine.time_scale = 1.0
	var passed := GameClock.movie_msec() - start
	var expected := 30000.0 / Engine.physics_ticks_per_second
	check(absf(passed - expected) <= 34.0, "the recording clock counts frames of the film even in slow motion (%d ms)" % passed)


func _test_hit_duck() -> void:
	Music._update_filters(1.0)
	Music.duck(-4.0, 0.0)
	Music.duck(-2.0, 0.0)
	Music._update_filters(0.0)
	var gain := Music._filters[&"Music"][1] as AudioEffectAmplify
	var ambience := Music._filters[&"Ambience"][1] as AudioEffectAmplify
	check(is_equal_approx(gain.volume_db, -4.0) and is_equal_approx(ambience.volume_db, 0.0), "a hit lowers the music only, by the deepest request (%.1f)" % gain.volume_db)
	Music.duck(-40.0, 0.0)
	check(is_equal_approx(float(Music.filter_state()["hit_duck_db"]), Music.HIT_DUCK_FLOOR_DB), "hits never push the music lower than the floor")
	Music._update_filters(1.0)
	check(is_equal_approx(gain.volume_db, 0.0), "the music comes back after the hit")


func _test_music_bus() -> void:
	var bus := AudioServer.get_bus_index(&"Music")
	check(bus >= 0, "the Music bus exists")
	var listed := false
	for entry in Settings.AUDIO_BUSES:
		listed = listed or entry["bus"] == &"Music"
	check(listed, "the settings menu lists a music volume slider")
	var previous := Settings.get_volume(&"Music")
	Settings.set_volume(&"Music", 0.4)
	check(is_equal_approx(AudioServer.get_bus_volume_db(bus), linear_to_db(0.4)), "the music slider drives the Music bus")
	Settings.set_volume(&"Music", previous)
