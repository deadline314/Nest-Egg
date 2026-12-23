class_name BossTrace
extends Node
## 頭目戰的時間表（NE-595）：狀態、招式、階段一變就記一列，錄影後照影格編號抽關鍵畫面看。
## 任何情境都能加：screenshot.tscn -- --boss-trace=<檔案.csv>。影格編號和 --write-movie 錄出來的影片一致。

const ELITES := [&"ch1_inspector"]

var path := ""
var _rows: PackedStringArray = ["frame,id,state,move,phase,health,x,facing,player_x,player_y,player_health,moving"]
var _last: Dictionary[int, String] = {}


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if player == null:
		return
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or not (enemy is PatternBoss or enemy.data.id in ELITES):
			continue
		var boss := enemy as PatternBoss
		var state := "%s,%s,%s,%d" % [enemy.data.id, "dying" if enemy.is_dying() else String(enemy.fsm.current), boss.current_move() if boss != null else &"", boss.phase if boss != null else 0]
		if _last.get(enemy.get_instance_id(), "") == state:
			continue
		_last[enemy.get_instance_id()] = state
		_rows.append("%d,%s,%d,%.0f,%d,%.0f,%.0f,%d,%.0f" % [Engine.get_process_frames(), state, enemy.health.current, enemy.global_position.x, enemy.facing,
				player.global_position.x, player.global_position.y, player.health.current, absf(enemy.velocity.x)])


func _exit_tree() -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("[BossTrace] 寫不進 %s" % path)
		return
	file.store_string("\n".join(_rows))
