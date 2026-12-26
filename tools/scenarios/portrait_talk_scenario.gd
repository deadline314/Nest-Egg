extends ScenarioBase
## 頭像說話時下巴會動（NE-696）。先把每張登記過的臉放大，拍閉嘴、半開、全開；再照遊戲的對話框把幾句話說完（配 --write-movie 錄）。
## 用法：screenshot.tscn -- --out=<資料夾> --scenario=portrait_talk [--faces=rin,old_k] [--sheet] [--talk]（--sheet 只拍放大圖、--talk 只說話）

## 放大圖：整張頭像畫多大、只留嘴附近多大一塊。
const FACE := 1500.0
const CLOSE := Vector2(410, 344)
const PER_SHEET := 3
## 說話的人、臉、台詞：都是遊戲裡的句子，每種臉至少一句。
const LINES := [
	["old_k", "", "妳的鞋底怎麼不亮了？"],
	["rin", "", "剛剛在屋頂上跳到一半就沒電了。"],
	["old_k", "troubled", "妳坐下來，鞋子給我，我幫妳換一顆電池。"],
	["rin", "troubled", "……我以為還能再撐一下，結果差點掉下去。"],
	["old_k", "relaxed", "妳站起來滑一下，我看有沒有亮。"],
	["ali", "", "你們兩個要不要先吃飯？湯還是熱的。"],
	["rin", "relaxed", "好，我把鞋子穿好就過去。"],
	["ali", "relaxed", "那我多放一顆蛋，等一下不要又說不餓。"],
	["ali", "troubled", "上次妳也這樣說，結果麵都放涼了。"],
]


func run() -> void:
	var only := PackedStringArray()
	var sheet_only := false
	var talk_only := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--faces="):
			only = arg.trim_prefix("--faces=").split(",", false)
		elif arg == "--sheet":
			sheet_only = true
		elif arg == "--talk":
			talk_only = true
	var ids: Array = SpeakerPortraits.mouths().keys().filter(func(id: String) -> bool: return id != "_" and (only.is_empty() or only.has(id)))
	get_window().content_scale_size = Vector2i(1280, 1060)
	var back := ColorRect.new()
	back.color = Color(0.28, 0.3, 0.34)
	back.size = Vector2(1280, 1060)
	add_child(back)
	for from in range(0, 0 if talk_only else ids.size(), PER_SHEET):
		var made: Array[Control] = []
		for row in mini(PER_SHEET, ids.size() - from):
			for column in 3:
				var close := Control.new()
				close.clip_contents = true
				close.position = Vector2(column * (CLOSE.x + 12) + 10, row * (CLOSE.y + 8) + 6)
				close.size = CLOSE
				back.add_child(close)
				var faces := SpeakerPortraits.new()
				close.add_child(faces)
				var mouth: Array = SpeakerPortraits.mouths()[ids[from + row]]["front"]
				var at := Vector2(mouth[0], mouth[1]) / SpeakerPortraits.MOUTH_ART_SIZE * FACE
				faces.set_box(Rect2(CLOSE * Vector2(0.72, 0.45) - at, Vector2(FACE, FACE)), FACE)
				faces.show_speaker("rin", RigLibrary.optional_texture("res://art/portraits/%s.png" % ids[from + row]))
				faces.set_process(false)
				faces._set_open(column * 0.5)
				made.append(close)
		await wait(0.4)
		capture("mouths_%d" % (from / PER_SHEET))
		for close in made:
			close.queue_free()
	if sheet_only:
		await finish()
		return
	get_window().content_scale_size = Vector2i(640, 360)
	back.size = Vector2(640, 360)
	back.color = Color(0.1, 0.11, 0.14)
	var box := CutsceneDialogue.new()
	add_child(box)
	box.layout_safe_rect(Rect2(0, 0, 640, 360))
	box.set_cast(["rin", "old_k", "ali"] as Array[String])
	# 上面放大一份，和對話框裡的頭像同一個聲音。
	var big := SpeakerPortraits.new()
	add_child(big)
	big.speech = box._speech
	big.set_cast(["rin", "old_k", "ali"] as Array[String])
	big.set_box(Rect2(30, 12, 580, 240), 240)
	for line: Array in LINES:
		box.show_line(Story.speaker(line[0], line[1]), line[2], "normal", {"speaker": line[0]})
		big.show_speaker(line[0], RigLibrary.optional_texture(str(Story.speaker(line[0], line[1])["portrait"])))
		while not box.is_complete():
			await get_tree().process_frame
		await wait(0.9)
	await finish()
