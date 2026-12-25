class_name InventoryScreen
extends CanvasLayer
## 背包畫面：Tab／I 開關，開啟時遊戲暫停。分頁（武器與彈藥、改裝、消耗品、義體、劇情道具、角色狀態）
## Q／E 或滑鼠切換，方向鍵或滑鼠選擇，Enter／左鍵確認；每個操作都有一句提示顯示在底部。
## 版面（NE-639）：右上一排小字分類，左下是錢，右下是按鍵；中間整塊給分頁。沒有框、沒有大標題。
## 版面與輸入在這裡，分頁內容各自獨立（見 InventoryPage）；新增分頁只要在 _create_pages() 加一行。

signal opened
signal closed

const PAGE_SLIDE := 10.0
const MESSAGE_TIME := 2.4
const CREDITS_ROLL := 0.28
const CREDITS_FORMAT := "¥%d"
## 右上角的一排分類，和左上角的配置同一種樣子：小字，選到的那個下面一條細的紅紫線（NE-639）。
const TABS := Rect2(320, 18, 288, 16)
const TAB_SIZE := 11
const UNDERLINE := 0.9
const TITLE_AT := Vector2(32, 18)
const CREDITS_AT := Vector2(32, 312)
const PAGE_AREA := Rect2(32, 44, 576, 262)
const FOOTER := Rect2(300, 329, 308, 16)
## 一句說明，放在按鍵列上面、左下的錢後面。
const HINT := Rect2(190, 312, 418, 16)
const Labels := preload("res://ui/inventory/inventory_labels.gd")

## 死亡或過關時由關卡關閉，避免和結算畫面同時出現。
var allowed := true
var player: Player

var _context: InventoryContext
var _pages: Array[InventoryPage] = []
var _current := 0
var _root: Control
var _frame: Control
var _title: Label
var _tabs: HBoxContainer
var _tab_buttons: Array[Button] = []
var _underline: ColorRect
var _page_host: Control
var _credits: Label
var _credits_name: Label
var _hint_label: Label
var _legend_label: KeyLegend
var _message_left := 0.0
var _open_tween: Tween
var _page_tween: Tween
var _is_open := false


## 加入場景樹前呼叫。
func configure(p_player: Player) -> void:
	player = p_player


func _ready() -> void:
	# 高於劇情對話框，打開背包時蓋住通訊框而不是和它重疊（順序見 UiLayers）。
	layer = UiLayers.INVENTORY
	process_mode = Node.PROCESS_MODE_ALWAYS
	_context = InventoryContext.new(player)
	_context.message.connect(_show_message)
	Progression.upgrade_catalog()  # 第一次讀要 0.3 秒，在關卡載入時先讀好，打開背包才不會頓
	_build_layout()
	_create_pages()
	InputBindings.bindings_changed.connect(_refresh_legend)
	Progression.credits_changed.connect(_on_credits_changed)
	_set_open_state(false)
	_warm_up()


## 選單大圖的著色器第一次畫要編譯，新玩家會頓一秒以上；關卡載入時先畫一點，畫完就拿掉。
func _warm_up() -> void:
	var dot := ColorRect.new()
	dot.size = Vector2.ONE * 0.5
	dot.color = Color(0, 0, 0, 0.01)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.material = ShaderMaterial.new()
	(dot.material as ShaderMaterial).shader = LoadoutGun.RIM
	add_child(dot)
	RenderingServer.frame_post_draw.connect(dot.queue_free, CONNECT_ONE_SHOT)


func is_open() -> bool:
	return _is_open


func _input(event: InputEvent) -> void:
	AimInput.observe(event)
	if GameplayLock.is_locked():
		return
	if not _is_open:
		if allowed and _opens_with_key() and event.is_action_pressed(&"inventory") and _can_open():
			open()
			get_viewport().set_input_as_handled()
		return
	# The shared navigator owns stick edges, hold repeat and release.
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		return
	var handled := true
	if _pages[_current].handle_key(event):
		pass
	elif event.is_action_pressed(&"ui_cancel"):
		if not _pages[_current].handle_back():
			close()
	elif event.is_action_pressed(&"inventory") or event.is_action_pressed(&"pause"):
		close()
	elif event.is_action_pressed(&"inventory_prev_tab"):
		_step_tab(-1)
	elif event.is_action_pressed(&"inventory_next_tab"):
		_step_tab(1)
	elif event.is_action_pressed(&"ui_up", true):
		_pages[_current].navigate(Vector2i(0, -1))
	elif event.is_action_pressed(&"ui_down", true):
		_pages[_current].navigate(Vector2i(0, 1))
	elif event.is_action_pressed(&"ui_left", true):
		_pages[_current].navigate(Vector2i(-1, 0))
	elif event.is_action_pressed(&"ui_right", true):
		_pages[_current].navigate(Vector2i(1, 0))
	elif event.is_action_pressed(&"ui_accept"):
		_pages[_current].activate()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _message_left > 0.0:
		_message_left -= delta
		if _message_left <= 0.0:
			_show_hint(_pages[_current].current_hint())


## 其他選單或過場暫停遊戲時、玩家已倒下時不能開背包。
func _can_open() -> bool:
	return not GameplayLock.is_locked() and not get_tree().paused and _context != null and _context.is_valid() and not Story.is_cinematic_active()


func open() -> void:
	if _is_open or not _can_open():
		return
	_is_open = true
	Fx.reset_time()
	get_tree().paused = true
	UiKit.set_cursor_visible(true)
	_set_open_state(true)
	_title.text = _screen_title()
	for page in _pages:
		page.visible = false
	while not _page_open(_current):
		_current = posmod(_current + 1, _pages.size())
	_show_page(_current, false)
	_refresh_tab_labels()
	_refresh_legend()
	_refresh_credits()
	_play_open_animation()
	UiCue.fire(&"ui_panel_open", self)
	opened.emit()


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	InputBindings.clear_held_inputs()
	_pages[_current].page_hidden()
	# 遊戲立刻繼續，關閉動畫只是視覺上的收合。
	get_tree().paused = false
	UiKit.set_cursor_visible(false)
	UiCue.fire(&"ui_panel_close", self)
	_play_close_animation()
	closed.emit()


## 某種分頁目前在第幾個位置（找不到回傳 -1）；測試與工具用它，不必寫死分頁順序。
func page_index(page_type: Script) -> int:
	for i in _pages.size():
		if _pages[i].get_script() == page_type:
			return i
	return -1


## 還沒有內容的分頁不出現；最後一頁（角色狀態）一直都在。
func _page_open(index: int) -> bool:
	return _pages[index].is_open()


func _step_tab(direction: int) -> void:
	var index := posmod(_current + direction, _pages.size())
	while not _page_open(index):
		index = posmod(index + direction, _pages.size())
	select_tab(index)


func select_tab(index: int) -> void:
	if index == _current or index < 0 or index >= _pages.size() or not _page_open(index):
		return
	_pages[_current].page_hidden()
	_current = index
	UiCue.fire(&"ui_tab", self)
	_show_page(index, true)
	_refresh_tab_labels()
	_place_underline()


# ---------------------------------------------------------------------------
# 版面
# ---------------------------------------------------------------------------

func _build_layout() -> void:
	_root = UiKit.full_rect_root(self)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(SceneBackdrop.new())
	_frame = Control.new()
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_frame)

	# 背包自己就是分類大字；只有補給點要寫這是哪一家。
	_title = UiKit.page_name("")
	_title.position = TITLE_AT
	_frame.add_child(_title)

	_page_host = Control.new()
	_page_host.position = PAGE_AREA.position
	_page_host.size = PAGE_AREA.size
	_page_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_page_host)
	_tabs = HBoxContainer.new()
	_tabs.position = TABS.position
	_tabs.size = TABS.size
	_tabs.alignment = BoxContainer.ALIGNMENT_END
	_tabs.add_theme_constant_override(&"separation", 14)
	_tabs.sort_children.connect(_place_underline.call_deferred)
	_frame.add_child(_tabs)
	_underline = ColorRect.new()
	_underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_underline.material = UiStyle.title_material()
	_frame.add_child(_underline)

	_credits_name = UiKit.caption("")
	_credits_name.position = CREDITS_AT
	_frame.add_child(_credits_name)
	_credits = UiKit.label("", 12)
	_credits.position = CREDITS_AT + Vector2(0, 15)
	_credits.mouse_filter = Control.MOUSE_FILTER_PASS
	_frame.add_child(_credits)

	_hint_label = UiKit.label("")
	_hint_label.position = HINT.position
	_hint_label.size = HINT.size
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_label.clip_text = true
	# 放大文字時說明比這一行長：用省略號收尾，不從字的中間切開。
	_hint_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_frame.add_child(_hint_label)
	_legend_label = KeyLegend.new()
	_legend_label.position = FOOTER.position
	_legend_label.size = FOOTER.size
	_legend_label.alignment = BoxContainer.ALIGNMENT_END
	_legend_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_frame.add_child(_legend_label)


## 一個分類：只有字，不取得焦點（用 Q/E 與滑鼠切換）。
func _make_tab_button(index: int) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		button.add_theme_stylebox_override(state, UiStyle.empty_box())
	for state: StringName in [&"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		button.add_theme_color_override(state, UiStyle.color(&"accent"))
	button.add_theme_font_size_override(&"font_size", UiKit.scaled_size(TAB_SIZE))
	button.pressed.connect(func() -> void: select_tab(index))
	button.mouse_entered.connect(func() -> void: _show_hint(_pages[index].tab_tooltip()))
	return button


## 左上角的店名（子類別可覆寫，例如補給點）；背包沒有。
func _screen_title() -> String:
	return ""


## 底部右側的操作提示（可用 {動作} 佔位符）。
func _legend_template() -> String:
	var key := &"bag_pad" if InputBindings.using_gamepad else &"bag_keys"
	return Labels.get_text(key) % Labels.get_text(&"tabs")


func _refresh_legend() -> void:
	if not _is_open:
		return
	# 目前分頁可以多加一項（例如說明超出面板時的「捲動說明」）；放在最左，出現或消失時右邊固定的按鍵不移動。
	var page: InventoryPage = _pages[_current] if _current >= 0 and _current < _pages.size() else null
	if page != null and not page.legend_override().is_empty():
		_legend_label.template = page.legend_override()
		return
	var extra := page.legend_extra() if page != null else ""
	var confirm: Variant = page.confirm_item() if page != null else null
	var template := _legend_template().replace("{confirm}", Labels.get_text(&"confirm") if confirm == null else str(confirm))
	# 確認項目拿掉後不留兩個分隔
	template = template.replace("　　", "　").replace("    ", "  ").strip_edges()
	_legend_label.template = (extra + "　" if not extra.is_empty() else "") + template


## 這個畫面是否由背包鍵開啟（補給點之類由場景物件開啟的畫面覆寫成 false）。
func _opens_with_key() -> bool:
	return true


## 分頁清單。新增分頁在這裡加一行，標籤與切換會自動處理。子類別可覆寫成自己的分頁。
func _build_pages() -> Array[InventoryPage]:
	return [LoadoutPage.new(), ConsumablesPage.new(), StoryItemsPage.new(), StatusPage.new()]


func _create_pages() -> void:
	var pages := _build_pages()
	for i in pages.size():
		var button := _make_tab_button(i)
		_tabs.add_child(button)
		_tab_buttons.append(button)
		var page := pages[i]
		page.bind(_context)
		page.set_anchors_preset(Control.PRESET_FULL_RECT)
		page.hint_changed.connect(_on_page_hint.bind(i))
		page.legend_changed.connect(_refresh_legend)
		page.visible = false
		_page_host.add_child(page)
		_pages.append(page)
	_refresh_tab_labels()


func _refresh_tab_labels() -> void:
	for i in _pages.size():
		var button := _tab_buttons[i]
		var selected := i == _current
		var alert := _pages[i].tab_has_alert() and not selected
		button.visible = _page_open(i)
		button.text = _pages[i].tab_title() + (" *" if alert else "")
		button.tooltip_text = _pages[i].tab_tooltip()
		button.add_theme_color_override(&"font_color", UiStyle.color(&"ink" if selected else &"accent" if alert else &"muted"))


## 選到的分類下面那條線：滑過去。
func _place_underline() -> void:
	var tab := _tab_buttons[_current]
	var to := Rect2(_tabs.position + tab.position + Vector2(0, tab.size.y + 1.0), Vector2(tab.size.x, UNDERLINE))
	_underline.visible = _tab_buttons.any(func(button: Button) -> bool: return button.visible and button != tab)
	if Settings.get_reduce_ui_motion() or _underline.size.x < 1.0 or not _is_open:
		_underline.position = to.position
		_underline.size = to.size
		return
	var tween := create_tween().set_parallel(true)
	UiStyle.ease_tween(tween.tween_property(_underline, "position", to.position, UiStyle.duration("move")), &"out")
	UiStyle.ease_tween(tween.tween_property(_underline, "size", to.size, UiStyle.duration("move")), &"out")


func _show_page(index: int, animate: bool) -> void:
	var page := _pages[index]
	_refresh_legend.call_deferred()  # 換頁後這一頁的額外按鍵項目跟著換
	for other in _pages:
		other.visible = other == page
	var full := page.full_screen()
	_page_host.position = Vector2.ZERO if full else PAGE_AREA.position
	_page_host.size = Vector2(640, 360) if full else PAGE_AREA.size
	_title.visible = not full and _pages.size() > 1  # 只有一頁時大字已經是同一句
	_credits.visible = not full
	_credits_name.visible = not full
	page.page_shown(animate)
	if _page_tween != null and _page_tween.is_valid():
		_page_tween.kill()
	page.position = Vector2.ZERO
	page.modulate.a = 1.0
	if animate and not full and not Settings.get_reduce_ui_motion():
		page.position.x = PAGE_SLIDE
		page.modulate.a = 0.0
		_page_tween = create_tween().set_parallel(true)
		var slide := UiStyle.duration("enter")
		UiStyle.ease_tween(_page_tween.tween_property(page, "position:x", 0.0, slide), &"out")
		_page_tween.tween_property(page, "modulate:a", 1.0, slide)
	_show_hint(page.current_hint())


# ---------------------------------------------------------------------------
# 說明列與訊息
# ---------------------------------------------------------------------------

func _on_page_hint(text: String, page_index: int) -> void:
	if page_index == _current and _message_left <= 0.0:
		_show_hint(text)


func _show_hint(text: String) -> void:
	_hint_label.text = text
	_hint_label.add_theme_color_override(&"font_color", UiStyle.color(&"ink"))


func _show_message(text: String, is_warning: bool) -> void:
	_hint_label.text = text
	_hint_label.add_theme_color_override(&"font_color", UiStyle.color(&"danger" if is_warning else &"accent"))
	_message_left = MESSAGE_TIME
	_refresh_tab_labels()


# ---------------------------------------------------------------------------
# 開關動畫
# ---------------------------------------------------------------------------

## 信用點改變時數字滾動到新的值（「減少動態」時直接顯示）。
func _on_credits_changed(credits_now: int, delta: int) -> void:
	if not _is_open:
		return
	_refresh_credits()
	if delta != 0:
		UiMotion.count_up(_credits, credits_now - delta, credits_now, CREDITS_ROLL, CREDITS_FORMAT)


func _refresh_credits() -> void:
	if _is_open:
		_credits_name.text = Labels.get_text(&"credits")
		_credits.text = CREDITS_FORMAT % Progression.credits
		_credits.tooltip_text = Labels.get_text(&"credits_help")


## 關閉時停用所有子節點的處理，背包不佔 CPU。
func _set_open_state(open_state: bool) -> void:
	_root.visible = open_state
	_root.process_mode = Node.PROCESS_MODE_ALWAYS if open_state else Node.PROCESS_MODE_DISABLED
	set_process(open_state)


func _play_open_animation() -> void:
	_kill_open_tween()
	_root.modulate.a = 1.0
	if UiFx.on():
		UiFx.power_on(_root)
		UiFx.roll(_credits)
		return
	if Settings.get_reduce_ui_motion():
		return
	_root.modulate.a = 0.0
	_open_tween = create_tween()
	UiStyle.ease_tween(_open_tween.tween_property(_root, "modulate:a", 1.0, UiStyle.duration("enter")), &"out")


func _play_close_animation() -> void:
	_kill_open_tween()
	if Settings.get_reduce_ui_motion():
		_set_open_state(false)
		return
	_open_tween = create_tween()
	UiStyle.ease_tween(_open_tween.tween_property(_root, "modulate:a", 0.0, UiStyle.duration("exit")), &"in")
	_open_tween.tween_callback(func() -> void:
		if not _is_open:
			_set_open_state(false))


func _kill_open_tween() -> void:
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
