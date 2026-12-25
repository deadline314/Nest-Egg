extends ScenarioBase
## 拾取紀錄的七類圖示：真的撿到時的句子，一次兩行。用法：screenshot.tscn -- --out=<資料夾> --scenario=pickup_kinds


func run() -> void:
	var original := preload("res://tools/scenarios/ui_clutter_scenario.gd").isolate_settings("user://ui-audit-settings.cfg")
	await open_arena("res://data/lighting/transfer.tres", 20.0)
	level.hud.visible = true
	var notices := EventBus.pickup_notice_requested
	var ammo := StoryLocale.optional_text(AmmoPickup.COPY, Story.language, "%s的彈藥 +%d") % ["K-7 守衛步槍", 24]
	for batch: Array in [
			[[NoticeText.of(&"credits_up") % 30, PickupKind.MONEY], [NoticeText.of(&"got") % ammo, PickupKind.AMMO]],
			[[NoticeText.of(&"got") % "醫療針（1/3）", PickupKind.SUPPLY], [NoticeText.of(&"got") % "K-7 守衛步槍", PickupKind.IRON]],
			[[NoticeText.of(&"got") % "護盾電池（1/2）", PickupKind.ELECTRONIC], [StoryItems.acquire_message(StoryItems.find(&"doc_rain_news")), PickupKind.PAPER]],
			[[StoryItems.acquire_message(StoryItems.find(&"maintenance_pass")), PickupKind.KEY]]]:
		for row: Array in batch:
			notices.emit(row[0], row[1])
			await settle(2)
		await wait(0.4)
		capture("pickup_kinds_%s" % batch[0][1])
		await wait(PickupFeed.HOLD + 0.5)
	Settings.use_storage(original)
	await finish()
