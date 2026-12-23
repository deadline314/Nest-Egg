class_name HeavyShotTrial
extends BossJump
## 霰彈槍重彈試玩（開發用，NE-593）：直接站到場地裡，手上拿著學會重彈的霰彈槍。
## 場地有貨櫃、平台邊緣、右邊的牆和六個敵人；全部打倒後過幾秒重來一次。只在記憶體開一輪，不寫存檔。
## 入口：除錯版按 F5 →「霰彈槍重彈試玩」；命令列 godot --path . res://tools/dev_jump/heavy_shot_trial.tscn [-- --jump=heavy_shot --probe [--out=<png>]]
##   匯出版沒有 tools/，這個入口不存在。

const WEAPON := "res://data/weapons/spread.tres"
const AGAIN_AFTER := 3.0

var _clear_time := 0.0


func _init() -> void:
	list_path = "res://tools/dev_jump/heavy_shot.json"
	target_key = "place"
	menu_title = "霰彈槍重彈試玩（開發用，不寫存檔）"


func _ready() -> void:
	super._ready()
	if level == null and not fights.is_empty():
		start(fights[0], _difficulty)


func _target() -> Node2D:
	return level.player


func _arrived(_target_node: Node2D) -> void:
	var weapon := load(WEAPON) as WeaponData
	var upgrade := Progression.find_upgrade(weapon.charged.upgrade)
	if not Progression.has_upgrade(weapon, upgrade.id):
		Progression.add_credits(upgrade.cost)
		Progression.buy_upgrade(weapon, upgrade)
	level.player.loadout.equip(weapon)
	_clear_time = 0.0


func _physics_process(delta: float) -> void:
	if not is_instance_valid(level) or not level.is_initialized() or get_tree().paused:
		return
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not (node as Enemy).is_dying():
			_clear_time = 0.0
			return
	_clear_time += delta
	if _clear_time >= AGAIN_AFTER:
		_clear_time = 0.0
		_on_retry()
