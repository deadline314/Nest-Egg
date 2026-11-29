class_name BreakableLook
extends RefCounted
## 可破壞物的外觀與記號（BG-83，設計見 design/22-living-scenes/DOORS_AND_BREAKABLES.md）。
## 每一件可破壞物都有三個記號：裂縫透光（crack）、腳邊的碎屑（crumbs）、缺角的輪廓（chips）；不可破壞的東西沒有。
## 只算形狀，不畫：依格位決定（同一件每次一樣），隨損壞階段（0 完好、1 受損、2 快破）變長變多。
## 座標是可破壞物的本地座標（原點在底邊中點，往上是負）。

## 損壞階段的門檻（剩下的血量比例）：一受傷就是 1，剩一半以下是 2。
const DAMAGED_BELOW := 1.0
const FAILING_BELOW := 0.5
## 牆的砌塊（世界像素）：每列高度、每塊寬度；相鄰兩列錯開半塊。
const BLOCK_H := 5.0
const BLOCK_W := 8.0
## 縫裡的光（暖色，像後面的燈或剛斷開的新斷面）。
const SEEP := Color(1.0, 0.8, 0.52)

var size := Vector2(16, 48)
var wall := false
var stage := 0
## 砌塊：[{rect: Rect2, shade: float}]（牆才有）。
var blocks: Array[Dictionary] = []
## 裂縫：一條主縫加分岔，每條是一串點。
var cracks: Array[PackedVector2Array] = []
## 透光的破洞（快破時缺掉的砌塊）。
var holes: Array[Rect2] = []
## 腳邊的碎屑：[{at: Vector2, size: float, shade: float}]。
var crumbs: Array[Dictionary] = []
## 缺角：輪廓上的缺口（多邊形，畫成後面的暗色或透光）。
var chips: Array[PackedVector2Array] = []
## 打破後牆剩下的斷面（參差的多邊形，上緣是新斷開的面）；箱子沒有。
var stub := PackedVector2Array()


static func stage_for(ratio: float) -> int:
	if ratio <= FAILING_BELOW:
		return 2
	return 1 if ratio < DAMAGED_BELOW else 0


## 依大小、是不是牆、格位與損壞階段算出外觀。
static func build(p_size: Vector2, p_wall: bool, cell: Vector2i, p_stage: int) -> BreakableLook:
	var look := BreakableLook.new()
	look.size = p_size
	look.wall = p_wall
	look.stage = clampi(p_stage, 0, 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell)
	if p_wall:
		look._build_blocks(rng)
	else:
		look._build_box_chip(rng)
	look._build_cracks(cell)
	look._build_crumbs(rng, 5 + look.stage * 2, 1.0)
	return look


## 打破後原地留下的殘骸：牆剩參差的底兩列，箱子只剩碎片；碎屑比平常多一倍。
static func remains(p_size: Vector2, p_wall: bool, cell: Vector2i) -> BreakableLook:
	var look := BreakableLook.new()
	look.size = p_size
	look.wall = p_wall
	look.stage = 3
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell) + 7
	if p_wall:
		# 斷面：底部一兩塊高的殘牆，上緣是尖銳的高低起伏（像被打斷的磚，不是一排方塊）。
		var left := -p_size.x * 0.5
		look.stub.append(Vector2(-left, 0.0))
		look.stub.append(Vector2(left, 0.0))
		# 一段段斷開的磚：每段有自己的高度，頂上略斜的平台，段與段之間是斜的斷口。
		var x := left
		while x < -left - 0.01:
			var w := minf(rng.randf_range(2.5, 5.5), -left - x)
			var h := rng.randf_range(1.5, BLOCK_H * 1.9)
			look.stub.append(Vector2(x + minf(0.8, w * 0.3), -h))
			look.stub.append(Vector2(x + w * 0.75, -h + rng.randf_range(-0.8, 1.2)))
			x += w
		look.stub.append(Vector2(-left, -rng.randf_range(1.5, BLOCK_H)))
	look._build_crumbs(rng, 12, 1.4)
	return look


## 記號齊不齊（給自動檢查用）：三種記號各自有沒有內容。
func marks() -> Dictionary:
	var crack_points := 0
	for line in cracks:
		crack_points += line.size()
	return {"crack": crack_points >= 3, "crumbs": crumbs.size() >= 3, "chips": not chips.is_empty()}


func _build_blocks(rng: RandomNumberGenerator) -> void:
	var rows := maxi(2, int(round(size.y / BLOCK_H)))
	var row_h := size.y / rows
	var left := -size.x * 0.5
	var right := size.x * 0.5
	# 會鬆脫凸出的那一塊（中段某一列），和頂端缺掉的那一塊。
	var loose_row := rows - 1 - rng.randi_range(2, maxi(2, rows / 2))
	var missing_top := rng.randi_range(0, 1)
	for row in rows:
		var top := -size.y + row * row_h
		var offset := (BLOCK_W * 0.5) if row % 2 == 1 else 0.0
		var x := left - offset
		var index := 0
		while x < right - 0.1:
			var x0 := maxf(x, left)
			var x1 := minf(x + BLOCK_W, right)
			var rect := Rect2(x0, top, x1 - x0, row_h)
			var skip := row == 0 and index == missing_top and x1 - x0 > 2.0
			if skip:
				# 頂端缺一塊：缺口就是輪廓上的缺角。
				chips.append(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), Vector2(rect.end.x, rect.end.y - 1.0), Vector2(rect.position.x, rect.end.y)]))
			else:
				if row == loose_row and (x0 <= left + 0.1 or x1 >= right - 0.1):
					# 鬆脫的那塊往外凸 1 像素：輪廓上的另一個不規則處。
					rect.position.x += -1.0 if x0 <= left + 0.1 else 1.0
					loose_row = -1
				blocks.append({"rect": rect, "shade": rng.randf_range(-0.1, 0.1), "row": row})
			x += BLOCK_W
			index += 1
	if stage >= 2:
		# 快破時中段掉了兩塊：透出後面的光。
		var candidates: Array[int] = []
		for i in blocks.size():
			var row: int = blocks[i].get("row", 0)
			if row >= 2 and row <= rows - 3:
				candidates.append(i)
		for n in mini(2, candidates.size()):
			var pick: int = candidates[(n * 3 + rng.randi_range(0, 2)) % candidates.size()]
			var rect: Rect2 = blocks[pick]["rect"]
			holes.append(rect.grow(-0.5))
			blocks[pick]["hole"] = true


func _build_box_chip(rng: RandomNumberGenerator) -> void:
	# 箱子的缺角：上緣某一角被打掉一塊（露出裡面的暗處）。
	var corner := -1.0 if rng.randf() < 0.5 else 1.0
	var x := corner * size.x * 0.5
	var c := minf(size.x, size.y) * 0.28
	chips.append(PackedVector2Array([Vector2(x, -size.y), Vector2(x - corner * c, -size.y), Vector2(x - corner * c * 0.4, -size.y + c * 0.5), Vector2(x, -size.y + c)]))
	if stage >= 2:
		var y := -size.y * rng.randf_range(0.3, 0.5)
		holes.append(Rect2(-size.x * 0.18, y, size.x * 0.22, 3.0))


func _build_cracks(cell: Vector2i) -> void:
	# 主縫從上緣往下折：整條路線依格位固定，損壞越重露出越長（完好一半、受損四分之三、快破幾乎到底），
	# 所以打一下是「同一條縫變長」，不會換一條。受損後多一條分岔，快破時再一條。
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell) + 31
	var reach: float = [0.5, 0.75, 0.92][stage] * size.y
	var step := maxf(2.0, size.y / 9.0)
	var x := rng.randf_range(-0.15, 0.15) * size.x
	var y := -size.y + 1.0
	var path := PackedVector2Array([Vector2(x, y)])
	var lean := 1.0
	while y < -2.0:
		y = minf(y + step * rng.randf_range(0.7, 1.2), -1.0)
		lean = -lean
		x = clampf(x + lean * rng.randf_range(1.5, 3.0), -size.x * 0.4, size.x * 0.4)
		path.append(Vector2(x, y))
	var main := PackedVector2Array([path[0]])
	for i in range(1, path.size()):
		main.append(path[i])
		if path[i].y >= -size.y + reach:
			break
	cracks.append(main)
	if stage >= 1 and main.size() > 2:
		var from := main[main.size() / 2]
		var side := 1.0 if from.x < 0.0 else -1.0
		cracks.append(PackedVector2Array([from, from + Vector2(side * size.x * 0.2, step * 0.6), from + Vector2(side * size.x * 0.34, step * 1.4)]))
	if stage >= 2 and main.size() > 3:
		var from2 := main[1]
		var side2 := -1.0 if from2.x > 0.0 else 1.0
		cracks.append(PackedVector2Array([from2, from2 + Vector2(side2 * size.x * 0.25, step * 0.5), from2 + Vector2(side2 * size.x * 0.38, step * 0.2)]))


func _build_crumbs(rng: RandomNumberGenerator, count: int, scale: float) -> void:
	# 腳邊的碎屑：散在底邊兩側（略超出本體），大的靠近本體。
	var half := size.x * 0.5 + 5.0
	for i in count:
		var t := (float(i) + rng.randf_range(0.1, 0.9)) / float(count)
		var x := lerpf(-half, half, t)
		var near := 1.0 - absf(x) / half
		var s := rng.randf_range(1.8, 3.4) * scale * (0.7 + 0.5 * near)
		crumbs.append({"at": Vector2(x, -s * 0.5), "size": s, "shade": rng.randf_range(-0.15, 0.1)})
