class_name WalkCompanion
extends Node
## 一個人帶主角走一段路（NE-687）：她走在前面半步，主角停她也停、回頭看，走回頭她站著等，主角跑到前面太遠就喊一聲、加快腳步。
## 走在前面，鏡頭往前看時她才一直在畫面裡。不鎖操作：往同一個方向走時主角的速度配合她（Player.pace_limit），衝刺或跳開照樣跑得掉。
## 內容寫在地圖 JSON 的 walk_along：npc 人物資料路徑；after 有這個旗標才開始；unless 有這個旗標就不走；to 走到哪一欄；
##   out（選填）走到底就出去並寫這個旗標，下一區接著走；
##   from、through（選填，接著走的那一區）她先出來站在 from 這一欄等；主角先跑出來的話，她隔一下從畫面左邊外走進來並寫 through。
##     已經有 through、又不是剛剛一起走出來的（讀檔、回頭再來），她就在原本的位置；
##   speed 走路速度；call（選填）落後太多時喊的場景；say（選填）走到一起之後才講的場景，照順序挑第一個條件成立的；off（選填）出門不穿的部件（例如圍裙）。

## 走在前面多遠；再多出這麼多就停下來等（像素）。
const LEAD := 26.0
const SLACK := 26.0
## 主角站住時她如果落在後面，走到身邊這麼遠就好。
const BESIDE := 24.0
## 到了以後跟主角隔開一步；主角還往前走就多走幾步讓出位置，最多讓這麼遠。貼到 CLOSE 以內才再讓。
const ROOM := 40.0
const ROOM_MAX := 24.0
const CLOSE := 30.0
## 主角到了目的地附近：她自己走完最後幾步，不用等主角再往前。
const NEAR := 72.0
## 落後多少喊人；追到身邊以後才會再喊一次。HURRY 是落後時最快的倍率（不會快到變成小跑）。
const CALL := 150.0
const HURRY := 1.2
## 兩個人走在一起（相距這麼近）多久才開口。
const TOGETHER := 64.0
const SAY_AFTER := 0.5
## 主角站住多久她才跟著收步；站住多久才轉過去看。
const SETTLE := 0.12
const LOOK := 0.45
## 她還沒走到前面時，主角放慢到這個比例讓她過。
const YIELD := 0.8
## 主角超前這段距離內，速度從配合她放回全速。
const PACE := Vector2(60.0, 130.0)
## 主角先出門時她多久才跟出來：門關上再開，加上她落後的那一段（秒，有上限）；從畫面外這個位置走進來。
const DOOR := 0.7
const MAX_BEHIND := 3.0
const OFFSCREEN := -24.0

## 她剛剛先走出上一區。
static var _led := false
## 主角離開上一區時她還差幾秒走到門口。
static var _behind := 0.0

var npc: NpcActor
var player: Player
var walking := false
var calls := 0

var _spec: Dictionary = {}
var _to := 0.0
var _from := NAN
var _still := 0.0
var _wait := 0.0
var _may_call := true
var _beside := 0.0
var _said := false
## 她往哪一邊走；走到了以後還記得自己是從哪一邊來的。
var _way := 1.0
var _there := false


static func attach(level: Level, layout: LevelLayout) -> void:
	var raw: Variant = level.data.load_layout_value("walk_along")
	if raw == null:
		return
	var where := "%s（%s）walk_along" % [level.data.id, level.data.layout_path]
	if not raw is Dictionary or not raw.get("npc") is String or not raw.get("after") is String \
			or typeof(raw.get("to")) not in [TYPE_INT, TYPE_FLOAT] or typeof(raw.get("from", 0)) not in [TYPE_INT, TYPE_FLOAT]:
		push_error("[WalkCompanion] %s 需要 npc、after 與 to，這段路不走" % where)
		return
	var companion := WalkCompanion.new()
	companion.name = "WalkCompanion"
	companion._spec = raw
	companion.player = level.player
	for node in level.get_tree().get_nodes_in_group(NpcActor.GROUP):
		if level.is_ancestor_of(node) and node is NpcActor and node.data != null and node.data.resource_path == raw["npc"]:
			companion.npc = node
	if companion.npc == null:
		push_error("[WalkCompanion] %s 找不到人物 %s，這段路不走" % [where, raw["npc"]])
		companion.free()
		return
	companion._to = (float(raw["to"]) + 0.5) * layout.tile_size
	if raw.has("from"):
		companion._from = (float(raw["from"]) + 0.5) * layout.tile_size
	level.add_child(companion)


func _ready() -> void:
	if is_nan(_from):
		return
	var led := _led
	_led = false
	if _flagged(&"after"):
		_change()  # 走過來以後再讀檔也是同一身衣服
	if led and _due():
		npc.global_position.x = _from
		_begin()
	elif _flagged(&"through"):
		queue_free()
	elif _due():
		npc.set_local_available(false)
		npc.global_position.x = OFFSCREEN  # 淡出時人已經在畫面外，不會在原本的位置閃一下
		_wait = DOOR + _behind


func _physics_process(delta: float) -> void:
	if not is_instance_valid(npc) or not is_instance_valid(player) or player.is_dead():
		return
	if not walking:
		if not _due() or Story.is_cinematic_active():
			return
		_wait -= delta
		if _wait > 0.0:
			return
		_begin()
	_step(delta)


func _due() -> bool:
	return _flagged(&"after") and not _flagged(&"unless")


func _flagged(key: StringName) -> bool:
	var flag := str(_spec.get(key, ""))
	return not flag.is_empty() and GameState.has_flag(StringName(flag))


func _write(key: StringName) -> void:
	var flag := str(_spec.get(key, ""))
	if not flag.is_empty():
		GameState.set_flag(StringName(flag))


func _begin() -> void:
	walking = true
	npc.occupied = true
	npc.acting = true
	npc.stand_easy()
	_change()
	npc.set_local_available(true)
	_write(&"through")


## 出門不穿的部件拿掉。
func _change() -> void:
	for part: Variant in _spec.get("off", []):
		npc.show_part(StringName(str(part)), false)


func _step(delta: float) -> void:
	var at := npc.global_position.x
	if _there:
		_keep_room(at)
		return
	var way := signf(_to - at)
	if absf(_to - at) < 3.0:
		_arrive()
		return
	_way = way
	var lead := (at - player.global_position.x) * way
	var speed := float(_spec.get("speed", NpcActor.ENTER_SPEED))
	var near := absf(_to - player.global_position.x) < NEAR
	_still = 0.0 if near or player.velocity.x * way > 8.0 else _still + delta
	_behind = minf(absf(_to - at) / speed, MAX_BEHIND)
	_keep_pace(way, -lead, speed)
	_call_out(-lead)
	_beside = _beside + delta if absf(lead) < TOGETHER else 0.0
	if _beside > SAY_AFTER:
		_say()
	var together := _still <= SETTLE
	if npc.is_strolling():
		if (together and (near or lead < LEAD + SLACK)) or (not together and lead < -BESIDE):
			var goal := _to if together else player.global_position.x - way * BESIDE
			npc.stroll_to(goal if (goal - at) * way > 2.0 else at + way * 2.0, minf(npc.walk_speed(), speed * clampf(1.0 + (LEAD - lead) / 60.0, 0.7, HURRY)))
		else:
			npc.halt()
			npc.stand_easy()
	elif near or (together and lead < LEAD) or lead < -BESIDE - SLACK:
		npc.stroll_to(_to if together else player.global_position.x - way * BESIDE, speed)
	elif absf(lead) > 8.0 and (_still > LOOK or lead > LEAD + SLACK):
		npc.turn(int(signf(player.global_position.x - at)))


func _call_out(behind: float) -> void:
	if behind > CALL and _may_call:
		_may_call = false
		calls += 1
		if _spec.has("call"):
			Story.play(StringName(str(_spec["call"])), false)
	elif behind < BESIDE:
		_may_call = true


## 路上要講的話：人在身邊才開口，不綁地上的位置，走多快都聽得到她在旁邊講。
func _say() -> void:
	if _said or Story.bubbles_showing():
		return
	_said = true
	for id: Variant in _spec.get("say", []):
		if Story.scene_available(StringName(str(id))):
			Story.play(StringName(str(id)))
			return


func _arrive() -> void:
	npc.halt()
	_say()
	if _spec.has("out") and Story.bubbles_showing():
		npc.turn(int(signf(player.global_position.x - npc.global_position.x)))
		return  # 話講完才出門
	_behind = 0.0
	if _spec.has("out"):
		_led = true
		_write(&"out")
	else:
		_there = true
		_keep_room(npc.global_position.x)
		return
	queue_free()


## 已經走到了：站定等主角開口；主角貼上來就再讓一步。開始說話就結束。
func _keep_room(at: float) -> void:
	if Story.is_cinematic_active():
		queue_free()
		return
	var gap := (at - player.global_position.x) * _way
	var goal := _to + _way * clampf((player.global_position.x - _to) * _way + ROOM, 0.0, ROOM_MAX)
	var ahead := (goal - at) * _way
	if gap > 0.0 and ahead > 3.0 and (npc.is_strolling() or npc.occupied or gap < CLOSE):
		npc.acting = true
		npc.stroll_to(goal, float(_spec.get("speed", NpcActor.ENTER_SPEED)))
	elif not npc.is_strolling():
		npc.acting = false
		npc.occupied = false


## 往她要去的方向按住就並肩走；超前很多時放回全速（衝刺、跳都不受影響）。
func _keep_pace(way: float, ahead: float, speed: float) -> void:
	if ahead < -PACE.x or ahead >= PACE.y or Input.get_axis(&"move_left", &"move_right") * way <= 0.0:
		return
	var beside := speed * lerpf(YIELD, 1.0, clampf(-ahead / LEAD, 0.0, 1.0))
	player.pace_limit = lerpf(beside, player.tuning.run_speed, smoothstep(PACE.x, PACE.y, ahead))
