class_name Breakable
extends StaticBody2D
## 可破壞物件（木箱、油桶、玻璃牆）：擋路也擋敵人的子彈，被玩家的子彈、近戰或爆炸打破。
## 外觀、血量、爆炸與掉落都由 BreakableData 決定。破壞後節點保留但停用（狀態才能存進檢查點），原地畫殘骸。
## 每一件都有同一組記號（裂縫透光、腳邊的碎屑、缺角的輪廓，見 BreakableLook），損壞分階段（BG-83）。
## 原點在底邊中點。

## 破壞後發出，關卡負責生成掉落物。
signal broken(breakable: Breakable)

const FLASH_TIME := 0.12
## 爆炸比破壞慢一點點，連鎖的油桶才會一個接一個炸。
const EXPLOSION_DELAY := 0.12
const HURTBOX_PADDING := 4.0
const PROMPT_RADIUS := 72.0
const SweepWarning := preload("res://game/props/sweep_warning.gd")

var data: BreakableData
## 所在格（腳底那格），狀態 key 與掉落亂數的種子。
var cell := Vector2i.ZERO
var is_broken := false
var size_px := Vector2(32, 32)
var health: HealthComponent
var hurtbox: Hurtbox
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
var _sweep_finished := false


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
	_look = BreakableLook.build(size_px, _is_wall(), cell, 0)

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
		_prompt.text = data.hint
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
	# Keep a faint mark where a solid object used to stand.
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


func _on_damaged(_info: DamageInfo) -> void:
	_flash = FLASH_TIME
	FixtureArt.damage(_body_art, _body_id, health.ratio(), size_px)
	Fx.impact(world_center(), Vector2.UP, data.color.lightened(0.3), 4)
	Sfx.play(&"hit", -8.0)
	# 每一下都掉一點碎屑；跨過損壞階段時裂縫變長、多分岔、快破時缺塊透光。
	var stage := BreakableLook.stage_for(health.ratio())
	if _look == null or stage != _look.stage:
		_look = BreakableLook.build(size_px, _is_wall(), cell, stage)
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
		Fx.burst(center, data.color.lightened(0.15), 8, 36.0, 0.9)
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


func _disable() -> void:
	# 節點留著畫殘骸（參差的斷面與碎石），不再擋路、不再受傷。
	_look = BreakableLook.remains(size_px, _is_wall(), cell)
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
		draw_rect(rect, Color(0.68, 0.72, 0.77, 0.24), false, 1.0)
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
			draw_rect(rect, data.color.darkened(0.55))
			_draw_blocks()
	_draw_marks()
	if _flash > 0.0:
		draw_rect(rect, Color(1, 1, 1, 0.55 * _flash / FLASH_TIME))


func _is_wall() -> bool:
	return data != null and data.look == BreakableData.Look.WALL


## 記號是否齊全（自動檢查用）：{crack, crumbs, chips}。
func cue_marks() -> Dictionary:
	return _look.marks() if _look != null and not is_broken else {"crack": false, "crumbs": false, "chips": false}


## 碎塊飛出（共用的碎塊池）；「減少動態」時不飛，結果直接由殘骸表現。
func _throw_debris(count: int, speed: float) -> void:
	if Settings.get_reduce_ui_motion() or not is_inside_tree():
		return
	var pool := DebrisPool.near(self)
	if pool == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell) + Time.get_ticks_msec()
	var base := data.color if _is_wall() else data.color.darkened(0.1)
	for i in count:
		var at := global_position + Vector2(rng.randf_range(-0.5, 0.5) * size_px.x, -rng.randf_range(0.25, 0.95) * size_px.y)
		var velocity := Vector2(rng.randf_range(-1.0, 1.0) * speed, -rng.randf_range(0.4, 1.0) * speed)
		pool.spawn(at, velocity, global_position.y, rng.randf_range(1.5, 3.5) if _is_wall() else rng.randf_range(1.2, 2.6),
			base.lightened(rng.randf_range(-0.1, 0.2)))


## 牆的砌塊（破掉後是殘骸的斷面）：灰縫在底、每塊左上亮邊、右下暗邊。
func _draw_blocks() -> void:
	if _look == null:
		return
	var base := data.color
	for block: Dictionary in _look.blocks:
		if block.get("hole", false):
			continue
		var rect: Rect2 = (block["rect"] as Rect2).grow(-0.35)
		var face := _shade(base, float(block["shade"]))
		draw_rect(rect, face)
		draw_line(rect.position, Vector2(rect.end.x, rect.position.y), face.lightened(0.22), 0.6)
		draw_line(Vector2(rect.end.x, rect.position.y), rect.end, face.darkened(0.35), 0.6)
		draw_line(Vector2(rect.position.x, rect.end.y), rect.end, face.darkened(0.35), 0.6)


## 打破後的牆：參差的斷面，上緣一條較亮的線是新斷開的面，中間一道灰縫。
func _draw_stub() -> void:
	if _look == null or _look.stub.size() < 3:
		return
	draw_colored_polygon(_look.stub, data.color.darkened(0.12))
	var edge := PackedVector2Array()
	for i in range(2, _look.stub.size()):
		edge.append(_look.stub[i])
	draw_polyline(edge, data.color.lightened(0.28), 0.7)
	draw_line(Vector2(-size_px.x * 0.5, -BreakableLook.BLOCK_H), Vector2(size_px.x * 0.5, -BreakableLook.BLOCK_H), Color(data.color.darkened(0.55), 0.8), 0.5)


static func _shade(base: Color, amount: float) -> Color:
	return base.lightened(amount) if amount >= 0.0 else base.darkened(-amount)


## 三個記號：缺角、裂縫（暗線；透出的光由自發光的 _Rim 畫）、破洞與腳邊的碎屑。
func _draw_marks() -> void:
	if _look == null:
		return
	var dark := Color(0.03, 0.03, 0.05, 0.95) if data.look != BreakableData.Look.GLASS else Color(1, 1, 1, 0.7)
	if not _is_wall():
		# 箱子的缺角露出裡面的暗處（牆的缺角就是頂端少一塊砌塊）。
		for chip in _look.chips:
			draw_colored_polygon(chip, Color(0.02, 0.02, 0.03, 0.85))
	for line in _look.cracks:
		draw_polyline(line, dark, 1.0)
	for hole in _look.holes:
		draw_rect(hole, Color(0.02, 0.02, 0.03, 0.9))
	_draw_crumbs()


func _draw_crumbs() -> void:
	if _look == null:
		return
	var base := data.color if _is_wall() else data.color.darkened(0.15)
	for crumb: Dictionary in _look.crumbs:
		var at: Vector2 = crumb["at"]
		var s: float = crumb["size"]
		var face := _shade(base, float(crumb["shade"]))
		draw_colored_polygon(PackedVector2Array([at + Vector2(-s * 0.5, s * 0.5), at + Vector2(-s * 0.3, -s * 0.5), at + Vector2(s * 0.4, -s * 0.35), at + Vector2(s * 0.5, s * 0.5)]), face)
		draw_line(at + Vector2(-s * 0.5, s * 0.5), at + Vector2(s * 0.5, s * 0.5), face.darkened(0.5), 0.6)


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


## 自發光的部分：裂縫與破洞裡透出的光（暗處也看得到「這個可以打」，不閃動）；玻璃的亮邊、油桶的危險標記。
class _Rim:
	extends Node2D

	const SEEP_ENERGY := 0.85

	var owner_breakable: Breakable

	func _ready() -> void:
		set_process(false)

	func _draw() -> void:
		if owner_breakable == null or owner_breakable.data == null or owner_breakable.is_broken:
			return
		var b := owner_breakable
		var rect := Rect2(Vector2(-b.size_px.x * 0.5, -b.size_px.y), b.size_px)
		if b._look != null:
			# 縫裡隔一段透出一點光（後面的燈或新斷面）：細、不連成一條，像漏出來的光而不是畫上去的線。
			var seep := Color(LightKit.glow(BreakableLook.SEEP, SEEP_ENERGY), 0.5)
			for line in b._look.cracks:
				for i in range(0, line.size() - 1, 2):
					draw_line(line[i] + Vector2(0.4, 0.0), line[i].lerp(line[i + 1], 0.6) + Vector2(0.4, 0.0), seep, 0.35)
			# 缺塊的洞是暗的，裡面透一點後面空間的光（很淡，看得出「後面是空的」）。
			for hole in b._look.holes:
				draw_rect(hole.grow(-0.8), Color(LightKit.glow(BreakableLook.SEEP, 0.7), 0.2))
		match b.data.look:
			BreakableData.Look.GLASS:
				draw_rect(rect, Color(Palette.CYAN, 0.55), false, 1.0)
				draw_line(rect.position + Vector2(2, 2), rect.position + Vector2(2, minf(rect.size.y - 2.0, 14.0)), LightKit.glow(Palette.CYAN, 1.6), 1.0)
			BreakableData.Look.BARREL:
				draw_line(rect.position, Vector2(rect.end.x, rect.position.y), Color(Palette.WARNING, 0.85), 1.0)
				draw_rect(Rect2(rect.get_center() + Vector2(-1, -1), Vector2(2, 2)), LightKit.glow(Palette.DANGER, 1.8))
