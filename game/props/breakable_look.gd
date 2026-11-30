class_name BreakableLook
extends RefCounted
## 可破壞物的外觀與記號（BG-83、BG-85，設計見 design/22-living-scenes/DOORS_AND_BREAKABLES.md）。
## 每一件可破壞物都有三個記號：裂縫（crack，細、粗細有變化、有髮絲般的分岔）、腳邊的碎屑（crumbs）、缺角的輪廓（chips）；
## 不可破壞的東西沒有。辨識靠三樣一起，不靠把縫畫粗。牆另外有一塊「補過」的區域（patch）：材質和周圍一樣，
## 靠接縫與新舊色差看出是後來補上的，裂縫長在補過的那一塊上。
## 只算形狀，不畫：依格位決定（同一件每次一樣），隨損壞階段（0 完好、1 受損、2 快破）變長變多。
## joins 是牆和周圍實心地形接在哪裡（ceiling、left、right）：接天花板的牆頂端是接縫而不是缺口，缺角改在露在外面的那一邊。
## 座標是可破壞物的本地座標（原點在底邊中點，往上是負）。

## 損壞階段的門檻（剩下的血量比例）：一受傷就是 1，剩一半以下是 2。
const DAMAGED_BELOW := 1.0
const FAILING_BELOW := 0.5
## 沒有地形材質時的空心磚（世界像素）：每列高度、每塊寬度；相鄰兩列錯開半塊。
const BLOCK_H := 5.0
const BLOCK_W := 8.0
## 裂縫的幾種走向（依格位挑一種）：從上往下折、從一角斜裂、從一點往外放射。
const PATTERNS := ["split", "diagonal", "burst"]
## 主縫起點與尾端的粗細、髮絲分岔的粗細（世界像素）。
const MAIN_WIDTH := Vector2(0.6, 0.25)
const HAIR_WIDTH := 0.24
## 每個損壞階段主縫露出的比例、髮絲分岔的數量。
const REVEAL := [0.55, 0.8, 1.0]
const HAIRS := [2, 4, 6]

var size := Vector2(16, 48)
var wall := false
var stage := 0
var pattern := "split"
var joins: Dictionary = {}
## 沒有地形材質時的空心磚：[{rect: Rect2, shade: float, row: int}]。
var blocks: Array[Dictionary] = []
## 補過的區域（牆才有）：多邊形；fasteners 是補板上的鉚釘或螺絲位置。
var patch := PackedVector2Array()
var fasteners := PackedVector2Array()
## 裂縫：每條是一串點；crack_widths 是每條起點與尾端的粗細（Vector2）。第一條是主縫。
var cracks: Array[PackedVector2Array] = []
var crack_widths: Array[Vector2] = []
## 快破時掉下來的小塊：參差的多邊形（順著主縫拉長、邊緣尖），露出後面的暗處與結構（hole_struts：鋼筋、加強肋或龍骨的線段）。
var holes: Array[PackedVector2Array] = []
var hole_struts: Array[PackedVector2Array] = []
var behind := "rebar"
## 水泥抹補的抹痕（補板上幾道弧形的筆觸）。
var smears: Array[PackedVector2Array] = []
## 很高的焊補板裡的橫向焊縫（每一道是兩點的線段）。
var welds: Array[PackedVector2Array] = []
## 腳邊的碎屑：[{at: Vector2, size: float, shade: float}]。
var crumbs: Array[Dictionary] = []
## 缺角：輪廓上的缺口（多邊形，畫成後面的暗處）。
var chips: Array[PackedVector2Array] = []
## 打破後牆剩下的斷面：地上的一截與（接天花板的牆）從天花板垂下的一截，都是參差的多邊形；箱子沒有。
var stub := PackedVector2Array()
var stub_top := PackedVector2Array()


static func stage_for(ratio: float) -> int:
	if ratio <= FAILING_BELOW:
		return 2
	return 1 if ratio < DAMAGED_BELOW else 0


## 依大小、是不是牆、格位、損壞階段與接到哪裡算出外觀。patch_edge 是補法（ragged 水泥、bead 焊補板、tape 石膏板），見 breakable_patches.json。
static func build(p_size: Vector2, p_wall: bool, cell: Vector2i, p_stage: int, p_joins: Dictionary = {}, patch_edge := "ragged", fastener_count := 0, p_behind := "rebar", smear_count := 0) -> BreakableLook:
	var look := BreakableLook.new()
	look.behind = p_behind if p_wall else "splinter"
	look.size = p_size
	look.wall = p_wall
	look.stage = clampi(p_stage, 0, 2)
	look.joins = p_joins
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell)
	look.pattern = PATTERNS[absi(hash(cell) + 3) % PATTERNS.size()]
	if p_wall:
		look._build_blocks(rng)
		look._build_patch(rng, patch_edge, fastener_count)
		look._build_smears(rng, smear_count)
		look._build_wall_chip(rng)
	else:
		look._build_box_chip(rng)
	look._build_cracks(cell)
	look._build_holes(rng)
	look._build_crumbs(rng, 5 + look.stage * 2, 1.0)
	return look


## 打破後原地留下的殘骸：牆剩參差的一截（接天花板的牆上面也垂下一截），箱子只剩碎片；碎屑比平常多。
static func remains(p_size: Vector2, p_wall: bool, cell: Vector2i, p_joins: Dictionary = {}) -> BreakableLook:
	var look := BreakableLook.new()
	look.size = p_size
	look.wall = p_wall
	look.stage = 3
	look.joins = p_joins
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell) + 7
	if p_wall:
		look.stub = _jagged(p_size.x, 0.0, -1.0, minf(BLOCK_H * 1.9, p_size.y * 0.3), rng)
		if p_joins.get("ceiling", false):
			look.stub_top = _jagged(p_size.x, -p_size.y, 1.0, minf(BLOCK_H * 1.6, p_size.y * 0.25), rng)
	look._build_crumbs(rng, 12, 1.4)
	return look


## 一截參差的斷面：底邊在 base_y，往 direction（-1 往上、1 往下）長出一段段高低不一、頂上略斜的斷塊。
static func _jagged(width: float, base_y: float, direction: float, tallest: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var left := -width * 0.5
	var points := PackedVector2Array([Vector2(-left, base_y), Vector2(left, base_y)])
	var x := left
	while x < -left - 0.01:
		var w := minf(rng.randf_range(2.5, 5.5), -left - x)
		var h := rng.randf_range(1.5, tallest)
		points.append(Vector2(x + minf(0.8, w * 0.3), base_y + direction * h))
		points.append(Vector2(x + w * 0.75, base_y + direction * (h + rng.randf_range(-1.2, 0.8))))
		x += w
	points.append(Vector2(-left, base_y + direction * rng.randf_range(1.5, tallest * 0.6)))
	return points


## 記號齊不齊（給自動檢查用）：三種記號各自有沒有內容。
func marks() -> Dictionary:
	var crack_points := 0
	for line in cracks:
		crack_points += line.size()
	return {"crack": crack_points >= 3, "crumbs": crumbs.size() >= 3, "chips": not chips.is_empty()}


## 所有裂縫的總長（世界像素）：損壞越重越長（自動檢查用）。
func crack_length() -> float:
	var total := 0.0
	for line in cracks:
		for i in range(1, line.size()):
			total += line[i - 1].distance_to(line[i])
	return total


## 補過的區域的外框（沒有補板時是整面）。
func patch_rect() -> Rect2:
	if patch.is_empty():
		return Rect2(-size.x * 0.5, -size.y, size.x, size.y)
	var r := Rect2(patch[0], Vector2.ZERO)
	for p in patch:
		r = r.expand(p)
	return r


func _build_blocks(rng: RandomNumberGenerator) -> void:
	var rows := maxi(2, int(round(size.y / BLOCK_H)))
	var row_h := size.y / rows
	var left := -size.x * 0.5
	var right := size.x * 0.5
	for row in rows:
		var top := -size.y + row * row_h
		var offset := (BLOCK_W * 0.5) if row % 2 == 1 else 0.0
		var x := left - offset
		while x < right - 0.1:
			var x0 := maxf(x, left)
			var x1 := minf(x + BLOCK_W, right)
			blocks.append({"rect": Rect2(x0, top, x1 - x0, row_h), "shade": rng.randf_range(-0.1, 0.1), "row": row})
			x += BLOCK_W


## 補過的那一塊：從底部往上 6 像素起，矮牆佔一半高（至少 24 像素），高的牆（接天花板的隔牆）佔大部分、只在頂端留一條舊牆，
## 上下讀起來是同一面牆補了一大片，而不是一塊板子貼在另一種東西的下半截；左右各留一點原本的牆。
## 補板很高時（焊補板）每 32 像素一道橫向焊縫（welds），是幾片鋼板接起來的。
## ragged（水泥抹補）的邊是不規則的；bead（焊補板）與 tape（石膏板補丁）是方的。
func _build_patch(rng: RandomNumberGenerator, edge: String, fastener_count: int) -> void:
	var inset := clampf(size.x * 0.12, 1.5, 6.0)
	var height := clampf(size.y * 0.5, minf(24.0, size.y - 8.0), 64.0)
	if size.y > 72.0:
		height = size.y - 6.0 - clampf(size.y * 0.16, 10.0, 28.0)
	var rect := Rect2(-size.x * 0.5 + inset, -6.0 - height, size.x - inset * 2.0, height)
	if edge == "ragged":
		var steps := 4
		for i in steps:
			patch.append(Vector2(lerpf(rect.position.x, rect.end.x, float(i) / steps), rect.position.y + rng.randf_range(-1.5, 1.5)))
		for i in steps:
			patch.append(Vector2(rect.end.x + rng.randf_range(-0.8, 0.8), lerpf(rect.position.y, rect.end.y, float(i) / steps)))
		for i in steps:
			patch.append(Vector2(lerpf(rect.end.x, rect.position.x, float(i) / steps), rect.end.y + rng.randf_range(-1.5, 1.5)))
		for i in steps:
			patch.append(Vector2(rect.position.x + rng.randf_range(-0.8, 0.8), lerpf(rect.end.y, rect.position.y, float(i) / steps)))
	else:
		patch = PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	if edge == "bead" and rect.size.y > 40.0:
		var y := rect.end.y - 32.0
		while y > rect.position.y + 12.0:
			welds.append(PackedVector2Array([Vector2(rect.position.x, y), Vector2(rect.end.x, y)]))
			y -= 32.0
	if fastener_count >= 4:
		var m := 1.4
		fasteners = PackedVector2Array([rect.position + Vector2(m, m), Vector2(rect.end.x - m, rect.position.y + m), rect.end - Vector2(m, m), Vector2(rect.position.x + m, rect.end.y - m)])


## 牆的缺角：頂端沒接天花板時缺在頂端一角；接了天花板就缺在露在外面的那一側中段；兩側都貼牆時缺在補板的一角。
func _build_wall_chip(rng: RandomNumberGenerator) -> void:
	var c := clampf(size.x * 0.3, 3.0, 7.0)
	var left := -size.x * 0.5
	var right := size.x * 0.5
	if not joins.get("ceiling", false):
		var corner := -1.0 if rng.randf() < 0.5 else 1.0
		if joins.get("left" if corner < 0.0 else "right", false):
			corner = -corner
		var x := corner * size.x * 0.5
		chips.append(PackedVector2Array([Vector2(x, -size.y), Vector2(x - corner * c, -size.y), Vector2(x - corner * c * 0.55, -size.y + c * 0.45), Vector2(x, -size.y + c * 0.9)]))
		return
	var open_sides: Array[float] = []
	if not joins.get("left", false):
		open_sides.append(-1.0)
	if not joins.get("right", false):
		open_sides.append(1.0)
	if not open_sides.is_empty():
		var side: float = open_sides[rng.randi_range(0, open_sides.size() - 1)]
		var x := left if side < 0.0 else right
		var y := -size.y * rng.randf_range(0.55, 0.75)
		chips.append(PackedVector2Array([Vector2(x, y - c), Vector2(x - side * c * 0.7, y - c * 0.3), Vector2(x - side * c * 0.5, y + c * 0.6), Vector2(x, y + c)]))
		return
	var r := patch_rect()
	chips.append(PackedVector2Array([r.position, r.position + Vector2(c, 0.0), r.position + Vector2(c * 0.4, c * 0.5), r.position + Vector2(0.0, c)]))


func _build_box_chip(rng: RandomNumberGenerator) -> void:
	# 箱子的缺角：上緣某一角被打掉一塊（露出裡面的暗處）。
	var corner := -1.0 if rng.randf() < 0.5 else 1.0
	var x := corner * size.x * 0.5
	var c := minf(size.x, size.y) * 0.28
	chips.append(PackedVector2Array([Vector2(x, -size.y), Vector2(x - corner * c, -size.y), Vector2(x - corner * c * 0.4, -size.y + c * 0.5), Vector2(x, -size.y + c)]))


## 裂縫：依格位挑一種走向，整條路線固定，損壞越重露出越多（打一下是同一條縫變長、多幾根髮絲，不會換一條）。
func _build_cracks(cell: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell) + 31
	var area := patch_rect() if wall else Rect2(-size.x * 0.5, -size.y, size.x, size.y)
	var arms: Array[PackedVector2Array] = []
	match pattern:
		"diagonal":
			var from_left := rng.randf() < 0.5
			arms.append(_wander(Vector2(area.position.x if from_left else area.end.x, area.position.y + area.size.y * 0.08),
				Vector2(area.end.x if from_left else area.position.x, area.end.y - area.size.y * 0.1), area, rng))
		"burst":
			var center := area.position + area.size * Vector2(rng.randf_range(0.35, 0.65), rng.randf_range(0.3, 0.5))
			for angle in [-2.2, -0.6, 1.4]:
				var dir := Vector2.from_angle(angle + rng.randf_range(-0.3, 0.3))
				var reach := minf(area.size.x, area.size.y) * rng.randf_range(0.55, 0.85)
				arms.append(_wander(center, (center + dir * reach).clamp(area.position, area.end), area, rng))
		_:
			arms.append(_wander(Vector2(area.position.x + area.size.x * rng.randf_range(0.35, 0.65), area.position.y + 0.5),
				Vector2(area.position.x + area.size.x * rng.randf_range(0.3, 0.7), area.end.y - 0.5), area, rng))
	var reveal: float = REVEAL[stage]
	for arm in arms:
		var cut := maxi(2, int(ceil(arm.size() * reveal)))
		cracks.append(arm.slice(0, cut))
		crack_widths.append(MAIN_WIDTH)
	# 髮絲：從主縫上的點岔出去，兩三折、很細。
	var hair_rng := RandomNumberGenerator.new()
	hair_rng.seed = hash(cell) + 53
	var main := cracks[0]
	for i in HAIRS[stage]:
		var source: PackedVector2Array = cracks[i % cracks.size()]
		var from := source[clampi(1 + (i * 3) % maxi(1, source.size() - 1), 0, source.size() - 1)]
		var side := -1.0 if i % 2 == 0 else 1.0
		var length := minf(area.size.x, area.size.y) * hair_rng.randf_range(0.18, 0.32)
		var dir := Vector2(side, hair_rng.randf_range(-0.6, 0.8)).normalized()
		var hair := PackedVector2Array([from])
		var p := from
		for k in 3:
			dir = dir.rotated(hair_rng.randf_range(-0.5, 0.5))
			p = (p + dir * length / 3.0).clamp(area.position, area.end)
			hair.append(p)
		cracks.append(hair)
		crack_widths.append(Vector2(HAIR_WIDTH, HAIR_WIDTH * 0.7))
	if main.size() < 2:
		cracks[0] = PackedVector2Array([area.get_center(), area.get_center() + Vector2(0, 2)])


## 從 a 到 b 的一條裂縫：小段小段地走，左右擺動，不會走出 area。
static func _wander(a: Vector2, b: Vector2, area: Rect2, rng: RandomNumberGenerator) -> PackedVector2Array:
	var points := PackedVector2Array([a])
	var steps := maxi(4, int(a.distance_to(b) / 3.5))
	var normal := (b - a).orthogonal().normalized()
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var jitter := rng.randf_range(-1.6, 1.6) * (1.0 - absf(t - 0.5))
		points.append((a.lerp(b, t) + normal * jitter).clamp(area.position, area.end))
	return points


## 快破時掉了一兩小塊：順著主縫拉長、邊緣一尖一凹的多邊形；後面的結構是穿過洞的一兩根線段
## （牆：鋼筋斜穿、加強肋橫穿、龍骨直穿；箱子：斷掉的木條）。
func _build_holes(rng: RandomNumberGenerator) -> void:
	if stage < 2 or cracks.is_empty():
		return
	var main := cracks[0]
	for n in (2 if wall else 1):
		var index := clampi(main.size() / 3 + n * main.size() / 3, 1, main.size() - 1)
		var at := main[index]
		var along := (main[index] - main[index - 1]).normalized()
		if along == Vector2.ZERO:
			along = Vector2.DOWN
		var across := along.orthogonal()
		var r := clampf(minf(size.x, size.y) * 0.16, 2.2, 5.5)
		var poly := PackedVector2Array()
		var points := 9
		for k in points:
			var angle := TAU * k / points + rng.randf_range(-0.2, 0.2)
			var spike := 1.15 if k % 2 == 0 else 0.62
			var radial := Vector2.from_angle(angle)
			var stretched := along * radial.dot(along) * 1.5 + across * radial.dot(across) * 0.85
			poly.append(at + stretched * r * spike * rng.randf_range(0.85, 1.1))
		holes.append(poly)
		var inner := r * 0.55
		match behind:
			"rib":
				hole_struts.append(PackedVector2Array([at + Vector2(-inner, -0.6), at + Vector2(inner, -0.6)]))
			"stud":
				hole_struts.append(PackedVector2Array([at + Vector2(0.4, -inner), at + Vector2(0.4, inner)]))
			"splinter":
				hole_struts.append(PackedVector2Array([at + Vector2(-inner, inner * 0.3), at + Vector2(inner * 0.2, -inner * 0.1)]))
			_:
				# 兩根幾乎平行的鋼筋（一小片鋼筋網），不交叉成記號。
				hole_struts.append(PackedVector2Array([at + Vector2(-inner, -inner * 0.35), at + Vector2(inner, -inner * 0.2)]))
				hole_struts.append(PackedVector2Array([at + Vector2(-inner * 0.9, inner * 0.4), at + Vector2(inner * 0.95, inner * 0.5)]))


## 水泥抹補的抹痕：補板上幾道短的弧形筆觸（抹刀的痕跡），讓補板看得出是手抹上去的。
func _build_smears(rng: RandomNumberGenerator, count: int) -> void:
	if count <= 0 or patch.is_empty():
		return
	var area := patch_rect().grow(-1.0)
	for i in count:
		var c := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
		var radius := rng.randf_range(2.5, 5.0)
		var start := rng.randf_range(-PI, 0.0)
		var arc := PackedVector2Array()
		for k in 5:
			var p := c + Vector2.from_angle(start + k * 0.35) * radius
			arc.append(p.clamp(area.position, area.end))
		smears.append(arc)


func _build_crumbs(rng: RandomNumberGenerator, count: int, scale: float) -> void:
	# 腳邊的碎屑：散在底邊兩側（略超出本體，貼著牆的那一側不超出），大的靠近本體。
	var left := -size.x * 0.5 - (0.0 if joins.get("left", false) else 5.0)
	var right := size.x * 0.5 + (0.0 if joins.get("right", false) else 5.0)
	var center := (left + right) * 0.5
	var half := (right - left) * 0.5
	for i in count:
		var t := (float(i) + rng.randf_range(0.1, 0.9)) / float(count)
		var x := lerpf(left, right, t)
		var near := 1.0 - absf(x - center) / maxf(0.01, half)
		var s := rng.randf_range(1.8, 3.4) * scale * (0.7 + 0.5 * near)
		crumbs.append({"at": Vector2(x, -s * 0.5), "size": s, "shade": rng.randf_range(-0.15, 0.1)})
