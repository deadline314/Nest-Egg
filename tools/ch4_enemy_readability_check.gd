extends "res://tools/readability_check.gd"
## 第四章敵人在牠實際出現位置的輪廓對比（NE-424 起）：同一套 ContrastProbe 與門檻，敵人站在主角前方。
## 取樣點 [名稱, 欄, 地面列]，主角站在取樣點、敵人在右邊 ENEMY_DISTANCE 像素。
## 用法（原生 Forward+）：godot --path . res://tools/ch4_enemy_readability_check.tscn [-- --detail]

const TARGETS := [
	["res://data/levels/ch4_factory_relay.tres", "res://data/enemies/slasher.tres",
		[["原位", 36, 20], ["中段", 58, 20], ["東端", 84, 20]]],
	["res://data/levels/ch4_factory_relay.tres", "res://data/enemies/heavy_gunner.tres",
		[["原位", 36, 20], ["中段", 58, 20], ["東端", 84, 20]]],
	# NE-457：外廊西段的鎮暴員（夜裡的室外）、裝卸帶的擲彈兵（量地面上的兩個掩護箱位置）。
	["res://data/levels/ch4_factory_approach.tres", "res://data/enemies/shield_rusher.tres",
		[["西段", 18, 20], ["中段", 24, 20]]],
	["res://data/levels/ch4_factory_loading.tres", "res://data/enemies/mortar.tres",
		[["左階梯下", 21, 20], ["右掩護", 50, 20]]],
]


func targets() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for target: Array in TARGETS:
		entries.append({"path": target[0], "spots": target[2], "enemy_path": target[1]})
	return entries
