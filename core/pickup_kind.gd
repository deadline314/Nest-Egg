class_name PickupKind
extends RefCounted
## 撿到的東西是哪一類：拾取紀錄的圖示與撿起來的聲音共用。分類寫在 data/ui/pickup_kinds.json。
## 查不到的回傳空的（不畫圖示），並指出是哪個圖示沒分類。

const MONEY := &"money"
const AMMO := &"ammo"
const SUPPLY := &"supply"
const IRON := &"iron"
const ELECTRONIC := &"electronic"
const PAPER := &"paper"
const KEY := &"key"
const ALL: Array[StringName] = [MONEY, AMMO, SUPPLY, IRON, ELECTRONIC, PAPER, KEY]
const PATH := "res://data/ui/pickup_kinds.json"

static var _table: Dictionary = {}


static func of_icon(icon: String) -> StringName:
	return _lookup("icons", icon)


static func of_story_item(item: StoryItemData) -> StringName:
	return StringName(str(_section("items")[String(item.id)])) if _section("items").has(String(item.id)) else of_icon(item.icon)


## 只有一句話的通知（人物給的、劇情發的）：句子裡提到哪樣東西就是哪一類，提到好幾樣取名字最長的；只提到錢就是錢。
static func named_in(text: String) -> StringName:
	var kind := &""
	var longest := 0
	for item in StoryItems.catalog():
		var title := item.title_text()
		if title.length() > longest and text.contains(title):
			longest = title.length()
			kind = of_story_item(item)
	for item in ConsumableBag.catalog():
		var title := item.display_name_for(Story.language)
		if title.length() > longest and text.contains(title):
			longest = title.length()
			kind = of_icon(item.icon)
	return kind if longest > 0 else MONEY if NoticeText.is_credits_up(text) else &""


static func _lookup(section: String, key: String) -> StringName:
	var kind := StringName(str(_section(section).get(key, "")))
	if kind not in ALL:
		push_warning("[PickupKind] %s 的 %s 沒有「%s」的分類，不畫圖示" % [PATH, section, key])
		return &""
	return kind


static func _section(section: String) -> Dictionary:
	if _table.is_empty():
		_table = RigLibrary.load_json(PATH)
	var found: Variant = _table.get(section, {})
	return found if found is Dictionary else {}
