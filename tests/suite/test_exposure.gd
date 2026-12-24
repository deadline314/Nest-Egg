class_name ExposureSuite
extends TestSuite
## 主角曝光（NE-213）：每一份光影設定下，白色零件的曝光估計峰值不超過預算（亮場景玩家自己的光自動調暗、
## 單盞光對角色有亮度上限）、泛光有亮度上限、貼近玩家的閃光有能量上限、玩家的光在關卡裡確實跟著調整、
## 角色的零件與武器都用「每盞光有上限、不被補光放大」的受光材質（Forward+ 實測：頭在燈下全白的像素從約 13% 降到 0.8%）。
## 注意：真正的泛光只在 Forward+ 的 HDR 2D 下出現，無頭與 Compatibility 渲染器量不到，所以這裡檢查的是決定曝光的數字。

const LIGHTING_DIR := "res://data/lighting"
## 估計峰值允許超出預算多少（附近燈光的預留本身是估計值）。
## 本來就很亮的設定（環境光已接近全亮，例如 neutral、白色診所）也要在這個範圍內。
const TOLERANCE := 0.4
const MAX_FILL := 4.0


func run() -> void:
	_test_capture_precision()
	_test_contrast_geometry()
	_test_budget_model()
	_test_every_profile_stays_in_budget()
	_test_glow_cap()
	_test_flash_cap()
	_test_character_light_cap()
	await _test_lights_on_a_character_add_up_to_a_limit()
	await _test_rig_uses_the_light_material()
	await _test_player_light_follows_the_scene()
	await _test_enemy_fill_is_separate()
	await _test_weapon_light()
	await _test_weapon_light_presentations()
	await preload("res://tests/helpers/weapon_light_occlusion_checks.gd").run(self)
	_test_brightness_tiers()


## PNG transfer must precede 8-bit quantization; otherwise correct dark renders look damaged.
func _test_capture_precision() -> void:
	for format in [Image.FORMAT_RGBAH, Image.FORMAT_RGBAF]:
		var raw := Image.create(256, 1, false, format)
		for x in 256:
			var value := x / 255.0 * 0.03
			raw.set_pixel(x, 0, Color(value, value * 0.75, value * 0.5, 0.37))
		var bytes := raw.get_data()
		var encoded := preload("res://tools/viewport_capture.gd").encode(raw, true)
		var levels := {}
		var error := 0.0
		for x in 256:
			var linear := raw.get_pixel(x, 0)
			var actual := encoded.get_pixel(x, 0)
			for pair in [[linear.r, actual.r], [linear.g, actual.g], [linear.b, actual.b]]:
				var expected: float = pair[0] * 12.92 if pair[0] <= 0.0031308 else 1.055 * pow(pair[0], 1.0 / 2.4) - 0.055
				error = maxf(error, absf(pair[1] - expected))
			levels[roundi(actual.r * 255)] = true
		check(error <= 1.0 / 255.0 + 0.00001 and levels.size() >= 48, "HDR format %d preserves dark sRGB precision (%.6f, %d levels)" % [format, error, levels.size()])
		check(encoded.get_size() == raw.get_size() and absf(encoded.get_pixel(0, 0).a - 0.37) < 0.004, "HDR format %d preserves PNG dimensions and alpha" % format)
		check(raw.get_data() == bytes, "HDR format %d preserves original float readback bytes" % format)
	var ldr := Image.create(3, 2, false, Image.FORMAT_RGBA8)
	ldr.fill(Color(0.12, 0.34, 0.56, 0.37))
	check(preload("res://tools/viewport_capture.gd").encode(ldr, false).get_data() == ldr.get_data(), "LDR capture preserves every original byte")


## Known float pixels make scale/area errors observable without rendering or changing thresholds.
func _test_contrast_geometry() -> void:
	var probe := ContrastProbe.new()
	probe._image = Image.create(64, 64, false, Image.FORMAT_RGBAF)
	probe._image.fill(Color(0.25, 0.25, 0.25))
	probe._scale = 2.0
	probe._to_screen = Transform2D.IDENTITY.scaled(Vector2(2, 2))
	var box := Rect2(4, 4, 10, 10)
	check(absf(probe.mean_luma(box) - 0.25) < 0.000001, "scaled constant float image retains its known mean luminance")
	check(absf(probe.contrast(box, 2)) < 0.000001, "scaled uniform gray has zero contrast")
	probe._image.fill(Color(0.1, 0.1, 0.1))
	probe._image.fill_rect(Rect2i(16, 16, 40, 40), Color(0.4, 0.4, 0.4))
	var parts := probe.contrast_parts(box, 2)
	check(absf(parts["bright"] - 2.5) < 0.00001, "known 0.4 body and 0.1 ring retain physical contrast 2.5 after both scales")
	var outside := Rect2(100, 100, 10, 10)
	check(probe.mean_luma(outside) == 0.0 and probe.contrast(outside, 2) == 0.0, "fully off-screen samples cannot report contrast")
	check(probe.contrast(box, 0) == 0.0, "a body with no surrounding ring cannot report contrast")


	probe._scale = 1.0
	probe._to_screen = Transform2D.IDENTITY
	probe._image.fill(Color(0.1, 0.1, 0.1))
	probe._image.fill_rect(Rect2i(8, 20, 48, 3), Color(0.4, 0.4, 0.4))
	check(absf(probe.edge_contrast(Vector2(32, 20)) - 2.5) < 0.00001, "visible edge and below samples retain physical contrast 2.5")
	check(probe.edge_contrast(Vector2(32, 60)) == 0.0, "an off-screen below sample cannot make a visible floor appear readable")
	check(probe.edge_contrast(Vector2(32, -8)) == 0.0, "an off-screen edge cannot report contrast from its visible below sample")


func _test_budget_model() -> void:
	check(is_equal_approx(LightKit.player_light_for(0.05, 1.0), LightKit.PLAYER_LIGHT_BASE_ENERGY), "a dark scene keeps the full player light")
	check(LightKit.player_light_for(0.9, 1.0) == LightKit.PLAYER_LIGHT_MIN_ENERGY, "a bright scene dims the player light to its minimum")
	var previous := 10.0
	for ambient in [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.8, 1.0]:
		var energy := LightKit.player_light_for(ambient, 1.0)
		check(energy <= previous + 0.0001, "the player light never grows as the scene gets brighter (%.1f: %.2f)" % [ambient, energy])
		previous = energy
	check(LightKit.player_light_for(0.3, 3.0) <= LightKit.player_light_for(0.3, 1.0), "a stronger character fill also dims the player light")
	check(LightKit.capped_flash_energy(3.0, true) == LightKit.NEAR_CHARACTER_FLASH_CAP, "a flash on top of the player is capped")
	var player := Node2D.new()
	player.add_to_group(&"player")
	runner.add_child(player)
	Fx.flash_light(player.global_position, Color.RED, 70.0, 3.0, 0.5)
	Fx.flash_light(player.global_position, Color.ORANGE, 80.0, 3.0, 0.5)
	check(Fx._lit_around(player.global_position, 80.0, -1) <= LightKit.NEAR_CHARACTER_FLASH_CAP + 0.21, "flashes that overlap on the player share one cap (%.2f)" % Fx._lit_around(player.global_position, 80.0, -1))
	player.free()
	check(LightKit.capped_flash_energy(3.0, false) == 3.0 and LightKit.capped_flash_energy(0.8, true) == 0.8, "far flashes and gentle flashes are untouched")


func _test_character_light_cap() -> void:
	check(LightKit.character_light_cap_for(0.05, 1.0) == LightKit.CHARACTER_LIGHT_CAP_MAX, "a dark scene allows the largest per-light cap")
	check(LightKit.character_light_cap_for(1.0, 1.0) == LightKit.CHARACTER_LIGHT_CAP_MIN, "a fully lit scene allows only the smallest per-light cap")
	var previous := 10.0
	for ambient in [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]:
		var cap := LightKit.character_light_cap_for(ambient, 1.0)
		check(cap <= previous + 0.0001 and cap >= LightKit.CHARACTER_LIGHT_CAP_MIN and cap <= LightKit.CHARACTER_LIGHT_CAP_MAX, "the cap never grows as the scene gets brighter (%.1f: %.2f)" % [ambient, cap])
		previous = cap
	check(LightKit.character_light_cap_for(0.3, 3.0) <= LightKit.character_light_cap_for(0.3, 1.0), "a stronger fill also lowers the cap")


## 再多的燈、槍口光與命中閃光疊在角色身上，加起來也不超過 CHARACTER_LIGHT_SUM；只有一盞弱燈時不受影響（NE-595）。
func _test_lights_on_a_character_add_up_to_a_limit() -> void:
	var holder := Node2D.new()
	runner.add_child(holder)
	var body := Vector2(-9000.0, -9000.0)
	check(is_equal_approx(LightKit.shared_light_cap(runner.get_tree(), body, 0.5, 0.2), 0.5), "with no lamp nearby each lamp keeps its own limit")
	for setup: Array in [[1, 0.2], [1, 3.0], [4, 1.2], [12, 0.15], [30, 0.6]]:
		for child in holder.get_children():
			child.free()
		var powers := PackedFloat32Array()
		for i in int(setup[0]):
			var light := LightKit.create_point_light(Color.WHITE, 100.0, setup[1], false, false)
			light.position = body
			holder.add_child(light)
			powers.append(setup[1])
		for ambient_fill: float in [0.1, 0.4, 1.0]:
			LightKit._lit_frame = -1
			var cap := LightKit.shared_light_cap(runner.get_tree(), body, 0.8, ambient_fill)
			var room := maxf(LightKit.CHARACTER_LIGHT_ROOM_MIN, LightKit.CHARACTER_LIGHT_SUM - ambient_fill)
			check(LightKit.capped_sum(powers, cap) <= room * 1.03, "%d lamps of %.2f stay inside what the ambient light leaves (%.2f of %.2f)" % [setup[0], setup[1], LightKit.capped_sum(powers, cap), room])
			check(cap >= minf(0.8, room / int(setup[0])) * 0.97, "%d lamps of %.2f are not dimmed more than needed (%.3f)" % [setup[0], setup[1], cap])
	holder.free()
	LightKit._lit_frame = -1
	await frames(1)


## 角色的每個零件與武器都掛著共用的受光材質；補光倍率與亮度上限會寫進材質。
func _test_rig_uses_the_light_material() -> void:
	var holder := Node2D.new()
	runner.add_child(holder)
	var rig := CharacterRig.new()
	holder.add_child(rig)
	check(rig.setup("rin"), "rin builds for the light material check")
	var ambient := LightKit.ambient_luma
	var material := rig._light_material
	check(material != null and material.shader != null, "the rig has a light material")
	var parts := 0
	for part in rig.find_children("*", "CanvasItem", true, false):
		var item := part as CanvasItem
		if item.name == &"Glow" or item.material is CanvasItemMaterial:
			continue  # 發光層用加法混合，不受光
		if item is Sprite2D or item is Polygon2D:
			parts += 1
			check(item.material == material, "%s uses the capped light material" % item.name)
	check(parts >= 10, "the rig's lit parts were checked (%d)" % parts)
	LightKit.character_fill = 3.0
	LightKit.character_light_cap = 0.3
	LightKit.ambient_luma = 0.1
	rig.animate(0.016, RigInput.new())
	check(is_equal_approx(float(material.get_shader_parameter("fill")), 3.0) and is_equal_approx(float(material.get_shader_parameter("light_cap")), 0.3), "fill and cap are written into the material")
	LightKit.character_fill = 1.0
	LightKit.character_light_cap = LightKit.CHARACTER_LIGHT_CAP_MAX
	LightKit.ambient_luma = ambient
	holder.queue_free()
	await frames(1)


func _test_every_profile_stays_in_budget() -> void:
	var checked := 0
	for file in DirAccess.get_files_at(LIGHTING_DIR):
		if not file.ends_with(".tres"):
			continue
		var profile := load("%s/%s" % [LIGHTING_DIR, file]) as LightingProfile
		if profile == null:
			continue
		checked += 1
		var ambient := maxf(0.01, LightKit.luminance(profile.ambient_color))
		var fill := clampf(profile.character_floor / ambient, 1.0, MAX_FILL)
		var exposure := LightKit.character_exposure(ambient, fill)
		check(exposure <= LightKit.CHARACTER_EXPOSURE_BUDGET + TOLERANCE, "%s: white parts peak at about %.2f (budget %.2f)" % [profile.id, exposure, LightKit.CHARACTER_EXPOSURE_BUDGET + TOLERANCE])
		check(profile.glow_intensity <= 1.2, "%s: glow intensity stays modest (%.2f)" % [profile.id, profile.glow_intensity])
		# 閃電把環境光拉到全亮時也一樣：玩家的光降到最低。
		var flashed := LightKit.character_exposure(1.0, 1.0)
		check(flashed <= LightKit.CHARACTER_EXPOSURE_BUDGET + 0.4, "a full-bright lightning flash keeps the character readable (%.2f)" % flashed)
	check(checked >= 20, "all the lighting profiles were checked (%d)" % checked)


func _test_glow_cap() -> void:
	var world_env := LightKit.create_environment()
	check(world_env.environment.glow_hdr_luminance_cap == LightKit.GLOW_LUMINANCE_CAP and LightKit.GLOW_LUMINANCE_CAP <= 3.0, "bloom has a luminance cap (%.1f)" % world_env.environment.glow_hdr_luminance_cap)
	check(LightKit.glow(Color.WHITE, 99.0).r <= LightKit.HDR_PEAK_MAX, "emissive colors are clamped as before")
	world_env.free()


func _test_flash_cap() -> void:
	# Fx 的閃光：玩家身上的被夾住，遠處的維持原樣。
	var level := await start_level(NewEnemiesSuite.arena_data())
	level.player.global_position = Vector2(200, 320)
	await frames(3)
	var before_near := _lit_flash_energy()
	Fx.flash_light(level.player.global_position + Vector2(0, -24), Palette.CYAN, 160.0, 3.0, 5.0)
	var near := _lit_flash_energy()
	Fx.flash_light(level.player.global_position + Vector2(400, 0), Palette.CYAN, 60.0, 3.0, 5.0)
	var far := _lit_flash_energy()
	check(near <= LightKit.NEAR_CHARACTER_FLASH_CAP + 0.001 and near > before_near, "a flash on the player is capped at %.1f (%.2f)" % [LightKit.NEAR_CHARACTER_FLASH_CAP, near])
	check(far >= 2.9, "a flash far from the player keeps its energy (%.2f)" % far)
	await end_level(level)


## 目前最新被點亮的閃光能量（Fx 的燈池輪流使用，取能量最大的那盞也行：這裡取最近設定的）。
func _lit_flash_energy() -> float:
	var latest := 0.0
	for light: PointLight2D in Fx._lights:
		if is_instance_valid(light) and light.enabled:
			latest = maxf(latest, light.energy) if light.energy > 0.0 else latest
	return latest


func _test_player_light_follows_the_scene() -> void:
	var level := await start_level(NewEnemiesSuite.arena_data())
	var player := level.player
	await physics_frames(150)
	var target := LightKit.player_light_energy
	check(target >= LightKit.PLAYER_LIGHT_MIN_ENERGY and target <= LightKit.PLAYER_LIGHT_BASE_ENERGY, "the scene's target for the player light is in range (%.2f)" % target)
	check(absf(player._light.energy - target) < 0.02, "the player light follows the scene's target (%.2f vs %.2f)" % [player._light.energy, target])
	await end_level(level)
	check(is_equal_approx(LightKit.player_light_energy, LightKit.PLAYER_LIGHT_BASE_ENERGY), "leaving the level restores the default player light")


## 牆面是中間調的室內：敵人的補光可以比主角低（成為剪影），但不會比環境光更暗；離開關卡後還原。
func _test_enemy_fill_is_separate() -> void:
	var data := NewEnemiesSuite.arena_data()
	var zone := LightingZone.new()
	zone.start_tile = 0
	var source := load("res://data/lighting/warehouse_interior.tres") as LightingProfile
	# This assertion describes the unflashed interior. Random lightning can correctly
	# reduce both fills to 1 during the sample. Isolate only this fixture's weather;
	# exercise the transient and recovery explicitly below without changing the source.
	zone.profile = source.duplicate(true) as LightingProfile
	zone.profile.enemy_fill_scale = 0.6
	zone.profile.lightning_rate = 0.0
	data.lighting_zones = [zone]
	var level := await start_level(data)
	var enemy := level._create_enemy(load("res://data/enemies/grunt.tres") as EnemyData)
	enemy.position = level.player.global_position + Vector2(160, 0)
	level._entities.add_child(enemy)
	await physics_frames(150)
	var profile := zone.profile as LightingProfile
	check(profile.enemy_fill_scale < 1.0 and profile.validate().is_empty(), "the isolated dim-enemy fixture is valid lighting data")
	if not (LightKit.character_fill > 1.0 and LightKit.enemy_fill < LightKit.character_fill and LightKit.enemy_fill >= 1.0):
		print("EXPOSURE_SAMPLE %s" % JSON.stringify({"profile":profile.id, "ambient":LightKit.ambient_luma,
			"flash":level._lighting.flash_level(), "character_fill":LightKit.character_fill,
			"enemy_fill":LightKit.enemy_fill, "enemy_fill_scale":profile.enemy_fill_scale}))
	check(LightKit.character_fill > 1.0 and LightKit.enemy_fill < LightKit.character_fill and LightKit.enemy_fill >= 1.0,
			"enemies get less fill than the player but never less than the scene (%.2f vs %.2f)" % [LightKit.enemy_fill, LightKit.character_fill])
	check(enemy.rig != null and is_equal_approx(enemy.rig._fill, LightKit.enemy_fill), "an enemy's body uses the enemy fill")
	check(is_equal_approx(level.player._visual.rig._fill, LightKit.character_fill), "the player's body keeps the character fill")
	check(source.lightning_rate > 0.0 and source != profile, "the steady-light fixture keeps the authored storm profile unchanged")
	var baseline_fill := LightKit.character_fill
	level._lighting.flash(Color.WHITE, 1.0, 0.18)
	level._lighting.snap()
	var flashed_fill := clampf(profile.character_floor / LightKit.ambient_luma, 1.0, MAX_FILL)
	check(level._lighting.flash_level() > 0.0 and is_equal_approx(LightKit.character_fill, flashed_fill)
			and is_equal_approx(LightKit.enemy_fill, maxf(1.0, flashed_fill * profile.enemy_fill_scale))
			and LightKit.character_fill < baseline_fill,
			"a real flash reduces compensation while preserving the enemy fill floor")
	await physics_frames(20)
	check(is_zero_approx(level._lighting.flash_level()) and is_equal_approx(LightKit.character_fill, baseline_fill)
			and LightKit.enemy_fill < LightKit.character_fill and LightKit.enemy_fill >= 1.0,
			"after the flash the original dark-interior fill separation returns")
	var cap_before := LightKit.enemy_light_cap
	profile.enemy_fill_scale = LightingProfile.MAX_ENEMY_FILL_SCALE
	level._lighting.snap()
	await physics_frames(2)
	check(is_equal_approx(LightKit.character_fill, baseline_fill) and is_equal_approx(LightKit.enemy_fill, baseline_fill * LightingProfile.MAX_ENEMY_FILL_SCALE),
			"dark armor can get extra fill without changing the player's exposure")
	check(enemy.rig != null and is_equal_approx(enemy.rig._fill, LightKit.enemy_fill) and LightKit.enemy_light_cap < cap_before
			and LightKit.enemy_light_cap >= LightKit.CHARACTER_LIGHT_CAP_MIN * LightKit.ENEMY_LEVEL_LIGHT_SHARE * LightKit.ENEMY_LIGHT_GAIN - 0.001,
			"extra enemy fill reaches the real rig and leaves less room for the lamps, so a pale face or gun does not wash out (%.2f to %.2f)" % [cap_before, LightKit.enemy_light_cap])
	var plain := LightingProfile.new()
	plain.id = &"enemy_fill_boundary"
	plain.ambient_color = Color(0.1, 0.1, 0.1)
	plain.character_floor = 0.4
	check(is_equal_approx(plain.enemy_fill_scale, 1.0), "by default enemies are lit like the player")
	plain.enemy_fill_scale = 1.2
	check(plain.validate().is_empty(), "a bounded boost for dark armor is valid lighting data")
	plain.enemy_fill_scale = 1.5
	check(plain.validate().is_empty(), "the previous enemy fill limit remains valid")
	plain.enemy_fill_scale = 2.0
	check(plain.validate().is_empty(), "the bounded warehouse armor boost is valid")
	plain.enemy_fill_scale = 2.01
	check(not plain.validate().is_empty(), "enemy fill above the bounded maximum is rejected")
	plain.enemy_fill_scale = NAN
	check(not plain.validate().is_empty(), "nonfinite enemy fill is rejected")
	plain.enemy_fill_scale = 0.2
	check(not plain.validate().is_empty(), "an enemy fill scale below the allowed range is reported")
	await end_level(level)
	check(is_equal_approx(LightKit.enemy_fill, 1.0), "leaving the level restores the default enemy fill")


## 槍燈（NE-258）：每把槍有自己的光、跟著瞄準走、近戰與死亡時沒有、照得到的地方算進場景的光。
func _test_weapon_light() -> void:
	var guns := ["pistol", "rifle", "smg", "spread", "launcher", "laser", "railgun"]
	var seen := {}
	for id: String in guns:
		var weapon := load("res://data/weapons/%s.tres" % id) as WeaponData
		check(weapon != null and weapon.has_light() and weapon.light_range >= 120.0 and weapon.light_range <= 360.0
				and weapon.light_cone_degrees >= 6.0 and weapon.light_cone_degrees <= 90.0 and weapon.light_energy > 0.0,
				"%s has a gun light with sane reach and cone" % id)
		seen["%d/%d" % [int(weapon.light_range), int(weapon.light_cone_degrees)]] = true
	check(seen.size() == guns.size(), "every gun's light has its own reach and cone (%d distinct)" % seen.size())
	check(not (load("res://data/weapons/mech_cannon.tres") as WeaponData).has_light(), "the vehicle cannon has no gun light")
	var blade := load("res://data/weapons/melee/melee_blade.tres") as WeaponData
	check(not blade.has_light(), "melee weapons have no gun light")
	# 光錐貼圖：頂點是暗的、正前方亮、兩側與背後沒有光；同一個張角共用同一張。
	var cone := LightKit.cone_texture(40.0)
	var image := cone.get_image()
	var mid := LightKit.CONE_TEXTURE_SIZE / 2
	check(image.get_pixel(mid, mid).a < 0.05, "the cone is dark at its tip so the holder is not lit")
	check(image.get_pixel(mid + int(mid * 0.4), mid).a > 0.3, "the cone is bright straight ahead")
	check(is_zero_approx(image.get_pixel(mid, mid - int(mid * 0.5)).a) and is_zero_approx(image.get_pixel(mid - int(mid * 0.5), mid).a),
			"nothing is lit to the side of or behind the cone")
	check(LightKit.cone_texture(40.4) == cone and LightKit.cone_texture(60.0) != cone, "cones of the same angle share one texture")
	var level := await start_level(NewEnemiesSuite.arena_data())
	var player := level.player
	var light := player._weapon_light
	AimInput.using_gamepad = true
	AimInput._last_stick_dir = Vector2.RIGHT
	player.loadout.equip(load("res://data/weapons/rifle.tres") as WeaponData)
	await physics_frames(40)
	check(light.is_lit() and light._light.enabled, "holding a gun turns its light on")
	check(absf(angle_difference(light.global_rotation, player.aim_dir.angle())) < 0.05, "the light points where the player aims")
	check(is_equal_approx(light.reach(), 300.0), "the light uses the held gun's reach")
	var glow_radius := player._light.texture_scale * LightKit.TEXTURE_SIZE * 0.5
	check(glow_radius < Player.SELF_GLOW_RADIUS_UNARMED - 20.0, "the glow around the player shrinks while the gun light is on (%.0f)" % glow_radius)
	var ahead := LightKit.light_level_at(runner.get_tree(), light.global_position + player.aim_dir * 120.0)
	var behind := LightKit.light_level_at(runner.get_tree(), light.global_position - player.aim_dir * 120.0)
	var beyond := LightKit.light_level_at(runner.get_tree(), light.global_position + player.aim_dir * 400.0)
	check(ahead > behind + 0.2 and is_equal_approx(beyond, behind), "the gun light counts as scene light only inside its cone and reach (%.2f ahead, %.2f behind)" % [ahead, behind])
	AimInput._last_stick_dir = Vector2.UP
	await physics_frames(30)
	check(absf(angle_difference(light.global_rotation, -PI * 0.5)) < 0.2, "the light follows the aim upward")
	# 開火後變暗、可以再開火時恢復的武器。
	AimInput._last_stick_dir = Vector2.RIGHT
	var railgun := load("res://data/weapons/railgun.tres") as WeaponData
	player.loadout.equip(railgun)
	await physics_frames(40)
	var full := light._light.energy
	player._fire_cooldown_left = railgun.fire_interval
	light.fired()
	await physics_frames(2)
	check(light._light.energy < full * 0.6, "a slow gun's light dims right after firing (%.2f of %.2f)" % [light._light.energy, full])
	player._fire_cooldown_left = 0.0
	await physics_frames(4)
	check(is_equal_approx(light._light.energy, full), "and is back to full when the gun is ready again")
	# 近戰武器：沒有槍燈，身邊的微光變大。
	player.loadout.equip(blade)
	await physics_frames(60)
	check(not light.is_lit() and not light._light.enabled, "a melee weapon has no gun light")
	check(player._light.texture_scale * LightKit.TEXTURE_SIZE * 0.5 > Player.SELF_GLOW_RADIUS + 20.0, "the glow around the player grows back without a gun light")
	# 講電話、搭載具、死亡：熄掉。
	player.loadout.equip(load("res://data/weapons/rifle.tres") as WeaponData)
	await physics_frames(40)
	player.set_physics_process(false)
	light.set_active(false)
	for step in 20:
		light.aim(player.muzzle_position(), Vector2.RIGHT, 1.0, 0.05)
	check(not light.is_lit() and not light._light.enabled, "the gun light fades out when it is switched off (phone, vehicle)")
	light.set_active(true)
	for step in 20:
		light.aim(player.muzzle_position(), Vector2.RIGHT, 1.0, 0.05)
	check(light.is_lit(), "and comes back afterwards")
	player.set_physics_process(true)
	# 潛行者：被槍燈照到就現形，光移開又隱形。
	player.loadout.equip(load("res://data/weapons/rifle.tres") as WeaponData)
	AimInput._last_stick_dir = Vector2.UP
	var stalker := level._create_enemy(load("res://data/enemies/stalker.tres") as EnemyData) as Stalker
	stalker.data = stalker.data.duplicate()
	stalker.data.detect_range = 0.0
	stalker.data.move_speed = 0.0
	stalker.data.ability_radius = 0.0
	stalker.position = player.global_position + Vector2(200.0, 0.0)
	level._entities.add_child(stalker)
	await physics_frames(50)
	check(stalker.is_cloaked(), "a stalker stays cloaked while the gun light points elsewhere")
	AimInput._last_stick_dir = (stalker._center() - player.muzzle_position()).normalized()
	await physics_frames(50)
	check(not stalker.is_cloaked(), "a stalker caught in the gun light reveals itself")
	AimInput._last_stick_dir = Vector2.UP
	await physics_frames(60)
	check(stalker.is_cloaked(), "and cloaks again when the light moves away")
	stalker.queue_free()
	AimInput._last_stick_dir = Vector2.RIGHT
	await physics_frames(4)
	# 「減少閃光」：連射時光錐的抖動與槍口火光都變弱。
	var smg := load("res://data/weapons/smg.tres") as WeaponData
	player.loadout.equip(smg)
	await physics_frames(40)
	player.set_physics_process(false)
	var reduce_before := Settings.get_reduce_flashes()
	var sway: Array[float] = []
	var flash: Array[float] = []
	for reduced: bool in [false, true]:
		Settings.set_reduce_flashes(reduced)
		light.fired()
		var widest := 0.0
		for step in 12:
			light.aim(player.muzzle_position(), Vector2.RIGHT, 1.0, 0.01)
			widest = maxf(widest, absf(angle_difference(light.global_rotation, 0.0)))
		sway.append(widest)
		for pooled: PointLight2D in Fx._lights:
			pooled.enabled = false
		WeaponSystem.muzzle_feedback(smg, player.global_position + Vector2(300, -200), Vector2.RIGHT)
		flash.append(_lit_flash_energy())
	Settings.set_reduce_flashes(reduce_before)
	player.set_physics_process(true)
	check(sway[0] > 0.01 and sway[1] < sway[0] * 0.75, "reduce-flashes calms the gun light's shake (%.3f → %.3f rad)" % [sway[0], sway[1]])
	check(flash[0] > 0.0 and flash[1] < flash[0] * 0.75, "reduce-flashes dims the muzzle flash light (%.2f → %.2f)" % [flash[0], flash[1]])
	light.extinguish()
	check(not light.is_lit() and not light._light.enabled, "dying puts the light out at once")
	AimInput.using_gamepad = false
	await end_level(level)


## Real presentation owners must stop the light before physics is paused, including nested locks.
func _test_weapon_light_presentations() -> void:
	var level := await start_level(NewEnemiesSuite.arena_data())
	var player := level.player
	var light := player._weapon_light
	AimInput.using_gamepad = true
	AimInput.restore_direction(Vector2.RIGHT)
	player.loadout.equip(load("res://data/weapons/rifle.tres"))
	await physics_frames(40)
	check(light.is_lit(), "presentation light fixture begins with an actually lit rifle")
	var layer := DialogueLayer.new()
	runner.get_tree().root.add_child(layer)
	var lines: Array[Dictionary] = [{"name": "凜", "color": Palette.MAGENTA, "portrait": "", "text": "槍燈呈現回歸。"}]
	layer.start_cinematic(&"test_empty_light_dialogue", [])
	check(light.is_lit() and not layer.is_cinematic_active(), "empty dialogue leaves the gameplay light unchanged")
	var energy := light._light.energy
	GameplayLock.set_base_paused(true)
	await frames(2)
	check(not player.can_process() and light.is_lit() and light._light.energy == energy, "ordinary pause preserves the frozen gun light")
	GameplayLock.set_base_paused(false)
	layer.enqueue_radio(&"test_light_radio", lines, true)
	await frames(2)
	check(layer.is_radio_frozen() and not player.can_process() and light.is_lit() and light._light.energy == energy, "important radio preserves the frozen gun light")
	layer.start_cinematic(&"test_light_dialogue", lines)
	check(layer.is_cinematic_active() and not light.is_lit() and not light._light.enabled, "real dialogue immediately extinguishes inside an existing radio lock")
	layer.finish_cinematic()
	check(layer.is_radio_frozen() and not light.is_lit(), "ending nested dialogue retains the radio lock and the extinguished light")
	layer.cancel_radio()
	await physics_frames(40)
	check(light.is_lit() and not GameplayLock.is_locked(), "normal player physics restores the light after dialogue and radio finish")
	var animation := CutscenePlayer.new()
	runner.get_tree().root.add_child(animation)
	animation.play(&"test_light_animation", {"overlay": true, "steps": [{"do": "wait", "time": 30.0}]})
	check(animation.is_running() and not light.is_lit() and not light._light.enabled, "real animated entry immediately extinguishes the gun light")
	animation.cancel()
	await frames(2)
	await physics_frames(40)
	check(light.is_lit() and not GameplayLock.is_locked(), "normal player physics restores the light after animation cancellation")
	var connections := EventBus.get_signal_connection_list(&"cinematic_started").size()
	var transient := WeaponLight.new()
	runner.get_tree().root.add_child(transient)
	check(EventBus.get_signal_connection_list(&"cinematic_started").size() == connections + 1, "a new gun light subscribes once to presentation starts")
	transient.queue_free()
	await frames(2)
	check(EventBus.get_signal_connection_list(&"cinematic_started").size() == connections, "freeing a gun light releases its presentation connection")
	layer.start_cinematic(&"test_removed_light_dialogue", lines)
	layer.queue_free()
	await frames(2)
	await physics_frames(40)
	check(light.is_lit() and not GameplayLock.is_locked(), "removing an active dialogue owner releases its lock and lets physics restore the light")
	AimInput.using_gamepad = false
	await end_level(level)


## 亮度分級（BG-33）：第一章每一區用的光影設定落在它該在的那一級；敵人被光照到時比主角更容易亮起來。
func _test_brightness_tiers() -> void:
	var expected := {"market": &"normal", "freight": &"normal", "rooftop": &"normal", "alley_calm": &"normal",
		"warehouse_interior": &"dark", "pawnshop_warm": &"bright", "lounge_safe": &"bright", "mezzanine_gray": &"bright"}
	for id: String in expected:
		var profile := load("res://data/lighting/%s.tres" % id) as LightingProfile
		check(profile != null and profile.brightness_tier() == expected[id] and profile.validate().is_empty(),
				"%s is a %s lighting profile (ambient %.2f)" % [id, expected[id], LightKit.luminance(profile.ambient_color) if profile != null else -1.0])
	var by_level := {"ch1_street": [&"normal"], "ch1_rooftop": [&"normal"], "ch1_booth_alley": [&"normal"], "ch1_stall": [&"normal"],
		"ch1_warehouse": [&"dark"], "ch1_vault": [&"dark"], "ch1_lounge": [&"bright"], "ch1_pawnshop_dawn": [&"bright"], "ch1_pawnshop": [&"normal", &"bright"]}
	for level_id: String in by_level:
		var data := load("res://data/levels/%s.tres" % level_id) as LevelData
		var tiers: Array = []
		for zone: LightingZone in data.lighting_zones:
			if not tiers.has(zone.profile.brightness_tier()):
				tiers.append(zone.profile.brightness_tier())
		tiers.sort()
		var wanted: Array = by_level[level_id]
		wanted.sort()
		check(tiers == wanted, "%s uses the %s tier(s) (%s)" % [level_id, wanted, tiers])
	check(LightKit.ENEMY_LIGHT_GAIN > 1.0 and LightKit.CHARACTER_LIGHT_CAP_MAX * LightKit.ENEMY_LIGHT_GAIN <= LightKit.CHARACTER_EXPOSURE_BUDGET,
			"a light makes an enemy brighter than it makes the player, within the exposure budget")
