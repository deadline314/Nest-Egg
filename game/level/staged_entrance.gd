class_name StagedEntrance
extends Node
## 劇情旗標成立後才登場的敵人（NE-457）：地圖 JSON 的 staged_enemies 寫
##   {"cell": [欄, 列], "flag": "<旗標>", "door": [欄, 列]}
## 進關卡時旗標已經成立＝敵人照常站在 cell（讀檔、死亡重來）；還沒成立就先不生成，等旗標在這一趟成立、
## 而且主角走到看得見門的距離，才從 door 那一格走出來站到 cell。資料壞掉時記錄是哪一筆並照常生成，不讓敵人憑空消失。

## 主角離門多近（水平像素）才登場：大約半個畫面，玩家看得到牠從門裡出來。
const REVEAL_DISTANCE := 320.0
## 從門走到站位的時間（秒）與淡入的時間。
const STEP_SECONDS := 0.6
const FADE_SECONDS := 0.3

## 旗標成立、主角走近時呼叫；參數是門的世界座標。
signal entered(door_position: Vector2)

var flag: StringName
var door_position := Vector2.ZERO
var _armed := false
var _player_ref := PlayerRef.new()


## 讀 staged_enemies：回傳 {Vector2i 站位: {flag, door}}；格式不對的那一筆記錄錯誤後略過（敵人照常生成）。
static func parse(raw: Variant, where: String) -> Dictionary:
	var specs := {}
	if raw == null:
		return specs
	if typeof(raw) != TYPE_ARRAY:
		push_error("[StagedEntrance] %s 的 staged_enemies 不是清單，略過" % where)
		return specs
	for index in (raw as Array).size():
		var entry: Variant = raw[index]
		var cell := _cell(entry.get("cell") if entry is Dictionary else null)
		var door := _cell(entry.get("door") if entry is Dictionary else null)
		var flag_name := str(entry.get("flag", "")) if entry is Dictionary else ""
		if cell.x < 0 or door.x < 0 or flag_name.is_empty():
			push_error("[StagedEntrance] %s 的 staged_enemies 第 %d 筆要有 cell、door（[欄, 列]）與 flag，略過" % [where, index])
			continue
		specs[cell] = {"flag": StringName(flag_name), "door": door}
	return specs


static func _cell(value: Variant) -> Vector2i:
	if value is Array and (value as Array).size() == 2 and typeof(value[0]) in [TYPE_INT, TYPE_FLOAT] and typeof(value[1]) in [TYPE_INT, TYPE_FLOAT]:
		return Vector2i(int(value[0]), int(value[1]))
	return Vector2i(-1, -1)


## 把剛生成的敵人從門口淡入、走到站位（站位就是它現在的 position）。補間掛在 driver（關卡）上：
## 敵人在畫面外會自己停用（VisibleOnScreenEnabler2D），而完全透明的東西渲染時會被略過、永遠算「在畫面外」，
## 掛在敵人身上的補間就永遠不會開始。
static func play_entry(enemy: Node2D, door: Vector2, driver: Node) -> void:
	var post := enemy.position
	enemy.position = Vector2(door.x, post.y)
	enemy.modulate.a = 0.0
	if enemy is Enemy and not is_equal_approx(post.x, door.x):
		(enemy as Enemy).facing = 1 if post.x > door.x else -1
	var tween := driver.create_tween().set_parallel(true)
	tween.tween_property(enemy, ^"modulate:a", 1.0, FADE_SECONDS)
	tween.tween_property(enemy, ^"position:x", post.x, STEP_SECONDS).set_trans(Tween.TRANS_SINE)
	Sfx.play(&"gate", -6.0)


func _ready() -> void:
	_armed = GameState.has_flag(flag)
	if not _armed:
		GameState.flag_changed.connect(_on_flag_changed)
	set_physics_process(_armed)


func _on_flag_changed(changed: StringName, _value: Variant) -> void:
	if changed == flag and GameState.has_flag(flag):
		_armed = true
		set_physics_process(true)


func _physics_process(_delta: float) -> void:
	var player := _player_ref.get_player(get_tree())
	if player == null or absf(player.global_position.x - door_position.x) > REVEAL_DISTANCE:
		return
	set_physics_process(false)
	entered.emit(door_position)
	queue_free()
