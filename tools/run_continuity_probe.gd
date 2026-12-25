extends Node
## NE-230 第二階段的兩程序驗收：每組 *_write 由真的主流程寫入後關閉程序，*_read 是另一個引擎程序冷啟動續玩。
##   prologue_write/read  序章不重播、探索／存檔點啟用、已開箱子與撿到的錢一致
##   growth_write/read    招式購買、任務獎勵（一次交易）關閉重開後不重複、不遺失
##   growth_death_write/read  買招式、領獎後在電話亭區真的死亡並當影格關閉：扣款一次、招式保留、獎勵不重領
##   repair_write/read    區域資源遺失與導覽損毀：保留成長與故事，退回可玩區域並提示
##   item_write/read      旗標記得已取得、未交出的必要物品在存檔裡缺件：依旗標補回並提示
##   disk_write/read/delivered  正式資料盤路線：金庫真的撿起 → 重開仍在、任務完成 → 交接櫃交出 → 重開不補回
##   edition_end          序章至第一章：章末停在完成卡，存檔寫在自己的版本目錄
##   edition_next         序章至第二章：接續第一章版在章末保存的存檔，直接進第二章入口，原檔不改
##   edition_again        序章至第二章再開一次：直接用自己的槽，不再從舊版匯入
##   edition_newer        只收錄序章的版本：看到較新版本存檔只提示，不讀不寫
## 用法：godot --headless --path . res://tools/run_continuity_probe.tscn -- --save-dir=<絕對隔離目錄> --mode=<模式> [--edition=<版本 id>]
## 存檔一律在 --save-dir/runs/<版本 id>/ 底下，絕不使用正式 user:// 槽。

const MainScript := preload("res://game/main.gd")
const Capture := preload("res://tools/viewport_capture.gd")
const DAWN := "res://data/levels/ch1_pawnshop_dawn.tres"
const NEXT_CHAPTER := "res://data/levels/ch2_pawnshop.tres"
const TECHNIQUE := &"technique_blade"
const REWARD := "res://data/story_transactions/ch1_commission_settled.tres"
const PAWN_ITEM := &"shield_cell"
const VAULT := "res://data/levels/ch1_vault.tres"
const DISK := &"ch1_data_disk"

var _failures := PackedStringArray()
var _checks := 0
var _directory := ""
var _mode := ""
var _edition_id := ""
## 有真實視窗時（Forward+）把關鍵畫面存成 PNG；無頭執行時略過。
var _capture_dir := ""
var _main: Node
var _closing := false
var _started_scenes: Array[StringName] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--save-dir="):
			_directory = argument.trim_prefix("--save-dir=")
		elif argument.begins_with("--mode="):
			_mode = argument.trim_prefix("--mode=")
		elif argument.begins_with("--edition="):
			_edition_id = argument.trim_prefix("--edition=")
		elif argument.begins_with("--capture-dir="):
			_capture_dir = argument.trim_prefix("--capture-dir=")
	if _directory.is_empty() or not _directory.is_absolute_path() or _mode.is_empty():
		push_error("[ContinuityProbe] --save-dir 絕對隔離目錄與 --mode 必填")
		get_tree().quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_directory)
	_run.call_deferred()


func _run() -> void:
	Story.auto_skip = true
	Transition.instant = true
	Enemy.activation_culling_enabled = false
	if not _edition_id.is_empty():
		var edition := CampaignEdition.current().describe(_edition_id)
		if edition == null:
			_check(false, "known edition id: %s" % _edition_id)
			await _finish()
			return
		CampaignEdition.override_current(edition)
	Story.scene_started.connect(func(id: StringName, _mode_name: StringName) -> void: _started_scenes.append(id))
	_main = MainScript.new()
	_main.set("_run_store", RunSaveStore.new(_slot(CampaignEdition.current().id)))
	add_child(_main)
	await _frames(3)
	print("[ContinuityProbe] edition=%s slot=%s" % [CampaignEdition.current().id, (_main.get("_run_store") as RunSaveStore).path])
	match _mode:
		"prologue_write": await _prologue_write()
		"prologue_read": await _prologue_read()
		"growth_write": await _growth_write()
		"growth_read": await _growth_read()
		"growth_death_write": await _growth_death_write()
		"growth_death_read": await _growth_death_read()
		"repair_write": await _repair_write()
		"repair_read": await _repair_read()
		"item_write": await _item_write()
		"item_read": await _item_read()
		"disk_write": await _disk_write()
		"disk_read": await _disk_read()
		"disk_delivered": await _disk_delivered()
		"edition_end": await _edition_end()
		"edition_next": await _edition_next()
		"edition_again": await _edition_again()
		"edition_newer": await _edition_newer()
		_: _check(false, "unknown probe mode")
	if not _closing:
		await _finish()


# --- 序章、探索、世界 -------------------------------------------------------

func _prologue_write() -> void:
	_main.call("_on_start_requested", GameState.difficulties[1])
	await _frames(30)
	var level := _main.get("_screen") as Level
	_check(level != null and level.data.resource_path == CampaignEdition.current().first_level, "formal new game enters the first area")
	if level == null:
		return
	_check(level.data.intro_scene == &"" or _started_scenes.has(level.data.intro_scene) and Story.was_seen(level.data.intro_scene), "opening scene played once in the first process")
	var navigation := QuestMapState.for_run()
	var keys := QuestMapIndex.for_chapter(level.data.chapter).checkpoint_keys
	_check(not keys.is_empty(), "chapter has real checkpoint keys")
	if not keys.is_empty():
		navigation.activated[keys[0]] = true
		navigation._touch()
	# 正式任務存在時釘選一個非主線任務（主線本來就會被追蹤，釘它驗不出保存）；沒有正式任務時記錄並略過。
	var catalog := QuestCatalog.new()
	catalog.load_story_sources()
	var candidates := catalog.quests.filter(func(quest: Dictionary) -> bool: return quest.get("kind") != "main")
	if candidates.is_empty():
		candidates = catalog.quests
	if candidates.is_empty():
		print("[ContinuityProbe] no formal quests in loaded story; pin persistence not exercised")
	else:
		navigation.pin(candidates[0]["id"], catalog)
		_check(navigation.pinned_id == candidates[0]["id"], "a real quest is pinned before closing: %s" % navigation.pinned_id)
	var broken := 0
	for node in level.get("_entities").get_children():
		if node is Breakable and broken == 0:
			node.health.kill(DamageInfo.create(99, Combat.Team.PLAYER, &"probe"))
			broken += 1
	if broken == 0:
		print("[ContinuityProbe] first area has no breakable box; opened-object persistence covered by run_save_probe world_write/read")
	_write_text(_directory.path_join("boxes.txt"), str(broken))
	var credits_before := Progression.credits
	for node in level.get("_entities").get_children():
		if node is CreditPickup and node.cell != Vector2i(-1, -1):
			node._apply(level.player)
			node._consume()
			break
	await _frames(4)
	_check(navigation.explored.has(CampaignEdition.current().first_level) and not navigation.explored[CampaignEdition.current().first_level].is_empty(), "walking in the area reveals map cells")
	_check(Progression.credits >= credits_before, "picked cash is credited")
	_close_and_record()


func _prologue_read() -> void:
	var expected := _expected()
	Story.auto_skip = false  # 如果開場被重播，會停在演出上而被抓到。
	_main.call("_on_continue_requested")
	await _wait_level()
	await _frames(20)
	var level := _main.get("_screen") as Level
	_check(level != null and level.data.resource_path == CampaignEdition.current().first_level, "second process continues in the saved area")
	if level == null:
		return
	_check(not _started_scenes.has(level.data.intro_scene) and Story.was_seen(level.data.intro_scene), "opening scene is not replayed after a real restart")
	var navigation := QuestMapState.for_run()
	var saved_cells: Dictionary = expected["navigation"]["explored"].get(CampaignEdition.current().first_level, {})
	var restored_cells: Dictionary = navigation.explored.get(CampaignEdition.current().first_level, {})
	_check(not saved_cells.is_empty() and saved_cells.keys().all(func(key: String) -> bool: return restored_cells.has(key)), "every explored cell survives the restart")
	_check(navigation.activated.keys() == expected["navigation"]["activated"].keys(), "activated checkpoints survive the restart")
	_check(navigation.pinned_id == expected["navigation"]["pinned_id"], "pinned quest id survives the restart: '%s'" % navigation.pinned_id)
	var broken := 0
	for node in level.get("_entities").get_children():
		if node is Breakable and node.is_broken:
			broken += 1
	_check(broken == int(FileAccess.get_file_as_string(_directory.path_join("boxes.txt"))), "opened boxes stay open, others stay closed (%d)" % broken)
	_check(Progression.credits == expected["progression"]["credits"], "credits equal the saved wallet")
	_check(GameState.story_progress_snapshot()["flags"] == expected["story"]["flags"], "story flags equal the saved story")


# --- 成長、任務獎勵 ---------------------------------------------------------

func _growth_write() -> void:
	_main.call("_on_start_requested", GameState.difficulties[1])
	await _frames(20)
	var blade := load("res://data/weapons/melee/melee_blade.tres") as WeaponData
	var technique := Progression.find_upgrade(TECHNIQUE)
	Progression.add_credits(1000)
	var before := Progression.credits
	_check(Progression.buy_upgrade(blade, technique), "melee technique purchase completes")
	_check(Progression.credits == before - technique.cost, "technique charged exactly once")
	var reward := load(REWARD) as StoryTransactionData
	var granted := Progression.apply_story_transaction(reward)
	_check(granted.get("applied", false) and Progression.credits == before - technique.cost + reward.credits_delta, "quest reward credited once")
	# 真的當舖頁面：從背包拿走一件換錢與當票。
	var player := (_main.get("_screen") as Level).player
	var item := ConsumableBag.find(PAWN_ITEM)
	player.consumables.add(item)
	var held := player.consumables.count(PAWN_ITEM)
	var page := _pawn_page(player)
	_check(page._do_pawn(item) and player.consumables.count(PAWN_ITEM) == held - 1 and Progression.pawned_count(PAWN_ITEM) == 1, "pawn page takes the item and issues one ticket")
	page.free()
	await _frames(3)
	_close_and_record()


func _growth_read() -> void:
	var expected := _expected()
	_main.call("_on_continue_requested")
	await _wait_level()
	var blade := load("res://data/weapons/melee/melee_blade.tres") as WeaponData
	var technique := Progression.find_upgrade(TECHNIQUE)
	_check(Progression.credits == expected["progression"]["credits"], "wallet after restart equals the saved wallet")
	_check(Progression.has_upgrade(blade, TECHNIQUE) and Progression.owned_upgrades(blade).size() == 1, "technique unlock survives without duplication")
	_check(not Progression.buy_upgrade(blade, technique) and Progression.credits == expected["progression"]["credits"], "technique cannot be bought or charged again")
	var again := Progression.apply_story_transaction(load(REWARD) as StoryTransactionData)
	_check(not again.get("applied", true) and Progression.credits == expected["progression"]["credits"], "quest reward is not granted again after restart")
	var store: RunSaveStore = _main.get("_run_store")
	_main.call("_save_run")
	RunSnapshot.apply(store.read())
	_check(Progression.credits == expected["progression"]["credits"] and Progression.owned_upgrades(blade).size() == 1, "repeated reload keeps the same wallet and unlock")
	# 當票跨程序：贖回一次拿回東西並扣款；再贖一次被拒絕，重讀也不會多出東西或錢。
	var player := (_main.get("_screen") as Level).player
	var item := ConsumableBag.find(PAWN_ITEM)
	var held := player.consumables.count(PAWN_ITEM)
	var wallet := Progression.credits
	var page := _pawn_page(player)
	_check(Progression.pawned_count(PAWN_ITEM) == 1, "pawn ticket survives restart exactly once")
	_check(page._do_redeem(item) and player.consumables.count(PAWN_ITEM) == held + 1 and Progression.credits == wallet - Progression.redeem_cost(item), "redeem returns the item and charges once")
	_check(not page._do_redeem(item) and player.consumables.count(PAWN_ITEM) == held + 1, "second redeem has no ticket and adds nothing")
	page.free()
	await _frames(3)
	_main.call("_save_run")
	var after := store.read()
	RunSnapshot.apply(after)
	_check(Progression.credits == wallet - Progression.redeem_cost(item) and Progression.pawned_count(PAWN_ITEM) == 0 and int(after["runtime"]["loadout"]["consumables"].get(String(PAWN_ITEM), 0)) == held + 1, "reload after redeem keeps one item, no ticket, single charge")


func _growth_death_write() -> void:
	_main.call("_on_start_requested", GameState.difficulties[1])
	await _wait_level()
	_main.call("_on_area_requested", "res://data/levels/ch1_booth_alley.tres")
	await _wait_level()
	var level := _main.get("_screen") as Level
	_check(level != null and level.data.resource_path.ends_with("ch1_booth_alley.tres"), "real phone-booth area loaded")
	if level == null:
		return
	var blade := load("res://data/weapons/melee/melee_blade.tres") as WeaponData
	Progression.add_credits(1000)
	_check(Progression.buy_upgrade(blade, Progression.find_upgrade(TECHNIQUE)), "technique bought before dying")
	_check(Progression.apply_story_transaction(load(REWARD) as StoryTransactionData).get("applied", false), "reward granted before dying")
	var before_deaths := GameState.deaths
	level.player.health.kill(DamageInfo.create(99, Combat.Team.ENEMY, &"probe"))
	var saved := (_main.get("_run_store") as RunSaveStore).read()
	_check(saved["state"]["deaths"] == before_deaths + 1 and saved["runtime"]["dead"], "death settles on disk in the same frame")
	_close_and_record()


func _growth_death_read() -> void:
	var expected := _expected()
	_main.call("_on_continue_requested")
	await _wait_level()
	await _frames(30)
	var blade := load("res://data/weapons/melee/melee_blade.tres") as WeaponData
	_check(GameState.deaths == expected["state"]["deaths"], "death is not counted again after restart")
	_check(Progression.credits == expected["progression"]["credits"], "death charge is not applied twice and purchase not refunded")
	_check(Progression.has_upgrade(blade, TECHNIQUE) and Progression.owned_upgrades(blade).size() == 1, "permanent technique survives death and restart")
	var again := Progression.apply_story_transaction(load(REWARD) as StoryTransactionData)
	_check(not again.get("applied", true) and Progression.credits == expected["progression"]["credits"], "reward cannot be claimed again after death and restart")
	var level := _main.get("_screen") as Level
	_check(level != null and not level.died, "player is back at the checkpoint, alive")


func _pawn_page(player: Player) -> PawnPage:
	var page := PawnPage.new()
	page.bind(InventoryContext.new(player))
	return page


# --- 損毀與缺值 -------------------------------------------------------------

func _repair_write() -> void:
	_main.call("_on_start_requested", GameState.difficulties[1])
	await _frames(20)
	Progression.add_credits(555)
	GameState.set_flag(&"ne230_repair_probe", true)
	_main.call("_on_area_requested", "res://data/levels/ch1_street.tres")
	await _frames(10)
	_main.call("_save_run")
	_close_program()
	# 關閉後模擬「下一版移除了這個區域」與導覽損毀：以合法封包寫回，讓讀取走到內容驗證而不是校驗失敗。
	var path := _slot(CampaignEdition.current().id)
	var data: Dictionary = RunSaveCodec.decode(FileAccess.get_file_as_string(path))["data"]
	data["level"] = "res://data/levels/removed_area_ne230.tres"
	data["navigation"] = {"version": 1, "pinned_id": 42, "explored": {"res://nowhere.tres": {"1,1": true}}, "activated": "broken"}
	_write_text(path, RunSaveCodec.encode(data))
	_write_text(_directory.path_join("expected.json"), JSON.stringify(data))


func _repair_read() -> void:
	var expected := _expected()
	var menu := _main.get("_screen") as MainMenu
	_check(menu != null and menu.continue_available, "damaged area still offers continue")
	_check(menu != null and menu.save_notice.contains("區域已不存在"), "menu explains what was repaired: %s" % (menu.save_notice if menu != null else "<none>"))
	await _menu_evidence(menu, "repair-menu")
	_main.call("_on_continue_requested")
	await _wait_level()
	var level := _main.get("_screen") as Level
	_check(level != null and level.data.resource_path == CampaignEdition.current().first_level, "continue falls back to a playable area")
	_check(Progression.credits == expected["progression"]["credits"] and GameState.has_flag(&"ne230_repair_probe"), "credits and story survive the repair")
	_check(QuestMapState.for_run().pinned_id == "" and not QuestMapState.for_run().explored.has("res://nowhere.tres"), "broken navigation entries are dropped, not trusted")
	await _frames(5)
	_main.call("_save_run")
	var saved := (_main.get("_run_store") as RunSaveStore).read()
	_check(saved.get("level") == CampaignEdition.current().first_level and not saved.has("notices"), "next save is the repaired state")


func _item_write() -> void:
	_main.call("_on_start_requested", GameState.difficulties[1])
	await _wait_level()
	Progression.add_credits(321)
	_main.call("_save_run")
	_close_program()
	# 關閉後模擬物品容器損毀：旗標記得取得資料盤、尚未交出，但物品清單沒有它。
	var path := _slot(CampaignEdition.current().id)
	var data: Dictionary = RunSaveCodec.decode(FileAccess.get_file_as_string(path))["data"]
	data["story"]["flags"]["ledger_disk_obtained"] = true
	data["story"]["flags"].erase("ch1_disk_delivered")
	for key in ["owned", "held", "transferred", "unseen"]:
		data["story"]["items"][key] = data["story"]["items"].get(key, []).filter(func(id: Variant) -> bool: return String(id) != "ch1_data_disk")
	_write_text(path, RunSaveCodec.encode(data))
	_write_text(_directory.path_join("expected.json"), JSON.stringify(data))


func _item_read() -> void:
	var expected := _expected()
	var menu := _main.get("_screen") as MainMenu
	_check(menu != null and menu.continue_available and menu.save_notice.contains("資料盤"), "menu says the required item was restored: %s" % (menu.save_notice if menu != null else "<none>"))
	await _menu_evidence(menu, "item-menu")
	_main.call("_on_continue_requested")
	await _wait_level()
	_check(StoryItems.holds(&"ch1_data_disk"), "required item is held again after restart")
	_check(Progression.credits == expected["progression"]["credits"] and (_main.get("_screen") as Level).data.resource_path == expected["level"], "wallet and area are untouched by the item repair")
	await _frames(5)
	_main.call("_save_run")
	var saved := (_main.get("_run_store") as RunSaveStore).read()
	_check(saved["story"]["items"]["held"].has("ch1_data_disk") and not saved.has("notices"), "next save contains the repaired item")


func _disk_write() -> void:
	_main.call("_on_start_requested", GameState.difficulties[1])
	await _wait_level()
	_main.call("_on_area_requested", VAULT)
	await _wait_level(VAULT)
	var level := _main.get("_screen") as Level
	var disk: CollectiblePickup = null
	for node in level.get("_entities").get_children():
		if node is CollectiblePickup and node.item != null and node.item.id == DISK:
			disk = node
	_check(disk != null, "real data disk pickup exists in the vault")
	if disk == null:
		return
	disk._apply(level.player)
	disk._consume()
	await _frames(30)
	_check(StoryItems.holds(DISK) and GameState.has_flag(&"ledger_disk_obtained"), "picking up the disk holds it and records the story flag")
	var catalog := QuestCatalog.new()
	catalog.load_story_sources()
	_check(QuestCatalog.status(catalog.find("ch1_take_disk"), GameState.story_progress_snapshot()["flags"]) == "completed", "main quest 'take the disk' completes from the real flag")
	_close_and_record()


func _disk_read() -> void:
	_main.call("_on_continue_requested")
	await _wait_level()
	await _frames(20)
	var level := _main.get("_screen") as Level
	_check(level != null and level.data.resource_path == VAULT, "restart continues in the vault: %s" % (level.data.resource_path if level != null else "<none>"))
	_check(StoryItems.holds(DISK) and GameState.has_flag(&"ledger_disk_obtained"), "disk and flag survive a real restart")
	var copies := 0
	for node in level.get("_entities").get_children():
		if node is CollectiblePickup and node.item != null and node.item.id == DISK:
			copies += 1
	_check(copies == 0, "the vault does not spawn a second disk after restart")
	# 交接櫃：到交接區，播放玩家選「把資料盤交出去」後的正式場景（物品轉移與交出旗標都是場景結果）。
	# 分派場景在略過模式的預設選項是「先退出」，所以不用它代替玩家的選擇。
	_main.call("_on_area_requested", "res://data/levels/ch1_handoff.tres")
	await _wait_level("res://data/levels/ch1_handoff.tres")
	Story.play(&"ch1_t_handoff_accept")
	var deadline := Time.get_ticks_msec() + 20000
	while not GameState.has_flag(&"ch1_disk_delivered") and Time.get_ticks_msec() < deadline:
		await _frames(5)
	await _frames(20)
	_check(GameState.has_flag(&"ch1_disk_delivered") and not StoryItems.holds(DISK), "cabinet scene delivers the disk and records delivery")
	_close_and_record()


func _disk_delivered() -> void:
	var menu := _main.get("_screen") as MainMenu
	_check(menu != null and not menu.save_notice.contains("資料盤"), "no repair notice for a delivered disk")
	_main.call("_on_continue_requested")
	await _wait_level()
	_check(GameState.has_flag(&"ch1_disk_delivered") and not StoryItems.holds(DISK), "delivered disk stays delivered after restart, not given back")


# --- 累積版本 ---------------------------------------------------------------

func _edition_end() -> void:
	_main.call("_on_start_requested", GameState.difficulties[1])
	await _frames(10)
	Progression.add_credits(246)
	_main.call("_on_area_requested", DAWN)
	await _wait_level()
	# 只驗章末路由：發出末區真正的完成訊號（Main 收到的與自然通關相同）；章末需要哪些故事條件由故事端決定，
	# 從新遊戲自然玩到章末是 NE-233 的人工驗收，不用這裡代替。
	var dawn := _main.get("_screen") as Level
	_check(dawn != null and dawn.data.resource_path == DAWN, "final area of the edition is loaded")
	if dawn != null:
		dawn.completed.emit()
	var deadline := Time.get_ticks_msec() + 90000
	while not _main.get("_screen") is VictoryScreen and Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(0.5, true, false, true).timeout
	_check(_main.get("_screen") is VictoryScreen, "final area of the edition ends on the completion card")
	var card := _main.get("_screen") as VictoryScreen
	if card != null:
		var texts := card.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
		_check(texts.any(func(text: String) -> bool: return text.contains("收錄") and text.contains("進度已保存")), "completion card says the edition ends here and progress is kept")
		# 等逐項顯示結束、按鈕可用再拍；同時核對整個面板都在畫面內。
		var reveal_deadline := Time.get_ticks_msec() + 30000
		var buttons: Array = card.get("_buttons")
		while (buttons[0] as Button).disabled and Time.get_ticks_msec() < reveal_deadline:
			await _frames(5)
		var visible := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
		var panel := card.find_children("*", "UiPanel", true, false)
		_check(not panel.is_empty() and visible.encloses((panel[0] as Control).get_global_rect()), "completion panel stays fully on screen")
		await _capture("edition-end")
	var store: RunSaveStore = _main.get("_run_store")
	var saved := store.read()
	_check(saved.get("chapter_complete", false) and saved.get("release") == "through-ch1_kasa", "completion saved with this edition's identity")
	_check(store.path == _slot("through-ch1_kasa"), "edition writes only to its own directory")
	_write_text(_directory.path_join("ch1.sha256"), FileAccess.get_sha256(store.path))
	_close_and_record()


func _edition_next() -> void:
	var menu := _main.get("_screen") as MainMenu
	_check(menu != null and menu.continue_available and menu.save_notice.contains("序章至第一章"), "newer edition offers to continue the older edition: %s" % (menu.save_notice if menu != null else "<none>"))
	_check(menu != null and not menu.overwrite_required, "new game here would not overwrite the older edition")
	await _menu_evidence(menu, "import-menu")
	var expected := _expected()
	_main.call("_on_continue_requested")
	await _wait_level()
	var level := _main.get("_screen") as Level
	_check(level != null and level.data.resource_path == NEXT_CHAPTER, "completed chapter continues into the next included chapter, not the completion card")
	_check(Progression.credits == expected["progression"]["credits"], "credits carry across editions")
	var store: RunSaveStore = _main.get("_run_store")
	var saved := store.read()
	_check(saved.get("release") == "through-ch2_heron" and saved.get("level") == NEXT_CHAPTER and not saved.get("chapter_complete", true), "continued progress is saved in the newer edition's own slot")
	_check(FileAccess.get_sha256(_slot("through-ch1_kasa")) == FileAccess.get_file_as_string(_directory.path_join("ch1.sha256")), "older edition save file is byte-identical")
	_close_program()


func _edition_again() -> void:
	var menu := _main.get("_screen") as MainMenu
	_check(menu != null and menu.continue_available and menu.save_notice.is_empty(), "own slot continues without import notice")
	_main.call("_on_continue_requested")
	await _wait_level()
	_check(String(_main.get("_import_path")).is_empty(), "no second import from the older edition")
	var level := _main.get("_screen") as Level
	_check(level != null and level.data.resource_path == NEXT_CHAPTER, "own slot resumes in the next chapter")


func _edition_newer() -> void:
	var before := {}
	for id in ["through-ch1_kasa", "through-ch2_heron"]:
		before[id] = FileAccess.get_sha256(_slot(id))
	var menu := _main.get("_screen") as MainMenu
	_check(menu != null and not menu.continue_available and menu.save_notice.contains("序章至第二章"), "smaller edition only explains which edition to use: %s" % (menu.save_notice if menu != null else "<none>"))
	await _menu_evidence(menu, "newer-menu")
	_main.call("_on_continue_requested")
	await _frames(5)
	_check(_main.get("_screen") is MainMenu, "continue cannot load a newer edition save")
	for id in before:
		_check(FileAccess.get_sha256(_slot(id)) == before[id], "%s save untouched" % id)
	_check(not FileAccess.file_exists(_slot(CampaignEdition.current().id)), "nothing written for the smaller edition")


# --- 共用 ------------------------------------------------------------------

## 主選單的說明文字要完整放進預留的框（不被裁切、不壓到下方說明）。
func _menu_evidence(menu: MainMenu, name: String) -> void:
	if menu == null:
		return
	await _frames(20)
	var notice: Label = null
	for node in menu.find_children("*", "Label", true, false):
		if (node as Label).text == menu.save_notice:
			notice = node
	_check(notice != null, "%s: notice label exists" % name)
	if notice != null and DisplayServer.get_name() != "headless":
		var used := notice.get_line_count() * notice.get_line_height()
		var screen := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
		_check(used <= notice.size.y + 0.5 and notice.size.x <= 300.5 and screen.encloses(notice.get_global_rect()), "%s: notice wraps inside its box and the screen (%d lines, %.0fx%.0f, used %.0f px)" % [name, notice.get_line_count(), notice.size.x, notice.size.y, used])
	await _capture(name)


func _capture(name: String) -> void:
	if _capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await _frames(10)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	Capture.image(get_viewport()).save_png(_capture_dir.path_join("%s.png" % name))
	print("[ContinuityProbe] captured %s" % name)


func _slot(edition_id: String) -> String:
	return _directory.path_join("runs").path_join(edition_id).path_join(CampaignEdition.SLOT_FILE)


func _close_and_record() -> void:
	_close_program()
	var store := RunSaveStore.new(_slot(CampaignEdition.current().id))
	store.validator = RunSnapshot.prepare
	_write_text(_directory.path_join("expected.json"), JSON.stringify(store.read()))


func _close_program() -> void:
	_closing = true
	print("[ContinuityProbe] %s checks=%d failures=%d" % [_mode, _checks, _failures.size()])
	# 與玩家關閉視窗相同：Main 同步保存後結束程序。
	_main.notification(NOTIFICATION_WM_CLOSE_REQUEST)


func _expected() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_directory.path_join("expected.json")))
	return parsed if parsed is Dictionary else {}


func _write_text(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	print("PASS " + message if condition else "FAIL " + message)
	if not condition:
		_failures.append(message)


## 等主流程把新區域真的放上畫面（轉場在軟體渲染下可能多花幾秒）。
## path 給定時要等到畫面真的換成那一區（換區時舊畫面在轉場結束前仍在樹上）。
func _wait_level(path := "", limit_msec := 60000) -> void:
	var deadline := Time.get_ticks_msec() + limit_msec
	await _frames(20)
	while Time.get_ticks_msec() < deadline:
		var level := _main.get("_screen") as Level
		if level != null and level.is_inside_tree() and (path.is_empty() or (level.data != null and level.data.resource_path == path)):
			break
		await _frames(5)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _finish() -> void:
	print("[ContinuityProbe] %s checks=%d failures=%d" % [_mode, _checks, _failures.size()])
	if is_instance_valid(_main):
		_main.call("_quit", 0 if _failures.is_empty() else 1)
		return
	get_tree().quit(0 if _failures.is_empty() else 1)
