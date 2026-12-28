class_name QuestMapSuite
extends TestSuite
## 資料接點與導覽實測；樣本任務不代表第一章主流程已驗收。

# Map metadata enumerates these files at build time; staged deletions still select this suite.
# changed-test-inputs: data/levels/*.tres data/levels/*.json data/npcs/*.tres data/props/*.tres data/enemies/*.tres
# changed-test-inputs: data/story_items/*.tres data/weapons/*.tres data/throwables/*.tres data/consumables/*.tres data/shops/*.tres data/vehicles/*.tres

const FIXTURE := "res://tests/fixtures/navigation/catalog.json"
const PAWN := "res://data/levels/ch1_pawnshop.tres"
const ROOF := "res://data/levels/ch1_rooftop.tres"
const WAREHOUSE := "res://data/levels/ch1_warehouse.tres"


func run() -> void:
	# 任務列與方向提示的機制在完整的介面資訊量下測（常駐）；精簡模式什麼時候出現由 HudDeclutterSuite 測。
	var density: String = Settings.get_hud_density()
	Settings.set_hud_density(HudRules.FULL)
	await _run_all()
	Settings.set_hud_density(density)


func _run_all() -> void:
	_test_run_catalog_reuse()
	await _test_guidance_catalog_injection()
	var catalog := fixture_catalog()
	_test_catalog(catalog)
	_test_required_route_steps()
	var maps := QuestMapIndex.new()
	maps.load_chapter(&"ch1_kasa")
	_test_real_maps(maps)
	_test_area_languages()
	_test_world_names_need_a_seen_door()
	await _test_city_map()
	_test_state(catalog, maps)
	_test_sparse_restore(catalog, maps)
	_test_saved_area_revision_index()
	_test_level_manifest_matches()
	_test_offscreen_layout_metadata()
	_test_guidance_metadata()
	await _test_terrain_cache(catalog, maps)
	await _test_canvas_follows_later_doors()
	await _test_ui(catalog, maps)
	await _test_world_chapter_titles(catalog)
	await _test_ch2_connections(catalog)
	await _test_runtime()
	_test_display_defaults()
	await _test_story_language()
	await _test_radio_objective_handoff()
	await _test_objective_row_fits_text()


func _test_sparse_restore(catalog: QuestCatalog, chapter: QuestMapIndex) -> void:
	var explored := {PAWN: {"0,0": true, "99999,0": true}, "res://data/levels/missing_for_restore.tres": {"0,0": true}}
	var used: Dictionary = {}
	var checkpoint := ""
	for key: String in chapter.checkpoint_keys:
		if key.begins_with(WAREHOUSE + "@"):
			checkpoint = key
			break
	check(not checkpoint.is_empty(), "the test uses a real checkpoint in a different saved area")
	used[checkpoint] = true
	used[WAREHOUSE + "@99999,99999"] = true
	var snapshot := {"version": QuestMapState.VERSION, "pinned_id": "", "explored": explored, "activated": used}
	var supported: Array[StringName] = [&"ch1_kasa", &"ch2_heron", &"ch3_clearwater"]
	var cached_chapters := QuestMapIndex._chapters.keys()
	var sparse := QuestMapIndex.for_navigation_restore(snapshot, supported)
	check(sparse.parse_count == 2 and sparse.areas.has(PAWN) and sparse.areas.has(WAREHOUSE)
			and QuestMapIndex._chapters.keys() == cached_chapters, "only saved areas are parsed without populating chapter caches")
	var full_state := QuestMapState.new()
	var sparse_state := QuestMapState.new()
	full_state.restore(snapshot, catalog, chapter, false)
	sparse_state.restore(snapshot, catalog, sparse, false)
	check(sparse_state.snapshot() == full_state.snapshot() and sparse_state.issues == full_state.issues,
			"valid explored cells and checkpoints survive with the same rejection of invalid coordinates")
	snapshot["layout_revisions"] = "corrupt"
	check(QuestMapIndex.for_navigation_restore(snapshot, supported).parse_count == 0,
			"an unusable navigation section does not load any authored areas")


func _test_level_manifest_matches() -> void:
	var index = preload("res://core/navigation/level_resource_index.gd")
	var shipped := load(index.MANIFEST) as JSON
	check(shipped != null and shipped.data is Dictionary and shipped.data.get("version") == index.FORMAT
			and shipped.data.get("levels") == index.authored_manifest()["levels"],
			"the lightweight level index matches authored resources; regenerate with tools/build_level_index.tscn")


func _test_guidance_metadata() -> void:
	var level_index := preload("res://core/navigation/level_resource_index.gd")
	const Metadata := preload("res://core/navigation/quest_map_metadata.gd")
	var shipped := load(Metadata.PATH) as Metadata
	var authored := Metadata.new()
	for level: LevelData in ResourceCatalog.load_dir(level_index.DIRECTORY, LevelData, "QuestMapSuite"):
		authored.add_level(level)
	check(shipped != null and shipped.definition() == authored.definition(),
			"map metadata matches the authored resources; regenerate with build_level_index.tscn")
	for chapter: StringName in [&"ch1_kasa", &"ch2_heron", &"ch3_clearwater"]:
		var full := QuestMapIndex.for_chapter(chapter)
		var guidance := QuestMapIndex.for_guidance(chapter)
		check(guidance.areas.keys() == full.areas.keys() and guidance.checkpoint_keys == full.checkpoint_keys,
				"guidance preserves authored areas, order and checkpoint keys for " + chapter)
		for path: String in full.areas:
			if not guidance.areas.has(path):
				continue
			var original: Dictionary = full.areas[path]
			var projected: Dictionary = guidance.areas[path]
			var data: LevelData = projected["data"]
			check(data.environment == null and projected["layout"].rows == original["layout"].rows,
					"guidance keeps the real terrain without holding the environment for " + path)
			var original_markers: Array[Dictionary] = original["markers"]
			var markers: Array[Dictionary] = projected["markers"]
			check(markers.size() == original_markers.size(), "guidance preserves marker count for " + path)
			for i in mini(markers.size(), original_markers.size()):
				check(markers[i]["kind"] == original_markers[i]["kind"]
						and markers[i]["cell"] == original_markers[i]["cell"]
						and guidance.marker_text(markers[i], {}, "en") == full.marker_text(original_markers[i], {}, "en"),
						"guidance preserves marker position and copy for %s, marker %d" % [path, i])


func _test_offscreen_layout_metadata() -> void:
	var catalog = preload("res://core/navigation/level_resource_index.gd")
	for level: LevelData in ResourceCatalog.load_dir(catalog.DIRECTORY, LevelData, "QuestMapSuite"):
		var entry := MapLayoutMigration.describe_area(level.resource_path)
		check(entry.get("id") == String(level.id) and entry.get("definition") == MapLayoutMigration.read(level),
				"offscreen save migration uses the same authored geometry for " + level.resource_path)
	check(MapLayoutMigration.describe_area("res://data/levels/test_area_bad_missing.tres").is_empty(),
			"an unrecognized area cannot add geometry to a save")


func _test_saved_area_revision_index() -> void:
	var saved := RunSnapshot.capture(PAWN, {"health": 4})
	var areas := {
		"retired_fixture_area": {"consumed": {}, "damage": {}, "world": {}},
		"ch1_warehouse": {"consumed": {}, "damage": {}, "world": {}, "layout_revision": 3},
	}
	saved["state"]["area_states"] = areas
	var catalog = preload("res://core/navigation/level_resource_index.gd")
	check(catalog.saved_paths(areas, ROOF) == PackedStringArray([ROOF, WAREHOUSE]),
			"only authored saved areas and the saved checkpoint are selected in their original order")
	check(str(RunSnapshot.prepare(saved).get("error", "")).contains("area/layout_revision"),
			"validation still rejects an unsupported layout revision in a different saved area")
	areas["ch1_warehouse"].erase("layout_revision")
	var valid := RunSnapshot.prepare(saved)
	check(valid.has("data") and valid["data"]["state"]["area_states"].has("retired_fixture_area"),
			"previously saved areas without a current authored resource remain intact")


func _test_run_catalog_reuse() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var state := QuestMapState.for_run()
	check(state.has_method(&"catalog_copy"), "the existing run owner supplies isolated validated quest copies")
	if not state.has_method(&"catalog_copy"):
		return
	var first := state.call(&"catalog_copy") as QuestCatalog
	var retained := state.get("_source_catalog") as QuestCatalog
	var second := state.call(&"catalog_copy") as QuestCatalog
	check(retained != null and is_same(retained, state.get("_source_catalog")) and not is_same(first, second), "repeated consumers reuse one validated definition without sharing their mutable catalog")
	check(not first.quests.is_empty() and first.issues.is_empty() and first.quests == second.quests, "copied canonical definitions retain their original values")
	var original := first.quests.duplicate(true)
	second.quests[0]["steps"][0]["title"] = "UI mutation fixture"
	second.issues.append("UI issue mutation fixture")
	second.quests.clear()
	var third := state.call(&"catalog_copy") as QuestCatalog
	check(first.quests == original and third.quests == original and third.issues.is_empty(), "nested step, array and issue mutations cannot poison another consumer or the retained definitions")
	GameState.register_death()
	GameState.enter_level()
	check(is_same(state, QuestMapState.for_run()) and is_same(retained, state.get("_source_catalog")), "death and area changes retain the validated definitions with the original run lifetime")
	var task: Dictionary = third.quests[0]
	var complete := {str(task["complete_flag"]): true}
	for step: Dictionary in task["steps"]:
		complete[str(step["complete_flag"])] = true
	check(QuestCatalog.status(task, complete) == "completed" and QuestCatalog.status(task, {}) != "completed", "definition reuse never caches task status or story flags")
	var previous_language := Story.language
	Story.set_language("en" if previous_language != "en" else "ja")
	check(state.get("_source_catalog") == null, "the existing Story reload boundary invalidates the run definition snapshot")
	var translated := state.call(&"catalog_copy") as QuestCatalog
	check(translated.quests == original and QuestCatalog.display_text(translated.quests[0], "title") == translated.quests[0]["title_" + Story.language], "a language reload preserves canonical facts while the existing display policy chooses the translation")
	Story.set_language(previous_language)
	var paths: Array[String] = ["user://st13-invalid-quest-source.json"]
	var file := FileAccess.open(paths[0], FileAccess.WRITE)
	file.store_string("{");file.close()
	var broken := state.call(&"catalog_copy", paths) as QuestCatalog
	check(not broken.issues.is_empty() and str(broken.issues).contains(paths[0]) and state.get("_source_catalog") == null, "damaged definitions retain their exact source issue and are never retained as a successful load")
	file = FileAccess.open(paths[0], FileAccess.WRITE)
	file.store_buffer(FileAccess.get_file_as_bytes(FIXTURE));file.close()
	var repaired := state.call(&"catalog_copy", paths) as QuestCatalog
	check(repaired.issues.is_empty() and repaired.quests.size() == 3, "repairing the same source path is retried after a rejected definition load")
	var changed := JSON.parse_string(FileAccess.get_file_as_string(FIXTURE)) as Dictionary
	changed["quests"][0]["title"] = "查看修復後的來源"
	file = FileAccess.open(paths[0], FileAccess.WRITE)
	file.store_string(JSON.stringify(changed));file.close()
	Story.load_all()
	var reloaded := state.call(&"catalog_copy", paths) as QuestCatalog
	check(reloaded.quests[0]["title"] == "查看修復後的來源", "a real source reload replaces previously validated definitions")
	check(DirAccess.remove_absolute(paths[0]) == OK, "remove only the definition test's owned source file")
	GameState.start_new_run(GameState.difficulties[1])
	var fresh := QuestMapState.for_run()
	check(not is_same(fresh, state) and fresh.get("_source_catalog") == null, "a new run cannot retain the previous run's quest definition owner")
	var saved := RunSnapshot.capture(PAWN, {})
	RunSnapshot.apply(saved, false)
	var restored := QuestMapState.for_run()
	check(not is_same(restored, fresh) and restored.get("_source_catalog") == null
			and restored.get("_chapter_catalogs").is_empty(), "an unpinned save restores without loading a quest catalog")
	var maps := QuestMapIndex.for_chapter(&"ch1_kasa")
	var current := restored.catalog_for_chapter(&"ch1_kasa", maps)
	var other_copy := restored.catalog_for_chapter(&"ch1_kasa", maps)
	check(current.issues.is_empty() and not current.quests.is_empty() and current.quests == original.filter(
			func(quest: Dictionary) -> bool: return quest["chapter"] == "ch1_kasa"),
			"the current chapter catalog preserves the complete canonical definitions for that chapter")
	current.quests[0]["steps"][0]["title"] = "UI mutation fixture"
	check(current.quests != other_copy.quests and restored.get("_chapter_catalogs").size() == 1
			and restored.get("_source_catalog") == null, "chapter consumers reuse definitions with isolated mutable copies")
	saved["navigation"]["pinned_id"] = "sq7_ahan_tape"
	RunSnapshot.apply(saved.duplicate(true), false)
	restored = QuestMapState.for_run()
	check(restored.pinned_id == "sq7_ahan_tape" and restored.get("_source_catalog") == null
			and restored.get("_chapter_catalogs").is_empty(), "a valid quest in another chapter remains pinned without loading unrelated quests")
	saved["navigation"]["pinned_id"] = "missing_quest"
	RunSnapshot.apply(saved, false)
	restored = QuestMapState.for_run()
	check(restored.pinned_id.is_empty() and not restored.issues.is_empty(), "an unrecognized pin falls back to main quest tracking")


func _test_guidance_catalog_injection() -> void:
	var level := await start_level(load(PAWN) as LevelData)
	var injected := fixture_catalog()
	var before := injected.quests.duplicate(true)
	var guidance := QuestGuidance.new()
	guidance.catalog = injected
	level.hud.quest_guidance.get_parent().add_child(guidance)
	check(is_same(guidance.catalog, injected) and guidance.catalog.quests == before, "explicit guidance fixtures retain their supplied catalog instead of loading canonical sources over it")
	guidance.free()
	await end_level(level)


func _visible_quest_text(root: Node) -> PackedStringArray:
	var result := PackedStringArray()
	if root is Label or root is Button:
		result.append(root.text.replace(UiKit.WORD_JOINER, ""))
	for child in root.get_children():
		result.append_array(_visible_quest_text(child))
	return result


## Real source, row/detail factories and live HUD: language never rewrites quest facts.
func _test_story_language() -> void:
	var previous_language := Story.language
	var level := await start_level(load("res://data/levels/ch3_clinic.tres") as LevelData)
	var old_flags := GameState.world_flags.duplicate(true)
	GameState.set_flag(&"ch3_clinic_access", true, false)
	var guidance: QuestGuidance = level.hud.quest_guidance
	guidance.state.pin("sq7_ahan_tape", guidance.catalog)
	var catalog := guidance.catalog
	var raw_before := JSON.stringify(catalog.quests)
	var flags_before := JSON.stringify(GameState.world_flags)
	var quest := catalog.find("sq7_ahan_tape")
	var maps := QuestMapIndex.for_chapter(&"ch3_clearwater")
	var blocked: Dictionary = {}
	var blocked_maps := QuestMapIndex.for_chapter(&"ch1_kasa")
	var blocked_catalog := guidance.state.catalog_for_chapter(&"ch1_kasa", blocked_maps)
	for candidate in blocked_catalog.quests:
		if candidate.has("blocked_reason") and candidate.has("suggestion") and QuestCatalog.status(candidate, GameState.world_flags) == "blocked":
			blocked = candidate
			break
	check(not blocked.is_empty(), "real catalog supplies a blocked quest with translated guidance")
	for language in ["en", "ja", "zh"]:
		check(Story.set_language(language), "quest language %s is supported" % language)
		var screen := QuestMapScreen.new()
		screen.catalog = catalog
		screen.maps = maps
		screen.state = guidance.state
		screen.chapter = "ch3_clearwater"
		screen.player_path = "res://data/levels/ch3_clinic.tres"
		runner.get_tree().root.add_child(screen)
		screen.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		screen.size = Vector2(640,360)
		await frames(3)
		screen._select("sq7_ahan_tape")
		for button: Button in screen._list.find_children("*", "Button", true, false):
			for child in button.get_children():
				if child is Label and child.text == "追蹤中":
					check(button.get_global_rect().encloses(child.get_global_rect()), "the full pinned badge fits the %s quest row" % language)
					check(is_equal_approx(child.get_global_rect().end.y, button.get_global_rect().end.y - 2) and child.vertical_alignment == VERTICAL_ALIGNMENT_BOTTOM, "the %s pinned badge uses the caption line below the title" % language)
		var texts := _visible_quest_text(screen)
		for field in ["title", "background", "reward"]:  # sq7_ahan_tape 真的付錢，獎勵會顯示
			var expected := str(quest[field] if language == "zh" else quest[field + "_" + language])
			check(texts.has(expected), "quest %s uses real %s source in detail view" % [field, language])
		var expected_title := str(quest["title"] if language == "zh" else quest["title_" + language])
		var row := screen._quest_row(quest)
		check(row.text.contains(expected_title) and row.tooltip_text.contains(expected_title), "quest list and tooltip use %s title" % language)
		row.free()
		var step: Dictionary = quest["steps"][0]
		var expected_step := str(step["title"] if language == "zh" else step["title_" + language])
		check(texts.has("▶ " + expected_step), "current and checklist steps use %s text" % language)
		guidance._refresh_target()
		check(guidance.objective_text() == expected_step, "live objective HUD uses %s text from the same quest" % language)
		check(guidance._row.tooltip_text.begins_with(expected_step), "the full %s objective remains available when the HUD line is ellipsized" % language)
		if not blocked.is_empty():
			var blocked_screen := QuestMapScreen.new()
			blocked_screen.catalog = blocked_catalog
			blocked_screen.maps = blocked_maps
			blocked_screen.state = guidance.state
			blocked_screen.chapter = "ch1_kasa"
			blocked_screen.player_path = PAWN
			runner.get_tree().root.add_child(blocked_screen)
			blocked_screen._select(str(blocked["id"]))
			var blocked_text := _visible_quest_text(blocked_screen)
			for field in ["blocked_reason", "suggestion"]:
				var expected := str(blocked[field] if language == "zh" else blocked[field + "_" + language])
				check(blocked_text.has(expected), "blocked quest %s uses %s text" % [field, language])
			blocked_screen.free()
		screen._select("sq7_ahan_tape")
		for button: Button in screen._list.find_children("*", "Button", true, false):
			if button.get_meta(&"quest_id", "") == "sq7_ahan_tape":
				button.grab_focus()
		var focus_key := screen._focus_text()
		var history_size := screen._history.size()
		var next_language := "ja" if language == "en" else "en"
		Story.set_language(next_language)
		var refresh_deadline := Time.get_ticks_msec() + 1000
		while Time.get_ticks_msec() < refresh_deadline:
			if _visible_quest_text(screen).has(str(quest["title_" + next_language])) and screen._focus_text() == focus_key:
				break
			await runner.get_tree().process_frame
		check(_visible_quest_text(screen).has(str(quest["title_" + next_language])), "an already open journal refreshes from %s to %s" % [language, next_language])
		check(screen._selected == "sq7_ahan_tape" and screen._focus_text() == focus_key and screen._history.size() == history_size and guidance.state.pinned_id == "sq7_ahan_tape",
				"live language refresh preserves selection, stable focus, history and pin")
		await runner.get_tree().create_timer(0.22).timeout
		check(guidance.objective_text() == str(step["title_" + next_language]), "normal HUD polling follows a live language switch")
		check(JSON.stringify(catalog.quests) == raw_before and JSON.stringify(GameState.world_flags) == flags_before,
				"language %s preserves all original quest fields and progress bytes" % language)
		var outside := Button.new()
		outside.text = "external modal focus fixture"
		runner.add_child(outside)
		outside.grab_focus()
		Story.set_language(language)
		refresh_deadline = Time.get_ticks_msec() + 1000
		while Time.get_ticks_msec() < refresh_deadline:
			if _visible_quest_text(screen).has(expected_title):
				break
			await runner.get_tree().process_frame
		await runner.get_tree().process_frame
		await runner.get_tree().process_frame
		check(_visible_quest_text(screen).has(expected_title), "journal refreshes %s content behind another focused control" % language)
		check(outside.has_focus(), "language refresh cannot steal %s focus from another screen" % language)
		outside.queue_free()
		screen.queue_free()
		await frames(2)
	# Existing UI factories exercise missing-field fallback without calling a new API.
	Story.set_language("ja")
	var missing := quest.duplicate(true)
	missing.erase("title_ja")
	var preview := QuestMapScreen.new()
	preview.state = QuestMapState.new()
	var row := preview._quest_row(missing)
	check(row.text.contains(quest["title_en"]), "missing Japanese title falls back to existing English")
	row.free()
	missing.erase("title_en")
	row = preview._quest_row(missing)
	check(row.text.contains(quest["title"]), "missing Japanese and English title retain Chinese")
	row.free()
	missing["title_ja"] = []
	missing["title_en"] = quest["title_en"]
	row = preview._quest_row(missing)
	check(row.text.contains(quest["title_en"]), "a malformed Japanese translation uses valid English")
	row.free()
	missing["title_en"] = {}
	row = preview._quest_row(missing)
	check(row.text.contains(quest["title"]), "malformed translated fields cannot leak array or dictionary text into the title")
	row.free()
	preview.free()
	await _check_objective_width(guidance._label, catalog)
	Story.set_language(previous_language)
	GameState.world_flags = old_flags
	await end_level(level)


func _check_objective_width(label: Label, catalog: QuestCatalog) -> void:
	var original_font := Settings.get_ui_font()
	var original_scale := Settings.get_ui_text_scale()
	for language: String in ["zh", "ja", "en"]:
		Story.set_language(language)
		for style: String in UiKit.FONT_STYLES:
			Settings.set_ui_font(style)
			Settings.set_ui_text_scale(1.2)
			await frames(3)
			var font := label.get_theme_font(&"font")
			var font_size := label.get_theme_font_size(&"font_size")
			var overflow := PackedStringArray()
			for quest: Dictionary in catalog.quests:
				for step: Dictionary in quest["steps"]:
					var text := QuestCatalog.display_text(step, "title")
					var paragraph := WorldPrompt.TEXT_LAYOUT.paragraph(text, font, font_size, label.size.x)
					if paragraph.get_line_count() > label.max_lines_visible:
						overflow.append(str(step["complete_flag"]))
			check(overflow.is_empty(), "%s objectives fit the HUD with the %s font at 120%%: %s" % [language, style, ", ".join(overflow)])
	Settings.set_ui_font(original_font)
	Settings.set_ui_text_scale(original_scale)


static func fixture_catalog() -> QuestCatalog:
	var result := QuestCatalog.new()
	var json := JSON.new()
	json.parse(FileAccess.get_file_as_string(FIXTURE))
	result.read_source(json.data, FIXTURE)
	return result


func _test_catalog(catalog: QuestCatalog) -> void:
	check(catalog.quests.size() == 3 and catalog.issues.is_empty(), "navigation fixture has three valid tasks %s" % catalog.issues)
	check(catalog.list_for("ch1_kasa", "main", false, {}).size() == 2, "main active tab shows main tasks")
	check(catalog.list_for("ch1_kasa", "side", false, {}).size() == 1, "side tab shows side task")
	check(QuestCatalog.status(catalog.find("nav_test_side"), {}) == "blocked", "missing prerequisite blocks task")
	check(QuestCatalog.status(catalog.find("nav_test_side"), {"nav_test_ready": true}) == "active", "prerequisite activates task")
	check(catalog.list_for("ch1_kasa", "all", true, {"nav_test_done": true}).size() == 1, "completed tab uses canonical completion flag")
	check(catalog.list_for("other_chapter", "all", false, {}).is_empty(), "chapter does not leak another chapter tasks")
	for entry in [[0, false], [1, true], ["", false], ["done", true]]:
		check(QuestCatalog.all_flags(["nav_test_ready"], {"nav_test_ready": entry[0]}) == entry[1], "prerequisite uses story scalar truth: %s" % str(entry[0]))
		check((QuestCatalog.status(catalog.find("nav_test_completed"), {"nav_test_done": entry[0]}) == "completed") == entry[1], "completion uses story scalar truth: %s" % str(entry[0]))
	var flags: Array = ["nav_test_finished", "nav_test_ready", "nav_test_side_finished", "nav_test_done"]
	check(catalog.validate_flags(flags, flags).is_empty(), "fixture producer contract validates")
	check(not catalog.validate_flags([], []).is_empty(), "unknown completion flags are reported")
	for value: Variant in [null, [], {}, {"level": PAWN, "cell": [-1, 19]}, {"level": PAWN, "cell": [9999, 19]}, {"level": PAWN, "cell": [3.5, 19]}, {"level": PAWN, "cell": [10, 20]}, {"level": "missing", "cell": [1, 1]}]:
		check(not QuestCatalog.valid_location(value), "bad task location rejected: %s" % str(value))
	for bad: Variant in [false, "bad", null, [], {"id": "bad"}]:
		var broken := QuestCatalog.new()
		broken.read_source({"quests": [bad]}, "fixture")
		check(broken.quests.is_empty() and not broken.issues.is_empty(), "bad quest metadata fails safely %s" % str(bad))
	var source := QuestCatalog.new()
	source.load_story_sources()
	check(source.issues.is_empty(), "current story files remain readable")
	# 這是觀察缺口，不是「任務主流程通過」；穩定資料合入後更新此測試。
	print("[QuestMap] Current story quest count: %d; chapter walkthrough requires Session 3 sources." % source.quests.size())


## The names live in the formal areas, alongside unchanged topology and lock state.
func _test_area_languages() -> void:
	var count := 0
	for chapter: StringName in [&"ch1_kasa", &"ch2_heron", &"ch3_clearwater"]:
		var index := QuestMapIndex.for_chapter(chapter)
		for record: Dictionary in index.areas.values():
			var area := record["data"] as LevelData
			count += 1
			check(area.display_name_for("zh") == area.display_name and area.display_name_for("invalid") == area.display_name
					and area.display_name_for("en") != area.display_name and area.display_name_for("ja") != area.display_name,
					"formal area preserves source and provides both translated names: %s" % area.resource_path)
	check(count == 31, "all thirty-one formal areas contribute to the three chapter layouts")
	var older := LevelData.new()
	older.display_name = "原地名"
	check(older.display_name_for("en") == "原地名", "older areas retain their source name without translations")
	older.localized_names["en"] = "Original area"
	older.localized_names["ja"] = " "
	check(older.display_name_for("ja") == "Original area", "empty Japanese area name falls back to English")
	var maps := QuestMapIndex.for_chapter(&"ch1_kasa")
	var edge := maps.next_exit(PAWN, ROOF, {})
	var portal := edge.get("resource") as PortalData
	check(portal != null and portal.target_level == ROOF, "localized map keeps the same real route")
	if portal == null:
		return
	var unlocked := {str(portal.requires_flag): true}
	check(maps.marker_text(edge, unlocked, "en") == "This leads to Rooftop."
			and maps.marker_text(edge, unlocked, "ja") == "ここから屋上へ行けます。",
			"the route description names the actual destination in each locale")
	check(maps.marker_text(edge, {}, "zh") == portal.locked_text
			and maps.marker_text(edge, {}, "en") == portal.locked_text_for("en"),
			"each locale retains the same real portal's locked explanation")


func _test_real_maps(maps: QuestMapIndex) -> void:
	check(maps.areas.size() == 12, "twelve real chapter areas indexed (with the prologue and the handoff cabinet)")
	check(maps.parse_count == 12, "each area parses once")
	var count := maps.parse_count
	for path: String in maps.areas:
		var area: Dictionary = maps.areas[path]
		maps.add_area(area["data"])
		for marker: Dictionary in area["markers"]:
			var cell: Vector2i = marker["cell"]
			check(cell.x >= 0 and cell.x < area["layout"].width and cell.y >= 0 and cell.y < area["layout"].height, "real marker is inside map: %s %s" % [path, cell])
		for edge in maps.edges(path):
			check(maps.areas.has(edge["resource"].target_level), "world edge points to real area")
	check(maps.parse_count == count, "cached index is not rebuilt when reused")
	var exit := maps.next_exit(PAWN, ROOF, {})
	check(not exit.is_empty() and exit["resource"].target_level == ROOF, "cross-area route points to actual stairs")
	check(maps.marker_text(exit, {}) == exit["resource"].locked_text, "map lock explanation matches game portal source")
	check(maps.marker_text(exit, {String(exit["resource"].requires_flag): true}).contains("屋頂"), "unlocked stairs show destination")
	var street := "res://data/levels/ch1_street.tres"
	var wall: Dictionary = {}
	for marker: Dictionary in maps.areas[street]["markers"]:
		if marker["kind"] == "secret_wall":
			wall = marker
	check(not wall.is_empty(), "real street contains a secret wall")
	if not wall.is_empty():
		var cell: Vector2i = wall["cell"]
		var position: Vector2 = Vector2(cell + Vector2i(-3, 0)) * 16 + Vector2(8, 8)
		var before := maps.visible_cells(street, position, {})
		var after := maps.visible_cells(street, position, {"breakable@%d,%d" % [cell.x, cell.y]: true})
		check(not before.has(cell + Vector2i(1, 0)), "unbroken secret wall hides cells behind it")
		check(after.has(cell + Vector2i(1, 0)), "broken secret wall reveals cells behind it")


func _test_state(catalog: QuestCatalog, maps: QuestMapIndex) -> void:
	var state := QuestMapState.new()
	check(state.target(catalog, "ch1_kasa", {})["id"] == "nav_test_main", "unpinned tracker follows main task")
	state.pin("nav_test_side", catalog)
	check(state.target(catalog, "ch1_kasa", {})["id"] == "nav_test_side", "pinned blocker still displays its reason")
	check(state.target(catalog, "ch1_kasa", {"nav_test_side_finished": true})["id"] == "nav_test_main", "completed pin falls back to main")
	check(state.target(catalog, "other", {}).is_empty(), "chapter change does not track old pin")
	state.reveal(PAWN, [Vector2i(50, 19), Vector2i(51, 19)])
	var revision := state.revision
	state.reveal(PAWN, [Vector2i(50, 19)])
	check(state.revision == revision, "same exploration cell does not invalidate map")
	var data: Dictionary = state.snapshot()
	var restored := QuestMapState.new()
	restored.restore(data, catalog, maps)
	check(restored.pinned_id == state.pinned_id and restored.knows(PAWN, Vector2i(50, 19)), "snapshot roundtrip retains pin and explored cells")
	data["explored"][PAWN].clear()
	check(state.knows(PAWN, Vector2i(50, 19)), "snapshot does not alias runtime state")
	for corrupt: Variant in [null, [], {"version": 2}, {"version": 1, "pinned_id": [], "explored": [], "activated": []}, {"version": 1, "pinned_id": "unknown", "explored": {PAWN: {"bad": true, "9999,1": true}}, "activated": {"fake": true}}]:
		restored.restore(corrupt, catalog, maps)
		check(not restored.issues.is_empty() and restored.pinned_id.is_empty() and restored.explored.is_empty(), "corrupt navigation safely defaults and identifies fields")


## 快取的生命必須跨過分頁與重開，但不能跨新遊戲／換章／讀檔。
func _test_terrain_cache(catalog: QuestCatalog, maps: QuestMapIndex) -> void:
	var state := QuestMapState.new()
	state.reveal(PAWN, [Vector2i(50, 19)])
	var canvas := _cache_canvas(maps, state)
	await frames(3)
	var texture := canvas._texture
	var builds := canvas.builds
	await frames(30)
	check(canvas.builds == builds and canvas._texture == texture, "idle map never rebuilds terrain each frame")
	state.pin("nav_test_side", catalog)
	var activated := false
	for path: String in maps.areas:
		var layout: LevelLayout = maps.areas[path]["layout"]
		if not layout.checkpoints.is_empty():
			state.activate(path, layout.checkpoints[0], layout.tile_size)
			activated = true
			break
	check(activated, "cache checkpoint check uses a real chapter checkpoint")
	state.reveal(ROOF, [Vector2i(1, 1)])
	canvas.refresh()
	check(canvas.builds == builds and canvas._texture == texture, "pinning, checkpoints and exploring another area preserve terrain")
	canvas.queue_free()
	await frames(2)
	canvas = _cache_canvas(maps, state)
	await frames(3)
	check(canvas.builds == 0 and canvas._texture == texture, "a replacement canvas reuses terrain after tabs or overlay reopen")
	state.reveal(PAWN, [Vector2i(51, 19)])
	canvas.refresh()
	check(canvas.builds == 1 and canvas._texture != texture, "new exploration replaces the area's terrain")
	var snapshot := state.snapshot()
	snapshot["explored"][PAWN] = {"60,19": true, "61,19": true}
	texture = canvas._texture
	state.restore(snapshot, catalog, maps, false)
	canvas.refresh()
	check(canvas.builds == 2 and canvas._texture != texture and state.knows(PAWN, Vector2i(60, 19)) and not state.knows(PAWN, Vector2i(50, 19)), "restoring different cells invalidates terrain even when explored cell count matches")
	for x in range(52, 62):
		state.reveal(PAWN, [Vector2i(x, 19)])
		canvas.refresh()
	check(QuestMapCanvas._cache.size() == 1, "repeated exploration retains one current texture per area")
	for path: String in maps.areas:
		canvas.path = path
		canvas.refresh()
	check(QuestMapCanvas._cache.size() == maps.areas.size(), "terrain cache is bounded by the current chapter's area count")
	canvas.queue_free()
	await frames(2)
	canvas = _cache_canvas(maps, QuestMapState.new())
	await frames(3)
	check(canvas.builds == 1 and canvas.explored_ratio == 0 and QuestMapCanvas._cache.size() == 1, "new run drops cached exploration from the previous state")
	var next_maps := QuestMapIndex.new()
	next_maps.load_chapter(&"ch2_heron")
	check(not next_maps.areas.is_empty(), "next chapter cache check uses real chapter areas")
	canvas.maps = next_maps
	if not next_maps.areas.is_empty():
		canvas.path = next_maps.areas.keys()[0]
		canvas.refresh()
		check(QuestMapCanvas._cache.size() == 1, "changing map index releases the previous chapter's terrain cache")
	next_maps.load_chapter(&"ch1_kasa")
	canvas.path = PAWN
	canvas.refresh()
	check(canvas.builds == 3 and QuestMapCanvas._cache.size() == 1, "reloading the same map index invalidates its cached geometry")
	canvas.queue_free()
	await frames(2)


## 後來改通別處的門（NE-570）：換了以後，小地圖不再寫舊的目的地，也不能點過去。
func _test_canvas_follows_later_doors() -> void:
	var maps := QuestMapIndex.for_chapter(&"ch5_paymaster")
	for pair: Array in [["ch5_back_alley", &"alley_pawnshop"], ["ch5_harbor_street", &"street_pawn"]]:
		var path := "res://data/levels/%s.tres" % pair[0]
		var markers: Array[Dictionary] = maps.areas[path]["markers"]
		var index := markers.find_custom(func(marker: Dictionary) -> bool: return marker["resource"] is PortalData and marker["resource"].id == pair[1])
		var state := QuestMapState.new()
		state.reveal(path, [markers[index]["cell"]])
		for later: bool in [false, true]:
			var canvas := QuestMapCanvas.new()
			canvas.maps = maps
			canvas.state = state
			canvas.path = path
			canvas.pan_center = Vector2(markers[index]["cell"])
			canvas.flags = {"ch5_ledger_broadcast_requested": later, "ch6_shen_call_answered": later}
			canvas.size = Vector2(480, 270)
			runner.get_tree().root.add_child(canvas)
			canvas.refresh()
			var opened: Array[String] = []
			canvas.connection_selected.connect(func(target: String, _landing: StringName) -> void: opened.append(target))
			var button := canvas._markers.filter(func(found: Button) -> bool: return found.get_meta(&"nav_key", "") == "marker:%d" % index)
			check(button.size() == 1, "%s is on the map" % pair[1])
			if button.size() == 1:
				button[0].pressed.emit()
			check(opened == ([] if later else ["res://data/levels/ch5_pawnshop.tres"] as Array[String]), "%s opens the map it really leads to (later: %s): %s" % [pair[1], later, opened])
			canvas.queue_free()
	await frames(1)


func _cache_canvas(maps: QuestMapIndex, state: QuestMapState) -> QuestMapCanvas:
	var canvas := QuestMapCanvas.new()
	canvas.maps = maps
	canvas.state = state
	canvas.path = PAWN
	canvas.size = Vector2(480, 270)
	runner.get_tree().root.add_child(canvas)
	canvas.refresh()
	return canvas


func _test_ui(catalog: QuestCatalog, maps: QuestMapIndex) -> void:
	var old_flags := GameState.world_flags.duplicate(true)
	GameState.world_flags = {"nav_test_done": true}
	var screen := QuestMapScreen.new()
	screen.catalog = catalog
	screen.maps = maps
	screen.state = QuestMapState.new()
	screen.state.reveal(PAWN, [Vector2i(50, 19)])
	screen.chapter = "ch1_kasa"
	screen.player_path = PAWN
	screen.player_position = Vector2(800, 320)
	runner.get_tree().root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	screen.size = Vector2(640, 360)
	await frames(3)
	check(screen._page == "quests" and screen._selected == "nav_test_main", "journal opens active main details")
	await _key(KEY_DOWN)
	await frames(2)
	check(screen.get_viewport().gui_get_focus_owner() != null, "keyboard navigation retains focus")
	screen._filter("side")
	await frames(2)
	check(screen._selected == "nav_test_side", "side filter shows blocker details")
	screen._pin("nav_test_side")
	check(screen.state.pinned_id == "nav_test_side", "journal pin action updates tracker")
	screen._jump_to_map(PAWN)
	await frames(3)
	check(screen._page == "region" and screen._canvas != null, "selected task jumps to real map")
	for marker in screen._canvas._markers:
		check(marker.size.x <= 20 and marker.size.y <= 20, "region marker does not retain wide button bounds: %s" % marker.text)
	var builds := screen._canvas.builds
	screen._canvas.refresh()
	screen._canvas.refresh()
	check(screen._canvas.builds == builds, "map redraw uses cached terrain texture")
	await _key(KEY_ESCAPE)
	await frames(2)
	check(screen._page == "quests" and screen._selected == "nav_test_side", "keyboard return goes back to selected task")
	screen.show_page("world")
	await frames(3)
	check(_find_map_marker(screen._canvas, "area:" + PAWN) != null and screen._canvas._markers.all(func(marker: Button) -> bool: return not marker.text.is_empty() and not "？" in marker.text),
		"the city view names the places she knows and leaves the others as dark outlines")
	await frames(2)
	var overlap := false
	var clipped := false
	var nodes := screen._canvas._markers
	for i in nodes.size():
		var font := nodes[i].get_theme_font(&"font")
		var font_size := nodes[i].get_theme_font_size(&"font_size")
		if nodes[i].autowrap_mode == TextServer.AUTOWRAP_OFF:
			clipped = clipped or font.get_string_size(nodes[i].text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > nodes[i].size.x
		else:
			# 折成兩行的名稱：行數疊起來的高度不能超過按鈕。
			clipped = clipped or font.get_multiline_string_size(nodes[i].text, HORIZONTAL_ALIGNMENT_CENTER, nodes[i].size.x - 4, font_size, -1, TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE | TextServer.BREAK_MANDATORY).y > nodes[i].size.y
		for j in range(i + 1, nodes.size()):
			if nodes[i].get_global_rect().grow(-1).intersects(nodes[j].get_global_rect()):
				overlap = true
	check(not overlap and not clipped, "world map nodes neither overlap nor cut area names")
	check(_world_lines_cross_nodes(screen._canvas) == 0, "world map connections never run through another area's box")
	await _joy(JOY_BUTTON_B)
	await frames(2)
	check(screen._page == "quests", "controller return goes back one level")
	var nav_buttons := screen.find_children("*", "Button", true, false)
	var world_button: Button
	for button: Button in nav_buttons:
		if button.text == "世界地圖":
			world_button = button
	world_button.grab_focus()
	await _joy(JOY_BUTTON_A)
	await frames(3)
	check(screen._page == "world", "controller confirm opens focused page")
	for page in ["quests", "region", "world"]:
		screen.show_page(page, false)
		await frames(3)
		check(screen._body.get_global_rect().end.y <= 348, "navigation content fits 640x360 design: %s" % page)
		for button: Button in screen.find_children("*", "Button", true, false):
			# 篩選標籤的名稱就是說明；圖例不能聚焦，只是對照。兩者都不配說明句（NE-556 沒有新資訊的說明不顯示）。
			var self_explaining: bool = str(button.get_meta(&"nav_key", "")).begins_with("filter:") or button.focus_mode == Control.FOCUS_NONE
			check(self_explaining or not button.tooltip_text.is_empty(), "navigation button has readable tooltip: %s" % button.text)
		if screen._canvas != null:
			for marker in screen._canvas._markers:
				marker.grab_focus()
				if page == "world":
					# 世界地圖：焦點所在區域的事寫在左欄，不再重複到底部說明列。
					var shown := screen._area_info.get_child_count() > 0 and (screen._area_info.get_child(0) as Label).text in marker.text
					check(shown, "focused world node names its area in the side column: %s" % marker.text)
				else:
					check(screen._status.text == marker.tooltip_text, "focused map marker shows the same text as mouse tooltip: %s" % marker.text)
	screen.show_page("quests", false)
	await _key(KEY_E)
	await frames(3)
	check(screen._page == "region", "keyboard next-tab shortcut opens the region map")
	await _key(KEY_Q)
	await frames(3)
	check(screen._page == "quests", "keyboard previous-tab shortcut returns to quests")
	await _joy(JOY_BUTTON_RIGHT_SHOULDER)
	await frames(3)
	check(screen._page == "region", "controller RB switches to region map")
	await _joy(JOY_BUTTON_LEFT_SHOULDER)
	await frames(3)
	check(screen._page == "quests", "controller LB switches back to quests")
	await _test_journal_input(screen, false)
	await _test_journal_input(screen, true)
	await _test_journal_language(screen)
	await _test_map_language(screen)
	await _test_remote_gates(screen)
	await _test_checkpoint_marker(screen)
	await _test_map_recenter(screen)
	_test_terrain_reads(maps)
	await _test_map_pan(screen)
	await _test_tab_history(screen)
	await _test_completed_pin_label(screen)
	screen.queue_free()
	await frames(2)
	await _test_long_details(maps)
	GameState.world_flags = old_flags


func _test_world_chapter_titles(catalog: QuestCatalog) -> void:
	var chapters := {&"ch1_kasa": PAWN, &"ch2_heron": "res://data/levels/ch2_harbor_street.tres",
		&"ch3_clearwater": "res://data/levels/ch3_plaza.tres"}
	for chapter_id: StringName in chapters:
		var screen := QuestMapScreen.new()
		screen.catalog = catalog
		screen.maps = QuestMapIndex.for_chapter(chapter_id)
		screen.state = QuestMapState.new()
		screen.chapter = String(chapter_id)
		screen.player_path = chapters[chapter_id]
		screen.start_page = "world"
		runner.get_tree().root.add_child(screen)
		screen.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		screen.size = Vector2(640, 360)
		await frames(3)
		var caption := screen._body.get_child(0).get_child(0).get_child(0) as Label
		var title: String = Story.chapter_info(chapter_id)["title"]
		check(caption != null and caption.text == title, "world map uses the authored title for %s" % chapter_id)
		if chapter_id == &"ch3_clearwater":
			screen._canvas.goal = {"level": "res://data/levels/ch3_pawnshop.tres"}
			screen._canvas.refresh()
			await frames(2)
			_check_pawnshop_label(screen._canvas)
		screen.queue_free()
		await frames(2)


func _test_ch2_connections(catalog: QuestCatalog) -> void:
	const LOADING := "res://data/levels/ch2_loading.tres"
	const MARKET := "res://data/levels/ch2_market.tres"
	var old_flags := GameState.world_flags
	GameState.world_flags = {}
	var maps := QuestMapIndex.for_chapter(&"ch2_heron")
	var local_key := _portal_marker_key(maps, LOADING, &"loading_sc1")
	var remote_key := _portal_marker_key(maps, MARKET, &"market_sc1")
	var pairs_exist := not local_key.is_empty() and not remote_key.is_empty()
	check(pairs_exist, "the real second-chapter shortcut has both authored ends")
	if not pairs_exist:
		GameState.world_flags = old_flags
		return
	var local_marker: Dictionary = maps.areas[LOADING]["markers"][int(local_key.get_slice(":", 1))]
	var remote_marker: Dictionary = maps.areas[MARKET]["markers"][int(remote_key.get_slice(":", 1))]
	var screen := QuestMapScreen.new()
	screen.catalog = catalog
	screen.maps = maps
	screen.state = QuestMapState.new()
	screen.chapter = "ch2_heron"
	screen.player_path = LOADING
	screen.player_position = local_marker["position"]
	screen.state.reveal(LOADING, [local_marker["cell"]])
	screen.start_page = "region"
	runner.get_tree().root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	screen.size = Vector2(640, 360)
	await frames(4)
	var button := _find_map_marker(screen._canvas, local_key)
	check(button != null and button.text == QuestMapCanvas.SYMBOLS["gate"], "the closed bridge is shown as blocked")
	var current := _find_map_marker(screen._canvas, "marker:player")
	check(current != null and button != null and not current.get_rect().intersects(button.get_rect()),
			"standing at the shortcut keeps both the player icon and the exit focus visible")
	if button != null:
		button.grab_focus()
		var portal := local_marker["resource"] as PortalData
		check(button.tooltip_text == portal.locked_text_for(Story.language), "the map uses the same reason as the live door")
		await _key(KEY_ENTER)
		check(screen._map_path == LOADING, "confirming a blocked door leaves the player on the origin map")
	var gate_filter := _find_legend_button(screen, "gate")
	var exit_filter := _find_legend_button(screen, "exit")
	check(gate_filter != null and gate_filter.button_pressed and exit_filter != null and exit_filter.button_pressed,
			"area marker categories start visible")
	check(is_equal_approx(screen._canvas.zoom, QuestMapCanvas.MAX_ZOOM), "an area seen for the first time opens zoomed in on the player")
	var shop_filter := _find_legend_button(screen, "shop")
	check(gate_filter != null and gate_filter.modulate.a == 1.0 and shop_filter != null and shop_filter.modulate.a < 0.5,
			"the legend dims the marker kinds this area has not shown yet")
	if gate_filter != null:
		var terrain := screen._canvas._texture
		var rect := screen._canvas._map_rect
		var saved_navigation := screen.state.snapshot()
		gate_filter.grab_focus()
		await _key(KEY_ENTER)
		check(_find_map_marker(screen._canvas, local_key) == null and _find_map_marker(screen._canvas, "marker:player") != null,
				"hiding gates removes the discovered locked portal and keeps the player visible")
		check(gate_filter.has_focus() and screen._status.text == gate_filter.tooltip_text and not gate_filter.button_pressed,
				"the filter keeps keyboard focus and updates its action hint")
		check(screen._canvas._texture == terrain and screen._canvas._map_rect == rect and screen.state.snapshot() == saved_navigation,
				"changing marker visibility leaves terrain, center and saved discovery unchanged")
		screen.show_page("world")
		await frames(2)
		var route_legend := _find_legend_button(screen, "blocked")
		check(route_legend != null and not route_legend.toggle_mode and route_legend.focus_mode == Control.FOCUS_NONE,
				"world legend describes route states without filtering them or taking focus")
		screen.go_back()
		await frames(3)
		gate_filter = _find_legend_button(screen, "gate")
		check(not gate_filter.button_pressed and _find_map_marker(screen._canvas, local_key) == null,
				"returning to the area keeps the active marker filter")
	var original_scale := Settings.get_ui_text_scale()
	Settings.set_ui_text_scale(1.2)
	screen._build()
	await frames(4)
	gate_filter = _find_legend_button(screen, "gate")
	if gate_filter != null:
		gate_filter.grab_focus()
		await frames(3)
		check(screen._body.get_global_rect().grow(0.5).encloses(gate_filter.get_global_rect()),
				"focusing the last filter at 120% scrolls it fully into view")
	Settings.set_ui_text_scale(original_scale)
	screen._build()
	await frames(4)
	var centers := {LOADING: Vector2.ZERO, MARKET: Vector2.ONE}
	var pair := [LOADING, MARKET]
	check(screen._canvas._world_connection_states(centers)[pair] == QuestMapCanvas.WORLD_BLOCKED,
			"the world chart marks the discovered bridge as blocked before the refresh")
	var grid := screen._canvas._world_grid()
	screen._canvas.player_path = MARKET
	check(screen._canvas._world_grid() == grid, "the chapter chart keeps exact coordinates while crossing to the other area")
	var known_map := screen._canvas.state
	screen._canvas.state = QuestMapState.new()
	check(screen._canvas._world_connection_states(centers)[pair] == QuestMapCanvas.WORLD_UNKNOWN,
	        "unknown routes retain distinct styling")
	screen._canvas.state = known_map
	GameState.world_flags["ch2_sc1_open"] = "open"
	var live_portal := Portal.new()
	live_portal.data = local_marker["resource"]
	check(live_portal.is_open(), "live portal also accepts the same scalar flag")
	live_portal.free()
	screen._build()
	await frames(4)
	check(screen._canvas._world_connection_states(centers)[pair] == QuestMapCanvas.WORLD_OPEN,
			"unlocking the discovered route updates the world link")
	button = _find_map_marker(screen._canvas, local_key)
	check(button != null and button.text == QuestMapCanvas.SYMBOLS["exit"], "a new open link appears even when gates are hidden")
	exit_filter = _find_legend_button(screen, "exit")
	if exit_filter != null:
		exit_filter.grab_focus()
		await _joy(JOY_BUTTON_A)
		check(_find_map_marker(screen._canvas, local_key) == null and not exit_filter.button_pressed,
				"gamepad confirmation hides the open entrance")
		await _joy(JOY_BUTTON_A)
		button = _find_map_marker(screen._canvas, local_key)
		check(button != null and exit_filter.button_pressed, "restoring open entrances returns the discovered bridge")
	if button != null:
		button.grab_focus()
		await _joy(JOY_BUTTON_A)
		await frames(3)
		check(screen._map_path == MARKET and _find_map_marker(screen._canvas, remote_key) == null, "following the bridge does not uncover the far entrance")
		await _joy(JOY_BUTTON_B)
		await frames(3)
		check(screen._map_path == LOADING and screen.get_viewport().gui_get_focus_owner() == _find_map_marker(screen._canvas, local_key), "return restores the original exit focus")
		screen.state.reveal(MARKET, [remote_marker["cell"]])
		var row_height := screen._footer.size.y
		await _key(KEY_ENTER)
		await frames(4)
		check(is_equal_approx(screen._footer.size.y, row_height), "switching from the pad to the keyboard keeps the key row as tall (%.1f, was %.1f)" % [screen._footer.size.y, row_height])
		var far_end := _find_map_marker(screen._canvas, remote_key)
		check(screen._map_path == MARKET and far_end != null and far_end.has_focus(), "a known far entrance opens centered and focused")
		if far_end != null:
			var history_size := screen._history.size()
			await _key(KEY_ENTER)
			await frames(4)
			check(screen._map_path == LOADING and screen._history.size() == history_size - 1,
					"crossing the same map link back reuses the prior view")
	screen.queue_free()
	await frames(2)
	GameState.world_flags = old_flags


func _find_legend_button(screen: QuestMapScreen, kind: String) -> Button:
	for button: Button in screen.find_children("*", "Button", true, false):
		if button.get_meta(&"nav_key", "") == "legend:" + kind:
			return button
	return null


func _portal_marker_key(maps: QuestMapIndex, path: String, id: StringName) -> String:
	var markers: Array[Dictionary] = maps.areas[path]["markers"]
	for index in markers.size():
		var portal := markers[index].get("resource") as PortalData
		if portal != null and portal.id == id:
			return "marker:%d" % index
	return ""


func _check_pawnshop_label(canvas: QuestMapCanvas) -> void:
	var index := canvas._markers.find_custom(func(marker: Button) -> bool:
		return marker.text.begins_with("◎ ") and marker.text.ends_with("（週日）"))
	check(index >= 0, "world map uses the real goal marker with a parenthesized name")
	if index < 0:
		return
	var marker := canvas._markers[index]
	var font := marker.get_theme_font(&"font")
	var font_size := marker.get_theme_font_size(&"font_size")
	var width := marker.size.x - marker.get_theme_stylebox(&"normal").get_minimum_size().x
	var server := TextServerManager.get_primary_interface()
	var shaped := server.create_shaped_text()
	server.shaped_text_add_string(shaped, marker.text, font.get_rids(), font_size)
	var flags := TextServer.BREAK_MANDATORY | marker.autowrap_trim_flags
	if marker.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART:
		flags |= TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	elif marker.autowrap_mode == TextServer.AUTOWRAP_ARBITRARY:
		flags |= TextServer.BREAK_GRAPHEME_BOUND
	var lines := server.shaped_text_get_line_breaks(shaped, width, 0, flags)
	server.free_rid(shaped)
	# 名字放得下一行就不折；折成兩行時整組括號一起到第二行。
	check(lines.size() == 2 or (lines.size() == 4 and marker.text.substr(lines[2], lines[3] - lines[2]).strip_edges().begins_with("（")),
		"a world marker that wraps breaks before its parenthesis (%d breaks, width %.0f)" % [lines.size(), width])


func _test_completed_pin_label(screen: QuestMapScreen) -> void:
	screen.state.pin("nav_test_side", screen.catalog)
	GameState.world_flags["nav_test_side_finished"] = true
	screen._filter("completed")
	screen._select("nav_test_side")
	await frames(3)
	check(not "追蹤中" in " ".join(_visible_quest_text(screen._detail_head)), "completed detail does not claim an old pin is still tracked")
	for row: Button in screen._list.find_children("*", "Button", true, false):
		if row.get_meta(&"quest_id", "") == "nav_test_side":
			check(not "追蹤中" in " ".join(_visible_quest_text(row)), "completed row does not retain a misleading tracking badge")
	check(screen.state.pinned_id == "nav_test_side" and screen.state.target(screen.catalog, "ch1_kasa", GameState.world_flags).get("id") == "nav_test_main", "removing completed tracking labels preserves saved pin and actual main fallback")


## 背景很長時：獎勵固定在操作上方、捲動區有「下方還有內容」提示，右搖桿捲動內文且焦點不動。
func _test_long_details(maps: QuestMapIndex) -> void:
	var json := JSON.new()
	json.parse(FileAccess.get_file_as_string(FIXTURE))
	var source: Dictionary = json.data
	var main: Dictionary = source["quests"][0]
	main["background"] = "這段背景故意寫得很長，用來確認細節區塊會捲動。".repeat(18)
	var catalog := QuestCatalog.new()
	catalog.read_source(source, FIXTURE)
	var screen := QuestMapScreen.new()
	screen.catalog = catalog
	screen.maps = maps
	screen.state = QuestMapState.new()
	screen.chapter = "ch1_kasa"
	screen.player_path = PAWN
	runner.get_tree().root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	screen.size = Vector2(640, 360)
	await frames(4)
	check(screen._selected == str(main["id"]), "long-detail screen selects the long task")
	check(screen._reward != null and screen._details.is_ancestor_of(screen._reward), "reward follows the objectives inside the details")
	var shown := catalog.find(str(main["id"]))
	var paid := str(shown["reward"])
	shown["reward"] = ""
	screen._select(str(main["id"]))
	check(screen._reward == null, "a quest that pays nothing shows no reward section")
	shown["reward"] = paid
	screen._select(str(main["id"]))
	check(screen._actions.get_global_rect().end.y <= 348, "fixed actions fit inside the 640x360 design")
	await _check_filter_groups(screen)
	var cue := ScrollCue.of(screen._detail_scroll)
	var cue_ok := cue != null and cue.more_below
	check(cue_ok, "long details show a 'more below' cue")
	var keyboard_event := InputEventKey.new()
	keyboard_event.keycode = KEY_PAGEUP
	keyboard_event.pressed = true
	runner.get_viewport().push_input(keyboard_event)
	await frames(2)
	check(screen._scroll_note.is_visible_in_tree(), "long details add the scroll hint to the key row")
	check(Keycap.text_of(screen._scroll_keys).contains("PgUp") and Keycap.text_of(screen._scroll_keys).contains("PgDn"),
		"keyboard hint shows both scroll directions")
	screen._focus_details()
	await frames(2)
	var focus_before := screen.get_viewport().gui_get_focus_owner()
	var motion := InputEventJoypadMotion.new()
	motion.axis = JOY_AXIS_RIGHT_Y
	motion.axis_value = 1.0
	runner.get_viewport().push_input(motion)
	await frames(2)
	motion = motion.duplicate()
	motion.axis_value = 0.0
	runner.get_viewport().push_input(motion)
	await frames(2)
	check(screen._detail_scroll.scroll_vertical > 0, "right stick scrolls long details")
	check(not Keycap.text_of(screen._scroll_keys).contains("PgUp") and not Keycap.text_of(screen._scroll_keys).contains("PageDown"),
		"right stick input shows a controller-only scroll hint")
	check(screen.get_viewport().gui_get_focus_owner() == focus_before, "scrolling details keeps focus on the action")
	check(cue_ok and cue.more_above, "scrolled details show the 'more above' cue")
	var page := InputEventKey.new()
	page.keycode = KEY_PAGEUP
	page.physical_keycode = KEY_PAGEUP
	page.pressed = true
	runner.get_viewport().push_input(page)
	await frames(2)
	check(screen._detail_scroll.scroll_vertical == 0, "PageUp scrolls details back to the top")
	check(Keycap.text_of(screen._scroll_keys).contains("PgUp") and Keycap.text_of(screen._scroll_keys).contains("PgDn"),
		"keyboard input restores the keyboard scroll hint")
	check(screen.get_viewport().gui_get_focus_owner() == focus_before, "changing the cue keeps focus on the action")
	screen.queue_free()
	await frames(2)


## 文字放大時，篩選的兩組按鈕（狀態、種類）各自整組換行，不把最後一顆單獨擠到下一行。
func _check_filter_groups(screen: QuestMapScreen) -> void:
	var previous := Settings.get_ui_text_scale()
	Settings.set_ui_text_scale(1.2)
	screen._build()
	await frames(3)
	var rows: Dictionary = {}
	for button in screen._buttons:
		var key := str(button.get_meta(&"nav_key", ""))
		if key.begins_with("filter:"):
			rows[key] = button.get_global_rect().position.y
	var same_row: bool = rows.size() == 5 and rows["filter:active"] == rows["filter:completed"] and rows["filter:all"] == rows["filter:main"] and rows["filter:main"] == rows["filter:side"]
	check(same_row, "at 120%% text each filter group stays on one row (%s)" % rows)
	Settings.set_ui_text_scale(previous)
	screen._build()
	await frames(3)


func _test_runtime() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var level := Level.new()
	level.configure(load(PAWN) as LevelData)
	runner.get_tree().root.add_child(level)
	# Opening before a process tick must still show the real starting area.
	var screen := QuestMapScreen.for_level(level)
	var start_cell := Vector2i((level.player.global_position + Vector2(0, -8)) / level.data.tile_size)
	check(screen != null and screen.state.knows(PAWN, start_cell),
			"the first map knows the starting position before an exploration tick")
	if screen != null:
		screen.free()
	await frames(3)
	await _test_pause_warmup(level)
	await _test_pause_navigation(level)
	await _check_fixed_hud_reading_space(level)
	await _check_caption_avoids_actor(level)
	_check_destination_route_cache(level)
	await _check_destination_reading_priority(level)
	await _check_reading_yield_timing(level)
	await _check_prompt_avoids_objective(level)
	var state := QuestMapState.for_run()
	state.reveal(PAWN, [Vector2i(50, 19)])
	GameState.register_death()
	check(is_same(state, QuestMapState.for_run()), "death preserves navigation state instance")
	GameState.enter_level()
	check(is_same(state, QuestMapState.for_run()), "chapter transition preserves exploration state")
	await end_level(level)
	GameState.start_new_run(GameState.difficulties[1])
	check(not is_same(state, QuestMapState.for_run()) and QuestMapState.for_run().explored.is_empty(), "new run clears previous exploration")


func _test_pause_warmup(level: Level) -> void:
	var focus := UiKit.button("Existing focus fixture", Callable())
	runner.add_child(focus)
	focus.grab_focus()
	var navigation := level.hud.quest_guidance.state
	var before := var_to_bytes([GameState.world_flags, navigation.snapshot(), Progression.snapshot()])
	# A fractional viewport scale gives this integration check a new physical glyph size.
	var viewport := runner.get_viewport()
	var old_oversampling := viewport.oversampling_override
	var used_oversampling := viewport.is_using_oversampling()
	viewport.set_use_oversampling(true)
	viewport.oversampling_override = 3.125
	var server := TextServerManager.get_primary_interface()
	var font := UiKit.font().get_rids()[0]
	var pixels := floori(UiKit.scaled_size(UiKit.FS_BODY) * viewport.oversampling_override)
	var at_size := func(entry: Dictionary) -> bool: return entry["size_px"].x == pixels and entry["size_px"].y == 0 and entry["glyphs"] > 0
	var before_sizes := server.font_get_size_cache_info(font).filter(at_size).size()
	PauseMenu._navigation_warmed = false
	var pause := PauseMenu.new()
	level.add_child(pause)
	check(server.font_get_size_cache_info(font).filter(at_size).size() > before_sizes, "loading primes real viewport-sized glyphs before the hidden journal is first displayed")
	viewport.oversampling_override = old_oversampling
	viewport.set_use_oversampling(used_oversampling)
	check(PauseMenu._navigation_warmed and not is_instance_valid(pause._navigation) and pause._root.get_child_count() == level._pause_menu._root.get_child_count(), "loading warms the real journal once and releases every temporary screen node")
	check(not pause._root.visible and not runner.get_tree().paused and before == var_to_bytes([GameState.world_flags, navigation.snapshot(), Progression.snapshot()]), "hidden journal warmup preserves gameplay, story, exploration, pin and progression")
	await frames(3)
	check(focus.has_focus(), "the discarded warmup journal cannot steal deferred focus")
	pause.free()
	focus.free()


func _test_pause_navigation(level: Level) -> void:
	var pause: PauseMenu = level._pause_menu
	await _key(KEY_O)
	await frames(3)
	check(is_instance_valid(pause._navigation) and pause._navigation._page == "quests" and runner.get_tree().paused, "O opens the real pause journal while the world remains paused")
	await _key(KEY_ESCAPE)
	await frames(3)
	check(not is_instance_valid(pause._navigation) and pause._root.visible and runner.get_tree().paused, "journal return goes to pause rather than gameplay")
	pause._map_button.grab_focus()
	await _joy(JOY_BUTTON_A)
	await frames(3)
	check(is_instance_valid(pause._navigation) and pause._navigation._page == "region", "controller confirms the real pause map button")
	if is_instance_valid(pause._navigation):
		check(pause._navigation._canvas != null, "real pause map has a terrain canvas")
	await _joy(JOY_BUTTON_B)
	await frames(3)
	check(not is_instance_valid(pause._navigation) and runner.get_tree().paused and runner.get_viewport().gui_get_focus_owner() == pause._map_button, "controller returns to pause and restores the selected map button")
	check(not pause._map_button.tooltip_text.contains("快捷鍵"), "controller device changes refresh pause map tooltip")
	var hint := pause._root.get_node("FocusHintBar") as FocusHintBar
	await _key(KEY_F24)
	await frames(2)
	check(pause._map_button.has_focus() and hint.text() == pause._map_button.tooltip_text and hint.text().contains(InputBindings.primary_label(&"map")),
		"the visible hint restores the keyboard shortcut without moving focus")
	var aim := InputEventJoypadMotion.new()
	aim.axis = JOY_AXIS_RIGHT_X
	aim.axis_value = 0.8
	runner.get_viewport().push_input(aim)
	await frames(2)
	check(InputBindings.using_gamepad and pause._map_button.has_focus() and hint.text() == pause._map_button.tooltip_text and not hint.text().contains("快捷鍵"),
		"the visible hint switches to the controller wording without moving focus")
	aim = aim.duplicate()
	aim.axis_value = 0.0
	runner.get_viewport().push_input(aim)
	await _key(KEY_F24)
	var original := InputBindings.get_code(&"map", 0)
	InputBindings.set_code(&"map", 0, KEY_F23)
	await frames(2)
	check(pause._map_button.has_focus() and hint.text() == pause._map_button.tooltip_text and hint.text().contains(InputBindings.code_label(KEY_F23)),
		"rebinding the map shortcut updates the current focus hint")
	InputBindings.set_code(&"map", 0, original)
	await _key(KEY_UP)
	check(pause._map_button.tooltip_text.contains(InputBindings.primary_label(&"map")), "keyboard device changes restore the current map shortcut tooltip")
	await _key(KEY_ESCAPE)
	await frames(3)
	check(not pause._root.visible and not runner.get_tree().paused, "a second return closes pause and resumes gameplay")


## 一般互動提示錯開左上任務欄；閱讀優先權由另一個立即讓位案例驗收。
func _check_prompt_avoids_objective(level: Level) -> void:
	var guidance: QuestGuidance = level.hud.quest_guidance
	var row := Rect2()
	for i in 60:
		await _prompt_ui_frame()
		row = guidance.row_world_rect()
		if row.has_area():
			break
	check(row.has_area(), "the objective row is on screen in a new game")
	if not row.has_area():
		return
	var prompt := WorldPrompt.new()
	prompt.text = "{jump} 跳上搬貨台，工具就放在上面。"
	prompt.reach_check = func() -> bool: return true
	var holder := Node2D.new()
	level.add_child(holder)
	holder.add_child(prompt)
	await _prompt_ui_frame()
	# 提示框原本的位置正好壓在目標列中央。
	holder.global_position += row.get_center() - prompt.base_rect().get_center()
	# 等提示本身處理及對齊後的版面發布，再獨立確認它已到自己的目標；不以重疊結果作前提。
	var aligned_process := Engine.get_process_frames()
	var deadline := Time.get_ticks_msec() + 3000
	var published := false
	while Time.get_ticks_msec() < deadline:
		await _prompt_ui_frame()
		published = prompt.is_processing() and prompt.can_process() and PromptLayout._frame >= aligned_process and prompt._nudge.distance_to(prompt._nudge_target) <= 0.01
		if published:
			break
	check(published, "prompt layout publishes and converges to its own target before sampling")
	var placed := Rect2(prompt.base_rect().position + prompt._nudge, prompt.base_rect().size)
	check(prompt.is_showing() and not placed.intersects(guidance.row_world_rect()), "the world prompt stays readable beside the tracked objective")
	check(not guidance.yielding and guidance._row.mouse_filter == Control.MOUSE_FILTER_PASS,
		"ordinary prompts keep the objective visible and its hover usable")
	holder.queue_free()
	await _prompt_ui_frame()

## process_frame 在節點更新前發出；零時 timer 在本輪所有 Node._process 後才回來。
func _prompt_ui_frame() -> void:
	await runner.get_tree().process_frame
	await runner.get_tree().create_timer(0.0, true, false, true).timeout



func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	runner.get_viewport().push_input(event)
	await frames(2)
	event = event.duplicate()
	event.pressed = false
	runner.get_viewport().push_input(event)


func _joy(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	runner.get_viewport().push_input(event)
	await frames(2)
	event = event.duplicate()
	event.pressed = false
	runner.get_viewport().push_input(event)


func _test_display_defaults() -> void:
	var old_objective: Variant = Settings.get_value(Settings.DISPLAY_SECTION, "quest_objective", true)
	var old_arrows: Variant = Settings.get_value(Settings.DISPLAY_SECTION, "quest_arrows", true)
	Settings.set_value(Settings.DISPLAY_SECTION, "quest_objective", false)
	Settings.set_value(Settings.DISPLAY_SECTION, "quest_arrows", true)
	check(Settings.get_value(Settings.DISPLAY_SECTION, "quest_objective") == false and Settings.get_value(Settings.DISPLAY_SECTION, "quest_arrows") == true, "objective row and direction arrow can be disabled independently")
	Settings.reset_gameplay()
	check(Settings.get_value(Settings.DISPLAY_SECTION, "quest_objective") == true and Settings.get_value(Settings.DISPLAY_SECTION, "quest_arrows") == true, "reset gameplay restores both navigation switches")
	Settings.set_value(Settings.DISPLAY_SECTION, "quest_objective", old_objective)
	Settings.set_value(Settings.DISPLAY_SECTION, "quest_arrows", old_arrows)


func _test_tab_history(screen: QuestMapScreen) -> void:
	screen._history.clear()
	screen.show_page("region", false)
	await frames(3)
	var center := screen._buttons[2]
	center.grab_focus()
	for repeat in 3:
		await _key(KEY_Q)
		await _joy(JOY_BUTTON_RIGHT_SHOULDER)
		await frames(3)
	check(screen._page == "region" and screen._history.is_empty(), "revisiting a tab removes each navigation loop")
	var owner := screen.get_viewport().gui_get_focus_owner() as Button
	check(owner != null and owner.text == "回到所在區域", "revisiting the original tab restores its action focus")
	screen.show_page("quests", false)


## 看過一格空處，腳下的地面就畫得出來，而且比空處亮；更遠的地形仍然不畫，也不算進探索。
func _test_terrain_reads(maps: QuestMapIndex) -> void:
	var layout: LevelLayout = maps.areas[PAWN]["layout"]
	var stand := Vector2i(int(layout.player_start.x / layout.tile_size), 0)
	while not QuestMapCanvas._solid(layout, stand.x, stand.y + 1) or QuestMapCanvas._solid(layout, stand.x, stand.y):
		stand.y += 1
	var canvas := QuestMapCanvas.new()
	canvas.path = PAWN
	canvas.state = QuestMapState.new()
	canvas.state.reveal(PAWN, [stand] as Array[Vector2i])
	var built := canvas._build_terrain(layout)
	var image: Image = (built["texture"] as Texture2D).get_image()
	var px := QuestMapCanvas.CELL_PX
	var open := image.get_pixelv(stand * px)
	var top := image.get_pixelv((stand + Vector2i.DOWN) * px)
	var body := image.get_pixelv((stand + Vector2i.DOWN) * px + Vector2i(1, px - 1) - Vector2i(0, px / 2))
	check(top.v * top.a > body.v * body.a and body.v * body.a > open.v * open.a, "the area map draws the floor brighter than the space above it")
	check(image.get_pixelv((stand + Vector2i(2, 1)) * px).a == 0.0, "the area map leaves ground nobody has been near undrawn")
	check(not canvas.state.knows(PAWN, stand + Vector2i.DOWN), "drawing the floor does not count as exploring it")
	canvas._secret_walls = [Rect2i(stand + Vector2i.RIGHT, Vector2i.ONE)] as Array[Rect2i]
	image = (canvas._build_terrain(layout)["texture"] as Texture2D).get_image()
	check(image.get_pixelv((stand + Vector2i.RIGHT) * px + Vector2i(1, 1)).is_equal_approx(body), "an unbroken secret wall is drawn like any other wall")
	canvas.free()


func _test_map_recenter(screen: QuestMapScreen) -> void:
	screen._jump_to_map(PAWN)
	await frames(3)
	screen._here()
	await frames(3)
	var fitted := screen._canvas.zoom
	screen.go_back()
	await frames(3)
	for area: String in [PAWN, ROOF]:
		screen._jump_to_map(area)
		await frames(3)
		var center := screen._buttons[2]
		center.grab_focus()
		screen._canvas.zoom = 3.5
		if area == PAWN:
			await _key(KEY_ENTER)
		else:
			await _joy(JOY_BUTTON_A)
		await frames(3)
		var owner := screen.get_viewport().gui_get_focus_owner() as Button
		check(screen._map_path == PAWN and is_equal_approx(screen._canvas.zoom, fitted), "recenter restores the player area and its fitted zoom from %s" % area)
		check(owner != null and owner.text == "回到所在區域", "recenter preserves the activated control's focus from %s" % area)
		check(owner != null and screen._status.text == "回到你現在的區域。", "recenter preserves the activated control's hint from %s" % area)
		screen.go_back()
		await frames(3)


func _test_map_pan(screen: QuestMapScreen) -> void:
	screen._jump_to_map(WAREHOUSE)
	await frames(3)
	var canvas := screen._canvas
	var before := canvas._map_rect.position.x
	var terrain := canvas.builds
	var zoom := canvas.zoom
	var pan := screen._pan_button
	pan.grab_focus()
	await _key(KEY_ENTER)
	await _key(KEY_RIGHT)
	check(pan.button_pressed and canvas._map_rect.position.x < before, "keyboard arrows inspect the far end of the warehouse")
	check(canvas.builds == terrain and pan.has_focus(), "panning reuses terrain and retains focus")
	var center := canvas.pan_center
	await _joy(JOY_BUTTON_B)
	check(not pan.button_pressed and screen._page == "region", "controller back leaves pan mode before leaving the map")
	await _joy(JOY_BUTTON_A)
	await _joy(JOY_BUTTON_DPAD_LEFT)
	check(canvas.pan_center.x < center.x, "controller d-pad pans in the opposite direction")
	await _key(KEY_ESCAPE)
	var left := canvas.pan_center
	var click := InputEventMouseButton.new()
	click.position = canvas._overview.position + canvas._overview.size * Vector2(0.9, 0.5)
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	canvas._gui_input(click)
	check(canvas.pan_center.x > left.x and canvas.builds == terrain, "overview click moves the existing cached map")
	center = canvas.pan_center
	screen.show_page("world")
	await frames(3)
	screen.go_back()
	await frames(3)
	check(screen._canvas.pan_center == center and screen._canvas.zoom == zoom, "returning from the world restores the examined position")
	screen._here()
	await frames(3)
	check(screen._map_path == PAWN and not screen._canvas.pan_center.is_finite(), "recenter returns to the player without a stale pan")
	screen.go_back()
	await frames(3)


func _test_journal_language(screen: QuestMapScreen) -> void:
	var old_language := Story.language
	var old_pin := screen.state.pinned_id
	screen.state.pinned_id = ""
	screen._build()
	await frames(3)
	var selected := screen._selected
	var pin := screen._actions.get_child(0) as Button
	pin.grab_focus()
	for language in ["en", "ja"]:
		Story.set_language(language)
		await _ui_frames(4)
		pin = screen._actions.get_child(0) as Button
		var title := "Pin this quest" if language == "en" else "ピン留めする"
		check(pin.text == title and screen.get_viewport().gui_get_focus_owner() == pin, "%s localization preserves the tracking action focus" % language)
		check(screen._status.text == pin.tooltip_text and screen._selected == selected, "%s preserves the focused hint and selected quest" % language)
		var tab := screen._tabs.get_child(1) as Button
		check(tab.text == ("Quests" if language == "en" else "クエスト"), "%s localizes the task tab" % language)
	screen.state.pinned_id = old_pin
	Story.set_language(old_language)
	await _ui_frames(4)


func _test_remote_gates(screen: QuestMapScreen) -> void:
	var previous_area := GameState.area_states.duplicate(true)
	var previous_world := screen.world
	var markers: Array[Dictionary] = screen.maps.areas[WAREHOUSE]["markers"]
	var gate_index := markers.find_custom(func(marker: Dictionary) -> bool:
		return marker.get("kind") == "gate" and marker["resource"].id == &"ch1_gate_a")
	check(gate_index >= 0, "the actual warehouse map has the flood gate")
	if gate_index < 0:
		return
	var marker := markers[gate_index]
	var cell: Vector2i = marker["cell"]
	var state_key := "gate@%d,%d" % [cell.x, cell.y]
	var marker_key := "marker:%d" % gate_index
	screen.state.reveal(WAREHOUSE, [cell])
	screen.world = {state_key: true}
	GameState.area_states.erase("ch1_warehouse")
	screen._jump_to_map(WAREHOUSE)
	await _ui_frames(4)
	var button := _find_map_marker(screen._canvas, marker_key)
	check(button != null and button.text == QuestMapCanvas.SYMBOLS["gate"],
		"a live gate at the same cell in another area cannot open the remote map gate")
	check(not GameState.area_states.has("ch1_warehouse"), "viewing the warehouse map does not create a saved area")
	GameState.area_state(&"ch1_warehouse")["world"][state_key] = true
	screen.world = {state_key: false}
	screen._build()
	await _ui_frames(4)
	button = _find_map_marker(screen._canvas, marker_key)
	check(button != null and button.text == QuestMapCanvas.SYMBOLS["exit"] and button.tooltip_text == "這道閘門現在過得去。",
		"an opened flood gate stays open on the remote warehouse map")
	GameState.area_states["ch1_warehouse"]["world"] = "invalid-world-snapshot"
	screen._build()
	await _ui_frames(4)
	button = _find_map_marker(screen._canvas, marker_key)
	check(button != null and button.text == QuestMapCanvas.SYMBOLS["gate"],
		"malformed remote world data safely uses the authored gate default")
	GameState.area_states = previous_area
	screen.world = previous_world
	screen.go_back()
	await _ui_frames(4)


func _test_checkpoint_marker(screen: QuestMapScreen) -> void:
	var before_checkpoint := GameState.has_checkpoint
	var before_area := GameState.checkpoint_level_path
	var before_position := GameState.checkpoint_position
	var layout: LevelLayout = screen.maps.areas[WAREHOUSE]["layout"]
	var markers: Array[Dictionary] = screen.maps.areas[WAREHOUSE]["markers"]
	var index := markers.find_custom(func(marker: Dictionary) -> bool: return marker.get("kind") == "checkpoint")
	check(index >= 0, "the original warehouse map contains a checkpoint")
	if index < 0:
		return
	var marker := markers[index]
	var origin: Vector2 = marker["position"]
	const KEY_FORMAT := "marker:%d"
	screen.state.reveal(WAREHOUSE, [marker["cell"]])
	GameState.has_checkpoint = false
	screen._jump_to_map(WAREHOUSE)
	# 看的是這一座亭子：把地圖移到它上面（門口的亭子在寬地圖的左緣，預設視野看不到，NE-461）。
	var focus := Vector2(marker["cell"])
	screen._build(true, 1.0, focus)
	await _ui_frames(4)
	var button := _find_map_marker(screen._canvas, KEY_FORMAT % index)
	check(button != null and button.text == "◇", "an unused warehouse booth appears as an outline")
	screen.state.activate(WAREHOUSE, origin, layout.tile_size)
	check(screen.state.used_checkpoint(WAREHOUSE, origin, layout.tile_size), "booth reading uses the exact existing backup key")
	screen._build(true, 1.0, focus)
	await _ui_frames(4)
	button = _find_map_marker(screen._canvas, KEY_FORMAT % index)
	check(button != null and button.text == "◆" and button.tooltip_text == "你曾在這裡備份。",
		"a used booth is filled and distinguishes a previous backup")
	GameState.has_checkpoint = true
	GameState.checkpoint_level_path = WAREHOUSE
	GameState.checkpoint_position = origin
	screen._build(true, 1.0, focus)
	await _ui_frames(4)
	button = _find_map_marker(screen._canvas, KEY_FORMAT % index)
	check(button != null and button.tooltip_text == "最後一次備份在這裡。",
		"the actual latest backup is identified on its area map")
	GameState.checkpoint_position = before_position
	GameState.checkpoint_level_path = before_area
	GameState.has_checkpoint = before_checkpoint
	screen.go_back()
	await _ui_frames(4)


func _test_map_language(screen: QuestMapScreen) -> void:
	var previous := Story.language
	screen._jump_to_map(PAWN)
	await frames(3)
	var area := screen._map_path
	screen._zoom(2.0)
	var zoomed := screen._canvas.zoom
	screen._buttons[2].grab_focus()
	Story.set_language("en")
	await _ui_frames(4)
	var center := screen._buttons[2]
	check(center.text == "Back to where you are" and center.has_focus() and center.tooltip_text == screen._status.text,
		"area map localizes and retains recenter focus and its hint (%s, %s, %s)" % [center.text, center.has_focus(), screen._status.text])
	check(is_equal_approx(screen._canvas.zoom, zoomed) and screen._map_path == area, "area location and zoom survive a language change")
	var player := _find_map_marker(screen._canvas, "marker:player")
	check(player != null and player.tooltip_text == "You're here.", "area map localizes the player marker in %s" % area)
	screen.show_page("world", false)
	await frames(3)
	var node := _find_map_marker(screen._canvas, "area:" + PAWN)
	check(node != null and node.tooltip_text.begins_with("Open the map of "), "world map localizes its area marker hint")
	if node != null:
		node.grab_focus()
		Story.set_language("ja")
		await _ui_frames(4)
		node = _find_map_marker(screen._canvas, "area:" + PAWN)
		check(node != null and node.has_focus() and node.tooltip_text.contains("の地図を開きます。"),
			"world map restores the same area marker and its Japanese focus hint")
		await _joy(JOY_BUTTON_A)
		await frames(3)
		check(screen._page == "region" and screen._map_path == PAWN, "localized world node still opens its exact area with controller confirm")
		await _joy(JOY_BUTTON_B)
		await frames(3)
		node = _find_map_marker(screen._canvas, "area:" + PAWN)
		check(screen._page == "world" and node != null and node.has_focus(), "return restores the original world node")
	Story.set_language(previous)
	screen.show_page("quests", false)
	await _ui_frames(4)


## 世界地圖只替看過那扇門的相鄰區域寫名字；還沒看到的出口後面是「？？？」（NE-223：不提前露出後面章節的地點）。
func _test_world_names_need_a_seen_door() -> void:
	var here := "here"
	var states := {["here", "open"]: QuestMapCanvas.WORLD_OPEN, ["blocked", "here"]: QuestMapCanvas.WORLD_BLOCKED,
			["here", "unseen"]: QuestMapCanvas.WORLD_UNKNOWN, ["far", "open"]: QuestMapCanvas.WORLD_OPEN}
	var named := QuestMapCanvas.named_neighbors(states, {}, here)
	check(named.has("open") and named.has("blocked") and not named.has("unseen") and not named.has("far"),
		"world map names neighbours behind a seen door only (%s)" % [named.keys()])
	named = QuestMapCanvas.named_neighbors(states, {"open": {}}, here)
	check(named.has("far"), "an explored area names the neighbours it has seen doors to")


## NE-673：示意圖的資料和真正的關卡、出入口對得上；沒去過的不寫字也不能選；鎖住的路說得出要先做什麼。
func _test_city_map() -> void:
	var maps := QuestMapIndex.for_chapter(&"ch1_kasa")
	var city := CityMap.for_chapter(&"ch1_kasa")
	check(city != null, "chapter one has its city view")
	if city == null:
		return
	check(city.missing(maps.areas.keys()).is_empty(), "every area of the chapter has a place in the city: %s" % [city.missing(maps.areas.keys())])
	for i in city.places.size():
		var rect: Rect2 = city.places[i]["rect"]
		check(Rect2(Vector2.ZERO, city.size).encloses(rect), "%s is inside the picture" % city.places[i]["id"])
		for level_path: String in city.places[i]["levels"]:
			check(maps.areas.has(level_path), "%s is a real area" % level_path)
		for j in range(i + 1, city.places.size()):
			check(not rect.intersects(city.places[j]["rect"]), "%s and %s do not overlap" % [city.places[i]["id"], city.places[j]["id"]])
	var pairs := {}
	for origin: String in maps.areas:
		for edge in maps.edges(origin, {}):
			var ends := [city.place_of(origin), city.place_of((edge["resource"] as PortalData).target_level)]
			ends.sort()
			if ends[0] != ends[1]:
				pairs[ends] = true
	var drawn := {}
	for link in city.links:
		var ends := [link["a"], link["b"]]
		ends.sort()
		drawn[ends] = true
	check(pairs.size() == drawn.size() and drawn.has_all(pairs.keys()), "the lines are exactly the real ways between places (%d, %d)" % [drawn.size(), pairs.size()])
	check(CityMap.new()._read({"size": [10, 10], "places": [{"id": "a", "levels": ["x"], "rect": [0, 0, 5]}]}).contains("rect"), "broken data says which part is wrong")
	check(CityMap.for_chapter(&"no_such_chapter") == null, "a chapter without a picture keeps the block layout")
	check(CityMap.new()._read({"size": [10, 10], "places": [{"id": "a", "levels": ["x"], "rect": [0, 0, 5, 5], "shape": "dome"}]}).contains("shape"), "an unknown shape is named")
	check(CityMap.new()._read({"size": [10, 10], "places": [{"id": "a", "levels": ["x"], "rect": [0, 0, 5, 5], "art": [0, 0]}]}).contains("art"), "a drawing without a place is named")
	for place in city.places:
		check(ResourceLoader.exists(place["art"]) and (place["art_rect"] as Rect2).encloses(place["rect"]), "%s has its drawing and the drawing covers it" % place["id"])
	var drifted := QuestMapCityView.drift(PackedVector2Array([Vector2.ZERO, Vector2(90.0, 0.0), Vector2(90.0, 40.0)]), 4)
	check(drifted[0] == Vector2.ZERO and drifted[-1] == Vector2(90.0, 40.0), "a road drawn by hand still starts and ends where it should")
	for shape: String in CityMap.SHAPES:
		var walls := QuestMapCityView.outline(Rect2(10.0, 20.0, 60.0, 40.0), shape)
		check(walls[0] == walls[-1] and Rect2(10.0, 20.0, 60.0, 40.0).grow(0.01).encloses(Rect2(walls[0], Vector2.ZERO).expand(walls[1]).expand(walls[2])), "%s closes and stays inside its block" % shape)
	check(QuestMapCityView.part_of(PackedVector2Array([Vector2.ZERO, Vector2(10.0, 0.0), Vector2(10.0, 10.0)]), 0.75)[-1].is_equal_approx(Vector2(10.0, 5.0)), "an outline is drawn along its length")
	for link in city.links:
		for end: Array in [[link["a"], link["line"][0]], [link["b"], link["line"][-1]]]:
			var wall: Rect2 = city.places[end[0]]["rect"]
			check(wall.grow(0.1).has_point(end[1]) and not wall.grow(-0.1).has_point(end[1]), "the line at %s ends on its edge" % city.places[end[0]]["id"])
	var street := "res://data/levels/ch1_street.tres"
	var vault := "res://data/levels/ch1_vault.tres"
	var canvas := QuestMapCanvas.new()
	canvas.world_mode = true
	canvas.maps = maps
	canvas.state = QuestMapState.new()
	canvas.player_path = street
	canvas.size = Vector2(482, 288)
	runner.get_tree().root.add_child(canvas)
	canvas.refresh()
	check(canvas._markers.size() == 1 and canvas._city_visited.size() == 1 and canvas._city_shown.size() == 1 and canvas._lines.is_empty(), "before any door is seen only the place she stands in is on the map")
	var cells: Array[Vector2i] = []
	for edge in maps.edges(street, {}):
		cells.append(edge["cell"])
	canvas.state.reveal(street, cells)
	canvas.refresh()
	check(_find_map_marker(canvas, "area:" + vault) != null and canvas._city_visited.size() == 1, "a seen door names the place behind it without counting it as visited")
	check(canvas.world_kinds.has("open") and canvas.world_kinds.has("blocked") and not canvas.world_kinds.has("booth"), "the legend knows what is on this map: %s" % [canvas.world_kinds])
	check(canvas.blocked_reasons(street).size() == 2, "the locked ways say what has to be done first: %s" % [canvas.blocked_reasons(street)])
	for level_path: String in maps.areas:
		cells.clear()
		for edge in maps.edges(level_path, {}):
			cells.append(edge["cell"])
		canvas.state.reveal(level_path, cells)
	canvas.refresh()
	check(canvas._markers.size() == city.places.size() and canvas._city_visited.size() == city.places.size() and canvas._lines.size() == city.links.size(), "with everything visited the whole city is drawn")
	await frames(2)  # 按鈕下一影格才縮回地方的大小
	check(_world_lines_cross_nodes(canvas) == 0, "no line runs through a third place")
	var view := canvas._city_view
	check(canvas.state.lights_seen.size() == maps.areas.size(), "every place has been drawn once")
	view._reveal.clear()
	canvas.refresh()
	check(not view.is_revealing(), "opening the map again does not draw the outlines again")
	var restored := QuestMapState.new()
	restored.restore(canvas.state.snapshot(), null, maps, false)
	check(restored.lights_seen.size() == maps.areas.size() and restored.issues.is_empty(), "what has been drawn survives a save")
	canvas.state.lights_seen.erase(vault)
	canvas.refresh()
	check(view.is_revealing() == not UiFx.calm(), "a place seen for the first time is drawn line by line")
	for i in 60:
		view._process(0.1)
	check(not view.is_revealing(), "and then stays")
	await frames(1)
	# 鍵盤和手把用同一套方向：從每個地方出發都走得到其他八個。
	check(canvas._markers.size() == city.places.size(), "every place can be chosen once visited")
	for start: Button in canvas._markers:
		var reached: Array[Control] = [start]
		var at := 0
		while at < reached.size():
			for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				var next := reached[at].find_valid_focus_neighbor(side)
				if next in canvas._markers and next not in reached:
					reached.append(next)
			at += 1
		check(reached.size() == canvas._markers.size(), "%s: the arrows and the stick reach every other place (%d)" % [start.get_meta(&"nav_key"), reached.size()])
	var over: Array[Button] = []
	for marker: Button in canvas._markers:
		marker.mouse_entered.connect(func() -> void: over.append(marker))
		var move := InputEventMouseMotion.new()
		move.position = marker.get_global_rect().get_center()
		move.global_position = move.position
		runner.get_tree().root.push_input(move, true)
		await frames(1)
	check(over.size() == canvas._markers.size(), "the mouse can point at every place (%d)" % over.size())
	canvas.queue_free()
	await frames(1)


func _find_map_marker(canvas: QuestMapCanvas, key: String) -> Button:
	if canvas != null:
		for marker in canvas._markers:
			if marker.get_meta(&"nav_key", "") == key:
				return marker
	return null

# Story reloads can accumulate physics ticks before the next layout update.
func _ui_frames(count: int) -> void:
	for frame in count:
		await runner.get_tree().process_frame


func _test_journal_input(screen: QuestMapScreen, controller: bool) -> void:
	screen._history.clear()
	screen.state.pinned_id = ""
	screen._completed = false
	screen._kind = "all"
	screen._page = "quests"
	screen._build()
	await frames(3)
	var method := "controller" if controller else "keyboard"
	screen._buttons[4].grab_focus()
	if controller:
		await _joy(JOY_BUTTON_A)
	else:
		await _key(KEY_ENTER)
	await frames(2)
	check(screen._kind == "side" and screen._selected == "nav_test_side", "%s opens side tab through focused button" % method)
	check(screen.get_viewport().gui_get_focus_owner().text == "支線", "%s keeps focus on the selected filter" % method)
	(screen._list.get_child(0) as Button).grab_focus()
	if controller:
		await _joy(JOY_BUTTON_A)
	else:
		await _key(KEY_ENTER)
	await frames(2)
	var focused := screen.get_viewport().gui_get_focus_owner() as Button
	check(focused != null and focused.text == "釘選這項任務", "%s opens details and focuses pin" % method)
	if controller:
		await _joy(JOY_BUTTON_A)
	else:
		await _key(KEY_ENTER)
	await frames(2)
	check(screen.state.pinned_id == "nav_test_side", "%s pins task through confirm input" % method)
	if controller:
		await _joy(JOY_BUTTON_DPAD_DOWN)
	else:
		await _key(KEY_DOWN)
	await frames(2)
	focused = screen.get_viewport().gui_get_focus_owner() as Button
	check(focused != null and focused.text.contains("的地圖"), "%s navigates to map action inside scrollable details" % method)
	if controller:
		await _joy(JOY_BUTTON_A)
	else:
		await _key(KEY_ENTER)
	await frames(3)
	check(screen._page == "region", "%s confirms jump to destination map" % method)
	if controller:
		await _joy(JOY_BUTTON_B)
	else:
		await _key(KEY_ESCAPE)
	await frames(3)
	focused = screen.get_viewport().gui_get_focus_owner() as Button
	check(screen._page == "quests" and focused != null and focused.text.contains("的地圖"), "%s returns one layer and restores action focus" % method)


## 世界地圖的每一段連線取樣，碰到的區域框只能是這條線的兩端。
static func _world_lines_cross_nodes(canvas: QuestMapCanvas) -> int:
	var crossings := 0
	for line: PackedVector2Array in canvas._lines:
		for marker: Control in canvas._markers:
			var rect := Rect2(marker.position, marker.size).grow(-2)
			if rect.has_point(line[0]) or rect.has_point(line[line.size() - 1]):
				continue
			var hit := false
			for i in line.size() - 1:
				for t in 21:
					if rect.has_point(line[i].lerp(line[i + 1], t / 20.0)):
						hit = true
			if hit:
				crossings += 1
	return crossings


func _test_required_route_steps() -> void:
	var catalog := QuestCatalog.new()
	catalog.load_story_sources()
	var quest := catalog.find("ch1_take_disk")
	check(quest.get("completion_requires_steps", false) == true, "formal disk quest explicitly requires its route steps")
	var bypass := {"ch1_prologue_exit": true, "ch1_dinner_done": true, "ch1_heard_brief": true, "ch1_street_route_open": false}
	var next := QuestCatalog.current_step(quest, bypass)
	check(next.get("complete_flag") == "watchdog_defeated" and next.get("location", {}).get("level") == "res://data/levels/ch1_warehouse.tres",
		"bypassing the optional street fight guides the player to the real warehouse objective")
	var at_vault := bypass.merged({"watchdog_defeated": true, "ch1_flood_gate_open": true})
	check(QuestCatalog.status(quest, at_vault) == "active" and QuestCatalog.current_step(quest, at_vault).get("complete_flag") == "ledger_disk_obtained",
		"bypassing the street still requires the real disk pickup")
	var route := ["ch1_street_route_open", "watchdog_defeated", "ch1_flood_gate_open"]
	for mask in 8:
		var flags := {"ch1_prologue_exit": true, "ch1_dinner_done": true, "ch1_heard_brief": true, "ledger_disk_obtained": true, "ch1_shop_open": true}
		for i in route.size():
			flags[route[i]] = bool(mask & (1 << i))
		var required_done := (mask & 6) == 6
		var expected := "completed" if required_done else "active"
		check(QuestCatalog.status(quest, flags) == expected, "disk possession cannot hide unfinished route mask=%d" % mask)
		var restored: Dictionary = JSON.parse_string(JSON.stringify(flags))
		check(QuestCatalog.status(quest, restored) == expected, "serialized flags retain exact route status mask=%d" % mask)
		if not required_done:
			var step := QuestCatalog.current_step(quest, flags)
			check(not step.is_empty() and not QuestCatalog.flag_set(flags, step.get("complete_flag", "")), "current step remains an actual unfinished route objective mask=%d" % mask)
			check(QuestMapState.new().target(catalog, "ch1_kasa", flags).get("id") == "ch1_take_disk", "default tracking retains the unfinished route before handoff mask=%d" % mask)
	for id in ["ch1_opening_box", "ch1_opening_cart"]:
		var opening := catalog.find(id)
		check(not opening.is_empty() and QuestCatalog.status(opening, {"ch1_shop_open": true, "ch1_prologue_exit": true}) == "completed", "a run already past the opening is not asked to redo %s" % id)
	var legacy := quest.duplicate(true)
	legacy.erase("completion_requires_steps")
	check(QuestCatalog.status(legacy, {"ledger_disk_obtained": true}) == "completed", "quests without the new opt-in retain their original terminal flag rule")
	var malformed := quest.duplicate(true)
	malformed["completion_requires_steps"] = "true"
	var invalid := QuestCatalog.new()
	invalid.read_source({"chapter": {"id": "ch1_kasa"}, "quests": [malformed]}, "test_optional_completion")
	check(invalid.quests.is_empty() and Array(invalid.issues).any(func(issue: String) -> bool: return issue.contains("completion_requires_steps")), "invalid completion policy reports its exact source field")


func _check_reading_yield_timing(level: Level) -> void:
	var guidance: QuestGuidance = level.hud.quest_guidance
	await frames(2)
	var row := guidance.row_world_rect()
	check(row.has_area(), "reading handoff fixture has a real objective row")
	if not row.has_area():
		return
	guidance.yielding = false
	guidance._row.modulate.a = 1.0
	var previous_motion := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(false)
	guidance._pulse_row()
	var reveal := guidance._pulse
	check(guidance._row.reveal == 0.0 and guidance.row_world_rect() == row, "the tracked step animates inside a fixed dock")
	guidance._refresh_target()
	check(guidance._pulse == reveal, "repeated polling of the same objective does not restart its transition")
	Settings.set_reduce_ui_motion(true)
	check(guidance._pulse == null and guidance._row.reveal == 1.0, "reduced motion immediately settles the objective")
	Settings.set_reduce_ui_motion(false)
	guidance._pulse_row()
	Settings.set_reduce_ui_motion(previous_motion)
	var surface := Node.new()
	level.add_child(surface)
	PromptLayout.add_obstacle(surface, func() -> Rect2: return row, true)
	guidance._process(1.0 / 60.0)
	check(guidance.yielding and guidance._row.modulate.a == 0.0, "a newly overlapping reading surface takes the objective pixels immediately")
	check(guidance._row.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the first yielding frame also stops objective hover input")
	await frames(3)
	check(guidance._row.modulate.a == 0.0, "an already-running objective pulse never restores alpha through a reading surface")
	surface.queue_free()
	await frames(2)


class CountingRouteIndex extends QuestMapIndex:
	var queries := 0

	func next_exit(from: String, to: String, flags: Dictionary, allow_locked := false) -> Dictionary:
		queries += 1
		return super.next_exit(from, to, flags, allow_locked)


func _check_destination_route_cache(level: Level) -> void:
	var guidance := level.hud.quest_guidance
	var original := guidance.maps
	var maps := CountingRouteIndex.new()
	maps.areas = original.areas
	guidance.maps = maps
	guidance._on_route_flag_changed(&"", false)
	var first := guidance._first_exit(WAREHOUSE)
	var original_count := maps.queries
	check(first == original.next_exit(level.data.resource_path, WAREHOUSE, GameState.world_flags) and not first.is_empty(),
		"the cache shares the real route graph")
	for frame in 120:
		guidance._first_exit(WAREHOUSE)
	check(maps.queries == original_count, "120 HUD updates do not search an unchanged route again")
	var old_flags := GameState.world_flags.duplicate()
	# Use a probe-only flag to exercise live publication without opening a story gate.
	GameState.set_flag(&"quest_route_probe", true, false)
	var updated := guidance._first_exit(WAREHOUSE)
	check(maps.queries > original_count and updated == original.next_exit(level.data.resource_path, WAREHOUSE, GameState.world_flags),
		"a live flag change invalidates the route before the next update")
	var after_signal := maps.queries
	GameState.world_flags = old_flags
	guidance._refresh_target()
	check(guidance._first_exit(WAREHOUSE) == first and maps.queries > after_signal,
		"a wholesale flag restore also invalidates the previous route")
	var after_restore := maps.queries
	guidance._first_exit("res://data/levels/missing_for_route.tres")
	var after_missing := maps.queries
	check(after_missing > after_restore and guidance._first_exit("res://data/levels/missing_for_route.tres").is_empty()
		and maps.queries == after_missing, "negative routes are also cached until the destination changes")
	guidance.maps = original
	guidance._on_route_flag_changed(&"", false)


func _check_destination_reading_priority(level: Level) -> void:
	var guidance: QuestGuidance = level.hud.quest_guidance
	var original := guidance._target
	var selected := false
	for quest: Dictionary in guidance.catalog.quests:
		var step := QuestCatalog.current_step(quest, GameState.world_flags)
		var location: Dictionary = step.get("location", {})
		var path := str(location.get("level", ""))
		if path.is_empty() or path == level.data.resource_path or guidance.maps.next_exit(level.data.resource_path, path, GameState.world_flags).is_empty():
			continue
		guidance._target = quest
		guidance._update_arrow()
		if guidance._arrow.visible:
			selected = true
			break
	check(selected, "a real other-area quest supplies the destination caption for handoff testing")
	if selected:
		var screen := guidance._arrow.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, guidance._arrow.size)
		var rect := guidance.get_viewport().get_canvas_transform().affine_inverse() * screen
		var surface := Node.new()
		level.add_child(surface)
		PromptLayout.add_obstacle(surface, func() -> Rect2: return rect, true)
		guidance._update_arrow()
		check(not guidance._arrow.visible, "the destination caption yields when its own pixels are needed for world reading")
		guidance._update_arrow()
		check(not guidance._arrow.visible, "a shifted destination caption keeps yielding throughout world reading")
		surface.free()
		guidance._update_arrow()
		check(guidance._arrow.visible, "the real destination caption returns after world reading releases its space")
		var cross_area_width := guidance._arrow.size.x
		var local_target := guidance._target.duplicate(true)
		var step := QuestCatalog.current_step(local_target, GameState.world_flags)
		step["location"] = {"level": level.data.resource_path, "cell": [500, 19]}
		guidance._target = local_target
		guidance._update_arrow()
		check(guidance._arrow.visible and guidance._arrow.tooltip_text == QuestCatalog.display_text(step, "title"), "an off-screen goal in this area replaces the previous exit hover text")
		check(guidance._arrow.size.x < cross_area_width and guidance._arrow.get_global_rect().end.x <= 628.01, "a bare arrow shrinks its hover and collision bounds within the screen edge")
		var visibility_changes: Array[bool] = []
		var record_visibility := func() -> void: visibility_changes.append(guidance._arrow.visible)
		guidance._arrow.visibility_changed.connect(record_visibility)
		for frame in 8:
			guidance._update_arrow()
		guidance._arrow.visibility_changed.disconnect(record_visibility)
		check(guidance._arrow.visible and visibility_changes.is_empty(), "a steady arrow stays visible through repeated HUD updates so hover can finish")
	guidance._target = original
	guidance._update_arrow()


func _check_fixed_hud_reading_space(level: Level) -> void:
	var hud := level.hud
	var inverse := runner.get_viewport().get_canvas_transform().affine_inverse()
	var obstacles: Array[Rect2] = []
	PromptLayout.collect_obstacles_except(level._bubbles, obstacles)
	for control: Control in [hud._timer_label, hud.credits_tag]:
		var rect := (inverse * control.get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, control.size.max(control.get_minimum_size()))
		check(obstacles.any(func(candidate: Rect2) -> bool: return candidate.encloses(rect)), "actual fixed HUD reserves its full visible reading rectangle: " + str(control.name))
	var feed := hud.pickup_feed
	for row in feed._rows:
		row.hide()
	feed.push("取得資料盤")
	PromptLayout.collect_obstacles_except(level._bubbles, obstacles)
	var occupied := (inverse * feed.get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, feed.size.max(feed.get_minimum_size()))
	check(obstacles.any(func(candidate: Rect2) -> bool: return candidate.encloses(occupied)), "an actual acquired-feed row reserves its allotted space on the first fade-in frame")
	feed._process(PickupFeed.HOLD + PickupFeed.FADE)
	PromptLayout.collect_obstacles_except(level._bubbles, obstacles)
	check(not obstacles.any(func(candidate: Rect2) -> bool: return candidate.encloses(occupied)), "expired acquired-feed rows release their reading reservation")


func _check_caption_avoids_actor(level: Level) -> void:
	var guidance: QuestGuidance = level.hud.quest_guidance
	var original_target := guidance._target
	var original_player := level.player.global_position
	var selected := false
	for quest: Dictionary in guidance.catalog.quests:
		var step := QuestCatalog.current_step(quest, GameState.world_flags)
		var path := str((step.get("location", {}) as Dictionary).get("level", ""))
		if path.is_empty() or path == level.data.resource_path or guidance.maps.next_exit(level.data.resource_path, path, GameState.world_flags).is_empty():
			continue
		guidance._target = quest
		guidance._update_arrow()
		if guidance._arrow.visible:
			selected = true
			break
	check(selected, "the actual catalog provides a cross-area caption for actor clearance")
	# 這一項只量「目的地字幕避開主角」（NE-498）。關卡裡其他會讓字幕讓位的東西——互動提示（主角被移到字幕位置時旁邊可能剛好有可互動的東西）、
	# 敵人與場景人物（AI 的位置取決於影格時間）——量的時候先拿掉，量完還原；三個程序同時跑時結果才不會因為時間而不同。
	var paused_prompts: Array[WorldPrompt] = []
	for prompt: WorldPrompt in PromptLayout._prompts:
		if is_instance_valid(prompt) and prompt.enabled:
			prompt.enabled = false
			paused_prompts.append(prompt)
	var other_obstacles: Dictionary[Node, Callable] = {}
	for owner: Node in PromptLayout._obstacles.keys():
		if owner is Enemy or owner is NpcActor:
			other_obstacles[owner] = PromptLayout._obstacles[owner]
			PromptLayout._obstacles.erase(owner)
	PromptLayout.invalidate()
	if selected:
		guidance._update_arrow()
		var inverse := runner.get_viewport().get_canvas_transform().affine_inverse()
		var original_position := guidance._arrow.position
		var text := guidance._arrow.text
		var rect := (inverse * guidance._arrow.get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, guidance._arrow.size.max(guidance._arrow.get_minimum_size()))
		var body := level.player.prompt_obstacle_rect()
		level.player.global_position += rect.get_center() - body.get_center()
		guidance._update_arrow()
		rect = (inverse * guidance._arrow.get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, guidance._arrow.size.max(guidance._arrow.get_minimum_size()))
		check(guidance._arrow.visible and not rect.intersects(level.player.prompt_obstacle_rect()), "the real destination caption finds a visible position clear of the actual player")
		check(guidance._arrow.text == text, "clearance preserves the real destination wording and direction")
		level.player.global_position = original_player
		guidance._update_arrow()
		check(guidance._arrow.visible and guidance._arrow.position.is_equal_approx(original_position), "the caption returns to its original edge position after the player clears it")
	level.player.global_position = original_player
	for prompt in paused_prompts:
		if is_instance_valid(prompt):
			prompt.enabled = true
	for owner: Node in other_obstacles:
		if is_instance_valid(owner) and owner.is_inside_tree():
			PromptLayout._obstacles[owner] = other_obstacles[owner]
	PromptLayout.invalidate()
	guidance._target = original_target
	guidance._update_arrow()


func _test_radio_objective_handoff() -> void:
	var previous_skip := Story.auto_skip
	Story.auto_skip = false
	GameState.start_new_run(GameState.difficulties[1])
	var level := await start_level(load(PAWN) as LevelData)
	Story.reset_active_presentation(&"test_setup")
	await frames(3)
	var guidance: QuestGuidance = level.hud.quest_guidance
	check(guidance._row.visible and not guidance._label.text.is_empty(), "radio handoff starts with a real visible quest objective")
	var text := guidance.objective_text()
	var idle := guidance._idle
	var normal_y := guidance._row.position.y
	Story.framing.amount = 1.0
	var safe := Story.framing.safe_rect()
	check(guidance._row.visible and guidance._row.get_global_rect().position.y >= safe.position.y
			and guidance._row.get_global_rect().end.y <= safe.end.y,
			"nearby cinematic preview keeps the objective fully below its upper bar")
	Story.framing.amount = 0.0
	check(is_equal_approx(guidance._row.position.y, normal_y)
			and guidance.objective_text() == text and guidance._idle == idle,
			"leaving preview returns the same objective to its original position without consuming its display time")
	Story._scenes["test_objective_radio"] = {"mode": "radio", "freeze": true, "lines": [{"speaker": "mei", "text": "重要通訊。"}]}
	check(Story.play(&"test_objective_radio", false), "objective handoff uses the actual radio presentation")
	check(not guidance._row.visible and not guidance._arrow.visible and guidance._row.mouse_filter == Control.MOUSE_FILTER_IGNORE, "radio takes objective pixels immediately before paused callbacks")
	await frames(3)
	check(guidance._idle == idle and guidance.objective_text() == text, "paused radio preserves the quest objective and its remaining idle time")
	Story.reset_active_presentation(&"test_teardown")
	check(guidance._row.visible and guidance._idle == idle and guidance.objective_text() == text, "radio exit restores the original objective without consuming its display time")
	Story._scenes.erase("test_objective_radio")
	var previous_skip_setting := Settings.get_skip_cutscenes()
	Settings.set_skip_cutscenes(false)
	check(Story.play(&"ch1_t_oldk_1", false), "objective handoff uses the authored Old K dialogue")
	await _prompt_ui_frame()
	check(Story.is_cinematic_active() and runner.get_tree().paused
			and not guidance._row.visible and not guidance._arrow.visible
			and guidance._row.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"locked dialogue hides the objective and its hover even after pausing the world")
	Story.reset_active_presentation(&"test_teardown")
	await _prompt_ui_frame()
	check(guidance._row.visible and guidance.objective_text() == text,
			"ending the dialogue restores the same objective")
	Settings.set_skip_cutscenes(previous_skip_setting)
	await end_level(level)
	Story.auto_skip = previous_skip


func _test_objective_row_fits_text() -> void:
	var row := QuestGuidance.ObjectiveRow.new()
	row.custom_minimum_size.x = QuestGuidance.TRACKER_WIDTH
	row.set_category("主線任務")
	row.label.text = "Follow the marker through the station and look for the maintenance ladder near the loading platform."
	runner.add_child(row)
	for frame in 6:
		await _prompt_ui_frame()
	var tall := row.size.y
	check(row.label.get_line_count() > 1, "the objective layout exercises a genuinely wrapped description")
	row.label.text = "返回當鋪。"
	for frame in 6:
		await _prompt_ui_frame()
	check(row.label.get_line_count() == 1 and is_equal_approx(row.size.y, row.get_combined_minimum_size().y)
			and row.size.y < tall and is_equal_approx(row.size.x, QuestGuidance.TRACKER_WIDTH),
			"a shorter objective removes unused vertical space while preserving the reading width")
	row.queue_free()
	await _prompt_ui_frame()
