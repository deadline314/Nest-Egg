class_name LedgerVisitors
extends Node
## 第六章最後（NE-614）：和老K看過帳本以後，玩家還過東西的人拿著那樣東西來當舖跟他說話。
## 沒還過就沒有人來；一次來一位，凜離開櫃台一陣子或下次回來才換下一位。怎麼走、說什麼寫在 data/street_acts/。

const SHOP := &"ch6_pawnshop"
const ACTS := {
	RecorderLoop.RETURNED: "res://data/street_acts/ch6_visit_flyer.json",
	SlipLoop.RETURNED: "res://data/street_acts/ch6_visit_banyan.json",
	LunchboxLoop.RETURNED: "res://data/street_acts/ch6_visit_janus.json",
	WardListLoop.RETURNED: "res://data/street_acts/ch6_visit_nurse.json",
	LanternLoop.RETURNED: "res://data/street_acts/ch6_visit_bian.json"}
## 離櫃台多遠（像素）算走開了：下一位可以進來。
const AWAY := 330.0
## 說話的字不壓在這兩樣上面：牆上的工具板、柱子上的提燈（像素）。
const BUSY_WALL: Array[Rect2] = [Rect2(984, 228, 44, 29), Rect2(952, 238, 14, 34)]

var _level: Level
var _layout: LevelLayout
var _entities: Node2D
var _guest: StreetAct
var _counter_x := 0.0


static func listed(data: LevelData) -> PackedStringArray:
	return PackedStringArray(ACTS.values()) if data.id == SHOP else PackedStringArray()


static func attach(level: Level, layout: LevelLayout, entities: Node2D) -> void:
	if level.data.id != SHOP:
		return
	var visitors := LedgerVisitors.new()
	visitors.name = "LedgerVisitors"
	visitors._level = level
	visitors._layout = layout
	visitors._entities = entities
	level.add_child(visitors)


func _ready() -> void:
	for act: String in ACTS.values():   # 來過的人留下的東西還在（護理員寄放的傘）
		if GameState.has_flag(StringName(StreetAct.flag(act))):
			StreetAct.add(_level, _layout, _entities, act)


func _physics_process(_delta: float) -> void:
	if not Story.was_seen(SongBookLoop.LEDGER) or not is_instance_valid(_level.player) or Story.is_cinematic_active():
		return
	if is_instance_valid(_guest) and (not _guest.done or absf(_level.player.global_position.x - _counter_x) < AWAY):
		return
	var next := waiting()
	if next.is_empty():
		set_physics_process(false)
		return
	_guest = StreetAct.add(_level, _layout, _entities, next)
	if _guest == null:
		set_physics_process(false)
		return
	for voice: Node2D in _guest._cast.values() + [_level._bubble_anchor("old_k")]:   # 來找老K說話是正經事，字和對凜說的一樣大、一樣清楚
		if voice != null:
			voice.set_meta(MapBubbles.LISTENED, true)
	for wall in BUSY_WALL:
		var owner_node := Node.new()
		_guest.add_child(owner_node)
		PromptLayout.add_obstacle(owner_node, func() -> Rect2: return Rect2() if _guest.done else wall)
	_counter_x = float(_guest._spec["zone"][0]) * _layout.tile_size


## 有人正在店裡說話：櫃台的提示先收起來。
static func talking(level: Level) -> bool:
	var visitors := level.get_node_or_null("LedgerVisitors") as LedgerVisitors
	return visitors != null and is_instance_valid(visitors._guest) and not visitors._guest.done


## 下一位是誰；都來過了就是空字串。
static func waiting() -> String:
	for returned: StringName in ACTS:
		if GameState.has_flag(returned) and not GameState.has_flag(StringName(StreetAct.flag(ACTS[returned]))):
			return ACTS[returned]
	return ""
