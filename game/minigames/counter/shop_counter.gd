class_name ShopCounter
extends CounterScreen
## 當舖的櫃台（NE-614）：買、當、贖、改裝、翻帳本都在同一張桌面上，左右看就到。
## 中間：上面一排是老K的（標價的、墊著當票的），下面一排是凜的；桌上擺幾件照背包和當票，成交一次重算一次。
## 右邊：LoadoutPage 的零件躺在墊布上。左邊：帳本。

const Labels := preload("res://ui/inventory/inventory_labels.gd")
const WARES := "res://data/ui/shop_wares.json"
## 每一欄在哪裡：老K賣的、當票。凜自己的排在同一種東西下面。
const STOCK_X: Array[float] = [172.0, 276.0]
const TICKET_X: Array[float] = [410.0, 526.0]
const FAR_Y := 160.0
const NEAR_Y := 282.0
const TAG_BELOW := 15.0
const SHOWN := 3
const MONEY_AT := Vector2(26, 296)
const NOTE_AT := Vector2(26, 316)
const NOTE_FOR := 2.6
const FOLLOW := 20.0
const CARRY := 0.45
const CLOSE_HAND := 0.09
const HAND_SPEED := 1500.0
const REST := 0.8
const CLICK_NEAR := 46.0

var shop: ShopData
var cell: int = Cell.LOOK
var busy := false
var page: LoadoutPage
## 選到哪一堆："buy:id"、"redeem:id"、"pawn:id"。
var _at := ""
## 正在推過去的那一件、從哪裡出發、走到幾成。
var _carried: ShopWare
var _carry_from := Vector2.ZERO
var _carry_at := 0.0
var _piles: Dictionary[String, Array] = {}
var _tags: Dictionary[String, _Tag] = {}
var _papers := Node2D.new()
var _desk := Node2D.new()
var _money: Label
var _note: Label
var _note_left := 0.0
var _context: InventoryContext
var _going := false
static var _looks: Dictionary = {}


static func fits(data: ShopData) -> bool:
	return data != null and data.style == &"counter" and data.pawn and data.workbench


static func item_of(key: String) -> ConsumableData:
	return ConsumableBag.find(StringName(key.get_slice(":", 1)))


func configure_shop(player: Player, data: ShopData) -> void:
	_player = player
	shop = data
	_context = InventoryContext.new(player)
	_context.message.connect(_say)


func _build_counter() -> void:
	add_to_group(ShopScreen.OVERLAY_GROUP)
	_shade_rest = REST
	if _looks.is_empty():
		_looks = RigLibrary.load_json(WARES)
	_build_shop()
	var ledger := LedgerPeek.new()   # 只借它把帳本的行排好
	PayerLedger.fill_in(ledger)
	_book.heading = ledger.heading
	_book.payer = ledger.payer
	_book.lines = ledger.lines
	_book.payers = ledger.payers
	_book.hers = ledger.hers
	_book.old = ledger.lines.size()
	_book_up = maxf(0.0, ledger.lines.size() - LedgerPeek.ROWS_IN_VIEW) * LedgerPeek.ROW
	ledger.free()
	_strip.add_child(_papers)
	_strip.add_child(_desk)
	_stock_desk(false)


func _run() -> void:
	page = LoadoutPage.new()
	page.at_shop = true
	page.on_mat = true
	page.visible = false
	page.bind(_context)
	UiKit.fill_parent(page)
	_view.add_child(page)
	_view.move_child(page, _shade.get_index() + 1)
	page.legend_changed.connect(_refresh_legend)
	_money = UiKit.label("", 13)
	_money.position = MONEY_AT
	_view.add_child(_money)
	_note = UiKit.label("", 10)
	_note.position = NOTE_AT
	_view.add_child(_note)
	_hold_player(true)
	UiKit.set_cursor_visible(true)
	Sfx.play(&"foley_paper", -8.0)
	_hand.pose = CounterHand.Pose.PINCH
	_hand.height = 0.05
	_at = _keys(true)[0] if not _keys(true).is_empty() else ""
	_hand.goal = _touch()
	_hand.come(true)
	create_tween().tween_property(_shade, "modulate:a", REST, BEND_SECONDS)
	_going = true
	await _bend(1.0)
	_going = false
	_describe()


# ---------------------------------------------------------------------------
# 桌上擺什麼
# ---------------------------------------------------------------------------

## 老K那一排或凜那一排，由左到右。
func _keys(far: bool) -> Array[String]:
	var keys: Array[String] = []
	if far:
		for item in shop.stock:
			if item != null and item.price > 0:
				keys.append("buy:%s" % item.id)
		for id in Progression.pawned_ids():
			if ConsumableBag.find(id) != null:
				keys.append("redeem:%s" % id)
	else:
		for item in ConsumableBag.catalog():
			if item.price > 0 and _player.consumables.count(item.id) > 0:
				keys.append("pawn:%s" % item.id)
	return keys


## 這一堆擺幾件。老K那邊擺還帶得下的數量，帶滿了也留一件給人看。
func _count(key: String) -> int:
	var item := item_of(key)
	match key.get_slice(":", 0):
		"buy":
			return clampi(item.max_carry - _player.consumables.count(item.id), 1, SHOWN)
		"redeem":
			return Progression.pawned_count(item.id)
	return _player.consumables.count(item.id)


func _center(key: String) -> Vector2:
	var id := key.get_slice(":", 1)
	if key.begins_with("redeem"):
		return Vector2(TICKET_X[mini(Progression.pawned_ids().find(StringName(id)), TICKET_X.size() - 1)], FAR_Y)
	var column := maxi(0, shop.stock.find_custom(func(item: ConsumableData) -> bool: return String(item.id) == id))
	return Vector2(STOCK_X[mini(column, STOCK_X.size() - 1)], FAR_Y if key.begins_with("buy") else NEAR_Y)


func _spot(key: String, index: int, of: int) -> Vector2:
	var step := float(_look(item_of(key))["step"])
	step = minf(step, (26.0 if key.begins_with("redeem") else 74.0) / maxf(1.0, of))   # 當票只有右半張放東西
	return _center(key) + Vector2((index - (of - 1) * 0.5) * step, 0.0)


func _look(item: ConsumableData) -> Dictionary:
	return _looks.get(String(item.id), _looks["_other"])


## 照背包和當票把桌面排好；多的收走，少的補上，留著的滑到新位置。
func _stock_desk(animate := true) -> void:
	var wanted := _keys(true) + _keys(false)
	for key: String in _piles.keys() + _tags.keys():
		if key not in wanted:
			for ware: ShopWare in _piles.get(key, []):
				ware.queue_free()
			_piles.erase(key)
			if _tags.has(key):
				_tags[key].slide_out()
				_tags.erase(key)
	for key in wanted:
		if not key.begins_with("pawn") and not _tags.has(key):
			var tag := _Tag.new()
			tag.ticket = key.begins_with("redeem")
			_papers.add_child(tag)
			_tags[key] = tag
			if animate:
				tag.slide_in()
		var pile: Array = _piles.get_or_add(key, [])
		var count := _count(key)
		while pile.size() > count:
			(pile.pop_back() as ShopWare).queue_free()
		while pile.size() < count:
			pile.append(_new_ware(key, _spot(key, pile.size(), count), animate))
		for i in pile.size():
			(pile[i] as ShopWare).place = _spot(key, i, count)
		if _tags.has(key):
			var item := item_of(key)
			var price := Progression.redeem_cost(item) if _tags[key].ticket else item.price
			_tags[key].write("¥%d" % price, item.display_name_for(Story.language), _center(key))


func _new_ware(key: String, at: Vector2, animate: bool) -> ShopWare:
	var item := item_of(key)
	var ware := ShopWare.new()
	var art := ItemIcons.item_hd(item.icon)
	ware.dress(art if art != null else ItemIcons.item(item.icon), _look(item))
	ware.position = at
	ware.place = at
	_desk.add_child(ware)
	if animate:
		ware.modulate.a = 0.0
		ware.create_tween().tween_property(ware, "modulate:a", 1.0, 0.18)
	return ware


# ---------------------------------------------------------------------------
# 手
# ---------------------------------------------------------------------------

func _chosen() -> ShopWare:
	var pile: Array = _piles.get(_at, [])
	return pile[-1] if not pile.is_empty() else null


## 手指碰得到的那一點（畫面座標）。
func _touch() -> Vector2:
	var ware := _chosen()
	return _touch_of(ware) if ware != null else Vector2(320, 330)


func _touch_of(ware: ShopWare) -> Vector2:
	return _strip.position + ware.hold_at()


func _process(delta: float) -> void:
	if _carried != null:   # 在這裡動，排在後面的手同一格就跟到；交給 Tween 直接動會慢一格
		_carried.position = _carry_from.lerp(_carried.place, _carry_at)
	if _note_left > 0.0:
		_note_left -= delta
		if _note_left <= 0.0:
			_describe()
	if _going and cell == Cell.LOOK:   # 彎下身、直起身的時候手跟著桌面走
		_hand.goal = _touch()
	if _going or busy or cell != Cell.LOOK:
		return
	var ware := _chosen()
	_hand.goal = _hand.goal.lerp(_touch(), 1.0 - exp(-FOLLOW * delta))
	_hand.spread = (ware.spread if ware != null else 0.0) + 0.3   # 手指碰著、還沒握緊
	var mouse := _view.get_local_mouse_position()
	if _mouse.is_finite() and mouse.distance_to(_mouse) > 0.4:
		var key := _nearest_to(mouse)
		if key != "":
			_pick(key)
	_mouse = mouse


func _nearest_to(at: Vector2) -> String:
	var best := ""
	var least := CLICK_NEAR
	for key in _piles:
		var gap := (at - _strip.position).distance_to(_center(key) - Vector2(0.0, 26.0))
		if gap < least:
			least = gap
			best = key
	return best


func _pick(key: String) -> void:
	if key == _at or key == "":
		return
	_at = key
	UiCue.fire(&"ui_cursor")
	_note_left = 0.0
	_describe()


## 成交：握緊、拿起來、跟手一起到對面、放下、手才放開。錢和背包先算好，畫面照結果擺。
func trade() -> void:
	var ware := _chosen()
	if busy or ware == null:
		return
	var from := _at
	var kind := from.get_slice(":", 0)
	var item := item_of(from)
	var reason := ShopDeals.buy(_player, item) if kind == "buy" else ShopDeals.pawn(_player, item) if kind == "pawn" else ShopDeals.redeem(_player, item)
	busy = true
	_hand.spread = ware.spread
	if not reason.is_empty():   # 握了一下又放開
		_say(reason, true)
		UiCue.fire(&"ui_denied")
		await get_tree().create_timer(CLOSE_HAND * 2.0).timeout
		busy = false
		return
	Sfx.play(&"pickup", -8.0)
	var to := "%s:%s" % ["redeem" if kind == "pawn" else "pawn", item.id]
	_piles[from].pop_back()
	_describe()
	# 選了馬上按：手還沒到就先走到，手指才合起來
	var reach := maxf(CLOSE_HAND, _hand.goal.distance_to(_touch_of(ware)) / HAND_SPEED)
	await create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD).tween_property(_hand, "goal", _touch_of(ware), reach).finished
	ware.held = true
	_desk.move_child(ware, -1)
	ware.lift(true)
	_hand.grab(ware)
	_piles.get_or_add(to, []).append(ware)
	_stock_desk()
	var slow := 0.0 if Settings.get_reduce_ui_motion() else CARRY
	_carried = ware
	_carry_from = ware.position
	_carry_at = 0.0
	await create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT).tween_property(self, "_carry_at", 1.0, slow).finished
	_carried = null
	ware.position = ware.place
	ware.lift(false)
	await get_tree().create_timer(CLOSE_HAND).timeout
	ware.land()
	ware.held = false
	_hand.follows = null
	if not _piles.has(_at):   # 這一堆沒了，手停在剛放下的那件上
		_at = to
	busy = false
	_describe()


# ---------------------------------------------------------------------------
# 字
# ---------------------------------------------------------------------------

func _say(text: String, warning := false) -> void:
	_note.text = text
	_note.add_theme_color_override(&"font_color", UiStyle.color(&"danger" if warning else &"ink"))
	_note_left = NOTE_FOR


func _describe() -> void:
	if _money == null:
		return
	_money.visible = cell == Cell.LOOK
	_money.text = "¥%d" % Progression.credits
	if _note_left <= 0.0:
		_note.add_theme_color_override(&"font_color", UiStyle.color(&"ink"))
		_note.text = _about() if cell == Cell.LOOK else ""
	_refresh_legend()


func _about() -> String:
	var item := item_of(_at)
	if item == null:
		return ""
	var body := item.description_for(Story.language)
	match _at.get_slice(":", 0):
		"pawn":
			body = Labels.get_text(&"desk_pawn") % Progression.redeem_cost(item)
		"redeem":
			body = Labels.get_text(&"pawn_ticket_count") % [Progression.total_pawned(), Progression.MAX_PAWNED]
	return "%s　%s" % [item.display_name_for(Story.language), body]


func _refresh_legend() -> void:
	if _going:
		_legend.template = ""
		return
	if cell == Cell.MODS:
		var deep := page.layer == LoadoutPage.Layer.CLOSE
		_legend.template = page.legend_override() if deep else "　".join([page.legend_extra(), str(page.confirm_item()), Labels.get_text(&"desk_to_trade_left"), Labels.get_text(&"desk_leave")])
		return
	if cell == Cell.LEDGER:
		_legend.template = Labels.get_text(&"desk_to_trade_right") + "　" + Labels.get_text(&"desk_leave")
		return
	var item := item_of(_at)
	var parts := PackedStringArray()
	if _piles.size() > 1:
		parts.append(Labels.get_text(&"desk_pick"))
	if item != null:
		var kind := _at.get_slice(":", 0)
		var reason := ShopDeals.buy_reason(_player, item) if kind == "buy" else ShopDeals.pawn_reason(item) if kind == "pawn" else ShopDeals.redeem_reason(_player, item)
		var price := item.price if kind == "buy" else Progression.pawn_payout(item) if kind == "pawn" else Progression.redeem_cost(item)
		parts.append(("" if reason.is_empty() else KeyLegend.DIM_MARK) + Labels.get_text(StringName("desk_do_" + kind)) % price)
	parts.append_array([Labels.get_text(&"desk_to_ledger"), Labels.get_text(&"desk_to_mods"), Labels.get_text(&"desk_leave")])
	_legend.template = "　".join(parts)


# ---------------------------------------------------------------------------
# 按鍵
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	AimInput.observe(event)
	if _going or _blocked() or event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		return
	if _use(event):
		get_viewport().set_input_as_handled()


func _use(event: InputEvent) -> bool:
	var on_mat := cell == Cell.MODS
	if on_mat and page.handle_key(event):
		return true
	if event.is_action_pressed(&"ui_cancel"):
		if not (on_mat and page.handle_back()):
			shut()
	elif event.is_action_pressed(&"inventory") or event.is_action_pressed(&"pause"):
		shut()
	elif event.is_action_pressed(&"inventory_prev_tab"):
		look(cell - 1)
	elif event.is_action_pressed(&"inventory_next_tab"):
		look(cell + 1)
	elif event.is_action_pressed(&"ui_accept") or event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and cell == Cell.LOOK and _nearest_to(_view.get_local_mouse_position()) == _at:
		if on_mat:
			page.activate()
		elif cell == Cell.LOOK:
			trade()
	else:
		for way: StringName in WAYS:
			if event.is_action_pressed(way, true):
				_move(WAYS[way])
				return true
		return false
	return true


const WAYS: Dictionary[StringName, Vector2i] = {&"ui_up": Vector2i.UP, &"ui_down": Vector2i.DOWN, &"ui_left": Vector2i.LEFT, &"ui_right": Vector2i.RIGHT}


func _move(way: Vector2i) -> void:
	if cell == Cell.MODS:
		page.navigate(way)
	if cell != Cell.LOOK or busy or _at == "":
		return
	var far := not _at.begins_with("pawn")
	var row := _keys(far)
	if way.x != 0:
		_pick(row[clampi(row.find(_at) + way.x, 0, row.size() - 1)])
	elif (way.y > 0) == far:
		var x := _center(_at).x
		var other := _keys(not far)
		other.sort_custom(func(a: String, b: String) -> bool: return absf(_center(a).x - x) < absf(_center(b).x - x))
		if not other.is_empty():
			_pick(other[0])


## 看向左邊的帳本、中間、右邊的墊布。
func look(to: int) -> void:
	to = clampi(to, Cell.LEDGER, Cell.MODS)
	if to == cell or _going or busy:
		return
	_going = true
	var from := cell
	cell = to
	_note_left = 0.0
	_describe()
	_legend.template = ""
	Sfx.play(&"felt_slide", -18.0)
	if from == Cell.LOOK:
		_hand.come(false)
	var away := Vector2(VIEW.x, -LOOK_UP)
	if cell == Cell.MODS:
		page.visible = true
		page.page_shown(false)
		page.position = away
		_carry_page(Vector2.ZERO, SLIDE_SECONDS)
	elif from == Cell.MODS:
		_carry_page(away, SLIDE_SECONDS)
	await slide_to(cell)
	if from == Cell.MODS:
		page.visible = false
		page.page_hidden()
	elif cell == Cell.MODS:
		page.show_words(true)
	if cell == Cell.LOOK:
		_hand.goal = _touch()
		_hand.come(true)
	_going = false
	_describe()


## 墊布上的零件跟著桌面走；曲線要和桌面的移動一樣（CounterScreen.slide_to、_bend），才不會在布上滑。
func _carry_page(to: Vector2, seconds: float) -> void:
	page.show_words(false)
	create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT).tween_property(page, "position", to, seconds)


func shut() -> void:
	if _going:
		return
	_going = true
	if page.visible:
		_carry_page(Vector2(0.0, VIEW.y - COUNTER_TOP + 8.0 - LOOK_UP), BEND_SECONDS)
	_legend.template = ""
	_note.text = ""
	_money.visible = false
	_hand.come(false)
	create_tween().tween_property(_shade, "modulate:a", 0.0, BEND_SECONDS)
	await _bend(0.0)
	_leave()


## 死亡、過關時立刻收掉（Level._close_menus）。
func close() -> void:
	_leave()


func _exit_tree() -> void:
	super()
	UiKit.set_cursor_visible(false)


## 價錢紙；當票多墊一張、多寫一行是什麼東西。
class _Tag:
	extends Node2D
	const PAPER := preload("res://art/minigames/counter/slip_back.png")
	const TICKET := preload("res://art/minigames/counter/slip_front.png")
	const INK := Color("4a3e32")
	const SIZE := 12
	## 當票相對東西底面的位置，和能寫字的寬度；價錢紙往左挪多少，拇指才不會蓋到。
	const TICKET_AT := Rect2(-82, -72, 114, 66)
	const TILT := 0.05
	const WRITE_WIDE := 58.0
	const LEFT_OF := 16.0
	var ticket := false
	var _price := ""
	var _name := ""

	func write(price: String, item_name: String, at: Vector2) -> void:
		_price = price
		_name = item_name
		position = at
		queue_redraw()

	## 老K從後面把當票推過來。
	func slide_in() -> void:
		if Settings.get_reduce_ui_motion():
			return
		modulate.a = 0.0
		var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(self, "modulate:a", 1.0, 0.16)
		tween.tween_method(func(up: float) -> void: _from = up; queue_redraw(), 30.0, 0.0, 0.3)
		Sfx.play(&"foley_paper", -12.0)

	func slide_out() -> void:
		var tween := create_tween()
		tween.tween_property(self, "modulate:a", 0.0, 0.0 if Settings.get_reduce_ui_motion() else 0.2)
		tween.tween_callback(queue_free)

	var _from := 0.0

	func _paper(art: Texture2D, from: Rect2, to: Rect2, tilt: float) -> void:
		var middle := to.get_center() - Vector2(0.0, _from)
		for tap in MatShadow.taps():
			draw_set_transform(middle + Vector2(tap.x, tap.y) * 0.4, tilt)   # 紙薄，影子也薄
			draw_texture_rect_region(art, Rect2(-to.size * 0.5, to.size), from, MatShadow.ink(tap, 0.7))
		draw_set_transform(middle, tilt)
		draw_texture_rect_region(art, Rect2(-to.size * 0.5, to.size), from, CounterScreen.DIM)

	func _draw() -> void:
		var font := Typography.font(LedgerBook.HAND_FONT_ROLE)
		if ticket:   # 字寫在左半張，東西擱在右半張，手從右下來才不會擋到
			_paper(TICKET, Rect2(0, 0, 736, 560), TICKET_AT, TILT)
			_line(font, _price, -5.0)
			_line(font, _name, 10.0)
			return
		var wide := maxf(50.0, font.get_string_size(_price, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x + 14.0)
		_paper(PAPER, Rect2(60, 40, 300, 150), Rect2(-LEFT_OF - wide * 0.5, TAG_BELOW - 8.0, wide, 21.0), 0.04)
		draw_string(font, Vector2(-wide * 0.5, 4.0), _price, HORIZONTAL_ALIGNMENT_CENTER, wide, SIZE, INK)

	func _line(font: Font, text: String, y: float) -> void:
		var size := SIZE
		while size > 8 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > WRITE_WIDE:
			size -= 1
		draw_string(font, Vector2(-TICKET_AT.size.x * 0.5 + 5.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, WRITE_WIDE, size, INK)
