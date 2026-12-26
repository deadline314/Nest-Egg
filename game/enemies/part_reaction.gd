@abstract
class_name PartReaction
extends RefCounted
## 打壞敵人身上某樣東西之後，只有他會做的事（NE-610）。一種反應一個檔案，放在 game/enemies/reactions/，
## 哪個敵人的哪個部位用哪一種寫在 data/combat/part_breaks.json 的 reaction（kind＝檔名，其餘是那種反應自己的設定）。
## 演完就換一種打法的（NE-649）在 reaction 寫 habit：演完呼叫敵人的 restore_habit(那個數字)。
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
var _age := 0.0
var _next_look := 0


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
	if on.reaction != null:
		on.reaction.stop()
	reaction._dazed = on.lower_gun() if bool(spec.get("calm", false)) else on.take_over()
	on.reaction = reaction
	reaction._begin(info)
	reaction._change_looks()
	return reaction


## 每個物理格由敵人呼叫；敵人站不穩、畏縮、飛在空中時不會呼叫，時間也停著。
func tick(delta: float) -> void:
	_time += delta
	_age += delta
	_tick(delta)
	_change_looks()


## 身上看得出壞了：反應設定的 looks 是 [[第幾秒, 零件名, 換成 character.json 的哪張圖], …]，依時間排；換上的圖要和原圖同框。
func _change_looks() -> void:
	var looks: Array = rule.get("looks", [])
	while _next_look < looks.size() and _age >= float(looks[_next_look][0]):
		_next_look += 1
		_wear_look(enemy, looks[_next_look - 1])


## 早就壞了的（離開再回來）：一次換成最後的樣子。
static func wear_looks(on: Enemy, spec: Dictionary) -> void:
	for look: Array in spec.get("looks", []):
		_wear_look(on, look)


static func _wear_look(on: Enemy, look: Array) -> void:
	var part := on.rig.contact_part(StringName(str(look[1])))
	var art: Dictionary = (RigLibrary.character(on.data.rig_skin).get("textures", {}) as Dictionary).get(str(look[2]), {})
	if part == null or art.is_empty():
		RigLibrary.report_once("look:%s:%s" % [on.data.id, look[1]], "[PartReaction] %s 的 looks 找不到零件 %s 或貼圖 %s，外觀不變" % [on.data.id, look[1], look[2]])
		return
	part.texture = LitTextures.load_texture(RigLibrary.character_dir(on.data.rig_skin).path_join(str(art["file"])), Vector2i(RigLibrary.vec2(art["size"])))
	for glow in part.get_children():  # 原圖的燈條不會剛好對上新圖
		if glow is CanvasItem:
			glow.visible = false


func pose_progress() -> float:
	return clampf(_time / _pose_seconds, 0.0, 1.0)


## 手上的槍要指哪裡；INF＝照敵人自己的（blind_fire 掃射時用）。
func aim() -> Vector2:
	return Vector2.INF


## 會飛的敵人整隻往哪邊斜（弧度，正＝往右倒）。
func lean() -> float:
	return 0.0


## 演到一半被打到站不穩；大部分的反應只是停著，站穩了接著演。
func stunned() -> void:
	pass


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
	if rule.has("habit") and not enemy.is_dying():
		enemy.restore_habit(int(rule["habit"]))


## 往 way 跑；前面沒路（牆、平台邊、通電的水）就停下並回傳 false。
func _run(way: int, speed: float) -> bool:
	enemy.facing = way
	var clear := enemy._can_step(way)
	enemy.velocity.x = way * speed if clear else 0.0
	return clear


func _stand(delta: float) -> void:
	enemy.velocity.x = move_toward(enemy.velocity.x, 0.0, 600.0 * delta)
