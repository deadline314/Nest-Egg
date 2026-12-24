class_name HeavyShotTrial
extends BossJump
## 重招試玩（開發用，NE-593、NE-648）：選一把槍，直接站到場地裡，招已經會了。清單在 heavy_shot.json，加一把只加一筆。
## 全部打倒後過幾秒重來一次。只在記憶體開一輪，不寫存檔。
## 入口：除錯版按 F5 →「重招試玩」；命令列 godot --path . res://tools/dev_jump/heavy_shot_trial.tscn [-- --jump=heavy_shot --probe [--out=<png>]]
##   匯出版沒有 tools/，這個入口不存在。

const AGAIN_AFTER := 3.0
const CREDITS := 5000
const MATERIALS := Vector2i(99, 9)

var _clear_time := 0.0


func _init() -> void:
	list_path = "res://tools/dev_jump/heavy_shot.json"
	target_key = "place"
	menu_title = "重招試玩（開發用，不寫存檔）"


func _ready() -> void:
	super._ready()


func _target() -> Node2D:
	return level.player


func _arrived(_target_node: Node2D) -> void:
	var weapon := load(str(_fight["weapon"])) as WeaponData
	var upgrade := Progression.find_upgrade(weapon.charged.upgrade) if weapon.charged.upgrade != &"" else null
	if upgrade != null and not Progression.has_upgrade(weapon, upgrade.id):
		Progression.add_credits(upgrade.cost)
		Progression.buy_upgrade(weapon, upgrade)
	if _fight.get("parts", false) and Progression.parts.owned_ids().is_empty():  # 重來時裝著的零件還在
		Progression.add_credits(CREDITS)
		PartShop.add_materials(MATERIALS.x, MATERIALS.y)
		for part in PartCatalog.all():
			if part.owner == weapon.id and not part.sold:
				PartShop.grant(part.id)
	level.player.loadout.select(level.player.loadout.equip(weapon))
	if _fight.has("column"):
		level.player.teleport_to(level._layout.cell_to_feet(int(_fight["column"]), 21))
		level.camera.snap_to_target()
	EventBus.toast_requested.emit(InputBindings.format(str(_fight["hint"])))
	_clear_time = 0.0


func _physics_process(delta: float) -> void:
	if not is_instance_valid(level) or not level.is_initialized() or get_tree().paused:
		return
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not (node as Enemy).is_dying():
			_clear_time = 0.0
			return
	_clear_time += delta
	if _clear_time >= float(_fight.get("again_after", AGAIN_AFTER)):
		_clear_time = 0.0
		_on_retry()
