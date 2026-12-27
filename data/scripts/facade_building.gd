class_name FacadeBuilding
extends Resource
## 一棟照設計排好的樓（BG-114）：從哪一欄起、用哪一套立面，每一層從左到右各用第幾張模組。
## 主題的 buildings 有寫的欄照這裡蓋，其他欄照原本的規則隨機挑。只有一樓、沒有標準樓層的是棟與棟之間的矮牆。

@export var from_tile: int = 0
@export var facade: FacadeData
## 一樓每一欄的模組編號；幾個就是幾欄寬（一欄 4 格）。
@export var ground: PackedInt32Array = PackedInt32Array()
## 標準樓層，由下往上，每一層的長度和一樓相同。
@export var floors: Array[PackedInt32Array] = []
@export var cap: PackedInt32Array = PackedInt32Array()
## 地面以下還看得到牆的地方（樓梯、下一層）用第幾張標準樓層；-1＝照原本的規則挑。
@export var below: int = -1


## 蓋到 tile 這一欄時是這棟樓的第幾個模組；不在範圍內回傳 -1。
func index_at(tile: int) -> int:
	var index := floori(float(tile - from_tile) / BackWallGeometry.PANEL_TILES)
	return index if index >= 0 and index < ground.size() else -1


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var label := "第 %d 欄起的樓" % from_tile
	if facade == null:
		return PackedStringArray(["%s沒有指定立面" % label])
	if from_tile % BackWallGeometry.PANEL_TILES != 0 or ground.is_empty():
		problems.append("%s要從 %d 的倍數欄開始，而且至少一個模組寬" % [label, BackWallGeometry.PANEL_TILES])
	if facade.open_air:
		return problems
	_check_row(problems, "%s的一樓" % label, ground, facade.ground.size())
	_check_row(problems, "%s的屋簷" % label, cap, facade.cap.size())
	for i in floors.size():
		_check_row(problems, "%s的第 %d 層" % [label, i + 2], floors[i], facade.body.size())
	return problems


func _check_row(problems: PackedStringArray, label: String, row: PackedInt32Array, choices: int) -> void:
	if row.size() != ground.size():
		problems.append("%s有 %d 個模組，這棟樓寬 %d 個" % [label, row.size(), ground.size()])
	for index in row:
		if index < 0 or index >= choices:
			problems.append("%s用了第 %d 張模組，%s 只有 %d 張" % [label, index, facade.id, choices])
