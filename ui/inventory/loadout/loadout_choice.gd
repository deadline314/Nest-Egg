class_name LoadoutChoice
extends RefCounted
## 第三層清單上的一項（NE-639）：零件、義體能力、臂盾零件、舊的武器改裝在選單裡是同一種東西。
## 這裡把各自的買、裝規則接成同一組問法；選單不用知道它是哪一種。

const Labels := preload("res://ui/inventory/inventory_labels.gd")
## 舊的武器改裝掛在武器的哪個位置。
const UPGRADE_SLOTS := {
	WeaponUpgradeData.Effect.MAGAZINE: &"magazine",
	WeaponUpgradeData.Effect.SPREAD: &"muzzle",
	WeaponUpgradeData.Effect.RELOAD: &"stock",
	WeaponUpgradeData.Effect.GUN_TECHNIQUE: &"action",
	WeaponUpgradeData.Effect.MELEE_TECHNIQUE: &"core",
}

var title := ""
var good := ""
## 這個零件給的特殊攻擊（NE-694）；空的＝沒有。
var special := ""
var bad := ""
var level := 0
var most := 0
var tint := Color.WHITE
var owned := false
var worn := false
var price := Vector3i.ZERO
## 只有新的零件有：能升級、退回，武器上看得到。
var part: PartData
## 買不下去的原因；空的＝可以買。
var buy_reason := ""
## 裝上以後不能拆的（臂盾零件、舊改裝：買了就一直在）。
var fixed := false
var _buy := Callable()
var _fit := Callable()


func buy() -> bool:
	return buy_reason.is_empty() and _buy.is_valid() and bool(_buy.call())


func fit() -> bool:
	return owned and not worn and _fit.is_valid() and bool(_fit.call())


## 某個位置能選的全部。for_sale：在店裡，連還沒買的也列出來。
static func list(owner_id: StringName, slot: StringName, weapon: WeaponData, for_sale: bool) -> Array[LoadoutChoice]:
	var choices: Array[LoadoutChoice] = []
	var parts := PartCatalog.for_slot(owner_id, slot)
	parts.sort_custom(func(a: PartData, b: PartData) -> bool: return a.order < b.order)
	for each in parts:
		choices.append(_of_part(each, weapon))
	if weapon == null and slot == &"back":
		for ability in Progression.ability_catalog():
			choices.append(_of_ability(ability))
	elif weapon == null and slot == &"left_arm":
		for each in Progression.arm_shield_catalog():
			choices.append(_of_shield(each))
	elif weapon != null:
		for upgrade in Progression.upgrades_for(weapon):
			if UPGRADE_SLOTS.get(upgrade.effect, &"") == slot:
				choices.append(_of_upgrade(weapon, upgrade))
	choices.assign(choices.filter(func(choice: LoadoutChoice) -> bool:
		return choice.owned or (for_sale and (choice.part == null or choice.part.sold))))
	if parts.any(func(each: PartData) -> bool: return not each.stock) and PartCatalog.stock(owner_id, slot) == null:
		choices.push_front(_nothing(owner_id, slot, weapon == null))
	var forge := MeleeForge.part_of(weapon) if slot == &"blade" else null
	if forge != null:
		choices.push_front(_of_part(forge, weapon))  # 刀自己的等級和刃的零件放在同一個位置（NE-655）
	return choices


## 這個位置在遊戲裡有沒有東西可以放（沒有的位置不列出來）。
static func any_for_body(slot: StringName) -> bool:
	match slot:
		&"back":
			return Unlocks.has_page(&"implants")
		&"left_arm":
			return Unlocks.has_page(&"mods") and Unlocks.has(&"block")
	return not PartCatalog.for_slot(LoadoutPage.BODY, slot).is_empty()


static func _nothing(owner_id: StringName, slot: StringName, on_body: bool) -> LoadoutChoice:
	var choice := LoadoutChoice.new()
	choice.title = Labels.get_text(&"nothing_on" if on_body else &"stock_part")
	choice.owned = true
	choice.worn = Progression.parts.fitted(owner_id, slot) == &""
	choice._fit = PartShop.fit.bind(owner_id, slot, &"")
	return choice


static func _of_part(data: PartData, weapon: WeaponData) -> LoadoutChoice:
	var parts := Progression.parts
	var choice := LoadoutChoice.new()
	choice.part = data
	choice.title = data.display_name_for(Story.language)
	choice.good = data.good_for(Story.language)
	choice.special = data.special_for(Story.language, weapon)
	choice.bad = data.bad_for(Story.language)
	choice.level = parts.level(data.id)
	choice.most = data.levels.size()
	choice.tint = LoadoutLabel.tint_of(data)
	choice.owned = parts.owns(data.id)
	choice.worn = parts.fitted(data.owner, data.slot) == data.id
	if not choice.owned:
		choice.price = data.at_level(1).price()
		choice.buy_reason = reason_of(PartShop.buy_block(data.id))
	choice._buy = PartShop.buy.bind(data.id)
	choice._fit = PartShop.fit.bind(data.owner, data.slot, data.id)
	return choice


static func _of_ability(ability: CyberAbilityData) -> LoadoutChoice:
	var active := Progression.equipped_ability()
	var choice := LoadoutChoice.new()
	choice.title = ability.display_name_for(Story.language)
	choice.good = ability.description_for(Story.language)
	choice.bad = "%s　%s" % [Labels.get_text(&"cyber_power") % roundi(ability.charge_cost), Labels.get_text(&"cyber_cooldown") % ability.cooldown]
	choice.owned = Progression.is_ability_unlocked(ability.id)
	choice.worn = active != null and active.id == ability.id
	if not choice.owned:
		choice.price.x = ability.unlock_cost
		choice.buy_reason = Progression.ability_unlock_block_reason(ability, Story.language)
	choice._buy = Progression.unlock_ability.bind(ability)
	choice._fit = Progression.equip_ability.bind(ability.id)
	return choice


static func _of_shield(shield: ArmShieldPartData) -> LoadoutChoice:
	var choice := LoadoutChoice.new()
	choice.title = shield.display_name_for(Story.language)
	choice.good = shield.description_for(Story.language)
	choice.owned = Progression.has_arm_shield_part(shield.id)
	choice.worn = choice.owned
	choice.fixed = true
	if not choice.owned:
		choice.price.x = shield.cost
		choice.buy_reason = _upgrade_reason(Progression.arm_shield_block(shield))
	choice._buy = Progression.buy_arm_shield_part.bind(shield)
	return choice


static func _of_upgrade(weapon: WeaponData, upgrade: WeaponUpgradeData) -> LoadoutChoice:
	var choice := LoadoutChoice.new()
	choice.title = upgrade.display_name_for(Story.language)
	choice.good = upgrade.description_for(Story.language)
	choice.owned = Progression.has_upgrade(weapon, upgrade.id)
	choice.worn = choice.owned
	choice.fixed = true
	if not choice.owned:
		choice.price.x = upgrade.cost
		choice.buy_reason = _upgrade_reason(Progression.upgrade_block(weapon, upgrade))
	choice._buy = Progression.buy_upgrade.bind(weapon, upgrade)
	return choice


static func _upgrade_reason(block: Progression.UpgradeBlock) -> String:
	match block:
		Progression.UpgradeBlock.NONE:
			return ""
		Progression.UpgradeBlock.SHORT_CREDITS:
			return Labels.get_text(&"part_short_credits")
	return Labels.get_text(&"part_scene")


## 為什麼不能買、升、退；空的＝可以。
static func reason_of(block: PartShop.Block) -> String:
	match block:
		PartShop.Block.NONE:
			return ""
		PartShop.Block.SHORT_CREDITS:
			return Labels.get_text(&"part_short_credits")
		PartShop.Block.SHORT_SCRAP, PartShop.Block.SHORT_FACTORY:
			return Labels.get_text(&"part_short_material")
		PartShop.Block.WALLET_FULL:
			return Labels.get_text(&"part_wallet_full")
		PartShop.Block.TOP_LEVEL:
			return Labels.get_text(&"part_top")
		PartShop.Block.NOTHING_PAID, PartShop.Block.FOUND:
			return Labels.get_text(&"part_nothing_back")
	return Labels.get_text(&"part_scene")


## 現在為什麼不能換；空的＝可以。
static func swap_reason(player: Player) -> String:
	match PartShop.swap_block(player):
		&"":
			return ""
		&"fight", &"boss":
			return Labels.get_text(&"part_fight")
	return Labels.get_text(&"part_scene")


static func price_text(cost: Vector3i) -> String:
	var text := "¥%d" % cost.x
	if cost.y > 0:
		text += "　" + Labels.get_text(&"scrap") % cost.y
	if cost.z > 0:
		text += "　" + Labels.get_text(&"factory") % cost.z
	return text
