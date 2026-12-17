extends BossJump
## 小遊戲直達（開發用，NE-562）：選一個小遊戲，直接站到它前面並打開。清單在 minigames.json，新增一個只加一筆。
## 跟頭目戰直達共用流程：只在記憶體開一輪、寫進場旗標、載入區域、略過之前的劇情。打開後照正式規則玩，結束會寫結果旗標（只在記憶體）。
## 入口：除錯版按 F5 →「小遊戲直達」；命令列 godot --path . res://tools/dev_jump/minigame_jump.tscn -- --jump=<id> [--probe [--out=<png>]]
##   --probe：打開後印出狀態並結束；加 --out 先存一張畫面。匯出版沒有 tools/，這個入口不存在。


func _init() -> void:
	list_path = "res://tools/dev_jump/minigames.json"
	target_key = "minigame"
	menu_title = "小遊戲直達（開發用，不寫存檔）"


func _target() -> Node2D:
	for node in get_tree().get_nodes_in_group(&"minigame_stations"):
		var station := node as MinigameStation
		if station != null and station.data != null and String(station.data.id) == str(_fight["minigame"]):
			return station
	return null


func _arrived(target_node: Node2D) -> void:
	var station := target_node as MinigameStation
	if not station.is_offered():
		push_error("[MinigameJump] %s 現在不開放（檢查清單的 flags）" % station.data.id)
		return
	station.start()
