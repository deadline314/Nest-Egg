class_name UiButton
extends Button
## 共用按鈕：平常只有字，選到時左邊一條細線（樣式在 UiTheme）。滑鼠指到就移焦點，畫面上永遠只有一列是選到的。
## 選取與確認的音效由這個類別負責，呼叫端不需要另外接。


## 有節點在這個群組裡時，滑鼠不移動焦點（正在等玩家按新的按鍵）。
const HOLD_FOCUS_GROUP := &"hold_focus"

func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(180, 0)
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	pressed.connect(func() -> void: UiCue.fire(&"ui_confirm"))
	focus_entered.connect(func() -> void: UiCue.fire(&"ui_cursor"))
	focus_entered.connect(func() -> void: UiStyle.invert_font(self, true))
	focus_exited.connect(func() -> void: UiStyle.invert_font(self, false))
	mouse_entered.connect(_on_hover)


## 整頁選單的導覽項目：像素字。
func make_nav(design := 24) -> void:
	PixelText.bind(self, design)


## 選到的那一列，說明已經寫在畫面的說明列；滑鼠旁邊不再浮一張一樣的。
func _get_tooltip(_at_position: Vector2) -> String:
	return "" if has_focus() else tooltip_text


## 選項列：可以換行的長句，平常下緣一條細線。
func make_choice() -> void:
	theme_type_variation = &"RowCard"
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _on_hover() -> void:
	if disabled or has_focus() or get_tree().has_group(HOLD_FOCUS_GROUP):
		return
	if focus_mode == Control.FOCUS_ALL:
		grab_focus()
	else:
		UiCue.fire(&"ui_cursor")
