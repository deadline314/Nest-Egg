extends ScenarioBase
## NE-70 情境：凜在轉運站光影下被一槍一槍打中，衣物依序脫落（夾克 → 連身衣 → 絲襪）。
## 每次受傷各拍一張（hit_N），第一次脫落（夾克）另外拍一張噴飛中的畫面（fly）。
## 每一下之後打開背包的「狀態」再拍一張（bag_N），兩邊要一樣破；血最少時關掉「衣服破損」再拍（off、bag_off）。
## 最後回滿血再拍一張（healed）：衣物片全部回來。
## 用法：screenshot.tscn -- --out=<資料夾> --scenario=rin_damage

const MAX_HEALTH := 6


func run() -> void:
	var original := preload("res://tools/scenarios/ui_clutter_scenario.gd").isolate_settings("user://ui-audit-settings.cfg")
	await open_arena("res://data/lighting/transfer.tres", 20.0)
	player.health.setup(MAX_HEALTH, 0.0)
	player.global_position = Vector2(20 * 16.0, FLOOR_Y)
	snap_camera()
	# 頭頂一盞暖光燈（沒有燈的話整個場地黑到看不清衣物）。
	var lamp := LightKit.create_point_light(Color(1.0, 0.85, 0.6), 190.0, 1.6, false)
	lamp.global_position = player.global_position + Vector2(-26, -64)
	level.add_child(lamp)
	await wait(1.6)
	capture("rin_damage_hit0")
	for hit in range(1, MAX_HEALTH):
		var info := DamageInfo.create(1, Combat.Team.ENEMY, &"test")
		info.ignore_invulnerability = true
		player.health.take_damage(info)
		if hit == 2:
			await wait(0.18)
			capture("rin_damage_fly")
		await wait(1.1)
		capture("rin_damage_hit%d" % hit)
		await _bag("rin_damage_bag%d" % hit)
	# 設定裡關掉「衣服破損」：血量不變，場上和背包裡都是完整的衣服（NE-666）。
	Settings.set_value(Settings.DISPLAY_SECTION, "torn_clothes", false)
	Settings.display_changed.emit()
	await wait(0.3)
	capture("rin_damage_off")
	await _bag("rin_damage_bag_off")
	Settings.set_value(Settings.DISPLAY_SECTION, "torn_clothes", true)
	Settings.display_changed.emit()
	# 吃補給回血：衣物依比例回來。
	player.health.heal(MAX_HEALTH)
	await wait(1.0)
	capture("rin_damage_healed")
	Settings.use_storage(original)
	await finish()


## 背包「狀態」那一頁的凜要和場上的一樣破。
func _bag(title: String) -> void:
	var bag := level._inventory
	bag.open()
	bag.select_tab(bag.page_index(StatusPage))
	await wait(1.0)
	capture(title)
	bag.close()
	await wait(0.4)
