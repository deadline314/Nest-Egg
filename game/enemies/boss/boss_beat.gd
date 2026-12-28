class_name BossBeat
extends EnemyEntrance
## 換階段的短演出（NE-650，設計見 design/15-combat-feel/BOSS_BEATS.md 第 2 節）：在原地演，先看頭目身上變了什麼，再把鏡頭帶到接下來用得到的東西。
## 鎖住雙方、跳過、死掉重來只留最後一秒、旁邊的敵人停手，都沿用登場演出（EnemyEntrance）。內容寫在 data/bosses/<id>.json 階段的 beat：
##   length、short、poses、path、face、sounds、shakes  和登場一樣；path 可以停在別處，face 多了 "keep"（不轉身）與 "subject"（面向 toward 的東西）
##   toward  ["名稱", 差幾像素]：path 的正方向朝著哪個東西，最遠只走到它前面幾像素；沒寫就是朝主角
##   camera  [[秒, 對象, 倍率], …]：關鍵格之間平順移動。對象是 rin、boss、頭目自己取的名字（PatternBoss.beat_point），或用 + 連兩個取中間
##   cues    [[秒, 名稱], …]：場上跟著發生的事（PatternBoss._beat_cue）。跳過或演短版時，沒演到的直接變成最後的樣子
##   dark    [[秒, 多黑 0～1, 淡入幾秒], …]：整個場景蓋成黑的，只剩畫在 WorldLayers.IN_THE_DARK 的東西；演完一定亮回來
##   talk    [劇本場景, 第幾秒開始講, 第幾秒停下來等]：講完才往下演（各國語言長短不同），等的那一刻要是站定的樣子；跳過或演完就收掉（ST-98）
##           也可以是好幾段 [[…], […]]；停下來等的秒數寫 0.0 就是不等，演出接著走
##   rin     [[秒, 看哪裡, 往後退幾像素], …]：主角轉頭看的東西（名稱同 camera，boss 是頭目自己）；沒寫就一直看著頭目
##   gun_low 第幾秒起主角把槍放低（剛交過手，會再舉著 3 秒左右才放下），演完才舉回來
##   room    開演時兩個人至少隔幾像素（預設 ROOM）；槍還舉著的那種要遠一點，槍管才不會碰到他
##   first   演完的第一招；slow 是這一招的預兆放慢幾倍（預設 2）

const SAW := "saw_beat_%s_%s_%d"
const MAX_LENGTH := 15.0
## 等他們把話講完最多多等幾秒。
const TALK_WAIT := 9.0
const FIRST_SLOW := 2.0
const RIN := "rin"
const BOSS := "boss"
const LIGHTS_BACK := 0.4
const VEIL_SIZE := Vector2(3000.0, 2000.0)

## 說話時兩個人至少隔這麼遠。
const ROOM := 56.0
## 走去旁邊站的速度（每秒像素）：走路，不是衝。
const STEP_SPEED := 110.0

var _flag: StringName
var _whole := true
var _talking := false
var _scene := &""
var _next_talk := 0
var _wait_at := 0.0
var _waited := 0.0
var _look: Node2D
## 她要走去站的地方；INF＝不用走。
var _step_to := INF
var _veil: Polygon2D
var _veil_tween: Tween


## 開始演。這個階段沒有演出、或主角不在場就回傳 null，照原本的停頓換階段。
static func perform(boss: PatternBoss) -> BossBeat:
	if not is_due(boss):
		return null
	var beat: Dictionary = boss.current_phase()["beat"]
	var it := BossBeat.new()
	it.name = "Beat"
	it.enemy = boss
	it.spec = beat
	it._flag = StringName(SAW % [boss.data.id, boss.phase_set, boss.phase])
	boss.entrance = it
	boss.add_child(it)
	it.begin()
	return it


static func is_due(boss: PatternBoss) -> bool:
	var player := boss.get_tree().get_first_node_in_group(&"player") as Player
	return enabled and not (boss.current_phase().get("beat", {}) as Dictionary).is_empty() and player != null and not player.is_dead() and boss.entrance == null


## 每一段「看過了」的旗標，和登場的一起登記。
static func flag_defaults() -> Dictionary:
	var flags := {}
	for file in DirAccess.get_files_at(BossPattern.DIR.get_base_dir()):
		if file.get_extension() != "json":
			continue
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(BossPattern.DIR % file.get_basename()))
		if not raw is Dictionary:
			continue
		var sets: Dictionary = {BossPattern.DEFAULT_SET: raw.get("phases", [])}
		if raw.get("phase_sets") is Dictionary:
			sets.merge(raw["phase_sets"])
		for set_name: String in sets:
			var phases: Array = sets[set_name] if sets[set_name] is Array else []
			for i in phases.size():
				if phases[i] is Dictionary and phases[i].has("beat"):
					flags[SAW % [file.get_basename(), set_name, i]] = false
	return flags


## 讀一段演出；寫錯就說是哪一處並回傳空的（換階段照原本的停頓）。
static func read_beat(raw: Variant, moves: Array, where: String) -> Dictionary:
	if raw == null:
		return {}
	var problem := beat_problem(raw, moves)
	if problem != "":
		push_error("[BossBeat] %s：%s，這次換階段不演" % [where, problem])
		return {}
	var beat := (raw as Dictionary).duplicate(true)
	beat["kind"] = "boss"
	return beat


static func beat_problem(raw: Variant, moves: Array) -> String:
	if not raw is Dictionary:
		return "beat 不是物件"
	var shared := (raw as Dictionary).duplicate()
	shared["kind"] = "boss"
	shared.erase("path")
	if raw.get("length") is float and raw["length"] > MAX_LENGTH:
		return "length 最多 %d 秒" % int(MAX_LENGTH)
	var problem := problem_in(shared, MAX_LENGTH)
	if problem != "":
		return problem
	var length: float = raw["length"]
	for row: Array in [["path", 3], ["cues", 2], ["camera", 3], ["dark", 3], ["rin", 3]]:
		problem = rows_problem(raw, row[0], row[1], length)
		if problem != "":
			return problem
	var camera: Array = raw.get("camera", [])
	if camera.is_empty() or camera[-1][1] != RIN:
		return "camera 最後要回到 rin"
	for row: Array in camera:
		if not row[1] is String or not row[2] is float or row[2] <= 0.0:
			return "camera 的每一筆要依序寫秒數與對象與倍率"
	for row: Array in raw.get("dark", []):
		if not row[1] is float or row[1] < 0.0 or row[1] > 1.0 or not row[2] is float:
			return "dark 的每一筆要依序寫秒數與多黑（0～1）與淡入秒數"
	var toward: Variant = raw.get("toward", ["", 0.0])
	if not toward is Array or toward.size() != 2 or not toward[0] is String or not toward[1] is float:
		return "toward 要是 [名稱, 像素]"
	if not StringName(str(raw.get("first", ""))) in moves:
		return "first 要是這個階段裡的招式"
	for row: Array in raw.get("rin", []):
		if not row[1] is String or not row[2] is float:
			return "rin 的每一筆要依序寫秒數與看哪裡與退幾像素"
	for talk: Variant in _talks(raw):
		if not talk is Array or talk.size() != 3 or not talk[0] is String or not talk[1] is float or not talk[2] is float or (talk[2] != 0.0 and talk[1] > talk[2]) or talk[2] > length:
			return "talk 要是 [劇本場景, 開始的秒數, 等到講完的秒數]"
	if not raw.get("gun_low", 0.0) is float:
		return "gun_low 要是秒數"
	if not raw.get("room", ROOM) is float:
		return "room 要是像素"
	if not raw.get("slow", FIRST_SLOW) is float or raw.get("slow", FIRST_SLOW) < 1.0:
		return "slow 不能小於 1"
	return ""


## 一段或好幾段，都當成好幾段。
static func _talks(raw: Dictionary) -> Array:
	var talk: Variant = raw.get("talk", [])
	return talk if talk is Array and (talk.is_empty() or talk[0] is Array) else [talk]


## 一片黑的時候換了位置：之後從那裡接著演。
func move_to(at: Vector2) -> void:
	enemy.global_position = at
	enemy.velocity = Vector2.ZERO
	_post = at - offset_at(spec.get("path", []), time) * Vector2(_toward * _stride, 1.0)


## 還沒邁開的那一段路改成走到 goal：太遠就趁鏡頭不在他身上時，從 path 最遠那一格的距離外走進來。
func head_for(goal: float) -> void:
	var gap := goal - enemy.global_position.x
	var reach := float((spec["path"] as Array).back()[1])
	_toward = 1 if gap >= 0.0 else -1
	_stride = minf(absf(gap) / reach, 1.0)
	move_to(Vector2(goal - _toward * _stride * reach, enemy.global_position.y))


## 演到現在幾秒（給頭目自己的骨頭小動作對時間）；短版不算。
func elapsed() -> float:
	return time if _whole else INF


func _seen_flag() -> StringName:
	return _flag


func _boss() -> PatternBoss:
	return enemy as PatternBoss


func _start(from: float) -> void:
	_whole = from <= 0.0
	super._start(from)
	_done["dark"] = 0
	_done["rin"] = 0
	_step_to = INF
	if _whole:
		_step_back()
		EventBus.boss_bar_set_aside.emit(true)
	else:
		_settle_cues()


## 開演時兩個人貼在一起：她往後退一步，不會整段疊在他身上。速度剛好在拉開 room 的地方停下來。
func _step_back() -> void:
	var player := enemy._target() as Player
	if player == null:
		return
	var gap := player.global_position.x - enemy.global_position.x
	var short_of := float(spec.get("room", ROOM)) - absf(gap)
	if short_of > 0.0:
		_push_back(player, short_of)


## 往離頭目遠的那一邊退 far 像素，剛好停下來。
func _push_back(player: Player, far: float) -> void:
	var gap := player.global_position.x - enemy.global_position.x
	var away := signf(gap) if absf(gap) > 1.0 else -float(player.facing)
	player.velocity.x = away * sqrt(2.0 * player.tuning.ground_deceleration * far)


## 頭上有東西要掉下來時，她先走到旁邊。
func _walk_clear() -> void:
	var player := enemy._target() as Player
	if _step_to == INF or player == null:
		return
	var left := _step_to - player.global_position.x
	if absf(left) < 3.0 or player.is_on_wall():
		_step_to = INF
		return
	player.velocity.x = signf(left) * STEP_SPEED


func _turn_rin(row: Array) -> void:
	var player := enemy._target() as Player
	if player == null:
		return
	if float(row[2]) > 0.0:
		_step_to = _boss().beat_step(player.global_position.x, row[2])
		if _step_to == INF:
			_push_back(player, row[2])
	if row[1] == BOSS:
		player.set_watching(true, enemy)
		return
	if _look == null:
		_look = Node2D.new()
		_look.top_level = true
		add_child(_look)
	_look.global_position = _boss().beat_point(StringName(str(row[1])))
	if not _look.global_position.is_finite():
		push_error("[BossBeat] %s 沒有叫「%s」的東西可以看，她繼續看著頭目" % [enemy.data.id, row[1]])
		return
	player.set_watching(true, _look)
	player.watch_height = 0.0


## 已經過了時間的 cues 直接變成最後的樣子。
func _settle_cues() -> void:
	_read_rows("cues", func(row: Array) -> void: _boss()._beat_cue(StringName(str(row[1])), true))


func _walk_side() -> int:
	if not spec.has("toward"):
		return super._walk_side()
	return _side_of_subject()


func _side_of_subject() -> int:
	return 1 if _boss().beat_point(StringName(str(spec["toward"][0]))).x >= enemy.global_position.x else -1


func _stride_for(gap: float) -> float:
	if not spec.has("toward"):
		return super._stride_for(gap)
	var farthest := 0.0
	for row: Array in spec.get("path", []):
		farthest = maxf(farthest, float(row[1]))
	var room := absf(_boss().beat_point(StringName(str(spec["toward"][0]))).x - enemy.global_position.x) - float(spec["toward"][1])
	var share := clampf(room / farthest, 0.0, 1.0) if farthest > 0.0 else 1.0
	# 她就在路上：走到她面前為止，演完不會疊在她身上。
	return minf(share, super._stride_for(gap)) if _side_of_player() == _toward else share


func _side_for(word: String) -> int:
	match word:
		"subject":
			return _side_of_subject()
		"keep":
			return enemy.facing
	return super._side_for(word)


func _play(delta: float) -> void:
	_boss().shield_parts(delta * 2.0)
	var before := time
	super._play(delta)
	if playing:
		if _whole:
			_tend_talk(before, delta)
		_read_rows("cues", func(row: Array) -> void: _boss()._beat_cue(StringName(str(row[1])), false))
		if _whole:
			_read_rows("rin", _turn_rin)
			_walk_clear()
			_read_rows("dark", func(row: Array) -> void: _darken(row[1], row[2]))
			if _veil != null and _camera() != null:
				_veil.global_position = _camera().get_screen_center_position()


func _tend_talk(before: float, delta: float) -> void:
	var player := enemy._target() as Player
	if player != null and spec.has("gun_low"):
		player.gun_lowered = time >= float(spec["gun_low"])
	var talks := _talks(spec)
	if _next_talk < talks.size() and time >= float(talks[_next_talk][1]):
		if _talking:
			Story.drop_bubbles([String(_scene)])  # 前一段還沒講完就輪到下一段
		_talking = true
		_scene = _boss().beat_talk(StringName(talks[_next_talk][0]))
		_wait_at = talks[_next_talk][2]
		_waited = 0.0
		_next_talk += 1
		for who: Node in [enemy, player]:
			if who != null:
				who.set_meta(MapBubbles.HEARD_AWAY, true)
		Story.play(_scene)
	elif _wait_at > 0.0 and time >= _wait_at and before < _wait_at and _waited < TALK_WAIT and Story.bubbles_showing():
		_waited += delta
		time = before


## 黑幕掛在關卡上：演完它自己淡掉，不跟著這個節點一起消失。
func _darken(alpha: float, fade: float) -> void:
	if _veil == null:
		_veil = Polygon2D.new()
		_veil.polygon = PackedVector2Array([-VEIL_SIZE, Vector2(VEIL_SIZE.x, -VEIL_SIZE.y), VEIL_SIZE, Vector2(-VEIL_SIZE.x, VEIL_SIZE.y)])
		_veil.color = Color.BLACK
		_veil.modulate.a = 0.0
		_veil.z_index = WorldLayers.BLACKOUT
		_veil.top_level = true
		_veil.light_mask = 0
		enemy.get_parent().add_child(_veil)
	if _veil_tween != null:
		_veil_tween.kill()
	_veil_tween = _veil.create_tween()
	_veil_tween.tween_property(_veil, "modulate:a", alpha, fade)


func _release() -> void:
	super._release()
	if _talking:
		Story.drop_bubbles([String(_scene)])
	var player := enemy._target() as Player
	for who: Node in [enemy, player]:
		if _talking and who != null:
			who.remove_meta(MapBubbles.HEARD_AWAY)
			who.remove_meta(MapBubbles.VOICE_SIDE)
	if player != null:
		player.gun_lowered = false
	if _veil != null and is_instance_valid(_veil) and _veil.is_inside_tree():
		_darken(0.0, LIGHTS_BACK)
		_veil_tween.tween_callback(_veil.queue_free)
	_veil = null
	if _whole:
		EventBus.boss_bar_set_aside.emit(false)


func _aim_camera() -> void:
	var camera := _camera()
	if camera == null:
		return
	if not _whole:
		return  # 短版不帶鏡頭，停在她身上
	var rows: Array = spec["camera"]
	var before: Array = rows[0]
	for row: Array in rows:
		if time < float(row[0]):
			var t := smoothstep(float(before[0]), float(row[0]), time)
			camera.move_presentation_focus(self, _subject(camera, before[1]).lerp(_subject(camera, row[1]), t), lerpf(before[2], row[2], t))
			return
		before = row
	camera.move_presentation_focus(self, _subject(camera, before[1]), before[2])


func _subject(camera: LevelCamera, names: String) -> Vector2:
	var parts := names.split("+")
	var sum := Vector2.ZERO
	for part in parts:
		# 只看她：停在演完交還的那一點，鏡頭才不會在最後一刻甩過去（ST-98）。
		var at := (camera.rest_point() if parts.size() == 1 else camera.dialogue_point(_player_x(), _post.y)) if part == RIN else enemy._center() if part == BOSS else _boss().beat_point(StringName(part))
		if not at.is_finite():
			RigLibrary.report_once("boss_beat:%s:%s" % [enemy.data.id, part], "[BossBeat] %s 沒有叫「%s」的東西可以看，鏡頭留在牠身上" % [enemy.data.id, part])
			at = enemy._center()
		sum += at
	return sum / parts.size()


func _finish() -> void:
	time = float(spec["length"])
	playing = false
	_pose = &""
	_mark()
	_settle_cues()
	_release()
	_leave()
