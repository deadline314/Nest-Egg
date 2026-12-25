extends "res://tools/readability_check.gd"
## ST-6: current campaign geometry, including ST-14's warehouse split and dawn reuse, the prologue (ST-16) and the handoff (ST-9).
## NE-298 layout v2: explicit real support rows, including the relocated market and upper walkway.
## Shares ContrastProbe, sample count and thresholds with the existing chapter checker.
## Safe areas have no enemy probe; combat areas use the chapter's existing sweeper.
## 取樣的主角與敵人要站在同一側：閘門廳原本的敵人位置在關著的閘門另一邊，槍燈被閘門擋住（子彈也打不到），不算可讀性的樣本。
const PROBES := {
	"ch1_opening_roof": [["晾衣服的屋頂", 9, 24], ["收帳人的屋頂", 66, 27], ["巷底", 126, 42]],
	"ch1_prologue": [["工作桌", 24, 20], ["射擊線", 50, 20], ["訓練器", 85, 20]],
	"ch1_pawnshop": [["後空地", 18, 20], ["店面", 55, 20], ["廚房", 88, 20]],
	"ch1_rooftop": [["屋頂水塔", 42, 50]],
	"ch1_street": [["市集", 84, 32], ["碼頭入口", 200, 52]],
	"ch1_booth_alley": [["電話亭", 26, 20]],
	# NE-462：前廳貨櫃頂、充電座、閘門廳後段、水坑底與往深處的攀爬段原本暗到看不見，補燈後一起量。
	"ch1_warehouse": [["看門狗前廳", 52, 49], ["閘門廳", 78, 49], ["前廳暗處", 38, 49], ["充電座", 59, 49], ["閘門廳後段", 110, 49], ["水坑底", 119, 55], ["攀爬段", 144, 41], ["攀爬段右", 144, 33], ["攀爬段頂", 136, 29], ["攀爬段出口", 150, 17]],
	"ch1_vault": [["倉庫深處", 22, 49], ["上層走道", 83, 13], ["保險箱平台", 32, 29]],
	"ch1_handoff": [["交接櫃", 18, 20]],
	"ch1_lounge": [["復原館", 25, 20]],
	"ch1_stall": [["宵夜麵攤", 25, 20], ["鐵皮棚", 41, 13]],
	"ch1_pawnshop_dawn": [["天亮店面", 55, 20]],
}


func targets() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var roster: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/combat/chapter_rosters.json"))
	for id: String in roster["chapters"]["ch1_kasa"]["levels"]:
		if not PROBES.has(id):
			printerr("[ch1_readability_check] No sampling baseline for %s" % id)
			_failed = true
			continue
		entries.append({"path": "res://data/levels/%s.tres" % id, "spots": PROBES[id],
			"enemy_path": "res://data/enemies/sweeper.tres" if id in ["ch1_street", "ch1_warehouse", "ch1_vault"] else "res://data/enemies/collector_gunner.tres" if id == "ch1_opening_roof" else ""})
	return entries
