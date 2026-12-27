class_name LoadoutPage
extends InventoryPage
## 三層選單（NE-639、NE-665）：身上帶了什麼 → 武器拆開 → 靠近一個位置換零件。三層是同一個鏡頭在推。
## 選到什麼、名字放哪裡在這裡；鏡頭、她和武器在 LoadoutStage；能買什麼、裝什麼在 LoadoutChoice。
## 背包裡只能看和換；買、升級、退回只有從店裡打開才有（at_shop）。

const BODY := &"body"
const GUN := &"gun"
## 最上面那一排配置也是第一層的一個位置，手把才走得到。
const SETUPS := &"setups"
const LEFT := 32.0
const RIGHT := 448.0
const GUN_NAME_Y := 236.0
const TOP_ROW := 62.0
const BOTTOM_ROW := 258.0
## 攤在櫃台墊布上時，名字排在哪兩排（上、下）、左邊留多寬給武器的名字。
const MAT_ROWS := Vector2(80, 282)
const MAT_NOTE := 110.0
const MAT_TEXT := 340.0
const LIST_AT := Vector2(608, 66)
const LIST_STEP := 32.0
const MAT_LIST := 124.0
const DETAIL_AT := Vector2(LEFT, 236)
const DETAIL_WIDTH := 330.0
## 武器的說明在左上角，不能碰到中間的武器。
const NOTE_WIDTH := 164.0
const LINE_GAP := 9.0
## 靠近看時槍的其他部分壓暗，換的那一塊和上面的字才清楚。
const CLOSE_UNLIT := 0.34
## 端點在手臂上的線，以及它們淡掉要多久。
const ON_ARMS: Array[StringName] = [GUN, &"left_arm", &"right_hand"]
const ARM_LINE_FADE := 0.18
## 名字在鏡頭走到這裡之後才淡入。
const TEXT_FROM := 0.55

enum Layer { CARRIED, APART, CLOSE }

var layer := Layer.CARRIED
## 是不是從店裡那張桌子打開的：只有那裡能升級、退回。
var at_shop := false
## 攤在當舖櫃台的墊布上（ShopCounter）：一打開就是拆開的，往上看身上的，往下換武器。
var on_mat := false
var _column := VBoxContainer.new()
## 上次停在身上還是武器，下次從那裡開始。
static var _body_side := false

## 她和武器的大圖只在這一頁看得到時才在（子視窗與大圖很佔記憶體）。
var _stage: LoadoutStage
var _lines := LoadoutLines.new()
var _hidden_lines := LoadoutLines.new()
## 牽到手和手臂的線現在多濃：她自己伸懶腰、撥頭髮時淡掉，手放下再回來，不跟著手飛過身體。
var _arm_lines := 1.0
var _spots: Dictionary[StringName, LoadoutLabel] = {}
var _slots: Dictionary[StringName, LoadoutLabel] = {}
var _spot: StringName = GUN
var _slot: StringName = &""
var _close_body := false
var _weapon: WeaponData
var _choice := 0
var _options: Array[LoadoutChoice] = []
var _setup_at := 0

var _carried := Control.new()
var _apart := Control.new()
var _close := Control.new()
var _setups := HBoxContainer.new()
var _setup_note := UiKit.label("", 10, UiStyle.color(&"muted"))
var _money := UiKit.label("", 12)
var _materials := UiKit.caption("")
var _weapon_name := UiKit.label("", 16)
var _weapon_text := WeaponNote.new()
var _weapon_stats := UiKit.label("", 10, UiStyle.color(&"muted"), HORIZONTAL_ALIGNMENT_RIGHT)
var _path := UiKit.label("", 10, UiStyle.color(&"muted"))
var _detail_name := UiKit.label("", 20)
var _detail_ticks := LoadoutLabel.Ticks.new()
var _detail_good := WeaponNote.new()
var _detail_bad := UiKit.label("", 11, UiStyle.color(&"muted"))
var _detail_next := UiKit.label("", 10, UiStyle.color(&"muted"))
var _list := Control.new()
var _mark := ColorRect.new()
var _shade := TextureRect.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = 1  # 舞台先動，連線才跟得上
	_build()


func _ready() -> void:
	visibility_changed.connect(_refresh_stage)
	_refresh_stage()


func _refresh_stage() -> void:
	if is_visible_in_tree() == (_stage != null):
		return
	if _stage != null:
		_hidden_lines.reparent(self, false)  # 舞台關掉時收在這一頁，跟著一起釋放
		_stage.queue_free()
		_stage = null
		return
	_stage = LoadoutStage.new()
	_stage.on_mat = on_mat
	add_child(_stage)
	move_child(_stage, 0)
	_hidden_lines.reparent(_stage.behind(), false)


func full_screen() -> bool:
	return true


func is_open() -> bool:
	return Unlocks.has_page(&"weapons") or Unlocks.has_page(&"mods") or Unlocks.has_page(&"implants")


func tab_title() -> String:
	return Labels.get_text(&"workbench" if at_shop else &"loadout")


func tab_tooltip() -> String:
	return Labels.get_text(&"workbench_help" if at_shop else &"loadout_help")


func _build() -> void:
	add_child(_shade)
	add_child(_lines)
	add_child(_hidden_lines)
	for layer_root: Control in [_carried, _apart, _close]:
		layer_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer_root.set_anchors_preset(Control.PRESET_FULL_RECT)
		layer_root.modulate.a = 0.0
		add_child(layer_root)
	_shade.texture = _side_shade()
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.modulate.a = 0.0

	_setups.position = Vector2(LEFT, 18)
	_setups.add_theme_constant_override(&"separation", 10)
	add_child(_setups)
	_setup_note.position = Vector2(LEFT, 32)
	add_child(_setup_note)
	_money.position = Vector2(LEFT, 328)
	add_child(_money)
	add_child(_materials)

	for id: String in LoadoutStage.data().get("body", {}):
		var spot: Dictionary = LoadoutStage.data()["body"][id]
		_add_spot(StringName(id), spot["side"] == "right", float(spot["y"]))
	_add_spot(GUN, false, GUN_NAME_Y)

	_weapon_name.position = Vector2(LEFT, 46)
	_weapon_text.position = Vector2(LEFT, 68)
	_weapon_text.custom_minimum_size.x = NOTE_WIDTH
	_weapon_stats.position = Vector2(408, 226)
	_weapon_stats.size = Vector2(200, 86)  # 往下對齊，五行也不碰到下面的通知和按鍵列
	_weapon_stats.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	for text: Control in [_weapon_name, _weapon_text, _weapon_stats]:
		_apart.add_child(text)

	_path.position = Vector2(LEFT, 18)
	_close.add_child(_path)
	var column := _column
	column.position = DETAIL_AT
	column.custom_minimum_size.x = DETAIL_WIDTH
	column.add_theme_constant_override(&"separation", 1)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 5)
	top.add_child(_detail_name)
	top.add_child(_detail_ticks)
	column.add_child(top)
	for text: Control in [_detail_good, _detail_bad, _detail_next]:
		if text is Label:
			(text as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size.x = DETAIL_WIDTH
		column.add_child(text)
	_close.add_child(column)
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_close.add_child(_list)
	_mark.size = Vector2(1.2, 14)
	_mark.material = UiStyle.title_material()
	_close.add_child(_mark)


## 第三層左下與右側壓暗，字才讀得清楚；沒有邊的漸層。
static func _side_shade() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	gradient.colors = PackedColorArray([Color(0.01, 0.01, 0.02, 0.0), Color(0.01, 0.01, 0.02, 0.1), Color(0.01, 0.01, 0.02, 0.92)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128
	texture.height = 72
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.42, 0.34)
	texture.fill_to = Vector2(1.0, 0.95)
	return texture


func _add_spot(id: StringName, right: bool, y: float) -> void:
	var label := LoadoutLabel.new(id, right)
	label.position = Vector2(RIGHT if right else LEFT, y)
	label.hovered.connect(_pick_spot.bind(id))
	label.pressed.connect(func() -> void:
		_pick_spot(id)
		activate())
	_carried.add_child(label)
	_spots[id] = label


# ---------------------------------------------------------------------------
# 內容
# ---------------------------------------------------------------------------

func page_shown(animate: bool) -> void:
	_refresh_stage()
	for part: Control in [_setups, _setup_note, _weapon_text, _weapon_stats]:
		part.visible = not on_mat
	if on_mat:
		refresh()
		_side(_body_side)
		return
	_enter(Layer.CARRIED, not animate)
	refresh()


## 桌面在移動的時候只看得到桌上的東西，字先收起來。
func show_words(on: bool) -> void:
	for part: CanvasItem in get_children():
		part.visibility_layer = 1 if on or part == _stage else 0


func refresh() -> void:
	if context == null or not context.is_valid() or _stage == null or _stage.is_forging():
		return
	var player := context.player
	var carried := player.loadout.find_slot(_weapon.id) if _weapon != null else -1
	_weapon = player.loadout.active_weapon() if carried < 0 else player.loadout.weapon_in(carried)  # 升級、換零件之後是新的一份
	_stage.portrait().set_health_ratio(float(player.health.current) / maxf(1.0, player.health.max_health))
	var reshaped := _stage.show_weapon(_weapon)
	for slot in PartCatalog.slots_of(_weapon):
		_stage.gun.fit(slot, _worn_id(slot), layer != Layer.CARRIED and not reshaped)
	if reshaped and layer != Layer.CARRIED:
		_enter(layer, true)  # 換了樣子，接縫的位置也不一樣
	_refresh_carried()
	_refresh_apart()
	if layer == Layer.CLOSE:
		_refresh_close()
	_refresh_setups()
	_money.text = "¥%d" % Progression.credits
	_money.position.y = 312.0 if on_mat else 328.0
	_weapon_name.position.y = 16.0 if on_mat else 46.0   # 墊布上零件的名字比較低，說明往上讓開
	_weapon_text.position.y = _weapon_name.position.y + 22.0
	_weapon_text.custom_minimum_size.x = MAT_TEXT if on_mat else NOTE_WIDTH
	_column.position.y = DETAIL_AT.y - (18.0 if on_mat else 0.0)
	_materials.text = Labels.get_text(&"scrap") % Progression.parts.scrap
	if Progression.parts.factory > 0:
		_materials.text += "　" + Labels.get_text(&"factory") % Progression.parts.factory
	_materials.position = Vector2(_money.position.x + _money.get_combined_minimum_size().x + 12, _money.position.y + 3)


## 墊布上擺武器還是身上的零件。
func _side(body: bool) -> void:
	_body_side = body
	if body:
		_spot = _body_spots()[0]
	elif not _stage.gun.slots().has(_slot):
		_slot = _slots_across()[0]
	_enter(Layer.CARRIED if body else Layer.APART, true)
	refresh()


func _body_spots() -> Array[StringName]:
	var spots: Array[StringName] = []
	spots.assign(_spots.keys().filter(func(id: StringName) -> bool: return id != GUN and LoadoutChoice.any_for_body(id) and LoadoutTray.has(id)))
	spots.sort_custom(func(a: StringName, b: StringName) -> bool: return _stage.body_point(a).x < _stage.body_point(b).x)
	return spots


## 武器的位置，由左到右。
func _slots_across() -> Array[StringName]:
	var across := PartCatalog.slots_of(_weapon).duplicate()
	across.sort_custom(func(a: StringName, b: StringName) -> bool: return _stage.gun_point(a).x < _stage.gun_point(b).x)
	return across


func _refresh_carried() -> void:
	if _spot != SETUPS and _spot != GUN and not LoadoutChoice.any_for_body(_spot):
		_spot = GUN
	if on_mat:
		var ability := Progression.equipped_ability()
		_stage.lay_body(_body_spots(), Color.TRANSPARENT if ability == null else ability.color)
	for id in _spots:
		var label := _spots[id]
		label.visible = id in _body_spots() if on_mat else id == GUN or LoadoutChoice.any_for_body(id)
		if id == GUN:
			var names := PackedStringArray()
			for slot in PartCatalog.slots_of(_weapon):
				names.append_array(_worn_names(_weapon.id, slot))
			label.set_text(Labels.get_text(&"in_hand" if _is_held() else &"carried"), _weapon.display_name_for(Story.language))
			label.set_ticks(0, 0, Color.WHITE)
			label.set_notes("　".join(names), "")
		else:
			_fill(label, BODY, id, &"nothing_on", not on_mat)   # 墊布上名字下面就是按鍵列，靠近看才寫說明
		label.select(id == _spot)


## 一個位置的名字：裝著什麼、幾級；選到時多好處和代價兩句。
func _fill(label: LoadoutLabel, owner_id: StringName, slot: StringName, empty: StringName, notes: bool) -> void:
	var worn := _worn(owner_id, slot)
	var first: LoadoutChoice = worn[0] if not worn.is_empty() else null
	label.set_text(Labels.get_text(StringName("slot_" + slot)), Labels.get_text(empty) if first == null else "、".join(_worn_names(owner_id, slot)), first == null)
	label.set_ticks(0 if first == null else first.level, 0 if first == null else first.most, Color.WHITE if first == null else first.tint)
	label.set_notes(first.good if notes and first != null else "", first.bad if notes and first != null else "")


func _worn(owner_id: StringName, slot: StringName) -> Array[LoadoutChoice]:
	var worn: Array[LoadoutChoice] = []
	for choice in LoadoutChoice.list(owner_id, slot, null if owner_id == BODY else _weapon, false):
		if choice.worn and not (choice.good.is_empty() and choice.part == null):
			worn.append(choice)
	return worn


func _worn_names(owner_id: StringName, slot: StringName) -> PackedStringArray:
	var names := PackedStringArray()
	for choice in _worn(owner_id, slot):
		names.append(choice.title)
	return names


func _is_held() -> bool:
	return _weapon.id == context.player.loadout.active_weapon().id


func _refresh_apart() -> void:
	_weapon_name.text = _weapon.display_name_for(Story.language)
	_weapon_text.show_weapon(_weapon)
	_weapon_stats.text = _stats(_weapon)
	for slot in _slots.keys():
		if slot not in PartCatalog.slots_of(_weapon):
			_slots[slot].queue_free()
			_slots.erase(slot)
	for slot in PartCatalog.slots_of(_weapon):
		if not _slots.has(slot):
			var added := LoadoutLabel.new(slot)
			added.hovered.connect(_pick_slot.bind(slot))
			added.pressed.connect(func() -> void:
				_pick_slot(slot)
				activate())
			_apart.add_child(added)
			_slots[slot] = added
		var label := _slots[slot]
		_fill(label, _weapon.id, slot, &"stock_part", false)
		label.select(slot == _slot)


func _stats(weapon: WeaponData) -> String:
	var lines := PackedStringArray()
	var loadout := context.player.loadout
	var slot := loadout.find_slot(weapon.id)
	if weapon.is_melee():
		var set := MeleeData.set_of(weapon)
		var sequence := set.combo(Progression.has_upgrade(weapon, set.extension_upgrade()))
		lines.append(Labels.get_text(&"weapon_combo") % sequence.size())
		lines.append(Labels.get_text(&"weapon_dps") % set.damage_per_second(sequence))
		lines.append(Labels.get_text(&"weapon_reach") % roundi(set.max_range(sequence)))
		if weapon.has_magazine():
			lines.append(Labels.get_text(&"weapon_charge") % [loadout.mag_in(slot), weapon.magazine_size, maxi(1, weapon.ammo_per_shot)])
			lines.append(Labels.get_text(&"weapon_recharge") % weapon.reload_time)
	elif weapon.has_magazine():
		var reserve := loadout.reserve_in(slot)
		lines.append(Labels.get_text(&"weapon_magazine") % [loadout.mag_in(slot), weapon.magazine_size])
		lines.append(Labels.get_text(&"weapon_reserve") % ("∞" if reserve < 0 else str(reserve)))
		lines.append(Labels.get_text(&"weapon_reload_energy" if weapon.is_energy else &"weapon_reload") % weapon.reload_time)
	else:
		lines.append(Labels.get_text(&"weapon_no_reload"))
	if not weapon.is_melee():
		lines.append(Labels.get_text(&"weapon_fire_rate") % (1.0 / maxf(0.01, weapon.fire_interval)))
	return "\n".join(lines)


func _refresh_close() -> void:
	var owner_id := BODY if _close_body else _weapon.id
	var slot_name := Labels.get_text(StringName("slot_" + _slot))
	_path.text = slot_name if _close_body else "%s　%s" % [_weapon.display_name_for(Story.language), slot_name]
	for old in _list.get_children():
		_list.remove_child(old)
		old.queue_free()
	_options = LoadoutChoice.list(owner_id, _slot, null if _close_body else _weapon, at_shop)
	_choice = clampi(_choice, 0, maxi(0, _options.size() - 1))
	_mark.visible = not _options.is_empty()
	for i in _options.size():
		_add_row(i)
	_mark.position = Vector2(LIST_AT.x - 2.0, _list_top() + _choice * LIST_STEP + 1.0)
	var chosen := _chosen()
	_detail_name.text = Labels.get_text(&"nothing_on" if _close_body else &"stock_part") if chosen == null else chosen.title
	_detail_ticks.show_level(0 if chosen == null else chosen.level, 0 if chosen == null else chosen.most, Color.WHITE if chosen == null else chosen.tint)
	_detail_good.show_text("" if chosen == null else chosen.good, "" if chosen == null else chosen.special)
	_detail_bad.text = "" if chosen == null else chosen.bad
	_detail_next.text = _next_text(chosen)
	for text: Label in [_detail_bad, _detail_next]:
		text.visible = not text.text.is_empty()
	legend_changed.emit()


## 櫃台上名單放在桌面上、不疊到檯燈；太長就往上長。
func _list_top() -> float:
	return minf(MAT_LIST, 322.0 - _options.size() * LIST_STEP) if on_mat else LIST_AT.y


func _add_row(i: int) -> void:
	var choice := _options[i]
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 3)
	if choice.worn and _options.size() > 1:
		row.add_child(UiKit.caption(Labels.get_text(&"part_worn")))
	row.add_child(UiKit.label(choice.title, 12, UiStyle.color(&"ink" if i == _choice else &"muted")))
	if choice.most > 0:
		var ticks := LoadoutLabel.Ticks.new()
		ticks.show_level(choice.level, choice.most, choice.tint)
		row.add_child(ticks)
	if not choice.owned:
		row.add_child(UiKit.label("¥%d" % choice.price.x, 10, UiStyle.color(&"muted")))
	row.modulate.a = 1.0 if choice.owned or choice.buy_reason.is_empty() else 0.6
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_pick_choice(i)
			activate())
	row.mouse_entered.connect(func() -> void: _pick_choice.call_deferred(i))
	_list.add_child(row)
	row.size = row.get_combined_minimum_size()
	row.position = Vector2(LIST_AT.x - 8.0 - row.size.x, _list_top() + i * LIST_STEP)


func _chosen() -> LoadoutChoice:
	return _options[_choice] if _choice < _options.size() else null


## 最下面那一句：店裡寫買或下一級要多少；背包裡寫去哪裡買。
func _next_text(choice: LoadoutChoice) -> String:
	if not at_shop:
		return Labels.get_text(&"shop_where")
	if choice == null:
		return ""
	if not choice.owned:
		return "%s　%s" % [LoadoutChoice.price_text(choice.price), choice.buy_reason]
	if choice.part == null or choice.level < 1 or choice.level >= choice.most:
		return ""
	var next := choice.part.at_level(choice.level + 1)
	return "%s　%s　%s" % [Labels.get_text(&"next_level"), next.note_for(Story.language), LoadoutChoice.price_text(next.price())]


## 最上面一排：存過的配置，最後一個「＋」把現在這一身存起來。
func _refresh_setups() -> void:
	for old in _setups.get_children():
		_setups.remove_child(old)
		old.queue_free()
	var reason := LoadoutChoice.swap_reason(context.player)
	_setups.add_child(UiKit.caption(Labels.get_text(&"setups")))
	for i in _setup_count():
		var saved := Progression.parts.setup(i)
		var text := "＋" if saved.is_empty() else str(saved["name"]) if not str(saved["name"]).is_empty() else Labels.get_text(&"setup_number") % (i + 1)
		var on := Progression.parts.is_setup_on(i)
		var label := UiKit.label(text, 11, UiStyle.color(&"ink" if on else &"muted"))
		label.modulate.a = 1.0 if on or saved.is_empty() or reason.is_empty() else 0.5
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		label.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				_use_setup(i))
		if on or (_spot == SETUPS and i == _setup_at and layer == Layer.CARRIED):
			var line := ColorRect.new()
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
			line.offset_top = 1.0
			line.offset_bottom = 1.9
			line.color = UiStyle.color(&"muted")
			if on or i == _setup_at:
				line.material = UiStyle.title_material()
			label.add_child(line)
		_setups.add_child(label)
	var gaps := Progression.parts.setup_gaps(_setup_at).size()
	_setup_note.text = "" if _spot != SETUPS else reason if not reason.is_empty() else Labels.get_text(&"setup_gaps") % gaps if gaps > 0 else ""


## 存過的有幾套，加上一個可以存的位置。
func _setup_count() -> int:
	var count := 0
	while count < PartLedger.SETUPS and not Progression.parts.setup(count).is_empty():
		count += 1
	return mini(count + 1, PartLedger.SETUPS)


## 一鍵：存過的換上，空的把現在這一身存進去。
func _use_setup(i: int) -> void:
	if i >= _setup_count():
		return
	if Progression.parts.setup(i).is_empty():
		_save_setup(i)
		return
	var reason := LoadoutChoice.swap_reason(context.player)
	if not reason.is_empty():
		_deny(reason)
		_refresh_setups()
		return
	if PartShop.use_setup(i):
		UiCue.fire(&"ui_weapon_switch", self)
		context.say(Labels.get_text(&"setup_used") % (i + 1))
	refresh()


func _save_setup(i: int) -> void:
	if PartShop.save_setup(i):
		UiCue.fire(&"ui_confirm", self)
		context.say(Labels.get_text(&"setup_saved") % (i + 1))
	refresh()


func _deny(reason: String) -> void:
	context.say(reason, true)
	UiCue.fire(&"ui_denied", self)


## 武器這個位置現在裝著什麼：零件，或還沒有零件的槍買過的改裝。
func _worn_id(slot: StringName) -> StringName:
	var id := Progression.parts.fitted(_weapon.id, slot)
	for upgrade in Progression.owned_upgrades(_weapon):
		if id == &"" and LoadoutChoice.UPGRADE_SLOTS.get(upgrade.effect, &"") == slot:
			id = upgrade.id
	return id


# ---------------------------------------------------------------------------
# 選擇與三層之間
# ---------------------------------------------------------------------------

func _enter(to: Layer, at_once := false) -> void:
	layer = to
	match layer:
		Layer.CARRIED:
			_slot = &""
			_stage.gun.focus = &""
			_stage.whole(at_once)
			_stage.look_at_body(_spot if _spots.has(_spot) and _spot != GUN else &"")
		Layer.APART:
			_stage.gun.focus = _slot
			_stage.gun.unlit = LoadoutGun.UNLIT
			_stage.apart(at_once)
		Layer.CLOSE:
			_stage.gun.focus = _slot if _stage.gun.slots().has(_slot) else &""
			_stage.gun.unlit = CLOSE_UNLIT
			if _close_body:
				_stage.close_body(_slot, at_once)
			else:
				_stage.close_gun(_slot, at_once)
	_lines.clear()
	_hidden_lines.clear()
	legend_changed.emit()


func activate() -> void:
	if _stage.skip_forge():
		return
	match layer:
		Layer.CARRIED when _spot == SETUPS:
			_use_setup(_setup_at)
		Layer.CARRIED:
			_close_body = _spot != GUN
			if _close_body:
				_slot = _spot
				_open_choices(BODY)
			else:
				_slot = PartCatalog.slots_of(_weapon)[0]
				_enter(Layer.APART)
				refresh()
		Layer.APART:
			_close_body = false
			_open_choices(_weapon.id)
		Layer.CLOSE:
			_fit_choice()


func _open_choices(owner_id: StringName) -> void:
	_enter(Layer.CLOSE)
	_choice = 0
	_refresh_close()
	for i in _options.size():
		if _options[i].worn:
			_choice = i
	_refresh_close()
	UiCue.fire(&"ui_confirm", self)


func _fit_choice() -> void:
	var chosen := _chosen()
	if chosen == null or chosen.worn:
		return
	var reason := LoadoutChoice.swap_reason(context.player)
	if not chosen.owned and not chosen.buy_reason.is_empty():
		reason = chosen.buy_reason
	if not reason.is_empty():
		_deny(reason)
	elif chosen.fit() if chosen.owned else chosen.buy():
		UiCue.fire(&"ui_weapon_switch", self)
		refresh()


func _upgrade_choice() -> void:
	var chosen := _chosen()
	if chosen == null or chosen.part == null:
		return
	var reason := LoadoutChoice.reason_of(PartShop.upgrade_block(chosen.part.id))
	if not reason.is_empty():
		_deny(reason)
	elif PartShop.upgrade(chosen.part.id):
		UiCue.fire(&"ui_confirm", self)
		if chosen.part.slot == PartData.FORGE and MeleeForge.is_reforge(chosen.level + 1) and not Settings.get_reduce_ui_motion():
			_stage.reforge(context.player.loadout.weapon_in(context.player.loadout.find_slot(_weapon.id)), _reforged)
			legend_changed.emit()
		else:
			refresh()


func _reforged() -> void:
	_enter(Layer.CLOSE)
	refresh()


## 升過級的退到第一級，沒升過的整個退給店裡。
func _refund_choice() -> void:
	var chosen := _chosen()
	if chosen == null or chosen.part == null:
		return
	var id := chosen.part.id
	var whole := chosen.level <= 1
	var reason := LoadoutChoice.reason_of(PartShop.give_back_block(id) if whole else PartShop.refund_block(id))
	if not reason.is_empty():
		_deny(reason)
	elif PartShop.give_back(id) if whole else PartShop.refund(id):
		UiCue.fire(&"ui_confirm", self)
		refresh()


## 1～5 換配置；店裡靠近看的時候多兩個鍵：升級、退回。
func handle_key(event: InputEvent) -> bool:
	if _stage.is_forging():
		return event.is_action_pressed(&"interact") and _stage.skip_forge()
	if event is InputEventKey and event.pressed and not event.echo and layer != Layer.CLOSE and not on_mat:
		var number: int = event.physical_keycode - KEY_1
		if number >= 0 and number < PartLedger.SETUPS:
			_use_setup(number)
			return true
	if layer == Layer.CARRIED and _spot == SETUPS and event.is_action_pressed(&"reload"):
		_save_setup(_setup_at)
		return true
	if layer == Layer.CLOSE and at_shop:
		if event.is_action_pressed(&"interact"):
			_upgrade_choice()
			return true
		if event.is_action_pressed(&"reload"):
			_refund_choice()
			return true
	return false


func handle_back() -> bool:
	if _stage.skip_forge():
		return true
	match layer:
		Layer.CLOSE:
			_enter(Layer.CARRIED if _close_body else Layer.APART)
		Layer.APART when not on_mat:
			_enter(Layer.CARRIED)
		_:
			return false
	UiCue.fire(&"ui_back", self)
	refresh()
	return true


func navigate(direction: Vector2i) -> void:
	if _stage.is_forging():
		return
	if on_mat and layer != Layer.CLOSE:
		_move_on_mat(direction)
		return
	match layer:
		Layer.CARRIED:
			_move_spot(direction)
		Layer.APART:
			_pick_slot(_nearest(_slots, _slot, direction))
		Layer.CLOSE:
			_pick_choice(clampi(_choice + direction.y, 0, maxi(0, _options.size() - 1)))


func _move_on_mat(direction: Vector2i) -> void:
	var body := layer == Layer.CARRIED
	if direction.y < 0 and not body and not _body_spots().is_empty() or direction.y > 0 and body:
		_side(not body)
		UiCue.fire(&"ui_cursor", self)
	elif direction.y > 0:
		_step_weapon(1)
	elif direction.x != 0:
		var row := _body_spots() if body else _slots_across()
		var to := row[clampi(row.find(_spot if body else _slot) + direction.x, 0, row.size() - 1)]
		if body:
			_pick_spot(to)
		else:
			_pick_slot(to)


func _pick_choice(to: int) -> void:
	if to == _choice or layer != Layer.CLOSE:
		return
	_choice = to
	UiCue.fire(&"ui_cursor", self)
	_refresh_close()


## 第一層：武器上左右換手上那把；最上面的名字再往上是配置。
func _move_spot(direction: Vector2i) -> void:
	if _spot == SETUPS:
		if direction.y > 0:
			_pick_spot(_spots.keys().filter(func(id: StringName) -> bool: return _spots[id].visible)[0])
		elif direction.x != 0:
			_setup_at = clampi(_setup_at + direction.x, 0, _setup_count() - 1)
			UiCue.fire(&"ui_cursor", self)
			_refresh_setups()
		return
	if _spot == GUN and direction.x != 0 and _step_weapon(direction.x):
		return
	var next := _nearest(_spots, _spot, direction)
	_pick_spot(SETUPS if next == _spot and direction.y < 0 else next)


func _step_weapon(step: int) -> bool:
	var loadout := context.player.loadout
	var slot := loadout.find_slot(_weapon.id)
	for i in Loadout.slot_limit() - 1:
		slot = posmod(slot + step, Loadout.slot_limit())
		if loadout.weapon_in(slot) != null and loadout.can_select(slot):
			if slot == loadout.active_slot:
				return false
			loadout.select(slot)
			_weapon = loadout.weapon_in(slot)
			UiCue.fire(&"ui_weapon_switch", self)
			if on_mat:
				_slot = &""
			refresh()
			if on_mat:
				_side(false)
			return true
	return false


## 往那個方向最近的名字；沒有就留在原地。
static func _nearest(labels: Dictionary[StringName, LoadoutLabel], from: StringName, direction: Vector2i) -> StringName:
	var best := from
	var least := INF
	for id in labels:
		var way := labels[id].position - labels[from].position
		var ahead := way.dot(Vector2(direction))
		if id == from or ahead < 6.0 or not labels[id].visible:
			continue
		var cost := ahead + absf(way.dot(Vector2(direction.y, direction.x))) * 2.0
		if cost < least:
			least = cost
			best = id
	return best


func _pick_spot(id: StringName) -> void:
	if id == _spot or layer != Layer.CARRIED:
		return
	_spot = id
	UiCue.fire(&"ui_cursor", self)
	_stage.look_at_body(id if _spots.has(id) and id != GUN else &"")
	_refresh_setups()
	for each in _spots:
		_spots[each].select(each == id)
	legend_changed.emit()


func _pick_slot(slot: StringName) -> void:
	if slot == _slot or layer != Layer.APART:
		return
	_slot = slot
	_stage.gun.focus = slot
	UiCue.fire(&"ui_cursor", self)
	for each in _slots:
		_slots[each].select(each == slot)


func selected_control() -> Control:
	return _spots.get(_spot) if layer == Layer.CARRIED else _slots.get(_slot) if layer == Layer.APART else null


func confirm_item() -> Variant:
	match layer:
		Layer.CARRIED:
			if _spot == SETUPS:
				return Labels.get_text(&"setup_save" if Progression.parts.setup(_setup_at).is_empty() else &"setup_use")
			return Labels.get_text(&"look_apart" if _spot == GUN else &"look_close")
		Layer.APART:
			return Labels.get_text(&"look_close")
	var chosen := _chosen()
	if chosen == null or chosen.worn:
		return ""
	if not chosen.owned:
		return ("" if chosen.buy_reason.is_empty() else KeyLegend.DIM_MARK) + Labels.get_text(&"buy_part")
	return ("" if LoadoutChoice.swap_reason(context.player).is_empty() else KeyLegend.DIM_MARK) + Labels.get_text(&"put_on")


func legend_extra() -> String:
	if on_mat:
		return Labels.get_text(&"desk_body_keys" if layer == Layer.CARRIED else &"desk_gun_keys")
	if layer == Layer.CARRIED:
		return Labels.get_text(&"setup_overwrite") if _spot == SETUPS and not Progression.parts.setup(_setup_at).is_empty() else Labels.get_text(&"weapon_step") if _spot == GUN else ""
	return ""


## 靠近看以後按鍵不一樣：沒有分頁，返回是退回上一層；店裡多升級、退回。
func legend_override() -> String:
	if layer == Layer.CARRIED:
		return ""
	if _stage.is_forging():
		return Labels.get_text(&"skip_forge")
	var items := PackedStringArray([str(confirm_item())])
	var chosen := _chosen()
	if layer == Layer.CLOSE and at_shop and chosen != null and chosen.part != null and chosen.owned:
		var back := PartShop.give_back_block(chosen.part.id) if chosen.level <= 1 else PartShop.refund_block(chosen.part.id)
		items.append(("" if PartShop.upgrade_block(chosen.part.id) == PartShop.Block.NONE else KeyLegend.DIM_MARK) + Labels.get_text(&"raise_part"))
		items.append(("" if back == PartShop.Block.NONE else KeyLegend.DIM_MARK) + Labels.get_text(&"return_part"))
	items.append(Labels.get_text(&"step_back"))
	return "　".join(items).strip_edges()


# ---------------------------------------------------------------------------
# 每格：名字淡入淡出、連線跟著實物
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _stage == null or _weapon == null:
		return
	var shown := 0.0 if _stage.is_forging() else clampf((_stage.arrival() - TEXT_FROM) / (1.0 - TEXT_FROM), 0.0, 1.0)
	_carried.modulate.a = shown if layer == Layer.CARRIED else minf(_carried.modulate.a, 1.0 - _stage.arrival() * 2.5)
	_apart.modulate.a = shown if layer == Layer.APART else minf(_apart.modulate.a, 1.0 - _stage.arrival() * 2.5)
	_close.modulate.a = shown if layer == Layer.CLOSE else minf(_close.modulate.a, 1.0 - _stage.arrival() * 2.5)
	for root: Control in [_carried, _apart, _close]:
		root.modulate.a = maxf(0.0, root.modulate.a)
		root.visible = root.modulate.a > 0.0
	_shade.modulate.a = _close.modulate.a
	_setups.modulate.a = 1.0 - _close.modulate.a
	_setup_note.modulate.a = _setups.modulate.a
	_lines.modulate.a = shown
	_hidden_lines.modulate.a = shown
	if layer == Layer.CARRIED:
		_arm_lines = move_toward(_arm_lines, 0.0 if _stage.portrait().fidget() != &"" else 1.0, delta / ARM_LINE_FADE)
		if on_mat:
			_place_row(_body_spots(), _spots, _stage.body_point, func(id: StringName) -> String: return LoadoutStage.data()["mat"][String(id)]["side"], _spot)
			return
		for id in _spots:
			if _spots[id].visible:
				_line_to_body(id)
	elif layer == Layer.APART:
		_place_slots()


func _line_to_body(id: StringName) -> void:
	# 她抬起一個部位給人看時，其他的線會跟著手到處繞，只留選到的那條。
	if id != _spot and _spot != GUN and _spot != SETUPS:
		_lines.hide_line(id)
		_hidden_lines.hide_line(id)
		return
	var label := _spots[id]
	var spot: Dictionary = LoadoutStage.data()["body"].get(String(id), {})
	var to := _stage.hand_point() if id == GUN else _stage.body_point(id)
	var from := label.port(not label.right)
	var elbow := float(spot.get("elbow", 214.0))
	var hidden := _stage.is_hand_hidden() if id == GUN else _stage.is_hidden(id)
	(_lines if hidden else _hidden_lines).hide_line(id)
	(_hidden_lines if hidden else _lines).put(id, PackedVector2Array([from, Vector2(elbow, from.y), Vector2(elbow, to.y), to]), id == _spot,
			_arm_lines if id in ON_ARMS else 1.0 - _stage.looking_up())


## 名字放在自己那一塊的上面或下面；同一排靠太近就往右讓。
func _place_slots() -> void:
	_place_row(_slots.keys(), _slots, _stage.gun_point, _stage.gun.side, _slot)


func _place_row(order: Array, labels: Dictionary[StringName, LoadoutLabel], point: Callable, side_of: Callable, chosen: StringName) -> void:
	order.sort_custom(func(a: StringName, b: StringName) -> bool: return point.call(a).x < point.call(b).x)
	var rows: Vector2 = MAT_ROWS if on_mat else Vector2(TOP_ROW, BOTTOM_ROW)
	var free := {"top": LEFT + (MAT_NOTE if on_mat else NOTE_WIDTH) + 8.0, "bottom": LEFT}
	for slot: StringName in order:
		var label := labels[slot]
		var side: String = side_of.call(slot)
		var to: Vector2 = point.call(slot)
		var wide := label.text_width()
		var x := clampf(to.x - wide - 26.0, free[side], 606.0 - wide)
		label.position = Vector2(x, rows.x if side == "top" else rows.y)
		free[side] = maxf(x + wide + 22.0, to.x + 8.0)  # 下一個名字也不能壓在這條線上
		var points: PackedVector2Array
		if to.x > x + wide + LINE_GAP:
			var from := label.port(true)
			points = [from, Vector2(to.x, from.y), to]
		elif to.x < x - LINE_GAP:
			var from := label.port(false)
			points = [from, Vector2(to.x, from.y), to]
		else:
			points = [Vector2(to.x, label.position.y + (label.size.y + 3.0 if side == "top" else -3.0)), to]
		_lines.put(slot, points, slot == chosen)
