class_name EnvironmentTheme
extends Resource
## 關卡的環境主題：依欄位範圍切成區段，每段指定地形材質與建築立面。
## 關卡沒有指定主題時，沿用原本的單一金屬面板與程式繪製立面。

@export var zones: Array[EnvZone] = []
## 照設計排好的樓（BG-114）：一棟一種窗型，亮窗成組，棟與棟之間留空。沒寫到的欄照區段的立面隨機挑。
@export var buildings: Array[FacadeBuilding] = []
## 走道的落地柱不能立在前面的欄（x＝從、y＝到，含兩端）：看板、攤子、櫃台被柱子切成兩半就看不懂（BG-114）。
@export var clear_fronts: Array[Vector2i] = []
## 店面和店面的交界（欄，要是一個模組的左緣）：在那裡立一根雨水管，兩張牆的接縫藏在管子和它的影子裡。
@export var downpipes: PackedInt32Array = PackedInt32Array()
## 道具資料夾（地圖 JSON 的 props 以 id 在這裡找）。
@export_dir var prop_dir: String = "res://data/environment/props"
## 額外的道具資料夾（例如各場景的專屬物件）；先找 prop_dir，找不到再依序找這裡。
@export var extra_prop_dirs: PackedStringArray = PackedStringArray()
## 背景視差層（由遠到近）。空陣列時沿用程式繪製的天際線。
@export var backdrop: Array[BackdropLayer] = []
## 照片天空（左右無縫的長條，壓在程式天空漸層上）。空白時只用程式天空。
@export var sky: BackdropLayer
## 建築要不要被單向平台墊高。預設不要：建築站在實心地面上，高處的走道另外用托架或吊索支撐。
## 舊關卡的招牌與掛牆物是照「樓跟著平台長高」擺的，所以它們的主題保留舊規則（true）。
@export var facades_follow_platforms := false
## 白天的室外（NE-462）：遠方的天穹巨塔畫成白天看得出來的灰藍剪影（沒有夜裡的洋紅光帶與青色光環），信標照舊。
@export var daytime := false
## 天空自己就畫完整了（雲海上面）：不加程式畫的天穹巨塔、探照燈和車流。
@export var open_sky := false
## 室外立面自己的環境光（NE-462）：立面模組再疊一層不受場景光影響的淡淡自發光（顏色 × alpha 的強度），
## 暗處照立面本身的明暗加亮、燈下幾乎不變，所以輪廓讀得出來又不過曝；不影響角色、道具、地面與室內牆。
## 很暗的室外用冷色、低強度，不必加燈。預設 alpha 0＝不加。
@export var facade_ambient := Color(0, 0, 0, 0)


## 指定欄所在的區段（from_tile 最大且 <= tile 者）。沒有區段時回傳 null。
func zone_at(tile: int) -> EnvZone:
	var result: EnvZone = null
	for zone in zones:
		if zone != null and zone.from_tile <= tile and (result == null or zone.from_tile >= result.from_tile):
			result = zone
	return result


## 這一區寬 width 格，是不是整區都照設計一棟一棟排好（只替幾扇門蓋樓的不算）。
func is_arranged(width: int) -> bool:
	var arranged := 0
	for building in buildings:
		arranged += building.ground.size() * BackWallGeometry.PANEL_TILES if building != null else 0
	return arranged >= width


## 蓋在指定欄的樓；沒有排到回傳 null（照原本的規則）。
func building_at(tile: int) -> FacadeBuilding:
	for building in buildings:
		if building != null and building.index_at(tile) >= 0:
			var problems := building.validate()
			if problems.is_empty():
				return building
			# 寫錯的樓不蓋，照原本的規則隨機鋪；記錯誤指出哪一區、哪一棟，不然畫面上只是悄悄變回舊的牆。
			push_error("[EnvironmentTheme] %s：%s" % [resource_path, "；".join(problems)])
			return null
	return null


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if zones.is_empty():
		problems.append("環境主題沒有任何區段")
	for building in buildings:
		problems.append_array(building.validate() if building != null else PackedStringArray(["環境主題的樓有空項目"]))
	for tile in downpipes:
		if tile % BackWallGeometry.PANEL_TILES != 0 or building_at(tile) == null:
			problems.append("第 %d 欄的雨水管不在一間店面的左緣" % tile)
	if sky != null:
		problems.append_array(sky.validate())
	for layer in backdrop:
		if layer == null:
			problems.append("環境主題的背景層清單有空項目")
		else:
			problems.append_array(layer.validate())
	var last := -1
	for zone in zones:
		if zone == null:
			problems.append("環境主題的區段清單有空項目")
			continue
		problems.append_array(zone.validate())
		if zone.from_tile < last:
			problems.append("環境區段沒有依起點由小到大排列（%d）" % zone.from_tile)
		last = maxi(last, zone.from_tile)
	return problems


## 各區都找得到的共用小物件包（紙張、杯碗、紙箱、便條）；id 以 common__ 開頭。
const COMMON_PROP_DIR := "res://data/environment/scene_props/common"


## 道具搜尋順序：主資料夾、額外資料夾，最後是共用小物件包。
func prop_dirs() -> PackedStringArray:
	var dirs := PackedStringArray([prop_dir])
	dirs.append_array(extra_prop_dirs)
	if not dirs.has(COMMON_PROP_DIR):
		dirs.append(COMMON_PROP_DIR)
	return dirs
