class_name FacadeData
extends Resource
## 建築立面：以「模組」組成一棟樓，每個模組寬 4 格（64 邏輯像素）。
##   ground：一樓（店面、鐵捲門、入口），高 GROUND_HEIGHT
##   body：標準樓層，往上重複，高 BODY_HEIGHT
##   cap：女兒牆／屋簷，高 CAP_HEIGHT
## 這三個高度是預設值；和主角站在同一條地面線上的樓要蓋成她用得到的大小，用 ground_height 等欄位另外寫（BG-124）。
## 每個欄位可放多個變化，依位置固定挑選。每張貼圖可附 `_glow.png`（窗光、霓虹，自發光）與 `_n.png`（法線）。

const MODULE_WIDTH := 64.0
const GROUND_HEIGHT := 40.0
const BODY_HEIGHT := 32.0
const CAP_HEIGHT := 8.0

@export var id: StringName = &""
@export var display_name: String = ""
@export_file("*.png") var ground: PackedStringArray = PackedStringArray()
@export_file("*.png") var body: PackedStringArray = PackedStringArray()
@export_file("*.png") var cap: PackedStringArray = PackedStringArray()
## 地面以下（坑、井、下一層）露出的牆，高 BODY_HEIGHT（NE-462：貨梯坑裡不該是樓上的窗）。空白時沿用 body。
@export_file("*.png") var below: PackedStringArray = PackedStringArray()
## 屋頂線不要像階梯（NE-462）：每棟樓寬 1～3 個模組不等、每一欄的一樓模組各自挑，一整排看起來不是同一張壁紙。
## 預設 false：照原本兩個模組一棟、整齊的規則（其他立面的畫面不變）。
@export var varied_roofline := false
@export var ground_height := GROUND_HEIGHT
@export var body_height := BODY_HEIGHT
## 地面以下那幾層（below）每層多高（像素）；0 代表和 body_height 一樣。屋頂後面是隔一條街的樓（畫得小）、腳下是自己這棟（正常大小）時用。
@export var below_height := 0.0
@export var cap_height := CAP_HEIGHT
## 棟與棟之間的矮牆：不是樓、沒有門，故意比主角矮，上面才露得出天際線（一樓要放得下門的檢查不管它）。
@export var low_wall := false
## 這一段沒有樓，直接看到天空（玻璃邊緣的吊掛步道）；不用貼圖。
@export var open_air := false
## 隔一條街的樓（BG-124，例如屋頂女兒牆後面）：一樓沉在牆後看不到，只露出上面幾層、照原本的小尺寸。
## 不是主角用得到大小的樓（一樓要放得下門的檢查不管它），窗光照一般立面的方式閃，不當成一戶一戶。
@export var distant := false
## 一樓以上（樓層、屋簷、地面以下）乘上的顏色：隔一條街的樓暗一階用。
@export var tone := Color.WHITE
## 一樓會照到街上的東西（亮著的店面、門燈）：模組檔名 → (離模組左緣, 離地高度, 強度)，顏色是這棟樓的窗光。由立面工具寫入。
@export var lights: Dictionary[String, Vector3] = {}
@export var light_color := Color(1, 0.9, 0.7)
## 一樓打不開的門（釘木板、上鎖，BG-165）：模組檔名 → (門中央離模組左緣, 門寬)。由立面工具寫入；真的出入口不能開在這裡。
@export var barred: Dictionary[String, Vector2] = {}


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("立面缺少 id")
	if open_air:
		return problems
	if ground.is_empty() or body.is_empty() or cap.is_empty():
		problems.append("立面 %s 的 ground／body／cap 都至少要有一張" % id)
	if minf(ground_height, minf(body_height, cap_height)) <= 0.0:
		problems.append("立面 %s 的高度要大於 0（一樓 %s、樓層 %s、屋簷 %s）" % [id, ground_height, body_height, cap_height])
	for group in [ground, body, cap, below]:
		for path in group:
			if not ResourceLoader.exists(path):
				problems.append("立面 %s 的貼圖不存在：%s" % [id, path])
	return problems


static func glow_path(path: String) -> String:
	return path.get_basename() + "_glow." + path.get_extension()


static func pick(paths: PackedStringArray, key: int) -> String:
	return paths[absi(key) % paths.size()] if not paths.is_empty() else ""
