class_name StabScenario
extends PartShowScenario
## 戰戟和匕首刺中人的樣子（NE-677）：士兵與重槍手各刺正面、背面，再刺前後站著的兩個人，最後刺空。
## 每一段開頭印 PART <武器>_<對象> <影格>。
## 用法：python tools/remote_run.py movie --scenario=stab --seconds=60 [--view=4] [--before]（--before：照以前的樣子，不停在身上）

const REACH := {"melee_glaive": 3.4, "melee_dagger": 1.5}
const NAMES := {"melee_glaive": "戰戟", "melee_dagger": "匕首"}

var _view := 4.0


func run() -> void:
	_at = "ch1_street:123:48"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--view="): _view = float(a.trim_prefix("--view="))
	setup_stage()
	await _enter()
	if "--before" in OS.get_cmdline_user_args():
		player._visual.melee_held()._bite = Through.new()
	_camera = Camera2D.new()
	level.add_child(_camera)
	_camera.make_current()
	await wait(0.6)
	print("REEL start %d" % Engine.get_process_frames())
	await _fade(0.0)
	for id: String in REACH:
		var far: float = REACH[id]
		player.loadout.select(player.loadout.equip(load("res://data/weapons/melee/%s.tres" % id) as WeaponData))
		for shot: Array in [
			["grunt", "士兵，正面", ["grunt"], -1, far], ["grunt_back", "士兵，背面", ["grunt"], 1, far],
			["gunner", "重槍手，正面", ["heavy_gunner"], -1, far], ["gunner_back", "重槍手，背面", ["heavy_gunner"], 1, far],
			["close", "貼得很近", ["heavy_gunner"], -1, far * (0.8 if id == "melee_glaive" else 0.55)], ["pair", "前後兩個人", ["grunt", "grunt"], -1, far * 0.85],
			["miss", "刺空", [], -1, far],
		]:
			await _mark("%s_%s" % [id.trim_prefix("melee_"), shot[0]])
			_note.text = "%s：%s" % [NAMES[id], shot[1]]
			var foes: Array[Enemy] = []
			for i in (shot[2] as Array).size():
				var foe := _put(shot[2][i], float(shot[4]) + i * 1.1)
				foe.health.setup(999, 0.0)
				foe.data.move_speed = 0.001  # 站著不動，但還是會走路的人：很重的才會被頂退一小步
				foes.append(foe)
			await settle(2)
			for foe in foes:
				foe.facing = shot[3]
			await wait(0.35)
			for blow in 1 if id == "melee_glaive" else 3:
				player.melee.try_attack()
				await wait(0.16)
			await wait(1.0)
	await _fade(1.0)
	print("REEL end %d" % Engine.get_process_frames())
	AimInput.set_virtual_gamepad(player, false)
	await finish()


## 對照用：刺中也不停。
class Through extends MeleeBite:
	func take(_body: Hurtbox, _blocked := false) -> void:
		pass


func _mark(part: String) -> void:
	await super(part)
	_frame(_view, 34.0)
	_camera.global_position.x = _x + 30.0
