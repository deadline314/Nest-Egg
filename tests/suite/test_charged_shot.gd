class_name ChargedShotSuite
extends TestSuite
## 霰彈槍重彈（NE-593）：操作（按下立刻打出、按住換重彈、太早放開不算、取消不扣彈）、沒學會時維持連發，
## 以及被轟飛的人：撞牆、撞到別人、掉下平台、掉出地圖、盾擋不住；轟不飛的人只後退一步，而且有間隔。

const LEVEL := "res://tools/dev_jump/heavy_shot_level.tres"
const SHOTGUN := "res://data/weapons/spread.tres"
const PALLETS := "res://data/environment/scene_props/dock_warehouse/dock_warehouse__wrapped_pallets.tres"
const FLOOR := 352.0
const BLOCK_X := 480.0  # 貨櫃左緣
const LEDGE_X := 992.0  # 平台右緣
const TOUGH := 40

var _level: Level
var _player: Player
var _weapon: WeaponData


func run() -> void:
	var culling := Enemy.activation_culling_enabled
	Enemy.activation_culling_enabled = false
	_weapon = load(SHOTGUN) as WeaponData
	_test_data()
	_level = await start_level(load(LEVEL) as LevelData)
	_player = _level.player
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	AimInput.set_virtual_gamepad(_player, true)
	AimInput.restore_direction(Vector2.RIGHT)
	_player.loadout.equip(_weapon)
	await _reset(136.0)
	await _hold(1.3)
	check(_ammo() == 3, "沒學會時按住照舊連發（剩 %d 發）" % _ammo())
	var old := Progression.prepare_install(Progression.snapshot())
	check(not old.has("error") and not Progression.has_upgrade(_weapon, _weapon.charged.upgrade), "沒有這一招的舊存檔照常讀取：%s" % old.get("error", ""))
	Progression.add_credits(500)
	check(Progression.buy_upgrade(_weapon, Progression.find_upgrade(_weapon.charged.upgrade)), "重彈可以買")
	await _test_hold_and_release()
	await _test_cancels()
	await _test_weaker_push()
	await _test_wall()
	await _test_corpse_by_wall()
	await _test_pallets()
	await _test_bowling()
	await _test_ledge_and_pit()
	await _test_shield()
	await _test_heavy()
	Input.action_release(&"shoot")
	AimInput.set_virtual_gamepad(_player, false)
	await end_level(_level)
	Enemy.activation_culling_enabled = culling


func _test_data() -> void:
	check(_weapon.validate().is_empty(), "霰彈槍的資料合理：%s" % _weapon.validate())
	check(_weapon.charged.hold_time >= _weapon.fire_interval, "蓄好時上一發的間隔已經過了")
	var upgrade := Progression.find_upgrade(_weapon.charged.upgrade)
	check(upgrade != null and upgrade.optional_purchase and upgrade.applies_to(_weapon), "重彈是選買的技巧")
	check(not upgrade.applies_to(load("res://data/weapons/pistol.tres") as WeaponData), "其他槍沒有這一招")
	for language: String in ["en", "ja"]:
		check(upgrade.localized_descriptions.has(language) and upgrade.localized_names.has(language), "重彈有 %s 說明" % language)


func _ammo() -> int:
	return _player.loadout.mag_in(_player.loadout.find_slot(&"spread"))


## 站到 x、拿好霰彈槍、彈匣補滿、冷卻歸零、放開開槍鍵。
func _reset(x: float) -> void:
	Input.action_release(&"shoot")
	var slot := _player.loadout.find_slot(&"spread")
	_player.loadout.select(slot)
	_player.teleport_to(Vector2(x, FLOOR))
	_player.velocity = Vector2.ZERO
	_player.loadout.set_ammo(slot, 6, 24)
	_player._fire_cooldown_left = 0.0
	_player.health.current = _player.health.max_health
	_player.health.grant_invulnerability(20.0)
	await physics_frames(40)


## 按住 seconds 秒再放開，多等幾格讓那一發出去。
func _hold(seconds: float) -> void:
	Input.action_press(&"shoot")
	await physics_frames(roundi(seconds * 60.0))
	Input.action_release(&"shoot")
	await physics_frames(3)


func _spawn(id: String, x: float, toughness := 0) -> Enemy:
	var enemy := _level._create_enemy(load("res://data/enemies/%s.tres" % id) as EnemyData)
	enemy.position = Vector2(x, FLOOR)
	_level._entities.add_child(enemy)
	if toughness > 0:
		enemy.health.max_health = toughness
		enemy.health.current = toughness
	return enemy


func _launch_hit() -> DamageInfo:
	var info := DamageInfo.create(3, Combat.Team.PLAYER, &"player_spread", Vector2(100, 0))
	info.origin = _player.global_position
	info.launch = LaunchData.new()
	return info


func _test_hold_and_release() -> void:
	await _reset(136.0)
	Input.action_press(&"shoot")
	await physics_frames(2)
	check(_ammo() == 5, "按下去那一發立刻打出（剩 %d 發）" % _ammo())
	await physics_frames(60)
	check(_ammo() == 5 and _player.charged.is_ready(), "按住不再連發，蓄好了（剩 %d 發、蓄 %.2f）" % [_ammo(), _player.charged.progress()])
	check(_player.charged.move_scale() < 1.0, "蓄好時走路變慢")
	Input.action_release(&"shoot")
	await physics_frames(2)
	check(_ammo() == 3, "放開打出重彈、用掉兩發（剩 %d 發）" % _ammo())
	await _reset(136.0)
	await _hold(0.4)
	check(_ammo() == 5, "太早放開不開槍、不扣子彈（剩 %d 發）" % _ammo())
	await _reset(136.0)
	_player.loadout.set_ammo(_player.loadout.active_slot, 2, 24)
	Input.action_press(&"shoot")
	await physics_frames(70)
	check(_ammo() == 1 and _player.charged.progress() == 0.0, "不夠兩發不能蓄")


func _test_cancels() -> void:
	for how: String in ["dash", "hurt", "swap"]:
		await _reset(136.0)
		Input.action_press(&"shoot")
		await physics_frames(50)
		check(_player.charged.is_ready(), "%s：先蓄好" % how)
		match how:
			"dash":
				_player._try_dash(1.0)
			"hurt":
				_player.health._invulnerable_left = 0.0
				_player.health.take_damage(DamageInfo.create(1, Combat.Team.ENEMY, &"test"))
			"swap":
				_player.loadout.select(0)
		await physics_frames(2)
		check(_player.charged.progress() < 0.2, "%s 取消蓄力（蓄 %.2f）" % [how, _player.charged.progress()])
		Input.action_release(&"shoot")
		await physics_frames(3)
		check(_ammo() == 5, "%s 不扣重彈的子彈（剩 %d 發）" % [how, _ammo()])


## 被重彈轟飛的人，再被後面較弱的一撞不會慢下來。
func _test_weaker_push() -> void:
	await _reset(136.0)
	var enemy := _spawn("grunt", 230.0, TOUGH)
	await physics_frames(2)
	enemy._take_launch(_launch_hit())
	await physics_frames(3)
	var speed := enemy.velocity.x
	var weak := _launch_hit()
	weak.launch.speed = 170.0
	enemy._take_launch(weak)
	check(enemy._flight.active and enemy.velocity.x == speed and speed > 300.0, "較弱的一撞不讓他慢下來（%.0f → %.0f）" % [speed, enemy.velocity.x])
	enemy.queue_free()


func _test_wall() -> void:
	await _reset(BLOCK_X - 160.0)
	var enemy := _spawn("ch2_escort", BLOCK_X - 80.0, TOUGH)
	enemy.set(&"_cart_tried", true)  # 不放推車：第一槍可能打鬆它，他彎腰去抓，重彈就從頭上飛過（推車由 PartReactionSuite 檢查）
	await _hold(1.3)
	var slammed := false
	for i in 60:
		await physics_frames(1)
		slammed = slammed or enemy._flight._slammed
	check(slammed and enemy.global_position.x > BLOCK_X - 40.0, "飛到貨櫃上（x=%.0f）" % enemy.global_position.x)
	check(enemy.health.current <= TOUGH - 8, "撞牆會受傷（剩 %d）" % enemy.health.current)
	check(not enemy._flight.active and enemy._stun_left > 0.0, "停下來之後站不起來一會兒")
	enemy.queue_free()


## 撞牆倒下的人不倒進牆裡，手腳也不會在牆邊往下垂；飛之前就被打倒的也一樣。
func _test_corpse_by_wall() -> void:
	for toughness: int in [6, 1]:
		await _reset(BLOCK_X - 160.0)
		var enemy := _spawn("ch2_escort", BLOCK_X - 60.0, toughness)
		enemy.facing = -1
		await physics_frames(2)
		enemy.hurtbox.receive(_launch_hit())
		await physics_frames(85)
		var span := enemy._corpse_ledge._span(enemy.rig)
		check(enemy.is_dying() and span.y <= BLOCK_X + 1.0 and enemy._rig_input.death_ledge == RigInput.NO_LEDGE,
				"耐打 %d：身體不伸進牆裡、不往下垂（最右 %.0f）" % [toughness, span.y])
		enemy.queue_free()


## 成疊的貨平常走得過去，被轟飛的人會撞上去。
func _test_pallets() -> void:
	await _reset(700.0)
	var goods := _level._place_prop(load(PALLETS) as PropData, Vector2(832.0, FLOOR - 42.0), false, true)
	var enemy := _spawn("grunt", 760.0, TOUGH)
	await physics_frames(2)
	enemy.velocity = Vector2.ZERO
	enemy.hurtbox.receive(_launch_hit())
	await physics_frames(60)
	check(enemy.health.current == TOUGH - 3 - LaunchData.new().wall_damage and enemy.global_position.x < 850.0,
			"撞上成疊的貨會受傷停下（剩 %d、停在 %.0f）" % [enemy.health.current, enemy.global_position.x])
	goods.queue_free()
	enemy.queue_free()


func _test_bowling() -> void:
	await _reset(200.0)
	var kills := [0]
	var count := func(_id: StringName, _finisher: bool) -> void: kills[0] += 1
	EventBus.enemy_killed.connect(count)
	var pair := [_spawn("grunt", 275.0), _spawn("grunt", 335.0)]
	for enemy: Enemy in pair:  # 按下去那一發也打得到，補回滿血只看重彈
		enemy.health.max_health = 8
		enemy.health.current = 8
	Input.action_press(&"shoot")
	await physics_frames(50)
	for enemy: Enemy in pair:
		enemy.health.current = 4
	Input.action_release(&"shoot")
	await physics_frames(70)
	EventBus.enemy_killed.disconnect(count)
	check(kills[0] == 2, "被轟飛的撞上別人，兩個一起倒（倒 %d 個）" % kills[0])
	for enemy: Variant in pair:
		if is_instance_valid(enemy):
			(enemy as Enemy).queue_free()


func _test_ledge_and_pit() -> void:
	await _reset(LEDGE_X - 130.0)
	var enemy := _spawn("collector_shield", LEDGE_X - 50.0, TOUGH)
	await physics_frames(2)
	enemy.hurtbox.receive(_launch_hit())
	await physics_frames(90)
	check(enemy.global_position.y > FLOOR + 60.0, "被轟出平台邊緣就掉下去（y=%.0f）" % enemy.global_position.y)
	check(enemy.health.current <= TOUGH - 7, "摔下去也受傷（剩 %d）" % enemy.health.current)
	enemy.queue_free()
	# 掉出地圖：算打倒，錢留在起飛的地方。
	enemy = _spawn("grunt", LEDGE_X - 50.0)
	await physics_frames(2)
	var limit := _player.fall_limit_y
	_player.fall_limit_y = FLOOR + 20.0
	var kills := [0]
	var count := func(_id: StringName, _finisher: bool) -> void: kills[0] += 1
	EventBus.enemy_killed.connect(count)
	enemy._take_launch(_launch_hit())
	await physics_frames(70)
	EventBus.enemy_killed.disconnect(count)
	_player.fall_limit_y = limit
	check(not is_instance_valid(enemy) and kills[0] == 1, "掉出地圖算打倒")


func _test_shield() -> void:
	await _reset(136.0)
	for id: String in ["shield_rusher", "collector_shield"]:
		var enemy := _spawn(id, 210.0, TOUGH)
		enemy.facing = -1
		await physics_frames(2)
		enemy.hurtbox.receive(_launch_hit())
		check(enemy.health.current == TOUGH - 3 and enemy._flight.active, "%s 正面舉盾也被轟開（剩 %d）" % [id, enemy.health.current])
		enemy._stun_left = 0.0
		check(enemy._guard(DamageInfo.create(1, Combat.Team.PLAYER, &"player_test")) == Hurtbox.Guard.NONE and not enemy.uses_carried_shield(), "%s 的盾被轟掉就撿不回來" % id)
		enemy.queue_free()
		await physics_frames(2)


func _test_heavy() -> void:
	await _reset(136.0)
	var enemy := _spawn("collector_heavy", 230.0, TOUGH)
	await physics_frames(20)
	var from := enemy.global_position.x
	enemy._on_damaged(_launch_hit())
	check(not enemy._flight.active and enemy._stun_left > 0.0, "重裝不會飛，動作被打斷")
	await physics_frames(20)
	var step := enemy.global_position.x - from
	check(step > 10.0 and step < 50.0, "重裝後退一步（%.0f 像素）" % step)
	await physics_frames(20)
	enemy._stun_left = 0.0
	enemy._on_damaged(_launch_hit())
	check(enemy._stun_left <= 0.0, "間隔內不會再被打斷")
	enemy.queue_free()
