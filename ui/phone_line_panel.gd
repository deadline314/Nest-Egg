class_name PhoneLinePanel
extends CanvasLayer
## 拿起話筒後的選單 (NE-646)：第一列是原本的備份，下面是這一章拿過話筒的其他地方。
## 開著的時候遊戲暫停，撥號的動作停在話筒貼著耳朵；選完或返回就關掉自己、解除暫停，再把結果告訴電話亭。

signal backup_chosen
signal place_chosen(place: Dictionary)
## 不打了，掛上話筒。
signal canceled

const COPY := {
	"title": ["電話線路", "電話回線", "Phone line"],
	"backup": ["備份，補滿彈藥", "バックアップして弾薬を補充する", "Back up and refill ammo"],
	"backup_hint": ["倒下之後會從這裡醒來。", "倒れたら、ここで目を覚まします。", "If you go down, you'll wake up here."],
	"go": ["去別的地方", "別の場所へ行く", "Go somewhere else"],
	"go_hint": ["燈找到一條沒有人的路，血量和彈藥維持原樣。", "灯が人のいない道を見つけました。体力と弾薬は今のままです。", "Wick found a road with nobody on it. Health and ammo stay as they are."],
	"no_route": ["%s (%s)", "%s(%s)", "%s (%s)"],
}
const WIDTH := 360.0
const ROW_HEIGHT := 30.0

## PhoneLine.destinations 的結果；加進場景樹之前設定。
var places: Array[Dictionary] = []
var backup_button: Button
var place_buttons: Array[Button] = []

var _lock := 0
var _done := false


func _ready() -> void:
	layer = UiLayers.INVENTORY
	process_mode = Node.PROCESS_MODE_ALWAYS
	_lock = GameplayLock.acquire(self, Input.MOUSE_MODE_VISIBLE)
	var page := Control.new()
	# 蓋住遊戲的畫面：疊在遊戲上的演出 (地點標示) 看到它就藏起來。
	page.add_to_group(UiLayers.COVER_GROUP)
	page.add_to_group(FocusHintBar.OWN_HINTS_GROUP)
	page.mouse_filter = Control.MOUSE_FILTER_STOP
	page.theme = UiKit.theme()
	add_child(page)
	UiKit.fit_to_viewport(page)
	var shade := ColorRect.new()
	shade.color = Color(UiStyle.color(&"panel"), 0.72)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_child(shade)
	UiFx.dress(page, shade, true)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_child(center)
	var panel := UiPanel.new(_text("title"))
	panel.custom_minimum_size.x = WIDTH
	center.add_child(panel)
	backup_button = _row(panel.body, _text("backup"), _choose_backup, _text("backup_hint"))
	panel.body.add_child(UiDivider.new())
	panel.body.add_child(UiKit.caption(_text("go")))
	for place in places:
		var reachable: bool = place["route_open"]
		var label: String = place["name"] if reachable else _text("no_route") % [place["name"], PhoneLine.no_route_text()]
		var button := _row(panel.body, label, _choose_place.bind(place), _text("go_hint") if reachable else PhoneLine.no_route_text())
		button.disabled = not reachable
		button.focus_mode = Control.FOCUS_ALL if reachable else Control.FOCUS_NONE
		place_buttons.append(button)
	panel.body.add_child(UiKit.caption(_text("go_hint")))
	panel.body.add_child(KeyLegend.choices(false, true))
	backup_button.grab_focus.call_deferred()


func _row(parent: Control, text: String, on_pressed: Callable, tooltip: String) -> Button:
	var button := UiKit.button(text, on_pressed, tooltip)
	button.custom_minimum_size = Vector2(WIDTH - 30.0, ROW_HEIGHT)
	parent.add_child(button)
	return button


static func _text(key: String) -> String:
	return COPY[key][maxi(0, StoryLocale.LANGUAGES.find(Story.language))]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if _close():
			canceled.emit()


func _choose_backup() -> void:
	if _close():
		backup_chosen.emit()


func _choose_place(place: Dictionary) -> void:
	if _close():
		place_chosen.emit(place)


## 先解除暫停再通知：接手的流程看到的是平常的遊戲狀態。只會關一次。
func _close() -> bool:
	if _done:
		return false
	_done = true
	hide()
	GameplayLock.release(_lock)
	_lock = 0
	queue_free()
	return true
