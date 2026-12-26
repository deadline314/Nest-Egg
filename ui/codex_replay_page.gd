extends HBoxContainer
## 圖鑑的唯讀回顧清單。解鎖、名稱與排序都來自 Story，不建立第二份進度。

signal replay_requested(id: StringName)

const DESCRIPTIONS := {
	&"ch1_o_film": ["重看送件的人從屋頂掉下去的那一晚。", "配達人が屋上から落ちた夜を見返す。", "See the night the courier fell from the roof again."],
	&"ch1_b_street_in": ["重看凜出門前，老K叫她帶傘的那一刻。", "凛が出かける前、老Kに傘を持っていけと言われたときを見返す。", "See Old K tell Rin to take an umbrella before she goes out again."],
	&"ch1_c09_wake": ["重看凜醒來之後第一次建檔。", "凛が目を覚まして、初めて登録されたときを見返す。", "See Rin wake up and get registered for the first time again."],
	&"ch1_c14_home": ["重看第一章結束時，凜回到店裡的那一刻。", "第1章の終わり、凛が店に帰ったときを見返す。", "See Rin come back to the shop at the end of Chapter 1 again."],
	&"ch6_t_roof_refuse": ["重看棘自己按掉復原的那一晚。", "棘が自分の手で復元を止めた夜を見返す。", "See the night Thorn switched off his own revival again."],
}

var entries: Array[Dictionary] = []
var buttons: Array[Button] = []
var selected := 0
var _scroll: ScrollContainer
var _title: Label
var _description: Label
var _play: Button
var _detail_scroll: ScrollContainer


static func copy(zh: String, ja: String, en: String) -> String:
	return ja if Story.language == "ja" else (en if Story.language == "en" else zh)


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override(&"separation", 12)
	entries = Story.replayable_scenes()
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	add_child(_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 6)
	_scroll.add_child(list)
	var group := ButtonGroup.new()
	for i in entries.size():
		var entry := entries[i]
		var button := UiKit.button(str(entry["title"]), _request.bind(i))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size.y = 38
		button.toggle_mode = true
		button.button_group = group
		button.focus_entered.connect(_select.bind(i))
		button.mouse_entered.connect(_select.bind(i))
		button.tooltip_text = description(entry)
		list.add_child(button)
		buttons.append(button)
	# 分頁已標示類別，不再重複標題帶；把高度留給放大文字與固定的返回列。
	var detail := UiPanel.new()
	detail.custom_minimum_size.x = 260
	detail.body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(detail)
	# 說明區可獨立捲動，長翻譯不能把重看與整頁返回推出畫面。
	_detail_scroll = ScrollContainer.new()
	_detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail.body.add_child(_detail_scroll)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override(&"separation", 6)
	_detail_scroll.add_child(text)
	_title = UiKit.heading("")
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(_title)
	_description = UiKit.label("")
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(_description)
	var note := UiKit.label(copy("不會動到你的進度。", "進行状況は変わりません。", "Your progress won't change."), UiKit.FS_BODY, UiStyle.color(&"muted"))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.body.add_child(note)
	_play = UiKit.button(copy("重看", "もう一度見る", "Watch again"), _request_selected)
	detail.body.add_child(_play)
	if entries.is_empty():
		var empty := UiKit.label(copy("看過的過場會放在這裡。", "見た場面がここに並びます。", "Scenes you've seen show up here."), UiKit.FS_BODY, UiStyle.color(&"ink"))
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(empty)
		# 「還沒有」由左邊這句和右上的「已收錄 0 段」說過；右側說明欄沒有可重看的項目，整個收起。
		_play.disabled = true
		detail.visible = false
	else:
		_select(0)


func description(entry: Dictionary) -> String:
	var lines: Array = DESCRIPTIONS.get(entry["id"], [])
	if lines.size() == 3:
		return copy(str(lines[0]), str(lines[1]), str(lines[2]))
	return copy("重看「%s」的演出。", "「%s」をもう一度見る。", "Watch \"%s\" again.") % str(entry["title"])


func focus_selected() -> void:
	if not buttons.is_empty():
		buttons[selected].grab_focus.call_deferred()


func _select(index: int) -> void:
	selected = index
	buttons[index].button_pressed = true
	_title.text = str(entries[index]["title"])
	_description.text = description(entries[index])
	_detail_scroll.scroll_vertical = 0


func _request(index: int) -> void:
	_select(index)
	replay_requested.emit(entries[index]["id"])


func _request_selected() -> void:
	if not entries.is_empty():
		_request(selected)


func show_failure(reading := false) -> void:
	_description.text = copy("正在對話，等一下再看。", "会話中です。終わってから見てください。", "You're in a conversation. Watch this when it's over.") if reading else copy("現在不能重看，等一下再試。", "今は見られません。少し待ってから、もう一度お試しください。", "You can't watch this right now. Try again in a moment.")
