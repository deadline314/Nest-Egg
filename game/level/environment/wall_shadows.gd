class_name WallShadows
extends Node2D
## 牆上的影子（BG-34）：主角、敵人與人物依最近的幾盞燈在背後的牆上投影。影子偏向遠離燈的那一側，離燈越遠偏得越多；
## 燈熄滅、閃爍或被關掉時影子跟著變；同時有兩盞燈就有兩個方向的影子。只畫在有背牆的地方，露天的天空沒有影子。
##
## 做法：會投影的東西另外畫進一張低解析度的輪廓圖（同一個世界、同一個鏡頭，只看得到標了 CASTER_LAYER 的東西），
## 這個節點把背牆的範圍再畫一次，用著色器依每盞燈往回取樣輪廓圖，把牆乘暗。
## 不在角色身上掛遮光體：那樣角色會被自己的影子蓋住，側視畫面裡影子也會變成橫掃整面牆的黑色楔形。
## 影子踩在投影的人站的那塊地板上（BG-141）：每一格底下的地面高度存成一張小圖，著色器用它擋掉穿過平台、樓板或浮在半空的部分。
## 開槍與爆炸的閃光（LightKit.FLASH_LIGHTS）在亮著的那幾格佔一個名額，影子跟著它短暫跳出來。
## 影子在牆那一層，不會畫在角色自己身上，也不會蓋住子彈、特效與介面。腳下的接觸陰影（ContactShadow）照舊。
##
## 誰會投影：加入 CASTER_GROUP 的節點（ContactShadow.attach 會自動加：有接觸陰影的角色就有牆上的影子）。
## 光影品質決定最多幾盞燈投影（LightQuality.wall_shadow_lights）；低品質是 0，整個關掉、輪廓圖也不畫。
## 輪廓圖每一格都重畫，影子才跟得上人（NE-657：隔幾格才畫，走路的影子會一卡一卡）。沒有燈在投影時不畫。要省時間就降 RESOLUTION 或 MAX_PEOPLE，不要跳格。
## 沒有每影格配置：燈的候選清單每隔 RESCAN 秒整理一次，每影格只更新被選中的那幾盞的位置與亮度。

const SHADER := preload("res://game/level/environment/wall_shadows.gdshader")
const CASTER_GROUP := &"wall_shadow_casters"
## 輪廓圖只畫這個顯示層上的東西（第 10 層；其他東西都在預設的第 1 層）。
const CASTER_LAYER := 1 << 9
const MAX_LIGHTS := 4
## 輪廓圖相對於畫面的解析度。影子本來就是柔的，不需要全解析度。改這個值時，著色器的柔邊寬度（blur）會跟著換算。
const RESOLUTION := 1.0 / 3.0
## 柔邊的寬度（畫面像素）：人貼著牆的影子、離人最遠的影子。
const BLUR := Vector2(1.4, 5.2)
## 同時最多幾個人投影，取離畫面中央最近的。每格要把他們再畫一遍，送圖的時間跟人數成正比；其他人只有腳下的影子。
const MAX_PEOPLE := 6
## 已經在投影的人算近一點（像素）：兩個人距離差不多時，影子不會輪流出現又消失。
const KEEP_BIAS := 48.0
const UNLIT_LAYER := 1
## 角色離牆多遠，相對於燈離角色多遠（影子以燈為中心放大 1 + DEPTH 倍）。垂直方向放大得少：頭頂的燈照理把影子推到地板上，
## 那一部分已經有腳下的接觸陰影；牆上留的是往旁邊偏的部分。
const DEPTH := Vector2(0.4, 0.1)
## 貼近燈的地方再多放大多少倍：離燈越近影子越大。
const NEAR_BOOST := 0.3
## 影子的範圍是光池半徑的幾倍：光池邊緣的光已經很弱，但頭頂的燈照到地面附近常常就在邊緣，那裡的角色仍然要有影子。
const SHADOW_REACH := 1.35
## 光源周圍多少像素內的東西不投影：拿著或裝著這盞燈的角色與擺設不會被自己的燈投出一大片影子。
const OWN_RADIUS := 16.0
## 一盞正常亮度的燈在暗處的影子有多深；所有影子疊起來最多把牆壓暗多少。環境越亮影子越淡（著色器依環境光調整）。
const LIGHT_DARK := 0.85
const MAX_DARK := 0.72
## 影子最多偏離人多遠（像素）；再遠就看不出是誰的影子。
const MAX_OFFSET := 18.0
## 亮度多少算「正常亮度」；太暗的燈不算（影子看不見）。
const FULL_ENERGY := 1.2
const MIN_ENERGY := 0.08
## 多久重新整理一次候選的燈與會投影的東西（秒）。
const RESCAN := 0.25
## 不會投影的子節點：接觸陰影、光錐、火花與介面元件不是「身體」。
const SKIPPED_GROUP := &"no_wall_shadow"
## 燈上有這個標記就不投牆上的影子（地圖逐盞關：裝在牆上、緊貼走道的燈，影子會離人很遠、放得很大）。
const SKIP_LIGHT_META := &"no_wall_shadow"

## 暫停（對照與量測用）：不畫影子，輪廓圖也不更新。
var suspended := false:
	set(value):
		suspended = value
		_refresh_state()

var _rects: Array[Rect2] = []
var _layout: LevelLayout
## 沒有地面的格子記成這個高度。
const NO_FLOOR := 1.0e6
var _viewport: SubViewport
var _material: ShaderMaterial
## 著色器裡每盞燈的參數名稱。
const LIGHT_PARAMS: Array[StringName] = [&"light_0", &"light_1", &"light_2", &"light_3"]
const CONE_PARAMS: Array[StringName] = [&"cone_0", &"cone_1", &"cone_2", &"cone_3"]
const OMNI := Vector4(0.0, 0.0, -2.0, 0.0)
var _chosen: Array[PointLight2D] = []
var _scores := PackedFloat32Array()
var _since_scan := RESCAN
var _count := -1
var _ambient := -1.0
var _limit := -1
var _flagged: Dictionary[int, int] = {}
## 上次整理時人數超過 MAX_PEOPLE：有人的標記被拿掉了，人變少時要還回去。
var _crowded := false


## walls＝背牆實際蓋住的範圍（世界座標，BackWallGeometry.support_rects）。沒有背牆的關卡不會有任何影子。
## layout＝地圖的格子（每一格底下的地面在哪裡）；沒有給就不擋（工具與測試用）。
func setup(walls: Array[Rect2], layout: LevelLayout = null) -> void:
	_rects = walls
	_layout = layout


func _ready() -> void:
	z_as_relative = false
	z_index = WorldLayers.DECOR
	_chosen.resize(MAX_LIGHTS)
	_scores.resize(MAX_LIGHTS)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"depth", DEPTH)
	_material.set_shader_parameter(&"near_boost", NEAR_BOOST)
	_material.set_shader_parameter(&"max_dark", MAX_DARK)
	_material.set_shader_parameter(&"light_dark", LIGHT_DARK)
	_material.set_shader_parameter(&"max_offset", MAX_OFFSET)
	_material.set_shader_parameter(&"own_radius", OWN_RADIUS)
	_material.set_shader_parameter(&"blur", BLUR * RESOLUTION)
	_material.set_shader_parameter(&"tile", float(_layout.tile_size) if _layout != null else 16.0)
	_material.set_shader_parameter(&"floors", floor_map(_layout))
	material = _material
	Settings.display_changed.connect(_apply_quality)
	_apply_quality()


## 每一格底下最近的地面高度（世界 y）。平台本身那一格算平台下方：看到的是下一層的地面。
static func floor_map(layout: LevelLayout) -> ImageTexture:
	var width := maxi(1, layout.width) if layout != null else 1
	var height := maxi(1, layout.height) if layout != null else 1
	var data := PackedFloat32Array()
	data.resize(width * height)
	data.fill(NO_FLOOR)
	if layout != null:
		for x in width:
			var surface := NO_FLOOR
			for y in range(height - 1, -1, -1):
				var cell := layout.cell(x, y)
				if cell == LevelBuilder.SOLID:
					surface = float(y * layout.tile_size)
				data[y * width + x] = surface
				if cell == LevelBuilder.PLATFORM:
					surface = float(y * layout.tile_size)
	return ImageTexture.create_from_image(Image.create_from_data(width, height, false, Image.FORMAT_RF, data.to_byte_array()))


## 目前有幾盞燈在投影（測試與量測用）。
func active_lights() -> int:
	return maxi(_count, 0) if visible else 0


## 輪廓圖（測試與量測用）；關閉時是 null。
func silhouette() -> ViewportTexture:
	return _viewport.get_texture() if _viewport != null else null


func is_enabled() -> bool:
	return _viewport != null


func _apply_quality() -> void:
	var limit := mini(LightQuality.wall_shadow_lights(), MAX_LIGHTS) if not _rects.is_empty() else 0
	if limit == _limit:
		return
	_limit = limit
	if limit > 0 and _viewport == null:
		_viewport = SubViewport.new()
		_viewport.name = "Silhouettes"
		_viewport.transparent_bg = true
		_viewport.disable_3d = true
		_viewport.use_hdr_2d = false
		_viewport.canvas_cull_mask = CASTER_LAYER
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_viewport.gui_disable_input = true
		add_child(_viewport)
		_viewport.world_2d = get_viewport().find_world_2d()
		# 輪廓只要形狀：在這個小畫面裡把關卡排到燈照不到的圖層（燈只照第 0 層），不替每個人再算一次光。
		RenderingServer.viewport_set_canvas_stacking(_viewport.get_viewport_rid(), _viewport.world_2d.canvas, UNLIT_LAYER, 0)
		_material.set_shader_parameter(&"silhouette", _viewport.get_texture())
		_since_scan = RESCAN
	elif limit == 0 and _viewport != null:
		_viewport.queue_free()
		_viewport = null
		_material.set_shader_parameter(&"silhouette", null)
		_material.set_shader_parameter(&"light_count", 0)
		_count = -1
	_refresh_state()
	queue_redraw()


func _refresh_state() -> void:
	var active := _limit > 0 and not suspended
	visible = active
	set_process(active)
	if _viewport != null:
		# 重畫由 _process 每格要求一次；停用時不再重畫。
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _draw() -> void:
	for rect in _rects:
		draw_rect(rect, Color.WHITE)


func _process(delta: float) -> void:
	var view := get_viewport()
	var screen := Vector2(view.size)
	if screen.x < 1.0 or screen.y < 1.0:
		return
	# 輪廓圖和主畫面同一個鏡頭，只是解析度較低：畫面上的同一點在兩邊的位置（0～1）相同。
	var to_screen := view.get_final_transform() * view.get_canvas_transform()
	var size := Vector2i((screen * RESOLUTION).ceil())
	if _viewport.size != size:
		_viewport.size = size
		_material.set_shader_parameter(&"texel", Vector2.ONE / Vector2(size))
	_material.set_shader_parameter(&"to_uv", to_screen.get_scale() / screen)
	_since_scan += delta
	if _since_scan >= RESCAN:
		_since_scan = 0.0
		_flag_casters(to_screen.affine_inverse() * (screen * 0.5))
		_choose_lights(to_screen, screen)
	# 閃光只亮幾格，等不到下一次整理：每一格都看，有的話佔最後一個名額。
	var flash := LightKit.brightest_flash(get_tree())
	var count := 0
	for index in _limit:
		var light := flash if flash != null and index == _limit - 1 else _chosen[index]
		if light == null or not is_instance_valid(light) or not light.is_inside_tree() or not light.enabled or not light.is_visible_in_tree():
			continue
		if light.energy <= MIN_ENERGY:
			continue
		var strength := clampf(light.energy / FULL_ENERGY, 0.0, 1.0)
		var at := light.global_position
		var reach := float(light.get_meta(LightKit.META_REACH, 0.0))
		var radius := reach if reach > 0.0 else light.texture_scale * LightKit.TEXTURE_SIZE * 0.5
		_material.set_shader_parameter(LIGHT_PARAMS[count], Vector4(at.x, at.y, radius * SHADOW_REACH, strength))
		if light.is_in_group(LightKit.AIMED_LIGHTS):
			var aim := Vector2.from_angle(light.global_rotation)
			_material.set_shader_parameter(CONE_PARAMS[count], Vector4(aim.x, aim.y, float(light.get_meta(LightKit.META_HALF_ANGLE, PI)), 0.0))
		else:
			_material.set_shader_parameter(CONE_PARAMS[count], OMNI)
		count += 1
	_viewport.canvas_transform = Transform2D(0.0, Vector2(RESOLUTION, RESOLUTION), 0.0, Vector2.ZERO) * to_screen
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if count > 0 else SubViewport.UPDATE_DISABLED
	if count != _count:
		_count = count
		_material.set_shader_parameter(&"light_count", count)
	if not is_equal_approx(LightKit.ambient_luma, _ambient):
		_ambient = LightKit.ambient_luma
		_material.set_shader_parameter(&"ambient", _ambient)


## 從場景裡的燈（場景燈、敵人的光、擺設的燈）與朝某個方向照的燈（槍燈）挑出對畫面影響最大的幾盞。
func _choose_lights(to_screen: Transform2D, screen: Vector2) -> void:
	for index in MAX_LIGHTS:
		_chosen[index] = null
		_scores[index] = 0.0
	var centre := screen * 0.5
	var reach_limit := centre.length()
	var pixel_scale := to_screen.get_scale().y
	for group: StringName in [LightKit.SCENE_LIGHTS, LightKit.AIMED_LIGHTS]:
		for node: Node in get_tree().get_nodes_in_group(group):
			var light := node as PointLight2D
			if light == null or not light.enabled or not light.is_visible_in_tree() or _chosen.has(light) or light.get_meta(SKIP_LIGHT_META, false):
				continue
			var reach := float(light.get_meta(LightKit.META_REACH, 0.0))
			var radius := (reach if reach > 0.0 else light.texture_scale * LightKit.TEXTURE_SIZE * 0.5) * pixel_scale
			var at := to_screen * light.global_position
			# 整個光池都在畫面外的燈不佔名額。
			if at.x < -radius or at.y < -radius or at.x > screen.x + radius or at.y > screen.y + radius:
				continue
			# 光池大、離畫面中心近、亮的燈優先：擺設上的小燈不該把頭頂的主燈擠掉。
			_offer(light, maxf(light.energy, 0.3) * radius * clampf(1.0 - at.distance_to(centre) / (radius + reach_limit), 0.0, 1.0))


## 把一盞燈放進依分數排序的前幾名。
func _offer(light: PointLight2D, score: float) -> void:
	for index in _limit:
		if score > _scores[index]:
			for shift in range(_limit - 1, index, -1):
				_chosen[shift] = _chosen[shift - 1]
				_scores[shift] = _scores[shift - 1]
			_chosen[index] = light
			_scores[index] = score
			return


## 讓會投影的東西出現在輪廓圖裡：它自己、它的上層節點與它底下的身體都要在 CASTER_LAYER 上。
## 角色的零件可能在生成之後才換（換外觀、換武器），所以定期重看一次；子節點數沒變的就不重做。
func _flag_casters(centre: Vector2) -> void:
	var people: Array[Node2D] = []
	for node: Node in get_tree().get_nodes_in_group(CASTER_GROUP):
		var caster := node as CanvasItem
		if caster == null:
			continue
		if caster is CollisionObject2D:
			people.append(caster as Node2D)
		var id := caster.get_instance_id()
		var count := _descendant_count(caster)
		if _flagged.get(id, -1) == count:
			continue
		_flagged[id] = count
		var parent := caster.get_parent()
		while parent != null:
			if parent is CanvasItem:
				(parent as CanvasItem).visibility_layer |= CASTER_LAYER
			parent = parent.get_parent()
		_flag_branch(caster)
	if people.size() > MAX_PEOPLE:
		_keep_nearest(people, centre)
	elif _crowded:
		for person in people:
			person.visibility_layer |= CASTER_LAYER
	_crowded = people.size() > MAX_PEOPLE
	if _flagged.size() > 256:
		# 離開關卡的角色不留紀錄。
		for id: int in _flagged.keys():
			if not is_instance_id_valid(id):
				_flagged.erase(id)


## 只留最近的幾個人在輪廓圖裡。拿掉最上層的標記，底下的零件就整個人都不畫。
func _keep_nearest(people: Array[Node2D], centre: Vector2) -> void:
	var gaps: Dictionary[Node2D, float] = {}
	for person in people:
		gaps[person] = person.global_position.distance_to(centre) - (KEEP_BIAS if person.visibility_layer & CASTER_LAYER else 0.0)
	people.sort_custom(func(a: Node2D, b: Node2D) -> bool: return gaps[a] < gaps[b])
	for index in people.size():
		if index < MAX_PEOPLE:
			people[index].visibility_layer |= CASTER_LAYER
		else:
			people[index].visibility_layer &= ~CASTER_LAYER


func _flag_branch(item: CanvasItem) -> void:
	item.visibility_layer |= CASTER_LAYER
	for child: Node in item.get_children():
		var branch := child as CanvasItem
		if branch == null or branch is ContactShadow or branch is LightShaft or branch is WorldPrompt or branch is Control or branch is GPUParticles2D \
				or branch is CPUParticles2D or branch.is_in_group(SKIPPED_GROUP):
			continue
		_flag_branch(branch)


static func _descendant_count(node: Node) -> int:
	var total := node.get_child_count()
	for child: Node in node.get_children():
		total += _descendant_count(child)
	return total
