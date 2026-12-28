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
const HEIGHTS := {"ledger": 11.0, "receipt": 9.0, "list": 9.5, "token": 5.0, "basket": 17.0, "notes": 5.0, "pouch": 10.0}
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
## 站直不做事；站直、只有頭往下看紙。
const UPRIGHT := &"upright"
const READ := &"read_upright"
## 拇指和食指捏著的手、拿著帳本的手（連帳本一起畫，拇指壓在封面上）：手腕在圖上哪裡、圖縮多少。
## 東西夾在兩張圖中間：art 畫在後面，over 畫在前面（沒寫 art 就用握法的名稱）。tip 是捏點，pin 是紙的捏點放在圖上哪裡。
## 遠側的手看到手心：整隻手 → 紙 → 拇指。靠鏡頭的手看到手背（握法名稱加 _front）：拇指 → 紙 → 手指和手背。
const FINGERS := {
	&"pinch": {"wrist": Vector2(2.1, 44.8), "scale": 0.05, "over": "pinch_thumb", "tip": Vector2(95.5, 32.2), "pin": Vector2(83.5, 37.2)},
	&"pinch_front": {"art": "near_pinch", "wrist": Vector2(19.7, 51.9), "scale": 0.05, "over": "near_pinch_over", "tip": Vector2(119.4, 37.6), "pin": Vector2(81.8, 36.7)},
	&"ledger_hand": {"wrist": Vector2(120, 238), "scale": 0.05, "over": "ledger_fingers"},
}
## 圖上的膚色是利息的，別人的手乘上這個。
const SKIN := {&"ch2_window_clerk": Color(1.2, 1.36, 1.55), &"banyan": Color(0.81, 0.82, 0.81), &"ch2_hawker": Color(1.05, 1.07, 0.98), &"resident": Color(0.93, 0.93, 0.95)}
## 手比利息小的人，捏著的手也照著縮小；用另一組線畫得比較粗的圖（_small），縮完線才不會斷。
const HAND_SIZE := {&"ch2_window_clerk": 0.72}
## 帳本的中心離手腕多遠（手掌朝前時）。
const LEDGER_MIDDLE := Vector2(-0.4, -5.5)
const SLIP_IN_BOOK := Vector2(80.0, 131.0)  ## 夾在帳本裡的名單，中心在帳本圖上哪裡
## 捏在手上的紙正面朝鏡頭：靠下的邊抵著手指根部（PIN），上面的字露出來；紙的中間在圖上哪裡、紙放大多少、兩個人各捏一邊時指尖隔多遠。
const PAPER_PIN := Vector2(4.5, 170.0)
const PAPER_MIDDLE := Vector2(75.5, 106.0)
const PAPER_SIZE := 0.9
const PAPER_LONG := 3.1
## 帳本抱在胸前：遠側的前臂橫過肚子、帳本下緣壓在手掌和前臂上、手指在封底後面、拇指壓著封面，書口靠著胸口。從腰的關節量，跟著胸口走。
const TUCK_HAND := Vector2(8.4, -1.8)
const TUCK_ANGLE := -0.02
## 簿子拿到面前翻：遠側的手托著，近側的手捏著書角；站著等這麼久才拿出來翻。
const OPEN_HAND := Vector2(8.9, -37.5)
const OPEN_ANGLE := -0.02
## 把名單夾進帳本：帳本往前送多少、捏著名單的手從哪裡推到哪裡（從他腳下算）。他的手臂只有 16 像素長，從上面或外側手腕轉不過去。
const BOOK_AWAY := Vector2(2.5, -2.0)
const SLIP_FROM := Vector2(5.8, -41.5)
const SLIP_TO := Vector2(8.0, -41.9)
const OPEN_PAGE := Vector2(12.3, -40.1)
const OPEN_AFTER := 1.3
## 雨停之前先變疏，他走慢，伸一隻手接雨，接不到才抬頭。
const THIN_SECONDS := 1.3
const THIN_RAIN := 0.5
const THIN_PACE := 0.6
const FEEL_RAIN := Vector2(11.0, -41.0)
## 停下來做事時鏡頭靠多近（平常拉遠到兩個人都裝得下）；凜一動就退回去。
const CLOSE_VIEW := 1.35
const CLOSE_HEIGHT := 40.0
const CLOSE_AFTER := 0.5
const CLOSE_SECONDS := 0.9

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
## 踢倒了罐子：雨大時他也聽得到。
var _clatter := false
var _roof: RoofClutter
var _was_airborne := false
var _said := {}
## 已經貼出來的收據（資料裡第幾張）。
var _pasted: Dictionary[int, bool] = {}
## 還沒說完的句子：說完才走下一步。
var _speaking := {}
var _heard_here := false
var _items := {}
## 每樣東西現在在誰的哪隻手、捏在離中心多遠的地方（面向右時）、歪多少、攤開多少（0.5＝對折）；寫了 at 就是夾在身上不動。
var _held := {}
var _close := 0.0
var _reading_book := false
var _still := 0.0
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
	process_priority = 60   # 排在人物擺好姿勢之後：東西跟著手走
	if _spec.has("handover") or not _playable:
		return
	Story.scene_finished.connect(func(id: StringName) -> void: _speaking.erase(id))
	EventBus.world_noise.connect(func(at: Vector2, _loudness: float) -> void: _loud_noise = _loud_noise or absf(at.x - _at()) < EARSHOT)
	_roof = RoofClutter.new()
	_roof.name = "RoofClutter"
	_roof.configure(_spec.get("clutter", {}), player)
	_roof.clattered.connect(func(at: Vector2) -> void: _clatter = absf(at.x - _at()) < EARSHOT)
	add_child(_roof)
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
			_home = (_npc.cell.x + 0.5) * 16.0   # 進場短片可能正讓他從別的地方走過來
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
		_lean_in(delta)
		_watch(true)


func _process(_delta: float) -> void:
	_carry()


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
	_hold_book()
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
	_open_book()


## 站在原地翻簿子，等凜回到雨棚上再走。
func _settle() -> void:
	state = State.WAIT
	_time = 0.0
	_noise = 0.0
	_loud_noise = false
	_clatter = false
	_npc.act(&"", UPRIGHT)


func _wait(delta: float) -> void:
	_pour(float(_spec["rain"]["loud"]), delta)
	if _time >= OPEN_AFTER and not _reading_book:
		_open_book()
	if _on_roof() and absf(player.global_position.x - _at()) <= float(_spec["gather"]):
		if _time >= PACK_UP and _speaking.is_empty():
			_tuck_book()
			_clatter = false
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
			var spells: Array = leg["loud"]
			var spell := float(spells[_spell % spells.size()])
			var thin := _sky_time >= spell - THIN_SECONDS and _speaking.is_empty()
			_pour(THIN_RAIN if thin else float(_spec["rain"]["loud"]), delta)
			if thin:
				_say("rain")
				if _npc.is_strolling():
					_npc.stroll_to(float(leg["x"]), float(_spec["speed"]) * THIN_PACE)
			if not _npc.is_strolling():
				if absf(_at() - float(leg["x"])) < 2.0:
					_arrive()
					return
				_npc.stroll_to(float(leg["x"]), float(_spec["speed"]))
			if _sky_time >= spell and (_speaking.is_empty() or _said_rain_now()):
				_spell += 1
				_sky_time = 0.0
				sky = Downpour.FADE
		Downpour.FADE:
			_pour(float(_spec["rain"]["quiet"]), delta)
			# 他站住，手伸出去接雨，接不到才慢慢把頭抬起來；抬起來以前都還來得及停。
			if _sky_time >= 0.1 and _npc.is_strolling():
				_npc.halt()
				_npc.turn(int(signf(float(leg["x"]) - _at())))
				_npc.act(&"", UPRIGHT)
				_reach(_npc, &"front", _npc.global_position + FEEL_RAIN * Vector2(_npc.looks(), 1.0), 0.45, -0.25)
			if _sky_step(0.75):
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
				_npc.act(&"", UPRIGHT)
				_release(_npc, &"front")
				_sky_time = 0.0
				sky = Downpour.LOUD
	if state == State.WALK and (_clatter or not _on_roof() and _in_sight()):
		_notice()


func _sky_step(at: float) -> bool:
	return _sky_time >= at and _sky_time - get_physics_process_delta_time() < at


## 還沒說完的只剩「雨變小了」這一句：雨不等它。
func _said_rain_now() -> bool:
	return _speaking.size() == 1 and _speaking.has(StringName(str(_spec["lines"]["rain"])))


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
	var moving := absf(player.velocity.x) > (NOISY if player.is_crouching else NOISY_STANDING) or airborne or _was_airborne or _roof.booming()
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
	_clatter = false
	caught += 1
	state = State.CAUGHT
	_time = 0.0
	_npc.halt()
	_npc.act(&"", UPRIGHT)
	_release(_npc, &"front")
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
	_npc.act(&"", UPRIGHT)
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
			_npc.act(&"", UPRIGHT)
			_item("receipt", _other, &"front").visible = false
			_item("token", _other, &"back").visible = false
		"window":
			_npc.act(&"", UPRIGHT)
			if _other != null:
				_other.act(&"", UPRIGHT)
			_item("list", _other if _other != null else _npc, &"front").visible = false
		"basket":
			_npc.act(&"", UPRIGHT)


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
		_fingers(_other, &"front", &"pinch")
		_reach(_other, &"front", seller + Vector2(-side * 11.0, -43.0), 0.5, -0.4)
		receipt.visible = true
		Sfx.play(&"foley_paper", -16.0)
	if _step(3.6):
		_reach(_npc, &"front", mine + Vector2(side * 11.0, -38.0), 0.7, -0.15)
	if _step(5.0):
		_reach(_other, &"front", seller + Vector2(-side * 3.0, -27.0), 0.4, 0.6)   # 捏著收回去，到腰邊才放手
		_reach(_other, &"back", seller + Vector2(-side * 4.0, -29.0), 0.4)
	if _step(5.4):
		receipt.visible = false
		_release(_other, &"front")
	if _step(5.8):
		token.visible = true
		_fingers(_other, &"back", &"pinch")
		_reach(_other, &"back", seller + Vector2(-side * 12.0, -41.0), 0.6)
	if _step(6.9):
		_fingers(_npc, &"front", &"pinch")
		_pass("token", _npc, &"front", Vector2.ZERO, 0.0, 0.15)
		Sfx.play(&"pickup", -16.0)
		_release(_other, &"back")
	if _step(7.3):
		_reach(_npc, &"front", mine + Vector2(side * 4.0, -33.0), 0.5)
	if _step(7.9):
		token.visible = false
		_open_book()   # 記一筆
		_other.act(&"", &"look_down")
	return 10.0


## 職員把名單從櫃檯上推出來，他伸手捏住靠自己的那一邊，拿回胸前低頭看，問完推進帳本裡夾著。
func _take_list(at: Vector2) -> float:
	var list: Sprite2D = _items.get("list")
	var clerk := _other
	var mine := _npc.global_position
	if _step(1.5):
		list.visible = true
		_pinch(clerk, &"front", at + Vector2(11.0, -2.2), 0.7)
		Sfx.play(&"foley_paper", -18.0)
	if _step(2.2):
		_npc.act(&"", READ)
		_pinch(clerk, &"front", at + Vector2(6.0, -2.2), 0.6)
		_pinch(_npc, &"front", at + Vector2(6.0 - PAPER_LONG, -2.2), 0.85)
	if _step(3.15):
		_take_paper("list", _npc, &"front")
		Sfx.play(&"foley_paper", -16.0)
	if _step(3.25):   # 兩個人都捏著，停兩格才放手
		_release(clerk, &"front")
	if _step(3.35):
		_pinch(_npc, &"front", mine + Vector2(9.0, -36.0), 0.85, -0.15)
	var side := Vector2(_npc.looks(), 1.0)
	if _step(5.2):   # 帳本開口朝自己：先往前送一點，名單拿到開口旁邊，紙尖先進封面後面
		list.z_index = _npc.contact_part(&"hand_back").z_index - 1
		_reach(_npc, &"back", mine + (OPEN_HAND + BOOK_AWAY) * side, 0.45, OPEN_ANGLE)
		_pinch(_npc, &"front", mine + SLIP_FROM * side, 0.45)
	if _step(5.75):   # 平平推進封面後面
		_pinch(_npc, &"front", mine + SLIP_TO * side, 0.45)
		Sfx.play(&"foley_paper", -15.0)
	if _step(6.3):
		_leave_in_book(list)
		Sfx.play(&"foley_paper", -18.0)
		_release(_npc, &"front")
	if _step(6.45):   # 帳本收回胸前
		_tuck_book()
	return 8.8


## 名單留在帳本裡，只露出一小條，跟著帳本走。
func _leave_in_book(list: Sprite2D) -> void:
	var book := _npc.contact_part(&"hand_back")
	var paper := list.texture
	list.queue_free()
	_drop("list")
	var slip := _sprite("list", book)
	if paper != null:   # 還是同一張紙：大小、亮度都不變
		slip.scale *= slip.texture.get_height() / float(paper.get_height())
		slip.texture = paper
	slip.scale /= float(FINGERS[&"ledger_hand"]["scale"])
	slip.position = SLIP_IN_BOOK - (FINGERS[&"ledger_hand"]["wrist"] as Vector2)
	slip.show_behind_parent = true
	_npc._actor.rig.bind_attachment(slip)


## 簿子放進吊籃，拉一下繩子，吊籃往上送進貨道。
func _send_book(at: Vector2) -> float:
	if _step(0.5):
		_reach(_npc, &"back", at + Vector2(-5.0, -4.0), 0.8, 0.1)
	if _step(1.6):
		_clamp_book()
		var book: Sprite2D = _items["ledger"]
		_drop("ledger")
		var here := book.global_position
		book.get_parent().remove_child(book)
		_rope.add_child(book)
		_rope.move_child(book, 0)
		book.z_index = 0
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
	if leg.has("after") and _other != null:
		_aftermath(_other, str(leg["after"]))
		_other = null   # 他還有自己的事要做，不跟著收手
	for key: String in ["receipt", "token", "list"]:
		if _items.has(key):
			(_items[key] as Sprite2D).queue_free()
			_drop(key)
	for hand: StringName in [&"front", &"back"]:
		if _other != null:
			_release(_other, hand)
	if _other != null:
		_other.act(&"")
	_other = null
	_release(_npc, &"front")
	_npc.act(&"", UPRIGHT)
	GameState.set_flag(StringName(str(leg["flag"])))
	GameState.request_story_save()
	stop += 1
	if stop < _stops.size():
		_settle()
		return
	_leave()
	_release(_npc, &"back")
	_npc.act(&"")
	_npc.stroll_to(_home)
	_say("gone")


## 又被收了一次錢的人，等他走開以後自己的反應：榕伯看著收據揉眼睛，小販指著他的背影、揮手不說了。
func _aftermath(who: NpcActor, kind: String) -> void:
	var receipt: Sprite2D = _items.get("receipt")
	var side := float(who.looks())
	if kind == "sink" and receipt != null:
		_items["kept"] = receipt
		_held["kept"] = _held["receipt"]
		_drop("receipt")
		await get_tree().create_timer(0.9, false).timeout   # 等他把帳本拿開
		if not is_instance_valid(who) or not is_inside_tree():
			return
		receipt.visible = true
		_fingers(who, &"front", &"pinch")
		_reach(who, &"front", who.global_position + Vector2(side * 9.0, -38.0), 0.6, -0.5)
		who.act(&"", READ)
	for beat: Array in ([[2.4, &"rub_eyes"], [2.6, &""]] if kind == "sink" else [[1.5, &"point"], [1.8, &"dismiss"], [1.6, &""]]):
		await get_tree().create_timer(float(beat[0]), false).timeout
		if not is_instance_valid(who) or not is_inside_tree():
			return
		if _items.has("kept") and kind == "sink":
			(_items["kept"] as Sprite2D).queue_free()
			_drop("kept")
			_release(who, &"front")
		who.turn(1 if _at() > who.global_position.x else -1)   # 他已經走到另一邊去了
		who.act(beat[1])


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


## angle 是手掌朝哪（照他面向的那一側算，0＝往前、負＝往上）。
func _reach(who: NpcActor, hand: StringName, at: Vector2, time: float, angle := 0.0) -> void:
	if who != null and at.is_finite():
		var to := at - who.global_position + Vector2(0.0, who.data.window_rise)
		who.reach({"hand": String(hand), "space": "actor", "to": [to.x, to.y], "angle": angle if who.looks() > 0 else PI - angle, "time": time})


func _release(who: NpcActor, hand: StringName) -> void:
	if who != null:
		_fingers(who, hand, &"")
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
	if _close > 0.0:
		var near := smoothstep(0.0, 1.0, _close)
		point = point.lerp(Vector2(_close_x(), floor_y - CLOSE_HEIGHT), near)
		view = lerpf(view, CLOSE_VIEW, near)
	if not is_instance_valid(_camera):
		if camera.acquire_presentation_focus(self, point, view):
			_camera = camera
	else:
		_camera.move_presentation_focus(self, point, view)


## 他停下來做事、凜也站著看的時候靠過去；凜一動就退回兩個人都看得到的遠近。
func _lean_in(delta: float) -> void:
	_still = _still + delta if player.velocity.length() < 4.0 and Input.get_axis(&"move_left", &"move_right") == 0.0 else 0.0
	var on := state == State.BUSINESS and _heard_here and _still >= CLOSE_AFTER
	_close = move_toward(_close, 1.0 if on else 0.0, delta / CLOSE_SECONDS)


func _close_x() -> float:
	return (_at() + (float(_stops[stop]["at"][0]) if _stops[stop].has("at") else _other.global_position.x if _other != null else _at())) * 0.5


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
	_items[id] = sprite
	if who != null:
		who.give(sprite, hand)
		_held[id] = {"who": who, "hand": hand, "off": Vector2.ZERO, "turn": 0.0, "art": id}
		var pinched := ART % (id + "_held")
		if ResourceLoader.exists(pinched):
			sprite.texture = load(pinched)
			sprite.centered = false
			sprite.offset = -PAPER_PIN
			_take_paper(id, who, hand)
	return sprite


func _drop(id: String) -> void:
	_items.erase(id)
	_held.erase(id)


## 紙換到這個人手上，夾在食指和拇指中間；位置每一格跟著捏點（_carry）。
func _take_paper(id: String, who: NpcActor, hand: StringName) -> void:
	var sprite: Sprite2D = _items[id]
	who.give(sprite, hand)
	_held[id].merge({"who": who, "hand": hand, "paper": true}, true)
	var part := who.contact_part(StringName("hand_%s" % hand))
	if part != null:
		sprite.z_index = part.z_index + 1


## 東西在手上的位置：馬上擺好，或用 _shift 在幾秒內移過去。
func _hold(id: String, off: Vector2, turn: float) -> void:
	if _held.has(id):
		(_held[id] as Dictionary).merge({"off": off, "turn": turn}, true)


func _shift(id: String, off: Vector2, turn: float, seconds: float) -> void:
	if not _held.has(id):
		return
	var from: Dictionary = (_held[id] as Dictionary).duplicate()
	var step := func(part: float) -> void:
		_hold(id, (from["off"] as Vector2).lerp(off, part), lerpf(from["turn"], turn, part))
	(_items[id] as Sprite2D).create_tween().tween_method(step, 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 換手的樣子：捏著、托著帳本，空字串是平常張開的手。膚色照那個人（SKIN）。
func _fingers(who: NpcActor, hand: StringName, shape: StringName) -> void:
	var sprite := who.contact_part(StringName("hand_%s" % hand)) if who != null else null
	if sprite == null or sprite.get_meta(&"fingers", &"") == shape:
		return
	if not sprite.has_meta(&"own"):
		sprite.set_meta(&"own", [sprite.texture, sprite.offset, sprite.scale])
	sprite.set_meta(&"fingers", shape)
	for held in sprite.get_children():
		held.queue_free()
	var own: Array = sprite.get_meta(&"own")
	if shape == &"":
		sprite.texture = own[0]
		sprite.offset = own[1]
		sprite.scale = own[2]
		sprite.modulate = Color.WHITE
		return
	var small := "_small" if _hand_size(who) < 1.0 else ""
	var way := _way(shape, hand)
	sprite.texture = load(ART % (str(way.get("art", shape)) + small))
	sprite.offset = -(way["wrist"] as Vector2)
	sprite.scale = Vector2.ONE * float(way["scale"]) * _hand_size(who)
	sprite.modulate = SKIN.get(StringName(who.data.rig_id), Color.WHITE)
	if way.has("over"):
		var over := Sprite2D.new()
		over.texture = load(ART % (str(way["over"]) + small))
		over.centered = false
		over.name = "Over"
		over.offset = sprite.offset
		over.z_index = 2
		over.use_parent_material = true
		sprite.add_child(over)


## 這隻手用這個握法的那一筆：靠鏡頭的手有自己的就用自己的。
static func _way(shape: StringName, hand: StringName) -> Dictionary:
	return FINGERS.get(StringName("%s_%s" % [shape, hand]), FINGERS[shape])


## 捏東西的指尖離手腕多遠（手掌朝前時）。
func _tip(who: NpcActor, hand: StringName) -> Vector2:
	var way := _way(&"pinch", hand)
	return ((way["tip"] as Vector2) - (way["wrist"] as Vector2)) * float(way["scale"]) * _hand_size(who)


func _hand_size(who: NpcActor) -> float:
	return HAND_SIZE.get(StringName(who.data.rig_id), 1.0)


## 捏東西的指尖伸到 to。
func _pinch(who: NpcActor, hand: StringName, to: Vector2, time: float, angle := 0.0) -> void:
	if who == null:
		return
	_fingers(who, hand, &"pinch")
	_reach(who, hand, to - _tip(who, hand).rotated(angle) * Vector2(who.looks(), 1.0), time, angle)


## 手上拿東西的那一點（世界座標）。
func _grip(who: NpcActor, hand: StringName) -> Vector2:
	var sprite := who.contact_part(StringName("hand_%s" % hand)) if who != null else null
	return (sprite.get_parent() as Node2D).to_global(_tip(who, hand)) if sprite != null and sprite.get_meta(&"fingers", &"") == &"pinch" else who.palm(hand) if who != null else Vector2.INF


## 兩個人都捏著的那一下：東西留在原地換到另一個人手上，再挪到他拿的樣子。
func _pass(id: String, who: NpcActor, hand: StringName, pin: Vector2, turn: float, seconds: float) -> void:
	var sprite: Sprite2D = _items[id]
	var side := Vector2(who.looks(), 1.0)
	var at := (sprite.global_position - _grip(who, hand)) * side
	var now := sprite.rotation * side.x
	who.give(sprite, hand)
	_held[id].merge({"who": who, "hand": hand}, true)
	_hold(id, (-at).rotated(-now), now)
	_shift(id, pin, turn, seconds)


## 帳本在遠側的手上：手和帳本是同一張圖。
func _hold_book() -> void:
	_fingers(_npc, &"back", &"ledger_hand")
	if _items.has("ledger"):
		(_items["ledger"] as Sprite2D).queue_free()
		_drop("ledger")


## 那隻手要空出來：帳本留在原處，用上臂夾著。
func _clamp_book() -> void:
	var side := Vector2(_npc.looks(), 1.0)
	var hand := _npc.contact_part(&"hand_back")
	var at := (hand.get_parent() as Node2D).to_global(LEDGER_MIDDLE) if hand != null else _npc.global_position + OPEN_HAND * side
	var sprite := _item("ledger", _npc, &"back")
	sprite.z_index = hand.z_index if hand != null else sprite.z_index
	sprite.flip_h = true   # 書背朝外，和拿在手上的那張一樣
	var list := hand.get_node_or_null(^"List") if hand != null else null
	if list != null:   # 夾著的名單留在帳本上
		list.reparent(sprite)
	_held["ledger"].merge({"at": (at - _npc.global_position) * side, "turn": TUCK_ANGLE}, true)
	_fingers(_npc, &"back", &"")
	_carry()


## 夾到腋下：遠側的手往回收，帳本跟著滑進上臂和身體中間。
func _tuck_book(seconds := 0.6) -> void:
	_reading_book = false
	_release(_npc, &"front")
	_npc.act(&"", UPRIGHT)
	_npc.reach({"hand": "back", "space": "chest", "to": [TUCK_HAND.x, TUCK_HAND.y], "angle": TUCK_ANGLE, "time": seconds})


## 從腋下拿到面前翻。
func _open_book(seconds := 0.7) -> void:
	_reading_book = true
	_npc.act(&"", READ)
	var side := Vector2(_npc.looks(), 1.0)
	_reach(_npc, &"back", _npc.global_position + OPEN_HAND * side, seconds, OPEN_ANGLE)
	_pinch(_npc, &"front", _npc.global_position + OPEN_PAGE * side, seconds, -0.5)


func _carry() -> void:
	for person: NpcActor in [_npc, _other]:   # 手指那一層和手一樣亮
		for side: StringName in [&"hand_front", &"hand_back"]:
			var part := person.contact_part(side) if is_instance_valid(person) else null
			if part != null and part.has_node(^"Over"):
				(part.get_node(^"Over") as Sprite2D).self_modulate = part.self_modulate
	for id: String in _held:
		var hold: Dictionary = _held[id]
		var who := hold["who"] as NpcActor
		if who == null:
			continue
		if hold.has("paper"):
			_follow_pinch(_items[id], who, hold["hand"])
			continue
		var side := Vector2(who.looks(), 1.0)
		var turn := float(hold["turn"])
		var at := who.global_position + (hold["at"] as Vector2) * side if hold.has("at") \
				else _grip(who, hold["hand"]) - (hold["off"] as Vector2).rotated(turn) * side
		if not at.is_finite():
			continue
		var sprite: Sprite2D = _items[id]
		sprite.global_position = at
		sprite.rotation = turn * side.x
		var size := float(HEIGHTS[hold["art"]]) / sprite.texture.get_height()
		sprite.scale = Vector2.ONE * size


## 紙的捏點放在手的捏點上：手小的人拿的是同一張紙。
func _follow_pinch(paper: Sprite2D, who: NpcActor, hand: StringName) -> void:
	var part := who.contact_part(StringName("hand_%s" % hand))
	if part == null or part.get_meta(&"fingers", &"") != &"pinch":
		return
	var way := _way(&"pinch", hand)
	paper.flip_h = who.looks() < 0   # 人面向左時手是翻過來的，紙上的字不要跟著翻
	paper.global_transform = part.global_transform * Transform2D(0.0, Vector2.ONE * PAPER_SIZE / _hand_size(who), 0.0, (way["pin"] as Vector2) - (way["wrist"] as Vector2))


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
