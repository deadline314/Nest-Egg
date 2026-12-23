extends Node2D
## A noncombat encounter owns a bounded ground lane and a safe return point.
## The only persisted values here are room checkpoints. The coat NPC owns its story result.

const Data := preload("res://data/scripts/avoidance_encounter_data.gd")
const COAT_LABEL_FRACTION := 0.18
const REST_SECONDS := 0.65
const HOLD_SECONDS := 0.52
const ESCAPE_PRESSES := 3
const CARRY_SECONDS := 0.95
const RETURN_SPEED := 86.0
const GRAB_DISTANCE := 18.0
const RECOVER_SECONDS := 0.55
## 每撲空一次，回到位子上就多喘這麼久：彎著腰的時候可以從他旁邊過去。
const BREATH_SECONDS := 0.45
const ROPE_COLOR := Color("8f7452")
const ROPE_SHADE := Color("2e241b")
const ROPE_POINTS := 81

enum Phase { WAITING, TELL, COMMIT, RECOVER, HELD, CARRIED, REST, LEAVING, COMPLETE }

var phase := Phase.WAITING
var exerted := 0
var _spec: Data
var _rider: Player
var _performer: CutsceneActor
var _coat_source: NpcActor
var _coat_prop: PropNode
var _coat_sprite: Sprite2D
var _hud: CanvasLayer
var _copy: Label
var _bar: BossBar
var _shade: PanelContainer
var _home := Vector2.ZERO
var _retry := Vector2.ZERO
var _first_home_x := 0.0
var _phase_shift := 0.0
var _active_x := 0.0
var _far_x := 0.0
var _high_y := 0.0
var _last_input := false
var _elapsed := 0.0
var _hold := 0.0
var _taps := 0
var _origin_x := 0.0
var _target_x := 0.0
var _incoming := 1
var _passed := false
var _attempt: Dictionary
var _rope := PackedVector2Array()
var _rope_twist := PackedVector2Array()
var _dust: TelegraphFx


func configure(spec: Data, layout: LevelLayout, rider: Player, coat_source: NpcActor, coat_prop: PropNode) -> bool:
	_spec = spec
	_rider = rider
	_coat_source = coat_source
	_coat_prop = coat_prop
	if coat_source == null or coat_prop == null:
		push_warning("[AvoidanceEncounter] %s missing the coat prop or interaction source" % spec.id)
		return false
	var tile := float(layout.tile_size)
	var floor_y := layout.player_start.y
	_home = Vector2((spec.home_column + 0.5) * tile, floor_y)
	_first_home_x = _home.x
	_phase_shift = tile
	_retry = Vector2((spec.retry_column + 0.5) * tile, floor_y)
	_active_x = (spec.start_column + 0.5) * tile
	_far_x = (layout.width - 3.0) * tile
	_high_y = floor_y - tile * 1.5
	for x in range(spec.retry_column, layout.width - 2):
		var ground_cell := roundi(floor_y / tile)
		if layout.cell(x, ground_cell) not in ["#", "=", "~"]:
			push_warning("[AvoidanceEncounter] %s unsupported ground at column %d" % [spec.id, x])
			return false
	var identified := GameState.has_flag(_spec.identified)
	if not identified:
		_performer = CutsceneActor.new()
		_performer.process_mode = Node.PROCESS_MODE_INHERIT
		add_child(_performer)
		if not _performer.setup(&"greycoat", spec.rig_id, "", 1.0, ""):
			push_warning("[AvoidanceEncounter] %s could not load rig %s" % [spec.id, spec.rig_id])
			return false
		_performer.rig.use_level_lighting = true
		_performer.position = _home
		_performer.ground_y = floor_y
		_performer.face(-1)
	for child: Node in coat_prop.get_children():
		if child is Sprite2D:
			_coat_sprite = child as Sprite2D
			break
	_setup_hud()
	_coat_source.set_local_available(false)
	_coat_prop.hide()
	add_to_group(WorldState.GROUP)
	GameState.flag_changed.connect(_on_flag_changed)
	_rider.set_noncombat_room(true)
	if identified:
		retire()
	return true


func _setup_hud() -> void:
	_rope.resize(ROPE_POINTS)
	_rope_twist.resize((ROPE_POINTS - 1) * 2)
	_dust = TelegraphFx.attach(self)
	_hud = CanvasLayer.new()
	_hud.layer = 5
	add_child(_hud)
	# 和頭目同一條紅線：每擋下他一次少一段。
	_bar = BossBar.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.position = Vector2((640.0 - BossBar.SIZE.x) * 0.5, 8.0)
	_hud.add_child(_bar)
	var marks := PackedFloat64Array()
	for i in range(1, _spec.actions.size()):
		marks.append(float(i) / _spec.actions.size())
	_bar.set_phase_marks(marks)
	var dock := CenterContainer.new()
	dock.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	dock.offset_left = -240.0
	dock.offset_right = 240.0
	dock.offset_top = 42.0
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(dock)
	_shade = PanelContainer.new()
	_shade.add_theme_stylebox_override(&"panel", UiStyle.shade_box(-1.0, Vector4(14, 4, 14, 4)))
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_child(_shade)
	_copy = UiKit.label("", UiKit.FS_HEADING, UiStyle.color(&"ink"), HORIZONTAL_ALIGNMENT_CENTER)
	_shade.add_child(_copy)
	# 那一句以按鍵開頭，按鍵畫成反白塊。
	_copy.add_theme_font_override(&"font", KeyLegend.spaced_font())
	_copy.draw.connect(func() -> void: KeyLegend.draw_key(_copy, &"interact"))
	_hud.hide()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_rider) or _rider.is_dead() or GameplayLock.is_locked() or get_tree().paused:
		return
	_elapsed += delta
	match phase:
		Phase.WAITING:
			if _elapsed < BREATH_SECONDS * exerted:
				return
			if _rider.global_position.x >= _active_x:
				begin_tell()
			elif _performer.pose != &"idle":
				_performer.set_pose(&"idle")
		Phase.TELL:
			_warn_block()
			if _elapsed >= float(_attempt["tell"]):
				begin_commit()
		Phase.COMMIT:
			step_commit()
		Phase.HELD:
			step_escape(delta)
		Phase.CARRIED:
			step_carry()
		Phase.RECOVER, Phase.REST:
			_performer.position.x = move_toward(_performer.position.x, _home.x, RETURN_SPEED * delta)
			if _elapsed >= (REST_SECONDS if phase == Phase.REST else RECOVER_SECONDS) and is_equal_approx(_performer.position.x, _home.x):
				reset_wait()
		Phase.LEAVING:
			_performer.position.x = move_toward(_performer.position.x, _far_x, RETURN_SPEED * delta)
			if is_equal_approx(_performer.position.x, _far_x):
				retire()


## 要擋在路上的人：他會站到的地方先踩起塵土，寬度就是會被擋下的範圍。
func _warn_block() -> void:
	if str(_attempt["kind"]) == "block":
		var reach := Vector2(GRAB_DISTANCE, 0.0)
		var at := to_global(Vector2(_target_x, _home.y))
		_dust.ground(at - reach, at + reach, clampf(_elapsed / float(_attempt["tell"]), 0.2, 1.0))


func begin_tell() -> void:
	_attempt = _spec.actions[exerted]
	_target_x = clampf(_rider.global_position.x, _active_x + 8.0, _far_x - 12.0)
	_incoming = 1 if _target_x > _home.x else -1
	_performer.face(_incoming)
	_performer.set_pose(&"idle")
	_performer.play_gesture(StringName(_attempt["gesture"]), true)
	set_phase(Phase.TELL)
	Sfx.play(&"step_wet", -14.0)


func begin_commit() -> void:
	_origin_x = _performer.position.x
	_target_x = clampf(_target_x, _origin_x - float(_attempt["reach"]), _origin_x + float(_attempt["reach"]))
	_passed = false
	if _attempt["kind"] == "grab":
		_performer.set_pose(&"run")
	else:
		_performer.set_pose(&"idle")
	set_phase(Phase.COMMIT)
	Sfx.play(&"step_wet", -9.0)


func step_commit() -> void:
	queue_redraw()
	var kind := str(_attempt["kind"])
	var feet := _rider.global_position
	var progress := minf(1.0, _elapsed / float(_attempt["commit"]))
	if kind == "grab":
		_performer.position.x = lerpf(_origin_x, _target_x, progress)
	var high := feet.y <= _high_y
	var passed := feet.x >= _active_x - GRAB_DISTANCE
	_passed = _passed or (passed and (kind != "smoke" or absf(feet.x - _origin_x) > GRAB_DISTANCE or high))
	if progress > 0.14 and not high and _rider.state != Player.State.DASH:
		var hits := false
		match kind:
			"grab": hits = absf(feet.x - _performer.position.x) < GRAB_DISTANCE
			"rope": hits = progress > 0.4 and feet.y >= _home.y - 7.0 and absf(feet.x - _origin_x) < float(_attempt["reach"])
			"block": hits = progress > 0.4 and absf(feet.x - _target_x) < GRAB_DISTANCE
		if hits:
			begin_hold()
			return
	if progress >= 1.0:
		_performer.release_gesture()
		if _passed:
			spend()
		else:
			begin_recovery()


func begin_hold() -> void:
	_rider.set_avoidance_held(true)
	_hold = 0.0
	_taps = 0
	_last_input = Input.is_action_pressed(&"interact")
	_performer.release_gesture()
	_performer.set_pose(&"idle")
	_performer.play_gesture(&"both_hands", true)
	set_phase(Phase.HELD)


func step_escape(delta: float) -> void:
	var pressed := Input.is_action_pressed(&"interact")
	if pressed:
		_hold += delta
		if not _last_input:
			_taps += 1
	else:
		_hold = 0.0
	_last_input = pressed
	if _hold >= HOLD_SECONDS or _taps >= ESCAPE_PRESSES:
		_rider.set_avoidance_held(false)
		_performer.release_gesture()
		spend()
		return
	if _elapsed >= 1.9:
		_origin_x = _performer.position.x
		_performer.face(-1)
		_performer.set_pose(&"walk")
		set_phase(Phase.CARRIED)


func step_carry() -> void:
	var progress := minf(1.0, _elapsed / CARRY_SECONDS)
	_performer.position.x = lerpf(_origin_x, _retry.x, smoothstep(0.0, 1.0, progress))
	_rider.global_position = _performer.position + Vector2(6.0, 0.0)
	if progress >= 1.0:
		_rider.set_avoidance_held(false)
		_performer.release_gesture()
		_performer.face(1)
		set_phase(Phase.REST)


func spend() -> void:
	exerted += 1
	if exerted >= _spec.actions.size():
		_performer.face(1)
		_performer.set_pose(&"walk")
		set_phase(Phase.LEAVING)
		return
	if exerted == 2:
		_home.x = _first_home_x + _phase_shift
	begin_recovery()


func begin_recovery() -> void:
	_performer.face(1 if _performer.position.x < _home.x else -1)
	_performer.set_pose(&"walk")
	set_phase(Phase.RECOVER)


func reset_wait() -> void:
	_performer.set_pose(&"stoop" if exerted > 0 else &"idle")
	set_phase(Phase.WAITING)


func retire() -> void:
	phase = Phase.COMPLETE
	set_physics_process(false)
	if _performer != null:
		_performer.hide()
		_performer.set_process(false)
	_coat_source.set_local_available(true)
	_coat_prop.show()
	_sync_coat_fold()
	_hud.hide()
	queue_redraw()


func _on_flag_changed(flag: StringName, _value: Variant) -> void:
	if flag == _spec.identified and phase == Phase.COMPLETE:
		_sync_coat_fold()


func _sync_coat_fold() -> void:
	if not is_instance_valid(_coat_sprite) or _coat_sprite.texture == null:
		return
	if GameState.has_flag(_spec.identified):
		_coat_sprite.region_enabled = false
		_coat_sprite.position.y = 0.0
	else:
		# The world copy keeps the stitched label below the fold. The inspection owns the name reveal.
		var dimensions := _coat_sprite.texture.get_size()
		var fold := ceilf(dimensions.y * COAT_LABEL_FRACTION)
		_coat_sprite.region_rect = Rect2(0.0, fold, dimensions.x, dimensions.y - fold)
		_coat_sprite.region_enabled = true
		_coat_sprite.position.y = fold * _coat_sprite.scale.y


## 他要做什麼、累不累都從動作看得出來；只有被抓住時才寫字，說怎麼掙脫。
func set_phase(next: Phase) -> void:
	phase = next
	_elapsed = 0.0
	_hud.show()
	if not _bar.is_open():
		_bar.open(_spec.copy_for("meter", Story.language))
	_bar.set_ratio(1.0 - float(exerted) / _spec.actions.size())
	_shade.visible = phase == Phase.HELD
	if _shade.visible:
		_copy.text = _spec.copy_for("held", Story.language).replace("{interact}", InputBindings.primary_label(&"interact"))
	queue_redraw()


func _draw() -> void:
	if phase not in [Phase.TELL, Phase.COMMIT]:
		return
	var kind := str(_attempt["kind"])
	if kind == "smoke" and phase == Phase.COMMIT:
		draw_texture_rect(LightKit.soft_texture(), Rect2(_home.x - 70.0, _home.y - 43.0, 140.0, 48.0), false, Color(0.53, 0.58, 0.65, 0.27))
	elif kind == "rope":
		_draw_rope(float(_attempt["reach"]))


## 橫在腳邊的繩子：預備時鬆鬆垂在地上，拉起來那一刻繃直。繩子的寬度就是會絆到的範圍。
func _draw_rope(reach: float) -> void:
	var slack := 1.0 if phase == Phase.TELL else 1.0 - smoothstep(0.0, 0.4, _elapsed / float(_attempt["commit"]))
	for i in _rope.size():
		var t := float(i) / (_rope.size() - 1)
		var lie := (sin(t * 17.0) + sin(t * 41.0 + 1.3) * 0.5) * 0.45 + 0.6  # 垂在地上時高低不平
		_rope[i] = Vector2(_home.x + lerpf(-reach, reach, t), _home.y - lerpf(5.0, 1.0 + lie, slack * minf(1.0, sin(t * PI) * 4.0)))
	# 兩股絞在一起的紋路：每一節一道斜的暗線。
	for i in _rope.size() - 1:
		var across := (_rope[i + 1] - _rope[i]).orthogonal().normalized() * 0.6
		_rope_twist[i * 2] = _rope[i] + across
		_rope_twist[i * 2 + 1] = _rope[i + 1] - across
	draw_polyline(_rope, ROPE_SHADE, 1.9, true)
	draw_polyline(_rope, ROPE_COLOR, 1.2, true)
	draw_multiline(_rope_twist, ROPE_SHADE, 0.35, true)


func state_key() -> String:
	return String(_spec.id)


func capture_state() -> Variant:
	return exerted >= 2


func restore_state(value: Variant) -> void:
	if not value is bool:
		push_warning("[AvoidanceEncounter] %s has an invalid room checkpoint" % _spec.id)
		return
	exerted = 2 if value else 0
	_home.x = _first_home_x + (_phase_shift if value else 0.0)
	if _performer != null:
		_performer.position = _home
	if GameState.has_flag(_spec.identified):
		exerted = _spec.actions.size()
		retire()
