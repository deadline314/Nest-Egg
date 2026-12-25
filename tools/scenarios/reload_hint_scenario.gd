extends ScenarioBase
## 彈匣快空時準星下的換彈提示（NE-684）：鍵盤與手把各拍繁中、日文、英文。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=reload_hint


func run() -> void:
	await open_arena("res://data/lighting/transfer.tres", 14.0)
	level.hud.visible = true
	player.loadout.set_ammo(player.loadout.active_slot, 2, -1)
	await wait(1.2)
	for language: String in ["zh", "ja", "en"]:
		Story.set_language(language)
		for pad: bool in [false, true]:
			InputBindings._set_device(not pad)
			InputBindings._set_device(pad, 0 if pad else -1)
			await settle(6)
			var ring := level.hud.ammo_ring
			print("RELOAD_HINT %s pad=%s %s %s at %s" % [language, pad, ring._hint_key, ring._hint_text, ring._hint_rect()])
			capture("%s_%s" % [language, "pad" if pad else "keys"])
	await finish()
