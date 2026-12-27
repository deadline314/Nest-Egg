class_name ShopDeals
extends RefCounted
## 店裡的三種交易：買、當、贖。錢、當票和背包一定一起動，一邊失敗就整筆不算。
## 清單頁和櫃台桌面都用這裡。*_reason 回傳為什麼不行（空字串＝可以）；buy、pawn、redeem 成交回傳空字串，不成回傳原因。

const Labels := preload("res://ui/inventory/inventory_labels.gd")


static func buy_reason(player: Player, item: ConsumableData) -> String:
	var full := _full(player, item)
	return full if not full.is_empty() or Progression.can_afford(item.price) else _short(item.price)


static func pawn_reason(item: ConsumableData) -> String:
	return _block_text(Progression.pawn_block(item), item)


static func redeem_reason(player: Player, item: ConsumableData) -> String:
	var reason := _block_text(Progression.redeem_block(item), item)
	return reason if not reason.is_empty() else _full(player, item)


static func buy(player: Player, item: ConsumableData) -> String:
	var reason := buy_reason(player, item)
	if not reason.is_empty():
		return reason
	if not player.consumables.add(item):   # 先確認放得進背包再扣款
		return Labels.get_text(&"shop_no_room") % item.display_name_for(Story.language)
	if not Progression.spend(item.price):
		player.consumables.take(item.id)
		return _short(item.price)
	return ""


static func pawn(player: Player, item: ConsumableData) -> String:
	var reason := pawn_reason(item)
	if not reason.is_empty():
		return reason
	if not player.consumables.take(item.id):
		return Labels.get_text(&"pawn_item_missing") % item.display_name_for(Story.language)
	if Progression.pawn(item) <= 0:   # 記帳失敗就還回去
		player.consumables.add(item)
		return Labels.get_text(&"pawn_refused")
	return ""


static func redeem(player: Player, item: ConsumableData) -> String:
	var reason := redeem_reason(player, item)
	if not reason.is_empty():
		return reason
	if not player.consumables.add(item):
		return Labels.get_text(&"shop_no_room") % item.display_name_for(Story.language)
	if not Progression.redeem(item):
		player.consumables.take(item.id)
		reason = _block_text(Progression.redeem_block(item), item)
		return Labels.get_text(&"redeem_failed") if reason.is_empty() else reason
	return ""


static func _full(player: Player, item: ConsumableData) -> String:
	return Labels.get_text(&"shop_limit") % item.limit_text(Story.language) if player.consumables.count(item.id) >= item.max_carry else ""


static func _short(price: int) -> String:
	return Labels.get_text(&"shop_short") % (price - Progression.credits)


static func _block_text(reason: Progression.PawnBlock, item: ConsumableData) -> String:
	match reason:
		Progression.PawnBlock.NOT_ACCEPTED:
			return Labels.get_text(&"pawn_refused")
		Progression.PawnBlock.TICKET_LIMIT:
			return Labels.get_text(&"pawn_tickets_full") % Progression.MAX_PAWNED
		Progression.PawnBlock.WALLET_FULL:
			return Labels.get_text(&"pawn_wallet_full")
		Progression.PawnBlock.NO_TICKET:
			return Labels.get_text(&"redeem_ticket_missing")
		Progression.PawnBlock.SHORT_CREDITS:
			return _short(Progression.redeem_cost(item))
	return ""
