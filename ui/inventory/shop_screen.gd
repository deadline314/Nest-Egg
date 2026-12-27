class_name ShopScreen
extends InventoryScreen
## 補給櫃的貨架，沿用背包的版面與操作。由補給點開啟；當舖的櫃台是另一個畫面（ShopCounter）。
## 關卡在死亡或過關時透過群組 OVERLAY_GROUP 一併關閉（見 Level._close_menus）。

const OVERLAY_GROUP := &"overlay_menu"

var shop: ShopData


func configure_shop(p_player: Player, p_shop: ShopData) -> void:
	configure(p_player)
	shop = p_shop


func _ready() -> void:
	super._ready()
	add_to_group(OVERLAY_GROUP)


func _screen_title() -> String:
	return shop.display_name_for(Story.language) if shop != null else Labels.get_text(&"counter_title")


func _opens_with_key() -> bool:
	return false


func _legend_template() -> String:
	return Labels.get_text(&"shop_pad" if InputBindings.using_gamepad else &"shop_keys")


## 不看背包開到哪裡。
func _page_open(_index: int) -> bool:
	return true


## 空的補給櫃沿用空貨架畫面，玩家仍可離開。
func _build_pages() -> Array[InventoryPage]:
	var page := ShopPage.new()
	page.shop = shop
	return [page]
