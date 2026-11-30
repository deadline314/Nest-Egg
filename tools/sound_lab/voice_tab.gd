class_name SoundLabVoiceTab
extends ScrollContainer
## 實驗室分頁：角色說話（NE-540，design/23-dialogue-voice）。主要角色各說兩三句不同語氣的話，自動輪播；
## 上面列每個角色的基頻、音域、速度等數字；台詞用遊戲裡同一套逐字淡入與說話聲（LineSpeech、RevealLabel）。
## 通訊（燈、廣播）的句子走耳機濾波。試聽：開實驗室 → 切到「角色說話」→ 按「自動輪播」。

const DEMO := preload("res://tools/sound_lab/voice_demo.gd").LINES
## 語氣值的中文（和配音清單同一套說法）。
const LABELS := {"neutral": "平靜", "warm": "溫和", "tease": "調侃", "angry": "生氣", "sad": "難過", "afraid": "害怕", "surprised": "驚訝",
	"tense": "緊張", "tired": "疲倦", "cold": "冷淡", "whisper": "低語", "soft": "輕聲", "normal": "一般", "loud": "大聲", "shout": "喊",
	"pace_slow": "慢", "pace_normal": "一般", "pace_fast": "快", "statement": "陳述", "question": "問句", "rhetorical": "反問",
	"exclaim": "感嘆", "trailing": "沒說完", "cut": "被打斷"}
## 每句說完後停多久再換下一句（秒）。
const GAP := 0.9

var lab: Node
var playing := false
var index := 0
var _speech: LineSpeech
var _text: RevealLabel
var _speaker: Label
var _tone: Label
var _list: ItemList
var _wait := 0.0


func _init(p_lab: Node = null) -> void:
	lab = p_lab
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED


func _ready() -> void:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override(&"separation", 6)
	add_child(box)
	box.add_child(_heading("角色說話：每個角色的聲音數字（基頻 Hz／音域 半音／速度倍率／共振峰倍率／氣聲／機器感）"))
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(0, 230)
	_list.tooltip_text = "雙擊一個角色：只輪播他的句子"
	_list.item_activated.connect(func(i: int) -> void: play_speaker(str(_list.get_item_metadata(i))))
	box.add_child(_list)
	for id in speakers():
		var p := VoiceProfile.for_speaker(id, Story.speaker(id).get("formal", false))
		var name := str(Story.speaker(id).get("name", id))
		_list.add_item("%s　基頻 %d　音域 %.1f　速度 %.2f　共振峰 %.2f　氣聲 %.2f　機器 %.2f%s" % [
			name, roundi(p.f0), p.range_st, p.rate, p.formant, p.breath, p.machine, "　（耳機）" if p.channel == "radio" else ""])
		_list.set_item_metadata(_list.item_count - 1, id)
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_child(_button("▶ 自動輪播", start, "從第一句開始，每個角色兩三句輪流說"))
	row.add_child(_button("⏭ 下一句", next_line, "直接換下一句"))
	row.add_child(_button("■ 停止", stop, "停止輪播"))
	var stage := PanelContainer.new()
	stage.custom_minimum_size = Vector2(0, 96)
	box.add_child(stage)
	var column := VBoxContainer.new()
	stage.add_child(column)
	_speaker = _heading("")
	column.add_child(_speaker)
	_tone = Label.new()
	_tone.add_theme_color_override(&"font_color", Palette.UI_MUTED)
	column.add_child(_tone)
	_text = RevealLabel.make(14)
	# 實驗室不縮放畫面，字級直接用像素。
	_text.add_theme_font_size_override(&"normal_font_size", 22)
	_text.custom_minimum_size = Vector2(420, 0)
	column.add_child(_text)
	_speech = LineSpeech.new()
	add_child(_speech)
	for id in speakers():
		VoiceBank.warm(VoiceProfile.for_speaker(id, Story.speaker(id).get("formal", false)))


static func speakers() -> PackedStringArray:
	var ids := PackedStringArray()
	for row: Array in DEMO:
		if not ids.has(row[0]):
			ids.append(row[0])
	return ids


func start() -> void:
	playing = true
	index = 0
	_say(index)


func stop() -> void:
	playing = false
	_speech.stop()


func next_line() -> void:
	playing = true
	index = (index + 1) % DEMO.size()
	_say(index)


func play_speaker(id: String) -> void:
	for i in DEMO.size():
		if DEMO[i][0] == id:
			playing = true
			index = i
			_say(i)
			return


func _say(i: int) -> void:
	var row: Array = DEMO[i]
	var speaker := str(row[0])
	var tone := VoiceTone.from_dict(row[2])
	var kind := StringName(str(row[3]))
	_speaker.text = "%s（%s）" % [Story.speaker(speaker).get("name", speaker), {"dialogue": "對話", "radio": "通訊", "bubble": "氣泡", "bark": "戰鬥喊話"}[str(row[3])]]
	_tone.text = "情緒 %s・強度 %d・音量 %s・速度 %s・句型 %s" % [LABELS[tone.emotion], tone.intensity, LABELS[tone.volume], LABELS["pace_" + tone.pace], LABELS[tone.contour]]
	_text.show_line(str(row[1]))
	_speech.begin(str(row[1]), speaker, tone, &"radio" if kind == &"radio" else kind,
		{"radio": kind == &"radio", "formal": Story.speaker(speaker).get("formal", false), "language": "zh"})
	_wait = GAP


func _exit_tree() -> void:
	VoiceBank.reap(true)


func _process(delta: float) -> void:
	if _speech.delivery == null:
		return
	_speech.tick(delta)
	_text.follow(_speech)
	if not playing or not _speech.is_text_complete() or _speech.is_speaking():
		return
	_wait -= delta
	if _wait <= 0.0:
		index = (index + 1) % DEMO.size()
		_say(index)


func _button(text: String, action: Callable, tip: String) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tip
	button.pressed.connect(action)
	return button


func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override(&"font_color", Palette.CYAN)
	return label
