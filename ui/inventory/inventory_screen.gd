class_name InventoryScreen
extends CanvasLayer
## 背包畫面：Tab／I 開關，開啟時遊戲暫停。分頁（武器與彈藥、改裝、消耗品、義體、劇情道具、角色狀態）
## Q／E 或滑鼠切換，方向鍵或滑鼠選擇，Enter／左鍵確認；每個操作都有一句提示顯示在底部。
## 版面（NE-592）：左邊一排分類，選到的那個是大字；右邊上面是一列一列的項目，下面是選到的那一項。沒有框。
## 版面與輸入在這裡，分頁內容各自獨立（見 InventoryPage）；新增分頁只要在 _create_pages() 加一行。

signal opened
signal closed

const PAGE_SLIDE := 10.0
const MESSAGE_TIME := 2.4
const CREDITS_ROLL := 0.28
const CREDITS_FORMAT := "¥%d"
## 左邊的分類：選到的那個從大到小挑第一個放得下的字級，其他一樣大。
const CATEGORY_AREA := Rect2(32, 26, 176, 230)
const CATEGORY_SIZES: Array[int] = [60, 48, 36]
const CATEGORY_SIZE := 24
const IDLE_ALPHA := 0.55
const TITLE_AT := Vector2(33, 8)
const CREDITS_AT := Vector2(33, 268)
const PAGE_AREA := Rect2(213, 36, 400, 272)
const HINT_AT := Vector2(221, 311)
const LEGEND_AT := Vector2(221, 330)
const FOOTER_WIDTH := 392.0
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
var _tabs: VBoxContainer
var _tab_buttons: Array[Button] = []
## 選到的分類自己一份掃描線材質：切換時一格一格刷出來。
var _sweep: ShaderMaterial
var _sweep_tween: Tween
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
	_build_layout()
	_create_pages()
	InputBindings.bindings_changed.connect(_refresh_legend)
	Progression.credits_changed.connect(_on_credits_changed)
	_set_open_state(false)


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
	if event.is_action_pressed(&"ui_cancel"):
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
	_title.visible = _pages.size() > 1  # 只有一頁時大字已經是同一句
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
	_sweep_in()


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
	_title = UiKit.pixel("", 12, UiStyle.color(&"muted"))
	_title.position = TITLE_AT
	_frame.add_child(_title)
	_sweep = UiStyle.title_material().duplicate()
	_tabs = VBoxContainer.new()
	_tabs.position = CATEGORY_AREA.position
	_tabs.size = CATEGORY_AREA.size
	_tabs.add_theme_constant_override(&"separation", 0)
	_frame.add_child(_tabs)

	var selector := UiSelector.attach(_frame)
	if selector != null:
		selector.pick = func() -> Control: return _pages[_current].selected_control()
	_page_host = Control.new()
	_page_host.position = PAGE_AREA.position
	_page_host.size = PAGE_AREA.size
	_page_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_page_host)

	_credits_name = UiKit.caption("")
	_credits_name.position = CREDITS_AT
	_frame.add_child(_credits_name)
	_credits = UiKit.pixel("", 24, UiStyle.color(&"data"))
	_credits.position = CREDITS_AT + Vector2(0, 11)
	_credits.mouse_filter = Control.MOUSE_FILTER_PASS
	_frame.add_child(_credits)

	_hint_label = UiKit.label("")
	_hint_label.position = HINT_AT
	_hint_label.size = Vector2(FOOTER_WIDTH, 16)
	_hint_label.clip_text = true
	# 放大文字時說明比這一行長：用省略號收尾，不從字的中間切開。
	_hint_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_frame.add_child(_hint_label)
	_legend_label = KeyLegend.new()
	_legend_label.position = LEGEND_AT
	_legend_label.size = Vector2(FOOTER_WIDTH, 16)
	_frame.add_child(_legend_label)


## 一個分類：只有字，不取得焦點（用 Q/E 與滑鼠切換）。
func _make_tab_button(index: int) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		button.add_theme_stylebox_override(state, UiStyle.empty_box())
	for state: StringName in [&"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		button.add_theme_color_override(state, UiStyle.color(&"accent"))
	PixelText.bind(button, CATEGORY_SIZE)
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
	return [WeaponsPage.new(), UpgradesPage.new(), ConsumablesPage.new(), CyberPage.new(), StoryItemsPage.new(), StatusPage.new()]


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
		button.material = _sweep if selected else UiStyle.scan_material()
		button.add_theme_color_override(&"font_color", UiStyle.color(&"accent") if selected or alert else Color(UiStyle.color(&"ink"), IDLE_ALPHA))
		button.set_meta(PixelText.META, _category_size(button.text) if selected else CATEGORY_SIZE)
		PixelText.refit(button)


static func _category_size(text: String) -> int:
	for size in CATEGORY_SIZES:
		if PixelText.width(text, size) <= CATEGORY_AREA.size.x:
			return size
	return CATEGORY_SIZE


## 選到的分類像舊螢幕那樣一格一格刷出來；操作不等它。
func _sweep_in() -> void:
	if _sweep_tween != null and _sweep_tween.is_valid():
		_sweep_tween.kill()
	_sweep.set_shader_parameter(&"reveal", 1.0)
	if UiFx.on():
		UiFx.scramble(_frame, _tab_buttons[_current])
		return
	if Settings.get_reduce_ui_motion():
		return
	_sweep.set_shader_parameter(&"extent", _tab_buttons[_current].get_combined_minimum_size())
	_sweep.set_shader_parameter(&"reveal", 0.0)
	_sweep_tween = create_tween()
	_sweep_tween.tween_method(func(done: float) -> void: _sweep.set_shader_parameter(&"reveal", done), 0.0, 1.0, UiStyle.duration("enter"))


func _show_page(index: int, animate: bool) -> void:
	var page := _pages[index]
	_refresh_legend.call_deferred()  # 換頁後這一頁的額外按鍵項目跟著換
	for other in _pages:
		other.visible = other == page
	page.page_shown(animate)
	if _page_tween != null and _page_tween.is_valid():
		_page_tween.kill()
	page.position = Vector2.ZERO
	page.modulate.a = 1.0
	if animate and not Settings.get_reduce_ui_motion():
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
	_sweep_in()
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
