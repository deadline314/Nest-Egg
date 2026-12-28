class_name CreditsScenario
extends ScenarioBase
## 截圖情境（ST-99）：從結局過來的主選單。凜站起來、片名、名單跑到一半、跳過以後選項淡進來。
## 用法：screenshot.tscn -- --out=<資料夾> --scenario=credits

func run() -> void:
	var menu := MainMenu.new()
	menu.credits = true
	add_child(menu)
	for step: Array in [[0.5, "credits_wake"], [3.6, "credits_name"], [6.0, "credits_start"], [9.0, "credits_middle"]]:
		await wait(step[0])
		capture(step[1])
	menu._credits.skip()
	await wait(CreditsRoll.LEAVE + MainMenu.OPTIONS_IN + 0.4)
	capture("credits_done")
	await finish()
