extends "res://tools/readability_check.gd"
## 頭目與菁英在各自場地的輪廓對比：同一套 ContrastProbe 與門檻，敵人站在他實際出場的位置，主角在他左邊 ENEMY_DISTANCE 像素。
## 增援型的菁英（押運手、抽水巡檢器）站在他們頭目的位置量。第四章舊廠的清理隊另見 ch4_enemy_readability_check。
## 取樣點 [名稱, 主角欄, 地面列, 敵人欄]（敵人欄取自區域實際生成的位置；舊廠第 58 欄有擋住主角的東西，主角站第 60 欄）。
## 用法（原生 Forward+）：godot --path . res://tools/boss_readability_check.tscn [-- --detail --out=<資料夾>]

const TARGETS := [
	["res://data/levels/ch1_warehouse.tres", "res://data/enemies/watchdog.tres", [["看門狗", 52, 49, 58]]],
	["res://data/levels/ch1_street.tres", "res://data/enemies/ch1_inspector.tres", [["督察（街道）", 162, 37, 168]]],
	["res://data/levels/ch1_vault.tres", "res://data/enemies/ch1_inspector.tres", [["督察（金庫）", 31, 29, 37]]],
	["res://data/levels/ch2_ledger_office.tres", "res://data/enemies/yong.tres", [["阿勇", 34, 20, 40]]],
	["res://data/levels/ch2_ledger_office.tres", "res://data/enemies/ch2_escort.tres", [["押運手", 34, 20, 40]]],
	["res://data/levels/ch3_gate_hall.tres", "res://data/enemies/janus.tres", [["守門人", 30, 20, 36]]],
	["res://data/levels/ch3_gate_hall.tres", "res://data/enemies/pump_inspector.tres", [["抽水巡檢器", 30, 20, 36]]],
	["res://data/levels/ch4_factory_cleaning.tres", "res://data/enemies/atropos.tres", [["裁（左）", 40, 20, 45], ["裁", 60, 20, 64], ["裁（右）", 78, 20, 83]]],
	["res://data/levels/ch6_broadcast_roof.tres", "res://data/enemies/thorn.tres", [["棘", 31, 20, 37], ["棘（椅子側）", 55, 20, 58]]],
]


func targets() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for target: Array in TARGETS:
		entries.append({"path": target[0], "spots": target[2], "enemy_path": target[1]})
	return entries


## 頭目一進場就會撲、會走，量的是站著的樣子：用畏縮的暫停擋住移動與出招，身體照常每格更新。
## 不能整個停掉物理更新：可能停在他第一次更新之前，還沒擺出站姿、沒轉身、沒套敵人補光，量到的是黑影。
func _spawn_foe(level: Level, position: Vector2, path := "res://data/enemies/grunt.tres") -> Enemy:
	var enemy := super._spawn_foe(level, position, path)
	if enemy != null:
		if enemy is PatternBoss:
			enemy.fsm.transition(&"idle")  # 頭目開場是沉睡（看門狗會趴著），量醒著站好的樣子
		enemy._flinch_left = INF
	return enemy


## 同一區有兩個對象（頭目與他的增援）時，截圖以敵人命名才不會互相蓋掉。
func _check_level(path: String, spots: Array, enemy_path := "res://data/enemies/grunt.tres") -> void:
	_capture_prefix = "boss-" + enemy_path.get_file().get_basename()
	await super._check_level(path, spots, enemy_path)
