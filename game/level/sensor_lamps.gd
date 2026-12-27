class_name SensorLamps
extends Node
## 感應式的燈（NE-638 灰道）：有人走近才「喀」一聲亮起來，人走開幾秒後慢慢暗到很低。遠處的燈亮了，就是有人過來。
## 主角、敵人、場景人物都算；只調每盞燈的 dimmer，被射暗、停電的照樣不亮。

const TILE := 16.0
const REACH := Vector2(5.5 * TILE, 9.0 * TILE)       ## 離燈多近算走近（左右、上下）
const LOW := 0.16                                    ## 沒有人時剩多亮：平台還看得到
const HOLD := 3.0                                    ## 人走開幾秒後開始暗
const RISE := 9.0                                    ## 每秒亮多少；減少閃光時慢慢亮
const RISE_CALM := 1.4
const FALL := 0.3
const HEAR := 300.0
const LOOK_EVERY := 0.1

var _lamps: Array[Lamp] = []
var _levels := PackedFloat32Array()
var _left := PackedFloat32Array()
var _held_dark := false
var _until_look := 0.0


func setup(lamps: Array[Lamp]) -> void:
	_lamps = lamps
	_levels.resize(lamps.size())
	_levels.fill(LOW)
	_left.resize(lamps.size())
	_show()


## 演短片時全部關著，有人走近也不亮；演完還是關著，等第一個人走近。
func hold_dark(on: bool) -> void:
	if on:
		_levels.fill(0.0)
		_left.fill(0.0)
		_show()
	_held_dark = on


## 這盞燈感應到人了沒有。
func is_awake(at: int) -> bool:
	return _left[at] > 0.0


func _physics_process(delta: float) -> void:
	if _held_dark:
		return
	_until_look -= delta
	if _until_look <= 0.0:
		_until_look = LOOK_EVERY
		_look_around()
	var rise := RISE_CALM if Settings.get_reduce_flashes() else RISE
	for i in _lamps.size():
		_left[i] = maxf(0.0, _left[i] - delta)
		if _left[i] > 0.0:
			_levels[i] = move_toward(_levels[i], 1.0, rise * delta)
		elif _levels[i] > LOW:   # 還沒亮過的維持關著
			_levels[i] = move_toward(_levels[i], LOW, FALL * delta)
	_show()


func _look_around() -> void:
	var people: Array[Node] = get_tree().get_nodes_in_group(&"player")
	people.append_array(get_tree().get_nodes_in_group(&"enemies"))
	people.append_array(get_tree().get_nodes_in_group(NpcActor.GROUP))
	for i in _lamps.size():
		var lamp := _lamps[i]
		if is_instance_valid(lamp) and people.any(_is_near.bind(lamp)):
			if _left[i] <= 0.0:
				_click(lamp)
			_left[i] = HOLD


## 鐵柵另一邊的走道是另一個畫面，那裡的人感應不到。
func _is_near(someone: Node, lamp: Lamp) -> bool:
	if not someone is Node2D or someone.get_viewport() != lamp.get_viewport() or someone is Enemy and (someone as Enemy).is_dying():
		return false
	var npc := someone as NpcActor
	if npc != null and (npc.data.kind != NpcData.Kind.PERSON or not npc.is_present()):
		return false   # 門扣、櫃子這些能互動的東西也在同一組，不算人
	var off := ((someone as Node2D).global_position - lamp.global_position).abs()
	return off.x < REACH.x and off.y < REACH.y


func _click(lamp: Lamp) -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	var away := player.global_position.distance_to(lamp.global_position) if player != null else INF
	if away < HEAR and not lamp.dead and not lamp.shot_out:
		Sfx.play(&"lamp_wake", -8.0 - 10.0 * away / HEAR, 0.06)


func _show() -> void:
	for i in _lamps.size():
		if is_instance_valid(_lamps[i]):
			_lamps[i].dimmer = _levels[i]
