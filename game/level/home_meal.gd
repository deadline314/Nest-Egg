class_name HomeMeal
extends Node
## 回家吃飯（NE-683）：LevelData.home_meals 裡的旗標成立（剛吃完那一頓）就把生命補滿；標成 true 的那一頓，桌上留給凜的那一份就收掉。
## 旗標跟著存檔走，所以每一頓只補一次：讀檔、重進、跳過都一樣。

const TRAY := &"pawnshop_kitchen__lunch_left_for_today"
## 演出淡出、黑邊收掉、介面回來以後才讓心電圖變回來，看得到自己被補滿。
const SHOW_DELAY := 0.5

var _level: Level


static func attach(level: Level) -> void:
	if level.data.home_meals.is_empty():
		return
	var meal := HomeMeal.new()
	meal.name = "HomeMeal"
	meal._level = level
	level.add_child(meal)


func _ready() -> void:
	GameState.flag_changed.connect(_on_flag_changed)
	_clear_table()


func _on_flag_changed(flag: StringName, value: Variant) -> void:
	if not _level.data.home_meals.has(flag) or not value is bool or not value:
		return
	_clear_table()
	var health := _level.player.health if is_instance_valid(_level.player) else null
	var gained := health.preview_heal(health.max_health) if health != null else 0
	if gained <= 0:
		return
	health.current += gained   # 先算進這一輪的存檔，畫面上的變化等演出收完
	GameState.request_story_save()
	while Story.is_cinematic_active() or Story.framing.amount > 0.0:   # 老K就在旁邊，走近他的黑邊會把介面藏著：等她走開
		await get_tree().process_frame
	await get_tree().create_timer(SHOW_DELAY, false).timeout
	if is_instance_valid(health):
		health.publish_heal(gained)


func _clear_table() -> void:
	for flag: StringName in _level.data.home_meals:
		if _level.data.home_meals[flag] and GameState.has_flag(flag):
			for node: Node in get_tree().get_nodes_in_group(PropNode.GROUP):
				if node is PropNode and _level.is_ancestor_of(node) and (node as PropNode).data.id == TRAY:
					(node as PropNode).visible = false
			return
