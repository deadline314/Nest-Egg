class_name Chapter2EnemiesSuite
extends EnemySuiteBase
## 第二章（鷺）的戰鬥（NE-265、NE-266）：頭目阿勇與兩種市集新敵人（押運手、票據投手）。
## 阿勇（NE-607）：打中幾下帳本就記幾筆、闔上照數還；結帳台把帳當場結清；棍子會被頂飛或卡進桌子，之後改舉家具；
## 那張「清」只給看一次；兩條路（斷連：隔離箱；保留：倒下並復原一次、開匣蓋）與死亡重試。每一段都不看體力。
## 也驗證第二章遭遇的配置；共用框架新增欄位的讀取與防呆在 Chapter1EnemiesSuite。

const ESCORT_PATH := "res://data/enemies/ch2_escort.tres"
const THROWER_PATH := "res://data/enemies/ch2_bill_thrower.tres"
const YONG_PATH := "res://data/enemies/yong.tres"
const OFFICE_PATH := "res://data/levels/ch2_ledger_office.tres"
const DESIGN_PATH := "res://data/levels/ch2_design.json"
const YONG_TILE := 40.0
const SLIP := &"ch2_slip_choice"
const FLAGS: Array[StringName] = [&"yong_link_choice", &"yong_link_isolated", &"yong_link_revoked", &"yong_revival_done", &"ch2_yong_subdued", SLIP]


func run() -> void:
	_test_data()
	preload("res://tests/helpers/boss_pad_floor_checks.gd").run(self)
	await _test_slam()
	await _test_ledger()
	await _test_pages()
	await _test_plates()
	await _test_torn_ledger()
	await _test_ledger_side()
	await _test_poke()
	await _test_baton_and_furniture()
	await _test_wedge()
	await _test_beats()
	await _test_slip()
	await _test_grab()
	await _test_cut_route()
	await _test_keep_route()
	await _test_retry_stages()
	await _test_escort_dash()
	await _test_thrower_fan_and_bypass()
	await _test_office_glass()
	_test_encounters()
	await check_defeatable_on_every_difficulty([ESCORT_PATH, THROWER_PATH])


func _test_data() -> void:
	check_enemy_data([ESCORT_PATH, THROWER_PATH, YONG_PATH], [&"ch2_escort_contact", &"ch2_escort_baton", &"ch2_bill_thrower_contact", &"bill_paper"])
	var cards := {}
	for card in DefeatCodex.get_all_cards():
		cards[card["id"]] = card
	for id: StringName in [&"yong_contact", &"yong_baton", &"yong_jab", &"yong_paper", &"yong_furniture", &"yong_grab"]:
		check(cards.has(id) and str(cards[id].get("hint", "")).is_empty(), "yong's defeat card %s says what happened and not what to do" % id)
	BossPattern.clear_cache()
	var pattern := BossPattern.load_for(&"yong")
	check(pattern.errors.is_empty(), "yong's boss data loads without errors: %s" % [pattern.errors])
	for key: String in ["box_prompt", "pull_prompt", "slip_prompt"]:
		for language: String in StoryLocale.LANGUAGES:
			var field := key if language == StoryLocale.SOURCE_LANGUAGE else StoryLocale.field_key(key, language)
			var authored: Variant = pattern.hooks.get(field)
			check(authored is String and authored.contains("{interact}"),
				"Yong's %s guide keeps the live interact binding for %s" % [key, language])
	var baton := RigLibrary.optional_texture(str(pattern.hooks.get("baton_art", "")))
	check(baton != null and baton.get_size() == Vector2(96, 20), "the configured baton texture matches the authored grip canvas")
	for set_name in ["cut_box", "keep", "revived", "subdue", "subdue_revived"]:
		check(pattern.phase_sets.has(set_name), "yong has the %s phase set" % set_name)
	check(str(pattern.phases[0].get("ends_on", "")) == "ledger_gone" and str(pattern.phases[1].get("ends_on", "")) == "table_down" and str(pattern.phases[2]["event"]) == "choice",
			"the first two parts of the fight end on something the player does, then comes the choice")
	for index in GameState.difficulties.size():
		GameState.difficulty = GameState.difficulties[index]
		var scale := lerpf(1.0, GameState.difficulty.enemy_cooldown_multiplier, 0.5)
		var slam := float(pattern.moves[&"slam"]["telegraph"]) * scale
		check(slam >= 0.7 and slam <= 1.0, "the baton slam winds up for about 0.8 s on %s (%.2f s)" % [GameState.difficulty.id, slam])
		check(float(pattern.moves[&"close_book"]["telegraph"]) * scale >= 1.0, "closing the ledger shows for at least a second on %s" % GameState.difficulty.id)
	GameState.difficulty = GameState.difficulties[1]


func _reset_flags() -> void:
	for flag in FLAGS:
		GameState.set_flag(flag, false, false)
	GameState.set_flag(&"yong_link_choice", "unset", false)
	GameState.set_flag(SLIP, "unset", false)


func _spawn_yong(wake := true) -> PatternBoss:
	if GameState.get_flag(&"yong_link_choice") == null:
		_reset_flags()
	var yong := spawn(YONG_PATH, YONG_TILE) as PatternBoss
	await physics_frames(3)
	if wake and is_instance_valid(yong):
		yong.call(&"_wake")
		await wait_state(yong, &"idle", 120)
	return yong


func _force_move(boss: PatternBoss, id: StringName) -> void:
	boss.set("_move_id", id)
	boss.fsm.transition(&"windup")


func _test_slam() -> void:
	await open_level(YONG_TILE - 3.0)
	var yong := await _spawn_yong()
	check(yong.get("_baton_texture") is Texture2D, "the real boss loads the configured baton texture")
	yong.plates.stop()
	yong.global_position.x = YONG_TILE * 16.0
	place_player(YONG_TILE - 3.0)
	await physics_frames(2)
	var before := level.player.health.current
	_force_move(yong, &"slam")
	check(yong.telegraph_seconds(&"slam") >= 0.7, "the slam telegraph lasts about 0.8 s")
	await wait_state(yong, &"recover", 120)
	check(yong.last_slam_result() == &"hit" and before - level.player.health.current == 2, "a slam that lands deals 2 (%s, %d)" % [yong.last_slam_result(), before - level.player.health.current])
	await wait_state(yong, &"idle", 160)
	place_player(YONG_TILE - 12.0)
	await physics_frames(2)
	_force_move(yong, &"slam")
	await physics_frames(10)
	place_player(YONG_TILE - 14.0)  # 看到判定區後退開
	await wait_state(yong, &"recover", 120)
	check(yong.last_slam_result() == &"whiff" and yong.recover_left() >= 1.0, "a whiffed slam leaves a punish window of at least 1 s (%.2f s)" % yong.recover_left())
	await end_level(level)


## 一發玩家的攻擊打在他身上，等到下一筆能記。
func _strike(yong: YongBoss, info: DamageInfo = null) -> void:
	yong.hurtbox.receive(info if info != null else hit(1))
	await physics_frames(5)


func _part(yong: YongBoss, id: StringName) -> Hurtbox:
	return yong._parts_by_id[id]


## 打幾下記幾筆、不扣體力；闔上之前紙先一張張浮起來；照數飛回來，還完歸零。
func _test_ledger() -> void:
	await open_level(YONG_TILE - 12.0)
	var yong := await _spawn_yong() as YongBoss
	yong.plates.stop()
	level.player.set_physics_process(false)
	var cells: Array[float] = []
	var record := func(value: float, _total: int, _name: String) -> void: cells.append(value)
	EventBus.boss_cells_changed.connect(record)
	yong._book_rest = 99.0
	for i in 4:
		await _strike(yong)
	EventBus.boss_cells_changed.disconnect(record)
	check(yong.ledger.entries == 4 and cells.back() == 4.0, "four hits write four entries and the cells under the bar say so (%d, %s)" % [yong.ledger.entries, cells])
	check(yong.health.current == yong.health.max_health and yong.part_ratio(&"ledger") == 1.0, "hits on his armour take nothing off him or the ledger")
	await physics_frames(1)
	check(yong.ledger.z_index == yong.z_index + YongLedger.LAYER and YongLedger.LAYER < yong.rig.hand_draw_z(&"front"), "the whole ledger shows in front of his leg and behind his hand (%d on layer %d)" % [yong.ledger.z_index, yong.z_index])
	for i in 12:
		await _strike(yong)
	check(yong.ledger.entries == yong.ledger.cap, "a full ledger takes no more entries (%d)" % yong.ledger.entries)
	yong.ledger._set_entries(4)
	ProjectilePool.container().get_children().map(func(node: Node) -> void: (node as Projectile).deactivate() if (node as Projectile).active else null)
	_force_move(yong, &"close_book")
	var most_risen := 0
	var early := 0
	var windup := 0
	while yong.fsm.is_in(&"windup") and windup < 200:
		windup += 1
		most_risen = maxi(most_risen, yong.ledger.risen)
		early = maxi(early, _sheets())
		await physics_frames(1)
	check(windup >= 60 and most_risen == 4 and early == 0, "the slips rise one by one for a second before any of them flies (%d frames, %d up, %d thrown)" % [windup, most_risen, early])
	var thrown := 0
	var up := yong.ledger.risen
	for i in 120:
		if yong.ledger.risen < up and _sheets() > 0:
			thrown += up - yong.ledger.risen
		up = yong.ledger.risen
		if not yong.fsm.is_in(&"act"):
			break
		await physics_frames(1)
	check(thrown == 4, "he returns exactly as many sheets as he wrote down (%d)" % thrown)
	check(yong.ledger.entries == 0 and yong.ledger.risen == 0, "after that the ledger starts from nothing")
	yong.ledger._set_entries(3)
	yong.ledger.risen = 2
	await wait_state(yong, &"idle", 200)
	await physics_frames(2)
	check(yong.ledger.risen == 0 and yong.ledger.entries == 3, "if he is stopped halfway the slips go back into the book")
	yong.ledger.clear()
	yong._book_rest = 0.0
	check(yong.choose_move() != &"close_book", "an empty ledger is never closed on her")
	await end_level(level)


func _sheet_list() -> Array[Projectile]:
	var sheets: Array[Projectile] = []
	for child: Node in ProjectilePool.container().get_children():
		var shot := child as Projectile
		if shot != null and shot.active and shot.spec.source_id == &"yong_paper":
			sheets.append(shot)
	return sheets


func _sheets() -> int:
	return _sheet_list().size()


## 帳頁是一張一張的紙（NE-651）：各自彎、翻，打得掉，判定跟著紙的寬窄，撞牆會折到、掉到地上還會被走過的風掀起來。
func _test_pages() -> void:
	await open_level(YONG_TILE - 12.0)
	var yong := await _spawn_yong() as YongBoss
	yong.plates.stop()
	yong.set_physics_process(false)
	level.player.set_physics_process(false)
	yong.ledger._set_entries(10)
	yong.ledger.risen = 10
	await physics_frames(60)
	var sheets := PaperSheets.here()
	var up: Array[PaperSheets.Sheet] = yong.ledger._pages.duplicate()
	check(up.size() == 10 and sheets.count(PaperSheets.State.HOVER) == 10, "ten pages come out of the book and hang in the air (%d)" % up.size())
	var before := up.map(func(sheet: PaperSheets.Sheet) -> Vector3: return Vector3(sheet.turn.y, sheet.turn.z, sheet.bend))
	await physics_frames(8)
	var moved := {}
	for i in up.size():
		moved[(Vector3(up[i].turn.y, up[i].turn.z, up[i].bend) - (before[i] as Vector3)).snappedf(0.01)] = true
	check(moved.size() == 10 and not moved.has(Vector3.ZERO), "every one bends and turns in its own way (%d of 10)" % moved.size())
	var kinds := {}
	for sheet in up:
		kinds[sheet.kind] = true
	check(kinds.size() >= 4, "there are at least four kinds of paper (%d)" % kinds.size())
	var shot := hit(1)
	shot.is_projectile = true
	up[4].box.receive(shot)
	check(yong.ledger.entries == 9 and yong.ledger.risen == 9 and up[4].tear == 3, "a page shot out of the air is one he cannot give back")
	var from := yong.ledger.take_page()
	var page := ProjectilePool.spawn(yong.ledger.page, from, Vector2.LEFT, Combat.Team.ENEMY, 0.05)
	var sheet := page._sheet
	check(sheet == up[9] and sheet.at.is_equal_approx(from), "the page that flies is the one that was hanging there")
	var narrow := INF
	var wide := 0.0
	for i in 90:
		await physics_frames(1)
		narrow = minf(narrow, page._shape.radius)
		wide = maxf(wide, page._shape.radius)
	check(narrow < wide - 1.0 and wide <= yong.ledger.page.radius and narrow >= PaperSheets.THINNEST, "what can hurt her is as wide as the page looks (%.1f to %.1f)" % [narrow, wide])
	var falling := sheets.count(PaperSheets.State.FALL)
	sheet.box.receive(hit(1))
	check(not page.active and sheet.tear == 1 and sheets.count(PaperSheets.State.FALL) == falling + 1 + 1, "a blade cuts a flying page in two and neither half hurts")
	yong.ledger.clear()
	from = yong.ledger.page_at(0)
	page = ProjectilePool.spawn(yong.ledger.page, from, Vector2.LEFT, Combat.Team.ENEMY)
	sheet = page._sheet
	page._contact_normal = Vector2.RIGHT
	page.deactivate()
	check(sheet.state == PaperSheets.State.STUCK and absf(sheet.bend) > 2.5, "a page that meets a wall folds against it")
	for i in 600:
		await physics_frames(1)
		if sheet.state == PaperSheets.State.REST:
			break
	await physics_frames(60)
	check(sheet.state == PaperSheets.State.REST and absf(sheet.at.y - yong.global_position.y) < 4.0, "then slides off and lies on the floor")
	sheets.gust(sheet.at, 40.0, Vector2(60.0, -50.0))
	check(sheet.state == PaperSheets.State.FALL, "a gust lifts it again")
	await end_level(level)
	await open_level(YONG_TILE - 12.0)
	await preload("res://tests/helpers/yong_page_checks.gd").run(self, await _spawn_yong() as YongBoss)
	await end_level(level)


## 亮著的結帳台：自己走路會停在旁邊；踩上去就得當場翻帳，一頁磨一次帳本，翻完熄燈換一塊；帳本翻爛就換段。
func _test_plates() -> void:
	await open_level(YONG_TILE - 20.0)
	var yong := await _spawn_yong() as YongBoss
	level.player.set_physics_process(false)
	var plates := yong.plates
	await physics_frames(120)
	check(plates.lit < 0, "no plate lights before he has paid her back once")
	plates.running = true
	for i in 300:
		if plates.lit >= 0:
			break
		await physics_frames(1)
	check(plates.lit >= 0 and absf(plates.spot(plates.lit).x - yong.global_position.x) >= YongPlates.CLEAR, "one plate lights up, not the one under his feet")
	var normal := yong.data
	yong.data = normal.duplicate() as EnemyData
	yong.data.attack_cooldown = 1000.0  # 只看走位
	var at := plates.spot(plates.lit)
	yong.global_position.x = at.x + 90.0
	place_player((at.x - 90.0) / 16.0)
	yong.ledger._set_entries(5)
	yong._book_rest = 99.0
	await physics_frames(150)
	check(not yong.fsm.is_in(&"settle") and yong.global_position.x > at.x + YongPlates.HALF, "walking after her he stops short of the lit plate (%.0f px away)" % (yong.global_position.x - at.x))
	var lit := plates.lit
	yong.global_position.x = at.x
	await physics_frames(2)
	check(yong.fsm.is_in(&"settle") and yong.has_tag("settling"), "standing on the lit plate he has to settle the book then and there")
	var settling := 0
	while yong.fsm.is_in(&"settle") and settling < 300:
		settling += 1
		await physics_frames(1)
	check(settling >= 90, "five entries keep him busy long enough to use (%.1f s)" % (settling / 60.0))
	check(is_equal_approx(yong.part_ratio(&"ledger"), 1.0 - 50.0 / 140.0) and yong.ledger.entries == 0, "every page he turns wears the ledger (%.2f)" % yong.part_ratio(&"ledger"))
	check(plates.lit != lit, "a used plate goes dark")
	yong.global_position.x = at.x
	await physics_frames(5)
	check(not yong.fsm.is_in(&"settle"), "with nothing written down the plate does not hold him")
	yong.wear_part(&"ledger", 999, &"test")
	check(yong.phase == 0 and yong.ledger.torn and is_equal_approx(yong.part_ratio(&"ledger"), 0.5), "however hard it is hit the first time, only half of the ledger is torn away (%.2f)" % yong.part_ratio(&"ledger"))
	yong.ledger._set_entries(8)
	for i in 600:
		if plates.lit >= 0:
			break
		yong.global_position.x = YONG_TILE * 16.0 if plates._next == 0 else at.x
		await physics_frames(1)
	yong.global_position.x = plates.spot(plates.lit).x
	for i in 200:
		if yong.phase == 1:
			break
		await physics_frames(1)
	check(yong.phase == 1 and yong.is_part_broken(&"ledger") and not yong._owed, "the ledger falls apart while he settles it and the next part begins")
	check(yong.health.current == yong.health.max_health, "none of this looks at his health")
	var sheets_at_rest := yong.aftermath.done
	for i in 120:
		await physics_frames(1)
	check(not sheets_at_rest and yong.aftermath.done, "once the book is gone he smashes the floor and the room comes apart")
	yong.data = normal
	await end_level(level)


## 撕掉半本之後：紙一半飄到她身後，兩邊一起飛來；身後沒有位置就全留在他這邊。
func _test_torn_ledger() -> void:
	await open_level(YONG_TILE - 12.0)
	var yong := await _spawn_yong() as YongBoss
	yong.plates.stop()
	level.player.set_physics_process(false)
	var her := level.player.global_position
	yong.ledger._set_entries(6)
	yong.ledger.risen = 6
	yong.ledger.cross_over(1.0, her, 0.0, 9999.0)
	var behind := func() -> int: return range(6).filter(func(i: int) -> bool: return yong.ledger.page_at(i).x < her.x - 40.0).size()
	check(behind.call() == 0, "with the whole book every slip stays above him")
	yong.wear_part(&"ledger", 999, &"test")
	yong.ledger.cross_over(0.0, her, 0.0, 9999.0)
	yong.ledger.cross_over(1.0, her, 0.0, 9999.0)
	check(behind.call() == 3, "with half a book half of the slips drift over behind her (%d)" % behind.call())
	yong.ledger.cross_over(1.0, her, her.x - 20.0, 9999.0)
	check(behind.call() == 0, "with her back to the wall none of them can appear on top of her")
	await end_level(level)


## 繞到他背後打得到帳本；帳還沒清就打爛，下一段他會撲過來揪人。
func _test_ledger_side() -> void:
	await open_level(YONG_TILE - 6.0)
	var yong := await _spawn_yong() as YongBoss
	yong.set_physics_process(false)
	level.player.set_physics_process(false)
	yong.facing = -1
	yong._tick_tags()
	check(not yong.is_part_open(&"ledger"), "from the front the ledger is behind his arm")
	place_player(YONG_TILE + 6.0)
	yong._tick_tags()
	check(yong.is_part_open(&"ledger"), "from behind it can be hit")
	yong.ledger._set_entries(3)
	_part(yong, &"ledger").receive(hit(200, true))
	check(yong.phase == 0 and yong.ledger.torn, "from behind too the first blow only takes half")
	yong._tick_tags()
	_part(yong, &"ledger").receive(hit(200, true))
	check(yong.phase == 1 and yong._owed and yong.available_moves().has(&"snatch"), "breaking it with entries still open leaves a debt he comes to collect")
	yong.set_physics_process(true)
	await end_level(level)


## 她站在平台上：揮棍和衝都不出，走到正下方往上捅；站著不動會被頂到，讓開就沒事。
func _test_poke() -> void:
	var yong := await _open_office(false)
	if yong == null:
		return
	var player := level.player
	yong.plates.stop()
	var on_deck := Vector2(48.0 * 16.0, yong.global_position.y - 80.0)
	player.global_position = on_deck
	yong.global_position.x = on_deck.x - 60.0
	await physics_frames(3)
	check(not yong._move_usable(&"slam") and not yong._move_usable(&"charge"), "he does not swing or charge at someone on the deck above")
	var before := player.health.current
	await wait_state(yong, &"act", 300)
	check(yong.current_move() == &"poke" and absf(yong.global_position.x - on_deck.x) <= 16.0, "he walks right under her and jabs the baton up through the deck (%s)" % yong.current_move())
	await wait_state(yong, &"recover", 60)
	check(player.health.current == before - 1, "standing still above him hurts")
	await wait_state(yong, &"windup", 300)
	player.global_position.x += 40.0
	before = player.health.current
	await wait_state(yong, &"recover", 120)
	check(player.health.current == before, "one step aside and it misses")
	await end_level(level)


## 正式的帳房：從第二段開始（家具只有這裡有）。
func _open_office(from_table := true) -> YongBoss:
	_reset_flags()
	level = await start_level(load(OFFICE_PATH) as LevelData)
	level.player.health.setup(999, 0.0)
	var yong: YongBoss = null
	for node in level.get_tree().get_nodes_in_group(&"enemies"):
		if node is YongBoss:
			yong = node
	await physics_frames(5)
	if yong == null:
		check(false, "yong is placed in the ledger office")
		return null
	level.player.set_physics_process(false)
	yong._wake()
	await wait_state(yong, &"idle", 120)
	if from_table:
		yong.break_part(&"ledger")
		await wait_state(yong, &"idle", 200)
	return yong


## 完美格擋把棍子頂飛；空手就去搬最近的家具；舉著時近身兩下，家具壓在他身上，這一段就結束。子彈推不倒他。
func _test_baton_and_furniture() -> void:
	var yong := await _open_office()
	if yong == null:
		return
	check(yong.phase == 1 and yong.furniture.size() == 2 and yong.is_armed(), "the second part has the desk and the cage to use (%d)" % yong.furniture.size())
	check(not yong.available_moves().has(&"heave"), "with the baton in hand he leaves the furniture alone")
	for piece: YongFurniture in yong.furniture:
		var impact := piece.prop.get_node(^"PropImpact") as PropImpact
		for i in 4:
			impact.struck(piece.rect().get_center(), Vector2.RIGHT)
		check(impact._marks.is_empty() and impact._litter.is_empty() and impact._pile == null, "stray shots leave nothing on %s that would fly along when he lifts it" % piece.prop.data.id)
	var player := level.player
	player.global_position = yong.global_position + Vector2(-40, 0)
	await physics_frames(2)
	_force_move(yong, &"slam")
	await wait_state(yong, &"act", 120)
	yong._striking = true
	yong.stun(0.3)  # 完美格擋讓攻擊者暈眩（他正在揮）
	yong._striking = false
	check(not yong.is_armed() and yong._loose_baton != null, "a perfect parry knocks the baton out of his hand")
	check(not yong.available_moves().has(&"slam"), "he does not swing a baton he no longer has")
	var piece := yong.next_piece()
	check(piece != null, "he looks for something heavy")
	if piece == null:
		await end_level(level)
		return
	player.global_position = Vector2(30 * 16.0, yong.global_position.y)
	for i in 900:
		if yong.fsm.is_in(&"windup") and yong.current_move() == &"heave":
			break
		await physics_frames(1)
	check(yong.fsm.is_in(&"windup") and yong.current_move() == &"heave", "he walks over and lifts it (%s)" % yong.current_move())
	await physics_frames(50)
	check(piece.held and piece._bottom().y < yong.global_position.y - yong.data.body_size.y + 4.0, "he holds it over his head")
	var shot := hit(1)
	shot.is_projectile = true
	for i in 4:
		yong.hurtbox.receive(shot)
	check(yong._lift_hits == 0, "bullets do not tip it over")
	await wait_state(yong, &"act", 200)
	await physics_frames(60)
	check(piece.is_resting() and absf(piece.foot.x - player.global_position.x) < 12.0, "it lands where she was standing and stays there (%.0f)" % (piece.foot.x - player.global_position.x))
	player.global_position.x = piece.foot.x + 120.0
	for i in 900:
		if yong.fsm.is_in(&"windup") and yong.current_move() == &"heave":
			break
		await physics_frames(1)
	player.global_position.x = yong.global_position.x - 30.0
	await physics_frames(20)
	for i in 2:
		yong.hurtbox.receive(hit(1))
	check(yong.fsm.is_in(&"pinned"), "two close hits while he holds it bring it down on himself")
	await wait_state(yong, &"idle", 300)
	check(piece.wrecked and yong.stage == "fight" and yong.phase == 1 and yong.next_piece() != null and yong.next_piece() != piece, "that one is wrecked for good and he goes for the other")
	var stroll := 0
	var longest := 0
	for i in 900:
		player.global_position.x = yong.global_position.x + signf(yong.next_piece().foot.x - yong.global_position.x) * 90.0
		stroll = stroll + 1 if yong.fsm.is_in(&"idle") else 0
		longest = maxi(longest, stroll)
		if yong.fsm.is_in(&"windup") and yong.current_move() == &"heave":
			break
		await physics_frames(1)
	check(longest > 0 and longest < 100, "with her in his way he does not just stroll past to the next one (%.1f s)" % (longest / 60.0))
	for i in 1200:
		if yong.fsm.is_in(&"windup") and yong.current_move() == &"heave":
			break
		await physics_frames(1)
	player.global_position.x = yong.global_position.x - 30.0
	await physics_frames(20)
	for i in 2:
		yong.hurtbox.receive(hit(1))
	check(not yong.fsm.is_in(&"pinned"), "he holds on harder the second time")
	yong.hurtbox.receive(hit(1))
	check(yong.fsm.is_in(&"pinned"), "one more and that one comes down too")
	for i in 400:
		if yong.stage != "fight":
			break
		await physics_frames(1)
	check(yong.stage == "parley" and yong.health.current == yong.health.max_health, "that ends the second part, whatever his health is (%s)" % yong.stage)
	await end_level(level)


## 引他一棍砸進桌子：拔不出來，也算脫手。
func _test_wedge() -> void:
	var yong := await _open_office()
	if yong == null:
		return
	var desk := yong.furniture[0]
	yong.global_position.x = desk.rect().end.x + 40.0
	level.player.global_position = Vector2(desk.rect().position.x - 60.0, yong.global_position.y)
	yong.facing = -1
	await physics_frames(2)
	_force_move(yong, &"slam")
	await wait_state(yong, &"yanked", 200)
	await physics_frames(2)
	check(yong.is_armed() and yong.is_part_open(&"hand"), "the first time it gets stuck he keeps hold of it, and his hand is there to be hit")
	await wait_state(yong, &"idle", 300)
	check(yong.is_armed(), "he pulls it free")
	yong.global_position.x = desk.rect().end.x + 40.0
	yong.facing = -1
	_force_move(yong, &"slam")
	await wait_state(yong, &"yanked", 200)
	await physics_frames(2)
	check(not yong.is_armed() and yong._loose_baton != null and yong._loose_baton.get_parent() == desk.prop, "a swing that misses into the desk leaves the baton stuck in it")
	check(yong.fsm.is_in(&"yanked"), "he stands there pulling at it")
	yong.furniture.clear()
	for i in 400:
		if yong.stage != "fight":
			break
		await physics_frames(1)
	check(yong.stage == "parley", "with nothing in the room to lift, losing the baton is enough to go on (%s)" % yong.stage)
	await end_level(level)


## 換階段的兩小段（NE-650）：撿起一張收好再去提家具；桌子壓垮之後終端自己亮，他走到前面擋著。
func _test_beats() -> void:
	var yong := await _open_office(false)
	if yong == null:
		return
	GameState.set_flag(&"saw_beat_yong_default_1", false, false)
	GameState.set_flag(&"saw_beat_yong_default_2", false, false)
	EnemyEntrance.enabled = true
	yong.plates.stop()
	level.player.global_position = Vector2(20 * 16.0, yong.global_position.y)
	Story.auto_skip = false  # 這兩段要說話（ST-98）
	yong.break_part(&"ledger")
	check(yong.beat() == null, "he smashes the floor first")
	await _until(func() -> bool: return yong.beat() != null, 120)
	check(yong.aftermath.done and yong.beat() != null, "then he acts, with the pages lying about")
	await _until(func() -> bool: return yong._page != null, 90)
	check(yong._page != null and yong._leaning, "he leans on the baton and picks one page up")
	await physics_frames(120)
	check(yong._page != null and Story.bubbles_showing(), "he holds on to it while they talk (ST-98)")
	await _until(func() -> bool: return yong.beat() == null, 1300)
	check(not Story.bubbles_showing(), "nobody is still talking when the fight goes on")
	Story.auto_skip = true
	check(yong._page == null and not yong._leaning and yong.is_armed(), "it is put away and the baton is back in his hand")
	await _until(func() -> bool: return yong.fsm.is_in(&"windup"), 600)
	check(yong.current_move() == &"heave" and yong._load != null, "the first thing he does is lift the nearest furniture (%s)" % yong.current_move())
	level.player.global_position.x = yong.global_position.x - 30.0
	await physics_frames(20)
	for i in 2:
		yong.hurtbox.receive(hit(1))
	check(yong.fsm.is_in(&"pinned") and not yong.is_armed() and not yong.is_opening(), "two close hits bring it down on him and the baton goes too")
	await wait_state(yong, &"idle", 300)
	check(yong.phase == 1 and yong.next_piece() != null, "one is left to throw")
	check(not yong.cord.awake and absf(yong.cord.terminal_at().x - yong._terminal_x()) < 30.0 and absf(yong.cord.terminal_at().y - yong.global_position.y) < 40.0, "the terminal stands on his floor and still asleep")
	level.player.global_position.x = 20 * 16.0
	Story.auto_skip = false
	yong.finish_phase(&"table_down")
	check(yong.beat() != null and yong.stage == "fight", "the second change is acted out before the choice")
	check(not level.player.gun_lowered, "her gun is up until she hears the child")
	await _until(func() -> bool: return level.player.gun_lowered, 900)
	check(level.player.gun_lowered and Story.bubbles_showing(), "she lowers it while he talks to Wei (ST-98)")
	await _until(func() -> bool: return yong._touch >= 1.0, 900)
	await _check_hand_on_screen(yong)
	Story.auto_skip = true
	await _until(func() -> bool: return yong.cord._grip >= 1.0, 600)
	check(yong.facing == signi(roundi(level.player.global_position.x - yong.global_position.x)) and not Story.bubbles_showing(), "only when he is done talking he turns round and takes the cord")
	check(yong.cord._points[YongCord.GRIP_POINTS].distance_to(yong.anchor_node(&"hand_back").global_position) < 7.0, "the cord runs through his hand")
	await _until(func() -> bool: return yong.beat() == null, 1300)
	check(not level.player.gun_lowered, "it comes up again when he is done")
	check(yong.cord.awake and absf(yong.global_position.x - yong._terminal_x()) < 12.0, "the terminal woke by itself and he stands in front of it (%.0f)" % (yong.global_position.x - yong._terminal_x()))
	check(yong.stage == "parley", "then the choice comes (%s)" % yong.stage)
	await _until(func() -> bool: return yong.stage == "cut_box", 400)
	await _test_unplugged(yong)
	EnemyEntrance.enabled = false
	await end_level(level)
	_reset_flags()


## 拔掉線以後：線掉在地上、終端慢下來，他走過去，手真的碰到螢幕，灰才會少。拔掉電池以後裝甲帶著他跪下（NE-651）。
func _test_unplugged(yong: YongBoss) -> void:
	var player := level.player
	player.global_position = yong.isolation_box().global_position
	check(yong.cord.attached and yong.battery_lit(), "the cord is in his back and the battery is lit when the third part starts")
	var dust := _dust_on(yong.cord)
	yong.isolation_box().completed.emit()
	await _until(func() -> bool: return yong.beat() != null, 60)
	check(yong.beat() != null and yong.stage == "subdue", "pulling the cord is acted out")
	await _until(func() -> bool: return not yong.cord.attached and yong.cord._fallen >= 1.0, 60)
	check(yong.cord._points[0].y > yong.global_position.y - 4.0, "the cord falls out of his back onto the floor")
	await _until(func() -> bool: return yong.rig.expression() == &"silent", 200)
	check(yong.rig.expression() == &"silent", "he opens his mouth")
	check(float(Music.filter_state()["hit_duck_db"]) <= YongBoss.HUSH_DB, "the fight music steps back while nobody answers her")
	var let_go := [0]
	await _until(func() -> bool:
		var t := yong.beat().elapsed() - yong._wipe_from if yong.beat() != null else -1.0
		if yong._wipe_from >= 0.0 and t > YongBoss.WIPE_REACH + 0.05 and t < YongBoss.WIPE_TIME - YongBoss.WIPE_LET_GO - 0.05 \
				and yong.anchor_node(&"hand_front").global_position.distance_to(yong.cord.terminal_at()) > 13.0:
			let_go[0] += 1
		return yong.beat() == null, 300)
	check(let_go[0] == 0, "his hand stays on the screen for the whole wipe (%d frames off)" % let_go[0])
	check(yong.rig.expression() == &"" and yong.cord._calm > 0.99, "he says nothing and the terminal has calmed down")
	check(_dust_on(yong.cord) < dust * 0.6, "his hand touched the screen and wiped it (%.0f of %.0f left)" % [_dust_on(yong.cord), dust])
	yong.power_cell().completed.emit()
	await physics_frames(100)
	check(yong.is_subdued() and yong.battery_out and not yong.battery_lit(), "without the battery the armour is dead")
	check(yong.anchor_node(&"head").global_position.y > yong.global_position.y - 48.0, "and it takes him down on one knee")


## 對女兒說最後一句時，他面向螢幕，手一直貼在螢幕上。
func _check_hand_on_screen(yong: YongBoss) -> void:
	var farthest := 0.0
	var turned := false
	while yong._touching:
		farthest = maxf(farthest, yong.anchor_node(&"hand_front").global_position.distance_to(yong.cord.screen_point(YongBoss.TOUCH_TOP.lerp(YongBoss.TOUCH_LOW, 0.5))))
		turned = turned or yong.facing != signi(roundi(yong.cord.terminal_at().x - yong.global_position.x))
		await physics_frames(1)
	check(farthest < 12.0 and not turned, "he faces his daughter and his hand stays on the screen till he is done talking (%.1f px)" % farthest)


func _dust_on(cord: YongCord) -> float:
	var sum := 0.0
	for y in YongCord.DUST_SIZE.y:
		for x in YongCord.DUST_SIZE.x:
			sum += cord._dust.get_pixel(x, y).a
	return sum


func _until(done: Callable, frames: int) -> void:
	for i in frames:
		if done.call():
			return
		await physics_frames(1)


## 那張「清」：沒帶就沒有提示；給他看一次，不動手，這一段的帳就算了；看的時候打他，他翻臉。
func _test_slip() -> void:
	for attack: bool in [false, true]:
		var yong := await _open_office(false)
		if yong == null:
			return
		yong.plates.stop()
		check(not yong.can_show_slip(), "without the slip there is nothing to show him")
		GameState.set_flag(SLIP, "keep", false)
		await wait_state(yong, &"idle", 200)
		check(yong.can_show_slip(), "with the slip on her she can show it")
		yong._on_slip_shown()
		check(yong.fsm.is_in(&"reading"), "he stops and reads it")
		await physics_frames(60)
		if attack:
			await _strike(yong)
			check(yong.phase == 1 and yong._owed, "hitting him while he reads starts the second part angry")
		else:
			await physics_frames(330)
			check(yong.phase == 1 and not yong._owed and yong.is_part_broken(&"ledger"), "left alone he drops the account himself")
		await wait_state(yong, &"idle", 300)
		check(not yong.can_show_slip(), "he only looks once")
		await end_level(level)
	# 借給鷺的那張由她拿出來：凜自己不能決定什麼時候。
	var lent := await _open_office(false)
	if lent != null:
		lent.plates.stop()
		GameState.set_flag(&"ch2_slip_lent", true, false)
		await wait_state(lent, &"idle", 200)
		check(not lent.can_show_slip() and not lent.fsm.is_in(&"reading"), "a lent slip is not hers to show")
		lent._lent_time = 100.0
		await _until(func() -> bool: return lent.fsm.is_in(&"reading"), 200)
		check(lent.fsm.is_in(&"reading"), "Egret shows it to him once the fight has gone on for a while")
		await end_level(level)
		GameState.set_flag(&"ch2_slip_lent", false, false)
	_reset_flags()


## 揪人擋不住，拖過來再補一拳；讓開就撲空。
func _test_grab() -> void:
	await open_level(YONG_TILE - 3.0)
	var yong := await _spawn_yong() as YongBoss
	yong.break_part(&"ledger")
	await wait_state(yong, &"idle", 200)
	yong._lose_baton()
	level.player.global_position = yong.global_position + Vector2(-50, 0)
	await physics_frames(2)
	var before := level.player.health.current
	_force_move(yong, &"grab")
	await wait_state(yong, &"act", 120)
	for i in 60:
		if yong.current_move() == &"jab":
			break
		await physics_frames(1)
	check(yong.current_move() == &"jab" and level.player.health.current < before, "the grab pulls her in for a punch")
	await wait_state(yong, &"recover", 200)
	await wait_state(yong, &"idle", 300)
	level.player.global_position = yong.global_position + Vector2(-220, 0)
	_force_move(yong, &"grab")
	await wait_state(yong, &"recover", 200)
	check(yong.current_move() == &"grab", "out of reach he grabs at nothing")
	await end_level(level)


func _test_cut_route() -> void:
	var yong := await _open_office()
	if yong == null:
		return
	check(level.hud.boss_bar.phase_marks.size() == 2, "the bar is split into the three parts of the fight")
	var player := level.player
	for i in 60:
		await _strike(yong, hit(4))
	check(yong.stage == "fight" and yong.phase == 1, "sixty hits on his armour do not move the fight on")
	yong.finish_phase(&"table_down")
	for i in 400:
		if yong.stage == "cut_box":
			break
		await physics_frames(1)
	check(GameState.get_flag(&"yong_link_choice") == "cut" and yong.stage == "cut_box", "the default (skipped) choice goes down the cut route")
	var box := yong.isolation_box()
	check(box != null and box.enabled, "the main isolation box can be operated after choosing cut")
	player.global_position = box.global_position
	yong.set_physics_process(false)  # 只驗箱子的規則：按住期間不讓他出招（實戰裡他會用有預兆的重擊打斷你）
	PadInput.press(&"interact")
	await physics_frames(50)
	_enemy_hit(player, 1)
	await physics_frames(2)
	check(box.progress() < 0.1 and GameState.get_flag(&"yong_link_isolated") != true, "getting hit interrupts the box and nothing is written")
	await physics_frames(int(1.6 * 60))
	PadInput.release(&"interact")
	await physics_frames(2)
	check(GameState.get_flag(&"yong_link_isolated") == true and GameState.get_flag(&"yong_link_revoked") == true, "holding the box for 1.5 s permanently revokes the link")
	yong.set_physics_process(true)
	check(yong.stage == "subdue", "without power he can be stopped for good")
	check(GameState.get_flag(&"yong_revival_done") != true, "the cut route never revives yong")
	await _pull_cell(yong, player)
	await _test_retired_hold_hint(level)
	await end_level(level)


func _enemy_hit(player: Player, amount: int) -> void:
	var info := DamageInfo.create(amount, Combat.Team.ENEMY, &"yong_baton")
	info.ignore_invulnerability = true
	info.bypass_guard = true
	player.hurtbox.receive(info)


func _test_retired_hold_hint(level: Level) -> void:
	var point := BossHoldPoint.new()
	point.enabled = true
	level.add_child(point)
	point._progress = 0.2
	var notices: Array[String] = []
	var record := func(text: String) -> void:
		if text in ["操作被打斷了", "途中で止まった。", "It got interrupted."]:
			notices.append(text)
	EventBus.toast_requested.connect(record)
	point._on_player_damaged(null)
	level.remove_child(point)
	await frames(2)
	EventBus.toast_requested.disconnect(record)
	check(notices.is_empty(), "an interrupted hold cannot display its deferred hint after leaving the scene")
	point.free()


func _pull_cell(yong: YongBoss, player: Player) -> void:
	await wait_state(yong, &"idle", 300)
	for i in yong.health.max_health:  # 跪下時體力會補滿，所以打到跪下為止，不是打到剩一點
		if yong.fsm.is_in(&"yanked"):
			break
		yong.health.take_damage(hit(4))
		await physics_frames(1)
	check(yong.fsm.is_in(&"yanked") and not yong.is_dying() and yong.health.current > 1, "wearing him down makes him kneel, it does not kill him (%s, %d)" % [yong.fsm.current, yong.health.current])
	var cell := yong.power_cell()
	var pulled := false
	for attempt in 6:
		await wait_state(yong, &"idle", 300)
		player.global_position = yong.global_position + Vector2(-90.0, 0)
		_force_move(yong, &"jab")
		await wait_state(yong, &"recover", 120)
		if not yong.can_pull_cell():
			continue
		player.global_position = Vector2(cell.global_position.x, yong.global_position.y)
		PadInput.press(&"interact")
		await physics_frames(50)
		PadInput.release(&"interact")
		if yong.is_subdued():
			pulled = true
			break
	check(pulled, "after a whiffed punch the power cell can be pulled to finish the subdue")
	check(not yong.is_dying() and yong.is_subdued(), "yong is subdued alive, not killed")


func _test_keep_route() -> void:
	await open_level(YONG_TILE - 20.0)
	_reset_flags()
	GameState.set_flag(&"yong_link_choice", "keep", false)
	var yong := await _spawn_yong() as YongBoss
	var player := level.player
	player.set_physics_process(false)
	for i in 20:
		await _strike(yong, hit(4))
	check(yong.stage == "keep_first", "his armour still has power, so shots at his body do nothing")
	yong.facing = -1
	place_player(yong.global_position.x / 16.0 + 5.0)
	yong._tick_tags()
	check(yong.is_part_open(&"cell"), "the cell on his back can be hit from behind")
	_part(yong, &"cell").receive(hit(200, true))
	check(yong.fsm.is_in(&"downed"), "breaking it brings him down")
	for i in 400:
		if yong.stage == "revived":
			break
		await physics_frames(1)
	check(GameState.get_flag(&"yong_revival_done") == true and yong.stage == "revived", "the keep route: yong truly falls once and revives")
	check(yong.phase_set == "revived" and float(yong.current_phase()["speed"]) < 1.0 and int(yong.current_phase()["damage_bonus"]) >= 1,
			"after that he is slower and each hit is heavier")
	await wait_state(yong, &"idle", 300)
	yong.facing = -1 if player.global_position.x > yong.global_position.x else 1
	yong._tick_tags()
	check(yong.is_part_open(&"cover"), "this time the cover over the cell is in the way")
	_part(yong, &"cover").receive(hit(200, true))
	for i in 400:
		if yong.stage == "subdue":
			break
		await physics_frames(1)
	check(GameState.get_flag(&"yong_link_isolated") == true and yong.phase_set == "subdue_revived", "with the cover off the reading stops and he can be stopped")
	check(GameState.get_flag(&"yong_link_revoked") != true, "the keep route keeps the link eligibility")
	await _pull_cell(yong, player)
	await end_level(level)


## 死亡重試：依旗標直接從正確的階段開始。
func _test_retry_stages() -> void:
	var cases := [
		[{}, "fight"],
		[{&"yong_link_choice": "cut"}, "cut_box"],
		[{&"yong_link_choice": "cut", &"yong_link_isolated": true}, "subdue"],
		[{&"yong_link_choice": "keep"}, "keep_first"],
		[{&"yong_link_choice": "keep", &"yong_revival_done": true}, "revived"],
		[{&"yong_link_choice": "keep", &"yong_revival_done": true, &"yong_link_isolated": true}, "subdue"],
	]
	for entry: Array in cases:
		await open_level(YONG_TILE - 20.0)
		_reset_flags()
		for flag: StringName in entry[0]:
			GameState.set_flag(flag, entry[0][flag], false)
		var yong := await _spawn_yong(false) as YongBoss
		var fresh: bool = entry[1] == "fight"
		check(yong.stage == entry[1] and yong.health.current == yong.health.max_health, "retry with %s starts at %s, unhurt (got %s, %d)" % [entry[0], entry[1], yong.stage, yong.health.current])
		check(yong.is_armed() == fresh and yong.is_part_broken(&"ledger") != fresh, "the baton and the ledger are %s when he starts at %s" % ["back" if fresh else "already gone", entry[1]])
		await end_level(level)
	await open_level(YONG_TILE - 20.0)
	_reset_flags()
	GameState.set_flag(&"ch2_yong_subdued", true, false)
	var gone := spawn(YONG_PATH, YONG_TILE)
	await physics_frames(3)
	check(not is_instance_valid(gone) or gone.is_queued_for_deletion(), "after the subdue yong does not appear again")
	await end_level(level)
	_reset_flags()


func _test_escort_dash() -> void:
	await open_level(20.0)
	var escort := spawn(ESCORT_PATH, 27.0)
	check(escort.rig != null and escort.rig.skin_id == "ch2_escort", "the escort loads its own market rig")
	var baton := escort.get("_baton_texture") as Texture2D
	check(baton != null and baton.get_size() == Vector2(72, 16), "the escort equips the short baton at the authored grip scale")
	await wait_state(escort, &"windup", 240)
	check(escort.fsm.is_in(&"windup"), "the escort winds up when the player is in range")
	var start := escort.global_position.x
	await wait_state(escort, &"strike", 120)
	await wait_state(escort, &"recover", 120)
	check(absf(escort.global_position.x - start) >= 40.0, "the escort dashes forward with the baton (%.0f px)" % absf(escort.global_position.x - start))
	await end_level(level)


func _test_thrower_fan_and_bypass() -> void:
	await open_level(14.0)
	var thrower := spawn(THROWER_PATH, 26.0)
	check(thrower.rig != null and thrower.rig.skin_id == "ch2_bill_thrower", "the bill thrower loads its own market rig")
	var paper := thrower.get("_paper_texture") as Texture2D
	check(paper != null and paper.get_size() == Vector2(24, 20), "the bill thrower equips the paper bundle at the authored scale")
	await wait_state(thrower, &"windup", 300)
	check(thrower.fsm.is_in(&"windup"), "the bill thrower winds up a fan when the player is in range")
	var hand := thrower.anchor_node(&"hand_front")
	var release_point := Vector2.ZERO
	var locked_target := Vector2.ZERO
	var locked_origin_matches := true
	var locked_frames := 0
	for tick in 120:
		if not thrower.fsm.is_in(&"windup"):
			break
		if hand != null:
			release_point = thrower.to_global(thrower._hand_point()) + thrower._hand_dir() * 3.0
			if thrower._telegraph_left <= 0.25:
				if locked_frames == 0:
					locked_target = thrower._target_point()
					level.player.set_physics_process(false)
					place_player(12.0, FLOOR_Y - 18.0)
				locked_frames += 1
				locked_origin_matches = locked_origin_matches and thrower._muzzle().distance_to(release_point) < 0.2
		await physics_frames(1)
	check(locked_frames > 0 and locked_origin_matches, "the locked fan starts at the held paper bundle")
	check(thrower.fsm.is_in(&"recover"), "the bill thrower finishes the windup and recovers")
	var sheets := 0
	var sheets_start_at_hand := true
	var velocity_sum := Vector2.ZERO
	for child: Node in ProjectilePool.container().get_children():
		var shot := child as Projectile
		if shot != null and shot.active and shot.spec.source_id == &"bill_paper":
			sheets += 1
			var origin := shot.global_position - shot.velocity * (shot.spec.lifetime - shot._life)
			sheets_start_at_hand = sheets_start_at_hand and origin.distance_to(release_point) < 0.2
			velocity_sum += shot.velocity
	check(sheets == 5, "the bill thrower throws a fan of five slow sheets (%d)" % sheets)
	check(sheets == 5 and sheets_start_at_hand, "all five paper sheets leave the hand that held the bundle")
	var fan_direction := velocity_sum.normalized()
	check(locked_frames > 0 and sheets == 5 and absf((locked_target - release_point).cross(fan_direction)) < 0.3
			and absf((thrower._target_point() - release_point).cross(fan_direction)) > 2.0,
			"moving after lock leaves the paper fan aimed at the original target point")
	await end_level(level)
	await open_level(54.0)
	var low := spawn(THROWER_PATH, 46.0)
	place_player(54.0, 16 * 16.0)  # 測試場地的單向平台，比地面高四格（約 64 像素）
	await physics_frames(2)
	level.player.global_position = Vector2(54.0 * 16.0, 12 * 16.0)  # 高處平台：高八格
	level.player.set_physics_process(false)
	await physics_frames(90)
	check(low.fsm.is_in(&"patrol"), "a bill thrower on the ground does not see a player on the high walkway (bypass works)")
	place_player(40.0)
	var winds_up := await wait_state(low, &"windup", 300)
	low.stun(0.4)
	check(winds_up and low.fsm.is_in(&"recover") and low._rig_aim().x < 0.0,
			"a stunned thrower recovers facing the interrupted throw")
	await end_level(level)


## 小薇的玻璃隔間：從戰區朝她射的子彈會先撞到玻璃。
func _test_office_glass() -> void:
	_reset_flags()
	var office := await start_level(load(OFFICE_PATH) as LevelData)
	await physics_frames(5)
	var xiaowei: NpcActor = null
	for node in office.find_children("*", "NpcActor", true, false):
		var actor := node as NpcActor
		if actor.data != null and actor.data.resource_path.get_file().get_basename() == "ch2_xiaowei":
			xiaowei = actor
	check(xiaowei != null, "xiaowei is placed in the ledger office")
	if xiaowei != null:
		check(xiaowei.data.current_pose(GameState.has_flag) == &"sit", "xiaowei sits in her safety alcove")
		# 從戰區各處（地面、兩層平台、高處）朝她的頭與身體開槍：都在碰到她之前被玻璃或高臺擋下。
		var space := office.get_world_2d().direct_space_state
		var blocked := 0
		var total := 0
		for origin: Vector2 in [Vector2(30, 18), Vector2(48, 18), Vector2(24, 14), Vector2(46, 14), Vector2(54, 8), Vector2(40, 7)]:
			for height: float in [8.0, 20.0, 30.0]:
				var target := xiaowei.global_position + Vector2(0, -height)
				var query := PhysicsRayQueryParameters2D.create(origin * 16.0, target, Layers.WORLD)
				var hit := space.intersect_ray(query)
				total += 1
				if not hit.is_empty() and (hit["position"] as Vector2).x < target.x - 6.0:
					blocked += 1
		check(blocked == total, "shots from the arena toward xiaowei are stopped by the glass or her platform (%d/%d)" % [blocked, total])
		check(xiaowei.find_children("*", "Hurtbox", true, false).is_empty(), "xiaowei is not an attack target (no hurtbox)")
	var yong_found := false
	for node in office.get_tree().get_nodes_in_group(&"enemies"):
		if node is PatternBoss and (node as PatternBoss).data.id == &"yong":
			yong_found = true
	check(yong_found, "yong is placed in the ledger office")
	var umbrella: PropReaction
	for node in office.find_children("*", "PropReaction", true, false):
		var reaction := node as PropReaction
		if reaction.reaction_id == &"xiaowei_umbrella":
			umbrella = reaction
	check(umbrella != null and not umbrella.is_swapped(), "the folded umbrella waits by the chair before the fight ends")
	if umbrella != null:
		GameState.set_flag(&"ch2_yong_subdued", true, false)
		check(umbrella.is_swapped() and xiaowei != null and not xiaowei.is_present(), "the chair stays behind when xiaowei leaves with her umbrella")
		_reset_flags()
	await end_level(office)


## 遭遇配置：每場最多三名普通敵人；安全區沒有敵人；只用本章的新身份。
func _test_encounters() -> void:
	var design: Variant = JSON.parse_string(FileAccess.get_file_as_string(DESIGN_PATH))
	check(design is Dictionary, "chapter 2 design data loads")
	if not design is Dictionary:
		return
	var areas: Dictionary = design["areas"]
	var fights := 0
	for id: String in areas:
		for encounter: Dictionary in areas[id]["encounters"]:
			var regular := (encounter["members"] as Array).filter(func(m: Variant) -> bool: return str(m) != "阿勇")
			check(regular.size() <= 3, "%s / %s has at most three regular enemies (%d)" % [id, encounter["name"], regular.size()])
			for member: Variant in encounter["members"]:
				check(str(member) in ["押運手", "票據投手", "阿勇", "收帳人·聯絡員"], "%s uses only chapter-2 identities (%s)" % [id, member])   # 聯絡員：NE-452 從保留轉正
			if not regular.is_empty():
				fights += 1
	check(fights == 4, "the market gate and the loading lanes have four short fights (%d)" % fights)
	# 劇本的安全區：當舖、屋頂、阿梨住處、復原館外（客人簿入口）；街道、市集與前室也沒有戰鬥。
	for safe in ["pawnshop", "rooftop", "ali_home", "lounge_front", "harbor_street", "market", "ledger_front"]:
		check(areas.has(safe) and (areas[safe]["encounters"] as Array).is_empty(), "area without fights %s has no enemies" % safe)
