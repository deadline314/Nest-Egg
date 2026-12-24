class_name Hud
extends CanvasLayer
## 遊戲 HUD：數值透過 EventBus 更新；操作 cue 只持有同關卡 owner 的 WeakRef。
## 滑鼠移到各區塊上會顯示一句重點說明（tooltip）。
## 生命、護盾、彈藥改由動態元件顯示（跟著角色與準星），見 design/05-dynamic-hud。

## 武器欄最後一列的底邊、消耗品那一行在武器欄上方多高（畫面座標）。
const WEAPON_BAR_BOTTOM := 348.0
const ITEMS_ABOVE_BAR := 16.0
const TOAST_TIME := 2.2
## 整頁選單打開時由 SceneBackdrop 收起。
const GROUP := &"hud"
## 公告橫幅（區域挑戰、檢查點、警告）平常的位置；通訊框同時在畫面上而且會疊到時，橫幅排到通訊框下方（NE-505）。
const TOAST_HOME := Vector2(220, 112)
const TOAST_GAP := 4.0
## 橫幅要讓開走過來的人時，上下移動的速度（像素／秒）。
const TOAST_DODGE_SPEED := 240.0
const CONTROLS_HINT_TIME := 5.0
const HUD_TEXT := {
	"zh": {
		"quick_controls": "{pause} 開啟操作說明",
		"vehicle_gauge": "機甲",
		"full_controls": "移動 {move_left}/{move_right}　跳 {jump}　射擊 {shoot}　格擋 {block}　衝刺 {dash}　近戰／終結 {melee}　換彈 {reload}　換武器 {weapon_next}/1～4　互動 {interact}　背包 {inventory}　暫停 {pause}",
		 "lives": "剩 %d 條命", "lives_help": "命用完要從這一區開頭重來",
		"items_help": "{inventory} 背包",
		"quick_item_help": "{use_item} 使用",
		"cyber_help": "充滿後按 {ability}。",
	},
	"ja": {
		"quick_controls": "{pause} 操作説明を開く",
		"vehicle_gauge": "機体",
		"full_controls": "移動 {move_left}/{move_right}　ジャンプ {jump}　射撃 {shoot}　ガード {block}　ダッシュ {dash}　近接／とどめ {melee}　リロード {reload}　武器切替 {weapon_next}/1～4　調べる {interact}　所持品 {inventory}　ポーズ {pause}",
		 "lives": "残機 ×%d", "lives_help": "残機がなくなると、エリアの最初からやり直しです",
		"items_help": "{inventory} 所持品",
		"quick_item_help": "{use_item} 使う",
		"cyber_help": "溜まったら {ability} を押す。",
	},
	"en": {
		"quick_controls": "{pause} Show controls",
		"vehicle_gauge": "Mech",
		"full_controls": "Move {move_left}/{move_right}　Jump {jump}　Shoot {shoot}　Block {block}　Dash {dash}　Melee / Finish {melee}　Reload {reload}　Switch weapon {weapon_next}/1～4　Interact {interact}　Bag {inventory}　Pause {pause}",
		 "lives": "Lives ×%d", "lives_help": "When you run out, you start this area over",
		"items_help": "{inventory} Bag",
		"quick_item_help": "{use_item} Use",
		"cyber_help": "Press {ability} when it's full.",
	},
}
## 按住與連按的規則（NE-229），一行一件事；設定的「按鍵」「手把」分頁顯示，按鍵名稱跟著目前裝置與改鍵。
## 放開跳躍會截短跳躍，射擊與格擋能持續按住，近戰與衝刺有輸入緩衝（data/feel/input.json）。
const HOLD_RULES: Array[String] = [
	"按住 {jump} 跳得更高。",
	"按住 {move_down}，用 {move_left}/{move_right} 蹲行。",
	"按住 {shoot} 連射，按住 {block} 擋住正面。",
	"連按 {melee} 接下一招。",
]

const HOLD_RULE_TRANSLATIONS := {
	"ja": [
		"{jump} を長く押すと、高く跳べます。",
		"{move_down} を押したまま {move_left}/{move_right} で、しゃがんで歩きます。",
		"{shoot} を押し続けると連射、{block} を押し続けると正面をガード。",
		"{melee} を続けて押すと、次の技が出ます。",
	],
	"en": [
		"Hold {jump} to jump higher.",
		"Hold {move_down} and use {move_left}/{move_right} to crouch-walk.",
		"Hold {shoot} to keep shooting. Hold {block} to block the front.",
		"Keep pressing {melee} for the next move.",
	],
}

var instruments: HudInstruments
var vitals_tag: VitalsTag
var crosshair: Crosshair
var ammo_ring: AmmoRing
var ammo_tray: AmmoTray
var _gauges: _Gauges
var weapon_bar: WeaponBar
var hover_guard: BackgroundHoverGuard
var pickup_feed: PickupFeed
var _items_label: Label
var _lives_label: Label
var _timer_label: Label
var credits_tag: CreditsTag
var cyber_gauge: CyberGauge
var boss_bar: BossBar
var toast_banner: UiBanner
var quest_guidance: QuestGuidance
var _controls: Label
var _controls_card: PanelContainer
var _controls_read_time := CONTROLS_HINT_TIME
var _controls_dismissing := false
var _controls_framed := false
var _framing_edge_root: Control
var _items_template := ""
var _hint_template := ""
var _hint_owner: WeakRef
var _hint_cleanup: Callable
var _hint_token := 0
var _hint_tween: Tween
var _hint_expired := false
var _hint_row: HBoxContainer
var _hint_caps: Array[Control] = []
## 資訊減法（NE-510）：數值類元素各自一層淡出容器與一份顯示規則；精簡模式下只在改變後出現（HudRules）。
## [規則欄位, 淡出容器, HudPresence]
var _fades: Array[Array] = []
## 還在等的橫幅文字，與橫幅目前該在的高度（NE-591）。
var _notices := NoticeQueue.new()
## 通知的來源與接收的函式；進出場景樹時一起接上、斷開。
var _notice_links: Array[Array] = [
	[EventBus.toast_requested, show_toast],
	[EventBus.challenge_notice_requested, show_toast.bind(TextTraffic.Voice.CHALLENGE)],
	[EventBus.pickup_notice_requested, _show_pickup_notice],
	[EventBus.toast_dismiss_requested, _dismiss_toast],
]
var _toast_y := TOAST_HOME.y
var _toast_obstacles: Array[Rect2] = []
var _loadout_signature := ""
var _item_total := -1
## 操作說明卡「每個存檔只出現一次」的記號。
const CONTROLS_CARD_TAUGHT := "controls_card"
const INVENTORY_HINT := "inventory_first_document"
const HINT_ACTIONS := ["move_left", "move_right", "move_down", "jump", "shoot", "block", "dash", "melee", "reload", "interact", "inventory", "pause", "use_item", "ability", "weapon_next", "weapon_prev"]



func _ready() -> void:
	add_to_group(GROUP)
	layer = UiLayers.HUD
	var root := UiKit.full_rect_root(self)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 暫停頁、交談與通訊出現時，背景說明不能蓋住講者、正文或選單。
	hover_guard = BackgroundHoverGuard.new(root)
	root.add_child(hover_guard)
	quest_guidance = QuestGuidance.new()
	root.add_child(quest_guidance)

	_gauges = _Gauges.new()
	_gauges.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gauges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_gauges)

	_lives_label = UiKit.label("", 10, UiStyle.color(&"muted"))
	_lives_label.position = Vector2(12, 6)
	_lives_label.mouse_filter = Control.MOUSE_FILTER_PASS
	root.add_child(_lives_label)

	weapon_bar = WeaponBar.new()
	# 往下貼齊底邊留白（最後一列到 348）：主角站在地面時腳邊和武器欄之間留出空隙（NE-264）。
	# 格數來自資料（NE-433），往上長；消耗品那一行跟著排在武器欄上方。
	weapon_bar.position = Vector2(12, WEAPON_BAR_BOTTOM - WeaponBar.height_for(Loadout.slot_limit()))
	root.add_child(weapon_bar)

	vitals_tag = VitalsTag.new()
	root.add_child(vitals_tag)
	_items_label = UiKit.label("", 10, UiStyle.color(&"muted"))
	_items_label.position = Vector2(12, weapon_bar.position.y - ITEMS_ABOVE_BAR)
	_items_label.mouse_filter = Control.MOUSE_FILTER_PASS
	root.add_child(_items_label)
	# 拾取紀錄在右上角信用點下方：角色常站的左下與中央都不擋。
	pickup_feed = PickupFeed.new()
	pickup_feed.position = Vector2(330, 40)
	pickup_feed.size = Vector2(300, 72)
	root.add_child(pickup_feed)

	crosshair = Crosshair.new()
	add_child(crosshair)
	ammo_ring = AmmoRing.new()
	add_child(ammo_ring)
	ammo_tray = AmmoTray.new()
	add_child(ammo_tray)

	_timer_label = UiKit.pixel("00:00.00", 12, UiStyle.color(&"muted"), HORIZONTAL_ALIGNMENT_RIGHT)
	_timer_label.position = Vector2(528, 8)
	_timer_label.size = Vector2(100, 16)
	root.add_child(_timer_label)

	credits_tag = CreditsTag.new()
	credits_tag.position = Vector2(518, 22)
	root.add_child(credits_tag)

	cyber_gauge = CyberGauge.new()
	cyber_gauge.position = Vector2(508, 40)
	cyber_gauge.visible = false
	cyber_gauge.mouse_filter = Control.MOUSE_FILTER_PASS
	root.add_child(cyber_gauge)

	boss_bar = BossBar.new()
	boss_bar.position = Vector2((640.0 - BossBar.SIZE.x) * 0.5, 8)
	root.add_child(boss_bar)

	toast_banner = UiBanner.new()
	toast_banner.position = TOAST_HOME
	toast_banner.center_x = 320.0
	toast_banner.gave_way.connect(_on_banner_gave_way)
	root.add_child(toast_banner)

	_controls_card = PanelContainer.new()
	_controls_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_controls_card)
	_controls_card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_controls_card.offset_left = -252
	_controls_card.offset_right = -12
	_controls_card.offset_top = -34
	_controls_card.offset_bottom = -12
	_controls_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_controls_card.add_theme_stylebox_override(&"panel", UiStyle.shade_box(-1.0, Vector4(8, 4, 8, 4)))
	_hint_template = _hud_text("quick_controls")
	_controls = UiKit.label(quick_controls_hint(), UiKit.FS_BODY, UiStyle.color(&"ink"))
	_controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_row = HBoxContainer.new()
	_hint_row.add_theme_constant_override(&"separation", 6)
	_hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls_card.add_child(_hint_row)
	_controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_row.add_child(_controls)
	_refresh_controls()
	_controls.minimum_size_changed.connect(_layout_controls)
	root.resized.connect(_layout_controls)

	# 整個edge元件一起隱藏，避免黑邊切半行；子元件原有visible/值/動畫不變。
	_framing_edge_root = UiKit.full_rect_root(root)
	_framing_edge_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for item: Control in [_lives_label, _timer_label, credits_tag, cyber_gauge, boss_bar, weapon_bar]:
		item.reparent(_framing_edge_root, false)
	_add_fade("timer", _timer_label)
	_apply_layout()
	_add_fade("credits", credits_tag)
	_add_fade("lives", _lives_label)
	_add_fade("items", _items_label)
	_add_fade("weapons", weapon_bar)
	# Fixed status controls keep their complete slots clear for world reading.
	for item: Control in [_lives_label, _timer_label, credits_tag, cyber_gauge, boss_bar, weapon_bar, _items_label, _controls_card]:
		PromptLayout.add_obstacle(item, _fixed_reading_rect.bind(item))
	EventBus.player_loadout_changed.connect(_on_loadout_changed)
	GameplayLock.started.connect(_controls_card.hide)
	Story.framing.safe_rect_changed.connect(_on_framing_safe_rect)
	_on_framing_safe_rect(Story.framing.safe_rect())
	EventBus.player_consumables_changed.connect(_on_consumables_changed)
	EventBus.vehicle_mounted.connect(_on_vehicle_mounted)
	EventBus.vehicle_dismounted.connect(_on_vehicle_dismounted)
	EventBus.vehicle_health_changed.connect(_on_vehicle_health_changed)
	EventBus.boss_started.connect(_on_boss_started)
	EventBus.boss_phase_marks_changed.connect(boss_bar.set_phase_marks)
	EventBus.boss_health_changed.connect(_on_boss_health_changed)
	EventBus.boss_defeated.connect(_on_boss_defeated)
	EventBus.boss_bar_closed.connect(_on_boss_defeated)
	HudRules.boss_fight = false
	EventBus.boss_cells_changed.connect(boss_bar.set_cells)
	EventBus.boss_bar_set_aside.connect(boss_bar.set_aside)
	EventBus.weapon_acquired.connect(weapon_bar.announce)
	EventBus.lives_changed.connect(_on_lives_changed)
	# 剛打中敵人、剛受傷也算交戰（HudRules.hud_combat），非戰鬥資訊先讓位。
	EventBus.hit_confirmed.connect(func(_at: Vector2, _killed: bool) -> void: HudRules.note_combat())
	EventBus.player_health_changed.connect(_note_damage)
	StoryItems.acquired.connect(_on_story_item_acquired)
	InputBindings.bindings_changed.connect(_refresh_controls)
	EventBus.player_cyber_changed.connect(_on_cyber_changed)
	Progression.credits_changed.connect(_on_credits_changed)
	_on_credits_changed(Progression.credits, 0)
	_on_lives_changed(GameState.lives_left)
	var level := get_parent() as Level
	# 真入區／重生／續玩不重播開場說明；新機關 cue 仍可隨時取得。
	if level != null and (level._entry_portal != &"" or level._from_checkpoint or not level._resume.is_empty()):
		_hint_expired = true
		_controls_card.hide()
	elif HudRules.taught(_teach_id(_hint_template)):
		# 同一件事只教一次（NE-510）：這個存檔已經看過「開啟操作說明」，新的一段不再出現。
		_hint_expired = true
		_controls_card.hide()


var _last_health := -1


func _note_damage(current: int, _maximum: int) -> void:
	if _last_health >= 0 and current < _last_health:
		HudRules.note_combat()
	_last_health = current


## 「同一件事」的記號：開場的操作說明卡是固定的一件，其餘情境提示用原文模板（不分按鍵綁定與語言之外的差別）。
func _teach_id(template: String) -> String:
	return CONTROLS_CARD_TAUGHT if template == _hud_text("quick_controls") else "hint/%d" % hash(template)


## 角落儀表（NE-512）：生命左上、武器與彈藥右下、任務與通知右上。舊的主角身旁讀數與左下武器欄留在場上（事件、避讓與測試照常），
## 只是看不見；新武器的操作提示改進右上的拾取紀錄。版面由 data/ui/hud_rules.json 的 hud_layout 決定。
func _apply_layout() -> void:
	if not HudRules.corner_layout():
		return
	instruments = HudInstruments.new()
	_framing_edge_root.add_child(instruments)
	_framing_edge_root.move_child(instruments, 0)
	# 每個角落各登記一塊（合成一塊會從左上橫跨到右下、蓋滿整個畫面，世界提示就沒地方放）。
	for corner in HudInstruments.CORNERS:
		var owner := Node.new()
		owner.name = "Obstacle_" + corner
		instruments.add_child(owner)
		PromptLayout.add_obstacle(owner, _instrument_rect.bind(corner))
	for legacy: CanvasItem in [vitals_tag, ammo_tray]:
		legacy.visible = false  # 藏起來不畫（透明度 0 仍會每格繪製）；事件與數值照常更新
	_lives_label.position = Vector2(HudInstruments.MARGIN, 50)
	_layout_controls()
	EventBus.weapon_acquired.connect(func(_slot: int, hint: String) -> void:
		if not hint.is_empty():
			_show_pickup_notice(InputBindings.format(hint)))
	# 任務列與通知搬到右上：任務列貼右緣，信用點與拾取紀錄排在它下面。
	quest_guidance.place_top_right()
	credits_tag.position = Vector2(640.0 - HudInstruments.MARGIN - CreditsTag.SIZE.x, 62)
	pickup_feed.position = Vector2(640.0 - HudInstruments.MARGIN - pickup_feed.size.x, 82)
	_timer_label.position = Vector2(270, 8)


func _instrument_rect(corner: String) -> Rect2:
	if instruments == null or not instruments.is_visible_in_tree():
		return Rect2()
	var rect: Rect2 = instruments.occupied_rects().get(corner, Rect2())
	if not rect.has_area():
		return Rect2()
	return get_viewport().get_canvas_transform().affine_inverse() * instruments.get_global_transform_with_canvas() * rect


## 把一個固定元素包進自己的淡出容器（不動元素本身的 modulate，元素自己的讓位淡出照常）。
func _add_fade(key: String, control: Control) -> void:
	var holder := Control.new()
	holder.name = "Fade_" + key
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	control.get_parent().add_child(holder)
	control.reparent(holder, false)
	var presence := HudPresence.new()
	presence.idle_alpha = 0.0
	presence.linger = HudRules.timing("on_change_seconds")
	presence.fade_out_speed = 2.5
	_fades.append([key, holder, presence])


## 數值有變動：這個元素短暫出現（精簡模式）。
func _poke(key: String) -> void:
	for fade: Array in _fades:
		if fade[0] == key:
			(fade[2] as HudPresence).poke()


## 這一格每個淡出容器的透明度：完整模式常駐；精簡模式只在變動後出現，戰鬥中非戰鬥資訊不出現。
func _update_fades(delta: float) -> void:
	var combat := HudRules.hud_combat()
	for fade: Array in _fades:
		var key: String = fade[0]
		var holder: Control = fade[1]
		if key == "weapons" and instruments != null:
			holder.modulate.a = 0.0  # 角落版面：武器與欄位在右下的儀表裡
			continue
		var presence: HudPresence = fade[2]
		var shown: Variant = HudRules.value(key)
		var always: bool = (shown is bool and shown) or (shown is String and shown == "always")
		var hidden: bool = (shown is bool and not shown) or (combat and key in ["credits", "lives", "items"] and not always)
		holder.modulate.a = presence.update(delta, false, not always, hidden)


## 畫面普查用：固定在畫面邊緣的元素 [id, 控制項, 類別, 字]。
func census_items() -> Array:
	return [
		["timer", _timer_label, "readout", _timer_label.text],
		["credits", credits_tag, "readout", ""],
		["lives", _lives_label, "text", _lives_label.text],
		["items", _items_label, "text", _items_label.text],
		["weapons", weapon_bar, "icon", ""],
		["cyber", cyber_gauge, "icon", ""],
		["controls_card", _controls_card, "text", _controls.text],
		["boss_bar", boss_bar, "readout", ""],
	]


## Reserve the full slot, including a boss bar expanding from its center.
func _fixed_reading_rect(control: Control) -> Rect2:
	if not control.is_visible_in_tree() or control.modulate.a <= 0.01 or (control is Label and (control as Label).text.is_empty()):
		return Rect2()
	var parent := control.get_parent() as CanvasItem
	if parent == null:
		return Rect2()
	var to_world := get_viewport().get_canvas_transform().affine_inverse() * parent.get_global_transform_with_canvas()
	return to_world * Rect2(control.position, control.size.max(control.get_minimum_size()))


func _refresh_controls() -> void:
	_render_hint()
	_layout_controls()
	_refresh_items()
	cyber_gauge.tooltip_text = InputBindings.format(_hud_text("cyber_help"))


func _refresh_items() -> void:
	_items_label.text = InputBindings.format(_items_template)
	_items_label.visible = not _items_template.is_empty()
	var help_key := "quick_item_help" if _items_template.contains("{use_item}") else "items_help"
	_items_label.tooltip_text = InputBindings.format(_hud_text(help_key))


func _layout_controls() -> void:
	var width := 0.0
	var font := _controls.get_theme_font(&"font")
	var font_size := _controls.get_theme_font_size(&"font_size")
	for line in _controls.text.split("\n"):
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	for cap in _hint_caps:
		width += cap.get_combined_minimum_size().x + 6.0
	var available := maxf(64.0, minf(280.0, get_viewport().get_visible_rect().size.x - 164.0))
	if instruments != null:
		# 角落版面：右下是武器儀表，操作提示改貼左下角。
		_controls_card.anchor_left = 0.0
		_controls_card.anchor_right = 0.0
		_controls_card.offset_left = 12.0
		_controls_card.offset_right = 12.0 + minf(ceilf(width + 16.0), available)
		return
	var left := -minf(ceilf(width + 16.0), available) - 12.0
	if not is_equal_approx(_controls_card.offset_left, left):
		_controls_card.offset_left = left


func _dismiss_controls() -> void:
	_controls_dismissing = true
	if Settings.get_reduce_ui_motion():
		_controls_card.modulate.a = 0.0
		_controls_card.hide()
	else:
		_hint_tween = create_tween()
		_hint_tween.tween_property(_controls_card, "modulate:a", 0.0, UiStyle.duration("emphasis"))


static func controls_hint() -> String:
	return InputBindings.format(_controls_template())


## 操作清單拆成一項一項的「動詞、按鍵」；先拆再換成按鍵名稱，「Left click」這種有空格的名稱才不會被切開。
static func controls_items() -> Array[PackedStringArray]:
	var result: Array[PackedStringArray] = []
	for item in _controls_template().split("　", false):
		var cut := item.rfind(" ")
		result.append(PackedStringArray([item.left(cut), InputBindings.format(item.substr(cut + 1))]))
	return result


static func _controls_template() -> String:
	var template := "　".join(Array(_hud_text("full_controls").split("　", false)).filter(Unlocks.knows))
	return template.replace("/1～4", "") if InputBindings.using_gamepad else template


## 按住與連按的規則，已換成目前裝置的按鍵名稱。
static func hold_rules() -> String:
	var lines := PackedStringArray()
	for rule: String in HOLD_RULE_TRANSLATIONS.get(Story.language, HOLD_RULES):
		if Unlocks.knows(rule):
			lines.append(InputBindings.format(rule))
	return "\n".join(lines)


## 完整清單在暫停頁；預設只提示如何重看，不推定玩家完成了教學。
static func quick_controls_hint() -> String:
	return InputBindings.format(_hud_text("quick_controls"))


static func _hud_text(key: String) -> String:
	return HUD_TEXT.get(Story.language, HUD_TEXT[StoryLocale.SOURCE_LANGUAGE])[key]


## Runtime-only：真機關判定適用情境後呼叫。HUD 不判定成功、不保存教學進度。
## owner 必須位於同關卡子樹。離開觸發區／成功時 caller clear(token)。
## 至多兩種動作；過期只是收起提示，不能當成完成教學。
func show_context_hint(owner: Node, template: String, seconds := 8.0) -> int:
	if not is_instance_valid(owner) or not owner.is_inside_tree() or owner.is_queued_for_deletion():
		return 0
	var level := get_parent() as Level
	if level == null or owner == self or not level.is_ancestor_of(owner) or not _valid_hint(template, seconds):
		return 0
	# 同一句操作提示每個存檔只教一次（NE-510）；完整模式每次都出現。
	if HudRules.taught(_teach_id(template)):
		return 0
	_detach_hint_owner()
	_hint_token += 1
	_hint_owner = weakref(owner)
	_hint_cleanup = clear_context_hint.bind(_hint_token)
	owner.tree_exiting.connect(_hint_cleanup, CONNECT_ONE_SHOT)
	_hint_template = template
	_controls_read_time = seconds
	_controls_dismissing = false
	_hint_expired = false
	if _hint_tween != null and _hint_tween.is_valid():
		_hint_tween.kill()
	_controls_card.modulate.a = 1.0
	_refresh_controls()
	return _hint_token


static func _valid_hint(template: String, seconds: float) -> bool:
	if not is_finite(seconds) or seconds <= 0.0 or seconds > 15.0 or template.length() > 96 or template.strip_edges().is_empty() or template.contains("\n") or template.contains("\r"):
		return false
	var actions: Dictionary = {}
	var remainder := template
	var matches := RegEx.create_from_string("\\{([a-z_0-9]+)\\}").search_all(template)
	if matches.is_empty() or matches.size() > 2:
		return false
	# Keycaps precede the instruction visually. Accept a complete plain instruction
	# with only whitespace-separated trailing tokens, never embedded fragments.
	var instruction := template.substr(0, matches[0].get_start()).strip_edges()
	if instruction.is_empty():
		return false
	var tail := template.substr(matches[0].get_start())
	for found in matches:
		var action := found.get_string(1)
		if action not in HINT_ACTIONS:
			return false
		actions[action] = true
		remainder = remainder.replace(found.get_string(), "")
		tail = tail.replace(found.get_string(), "")
	return tail.strip_edges().is_empty() and not remainder.contains("{") and not remainder.contains("}")


func clear_context_hint(token: int) -> void:
	if token != _hint_token or _hint_owner == null:
		return
	_detach_hint_owner()
	_hint_expired = true
	_controls_card.hide()


func _detach_hint_owner() -> void:
	var owner: Node = _hint_owner.get_ref() as Node if _hint_owner != null else null
	if is_instance_valid(owner) and owner.tree_exiting.is_connected(_hint_cleanup):
		owner.tree_exiting.disconnect(_hint_cleanup)
	_hint_owner = null


func _render_hint() -> void:
	# 只在 cue／綁定變更時建立至多兩個按鍵，沒有每影格字串掃描／節點配置。
	for cap in _hint_caps:
		_hint_row.remove_child(cap)
		cap.queue_free()
	_hint_caps.clear()
	var instruction := _hint_template
	var shown: Dictionary = {}
	for found in RegEx.create_from_string("\\{([a-z_0-9]+)\\}").search_all(_hint_template):
		var action := StringName(found.get_string(1))
		instruction = instruction.replace(found.get_string(), "")
		if shown.has(action):
			continue
		shown[action] = true
		var cap := Keycap.node(InputBindings.primary_label(action))
		_hint_row.add_child(cap)
		_hint_row.move_child(cap, _hint_caps.size())
		_hint_caps.append(cap)
	_controls.text = instruction.strip_edges()


## 通知只在 HUD 在場景樹裡時接收：換區時舊的 HUD 已經拿下來，但還活著，這時的公告由新的 HUD 顯示。
func _enter_tree() -> void:
	for link in _notice_links:
		(link[0] as Signal).connect(link[1])


func _exit_tree() -> void:
	HudRules.boss_fight = false
	_detach_hint_owner()
	for link in _notice_links:
		(link[0] as Signal).disconnect(link[1])
	_notices.clear()


func _on_framing_safe_rect(rect: Rect2) -> void:
	_controls_framed = rect.position.y > 0.01
	_framing_edge_root.visible = not _controls_framed and not Story.is_cinematic_active()
	if _controls_framed:
		_controls_card.hide()


func _notification(what: int) -> void:
	# 暫停後 HUD 不再跑 _process：操作邀請卡要在暫停當下收起，恢復後由 _process 依情境重新判斷。
	if what == NOTIFICATION_PAUSED and _controls_card != null:
		_controls_card.visible = false


func _process(delta: float) -> void:
	_update_fades(delta)
	if (_timer_label.get_parent() as CanvasItem).modulate.a > 0.0:  # 看不見時不換字：每換一次都要重新挑字型、排版
		_timer_label.text = UiKit.format_time(GameState.run_time)
	_update_toast(delta)
	# Object reading has no black bars, but still owns a modal's header and skip key.
	_framing_edge_root.visible = not _controls_framed and not Story.is_cinematic_active()
	if _hint_owner != null:
		var owner: Node = _hint_owner.get_ref() as Node
		if not is_instance_valid(owner) or not owner.is_inside_tree() or owner.is_queued_for_deletion() or not get_parent().is_ancestor_of(owner):
			clear_context_hint(_hint_token)
	var level := get_parent() as Level
	var dead := level != null and (level.died or (is_instance_valid(level.player) and level.player.is_dead()))
	if _controls_card.modulate.a > 0.0:
		var notice_uses_pause := _hint_template.contains("{pause}") and DialogueLayer.radio_visible(true)
		_controls_card.visible = not _hint_expired and not dead and not get_tree().paused and not Story.is_cinematic_active() and not GameplayLock.is_locked() and not _controls_framed and not HudRules.hud_combat() and not toast_banner.is_showing() and not notice_uses_pause and not _is_watching(level) and TextTraffic.speaker() == 0 and not PromptLayout.any_showing()
		if _controls_card.visible:
			HudRules.mark_taught(_teach_id(_hint_template))
		if _controls_card.visible and not _controls_dismissing:
			_controls_read_time -= delta
			if _controls_read_time <= 0.0:
				_dismiss_controls()


## 取得類放進左上角的拾取紀錄（不擋戰鬥畫面）；檢查點、警告與其他提示用畫面中央的橫幅。
## 公告馬上出；區域挑戰排隊等畫面靜下來（NoticeQueue，NE-591）。
func show_toast(text: String, voice: int = TextTraffic.Voice.ANNOUNCE) -> void:
	var kind := _toast_kind(text)
	if kind == UiBanner.Kind.ITEM:
		_show_pickup_notice(text)
		return
	if voice != TextTraffic.Voice.ANNOUNCE:
		_notices.add(text, voice)
		return
	if toast_banner.is_speaking():
		_on_banner_gave_way(toast_banner.shown_text(), toast_banner.voice)
	if TextTraffic.claim(toast_banner, voice):
		_display_toast(text, voice)
	else:
		TextTraffic.release(toast_banner)
		_notices.add(text, voice)


func _display_toast(text: String, voice: int) -> void:
	toast_banner.show_text(text, _toast_kind(text), TOAST_TIME, voice)
	_toast_y = _free_toast_row()
	toast_banner.position.y = _toast_y


## 還沒讀完就被蓋掉的區域挑戰，等一下再出一次；公告過了就過了。
func _on_banner_gave_way(text: String, voice: int) -> void:
	if voice == TextTraffic.Voice.CHALLENGE:
		_notices.add(text, voice)


func _dismiss_toast(text: String) -> void:
	_notices.remove(text)
	toast_banner.dismiss_text(text)


func _update_toast(delta: float) -> void:
	if not _notices.is_empty():
		var entry := _notices.next(delta)
		if not entry.is_empty():
			_display_toast(entry["text"], entry["voice"])
	if not toast_banner.is_speaking():
		return
	if _toast_overlap(_toast_y) > 0.0:
		_toast_y = _free_toast_row()
	if toast_banner.position.y != _toast_y:
		toast_banner.position.y = _toast_y if Settings.get_reduce_ui_motion() else move_toward(toast_banner.position.y, _toast_y, TOAST_DODGE_SPEED * delta)


## 第一個不蓋住人物、氣泡、通訊框與角落儀表的高度；固定的幾格都有東西時，
## 改停在擋路的東西正上方（用當下的頭頂位置算），再不行才挑蓋住最少的。
func _free_toast_row() -> float:
	var rows := HudRules.banner_rows().duplicate()
	var radio := DialogueLayer.radio_rect()
	var below := radio.end.y + TOAST_GAP
	if radio.has_area() and below + toast_banner.size.y <= get_viewport().get_visible_rect().size.y:  # 話說在畫面最底下時，它的下面沒有位置
		rows.insert(1, below)
	var best: float = rows[0]
	var least := INF
	for y: float in rows:
		var covered := _toast_overlap(y)
		if covered < least:
			least = covered
			best = y
	if least <= 0.0:
		return best
	var to_screen := get_viewport().get_canvas_transform()
	for obstacle: Rect2 in _toast_obstacles.duplicate():
		var y := (to_screen * obstacle).position.y - toast_banner.size.y - TOAST_GAP
		var covered := _toast_overlap(y) if y >= TOAST_GAP else INF
		if covered < least:
			least = covered
			best = y
	return best


## 橫幅放在高度 y 時會蓋住多少東西（畫面像素的面積）。準星跟著滑鼠跑，不算。
func _toast_overlap(y: float) -> float:
	var rect := toast_banner.rect_at(y)
	var covered := rect.intersection(DialogueLayer.radio_rect()).get_area()
	PromptLayout.collect_obstacles_except(toast_banner, _toast_obstacles, crosshair)
	var to_screen := get_viewport().get_canvas_transform()
	for obstacle in _toast_obstacles:
		covered += rect.intersection(to_screen * obstacle).get_area()
	return covered


func _is_watching(level: Level) -> bool:
	return level != null and is_instance_valid(level.player) and level.player.is_watching()


func _show_pickup_notice(text: String) -> void:
	if pickup_feed != null:
		pickup_feed.push(text)
	else:
		toast_banner.show_text(text, UiBanner.Kind.ITEM, TOAST_TIME)


static func _toast_kind(text: String) -> UiBanner.Kind:
	if text.begins_with("取得") or text.begins_with("撿到") or text.contains("＋"):
		return UiBanner.Kind.ITEM
	if text.contains("警告") or text.contains("危險") or text.contains("失敗"):
		return UiBanner.Kind.WARNING
	return UiBanner.Kind.INFO


## 第一次拿到文件或錄音：拾取通知後面多一行「去背包看」，同一位玩家只出現一次（NE-510；字在 data/ui/ui_hints.json）。
func _on_story_item_acquired(item: StoryItemData) -> void:
	if item == null or not item.is_collectible() or HudRules.taught(INVENTORY_HINT):
		return
	var text := HudRules.hint_text(INVENTORY_HINT)
	if text.is_empty():
		return
	HudRules.mark_taught(INVENTORY_HINT)
	# 取得的那一行先進拾取紀錄，提示接在它後面。
	_show_pickup_notice.call_deferred(InputBindings.format(text))


func _on_credits_changed(credits: int, delta: int) -> void:
	credits_tag.set_credits(credits, delta)
	if delta != 0:
		_poke("credits")


func _on_cyber_changed(charge: float, ready: bool, ability_name: String, progress: float) -> void:
	cyber_gauge.visible = not ability_name.is_empty()
	cyber_gauge.update_state(charge, ready, ability_name, progress)


func _on_lives_changed(lives: int) -> void:
	if _lives_label.text != "" and _lives_label.text != _hud_text("lives") % lives:
		_poke("lives")
	_lives_label.visible = lives > 0
	_lives_label.text = _hud_text("lives") % lives
	_lives_label.tooltip_text = _hud_text("lives_help")


func _on_loadout_changed(loadout: Loadout) -> void:
	weapon_bar.update_from(loadout)
	# 只在換武器或多了一把槍時出現；每一發子彈的變動由主角身旁的彈帶顯示。
	var signature := str(loadout.active_slot)
	for slot in Loadout.slot_limit():
		var weapon := loadout.weapon_in(slot)
		signature += "/" + (String(weapon.id) if weapon != null else "")
	if signature != _loadout_signature:
		if not _loadout_signature.is_empty():
			_poke("weapons")
			UiCue.fire(&"ui_weapon_switch", self)
		_loadout_signature = signature


func _on_consumables_changed(bag: ConsumableBag) -> void:
	var parts := PackedStringArray()
	var total := 0
	for item in ConsumableBag.catalog():
		total += bag.count(item.id)
	# 撿到時拾取通知已經說了；只在用掉之後短暫出現剩幾個。
	if _item_total >= 0 and total < _item_total:
		_poke("items")
	_item_total = total
	var quick := bag.quick_use_item()
	for item in ConsumableBag.catalog():
		var count := bag.count(item.id)
		if count > 0:
			parts.append("%s ×%d%s" % [item.display_name_for(Story.language), count, "　{use_item}" if item == quick else ""])
	_items_template = "　".join(parts)
	_refresh_items()


func _on_vehicle_mounted(_vehicle: Node2D) -> void:
	_gauges.vehicle_label = _hud_text("vehicle_gauge")
	_gauges.vehicle_visible = true
	_gauges.queue_redraw()


func _on_vehicle_dismounted() -> void:
	_gauges.vehicle_visible = false
	_gauges.queue_redraw()


func _on_vehicle_health_changed(current: int, maximum: int) -> void:
	_gauges.vehicle_ratio = float(current) / maxf(1.0, float(maximum))
	_gauges.queue_redraw()


func _on_boss_started(display_name: String, max_health: int) -> void:
	HudRules.boss_fight = true
	boss_bar.set_phase_marks(BossBar.DEFAULT_PHASE_MARKS)
	boss_bar.open(display_name, 1.0 if max_health > 0 else 0.0, max_health > 0)


func _on_boss_health_changed(current: int, maximum: int) -> void:
	boss_bar.set_ratio(float(current) / maxf(1.0, float(maximum)))


func _on_boss_defeated() -> void:
	HudRules.boss_fight = false
	boss_bar.close()


## 自繪量表：機甲耐久。
class _Gauges:
	extends Control

	var vehicle_visible := false
	var vehicle_label := ""
	var vehicle_ratio := 1.0

	func _draw() -> void:
		_draw_vehicle_and_boss()

	func _draw_vehicle_and_boss() -> void:
		if vehicle_visible:
			var at := Vector2(HudInstruments.MARGIN, 66)
			UiStyle.shade(self, Rect2(at, Vector2(140, 10)))
			draw_rect(Rect2(at + Vector2(0, 4), Vector2(90, 1)), UiStyle.color(&"line"))
			draw_rect(Rect2(at + Vector2(0, 3), Vector2(90 * vehicle_ratio, 3)), UiStyle.color(&"accent"))
			draw_string(UiKit.font(), at + Vector2(96, 9), vehicle_label, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY, UiStyle.color(&"ink"))
