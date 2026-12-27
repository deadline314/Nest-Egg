class_name ShopCounterSuite
extends TestSuite
## 當舖的櫃台（NE-614）：買、當、贖都在桌面上；桌上的東西永遠和背包、當票一致，來回做不會賺錢。

const SHOP := "res://data/levels/ch1_pawnshop.tres"
const MED := &"med_injector"
const CELL := &"shield_cell"


func run() -> void:
	Settings.set_reduce_ui_motion(true)
	await _test_opening()
	await _test_trading()
	await _test_limits()
	await _test_every_consumable_has_a_place()
	await _test_mat()
	Settings.set_reduce_ui_motion(false)
	Progression.reset_run()


func _shop(credits := 0) -> Level:
	GameState.start_new_run(GameState.difficulties[1])
	Progression.reset_run()
	var data := (load(SHOP) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	var level := await spawn_level(data)
	_empty(level.player.consumables)
	Progression.add_credits(credits)
	return level


func _station(level: Level) -> ShopStation:
	return level._entities.get_children().filter(func(node: Node) -> bool: return node is ShopStation)[0]


func _open(level: Level) -> ShopCounter:
	var station := _station(level)
	station._open()
	await _until(func() -> bool: return not station._counter._going)
	return station._counter


func _until(done: Callable) -> void:
	for i in 400:
		if done.call():
			return
		await frames(1)
	check(false, "櫃台的動作做得完")


func _trade(counter: ShopCounter, key: String) -> void:
	counter._pick(key)
	counter.trade()
	await _until(func() -> bool: return not counter.busy)


func _empty(bag: ConsumableBag) -> void:
	for item in ConsumableBag.catalog():
		while bag.count(item.id) > 0:
			bag.take(item.id)


## 桌上每一堆的件數都等於背包裡的和當票上的。
func _matches(counter: ShopCounter) -> bool:
	var bag := counter._player.consumables
	for item in ConsumableBag.catalog():
		if counter._piles.get("pawn:%s" % item.id, []).size() != bag.count(item.id):
			return false
		if counter._piles.get("redeem:%s" % item.id, []).size() != Progression.pawned_count(item.id):
			return false
	for key: String in counter._tags:
		var item := ShopCounter.item_of(key)
		var price := Progression.redeem_cost(item) if key.begins_with("redeem") else item.price
		if counter._tags[key]._price != "¥%d" % price:
			return false
	return true


func _shut(counter: ShopCounter) -> void:
	counter.shut()
	for i in 400:
		if not is_instance_valid(counter):
			return
		await frames(1)
	check(false, "櫃台關得起來")


func _test_opening() -> void:
	var level := await _shop(420)
	GameState.set_flag(RecorderLoop.RETURNED, true)
	var station := _station(level)
	var counter := await _open(level)
	check(not is_instance_valid(station._screen) and counter.cell == ShopCounter.Cell.LOOK, "當舖打開的是櫃台桌面，不是清單")
	check(not station.interaction_available(), "開著的時候櫃台不再跳提示")
	check(counter._legend.text.contains("帳本") and counter._legend.text.contains("改裝"), "中間的按鍵列寫出左右各是什麼（%s）" % counter._legend.text)
	check(counter._hand.goal.distance_to(counter._touch()) < 1.0, "手指碰著選到的東西")
	counter.look(1)
	await _until(func() -> bool: return not counter._going)
	check(counter.page.visible and counter._legend.text.contains("買賣"), "右邊是改裝")
	counter.look(0)
	await _until(func() -> bool: return not counter._going)
	counter.look(-1)
	await _until(func() -> bool: return not counter._going)
	check(counter._book.lines.size() > 0 and counter._legend.text.contains("買賣"), "左邊是帳本")
	await _shut(counter)
	check(station.interaction_available() or not station._player_in_range, "關上以後可以再開")
	station._open()
	level._close_menus()
	check(station._counter.is_queued_for_deletion(), "倒下或過關時櫃台一起收掉")
	await end_level(level)


func _test_trading() -> void:
	var level := await _shop(420)
	var bag := level.player.consumables
	var med := ConsumableBag.find(MED)
	var counter := await _open(level)
	Settings.set_reduce_ui_motion(false)   # 要有路程才量得到
	counter._pick("buy:%s" % MED)
	counter.trade()   # 選了馬上按，手還在路上
	var apart: Array[float] = []
	await _until(func() -> bool:
		if counter._carried != null:
			apart.append(counter._hand.goal.distance_to(counter._touch_of(counter._carried)))
		return not counter.busy)
	Settings.set_reduce_ui_motion(true)
	check(apart.size() > 3 and apart.max() < 1.5, "推過去的路上手指一直捏著它（每一格差 %s）" % [apart])
	check(bag.count(MED) == 1 and Progression.credits == 420 - med.price and _matches(counter), "買一支：錢少、背包多，桌上也多一支")
	var held := counter._piles["pawn:%s" % MED]
	check((held[0] as ShopWare).position.distance_to((held[0] as ShopWare).place) < 1.0 and counter._hand.follows == null, "東西放到她那一排，手才放開")
	await _trade(counter, "pawn:%s" % MED)
	check(bag.count(MED) == 0 and Progression.pawned_count(MED) == 1 and _matches(counter), "當掉：東西到票上")
	check(counter._at == "redeem:%s" % MED, "最後一件當掉，手停在票上那一件")
	counter.trade()
	await _until(func() -> bool: return not counter.busy)
	check(bag.count(MED) == 1 and Progression.total_pawned() == 0 and _matches(counter), "贖回來，票收走")
	# 來回做不會賺錢
	for item in ConsumableBag.catalog():
		if item.price <= 0:
			continue
		var before := Progression.credits
		var had := bag.count(item.id)
		for i in 3:
			await _trade(counter, "buy:%s" % item.id)
			await _trade(counter, "pawn:%s" % item.id)
			await _trade(counter, "redeem:%s" % item.id)
			await _trade(counter, "pawn:%s" % item.id)
			await _trade(counter, "redeem:%s" % item.id)
			check(_matches(counter), "%s 第 %d 輪之後桌上和背包一致" % [item.id, i + 1])
		check(Progression.credits < before and bag.count(item.id) - had <= 3, "%s 買、當、贖來回做只會少錢" % item.id)
	# 離開重進、讀檔
	await _trade(counter, "pawn:%s" % MED)
	await _shut(counter)
	counter = await _open(level)
	check(_matches(counter) and Progression.pawned_count(MED) == 1, "離開重進，桌上照舊")
	await _shut(counter)
	var saved := [bag.snapshot(), Progression.snapshot()]
	_empty(bag)
	Progression.reset_run()
	bag.restore(saved[0])
	Progression.restore(saved[1])
	counter = await _open(level)
	check(_matches(counter) and Progression.pawned_count(MED) == 1 and not counter._piles.is_empty(), "讀檔以後，桌上和背包、當票一致")
	await _shut(counter)
	await end_level(level)


func _test_limits() -> void:
	var level := await _shop()
	var bag := level.player.consumables
	var med := ConsumableBag.find(MED)
	var counter := await _open(level)
	var before := var_to_str([bag.snapshot(), Progression.snapshot()])
	await _trade(counter, "buy:%s" % MED)
	check(var_to_str([bag.snapshot(), Progression.snapshot()]) == before and _matches(counter), "錢不夠：什麼都沒變")
	check(not counter._note.text.is_empty(), "錢不夠會寫出來（%s）" % counter._note.text)
	await _shut(counter)
	# 當票滿了
	for i in Progression.MAX_PAWNED:
		Progression.pawn(med)
	bag.add(med)
	counter = await _open(level)
	before = var_to_str([bag.snapshot(), Progression.snapshot()])
	await _trade(counter, "pawn:%s" % MED)
	check(var_to_str([bag.snapshot(), Progression.snapshot()]) == before and _matches(counter), "當票滿了：東西還在她這邊")
	# 帶滿了不能再買、不能贖
	Progression.add_credits(2000)
	while bag.count(MED) < med.max_carry:
		bag.add(med)
	await _shut(counter)
	counter = await _open(level)
	before = var_to_str([bag.snapshot(), Progression.snapshot()])
	await _trade(counter, "buy:%s" % MED)
	await _trade(counter, "redeem:%s" % MED)
	check(var_to_str([bag.snapshot(), Progression.snapshot()]) == before and _matches(counter), "帶滿了：不收錢也不少票")
	await _shut(counter)
	await end_level(level)


## 桌上只有兩欄當票；多一種賣得掉的補給時要補位置。
func _test_every_consumable_has_a_place() -> void:
	var looks := RigLibrary.load_json(ShopCounter.WARES)
	var sold := ConsumableBag.catalog().filter(func(item: ConsumableData) -> bool: return item.price > 0)
	check(sold.size() <= ShopCounter.STOCK_X.size() and sold.size() <= ShopCounter.TICKET_X.size(), "每一種補給在桌上都有自己的位置")
	for item: ConsumableData in sold:
		check(looks.has(String(item.id)), "%s 在桌上有自己的擺法" % item.id)
	await frames(1)


func _test_mat() -> void:
	var level := await _shop(420)
	var counter := await _open(level)
	counter.look(1)
	await _until(func() -> bool: return not counter._going)
	var page := counter.page
	check(page.layer == LoadoutPage.Layer.APART and page._slot != &"", "右邊一打開武器就是拆開的")
	page.navigate(Vector2i.RIGHT)
	page.activate()
	check(page.layer == LoadoutPage.Layer.CLOSE, "選一塊靠近看")
	check(page.handle_back() and page.layer == LoadoutPage.Layer.APART and not page.handle_back(), "退回一次是整把，再退就是離開")
	page.navigate(Vector2i.UP)
	check(page.layer == LoadoutPage.Layer.CARRIED and page._spot == &"left_arm" and page._body_spots() == ([&"left_arm", &"back"] as Array[StringName]), "往上一下就是身上的零件，由左到右和桌上擺的一樣")
	page.navigate(Vector2i.RIGHT)
	check(page._spot == &"back" and page._stage._tray.lamp.a == 0.0, "沒裝能力，盒子的燈不亮")
	var ability := Progression.ability_catalog()[0]
	Progression.add_credits(ability.unlock_cost)
	Progression.unlock_ability(ability)
	page.refresh()
	check(page._stage._tray.lamp == ability.color, "裝了能力，燈是那個能力的顏色")
	await _shut(counter)
	await end_level(level)
