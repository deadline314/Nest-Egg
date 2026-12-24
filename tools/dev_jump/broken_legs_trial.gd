class_name BrokenLegsTrial
extends HeavyShotTrial
## 打得壞的部位試玩（開發用，NE-604、NE-610）：拿著步槍站在有箱子、落差和牆的場地，對面一隻身上有東西打得壞的敵人；打倒後過幾秒重來。
## 敵人清單在 broken_legs.json，加一種只加一筆。只在記憶體開一輪，不寫存檔；匯出版沒有 tools/，這個入口不存在。

const RIFLE := "res://data/weapons/rifle.tres"


func _init() -> void:
	list_path = "res://tools/dev_jump/broken_legs.json"
	target_key = "foe"
	menu_title = "打得壞的部位試玩（開發用，不寫存檔）"


func _arrived(_target_node: Node2D) -> void:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	level.player.loadout.equip(load(RIFLE) as WeaponData)
	var foe := level._create_enemy(load(str(_fight["foe"])) as EnemyData)
	foe.position = level.player.global_position + Vector2(float(_fight.get("distance", 12.0)) * TILE, 0.0)
	if foe.has_method(&"set_arena"):
		var size := level._layout.pixel_size()
		foe.call(&"set_arena", Rect2(TILE, 0.0, size.x - TILE * 2.0, size.y))
	level._entities.add_child(foe)
	for tiles: float in _fight.get("friends", []):
		var friend := level._create_enemy(load("res://data/enemies/grunt.tres") as EnemyData)
		friend.position = level.player.global_position + Vector2(tiles * TILE, 0.0)
		level._entities.add_child(friend)
	_clear_time = 0.0
