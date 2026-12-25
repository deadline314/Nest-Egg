class_name PropData
extends Resource
## 場景道具：一張貼圖（4 倍解析度）+ 可選的自發光層、法線、光源、單向平台與牆上的影子。
## 地圖 JSON 的 props 清單以 id 擺放；新增道具只需要這份資料與圖片。
##
## 貼圖的左上角對齊 size 的左上角，logical size 是遊戲裡的大小（貼圖會縮成 size）。

enum Layer { BACK, FRONT, FLOOR }

const TEXTURE_SCALE := 4

@export var id: StringName = &""
@export var display_name: String = ""
@export_file("*.png") var texture: String = ""
## 遊戲中的大小（邏輯像素）。
@export var size: Vector2 = Vector2(16, 16)
## BACK：在角色後面；FRONT：在所有角色、子彈、霧與雨的前面，不透明（NE-402）。
## FLOOR：貼在地板頂面上的痕跡（腳印），畫在地形上面、所有角色的腳底下；擺的時候用 dy 往下移到那條邊上。
## 前景擺設只能放在不擋戰鬥判讀的位置（畫面上緣、走道外緣），不靠半透明解決。
@export var layer: Layer = Layer.BACK
## 有同名 `_glow.png` 時自動疊上自發光層。
@export var has_glow: bool = false
## 圖上有要讀的字（招牌）：按鍵提示讓開，不疊在字上。
@export var keep_clear: bool = false
@export var glow_intensity: float = 1.6
## 閃爍強度（0 不閃）。
@export_range(0.0, 1.0) var flicker: float = 0.0
## 光源（radius 為 0 代表沒有）。位置相對於道具左上角。
@export var light_color: Color = Color(1, 0.75, 0.4)
@export var light_radius: float = 0.0
@export var light_energy: float = 0.8
@export var light_offset: Vector2 = Vector2.ZERO
## 自己有火或電池的光（燈籠、蠟燭、收音機）：街上供電不足或停電時照樣亮，不跟著隨機熄掉。
@export var own_power: bool = false
## 單向平台（逃生梯平台、雨棚）：x、y、寬、高，相對道具左上角；寬度為 0 代表沒有。
@export var platform: Rect2 = Rect2()
## 被重彈轟飛的人會撞上的範圍（成疊的貨、貨櫃；NE-593），平常照樣走得過去；寬度為 0 代表沒有。
@export var backstop: Rect2 = Rect2()
## 被風吹的搖動幅度（頂端的位移，邏輯像素；0 = 不搖）。植物用，由共用的著色器處理，不增加每影格的腳本。
@export_range(0.0, 8.0) var sway: float = 0.0
## 懸掛物（衣繩、燈籠串、纜線）：搖動改成頂端固定、底部擺動。
@export var sway_hang: bool = false
## 自發光層帶「窗光生命」：一部分區塊緩慢閃爍，純紅的點（信標、警示燈）規律明滅。
@export var glow_life: bool = false
## 螢幕掃描強度：自發光層上有一條較亮的橫帶緩慢上移（看板、螢幕、販賣機）。0 = 不掃描。
@export_range(0.0, 1.0) var glow_scan: float = 0.0
## 水窪：自發光層（霓虹倒影）上有雨滴漣漪向外擴散。
@export var ripple: bool = false
## BG-25：來源貼圖 UV 的局部水柱與承接面；零矩形表示保持原靜態圖。
@export var flow_region: Rect2 = Rect2()
@export var flow_surface: Rect2 = Rect2()
## 水柱原圖亮部只保留克制反光，不模仿發光彈道。
@export_range(0.0, 1.0) var flow_glow_gain: float = 0.4

## 滴水的出水口最多可以高過貼圖、承接面最多可以低過貼圖幾倍的貼圖高（天花板漏水、高處的破管滴到地上）。
const DRIP_HEIGHT_MAX := 8.0
## 滴水：水滴從 drip_from 落到 drip_to（貼圖的 0～1 座標，drip_to 是承接的水面；drip_from.y 可以是負的：水從貼圖上方的天花板落下），drip_period 秒一滴；0 = 不滴。
@export var drip_from: Vector2 = Vector2.ZERO
@export var drip_to: Vector2 = Vector2.ZERO
@export_range(0.0, 10.0, 0.1) var drip_period: float = 0.0

## 冒蒸汽（煙囪、通風管）；位置相對於道具左上角。
@export var steam: bool = false
@export var steam_offset: Vector2 = Vector2.ZERO
## 噴口水平散布半徑（世界像素）；窄壺嘴可單獨限制。
@export_range(0.0, 8.0) var steam_spread: float = 2.0
## 一縷一縷的熱氣（NE-462）：每一縷的起點，貼圖的 0～1 座標（碗、杯的湯面中間）。有寫就畫細的熱氣（SteamWisp），
## 不再噴一團團的蒸汽粒子；過場舞台用到同一張圖時也自動有。steam_wisp_size：一縷的寬、高（世界像素）。
@export var steam_wisps: PackedVector2Array = PackedVector2Array()
@export var steam_wisp_size: Vector2 = Vector2(16.0, 26.0)
## 熱氣的濃度：1＝一碗湯；滾著的大鍋可以更濃。
@export_range(0.3, 2.0) var steam_wisp_strength: float = 1.0
## 會動的小火苗從哪裡長出來（世界像素，從擺設左上角算起；PropFlame）：爐口的火。燈光照 light_* 另外寫。
@export var flames: PackedVector2Array = PackedVector2Array()
## 呼吸（NE-462）：貼圖裡一塊範圍（UV：x, y, 寬, 高）以底邊為基準緩慢起伏，睡著的貓、狗用。
## breathe_amount：吸氣時頂邊升高多少（範圍高度的比例，0～0.25）；breathe_period：一次呼吸幾秒（2～10）。範圍寬度 0＝不呼吸。
@export var breathe_region: Rect2 = Rect2()
@export_range(0.0, 0.25) var breathe_amount: float = 0.04
@export_range(2.0, 10.0) var breathe_period: float = 3.6
## 轉動（BG-124）：貼圖裡一圈範圍（通風扇的扇葉）有一道跟著葉片轉的明暗，前面的護網不動。
## spin_region 是那一圈的外接矩形（UV，寬 0＝不轉）；spin_blades：葉片數（2～12）；spin_speed：每秒幾圈（0.1～3）。
@export var spin_region: Rect2 = Rect2()
@export_range(2, 12) var spin_blades: int = 7
@export_range(0.1, 3.0) var spin_speed: float = 0.6
## 只有一小塊會被風吹、被碰到會晃（BG-113）：攤車上的布、燈泡、雨棚的垂邊。最多 8 塊，貼圖 0～1 的範圍，上緣是固定的那一端；
## part_sway 是下緣的位移（世界像素）；室內沒有風的寫 0，再寫 nudge：只有被碰到才動。和整件一起搖的 sway 擇一。
@export var sway_parts: Array[Rect2] = []
@export_range(0.0, 6.0) var part_sway: float = 1.2
## sway_parts 的每一塊旁邊都是空的（一件一件掛著的衣服）：整件一起移動，邊緣不固定。
@export var sway_loose: bool = false
## 被擦過會晃一下再停（疊起來的椅子）：沒有風、平常不動。數字是晃動的輕重，和 sway 同一個刻度。
## 整件晃：底端固定，sway_hang 為真時頂端固定（掛鍋架）；有 sway_parts 時只有那幾塊晃。
@export_range(0.0, 6.0) var nudge: float = 0.0
## 裡面有動物（BG-113 PropCritter）：主角進到這個距離（世界像素）會抬頭、附近大聲響會縮起來；0＝沒有。
## 需要 <貼圖>_awake 與 <貼圖>_hide 兩張同畫布的圖。
@export var critter_range: float = 0.0
## 是否依光源在背後的牆上投影（WallShadows）。擺設不掛遮光體：側視畫面裡會把自己和背後的牆蓋成一團黑（BG-141）。
## 給離牆站著的擺設（推車、桌椅、木箱、機車）；貼在牆上的東西
## （鐵捲門、招牌、水管、告示）不要開，不然會像浮在牆前面。
@export var wall_shadow: bool = false
## 站在地面上時腳下有沒有接地陰影（PropGrounding）。本身就是地面的一部分（地墊、排水溝蓋）或會自己發光照亮地面的可以關掉。
@export var ground_shadow: bool = true
## 看板上由遊戲用字型畫的字（BG-140，PropCaption）：直排，一個字串是一行，從右往左排；貼圖上不畫字，才不會缺筆畫、也看得清楚。
@export var caption: PackedStringArray = PackedStringArray()
## 字的範圍（世界像素，從擺設左上角算起），字的大小由它決定；顏色超過 1 的部分會泛光。
@export var caption_rect: Rect2 = Rect2()
@export var caption_color: Color = Color(0.9, 0.96, 1.0)
## 裝飾分類（預覽與檢查用）。
@export var category: StringName = &"street"
## 圖上自己已經有乾淨的深色描線（沒有白邊）：不再換外框的顏色，不然很小的東西會把裡面的顏色拉到邊上。
@export var inked := false
## 打起來會怎樣（BG-146，PropImpact）：light 打得壞、bell 引得到人、power 通電、puddle 導電的積水、water 水管漏水、steam 噴蒸汽、hang 射斷掉下來、
## glass／wood／box／paper／metal／stone／sand 掉碎塊破洞、arc 跳電、cloth 凹一下再彈回來、swing 吊著的晃、screen 螢幕花掉（BG-151）。可以寫好幾種；每一種的樣子在 data/environment/prop_impacts.json。
@export var impacts: PackedStringArray = PackedStringArray()
## 露在外面會跳電的那一點（impacts 有 arc；貼圖 0～1 的位置），例如避雷針的尖端。
@export var arc_from: Vector2 = Vector2(0.5, 0.0)
## 電弧平常會落在自己身上的哪幾點（貼圖上的比例）；空的就沿著桿子往下跳一小段。
@export var arc_to := PackedVector2Array()
## 跳電時照亮四周與自己多少（1＝照深色的鋼架）；淺色的箱子要調低，不然整件變成一片白。
@export_range(0.0, 1.0) var arc_light := 1.0
## 哪一塊是玻璃（impacts 有 glass；貼圖 0～1 的範圍）：打在上面裂開，打在外面的是框。預設整張。
@export var glass_region: Rect2 = Rect2(0.0, 0.0, 1.0, 1.0)
## 哪一塊是別種材質（貼圖 0～1 的範圍 → 材質）：打在上面留那種材質的痕跡，例如紙箱底下的木棧板；材質寫空字串是兩疊之間的縫，痕跡會移到旁邊。沒寫到的地方用 impacts 的第一種。
@export var scar_regions: Dictionary[Rect2, StringName] = {}
## 一台一台的螢幕（impacts 有 screen；貼圖 0～1 的範圍，最多 8 台）：打到哪一台就壞哪一台。不寫＝整張是一台。
@export var screens: Array[Rect2] = []


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("道具缺少 id")
	if texture.is_empty() or not ResourceLoader.exists(texture):
		problems.append("道具 %s 的貼圖不存在：%s" % [id, texture])
	elif has_glow and not ResourceLoader.exists(glow_path()):
		problems.append("道具 %s 標示有自發光層，但找不到：%s" % [id, glow_path()])
	if size.x <= 0.0 or size.y <= 0.0:
		problems.append("道具 %s 的大小無效" % id)
	if steam and not steam_spread_valid():
		problems.append("道具 %s 蒸汽散布無效" % id)
	if has_local_flow() and not local_flow_valid():
		problems.append("道具 %s 局部水流 UV 無效" % id)
	if not impacts.is_empty() and not PropImpact.problem(self).is_empty():
		problems.append("道具 %s 的反應有問題：%s" % [id, PropImpact.problem(self)])
	for region: Rect2 in scar_regions:
		if not region.has_area() or not Rect2(Vector2.ZERO, Vector2.ONE).encloses(region) or not (scar_regions[region].is_empty() or PropImpact.SCARS.has(scar_regions[region])):
			problems.append("道具 %s 的 scar_regions 要在貼圖 0～1 之內，材質要是 %s：%s → %s" % [id, PropImpact.SCARS, region, scar_regions[region]])
	if screens.size() > 8 or not screens.all(func(r: Rect2) -> bool: return r.has_area() and Rect2(Vector2.ZERO, Vector2.ONE).encloses(r)):
		problems.append("道具 %s 的 screens 最多 8 台，都要在貼圖 0～1 之內" % id)
	if not caption.is_empty() and not caption_problem().is_empty():
		problems.append("道具 %s 的看板字有問題：%s" % [id, caption_problem()])
	for check: Array in [["熱氣", steam_wisps_problem() if not steam_wisps.is_empty() else ""], ["呼吸", breathe_problem() if breathe_region.size.x > 0.0 else ""],
			["轉動", spin_problem() if spin_region.size.x > 0.0 else ""],
			["局部擺動", sway_parts_problem() if not sway_parts.is_empty() else ""], ["動物反應", critter_problem() if critter_range > 0.0 else ""]]:
		if not str(check[1]).is_empty():
			problems.append("道具 %s 的%s有問題：%s" % [id, check[0], check[1]])
	return problems


func critter_texture(mood: String) -> String:
	return "%s_%s.%s" % [texture.get_basename(), mood, texture.get_extension()]


## 動物反應的資料哪裡不對；沒問題回傳空字串。
func critter_problem() -> String:
	if not is_finite(critter_range) or critter_range <= 0.0 or critter_range > 320.0:
		return "critter_range 要在 0～320 之間（%s）" % critter_range
	for mood in ["awake", "hide"]:
		if not ResourceLoader.exists(critter_texture(mood)):
			return "找不到 %s" % critter_texture(mood)
	return ""


## 局部擺動的資料哪裡不對；沒問題回傳空字串。
func sway_parts_problem() -> String:
	if sway_parts.size() > 8:
		return "sway_parts 最多 8 塊（%d）" % sway_parts.size()
	for part in sway_parts:
		if not part.position.is_finite() or not part.size.is_finite() or part.size.x <= 0.0 or part.size.y <= 0.0 \
				or not Rect2(Vector2.ZERO, Vector2.ONE).encloses(part):
			return "sway_parts 的 %s 不在貼圖 0～1 之內" % part
	if not is_finite(part_sway) or part_sway < 0.0 or part_sway > 6.0 or (part_sway == 0.0 and nudge <= 0.0):
		return "part_sway 要在 0～6 之間（%s），寫 0（沒有風）時要有 nudge" % part_sway
	return ""


## 看板字的資料哪裡不對；沒問題回傳空字串。
func caption_problem() -> String:
	for line in caption:
		if line.is_empty():
			return "caption 有一行是空的"
	if not caption_rect.position.is_finite() or not caption_rect.size.is_finite() or caption_rect.size.x <= 0.0 or caption_rect.size.y <= 0.0 \
			or not Rect2(Vector2.ZERO, size).encloses(caption_rect):
		return "caption_rect %s 不在擺設範圍 %s 內" % [caption_rect, size]
	return ""


func glow_path() -> String:
	return texture.get_basename() + "_glow." + texture.get_extension()


func has_local_flow() -> bool:
	return flow_region.size != Vector2.ZERO


func local_flow_valid() -> bool:
	if not is_finite(flow_glow_gain) or flow_glow_gain < 0.0 or flow_glow_gain > 1.0:
		return false
	for rect in [flow_region, flow_surface]:
		if not rect.position.is_finite() or not rect.size.is_finite() or rect.size.x <= 0.0 or rect.size.y <= 0.0:
			return false
		if not Rect2(Vector2.ZERO, Vector2.ONE).encloses(rect):
			return false
	return flow_surface.position.y >= flow_region.end.y


func has_drip() -> bool:
	return drip_period > 0.0


## 左右都在貼圖範圍內、出水口在承接面上方（兩端可以超出貼圖上下，最多 DRIP_HEIGHT_MAX 倍貼圖高）、間隔夠長（一滴落完加水花散開之後才有下一滴）。
func drip_valid() -> bool:
	var unit := Rect2(Vector2.ZERO, Vector2.ONE)
	if not drip_from.is_finite() or not drip_to.is_finite() or not is_finite(drip_period):
		return false
	return unit.has_point(Vector2(drip_from.x, 0.0)) and drip_from.y >= -DRIP_HEIGHT_MAX and unit.has_point(Vector2(drip_to.x, 0.0)) \
			and drip_to.y <= DRIP_HEIGHT_MAX and drip_to.y > drip_from.y \
			and drip_period >= LocalDrip.FALL_TIME + LocalDrip.SPLASH_TIME


## 轉動的資料問題（空字串＝沒問題）：範圍要在貼圖內、葉片 2～12、每秒 0.1～3 圈。
func spin_problem() -> String:
	var r := spin_region
	if r.position.x < 0.0 or r.position.y < 0.0 or r.end.x > 1.0 or r.end.y > 1.0 or r.size.x <= 0.0 or r.size.y <= 0.0:
		return "spin_region %s 不在貼圖 0～1 內" % r
	if spin_blades < 2 or spin_blades > 12:
		return "spin_blades %d 要在 2～12" % spin_blades
	if not is_finite(spin_speed) or spin_speed < 0.1 or spin_speed > 3.0:
		return "spin_speed %s 要在每秒 0.1～3 圈" % spin_speed
	return ""


## breathe 的資料問題（空字串＝沒問題）：範圍要在貼圖內、幅度 0～0.25、週期 2～10 秒。
func breathe_problem() -> String:
	var r := breathe_region
	if not (is_finite(r.position.x) and is_finite(r.position.y) and is_finite(r.size.x) and is_finite(r.size.y)) or r.size.x <= 0.0 or r.size.y <= 0.0 			or r.position.x < 0.0 or r.position.y < 0.0 or r.end.x > 1.0 or r.end.y > 1.0:
		return "breathe_region %s 不在貼圖 0～1 內" % r
	if not is_finite(breathe_amount) or breathe_amount <= 0.0 or breathe_amount > 0.25:
		return "breathe_amount %s 要在 0～0.25" % breathe_amount
	if not is_finite(breathe_period) or breathe_period < 2.0 or breathe_period > 10.0:
		return "breathe_period %s 要在 2～10 秒" % breathe_period
	return ""


## steam_wisps 的資料問題（空字串＝沒問題）：起點要在貼圖範圍內、大小要是正的有限數字、最多 6 縷。
func steam_wisps_problem() -> String:
	if steam_wisps.size() > 6:
		return "最多 6 縷（現在 %d）" % steam_wisps.size()
	if not (steam_wisp_size.is_finite() and steam_wisp_size.x > 0.0 and steam_wisp_size.y > 0.0 and steam_wisp_size.y <= 200.0):
		return "steam_wisp_size 要是正數（現在 %s）" % steam_wisp_size
	for i in steam_wisps.size():
		var point := steam_wisps[i]
		if not point.is_finite() or point.x < 0.0 or point.x > 1.0 or point.y < 0.0 or point.y > 1.0:
			return "第 %d 縷的起點 %s 不在 0～1" % [i, point]
	return ""


func steam_spread_valid() -> bool:
	return is_finite(steam_spread) and steam_spread >= 0.0 and steam_spread <= 8.0
