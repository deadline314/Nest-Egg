class_name AudioSuite
extends EnemySuiteBase
## 音效庫與聲音設定表（NE-156）：檔案優先、缺檔退回合成音、變體輪播、武器與角色查表、資料檢查。
## 缺檔測試用的路徑與 id 含 test_audio_missing，執行器會忽略它的錯誤輸出。

## 受擊類不准用的素材包：卡通拳擊與打架音效。
## 使用者 2026-12-25 聽過新舊對照後親自選回的舊聲音（打中人），保留原本的素材。
const CHOSEN_OLD_HITS: Array[String] = ["mat_flesh", "hit_bullet"]
const BANNED_HIT_PACKS: PackedStringArray = ["oga_punch", "oga_impact", "oga_37-hitspunches", "oga_bub-block-sound-effects", "oga_hit-sounds", "oga_thwack-sounds"]
const FIXTURES := "res://tests/fixtures/audio/"
const SOURCE_DIRS: PackedStringArray = ["res://game", "res://ui", "res://autoload", "res://core"]
const MANIFEST_PATH := "res://assets_src/audio/manifest.json"
const LICENSES_PATH := "res://assets_src/audio/LICENSES.json"


func run() -> void:
	_test_shipped_data()
	_test_readability_audio_mapping()
	_test_licenses()
	_test_bank_loading()
	_test_pending_ogg_import()
	_test_bank_validation()
	await _test_speed_variants()
	await _test_sfx_uses_files()
	_test_profile_table()
	_test_profile_validation()
	_test_weapon_sounds()
	_test_character_sounds()
	_test_loadout_switch_signal()
	_test_gun_sounds()
	_test_impact_and_character_sounds()
	_test_hit_space()
	_test_ui_sounds()
	await _test_hurt_voice_cooldown()
	_test_world_sounds()
	_test_footstep_data()
	_test_prop_brush()
	await _test_prop_loops()
	_test_cutscene_foley()
	await _test_footsteps_in_play()
	await _test_melee_weapon_sounds()
	await _test_zone_signal_and_terrain_surface()
	_test_crossfade_player()
	await _test_ambience()
	await _test_cutscene_ambience()
	_test_ambience_bus()
	_test_numbering_and_catalog()
	_test_placement_doc()
	_test_data_writer()
	_test_candidate_pool()
	_test_source_counts()


func _fixture_bank(file: String) -> SoundBank:
	var bank := SoundBank.new()
	bank.load_bank(FIXTURES + file, true)
	return bank


func _test_shipped_data() -> void:
	var errors: PackedStringArray = Sfx.bank().validate()
	check(errors.is_empty(), "sound bank data has no errors: %s" % ", ".join(errors))
	errors = WeaponSounds.validate()
	check(errors.is_empty(), "weapon sounds data has no errors: %s" % ", ".join(errors))
	errors = CharacterSounds.validate()
	check(errors.is_empty(), "character sounds data has no errors: %s" % ", ".join(errors))
	# 玩家受傷分輕重與低血量（BG-109）；敵人沒寫重傷就沿用 hurt（空字串）。
	check(CharacterSounds.name_for(&"player", &"hurt") != CharacterSounds.name_for(&"player", &"hurt_heavy") and CharacterSounds.name_for(&"player", &"low_health") != &"", "the player has separate light, heavy and low-health hurt sounds")
	check(CharacterSounds.name_for(&"grunt", &"hurt_heavy") == &"" and CharacterSounds.name_for(&"grunt", &"low_health") == &"", "enemies without a heavy hurt sound keep using their hurt sound")
	check(HealthComponent.is_low(2, 6) and not HealthComponent.is_low(3, 6) and HealthComponent.is_low(1, 2) and not HealthComponent.is_low(0, 6), "low health is a third of the bar or less, at least one point, and never when dead")
	var sound_re := RegEx.create_from_string("Sfx\\.play\\(&\"([a-z0-9_]+)\"")
	for dir in SOURCE_DIRS:
		for path in _gd_files(dir):
			for m in sound_re.search_all(FileAccess.get_file_as_string(path)):
				var id := m.get_string(1)
				if id.begins_with("test_"):
					continue
				check(Sfx.has_sound(StringName(id)), "%s plays unknown sound %s" % [path, id])
	for file in DirAccess.get_files_at("res://data/weapons"):
		if file.ends_with(".tres"):
			var weapon := load("res://data/weapons/" + file) as WeaponData
			check(Sfx.has_sound(weapon.fire_sound), "weapon %s fire_sound exists: %s" % [weapon.id, weapon.fire_sound])


## 授權：素材目錄只收 CC0；遊戲內每一個音訊檔都查得到出處；音效庫的 pack 都在授權登記裡。
func _test_licenses() -> void:
	var manifest := _read_source_json(MANIFEST_PATH)
	var packs: Array = manifest.get("packs", [])
	check(not packs.is_empty(), "audio source manifest lists packs")
	var manifest_ids: Dictionary = {}
	for pack: Dictionary in packs:
		manifest_ids[str(pack.get("id", ""))] = true
		var label := "manifest pack %s" % pack.get("id", "?")
		check(str(pack.get("license", "")).begins_with("CC0"), "%s is CC0 (%s)" % [label, pack.get("license", "")])
		check(not str(pack.get("page", "")).is_empty() and not str(pack.get("author", "")).is_empty() and pack.get("download") != null, "%s records author, page and download" % label)
	check(manifest_ids.size() == packs.size(), "manifest pack ids are unique")
	_test_clips(manifest_ids)
	var registry := _read_source_json(LICENSES_PATH)
	for pack_id: String in registry.keys():
		check(manifest_ids.has(pack_id), "registered pack %s exists in the manifest" % pack_id)
		check(str((registry[pack_id] as Dictionary).get("license", "")).begins_with("CC0"), "registered pack %s is CC0" % pack_id)
	var known := PackedStringArray(registry.keys())
	var bank_errors: PackedStringArray = Sfx.bank().validate(known)
	check(bank_errors.is_empty(), "every sound bank entry names a registered license pack: %s" % ", ".join(bank_errors))
	var referenced: Dictionary = {}
	for id: Variant in Sfx.bank().ids():
		for file in Sfx.bank().all_files_of(StringName(str(id))):
			referenced[file] = true
	var music := AudioData.read_root("res://data/audio/music.json", "AudioSuite", PackedStringArray()) if ResourceLoader.exists("res://data/audio/music.json") else {}
	for track: Variant in (music.get("tracks", {}) as Dictionary).values():
		referenced[str((track as Dictionary).get("file", ""))] = true
	# 動畫的聲音（ST-89、NE-685）整支混成一個檔：混進去的每一個都要是音效庫裡查得到出處的聲音。
	for file in ResourceLoader.list_directory("res://data/films"):
		var film := _read_source_json("res://data/films/" + file)
		if not film.has("sound"):
			continue
		var from: Array = film.get("sound_from", [])
		if ResourceLoader.exists(film["sound"]):
			check(not from.is_empty() and from.all(func(part: String) -> bool: return referenced.has(part)), "film %s names the bank sounds its track was mixed from" % file)
		referenced[str(film["sound"])] = true
	for path in _audio_files("res://audio"):
		# 真人語音（audio/vo/）由配音清單引用，檢查在 DialogueVoiceSuite。
		if path.begins_with("res://audio/vo/"):
			continue
		check(referenced.has(path), "audio file is used by the sound bank or music list: %s" % path)
	for path in referenced.keys():
		check(ResourceLoader.exists(path), "referenced audio file exists: %s" % path)


## assets_src/ 有 .gdignore（不匯入），所以不能走 ResourceLoader，直接讀檔。
## 擷取片段（NE-179）：片段清單的資料檢查；沒有片段時清單可以不存在。
func _test_clips(manifest_ids: Dictionary) -> void:
	var catalog := AudioCatalog.new()
	catalog.load_all()
	var asset_ids: Dictionary = {}
	for id: String in catalog.assets.keys():
		asset_ids[id] = true
	if FileAccess.file_exists(AudioCatalog.CLIPS_PATH):
		var errors := AudioCatalog.validate_clips(_read_source_json(AudioCatalog.CLIPS_PATH), asset_ids, manifest_ids)
		check(errors.is_empty(), "the clip list is consistent with the catalog: %s" % ", ".join(errors))
	var packs := {"packA": true}
	var ids := {"GUN-0008": true, "GUN-0009": true}
	var ok := {"clips": [{"id": "GUN-0008", "parent": "GUN-0007", "parent_pack": "packA", "parent_file": "a.wav", "start": 0.1, "end": 0.9}]}
	check(AudioCatalog.validate_clips(ok, ids, packs).is_empty(), "a valid clip list passes")
	check(AudioCatalog.validate_clips({}, ids, packs).size() == 1, "a list without clips is reported")
	var bad := {"clips": [
		{"id": "GUN-0008", "parent": "GUN-0007", "parent_pack": "packA", "parent_file": "a.wav", "start": 0.1, "end": 0.9},
		{"id": "GUN-0008", "parent": "GUN-0007", "parent_pack": "packA", "parent_file": "a.wav", "start": 0.1, "end": 0.9},
		{"id": "GUN-0050", "parent": "GUN-0007", "parent_pack": "no_such_pack", "parent_file": "a.wav", "start": 2.0, "end": 1.0},
		{"id": "GUN-0009", "parent": "", "parent_pack": "packA", "parent_file": "a.wav", "start": 0.0, "end": 0.5},
		"not an object"]}
	var messages := "
".join(AudioCatalog.validate_clips(bad, ids, packs))
	check(messages.contains("編號重複") and messages.contains("不在素材目錄") and messages.contains("不在來源目錄") and messages.contains("起訖") and messages.contains("缺少 parent") and messages.contains("不是物件"),
		"broken clip entries are reported with where they are: %s" % messages)


func _read_source_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(typeof(parsed) == TYPE_DICTIONARY, "%s is a JSON object" % path)
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _audio_files(dir: String) -> PackedStringArray:
	var result := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir):
		return result
	for file in DirAccess.get_files_at(dir):
		if file.get_extension().to_lower() in ["ogg", "wav", "mp3"]:
			result.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		result.append_array(_audio_files(dir.path_join(sub)))
	return result


func _gd_files(dir: String) -> PackedStringArray:
	var result := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			result.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		result.append_array(_gd_files(dir.path_join(sub)))
	return result


func _test_bank_loading() -> void:
	var bank := _fixture_bank("bank_ok.json")
	check(bank.has_files(&"test_audio_one") and bank.variants(&"test_audio_one").size() == 1, "bank loads a single file")
	check(bank.variants(&"test_audio_two").size() == 2, "bank loads every variant")
	check(is_equal_approx(bank.volume_db(&"test_audio_one"), -3.0) and bank.pitch_range(&"test_audio_one") == Vector2(0.9, 1.1), "bank reads volume and pitch range")
	check(bank.pitch_range(&"test_audio_two") == Vector2.ONE and bank.volume_db(&"test_audio_two") == 0.0, "bank defaults: no pitch change, 0 dB")
	check(bank.packs_of(&"test_audio_one") == PackedStringArray(["test_pack"]), "bank keeps the license pack id")
	check(bank.variants(&"test_audio_half").size() == 1 and (bank.failed_files()[&"test_audio_half"] as PackedStringArray).size() == 1, "a missing variant is skipped and recorded, the others still load")
	check(not bank.has_files(&"test_audio_none") and bank.failed_files().has(&"test_audio_none"), "an id with no loadable file reports no files")
	var missing := SoundBank.new()
	missing.load_bank(FIXTURES + "test_audio_missing_bank.json", true)
	check(missing.ids().is_empty() and not missing.has_files(&"hit"), "a missing bank file leaves an empty bank instead of crashing")


func _test_pending_ogg_import() -> void:
	if not OS.has_feature("editor"):
		return
	var path := "user://test_audio_missing_import.ogg"
	var source := "res://audio/sfx/ch2_sink_rinse_01.ogg"
	var source_data := FileAccess.get_file_as_bytes(source)
	check(not source_data.is_empty(), "the test uses the shipped kitchen sound")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null or not file.store_buffer(source_data):
		check(false, "the fallback test can write its isolated source")
		return
	file.close()
	var sidecar := ConfigFile.new()
	sidecar.set_value("remap", "importer", "oggvorbisstr")
	sidecar.set_value("remap", "type", "AudioStreamOggVorbis")
	sidecar.set_value("remap", "path", path + ".oggvorbisstr")
	sidecar.set_value("params", "loop", true)
	sidecar.set_value("params", "loop_offset", 0.1)
	sidecar.set_value("params", "bpm", 60.0)
	sidecar.set_value("params", "beat_count", 3)
	sidecar.set_value("params", "bar_beats", 3)
	check(sidecar.save(path + ".import") == OK and ResourceLoader.exists(path)
			and not FileAccess.file_exists(path + ".oggvorbisstr"), "the import is registered but its compiled stream is missing")
	var stream := SoundBank._load_stream(path) as AudioStreamOggVorbis
	check(stream != null and stream.get_length() > 0.0, "the kitchen sound plays from its raw Ogg until import finishes")
	check(stream != null and stream.loop and is_equal_approx(stream.loop_offset, 0.1)
			and is_equal_approx(stream.bpm, 60.0) and stream.beat_count == 3 and stream.bar_beats == 3,
			"the raw Ogg keeps the configured loop and beat settings")


## 射速加快時的音效（NE-182）：加速變體的載入與選級、資料檢查、真實武器的加速檔、上一發尾音的收尾。
func _test_speed_variants() -> void:
	var bank := _fixture_bank("bank_speed.json")
	check(bank.speed_levels(&"test_audio_fast") == [1.5, 2.0] and bank.variants_at(&"test_audio_fast", 1.5).size() == 2, "the speed levels load in ascending order")
	check(is_equal_approx(bank.speed_level(&"test_audio_fast", 1.0), 1.0) and is_equal_approx(bank.speed_level(&"test_audio_fast", 0.7), 1.0), "a speed of 1 or less uses the normal files")
	check(is_equal_approx(bank.speed_level(&"test_audio_fast", 1.2), 1.0) and is_equal_approx(bank.speed_level(&"test_audio_fast", 1.4), 1.5), "the level closest in ratio is chosen, the normal speed counts as a level")
	check(is_equal_approx(bank.speed_level(&"test_audio_fast", 1.9), 2.0) and is_equal_approx(bank.speed_level(&"test_audio_fast", 5.0), 2.0), "a speed above the last level uses the last level")
	check(bank.variants_at(&"test_audio_fast", 2.0)[0] != bank.variants(&"test_audio_fast")[0], "a faster level returns its own files")
	check(is_equal_approx(bank.speed_level(&"test_audio_plain", 2.0), 1.0) and bank.variants_at(&"test_audio_plain", 2.0) == bank.variants(&"test_audio_plain"), "a sound without speed files stays at normal speed")
	check(bank.speed_levels(&"test_audio_halffast").is_empty() and is_equal_approx(bank.speed_level(&"test_audio_halffast", 2.0), 1.0) and bank.failed_files().has(&"test_audio_halffast"), "a level with a missing file falls back to normal speed and is recorded")
	check(is_equal_approx(bank.choke_ms(&"test_audio_fast"), 80.0) and is_equal_approx(bank.choke_ms(&"test_audio_plain"), 0.0), "the choke time is read, 0 when not given")
	check(bank.all_files_of(&"test_audio_fast").size() == 6, "all_files_of lists the normal and the speed files")
	var messages := "
".join(_fixture_bank("bank_speed_bad.json").validate())
	for part in ["test_audio_not_a_table", "test_audio_slow", "test_audio_empty", "test_audio_count", "test_audio_gone", "「test_audio_choke」", "test_audio_choke_text"]:
		check(messages.contains(part), "validation reports a bad speed or choke entry: %s" % part)
	# 真實武器：每把玩家武器的射擊音效都有加速變體，數量和原速對得上，而且真的比較短。
	for weapon_id in ["pistol", "rifle", "smg", "spread", "laser", "launcher", "railgun"]:
		var weapon := load("res://data/weapons/%s.tres" % weapon_id) as WeaponData
		var id := weapon.fire_sound
		var real := Sfx.bank()
		check(real.speed_levels(id) == [1.25, 1.5, 2.0], "weapon %s has the speed levels 1.25, 1.5 and 2 (%s)" % [weapon_id, real.speed_levels(id)])
		var normal := real.variants(id)
		for level in real.speed_levels(id):
			var faster := real.variants_at(id, level)
			check(faster.size() == normal.size(), "weapon %s at %sx has as many variants as normal" % [weapon_id, level])
			for i in mini(faster.size(), normal.size()):
				var ratio: float = (faster[i] as AudioStream).get_length() * float(level) / maxf(0.01, (normal[i] as AudioStream).get_length())
				check(ratio > 0.9 and ratio < 1.1, "weapon %s variant %d at %sx is about 1/%s as long (ratio %.2f)" % [weapon_id, i, level, level, ratio])
		check(real.choke_ms(id) > 0.0, "weapon %s fire sound fades the previous shot" % weapon_id)
	# 播放：依射速倍率選級；上一發尾音收尾。
	Sfx.stop_all()
	await runner.get_tree().process_frame
	var fast := Sfx.bank().variants_at(&"shot_pistol", 2.0)
	Sfx.play(&"shot_pistol", 0.0, 0.0, 0, 1.0, 2.0)
	var used_fast := false
	for player: AudioStreamPlayer in Sfx._players:
		used_fast = used_fast or (player.playing and fast.has(player.stream))
	check(used_fast, "a speed of 2 plays one of the 2x files")
	await _wait_msec(45)  # 同一個音效 25 毫秒內重複觸發會被擋掉；用實際經過的時間等，不靠計時器
	Sfx.play(&"shot_pistol", 0.0, 0.0, 0, 1.0, 1.0)
	var fading := 0
	for tween in Sfx._voice_choke:
		fading += 1 if tween != null else 0
	check(fading == 1, "playing the same sound again fades the previous shot (%d fading)" % fading)
	await _wait_msec(200)
	var still := 0
	for tween in Sfx._voice_choke:
		still += 1 if tween != null else 0
	check(still == 0, "the faded shot is released afterwards")
	Sfx.stop_all()
	Sfx.play(&"hit", 0.0, 0.0, 0, 1.0, 2.0)
	check(true, "a sound without speed files plays at a speed above 1 without error")
	Sfx.stop_all()


func _wait_msec(msec: int) -> void:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < msec:
		await runner.get_tree().process_frame


func _test_bank_validation() -> void:
	var errors := _fixture_bank("bank_ok.json").validate()
	check(errors.size() == 2, "validation flags the two ids with missing files (%d): %s" % [errors.size(), ", ".join(errors)])
	errors = _fixture_bank("bank_bad.json").validate()
	var text := "\n".join(errors)
	check(text.contains("test_audio_nofiles") and text.contains("非空"), "validation flags an empty file list")
	check(text.contains("test_audio_badext") and text.contains("副檔名"), "validation flags a non-audio extension")
	check(text.contains("test_audio_gone") and text.contains("不存在的檔案"), "validation flags a missing file with its path")
	check(text.contains("test_audio_pitch") and text.contains("pitch"), "validation flags a reversed pitch range")
	check(text.contains("test_audio_field") and text.contains("colour"), "validation flags an unknown field")
	var packs := _fixture_bank("bank_ok.json").validate(PackedStringArray(["only_pack"]))
	check("\n".join(packs).contains("test_pack"), "validation checks the pack id against the license registry")


func _test_sfx_uses_files() -> void:
	Sfx.bank().load_bank(FIXTURES + "bank_ok.json", true)
	Sfx._build_streams()
	check(Sfx.source_of(&"hit") == &"file", "an id in the bank plays from file")
	check(Sfx.source_of(&"explosion") == &"synth", "an id not in the bank keeps the synthesized sound")
	check(Sfx.source_of(&"test_audio_none") == &"synth" or Sfx.source_of(&"test_audio_none") == &"missing", "an id whose files all failed is not served from file")
	check(Sfx.has_sound(&"test_audio_one") and Sfx.source_of(&"test_audio_one") == &"file", "a bank-only id is a valid sound")
	check(not Sfx.has_sound(&"test_audio_none"), "an id with no usable file and no synth is undefined")
	Sfx.stop_all()
	Sfx._last_play_msec.clear()
	var lengths: Dictionary = {}
	for n in 12:
		Sfx._last_play_msec.clear()
		Sfx._voice_end_msec.fill(0)
		check(Sfx._play_voice(&"test_audio_two", 0.0, 1.0, 0), "bank sound plays")
		var index: int = (Sfx._next_voice + Sfx._players.size() - 1) % Sfx._players.size()
		lengths[snappedf(Sfx._players[index].stream.get_length(), 0.01)] = n
	check(lengths.size() == 2, "both variants get played over repeated plays (%d)" % lengths.size())
	var last := -1.0
	var repeated := false
	for n in 20:
		Sfx._last_play_msec.clear()
		Sfx._voice_end_msec.fill(0)
		Sfx._play_voice(&"test_audio_two", 0.0, 1.0, 0)
		var index: int = (Sfx._next_voice + Sfx._players.size() - 1) % Sfx._players.size()
		var length := snappedf(Sfx._players[index].stream.get_length(), 0.01)
		repeated = repeated or is_equal_approx(length, last)
		last = length
	check(not repeated, "the same variant is never played twice in a row")
	Sfx._last_play_msec.clear()
	Sfx._voice_end_msec.fill(0)
	Sfx._play_voice(&"test_audio_one", 0.0, 1.0, 0)
	var one_index: int = (Sfx._next_voice + Sfx._players.size() - 1) % Sfx._players.size()
	check(Sfx._players[one_index].volume_db <= -3.0 + 0.001, "the bank's volume_db is applied (%.2f)" % Sfx._players[one_index].volume_db)
	Sfx.stop_all()
	# 還原真正的音效庫，避免影響之後的套件。
	Sfx.reload_bank(true)
	check(Sfx.source_of(&"test_audio_one") == &"missing", "reloading restores the shipped bank")
	await frames(1)


func _test_profile_table() -> void:
	var table := SoundProfileTable.new(FIXTURES + "profiles_ok.json", "AudioSuite", PackedStringArray(["hurt", "death", "telegraph"]))
	var has_name := Sfx.has_named
	check(table.resolve(&"base", &"hurt", {}, has_name) == &"hit", "profile returns its own value")
	check(table.resolve(&"child", &"hurt", {}, has_name) == &"hit", "extends passes down unspecified actions")
	check(table.resolve(&"child", &"death", {}, has_name) == &"", "an empty string silences the action even if the parent has a sound")
	check(table.resolve(&"grandchild", &"hurt", {}, has_name) == &"hit", "extends chains through more than one level")
	check(table.resolve(&"nobody", &"death", {}, has_name) == &"kill_enemy", "unknown profile falls back to default")
	check(table.resolve(&"nobody", &"hurt", {}, has_name) == &"", "default may be silent")
	check(table.resolve(&"nobody", &"telegraph", {"attack_category": "melee"}, has_name) == &"telegraph_melee", "{key} placeholders are filled from the context")
	check(table.resolve(&"nobody", &"telegraph", {"attack_category": "test_no_such_category"}, has_name) == &"telegraph", "a list falls through to the first name that exists")
	check(table.resolve(&"chain", &"telegraph", {}, has_name) == &"block", "list skips names that do not exist")
	check(table.resolve(&"base", &"test_no_such_action", {}, has_name) == &"", "unknown action is silent")
	check(table.validate(has_name).is_empty(), "valid profile data has no errors: %s" % ", ".join(table.validate(has_name)))
	var broken := SoundProfileTable.new(FIXTURES + "test_audio_missing_profiles.json", "AudioSuite", PackedStringArray(["hurt"]))
	check(broken.resolve(&"x", &"hurt", {}, has_name) == &"", "missing profile file resolves to silence instead of crashing")


func _test_profile_validation() -> void:
	var table := SoundProfileTable.new(FIXTURES + "profiles_bad.json", "AudioSuite", PackedStringArray(["hurt", "death"]))
	var text := "\n".join(table.validate(Sfx.has_named))
	check(text.contains("default 缺少動作「death」"), "validation requires every action in default")
	check(text.contains("引用不存在的聲音"), "validation flags a sound that does not exist")
	check(text.contains("形成迴圈"), "validation flags an extends cycle")
	check(text.contains("extends 不存在的「test_no_such_profile」"), "validation flags a missing extends target")
	check(text.contains("不認得的動作「flying」"), "validation flags an unknown action")
	check(text.contains("要是字串或字串陣列"), "validation flags a wrong value type")
	check(table.resolve(&"a", &"death", {}, Sfx.has_named) == &"", "a cyclic extends chain still resolves without hanging")


func _test_weapon_sounds() -> void:
	for kind in WeaponSounds.KINDS:
		check(WeaponSounds.table().raw_default().has(kind), "weapon sounds default covers %s" % kind)
	check(WeaponSounds.name_for(&"test_no_such_weapon", &"empty") == &"empty", "unknown weapon uses the default empty-click")
	check(WeaponSounds.name_for(&"", &"reload_done") == &"reload_done", "no weapon uses the default")
	WeaponSounds.play(null, &"reload_start", -80.0)
	check(true, "playing with no weapon does not fail")
	for file in DirAccess.get_files_at("res://data/weapons"):
		if file.ends_with(".tres"):
			var weapon := load("res://data/weapons/" + file) as WeaponData
			for kind in ["reload_start", "reload_done", "empty"]:
				check(WeaponSounds.name_for(weapon.id, StringName(kind)) != &"", "weapon %s has a %s sound" % [weapon.id, kind])


func _test_character_sounds() -> void:
	for kind in CharacterSounds.KINDS:
		check(CharacterSounds.table().raw_default().has(kind), "character sounds default covers %s" % kind)
	check(CharacterSounds.name_for(&"test_no_such_enemy", &"death") == &"kill_enemy", "unregistered enemy uses the default death sound")
	check(CharacterSounds.name_for(&"test_no_such_enemy", &"attack") == &"shot_enemy", "unregistered enemy uses the default attack sound")
	check(CharacterSounds.name_for(&"player", &"hurt") == &"player_hurt", "the player has its own hurt sound")
	for category in ["melee", "ranged", "beam", "charge", "explosive", "support"]:
		check(CharacterSounds.name_for(&"grunt", &"telegraph", {"attack_category": category}) != &"", "telegraph sound exists for %s attacks" % category)
	for file in DirAccess.get_files_at("res://data/enemies"):
		if file.ends_with(".tres"):
			var enemy := load("res://data/enemies/" + file) as EnemyData
			var death_sound := CharacterSounds.name_for(enemy.id, &"death")
			if enemy.id == &"atropos":
				check(death_sound == &"", "the living captain has no death sound")
			else:
				check(death_sound != &"", "enemy %s has a death sound" % enemy.id)


func _test_loadout_switch_signal() -> void:
	var loadout := Loadout.new()
	var pistol := load("res://data/weapons/pistol.tres") as WeaponData
	var rifle := load("res://data/weapons/rifle.tres") as WeaponData
	loadout.reset(pistol)
	var switches := [0]
	loadout.weapon_switched.connect(func() -> void: switches[0] += 1)
	loadout.equip(rifle)
	check(switches[0] == 1, "picking up a new weapon emits weapon_switched")
	loadout.equip(rifle)
	check(switches[0] == 1, "re-picking the same weapon does not emit weapon_switched")
	loadout.cycle(1)
	check(switches[0] == 2, "cycling weapons emits weapon_switched")
	loadout.select(loadout.active_slot)
	check(switches[0] == 2, "selecting the current weapon does not emit weapon_switched")


## 槍械與近戰（NE-157）：每把武器的射擊聲是錄音素材、有變體、彼此不共用檔案；換彈與空槍依武器類型不同；近戰出手與命中是錄音素材。
func _test_gun_sounds() -> void:
	for kind: StringName in [&"reload_start", &"reload_mid", &"reload_done", &"empty"]:
		var id := WeaponSounds.name_for(&"test_weapon_without_a_profile", kind)
		check(id == kind and Sfx.source_of(id) == &"file", "unprofiled weapons have a recorded default for %s" % kind)
	var owners: Dictionary = {}
	var reload_ids: Dictionary = {}
	for file in DirAccess.get_files_at("res://data/weapons"):
		if not file.ends_with(".tres"):
			continue
		var weapon := load("res://data/weapons/" + file) as WeaponData
		check(Sfx.source_of(weapon.fire_sound) == &"file", "weapon %s fire sound %s plays from files" % [weapon.id, weapon.fire_sound])
		check(Sfx.bank().variants(weapon.fire_sound).size() >= 2, "weapon %s fire sound has at least two variants" % weapon.id)
		for stream: AudioStream in Sfx.bank().variants(weapon.fire_sound):
			check(stream.get_length() <= 2.0, "weapon %s fire variant is short enough to overlap in a firefight (%.2fs)" % [weapon.id, stream.get_length()])
		for path in Sfx.bank().files_of(weapon.fire_sound):
			check(not owners.has(path) or owners[path] == weapon.fire_sound, "fire sound files are not shared between weapons: %s" % path)
			owners[path] = weapon.fire_sound
		for kind in ["reload_start", "reload_mid", "reload_done", "empty"]:
			var id := WeaponSounds.name_for(weapon.id, StringName(kind))
			check(Sfx.source_of(id) == &"file", "weapon %s %s plays from files (%s)" % [weapon.id, kind, id])
			if kind == "reload_start":
				reload_ids[id] = true
	check(reload_ids.size() >= 5, "reload sounds differ by weapon family (%d)" % reload_ids.size())
	check(CharacterSounds.name_for(&"sniper", &"attack") != CharacterSounds.name_for(&"grunt", &"attack"), "the sniper's shot differs from a grunt's")
	check(Sfx.source_of(CharacterSounds.name_for(&"grunt", &"attack")) == &"file", "enemy shots play from files")
	check(Sfx.source_of(&"shot_enemy") == &"file" and not Sfx.bank().files_of(&"shot_enemy").is_empty() and owners.has(Sfx.bank().files_of(&"shot_enemy")[0]) == false, "enemy shots do not reuse a player weapon's files")
	for id in MeleeData.combo():
		var sounds: Dictionary = MeleeData.attack(str(id))["sounds"]
		check(Sfx.source_of(StringName(sounds["swing"])) == &"file" and Sfx.source_of(StringName(sounds["hit"])) == &"file", "melee %s swing and hit play from files" % id)
	check(Sfx.source_of(&"finisher") == &"file", "the finisher plays from files")
	var master := AudioServer.get_bus_index(&"Master")
	var limiters := 0
	for i in AudioServer.get_bus_effect_count(master):
		limiters += 1 if AudioServer.get_bus_effect(master, i) is AudioEffectHardLimiter else 0
	check(limiters == 1, "the master bus has exactly one hard limiter against clipping (%d)" % limiters)


## 受擊與角色（NE-158）：材質、跳彈、弱點、格擋、爆炸、敵人與玩家的受擊與死亡都是錄音素材，且機械、人形、生物彼此不同。
func _test_impact_and_character_sounds() -> void:
	var material_files: Dictionary = {}
	for material in HitFeedback.material_ids():
		var def: Dictionary = HitFeedback._data["materials"][material]
		var sound := StringName(str(def["sound"]))
		if sound == &"":
			check(material == "player", "only the player's own material is silent (%s)" % material)
			continue
		_check_event_from_files(sound, "material %s" % material)
		for layer: Dictionary in Sfx._events[String(sound)]["layers"]:
			for name: String in layer["sounds"]:
				for path in Sfx.bank().files_of(StringName(name)):
					check(not material_files.has(path) or material_files[path] == sound, "different material sounds do not share files: %s" % path)
					material_files[path] = sound
	for key in ["ricochet", "weak"]:
		_check_event_from_files(StringName(str(HitFeedback._data[key]["sound"])), key)
	for event in [&"impact_bullet", &"impact_pellet", &"impact_laser", &"impact_rail", &"kill_enemy", &"death_humanoid", &"death_machine", &"death_creature",
			&"player_hurt", &"player_hurt_heavy", &"player_low_health", &"player_death"]:
		_check_event_from_files(event, "event %s" % event)
	for sound in [&"block", &"player_block", &"parry", &"guard_break", &"enemy_shield_absorb", &"enemy_shield_break", &"enemy_guard_block", &"explosion", &"explosion_small",
			&"hurt", &"hurt_heavy", &"player_hit", &"player_hit_heavy", &"low_health", &"kill", &"hit"]:
		check(Sfx.source_of(sound) == &"file", "%s plays from files" % sound)
	var death := {}
	var hurt := {}
	for id in [&"grunt", &"turret", &"shock_hound", &"drone", &"sniper", &"warden"]:
		death[id] = CharacterSounds.name_for(id, &"death")
		hurt[id] = CharacterSounds.name_for(id, &"hurt")
		check(hurt[id] != &"" and Sfx.source_of(hurt[id]) == &"file", "%s has a recorded hurt sound (%s)" % [id, hurt[id]])
		check(death[id] != &"" and Sfx.has_event(death[id]), "%s has a death event (%s)" % [id, death[id]])
	check(death[&"grunt"] != death[&"turret"] and death[&"turret"] != death[&"shock_hound"] and death[&"grunt"] != death[&"shock_hound"], "humanoid, machine and creature deaths differ")
	check(death[&"drone"] == death[&"turret"] and hurt[&"drone"] == hurt[&"warden"], "drones and bosses of the machine family share its voice")
	check(hurt[&"sniper"] == hurt[&"grunt"], "humanoids share the humanoid hurt voice")
	check(CharacterSounds.name_for(&"player", &"hurt") != hurt[&"grunt"], "the player's hurt voice differs from the enemies'")
	check(CharacterSounds.name_for(&"player", &"death") == &"player_death" and Sfx.source_of(&"death_player") == &"file", "the player has a recorded death sound")
	check(CharacterSounds.name_for(&"test_no_such_enemy", &"death") == &"kill_enemy", "an unregistered enemy still dies with a sound")
	for file in DirAccess.get_files_at("res://data/enemies"):
		if file.ends_with(".tres"):
			var enemy := load("res://data/enemies/" + file) as EnemyData
			check(CharacterSounds.table().has_profile(enemy.id), "enemy %s has a sound profile" % enemy.id)


## 命中聲（NE-600）：每種至少五個錄音、不含合成音與卡通拳擊素材；依距離選匯流排與音量、連射變小、接在槍聲後面、殘響跟著區段。
func _test_hit_space() -> void:
	var clips: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://assets_src/audio/pipeline.json")) as Dictionary)["sfx"]
	var checked := 0
	for id: String in clips:
		if str((clips[id] as Dictionary).get("bus", "")) != "HitNear":
			continue
		checked += 1
		check(Sfx.bank().bus(StringName(id)) == &"HitNear" and Sfx.bank().files_of(StringName(id)).size() >= 5, "%s has at least five recordings and sits in the room" % id)
		for variant: Dictionary in clips[id]["variants"]:
			for layer: Dictionary in variant.get("layers", [variant]):
				var pack := str(layer["pack"])
				check(CHOSEN_OLD_HITS.has(id) or not pack.begins_with("synth_") and not BANNED_HIT_PACKS.has(pack), "%s uses a recording, not %s" % [id, pack])
	for id in CHOSEN_OLD_HITS:
		check(clips.has(id), "%s is still the sound the user picked" % id)
	check(checked >= 40, "every hit sound is covered (%d)" % checked)
	for error in HitSpace.validate():
		check(false, error)
	for profile: String in Ambience._profiles:
		check((HitSpace._data["zones"] as Dictionary).has(profile), "zone %s says what kind of space it is" % profile)
	HitSpace.reset()
	var player := Node2D.new()
	player.add_to_group(&"player")
	runner.add_child(player)
	var near := HitSpace.at(player.global_position + Vector2(80.0, 0.0), true)
	check(near["bus"] == &"HitNear" and is_zero_approx(near["volume_db"]) and is_zero_approx(near["delay"]), "a hit at hand is dry, full and immediate without a recent shot")
	var far := HitSpace.at(player.global_position + Vector2(600.0, 0.0), false, false)
	check(far["bus"] == &"HitFar" and far["volume_db"] < -4.0, "a hit off screen is quieter and goes through the far bus")
	HitSpace._repeats = 0
	var levels: Array[float] = []
	for i in 5:
		HitSpace._last_hit_msec = GameClock.msec() - 100
		levels.append(HitSpace.at(player.global_position)["volume_db"])
	check(levels[0] < 0.0 and levels[2] < levels[1] and levels[4] >= -5.0, "each further hit of a burst is a little quieter, down to a floor: %s" % [levels])
	var pellet: float = HitSpace.at(player.global_position)["volume_db"]
	check(is_equal_approx(pellet, levels[4]), "pellets of one blast count as one hit")
	HitSpace._last_hit_msec = GameClock.msec() - 1000
	check(is_zero_approx(HitSpace.at(player.global_position)["volume_db"]), "a pause brings the next hit back to full")
	HitSpace.shot_fired()
	check(HitSpace.at(player.global_position, true)["delay"] > 0.02, "a point blank hit waits for the gunshot")
	player.queue_free()
	HitSpace.apply_zone(&"rooftop")
	var open_air := HitSpace.reverb_of(&"HitFar").wet
	var near_wet := HitSpace.reverb_of(&"HitNear").wet
	HitSpace.apply_zone(&"shaft")
	check(HitSpace.reverb_of(&"HitFar").wet > open_air and open_air > near_wet, "a shaft echoes more than a rooftop, and far hits more than near ones")
	HitSpace.apply_zone(&"")
	HitSpace.reset()


func _check_event_from_files(event: StringName, label: String) -> void:
	check(Sfx.has_event(event), "%s exists" % label)
	for layer: Dictionary in Sfx._events.get(String(event), {}).get("layers", []):
		for name: String in layer["sounds"]:
			check(Sfx.source_of(StringName(name)) == &"file", "%s layer sound %s plays from files" % [label, name])


## 介面音效（BG-110）：資料沒錯、走介面匯流排與自己的發聲位、連續觸發有上限、缺資料安靜略過。
func _test_ui_sounds() -> void:
	var errors := UiSound.validate()
	check(errors.is_empty(), "ui sound data has no errors: %s" % ", ".join(errors))
	# UI 線的介面事件表（data/ui/ui_cues.json）每一個都有介面音效。
	for event in UiCue.names():
		check(UiSound.has_event(StringName(event)), "ui event %s has an interface sound" % event)
	check(AudioServer.get_bus_index(&"UI") >= 0, "the UI bus exists for its own volume slider")
	var heard: Array[StringName] = []
	var listen := func(id: StringName) -> void: heard.append(id)
	Sfx.sound_played.connect(listen)
	Sfx.play(&"ui_confirm", -6.0, 0.0)
	var on_ui := false
	for player in UiSound._players:
		on_ui = on_ui or (player.playing and player.bus == &"UI")
	check(heard.has(&"ui_confirm") and on_ui, "legacy Sfx.play of a ui_ sound plays on the UI bus through UiSound")
	Sfx._limit_times.clear()
	var allowed := 0
	for i in 6:
		allowed += 1 if UiSound.play(&"ui_cursor") else 0
	check(allowed == 2, "rapid cursor moves are capped by the data limit (%d of 6 played)" % allowed)
	check(not UiSound.play(&"test_no_such_ui_event"), "a missing ui event stays silent without failing")
	# 近戰命中的輕重（BG-112）：重招壓低音高、疊重量層；沒標的當輕招，不認得的退回輕招。
	check(MeleeHitSounds.validate().is_empty(), "melee hit sound data has no errors: %s" % ", ".join(MeleeHitSounds.validate()))
	var light_set := MeleeHitSounds.for_reaction("light")
	var heavy_set := MeleeHitSounds.for_reaction("heavy")
	check(float(heavy_set["pitch"]) < float(light_set["pitch"]) and heavy_set["weight"] != &"" and light_set["weight"] == &"" and float(heavy_set["volume_db"]) > float(light_set["volume_db"]), "heavy melee hits are lower, louder and carry a weight layer")
	check(MeleeHitSounds.for_reaction("") == light_set and MeleeHitSounds.for_reaction("test_no_such_reaction") == light_set, "untagged and unknown reactions use the light set")
	# 戰鬥混音（BG-111）：敵人的槍聲與叫聲走加了低通的敵人匯流排，玩家的槍聲留在 SFX。
	var enemy_bus := AudioServer.get_bus_index(&"SFXEnemy")
	check(enemy_bus >= 0 and AudioServer.get_bus_send(enemy_bus) == &"SFX" and AudioServer.get_bus_effect(enemy_bus, 0) is AudioEffectLowPassFilter, "the enemy bus sends to SFX through a low-pass filter")
	check(Sfx.bank().bus(&"shot_enemy") == &"SFXEnemy" and Sfx.bank().bus(&"death_humanoid") == &"SFXEnemy" and Sfx.bank().bus(&"shot_rifle") == &"", "enemy shots and voices use the enemy bus, the player's guns do not")
	Sfx.stop_all()
	Sfx.play(&"shot_enemy", -10.0, 0.0)
	var enemy_voice := false
	for player in Sfx._players:
		enemy_voice = enemy_voice or (player.playing and player.bus == &"SFXEnemy")
	check(enemy_voice, "an enemy shot actually plays on the enemy bus")
	Sfx.stop_all()
	Sfx.sound_played.disconnect(listen)
	Sfx._limit_times.clear()


## 連發打中同一隻敵人，受擊叫聲不會每發都響。
func _test_hurt_voice_cooldown() -> void:
	await open_level(10.0)
	var enemy := spawn(GRUNT_PATH, 20.0)
	await physics_frames(2)
	Sfx._last_play_msec.erase(&"hurt_humanoid")
	enemy.hurtbox.receive(hit(1))
	var first: int = Sfx._last_play_msec.get(&"hurt_humanoid", -1)
	check(first >= 0, "the first hit makes the enemy cry out")
	await physics_frames(4)
	enemy.hurtbox.receive(hit(1))
	check(Sfx._last_play_msec.get(&"hurt_humanoid", -1) == first, "a second hit right after does not repeat the cry")
	enemy._hurt_voice_left = 0.0
	await physics_frames(2)
	Sfx._last_play_msec.erase(&"hurt_humanoid")
	enemy.hurtbox.receive(hit(1))
	check(Sfx._last_play_msec.has(&"hurt_humanoid"), "after the cooldown the enemy can cry out again")
	# 受擊會掉裝甲碎片，碎片是延遲掛進場景的；多等兩格讓它進場再收關卡，不然結束時會留下孤兒節點。
	await physics_frames(2)
	await end_level(level)


## 機關、拾取、電話亭、介面、移動、環境（NE-159）：都從音檔播。
func _test_world_sounds() -> void:
	for id in [&"jump", &"land", &"dash", &"switch", &"gate", &"power_down", &"power_up", &"emp", &"overclock", &"ability_ready", &"pickup",
			&"crate_break", &"glass_break", &"telegraph", &"beep", &"alarm", &"laser_flash", &"flame", &"ignite", &"spin", &"vent", &"growl",
			&"zap", &"rattle", &"chomp", &"thunder", &"phone_pickup", &"phone_dial", &"phone_hangup", &"phone_ring", &"phone_voice",
			&"ui_move", &"ui_confirm", &"ui_cancel", &"ui_error"]:
		check(Sfx.source_of(id) == &"file", "%s plays from files" % id)
	for id in [&"ui_move", &"ui_confirm", &"ui_cancel", &"ui_error", &"telegraph", &"beep"]:
		for stream: AudioStream in Sfx.bank().variants(id):
			check(stream.get_length() <= 1.0, "interface sound %s is short (%.2fs)" % [id, stream.get_length()])
	check(Sfx.source_of(&"ui_cancel") != &"missing" and Sfx.source_of(&"ui_error") != &"missing", "closing and error sounds are defined")
	for id in Sfx.bank().ids():
		if str(id).begins_with("amb_"):
			check(bool(Sfx.bank().def(StringName(str(id))).get("loop", false)), "ambience %s is marked as a loop" % id)


func _test_footstep_data() -> void:
	var terrain_ids := PackedStringArray()
	for file in DirAccess.get_files_at("res://data/environment/materials"):
		if file.ends_with(".tres"):
			terrain_ids.append(file.trim_suffix(".tres"))
	var errors := Footsteps.validate(terrain_ids)
	check(errors.is_empty(), "footstep data covers every terrain material: %s" % ", ".join(errors))
	check(Footsteps.surface_for_material(&"steel_plate") == &"metal" and Footsteps.surface_for_material(&"concrete") == &"concrete" and Footsteps.surface_for_material(&"asphalt") == &"wet", "terrain materials map to metal, concrete and wet surfaces")
	check(Footsteps.surface_for_material(&"") == &"concrete" and Footsteps.surface_for_material(&"test_no_such_material") == &"concrete", "no material or an unknown one uses the default surface")
	var steps := {}
	for surface in Footsteps.surfaces():
		var step := Footsteps.name_for(surface, &"step")
		var land := Footsteps.name_for(surface, &"land")
		check(Sfx.source_of(step) == &"file" and Sfx.source_of(land) == &"file", "surface %s step and land play from files (%s, %s)" % [surface, step, land])
		steps[step] = true
	check(steps.size() == Footsteps.surfaces().size(), "every surface has its own footstep sound")
	check(Footsteps.surfaces().has(&"wood") and Footsteps.surfaces().has(&"dirt"), "wood and dirt/grass surfaces exist")
	check(Footsteps.name_for(&"wood", &"step") == &"step_wood" and Footsteps.name_for(&"wood", &"land") == &"land_wood", "the wood surface plays its own step and landing sounds")
	check(Footsteps.name_for(&"dirt", &"step") == &"step_dirt" and Footsteps.name_for(&"dirt", &"land") == &"land_dirt", "the dirt/grass surface plays its own step and landing sounds")
	check(Footsteps.name_for(&"concrete", &"step") == &"step_concrete", "an unmarked (default) surface keeps the original concrete footstep")


## 會晃的擺設被玩家穿過的碰觸聲（BG-125）：資料沒錯、名稱歸類對、只有玩家且夠快才響、同一件不連響。
## 過場演員的小動作聲（BG-133）：道具依材質配聲、表外的不發聲、坐下與起身有衣物聲、站著換姿勢不播。
func _test_cutscene_foley() -> void:
	CutsceneFoley.reload_data()
	var errors := CutsceneFoley.validate(Sfx.has_sound)
	check(errors.is_empty(), "cutscene foley data has no errors: %s" % ", ".join(errors))
	var expected := {"hong_letter": "paper", "s11_contract_copy": "paper", "collection_receipt_stamp": "paper", "rin_notebook": "paper",
			"rin_roof_cup": "ceramic", "ali_lounge_soup_bowl": "ceramic", "kettle": "ceramic", "meal_cover": "ceramic",
			"chen_raincoat": "cloth", "watcher_black_umbrella": "cloth", "egret_equipment_bag": "cloth", "towel": "cloth",
			"medic_maintenance_key": "keys", "ali_closing_pear": "", "hong_pen": "", "test_audio_unknown": ""}
	for id: String in expected:
		check(CutsceneFoley.kind_for(id) == expected[id], "%s sounds as %s (got %s)" % [id, expected[id], CutsceneFoley.kind_for(id)])
	check(CutsceneFoley.play_prop("ali_closing_pear") == &"", "a prop that is not in the table stays silent")
	check(CutsceneFoley.play_prop("hong_letter") == &"foley_paper", "picking up a letter rustles paper")
	check(CutsceneFoley.play_pose(&"idle", &"sit") == &"brush_cloth" and CutsceneFoley.play_pose(&"sit", &"idle") == &"brush_cloth",
		"sitting down and getting up rustle clothes")
	check(CutsceneFoley.play_pose(&"idle", &"listen") == &"" and CutsceneFoley.play_pose(&"sit", &"lie") == &"",
		"changing between two standing or two low poses makes no sound")


## 會動的場景部件的定點迴圈（BG-131）：資料對得上、最近的部件決定音量、同時發聲的種類有上限、畫面外與過場時不播。
func _test_prop_loops() -> void:
	PropLoops.reload_data()
	var errors := PropLoops.validate(Sfx.has_sound)
	check(errors.is_empty(), "prop loop data has no errors: %s" % ", ".join(errors))
	var expected := {&"anchor_phone_booth__gutter_downpipe": &"gutter", &"harbor_street__steam_manhole": &"steam", &"mezzanine__exhaust_fan": &"vent",
			&"ac_unit": &"ac", &"neon_sign_h": &"neon", &"neon_sign": &"neon", &"basement_door__leaking_pipe": &"drip", &"bowl_steam": &"",
			&"rain_collecting_barrel": &"", &"test_audio_plain_crate": &""}
	for id: StringName in expected:
		check(PropLoops.kind_for(id) == expected[id], "%s loops as %s (got %s)" % [id, expected[id], PropLoops.kind_for(id)])
	for enemy_id: StringName in [&"drone", &"repair_drone", &"searchlight_drone"]:
		check(PropLoops.enemy_kind(enemy_id) == &"drone", "%s hovers with the drone loop" % enemy_id)
	check(PropLoops.enemy_kind(&"grunt") == &"" and PropLoops.enemy_kind(&"insulation_inspector") == &"", "walkers and rail-mounted machines have no hover loop")
	check(PropLoops.kind_for(&"test_audio_basin", PackedStringArray(["drip"])) == &"drip", "a prop that drips gets the drip loop from its own motion")
	check(PropLoops.kind_for(&"test_audio_pipe", PackedStringArray(["flow"])) == &"gutter", "a prop with running water gets the gutter loop")
	for id in [&"prop_loop_gutter", &"prop_loop_steam", &"prop_loop_vent", &"prop_loop_ac", &"prop_loop_neon"]:
		var variants := Sfx.bank().variants(id)
		check(variants.size() == 1 and variants[0] != null, "%s has one loop file" % id)
	check(PropLoops.nearness(0.0, 200.0) == 1.0 and PropLoops.nearness(100.0, 200.0) == 0.25 and PropLoops.nearness(250.0, 200.0) == 0.0,
		"loudness falls off with the square of the distance and is silent past the range")
	var loops := Ambience.prop_loops
	var holder := Node2D.new()
	runner.add_child(holder)
	var camera := Camera2D.new()
	holder.add_child(camera)
	camera.make_current()
	var spots := {&"gutter": 30.0, &"ac": 60.0, &"steam": 100.0, &"vent": 150.0}
	for kind: StringName in spots:
		var emitter := Node2D.new()
		emitter.position = Vector2(spots[kind], 0.0)
		holder.add_child(emitter)
		loops.add(emitter, kind)
	var far := Node2D.new()
	far.position = Vector2(5000.0, 0.0)
	holder.add_child(far)
	loops.add(far, &"neon")
	await runner.get_tree().process_frame
	var gains := loops.target_gains()
	check(gains.size() == 3 and not gains.has(&"vent"), "only the nearest three kinds sound at once (%s)" % [gains])
	check(gains.get(&"gutter", 0.0) > gains.get(&"ac", 0.0) and gains.get(&"ac", 0.0) > gains.get(&"steam", 0.0), "the nearer prop is louder (%s)" % [gains])
	check(not gains.has(&"neon"), "a prop far off screen stays silent")
	for i in 12:
		loops._process(0.1)
	check(loops.is_sounding(&"gutter") and loops.gain(&"gutter") > 0.5, "the nearest loop fades in and plays (%.2f)" % loops.gain(&"gutter"))
	var kitchen := Node.new()
	holder.add_child(kitchen)
	loops.hold(kitchen, &"fridge")
	check(loops.target_gains().get(&"fridge", 0.0) == 1.0, "a cutscene kitchen keeps its fridge running wherever the level camera looks")
	kitchen.free()
	check(not loops.target_gains().has(&"fridge"), "and it stops with the scene")
	var mix_owner := Node.new()
	holder.add_child(mix_owner)
	Ambience.restrict_layers(mix_owner, &"amb_rain")
	check(loops.target_gains().is_empty(), "prop loops go quiet while a cutscene restricts the ambience")
	Ambience.release_layers(mix_owner)
	var before := loops.emitter_count(&"gutter")
	holder.queue_free()
	await runner.get_tree().process_frame
	check(loops.emitter_count(&"gutter") == before - 1, "a prop that leaves the level is dropped from its loop")
	for i in 30:
		loops._process(0.1)
	check(not loops.is_sounding(&"gutter"), "the loop stops once its prop is gone")


func _test_prop_brush() -> void:
	var errors := PropBrushSounds.validate(Sfx.has_event)
	check(errors.is_empty(), "prop brush data has no errors: %s" % ", ".join(errors))
	var expected := {&"anchor_phone_booth__trash_bags": "plastic", &"rain_chase_alley__wet_laundry": "cloth", &"clinic__fern_pot": "foliage",
			&"sunlit_district__street_tree_planter": "foliage", &"harbor_street__fish_cart_street": "cloth", &"dock_warehouse__hoist_chain": "chain",
			&"pawnshop_front__hanging_bulb": "fixture", &"sunlit_noodle_stall__wind_chime": "chime", &"night_harbor__moored_boat": "none", &"test_audio_unknown_prop": "cloth"}
	for id: StringName in expected:
		check(PropBrushSounds.kind_for(id) == expected[id], "%s brushes as %s (got %s)" % [id, expected[id], PropBrushSounds.kind_for(id)])
	check(PropBrushSounds.event_for(&"night_harbor__moored_boat").is_empty(), "a prop marked none stays silent")
	for kind in ["cloth", "plastic", "foliage", "chain", "fixture", "chime"]:
		check(Sfx.has_event(StringName("brush_" + kind)), "the %s brush event exists" % kind)
	for id in [&"brush_cloth", &"brush_plastic", &"brush_foliage", &"brush_chain", &"brush_chime"]:
		check(Sfx.source_of(id) == &"file", "%s plays from files" % id)
		for stream: AudioStream in Sfx.bank().variants(id):
			check(stream.get_length() <= 1.25, "brush sound %s is short (%.2fs)" % [id, stream.get_length()])
	var walk := PropBrushSounds.volume_for(0.33)
	var dash := PropBrushSounds.volume_for(1.0)
	check(is_nan(PropBrushSounds.volume_for(0.05)) and is_nan(PropBrushSounds.volume_for(NAN)), "creeping past or a broken speed makes no sound")
	check(walk < dash and dash <= 0.0, "walking through is quieter than dashing through (%.1f vs %.1f dB)" % [walk, dash])

	var holder := Node2D.new()
	runner.add_child(holder)
	var sprite := Sprite2D.new()
	sprite.material = PropNode.sway_material(1.0, false)
	holder.add_child(sprite)
	var targets: Array[CanvasItem] = [sprite]
	var kick := SwayKick.attach(holder, targets, Rect2(0, 0, 40, 30), 1.0, &"anchor_phone_booth__trash_bags")
	check(kick != null and kick.brush_event() == &"brush_plastic", "the trash bags carry the plastic brush sound")
	var heard: Array[StringName] = []
	var listen := func(id: StringName) -> void: heard.append(id)
	Sfx.sound_played.connect(listen)
	Sfx._limit_times.clear()
	var player_body := CharacterBody2D.new()
	player_body.collision_layer = Layers.PLAYER
	player_body.velocity = Vector2(SwayKick.FULL_SPEED * 0.4, 0.0)
	var enemy_body := CharacterBody2D.new()
	enemy_body.collision_layer = Layers.ENEMY
	enemy_body.velocity = Vector2(SwayKick.FULL_SPEED, 0.0)
	holder.add_child(player_body)
	holder.add_child(enemy_body)
	kick.body_entered.emit(enemy_body)
	kick.blast(holder.global_position + Vector2(-20.0, 15.0), 40.0)
	check(not heard.has(&"brush_plastic"), "an enemy passing or an explosion makes no brush sound")
	kick.body_entered.emit(player_body)
	check(heard.count(&"brush_plastic") == 1, "the player walking through the trash bags rustles them")
	Sfx._limit_times.clear()
	kick.body_entered.emit(player_body)
	check(heard.count(&"brush_plastic") == 1, "brushing the same prop again right away stays quiet")
	kick._brush_ready_at = 0
	check(kick.brush(1.0) and heard.count(&"brush_plastic") == 2, "after the cooldown the prop sounds again")
	var silent := SwayKick.attach(holder, targets, Rect2(0, 0, 40, 30), 1.0, &"night_harbor__moored_boat")
	check(silent != null and not silent.brush(1.0), "a prop marked none never sounds")
	Sfx.sound_played.disconnect(listen)
	Sfx.stop_all()
	Sfx._limit_times.clear()
	holder.queue_free()


## 走路會有腳步聲：依距離計步、停下或在空中沒有、蹲著比較輕。
func _test_footsteps_in_play() -> void:
	await open_level(10.0)
	var player := level.player
	await physics_frames(10)
	var base := Footsteps.played_count
	PadInput.press(&"move_right")
	await physics_frames(90)   # 約 22 格一步，第一步落在第 11～27 格
	PadInput.release(&"move_right")
	var walked := Footsteps.played_count - base
	check(walked >= 3 and walked <= 12, "walking for a second and a half makes a handful of footsteps (%d)" % walked)
	await physics_frames(40)
	base = Footsteps.played_count
	await physics_frames(30)
	check(Footsteps.played_count == base, "standing still makes no footsteps")
	player.global_position.y -= 120.0
	player.velocity = Vector2(120.0, 0.0)
	base = Footsteps.played_count
	await physics_frames(6)
	check(Footsteps.played_count == base, "no footsteps while in the air")
	await physics_frames(60)
	# BG-132：人形敵人走路也有腳步（玩家站著不動），遠在畫面外的不播。
	var guard := spawn(GRUNT_PATH, player.global_position.x / 16.0 + 8.0)
	guard.rig.animator.consume_footfalls()
	await physics_frames(10)
	base = Footsteps.played_count
	await physics_frames(90)
	var heard := Footsteps.played_count - base
	check(not is_nan(guard.rig.footstep_db) and heard >= 1, "a patrolling guard near the player is heard walking (%d)" % heard)
	guard.queue_free()
	var far_guard := spawn(GRUNT_PATH, player.global_position.x / 16.0 + 60.0)
	await physics_frames(10)
	base = Footsteps.played_count
	await physics_frames(60)
	check(Footsteps.played_count == base, "a guard far off screen is not heard (%d)" % (Footsteps.played_count - base))
	far_guard.queue_free()
	# BG-135：飛行無人機飛著時有懸停聲，被擊落就撤掉。
	var drone := spawn("res://data/enemies/drone.tres", player.global_position.x / 16.0 + 6.0, player.global_position.y - 48.0)
	await physics_frames(2)
	check(Ambience.prop_loops.has_emitter(&"drone", drone), "a flying drone hums while it is up")
	drone.hurtbox.receive(lethal())
	await physics_frames(2)
	check(not Ambience.prop_loops.has_emitter(&"drone", drone), "a drone that is shot down stops humming")
	check(is_nan(player._visual.rig.footstep_db), "the player's rig leaves its footfalls to the player")
	await end_level(level)


## 進入關卡時宣告所在區段、離開時宣告空 id；腳下材質查得到。
func _test_zone_signal_and_terrain_surface() -> void:
	var zones: Array[StringName] = []
	var listener := func(id: StringName) -> void: zones.append(id)
	EventBus.zone_changed.connect(listener)
	var data := load("res://data/levels/level_01.tres") as LevelData
	var lvl := await start_level(data)
	await frames(3)
	check(not zones.is_empty() and zones[0] == &"rooftop", "entering level 1 announces its first lighting zone (%s)" % [zones])
	var terrain := lvl.get_tree().get_first_node_in_group(&"terrain") as Terrain
	check(terrain != null, "the terrain registers itself for footstep lookups")
	if terrain != null:
		var material := terrain.material_id_at(lvl.player.global_position + Vector2(0.0, 4.0))
		check(material != &"" and Footsteps.surface_for_material(material) != &"", "the terrain under the player's feet has a material (%s)" % material)
		var outside := terrain.material_id_at(Vector2(-5000.0, 0.0))
		check(Footsteps.surface_for_material(outside) != &"", "a position outside the map still resolves to a surface (%s)" % outside)
	await end_level(lvl)
	await frames(2)
	check(zones.back() == &"", "leaving the level announces an empty zone")
	EventBus.zone_changed.disconnect(listener)


func _test_crossfade_player() -> void:
	var fader := CrossfadePlayer.new(&"Ambience")
	runner.add_child(fader)
	var a := Sfx.bank().variants(&"amb_wind")[0] as AudioStream
	var b := Sfx.bank().variants(&"amb_rain")[0] as AudioStream
	check(fader.play(a, -6.0, 0.5, 0.5, true), "the first stream starts")
	check(not fader.play(a, -6.0, 0.5, 0.5, true), "playing the same stream again does not restart it")
	check(fader.current_stream() == a and fader.is_playing(), "the player reports what is playing")
	check(fader.play(b, -3.0, 0.5, 0.5, true), "a different stream starts a crossfade")
	check(fader.voices_playing() == 2, "both streams play during the crossfade")
	for i in 40:
		fader._process(0.1)
	check(fader.voices_playing() == 1, "the old stream stops once it has faded out")
	check(is_equal_approx(fader._players[fader._active].volume_db, -3.0), "the new stream reaches its target volume")
	var looped := CrossfadePlayer._prepared(a, true)
	check(looped != a and bool(looped.get("loop")) and not bool(a.get("loop")), "looping uses a copy and leaves the shared stream untouched")
	check(CrossfadePlayer._prepared(a, false) == a, "no loop leaves the stream as it is")
	fader.stop(0.2)
	for i in 10:
		fader._process(0.1)
	check(not fader.is_playing() and fader.voices_playing() == 0 and fader.current_stream() == null, "stop fades everything out")
	check(not fader.play(null), "a missing stream is ignored")
	# NE-293: same dB targets/durations, interpolation in amplitude rather than dB.
	fader.stop(0.0)
	fader.play(a, 0.0, 0.0, 0.0, true)
	fader.play(b, 0.0, 1.0, 1.0, true)
	fader._process(0.5)
	check(absf(fader._players[0].volume_linear + fader._players[1].volume_linear - 1.001) < 0.0001, "equal-level crossfade keeps the amplitude at its midpoint")
	fader._process(0.5)
	check(fader.voices_playing() == 1 and is_equal_approx(fader._players[fader._active].volume_db, 0.0), "amplitude fade preserves the original one-second endpoint and stops the old voice")
	fader.play(a, -6.0, 0.8, 0.4, true)
	var incoming := fader._active
	var outgoing := 1 - incoming
	fader._process(0.2)
	check(absf(fader._players[outgoing].volume_linear - 0.5005) < 0.0001, "outgoing amplitude follows its own shorter duration")
	check(absf(fader._players[incoming].volume_linear - lerpf(0.001, db_to_linear(-6.0), 0.25)) < 0.0001, "incoming amplitude follows its own target and longer duration")
	fader._process(0.6)
	check(fader.voices_playing() == 1 and is_equal_approx(fader._players[incoming].volume_db, -6.0), "unequal fade endpoints remain in public dB units")
	var unchanged := fader._players[incoming].volume_linear
	fader.set_volume(-12.0, 0.3)
	fader._process(0.0)
	check(fader._players[incoming].volume_linear == unchanged, "zero delta does not round-trip the active volume")
	fader.stop(0.0)
	fader.play(a, -70.0, 0.3, 0.3, true)
	fader._process(0.3)
	check(absf(fader._players[fader._active].volume_db + 70.0) < 0.002, "an initial target below silent dB still converges")
	fader.set_volume(-59.9, 0.3)
	fader._process(0.3)
	fader.stop(0.4)
	for i in 400:
		fader._process(0.001)
	check(fader.voices_playing() == 0, "small linear gains still reach the original dB stop threshold")
	fader.play(a, 0.0, 0.0, 0.0, true)
	fader.play(b, 0.0, 0.0, 0.0, true)
	fader._process(0.0)
	check(fader.voices_playing() == 1, "zero delta still stops an inactive fade-zero voice already at silence")
	fader.stop(0.0)
	# NE-667：淡出到一半又要回來時，接著同一個聲音往上推，不從別的位置重播。
	fader.play(a, 0.0, 0.0, 0.0, true)
	var leaving := fader._players[fader._active]
	fader.play(b, 0.0, 1.0, 1.0, true)
	fader._process(0.5)
	var faded := leaving.volume_linear
	var stream := leaving.stream
	check(fader.play(a, 0.0, 0.5, 1.0, true, 3.0) and fader._players[fader._active] == leaving and leaving.stream == stream, "returning to a stream that is still fading out takes the same voice back")
	check(is_equal_approx(leaving.volume_linear, faded), "it rises from where it was instead of cutting to silence")
	fader._process(0.5)
	check(is_equal_approx(leaving.volume_db, 0.0), "and reaches full volume again")
	fader.stop(1.0)
	check(fader.play(a, 0.0, 0.5, 0.5, true) and fader._players[fader._active] == leaving, "the same holds after a stop that has not finished fading")
	fader.stop(1.0)
	check(fader.play(a, 0.0, 0.0, 0.0, false) and fader._players[fader._active].stream == a, "a one-shot always starts over")
	fader.stop(0.0)
	fader.queue_free()


func _test_ambience_bus() -> void:
	var bus := AudioServer.get_bus_index(&"Ambience")
	check(bus >= 0, "the Ambience bus exists")
	var listed := false
	for entry in Settings.AUDIO_BUSES:
		listed = listed or entry["bus"] == &"Ambience"
	check(listed, "the settings menu lists an ambience volume slider")
	var previous := Settings.get_volume(&"Ambience")
	Settings.set_volume(&"Ambience", 0.5)
	check(is_equal_approx(AudioServer.get_bus_volume_db(bus), linear_to_db(0.5)), "the ambience slider drives the Ambience bus")
	Settings.set_volume(&"Ambience", previous)


func _test_ambience() -> void:
	check(Ambience.validate().is_empty(), "ambience data has no errors: %s" % ", ".join(Ambience.validate()))
	for file in DirAccess.get_files_at("res://data/lighting"):
		if file.ends_with(".tres"):
			var profile := load("res://data/lighting/" + file) as LightingProfile
			check(Ambience._profiles.has(String(profile.id)), "lighting profile %s has an ambience entry" % profile.id)
	check(Ambience.layers_for(&"rooftop").size() == 2, "the rooftop zone has two ambience layers")
	check(Ambience.layers_for(&"test_no_such_zone").is_empty(), "an unknown zone falls back to the default (silence)")
	Ambience.set_zone(&"shaft")
	await frames(2)
	check(Ambience.playing_layers() == 3, "the shaft zone starts three ambience layers (%d)" % Ambience.playing_layers())
	Ambience.set_zone(&"rooftop")
	await frames(2)
	check(Ambience.current_zone() == &"rooftop" and Ambience.playing_layers() >= 2, "changing zones keeps the matching layers playing")
	Ambience.set_zone(&"")
	for i in Ambience.MAX_LAYERS:
		Ambience.layer_player(i)._process(10.0)
	check(Ambience.playing_layers() == 0, "leaving a level fades the ambience out and stops it")
	Ambience.stop_all(0.0)


func _test_cutscene_ambience() -> void:
	Ambience.set_zone(&"market_gate")
	await frames(2)
	var rain := Ambience.layer_player(0).current_stream()
	check(rain != null and Ambience.playing_layers() == 2, "the market starts with rain and the city bed")
	var first := Node.new()
	var next := Node.new()
	Ambience.restrict_layers(first, &"amb_rain")
	check(Ambience.playing_layers() == 1 and Ambience.layer_player(1).voices_playing() == 0,
			"the booth keeps rain and immediately retires both city voices")
	Ambience.restrict_layers(next, &"amb_rain")
	Ambience.release_layers(first)
	Ambience.set_zone(&"rooftop")
	check(Ambience.current_zone() == &"rooftop" and Ambience.playing_layers() == 1 and Ambience.layer_player(0).current_stream() == rain,
			"the current owner survives a stale release and zone changes without restarting rain")
	Ambience.release_layers(next)
	await frames(3)
	check(Ambience.playing_layers() == 2 and Ambience.layer_player(0).current_stream() == rain,
			"leaving the booth restores the latest zone without restarting rain")
	first.free()
	next.free()
	Ambience.set_zone(&"")
	Ambience.stop_all(0.0)


## 編號體系（NE-163）：素材與位置各自的編號格式、素材目錄與位置登記完整、每個遊戲內的聲音都有位置。
func _test_numbering_and_catalog() -> void:
	var catalog := AudioCatalog.new()
	check(catalog.load_all(), "the asset catalog and slot registry load")
	var errors := catalog.validate()
	check(errors.is_empty(), "catalog and slot data have no errors: %s" % ", ".join(errors.slice(0, 5)))
	var asset_re := RegEx.create_from_string(AudioCatalog.ASSET_ID_PATTERN)
	var slot_re := RegEx.create_from_string(AudioCatalog.SLOT_ID_PATTERN)
	var category_counts: Dictionary = {}
	for id: String in catalog.assets.keys():
		check(slot_re.search(id) == null, "asset id %s cannot be mistaken for a slot id" % id)
		category_counts[id.split("-")[0]] = true
	check(category_counts.size() >= 10, "assets are spread over several categories (%d)" % category_counts.size())
	for slot: Dictionary in catalog.slots:
		check(asset_re.search(str(slot["id"])) == null, "slot id %s cannot be mistaken for an asset id" % slot["id"])
	var targets: Dictionary = {}
	for slot: Dictionary in catalog.slots:
		targets[str(slot["target"])] = slot
		if slot["kind"] == "music":
			check(not Music.track_def(StringName(str(slot["target"]))).is_empty(), "music slot %s names an existing track (%s)" % [slot["id"], slot["target"]])
		else:
			check(Sfx.has_sound(StringName(str(slot["target"]))), "sound slot %s names an existing sound (%s)" % [slot["id"], slot["target"]])
	var fallback_only := ["empty", "reload_start", "reload_mid", "reload_done"]
	for id in Sfx.sound_ids():
		if not fallback_only.has(id) and Sfx.source_of(StringName(id)) == &"file":
			check(targets.has(id), "every sound played from files has a slot: %s" % id)
	for id in Music.track_ids():
		check(targets.has(id), "every music track has a slot: %s" % id)
	for slot: Dictionary in catalog.slots:
		if slot["kind"] == "sfx" and Sfx.source_of(StringName(str(slot["target"]))) == &"file":
			check(not (slot["current"] as Array).is_empty(), "slot %s lists the assets it currently uses" % slot["id"])
	var found := catalog.search("gun-0031")
	check(found.has("GUN-0031"), "searching by asset id finds it")
	check(catalog.search("firearm", "GUN").all(func(id: String) -> bool: return id.begins_with("GUN-")), "searching can be limited to one category")
	check(catalog.search("zzzz no such asset").is_empty(), "a search with no match returns nothing")
	check(catalog.load_preview("GUN-9999") == null, "a missing preview returns null instead of failing")
	if catalog.has_preview("GUN-0031"):
		var preview := catalog.load_preview("GUN-0031")
		check(preview != null and preview.get_length() > 0.1, "a preview file loads and has sound")


func _test_placement_doc() -> void:
	var catalog := AudioCatalog.new()
	catalog.load_all()
	var slot_ids: Array = catalog.slots.map(func(s: Dictionary) -> String: return str(s["id"]))
	var shipped := PlacementDoc.new()
	check(shipped.load_doc(), "the shipped placement list loads")
	var errors := shipped.validate(catalog.assets, slot_ids)
	check(errors.is_empty(), "the shipped placement list matches the registry: %s" % ", ".join(errors.slice(0, 5)))
	check(shipped.slot_ids().size() == slot_ids.size(), "every slot has exactly one row (%d / %d)" % [shipped.slot_ids().size(), slot_ids.size()])
	# 在複本上測試寫入，不動真正的文件。
	var copy_path := "user://test_audio_placements.md"
	DirAccess.copy_absolute(ProjectSettings.globalize_path(PlacementDoc.PATH), ProjectSettings.globalize_path(copy_path))
	var doc := PlacementDoc.new()
	check(doc.load_doc(copy_path), "a copy of the list loads")
	var first_slot := str(slot_ids[0])
	# 真正的文件裡可能已經有人在實驗室挑過（預計使用、手動放入）；先在複本上清空這一列，測試才不依賴文件的內容。
	check(doc.set_planned(first_slot, PackedStringArray()) and doc.set_manual(first_slot, false), "a row's plan can be cleared")
	var before := FileAccess.get_file_as_string(copy_path).split("\n")
	check(doc.planned(first_slot).is_empty() and not doc.is_manual(first_slot), "a cleared row has no plan and is not marked manual")
	check(doc.set_planned(first_slot, PackedStringArray(["GUN-0001", "GUN-0002"])), "writing a plan succeeds")
	check(doc.planned(first_slot) == PackedStringArray(["GUN-0001", "GUN-0002"]), "the plan reads back")
	check(is_zero_approx(doc.planned_start(first_slot)), "a plan without a start begins at the start of the track")
	check(doc.set_planned(first_slot, PackedStringArray(["MUS-0001", "MUS-0002"]), 45.5) and doc.planned(first_slot) == PackedStringArray(["MUS-0001", "MUS-0002"]) and is_equal_approx(doc.planned_start(first_slot), 45.5), "a sting's start sits behind the first id and the ids read back unchanged")
	check(doc.planned_text(first_slot).begins_with("MUS-0001@45.5"), "the start is written as id@seconds (%s)" % doc.planned_text(first_slot))
	check(doc.set_planned(first_slot, PackedStringArray(["GUN-0001", "GUN-0002"])) and is_zero_approx(doc.planned_start(first_slot)), "writing a plan without a start clears the old start")
	check(doc.set_manual(first_slot, true) and doc.is_manual(first_slot), "marking a row as placed by hand works")
	var after := FileAccess.get_file_as_string(copy_path).split("\n")
	var changed := 0
	for i in before.size():
		changed += 1 if before[i] != after[i] else 0
	check(before.size() == after.size() and changed == 1, "only the edited row changes in the file (%d lines)" % changed)
	var reread := PlacementDoc.new()
	reread.load_doc(copy_path)
	check(reread.planned(first_slot) == PackedStringArray(["GUN-0001", "GUN-0002"]) and reread.is_manual(first_slot), "a fresh load sees the written values")
	check(reread.current(first_slot) == doc.current(first_slot), "the current-assets column is untouched")
	check(not doc.set_planned("P-XXX-999", PackedStringArray(["GUN-0001"])), "an unknown slot cannot be written")
	check(not doc.has_changed_on_disk(), "no change is reported right after our own write")
	# 外部編輯：直接改檔案的另一列，實驗室應該偵測到、重載，而且我們的寫入不會蓋掉它。
	var other_slot := str(slot_ids[1])
	var text := FileAccess.get_file_as_string(copy_path)
	var edited := PlacementDoc.new()
	edited.load_doc(copy_path)
	var row_text := "| %s |" % other_slot
	var lines := text.split("\n")
	for i in lines.size():
		if lines[i].begins_with(row_text):
			var cells := PlacementDoc._split(lines[i])
			cells[PlacementDoc.COL_PLANNED] = "IMP-0005"
			lines[i] = "| " + " | ".join(cells) + " |"
	OS.delay_msec(1100)  # 修改時間的解析度是秒
	var file := FileAccess.open(copy_path, FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	check(doc.has_changed_on_disk(), "an edit made elsewhere is detected")
	check(doc.set_planned(first_slot, PackedStringArray(["GUN-0003"])), "writing after an outside edit still works")
	var merged := PlacementDoc.new()
	merged.load_doc(copy_path)
	check(merged.planned(other_slot) == PackedStringArray(["IMP-0005"]) and merged.planned(first_slot) == PackedStringArray(["GUN-0003"]), "an outside edit and our write are both kept")
	# 看不出編號的文字要被檢查指出來。
	doc.set_planned(first_slot, PackedStringArray())
	var raw := PlacementDoc.new()
	raw.load_doc(copy_path)
	raw._lines[raw._rows[first_slot]] = raw._lines[raw._rows[first_slot]].replace("|  | [x]", "| 隨便一個 | [x]")
	check("\n".join(raw.validate(catalog.assets, slot_ids)).contains("看不出素材編號"), "free text without an asset id is flagged")
	raw._lines[raw._rows[first_slot]] = raw._lines[raw._rows[first_slot]].replace("| 隨便一個 |", "| GUN-9998 |")
	check("\n".join(raw.validate(catalog.assets, slot_ids)).contains("不存在的素材"), "an asset id that is not in the catalog is flagged")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(copy_path))
	check(not PlacementDoc.new().load_doc("user://test_audio_no_such_placements.md"), "a missing list file does not crash")


## 實驗室寫回音量與淡化秒數：預覽不寫入、範圍驗證、備份、只改指定欄位、壞路徑不憑空建立。
func _test_data_writer() -> void:
	var path := "user://test_audio_writer.json"
	DirAccess.copy_absolute(ProjectSettings.globalize_path(FIXTURES + "bank_ok.json"), ProjectSettings.globalize_path(path))
	var before := FileAccess.get_file_as_string(path)
	var change := {"path": ["sounds", "test_audio_one", "volume_db"], "value": -6.0}
	var preview := AudioDataWriter.apply(path, [change], true)
	check((preview["diff"] as PackedStringArray).size() == 1 and (preview["diff"][0] as String).contains("-3") and (preview["diff"][0] as String).contains("-6"), "a preview lists the difference: %s" % [preview["diff"]])
	check(FileAccess.get_file_as_string(path) == before and not FileAccess.file_exists(path + ".bak"), "a preview writes nothing")
	var saved := AudioDataWriter.apply(path, [change])
	check((saved["errors"] as PackedStringArray).is_empty() and saved["backup"] == path + ".bak", "saving succeeds and reports the backup")
	check(FileAccess.get_file_as_string(path + ".bak") == before, "the backup is the original file")
	var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(is_equal_approx(float(parsed["sounds"]["test_audio_one"]["volume_db"]), -6.0) and parsed["sounds"].has("test_audio_two"), "only the edited field changes")
	check((AudioDataWriter.apply(path, [change])["diff"] as PackedStringArray).is_empty(), "saving the same value again is a no-op")
	var too_loud := AudioDataWriter.apply(path, [{"path": ["sounds", "test_audio_one", "volume_db"], "value": 99.0}])
	check(not (too_loud["errors"] as PackedStringArray).is_empty() and is_equal_approx(float(JSON.parse_string(FileAccess.get_file_as_string(path))["sounds"]["test_audio_one"]["volume_db"]), -6.0), "an out-of-range value is rejected and nothing is written")
	var missing := AudioDataWriter.apply(path, [{"path": ["sounds", "test_audio_no_such", "volume_db"], "value": 1.0}])
	check(not (missing["errors"] as PackedStringArray).is_empty(), "a path that does not exist is an error, not created")
	check(not (AudioDataWriter.apply("user://test_audio_no_such_writer.json", [change])["errors"] as PackedStringArray).is_empty(), "a missing data file is reported")
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))


## 備選素材（NE-164）：每個位置至少十個、種類相符；音樂每種用途至少十首；新來源都複查過授權；預聽檔齊全。
func _test_candidate_pool() -> void:
	var catalog := AudioCatalog.new()
	catalog.load_all()
	var errors := catalog.validate(10)
	check(errors.is_empty(), "every slot has at least ten candidates: %s" % ", ".join(errors.slice(0, 3)))
	for slot: Dictionary in catalog.slots:
		var wanted: Array = [slot["category"]] + slot.get("also", [])
		var matching := 0
		for aid: String in slot["candidates"]:
			matching += 1 if wanted.has(aid.split("-")[0]) else 0
			check((aid.begins_with("MUS-")) == (slot["kind"] == "music") or not (slot["kind"] == "music") and not aid.begins_with("MUS-"), "slot %s candidate %s has the right kind" % [slot["id"], aid])
		check(matching >= 10, "slot %s has ten candidates of a fitting category (%d)" % [slot["id"], matching])
	var hints := _read_source_json("res://assets_src/audio/hints.json")
	var uses := {}
	for key: String in (hints.get("music", {}) as Dictionary).keys():
		for use: String in hints["music"][key].get("best_for", []):
			uses[use] = int(uses.get(use, 0)) + 1
	for use in ["menu", "calm", "tense", "combat", "boss", "safe", "emotional", "victory", "defeat", "underground", "lab", "garden", "rooftop"]:
		check(int(uses.get(use, 0)) >= 10, "music use '%s' has at least ten tracks (%d)" % [use, int(uses.get(use, 0))])
	var license_check := _read_source_json("res://assets_src/audio/license_check.json")
	check(int(license_check.get("pages", 0)) > 0 and (license_check.get("problems", []) as Array).is_empty(), "the latest license re-check of every source page found no problems")
	var manifest := _read_source_json(MANIFEST_PATH)
	var pack_ids := {}
	for pack: Dictionary in manifest.get("packs", []):
		pack_ids[str(pack["id"])] = true
	for id: String in catalog.assets.keys():
		check(pack_ids.has(str(catalog.assets[id]["pack"])), "asset %s comes from a pack in the source manifest" % id)
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(AudioCatalog.AUDITION_DIR)) and not DirAccess.get_files_at(AudioCatalog.AUDITION_DIR).is_empty():
		var missing := 0
		for id: String in catalog.assets.keys():
			missing += 0 if catalog.has_preview(id) else 1
		check(missing == 0, "every asset has an audition preview (%d missing; run tools/audio/build_candidates.py)" % missing)


func _test_source_counts() -> void:
	var counts: Dictionary = Sfx.source_counts()
	check(int(counts["file"]) + int(counts["synth"]) + int(counts.get("missing", 0)) == Sfx.sound_ids().size(), "source counts add up to the number of sounds")
	check(int(counts["synth"]) > 0 or int(counts["file"]) > 0, "at least one sound source exists")


## 近戰武器的聲音（NE-261）：五把各有自己的揮動、命中與待機聲；重的比輕的長；連段一段一個聲音、最後一段最重；
## 揮空不播命中聲、命中不播揮空聲；待機聲拿在手上才響，收起武器就停。
func _test_melee_weapon_sounds() -> void:
	var shorts := {"melee_blade": "blade", "melee_dagger": "dagger", "melee_glaive": "glaive", "melee_maul": "maul", "melee_whip": "whip"}
	var idles := {}
	for id: String in shorts:
		var weapon := load("res://data/weapons/melee/%s.tres" % id) as WeaponData
		var moves := MeleeData.set_of(weapon)
		var prefix := "melee_%s_" % shorts[id]
		check(moves.validate().is_empty(), "%s 的招式資料沒有錯誤：%s" % [id, ", ".join(moves.validate())])
		var own := true
		for move: String in (moves._data["attacks"] as Dictionary).keys():
			var sounds: Dictionary = moves.attack(move)["sounds"]
			for key: String in ["swing", "hit"]:
				own = own and str(sounds[key]).begins_with(prefix) and Sfx.has_named(StringName(str(sounds[key])))
		check(own, "%s 的每一招都用自己的揮動聲與命中聲" % id)
		var idle := moves.idle_sound()
		check(String(idle).begins_with(prefix) and not Sfx.bank().variants(idle).is_empty() and not idles.has(idle), "%s 有自己的待機聲" % id)
		idles[idle] = true
		var guards_own := true
		for kind: String in ["block", "parry"]:
			var guard := moves.guard_sound(kind, &"player_block")
			guards_own = guards_own and String(guard) == prefix + kind and not Sfx.bank().variants(guard).is_empty()
		check(guards_own, "%s 格擋與完美格擋各有自己的聲音" % id)
		check(Sfx.sound_length(StringName(prefix + "swing_heavy")) > Sfx.sound_length(StringName(prefix + "swing_a"))
				and Sfx.sound_length(StringName(prefix + "hit_heavy")) > Sfx.sound_length(StringName(prefix + "hit")), "%s 重的揮動聲與命中聲比輕的長" % id)
		var combo := moves.combo()
		if combo.size() >= 2:
			var first: Dictionary = moves.attack(str(combo[0]))["sounds"]
			var last: Dictionary = moves.attack(str(combo[combo.size() - 1]))["sounds"]
			check(str(last["swing"]) == prefix + "swing_heavy" and str(last["hit"]) == prefix + "hit_heavy" and str(first["swing"]) != str(last["swing"]),
					"%s 連段最後一段用最重的聲音" % id)
	# 沒有寫待機聲的招式組（預設的徒手連段）沒有待機聲，也不算錯。
	check(MeleeData.default_set().idle_sound().is_empty(), "沒有近戰武器時沒有待機聲")
	check(MeleeData.default_set().guard_sound("block", &"player_block") == &"player_block", "沒有寫格擋聲的招式組用臂盾的聲音")
	var broken := (MeleeData.set_of(load("res://data/weapons/melee/melee_blade.tres") as WeaponData)._data as Dictionary).duplicate(true)
	broken["guard_sounds"] = {"block": 3}
	check("".join(MeleeSet.definition_problems(broken, "test")).contains("guard_sounds"), "格擋聲寫錯格式時指出是哪一欄")

	await open_level(10.0)
	var player := level.player
	var heard: Array[String] = []
	var listen := func(sound: StringName) -> void: heard.append(String(sound))
	Sfx.sound_played.connect(listen)
	player.loadout.reset(load("res://data/weapons/melee/melee_blade.tres") as WeaponData)
	player.aim_dir = Vector2.RIGHT
	player.facing = 1
	await physics_frames(45)
	var hum := player.find_child("MeleeHum", true, false) as MeleeHum
	check(hum != null and hum.sounding() == &"melee_blade_idle" and hum.gain() > 0.9, "拿著熱能長刀時響它的待機聲")
	heard.clear()
	for step in 3:
		player._melee_cooldown_left = 0.0
		player._try_melee()
		await _melee_done(player)
	var swings := heard.filter(func(sound: String) -> bool: return sound.begins_with("melee_blade_"))
	check(swings == ["melee_blade_swing_a", "melee_blade_swing_b", "melee_blade_swing_heavy"], "揮空的三段各播自己的揮動聲、不播命中聲（%s）" % ", ".join(swings))
	# 大錘的三下連起手（拖、轉、舉）都有自己的聲音，三下沒有一個重複。
	player.loadout.reset(load("res://data/weapons/melee/melee_maul.tres") as WeaponData)
	heard.clear()
	for step in 3:
		player._melee_cooldown_left = 0.0
		player._try_melee()
		await _melee_done(player)
	var blows := heard.filter(func(sound: String) -> bool: return sound.begins_with("melee_maul_") and not sound.ends_with("_idle"))
	check(blows == ["melee_maul_drag", "melee_maul_swing_scoop", "melee_maul_turn", "melee_maul_swing_turn", "melee_maul_raise", "melee_maul_swing_heavy"], "大錘三下的起手與揮空各有自己的聲音（%s）" % ", ".join(blows))
	player.loadout.reset(load("res://data/weapons/melee/melee_blade.tres") as WeaponData)
	await physics_frames(50)
	var enemy := spawn(GRUNT_PATH, 10.0)
	enemy.position = Vector2(player.global_position.x + 24.0, FLOOR_Y)
	enemy.data = enemy.data.duplicate()
	enemy.data.detect_range = 0.0
	enemy.data.attack_range = 0.0
	enemy.data.move_speed = 0.0
	enemy.health.setup(999, 0.0)
	player.aim_dir = Vector2.RIGHT
	player.facing = 1
	heard.clear()
	player._melee_cooldown_left = 0.0
	player._try_melee()
	await _melee_done(player)
	swings = heard.filter(func(sound: String) -> bool: return sound.begins_with("melee_blade_"))
	check(swings == ["melee_blade_hit"], "命中時播命中聲、不播揮空聲（%s）" % ", ".join(swings))
	player._interrupt_melee()
	heard.clear()
	var hit := DamageInfo.create(1, Combat.Team.ENEMY, &"test")
	player._on_block(hit, player.global_position)
	player._on_parry(hit, player.global_position)
	check(heard.has("melee_blade_block") and heard.has("melee_blade_parry") and not heard.has("player_block") and not heard.has("parry"),
			"拿熱能長刀格擋時播長刀的聲音（%s）" % ", ".join(heard))
	player.loadout.reset(load("res://data/weapons/pistol.tres") as WeaponData)
	await physics_frames(40)
	check(hum != null and hum.sounding() == &"", "換成槍之後待機聲停止")
	heard.clear()
	player._on_block(hit, player.global_position)
	player._on_parry(hit, player.global_position)
	check(heard.has("player_block") and heard.has("parry") and not heard.any(func(sound: String) -> bool: return sound.begins_with("melee_")),
			"拿槍格擋時還是臂盾的聲音（%s）" % ", ".join(heard))
	Sfx.sound_played.disconnect(listen)
	await end_level(level)


func _melee_done(player: Player) -> void:
	var ticks := 240
	while player._melee_phase != Player.MeleePhase.NONE and ticks > 0:
		await physics_frames(1)
		ticks -= 1


## Local lighting variants keep the soundscape of their parent area.
func _test_readability_audio_mapping() -> void:
	for entry: Array in [["res://data/levels/ch2_lounge_front.tres", &"market"], ["res://data/levels/ch1_street.tres", &"freight"]]:
		var level := load(entry[0]) as LevelData
		var current: StringName = level.lighting_zones.back().profile.id
		var previous: StringName = entry[1]
		check(not Ambience.layers_for(current).is_empty() and Ambience.layers_for(current) == Ambience.layers_for(previous),
			"local lighting preserves every ambience layer and volume: %s" % current)
		check(Music._scope(&"zones", current) == Music._scope(&"zones", previous),
			"local lighting preserves explicit zone music routing: %s" % current)
		for state: StringName in [&"calm", &"safe", &"combat", &"boss"]:
			check(Music.resolve_cue(level.id, current, state) == Music.resolve_cue(level.id, previous, state),
				"local lighting preserves %s music selection: %s" % [state, current])
