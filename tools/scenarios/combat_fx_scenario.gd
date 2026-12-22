class_name CombatFxScenario
extends GunfireScenario
## 截圖情境（NE-580）：不是由敵人預警觸發的戰鬥現象，一項一張接觸表（護盾膜、可以終結、超載、重生、終結、揮砍、拋擲預覽、雷射欄、電軌、尖刺、隔離箱、油桶引信、電弧、七種材質的命中；ambush 要在有攔路人的關卡：--place=ch5_basement_stair:16）。
##   godot --path . --fixed-fps 60 res://tools/screenshot.tscn -- --out=<資料夾> --scenario=combat_fx --size=1920x1080 [--place=關卡檔:欄] [--only=shell,overclock] [--low] [--reduce-flashes]

const SHOTS := ["shell", "finishable", "overclock", "materialize", "finisher", "slash", "carry", "fence", "rail", "spikes", "box", "barrel", "arcs", "materials", "ambush"]

## 慢的東西每幾格拍一張；沒寫的 5 格。
const EVERY := {"fence": 40, "rail": 40, "barrel": 12, "ambush": 14, "materials": 2}


func run() -> void:
	_read_arguments()
	_frames = 4
	var only: PackedStringArray = []
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=").split(",", false)
	seed(580)
	await _open()
	for shot: String in SHOTS:
		if not only.is_empty() and not only.has(shot):
			continue
		await _stand()
		var made: Node = call("_%s" % shot)
		await _sheet("fx_%s" % shot, (made.global_position if made is CutsceneActor else player.global_position + Vector2(40.0, 0.0)) + Vector2(0.0, -28.0), int(EVERY.get(shot, 5)))
		if made != null and is_instance_valid(made) and not made is CutsceneActor:
			made.queue_free()
		await wait(0.4)
	Settings.set_light_quality(LightQuality.DEFAULT_TIER)
	await finish()


func _dummy() -> Enemy:
	var enemy := spawn_enemy("res://data/enemies/%s.tres" % _target, _x / TILE + 5.0, _floor)
	_freeze(enemy)
	return enemy


## 先讓骨架跑過兩格再停：一生出來就停，槍還沒接到手上，會躺在腳邊。
func _freeze(enemy: Enemy) -> void:
	await settle(2)
	if is_instance_valid(enemy):
		enemy.set_physics_process(false)


func _shell() -> Node:
	var enemy := _dummy()
	enemy.shield = 2
	_keep_showing(enemy)
	return enemy


func _finishable() -> Node:
	var enemy := _dummy()
	enemy._is_finishable = true
	_keep_showing(enemy)
	return enemy


func _keep_showing(enemy: Enemy) -> void:
	get_tree().physics_frame.connect(enemy._show_condition)


func _overclock() -> Node:
	player.cyber.debug_set_ability(load("res://data/abilities/overclock.tres") as CyberAbilityData)
	player.cyber.charge = 100.0
	player.cyber.try_activate()
	return null


func _materialize() -> Node:
	player._visual.begin_materialize()
	return null


func _finisher() -> Node:
	player._visual._finisher_flash = PlayerVisual.FINISHER_FLASH_TIME
	return null


func _slash() -> Node:
	player.loadout.select(player.loadout.equip(load("res://data/weapons/melee/melee_blade.tres") as WeaponData))
	Input.action_press(&"melee")
	get_tree().create_timer(0.1).timeout.connect(func() -> void: Input.action_release(&"melee"))
	return null


func _carry() -> Node:
	var item: Throwable
	for node in get_tree().get_nodes_in_group(Throwable.GROUP):
		item = node
		break
	if item == null:
		failures += 1
		push_error("[CombatFxScenario] %s 沒有可以撿的東西" % _place)
		return null
	player.carry.pick(item)
	return null


func _fence() -> Node:
	var fence := LaserFence.new()
	fence.setup(Rect2(_x + 4.0 * TILE, _floor - 5.0 * TILE, TILE, 5.0 * TILE))
	level.add_child(fence)
	return fence


func _rail() -> Node:
	var rail := ElectricRail.new()
	rail.setup(Rect2(_x + 2.5 * TILE, _floor - ElectricRail.HEIGHT, 6.0 * TILE, ElectricRail.HEIGHT))
	level.add_child(rail)
	rail.arm(1.0, 2.0)
	return rail


func _spikes() -> Node:
	var spikes := Spikes.new()
	spikes.setup(Rect2(_x + 3.0 * TILE, _floor - TILE, 4.0 * TILE, TILE))
	level.add_child(spikes)
	return spikes


func _box() -> Node:
	var box := BossHoldPoint.new()
	box.setup(1.0, "")
	box.position = Vector2(_x + 4.0 * TILE, _floor)
	level.add_child(box)
	box.enabled = true
	return box


func _barrel() -> Node:
	var barrel := Throwable.new()
	barrel.configure(load("res://data/throwables/fuel_barrel.tres") as ThrowableData)
	level.add_child(barrel)
	barrel.global_position = Vector2(_x + 5.0 * TILE, _floor)
	barrel._fuse_left = barrel.data.fuse
	return barrel


func _arcs() -> Node:
	Fx.lightning(player.global_position + Vector2(70.0, -24.0), Palette.CYAN, 6, 40.0, 0.4)
	Fx.arc(player.global_position + Vector2(20.0, -2.0), player.global_position + Vector2(120.0, -30.0), Palette.CYAN, 0.4)
	return null


## 攔路的人拉起繩子（第二招）。
func _ambush() -> Node:
	var ambush := level.get_node_or_null("AvoidanceEncounter")
	if ambush == null:
		return null
	ambush.exerted = 1
	ambush.begin_tell()
	return ambush._performer


## 子彈從左邊打過來：金屬、混凝土、木頭、水、肉身、護甲、能量盾，由左到右。
func _materials() -> Node:
	var at := player.global_position + Vector2(-30.0, -40.0)
	for id: StringName in [&"metal", &"concrete", &"wood", &"water", &"flesh", &"armor", &"energy"]:
		HitFeedback.play(id, at, Vector2(-1.0, -0.25).normalized(), Palette.CYAN, {"incoming": Vector2(900.0, 0.0)})
		at.x += 24.0
	return null
