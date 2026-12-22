class_name Checkpoint
extends Area2D
## 檢查點＝老式公共電話亭（NE-121）：世界裡的「錨點」。玩家走近、按互動鍵拿起話筒、撥給帳房，把現在的自己轉存一份；
## 死亡後在最近的亭子醒來。話筒裡永遠是那句標語「再來一次，沒關係」。
## 啟動後再按一次可以補滿彈藥、重新備份；只是路過不會啟動。亭子的外觀自己畫（玻璃、雨痕、發光招牌、話筒），
## 有待機、通話中、已啟動三種光色；從這個亭子重生時直接顯示為已啟動，並有一小段來電鈴聲與招牌閃動。
## 「登記完成」由亭子自己演（NE-494）：招牌螢幕像進度條一樣填滿、亮出勾號，亭子的光漲起再穩下來，一聲短音；
## 亭子上方一行字只是輔助（不用畫面上方的橫幅）。不鎖操作；已啟動的亭子再撥一次時更短、更輕。

## 亭子說了一句話（字幕）；測試與診斷用。
signal said(text: String)

## 互動範圍（玩家腳底往上），與提示文字出現的範圍一致。
const REACH := Vector2(52.0, 48.0)
const PROMPT_FIRST := "{interact} 撥號備份"
const PROMPT_AGAIN := "{interact} 再撥一次（補滿彈藥）"
const SLOGAN := "再來一次，沒關係。"
const COPY := {
	"first": [PROMPT_FIRST, "{interact} 電話をかけて復帰地点を記録", "{interact} Dial to set checkpoint"],
	"again": [PROMPT_AGAIN, "{interact} かけ直して弾薬を補充", "{interact} Redial to refill ammo"],
	"voice": [SLOGAN, "もう一度でいい。大丈夫。", "Try again, it's fine."],
	"set": ["已備份", "復帰地点を記録しました。", "Checkpoint set."],
	"refilled": ["已備份，彈藥補滿", "復帰地点を記録し、弾薬を補充しました。", "Checkpoint set. Ammo refilled."],
	# 第一次死亡（診間）後，醒來的那座亭子說的話（故事線的文字，NE-494 起由亭子自己說）。
	"registered": ["這座電話亭已經登記，之後死了會在這裡醒來。", "この電話ボックスは登録済みだ。これからは死んだら、ここで目を覚ます。", "This booth is now registered. If you die from here on, you'll wake up here."],
}
## 通話過程中各個時間點（占動作進度 0~1 的比例）：拿起話筒、三聲撥號音、話筒裡的錄音、掛上、備份完成。
const T_PICKUP := 0.26
const T_DIAL: Array[float] = [0.42, 0.5, 0.58]
const DIAL_SOUNDS: Array[StringName] = [&"phone_dial", &"phone_dial2", &"phone_dial3"]
const T_VOICE := 0.66
const T_HANGUP := 0.9
const T_DONE := 0.97
## 亭子的外形（原點在腳底正中央）。
const WIDTH := 28.0
const HEIGHT := 66.0
const GLASS_TOP := -55.0
## 電話機掛在亭子外牆（玩家站的那一側）的高度：機身頂到底、掛鉤。與撥號動作的肩膀高度對得上。
const UNIT_TOP := -50.0
const UNIT_HEIGHT := 15.0
## 撥號時玩家站在亭子外牆旁，離亭子中心的水平距離。
const STAND_DISTANCE := 23.0
const RAIN_STREAKS := 7
## 登記完成的演出長度（秒）：第一次撥、再撥一次（更短）。
const CONFIRM_FIRST := 1.3
const CONFIRM_AGAIN := 0.6
## 亭子上方字幕顯示多久（秒）。
const CAPTION_FIRST := 1.8
const CAPTION_AGAIN := 1.0
## 第一次死亡後在這座亭子醒來時的說明（「電話亭已登記」）顯示多久。
const CAPTION_NOTICE := 3.2
## 招牌螢幕在演出的前這一段像進度條一樣填滿，之後亮出勾號。
const FILL_PORTION := 0.45

var activated := false
## 要這個旗標成立才通電、可以撥號（NE-461：頭目後面的亭子在頭目倒下前不能用）；空字串＝一直可用。
## 沒通電的亭子沒有燈、招牌暗著、不出提示；旗標在這一趟成立時當場亮起。
var requires_flag: StringName = &""
## 亭子是場景擺設畫的（NE-572 的 B10）：自己不再畫一座，只留光、登記的演出與字幕。
var drawn_by_scenery := false

var _time := 0.0
var _light: PointLight2D
var _prompt: WorldPrompt
var _player_in_range := false
var _player_ref: WeakRef
## 通話中的已過秒數（負值＝沒在通話）與已經播過的事件。
var _call_t := -1.0
var _picked := false
var _dialed := 0
var _voiced := false
var _hung := false
## 話筒是不是離開了掛鉤（拿在玩家手上）、玩家站在哪一側（話筒裝在那一側的牆上）。
var _handset_out := false
var _side := -1
## 重生演出：剩餘秒數與是否已播過來電鈴聲。
var _rebirth := 0.0
var _rang := false
## 登記完成演出的已過秒數（負值＝沒有在演）與長度；這次是不是第一次撥。
var _confirm_t := -1.0
var _confirm_len := CONFIRM_FIRST
## 亭子字幕剩下的秒數（0＝顯示平常的撥號提示）。
var _caption_left := 0.0


func _ready() -> void:
	LightKit.mark_emissive(self)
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
	_light = LightKit.create_point_light(Palette.CYAN, 90.0, 0.0, true)
	_light.position = Vector2(0, -30)
	add_child(_light)
	_prompt = WorldPrompt.new()
	_prompt.text = _text("first")
	_prompt.radius = REACH.x * 0.5 + 6.0
	# 字幕顯示中就算玩家走開也讀得到；平常只在可以撥號時出現。
	_prompt.reach_check = func() -> bool: return _caption_left > 0.0 or interaction_available()
	_prompt.interaction_owner = self
	_prompt.offset = Vector2(0, -HEIGHT - 8.0)
	add_child(_prompt)
	Story.framing.register_target(self)
	# 從這個亭子重生時直接顯示為已啟動，並有一段來電鈴聲與招牌閃動。
	if GameState.checkpoint_applies(GameState.current_level_path) and GameState.checkpoint_position.distance_to(global_position) < 1.0:
		_set_active()
		_rebirth = 1.4
	_apply_state()


func _on_body_entered(body: Node2D) -> void:
	var player := Pickup.resolve_player(body)
	if player != null:
		_player_in_range = true
		_player_ref = weakref(player)
		Music.set_safe(self, true)


func _on_body_exited(body: Node2D) -> void:
	if Pickup.resolve_player(body) != null:
		_player_in_range = false
		Music.set_safe(self, false)


## 現在能不能撥號：玩家在範圍內、沒在通話、遊戲沒暫停。
func can_dial() -> bool:
	return interaction_available() and Story.framing.is_interaction_target(self)


## Participate in the same nearest-source selection as map conversations, without a cinematic preview.
func preview_available() -> bool:
	return false


## 這座亭子現在有沒有通電（requires_flag 成立或沒設）。
func is_powered() -> bool:
	return requires_flag == &"" or GameState.has_flag(requires_flag)


func interaction_available() -> bool:
	if not is_powered():
		return false
	var player := _player_ref.get_ref() as Player if _player_ref != null else null
	return _player_in_range and _call_t < 0.0 and not get_tree().paused and not GameplayLock.is_locked() \
			and is_instance_valid(player) and player.state == Player.State.NORMAL and not player.is_dead() and player.is_on_floor()


## 開始通話（按互動鍵時呼叫；測試也直接呼叫）。成功回傳 true。
func start_call(player: Player) -> bool:
	if player == null or _call_t >= 0.0 or GameplayLock.is_locked() or get_tree().paused or not is_powered():
		return false
	var face := 1 if global_position.x >= player.global_position.x else -1
	if not player.begin_phone_call(face):
		return false
	_player_ref = weakref(player)
	_side = -face
	_snap_beside(player, face)
	_call_t = 0.0
	_picked = false
	_dialed = 0
	_voiced = false
	_hung = false
	_prompt.enabled = false
	return true


## 玩家站到亭子外牆旁（電話機在那一側），讓手剛好夠到話筒；被牆擋住就留在原地。
func _snap_beside(player: Player, face: int) -> void:
	var target := Vector2(global_position.x - float(face) * STAND_DISTANCE, player.global_position.y)
	if absf(target.x - player.global_position.x) < 1.0:
		return
	if not player.test_move(player.global_transform, target - player.global_position):
		player.teleport_to(target)


func is_calling() -> bool:
	return _call_t >= 0.0


## 登記完成的演出還在進行（不鎖操作，只是亭子自己在演）。
func is_confirming() -> bool:
	return _confirm_t >= 0.0


## 亭子自己說一句話：顯示在亭子上方，過一段時間換回撥號提示。
func show_caption(text: String, seconds: float) -> void:
	_caption_left = seconds
	_prompt.text = text
	_prompt.enabled = true
	# 字幕屬於亭子本身，不跟著「目前選到的互動對象」藏起來。
	_prompt.interaction_owner = null
	said.emit(text)


func caption_text() -> String:
	return _prompt.text if _caption_left > 0.0 else ""


func _physics_process(_delta: float) -> void:
	# Use the same interaction tick as dropping objects, so one press has one target.
	if Input.is_action_just_pressed(&"interact") and can_dial():
		start_call(_player_ref.get_ref() as Player if _player_ref != null else null)


func _process(delta: float) -> void:
	_time += delta
	if _caption_left > 0.0:
		_caption_left = maxf(0.0, _caption_left - delta)
		if _caption_left <= 0.0:
			_prompt.text = _text("again" if activated else "first")
			_prompt.interaction_owner = self
			_prompt.enabled = _call_t < 0.0
	if _confirm_t >= 0.0:
		_confirm_t += delta
		if _confirm_t >= _confirm_len:
			_confirm_t = -1.0
	if _call_t >= 0.0:
		_tick_call(delta)
	if _rebirth > 0.0:
		_rebirth = maxf(0.0, _rebirth - delta)
		if not _rang and _rebirth < 1.1:
			_rang = true
			Sfx.play(&"phone_ring", -6.0)
	_update_light()
	queue_redraw()


## 通話時間線：玩家的撥號動作與這裡的聲音、話筒、備份是同一條進度。
func _tick_call(delta: float) -> void:
	_call_t += delta
	var player := _player_ref.get_ref() as Player if _player_ref != null else null
	if player == null or not is_instance_valid(player) or player.is_dead():
		_abort_call()
		return
	var p := player.phone_progress()
	if not _picked and p >= T_PICKUP:
		_picked = true
		_handset_out = true
		Sfx.play(&"phone_pickup", -3.0)
	while _dialed < T_DIAL.size() and p >= T_DIAL[_dialed]:
		Sfx.play(DIAL_SOUNDS[_dialed], -6.0)
		_dialed += 1
	if not _voiced and p >= T_VOICE:
		_voiced = true
		Sfx.play(&"phone_voice", -4.0)
		# 話筒裡的標語：第一次撥時顯示在亭子上方；再撥一次只有聲音（回訪更短）。
		if not activated:
			show_caption(_text("voice"), CAPTION_FIRST)
	if not _hung and p >= T_HANGUP:
		_hung = true
		_handset_out = false
		Sfx.play(&"phone_hangup", -3.0)
	if p >= T_DONE or not player.is_on_phone():
		_complete_call(player)


## 通話被打斷（玩家死亡或離開狀態）：話筒放回、不備份。
func _abort_call() -> void:
	_call_t = -1.0
	_handset_out = false
	_prompt.enabled = true


func _complete_call(player: Player) -> void:
	_call_t = -1.0
	_handset_out = false
	_prompt.enabled = true
	var first := not activated
	if first:
		_set_active()
		if GameState.difficulty.checkpoint_heals:
			player.health.heal(player.health.max_health)
	player.loadout.refill_all()
	GameState.set_checkpoint(global_position, player.checkpoint_snapshot(), WorldState.capture(get_tree()), Progression.snapshot())
	_play_confirm(first)


## 登記完成：亭子自己演（招牌填滿亮勾、光漲起再穩、一聲短音），上方一行字輔助。再撥一次時更短、更輕。
func _play_confirm(first: bool) -> void:
	_confirm_t = 0.0
	_confirm_len = CONFIRM_FIRST if first else CONFIRM_AGAIN
	Sfx.play(&"ui_confirm", -4.0 if first else -10.0)
	UiCue.fire(&"ui_save", self)
	if first:
		Fx.flash_light(global_position + Vector2(0, -30), Palette.CYAN, 120.0, 1.6, 0.45)
	show_caption(_text("set" if first else "refilled"), CAPTION_FIRST if first else CAPTION_AGAIN)


func _set_active() -> void:
	activated = true
	if _caption_left <= 0.0:
		_prompt.text = _text("again")
	_apply_state()


func _text(key: String) -> String:
	return copy_text(key)


## 亭子的文字（中日英三語，依目前的劇本語言）。
static func copy_text(key: String) -> String:
	return COPY[key][maxi(0, StoryLocale.LANGUAGES.find(Story.language))]


func _apply_state() -> void:
	if _light != null:
		_light.energy = 0.9 if activated else 0.3


## 光色與亮度：待機時微弱不穩定地閃，通話中呼吸，已啟動穩定偏亮，重生時招牌閃動。
func _update_light() -> void:
	if _light == null:
		return
	_light.visible = is_powered()
	var energy := 0.9 if activated else 0.28 + 0.06 * sin(_time * 3.1) + (0.06 if fmod(_time, 3.7) < 0.08 else 0.0)
	if _call_t >= 0.0:
		energy = 1.2 + 0.25 * sin(_time * 14.0)
	if _rebirth > 0.0:
		energy += 0.6 * absf(sin(_time * 18.0)) * minf(1.0, _rebirth)
	if _confirm_t >= 0.0:
		# 光先漲起再穩到已啟動的亮度；再撥一次時漲得較少。
		var k := clampf(_confirm_t / _confirm_len, 0.0, 1.0)
		energy += (0.9 if _confirm_len >= CONFIRM_FIRST else 0.45) * sin(PI * minf(1.0, k * 1.6)) * (1.0 - k)
	_light.energy = energy


# ---------------------------------------------------------------------------
# 外觀
# ---------------------------------------------------------------------------

func _draw() -> void:
	if drawn_by_scenery:
		if _confirm_t >= 0.0:
			_draw_confirm(clampf(_confirm_t / _confirm_len, 0.0, 1.0))
		return
	var half := WIDTH * 0.5
	var lit := activated or _call_t >= 0.0
	var powered := is_powered()
	var accent := Palette.CYAN if lit else Palette.CYAN_DIM
	var pulse := 0.5 + 0.5 * sin(_time * 4.0)
	# 內部的光：從上往下漸淡的青色，已啟動較亮；沒通電時只剩一點反光。
	var inner_alpha := (0.5 + 0.12 * pulse) if lit else (0.2 + 0.04 * sin(_time * 3.1) if powered else 0.06)
	var inner_top := Color(accent.r, accent.g, accent.b, inner_alpha)
	var inner_bottom := Color(accent.r, accent.g, accent.b, inner_alpha * 0.25)
	var glass := _rounded(Rect2(-half + 3.0, GLASS_TOP, WIDTH - 6.0, -GLASS_TOP - 5.0), 3.0)
	draw_polygon(glass, _gradient(glass, GLASS_TOP, -5.0, inner_top, inner_bottom))
	# 牆上的電話機（裝在玩家站的那一側）：機身、撥號盤、掛鉤上的話筒（拿起來時只剩電線）。
	var unit_x := _side * (half + 3.0)
	var unit_y := UNIT_TOP + 6.0
	draw_polygon(_rounded(Rect2(unit_x - 4.5, UNIT_TOP + 4.0, 9.0, UNIT_HEIGHT), 2.0), PackedColorArray([Color("1a1e28")]))
	draw_polyline(_close(_rounded(Rect2(unit_x - 4.5, UNIT_TOP + 4.0, 9.0, UNIT_HEIGHT), 2.0)), frame_edge_color(), 0.7)
	draw_circle(Vector2(unit_x, unit_y + 6.0), 2.4, Color("0c0e14"))
	draw_arc(Vector2(unit_x, unit_y + 6.0), 2.4, 0.0, TAU, 12, LightKit.glow(accent, 1.4) if lit else accent.darkened(0.2), 0.8)
	if _handset_out:
		var sway := sin(_time * 5.0) * 1.5
		draw_polyline(PackedVector2Array([Vector2(unit_x, unit_y + 12.0), Vector2(unit_x + _side * 1.5 + sway, unit_y + 17.0), Vector2(unit_x + _side * 3.0, unit_y + 21.0 + sway)]), Color("2a2f3c"), 1.0)
	else:
		draw_polygon(_rounded(Rect2(unit_x - 5.5, UNIT_TOP - 1.0, 11.0, 4.0), 2.0), PackedColorArray([Color("262b38")]))
		draw_circle(Vector2(unit_x - 4.5, UNIT_TOP + 1.0), 2.2, Color("303644"))
		draw_circle(Vector2(unit_x + 4.5, UNIT_TOP + 1.0), 2.2, Color("303644"))
	# 玻璃的反光與雨痕。
	draw_polygon(PackedVector2Array([Vector2(-half + 4.0, -9.0), Vector2(-half + 8.0, -9.0), Vector2(-half + 16.0, GLASS_TOP + 2.0), Vector2(-half + 12.0, GLASS_TOP + 2.0)]), PackedColorArray([Color(1, 1, 1, 0.07)]))
	draw_polygon(PackedVector2Array([Vector2(half - 10.0, -9.0), Vector2(half - 8.0, -9.0), Vector2(half - 4.0, GLASS_TOP + 2.0), Vector2(half - 6.0, GLASS_TOP + 2.0)]), PackedColorArray([Color(1, 1, 1, 0.05)]))
	for i in RAIN_STREAKS:
		var x := -half + 5.0 + float(i) * (WIDTH - 10.0) / float(RAIN_STREAKS - 1) + sin(float(i) * 2.7) * 1.2
		var travel := fmod(_time * (9.0 + float(i % 3) * 4.0) + float(i) * 11.0, -GLASS_TOP - 8.0)
		var y := GLASS_TOP + 3.0 + travel
		draw_line(Vector2(x, y), Vector2(x - 0.4, minf(-6.0, y + 4.0 + float(i % 2) * 3.0)), Color(0.75, 0.9, 1.0, 0.28), 0.8)
	# 框：左右立柱、底座、頂蓋（切角，不是方塊）。
	var frame := Color("20242f")
	var frame_edge := Color("3a4152")
	draw_polygon(PackedVector2Array([Vector2(-half, 0.0), Vector2(half, 0.0), Vector2(half - 1.5, -5.0), Vector2(-half + 1.5, -5.0)]), PackedColorArray([frame]))
	draw_polygon(PackedVector2Array([Vector2(-half, -5.0), Vector2(-half + 3.0, -5.0), Vector2(-half + 3.0, GLASS_TOP), Vector2(-half + 1.0, GLASS_TOP)]), PackedColorArray([frame]))
	draw_polygon(PackedVector2Array([Vector2(half, -5.0), Vector2(half - 3.0, -5.0), Vector2(half - 3.0, GLASS_TOP), Vector2(half - 1.0, GLASS_TOP)]), PackedColorArray([frame]))
	draw_line(Vector2(-half + 3.0, -28.0), Vector2(half - 3.0, -28.0), frame_edge, 1.0)  # 玻璃中間的橫框
	var roof := PackedVector2Array([Vector2(-half - 1.5, GLASS_TOP), Vector2(half + 1.5, GLASS_TOP), Vector2(half - 1.0, GLASS_TOP - 3.0), Vector2(half - 4.0, -HEIGHT + 1.0), Vector2(-half + 4.0, -HEIGHT + 1.0), Vector2(-half + 1.0, GLASS_TOP - 3.0)])
	draw_polygon(roof, PackedColorArray([frame]))
	draw_polyline(PackedVector2Array([roof[0], roof[1], roof[2], roof[3], roof[4], roof[5], roof[0]]), frame_edge, 0.8)
	# 招牌：發光的小方窗，裡面一支話筒的剪影；重生時閃動。
	var sign_color := LightKit.glow(accent, 1.6 + 0.3 * pulse) if lit else Color(accent.r, accent.g, accent.b, 0.55 + 0.2 * sin(_time * 3.1))
	if not powered:
		sign_color = Color(0.22, 0.26, 0.32, 0.9)
	if _rebirth > 0.0 and int(_time * 10.0) % 2 == 0:
		sign_color = LightKit.glow(Palette.WHITE, 1.8)
	var sign_box := _rounded(Rect2(-9.0, -HEIGHT + 4.0, 18.0, 7.0), 2.0)
	draw_polygon(sign_box, PackedColorArray([Color(0.04, 0.06, 0.1, 0.95)]))
	draw_polyline(_close(sign_box), sign_color, 0.9)
	if _confirm_t >= 0.0:
		_draw_confirm(clampf(_confirm_t / _confirm_len, 0.0, 1.0))
		return
	draw_polyline(PackedVector2Array([Vector2(-5.0, -HEIGHT + 9.0), Vector2(-3.4, -HEIGHT + 6.6), Vector2(3.4, -HEIGHT + 6.6), Vector2(5.0, -HEIGHT + 9.0)]), sign_color, 1.1)


## 招牌螢幕的登記演出：前段由左往右填滿（像進度條），之後亮出勾號、最後淡回話筒圖示。
func _draw_confirm(k: float) -> void:
	var inner := Rect2(-7.5, -HEIGHT + 5.5, 15.0, 4.0)
	var bright := LightKit.glow(Palette.CYAN, 1.8)
	if k < FILL_PORTION:
		var fill := inner.size.x * smoothstep(0.0, 1.0, k / FILL_PORTION)
		draw_rect(Rect2(inner.position, Vector2(fill, inner.size.y)), Color(bright, 0.85))
		return
	var fade := 1.0 - smoothstep(0.75, 1.0, k)
	var check := Color(LightKit.glow(Palette.WHITE, 1.6), fade)
	draw_polyline(PackedVector2Array([Vector2(-3.0, -HEIGHT + 7.6), Vector2(-0.8, -HEIGHT + 9.4), Vector2(3.6, -HEIGHT + 5.6)]), check, 1.2)


## 地圖 JSON 的 locked_checkpoints（[{"cell": [欄, 列], "flag": 旗標}, ...]）：回傳 {腳底座標: 旗標}。
## 格式不對、或那一格沒有電話亭的那一筆記錄是哪一筆後略過（那座亭子照常可用）。
static func locks_from_layout(value: Variant, layout: LevelLayout, where: String) -> Dictionary:
	var locks := {}
	if value == null:
		return locks
	if not value is Array:
		push_error("[Checkpoint] %s 的 locked_checkpoints 不是清單，略過" % where)
		return locks
	for index in (value as Array).size():
		var entry: Variant = value[index]
		var cell: Variant = entry.get("cell") if entry is Dictionary else null
		var flag: Variant = entry.get("flag") if entry is Dictionary else null
		if not (cell is Array and (cell as Array).size() == 2 and flag is String and not (flag as String).is_empty()):
			push_error("[Checkpoint] %s 的 locked_checkpoints 第 %d 筆要有 cell（[欄, 列]）與 flag，略過" % [where, index])
			continue
		var feet := layout.cell_to_feet(int(cell[0]), int(cell[1]))
		if not layout.checkpoints.has(feet):
			push_error("[Checkpoint] %s 的 locked_checkpoints 第 %d 筆 %s 那一格沒有電話亭，略過" % [where, index, cell])
			continue
		locks[feet] = StringName(flag)
	return locks


## locked_checkpoints 裡寫了 "scenery": true 的亭子（擺設已經畫好的）：回傳 {腳底座標: 旗標}。格式錯誤由 locks_from_layout 回報。
static func scenery_from_layout(value: Variant, layout: LevelLayout) -> Dictionary:
	var booths := {}
	for entry: Variant in (value if value is Array else []):
		if entry is Dictionary and entry.get("scenery") is bool and entry["scenery"] and entry.get("cell") is Array and (entry["cell"] as Array).size() == 2:
			booths[layout.cell_to_feet(int(entry["cell"][0]), int(entry["cell"][1]))] = StringName(str(entry.get("flag", "")))
	return booths


static func frame_edge_color() -> Color:
	return Color("3a4152")


## 圓角矩形的頂點（y 往上為負，所以 size.y 為負時由下往上）。
static func _rounded(rect: Rect2, radius: float, steps := 4) -> PackedVector2Array:
	var r := rect.abs()
	var out := PackedVector2Array()
	var corners := [
		[Vector2(r.position.x + r.size.x - radius, r.position.y + radius), -PI * 0.5],
		[Vector2(r.position.x + r.size.x - radius, r.position.y + r.size.y - radius), 0.0],
		[Vector2(r.position.x + radius, r.position.y + r.size.y - radius), PI * 0.5],
		[Vector2(r.position.x + radius, r.position.y + radius), PI],
	]
	for corner: Array in corners:
		for i in steps + 1:
			var a: float = float(corner[1]) + (PI * 0.5) * float(i) / float(steps)
			out.append((corner[0] as Vector2) + Vector2.RIGHT.rotated(a) * radius)
	return out


static func _close(points: PackedVector2Array) -> PackedVector2Array:
	var closed := points.duplicate()
	if not points.is_empty():
		closed.append(points[0])
	return closed


## 依每個頂點的 y 在上下兩色之間內插的頂點色。
static func _gradient(points: PackedVector2Array, y_top: float, y_bottom: float, top: Color, bottom: Color) -> PackedColorArray:
	var colors := PackedColorArray()
	for point in points:
		colors.append(top.lerp(bottom, clampf((point.y - y_top) / (y_bottom - y_top), 0.0, 1.0)))
	return colors
