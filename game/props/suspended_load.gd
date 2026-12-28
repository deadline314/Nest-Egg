class_name SuspendedLoad
extends StaticBody2D
## 吊掛貨物（NE-397）：鏈條吊著的貨箱，兩條吊帶繞過貨箱、在上面的吊環扣在鉤子上（NE-473）。鏈條最弱的一環是橘色扣環。
## 玩家的子彈、近戰或爆炸打到貨箱、鏈條或扣環就鬆開，垂直砸下去：
## 落地時傷害正下方的敵人（不傷害玩家），之後留在原地當掩體（擋路也擋子彈），遠程敵人也會躲到它後面（CoverSpots，NE-415）；資料寫 shatters 的落地就散掉，不擋路。
## 吊著的時候不擋路、不擋子彈，角色可以從底下走過；地上有一塊淡影標出它會砸在哪裡。
## 原點在落地那一格的底邊中點。外觀、高度與傷害來自 SuspendedLoadData。狀態（掉下來了沒）跟著檢查點保存。

signal landed(cargo: SuspendedLoad)

enum State { HANGING, FALLING, LANDED }

const GROUP := &"suspended_loads"
const CHAIN_TEXTURE := "res://art/environment/scene_props/dock_warehouse/dock_warehouse__hoist_chain.png"
## 鏈條貼圖在遊戲裡的寬度與最長長度（世界像素）；最上面是起重滑車，吊點比這個高時中間的鏈節重複接上去。
const CHAIN_WIDTH := 11.0
const CHAIN_MAX_LENGTH := 96.0
## 鏈條貼圖最下面是旋轉座與吊鉤（從貼圖高度的這個比例往下），上面一環是最弱的那一環；斷的是它，鉤子、吊環與吊帶跟著貨箱掉下去。
## 用比例不用像素列：匯入時貼圖可能被縮小。
const LINKS_FROM := 120.0 / 768.0
## 八對鏈節剛好重複一次的長度。
const LINKS_LOOP := 402.5 / 768.0
const HOOK_FROM := 604.0 / 768.0
const WEAK_LINK_FROM := 556.0 / 768.0
const HOOK_PIXELS := CHAIN_MAX_LENGTH * (1.0 - HOOK_FROM)
const WEAK_LINK_PIXELS := CHAIN_MAX_LENGTH * (HOOK_FROM - WEAK_LINK_FROM)
## 吊環在鉤子開口裡的位置（鉤子底邊往上幾像素），吊環離貨箱頂多高。
const HOOK_THROAT_UP := 6.0
const RING_ABOVE_CARGO := 7.0
const RING_RADIUS := 2.6
const MIN_RIG_SCALE := 0.4
## 吊帶：寬度、離貨箱左右邊多遠、顏色（舊的帆布吊帶）。
const SLING_WIDTH := 1.6
const SLING_INSET := 5.0
const SLING_COLOR := Color("7d6a45")
const SLING_SHADE := Color("2e2618")
const FALL_GRAVITY := 1400.0
const MAX_FALL_SPEED := 720.0
## 扣環斷掉到開始往下掉之間停一下（秒）；貨箱先往下沉一點，看得出重量剛脫離。
const LET_GO_SECONDS := 0.09
const LET_GO_PIXELS := 2.0
## 少了重量的鏈條先往上彈（縮成原本的幾成）、再整串落回原長，來回幾下。
const RECOIL := 0.42
const RECOIL_RATE := 11.0
const RECOIL_DECAY := 4.5
## 落地：木板裂開掉木屑、近處停格一下、旁邊的小東西跳起來（NE-662，design/11-free-assets/PROP_WEIGHT.md）。
const SPLINTERS := {"color": "#a5855a", "speed": 190.0, "size": 3.2}
const LAND_HITSTOP := 0.045
## 會散掉的貨箱（SuspendedLoadData.shatters）落地時飛出幾塊木板、多快。
const BOARDS := 18
## 散開的箱子比原本寬多少。
const RUBBLE_SPREAD := 1.4
## 破掉的箱子在地上留多久（秒）。
const RUBBLE_STAYS := 3.2
## 砸在身體上碎掉時，破箱子往外滑開箱子寬度的幾倍。
const RUBBLE_SLIDE := 1.3
const BOARD_SPEED := 150.0
const LAND_NEAR := 340.0
const LAND_JOLT_REACH := 96.0
## 吊著時的輕微擺動（世界像素、每秒弧度）；「減少動態」時不擺。
const SWAY_PIXELS := 0.8
const SWAY_RATE := 1.3
## 鬆開後留在原處的鏈條甩動的幅度（弧度）、擺速與衰減。
const SNAP_SWING := 0.35
const SNAP_RATE := 3.4
const SNAP_SECONDS := 2.6
## 謎題房卡住時的第一層提示（nudge）：多晃幾像素、鏈條響一下、扣環亮一下，持續秒數。
const NUDGE_PIXELS := 3.0
const NUDGE_SECONDS := 2.2
## 中彈那一下整條鏈抖動：幅度（像素；斷掉後留下的那截用弧度）、抖的快慢、多久停。
const RATTLE_PIXELS := 1.6
const RATTLE_ANGLE := 0.07
const RATTLE_RATE := 52.0
const RATTLE_SECONDS := 0.45
## 隔一陣子扣環吃重鬆動一下：鉤子連貨箱往下沉幾像素又回來（看得出「就是這裡會斷」）。
const JOLT_PERIOD := 3.2
const JOLT_PIXELS := 1.5
const JOLT_SECONDS := 0.24
const PROMPT_REACH := 96.0
const HURTBOX_PADDING := 3.0
## 鏈條的受擊範圍多寬：鏈節加扣環的外形。
const CHAIN_HIT_WIDTH := 8.0
const SHADOW_ALPHA := 0.34
## 落地時把正下方的角色推到貨箱邊緣外多遠（像素），以及腳底在貨箱頂上方多少以內才算在底下。
const SHOVE_MARGIN := 9.0
const SHOVE_HEADROOM := 8.0

var data: SuspendedLoadData
var cell := Vector2i.ZERO
var state: State = State.HANGING
var size_px := Vector2(32, 32)
var health: HealthComponent
var hurtbox: Hurtbox

## 吊點（天花板）在原點上方多少像素；由關卡依地形算好交進來。
var _anchor_height := 128.0
var _hang_height := 64.0
## 鉤子與扣環的大小：吊在走道底下時頭上只有幾像素，照放得下的高度縮小，鉤子不會從走道面冒出來（BG-124）。
var _rig_scale := 1.0
var _drop := 0.0  # 貨箱底部目前離地多高（像素）
var _fall_speed := 0.0
var _let_go := 0.0
var _since_snap := 0.0
var _body_id: StringName
var _body: Sprite2D
var _time := 0.0
var _snap := 0.0
var _nudge := 0.0
var _rattle := 0.0
var _cargo: Node2D
var _shape_node: CollisionShape2D
var _chain: _Chain
var _sling: _Sling
var _shackle: ReleaseShackle
var _shadow: _Shadow
var _prompt: WorldPrompt
var _player_ref := PlayerRef.new()


## anchor_height：吊點離落地面多高（像素）。
func configure(p_data: SuspendedLoadData, p_cell: Vector2i, tile_size: int, anchor_height: float) -> void:
	data = p_data
	cell = p_cell
	size_px = Vector2(data.size_tiles) * tile_size
	_hang_height = float(data.hang_tiles * tile_size)
	_anchor_height = maxf(anchor_height, _hang_height + size_px.y + 4.0) if is_finite(anchor_height) else _hang_height + size_px.y + 32.0
	_rig_scale = clampf((_anchor_height - _hang_height - size_px.y - hook_bottom_above_cargo()) / (HOOK_PIXELS + WEAK_LINK_PIXELS), MIN_RIG_SCALE, 1.0)
	_drop = _hang_height


func _ready() -> void:
	if data == null:
		push_error("[SuspendedLoad] 未指定 SuspendedLoadData，已移除。")
		queue_free()
		return
	add_to_group(GROUP)
	add_to_group(WorldState.GROUP)
	collision_layer = Layers.WORLD
	collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = size_px
	_shape_node = CollisionShape2D.new()
	_shape_node.shape = shape
	_shape_node.position = Vector2(0, -size_px.y * 0.5)
	_shape_node.disabled = true  # 吊著時不擋路
	add_child(_shape_node)

	_shadow = _Shadow.new()
	_shadow.owner_load = self
	add_child(_shadow)
	_chain = _Chain.new()
	_chain.owner_load = self
	_chain.texture = RigLibrary.optional_texture(CHAIN_TEXTURE)
	if _chain.texture == null:
		push_error("[SuspendedLoad] 找不到鏈條貼圖，改畫一條纜線：%s" % CHAIN_TEXTURE)
	add_child(_chain)
	_cargo = Node2D.new()
	_cargo.name = "Cargo"
	add_child(_cargo)
	_body_id = FixtureArt.breakable_body(BreakableData.Look.CRATE)
	_body = FixtureArt.attach(_cargo, _body_id, Vector2(-size_px.x * 0.5, -size_px.y), size_px) if _body_id != &"" else null
	if _body == null:
		var fallback := _Fallback.new()
		fallback.size = size_px
		_cargo.add_child(fallback)
	_sling = _Sling.new()
	_sling.owner_load = self
	_cargo.add_child(_sling)
	_shackle = ReleaseShackle.new()
	_shackle.z_index = 1
	_cargo.add_child(_shackle)

	health = HealthComponent.new()
	add_child(health)
	health.setup(data.release_health, 0.0)
	health.damaged.connect(_on_chain_hit)
	health.died.connect(_on_released)
	hurtbox = Hurtbox.new()
	_cargo.add_child(hurtbox)
	hurtbox.setup(Combat.Team.ENEMY, health, size_px + Vector2.ONE * HURTBOX_PADDING, Vector2(0, -size_px.y * 0.5))
	hurtbox.hit_material = &"metal"
	# 鏈條與扣環和貨箱共用同一份生命：從貨箱頂一路到吊點都打得到。
	var chain_length := _anchor_height - _hang_height - size_px.y
	hurtbox.add_part(&"chain", Vector2(CHAIN_HIT_WIDTH, chain_length), Vector2(0.0, -size_px.y - chain_length * 0.5), 1.0)
	hurtbox.parts_take_melee = true

	var hint := data.hint_for(Story.language)
	if not hint.is_empty():
		_prompt = WorldPrompt.new()
		_prompt.text = hint
		_prompt.once = data.hint
		_prompt.offset = Vector2(0, -34.0)
		_prompt.reach_check = _prompt_in_reach
		add_child(_prompt)
	_place_cargo()


func _exit_tree() -> void:
	CoverSpots.unregister(self)


## 提示只在貨箱還吊著、玩家在附近的地面上時出現。
func _prompt_in_reach() -> bool:
	if state != State.HANGING:
		return false
	var player := _player_ref.get_player(get_tree())
	return player != null and absf(player.global_position.x - global_position.x) <= PROMPT_REACH \
			and absf(player.global_position.y - global_position.y) <= _hang_height + size_px.y


func is_hanging() -> bool:
	return state == State.HANGING


## 貨箱底部目前離地多高（像素；測試與量測用）。
func drop_height() -> float:
	return _drop


func cargo_center() -> Vector2:
	return global_position + Vector2(0.0, -_drop - size_px.y * 0.5)


func _on_chain_hit(_info: DamageInfo) -> void:
	_rattle = 1.0
	if health.current > 0:
		Sfx.play(&"chain_hit")


func _on_released(_info: DamageInfo) -> void:
	release()


## 謎題房卡住時的第一層提示（不出字）：多晃一下、鏈條響、扣環亮一下。只在還吊著時有用。
func nudge() -> void:
	if state != State.HANGING:
		return
	_nudge = 1.0
	Sfx.play(&"brush_chain", -4.0)


## 鬆開鏈條開始往下掉。已經掉了就不做事。
func release() -> void:
	if state != State.HANGING:
		return
	state = State.FALLING
	_fall_speed = 0.0
	_let_go = LET_GO_SECONDS
	_since_snap = 0.0
	_snap = 1.0
	_rattle = 1.0
	_stop_hits()
	_shackle.snap_off()
	if _prompt != null:
		_prompt.enabled = false
	Sfx.play(&"chain_snap", -3.0)
	EventBus.world_noise.emit(cargo_center(), 0.6)


func _stop_hits() -> void:
	hurtbox.enabled = false
	for part in hurtbox.parts:
		part.enabled = false


func _physics_process(delta: float) -> void:
	if state != State.FALLING:
		return
	if _let_go > 0.0:
		_let_go -= delta
		_place_cargo()
		return
	_fall_speed = minf(_fall_speed + FALL_GRAVITY * delta, MAX_FALL_SPEED)
	_drop -= _fall_speed * delta
	if _drop <= 0.0:
		_drop = 0.0
		_land(true)
	elif data.shatters:
		var struck := _struck_body()
		if not struck.is_empty():
			_land(true, struck)
	_place_cargo()


func _process(delta: float) -> void:
	_time += delta
	if _nudge > 0.0:
		_nudge = move_toward(_nudge, 0.0, delta / NUDGE_SECONDS)
		_shackle.shine(_nudge)
	if _rattle > 0.0:
		_rattle = move_toward(_rattle, 0.0, delta / RATTLE_SECONDS)
	if _snap > 0.0:
		_snap = move_toward(_snap, 0.0, delta / SNAP_SECONDS)
		_since_snap += delta
		_chain.queue_redraw()
	if state == State.HANGING and not Settings.get_reduce_ui_motion():
		_place_cargo()
	elif state == State.LANDED and _snap <= 0.0:
		set_process(false)


func _place_cargo() -> void:
	var sway := 0.0
	if state == State.HANGING and not Settings.get_reduce_ui_motion():
		sway = sin(_time * SWAY_RATE + float(cell.x)) * (SWAY_PIXELS + _nudge * NUDGE_PIXELS) + sin(_time * RATTLE_RATE) * RATTLE_PIXELS * _rattle
	var sink := jolt() if state != State.FALLING else LET_GO_PIXELS * (1.0 - _let_go / LET_GO_SECONDS) if _let_go > 0.0 else 0.0
	_cargo.position = Vector2(sway, -_drop + sink)
	_shackle.position = Vector2(0.0, -size_px.y - hook_bottom_above_cargo() - hook_pixels() - (WEAK_LINK_PIXELS * _rig_scale + sink) * 0.5)
	_shackle.scale = Vector2.ONE / ReleaseShackle.DENSITY * maxf(_rig_scale, 0.7)   # 可以射的那一環再小也要看得出來
	_chain.queue_redraw()
	_sling.queue_redraw()
	_shadow.queue_redraw()


## 扣環鬆動一下的下沉量（像素）；卡住提示時沉得多一點。「減少動態」時不動。
func jolt() -> float:
	if state != State.HANGING or Settings.get_reduce_ui_motion():
		return 0.0
	var since := fposmod(_time, JOLT_PERIOD)
	if since > JOLT_SECONDS:
		return 0.0
	return sin(since / JOLT_SECONDS * PI) * (JOLT_PIXELS + _nudge * 1.5)


## 鏈條現在是原長的幾成：斷掉那一刻往上彈，幾下之後回到原長。「減少動態」時不彈。
func chain_stretch() -> float:
	if state == State.HANGING or _snap <= 0.0 or Settings.get_reduce_ui_motion():
		return 1.0
	return 1.0 - RECOIL * exp(-RECOIL_DECAY * _since_snap) * absf(sin(RECOIL_RATE * _since_snap))


## 吊鉤底邊（吊著時鏈條加鉤子的最下端）相對於貨箱頂多高：吊環在開口裡，吊帶從吊環往下繞貨箱。
func hook_bottom_above_cargo() -> float:
	return RING_ABOVE_CARGO - HOOK_THROAT_UP


func hook_pixels() -> float:
	return HOOK_PIXELS * _rig_scale


## 正在掉的箱子碰到敵人的身體了沒：箱子正下方碰到的高度 at、箱子在牠的哪一側 side；沒碰到是空的。
func _struck_body() -> Dictionary:
	var box := Rect2(global_position + Vector2(-size_px.x * 0.5, -_drop - size_px.y), size_px)
	var corners := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dying() or enemy.hurtbox.outline == null:
			continue
		var at := enemy.hurtbox.outline.contact(corners)
		if at.is_finite():
			return {"at": Vector2(global_position.x, at.y), "side": 1.0 if global_position.x >= enemy.global_position.x else -1.0}
	return {}


## 落地：變成掩體；with_effects＝false 是從檢查點還原，不播效果也不造成傷害。
## struck 是半空中砸到的身體（_struck_body）：在那裡就碎，破掉的箱子從牠身上往外滑到地上。
func _land(with_effects: bool, struck := {}) -> void:
	state = State.LANDED
	var height := _drop
	_drop = 0.0
	_shackle.hide()
	if data.shatters:
		_cargo.hide()
		_shadow.hide()
	else:
		_shape_node.set_deferred(&"disabled", false)
		FixtureArt.damage(_body, _body_id, 0.0, size_px)
		CoverSpots.register(self, Rect2(global_position - Vector2(size_px.x * 0.5, size_px.y), size_px))
	_stop_hits()
	if _prompt != null:
		_prompt.enabled = false
	if not with_effects:
		_snap = 0.0
		return
	if data.shatters:
		var rubble := FixtureArt.rubble(self, _body_id, size_px * RUBBLE_SPREAD, RUBBLE_STAYS)
		if height > 0.0 and rubble != null:
			var rest := rubble.position
			rubble.position.y -= height
			var seconds := sqrt(2.0 * height / FALL_GRAVITY)
			var slide := rubble.create_tween().set_parallel()
			slide.tween_property(rubble, "position:x", rest.x + float(struck["side"]) * size_px.x * RUBBLE_SLIDE, seconds)
			slide.tween_property(rubble, "position:y", rest.y, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_throw_boards(height)
	else:
		_shove_clear()
	# 只傷害敵人：玩家是從遠處把它打下來的那個人，不該被自己設的陷阱砸死。
	var blast := Explosion.new()
	blast.radius = data.drop_radius
	blast.damage = data.drop_damage
	blast.team = Combat.Team.PLAYER
	blast.source_id = data.id
	blast.environmental = true
	blast.position = struck.get("at", global_position + Vector2(0.0, -size_px.y * 0.5))
	Fx.add_world_node(blast)
	Fx.dust(global_position + Vector2(0.0, -height), 9, size_px.x)
	for side: float in [-1.0, 1.0]:
		GunFx.chips(SPLINTERS, Fx.particles(5), global_position + Vector2(side * size_px.x * 0.4, -4.0 - height), Vector2(side, -0.9).normalized(), Color.WHITE)
	for node in get_tree().get_nodes_in_group(PropImpact.GROUP):
		(node as PropImpact).jolt(global_position, LAND_JOLT_REACH)
	var camera := get_viewport().get_camera_2d()
	if camera != null and camera.get_screen_center_position().distance_to(global_position) <= LAND_NEAR:
		Feel.hitstop(LAND_HITSTOP)
	Feel.shake_strength(4.0, 0.22, Vector2.DOWN, global_position)
	# 貨箱沒有破時只有木頭砸地的重響，不是打碎的聲音。
	Sfx.play(&"load_land", -1.0)
	if data.shatters:
		Sfx.play(&"crate_break", -2.0)
	EventBus.world_noise.emit(global_position, 1.0)
	landed.emit(self)


## 散掉的木板往兩邊彈開（共用的碎塊池）；「減少動態」時不飛。
func _throw_boards(height: float) -> void:
	var pool := DebrisPool.near(self)
	if pool == null or Settings.get_reduce_ui_motion():
		return
	for i in BOARDS:
		var at := global_position + Vector2(randf_range(-0.5, 0.5) * size_px.x, -height - randf_range(0.2, 0.9) * size_px.y)
		var velocity := Vector2(randf_range(-1.0, 1.0), -randf_range(0.3, 0.9)) * BOARD_SPEED
		pool.spawn(at, velocity, global_position.y, randf_range(1.6, 3.4) if i % 3 > 0 else randf_range(5.0, 7.0), Color(str(SPLINTERS["color"])).darkened(randf_range(0.1, 0.45)), DebrisPool.look_of(&"wood"))


## 落地那一刻站在正下方的角色（玩家與還活著的敵人）往比較近的那一側推開，不會被卡在貨箱裡。
func _shove_clear() -> void:
	var half := size_px.x * 0.5
	for group: StringName in [&"player", &"enemies"]:
		for node in get_tree().get_nodes_in_group(group):
			var body := node as Node2D
			if body == null:
				continue
			var offset := body.global_position - global_position
			if absf(offset.x) >= half + SHOVE_MARGIN or offset.y < -size_px.y - SHOVE_HEADROOM or offset.y > 4.0:
				continue
			var side := 1.0 if offset.x >= 0.0 else -1.0
			body.global_position.x = global_position.x + side * (half + SHOVE_MARGIN)


# ---------------------------------------------------------------------------
# 檢查點狀態（WorldState）
# ---------------------------------------------------------------------------

func state_key() -> String:
	return "suspended@%d,%d" % [cell.x, cell.y]


func capture_state() -> Variant:
	return state != State.HANGING


func restore_state(saved: Variant) -> void:
	if saved == true and state != State.LANDED:
		_land(false)
		_place_cargo()


# ---------------------------------------------------------------------------
# 外觀
# ---------------------------------------------------------------------------

## 鏈條：吊著時從吊點垂到貨箱頂；鬆開後只剩上面一截，甩幾下停住。
class _Chain:
	extends Node2D

	var owner_load: SuspendedLoad
	var texture: Texture2D

	func _init() -> void:
		z_index = -1

	func _draw() -> void:
		var host := owner_load
		if host == null:
			return
		var top := -host._anchor_height
		var hanging := host.state == SuspendedLoad.State.HANGING
		var hook_px := host.hook_pixels()
		# 吊著：鏈條接到鉤子頂（鉤子、吊環、吊帶跟著貨箱畫）；鬆動那一下鏈條不跟著沉，扣環下面露出一道縫。
		# 鬆開後：斷的是扣環，鏈條留在原處，少了那一環與下面的鉤子。
		var cargo_top := -host._drop - host.size_px.y if hanging else -host._hang_height - host.size_px.y
		var bottom := cargo_top - host.hook_bottom_above_cargo() - hook_px
		if not hanging:
			bottom -= SuspendedLoad.WEAK_LINK_PIXELS * host._rig_scale
		var length := bottom - top
		if length <= 1.0:
			return
		# 吊著：鏈條下端跟著貨箱的輕微擺動；鬆開後：留下的那一截甩幾下。
		var angle := -atan2(host._cargo.position.x, length) if hanging else sin(host._time * SuspendedLoad.SNAP_RATE) * SuspendedLoad.SNAP_SWING * host._snap
		if not hanging and not Settings.get_reduce_ui_motion():
			angle += sin(host._time * SuspendedLoad.RATTLE_RATE) * SuspendedLoad.RATTLE_ANGLE * host._rattle
		draw_set_transform(Vector2(0.0, top), angle, Vector2(1.0, host.chain_stretch()))
		var end_at := SuspendedLoad.HOOK_FROM if hanging else SuspendedLoad.WEAK_LINK_FROM
		if texture != null:
			_draw_links(length, end_at)
		else:
			draw_line(Vector2.ZERO, Vector2(0.0, length), Color("3d4a5a"), 2.0)
		draw_set_transform(Vector2.ZERO)

	## 從下端往上接鏈節，貼圖的長度不夠就重複接，最上面蓋上起重滑車。
	func _draw_links(length: float, end_at: float) -> void:
		var full := SuspendedLoad.CHAIN_MAX_LENGTH
		var y := length
		var until := end_at
		while y > 0.0:
			var piece := minf(y, (until - SuspendedLoad.LINKS_FROM) * full)
			_draw_slice(y - piece, until - piece / full, until)
			y -= piece
			until = SuspendedLoad.LINKS_FROM + SuspendedLoad.LINKS_LOOP
		_draw_slice(0.0, maxf(0.0, SuspendedLoad.LINKS_FROM - length / full), SuspendedLoad.LINKS_FROM)

	## 貼圖從 from 到 to（高度的比例）那一段，上緣畫在 y。
	func _draw_slice(y: float, from: float, to: float) -> void:
		var texels := texture.get_size()
		draw_texture_rect_region(texture, Rect2(-SuspendedLoad.CHAIN_WIDTH * 0.5, y, SuspendedLoad.CHAIN_WIDTH, (to - from) * SuspendedLoad.CHAIN_MAX_LENGTH),
				Rect2(0.0, texels.y * from, texels.x, texels.y * (to - from)))


## 鉤子、吊環與兩條吊帶：畫在貨箱上（跟著它晃、跟著它掉）。吊著時吊環扣在鉤子開口裡、吊帶繃直；落地後鉤子倒在貨箱頂、吊帶鬆下來。
class _Sling:
	extends Node2D

	var owner_load: SuspendedLoad

	func _init() -> void:
		z_index = 1

	func _draw() -> void:
		var host := owner_load
		if host == null:
			return
		var size := host.size_px
		var hanging := host.state == SuspendedLoad.State.HANGING
		var top := -size.y
		var ring := Vector2(0.0, top - SuspendedLoad.RING_ABOVE_CARGO) if hanging else Vector2(-3.0, top - 1.5)
		# 兩條吊帶：從吊環斜下到貨箱頂角，再沿著兩側往下繞到箱底。
		for side: float in [-1.0, 1.0]:
			var x := side * (size.x * 0.5 - SuspendedLoad.SLING_INSET)
			var corner := Vector2(x, top)
			var points := PackedVector2Array()
			if hanging:
				points.append_array([ring, corner, Vector2(x, 0.0)])
			else:
				var sag := ring.lerp(corner, 0.5) + Vector2(0.0, -2.5)
				points.append_array([ring, sag, corner, Vector2(x, 0.0)])
			var shade := PackedVector2Array()
			for p: Vector2 in points:
				shade.append(p + Vector2(0.6, 0.6))
			draw_polyline(shade, SuspendedLoad.SLING_SHADE, SuspendedLoad.SLING_WIDTH + 0.8)
			draw_polyline(points, SuspendedLoad.SLING_COLOR, SuspendedLoad.SLING_WIDTH)
		draw_arc(ring, SuspendedLoad.RING_RADIUS, 0.0, TAU, 14, Color("2b2f36"), 1.6, true)
		draw_arc(ring, SuspendedLoad.RING_RADIUS, PI * 1.1, PI * 1.6, 6, Color(0.75, 0.78, 0.82, 0.8), 0.8, true)
		_draw_hook(ring, hanging)

	## 鉤子（鏈條貼圖最下面那一段）：吊著時開口扣住吊環；落地後倒在貨箱頂。
	func _draw_hook(ring: Vector2, hanging: bool) -> void:
		var host := owner_load
		var texture := host._chain.texture if host._chain != null else null
		var hook_px := host.hook_pixels()
		if texture == null:
			draw_arc(ring + Vector2(0.0, -2.0), 3.0, 0.2, PI + 0.6, 10, Color("3d4a5a"), 1.5)
			return
		var texels := texture.get_size()
		var width := SuspendedLoad.CHAIN_WIDTH * host._rig_scale
		var source := Rect2(0.0, texels.y * SuspendedLoad.HOOK_FROM, texels.x, texels.y * (1.0 - SuspendedLoad.HOOK_FROM))
		var throat := ring + Vector2(0.0, SuspendedLoad.HOOK_THROAT_UP * host._rig_scale - hook_px)   # 鉤子頂（開口在底邊往上 HOOK_THROAT_UP）
		if hanging:
			draw_texture_rect_region(texture, Rect2(Vector2(-width * 0.5, throat.y), Vector2(width, hook_px)), source)
		else:
			draw_set_transform(ring + Vector2(4.0, -2.0), -1.35)
			draw_texture_rect_region(texture, Rect2(Vector2(-width * 0.5, -hook_px * 0.5), Vector2(width, hook_px)), source)
			draw_set_transform(Vector2.ZERO)


## 貨箱正下方地面上的淡影：吊得越高越淡越小，同時標出它會砸在哪裡。落地後是貼地的接觸陰影。
class _Shadow:
	extends Node2D

	var owner_load: SuspendedLoad

	func _init() -> void:
		z_as_relative = false
		z_index = WorldLayers.TERRAIN + 1

	func _draw() -> void:
		var host := owner_load
		if host == null:
			return
		var height := clampf(host._drop / maxf(host._hang_height, 1.0), 0.0, 1.0)
		var width := host.size_px.x * lerpf(1.2, 0.85, height)
		var alpha := SuspendedLoad.SHADOW_ALPHA * lerpf(1.5, 0.75, height)
		draw_texture_rect(LightKit.soft_texture(), Rect2(-width * 0.5, -2.5, width, 6.0), false, Color(0.0, 0.0, 0.0, alpha))


## 貨箱貼圖讀不到時的替代畫法（FixtureArt 已經記錄是哪一張）。
class _Fallback:
	extends Node2D

	var size := Vector2(32, 32)

	func _draw() -> void:
		var rect := Rect2(Vector2(-size.x * 0.5, -size.y), size)
		draw_rect(rect, Color(0.45, 0.4, 0.34))
		draw_rect(rect, Color(0.2, 0.18, 0.16), false, 2.0)
		draw_line(rect.position, rect.end, Color(0.2, 0.18, 0.16), 1.0)
