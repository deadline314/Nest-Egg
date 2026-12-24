class_name FxUpgradesSuite
extends EnemySuiteBase
## 特效升級收尾（NE-95）：彈道拖尾（固定容量、跟著子彈、重用乾淨）、格擋／完美反彈／衝刺／義體能力／重生的特效、
## 環境（雨的陣風與漣漪、排氣孔噴發、霓虹連閃）、以及所有光影設定下的亮度預算（不過曝）。

## 泛光超出量的預算：(發光倍率上限 - 該光影設定的泛光門檻) × 泛光強度。
const BLOOM_EXCESS_BUDGET := 3.0
const SOURCE_DIRS: Array[String] = ["res://game", "res://autoload", "res://core", "res://ui"]


func run() -> void:
	await _test_dual_team_explosion()
	await _test_volley_shares_one_light()
	await _test_blast_shape()
	await _test_rolling_fire()
	await _test_shotgun_muzzles()
	_test_exposure_budget()
	_test_source_literals()
	await _test_gunfire()
	await _test_telegraph()
	await _test_hazard_warnings()
	await _test_projectile_trails()
	await _test_projectile_sweeps()
	await _test_player_fx()
	await _test_shield_presentation()
	_test_plate_contact()
	await _test_shield_attachment()
	await _test_shield_outcomes()
	await _test_shield_rules_unchanged()
	await _test_shield_landing_frames()
	await _test_guard_footing()
	await _test_guard_arm_transition()
	await _test_melee_guard_clearance()
	await _test_guard_contact_reactions()
	await _test_block_input_parity()
	_test_arm_shield_catalog()
	await _test_arm_shield_rules()
	await _test_arm_shield_purchase_and_save()
	await _test_dash_and_materialize()
	await DashSilhouetteChecks.run(self)
	await _test_environment()


# ---------------------------------------------------------------------------
# 光影設定下的亮度（不過曝）
# ---------------------------------------------------------------------------

func _test_exposure_budget() -> void:
	check(is_equal_approx(LightKit.glow(Color.WHITE, 99.0).r, LightKit.HDR_PEAK_MAX), "glow intensity is clamped to the peak cap")
	check(is_equal_approx(Fx.hdr(Color.WHITE, 99.0).r, LightKit.HDR_PEAK_MAX) and LightKit.glow(Color.WHITE, 1.5).r == 1.5, "Fx.hdr clamps and lower intensities are untouched")
	var checked := 0
	for file in DirAccess.get_files_at("res://data/lighting"):
		if not file.ends_with(".tres"):
			continue
		var profile := load("res://data/lighting/" + file) as LightingProfile
		if profile == null:
			continue
		checked += 1
		var excess := (LightKit.HDR_PEAK_MAX - profile.glow_threshold) * profile.glow_intensity
		check(excess <= BLOOM_EXCESS_BUDGET, "%s keeps the brightest effect within the bloom budget (%.2f of %.1f)" % [file, excess, BLOOM_EXCESS_BUDGET])
	check(checked >= 10, "every lighting profile was checked (%d)" % checked)


## 程式裡寫死的發光倍率不超過上限（算式裡 sin／cos 的參數不算）。
func _test_source_literals() -> void:
	var offenders: PackedStringArray = []
	for dir in SOURCE_DIRS:
		for path in _scripts_under(dir):
			var text := FileAccess.get_file_as_string(path)
			var from := 0
			while true:
				var at := text.find("glow(", from)
				if at < 0:
					break
				from = at + 5
				var args := _call_args(text, from)
				var comma := _top_level_comma(args)
				if comma < 0:
					continue
				var intensity := _strip_trig(args.substr(comma + 1))
				for number in _numbers(intensity):
					if number > LightKit.HDR_PEAK_MAX + 0.001:
						offenders.append("%s:%d (%s)" % [path, text.substr(0, at).count("\n") + 1, intensity.strip_edges().left(40)])
						break
	check(offenders.is_empty(), "no hard-coded glow intensity above %.1f: %s" % [LightKit.HDR_PEAK_MAX, ", ".join(offenders)])


func _scripts_under(dir: String) -> PackedStringArray:
	var result := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			result.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		result.append_array(_scripts_under(dir.path_join(sub)))
	return result


## text 從 start（左括號之後）到配對右括號之前的內容。
func _call_args(text: String, start: int) -> String:
	var depth := 1
	var i := start
	while i < text.length() and depth > 0:
		var c := text[i]
		if c == "(":
			depth += 1
		elif c == ")":
			depth -= 1
		i += 1
	return text.substr(start, maxi(0, i - 1 - start))


func _top_level_comma(args: String) -> int:
	var depth := 0
	for i in args.length():
		var c := args[i]
		if c == "(" or c == "[":
			depth += 1
		elif c == ")" or c == "]":
			depth -= 1
		elif c == "," and depth == 0:
			return i
	return -1


func _strip_trig(expression: String) -> String:
	var regex := RegEx.create_from_string("(sin|cos|fmod|randf_range|lerpf)\\([^()]*(\\([^()]*\\)[^()]*)*\\)")
	return regex.sub(expression, "0", true)


func _numbers(expression: String) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	for m in RegEx.create_from_string("(?<![\\w.])\\d+\\.?\\d*").search_all(expression):
		result.append(float(m.get_string()))
	return result


# ---------------------------------------------------------------------------
# 開槍的樣子（NE-579）
# ---------------------------------------------------------------------------

func _test_gunfire() -> void:
	var errors := GunFx.validate()
	check(errors.is_empty(), "gunfire looks have no errors: %s" % ", ".join(errors))
	check(GunfireAtlas.texture() != null and GunfireAtlas.variants(&"flash_rifle") >= 3, "the muzzle flash has several shapes so that sustained fire does not repeat")
	var flashes := {}
	for id in ["pistol", "spread", "laser", "railgun"]:
		flashes[GunFx.look_for((load("res://data/weapons/%s.tres" % id) as WeaponData).projectile)["flash"]] = true
	check(flashes.size() == 4, "pistol, shotgun, laser and railgun each have a flash of their own")
	await open_level(10.0)
	var field := Fx.sprites()
	var marks := Fx.marks()
	check(field != null and marks != null and marks.z_index < WorldLayers.CHARACTERS_BOTTOM, "bullet marks stay behind every character")
	var rifle := load("res://data/weapons/rifle.tres") as WeaponData
	var look := GunFx.look_for(rifle.projectile)
	var at := level.player.global_position + Vector2(0, -40)
	for i in field.capacity() * 2:
		GunFx.fire(look, at, Vector2.RIGHT, rifle.color)
	check(field.alive_count() <= field.capacity(), "sustained fire never grows past the fixed capacity (%d)" % field.alive_count())
	field.clear()
	Settings.set_reduce_flashes(false)
	GunFx.fire(look, at, Vector2.RIGHT, rifle.color)
	var bright := field._col0[0].get_luminance()
	field.clear()
	Settings.set_reduce_flashes(true)
	GunFx.fire(look, at, Vector2.RIGHT, rifle.color)
	check(field._col0[0].get_luminance() < bright, "reduce flashes dims the muzzle flash")
	Settings.set_reduce_flashes(false)
	# 牆：正面打出的塵土朝外，斜著打的往彈開的方向偏；彈痕只留在不會動的牆上。
	field.clear()
	marks.clear()
	HitFeedback.play(&"concrete", at, Vector2.LEFT, Color.WHITE, {"incoming": Vector2(300, 0), "marks": true})
	check(absf(wrapf(field._rot[0] - PI, -PI, PI)) < 0.3 and marks.alive_count() == 1, "dust flies straight out of a wall that is hit head-on, and the wall keeps a mark")
	field.clear()
	HitFeedback.play(&"concrete", at, Vector2.UP, Color.WHITE, {"incoming": Vector2(300, 80)})
	check(cos(field._rot[0]) > 0.3 and sin(field._rot[0]) < 0.0 and marks.alive_count() == 1, "a grazing shot throws the dust onward along the bullet's path")
	field.clear()
	marks.clear()
	var heat := MuzzleHeat.new()
	for i in 14:
		heat.add(float(look["heat"]))
	var wisps := 0
	for i in 240:
		wisps += int(heat.tick(1.0 / 60.0))
	check(wisps >= 2 and wisps <= 12 and heat.level == 0.0, "a hot barrel smokes for a moment and cools down (%d wisps)" % wisps)
	await end_level(level)


# ---------------------------------------------------------------------------
# 攻擊預警（NE-580）
# ---------------------------------------------------------------------------

func _test_telegraph() -> void:
	await open_level(10.0)
	var enemy := spawn(GRUNT_PATH, 20.0)
	enemy._start_telegraph(0.5)
	await physics_frames(2)
	check(enemy._telegraph_fx != null and enemy._telegraph_fx.is_showing(), "an enemy shows a glint the moment it winds up")
	var eye := enemy._eye_point()
	var chest := enemy.global_position - Vector2(0, enemy.data.body_size.y * 0.5)
	check(eye.y < chest.y and absf(eye.x - chest.x) < enemy.data.body_size.x, "the glint sits on the head whichever way the enemy faces (%s from %s)" % [eye, chest])
	enemy._cancel_telegraph() if enemy.has_method(&"_cancel_telegraph") else enemy.set(&"_telegraph_left", 0.0)
	enemy.set_physics_process(false)
	await physics_frames(3)
	check(not enemy._telegraph_fx.is_showing(), "nothing glows once the wind-up is over")
	check(enemy._telegraph_fx.material == TelegraphFx.shared_material(), "every enemy shares one telegraph material")
	enemy._telegraph_fx.beam(enemy.global_position, enemy.global_position + Vector2(80, 0), 1.0)
	enemy._telegraph_fx.beam(enemy.global_position, enemy.global_position, 1.0)
	check(enemy._telegraph_fx._count == 2, "a locked beam adds its light and the charge at the muzzle; an empty one adds nothing")
	TelegraphFx.beams_hidden = true
	enemy._telegraph_fx.beam(enemy.global_position, enemy.global_position + Vector2(80, 0), 1.0)
	TelegraphFx.beams_hidden = false
	check(enemy._telegraph_fx._count == 3, "without the beam the light at the muzzle still warns")
	await end_level(level)


## 清掃線與雷射柵欄：預警與通電都看得到，休息時什麼都不留；預警和會受傷的是同一段地。
func _test_hazard_warnings() -> void:
	await open_level(10.0)
	var lane := FactorySweepLane.new()
	lane.configure(load("res://data/props/ch4_lower_sweep.tres"), 16)
	lane.position = level.player.global_position
	level.add_child(lane)
	await physics_frames(3)
	check(lane._state == FactorySweepLane.State.WARNING and lane._fx != null and lane._fx.is_showing(), "the sweep raises dust and light before it bites")
	lane._time_left = 0.0
	await physics_frames(2)
	check(lane._state == FactorySweepLane.State.LIVE and lane._fx.is_showing(), "the current is visible while it hurts")
	lane._time_left = 0.0
	await physics_frames(4)
	check(lane._state == FactorySweepLane.State.RECOVERING and not lane._fx.is_showing(), "nothing glows while the sweep rests")
	lane.queue_free()
	var fence := LaserFence.new()
	fence.setup(Rect2(level.player.global_position + Vector2(60, -72), Vector2(16, 72)), LaserFence.ON_TIME + LaserFence.OFF_TIME - LaserFence.WARN_TIME * 0.5)
	level.add_child(fence)
	await physics_frames(2)
	check(not fence.is_on() and fence._fx.is_showing(), "the fence spits sparks at both ends before it turns on")
	fence.queue_free()
	await end_level(level)


# ---------------------------------------------------------------------------
# 彈道拖尾
# ---------------------------------------------------------------------------

func _test_projectile_trails() -> void:
	for file in DirAccess.get_files_at("res://data/projectiles"):
		if file.ends_with(".tres"):
			var spec := load("res://data/projectiles/" + file) as ProjectileSpec
			check(spec != null and spec.validate().is_empty() and not GunFx.look_for(spec).is_empty(), "%s has a valid look" % file)
	check((load("res://data/projectiles/grenade.tres") as ProjectileSpec).smoke_trail, "the launcher shell leaves a smoke trail")
	await open_level(10.0)
	var rifle := load("res://data/projectiles/rifle_shot.tres") as ProjectileSpec
	var from := level.player.global_position + Vector2(0, -60)
	var bullet := ProjectilePool.spawn(rifle, from, Vector2.RIGHT, Combat.Team.PLAYER)
	check(bullet != null and bullet._streak == 0.0, "a fresh bullet starts without a streak")
	await physics_frames(1)
	check(bullet._streak <= bullet.global_position.distance_to(from) + 0.01, "the streak never reaches behind the muzzle (%.1f)" % bullet._streak)
	var full := await _grown_streak(bullet)
	check(full > 8.0 and full <= rifle.trail_distance, "a fast bullet is a streak within its limit (%.1f)" % full)
	Engine.time_scale = 0.2
	await physics_frames(2)
	check(bullet._streak < full * 0.4, "slow motion shows the slug instead of the streak (%.1f of %.1f)" % [bullet._streak, full])
	Engine.time_scale = 1.0
	bullet.deactivate()
	var slow := ProjectilePool.spawn(load("res://data/projectiles/grunt_shot.tres") as ProjectileSpec, from, Vector2.RIGHT, Combat.Team.ENEMY)
	var slow_full := await _grown_streak(slow)
	check(slow_full >= slow.spec.trail_distance - Projectile.STREAK_STEP and slow_full <= slow.spec.trail_distance,
			"an enemy round draws its whole streak (%.1f of %.1f)" % [slow_full, slow.spec.trail_distance])
	check(slow_full < full, "a slow enemy round is shorter than the player's bullet (%.1f, the player's is %.1f)" % [slow_full, full])
	slow.deactivate()
	var again := ProjectilePool.spawn(rifle, from, Vector2.RIGHT, Combat.Team.PLAYER)
	check(again != null and again._streak == 0.0, "a pooled bullet starts clean (no old streak)")
	again.deactivate()
	await physics_frames(2)
	await end_level(level)


## 等拖影長滿再量：慢的機器一格補跑好幾步，剛結束的慢動作也會讓第一步變短，固定等幾格量到的長度不一樣。
func _grown_streak(bullet: Projectile) -> float:
	var last := -1.0
	for i in 60:
		if bullet._streak > 0.0 and bullet._streak == last:
			break
		last = bullet._streak
		await physics_frames(1)
	return bullet._streak


# ---------------------------------------------------------------------------
# 玩家特效
# ---------------------------------------------------------------------------

func _test_shield_presentation() -> void:
	var surface := ShieldSurface.new()
	check(ShieldSurface._cuff != null and ShieldSurface._carriage != null and ShieldSurface._root != null
			and ShieldSurface._slider != null and ShieldSurface._nose != null, "the game resolves every imported deflector piece")
	surface.parts.assign([&"extension_plate", &"deflect_coat"])
	surface.update(0.02, true, false, Vector2.RIGHT, 165.0)
	check(surface.slide_offsets() == Vector2.ZERO, "the pivot starts opening before the slides travel")
	surface.update(0.02, true, false, Vector2.RIGHT, 165.0)
	check(surface.slide_offsets().x > 0.0 and surface.slide_offsets().y == 0.0, "the inner rail moves before the upgraded nose")
	surface.update(0.04, true, false, Vector2.RIGHT, 165.0)
	check(surface.slide_offsets().is_equal_approx(Vector2(14.0, 10.0)), "the coated extension fully deploys both nested slides")
	surface.update(0.12, false, false, Vector2.RIGHT, 165.0)
	check(surface.slide_offsets() == Vector2.ZERO, "releasing the guard retracts both slides")
	surface.parts.clear()
	surface.update(0.04, true, false, Vector2.RIGHT, 120.0)
	check(surface.extension > 0.0 and surface.extension < 1.0, "shield raises progressively without delaying guard")
	check(is_equal_approx(surface._rim[0].angle(), -PI / 3.0) and is_equal_approx(surface._rim[-1].angle(), PI / 3.0), "shield endpoints match the real 120 degree defence cone")
	var front_only := true
	for point in surface._rim:
		front_only = front_only and point.x > 0.0 and is_equal_approx(point.length(), ShieldSurface.RADIUS)
	check(front_only, "the field has body-sized reach and never depicts rear protection")
	surface.update(0.04, true, false, Vector2.UP, 120.0)
	check(is_equal_approx(surface.extension, 1.0) and surface.direction == Vector2.UP, "raised shield follows vertical aim")
	surface.notify_impact(Vector2(-1, 0))
	check(surface.impact_direction == Vector2.LEFT, "impact feedback records the incoming direction")
	surface.update(0.04, false, true, Vector2.LEFT, 120.0)
	check(surface.break_left > 0.0 and surface.extension < 1.0 and surface.direction == Vector2.UP, "guard break fragments retain their direction while lowering")
	surface.update(0.09, false, true, Vector2.LEFT, 120.0)
	check(surface.extension == 0.0 and surface.break_left > 0.0 and surface.direction == Vector2.UP, "break fragments keep the old direction after the base field disappears")
	surface.update(1.0, false, true, Vector2.RIGHT, 120.0)
	check(surface.break_left == 0.0 and surface.extension == 0.0, "lower and break presentation expire without lingering particles")
	var center := Vector2(10, -22)
	check(ShieldSurface.contact(center, Vector2(1, 1), Vector2.RIGHT).is_equal_approx(center + Vector2(1, 1).normalized() * ShieldSurface.RADIUS), "shield contact mark follows the source angle")
	check(ShieldSurface.contact(center, Vector2.ZERO, Vector2.ZERO).is_equal_approx(center + Vector2.RIGHT * ShieldSurface.RADIUS), "missing contact direction has a finite safe fallback")
	await open_level(10.0)
	var player := level.player
	player.set_physics_process(false)
	player.aim_dir = Vector2.RIGHT
	player.is_blocking = true
	player._block_time = player.parry_window_length() + 0.01
	var energy := player.guard
	var info := DamageInfo.create(1, Combat.Team.ENEMY, &"test_shield", Vector2.LEFT * 100.0)
	info.is_projectile = true
	check(player._guard(info) == Hurtbox.Guard.BLOCK and player.guard < energy, "larger shield still consumes normal guard energy")
	energy = player.guard
	info.knockback = Vector2.RIGHT * 100.0
	check(player._guard(info) == Hurtbox.Guard.NONE and player.guard == energy, "rear projectile passes through without spending guard")
	info.knockback = -Vector2.RIGHT.rotated(deg_to_rad(61.0)) * 100.0
	check(player._guard(info) == Hurtbox.Guard.NONE, "one degree beyond visible shield remains undefended")
	info.knockback = -Vector2.RIGHT.rotated(deg_to_rad(59.0)) * 100.0
	player._block_time = 0.0
	check(player._guard(info) == Hurtbox.Guard.REFLECT, "inside the visible cone the original perfect window reflects once")
	check(player._visual._shield.impact_direction.is_equal_approx(Vector2.RIGHT.rotated(deg_to_rad(59.0))), "off-centre reflection marks its own shield segment")
	await end_level(level)


## 擋判按來襲角度判定，回饋另落在實際零件的有效長度內。
func _test_plate_contact() -> void:
	var surface := ShieldSurface.new()
	var wrist := Vector2(13.0, -32.0)
	var at := Vector2(28.0, -22.0)
	check(surface.position_on_surface(at, wrist, Vector2.RIGHT, 1, 1.0) == wrist,
			"an immediate parry starts at the latched wrist before the plate has unfolded")
	for tier in 3:
		if tier == 1:
			surface.parts.append(&"extension_plate")
		elif tier == 2:
			surface.parts.append(&"deflect_coat")
		for face: int in [1, -1]:
			var aim := Vector2(face, -0.22).normalized()
			surface.update(0.12, true, false, aim, 165.0)
			var mount := Vector2(wrist.x * face, wrist.y)
			var pose := surface._plate_transform(mount, aim, face, 1.0)
			var axes := pose.affine_inverse()
			var low := axes * surface.position_on_surface(pose * Vector2(-80.0, 30.0), mount, aim, face, 1.0)
			var high := axes * surface.position_on_surface(pose * Vector2(80.0, -30.0), mount, aim, face, 1.0)
			var middle := axes * surface.position_on_surface(pose * Vector2(3.0, 30.0), mount, aim, face, 1.0)
			var tips := [20.5, 27.0, 36.6]
			check(low.is_equal_approx(Vector2(-10.0, 0.0)) and high.is_equal_approx(Vector2(tips[tier], 0.0))
					and middle.is_equal_approx(Vector2(3.0, 0.0)),
					"tier %d facing %d projects the impact to the plate and clamps it to the exposed ends (%s / %s / %s)" % [tier, face, low, middle, high])


## 盾由前臂義體投射（NE-239）：每把武器、上下瞄準、站／跑／跳、兩個面向，手腕都貼在身體旁（不漂浮），
## 投射線從手腕連到盾面內緣、長度不超過盾半徑的 1.5 倍。盾的圓心是實際防禦判定的身體中心，不為了貼手而移動。
## 用真正的按鍵舉盾與移動、手把右搖桿瞄準。
func _test_shield_attachment() -> void:
	await open_level(20.0)
	var player := level.player
	var visual: PlayerVisual = player._visual
	AimInput.set_virtual_gamepad(player, true)
	var aims: Array[Vector2] = [Vector2.RIGHT, Vector2(1, -1).normalized(), Vector2(1, 0.8).normalized(), Vector2(0.15, -1).normalized()]
	var worst := 0.0
	var failures: Array[String] = []
	for file in DirAccess.get_files_at("res://data/weapons"):
		if not file.ends_with(".tres"):
			continue
		var weapon := load("res://data/weapons/" + file) as WeaponData
		if weapon == null:
			continue
		player.loadout.reset(weapon)
		for face: float in [1.0, -1.0]:
			for aim in aims:
				var dir := Vector2(aim.x * face, aim.y)
				for motion: String in ["stand", "run", "air"]:
					place_player(20.0)
					PadInput.press(&"block")
					_press_stick(dir)
					if motion == "run":
						PadInput.press(&"move_right" if face > 0.0 else &"move_left")
					if motion == "air":
						PadInput.press(&"jump")
					await physics_frames(12)
					await frames(2)
					var center := visual.to_local(player.global_position + Vector2(0, -Player.BODY_SIZE.y * 0.5))
					var wrist := visual.shield_wrist_local()
					var reach := wrist.distance_to(_expected_deflector_mount(visual))
					var from_body := wrist - center
					worst = maxf(worst, reach)
					if not player.is_blocking or reach > 0.01 or absf(from_body.x) > 22.0 or absf(from_body.y) > 36.0:
						failures.append("%s face %d aim %s %s: reach %.1f wrist %s" % [weapon.id, int(face), dir, motion, reach, from_body])
					if not weapon.is_melee():
						var rig := visual.rig
						var gun := rig.weapon_root()
						var hip := rig.to_local(rig.bone(&"hip").global_position)
						var palm := rig.bone(&"hand_front").to_global(rig.hand_grip_offset(&"hand_front"))
						var grip_error := palm.distance_to(gun.global_position)
						if not gun.visible or absf(gun.position.y - hip.y) > 6.0 or gun.rotation < 0.4 or grip_error > 0.05:
							failures.append("%s face %d aim %s %s: guard gun pos %s hip %s angle %.2f grip error %.2f" %
									[weapon.id, int(face), dir, motion, gun.position, hip, gun.rotation, grip_error])
					for action: StringName in [&"block", &"move_left", &"move_right", &"jump"]:
						PadInput.release(action)
					await physics_frames(20)
	_press_stick(Vector2.ZERO)
	AimInput.set_virtual_gamepad(player, false)
	check(failures.is_empty(), "the guard remains anchored to the rear forearm for every weapon, aim, motion and facing (worst offset %.2f): %s" % [worst, failures.slice(0, 4)])
	await end_level(level)


## 盾的三種結果（NE-239）：普通格擋、完美反彈、破防各自只有自己的聲音與回饋，同一發子彈只結算一次；
## 接觸點標在真正的來襲方向上，普通格擋把角色往後推。用真正的按鍵舉盾與真的敵方子彈。
func _test_shield_outcomes() -> void:
	await open_level(20.0)
	var player := level.player
	var visual: PlayerVisual = player._visual
	var spec := load("res://data/projectiles/grunt_shot.tres") as ProjectileSpec
	var heard: Array[StringName] = []
	var listen := func(id: StringName) -> void:
		if id in [&"player_block", &"parry", &"guard_break"]:
			heard.append(id)
	Sfx.sound_played.connect(listen)
	AimInput.set_virtual_gamepad(player, true)
	_press_stick(Vector2.RIGHT)
	await physics_frames(6)
	# 普通格擋：舉盾超過完美窗口後，前方斜上來一發。
	PadInput.press(&"block")
	await physics_frames(int(ceil(player.parry_window_length() * 60.0)) + 4)
	var guard_before := player.guard
	var x_before := player.global_position.x
	var incoming := Vector2(-1.0, 0.35).normalized()
	ProjectilePool.spawn(spec, player.global_position + Vector2(0, -Player.BODY_SIZE.y * 0.5) - incoming * 40.0, incoming, Combat.Team.ENEMY)
	await physics_frames(40)
	var cost := maxf(1.0, spec.damage) * player.tuning.guard_cost_per_damage
	check(heard == [&"player_block"], "a normal block plays only the block sound, once: %s" % [heard])
	check(is_equal_approx(player.guard, guard_before - cost), "one shot settles the guard cost exactly once (%.1f -> %.1f)" % [guard_before, player.guard])
	check(visual._shield.impact_direction.is_equal_approx(-incoming), "the impact mark sits where the shot came from (%s)" % visual._shield.impact_direction)
	var shown := visual._shield.impact_position
	var directional_mark := Vector2(0, -Player.BODY_SIZE.y * 0.5) - incoming * ShieldSurface.RADIUS
	check(shown.is_finite() and shown.distance_to(directional_mark) > 4.0,
			"the real projectile's block flash moves off the old body-centred arc and onto the forearm (%s)" % shown)
	check(player.global_position.x < x_before, "a block pushes the player back from the hit")
	PadInput.release(&"block")
	await physics_frames(40)
	# 完美反彈：舉盾的同一刻被打到。只有反彈聲，盾量不變。
	heard.clear()
	PadInput.press(&"block")
	await physics_frames(1)
	guard_before = player.guard
	var chest := player.global_position + Vector2(0, -Player.BODY_SIZE.y * 0.5)
	ProjectilePool.spawn(spec, chest + Vector2(18, 0), Vector2.LEFT, Combat.Team.ENEMY)
	await physics_frames(20)
	check(heard == [&"parry"], "a perfect block plays only the parry sound, once: %s" % [heard])
	check(is_equal_approx(player.guard, guard_before), "a perfect block costs no guard")
	PadInput.release(&"block")
	await physics_frames(40)
	# 破防：最後一點盾量被打掉，只播破防聲，不再疊一個格擋聲與白色火花；角色踉蹌、盾放下。
	heard.clear()
	PadInput.press(&"block")
	await physics_frames(int(ceil(player.parry_window_length() * 60.0)) + 4)
	player.guard = 0.5
	ProjectilePool.spawn(spec, player.global_position + Vector2(30, -Player.BODY_SIZE.y * 0.5), Vector2.LEFT, Combat.Team.ENEMY)
	await physics_frames(30)
	check(heard == [&"guard_break"], "breaking the guard plays only the break sound: %s" % [heard])
	check(player.is_guard_broken() and not player.is_blocking and player.state == Player.State.STAGGERED, "a broken guard staggers and lowers the shield")
	PadInput.release(&"block")
	_press_stick(Vector2.ZERO)
	AimInput.set_virtual_gamepad(player, false)
	Sfx.sound_played.disconnect(listen)
	await end_level(level)


## 舉盾、收盾的畫面過渡不改變防禦規則（NE-239）：完美窗口從按下的那一格起算（盾面還在展開也算），
## 連按縮短窗口的規則照舊，收盾動畫期間已經不擋。
func _test_shield_rules_unchanged() -> void:
	await open_level(20.0)
	var player := level.player
	var tuning := player.tuning
	var base := clampf(tuning.parry_window, Player.PARRY_WINDOW_MIN, Player.PARRY_WINDOW_MAX)
	var sample := preload("res://tests/helpers/shield_physics_sample.gd").new()
	sample.player = player
	player.add_child(sample)
	# Register the observer before pressing; sample its first post-player step,
	# without waiting for a variable-duration visual update.
	await physics_frames(2)
	PadInput.press(&"block")
	var raised: Dictionary = await sample.capture()
	check(raised.get("blocking", false) and raised.get("extension", 1.0) < 1.0 and raised.get("parry", false), "the guard is live on the press frame while the shield is still rising (extension %.2f)" % raised.get("extension", -1.0))
	check(is_equal_approx(float(raised.get("window", -1.0)), base), "a fresh raise keeps the original perfect window (%.3f)" % raised.get("window", -1.0))
	await physics_frames(15)
	PadInput.release(&"block")
	var lowered: Dictionary = await sample.capture()
	check(not lowered.get("blocking", true) and lowered.get("extension", 0.0) > 0.0, "while the shield fades out it no longer blocks (extension %.2f)" % lowered.get("extension", -1.0))
	PadInput.press(&"block")
	var repeated: Dictionary = await sample.capture()
	check(is_equal_approx(float(repeated.get("window", -1.0)), base * tuning.parry_window_repeat_scale), "mashing still shortens the perfect window (%.3f)" % repeated.get("window", -1.0))
	PadInput.release(&"block")
	await physics_frames(int(ceil(tuning.parry_repeat_time * 60.0)) + 6)
	PadInput.press(&"block")
	var recovered: Dictionary = await sample.capture()
	check(is_equal_approx(float(recovered.get("window", -1.0)), base), "after a pause the full perfect window returns")
	print("SHIELD_PRESS_CLOCK " + JSON.stringify({"raise": raised, "lower": lowered, "repeat": repeated, "recovered": recovered}))
	PadInput.release(&"block")
	await end_level(level)

## 落地的每一格盾都接在手腕上（NE-239）：舉盾起跳，一路量到落地後幾格。
func _test_shield_landing_frames() -> void:
	await open_level(20.0)
	var player := level.player
	var visual: PlayerVisual = player._visual
	AimInput.set_virtual_gamepad(player, true)
	var failures: Array[String] = []
	var landed_frames := 0
	for face: float in [1.0, -1.0]:
		place_player(20.0)
		await physics_frames(10)
		PadInput.press(&"block")
		_press_stick(Vector2(face, 0.0))
		PadInput.press(&"jump")
		await physics_frames(4)
		PadInput.release(&"jump")
		var was_air := false
		var after_landing := -1
		for i in 120:
			await physics_frames(1)
			await frames(1)
			var on_floor := player.is_on_floor()
			was_air = was_air or not on_floor
			if was_air and on_floor and after_landing < 0:
				after_landing = 0
			var center := visual.to_local(player.global_position + Vector2(0, -Player.BODY_SIZE.y * 0.5))
			var wrist := visual.shield_wrist_local()
			var reach := wrist.distance_to(_expected_deflector_mount(visual))
			var from_body := wrist - center
			if reach > 0.01 or absf(from_body.x) > 22.0 or absf(from_body.y) > 36.0:
				failures.append("face %d frame %d floor %s: reach %.1f wrist %s" % [int(face), i, on_floor, reach, from_body])
			if after_landing >= 0:
				after_landing += 1
				landed_frames += 1
				if after_landing > 8:
					break
		PadInput.release(&"block")
		_press_stick(Vector2.ZERO)
		await physics_frames(20)
	AimInput.set_virtual_gamepad(player, false)
	check(landed_frames >= 16, "both jumps were followed through their landing (%d frames)" % landed_frames)
	check(failures.is_empty(), "the deflector stays on the forearm on every frame of the jump and landing: %s" % [failures.slice(0, 4)])
	await end_level(level)


func _test_guard_footing() -> void:
	await open_level(20.0)
	var player := level.player
	var animator: HumanoidAnimator = player._visual.rig.animator
	AimInput.set_virtual_gamepad(player, true)
	for facing: int in [1, -1]:
		place_player(20.0)
		_press_stick(Vector2(facing, 0.0))
		PadInput.press(&"block")
		await physics_frames(25)
		check(player.is_blocking and player.is_on_floor(), "guard footing sampled in a grounded hold")
		for foot in [&"foot_front", &"foot_back"]:
			var depth := animator.foot_contact_depth(foot)
			check(absf(depth) <= 0.5, "both soles rest on the ground in a held guard: %s facing %d depth %.3f" % [foot, facing, depth])
		var direction := &"move_right" if facing > 0 else &"move_left"
		PadInput.press(direction)
		await physics_frames(12)
		check(absf(player.velocity.x) > 10.0 and player.is_blocking, "guarded movement keeps its real gait")
		PadInput.release(direction)
		await physics_frames(28)
		for foot in [&"foot_front", &"foot_back"]:
			var depth := animator.foot_contact_depth(foot)
			check(absf(depth) <= 0.5, "the two-foot brace returns after moving: %s facing %d depth %.3f" % [foot, facing, depth])
		PadInput.release(&"block")
		await physics_frames(10)
	_press_stick(Vector2.ZERO)
	AimInput.set_virtual_gamepad(player, false)
	await end_level(level)


func _expected_deflector_mount(visual: PlayerVisual) -> Vector2:
	var hand := visual.rig.bone(&"hand_back").global_position
	var elbow := visual.rig.bone(&"arm_back_lower").global_position
	return visual.to_local(hand.lerp(elbow, 0.22))


func _press_stick(direction: Vector2) -> void:
	for pair: Array in [[&"aim_right", maxf(0.0, direction.x)], [&"aim_left", maxf(0.0, -direction.x)], [&"aim_down", maxf(0.0, direction.y)], [&"aim_up", maxf(0.0, -direction.y)]]:
		if float(pair[1]) > 0.01:
			PadInput.press(pair[0], float(pair[1]))
		else:
			PadInput.release(pair[0])


func _test_player_fx() -> void:
	await open_level(10.0)
	var player := level.player
	var at := player.global_position + Vector2(20, -24)
	var recipes := {
		"parry": func() -> void: PlayerFx.parry(at, Vector2.RIGHT),
		"block": func() -> void: PlayerFx.block(at, Vector2(-1, 0)),
		"dash": func() -> void: PlayerFx.dash(player.global_position, Vector2.RIGHT),
		"ability": func() -> void: PlayerFx.ability(at, Palette.CYAN, 150.0),
		"respawn": func() -> void: PlayerFx.respawn(player.global_position),
	}
	for name: String in recipes.keys():
		await physics_frames(60)  # 讓上一個配方的粒子散掉
		var before := Fx.particle_count()
		(recipes[name] as Callable).call()
		var added := Fx.particle_count() - before
		check(added >= 1 and added <= 40, "%s fx emits a bounded number of particles (%d)" % [name, added])
	# 呼叫端確實觸發：完美反彈與格擋。
	await physics_frames(60)
	var base := Fx.particle_count()
	player._on_parry(DamageInfo.create(1, Combat.Team.ENEMY, &"test"), at)
	check(Fx.particle_count() - base >= 10, "a perfect parry plays the new burst on top of the old effect (%d)" % (Fx.particle_count() - base))
	var previous_flash_setting := Settings.get_reduce_flashes()
	var opacity: PackedVector2Array = []
	for reduced: bool in [false, true]:
		await physics_frames(4)  # 同一瞬間同一處的閃光只畫一個
		Settings.set_reduce_flashes(reduced)
		MeleeFx.hit(at, Vector2.RIGHT, Palette.CYAN, &"pierce", false)
		var field := Fx._glow
		var star := posmod(field._cursor - 2, ParticleField.CAPACITY)
		var glow := posmod(field._cursor - 1, ParticleField.CAPACITY)
		check(field._cell[star] == VfxAtlas.Cell.FLARE and field._cell[glow] == VfxAtlas.Cell.GLOW,
			"melee contact emits its star and halo with Reduce Flashes %s" % reduced)
		opacity.append(Vector2(field._col0[star].a, field._col0[glow].a))
	Settings.set_reduce_flashes(previous_flash_setting)
	check(opacity[0].is_equal_approx(Vector2(0.85, 0.45)), "normal impact keeps its original flare opacity")
	check(opacity[1].is_equal_approx(opacity[0] * Settings.REDUCED_FLASH_SCALE),
		"Reduce Flashes dims both additive impact layers using the configured scale")
	await physics_frames(3)
	await end_level(level)


func _test_dash_and_materialize() -> void:
	await open_level(10.0)
	var player := level.player
	var visual: PlayerVisual = player._visual
	player._dash_cooldown_left = 0.0
	player._try_dash(1.0)
	await physics_frames(12)
	check(is_instance_valid(visual._ghost_pool) and visual._ghost_pool.active_count() > 0 and visual._ghost_pool.active_count() <= PlayerVisual.MAX_GHOSTS, "real dash leaves bounded actual-pose silhouettes")
	if is_instance_valid(visual._ghost_pool):
		for slot in visual._ghost_pool.slots:
			if slot.visible:
				check(absf(slot.facing) == 1.0 and slot.used > 0, "actual-pose snapshot stores a valid captured rig facing and geometry")
	await physics_frames(60)
	check(is_instance_valid(visual._ghost_pool) and visual._ghost_pool.active_count() == 0, "afterimages fade out and release source texture leases")
	visual.notify_parry()
	await frames(2)
	check(visual._parry_flash > 0.0, "the parry starburst is playing")
	player.play_respawn_fx()
	# The fade advances in render time; physics can run several steps before it draws.
	var half_duration := PlayerVisual.MATERIALIZE_TIME * 0.5
	check(is_equal_approx(visual._materialize_left, PlayerVisual.MATERIALIZE_TIME), "respawn starts the full body fade")
	visual._process(half_duration)
	check(is_equal_approx(visual.modulate.a, 0.5), "a respawn fades the body in")
	visual._process(half_duration)
	check(visual._materialize_left == 0.0 and visual.modulate.a >= 0.99, "the fade-in ends fully visible")
	_check_safe_lift(player, visual)
	await end_level(level)


## 受傷無敵（NE-596）：人一直不透明，一秒亮三下，保護結束時剛好暗回原樣；減少閃光時穩定亮著。
func _check_safe_lift(player: Player, visual: PlayerVisual) -> void:
	var reduced := Settings.get_reduce_flashes()
	for calm: bool in [false, true]:
		Settings.set_reduce_flashes(calm)
		var peaks := 0
		var last := 0.0
		var solid := true
		for step in range(60, -1, -1):
			player.health._invulnerable_left = step / 60.0
			visual._process(0.0)
			solid = solid and visual.modulate.a == 1.0
			peaks += int(visual.rig._safe_lift > last + 1.0)
			last = visual.rig._safe_lift
		check(solid, "she stays solid all through the safe second (calm %s)" % calm)
		check(peaks == (1 if calm else 3), "the safe second reads as %d lift(s) (calm %s)" % [peaks, calm])
		check(last == 0.0, "the lift is gone the moment the protection ends")
	Settings.set_reduce_flashes(reduced)


# ---------------------------------------------------------------------------
# 環境
# ---------------------------------------------------------------------------

## 中雨（REFERENCE_RAIN）時每層的雨滴數加總。
func _rain_drops() -> int:
	var total := 0
	for layer: Dictionary in RainLayer.LAYERS:
		total += int(layer["count"])
	return total


func _test_environment() -> void:
	await open_level(10.0)
	var rain := RainLayer.new()
	level.add_child(rain)
	var winds: Array[float] = []
	for t in range(0, 60, 2):
		rain._time = float(t)
		winds.append(rain._wind())
	check(winds.max() - winds.min() > 0.02 and winds.min() > 0.0 and winds.max() < RainLayer.WIND * 2.0, "the wind gusts but stays in range (%.3f..%.3f)" % [winds.min(), winds.max()])
	rain._time = 0.0
	var drift := rain._drift
	rain._process(0.5)
	check(rain._drift > drift, "rain drift accumulates with the wind")
	# 整片雨是固定數量的實例：每層一份 MultiMesh，建立後只改「畫幾滴」，不重建也不增長（位置在著色器算，CPU 不逐滴計算）。
	var drops := 0
	for i in RainLayer.LAYERS.size():
		drops += rain.capacity_of(i)
	check(drops == _rain_drops(), "the rain is a fixed set of drops (%d)" % drops)
	await frames(3)
	var after := 0
	for i in RainLayer.LAYERS.size():
		after += rain.capacity_of(i)
	check(after == drops, "drawing the rain does not grow it")
	rain.queue_free()
	var vent := SteamVent.new()
	level.add_child(vent)
	vent.position = level.player.global_position + Vector2(200, 0)
	var bursts := 0
	var was := false
	vent._burst_in = 0.1
	for i in 600:
		vent._process(1.0 / 30.0)
		var now := vent._burst_left > 0.0
		if now and not was:
			bursts += 1
		was = now
	check(bursts >= 2, "the vent bursts periodically (%d bursts in 20 s)" % bursts)
	vent.queue_free()
	var sign_node := NeonSign.new()
	sign_node.text = "拉麵"
	level.add_child(sign_node)
	await frames(2)
	sign_node._burst_flicks = 2
	sign_node._off_left = 0.05
	var offs := 0
	var was_off := false
	for i in 120:
		sign_node._process(1.0 / 60.0)
		var off_now := sign_node._off_left > 0.0
		if off_now and not was_off:
			offs += 1
		was_off = off_now
		if offs >= 3:
			break
	check(offs >= 2, "a neon flicker can come in a quick burst of several blinks (%d)" % offs)
	check(sign_node._restrike_left >= 0.0, "the sign re-strikes after a blink")
	# NE-662：打到的那個字不再亮，其他字照亮。
	sign_node.grazed(sign_node.to_global(Vector2(10.0, NeonSign.PADDING + NeonSign.CHAR_STEP * 1.5)), Vector2.RIGHT)
	check(sign_node._dead.keys() == [1] and is_equal_approx(sign_node.alive_share(), 0.5), "a shot puts out the letter it hits and leaves the other one lit")
	sign_node.queue_free()
	await physics_frames(3)
	await end_level(level)


## 散彈五顆打在同一處只開一盞閃光燈：引擎每個物件最多吃 16 盞，多的會把路燈擠掉、背景黑一下。
func _test_volley_shares_one_light() -> void:
	await open_level(10.0)
	for light: PointLight2D in Fx._lights:
		light.enabled = false
	var lit := func() -> int: return Fx._lights.filter(func(l: PointLight2D) -> bool: return l.enabled).size()
	for i in 5:
		Fx._on_hit_confirmed(Vector2(200.0, 100.0 + i * 5.0), false)
	check(lit.call() == 1, "five pellets in one place share a light (%d)" % lit.call())
	Fx._on_hit_confirmed(Vector2(400.0, 100.0), false)
	Fx._on_hit_confirmed(Vector2(200.0, 100.0), true)
	check(lit.call() == 3, "a hit elsewhere and a kill keep their own lights (%d)" % lit.call())
	await end_level(level)


func _test_dual_team_explosion() -> void:
	await open_level(10.0)
	var enemy := spawn(GRUNT_PATH, 12.0)
	enemy.data = enemy.data.duplicate()
	enemy.data.detect_range = 0.0
	enemy.data.attack_range = 0.0
	enemy.data.move_speed = 0.0
	enemy.health.setup(999, 0.0)
	level.player.health.setup(999, 0.0)
	await physics_frames(2)
	var flashes: Array[int] = [0]
	var on_flash := func(_color: Color, _strength: float, _duration: float) -> void: flashes[0] += 1
	EventBus.ambient_flash_requested.connect(on_flash)
	var at := level.player.global_position + Vector2(16, -20)
	Fx.explosion(at, 64.0, 2, Combat.Team.PLAYER, &"test_barrel_dual")
	Fx.explosion(at, 64.0, 2, Combat.Team.ENEMY, &"test_barrel_dual")
	await physics_frames(4)
	EventBus.ambient_flash_requested.disconnect(on_flash)
	check(flashes[0] == 1, "dual-team barrel emits one ambient flash")
	check(level.player.health.current < 999 and enemy.health.current < 999, "deduplicating blast visuals preserves damage to both teams")
	await end_level(level)


## 翻滾火團（NE-601）：炸開不沉到地板底下；噴到牆往上下兩側攤開、不穿牆；地上的油火會熄；火團不超過上限，熄完就不再計算。
func _test_rolling_fire() -> void:
	FireFx.style = &"puffs"
	await open_level(10.0)
	level.player.health.setup(999, 0.0)
	await physics_frames(2)
	var feet := level.player.global_position
	Fx.explosion(feet + Vector2(60, -8), 64.0, 0, Combat.Team.PLAYER, &"test_rolling_fire")
	Fx.spill_fire(feet + Vector2(60, -8), 64.0)
	var shared := Fx._fire as FirePuffs
	check(shared != null and shared.is_burning(), "a warm blast is drawn with the rolling fire")
	if shared == null:
		await end_level(level)
		return
	var lowest := -INF
	var most := 0
	for frame in 90:
		await physics_frames(1)
		most = maxi(most, shared._alive)
		for i in FirePuffs.MAX_PUFFS:
			if shared._life[i] > 0.0:
				lowest = maxf(lowest, shared._pos[i].y)
	check(lowest <= feet.y + 0.5 and most > 8, "the blast and the burning oil stay above the ground (%.1f vs %.1f, %d puffs)" % [lowest, feet.y, most])
	var fire := FireFx.attach(level) as FirePuffs
	var from := feet + Vector2(-20, -60)
	var through := 0.0
	var up := 0
	var down := 0
	var stuck := 0  # 往下推開的那一格還在往上飄的：火一路浮過來，往下推得太輕就攤不開
	for frame in 90:
		fire.jet(from, Vector2.RIGHT, 40.0, 40.0, FireFx.Stop.WALL, 40.0)
		await physics_frames(1)
		for i in FirePuffs.MAX_PUFFS:
			if fire._life[i] > 0.0 and fire._kind[i] == FirePuffs.Kind.JET:
				through = maxf(through, fire._pos[i].x - from.x - 40.0)
				if fire._curl[i] != 0.0:
					up += int(fire._vel[i].y < -5.0)
					down += int(fire._vel[i].y > 5.0)
					stuck += int(fire._curl[i] == FirePuffs.WALL_CURL and fire._vel[i].y < 5.0)
	check(through <= 0.0 and up > 0 and down > 0 and stuck == 0, "fire against a wall spreads both ways and never passes it (%.1f past, %d up, %d down, %d pushed down but still rising)" % [through, up, down, stuck])
	await physics_frames(180)
	check(not fire.is_burning() and not fire.is_physics_processing() and not shared.is_burning() and not shared.is_physics_processing(), "every fire burns out and stops ticking")
	await end_level(level)


## 霰彈槍的三個槍口（NE-641）：龍息口的火不沉到地下、餘火不擠掉真正的油火；電叉口的鐵砂之間有電弧，換一槍不會連到上一槍；半空中的小爆炸不掉到地下。
func _test_shotgun_muzzles() -> void:
	FireFx.style = &"puffs"
	await open_level(10.0)
	level.player.health.setup(999, 0.0)
	await physics_frames(2)
	var feet := level.player.global_position
	var fire := Fx._fire as FirePuffs
	var spread := (load("res://data/weapons/spread.tres") as WeaponData).duplicate(true) as WeaponData
	spread.projectile = spread.projectile.duplicate() as ProjectileSpec
	var muzzle := feet + Vector2(10, -26)
	Fx.burn_ground(feet + Vector2(120, 0), 15.0, 9.0)
	var lowest := -INF
	var most := 0
	for shot in 4:
		spread.projectile.gunfire = &"shotgun_fire"
		WeaponSystem.fire(spread, muzzle, Vector2.RIGHT.rotated(0.2), Combat.Team.PLAYER)
		WeaponSystem.muzzle_feedback(spread, muzzle, Vector2.RIGHT.rotated(0.2))
		Fx.explosion(feet + Vector2(70, -34), 34.0, 0, Combat.Team.PLAYER, &"test_small_blast")
		for frame in 30:
			await physics_frames(1)
			most = maxi(most, fire._pools.size())
			for i in FirePuffs.MAX_PUFFS:
				if fire._life[i] > 0.0:
					lowest = maxf(lowest, fire._pos[i].y)
	check(lowest <= feet.y + 0.5, "the dragon muzzle and a blast at waist height never burn below the ground (%.1f vs %.1f)" % [lowest, feet.y])
	check(most > 1 and most <= FirePuffs.MAX_POOLS and fire._pools.any(func(spot: Array) -> bool: return float(spot[1]) == 15.0), "embers glow on the ground without pushing out burning oil (%d places)" % most)
	var sounds := {}
	for id: StringName in [&"", &"shotgun_fire", &"shotgun_choke", &"shotgun_arc"]:
		spread.projectile.gunfire = id
		sounds[GunFx.fire_sound(GunFx.look_for(spread.projectile), spread)] = true
	check(sounds.size() == 4 and sounds.has(spread.fire_sound) and sounds.keys().all(Sfx.has_sound), "each shotgun muzzle has its own shot, and a plain one keeps the gun's (%s)" % [sounds.keys()])
	spread.projectile.gunfire = &"shotgun_arc"
	var arcs := 0
	for shot in 2:
		WeaponSystem.fire(spread, muzzle, Vector2.RIGHT, Combat.Team.PLAYER)
		var flying := level.find_children("*", "Projectile", true, false).filter(func(node: Projectile) -> bool: return node.active and node.spec == spread.projectile and node._flown == 0.0)
		var linked := flying.filter(func(node: Projectile) -> bool: return node._mate != null)
		check(flying.size() == spread.pellets and linked.size() == spread.pellets - 1 and linked.all(func(node: Projectile) -> bool: return node._mate in flying),
				"each charged pellet is tied to the one before it in the same shot (%d of %d)" % [linked.size(), flying.size()])
		for frame in 12:
			await physics_frames(1)
			arcs = maxi(arcs, Fx._arcs.alive_count())
	check(arcs > 0 and arcs <= ArcField.CAPACITY / 2, "electricity jumps between the pellets without filling the arc field (%d)" % arcs)
	await end_level(level)
	FireFx.style = &""


## 貼地的爆炸只往上炸開、火球不沉到地板底下；半空中的爆炸四面炸開。用換回手繪火舌時的火球量。
func _test_blast_shape() -> void:
	FireFx.style = &"tongues"
	await open_level(10.0)
	level.player.health.setup(999, 0.0)
	await physics_frames(2)
	var feet := level.player.global_position
	var field := Fx.sprites()
	var floor_y := Fx._floor_below(feet + Vector2(60, -8), 48.0)
	check(not is_nan(floor_y) and absf(floor_y - feet.y) < 4.0, "the ground under a blast is found (%.1f vs feet %.1f)" % [floor_y, feet.y])
	check(is_nan(Fx._floor_below(feet + Vector2(60, -160), 48.0)), "a blast high in the air has no ground under it")
	Fx.explosion(feet + Vector2(60, -8), 64.0, 0, Combat.Team.PLAYER, &"test_blast_ground")
	var blobs := _blast_lumps(field)
	check(blobs.size() >= 8, "a blast is built from lumps of smoke with fire on them (%d)" % blobs.size())
	var sunk := 0
	var downward := 0
	for index: int in blobs:
		if field._pos[index].y > floor_y + 0.5:
			sunk += 1
		if field._vel[index].y > 0.5:
			downward += 1
	check(sunk == 0 and downward == 0, "a grounded blast opens upward only (%d below the floor, %d heading down)" % [sunk, downward])
	await frames(90)
	check(_blast_lumps(field).is_empty(), "the fireball and its smoke are gone within 1.5 seconds")
	Fx.explosion(feet + Vector2(60, -160), 40.0, 0, Combat.Team.PLAYER, &"test_blast_air", Palette.CYAN)
	downward = 0
	for index: int in _blast_lumps(field):
		if field._vel[index].y > 0.5:
			downward += 1
	check(downward > 0, "a blast in the air opens in every direction")
	field.clear()
	Fx.dust(feet, 6, 60.0)
	var below := 0
	for index in field.capacity():
		if field._life[index] > 0.0 and (field._grounded[index] == 0 or field._pos[index].y > feet.y + ShadowPaint.LIP):
			below += 1
	check(field.alive_count() > 0 and below == 0, "the dust of a jump rests on the ground and grows upward only")
	await frames(4)
	await end_level(level)
	FireFx.style = &""


func _blast_lumps(field: SpriteField) -> PackedInt32Array:
	var result := PackedInt32Array()
	var cells: Array[Vector2i] = []
	for cell: StringName in [&"blast_smoke", &"blast_fire", &"blast_fire_cold"]:
		var first := GunfireAtlas.pick(cell, 0)
		cells.append(Vector2i(first, first + GunfireAtlas.variants(cell)))
	for index in field.capacity():
		for cell in cells:
			if field._life[index] > 0.0 and field._index[index] >= cell.x and field._index[index] < cell.y:
				result.append(index)
	return result


## NE-238: a fast head must hit a thin target before its visible tail crosses it.
func _test_projectile_sweeps() -> void:
	var container := Node2D.new()
	runner.add_child(container)
	ProjectilePool.bind_container(container)
	var target := _projectile_target(container, Vector2(100, 0), Combat.Team.ENEMY)
	await physics_frames(2)
	for id in ["pistol", "rifle", "smg", "spread", "laser", "railgun", "launcher", "mech_cannon"]:
		var weapon := load("res://data/weapons/%s.tres" % id) as WeaponData
		var projectile_spec := weapon.projectile.duplicate() as ProjectileSpec
		projectile_spec.gravity = 0.0 # A straight lane isolates collision from ballistic aim.
		projectile_spec.explosion_radius = 0.0
		target.health.setup(100, 0.0)
		var bullet := ProjectilePool.spawn(projectile_spec, Vector2.ZERO, Vector2.RIGHT, Combat.Team.PLAYER)
		bullet.set_physics_process(false)
		bullet._physics_process(0.5)
		check(target.health.current == 100 - projectile_spec.damage, "%s does not tunnel through a thin target on a long frame" % id)
		check(bullet.global_position.x < 108.0 or projectile_spec.pierce > 0, "%s impact stays at the head rather than the far end of its frame" % id)
		bullet.deactivate()
		await physics_frames(1)
	var rail := (load("res://data/projectiles/rail_slug.tres") as ProjectileSpec).duplicate() as ProjectileSpec
	var second := _projectile_target(container, Vector2(150, 0), Combat.Team.ENEMY)
	await physics_frames(2)
	target.health.setup(100, 0.0)
	var piercing := ProjectilePool.spawn(rail, Vector2.ZERO, Vector2.RIGHT, Combat.Team.PLAYER)
	piercing.set_physics_process(false)
	piercing._physics_process(0.2)
	check(target.health.current == 94 and second.health.current == 94, "rail sweep pierces two separate targets once each within one frame")
	piercing.deactivate()
	target.guard = func(_info: DamageInfo) -> Hurtbox.Guard: return Hurtbox.Guard.REFLECT
	target.reflect_direction = Vector2.LEFT
	var friendly := _projectile_target(container, Vector2(30, 0), Combat.Team.PLAYER)
	await physics_frames(2)
	var reflected := ProjectilePool.spawn(rail, Vector2(50, 0), Vector2.RIGHT, Combat.Team.PLAYER)
	reflected.set_physics_process(false)
	reflected._physics_process(0.15)
	check(reflected.team == Combat.Team.ENEMY and friendly.health.current == 88, "reflection changes the swept mask and hits the new opposing team in the remaining frame")
	check(reflected.spec == rail and reflected._streak < reflected.global_position.distance_to(target.global_position), "reflection keeps its original projectile type without a trail across the reflector")
	reflected.deactivate()
	target.guard = Callable()
	var wall := StaticBody2D.new()
	wall.position = Vector2(100, 80)
	wall.collision_layer = Layers.WORLD
	var wall_shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(2, 50)
	wall_shape.shape = rectangle
	wall.add_child(wall_shape)
	container.add_child(wall)
	await physics_frames(2)
	var blocked := ProjectilePool.spawn(rail, Vector2(0, 80), Vector2.RIGHT, Combat.Team.PLAYER)
	blocked.set_physics_process(false)
	blocked._physics_process(0.2)
	check(not blocked.active and blocked.position.x < 103, "fast piercing heads stop at thin solid walls")
	rail.passes_walls = true
	var bypass := ProjectilePool.spawn(rail, Vector2(0, 80), Vector2.RIGHT, Combat.Team.PLAYER)
	bypass.set_physics_process(false)
	bypass._physics_process(0.2)
	check(bypass.active and bypass.position.x > 200, "wall-passing projectiles preserve their actual collision rule")
	bypass.deactivate()
	var reuse := ProjectilePool.spawn(load("res://data/projectiles/spread_pellet.tres"), Vector2(0, 160), Vector2.RIGHT, Combat.Team.PLAYER)
	check(reuse == bypass and reuse._damage_scale == 1.0 and reuse.team == Combat.Team.PLAYER and reuse._streak == 0.0, "reused projectile clears reflection, team and old trajectory when the gun changes")
	reuse.deactivate()
	# An invulnerable foreground hurtbox cannot eat a round aimed at a valid target.
	target.health.setup(100, 0.0)
	second.health.setup(100, 0.0)
	target.health.grant_invulnerability(60.0)
	var pistol := load("res://data/projectiles/pistol_shot.tres") as ProjectileSpec
	var through_immune := ProjectilePool.spawn(pistol, Vector2.ZERO, Vector2.RIGHT, Combat.Team.PLAYER)
	through_immune.set_physics_process(false)
	through_immune._physics_process(0.4)
	check(target.health.current == 100 and second.health.current == 99, "an invulnerable foreground hurtbox does not hide a valid target behind it")
	through_immune.deactivate()
	target.health._physics_process(60.0) # Expire the temporary immunity through the real timer.
	var overlap := ProjectilePool.spawn(pistol, target.global_position, Vector2.RIGHT, Combat.Team.PLAYER)
	overlap.set_physics_process(false)
	overlap._physics_process(1.0 / 60.0)
	check(target.health.current == 99 and not overlap.active, "initial overlap health=%d active=%s position=%s can_receive=%s" % [target.health.current, overlap.active, overlap.position, target.can_receive()])
	# Reuse and reflect every shipped player gun, not only the fastest rail slug.
	target.position.x = 300.0
	friendly.position.x = 200.0
	target.guard = func(_info: DamageInfo) -> Hurtbox.Guard: return Hurtbox.Guard.REFLECT
	await physics_frames(2)
	var gun_names := ["pistol", "rifle", "smg", "spread", "laser", "railgun", "launcher", "mech_cannon"]
	var doubled_damage := [2, 2, 2, 2, 6, 12, 2, 6]
	for i in gun_names.size():
		var weapon := load("res://data/weapons/%s.tres" % gun_names[i]) as WeaponData
		var gun_spec := weapon.projectile.duplicate() as ProjectileSpec
		gun_spec.gravity = 0.0
		gun_spec.explosion_radius = 0.0
		friendly.health.setup(100, 0.0)
		var round_trip := ProjectilePool.spawn(gun_spec, Vector2(250, 0), Vector2.RIGHT, Combat.Team.PLAYER)
		round_trip.set_physics_process(false)
		round_trip._physics_process(0.6)
		check(round_trip.team == Combat.Team.ENEMY and friendly.health.current == 100 - doubled_damage[i], "%s reflection team=%d health=%d position=%s target_receives=%s" % [gun_names[i], round_trip.team, friendly.health.current, round_trip.position, target.can_receive()])
		check(round_trip.spec == gun_spec, "%s reflection retains its gun-specific head" % gun_names[i])
		round_trip.deactivate()
		await physics_frames(1)
	target.guard = Callable()
	# Damage is counted by shared health, even when a head and body overlap.
	target.add_part(&"overlap", Vector2(4, 40), Vector2.ZERO, 1.0)
	second.position.x = 350.0
	target.health.setup(100, 0.0)
	second.health.setup(100, 0.0)
	await physics_frames(2)
	var layered := ProjectilePool.spawn(rail, Vector2(250, 0), Vector2.RIGHT, Combat.Team.PLAYER)
	layered.set_physics_process(false)
	layered._physics_process(0.2)
	check(target.health.current == 94 and second.health.current == 94, "piercing overlapping parts damage once: %d/%d at %s" % [target.health.current, second.health.current, layered.position])
	layered.deactivate()
	# The physical radius, not the drawn tail, decides a near miss and a graze.
	target.health.setup(100, 0.0)
	var markers: Array[StringName] = []
	var listener := func(kind: StringName) -> void: markers.append(kind)
	EventBus.hit_marker.connect(listener)
	var miss := ProjectilePool.spawn(pistol, Vector2(250, 22.1), Vector2.RIGHT, Combat.Team.PLAYER)
	miss.set_physics_process(false)
	miss._physics_process(0.1)
	check(target.health.current == 100 and markers.is_empty(), "a round outside the physical head radius causes neither damage nor hit feedback")
	miss.deactivate()
	var graze := ProjectilePool.spawn(pistol, Vector2(250, 21.9), Vector2.RIGHT, Combat.Team.PLAYER)
	graze.set_physics_process(false)
	graze._physics_process(0.1)
	check(target.health.current == 99 and markers.size() == 1, "grazing physical head hits once: health=%d markers=%d at %s" % [target.health.current, markers.size(), graze.position])
	graze.deactivate()
	EventBus.hit_marker.disconnect(listener)
	container.queue_free()
	await physics_frames(2)


func _projectile_target(container: Node2D, at: Vector2, owner_team: Combat.Team) -> Hurtbox:
	var health := HealthComponent.new()
	container.add_child(health)
	health.setup(100, 0.0)
	var target := Hurtbox.new()
	target.position = at
	target.setup(owner_team, health, Vector2(4, 40))
	container.add_child(target)
	return target


## 右鍵與手把同一防禦語義（NE-239）：同一串操作（按住、放開後馬上再舉＝完美窗口縮短、隔久一點再舉＝窗口恢復），
## 用滑鼠右鍵送一次、用手把左扳機送一次，每一格的「舉著盾」「在完美窗口內」與完美窗口長度都要一樣。
## 合成的輸入事件走和真的按鍵同一條路（Input.parse_input_event），不代表實體手把已經驗過。
func _test_block_input_parity() -> void:
	var presses := [[0, 20], [26, 50], [130, 150]]
	var results := {}
	for device: String in ["mouse", "pad"]:
		await open_level(10.0)
		var player := level.player
		player.guard = player.tuning.guard_max
		await physics_frames(2)
		var timeline: Array = []
		for frame in 170:
			for press: Array in presses:
				if frame == int(press[0]):
					_send_block(device, true)
				elif frame == int(press[1]):
					_send_block(device, false)
			await physics_frames(1)
			timeline.append([player.is_blocking, player.is_parry_window(), snappedf(player.parry_window_length(), 0.001)])
		_send_block(device, false)
		InputBindings.clear_held_inputs()
		results[device] = timeline
		await end_level(level)
	var mouse: Array = results["mouse"]
	var raised := mouse.filter(func(row: Array) -> bool: return row[0]).size()
	var short_window := false
	for row: Array in mouse:
		short_window = short_window or (row[0] and float(row[2]) < float(mouse[5][2]) - 0.001)
	check(mouse == results["pad"] and raised > 50 and short_window,
			"right mouse button and the pad's left trigger raise, time the perfect window and shorten it on a quick re-raise identically (raised %d frames)" % raised)


func _send_block(device: String, pressed: bool) -> void:
	if device == "mouse":
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_RIGHT
		mouse.pressed = pressed
		Input.parse_input_event(mouse)
	else:
		var axis := InputEventJoypadMotion.new()
		axis.axis = JOY_AXIS_TRIGGER_LEFT
		axis.axis_value = 1.0 if pressed else 0.0
		Input.parse_input_event(axis)
	# 立刻送進遊戲：不然事件要等到下一個畫面才處理，機器忙時落在哪一個物理步不固定。
	Input.flush_buffered_events()




# ---------------------------------------------------------------------------
# 臂盾零件（NE-269）
# ---------------------------------------------------------------------------

## 零件是資料：至少四個、各改一種效果、一句話說明；沒有零件時有效數值等於原本的 tuning；每個零件只改自己那一項。
func _test_arm_shield_catalog() -> void:
	var catalog := Progression.arm_shield_catalog()
	var effects := {}
	for part in catalog:
		effects[part.effect] = true
		check(part.validate().is_empty(), "%s data is valid" % part.id)
		check(part.description.length() <= 40 and not part.description.contains("\n"), "%s explains itself in one short sentence (%d chars)" % [part.id, part.description.length()])
	check(catalog.size() >= 4 and effects.size() == catalog.size(), "at least four arm shield parts, each with its own effect (%d parts, %d effects)" % [catalog.size(), effects.size()])
	var tuning := load("res://data/player/player_tuning.tres") as PlayerTuning
	var bare := GuardStats.build(tuning, [])
	check(is_equal_approx(bare.parry_window(), clampf(tuning.parry_window, GuardStats.PARRY_WINDOW_MIN, GuardStats.PARRY_WINDOW_MAX)) and is_equal_approx(bare.block_arc_degrees(), tuning.block_arc_degrees)
			and is_equal_approx(bare.guard_max(), tuning.guard_max) and is_equal_approx(bare.guard_break_stun(), tuning.guard_break_stun)
			and is_equal_approx(bare.guard_regen_delay(), tuning.guard_regen_delay) and is_equal_approx(bare.guard_regen_per_second(), tuning.guard_regen_per_second)
			and is_equal_approx(bare.block_speed_multiplier(), tuning.block_speed_multiplier) and not bare.deflect_on_block, "with no parts every guard number equals the original tuning")
	var readings := func(stats: GuardStats) -> Array:
		return [stats.parry_window(), stats.block_arc_degrees(), stats.guard_max(), stats.guard_break_stun(), stats.guard_regen_delay(), stats.guard_regen_per_second(), stats.block_speed_multiplier(), float(stats.deflect_on_block)]
	var base: Array = readings.call(bare)
	var axes := {ArmShieldPartData.Effect.PARRY_WINDOW: [0], ArmShieldPartData.Effect.BLOCK_ARC: [1], ArmShieldPartData.Effect.CUSHION: [2, 3],
		ArmShieldPartData.Effect.HEAT_SINK: [4, 5], ArmShieldPartData.Effect.LIGHT_FRAME: [6], ArmShieldPartData.Effect.DEFLECT: [7]}
	for part in catalog:
		var now: Array = readings.call(GuardStats.build(tuning, [part]))
		var changed: Array = []
		for i in now.size():
			if not is_equal_approx(float(now[i]), float(base[i])):
				changed.append(i)
		check(changed == axes[part.effect], "%s changes only its own guard numbers %s (changed %s)" % [part.id, axes[part.effect], changed])
	var everything := GuardStats.build(tuning, catalog)
	check(everything.parry_window() <= GuardStats.PARRY_WINDOW_WITH_PARTS_MAX and everything.block_arc_degrees() <= GuardStats.BLOCK_ARC_MAX
			and everything.block_speed_multiplier() <= GuardStats.BLOCK_SPEED_MAX and everything.guard_break_stun() >= GuardStats.BREAK_STUN_MIN, "all parts together stay inside the bounded ranges")
	check(GuardStats.build(tuning, [catalog[0], catalog[0]]).parts.size() == 1, "the same part never stacks twice")
	var broken := ArmShieldPartData.new()
	broken.id = &"test_bad_arm_part"
	broken.display_name = "壞零件"
	broken.effect = ArmShieldPartData.Effect.BLOCK_ARC
	broken.amount = 500.0
	broken.description = "測試用"
	check(not broken.validate().is_empty() and broken.validate()[0].contains("amount"), "an out-of-range part names the amount field: %s" % [broken.validate()])
	broken.amount = 20.0
	broken.description = ""
	check(not broken.validate().is_empty(), "a part without its one-sentence explanation is rejected")


## 開始和結束格擋時，前臂支點應連續移動。
func _test_guard_arm_transition() -> void:
	await open_level(20.0)
	var player := level.player
	var support_hand: Dictionary = {}
	for entry: Dictionary in player._visual.rig._hand_grips:
		if entry["bone"] == &"hand_back":
			support_hand = entry
			break
	check(not support_hand.is_empty(), "Rin has an authored clenched support-hand sprite")
	AimInput.set_virtual_gamepad(player, true)
	for weapon_id: String in ["pistol", "rifle"]:
		var weapon := load("res://data/weapons/%s.tres" % weapon_id) as WeaponData
		player.loadout.reset(weapon)
		for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT]:
			_press_stick(direction)
			await physics_frames(12)
			var previous := player._visual.shield_wrist_local()
			var worst := 0.0
			for held: bool in [true, false]:
				if held:
					PadInput.press(&"block")
				else:
					PadInput.release(&"block")
				for frame in 12:
					await physics_frames(1)
					var wrist := player._visual.shield_wrist_local()
					worst = maxf(worst, wrist.distance_to(previous))
					previous = wrist
				check(player.is_blocking == held, "%s guard input still reaches its intended state" % weapon_id)
				if not support_hand.is_empty():
					var hand: Sprite2D = support_hand["sprite"]
					check(hand.visible and hand.texture == support_hand["grip_texture"],
							"%s %s selects the support-hand sprite for guard=%s" % [weapon_id, direction, held])
			check(worst < 6.0, "%s %s guard raises and lowers without a snapping wrist (%.2f px)" % [weapon_id, direction, worst])
			var ammo := player.loadout.mag_in(player.loadout.active_slot)
			PadInput.press(&"block")
			await physics_frames(10)
			PadInput.press(&"shoot")
			await physics_frames(2)
			check(player.is_blocking and player.loadout.mag_in(player.loadout.active_slot) == ammo,
					"%s still keeps the trigger locked while guarding" % weapon_id)
			PadInput.release(&"block")
			var bullet: Projectile = ProjectilePool._free.back() if not ProjectilePool._free.is_empty() else null
			await physics_frames(1)
			await physics_frames(1)
			PadInput.release(&"shoot")
			var visual: PlayerVisual = player._visual
			check(player.loadout.mag_in(player.loadout.active_slot) == ammo - 1 and visual._input.guard_firearm_weight == 0.0
					and bullet != null and bullet.active and bullet.velocity.normalized().dot(direction) > 0.99,
					"%s %s fires one aimed round as soon as guard is released" % [weapon_id, direction])
			await physics_frames(14)
	player.loadout.reset(null)
	if not support_hand.is_empty():
		var hand: Sprite2D = support_hand["sprite"]
		await physics_frames(12)
		check(hand.texture == support_hand["open_texture"], "the unarmed support hand rests open")
		PadInput.press(&"block")
		await physics_frames(12)
		check(hand.visible and hand.texture == support_hand["grip_texture"], "the unarmed guard keeps its clenched support hand visible")
		PadInput.release(&"block")
		await physics_frames(12)
		check(hand.texture == support_hand["open_texture"], "the unarmed support hand opens after release")
	_press_stick(Vector2.ZERO)
	AimInput.set_virtual_gamepad(player, false)
	await end_level(level)


## 舉盾、放盾時手腕一格最多移動多少（像素）；轉身途中舉盾另計。
const GUARD_STEP := 6.0
const GUARD_TURN_STEP := 10.0


## 格擋時拿著長柄、短刃或軟鞭，板身與武器不能交叉。
func _test_melee_guard_clearance() -> void:
	await open_level(20.0)
	var player := level.player
	var visual: PlayerVisual = player._visual
	AimInput.set_virtual_gamepad(player, true)
	var weapons: Array[WeaponData] = [null]
	for file: String in DirAccess.get_files_at("res://data/weapons/melee"):
		if file.ends_with(".tres"):
			var weapon := load("res://data/weapons/melee/" + file) as WeaponData
			if weapon != null and weapon.is_melee() and MeleeData.set_of(weapon).guard().is_empty():  # 用武器擋的不出臂盾（MeleeWeaponsSuite）
				weapons.append(weapon)
	check(weapons.size() == 1, "every melee weapon guards with itself, only empty hands raise the shield (%d)" % weapons.size())
	var failures: Array[String] = []
	for weapon in weapons:
		player.loadout.reset(weapon)
		for facing: int in [1, -1]:
			for pitch: float in [-0.98, 0.0, 0.78]:
				_press_stick(Vector2(facing * cos(pitch), sin(pitch)))
				await physics_frames(3)
				var previous := visual.shield_wrist_local()
				var largest_step := 0.0
				# 剛換邊就舉盾：手正跟著轉身繞過身前（NE-590），走得比平常舉盾快。
				var step_limit := GUARD_TURN_STEP if visual.rig.turn.is_active() else GUARD_STEP
				PadInput.press(&"block")
				for frame in 12:
					await physics_frames(1)
					var wrist_at := visual.shield_wrist_local()
					largest_step = maxf(largest_step, previous.distance_to(wrist_at))
					previous = wrist_at
				await frames(2)
				var has_weapon := visual.shows_melee_weapon()
				var mount := visual.shield_wrist_local()
				var axis := visual._guard_forearm(mount)
				var tail := mount - axis * 5.6
				var end := mount
				var held := visual.melee_held()
				var grip := visual.to_local(visual.melee_hold().origin)
				var tip := visual.to_local(held.tip_point())
				var crossing: Variant = Geometry2D.segment_intersects_segment(grip, tip, tail, end) if has_weapon else null
				var palm := visual.rig.bone(&"hand_front").to_global(visual.rig.hand_grip_offset(&"hand_front"))
				if not player.is_blocking or has_weapon != (weapon != null) or (has_weapon and palm.distance_to(visual.melee_hold().origin) > 0.05) or crossing != null:
					failures.append("%s facing %d pitch %.2f: guard=%s held=%s cross=%s" % [weapon.id if weapon != null else "unarmed", facing, pitch, player.is_blocking, has_weapon, crossing])
				previous = visual.shield_wrist_local()
				PadInput.release(&"block")
				for frame in 9:
					await physics_frames(1)
					var wrist_at := visual.shield_wrist_local()
					largest_step = maxf(largest_step, previous.distance_to(wrist_at))
					previous = wrist_at
				if largest_step > step_limit or visual._input.shield_forward:
					failures.append("%s facing %d pitch %.2f: wrist step %.2f" % [weapon.id if weapon != null else "unarmed", facing, pitch, largest_step])
	check(failures.is_empty(), "the reinforced forearm clears held melee gear in all checked poses: %s" % [failures.slice(0, 8)])
	_press_stick(Vector2.ZERO)
	AimInput.set_virtual_gamepad(player, false)
	await end_level(level)


## The regular block, parry and break each drive a distinct rig response.
func _test_guard_contact_reactions() -> void:
	for facing: int in [1, -1]:
		await open_level(20.0)
		var player := level.player
		var visual := player._visual
		AimInput.set_virtual_gamepad(player, true)
		var direction := Vector2(facing, 0.0)
		_press_stick(direction)
		await physics_frames(3)
		PadInput.press(&"block")
		await physics_frames(3)
		var hit := DamageInfo.create(1, Combat.Team.ENEMY, &"guard_contact_pose", -direction * 100.0)
		hit.origin = player.aim_origin() + direction * 100.0
		hit.is_projectile = true
		check(player._guard(hit) == Hurtbox.Guard.REFLECT, "a parry still reflects")
		# A long visual update can finish the flash before physics advances the rig.
		visual._process(visual.PARRY_FLASH_TIME)
		var forward := 0.0
		for frame in 25:
			await physics_frames(1)
			forward = maxf(forward, visual._input.shield_reaction)
		check(forward > 0.75 and player.is_blocking, "the parry presents a short forward reaction while holding guard")
		await physics_frames(18)
		var shoulder := visual.rig.bone(&"arm_back_upper")
		var wrist := visual.rig.bone(&"hand_back")
		var brace_reach := (wrist.global_position - shoulder.global_position).dot(direction)
		var before_block := player.guard
		check(player._guard(hit) == Hurtbox.Guard.BLOCK and player.guard < before_block and player.is_blocking,
				"ordinary contact spends guard while leaving the brace raised")
		visual._process(visual.BLOCK_FLASH_TIME)
		var absorption := 0.0
		var compressed_reach := brace_reach
		for frame in 28:
			await physics_frames(1)
			if visual._input.shield_absorption > absorption:
				absorption = visual._input.shield_absorption
				compressed_reach = (wrist.global_position - shoulder.global_position).dot(direction)
		check(absorption > 0.8 and compressed_reach < brace_reach - 1.0 and player.is_blocking,
				"the supporting elbow visibly compresses towards the body on a regular block")
		check(is_zero_approx(visual._input.shield_absorption), "ordinary absorption settles back to the held guard")
		player.guard = 1.0
		check(player._guard(hit) == Hurtbox.Guard.BLOCK and player.is_guard_broken(), "depleted guard still breaks and locks out immediately")
		var back := 0.0
		for frame in 26:
			await physics_frames(1)
			back = minf(back, visual._input.shield_reaction)
		check(back < -0.75 and not player.is_blocking, "broken guard presents an inward recovery without reviving the guard")
		PadInput.release(&"block")
		await physics_frames(15)
		check(is_zero_approx(visual._input.shield_reaction) and not visual._input.shield_forward,
				"recovery ends at the regular weapon pose")
		_press_stick(Vector2.ZERO)
		AimInput.set_virtual_gamepad(player, false)
		await end_level(level)


## 用真的子彈核對每級的防禦角度、消耗、反彈與移動。
func _test_arm_shield_rules() -> void:
	var spec := load("res://data/projectiles/grunt_shot.tres") as ProjectileSpec
	var outcomes := {}
	for tier in 3:
		await open_level(20.0)
		var player := level.player
		var visual: PlayerVisual = player._visual
		Progression.add_credits(5000)
		for part in Progression.arm_shield_catalog():
			if tier == 2 or (tier == 1 and part.id == &"extension_plate"):
				check(Progression.buy_arm_shield_part(part), "buying %s succeeds" % part.id)
		var window := player.parry_window_length()
		AimInput.set_virtual_gamepad(player, true)
		_press_stick(Vector2.RIGHT)
		await physics_frames(6)
		PadInput.press(&"block")
		await physics_frames(int(ceil(window * 60.0)) + 4)
		# 斜角 68°：120° 扇形的半角是 60°（擋不到），150° 的半角是 75°（擋得到）。
		var guard_before := player.guard
		var health_before := player.health.current
		var chest := player.global_position + Vector2(0, -Player.BODY_SIZE.y * 0.5)
		var incoming := Vector2.LEFT.rotated(deg_to_rad(-68.0))  # 從前上方往下射向胸口
		var shot := ProjectilePool.spawn(spec, chest - incoming * 36.0, incoming, Combat.Team.ENEMY)
		await physics_frames(30)
		var blocked := player.guard < guard_before - 0.5
		var hurt := player.health.current < health_before
		# 正面一發：一般格擋（窗口已過）。有偏折塗層時子彈要被彈回去（換成玩家陣營）。
		guard_before = player.guard
		var front := ProjectilePool.spawn(spec, chest + Vector2(30, 0), Vector2.LEFT, Combat.Team.ENEMY)
		var reflected := false
		for i in 20:
			await physics_frames(1)
			if is_instance_valid(front) and front.visible and front.team == Combat.Team.PLAYER:
				reflected = true
		var edge := Vector2.RIGHT.rotated(deg_to_rad(-78.0))
		chest = player.global_position + Vector2(0, -Player.BODY_SIZE.y * 0.5)
		guard_before = player.guard
		ProjectilePool.spawn(spec, chest + edge * 36.0, -edge, Combat.Team.ENEMY)
		await physics_frames(20)
		var blocked_78 := player.guard < guard_before - 0.5
		var beyond := DamageInfo.create(1, Combat.Team.ENEMY, &"wide_deflector_boundary",
				-Vector2.RIGHT.rotated(deg_to_rad(83.0)) * 100.0)
		beyond.is_projectile = true
		check(player._guard(beyond) == Hurtbox.Guard.NONE, "83 degrees is outside tier %d's guard" % tier)
		player.velocity = Vector2.ZERO
		_press_stick(Vector2(1.0, 0.0))
		PadInput.press(&"move_right")
		await physics_frames(30)
		var block_speed := absf(player.velocity.x)
		PadInput.release(&"move_right")
		outcomes[tier] = {"window": window, "blocked_68": blocked, "hurt_68": hurt, "reflected": reflected, "speed": block_speed,
			"guard_max": player.guard_max(), "arc_drawn": visual._shield.arc_degrees, "parts": visual._shield.parts.size(),
			"blocked_78": blocked_78, "emitter_span": visual._shield.emitter_span()}
		PadInput.release(&"block")
		_press_stick(Vector2.ZERO)
		AimInput.set_virtual_gamepad(player, false)
		await physics_frames(2)
		await end_level(level)
	var bare: Dictionary = outcomes[0]
	var extended: Dictionary = outcomes[1]
	var full: Dictionary = outcomes[2]
	print("NE269_RULES ", JSON.stringify(outcomes))
	check(not bare["blocked_68"] and bare["hurt_68"], "without parts a shot 68° off the aim gets past the 120° shield")
	check(extended["blocked_68"] and not extended["hurt_68"] and full["blocked_68"], "both extended plates block the same shot")
	check(not bare["blocked_78"] and not extended["blocked_78"] and full["blocked_78"], "only the coated extension blocks a shot at 78 degrees")
	check([bare["arc_drawn"], extended["arc_drawn"], full["arc_drawn"]] == [120.0, 150.0, 165.0], "the edge cues show the same angle as each fitted assembly")
	check([bare["emitter_span"], extended["emitter_span"], full["emitter_span"]] == [5.6, 7.0, 7.0],
			"the range upgrade lengthens the forearm emitter and coated gear keeps that extension")
	check(not bare["reflected"] and not extended["reflected"] and full["reflected"], "only the deflect coat sends a normally blocked shot back")
	check(float(full["window"]) > float(bare["window"]) + 0.04, "the reaction chip lengthens the perfect window (%.3f → %.3f s)" % [bare["window"], full["window"]])
	check(float(full["speed"]) > float(bare["speed"]) * 1.4, "the light frame lets her move faster behind the shield (%.0f → %.0f px/s)" % [bare["speed"], full["speed"]])
	check(float(full["guard_max"]) > float(bare["guard_max"]) * 1.25, "the cushion pad raises the guard ceiling (%.0f → %.0f)" % [bare["guard_max"], full["guard_max"]])
	check(int(bare["parts"]) == 0 and int(full["parts"]) == Progression.arm_shield_catalog().size(), "the presentation knows which parts are fitted")


## 購買、改裝頁、存檔與還原：錢不夠不扣款；買了寫進存檔、還原後還在；沒買過時存檔沒有新欄位；不存在的零件被拒絕。
func _test_arm_shield_purchase_and_save() -> void:
	await open_level(20.0)
	var player := level.player
	var part := Progression.find_arm_shield_part(&"extension_plate")
	check(part != null, "the extension plate exists")
	check(not Progression.snapshot().has("arm_shield"), "a save without parts has no arm_shield field (same as before)")
	check(not Progression.arm_shield_block_reason(part).is_empty() and not Progression.buy_arm_shield_part(part) and Progression.credits == 0, "insufficient credits do not buy or spend")
	var context := InventoryContext.new(player)
	var page := UpgradesPage.new()
	page.bind(context)
	var entries := page._build_entries()
	var at := page._targets.size() + Progression.arm_shield_catalog().find(part)
	check(at < entries.size() and entries[at].title.contains(part.display_name) and not entries[at].detail_stats.is_empty() and entries[at].detail_stats[0].contains("→"),
			"the workbench lists the part after the weapon upgrades with a before → after preview")
	check(not entries[at].action_enabled and entries[at].hint == entries[at].detail_stats[0]
		and entries[at].detail_body == part.description, "the part previews its main effect and retains the full description")
	check(entries[at].title == part.display_name and not entries[at].detail_tag.is_empty(),
		"the part name has its own line and the shield category is in the detail tag")
	Progression.add_credits(part.cost)
	entries = page._build_entries()
	check(page._activate_entry(at) and Progression.credits == 0 and Progression.has_arm_shield_part(part.id), "buying from the workbench charges the exact price")
	check(is_equal_approx(player.guard_stats.block_arc_degrees(), player.tuning.block_arc_degrees + part.amount), "the fitted part takes effect immediately")
	entries = page._build_entries()
	check(entries[at].subtitle == "已裝上" and not entries[at].action_enabled, "a fitted part is marked and cannot be bought twice")
	var coat := Progression.find_arm_shield_part(&"deflect_coat")
	var coating_entry := entries[page._targets.size() + Progression.arm_shield_catalog().find(coat)]
	check(coating_entry.hint.contains("150°") and coating_entry.hint.contains("165°"), "the upgrade hover previews the extra coverage with an installed extension")
	page.free()
	var saved := Progression.snapshot()
	check(saved.get("arm_shield", []) == ["extension_plate"], "the save lists the fitted part")
	check(not Progression.prepare_install(saved).has("error") or not str(Progression.prepare_install(saved)["error"]).contains("arm_shield"), "the strict install accepts the arm shield list")
	var foreign := saved.duplicate(true)
	foreign["arm_shield"] = ["no_such_arm_part"]
	check(str(Progression.prepare_install(foreign).get("error", "")).contains("arm_shield"), "the strict install rejects an unknown part")
	Progression.reset_run()
	check(not Progression.has_arm_shield_part(part.id) and is_equal_approx(player.guard_stats.block_arc_degrees(), player.tuning.block_arc_degrees), "a new run removes the parts")
	Progression.restore(saved)
	check(Progression.has_arm_shield_part(part.id) and is_equal_approx(player.guard_stats.block_arc_degrees(), player.tuning.block_arc_degrees + part.amount), "restoring the save brings the part back")
	var damaged := saved.duplicate(true)
	damaged["arm_shield"] = "extension_plate"
	Progression.restore(damaged)
	check(not Progression.has_arm_shield_part(part.id), "a damaged arm_shield field falls back to no parts")
	var inventory := level._inventory
	inventory.open()
	var index := inventory.page_index(StatusPage)
	inventory.select_tab(index)
	var status := inventory._pages[index] as StatusPage
	player.guard = player.guard_max()
	status.refresh()
	check(status._values[&"guard"].text == "100%", "the base guard reads as full before installing a part")
	var cushion := Progression.find_arm_shield_part(&"cushion_pad")
	Progression.add_credits(cushion.cost)
	var before := player.guard
	check(Progression.buy_arm_shield_part(cushion) and player.guard == before, "installing the part increases capacity without filling free guard")
	status.refresh()
	check(status._values[&"guard"].text == "77%",
		"the status number reflects the increased guard capacity")
	player.guard = player.guard_max() * 0.5
	status.refresh()
	check(status._values[&"guard"].text == "50%",
		"half of the upgraded guard shows half a meter")
	inventory.close()
	await end_level(level)

