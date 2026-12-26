class_name EnemyEntrance
extends Node
## 登場演出（NE-577）：掛在敵人身上，播完就移除。內容寫在 data/entrances/<敵人 id>.json，寫錯時記錄是哪一筆並照原本的方式開打。
##   kind      foe＝一般敵人：玩家照常操作，鏡頭偏過去，一份存檔只看一次；boss＝頭目：玩家停手看，可以跳過，之後只播短版
##             cameo＝進場短片裡露一下臉（NE-638，由 AreaFilm 叫）：不動鏡頭、不算看過，演完回到原本的樣子
##   length    整段幾秒；short 是頭目短版從第幾秒開始播（到 length 為止）
##   grace     結束後還站著不出手幾秒
##   height    會飛的停在巡邏點上方幾像素開打
##   path      [[秒, 往主角方向, 往下], …] 相對開打位置的位移；最後一格一定回到 0，所以演完站的地方就是開打的地方
##   poses     [[秒, 動作], …] 骨架用 action_poses.json 的動作，零件式外觀用自己的狀態名；空字串＝平常站著
##   face      [[秒, "player" 或 "away"], …]
##   sounds    [[秒, 音效, 音量], …]
##   shakes    [[秒, 像素, 秒數], …]
##   held      手上拿著的板子，見 entrance_board.gd
##   stage     旁邊的人、推車、打壞的箱子與氣泡，見 entrance_stage.gd；有 stage 的一般敵人可以到 10 秒，short 是場地演不開時從第幾秒開始播
##   camera    foe 是一個數字：鏡頭往牠偏幾分之幾；boss 是 [[秒, 0 主角 到 1 頭目, 鏡頭倍率], …]

signal ended

const Board := preload("res://game/enemies/entrance_board.gd")
const DIR := "res://data/entrances"
const PATH := DIR + "/%s.json"
const SEEN := "met_enemy_%s"
## 一般敵人：離畫面邊緣這麼近還不算看得到；兩種新敵人之間至少隔幾秒；主角已經貼到這麼近就直接開打。
const SCREEN_MARGIN := 22.0
const BREATHER := 1.0
const TOO_CLOSE := 44.0
## 場上有敵人挨打後的這麼多物理影格算正在交手：還在等登場的直接上，登場留到下次遇見（NE-595）。
const FIGHT_FRAMES := 90
const SAFE_TAIL := 0.8
## 往玩家衝的時候，身體前緣離她至少這麼遠（像素）。
const ARM_LENGTH := 40.0
## 頭目登場時，這個距離內的其他敵人停手；結束後再等這麼久。
const HUSH_RANGE := 640.0
const HUSH_TAIL := 0.6
const TRACKS := {"path": 3, "poses": 2, "face": 2, "sounds": 3, "shakes": 3}

## 測其他東西的測試不等登場（tests/smoke_test.gd 關掉）。
static var enabled := true
static var _on_stage: WeakRef
static var _quiet_until := 0
static var _fight_until := 0

var enemy: Enemy
var spec: Dictionary
## 關卡正帶牠從門裡走出來：走到定位才輪到登場動作。
var arriving := false
var playing := false
var time := 0.0

var _post := Vector2.INF
## 演的時候往哪邊走（玩家那一邊），開始時決定，中途玩家跳過去也不會折返。
var _toward := 1
var _stride := 1.0
var _done := {}
var _pose: StringName = &""
var _pose_at := 0.0
var _grace_left := 0.0
var _hint: CanvasLayer
var _board: Node2D
## cameo：演完還給牠自己的登場。
var _after: EnemyEntrance
var _stage: EntranceStage


## 這種敵人有登場、這份存檔還沒看過（頭目每次都有，看過之後播短版）就掛上去。
static func attach(to: Enemy) -> EnemyEntrance:
	var file := PATH % to.data.id
	if not enabled or not to.takes_entrance() or not FileAccess.file_exists(file):
		return null
	var loaded := read(file)
	if loaded.is_empty() or (loaded["kind"] == "foe" and seen(to.data.id)):
		return null
	var entrance := EnemyEntrance.new()
	entrance.name = "Entrance"
	entrance.enemy = to
	entrance.spec = loaded
	to.entrance = entrance
	to.add_child(entrance)
	return entrance


## 進場短片裡露一下臉：演完或被跳過（cut）就站回原位，原本的登場照留。
static func cameo(on: Enemy, part: Dictionary) -> EnemyEntrance:
	var entrance := EnemyEntrance.new()
	entrance.name = "Cameo"
	entrance.enemy = on
	entrance.spec = part
	entrance._after = on.entrance
	on.entrance = entrance
	on.add_child(entrance)
	entrance._start(0.0)
	return entrance


## 每種登場「看過了」的旗標。劇本載入時一起登記：沒登記的旗標會讓劇情結果整份拒存，過場停在原地。
static func flag_defaults() -> Dictionary:
	var flags := {}
	for file in DirAccess.get_files_at(DIR):
		flags[SEEN % file.get_basename()] = false
	return flags


static func seen(id: StringName) -> bool:
	return GameState.has_flag(StringName(SEEN % id))


static func read(file: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	var problem := problem_in(parsed)
	if problem != "":
		push_error("[EnemyEntrance] %s：%s，這種敵人直接開打" % [file, problem])
		return {}
	return parsed


## 回傳第一個寫錯的地方；沒有就是空字串。
static func problem_in(raw: Variant, longest := 10.0) -> String:
	if not raw is Dictionary:
		return "不是物件"
	if raw.get("kind") not in ["foe", "boss", "cameo"]:
		return "kind 要是 foe、boss 或 cameo"
	var length: Variant = raw.get("length")
	if not length is float or length <= 0.0 or length > (3.0 if raw["kind"] == "foe" and not raw.has("stage") else longest):
		return "length 要大於 0，一般敵人最多 3 秒、頭目與有 stage 的最多 %d 秒" % int(longest)
	if raw.has("stage"):
		var staged := EntranceStage.problem_in(raw["stage"], length)
		if staged != "":
			return staged
		if raw["kind"] == "foe" and (not raw.get("short") is float or raw["short"] < 0.0 or raw["short"] >= length):
			return "有 stage 要寫 short"
	if raw["kind"] == "boss" and (not raw.get("short") is float or raw["short"] < length - 1.0 or raw["short"] >= length):
		return "short 要落在最後一秒裡"
	for track: String in TRACKS:
		var problem := rows_problem(raw, track, TRACKS[track], length)
		if problem != "":
			return problem
	var path: Array = raw.get("path", [])
	if not path.is_empty() and (path[-1][1] != 0.0 or path[-1][2] != 0.0):
		return "path 最後一筆要回到 0, 0"
	var held: Variant = raw.get("held", {"until": 0.0, "strike": [0.0, 0.0]})
	if not held is Dictionary or not held.get("until") is float or not held.get("strike") is Array or held["strike"].size() != 2:
		return "held 要有 until 與 strike 兩個秒數"
	return ""


static func rows_problem(raw: Dictionary, track: String, width: int, length: float) -> String:
	var last := 0.0
	var rows: Variant = raw.get(track, [])
	if not rows is Array:
		return "%s 要是清單" % track
	for i in (rows as Array).size():
		var row: Variant = rows[i]
		if not row is Array or (row as Array).size() != width or not row[0] is float or row[0] < last or row[0] > length:
			return "%s 第 %d 筆要有 %d 項，秒數由小到大而且不超過 length" % [track, i + 1, width]
		last = row[0]
	return ""


## 有敵人被打到時由敵人呼叫。
static func note_fight() -> void:
	_fight_until = Engine.get_physics_frames() + FIGHT_FRAMES


func _ready() -> void:
	EventBus.cinematic_started.connect(_yield_to_story)


## 劇情開始：演到一半的登場立刻收掉，控制權與鏡頭還回去。
func _yield_to_story() -> void:
	if playing:
		_finish()


## 現在該不該由登場接手（true 時敵人自己的狀態機停著）。每個物理格由敵人呼叫。
func tick(delta: float) -> bool:
	if arriving:
		_stand()
		return true
	if _post == Vector2.INF:
		# 從別處進來的（path 第一格不是 0），還沒露面就先等在那裡。
		_post = _own_post()
		enemy.global_position = _post + offset_at(spec.get("path", []), _begin_at(false)) * Vector2(_side_of_player(), 1.0)
	if _grace_left > 0.0:
		_grace_left -= delta
		_stand()
		if _grace_left <= 0.0:
			var target := enemy._target()
			if spec.has("stage") and target != null:
				enemy.raise_alert(target.global_position, Enemy.NOTICE_SECONDS)  # 演完就是衝著她來，不要轉身巡邏去了
			_leave()
		return true
	if playing:
		_play(delta)
		return true
	# 有醒來流程的頭目由牠自己叫（begin）；其餘看到就開始。
	return false if enemy is PatternBoss else _wait()


## 頭目醒來時呼叫：有登場可播就開始並回傳 true，播完送出 ended。hurried＝被玩家先打醒，只播短版。
func begin(hurried := false) -> bool:
	if playing or _grace_left > 0.0:
		return true
	_start(_begin_at(hurried))
	return true


## 從第幾秒開始演：頭目被打醒或看過的只播短版。
func _begin_at(hurried: bool) -> float:
	return float(spec["short"]) if spec["kind"] == "boss" and (hurried or GameState.has_flag(_seen_flag())) else 0.0


## 被打到：一般敵人立刻收掉演出開打，這一下照算。
func interrupt() -> void:
	if spec["kind"] == "boss":
		if not playing and not enemy is PatternBoss:
			begin(true)
		return
	if playing:
		_mark()
	_leave()


## 頭目的登場可以跳過；和一般過場同一顆鍵，不讓暫停選單搶走。
func _input(event: InputEvent) -> void:
	if playing and spec["kind"] == "boss" and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_finish()


func _seen_flag() -> StringName:
	return StringName(SEEN % enemy.data.id)


func is_cameo() -> bool:
	return spec["kind"] == "cameo"


## cameo 提早收掉。
func cut() -> void:
	if playing:
		_finish()


func pose() -> StringName:
	return _pose


func pose_time() -> float:
	return time - _pose_at


func _wait() -> bool:
	var boss: bool = spec["kind"] == "boss"
	if not boss and seen(enemy.data.id):
		_leave()
		return false
	var target := enemy._target()
	if target == null:
		return false
	var gap := target.global_position - _post
	var fighting := not boss and Engine.get_physics_frames() < _fight_until and _in_view()
	var near := not boss and absf(gap.x) < TOO_CLOSE and absf(gap.y) < 60.0
	if near or fighting and not spec.has("stage"):
		_leave()
		return false
	if fighting:
		_stand()  # 有一整段要演的，等她打完前一個再開始，不要整段不見
		return true
	if _in_view():
		# 前一種新敵人還在登場，或演出還沒結束：站著等輪到自己，不要打到一半才介紹。
		if _stage_free():
			begin()
		else:
			_stand()
		return true
	# 還在畫面外就先站著，不要沒露面就開槍；從別處進來的一直等在起點。
	if spec.has("path") or absf(gap.x) < enemy.data.detect_range + 60.0:
		_stand()
		return true
	return false


## 推車由登場帶進來：還沒開演、或正在演的時候，敵人不要自己先停一輛。
func brings_cart() -> bool:
	return (spec.get("stage", {}) as Dictionary).has("cart") and (_stage != null or not playing and _grace_left <= 0.0)


func _stage_free() -> bool:
	return not GameplayLock.is_locked() and not Story.is_cinematic_active() and Time.get_ticks_msec() >= _quiet_until and (_on_stage == null or _on_stage.get_ref() == null)


## 開打的位置：會飛的是牠巡邏的高度，不是生出來的那一格。
func _own_post() -> Vector2:
	return enemy.global_position if enemy.data.uses_gravity else enemy._home - Vector2(0.0, float(spec.get("height", 0.0)))


func _in_view() -> bool:
	var screen := get_viewport().get_canvas_transform()
	var rect := get_viewport().get_visible_rect().grow(-SCREEN_MARGIN * screen.get_scale().x)
	var middle := _post + Vector2(0.0, -enemy.data.body_size.y * 0.5)
	var sees := float((spec.get("stage", {}) as Dictionary).get("sees", 0.0))
	return rect.has_point(screen * middle) and rect.has_point(screen * (middle + Vector2(sees * _side_of_player(), 0.0)))


func _start(from: float) -> void:
	playing = true
	time = from
	if _post == Vector2.INF:
		_post = _own_post()
	# 從他現在站的地方開始走：玩家繞到另一邊、或被提早打醒時，不會先瞬移過去。
	_toward = _walk_side()
	_post.x = enemy.global_position.x - offset_at(spec.get("path", []), from).x * _toward
	_stride = _stride_for(absf(_player_x() - _post.x))
	if spec.has("stage"):
		if EntranceStage.has_room(spec["stage"], enemy, _post, _toward):
			_stage = EntranceStage.open(spec["stage"], enemy, _post, _toward)
			_hush(float(spec["length"]) - from + HUSH_TAIL)
		elif spec["kind"] == "foe":
			from = float(spec["short"])
			time = from
	_on_stage = weakref(self)
	if spec["kind"] == "boss":
		var player := enemy._target() as Player
		if player != null:
			player.set_watching(true, enemy)
		var camera := _camera()
		if camera != null:
			camera.acquire_presentation_focus(self, camera.dialogue_point(_player_x(), _post.y))
		_hush(float(spec["length"]) - from + HUSH_TAIL)
		if from <= 0.0:
			_show_hint()
	if spec.has("held") and from < float(spec["held"]["until"]) and enemy.rig != null:
		_board = Board.put_in(enemy.rig, spec["held"])
	# 短版從中間開始：之前的站位與姿勢直接到位，聲音不補播。
	_done["cues"] = 0
	for track: String in TRACKS:
		var rows: Array = spec.get(track, [])
		_done[track] = 0
		while track in ["sounds", "shakes"] and _done[track] < rows.size() and float(rows[_done[track]][0]) < from:
			_done[track] += 1


## 玩家站著看的時候，旁邊的人不能對她開槍：瞄準中的取消，跳過時提早放開。
func _hush(seconds: float) -> void:
	for node in enemy.get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if other != null and other != enemy and not other.is_dying() and other.global_position.distance_to(enemy.global_position) < HUSH_RANGE:
			if seconds > 0.0 or other._hushed:  # 放開時不碰真的被打暈的人
				other.hush_for(seconds)


func _play(delta: float) -> void:
	time += delta
	if spec["kind"] == "boss":
		enemy.health.grant_invulnerability(delta * 2.0)
	var player := enemy._target() as Player
	if player != null:
		player.health.grant_invulnerability(SAFE_TAIL, false)
	_read_rows("poses", func(row: Array) -> void:
		_pose = StringName(str(row[1]))
		_pose_at = float(row[0]))
	var face := "player"
	for row: Array in spec.get("face", []):
		if time >= float(row[0]):
			face = row[1]
	enemy.facing = _side_for(face)
	_read_rows("sounds", func(row: Array) -> void: Sfx.play(StringName(str(row[1])), float(row[2])))
	_read_rows("shakes", func(row: Array) -> void: Feel.shake(float(row[1]), float(row[2]), Vector2.ZERO, enemy.global_position))  # 經過「畫面震動」設定
	if _board != null:
		_board.time = time
	_move(delta)
	if _stage != null:
		_stage.tick(time)
	enemy._act_out(_pose, pose_time(), delta)
	_aim_camera()
	if time >= float(spec["length"]):
		_finish()


func _read_rows(track: String, use: Callable) -> void:
	var rows: Array = spec.get(track, [])
	while _done[track] < rows.size() and time >= float(rows[_done[track]][0]):
		use.call(rows[_done[track]])
		_done[track] += 1


## 位移走敵人自己的速度，腳步、撞牆與落地都照平常。
func _move(delta: float) -> void:
	var goal := _post + offset_at(spec.get("path", []), time) * Vector2(_toward * _stride, 1.0)
	var step := (goal - enemy.global_position) / maxf(delta, 0.0001)
	enemy.velocity.x = step.x
	if not enemy.data.uses_gravity:
		enemy.velocity.y = step.y
	elif step.x * enemy.facing > 0.0 and enemy.is_on_floor() and enemy._is_ledge_ahead():
		enemy.velocity.x = 0.0  # 走到平台邊就停在那裡開打


## 往玩家衝的那一段最多衝到她面前：她站得近，整段路就按比例縮短，不會穿過她。
func _stride_for(gap: float) -> float:
	var farthest := 0.0
	for row: Array in spec.get("path", []):
		farthest = maxf(farthest, float(row[1]))
	return clampf((gap - enemy.data.body_size.x * 0.5 - ARM_LENGTH) / farthest, 0.0, 1.0) if farthest > 0.0 else 1.0


static func offset_at(path: Array, at: float) -> Vector2:
	if path.is_empty():
		return Vector2.ZERO
	var before: Array = path[0]
	for row: Array in path:
		if at < float(row[0]):
			var t := smoothstep(float(before[0]), float(row[0]), at)
			return Vector2(before[1], before[2]).lerp(Vector2(row[1], row[2]), t)
		before = row
	return Vector2(before[1], before[2])


func _aim_camera() -> void:
	var camera := _camera()
	if camera == null or is_cameo():
		return
	if spec["kind"] == "foe":
		camera.lean_toward((enemy.global_position.x - _player_x()) * float(spec.get("camera", 0.0)))
		return
	var share := 0.0
	var view := 1.0
	for row: Array in spec.get("camera", []):
		if time >= float(row[0]):
			share = float(row[1])
			view = float(row[2])
	camera.move_presentation_focus(self, camera.dialogue_point(lerpf(_player_x(), enemy.global_position.x, share), _post.y), view)


func _finish() -> void:
	if is_cameo():
		enemy.global_position.x = _post.x
		enemy.velocity.x = 0.0
		_leave()
		return
	_mark()
	playing = false
	_pose = &""
	if enemy.data.uses_gravity:
		enemy.global_position.x = _post.x if absf(enemy.global_position.x - _post.x) < 3.0 else enemy.global_position.x
	_release()
	_grace_left = maxf(0.01, float(spec.get("grace", 0.35)))


func _mark() -> void:
	if is_cameo():
		return
	GameState.set_flag(_seen_flag())


func _stand() -> void:
	enemy.velocity.x = 0.0
	if spec.has("stage") and not playing and _grace_left <= 0.0:
		enemy.facing = _side_for(str(spec["face"][0][1]) if spec.has("face") else "player")  # 等開演的時候就在看他等一下要看的那一邊
	if not enemy.data.uses_gravity:
		enemy.velocity.y = 0.0


func _release() -> void:
	if _on_stage != null and _on_stage.get_ref() == self:
		_on_stage = null
		_quiet_until = Time.get_ticks_msec() + int(BREATHER * 1000.0)
	if _board != null:
		_board.queue_free()
		_board = null
	if is_instance_valid(_stage):
		_stage.leave()
		if is_instance_valid(enemy) and enemy.is_inside_tree():
			_hush(0.0)
	_stage = null
	if _hint != null:
		_hint.queue_free()
		_hint = null
	var camera := _camera()
	if camera != null and not is_cameo():
		camera.release_presentation_focus(self)
		camera.lean_toward(0.0)
	if spec["kind"] == "boss" and is_instance_valid(enemy) and enemy.is_inside_tree():
		_hush(HUSH_TAIL)
		var player := enemy.get_tree().get_first_node_in_group(&"player") as Player
		if player != null:
			player.set_watching(false)


func _leave() -> void:
	if playing:
		playing = false
		_release()
	enemy.entrance = _after
	ended.emit()
	queue_free()


func _exit_tree() -> void:
	if playing:
		playing = false
		_release()


func _camera() -> LevelCamera:
	return get_viewport().get_camera_2d() as LevelCamera


func _player_x() -> float:
	var target := enemy._target()
	return target.global_position.x if target != null else enemy.global_position.x


func _side_of_player() -> int:
	return 1 if _player_x() >= _post.x else -1


## 演的時候往哪邊走。
func _walk_side() -> int:
	return _side_of_player()


func _side_for(word: String) -> int:
	return -_side_of_player() if word == "away" else _side_of_player()


func _show_hint() -> void:
	_hint = CanvasLayer.new()
	_hint.layer = UiLayers.HUD
	_hint.add_child(SkipHint.make())
	add_child(_hint)
