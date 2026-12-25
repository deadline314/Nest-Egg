class_name Breakable
extends StaticBody2D
## 可破壞物件（木箱、油桶、玻璃牆）：擋路也擋敵人的子彈，被玩家的子彈、近戰或爆炸打破。
## 外觀、血量、爆炸與掉落都由 BreakableData 決定。破壞後節點保留但停用（狀態才能存進檢查點），原地畫殘骸。
## 每一件都有同一組記號（裂縫、腳邊的碎屑、缺角的輪廓，見 BreakableLook），損壞分階段（BG-83）。
## 牆用所在位置的地形材質畫（和周圍的牆接得起來），中間一塊「補過」的區域：補法依材質（breakable_patches.json），
## 接到天花板或兩側的牆時畫接縫；任意寬高都可以（BG-85）。
## 原點在底邊中點。

## 破壞後發出，關卡負責生成掉落物。
signal broken(breakable: Breakable)

const FLASH_TIME := 0.12
## 爆炸比破壞慢一點點，連鎖的油桶才會一個接一個炸。
const EXPLOSION_DELAY := 0.12
const HURTBOX_PADDING := 4.0
const PROMPT_RADIUS := 72.0
const SweepWarning := preload("res://game/props/sweep_warning.gd")
const PATCHES_PATH := "res://data/environment/breakable_patches.json"
const BOARDS_PATH := "res://data/environment/wood_boards.json"
## 圖上的像素：兩個痕跡至少隔多遠；整塊打斷、刀口是照多寬的板子畫的；每一種離板子兩頭多遠。
const SCAR_APART := 22.0
const SNAPS_BELOW := 0.4
const SNAP_WIDE := 42.0
const CUT_WIDE := 36.0
const BOARD_END := {0: 14.0, PropImpact.BLADE: 44.0, PropImpact.SNAPPED: 34.0, PropImpact.OLD_CRACK: 32.0}

var data: BreakableData
## 所在格（腳底那格），狀態 key 與掉落亂數的種子。
var cell := Vector2i.ZERO
var is_broken := false
var size_px := Vector2(32, 32)
var health: HealthComponent
var hurtbox: Hurtbox
const WOOD_CHIP := Color("7d5c40")
const WALL_SCAR_ROWS := {&"concrete": 2, &"brick": 3, &"tile": 4}  ## 傷痕圖上的第幾組
const WALL_SCAR_TONE := Color(0.62, 0.62, 0.65)  ## 牆在暗處，斷面只比牆亮一點
## 外觀對應的命中材質。
const MATERIAL_BY_LOOK := {BreakableData.Look.CRATE: &"wood", BreakableData.Look.BARREL: &"metal", BreakableData.Look.GLASS: &"glass", BreakableData.Look.WALL: &"concrete"}

var _flash := 0.0
var _shape_node: CollisionShape2D
var _rim: _Rim
var _prompt: WorldPrompt
## 目前的外觀（記號與損壞階段）；破掉後換成殘骸。
var _look: BreakableLook
var _body_art: Sprite2D
var _body_id: StringName
## 打在本體圖上的痕跡（和擺設同一套，PropImpact）。
var _scars: Array[Vector4] = []  ## 有圖的見 PropImpact._marks；裂縫牆見 _draw_wall_scars
var _snapped_at := -PropImpact.SNAP_AGAIN
var _sweep_finished := false
## 牆所在位置的地形材質與本體貼圖（畫的時候要留著參考，BG-32）、補法、和周圍接在哪裡、碎屑與碎塊的顏色。
var _material: TerrainMaterialData
var _material_texture: Texture2D
var _patch: Dictionary = {}
var _joins: Dictionary = {}
var _base_color := Color(0.3, 0.34, 0.4)
static var _patches: Dictionary = {}
static var _boards: Dictionary = {}
static var _average_colors: Dictionary = {}
static var _scar_materials: Dictionary[BreakableData.Look, ShaderMaterial] = {}


func configure(p_data: BreakableData, p_cell: Vector2i, tile_size: int) -> void:
	data = p_data
	cell = p_cell
	size_px = Vector2(data.size_tiles) * tile_size


func _ready() -> void:
	if data == null:
		push_error("[Breakable] 未指定 BreakableData，已移除。")
		queue_free()
		return
	collision_layer = Layers.WORLD
	collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = size_px
	_shape_node = CollisionShape2D.new()
	_shape_node.shape = shape
	_shape_node.position = Vector2(0, -size_px.y * 0.5)
	add_child(_shape_node)
	# 牆是臨時砌起來的隔牆，由砌塊畫出來（不用平鋪貼圖），損壞時才能一塊塊缺掉。
	if data.look != BreakableData.Look.WALL:
		_body_id = FixtureArt.breakable_body(data.look)
		if _body_id != &"":
			_body_art = FixtureArt.attach(self, _body_id, Vector2(-size_px.x * 0.5, -size_px.y), size_px)
			_mark_as_breakable()
	_base_color = data.color
	if _is_wall():
		_resolve_surroundings()
	_look = _build_look(0)

	health = HealthComponent.new()
	add_child(health)
	health.setup(data.max_health, 0.0)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	hurtbox = Hurtbox.new()
	add_child(hurtbox)
	hurtbox.setup(Combat.Team.ENEMY, health, size_px + Vector2.ONE * HURTBOX_PADDING, Vector2(0, -size_px.y * 0.5))
	hurtbox.hit_material = MATERIAL_BY_LOOK.get(data.look, &"")

	_rim = _Rim.new()
	_rim.owner_breakable = self
	add_child(_rim)
	LightKit.mark_emissive(_rim)
	if not data.hint.is_empty():
		_prompt = WorldPrompt.new()
		_prompt.text = data.hint_for(Story.language)
		_prompt.once = data.hint
		_prompt.radius = PROMPT_RADIUS
		_prompt.offset = Vector2(0, -size_px.y - 10.0)
		add_child(_prompt)
	add_to_group(WorldState.GROUP)
	if not data.sweep_result.is_empty():
		hurtbox.enabled = false
		if not data.sweep_preview.is_empty():
			var warning := SweepWarning.new()
			warning.name = &"SweepWarning"
			warning.scene_id = data.sweep_preview
			warning.size = size_px
			add_child(warning)
		GameState.flag_changed.connect(_on_sweep_committed)
		_on_sweep_committed(data.sweep_result, GameState.get_flag(data.sweep_result, false))


func _on_sweep_committed(id: StringName, value: Variant) -> void:
	if id != data.sweep_result or value != true or _sweep_finished:
		return
	_sweep_finished = true
	restore_state(true)
	if _body_art != null:
		_body_art.hide()
	_rim.hide()
	# 箱子站過的地方留下壓痕和碎屑。
	show()
	queue_redraw()


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		queue_redraw()


## 子彈撞上本體時由 Projectile 呼叫；回傳 Hurtbox.Result（敵方子彈會被忽略但仍被擋下）。
func hit_by_projectile(info: DamageInfo) -> int:
	return hurtbox.receive(info) if not is_broken else Hurtbox.Result.IGNORED


## 破壞時的掉落：回傳 { "resource": WeaponData/ConsumableData 或 null, "health": bool }。
## 以位置為種子，所以從檢查點重生後同一個箱子掉的東西一樣。
func roll_drop() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s@%d,%d" % [data.id, cell.x, cell.y])
	var result := {"resource": null, "health": false}
	if not data.drops.is_empty() and rng.randf() < data.drop_chance:
		result["resource"] = data.drops[rng.randi() % data.drops.size()]
	elif rng.randf() < data.health_drop_chance:
		result["health"] = true
	return result


func world_center() -> Vector2:
	return global_position + Vector2(0, -size_px.y * 0.5)


## 完好的時候就有一道舊裂痕，看得出打得破。
func _mark_as_breakable() -> void:
	if _body_art == null or not is_player_breakable():
		return
	_body_art.material = _scar_material(data.look, _body_art.texture.get_width() / size_px.x)
	var spot := hash(cell)
	_add_scar(Vector2(0.3 + 0.4 * float(spot % 97) / 97.0, 0.35 + 0.3 * float(spot % 61) / 61.0), PropImpact.OLD_CRACK)


## 打在哪裡就留在哪裡：子彈從旁邊來，落點往裡面移一段；不知道打在哪裡的（爆炸）不留。
func _scar_from(info: DamageInfo) -> void:
	if not info.contact_point.is_finite() or (_body_art == null and not _is_wall()):
		return
	var style := 0 if info.is_projectile else PropImpact.BLADE
	# 快破的時候一塊木板斷掉；近距離的霰彈每一發都斷一塊。
	if info.point_blank or (style == 0 and health.ratio() < SNAPS_BELOW and data.look == BreakableData.Look.CRATE):
		if Time.get_ticks_msec() - _snapped_at < PropImpact.SNAP_AGAIN:
			return
		_snapped_at = Time.get_ticks_msec()
		style = PropImpact.SNAPPED
	var uv := (to_local(info.contact_point) + Vector2(size_px.x * 0.5, size_px.y)) / size_px
	var inward := randf_range(0.12, 0.6)
	_add_scar(Vector2(inward if uv.x < 0.5 else 1.0 - inward, clampf(uv.y + randf_range(-0.04, 0.04), 0.12, 0.9)), style)


## how：0 彈孔，或 PropImpact 的 BLADE、SNAPPED、OLD_CRACK（後兩種只有木頭有）。
func _add_scar(uv: Vector2, how := 0) -> void:
	if _scars.size() >= PropImpact.MARKS_MAX:
		return
	if _is_wall():
		_scars.append(Vector4(uv.x, uv.y, randf(), how))
		return
	var kind: StringName = MATERIAL_BY_LOOK.get(data.look, &"wood")
	var size := float(PropImpact.spec(kind).get("hole", 2.0))
	if kind == &"wood":
		_scars.append(_on_board(uv, size, how))
	else:
		size *= 1.0 if health == null else lerpf(1.45, 1.0, health.ratio())  # 越破，再打的洞越大
		_scars.append(Vector4(uv.x, uv.y, size, PropImpact.SCARS.find(kind) + (PropImpact.BLADE if how == PropImpact.BLADE and kind != &"glass" else 0)))
	PropNode.paint_marks(_body_art, _scars)


## 落在離得最近的那塊木板上，順著它的紋路：小洞離板邊一點，整塊打斷和刀口對準板子的中線、大小照板子多寬。
func _on_board(uv: Vector2, size: float, how: int) -> Vector4:
	var style := PropImpact.SCARS.find(&"wood") + how
	var sheet := _boards_of(_body_id)
	var full := Vector2(sheet["size"][0], sheet["size"][1]) if sheet.has("size") else _body_art.texture.get_size()
	var at := uv * full
	var best := {}
	var gap := INF
	for board: Dictionary in sheet.get("boards", []):
		var line: Array = board["line"]
		var from := Vector2(line[0], line[1])
		var to := Vector2(line[2], line[3])
		var away := maxf(at.distance_to(Geometry2D.get_closest_point_to_segment(at, from, to)) - float(board["wide"]) * 0.5, 0.0)
		if away <= gap:  # 一樣近的取後面那塊：它釘在前面
			gap = away
			best = {"from": from, "to": to, "wide": float(board["wide"])}
	if best.is_empty():
		return Vector4(uv.x, uv.y, size, style)
	var wide: float = best["wide"]
	var along: Vector2 = (best["to"] - best["from"]).normalized()
	var length: float = best["from"].distance_to(best["to"])
	var margin := minf(BOARD_END[how], length * 0.5)
	var spot := clampf((at - best["from"]).dot(along), margin, length - margin)
	var aside := clampf((at - best["from"]).dot(along.orthogonal()), 8.0 - wide * 0.5, wide * 0.5 - 8.0) if how == 0 or how == PropImpact.OLD_CRACK else 0.0
	var point := Vector2.ZERO
	# 旁邊已經有一個、或那裡本來就缺角：沿著同一塊板子挪開。
	for step: float in [0.0, 1.0, -1.0, 2.0, -2.0, 3.0, -3.0]:
		var moved := clampf(spot + step * SCAR_APART, margin, length - margin)
		point = best["from"] + along * moved + along.orthogonal() * aside
		if _free_for_scar(point, full):
			break
	if how == PropImpact.SNAPPED:
		size *= wide / SNAP_WIDE
	elif how == PropImpact.BLADE:
		size *= minf(1.0, wide / CUT_WIDE)
	return Vector4(point.x / full.x, point.y / full.y, size, style + wrapf(along.angle() / TAU, -0.2499, 0.2501))


func _free_for_scar(point: Vector2, full: Vector2) -> bool:
	for box: Array in _boards_of(_body_id).get("keep_off", []):
		if Rect2(box[0], box[1], box[2] - box[0], box[3] - box[1]).has_point(point):
			return false
	return _scars.all(func(scar: Vector4) -> bool: return (Vector2(scar.x, scar.y) * full).distance_to(point) >= SCAR_APART)


## 這種外觀釘了哪幾塊木板（wood_boards.json）；沒寫的當成整片是同一塊。
static func _boards_of(id: StringName) -> Dictionary:
	if _boards.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BOARDS_PATH))
		_boards = parsed if parsed is Dictionary else {"": ""}
		if _boards.size() < 2:
			push_error("[Breakable] 讀不到 %s，木箱的洞改成不分木板" % BOARDS_PATH)
	return _boards.get(String(id), {})


## 只用共用著色器的痕跡那一段，不另外處理外框和顏色；每一種外觀共用一份。
static func _scar_material(look: BreakableData.Look, density: float) -> ShaderMaterial:
	if not _scar_materials.has(look):
		var material := ShaderMaterial.new()
		material.shader = PropNode.BLEND_SHADER
		material.set_shader_parameter(&"density", density)
		material.set_shader_parameter(&"wood_marks", PropNode.WOOD_MARKS)
		var map := str(_boards_of(FixtureArt.breakable_body(look)).get("map", ""))
		if not map.is_empty():
			material.set_shader_parameter(&"boards", RigLibrary.optional_texture(map))
			if RigLibrary.optional_texture(map) == null:
				push_error("[Breakable] 讀不到 %s，木箱的裂痕可能跨到隔壁那塊木板" % map)
		if look == BreakableData.Look.GLASS:
			material.set_shader_parameter(&"glass", Vector4(0.0, 0.0, 1.0, 1.0))
		_scar_materials[look] = material
	return _scar_materials[look]


func _on_damaged(info: DamageInfo) -> void:
	_flash = FLASH_TIME
	_scar_from(info)
	FixtureArt.damage(_body_art, _body_id, health.ratio(), size_px)
	Fx.impact(world_center(), Vector2.UP, data.color.lightened(0.3), 4)
	Sfx.play(&"hit", -8.0)
	# 每一下都掉一點碎屑；跨過損壞階段時裂縫變長、多分岔、快破時缺塊透光。
	var stage := BreakableLook.stage_for(health.ratio())
	if _look == null or stage != _look.stage:
		_look = _build_look(stage)
		_rim.queue_redraw()
	_throw_debris(3, 60.0)
	queue_redraw()


func _on_died(_info: DamageInfo) -> void:
	if is_broken:
		return
	is_broken = true
	_shatter.call_deferred()


## 破壞：停用碰撞、播放效果、爆炸、通知關卡生成掉落物。
func _shatter() -> void:
	if not is_inside_tree():
		return
	var center := world_center()
	var big := data.look == BreakableData.Look.GLASS
	Fx.burst(center, Palette.CYAN if big else data.color.lightened(0.2), 22 if big else 14, 150.0, 0.5)
	Fx.impact(center, Vector2.UP, data.color.lightened(0.3), 8)
	Feel.play(&"breakable_break")
	Sfx.play(&"glass_break" if big else &"crate_break", -2.0)
	EventBus.world_noise.emit(global_position, 0.8)  # 東西碎掉的聲響：附近的人會轉頭看（NE-240）
	FixtureArt.rubble(self, _body_id, size_px)
	_throw_debris(14 if _is_wall() else 9, 130.0)
	if not Settings.get_reduce_ui_motion():
		# 牆後的空間露出來：揚起一陣慢慢散開的灰。
		Fx.burst(center, _base_color.lightened(0.15), 8, 36.0, 0.9)
	_disable()
	broken.emit(self)
	if data.is_explosive():
		await get_tree().create_timer(EXPLOSION_DELAY, false).timeout
		if is_inside_tree():
			_explode(center)


## 同時傷害敵人（玩家陣營的爆炸）與玩家（敵人陣營的爆炸）。
func _explode(center: Vector2) -> void:
	Fx.explosion(center, data.explosion_radius, data.explosion_damage, Combat.Team.PLAYER, data.explosion_source_id, Palette.WARNING)
	Fx.explosion(center, data.explosion_radius, data.explosion_damage, Combat.Team.ENEMY, data.explosion_source_id, Palette.WARNING)
	Fx.spill_fire(center, data.explosion_radius)


func _disable() -> void:
	# 節點留著畫殘骸（參差的斷面與碎石），不再擋路、不再受傷。
	_look = BreakableLook.remains(size_px, _is_wall(), cell, _joins)
	if _body_art != null:
		_body_art.hide()
	_rim.queue_redraw()
	queue_redraw()
	set_process(false)
	_shape_node.set_deferred(&"disabled", true)
	hurtbox.enabled = false
	if _prompt != null:
		_prompt.enabled = false


# ---------------------------------------------------------------------------
# 檢查點狀態（WorldState）
# ---------------------------------------------------------------------------

func state_key() -> String:
	return "breakable@%d,%d" % [cell.x, cell.y]


func capture_state() -> Variant:
	return is_broken


## 還原成已破壞：不播放效果、不爆炸、不掉落（掉落物是一次性的，重生後不再出現）。
func restore_state(state: Variant) -> void:
	if state == true and not is_broken:
		is_broken = true
		health.kill(DamageInfo.create(0, Combat.Team.PLAYER, &"restore"))
		_disable()


# ---------------------------------------------------------------------------
# 外觀
# ---------------------------------------------------------------------------

func _draw() -> void:
	if data == null:
		return
	var rect := Rect2(Vector2(-size_px.x * 0.5, -size_px.y), size_px)
	if _sweep_finished:
		_draw_swept_floor(rect)
		return
	if is_broken:
		_draw_stub()
		_draw_crumbs()
		return
	match data.look:
		BreakableData.Look.CRATE:
			if _body_art == null:
				_draw_crate(rect)
		BreakableData.Look.BARREL:
			if _body_art == null:
				_draw_barrel(rect)
		BreakableData.Look.GLASS:
			if _body_art == null:
				_draw_glass(rect)
		BreakableData.Look.WALL:
			_draw_wall_body(rect)
	# 清掃帶抹掉的掩體玩家打不破：不帶「可以破壞」的記號（BG-87）。
	if is_player_breakable():
		_draw_marks()
	if _flash > 0.0 and _body_art == null:  # 有圖的已經有裂痕和碎屑，不整塊閃白
		draw_rect(rect, Color(1, 1, 1, 0.55 * _flash / FLASH_TIME))


func _is_wall() -> bool:
	return data != null and data.look == BreakableData.Look.WALL


## 玩家打得破嗎：清掃帶抹掉的掩體（sweep_result）只由劇情抹掉，子彈打不壞。
func is_player_breakable() -> bool:
	return data != null and data.sweep_result.is_empty()


## 記號是否齊全（自動檢查用）：{crack, crumbs, chips}；玩家打不破的一律沒有。
func cue_marks() -> Dictionary:
	if _look == null or is_broken or not is_player_breakable():
		return {"crack": false, "crumbs": false, "chips": false}
	return _look.marks()


## 碎塊飛出（共用的碎塊池）；「減少動態」時不飛，結果直接由殘骸表現。
func _throw_debris(count: int, speed: float) -> void:
	if Settings.get_reduce_ui_motion() or not is_inside_tree():
		return
	var pool := DebrisPool.near(self)
	if pool == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell) + Time.get_ticks_msec()
	var base := _debris_color()
	var look := DebrisPool.look_of(MATERIAL_BY_LOOK.get(data.look, &""))
	for i in count:
		var at := global_position + Vector2(rng.randf_range(-0.5, 0.5) * size_px.x, -rng.randf_range(0.25, 0.95) * size_px.y)
		var velocity := Vector2(rng.randf_range(-1.0, 1.0) * speed, -rng.randf_range(0.4, 1.0) * speed)
		pool.spawn(at, velocity, global_position.y, rng.randf_range(1.5, 3.5) if _is_wall() else rng.randf_range(1.2, 2.6),
			base.lightened(rng.randf_range(-0.1, 0.2)), look)


func _build_look(stage: int) -> BreakableLook:
	return BreakableLook.build(size_px, _is_wall(), cell, stage, _joins, str(_patch.get("edge", "ragged")), int(_patch.get("fasteners", 0)),
		str(_patch.get("behind", "rebar")), int(_patch.get("smears", 0)))


## 牆的周圍：所在位置的地形材質（沒有地形或材質時退回空心磚）、補法、和天花板與左右的牆接在哪裡。
func _resolve_surroundings() -> void:
	var terrain := get_tree().get_first_node_in_group(&"terrain") as Terrain if is_inside_tree() else null
	if terrain == null:
		return
	var tile := size_px.x / maxf(1.0, float(data.size_tiles.x))
	var columns := data.size_tiles.x
	var rows := data.size_tiles.y
	var top_cell := Vector2i(cell.x - columns / 2, cell.y - rows + 1)
	var ceiling := true
	for x in columns:
		ceiling = ceiling and terrain.is_solid_cell(Vector2i(top_cell.x + x, top_cell.y - 1))
	var left := false
	var right := false
	for y in rows:
		left = left or terrain.is_solid_cell(Vector2i(top_cell.x - 1, top_cell.y + y))
		right = right or terrain.is_solid_cell(Vector2i(top_cell.x + columns, top_cell.y + y))
	_joins = {"ceiling": ceiling, "left": left, "right": right}
	if data.own_color:
		return
	# 材質取牆旁邊的地形（貼著牆的那一側、或天花板），都沒有時取這一欄區段的材質。
	var probe := world_center()
	if left:
		probe = global_position + Vector2(-size_px.x * 0.5 - tile * 0.5, -size_px.y * 0.5)
	elif right:
		probe = global_position + Vector2(size_px.x * 0.5 + tile * 0.5, -size_px.y * 0.5)
	elif ceiling:
		probe = global_position + Vector2(0.0, -size_px.y - tile * 0.5)
	_material = terrain.material_at(probe)
	_material_texture = terrain.body_texture(_material)
	if _material_texture == null:
		_material = null
		return
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_patch = _patch_style(_material.id)
	_base_color = _average_color(_material.body, _material_texture)


static func _patch_style(material_id: StringName) -> Dictionary:
	if _patches.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATCHES_PATH)) if FileAccess.file_exists(PATCHES_PATH) else null
		if not raw is Dictionary:
			push_error("[Breakable] 讀不到補法資料：%s，牆的補板用水泥。" % PATCHES_PATH)
			raw = {}
		_patches = raw
	var styles: Dictionary = _patches.get("styles", {})
	var name := str((_patches.get("materials", {}) as Dictionary).get(String(material_id), _patches.get("default", "cement")))
	if not styles.has(name):
		push_error("[Breakable] %s 沒有補法「%s」（材質 %s），用水泥。" % [PATCHES_PATH, name, material_id])
		return {"tint": [0.86, 0.86, 0.84], "mix": 0.45, "seam": [0.16, 0.15, 0.14], "edge": "ragged", "fasteners": 0}
	return styles[name]


## 材質貼圖的平均顏色（碎屑、碎塊、斷面用）；每張貼圖只算一次。
static func _average_color(path: String, texture: Texture2D) -> Color:
	if _average_colors.has(path):
		return _average_colors[path]
	var source := (texture as CanvasTexture).diffuse_texture if texture is CanvasTexture else texture
	var color := Color(0.3, 0.34, 0.4)
	if source != null:
		var image := source.get_image()
		if image != null:
			image = image.duplicate()
			if image.is_compressed():
				image.decompress()
			image.resize(1, 1, Image.INTERPOLATE_BILINEAR)
			color = image.get_pixel(0, 0)
	_average_colors[path] = color
	return color


## 牆的本體：地形材質（和周圍的地形同一張貼圖、對齊同一個格線），沒有材質時是空心磚；
## 露在外面的左緣一條亮邊、右緣一條暗邊（牆有厚度）；接天花板、接左右牆的地方一條接縫；中間補過的一塊。
func _draw_wall_body(rect: Rect2) -> void:
	if _material_texture == null:
		draw_rect(rect, data.color.darkened(0.55))
		_draw_blocks()
	else:
		draw_texture_rect_region(_material_texture, rect, _world_region(rect))
	var seam := Color(0.02, 0.02, 0.03, 0.85)
	if not _joins.get("left", false):
		draw_line(rect.position + Vector2(0.3, 0.0), Vector2(rect.position.x + 0.3, rect.end.y), Color(_base_color.lightened(0.4), 0.7), 0.6)
	else:
		draw_line(rect.position, Vector2(rect.position.x, rect.end.y), seam, 0.6)
	if not _joins.get("right", false):
		draw_rect(Rect2(rect.end.x - 1.2, rect.position.y, 1.2, rect.size.y), Color(0, 0, 0, 0.35))
	else:
		draw_line(Vector2(rect.end.x, rect.position.y), rect.end, seam, 0.6)
	if _joins.get("ceiling", false):
		draw_line(rect.position, Vector2(rect.end.x, rect.position.y), seam, 0.8)
		draw_rect(Rect2(rect.position + Vector2(0.0, 0.8), Vector2(rect.size.x, 2.0)), Color(0, 0, 0, 0.22))
	_draw_patch()
	_draw_wall_scars(rect)


## 裂縫牆的傷痕和擺設用同一張圖：磚、磁磚、水泥各不相同；z 是挑哪一張、w 是怎麼打的（見 _add_scar）。
func _draw_wall_scars(rect: Rect2) -> void:
	var row: int = WALL_SCAR_ROWS.get(HitFeedback.material_of(_material.id) if _material != null else &"concrete", -1)
	if row < 0:
		return
	var frame := PropNode.WOOD_MARKS.get_size() / Vector2(4.0, 18.0)
	for scar in _scars:
		var how := int(scar.w)
		var which := int(scar.z * 3.99) if how == 0 else (6 if how == PropImpact.BLADE else 4) + int(scar.z * 1.99)
		var size := frame / 8.0
		var at := Vector2(clampf(rect.position.x + scar.x * rect.size.x, rect.position.x + size.x * 0.5, rect.end.x - size.x * 0.5), rect.position.y + scar.y * rect.size.y)
		draw_texture_rect_region(PropNode.WOOD_MARKS, Rect2(at - size * 0.5, size), Rect2(Vector2(which % 4, row * 3 + which / 4) * frame, frame), WALL_SCAR_TONE)


## 補過的一塊：補法的底色上透出舊牆的材質（新舊色差），外緣依補法畫：水泥是不規則的暗縫、焊補板是一圈焊珠加四角的鉚釘、石膏板是淡色的膠帶邊。
func _draw_patch() -> void:
	if _look == null or _look.patch.size() < 3:
		return
	var tint_raw: Array = _patch.get("tint", [0.86, 0.86, 0.84])
	var tint := Color(float(tint_raw[0]), float(tint_raw[1]), float(tint_raw[2]))
	if _material_texture == null:
		tint = data.color.lightened(0.12)  # 自己有顏色的牆（空心磚）：補的水泥只比牆新一點，不是一張米色的紙（BG-154）
	var mix := float(_patch.get("mix", 0.45))
	var seam_raw: Array = _patch.get("seam", [0.16, 0.15, 0.14])
	var seam := Color(float(seam_raw[0]), float(seam_raw[1]), float(seam_raw[2]))
	# 補上去的那一塊比舊牆新、亮：先鋪補法的底色，再讓舊牆的材質透出來一些（同一面牆、同一個格線）。
	draw_colored_polygon(_look.patch, tint)
	if _material_texture != null:
		_fill(_look.patch, Color(1, 1, 1, mix))
	var outline := _look.patch + PackedVector2Array([_look.patch[0]])
	match str(_patch.get("edge", "ragged")):
		"bead":
			# 焊珠：一道連續的焊縫，上面一顆顆緊挨的亮點（不是虛線框）；高的補板裡橫向焊縫也一樣。
			var seams: Array[PackedVector2Array] = [outline]
			seams.append_array(_look.welds)
			for line: PackedVector2Array in seams:
				draw_polyline(line, seam, 1.1)
				for i in range(1, line.size()):
					var a := line[i - 1]
					var b := line[i]
					var count := maxi(2, int(a.distance_to(b) / 0.9))
					for k in count:
						draw_circle(a.lerp(b, (k + 0.5) / count), 0.42, seam.lightened(0.38))
		"tape":
			draw_polyline(outline, Color(seam, 0.9), 1.4)
			draw_polyline(outline, Color(seam.lightened(0.25), 0.8), 0.5)
		_:
			draw_polyline(outline, Color(seam, 0.9), 0.6)
	# 抹痕：同一道弧畫一亮一暗，像抹刀推過的痕跡。
	for smear in _look.smears:
		draw_polyline(smear, Color(tint.lightened(0.18), 0.45), 0.6)
		var shadow := PackedVector2Array()
		for point in smear:
			shadow.append(point + Vector2(0.4, 0.45))
		draw_polyline(shadow, Color(tint.darkened(0.25), 0.3), 0.35)
	for fastener in _look.fasteners:
		draw_circle(fastener, 0.75, seam)
		draw_circle(fastener + Vector2(-0.2, -0.2), 0.35, seam.lightened(0.5))


## 用牆的材質（或沒有材質時的顏色）乘上 modulate 填一個多邊形；貼圖座標對齊世界，和周圍的地形接得起來。
func _fill(polygon: PackedVector2Array, modulate_color: Color) -> void:
	if _material_texture == null:
		draw_colored_polygon(polygon, data.color * modulate_color)
		return
	var uvs := PackedVector2Array()
	var scale := _material.effective_body_scale()
	var texel := _material_texture.get_size()
	for point in polygon:
		uvs.append((global_position + point) * scale / texel)
	draw_colored_polygon(polygon, modulate_color, uvs, _material_texture)


func _world_region(rect: Rect2) -> Rect2:
	var scale := _material.effective_body_scale()
	return Rect2((global_position + rect.position) * scale, rect.size * scale)


## 沒有地形材質時的空心磚：灰縫在底、每塊左上亮邊、右下暗邊。
func _draw_blocks() -> void:
	if _look == null:
		return
	var base := data.color
	for block: Dictionary in _look.blocks:
		var rect: Rect2 = (block["rect"] as Rect2).grow(-0.35)
		var face := _shade(base, float(block["shade"]))
		draw_rect(rect, face)
		draw_line(rect.position, Vector2(rect.end.x, rect.position.y), face.lightened(0.22), 0.6)
		draw_line(Vector2(rect.end.x, rect.position.y), rect.end, face.darkened(0.35), 0.6)
		draw_line(Vector2(rect.position.x, rect.end.y), rect.end, face.darkened(0.35), 0.6)


## 打破後的牆：參差的斷面（地上一截，接天花板的牆上面也垂下一截），用牆的材質畫，斷開的那一緣一條較亮的線（新斷面）。
## 箱子被清走以後的地面：擋住灰塵的那一塊顏色比較深，兩側有拖過的刮痕和幾片碎木。
func _draw_swept_floor(rect: Rect2) -> void:
	draw_texture_rect(LightKit.soft_texture(), Rect2(rect.position.x - 3.0, rect.end.y - 1.6, rect.size.x + 6.0, 3.4), false, Color(0.02, 0.02, 0.03, 0.6))
	for i in 6:
		var x := rect.position.x + rect.size.x * fposmod(0.13 + i * 0.618, 1.0)
		var size := 1.2 + float(i % 3) * 0.7
		var tilt := 0.35 * (1.0 if i % 2 == 0 else -1.0)
		draw_line(Vector2(x, rect.end.y - 0.7), Vector2(x + size * 1.6, rect.end.y - 0.7 - tilt), data.color.darkened(0.15 + 0.1 * float(i % 3)), 1.0)


func _draw_stub() -> void:
	if _look == null:
		return
	for piece in [_look.stub, _look.stub_top]:
		var polygon: PackedVector2Array = piece
		if polygon.size() < 3:
			continue
		_fill(polygon, _base_color.darkened(0.08))
		var edge := polygon.slice(2)
		draw_polyline(edge, _base_color.lightened(0.3), 0.6)


static func _shade(base: Color, amount: float) -> Color:
	return base.lightened(amount) if amount >= 0.0 else base.darkened(-amount)


## 三個記號：缺角（露出後面的暗處）、裂縫（細的暗線，主縫從粗到細，一側一條很淡的亮邊是斷開的邊緣受光）、
## 快破時掉下的小塊，與腳邊的碎屑。
func _draw_marks() -> void:
	if _look == null:
		return
	if _body_art != null:
		_draw_crumbs()  # 破角與破洞已經畫在圖上，痕跡由著色器畫在輪廓裡，不再疊一層
		return
	var glass := data.look == BreakableData.Look.GLASS
	var dark := Color(0.03, 0.03, 0.05, 0.92) if not glass else Color(1, 1, 1, 0.7)
	var bevel := Color(_base_color.lightened(0.45), 0.55) if not glass else Color(1, 1, 1, 0.0)
	for chip in _look.chips:
		draw_colored_polygon(chip, Color(0.02, 0.02, 0.03, 0.9))
	for i in _look.cracks.size():
		var line: PackedVector2Array = _look.cracks[i]
		var widths: Vector2 = _look.crack_widths[i] if i < _look.crack_widths.size() else Vector2(0.4, 0.3)
		for k in range(1, line.size()):
			var t := float(k - 1) / maxf(1.0, float(line.size() - 2))
			var w := lerpf(widths.x, widths.y, t)
			draw_line(line[k - 1] + Vector2(0.35, 0.35), line[k] + Vector2(0.35, 0.35), bevel, maxf(0.3, w * 0.6))
			draw_line(line[k - 1], line[k], dark, w)
	# 掉塊：後面的暗處、穿過洞的結構（鋼筋是鏽色、加強肋與龍骨是鋼灰、木條是淺木色）、邊緣一圈較亮的新斷面。
	var strut := Color(0.46, 0.27, 0.16) if _look.behind == "rebar" else (Color(0.62, 0.5, 0.34) if _look.behind == "splinter" else Color(0.42, 0.45, 0.5))
	for hole in _look.holes:
		_fill_star(hole, Color(0.02, 0.02, 0.03, 0.96))
	for line in _look.hole_struts:
		draw_line(line[0], line[1], strut.darkened(0.3), 0.9)
		draw_line(line[0] + Vector2(0, -0.3), line[1] + Vector2(0, -0.3), strut.lightened(0.25), 0.35)
	for hole in _look.holes:
		draw_polyline(hole + PackedVector2Array([hole[0]]), Color(_base_color.lightened(0.4), 0.85), 0.7)
	_draw_crumbs()


## 尖凹相間的掉塊輪廓是以中心為準的星形：從中心畫扇形三角形填滿（一般的多邊形三角化遇到尖角會整塊不畫）。
func _fill_star(polygon: PackedVector2Array, color: Color) -> void:
	var center := Vector2.ZERO
	for point in polygon:
		center += point
	center /= maxf(1.0, float(polygon.size()))
	for i in polygon.size():
		draw_colored_polygon(PackedVector2Array([center, polygon[i], polygon[(i + 1) % polygon.size()]]), color)


func _draw_crumbs() -> void:
	if _look == null:
		return
	var kind := Crumbs.of(MATERIAL_BY_LOOK.get(data.look, &""))
	var base := _debris_color().darkened(0.15)
	for i in _look.crumbs.size():
		var crumb: Dictionary = _look.crumbs[i]
		Crumbs.draw(self, kind, hash(cell) + i * 5, crumb["at"], crumb["size"], _shade(base, float(crumb["shade"])))


## 碎屑的顏色：牆是牆的材質，木頭是斷開的木頭，其他是東西自己的顏色。
func _debris_color() -> Color:
	if _is_wall():
		return _base_color
	return WOOD_CHIP if data.look == BreakableData.Look.CRATE else data.color


func _draw_crate(rect: Rect2) -> void:
	draw_rect(rect, data.color.darkened(0.45))
	draw_rect(rect.grow(-3.0), data.color.darkened(0.2))
	draw_rect(rect, data.color.lightened(0.15), false, 1.0)
	var inner := rect.grow(-3.0)
	draw_line(inner.position, inner.end, data.color.darkened(0.55), 2.0)
	draw_line(Vector2(inner.end.x, inner.position.y), Vector2(inner.position.x, inner.end.y), data.color.darkened(0.55), 2.0)
	for corner in [rect.position + Vector2(3, 3), Vector2(rect.end.x - 3, rect.position.y + 3), Vector2(rect.position.x + 3, rect.end.y - 3), rect.end - Vector2(3, 3)]:
		draw_circle(corner, 1.0, data.color.lightened(0.4))


func _draw_barrel(rect: Rect2) -> void:
	var body := Color(0.55, 0.16, 0.14)
	draw_rect(rect, body.darkened(0.3))
	draw_rect(Rect2(rect.position + Vector2(2, 0), Vector2(rect.size.x * 0.35, rect.size.y)), body)
	draw_rect(rect, Color(0.12, 0.05, 0.05), false, 1.0)
	for fraction in [0.2, 0.8]:
		var y: float = rect.position.y + rect.size.y * fraction
		draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), body.darkened(0.55), 2.0)
	# 易燃標誌：黃底三角。
	var c := rect.get_center()
	var s := minf(rect.size.x, rect.size.y) * 0.22
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s, s * 0.8), c + Vector2(-s, s * 0.8)]), Palette.WARNING.darkened(0.15))
	draw_rect(Rect2(c + Vector2(-0.5, -s * 0.3), Vector2(1, s * 0.7)), Color(0.1, 0.05, 0.02))


func _draw_glass(rect: Rect2) -> void:
	draw_rect(rect, Color(0.25, 0.7, 0.85, 0.16))
	draw_rect(rect, Color(Palette.CYAN, 0.35), false, 1.0)
	var y := rect.position.y + 6.0
	while y < rect.end.y:
		draw_line(Vector2(rect.position.x + 2, y + 6), Vector2(rect.end.x - 2, y), Color(1, 1, 1, 0.10), 1.0)
		y += 18.0


## 自發光的部分：玻璃的亮邊、油桶的危險標記（BG-85 起裂縫不再透光：細的暗縫加碎屑與缺角就讀得出來）。
class _Rim:
	extends Node2D

	var owner_breakable: Breakable

	func _ready() -> void:
		set_process(false)

	func _draw() -> void:
		if owner_breakable == null or owner_breakable.data == null or owner_breakable.is_broken:
			return
		var b := owner_breakable
		var rect := Rect2(Vector2(-b.size_px.x * 0.5, -b.size_px.y), b.size_px)
		match b.data.look:
			BreakableData.Look.GLASS:
				draw_rect(rect, Color(Palette.CYAN, 0.55), false, 1.0)
				draw_line(rect.position + Vector2(2, 2), rect.position + Vector2(2, minf(rect.size.y - 2.0, 14.0)), LightKit.glow(Palette.CYAN, 1.6), 1.0)
			BreakableData.Look.BARREL:
				draw_line(rect.position, Vector2(rect.end.x, rect.position.y), Color(Palette.WARNING, 0.85), 1.0)
				draw_rect(Rect2(rect.get_center() + Vector2(-1, -1), Vector2(2, 2)), LightKit.glow(Palette.DANGER, 1.8))
