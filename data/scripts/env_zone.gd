class_name EnvZone
extends Resource
## 環境區段：從 from_tile 欄起（到下一個區段之前）使用哪一組地形材質與建築立面。

@export var from_tile: int = 0
@export var material: TerrainMaterialData
## 室外立面（街邊建築）；空陣列時退回原本的程式繪製。
@export var facades: Array[FacadeData] = []
## 這一段每棟樓的標準樓層數，照棟的順序輪流用（BG-114：哪裡是矮店屋、哪裡是整面高牆由資料決定，走道才有牆可以靠）。
## 空白時照原本的規則隨機高低。
@export var facade_floors: PackedInt32Array = PackedInt32Array()
## 室內牆面貼圖（可平鋪）；空白時沿用預設金屬牆板。
@export_file("*.png") var interior: String = ""
## 室內牆面貼圖的解析度倍率（貼圖像素 ÷ 邏輯像素）。
@export_range(1, 16) var interior_scale: int = 4
## 室內牆面鏤空（露出夜景）的機率。
@export_range(0.0, 1.0) var hole_chance: float = 0.22
## 備註：這一段是什麼地方（例如「屋頂巷弄」）。
@export var label: String = ""


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if material == null:
		problems.append("區段「%s」沒有指定地形材質" % label)
	else:
		problems.append_array(material.validate())
	for count in facade_floors:
		if count < 1 or count > 12:
			problems.append("區段「%s」的 facade_floors 要在 1～12 之間（目前有 %d）" % [label, count])
	for facade in facades:
		if facade == null:
			problems.append("區段「%s」的立面清單有空項目" % label)
		else:
			problems.append_array(facade.validate())
	if not interior.is_empty() and not ResourceLoader.exists(interior):
		problems.append("區段「%s」的室內牆面貼圖不存在：%s" % [label, interior])
	return problems
