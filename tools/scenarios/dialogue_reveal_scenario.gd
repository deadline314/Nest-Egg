extends ScenarioBase
## 截圖情境（NE-543）：台詞文字出現的連拍。對話框、通訊框、氣泡各一句長句，中日英各拍一組，
## 每組在開口後固定的實際時間拍幾張。只用對話層與氣泡的公開入口，修前的版本也能跑同一份檔比對。
## 用法：screenshot.tscn -- --out=<資料夾> --scenario=dialogue_reveal

const SHOTS := [0.18, 0.45, 0.9, 1.8]
const LINES := {
	"dialogue": ["egret", "鷺", "#ffb066", "res://art/portraits/egret.png", [
		"拿到就從倉庫上層的出口走，那條路直通復原館外面的交接櫃，不用抱著盤再闖一次路障。",
		"取ったら倉庫の上の出口から出な。その道は復元館の外の受け渡しロッカーに直結してる。ディスク抱えてもう一度封鎖を抜けなくていい。",
		"Once you have it, leave by the warehouse's upper exit. That road runs straight to the drop locker outside the Restoration Bar, so you don't have to carry the disk back through the roadblock."]],
	"radio": ["lamp", "燈", "#8fe39a", "res://art/portraits/lamp.png", [
		"耳機聽得到嗎？我是燈，今晚幫你看路。收帳人把市集封了，我們改走碼頭。",
		"イヤホン、聞こえますか？灯です、今夜の道案内をします。取り立て屋が市場を封鎖したので、波止場から回りましょう。",
		"Can you hear me in the earpiece? I'm Wick, I'm watching the route for you tonight. The collectors closed off the market, so we're going by the docks."]],
	"bubble": ["ali", "阿梨", "#ff8fc0", "res://art/portraits/ali.png", [
		"沒復原過也可以進來坐。要吃點東西，還是坐一下就好？",
		"復元してなくても座っていいよ。何か食べる？それとも座るだけ？",
		"You can sit here even without a restoration. Want something to eat, or just a seat?"]],
}
const LANGUAGES := ["zh", "ja", "en"]


func run() -> void:
	await open_arena("")
	var original := Story.language
	var bubbles: MapBubbles = level._bubbles
	bubbles.anchor_resolver = func(_id: String) -> Node2D: return player
	for li in LANGUAGES.size():
		Story.language = LANGUAGES[li]
		for surface: String in ["dialogue", "radio", "bubble"]:
			var spec: Array = LINES[surface]
			var lines: Array[Dictionary] = [{"speaker": spec[0], "name": spec[1], "color": Color(spec[2]), "portrait": spec[3], "text": spec[4][li]}]
			var started := Time.get_ticks_msec()
			match surface:
				"dialogue": Story._layer.start_cinematic(&"shot_dialogue", lines)
				"radio": Story._layer.enqueue_radio(&"shot_radio", lines)
				"bubble": bubbles.show_lines(&"shot_bubble", lines)
			for k in SHOTS.size():
				while Time.get_ticks_msec() - started < int(SHOTS[k] * 1000.0):
					await get_tree().process_frame
				capture("%s_%s_%d" % [surface, LANGUAGES[li], k])
			match surface:
				"dialogue": Story._layer.finish_cinematic()
				"radio": Story._layer.cancel_radio()
			await wait(4.5 if surface == "bubble" else 0.4)
	Story.language = original
	await finish()
