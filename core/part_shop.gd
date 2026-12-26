class_name PartShop
extends RefCounted
## 零件的買、升、退、換上與配置（NE-641、NE-643、NE-645）。每個動作先把錢、材料、等級全部改完才通知，
## 存檔只會看到做完或還沒做。*_block 先問為什麼不行，選單用來灰掉並說原因。

enum Block { NONE, MISSING, OWNED, NOT_OWNED, TOP_LEVEL, NOTHING_PAID, FOUND, SHORT_CREDITS, SHORT_SCRAP, SHORT_FACTORY, WALLET_FULL, EMPTY, NOT_SOLD }


static func buy_block(id: StringName) -> Block:
	if PartCatalog.find(id) == null:
		return Block.MISSING
	if not PartCatalog.find(id).sold:
		return Block.OWNED if _parts().owns(id) else Block.NOT_SOLD
	return Block.OWNED if _parts().owns(id) else _price_block(PartCatalog.find(id).at_level(1).price())


## 買一個一級的零件；那個位置空著就直接裝上。
static func buy(id: StringName) -> bool:
	return buy_block(id) == Block.NONE and _take(id, PartCatalog.find(id).at_level(1).price())


## 撿到、拿到的零件：不花錢，退回時也沒有錢可退。
static func grant(id: StringName) -> bool:
	return PartCatalog.find(id) != null and not _parts().owns(id) and _take(id, Vector3i.ZERO)


static func upgrade_block(id: StringName) -> Block:
	var part := PartCatalog.find(id)
	if part == null:
		return Block.MISSING
	if not _parts().owns(id):
		return Block.NOT_OWNED
	if _parts().level(id) >= part.levels.size():
		return Block.TOP_LEVEL
	return _price_block(part.at_level(_parts().level(id) + 1).price())


static func upgrade(id: StringName) -> bool:
	if upgrade_block(id) != Block.NONE:
		return false
	var price := PartCatalog.find(id).at_level(_parts().level(id) + 1).price()
	_parts().add_level(id, price)
	_settle(-price)
	return true


static func refund_block(id: StringName) -> Block:
	if not _parts().owns(id):
		return Block.NOT_OWNED
	return _return_block(_parts().paid(id, 1), _parts().level(id) > 1)


## 退到一級，拿回升級真的付過的錢和材料。
static func refund(id: StringName) -> bool:
	if refund_block(id) != Block.NONE:
		return false
	_settle(_parts().drop_levels(id, 1))
	return true


static func give_back_block(id: StringName) -> Block:
	if not _parts().owns(id):
		return Block.NOT_OWNED
	if PartCatalog.find(id).stock:
		return Block.NOTHING_PAID
	if _parts().paid(id).x - _parts().paid(id, 1).x <= 0:
		return Block.FOUND
	return _return_block(_parts().paid(id), true)


## 整個退給店裡；只有買來的可以。
static func give_back(id: StringName) -> bool:
	if give_back_block(id) != Block.NONE:
		return false
	_settle(_parts().drop_levels(id, 0))
	return true


## 換上或拆下（id 空白）。能不能現在換由呼叫端先問 swap_block。
static func fit(owner: StringName, slot: StringName, id: StringName) -> bool:
	if id != &"":
		var part := PartCatalog.find(id)
		if part == null or part.owner != owner or part.slot != slot or not _parts().owns(id):
			return false
	if _parts().fitted(owner, slot) != id:
		_parts().fit(owner, slot, id)
		Progression.upgrades_changed.emit()
	return true


static func save_setup(i: int) -> bool:
	if i < 0 or i >= PartLedger.SETUPS:
		return false
	_parts().save_setup(i)
	Progression.upgrades_changed.emit()
	return true


static func use_setup_block(i: int) -> Block:
	return Block.NONE if _parts().setup(i).has("fitted") else Block.EMPTY


static func use_setup(i: int) -> bool:
	if use_setup_block(i) != Block.NONE:
		return false
	_parts().use_setup(i)
	Progression.upgrades_changed.emit()
	return true


static func rename_setup(i: int, text: String) -> bool:
	if use_setup_block(i) != Block.NONE:
		return false
	_parts().rename_setup(i, text)
	Progression.upgrades_changed.emit()
	return true


## 撿到或拆出來的材料；回傳實際拿到多少（舊零件、原廠件）。
static func add_materials(scrap: int, factory := 0) -> Vector2i:
	var parts := _parts()
	var gained := Vector2i(clampi(scrap, 0, PartLedger.MAX_MATERIAL - parts.scrap), clampi(factory, 0, PartLedger.MAX_MATERIAL - parts.factory))
	if gained != Vector2i.ZERO:
		_settle(Vector3i(0, gained.x, gained.y))
	return gained


## 裝上這個零件之後的武器（選單比較用，不改任何東西）；還沒有的零件用一級算。
static func preview(weapon: WeaponData, id: StringName) -> WeaponData:
	var base := WeaponTuning.base_of(weapon)
	var part := PartCatalog.find(id)
	if base == null or part == null or part.owner != base.id:
		return weapon
	var levels: Array[PartLevelData] = [part.at_level(_parts().level(id))]
	for slot in PartCatalog.slots_of(base):
		var other := _parts().fitted(base.id, slot)
		if slot != part.slot and other != &"":
			levels.append(PartCatalog.find(other).at_level(_parts().level(other)))
	return WeaponTuning.apply(base, Progression.owned_upgrades(base), levels)


## 現在為什麼不能換零件：fight、boss、locked、scene；空的＝可以換。
static func swap_block(player: Player) -> StringName:
	if player == null or not player.is_inside_tree() or player.health.is_dead or Story.is_cinematic_active():
		return &"scene"
	if HudRules.boss_fight:
		return &"boss"
	if Music.engaged_enemies() > 0:
		return &"fight"
	return &"locked" if GameplayLock.is_locked() else &""


static func _parts() -> PartLedger:
	return Progression.parts


static func _price_block(price: Vector3i) -> Block:
	if Progression.credits < price.x:
		return Block.SHORT_CREDITS
	if _parts().scrap < price.y:
		return Block.SHORT_SCRAP
	return Block.SHORT_FACTORY if _parts().factory < price.z else Block.NONE


static func _return_block(back: Vector3i, any: bool) -> Block:
	if not any:
		return Block.NOTHING_PAID
	var full := Progression.credits + back.x > PartLedger.MAX_CREDITS or _parts().scrap + back.y > PartLedger.MAX_MATERIAL or _parts().factory + back.z > PartLedger.MAX_MATERIAL
	return Block.WALLET_FULL if full else Block.NONE


## 加進一個零件。它是改良版時收走舊的並全額退回；退不下就先留著舊的，之後在店裡退。
static func _take(id: StringName, price: Vector3i) -> bool:
	var parts := _parts()
	var part := PartCatalog.find(id)
	var change := -price
	parts.add_level(id, price)
	var worn := parts.fitted(part.owner, part.slot)
	if parts.owns(part.improves) and _return_block(parts.paid(part.improves) - price, true) == Block.NONE:
		change += parts.drop_levels(part.improves, 0)
	if worn == &"" or worn == part.improves:
		parts.fit(part.owner, part.slot, id)
	_settle(change)
	return true


static func _settle(change: Vector3i) -> void:
	Progression.credits += change.x
	_parts().scrap += change.y
	_parts().factory += change.z
	if change.x != 0:
		Progression.credits_changed.emit(Progression.credits, change.x)
	Progression.upgrades_changed.emit()
