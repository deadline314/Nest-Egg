class_name WeaponGrantData
extends Resource
## 章節武器取得（NE-433）：地圖上一個字元放一處（字元表見 design/22-living-scenes/MAP_GLYPHS.md）。
## 劇情旗標成立前看不到也撿不到；撿到後切換過去，並且寫進檢查點的裝備，死亡重來、換區域、讀檔都還在。
## 新增一章的槍只要新增一份資料、在地圖放字元，不改程式。

@export var id: StringName = &""
@export var weapon: WeaponData
## 這個劇情旗標成立後才出現（空白＝一開始就在）。旗標要有人寫（劇情場景或機關），連續性檢查會核對。
@export var requires_flag: StringName = &""
## 第一次拿到這把槍時的一句引導；可用 {動作} 佔位符顯示玩家目前的按鍵。空白＝不提示。
## 暫定字：文字由故事線寫定（2026-11-30 起玩家看得到的文字歸故事線）。
@export var hint: String = ""
@export var localized_hints: Dictionary[String, String] = {}


func hint_for(language: String) -> String:
	return StoryLocale.optional_text(localized_hints, language, hint)


## 資料問題的清單（空＝沒問題）；每一項都指出是哪一筆資料。
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var where := resource_path if not resource_path.is_empty() else String(id)
	if id == &"":
		problems.append("%s：沒有 id" % where)
	if weapon == null:
		problems.append("%s：沒有指定武器" % where)
	elif weapon.resource_path.is_empty():
		problems.append("%s：武器不是存檔的資源，讀檔時找不回來" % where)
	return problems
