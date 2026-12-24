@abstract
class_name PartReaction
extends RefCounted
## 打壞敵人身上某樣東西之後，只有他會做的事（NE-610）。一種反應一個檔案，放在 game/enemies/reactions/，
## 哪個敵人的哪個部位用哪一種寫在 data/combat/part_breaks.json 的 reaction（kind＝檔名，其餘是那種反應自己的設定）。
## 演的時候由它代替敵人自己的狀態機；演完把 enemy.reaction 清空，敵人照常打。一般情況下敵人身上沒有這個物件。

const DIR := "res://game/enemies/reactions/%s.gd"

var enemy: Enemy
var rule: Dictionary
## 現在在播的專屬動作（action_poses.json）；空的＝平常的走路與站姿。
var pose: StringName = &""

var _phase: StringName = &""
var _time := 0.0
var _pose_seconds := 0.5
## 挨這一下原本就會站不穩幾秒：反應的第一段至少這麼長，打中特別的地方不會讓敵人更快恢復。
var _dazed := 0.0


## 開始演；寫錯名字時記錄是哪一筆並回傳 null，敵人就只有身體反應。
static func start(on: Enemy, spec: Dictionary, info: DamageInfo) -> PartReaction:
	var kind := str(spec.get("kind", ""))
	var path := DIR % kind
	if kind.is_empty() or not ResourceLoader.exists(path):
		RigLibrary.report_once("reaction:%s:%s" % [on.data.id, kind], "[PartReaction] %s 的 enemies.%s 指定的反應「%s」不存在（%s），打壞了只有身體反應" % [PartWear.PATH, on.data.id, kind, path])
		return null
	var reaction: PartReaction = (load(path) as GDScript).new()
	reaction.enemy = on
	reaction.rule = spec
	reaction._dazed = on.take_over()
	on.reaction = reaction
	reaction._begin(info)
	return reaction


## 每個物理格由敵人呼叫；敵人站不穩、畏縮、飛在空中時不會呼叫，時間也停著。
func tick(delta: float) -> void:
	_time += delta
	_tick(delta)


func pose_progress() -> float:
	return clampf(_time / _pose_seconds, 0.0, 1.0)


## 敵人倒下或離開時收尾（關掉火、聲音）。
func stop() -> void:
	pass


@abstract func _begin(info: DamageInfo) -> void

@abstract func _tick(delta: float) -> void


## 換到下一段；action 是這一段的動作，seconds 是動作演多久。
func _go(phase: StringName, action: StringName = &"", seconds := 0.5) -> void:
	_phase = phase
	_time = 0.0
	pose = action
	_pose_seconds = maxf(0.05, seconds)


func _finish() -> void:
	stop()
	enemy.reaction = null


## 往 way 跑；前面沒路（牆、平台邊、通電的水）就停下並回傳 false。
func _run(way: int, speed: float) -> bool:
	enemy.facing = way
	var clear := enemy._can_step(way)
	enemy.velocity.x = way * speed if clear else 0.0
	return clear


func _stand(delta: float) -> void:
	enemy.velocity.x = move_toward(enemy.velocity.x, 0.0, 600.0 * delta)
