extends RefCounted
## NE-582：插件「換手」。衝刺穿過敵人補三分之一彈匣，從備彈扣；沒帶插件、換了近戰或沒有備彈都沒有效果；平常換彈慢 25%。

static func run(s: EnemySuiteBase) -> void:
	await s.open_level(40.0)
	var player := s.level.player
	var gun := load("res://data/weapons/rifle.tres") as WeaponData
	player.loadout.reset(gun)
	var had := StoryItems._held.has(HandOver.ITEM)
	StoryItems._held.erase(HandOver.ITEM)
	var foes: Array[Enemy] = [s.spawn("res://data/enemies/grunt.tres", 42.0), s.spawn("res://data/enemies/grunt.tres", 43.0)]
	for foe in foes:
		foe.set_physics_process(false)
	s.check(await _dash(s, player, 2) == [2, 60], "without the plug a dash does not load the gun")
	s.check(player.hand_over.reload_scale() == 1.0, "without the plug reloads keep their speed")
	StoryItems._held[HandOver.ITEM] = true
	var third := ceili(gun.magazine_size / 3.0)
	var both := mini(gun.magazine_size, 2 + ceili(gun.magazine_size * 2.0 / 3.0))
	s.check(await _dash(s, player, 2) == [both, 60 - both + 2], "dashing through two enemies loads two thirds from the reserve (%d)" % both)
	foes[1].position.x = 60.0 * 16.0
	s.check(await _dash(s, player, 2) == [2 + third, 60 - third], "dashing through one enemy loads a third")
	foes[0].position.y -= 90.0
	s.check(await _dash(s, player, 2) == [2, 60], "an enemy far overhead does not count")
	foes[0].position.y += 90.0
	player.loadout.set_ammo(player.loadout.active_slot, 2, 0)
	s.check(player.loadout.feed(HandOver.SHARE) == 0, "an empty reserve loads nothing")
	player.loadout.set_ammo(player.loadout.active_slot, gun.magazine_size - 1, 60)
	s.check(player.loadout.feed(HandOver.SHARE) == 1, "the magazine never overflows")
	s.check(is_equal_approx(player.hand_over.reload_scale(), 0.8), "standing reloads take a quarter longer")
	var feed := PickupFeed.new()
	s.runner.add_child(feed)
	feed.size = Vector2(300.0, 72.0)
	feed.push((load("res://data/story_items/plug_hand_over.tres") as StoryItemData).description_text())
	await s.frames(2)
	s.check(feed.size.x <= 300.0, "what the plug does wraps inside the pick-up column (%d)" % feed.size.x)
	feed.queue_free()
	if not had:
		StoryItems._held.erase(HandOver.ITEM)
	await s.end_level(s.level)


## 從敵人左邊往右衝一次，回傳 [彈匣, 備彈]。
static func _dash(s: EnemySuiteBase, player: Player, mag: int) -> Array:
	player.teleport_to(Vector2(40.6 * 16.0, s.FLOOR_Y))
	await s.physics_frames(40)
	player.loadout.set_ammo(player.loadout.active_slot, mag, 60)
	player._try_dash(1.0)
	await s.physics_frames(24)
	return [player.loadout.mag_in(player.loadout.active_slot), player.loadout.reserve_in(player.loadout.active_slot)]
