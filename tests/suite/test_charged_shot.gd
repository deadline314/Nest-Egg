class_name ChargedShotSuite
extends TestSuite
## 霰彈槍重彈（NE-593）：操作（按下立刻打出、按住換重彈、太早放開不算、取消不扣彈）、沒學會時維持連發，
## 步槍的拆件（點一下再按住、一發打壞部位）與軌道槍的穿牆（站定、只穿准許的牆、打完要充電），重招共用的規則（NE-648）。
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
	check(_player.charged.move() != null, "拿到槍就會重彈，不用買")
	await _test_hold_and_release()
	await _test_cancels()
	await _test_dump()
	await _test_weaker_push()
	await _test_wall()
	await _test_corpse_by_wall()
	await _test_pallets()
	await _test_bowling()
	await _test_ledge_and_pit()
	await _test_shield()
	await _test_heavy()
	await _test_rifle()
	await _test_part_breaker()
	await _test_railgun()
	await _test_shared_interval()
	PadInput.release(&"shoot")
	AimInput.set_virtual_gamepad(_player, false)
	await end_level(_level)
	Enemy.activation_culling_enabled = culling


func _test_data() -> void:
	check(_weapon.validate().is_empty(), "霰彈槍的資料合理：%s" % _weapon.validate())
	check(_weapon.charged.hold_time >= _weapon.fire_interval, "蓄好時上一發的間隔已經過了")


func _ammo() -> int:
	return _player.loadout.mag_in(_player.loadout.find_slot(&"spread"))


## 站到 x、拿好霰彈槍、彈匣補滿、冷卻歸零、放開開槍鍵。
func _reset(x: float) -> void:
	PadInput.release(&"shoot")
	for cart in _level.find_children("*", "HandCart", true, false):  # 上一段的押運手不在了，車還停著：被子彈打鬆煞車會滑過來撞人
		cart.queue_free()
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
	PadInput.press(&"shoot")
	await physics_frames(roundi(seconds * 60.0))
	PadInput.release(&"shoot")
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
	PadInput.press(&"shoot")
	await physics_frames(2)
	check(_ammo() == 5, "按下去那一發立刻打出（剩 %d 發）" % _ammo())
	await physics_frames(60)
	check(_ammo() == 5 and _player.charged.is_ready(), "按住不再連發，蓄好了（剩 %d 發、蓄 %.2f）" % [_ammo(), _player.charged.progress()])
	check(_player.charged.move_scale() < 1.0, "蓄好時走路變慢")
	PadInput.release(&"shoot")
	await physics_frames(2)
	check(_ammo() == 3, "放開打出重彈、用掉兩發（剩 %d 發）" % _ammo())
	await _reset(136.0)
	await _hold(0.4)
	check(_ammo() == 5, "太早放開不開槍、不扣子彈（剩 %d 發）" % _ammo())
	await _reset(136.0)
	_player.loadout.set_ammo(_player.loadout.active_slot, 2, 24)
	PadInput.press(&"shoot")
	await physics_frames(70)
	check(_ammo() == 1 and _player.charged.progress() == 0.0, "不夠兩發不能蓄")


func _test_cancels() -> void:
	for how: String in ["dash", "hurt", "swap"]:
		await _reset(136.0)
		PadInput.press(&"shoot")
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
		PadInput.release(&"shoot")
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
	PadInput.press(&"shoot")
	await physics_frames(50)
	for enemy: Enemy in pair:
		enemy.health.current = 4
	PadInput.release(&"shoot")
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


## 換成另一把槍站好，彈匣補滿。
func _take(id: String, x: float) -> WeaponData:
	await _reset(x)
	var weapon := load("res://data/weapons/%s.tres" % id) as WeaponData
	check(weapon.validate().is_empty(), "%s 的資料合理：%s" % [id, weapon.validate()])
	var move := weapon.charged
	check(move.upgrade == &"" and move.shot.projectile.damage < move.shot.ammo_per_shot * weapon.projectile.damage,
			"%s 的重招拿到槍就會，而且傷害比同樣的子彈照平常打低" % id)
	_player.loadout.select(_player.loadout.equip(weapon))
	_player.loadout.set_ammo(_player.loadout.active_slot, weapon.magazine_size, weapon.max_reserve)
	_player._fire_cooldown_left = 0.0
	await physics_frames(3)
	return weapon


func _mag() -> int:
	return _player.loadout.mag_in(_player.loadout.active_slot)


func _test_rifle() -> void:
	await _take("rifle", 136.0)
	await _hold(0.7)
	check(_mag() < 26 and _player.charged.progress() == 0.0, "步槍單純按住照舊連發（剩 %d 發）" % _mag())
	_player.loadout.set_ammo(_player.loadout.active_slot, 30, 30)
	await physics_frames(30)
	await _hold(0.05)
	await physics_frames(4)
	PadInput.press(&"shoot")
	await physics_frames(45)
	check(_mag() == 28 and _player.charged.is_ready(), "點一下、馬上再按住是蓄力，不連發（剩 %d 發、蓄 %.2f）" % [_mag(), _player.charged.progress()])
	PadInput.release(&"shoot")
	await physics_frames(3)
	check(_mag() == 23, "放開打出長彈、用掉五發（剩 %d 發）" % _mag())


func _part_hit(bone: StringName, amount := 1) -> DamageInfo:
	var info := DamageInfo.create(amount, Combat.Team.PLAYER, &"player_rifle", Vector2(130, 0))
	info.is_projectile = true
	info.bone = bone
	info.heavy = true
	info.breaks_parts = true
	return info


func _test_part_breaker() -> void:
	await _reset(136.0)
	var enemy := _spawn("grunt", 260.0, TOUGH)
	await physics_frames(2)
	enemy.hurtbox.receive(_part_hit(&"hand_front"))
	check(enemy.reaction != null, "長彈打中拿槍的手，一發就讓槍飛出去")
	enemy.queue_free()
	var flamer := _spawn("flamer", 260.0, TOUGH) as Flamer
	await physics_frames(2)
	var from_behind := _part_hit(&"", 3)
	from_behind.knockback.x *= flamer.facing
	flamer.tank.hurtbox.receive(from_behind)
	check(not flamer.tank.is_exploded and flamer.reaction != null, "長彈打中燃料罐是破掉噴氣，不是馬上炸")
	flamer.queue_free()
	flamer = _spawn("flamer", 260.0, TOUGH) as Flamer
	flamer.facing = -1
	await physics_frames(3)
	var front := _part_hit(&"chest", 3)
	front.contact_point = Vector2(flamer.global_position.x - 8.0, flamer.tank.world_center().y)
	flamer.hurtbox.receive(front)
	check(flamer.reaction != null and not flamer.tank.is_exploded, "從正面打，長彈穿過身體打破背後的罐子")
	flamer.queue_free()
	var boss := _spawn("reclaimer", 300.0)
	await physics_frames(2)
	boss._wear_part(_part_hit(&"head"))
	check(int(boss._wear._parts.filter(func(entry: Dictionary) -> bool: return entry["id"] == &"head")[0]["left"]) > 0, "頭目的部位不會被一發打壞")
	boss.queue_free()
	await physics_frames(2)


func _test_railgun() -> void:
	var terrain := runner.get_tree().get_first_node_in_group(&"terrain") as Terrain
	check(terrain.bore(Vector2(BLOCK_X, FLOOR - 24.0), Vector2.RIGHT).is_finite(), "貨櫃打得穿")
	check(not terrain.bore(Vector2(1568.0, FLOOR - 40.0), Vector2.RIGHT).is_finite(), "太厚的打不穿")
	check(not terrain.bore(Vector2(16.0, FLOOR - 40.0), Vector2.LEFT).is_finite(), "外牆打不穿")
	check(not terrain.bore(Vector2(300.0, FLOOR), Vector2.DOWN).is_finite(), "地板打不穿")
	var rail := await _take("railgun", BLOCK_X - 90.0)
	var behind := _spawn("grunt", BLOCK_X + 130.0, TOUGH)
	behind.set_physics_process(false)
	behind.global_position.y += 5.0  # 這條線要打在胸口，不是舉槍的手臂
	PadInput.press(&"shoot")
	await physics_frames(100)
	check(_mag() == 2 and _player.charged.is_ready(), "軌道槍先打一發，再蓄滿（剩 %d 發、蓄 %.2f）" % [_mag(), _player.charged.progress()])
	check(_player.charged.move_scale() == 0.0, "蓄力時走不動")
	check(Fx.wall_bore().heat() > 0.9, "瞄準的貨櫃先燒紅")
	check(behind.health.current == TOUGH, "普通的一發被貨櫃擋住")
	PadInput.release(&"shoot")
	await physics_frames(20)
	check(_mag() == 0, "剩下的一次用完（剩 %d 發）" % _mag())
	check(behind.health.current <= TOUGH - rail.charged.shot.projectile.damage and behind._stun_left > 0.0, "穿過貨櫃打中後面的人（剩 %d）" % behind.health.current)
	check(Fx.wall_bore().holes() == 2, "貨櫃兩邊各留一個洞")
	var box := ContainerBox.covering(runner.get_tree(), Vector2(BLOCK_X + 8.0, FLOOR - 24.0))
	check(box != null and Fx.wall_bore().get_children().all(func(hole: Node2D) -> bool: return hole.material == box.material), "撕開的鐵皮跟著貨櫃的打光")
	check(absf(_player.global_position.x - (BLOCK_X - 90.0)) > 8.0, "後座讓人往後滑一步（%.0f 像素）" % (_player.global_position.x - (BLOCK_X - 90.0)))
	behind.queue_free()
	_player.loadout.set_ammo(_player.loadout.active_slot, 3, 9)
	_player.loadout.cancel_reload()
	PadInput.press(&"shoot")
	await physics_frames(90)
	check(_player.charged.progress() == 0.0 and _player.charged.is_recharging(rail), "電容還沒充好，不能再蓄")
	PadInput.release(&"shoot")
	await physics_frames(2)


## 頭目與重裝被任何一把槍的重招打得站不穩之後，六秒內其他重招也不行。
func _test_shared_interval() -> void:
	await _reset(136.0)
	var enemy := _spawn("collector_heavy", 230.0, TOUGH)
	await physics_frames(5)
	var hit := _part_hit(&"", 8)
	hit.breaks_parts = false
	hit.impact = 60.0
	enemy._on_damaged(hit)
	check(enemy._stun_left > 0.0, "重招打得重裝站不穩")
	enemy._stun_left = 0.0
	enemy._on_damaged(hit)
	enemy._on_damaged(_launch_hit())
	check(enemy._stun_left <= 0.0, "接著換別的重招也不會再站不穩")
	enemy.queue_free()


## 連放（零件換上的槍機）：放開後依序打完，剩一發蓄不起來，衝刺會中斷而且子彈留著。
func _test_dump() -> void:
	var held := _player.loadout.weapon_in(_player.loadout.find_slot(&"spread"))  # 技巧和零件調過的那一份
	var own := held.charged
	var dump := own.duplicate() as ChargedShotData
	dump.shot = held.duplicate() as WeaponData
	dump.shot.charged = null
	dump.dump = true
	dump.dump_spread = 6.0
	check(dump.validate().is_empty(), "連放的資料合理：%s" % dump.validate())
	held.charged = dump
	await _reset(136.0)
	await _hold(0.9)
	check(_ammo() == 4 and _player.charged.is_dumping(), "放開打出第一發，後面接著打（剩 %d 發）" % _ammo())
	await physics_frames(45)
	check(_ammo() <= 0 or _player.loadout.is_reloading(), "一口氣打完（剩 %d 發）" % _ammo())
	check(not _player.charged.is_dumping() and is_equal_approx(dump.shot.spread_degrees, held.spread_degrees), "打完就停，資料沒有被改掉")
	await _reset(136.0)
	await _hold(0.9)
	PadInput.press(&"dash")
	await physics_frames(2)
	PadInput.release(&"dash")
	var kept := _ammo()
	await physics_frames(30)
	check(kept > 0 and _ammo() == kept and not _player.charged.is_dumping(), "衝刺就中斷，沒打出去的留著（剩 %d 發）" % _ammo())
	await _reset(136.0)
	_player.loadout.set_ammo(_player.loadout.active_slot, 2, 24)
	PadInput.press(&"shoot")
	await physics_frames(70)
	check(_ammo() == 1 and _player.charged.progress() == 0.0, "只剩一發蓄不起來")
	PadInput.release(&"shoot")
	held.charged = own
