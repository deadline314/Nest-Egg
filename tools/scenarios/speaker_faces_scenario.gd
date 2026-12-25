extends ScenarioBase
## 截圖情境（ST-95）：對話的頭像面對面。鷺那通電話（三個人，凜在左、另外兩個在右）中日英各拍每一句。
## 過場那一種對話框用 --scenario=cutscenes:ch1_o_battery 拍（老K算錢那場，會換臉）。
## 用法：screenshot.tscn -- --out=<資料夾> --scenario=speaker_faces

const CALL := &"ch1_o_call"


func run() -> void:
	await open_arena("")
	var original := Story.language
	for language: String in ["zh", "ja", "en"]:
		Story.set_language(language)
		var lines: Array[Dictionary] = Story._resolve_lines(Story._scenes[String(CALL)]["lines"], CALL)
		Story._layer.start_cinematic(CALL, lines)
		for index in lines.size():
			await wait(0.3)
			Story._layer._speech.finish()
			Story._layer._complete_line()
			await wait(0.3)
			capture("%s_%d" % [language, index])
			Story._layer.advance()
		await wait(0.4)
	Story.set_language(original)
	await finish()
