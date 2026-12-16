extends "res://tools/readability_check.gd"
## 第六章各區域的暗場可讀性（NE-462），取樣點和門檻沿用第一章的工具（ContrastProbe）。
## 取樣點 [名稱, 欄, 地面列]；改了哪一區的燈或牆就把那一區的取樣點加在這裡。

const PROBES := {
	"ch6_ali_homefront": [["門廊", 16, 20]],
	"ch6_recording_booth": [["調音台", 14, 20], ["蘇的位置", 22, 20]],  # BG-123：吊燈移到蘇的頭上
	"ch6_broadcast_outside": [["路燈下", 39, 20], ["雨棚門口", 53, 20]],  # BG-123：工作燈移到蘇的頭上
	"ch6_harbor_plaza": [["廣場入口", 10, 20], ["喇叭下", 30, 20]],  # BG-123：雨夜光
	"ch6_broadcast_overpass": [["橋下", 30, 20], ["高架燈下", 57, 20]],
	"ch6_rain_chase_alley": [["屋簷下", 30, 20], ["外街路燈", 73, 20]],
}


func targets() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for id: String in PROBES:
		entries.append({"path": "res://data/levels/%s.tres" % id, "spots": PROBES[id], "enemy_path": ""})
	return entries
