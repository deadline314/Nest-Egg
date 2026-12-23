class_name RunOverwritePrompt
extends Control
## 使用遊戲共用實心面板；取消先取得焦點，返回會恢復原出發按鈕。

signal confirmed
signal canceled
const COPY := {
	"title": ["開始新遊戲", "新しいゲームを開始", "Replace current save?"],
	"warning": [
		"開新遊戲會蓋掉這格的進度。",
		"新しく始めると、このスロットの進行状況を上書きします。キャンセルすると現在のセーブを保持します。",
		"Starting a new game replaces the progress in this slot. Cancel to keep your save.",
	],
	"keep": ["留著原本的進度", "現在のセーブを保持", "Keep save"],
	"keep_hint": ["回去選難度，存檔不變。", "セーブを保持して難易度選択に戻ります。", "Return to difficulty selection and keep your save."],
	"replace": ["蓋掉，重新開始", "上書きして開始", "Replace and start"],
	"replace_hint": ["蓋掉這格，開始新遊戲。", "このスロットを上書きして新しく始めます。", "Replace this slot and start a new game."],
}


var cancel_button: Button


func _ready() -> void:
	# 蓋住遊戲的畫面：疊在遊戲上的演出（地點標示）看到它就藏起來（UiLayers.gameplay_covered）。
	add_to_group(UiLayers.COVER_GROUP)
	UiKit.fill_parent(self)
	theme = UiKit.theme()
	var shade := ColorRect.new()
	shade.color = Color(UiStyle.color(&"panel").darkened(0.5), 0.96)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-205, -82)
	panel.size = Vector2(410, 164)
	add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override(&"separation", 12)
	panel.add_child(content)
	content.add_child(UiKit.heavy(UiKit.label(_text("title"), UiKit.FS_TITLE, UiStyle.color(&"accent"))))
	var message := UiKit.label(_text("warning"), UiKit.FS_BODY)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(message)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	content.add_child(row)
	cancel_button = UiKit.button(_text("keep"), _cancel, _text("keep_hint"))
	cancel_button.custom_minimum_size = Vector2(170, 32)
	row.add_child(cancel_button)
	var overwrite := UiKit.button(_text("replace"), _confirm, _text("replace_hint"))
	overwrite.custom_minimum_size = Vector2(170, 32)
	row.add_child(overwrite)
	content.add_child(KeyLegend.choices(true, true))
	cancel_button.grab_focus.call_deferred()


static func _text(key: String) -> String:
	var language := maxi(0, StoryLocale.LANGUAGES.find(Story.language))
	return COPY[key][language]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel()


func _cancel() -> void:
	canceled.emit()
	queue_free()


func _confirm() -> void:
	confirmed.emit()
	queue_free()
