class_name DecoyRadio
extends Node2D
## 誘餌收音機（NE-404）：放在地上的手提收音機。玩家的子彈、近戰或爆炸打中就大聲播放 play_seconds 秒，
## 期間每隔一下叫範圍內還沒發現玩家的敵人走過來盯著看（Enemy.lure_to）；盯著看的敵人看不到背後的人。
## 播完就壞，只剩一台冒煙的空殼。敵人打不開。原點在地面上；用過了沒跟著檢查點保存。

signal started(radio: DecoyRadio)

enum State { IDLE, PLAYING, SPENT }

const GROUP := &"decoy_radios"
const BODY_SIZE := Vector2(18.0, 11.0)
## 播放中多久叫一次附近的敵人、多久響一聲雜訊（秒）。
const CALL_EVERY := 0.4
const STATIC_EVERY := 1.4
const ART := "res://art/props/drawn_fixtures/radio.png"
## 圖上每單位的像素、兩個喇叭與刻度窗在圖上的範圍（像素）、待機燈的位置。
const ART_DENSITY := 8.0
## 深色機身在暗處會糊成一塊：提亮到看得出喇叭與把手；播完就暗掉。
const ART_TONE := Color(1.9, 1.9, 1.9)
const SPENT_TONE := Color(0.9, 0.9, 0.9)
const SPEAKERS: Array[Rect2] = [Rect2(7, 37, 46, 46), Rect2(98, 37, 46, 46)]
const DIAL := Rect2(62, 29, 23, 7)
const LED := Vector2(57, 40)
const DIAL_COLOR := Color(1.0, 0.78, 0.4)
## 待機燈：暗處也找得到它（播完就熄）。
const STANDBY_COLOR := Color(0.45, 1.0, 0.6)
const WAVE_COLOR := Color(1.0, 0.82, 0.5, 0.55)
## 被打到時跳一下：跳多高（像素）、多久落回來（秒）、歪多少（弧度）。
const HOP_PIXELS := 3.0
const HOP_SECONDS := 0.28
const HOP_TILT := 0.16
## 待機燈慢慢亮、慢慢暗的週期（秒）。
const STANDBY_PERIOD := 2.6
const PROMPT_REACH := 240.0

var data: DecoyRadioData
var cell := Vector2i.ZERO
var state: State = State.IDLE
var health: HealthComponent
var hurtbox: Hurtbox

var _left := 0.0
var _call_in := 0.0
var _static_in := 0.0
var _time := 0.0
var _prompt: WorldPrompt
var _player_ref := PlayerRef.new()
var _glow: _Glow
var _art: Texture2D
var _hop := 0.0
var _hop_side := 1.0


func configure(p_data: DecoyRadioData, p_cell: Vector2i) -> void:
	data = p_data
	cell = p_cell


func _ready() -> void:
	if data == null:
		push_error("[DecoyRadio] 未指定 DecoyRadioData，已移除。")
		queue_free()
		return
	add_to_group(GROUP)
	_art = LitTextures.load_texture(ART, Vector2i(152, 89))
	_glow = _Glow.new()
	_glow.radio = self
	LightKit.mark_emissive(_glow)
	add_child(_glow)
	health = HealthComponent.new()
	add_child(health)
	health.setup(1, 0.0)
	health.died.connect(_on_hit)
	hurtbox = Hurtbox.new()
	add_child(hurtbox)
	hurtbox.setup(Combat.Team.ENEMY, health, BODY_SIZE + Vector2(4.0, 6.0), Vector2(0.0, -BODY_SIZE.y * 0.5 - 2.0))
	hurtbox.hit_material = &"metal"
	var hint := data.hint_for(Story.language)
	if not hint.is_empty():
		_prompt = WorldPrompt.new()
		_prompt.text = hint
		_prompt.once = data.hint
		_prompt.offset = Vector2(0.0, -BODY_SIZE.y - 22.0)
		_prompt.reach_check = _prompt_in_reach
		add_child(_prompt)
	SwayKick.listen(self, Rect2(-BODY_SIZE.x * 0.5, -BODY_SIZE.y, BODY_SIZE.x, BODY_SIZE.y))


func _prompt_in_reach() -> bool:
	if state != State.IDLE:
		return false
	var player := _player_ref.get_player(get_tree())
	return player != null and player.global_position.distance_to(global_position) <= PROMPT_REACH


func _on_hit(info: DamageInfo) -> void:
	grazed(global_position, info.knockback)
	play()


## 被子彈或刀打到：整台跳一下再落回原地。
func grazed(_at: Vector2, along: Vector2, _blade := false) -> void:
	if Settings.get_reduce_ui_motion():
		return
	_hop = 1.0
	_hop_side = -1.0 if along.x < 0.0 else 1.0
	set_process(true)


func is_playing() -> bool:
	return state == State.PLAYING


## 開始播放。已經播過就不做事；回傳有沒有開始。
func play() -> bool:
	if state != State.IDLE:
		return false
	state = State.PLAYING
	_left = data.play_seconds
	_call_in = CALL_EVERY
	_static_in = 0.0
	hurtbox.enabled = false
	if _prompt != null:
		_prompt.enabled = false
	Sfx.play(&"radio_on")
	call_enemies(self, data, _left + data.linger_seconds)  # 立刻叫一次：命中的頓格（hitstop）期間 _process 的 delta 是 0
	started.emit(self)
	set_process(true)
	return true


func _process(delta: float) -> void:
	_time += delta
	_glow.queue_redraw()
	if _hop > 0.0:
		_hop = move_toward(_hop, 0.0, delta / HOP_SECONDS)
		queue_redraw()
	elif state == State.SPENT:
		set_process(false)
	if state != State.PLAYING:
		return
	_left -= delta
	_call_in -= delta
	_static_in -= delta
	if _call_in <= 0.0:
		_call_in = CALL_EVERY
		call_enemies(self, data, maxf(_left, 0.0) + data.linger_seconds)
	if _static_in <= 0.0:
		_static_in = STATIC_EVERY
		Sfx.play(&"radio_playing")
	if _left <= 0.0:
		_spend()
	queue_redraw()


## 叫 source 附近的敵人過來盯 seconds 秒。會響的東西都用這一條（帶在身上的錄音機也是）。
static func call_enemies(source: Node2D, call_data: DecoyRadioData, seconds: float) -> void:
	for node in source.get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null:
			continue
		var offset := enemy.global_position - source.global_position
		if absf(offset.x) <= call_data.lure_radius and absf(offset.y) <= call_data.lure_height:
			enemy.lure_to(source.global_position, seconds)


func _spend() -> void:
	state = State.SPENT
	Fx.sparks(global_position + Vector2(0.0, -BODY_SIZE.y), DIAL_COLOR, 4, 80.0, 0.3)
	queue_redraw()
	_glow.queue_redraw()


func _draw() -> void:
	if data == null:
		return
	var playing := state == State.PLAYING
	var still := Settings.get_reduce_ui_motion()
	# 播放中機身隨低音輕輕震，喇叭跟著鼓動（減少介面動態時都不動）；被打到時跳一下。
	var tilt := sin(_hop * PI) * HOP_TILT * _hop_side
	var at := Vector2(sin(_time * 38.0) * 0.4 if playing and not still else 0.0, -sin(_hop * PI) * HOP_PIXELS)
	draw_set_transform(at + _corner().rotated(tilt), tilt, Vector2.ONE / ART_DENSITY)
	draw_texture(_art, Vector2.ZERO, ART_TONE if state != State.SPENT else SPENT_TONE)
	if playing and not still:
		for speaker in SPEAKERS:
			draw_texture_rect_region(_art, speaker.grow(2.5 * (0.5 + 0.5 * sin(_time * 12.0))), speaker, ART_TONE)
	draw_set_transform(Vector2.ZERO)


## 圖的左上角：機身底邊中點在原點。
func _corner() -> Vector2:
	return Vector2(-_art.get_width() * 0.5, -_art.get_height()) / ART_DENSITY


## 會發光的部分（待機燈、刻度窗、聲波）畫在自發光的子節點上：暗場裡也看得見，不被場景光影壓暗。
func _draw_glow(canvas: CanvasItem) -> void:
	if data == null:
		return
	var o := _corner() + Vector2(0.0, -sin(_hop * PI) * HOP_PIXELS)
	if state == State.IDLE:
		var breath := 1.0 if Settings.get_reduce_flashes() else 0.65 + 0.35 * sin(_time * TAU / STANDBY_PERIOD)
		var led := o + LED / ART_DENSITY
		canvas.draw_texture_rect(LightKit.soft_texture(), Rect2(led - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), false, Color(STANDBY_COLOR, 0.35 * breath))
		canvas.draw_circle(led, 0.45, LightKit.glow(STANDBY_COLOR, 1.6 * breath))
	elif state == State.PLAYING:
		canvas.draw_rect(Rect2(o + DIAL.position / ART_DENSITY, DIAL.size / ART_DENSITY), LightKit.glow(DIAL_COLOR, 1.3))
		# 聲波：兩側各兩道往外擴、逐漸淡掉的弧線（少量、克制）。
		var mid := Vector2(0.0, -BODY_SIZE.y * 0.4)
		for i in 2:
			var t := fposmod(_time * 1.6 + i * 0.5, 1.0)
			var r := 8.0 + t * 14.0
			var color := Color(WAVE_COLOR, WAVE_COLOR.a * (1.0 - t))
			canvas.draw_arc(mid, r, -0.5, 0.5, 6, color, 1.0)
			canvas.draw_arc(mid, r, PI - 0.5, PI + 0.5, 6, color, 1.0)


class _Glow:
	extends Node2D
	var radio: DecoyRadio

	func _draw() -> void:
		radio._draw_glow(self)
