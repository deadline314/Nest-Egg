class_name LightKit
extends RefCounted
## 2D 光源工具：共用光源貼圖（只建立一次，節省記憶體）與光源工廠。
## 光源一律使用加法混合（ADD），不需整體壓暗畫面，維持遊戲可讀性。

const TEXTURE_SIZE := 128
const LIGHT_GRADIENT_POINTS := 24
## 發光倍率的上限（敵人預兆的警示光最亮到 3.5）。
const HDR_PEAK_MAX := 3.5
const DEFAULT_GLOW_THRESHOLD := 1.0
const DEFAULT_GLOW_INTENSITY := 0.9
## 泛光（bloom）每個像素最多貢獻到這個亮度（Godot 的 glow_hdr_luminance_cap 預設 12，閃光疊在白色頭髮上時一個像素就能把整片糊掉）。
## 發光物（子彈、霓虹、爆炸）的亮度本來就在 HDR_PEAK_MAX 以內，這個上限只擋「光源疊加的意外」。
const GLOW_LUMINANCE_CAP := 2.0
## 角色曝光預算（NE-213）：白色零件（頭髮、衣服）在「環境光 × 補光 + 玩家自己的光 + 附近的燈」之下，峰值要壓在泛光門檻附近，
## 超過就會被泛光吃成一團白。玩家自己的光依這個預算在亮場景自動調暗（player_light_energy）。
const CHARACTER_EXPOSURE_BUDGET := 1.0
const CHARACTER_FILL_MAX := 4.0
## 預留給附近路燈與閃光的亮度（估計值）。
const NEARBY_LIGHT_ALLOWANCE := 0.2
## 單盞光對角色的亮度上限（角色專用的受光，見 art/shaders/character_light.gdshader）：亮場景小、暗場景大。
const CHARACTER_LIGHT_CAP_MAX := 0.5
const CHARACTER_LIGHT_CAP_MIN := 0.2
const ENEMY_LIGHT_GAIN := 1.6
## 關卡裡單盞光只能用掉上限的一部分（BG-141）：交戰時身上通常同時有場景燈、主角的槍燈與槍口的光，各用滿就疊成一片白。
## 敵人站在槍燈正前方，打得更低。過場的燈是逐盞擺的，不打折。
const LEVEL_LIGHT_SHARE := 0.75
const ENEMY_LEVEL_LIGHT_SHARE := 0.5
## 角色身上所有的光加起來（環境光 × 補光 + 每一盞燈 + 槍口與命中的閃光）最亮到這裡，再多的燈也是分這個額度（NE-595）。
const CHARACTER_LIGHT_SUM := 0.8
## 命中那一側的邊緣最多提亮幾倍（暗處；越亮的地方提得越少）。
const HIT_RIM := 3.0
## 環境光已經用掉大半額度時，燈至少還分得到這麼多。
const CHARACTER_LIGHT_ROOM_MIN := 0.12
const LIGHT_SHARE_STEPS := 6
## 量燈有多近時，從角色身體的邊緣算起，不從中心（像素）。
const BODY_REACH := 16.0
const PLAYER_LIGHT_BASE_ENERGY := 0.75
const PLAYER_LIGHT_MIN_ENERGY := 0.15
## 離玩家很近的閃光（受傷、格擋反彈、補給…）能量上限：閃光是回饋，不是要把角色照成白色。
const NEAR_CHARACTER_FLASH_CAP := 1.4
## 供電變化時，一盞燈從全亮到全滅的過渡寬度。
const POWER_RAMP := 0.1
## 一般點光源離畫面的高度（像素；0 = 與畫面平行）。有法線貼圖的表面要靠它才照得到：
## 平面（法線朝向鏡頭）受光量取決於光有多「高」，太低角色會比沒有法線貼圖時更暗。
const LIGHT_HEIGHT := 140.0

static var _soft_texture: GradientTexture2D
static var _light_texture: GradientTexture2D
## 角色（骨架零件）的補光倍率，由 LightingController 依環境光與區段的 character_floor 更新。
## 環境光很暗時把角色零件的亮度往上補，確保玩家與敵人永遠有最低可讀亮度。
static var character_fill := 1.0
## 敵人的補光倍率：角色補光乘上區段的 enemy_fill_scale，不低於 1（不會比環境光更暗）。
static var enemy_fill := 1.0
## 單盞光對角色的亮度上限目前值，由 LightingController 依環境光與補光更新。
static var character_light_cap := CHARACTER_LIGHT_CAP_MAX
## 敵人身上單盞光的亮度上限：比主角高（ENEMY_LIGHT_GAIN 倍），被槍燈或場景燈照到的敵人會明顯亮起來。
## 主角的上限壓得低是為了白色頭髮不過曝；敵人多半是深色裝甲，沒有這個問題。
static var enemy_light_cap := CHARACTER_LIGHT_CAP_MAX * ENEMY_LIGHT_GAIN
## 可選的零件式生物補光；0 不接管任何原材質／tint。
static var creature_fill := 0.0
static var creature_light_cap := CHARACTER_LIGHT_CAP_MAX * ENEMY_LIGHT_GAIN
## 玩家身上那盞光目前的能量（亮場景自動調暗，由 LightingController 依光影設定更新，Player 每影格套用）。
static var player_light_energy := PLAYER_LIGHT_BASE_ENERGY
## 場景燈的供電（0~1）：由 LightingController 依光影設定更新，每盞燈依自己的門檻依序熄滅／亮起。
static var lamp_power := 1.0
## 會發光的擺設的亮度倍率（時段；白天 < 1、夜裡 1）。LightingController 更新。
static var emissive_scale := 1.0
## 目前區段環境光的亮度（0～1；LightingController 更新）。牆上的影子用它決定深淺：環境越亮，被擋住一盞燈的影響越小。
static var ambient_luma := 0.3
const WINDOW_LIFE_SHADER := preload("res://game/level/environment/window_life.gdshader")

static var _lit_frame := -1
static var _lit_at := PackedVector2Array()
static var _lit_reach := PackedFloat32Array()
static var _lit_power := PackedFloat32Array()
static var _near_power := PackedFloat32Array()
static var _emissive_material: CanvasItemMaterial
static var _cone_textures: Dictionary[int, ImageTexture] = {}
static var _window_life_material: ShaderMaterial
static var _additive_material: CanvasItemMaterial
static var _environment: Environment


## 柔和的放射狀光暈貼圖（全部光源共用同一張）。
static func soft_texture() -> GradientTexture2D:
	if _soft_texture == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.set_color(1, Color(1, 1, 1, 0))
		gradient.add_point(0.35, Color(1, 1, 1, 0.55))
		_soft_texture = GradientTexture2D.new()
		_soft_texture.gradient = gradient
		_soft_texture.fill = GradientTexture2D.FILL_RADIAL
		_soft_texture.fill_from = Vector2(0.5, 0.5)
		_soft_texture.fill_to = Vector2(1.0, 0.5)
		_soft_texture.width = TEXTURE_SIZE
		_soft_texture.height = TEXTURE_SIZE
	return _soft_texture


## 點光源用的光暈（BG-141）：照出來的亮度和 soft_texture 一樣，但開根號後分給顏色與透明度兩邊（引擎把兩者相乘）。
## 光源貼圖只有 8 位元：全放在透明度時，光池最外圈會從 0 直接跳一階，暗處的牆與天空上看得到一圈圈的弧線。
static func light_texture() -> GradientTexture2D:
	if _light_texture == null:
		var source := soft_texture().gradient
		var gradient := Gradient.new()
		gradient.remove_point(1)
		for i in LIGHT_GRADIENT_POINTS + 1:
			# 越靠外圈點越密：開根號的曲線在接近零的地方最陡。
			var at := 1.0 - pow(1.0 - float(i) / LIGHT_GRADIENT_POINTS, 2.0)
			var level := sqrt(source.sample(at).a)
			if i == 0:
				gradient.set_offset(0, 0.0)
				gradient.set_color(0, Color(level, level, level, level))
			else:
				gradient.add_point(at, Color(level, level, level, level))
		_light_texture = soft_texture().duplicate()
		_light_texture.gradient = gradient
	return _light_texture


## 光錐貼圖：頂點在貼圖中心、朝 +X 照出去的光錐（槍燈用）。cone_degrees 是整個光錐的張角。
## 頂點附近刻意是暗的（拿燈的人自己不會被照到過曝），往外先變亮再隨距離變暗；兩側邊緣柔和。
## 同一個張角共用同一張貼圖（以 2 度為一級）。
static func cone_texture(cone_degrees: float) -> ImageTexture:
	var step := clampi(roundi(cone_degrees / 2.0), 2, 90)
	if _cone_textures.has(step):
		return _cone_textures[step]
	var half := deg_to_rad(float(step))
	var size := CONE_TEXTURE_SIZE
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := (size - 1) * 0.5
	for y in size:
		for x in size:
			var offset := Vector2(x - center, y - center)
			var distance := offset.length() / center
			var across := absf(offset.angle())
			var side := 1.0 - smoothstep(half * CONE_SOFT_EDGE, half, across)
			var along := smoothstep(CONE_APEX_DARK, CONE_APEX_FULL, distance) * pow(clampf(1.0 - distance, 0.0, 1.0), 1.3)
			var level := sqrt(side * along)  # 分給顏色與透明度，理由同 light_texture
			image.set_pixel(x, y, Color(level, level, level, level))
	var texture := ImageTexture.create_from_image(image)
	_cone_textures[step] = texture
	return texture


## 朝某個方向照的光（槍燈）：登記在 AIMED_LIGHTS，light_level_at 會依方向與張角判斷照不照得到。
static func mark_aimed(light: PointLight2D, reach: float, cone_degrees: float) -> void:
	light.add_to_group(AIMED_LIGHTS)
	light.set_meta(META_REACH, reach)
	light.set_meta(META_HALF_ANGLE, deg_to_rad(cone_degrees * 0.5))


## 場景光源群組：LightBudget 只管理這個群組裡的光源（鏡頭外停用、同時啟用與陰影數量有上限）。
const SCENE_LIGHTS := &"scene_lights"
## 每一盞點光源都在這裡，包括特效的光（算角色身上總共多亮）。
const POINT_LIGHTS := &"point_lights"
## 光源「想要陰影」的標記（預算決定實際給不給）。
## 朝某個方向照的光（槍燈）的群組與它記在光源上的資料。
const AIMED_LIGHTS := &"aimed_lights"
const SHADOW_OCCLUDERS := &"light_shadow_occluders"
## 開槍、爆炸、電光這些一閃就滅的光（共用光源池）：影子在亮著的那幾格跟著它走。
const FLASH_LIGHTS := &"flash_lights"
const FLASH_MIN_ENERGY := 0.12
const META_REACH := &"aimed_reach"
const META_HALF_ANGLE := &"aimed_half_angle"


## 把特效容器裡的光源池登記成閃光（關卡綁定特效容器之後呼叫一次）。
static func mark_flashes(container: Node) -> void:
	for node: Node in container.get_children():
		if node is PointLight2D:
			node.add_to_group(FLASH_LIGHTS)


## 目前最亮的閃光；沒有就是 null。
static func brightest_flash(tree: SceneTree) -> PointLight2D:
	var best: PointLight2D = null
	var energy := FLASH_MIN_ENERGY
	for node: Node in tree.get_nodes_in_group(FLASH_LIGHTS):
		var light := node as PointLight2D
		if light != null and light.enabled and light.energy > energy and light.is_visible_in_tree():
			energy = light.energy
			best = light
	return best


## Register the renderer's actual polygon; group membership follows the node's lifetime.
static func mark_shadow_occluder(occluder: LightOccluder2D) -> void:
	occluder.add_to_group(SHADOW_OCCLUDERS)


## Gameplay visibility uses the actual shadow geometry, not unrelated physics colliders.
## This is a blocked/interior test, not an estimate of PCF penumbra or shadow pixel luminance.
static func _aimed_shadow_blocks(tree: SceneTree, light: PointLight2D, position: Vector2) -> bool:
	if not light.shadow_enabled:
		return false
	for node in tree.get_nodes_in_group(SHADOW_OCCLUDERS):
		var blocker := node as LightOccluder2D
		if blocker == null or blocker.is_queued_for_deletion() or not blocker.is_visible_in_tree() \
				or blocker.occluder == null or blocker.get_canvas() != light.get_canvas() \
				or (blocker.occluder_light_mask & light.shadow_item_cull_mask) == 0:
			continue
		var polygon := blocker.occluder
		# shortcut: query double-sided blockers; add side-specific tests when directional blockers are authored.
		if polygon.cull_mode != OccluderPolygon2D.CULL_DISABLED:
			if not blocker.has_meta(&"light_query_cull_warning"):
				blocker.set_meta(&"light_query_cull_warning", true)
				push_warning("[LightKit] %s: directional occluder cull mode %d is unsupported by gameplay light visibility; retaining its original contribution" % [blocker.get_path(), polygon.cull_mode])
			continue
		var points := polygon.polygon
		if points.size() < 2:
			continue
		var local_from := blocker.to_local(light.global_position)
		var local_to := blocker.to_local(position)
		var edges := points.size() if polygon.closed else points.size() - 1
		for index in edges:
			if Geometry2D.segment_intersects_segment(local_from, local_to, points[index], points[(index + 1) % points.size()]) != null:
				return true
	return false
## 光錐貼圖的邊長，以及光錐的形狀：兩側從張角的幾成開始變暗、頂點附近多遠以內是暗的、多遠達到全亮（都是相對於照射距離）。
const CONE_TEXTURE_SIZE := 192
const CONE_SOFT_EDGE := 0.5
const CONE_APEX_DARK := 0.03
const CONE_APEX_FULL := 0.16
const META_WANTS_SHADOW := &"wants_shadow"

## 建立點光源。radius 為像素半徑；shadows 表示這盞燈想要陰影（較耗效能，實際由 LightBudget 依預算決定）。
## managed = false 的光源不受預算管理（玩家自己的光、戰鬥特效的光源池）。
static func create_point_light(color: Color, radius: float, energy: float, shadows := false, managed := true) -> PointLight2D:
	var light := PointLight2D.new()
	light.texture = light_texture()
	light.texture_scale = maxf(0.05, radius * 2.0 / TEXTURE_SIZE)
	light.color = color
	light.energy = energy
	light.blend_mode = Light2D.BLEND_MODE_ADD
	light.height = LIGHT_HEIGHT
	# 預設只照 z −1024～1024；關卡角色各佔一組圖層之後最上面會超過 1024（WorldLayers.WORLD_TOP）。
	light.range_z_min = RenderingServer.CANVAS_ITEM_Z_MIN
	light.range_z_max = RenderingServer.CANVAS_ITEM_Z_MAX
	light.shadow_enabled = shadows
	light.set_meta(META_WANTS_SHADOW, shadows)
	light.add_to_group(POINT_LIGHTS)
	if managed:
		light.add_to_group(SCENE_LIGHTS)
	if shadows:
		light.shadow_filter = Light2D.SHADOW_FILTER_PCF5
		light.shadow_filter_smooth = 2.0
		light.shadow_color = Color(0, 0, 0, 0.75)
	return light


## 場景光源在某個世界座標的照亮程度（0 = 沒被任何燈照到；光學迷彩敵人用它判斷要不要現形）。
## 計算受預算管理的場景燈（路燈、霓虹…）與朝這個方向照的槍燈，不含環境光；關掉的燈與停電的燈不算。
static func light_level_at(tree: SceneTree, position: Vector2) -> float:
	var level := 0.0
	for node in tree.get_nodes_in_group(SCENE_LIGHTS):
		var light := node as PointLight2D
		if light == null or not light.enabled or light.energy <= 0.0 or not light.is_visible_in_tree():
			continue
		var radius := light.texture_scale * TEXTURE_SIZE * 0.5
		var distance := light.global_position.distance_to(position)
		if distance < radius:
			level += light.energy * (1.0 - distance / radius)
	for node in tree.get_nodes_in_group(AIMED_LIGHTS):
		var light := node as PointLight2D
		if light == null or not light.enabled or light.energy <= 0.0 or not light.is_visible_in_tree():
			continue
		var reach := float(light.get_meta(META_REACH, 0.0))
		var offset := position - light.global_position
		var distance := offset.length()
		if distance >= reach or distance < 1.0:
			continue
		if absf(angle_difference(light.global_rotation, offset.angle())) <= float(light.get_meta(META_HALF_ANGLE, 0.0)):
			if not _aimed_shadow_blocks(tree, light, position):
				level += light.energy * (1.0 - distance / reach)
	return level


## 自發光材質（共用同一份）：不受環境光與光源影響，永遠維持原本的亮度。
## 環境光（CanvasModulate）會壓暗所有受光的東西；子彈、霓虹、危險物、敵人等需要永遠看得見的東西用這個。
static func emissive_material() -> CanvasItemMaterial:
	if _emissive_material == null:
		_emissive_material = CanvasItemMaterial.new()
		_emissive_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _emissive_material


## 窗光的生命：自發光、不受環境光壓暗，一部分窗戶區塊緩慢閃爍、純紅的點（屋頂信標）規律明滅。
## 全部是著色器、共用一份材質，靜態繪製的立面與背景因此也會動（見 window_life.gdshader）。
static func window_life_material() -> ShaderMaterial:
	if _window_life_material == null:
		_window_life_material = ShaderMaterial.new()
		_window_life_material.shader = WINDOW_LIFE_SHADER
	return _window_life_material


## 加法混合的自發光材質（光錐、光暈、倒影用）：疊在畫面上只會變亮，不會被環境光壓暗。
static func additive_emissive_material() -> CanvasItemMaterial:
	if _additive_material == null:
		_additive_material = CanvasItemMaterial.new()
		_additive_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_additive_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _additive_material


## 讓這個節點自發光（不受環境光壓暗）。已經指定自己材質的節點不會被覆蓋。
static func mark_emissive(item: CanvasItem) -> void:
	if item.material == null:
		item.material = emissive_material()


## HDR 發光色：強度 > 1 時在 HDR 2D 下會產生泛光（bloom）。強度夾在 HDR_PEAK_MAX 以內：
## 所有光影設定的泛光門檻在 0.95～1.3、強度在 0.6～1.1，這個上限下任何設定的泛光超出量都在預算內，不會被吃成一片白（FxUpgradesSuite 檢查）。
static func glow(color: Color, intensity: float) -> Color:
	var level := minf(intensity, HDR_PEAK_MAX)
	return Color(color.r * level, color.g * level, color.b * level, color.a)


## 2D 後製環境：HDR 泛光（bloom）。顏色強度 > 1 的子彈、槍口焰、爆炸會發光。
## 在 Compatibility 渲染器下不支援泛光，畫面仍可正常顯示（優雅降級）。
static func create_environment() -> WorldEnvironment:
	var env := environment()
	env.background_mode = Environment.BG_CANVAS
	env.glow_enabled = true
	env.glow_intensity = DEFAULT_GLOW_INTENSITY
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = DEFAULT_GLOW_THRESHOLD
	env.glow_hdr_scale = 2.0
	env.glow_hdr_luminance_cap = GLOW_LUMINANCE_CAP
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for level in 7:
		env.set_glow_level(level, 1.0 if level in [1, 2, 3, 4] else 0.0)
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	return world_env


## 單盞燈在目前供電下的亮度比例（0~1）：供電低於這盞燈的門檻時熄滅，在門檻附近有一小段漸暗。
## threshold 建議在 0.1~0.95 之間（供電 0 時所有燈都會熄滅、供電 1 時都亮）。
static func power_gate(power: float, threshold: float) -> float:
	return clampf((power - threshold) / POWER_RAMP + 1.0, 0.0, 1.0)


## 玩家自己的光在這個環境下可以多亮：預算扣掉「環境光 × 補光」與附近燈光的預留，夾在最小與基本能量之間。
static func player_light_for(ambient_luma: float, fill: float) -> float:
	return clampf(CHARACTER_EXPOSURE_BUDGET - ambient_luma * fill - NEARBY_LIGHT_ALLOWANCE, PLAYER_LIGHT_MIN_ENERGY, PLAYER_LIGHT_BASE_ENERGY)


## 單盞光對角色的亮度上限：預算扣掉「環境光 × 補光」，夾在最小與最大之間。
static func character_light_cap_for(ambient_luma: float, fill: float) -> float:
	return clampf(CHARACTER_EXPOSURE_BUDGET - ambient_luma * fill, CHARACTER_LIGHT_CAP_MIN, CHARACTER_LIGHT_CAP_MAX)


## 命中的一閃：給 character_light.gdshader 的 hit_rim。from＝命中從哪一側來，power 0~1。
static func hit_rim(from: Vector2, power: float) -> Vector3:
	var way := from.normalized()
	return Vector3(way.x, way.y, HIT_RIM * power)


## 這個位置的角色，單盞燈現在最多能照多亮：附近的燈加起來超過剩下的額度時，每一盞的上限一起往下壓。
## 每盞燈照上去是 上限 × tanh(亮度 ÷ 上限)（character_light_response），所以要反覆壓幾次才會剛好用完額度。
static func shared_light_cap(tree: SceneTree, body: Vector2, cap: float, ambient_fill: float) -> float:
	_read_point_lights(tree)
	_near_power.clear()
	for i in _lit_at.size():
		var away := maxf(0.0, _lit_at[i].distance_to(body) - BODY_REACH) / _lit_reach[i]
		if away < 1.0:
			_near_power.append(_lit_power[i] * (1.0 - away))
	var room := maxf(CHARACTER_LIGHT_ROOM_MIN, CHARACTER_LIGHT_SUM - ambient_fill)
	cap = minf(cap, room)
	for turn in LIGHT_SHARE_STEPS:
		var sum := capped_sum(_near_power, cap)
		if sum <= room:
			break
		cap *= room / sum
	return cap


## 這幾盞燈正面照在白色零件上，加起來多亮。
static func capped_sum(powers: PackedFloat32Array, cap: float) -> float:
	var sum := 0.0
	for power in powers:
		sum += cap * tanh(power / cap)
	return sum


## 一格只收集一次亮著的燈。
static func _read_point_lights(tree: SceneTree) -> void:
	var now := Engine.get_process_frames()
	if now == _lit_frame:
		return
	_lit_frame = now
	_lit_at.clear()
	_lit_reach.clear()
	_lit_power.clear()
	for node in tree.get_nodes_in_group(POINT_LIGHTS):
		var light := node as PointLight2D
		if light.enabled and light.energy > 0.02 and light.is_visible_in_tree():
			_lit_at.append(light.global_position)
			_lit_reach.append(maxf(1.0, light.texture_scale * TEXTURE_SIZE * 0.5))
			_lit_power.append(light.energy * maxf(light.color.r, maxf(light.color.g, light.color.b)))


## 白色零件的曝光估計峰值（0~1 以上）：環境光 × 補光 + 玩家的光 + 最亮的一盞附近的燈（兩者都被單盞上限夾住）。大於預算很多代表會被泛光吃掉。
static func character_exposure(ambient_luma: float, fill: float) -> float:
	var cap := character_light_cap_for(ambient_luma, fill)
	return ambient_luma * fill + minf(player_light_for(ambient_luma, fill), cap) + cap


## 離角色很近的閃光能量夾在上限內；遠的不動。
static func capped_flash_energy(energy: float, near_character: bool) -> float:
	return minf(energy, NEAR_CHARACTER_FLASH_CAP) if near_character else energy


## 亮度（0.2126 R + 0.7152 G + 0.0722 B）。
static func luminance(color: Color) -> float:
	return color.r * 0.2126 + color.g * 0.7152 + color.b * 0.0722


## 關卡用較低的解析度畫時，發光的小東西在泛光的第一次縮小就被平均掉；調高強度補回來（RenderScale 設定）。
static var glow_gain := 1.0


static func set_glow_gain(gain: float) -> void:
	environment().glow_intensity *= gain / glow_gain
	glow_gain = gain


## 調整泛光（光影設定即時套用）。
static func set_glow(threshold: float, intensity: float) -> void:
	var env := environment()
	env.glow_hdr_threshold = threshold
	env.glow_intensity = intensity * glow_gain


## 全遊戲共用的 Environment（泛光參數由光影設定即時調整，見 LightingController）。
static func environment() -> Environment:
	if _environment == null:
		_environment = Environment.new()
	return _environment
