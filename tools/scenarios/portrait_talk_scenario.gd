extends ScenarioBase
## 頭像說話時下巴會動（NE-696）。先把每張登記過的臉放大，拍閉嘴、半開、全開；再照遊戲的對話框把幾句話說完（配 --write-movie 錄）。
## 用法：screenshot.tscn -- --out=<資料夾> --scenario=portrait_talk [--faces=rin,old_k] [--sheet] [--talk] [--rigs] [--stage=<過場 id>]（--sheet 只拍放大圖、--talk 只說話、--rigs 只拍過場裡站著的人的嘴、--stage 照劇本播一場過場，每句說完停半秒就往下）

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
		elif arg.begins_with("--stage="):
			await _stage(StringName(arg.trim_prefix("--stage=")))
			await finish()
			return
		elif arg == "--rigs":
			await _rigs()
			await finish()
			return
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


## 過場裡站著的人：每個人左邊閉嘴、右邊張到最開，貼圖一像素放大成三像素。
func _rigs() -> void:
	const CELL := Vector2(206, 346)
	const EACH := 9
	get_window().content_scale_size = Vector2i(1280, 1060)
	var back := ColorRect.new()
	back.color = Color(0.28, 0.3, 0.34)
	back.size = Vector2(1280, 1060)
	add_child(back)
	var skins: Array = RigLibrary.load_json(CharacterRig.HEAD_MOUTHS).keys().filter(func(id: String) -> bool: return id != "_")
	for from in range(0, skins.size(), EACH):
		var made: Array[Control] = []
		for i in mini(EACH, skins.size() - from):
			for open in 2:
				var close := Control.new()
				close.clip_contents = true
				close.position = Vector2((i % 3 * 2 + open) * (CELL.x + 4) + i % 3 * 6 + 4, i / 3 * (CELL.y + 6) + 4)
				close.size = CELL
				back.add_child(close)
				made.append(close)
				var rig := CharacterRig.new()
				close.add_child(rig)
				rig.setup(skins[from + i])
				rig.open_mouth(open)
				var head := rig._jaw_part
				if head == null:
					continue
				rig.scale *= 3.0 / head.global_scale.abs().y
				var jaw: Vector4 = head.get_instance_shader_parameter(&"jaw")
				rig.global_position += close.global_position + CELL * Vector2(0.6, 0.45) - head.to_global(head.get_rect().position + Vector2(jaw.z, jaw.w))
		await wait(0.4)
		capture("rig_mouths_%d" % (from / EACH))
		for close in made:
			close.queue_free()


func _stage(id: StringName) -> void:
	if not Story.has_scene(id):
		push_error("[portrait_talk] 沒有這場過場：%s" % id)
		return
	var player := CutscenePlayer.new()
	add_child(player)
	player.play(id, Story._scenes[id])
	while is_instance_valid(player) and player.is_running():
		await get_tree().process_frame
		if is_instance_valid(player) and player.line_done() and player._dialogue.visible:
			await wait(0.5)
			if is_instance_valid(player):
				player._advance_requested = true
				await get_tree().process_frame
