class_name RecorderCounter
extends Node2D
## 櫃台上把錄音機看清楚（NE-612）：凜站在櫃台邊提著燈，鏡頭靠近，再推到錄音機前面；
## 翻到背面 → 燈從旁邊照，鉛筆字才浮得出來 → 倒帶 → 聽 → 三個決定。
## 世界照常在動，只有凜站定；瞄準就是移燈，互動鍵就是手。決定寫什麼旗標由 RecorderLoop 負責。

signal decided(choice: StringName)

const FLYER := &"doc_echo_flyer"
const LIT := 0.6
const READ_SECONDS := 1.2
const REWIND_SECONDS := 1.8
const TURN_SECONDS := 0.55
const NEAR_SECONDS := 1.1
const PROMPT_ABOVE := 24.0
## 這麼久還沒照到字，才提一句要把燈放低。
const HINT_AFTER := 4.0
## 提燈的手離肩膀多遠（手臂長的比例），以及燈從低處移到高處的範圍（弧度）。
const LAMP_REACH := 0.96
const LAMP_SWING := 1.2
const LAMP_RADIUS := 150.0
const LAMP_ENERGY := 1.15
const LAMP_NEAR := Color(0.62, 0.6, 0.56)
## 這盞燈專照錄音機的那一層；其他燈都不在這一層。
const HAND_LIGHT_MASK := 1 << 10
const SPEAKERS: Array[StringName] = [&"tape_kid", &"tape_dad"]
const CHOICES: Dictionary[StringName, StringName] = {
	&"ch1_t_rec_return": &"return", &"ch1_t_rec_pawn": &"pawn", &"ch1_t_rec_keep": &"keep"}
## 決定之後老K記在帳本上的那一行。
const LEDGER: Dictionary[StringName, StringName] = {
	&"return": &"ch1_t_rec_ledger_return", &"pawn": &"ch1_t_rec_ledger_pawn", &"keep": &"ch1_t_rec_ledger_keep"}

var body: RecorderBody
var _spec: Dictionary
var _player: Player
var _camera: LevelCamera
var _lamp: Node2D
var _bulb: PointLight2D
## 燈罩裡的亮光：鏡頭推近時收暗，不然半個畫面都是白的。
var _flame: Sprite2D
var _shade: Sprite2D
var _angle := -0.4
var _reading := false
var _read := 0.0
var _action := &""
var _held_time := 0.0
var _choice := &""

signal _done


static func scene_ids() -> PackedStringArray:
	return PackedStringArray([&"ch1_t_rec_counter", &"ch1_t_rec_hand_flyer", &"ch1_t_rec_hand", &"ch1_t_rec_rewind",
			&"ch1_b_rec_tape", &"ch1_t_rec_after", &"ch1_t_rec_choice"] + CHOICES.keys() + LEDGER.values())


func configure(spec: Dictionary, player: Player, camera: LevelCamera) -> void:
	_spec = spec
	_player = player
	_camera = camera


func _ready() -> void:
	process_physics_priority = 60   # 排在玩家的骨架之後：手才放得到燈上
	z_as_relative = false
	z_index = WorldLayers.ABOVE_CHARACTERS
	var shop: Dictionary = _spec["shop"]
	body = RecorderBody.new()
	body.lit = true
	body.writing = RecorderLoop.local(_spec["cover"])
	body.legible = 0.0
	body.width = 22.0
	add_child(body)
	body.light_only_by(HAND_LIGHT_MASK)
	body.global_position = Vector2(shop["at"][0], shop["at"][1])
	_shade = Sprite2D.new()   # 拿近看的東西後面暗一點，才和檯面分得開
	_shade.texture = LightKit.soft_texture()
	_shade.modulate = Color(0, 0, 0, 0)
	_shade.show_behind_parent = true
	body.add_child(_shade)
	for speaker in SPEAKERS:
		var voice := Node2D.new()
		voice.position = Vector2(shop["at"][0], float(shop["at"][1]) + 8.0)
		voice.set_meta(MapBubbles.VOICE_OF, speaker)
		voice.add_to_group(MapBubbles.VOICES)
		add_child(voice)
	for id: StringName in [&"turn", &"light", &"rewind", &"play"]:
		_add_prompt(id)
	_build_lamp()
	_run()


func _add_prompt(id: StringName) -> void:
	var prompt := WorldPrompt.new()
	prompt.text = RecorderLoop.text(_spec, String(id))
	prompt.offset = Vector2(0.0, -PROMPT_ABOVE)
	prompt.reach_check = func() -> bool: return _action == id
	var above := Node2D.new()   # 提示自己的位置就是 offset，要掛在一個站在錄音機那裡的節點底下
	above.position = Vector2(_spec["shop"]["at"][0], _spec["shop"]["at"][1])
	above.add_child(prompt)
	add_child(above)


func _build_lamp() -> void:
	var art := load(LampSearch.LAMP_ART) as PropData
	_lamp = Node2D.new()
	add_child(_lamp)
	for path: String in [art.texture, art.glow_path()]:
		var glowing := path != art.texture
		var texture: Texture2D = RigLibrary.optional_texture(path) if glowing else LitTextures.load_texture(path, Vector2i(art.size) * PropData.TEXTURE_SCALE)
		if texture == null:
			continue
		var sprite := Sprite2D.new()
		sprite.texture = texture
		sprite.centered = false
		sprite.scale = art.size / texture.get_size()
		sprite.position = Vector2(-art.size.x * 0.5, 0.0)
		if glowing:
			sprite.material = LightKit.additive_emissive_material()
			sprite.modulate = Color(1, 1, 1, 0.55)
			_flame = sprite
		_lamp.add_child(sprite)
	_bulb = LightKit.create_point_light(Color(1.0, 0.86, 0.66), LAMP_RADIUS, LAMP_ENERGY, false)
	_bulb.position = Vector2(0.0, art.light_offset.y)
	_bulb.range_item_cull_mask = 1 | HAND_LIGHT_MASK
	_lamp.add_child(_bulb)


func _run() -> void:
	_player.set_avoidance_held(true)
	_player.set_noncombat_room(true)
	_player.facing = -1
	Story.framing.acquire(self)
	var shop: Dictionary = _spec["shop"]
	_camera.acquire_presentation_focus(self, Vector2(shop["camera"][0], shop["camera"][1]), shop["zoom"])
	Sfx.play(&"equip_heavy", -10.0)
	await get_tree().create_timer(0.35, false).timeout   # 先轉過來面對櫃台，再開口
	await Story.play_and_wait(&"ch1_t_rec_counter", false)
	await _bring_near(true)
	await _wait_for(&"turn")
	await _turn(1.0)
	_reading = true
	_held_time = 0.0
	await _done
	_reading = false
	_action = &""
	await Story.play_and_wait(&"ch1_t_rec_hand_flyer" if StoryItems.owns(FLYER) else &"ch1_t_rec_hand", false)
	await _turn(0.0)
	await Story.play_and_wait(&"ch1_t_rec_rewind", false)
	await _wait_for(&"rewind")
	await _wait_for(&"play")
	await _listen()
	await Story.play_and_wait(&"ch1_t_rec_after", false)
	await _bring_near(false)
	Story.scene_finished.connect(_note_choice)
	await Story.play_and_wait(&"ch1_t_rec_choice", false)
	while _choice == &"" or Story.is_cinematic_active():
		await get_tree().process_frame
	Story.scene_finished.disconnect(_note_choice)
	await Story.play_and_wait(LEDGER[_choice], false)
	body.fixed_antenna = _choice == &"return"
	_leave()


## 鏡頭與手還給玩家；不管怎麼結束都要走到這裡。
func _leave() -> void:
	_player.set_avoidance_held(false)
	_player.set_noncombat_room(false)
	_camera.release_presentation_focus(self)
	decided.emit(_choice)
	queue_free()


func _note_choice(scene: StringName) -> void:
	_choice = CHOICES.get(scene, _choice)


func _wait_for(id: StringName) -> void:
	_action = id
	_held_time = 0.0
	await _done
	_action = &""


## 鏡頭推到錄音機前面，或退回看得到兩個人；東西一直在櫃台上，大小不變。
func _bring_near(near: bool) -> void:
	var shop: Dictionary = _spec["shop"]
	var point: Array = shop["near_camera"] if near else shop["camera"]
	_camera.move_presentation_focus(self, Vector2(point[0], point[1]), shop["near_zoom"] if near else shop["zoom"])
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_shade, "modulate:a", 0.75 if near else 0.0, NEAR_SECONDS)
	_shade.position = Vector2(0.0, -RecorderBody.SHEET.y * 0.5)
	_shade.scale = RecorderBody.SHEET * 1.7 / _shade.texture.get_size()
	tween.parallel().tween_property(_lamp, "modulate", LAMP_NEAR if near else Color.WHITE, NEAR_SECONDS)
	if _flame != null:
		tween.parallel().tween_property(_flame, "modulate:a", 0.12 if near else 0.55, NEAR_SECONDS)
	await tween.finished


func _turn(to: float) -> void:
	Sfx.play(&"equip_heavy", -16.0)
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(body, "turned", to, TURN_SECONDS)
	await tween.finished


## 按下播放：問題問完，爸爸還沒答，帶子就到底了。停一下，兩個人才開口。
func _listen() -> void:
	body.press(&"play", 1.0)
	body.spin = 0.9
	Sfx.play(&"ch2_radio_static", -18.0)
	await get_tree().create_timer(0.7, false).timeout
	await Story.play_and_wait(&"ch1_b_rec_tape", false)
	body.spin = 0.0
	body.press(&"play", 0.0)
	Sfx.play(&"latch_bolt", -8.0)
	await get_tree().create_timer(1.1, false).timeout


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	_hold_lamp(delta)
	var tape := body.point_at(RecorderBody.TAPE + Vector2(RecorderBody.TAPE_WIDTH * 0.5, 0.0))
	var light := LampSearch.raking(_bulb.global_position, tape)
	body.legible = lerpf(body.legible, light, 1.0 - exp(-10.0 * delta))
	if get_tree().paused or GameplayLock.is_locked():
		return
	if _reading:
		_read = _read + delta if light >= LIT else maxf(0.0, _read - delta)
		_held_time += delta
		_action = &"light" if light < LIT and _held_time > HINT_AFTER else &""
		if _read >= READ_SECONDS:
			_read = 0.0
			_done.emit()
	elif _action == &"rewind":
		_rewind(delta)
	elif _action != &"" and Input.is_action_just_pressed(&"interact"):
		_done.emit()


## 按住才會倒帶，放開就停在那裡，再按接著倒。
func _rewind(delta: float) -> void:
	var holding := Input.is_action_pressed(&"interact")
	if holding != body.is_pressed(&"rewind"):
		body.press(&"rewind", 1.0 if holding else 0.0)
		Sfx.play(&"latch_bolt", -12.0)
	body.spin = -4.5 if holding else 0.0
	if not holding:
		return
	_held_time += delta
	if _held_time >= REWIND_SECONDS:
		body.spin = 0.0
		body.press(&"rewind", 0.0)
		Sfx.play(&"latch_bolt", -8.0)
		_done.emit()


## 瞄準往上往下就是把燈舉高放低；手臂多長，燈就只到得了多遠。
func _hold_lamp(delta: float) -> void:
	var rig: CharacterRig = (_player._visual as PlayerVisual).rig
	if rig == null or not rig.has_bone(&"arm_front_upper"):
		_lamp.global_position = _player.global_position + Vector2(-20.0, -40.0)
		return
	var shoulder := rig.bone(&"arm_front_upper").global_position
	if not GameplayLock.is_locked():
		var aim := AimInput.direction_from(_player, shoulder, Vector2.LEFT)
		_angle = lerpf(_angle, clampf(aim.y * LAMP_SWING, -LAMP_SWING, LAMP_SWING * 0.6), 1.0 - exp(-9.0 * delta))
	var arm := (rig.rest(&"arm_front_lower").length() + rig.rest(&"hand_front").length()) * rig.body_scale() * LAMP_REACH
	rig.place_hand(&"front", shoulder + Vector2(-cos(_angle), sin(_angle)) * arm, PI)
	var palm := rig.hand_contact_global(&"front")
	_lamp.global_position = palm if palm.is_finite() else shoulder


func _exit_tree() -> void:
	if is_instance_valid(_player):
		_player.set_avoidance_held(false)
		_player.set_noncombat_room(false)
	if is_instance_valid(_camera):
		_camera.release_presentation_focus(self)
