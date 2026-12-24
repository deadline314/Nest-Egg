extends "res://tools/readability_check.gd"
## 第五章各區域的暗場可讀性（NE-462），取樣點和門檻沿用第一章的工具（ContrastProbe）。
## 取樣點 [名稱, 欄, 地面列]；改了哪一區的燈或牆就把那一區的取樣點加在這裡。

const PROBES := {
	"ch5_basement_archive": [["搬運回單", 20, 20], ["錨椅", 33, 20], ["生活筆記", 48, 20]],
	"ch5_basement_stair": [["第一段", 20, 16], ["第二段", 78, 22], ["地下室門口", 140, 28]],
	"ch5_revival_lounge": [["吧台", 36, 20]],
	"ch5_phone_alley": [["巷口", 10, 20], ["電話亭", 27, 20]],  # BG-123：雨夜光與暖燈電話亭
}


func targets() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for id: String in PROBES:
		entries.append({"path": "res://data/levels/%s.tres" % id, "spots": PROBES[id], "enemy_path": ""})
	return entries
