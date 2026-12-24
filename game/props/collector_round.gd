class_name CollectorRound
extends Node2D
## 跟著收帳人走一圈（NE-587）：利息拿著代收簿去收下一攤，凜在雨棚上面跟著他。
## 雨大時雨棚的聲音蓋得住腳步，雨一小他就站住抬頭聽，這時要停下來或蹲著慢慢走。
## 被發現不會打起來：他笑一笑走回上一攤，等凜回到雨棚上再出發。每收完一攤寫一個旗標，讀檔從那一攤接著走。
## 路線與台詞寫在 data/collector_round/，由 LevelData.collector_round 指定。

enum State { OFF, WAIT, WALK, BUSINESS, CAUGHT }
enum Downpour { LOUD, FADE, QUIET }

const CHAPTER := &"ch2_heron"
const STARTED := &"ch2_market_contact_done"
## 拿到代收簿、或已經查清楚的存檔：不必再跟一次。
const SKIP: Array[StringName] = [&"ch2_evidence_collection", &"ch2_market_reconciled"]
## 查帳結束：收據貼出來，利息看到凜就繞路。
const AFTER := &"ch2_original_ledger_taken"
const ART := "res://art/minigames/collector_round/%s.png"
## 每樣東西在世界裡多高（像素）。
const HEIGHTS := {"book": 11.0, "receipt": 9.0, "list": 11.0, "token": 5.0, "basket": 17.0}
## 快過這個速度的腳步在雨小的時候聽得到（蹲著走是 60）。
const NOISY := 72.0
## 站著走多快就聽得到；跟著他的步子走也算。
const NOISY_STANDING := 40.0
## 離他這麼近就用他的步子走，再遠一點就跑著跟上。
const PACE := Vector2(24.0, 96.0)
## 雨變小以後，出聲多久才會被聽到。
const NOTICE := 0.14
const EARSHOT := 235.0
## 走在地上被他看到的距離：雨小時他會回頭，雨大時只看得到前面。
const SEEN_TURNING := 200.0
const SEEN_AHEAD := 160.0
const SEEN_TOUCHING := 34.0
const PACK_UP := 0.9
const CAUGHT_SECONDS := 2.6
const CLIMB_HINT := 7.0
## 鏡頭拉遠到剛好裝得下雨棚上的凜和棚下的利息（全身），上下各留一點。
const HEAD := 58.0
const FRAME_TOP := 20.0
const FRAME_BOTTOM := 18.0
const FAR := 0.68
const AVOID := 118.0
const ROPE := Color("8a7450")
## 吊到頂的時候，籃口離雨棚多遠。
const BASKET_HANG := 44.0
const LOOK_UP := &"listen_up"

var player: Player
var state := State.OFF
var sky := Downpour.LOUD
var stop := 0
var caught := 0

var _spec: Dictionary = {}
var _stops: Array = []
var _playable := true
var _rain: RainLayer
var _rain_was := Vector2.ZERO
var _npc: NpcActor
var _home := 0.0
var _other: NpcActor
var _camera: LevelCamera
var _stand := 0.0
var _time := 0.0
var _sky_time := 0.0
var _spell := 0
var _noise := 0.0
var _loud_noise := false
var _was_airborne := false
var _said := {}
## 已經貼出來的收據（資料裡第幾張）。
var _pasted: Dictionary[int, bool] = {}
## 還沒說完的句子：說完才走下一步。
var _speaking := {}
var _heard_here := false
var _items := {}
var _rope: Node2D


static func read(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not parsed is Dictionary:
		push_error("[CollectorRound] %s：找不到或不是物件" % path)
		return {}
	if (parsed as Dictionary).has("handover"):
		return parsed
	for key: String in ["npc", "floor_y", "roof_y", "speed", "gather", "hear", "rain", "stops", "receipts", "lines", "cargo_x"]:
		if not (parsed as Dictionary).has(key):
			push_error("[CollectorRound] %s：缺少 %s" % [path, key])
			return {}
	for i in (parsed["stops"] as Array).size():
		var leg: Dictionary = parsed["stops"][i]
		if not leg.has_all(["flag", "kind", "npc", "x", "facing", "line", "loud", "quiet"]) or (leg["loud"] as Array).is_empty() \
				or not (parsed["lines"] as Dictionary).has(leg["line"]):
			push_error("[CollectorRound] %s：第 %d 站的資料不完整" % [path, i])
			return {}
	return parsed


static func scene_ids(path: String) -> PackedStringArray:
	var spec := read(path)
	if spec.has("handover"):
		return PackedStringArray([spec["handover"]["scene"]])
	return PackedStringArray((spec.get("lines", {}) as Dictionary).values())


static func flags(path: String) -> PackedStringArray:
	var list := PackedStringArray()
	for leg: Dictionary in read(path).get("stops", []):
		list.append(str(leg["flag"]))
	return list


func configure(path: String, p_player: Player, p_rain: RainLayer, p_playable: bool) -> bool:
	_spec = read(path)
	_stops = _spec.get("stops", [])
	_playable = p_playable
	player = p_player
	_rain = p_rain
	return not _spec.is_empty()


func _ready() -> void:
	process_physics_priority = 60   # 排在人物之後：東西跟著手走
	if _spec.has("handover") or not _playable:
		return
	Story.scene_finished.connect(func(id: StringName) -> void: _speaking.erase(id))
	EventBus.world_noise.connect(func(at: Vector2, _loudness: float) -> void: _loud_noise = _loud_noise or absf(at.x - _at()) < EARSHOT)
	# 早就拿到簿子的舊存檔：這一圈算走完，任務才會指到下一步。
	if SKIP.any(func(flag: StringName) -> bool: return GameState.has_flag(flag)):
		GameState.set_flag(StringName(str(_stops.back()["flag"])))
	while stop < _stops.size() and GameState.has_flag(StringName(str(_stops[stop]["flag"]))):
		stop += 1
	_paste_receipts()
	GameState.flag_changed.connect(_paste_receipts.unbind(2))


func _exit_tree() -> void:
	_leave()


func finished() -> bool:
	return GameState.has_flag(StringName(str(_stops.back()["flag"]))) or SKIP.any(func(flag: StringName) -> bool: return GameState.has_flag(flag))


func _physics_process(delta: float) -> void:
	if not _playable or not is_instance_valid(player):
		return
	if _spec.has("handover"):
		_hand_over()
		return
	if _npc == null:
		_npc = _find(str(_spec["npc"]))
		if _npc != null:
			_npc.set_meta(MapBubbles.LISTENED, true)
		_home = _at()
		return
	if state == State.OFF:
		if not finished() and GameState.has_flag(STARTED) and not Story.is_cinematic_active():
			_set_out()
		elif GameState.has_flag(AFTER):
			_avoid()
		return
	# 跟攤子的人說話時，利息和雨都等著。
	if Story.is_cinematic_active() or player.is_dead():
		_npc.halt()
		_watch(false)
		_carry()
		return
	_time += delta
	match state:
		State.WAIT:
			_wait(delta)
		State.WALK:
			_walk(delta)
		State.BUSINESS:
			_business(delta)
		State.CAUGHT:
			_let_her_pass(delta)
	if state != State.OFF:
		_carry()
		_watch(true)


# ---------------------------------------------------------------------------
# 出發、等待、走路
# ---------------------------------------------------------------------------

func _find(id: String) -> NpcActor:
	for node in get_tree().get_nodes_in_group(NpcActor.GROUP):
		if node is NpcActor and (node as NpcActor).data != null and String((node as NpcActor).data.id) == id:
			return node as NpcActor
	return null


func _at() -> float:
	return _npc.global_position.x if _npc != null else 0.0


func _on_roof() -> bool:
	return player.global_position.y < float(_spec["floor_y"]) - 100.0


## 上一攤的位置；還沒出發就是他自己的收款臺。
func _leg_start() -> float:
	return float(_stops[stop - 1]["x"]) if stop > 0 else _home


func _set_out() -> void:
	_npc.occupied = true
	if stop > 0:
		_npc.global_position.x = _leg_start()
	if _rain != null:
		_rain_was = Vector2(_rain.rain, _rain.swing)
		_rain.swing = 0.0
	_item("book", _npc, &"back")
	var last: Dictionary = _stops.back()
	_rope = Node2D.new()
	_rope.z_as_relative = false
	_rope.z_index = WorldLayers.PROPS + 2
	_rope.draw.connect(_draw_rope)
	add_child(_rope)
	_rope.position = Vector2(float(last["at"][0]), float(last["at"][1]))
	_sprite("basket", _rope).position.y = HEIGHTS["basket"] * 0.5
	_say("start")
	_settle()


## 站在原地翻簿子，等凜回到雨棚上再走。
func _settle() -> void:
	state = State.WAIT
	_time = 0.0
	_noise = 0.0
	_loud_noise = false
	_npc.act(&"", &"tablet")


func _wait(delta: float) -> void:
	_pour(float(_spec["rain"]["loud"]), delta)
	if _on_roof() and absf(player.global_position.x - _at()) <= float(_spec["gather"]):
		if _time >= PACK_UP and _speaking.is_empty():
			_npc.act(&"")
			state = State.WALK
			sky = Downpour.LOUD
			_sky_time = 0.0
	elif _time >= CLIMB_HINT and _speaking.is_empty():
		_say("climb")


func _walk(delta: float) -> void:
	var leg: Dictionary = _stops[stop]
	_sky_time += delta
	_keep_pace(signf(float(leg["x"]) - _at()))
	match sky:
		Downpour.LOUD:
			_pour(float(_spec["rain"]["loud"]), delta)
			if not _npc.is_strolling():
				if absf(_at() - float(leg["x"])) < 2.0:
					_arrive()
					return
				_npc.stroll_to(float(leg["x"]), float(_spec["speed"]))
			var spells: Array = leg["loud"]
			if _sky_time >= float(spells[_spell % spells.size()]) and _speaking.is_empty():
				_spell += 1
				_sky_time = 0.0
				sky = Downpour.FADE
				_say("rain")
		Downpour.FADE:
			_pour(float(_spec["rain"]["quiet"]), delta)
			# 雨聲一變小他就站住，慢慢把頭抬起來；抬起來以前都還來得及停。
			if _sky_time >= 0.35 and _npc.is_strolling():
				_npc.halt()
				_npc.turn(int(signf(float(leg["x"]) - _at())))
				_npc.act(LOOK_UP)
			if _sky_time >= float(_spec["rain"]["fade"]):
				_npc.halt()
				_sky_time = 0.0
				_noise = 0.0
				_loud_noise = false
				sky = Downpour.QUIET
		Downpour.QUIET:
			_pour(float(_spec["rain"]["quiet"]), delta)
			_listen(delta)
			if state == State.WALK and _sky_time >= float(leg["quiet"]):
				_npc.act(&"")
				_sky_time = 0.0
				sky = Downpour.LOUD
	if state == State.WALK and not _on_roof() and _in_sight():
		_notice()


## 往他走的方向按住，凜就走在他後面；落後太多才用跑的跟上。
func _keep_pace(way: float) -> void:
	var behind := (_at() - player.global_position.x) * way
	if absf(behind) >= PACE.y or Input.get_axis(&"move_left", &"move_right") * way <= 0.0:
		return
	var speed := float(_spec["speed"])
	player.pace_limit = lerpf(speed, player.tuning.run_speed, smoothstep(PACE.x, PACE.y, behind))


## 雨小的時候聽雨棚上的動靜：跑、跳、落地都算；停住或蹲著慢慢走就沒事。
func _listen(delta: float) -> void:
	var airborne := not player.is_on_floor()
	var moving := absf(player.velocity.x) > (NOISY if player.is_crouching else NOISY_STANDING) or airborne or _was_airborne
	_was_airborne = airborne
	if _on_roof() and moving and absf(player.global_position.x - _at()) < EARSHOT:
		_noise += delta
	if _noise >= NOTICE or _loud_noise:
		_notice()


func _in_sight() -> bool:
	var apart := player.global_position.x - _at()
	if absf(apart) < SEEN_TOUCHING:
		return true
	if sky == Downpour.QUIET:
		return absf(apart) < SEEN_TURNING
	var ahead := signf(float(_stops[stop]["x"]) - _at())
	return apart * ahead > 0.0 and absf(apart) < SEEN_AHEAD


## 雨勢往目標移；每秒的變化量讓整段轉換剛好是資料寫的秒數。
func _pour(target: float, delta: float) -> void:
	if _rain == null:
		return
	var span := float(_spec["rain"]["loud"]) - float(_spec["rain"]["quiet"])
	var seconds := float(_spec["rain"]["fade"] if target < _rain.rain else _spec["rain"]["rise"])
	_rain.rain = move_toward(_rain.rain, target, span / maxf(seconds, 0.1) * delta)


# ---------------------------------------------------------------------------
# 被發現
# ---------------------------------------------------------------------------

func _notice() -> void:
	caught += 1
	state = State.CAUGHT
	_time = 0.0
	_npc.halt()
	_npc.act(&"")
	_npc.turn(1 if player.global_position.x > _at() else -1)
	_npc.act(LOOK_UP)
	_speak("seen%d" % ((caught - 1) % 3 + 1))


## 他站著客套完，就走回上一攤去。
func _let_her_pass(delta: float) -> void:
	_pour(float(_spec["rain"]["loud"]), delta)
	if _time < CAUGHT_SECONDS or not _speaking.is_empty() or _npc.is_strolling():
		return
	if absf(_at() - _leg_start()) < 2.0:
		_settle()
		return
	_npc.act(&"")
	_npc.stroll_to(_leg_start(), float(_spec["speed"]) * 1.3)  # 大步走；再快就變成小跑


# ---------------------------------------------------------------------------
# 每一攤做什麼
# ---------------------------------------------------------------------------

func _arrive() -> void:
	var leg: Dictionary = _stops[stop]
	state = State.BUSINESS
	_time = 0.0
	_other = _find(str(leg["npc"]))
	_npc.turn(int(leg["facing"]))
	_heard_here = absf(player.global_position.x - _at()) <= float(_spec["hear"])
	if _heard_here:
		_say(str(leg["line"]))
	match str(leg["kind"]):
		"collect":
			_npc.act(&"greet")
			_item("receipt", _other, &"front").visible = false
			_item("token", _other, &"back").visible = false
		"window":
			_npc.act(&"", &"tablet")
			var list := _item("list", _npc, &"front")
			list.visible = false
		"basket":
			_npc.act(&"", &"tablet")


func _business(delta: float) -> void:
	_pour(float(_spec["rain"]["loud"]), delta)
	var leg: Dictionary = _stops[stop]
	var seconds := 0.0
	match str(leg["kind"]):
		"collect":
			seconds = _collect(int(leg["facing"])) if _other != null else 0.0
		"window":
			seconds = _take_list(Vector2(float(leg["at"][0]), float(leg["at"][1])))
		"basket":
			seconds = _send_book(Vector2(float(leg["at"][0]), float(leg["at"][1])))
	if _time >= seconds and not (_heard_here and not _speaking.is_empty()):
		_done_here()


## 攤主把蓋過章的收據舉給他看，他照樣伸手；攤主只好再付一次，他記進簿子。
func _collect(facing: int) -> float:
	var side := float(facing)
	var seller := _other.global_position
	var mine := _npc.global_position
	var receipt: Sprite2D = _items.get("receipt")
	var token: Sprite2D = _items.get("token")
	if _step(1.4):
		_reach(_other, &"front", seller + Vector2(-side * 11.0, -43.0), 0.5)
		receipt.visible = true
		Sfx.play(&"foley_paper", -16.0)
	if _step(3.6):
		_npc.act(&"open_palm")
	if _step(5.0):
		_release(_other, &"front")
		_reach(_other, &"back", seller + Vector2(-side * 4.0, -29.0), 0.4)
		_npc.act(&"")
		_reach(_npc, &"front", mine + Vector2(side * 12.0, -40.0), 0.7)
	if _step(5.4):
		receipt.visible = false
	if _step(5.8):
		token.visible = true
		_reach(_other, &"back", seller + Vector2(-side * 12.0, -41.0), 0.6)
	if _step(6.9):
		_npc.give(token, &"front")
		token.set_meta(&"holder", [_npc, &"front"])
		Sfx.play(&"pickup", -16.0)
		_release(_other, &"back")
	if _step(7.3):
		_release(_npc, &"front")
	if _step(7.9):
		token.visible = false
		_npc.act(&"", &"tablet")
		_other.act(&"", &"look_down")
	return 10.0


## 租攤窗口推出一張名單，他拿起來看一遍，夾進簿子裡。
func _take_list(at: Vector2) -> float:
	var list: Sprite2D = _items.get("list")
	if _time >= 0.9 and _time < 2.6:
		list.visible = true
		list.remove_meta(&"holder")
		list.global_position = at + Vector2(-9.0 * smoothstep(0.9, 1.8, _time), 0.0)
		list.rotation = 1.35
	if _step(0.9):
		Sfx.play(&"foley_paper", -18.0)
	if _step(1.6):
		_reach(_npc, &"front", at + Vector2(-9.0, -1.5), 0.7)
	if _step(2.6):
		list.rotation = 0.0
		list.set_meta(&"holder", [_npc, &"front"])
		_npc.act(&"", &"look_down")
		_reach(_npc, &"front", _npc.global_position + Vector2(9.0, -36.0), 0.7)
	if _step(6.2):
		_reach(_npc, &"front", _npc.palm(&"back"), 0.5)
	if _step(6.8):
		list.visible = false
		Sfx.play(&"foley_paper", -18.0)
		_release(_npc, &"front")
	return 7.6


## 簿子放進吊籃，拉一下繩子，吊籃往上送進貨道。
func _send_book(at: Vector2) -> float:
	var book: Sprite2D = _items.get("book")
	if _step(0.5):
		_reach(_npc, &"back", at + Vector2(-5.0, -4.0), 0.8)
	if _step(1.6):
		var here := book.global_position
		book.get_parent().remove_child(book)
		_rope.add_child(book)
		_rope.move_child(book, 0)
		book.z_index = 0
		_items.erase("book")
		book.global_position = here
		create_tween().tween_property(book, "position", Vector2(0.0, 2.0), 0.18).set_ease(Tween.EASE_IN)
		Sfx.play(&"foley_paper", -12.0)
		_release(_npc, &"back")
	if _step(2.4):
		_reach(_npc, &"front", at + Vector2(-3.0, -16.0), 0.45)
	if _step(3.0):
		_release(_npc, &"front")
		_npc.act(LOOK_UP)
		Sfx.play(&"brush_chain", -8.0)
	if _time <= 6.1:
		_rope.position.y = at.y - (at.y - float(_spec["roof_y"]) - BASKET_HANG) * smoothstep(3.0, 6.0, _time)
		_rope.queue_redraw()
	if _step(6.0):
		var away := create_tween()
		away.tween_property(_rope, "position:x", float(_spec["cargo_x"]), 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		away.parallel().tween_method(func(_part: float) -> void: _rope.queue_redraw(), 0.0, 1.0, 2.6)
		away.tween_callback(_rope.queue_free)
	return 8.7


func _done_here() -> void:
	var leg: Dictionary = _stops[stop]
	for key: String in ["receipt", "token", "list"]:
		if _items.has(key):
			(_items[key] as Sprite2D).queue_free()
			_items.erase(key)
	for hand: StringName in [&"front", &"back"]:
		_release(_npc, hand)
		if _other != null:
			_release(_other, hand)
	if _other != null:
		_other.act(&"")
	_other = null
	_npc.act(&"")
	GameState.set_flag(StringName(str(leg["flag"])))
	GameState.request_story_save()
	stop += 1
	if stop < _stops.size():
		_settle()
		return
	_leave()
	_npc.stroll_to(_home)
	_say("gone")


## 收工：雨、鏡頭與利息都還回去。
func _leave() -> void:
	if state == State.OFF:
		return
	state = State.OFF
	_watch(false)
	if is_instance_valid(_rain):
		_rain.rain = _rain_was.x
		_rain.swing = _rain_was.y
	if is_instance_valid(_npc):
		_npc.occupied = false


## 這一步的時間剛到（每一步只做一次）。
func _step(at: float) -> bool:
	return _time >= at and _time - get_physics_process_delta_time() < at


func _reach(who: NpcActor, hand: StringName, at: Vector2, time: float) -> void:
	if who != null and at.is_finite():
		var to := at - who.global_position
		who.reach({"hand": String(hand), "space": "actor", "to": [to.x, to.y], "angle": 0.0, "time": time})


func _release(who: NpcActor, hand: StringName) -> void:
	if who != null:
		who.reach({"hand": String(hand), "release": true, "time": 0.4})


# ---------------------------------------------------------------------------
# 收據貼出來以後
# ---------------------------------------------------------------------------

## 貼出來的收據：[x, y, 傾斜, 旗標]，沒寫旗標的等查帳結束。旗標一成立就貼上，讀檔回來還在。
func _paste_receipts() -> void:
	for i in (_spec["receipts"] as Array).size():
		var paper: Array = _spec["receipts"][i]
		if _pasted.has(i) or not GameState.has_flag(StringName(paper[3]) if paper.size() > 3 else AFTER):
			continue
		_pasted[i] = true
		var sprite := _sprite("receipt", self)
		sprite.z_as_relative = false
		sprite.z_index = WorldLayers.PROPS + 1
		sprite.position = Vector2(float(paper[0]), float(paper[1]))
		sprite.rotation = float(paper[2])


## 查完帳以後他看到凜就走開，走遠了就不見人影。
func _avoid() -> void:
	if _said.has("avoid"):
		if not _npc.is_strolling() and _npc.is_present():
			_npc.set_local_available(false)
		return
	var apart := _at() - player.global_position.x
	if absf(apart) < AVOID and _npc.is_present() and not Story.is_cinematic_active():
		_say("avoid")
		_npc.occupied = true
		_npc.stroll_to(_at() + 200.0 * (1.0 if apart >= 0.0 else -1.0))


## 拿到代收簿以後，燈仔和鷺在通訊裡接話。
func _hand_over() -> void:
	var rule: Dictionary = _spec["handover"]
	if GameState.has_flag(StringName(str(rule["has"]))) and not GameState.has_flag(StringName(str(rule["unless"]))) \
			and not Story.is_cinematic_active() and not player.is_dead() and player.is_on_floor():
		Story.play(StringName(str(rule["scene"])))


# ---------------------------------------------------------------------------
# 畫面
# ---------------------------------------------------------------------------

func _say(key: String) -> void:
	if not _said.has(key):
		_said[key] = true
		_speak(key)


func _speak(key: String) -> void:
	var id := StringName(str(_spec["lines"][key]))
	_speaking[id] = true
	Story.play(id, false)


func _watch(on: bool) -> void:
	if not on:
		if is_instance_valid(_camera):
			_camera.release_presentation_focus(self)
		_camera = null
		return
	# 上下兩層都要看得到：雨棚上的凜和底下的利息。
	var camera := _camera if is_instance_valid(_camera) else get_viewport().get_camera_2d() as LevelCamera
	if camera == null:
		return
	var toward := clampf((_at() - player.global_position.x) * 0.5, -110.0, 110.0)
	if _stand == 0.0 or player.is_on_floor():
		_stand = player.global_position.y   # 跳起來時鏡頭不跟著晃
	var floor_y := float(_spec["floor_y"])
	var top := minf(_stand, floor_y - 60.0) - HEAD - FRAME_TOP
	var bottom := floor_y + FRAME_BOTTOM
	var view := clampf(player.get_viewport_rect().size.y / camera.tuning.zoom / (bottom - top), FAR, 1.0)
	var point := Vector2(player.global_position.x + toward, (top + bottom) * 0.5)
	if not is_instance_valid(_camera):
		if camera.acquire_presentation_focus(self, point, view):
			_camera = camera
	else:
		_camera.move_presentation_focus(self, point, view)


func _sprite(id: String, parent: Node) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = id.capitalize()
	if ResourceLoader.exists(ART % id):
		sprite.texture = load(ART % id)
		sprite.scale = Vector2.ONE * float(HEIGHTS[id]) / sprite.texture.get_height()
	else:
		push_error("[CollectorRound] 缺少圖片 %s" % (ART % id))
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	parent.add_child(sprite)
	return sprite


func _item(id: String, who: NpcActor, hand: StringName) -> Sprite2D:
	var sprite := _sprite(id, self)
	if who != null:
		who.give(sprite, hand)
		sprite.set_meta(&"holder", [who, hand])
	_items[id] = sprite
	return sprite


func _carry() -> void:
	for sprite: Sprite2D in _items.values():
		if not sprite.has_meta(&"holder"):
			continue
		var holder: Array = sprite.get_meta(&"holder")
		var at := (holder[0] as NpcActor).palm(holder[1])
		if at.is_finite():
			sprite.global_position = at + Vector2(0.0, -HEIGHTS["receipt"] * 0.3 if sprite == _items.get("receipt") else 0.0)


func _draw_rope() -> void:
	# 棚下拉著一條繩子通到裝卸間，吊籃掛在滑輪上。
	var line := float(_spec["roof_y"]) + 22.0 - _rope.position.y
	var from := float(_stops.back()["at"][0]) - 26.0 - _rope.position.x
	_rope.draw_line(Vector2(from, line), Vector2(float(_spec["cargo_x"]) - _rope.position.x, line), ROPE, 1.2, true)
	for x: float in [-8.0, 8.0]:
		_rope.draw_line(Vector2(0.0, -12.0), Vector2(x, 1.0), ROPE, 0.9, true)
	_rope.draw_line(Vector2(0.0, -12.0), Vector2(0.0, line), ROPE, 1.1, true)
	_rope.draw_circle(Vector2(0.0, line), 2.4, Color("3a3530"), true, -1.0, true)
	_rope.draw_circle(Vector2(0.0, line), 1.0, ROPE, true, -1.0, true)
