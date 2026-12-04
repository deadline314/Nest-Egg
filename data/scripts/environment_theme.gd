class_name EnvironmentTheme
extends Resource
## 關卡的環境主題：依欄位範圍切成區段，每段指定地形材質與建築立面。
## 關卡沒有指定主題時，沿用原本的單一金屬面板與程式繪製立面。

@export var zones: Array[EnvZone] = []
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
## 遠景天空有幾排飛行車流（0～3，BG-114）：會動的光點也算進畫面總量，安靜的地方可以沒有。
@export_range(0, 3) var sky_traffic := 3
## 高架走道的落地柱踩在後面那棟樓的屋頂上（BG-114），不再一根一根插到街上、從畫面上緣切到地面。背後沒有樓的地方照舊落地。
@export var deck_posts_on_roofs := false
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


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if zones.is_empty():
		problems.append("環境主題沒有任何區段")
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
