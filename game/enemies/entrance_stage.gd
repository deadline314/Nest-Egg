class_name EntranceStage
extends Node
## 登場時一起演的旁人與東西（NE-660）：寫在 data/entrances/<id>.json 的 stage。位置都是相對開打位置，正的朝主角、負的朝另一邊。
##   sees    開演前這個位置也要在畫面裡，不然招式會演在畫面外
##   cart    [[秒, 位置], …] 推車怎麼走，走到最後一格是被擋停的；演完就是這個敵人開打時的那一輛（Enemy 要有 take_cart）
##   lines   [[秒, 劇本場景 id], …] 氣泡
##   people  [{rig, speaker, path: [[秒, 位置], …], poses: [[秒, 站姿], …], gestures: [[秒, 手勢], …], face: [[秒, "player"／"away"], …], push: [從, 到], box: {x, grab, break}}]
##           push 是兩手扶著推車把手的時間；box 是車頂上的一箱（x 往把手那邊幾像素），grab 抱走、break 在手上被打碎。先開打、或演完了還在場上，就放下東西往沒有主角的那一邊跑掉
## 前後要有平地、沒有牆才演得開；演不開時登場只播最後一段（short）。

const TRACKS := {"cart": 2, "lines": 2}
const PERSON_TRACKS := {"path": 2, "poses": 2, "gestures": 2, "face": 2}
const RUN_SPEED := 125.0
const FADE := 0.4
## 別的敵人離推車的路多近算擋到。
const IN_THE_WAY := 24.0
const STEP := 16.0
## 兩手一前一後：離身體近幾像素（後手短，放近一點才搆得到）。
const GRIPS := {"front": -1.0, "back": 2.0}
const BOX := "res://data/throwables/crate_small.tres"
## 抱著箱子時箱子的中心（面向前方為正）；伸手去拿、收到胸前各花幾秒。
const HOLD := Vector2(10.0, -29.0)
const REACH_TIME := 0.2
const HOLD_TIME := 0.3


class Person:
	var spec: Dictionary
	var actor: CutsceneActor
	var pushing := false
	var box: Throwable
	## 箱子（底邊中點）離手掌多遠。
	var grip := Vector2.INF


var cart: HandCart

var _spec: Dictionary
var _at: Vector2
## 主角在哪一邊（1 右、-1 左）。
var _toward: int
var _people: Array[Person] = []
var _done := {}
var _fleeing := false
var _stopped := false
var _end := 0.0


## 哪裡寫錯；沒有就是空字串。
static func problem_in(raw: Variant, length: float) -> String:
	if not raw is Dictionary:
		return "stage 不是物件"
	for track: String in TRACKS:
		var problem := EnemyEntrance.rows_problem(raw, track, TRACKS[track], length)
		if problem != "":
			return "stage 的 " + problem
	var people: Variant = raw.get("people", [])
	if not people is Array:
		return "stage 的 people 要是清單"
	for person: Variant in people:
		if not person is Dictionary or not ResourceLoader.exists(RigLibrary.CHARACTER_PATH % str((person as Dictionary).get("rig"))):
			return "stage 的 people 要寫得出外觀的 rig"
		for track: String in PERSON_TRACKS:
			var problem := EnemyEntrance.rows_problem(person, track, PERSON_TRACKS[track], length)
			if problem != "":
				return "%s 的 %s" % [person["rig"], problem]
		if (person.get("path", []) as Array).is_empty():
			return "%s 要有 path" % person["rig"]
		var push: Variant = person.get("push", [0.0, 0.0])
		if not push is Array or push.size() != 2:
			return "%s 的 push 要是兩個秒數" % person["rig"]
		var box: Variant = person.get("box")
		if box != null and not (raw.has("cart") and box is Dictionary and box.has_all(["x", "grab", "break"]) and float(box["grab"]) < float(box["break"])):
			return "%s 的 box 要有推車，並寫 x、grab、break" % person["rig"]
	return ""


## 開打位置後面夠不夠平、夠不夠長，推車的路上有沒有別的敵人站著。
static func has_room(spec: Dictionary, foe: Enemy, at: Vector2, toward: int) -> bool:
	var space := foe.get_world_2d().direct_space_state
	var near := 0.0
	var far := _farthest(spec)
	var eye := Vector2(0.0, -30.0)
	if not space.intersect_ray(PhysicsRayQueryParameters2D.create(at + eye, at + eye + Vector2(far * toward, 0.0), Layers.WORLD)).is_empty():
		return false
	while near > far:
		near -= STEP
		var spot := at + Vector2(near * toward, 0.0)
		if space.intersect_ray(PhysicsRayQueryParameters2D.create(spot + Vector2(0.0, -4.0), spot + Vector2(0.0, 6.0), Layers.SOLID)).is_empty():
			return false
	var lane := along(spec["cart"], 0.0) if spec.has("cart") else 0.0
	for node in foe.get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if other == null or other == foe or other.is_dying() or absf(other.global_position.y - at.y) > 40.0:
			continue
		var offset := (other.global_position.x - at.x) * toward
		if offset > lane - IN_THE_WAY and offset < IN_THE_WAY:
			return false
	return true


static func _farthest(spec: Dictionary) -> float:
	var far := 0.0
	for row: Array in spec.get("cart", []):
		far = minf(far, row[1])
	for person: Dictionary in spec.get("people", []):
		for row: Array in person["path"]:
			far = minf(far, row[1])
	return far


static func open(spec: Dictionary, foe: Enemy, at: Vector2, toward: int) -> EntranceStage:
	var stage := EntranceStage.new()
	stage._spec = spec
	stage._at = at
	stage._toward = toward
	stage._end = _farthest(spec)
	foe.get_parent().add_child(stage)
	if spec.has("cart") and foe.has_method(&"take_cart"):
		stage.cart = HandCart.new()
		stage.cart.side = toward
		stage.cart.position = stage._spot(along(spec["cart"], 0.0))
		foe.get_parent().add_child(stage.cart)
		foe.call(&"take_cart", stage.cart)
	for person: Dictionary in spec.get("people", []):
		stage._enter(person, foe.get_parent())
	return stage


## 走到第幾秒時在哪裡；關鍵格之間等速。
static func along(rows: Array, at: float) -> float:
	var before: Array = rows[0]
	for row: Array in rows:
		if at < float(row[0]):
			return lerpf(before[1], row[1], inverse_lerp(before[0], row[0], at)) if row[0] > before[0] else float(before[1])
		before = row
	return before[1]


func _spot(offset: float) -> Vector2:
	return _at + Vector2(offset * _toward, 0.0)


func _enter(spec: Dictionary, parent: Node) -> void:
	var person := Person.new()
	person.spec = spec
	person.actor = CutsceneActor.new()
	person.actor.process_mode = Node.PROCESS_MODE_INHERIT
	person.actor.position = _spot(along(spec["path"], 0.0))
	parent.add_child(person.actor)
	if not person.actor.setup(StringName(str(spec["rig"])), str(spec["rig"]), "", 1.0, ""):
		person.actor.queue_free()
		return
	person.actor.rig.use_level_lighting = true
	person.actor.stand_in_level()
	person.actor.face(_way("away"))
	person.actor.set_meta(MapBubbles.VOICE_OF, str(spec.get("speaker", "")))
	person.actor.add_to_group(MapBubbles.VOICES)
	_people.append(person)
	if spec.has("box") and is_instance_valid(cart):
		person.box = Throwable.new()
		person.box.configure(load(BOX) as ThrowableData)
		parent.add_child(person.box)
		person.box.pick_up()
		person.box.hold_at(cart.top_at(float(spec["box"]["x"])))


func _way(word: String) -> int:
	return _toward if word == "player" else -_toward


## 演到第 time 秒。
func tick(time: float) -> void:
	if is_instance_valid(cart) and not cart.rolling:
		cart.roll_by(_spot(along(_spec["cart"], time)).x - cart.global_position.x)
		if not _stopped and time >= float(_spec["cart"][-1][0]):
			_stopped = true
			cart.jolt()
	for row: Array in _due("lines", _spec, time):
		Story.play(StringName(str(row[1])))
	for person in _people:
		_act(person, time)


## 這一格輪到的那幾筆。
func _due(track: String, from: Dictionary, time: float, key: Variant = null) -> Array:
	var mark := [track, key]
	var rows: Array = from.get(track, [])
	var first := int(_done.get(mark, 0))
	var last := first
	while last < rows.size() and time >= float(rows[last][0]):
		last += 1
	_done[mark] = last
	return rows.slice(first, last)


func _act(person: Person, time: float) -> void:
	var actor := person.actor
	var which := _people.find(person)
	for row: Array in _due("face", person.spec, time, which):
		actor.face(_way(row[1]))
	for row: Array in _due("poses", person.spec, time, which):
		actor.set_pose(StringName(str(row[1])))
	for row: Array in _due("gestures", person.spec, time, which):
		actor.play_gesture(StringName(str(row[1])))
	actor.position.x = _spot(along(person.spec["path"], time)).x
	var push: Array = person.spec.get("push", [0.0, 0.0])
	_hold_cart(person, time >= float(push[0]) and time < float(push[1]) and is_instance_valid(cart) and not cart.rolling)
	_carry(person, time)


func _hold_cart(person: Person, on: bool) -> void:
	if on == person.pushing:
		return
	person.pushing = on
	if not on:
		_empty_hands(person)
		return
	for hand: String in GRIPS:
		var reach := cart.handle_point() - person.actor.global_position + Vector2(GRIPS[hand] * -_toward, 0.0)
		person.actor.set_hand_target({"hand": hand, "space": "actor", "to": [reach.x, reach.y], "grip": person.actor.rig.has_hand_grip(StringName(hand)), "time": 0.0})


## 推車上的那一箱：先在車上，伸手抱走，之後跟著手，時間到在手上被打碎。
func _carry(person: Person, time: float) -> void:
	if not is_instance_valid(person.box):
		return
	var grab := float(person.spec["box"]["grab"])
	var middle := Vector2(0.0, -person.box.data.size.y * 0.5)
	if time < grab and is_instance_valid(cart):
		person.box.hold_at(cart.top_at(float(person.spec["box"]["x"])))
	for row: Array in _due("reach", {"reach": [[grab - REACH_TIME, false], [grab, true]]}, time, person):
		var to := HOLD * Vector2(person.actor.facing, 1.0) if row[1] else person.box.global_position + middle - person.actor.global_position
		for hand: String in GRIPS:
			person.actor.set_hand_target({"hand": hand, "space": "actor", "to": [to.x - GRIPS[hand] * 2.0 * person.actor.facing, to.y + 2.0], "time": HOLD_TIME if row[1] else REACH_TIME})
	if time < grab:
		return
	var palm := person.actor.hand_contact_global(&"front")
	if person.grip == Vector2.INF:
		person.grip = person.box.global_position - palm
	person.box.hold_at(palm + person.grip)
	if time >= float(person.spec["box"]["break"]):
		person.box.smash(_at.y)
		person.box = null
		_empty_hands(person)


func _empty_hands(person: Person) -> void:
	for hand: String in GRIPS:
		person.actor.set_hand_target({"hand": hand, "release": true, "time": 0.2})


## 登場結束或被打斷：話收掉，還在場上的人跑掉。
func leave() -> void:
	Story.drop_bubbles((_spec.get("lines", []) as Array).map(func(row: Array) -> String: return str(row[1])))
	_fleeing = true
	for person in _people:
		_hold_cart(person, false)
		if is_instance_valid(person.box):
			person.box.put_down(person.box.global_position)
			person.box = null
			_empty_hands(person)
		person.actor.release_gesture()
		person.actor.face(-_toward)
		person.actor.set_pose(&"run")


func _physics_process(delta: float) -> void:
	if not _fleeing:
		return
	for person: Person in _people.duplicate():
		var actor := person.actor
		if actor.turning():
			continue
		actor.position.x -= _toward * RUN_SPEED * delta
		if (actor.position.x - _at.x) * _toward < _end:
			actor.modulate.a -= delta / FADE
		if actor.modulate.a <= 0.0 or not _in_view(actor.global_position):
			actor.queue_free()
			_people.erase(person)
	if _people.is_empty():
		queue_free()


func _in_view(at: Vector2) -> bool:
	return get_viewport().get_visible_rect().grow(60.0).has_point(get_viewport().get_canvas_transform() * at)


func _exit_tree() -> void:
	for person in _people:
		if is_instance_valid(person.actor):
			person.actor.queue_free()
