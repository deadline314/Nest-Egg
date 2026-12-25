@abstract
class_name MechanismSwitch
extends Area2D
## 互動式開關基底：玩家站在範圍內按互動鍵切換。子類別決定切換後發生什麼（頻道或電力）。
## 狀態（開／關）存進檢查點。原點在底邊中點。

const GROUP := &"mechanism_switches"
const TOGGLE_COOLDOWN := 0.35
const REACH := Vector2(28, 36)
const PROMPT_RADIUS := 60.0
const NUDGE_SECONDS := 1.6

var data: MechanismData
var cell := Vector2i.ZERO
## 目前是否為「啟動」狀態（頻道開關：打開；電力開關：已斷電）。
var active := false

var _player_in_range := false
var _cooldown := 0.0
var _revealed := false
var _time := 0.0
## 謎題房的第一層提示：狀態燈亮一下再慢慢退（1＝剛提示）。
var _nudge := 0.0
var _prompt: WorldPrompt
## 開、關兩張貼圖（拉桿方向不同）；讀不到時是 null，改用簡單畫法。
var _art_on: Sprite2D
var _art_off: Sprite2D


func configure(p_data: MechanismData, p_cell: Vector2i) -> void:
	data = p_data
	cell = p_cell


func _ready() -> void:
	if data == null:
		push_error("[MechanismSwitch] 未指定 MechanismData，已移除。")
		queue_free()
		return
	LightKit.mark_emissive(self)
	var rect := _art_rect()
	_art_on = FixtureArt.attach(self, StringName(String(_art_prefix()) + "_on"), rect.position, rect.size)
	_art_off = FixtureArt.attach(self, StringName(String(_art_prefix()) + "_off"), rect.position, rect.size)
	_sync_art()
	if not data.shootable:   # 射得到的開關打了就切換，自己有聲音
		StruckLook.attach(self, rect, &"metal", null, [_art_on, _art_off]).struck.connect(func(_at: Vector2, _along: Vector2) -> void: _nudge = 1.0)
	collision_layer = 0
	collision_mask = Layers.PLAYER
	monitorable = false
	var shape := RectangleShape2D.new()
	shape.size = REACH
	var shape_node := CollisionShape2D.new()
	shape_node.shape = shape
	shape_node.position = Vector2(0, -REACH.y * 0.5)
	add_child(shape_node)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	var hint := _hint_text()
	if not hint.is_empty():
		_prompt = WorldPrompt.new()
		_prompt.text = hint
		_prompt.radius = PROMPT_RADIUS
		_prompt.reach_check = interaction_available
		_prompt.interaction_owner = self
		_prompt.offset = Vector2(0, -REACH.y - 8.0)
		add_child(_prompt)
	if data.shootable:
		_add_hurtbox()
	add_to_group(WorldState.GROUP)
	add_to_group(GROUP)
	Story.framing.register_target(self)


## 射得到的開關（MechanismData.shootable）：玩家的子彈、近戰或爆炸打中箱體就切換；打不壞，每一下都補回去。
func _add_hurtbox() -> void:
	var health := HealthComponent.new()
	add_child(health)
	health.setup(1000, 0.0)
	health.damaged.connect(func(_info: DamageInfo) -> void:
		health.heal(1000)
		if _cooldown <= 0.0:
			toggle())
	var rect := _art_rect()
	var hurtbox := Hurtbox.new()
	add_child(hurtbox)
	hurtbox.setup(Combat.Team.ENEMY, health, rect.size, rect.get_center())
	hurtbox.hit_material = &"metal"


func preview_available() -> bool:
	return false


func interaction_available() -> bool:
	# Keep the switch selected through cooldown so one press cannot also reach a nearby actor.
	return _player_in_range


func _physics_process(delta: float) -> void:
	_time += delta
	_nudge = maxf(0.0, _nudge - delta / NUDGE_SECONDS)
	_cooldown = maxf(0.0, _cooldown - delta)
	if _player_in_range and _cooldown <= 0.0 and Input.is_action_just_pressed(&"interact") \
			and Story.framing.is_interaction_target(self):
		toggle()
	queue_redraw()


func toggle() -> void:
	_cooldown = TOGGLE_COOLDOWN
	active = not active
	_sync_art()
	_apply(active, false)
	if active and not _revealed and data.reveal_rect.has_area():
		_reveal()
	_refresh_prompt()
	Fx.burst(global_position + Vector2(0, -REACH.y * 0.6), data.color, 8, 90.0, 0.3)
	Sfx.play(&"switch", -3.0)


## 第一次打開時鏡頭拉遠、框住 data.reveal_rect 一下再回來（每次進場一次；不存檔，重新進場會再看一次）。
func _reveal() -> void:
	_revealed = true
	var camera := get_viewport().get_camera_2d() as LevelCamera
	if camera == null:
		return
	var grid := PowerGrid.of(self)
	var tile := float(grid.tile_size) if grid != null else 16.0
	var rect := Rect2(Vector2(data.reveal_rect.position) * tile, Vector2(data.reveal_rect.size) * tile)
	var view := get_viewport_rect().size / camera.tuning.zoom
	var scale := minf(1.0, minf(view.x / rect.size.x, view.y / rect.size.y))
	if not camera.acquire_presentation_focus(self, rect.get_center(), scale):
		return
	await get_tree().create_timer(data.reveal_seconds).timeout
	if is_instance_valid(camera):
		camera.release_presentation_focus(self)


## 謎題房卡住時的第一層提示（不出字）：狀態燈亮一下。
func nudge() -> void:
	_nudge = 1.0


func _hint_text() -> String:
	return data.hint_for(Story.language)


func _refresh_prompt() -> void:
	if _prompt != null:
		var hint := _hint_text()
		if _prompt.text != hint:
			_prompt.text = hint


## 切換後的效果。silent = true 時是還原檢查點，不要播效果或發訊號。
@abstract func _apply(is_active: bool, silent: bool) -> void


func _on_body_entered(body: Node2D) -> void:
	if Pickup.resolve_player(body) != null:
		_player_in_range = true


func _on_body_exited(body: Node2D) -> void:
	if Pickup.resolve_player(body) != null:
		_player_in_range = false


func state_key() -> String:
	return "switch@%d,%d" % [cell.x, cell.y]


func capture_state() -> Variant:
	return active


func restore_state(state: Variant) -> void:
	var wanted: bool = state == true
	if wanted != active:
		active = wanted
		_sync_art()
		_apply(active, true)
		_refresh_prompt()
		queue_redraw()


## 開關外觀：底座、拉桿與狀態燈。箱體與拉桿是貼圖（開、關各一張），這裡只畫箱體正面發亮的指示燈。
func _draw() -> void:
	var blink_lamp := 1.4 if Settings.get_reduce_flashes() else 1.4 + 0.5 * sin(_time * 4.0)
	if _art_on != null and _art_off != null:
		draw_rect(_status_rect(), LightKit.glow(_status_color(), (blink_lamp if active else 0.6) + _nudge * 0.6))
		return
	draw_rect(Rect2(-7, -14, 14, 14), Palette.TERRAIN_EDGE)
	draw_rect(Rect2(-7, -14, 14, 14), Palette.TERRAIN_TOP, false, 1.0)
	var lever_tip := Vector2(-4, -26) if active else Vector2(4, -26)
	draw_line(Vector2(0, -12), lever_tip, Palette.TERRAIN_TOP, 2.0)
	draw_circle(lever_tip, 2.0, data.color)
	var blink := 1.4 + 0.5 * sin(_time * 4.0)
	draw_circle(Vector2(0, -7), 1.6, LightKit.glow(data.color, blink if active else 0.6))


func _art_prefix() -> StringName:
	return &"switch_box"


func _art_rect() -> Rect2:
	return Rect2(-10, -20, 20, 20)


func _status_rect() -> Rect2:
	return Rect2(-3.6, -7.6, 3.2, 3.2)


func _status_color() -> Color:
	return data.color


func _sync_art() -> void:
	if _art_on != null:
		_art_on.visible = active and _art_off != null
	if _art_off != null:
		_art_off.visible = not active and _art_on != null
	queue_redraw()
