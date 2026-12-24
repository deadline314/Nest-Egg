class_name UpgradesPage
extends CardListPage
## 武器改裝：列出攜帶中每把武器可買的改裝（擴充彈匣、穩定槍管、快速換彈…），顯示花費與改裝前後的數值，
## 信用點足夠就能購買；改裝立刻生效並存進檢查點。改裝項目是資料（data/upgrades/），這裡不寫死任何一項。
## 最後列出機械臂臂盾的零件（NE-269，data/arm_shield/）：每個零件改格擋的一項數值，同樣顯示前後對照。

const ARM_SHIELD_ICON := "shield_cell"

## 與 _entries 的前段對應：{ "slot": int, "weapon": WeaponData, "upgrade": WeaponUpgradeData }。
var _targets: Array[Dictionary] = []
## 接在武器改裝後面的臂盾零件（_entries 的後段，索引 = _targets.size() + i）。
var _arm_targets: Array[ArmShieldPartData] = []
## 最後面：武器零件能做的事 { "id", "act": buy / upgrade / fit / refund }。新選單（NE-645）做好前先用這一頁。
var _part_targets: Array[Dictionary] = []


func is_open() -> bool:
	return Unlocks.has_page(&"mods")


func tab_title() -> String:
	return Labels.get_text(&"mods")


func tab_tooltip() -> String:
	return Labels.get_text(&"mods_help") % Progression.credits


func _empty_text() -> String:
	return Labels.get_text(&"mods_empty")


func _build_entries() -> Array[InventoryEntry]:
	var entries: Array[InventoryEntry] = []
	_targets.clear()
	_arm_targets.clear()
	_part_targets.clear()
	if context == null or not context.is_valid():
		return entries
	var loadout := context.player.loadout
	for slot in Loadout.slot_limit():
		var weapon := loadout.weapon_in(slot)
		if weapon == null:
			continue
		for upgrade in Progression.upgrades_for(weapon):
			_targets.append({"slot": slot, "weapon": weapon, "upgrade": upgrade})
			entries.append(_entry_for(weapon, upgrade))
	for part in Progression.arm_shield_catalog():
		_arm_targets.append(part)
		entries.append(_arm_entry_for(part))
	for slot in Loadout.slot_limit():
		var weapon := WeaponTuning.base_of(loadout.weapon_in(slot))
		if weapon != null:
			_add_part_entries(entries, weapon)
	return entries


func _add_part_entries(entries: Array[InventoryEntry], weapon: WeaponData) -> void:
	for slot in PartCatalog.slots_of(weapon):
		for part in PartCatalog.for_slot(weapon.id, slot):
			var acts: Array[StringName] = [&"buy"]
			var level := Progression.parts.level(part.id)
			if level == 0 and not part.sold:
				continue  # 只能撿到的，拿到才列出來
			if level > 0:
				acts = [&"fit"]
			if part.stock and Progression.parts.fitted(weapon.id, slot) == part.id:
				acts.clear()  # 本來就有的拆不下來
			if level > 0 and level < part.levels.size():
				acts.append(&"upgrade")
			if level > 1:
				acts.append(&"refund")
			for act in acts:
				_part_targets.append({"id": part.id, "act": act})
				entries.append(_part_entry_for(weapon, part, act))


func _part_entry_for(weapon: WeaponData, part: PartData, act: StringName) -> InventoryEntry:
	var parts := Progression.parts
	var level := parts.level(part.id)
	var worn := parts.fitted(weapon.id, part.slot) == part.id
	var shown := part.at_level(level + 1 if act == &"upgrade" else level)
	var reason := _part_reason(part, act)
	var entry := InventoryEntry.new()
	entry.id = StringName("part:%s:%s" % [part.id, act])
	entry.title = Labels.get_text(&"mods_name") % [weapon.short_name_for(Story.language), part.display_name_for(Story.language)]
	entry.icon = ItemIcons.for_weapon(weapon)
	entry.detail_icon = ItemIcons.for_weapon_hd(weapon)
	entry.subtitle = Labels.get_text(&"part_worn") if worn else ""
	entry.detail_tag = Labels.get_text(&"part_level") % maxi(1, level)
	entry.detail_stats = PackedStringArray([part.good_for(Story.language), part.bad_for(Story.language)])
	entry.detail_body = shown.note_for(Story.language)
	entry.hint = entry.detail_body
	match act:
		&"buy":
			entry.action_label = Labels.get_text(&"part_buy")
			entry.subtitle = "¥%d" % shown.credits
			entry.action_hint = _price_text(shown.price())
		&"upgrade":
			entry.action_label = Labels.get_text(&"part_upgrade") % (level + 1)
			entry.subtitle = entry.action_label
			entry.action_hint = _price_text(shown.price())
		&"fit":
			entry.action_label = Labels.get_text(&"part_remove" if worn else &"part_fit")
		&"refund":
			entry.action_label = Labels.get_text(&"part_refund")
			entry.subtitle = entry.action_label
			entry.action_hint = Labels.get_text(&"part_back") % _price_text(parts.paid(part.id, 1))
	if not reason.is_empty():
		entry.action_hint = reason
	entry.action_enabled = reason.is_empty()
	return entry


static func _price_text(price: Vector3i) -> String:
	return "¥%d" % price.x if price.y == 0 and price.z == 0 else Labels.get_text(&"part_price") % [price.x, price.y, price.z]


func _part_reason(part: PartData, act: StringName) -> String:
	var block := PartShop.Block.NONE
	match act:
		&"buy":
			block = PartShop.buy_block(part.id)
		&"upgrade":
			block = PartShop.upgrade_block(part.id)
		&"refund":
			block = PartShop.refund_block(part.id)
	match block:
		PartShop.Block.NONE:
			pass
		PartShop.Block.SHORT_CREDITS:
			return Labels.get_text(&"part_short_credits")
		PartShop.Block.SHORT_SCRAP, PartShop.Block.SHORT_FACTORY:
			return Labels.get_text(&"part_short_material")
		PartShop.Block.WALLET_FULL:
			return Labels.get_text(&"part_wallet_full")
		_:
			return Labels.get_text(&"part_scene")
	match PartShop.swap_block(context.player):
		&"":
			return ""
		&"fight", &"boss":
			return Labels.get_text(&"part_fight")
	return Labels.get_text(&"part_scene")


func _activate_part(target: Dictionary) -> bool:
	var part := PartCatalog.find(target["id"])
	var reason := _part_reason(part, target["act"])
	if not reason.is_empty():
		context.say(reason, true)
		UiCue.fire(&"ui_denied")
		return false
	var said := Labels.get_text(&"part_buy")
	match target["act"]:
		&"buy":
			PartShop.buy(part.id)
		&"upgrade":
			PartShop.upgrade(part.id)
			said = Labels.get_text(&"part_level") % Progression.parts.level(part.id)
		&"refund":
			PartShop.refund(part.id)
			said = Labels.get_text(&"part_refund")
		&"fit":
			var worn := Progression.parts.fitted(part.owner, part.slot) == part.id
			PartShop.fit(part.owner, part.slot, &"" if worn else part.id)
			said = Labels.get_text(&"part_remove" if worn else &"part_fit")
	UiCue.fire(&"ui_confirm")
	context.say(Labels.get_text(&"part_done") % [part.display_name_for(Story.language), said])
	return true


func _arm_entry_for(part: ArmShieldPartData) -> InventoryEntry:
	var owned := Progression.has_arm_shield_part(part.id)
	var reason := _block_text(Progression.arm_shield_block(part), part.cost, true)
	var entry := InventoryEntry.new()
	entry.id = StringName("arm_shield:%s" % part.id)
	entry.title = part.display_name_for(Story.language)
	entry.icon = ItemIcons.item(ARM_SHIELD_ICON)
	entry.detail_icon = ItemIcons.item_hd(ARM_SHIELD_ICON)
	entry.subtitle = Labels.get_text(&"mods_arm_owned") if owned else "¥%d" % part.cost
	entry.dimmed = owned
	entry.detail_tag = Labels.get_text(&"mods_shield")
	entry.detail_stats = _arm_preview(part, owned)
	entry.detail_body = part.description_for(Story.language)
	entry.hint = _effect_hint(entry)
	entry.action_label = Labels.get_text(&"mods_arm_owned") if owned else Labels.get_text(&"mods_arm_buy") % part.cost
	entry.action_enabled = reason.is_empty()
	entry.action_hint = Labels.get_text(&"mods_arm_owned_help") if owned else (reason if not reason.is_empty() else Labels.get_text(&"mods_instant") % part.cost)
	return entry


## 裝上前後的格擋數值（已裝上時只顯示目前數值）。
func _arm_preview(part: ArmShieldPartData, owned: bool) -> PackedStringArray:
	var lines := PackedStringArray()
	var tuning: PlayerTuning = context.player.tuning if context != null and context.is_valid() else null
	var installed := Progression.owned_arm_shield_parts()
	var before := GuardStats.build(tuning, installed)
	if not owned:
		installed.append(part)
	var after := GuardStats.build(tuning, installed)
	match part.effect:
		ArmShieldPartData.Effect.PARRY_WINDOW:
			lines.append(_diff(Labels.get_text(&"mods_parry"), Labels.get_text(&"mods_seconds") % before.parry_window(), Labels.get_text(&"mods_seconds") % after.parry_window(), owned))
		ArmShieldPartData.Effect.BLOCK_ARC:
			lines.append(_diff(Labels.get_text(&"mods_arc"), "%d°" % roundi(before.block_arc_degrees()), "%d°" % roundi(after.block_arc_degrees()), owned))
		ArmShieldPartData.Effect.CUSHION:
			lines.append(_diff(Labels.get_text(&"mods_guard_capacity"), "%d" % roundi(before.guard_max()), "%d" % roundi(after.guard_max()), owned))
			lines.append(_diff(Labels.get_text(&"mods_stun"), Labels.get_text(&"mods_seconds") % before.guard_break_stun(), Labels.get_text(&"mods_seconds") % after.guard_break_stun(), owned))
		ArmShieldPartData.Effect.HEAT_SINK:
			lines.append(_diff(Labels.get_text(&"mods_regen_delay"), Labels.get_text(&"mods_seconds") % before.guard_regen_delay(), Labels.get_text(&"mods_seconds") % after.guard_regen_delay(), owned))
			lines.append(_diff(Labels.get_text(&"mods_regen_rate"), Labels.get_text(&"mods_per_second") % roundi(before.guard_regen_per_second()), Labels.get_text(&"mods_per_second") % roundi(after.guard_regen_per_second()), owned))
		ArmShieldPartData.Effect.LIGHT_FRAME:
			lines.append(_diff(Labels.get_text(&"mods_guard_speed"), "%d%%" % roundi(before.block_speed_multiplier() * 100.0), "%d%%" % roundi(after.block_speed_multiplier() * 100.0), owned))
		ArmShieldPartData.Effect.DEFLECT:
			if not is_equal_approx(before.block_arc_degrees(), after.block_arc_degrees()) or (owned and before.has_part(&"extension_plate")):
				lines.append(_diff(Labels.get_text(&"mods_arc"), "%d°" % roundi(before.block_arc_degrees()), "%d°" % roundi(after.block_arc_degrees()), owned))
			lines.append(_diff(Labels.get_text(&"mods_blocked_bullet"), _block_result(before.deflect_on_block), _block_result(after.deflect_on_block), owned))
	return lines


func _entry_for(weapon: WeaponData, upgrade: WeaponUpgradeData) -> InventoryEntry:
	var base := WeaponTuning.base_of(weapon)
	var owned := Progression.has_upgrade(weapon, upgrade.id)
	var reason := _block_text(Progression.upgrade_block(weapon, upgrade), upgrade.cost)
	var entry := InventoryEntry.new()
	entry.id = StringName("%s:%s" % [base.id, upgrade.id])
	entry.title = Labels.get_text(&"mods_name") % [base.short_name_for(Story.language), upgrade.display_name_for(Story.language)]
	entry.icon = ItemIcons.for_weapon(base)
	entry.detail_icon = ItemIcons.for_weapon_hd(base)
	entry.subtitle = Labels.get_text(&"mods_owned") if owned else "¥%d" % upgrade.cost
	entry.dimmed = owned
	entry.detail_tag = Labels.get_text(&"mods_weapon_tag") % base.display_name_for(Story.language)
	entry.detail_stats = _preview(weapon, upgrade, owned)
	entry.detail_body = upgrade.description_for(Story.language)
	entry.hint = _effect_hint(entry)
	entry.action_label = Labels.get_text(&"mods_owned") if owned else Labels.get_text(&"mods_buy") % upgrade.cost
	entry.action_enabled = reason.is_empty()
	entry.action_hint = Labels.get_text(&"mods_owned_help") if owned else (reason if not reason.is_empty() else Labels.get_text(&"mods_instant") % upgrade.cost)
	return entry


## 改裝前後的數值對照（已改裝時只顯示目前數值）。
func _preview(weapon: WeaponData, upgrade: WeaponUpgradeData, owned: bool) -> PackedStringArray:
	var lines := PackedStringArray()
	if upgrade.effect == WeaponUpgradeData.Effect.MELEE_TECHNIQUE:
		lines.append_array(_technique_preview(weapon, upgrade, owned))
		return lines
	var base := WeaponTuning.base_of(weapon)
	var after: WeaponData = weapon if owned else WeaponTuning.apply(base, _owned_with(weapon, upgrade))
	match upgrade.effect:
		WeaponUpgradeData.Effect.MAGAZINE:
			lines.append(_diff(Labels.get_text(&"mods_magazine"), str(weapon.magazine_size), str(after.magazine_size), owned))
		WeaponUpgradeData.Effect.SPREAD:
			lines.append(_diff(Labels.get_text(&"mods_spread"), "%.1f°" % _total_spread(weapon), "%.1f°" % _total_spread(after), owned))
		WeaponUpgradeData.Effect.RELOAD:
			lines.append(_diff(Labels.get_text(&"mods_reload"), Labels.get_text(&"mods_seconds") % weapon.reload_time, Labels.get_text(&"mods_seconds") % after.reload_time, owned))
	return lines


func _technique_preview(weapon: WeaponData, upgrade: WeaponUpgradeData, owned: bool) -> PackedStringArray:
	var moves := MeleeData.set_of(weapon)
	var matches := upgrade.id == moves.extension_upgrade()
	var current := moves.combo(owned and matches)
	var preview := current if owned else moves.combo(matches)
	return PackedStringArray([
		_technique_value(&"technique_moves", str(current.size()), str(preview.size())),
		_technique_value(&"technique_dps",
			"%.1f" % moves.damage_per_second(current), "%.1f" % moves.damage_per_second(preview)),
		_technique_value(&"technique_reach",
			str(roundi(moves.max_range(current))), str(roundi(moves.max_range(preview)))),
	])


func _technique_value(key: StringName, before: String, after: String) -> String:
	return _diff(Labels.get_text(key), before, after, before == after)


func _owned_with(weapon: WeaponData, upgrade: WeaponUpgradeData) -> Array[WeaponUpgradeData]:
	var list := Progression.owned_upgrades(weapon)
	list.append(upgrade)
	return list


static func _total_spread(weapon: WeaponData) -> float:
	return weapon.spread_degrees + weapon.random_spread_degrees


static func _diff(label: String, before: String, after: String, owned: bool) -> String:
	return "%s　%s" % [label, before] if owned else "%s　%s → %s" % [label, before, after]


## 第一列是這項改裝的主要效果（信用點只在右上角顯示一次，不重複寫進詳情）。
static func _effect_hint(entry: InventoryEntry) -> String:
	return entry.detail_stats[0] if not entry.detail_stats.is_empty() else entry.detail_body


func _block_result(reflects: bool) -> String:
	return Labels.get_text(&"mods_block_reflect" if reflects else &"mods_block_catch")


func _block_text(block: Progression.UpgradeBlock, cost: int, arm: bool = false) -> String:
	match block:
		Progression.UpgradeBlock.MISSING:
			return Labels.get_text(&"mods_arm_missing" if arm else &"mods_missing")
		Progression.UpgradeBlock.INCOMPATIBLE:
			return Labels.get_text(&"mods_unsuitable")
		Progression.UpgradeBlock.OWNED:
			return Labels.get_text(&"mods_arm_owned_help" if arm else &"mods_owned_help")
		Progression.UpgradeBlock.SHORT_CREDITS:
			return Labels.get_text(&"shop_short") % (cost - Progression.credits)
	return ""


func _activate_entry(index: int) -> bool:
	if not context.is_valid() or index < 0:
		return false
	if index >= _targets.size():
		var arm_index := index - _targets.size()
		if arm_index < _arm_targets.size():
			return _activate_arm(_arm_targets[arm_index])
		var part_index := arm_index - _arm_targets.size()
		return part_index < _part_targets.size() and _activate_part(_part_targets[part_index])
	var target := _targets[index]
	var weapon: WeaponData = target["weapon"]
	var upgrade: WeaponUpgradeData = target["upgrade"]
	var reason := _block_text(Progression.upgrade_block(weapon, upgrade), upgrade.cost)
	if not reason.is_empty():
		context.say(reason, true)
		UiCue.fire(&"ui_denied")
		return false
	if not Progression.buy_upgrade(weapon, upgrade):
		context.say(Labels.get_text(&"mods_buy_error"), true)
		return false
	UiCue.fire(&"ui_confirm")
	context.say(Labels.get_text(&"mods_installed") % [WeaponTuning.base_of(weapon).short_name_for(Story.language), upgrade.display_name_for(Story.language), upgrade.cost])
	return true


func _activate_arm(part: ArmShieldPartData) -> bool:
	var reason := _block_text(Progression.arm_shield_block(part), part.cost, true)
	if not reason.is_empty():
		context.say(reason, true)
		UiCue.fire(&"ui_denied")
		return false
	if not Progression.buy_arm_shield_part(part):
		context.say(Labels.get_text(&"mods_arm_error"), true)
		return false
	UiCue.fire(&"ui_confirm")
	context.say(Labels.get_text(&"mods_arm_installed") % [part.display_name_for(Story.language), part.cost])
	return true

