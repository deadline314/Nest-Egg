extends CutscenePlayable
## 玩家自己走一段、到了按一下（NE-685）。沒有失敗、不計時；走到定點附近出現提示，按下去才接著演。
##
## step：id 演員、to 走到哪個舞台 x、range [最左, 最右] 能走的範圍、text 目標、
##       prompt 到了以後按鍵做的事（不寫＝走到就接下去）、
##       hear 走動時聲音的遠近 {x: 聲音從哪裡來, near, far: 走到旁邊和離開 reach 以外的音量, reach}（可省略；用在滴水）。

const SPEED := 44.0          ## 每秒幾個舞台像素 ÷ 演員縮放：在家裡慢慢走，一秒約 1.6 個腿長（NE-704）
const START_TIME := 0.3
const CLOSE := 22.0          ## 離定點這麼近就可以按
const CAMERA_PULL := 6.0     ## 鏡頭跟上去多快
const PROMPT_UP := 66.0

var _actor: CutsceneActor
var _unit := 1.0
var _speed := 0.0
var _camera_speed := 0.0
var _hud := Control.new()
var _prompt: Label
var _shown := false
var _agreed := false  ## 已經按了，等她站穩


static func step_problem(raw: Dictionary) -> String:
	for key: String in ["id", "to", "range", "text"]:
		if not raw.has(key):
			return "walk_to 缺少欄位「%s」" % key
	var room: Variant = raw["range"]
	if not room is Array or room.size() != 2 or float(room[0]) >= float(room[1]) or clampf(float(raw["to"]), room[0], room[1]) != float(raw["to"]):
		return "walk_to 的 range 要寫 [最左, 最右]，to 要在裡面"
	if raw.has("hear") and not (raw["hear"] is Dictionary and (raw["hear"] as Dictionary).has_all(["x", "near", "far", "reach"])):
		return "walk_to 的 hear 要有 x、near、far、reach"
	return ""


func begin() -> bool:
	_actor = host.actor_named(StringName(str(step["id"])))
	if _actor == null:
		return false
	_unit = absf(_actor.scale.y)
	add_objective(_hud, str(step["text"]))
	_prompt = add_prompt(_hud)
	host.add_hud(_hud)
	if absf(_actor.position.x - host.cam_pos.x) > _half_view():
		host.cam_pos.x = _camera_goal()  # 上一個鏡頭在拍別的地方，人不在畫面裡：直接切過去，不讓玩家操作看不到的人
	return true


func close() -> void:
	if is_instance_valid(_actor) and _actor.pose == &"walk":
		_actor.set_pose(&"idle")
	if is_instance_valid(_hud):
		_hud.queue_free()


func _process(delta: float) -> void:
	advance(delta * host.speed)


## 往前走一小段時間（測試直接呼叫）。
func advance(delta: float) -> void:
	if finished:
		return
	var gap := float(step["to"]) - _actor.position.x
	var axis := Input.get_axis(&"move_left", &"move_right")
	var braking := SPEED * _unit / START_TIME
	if plays_itself() or _agreed:
		axis = signf(gap) if absf(gap) > 2.0 + _speed * _speed / (2.0 * braking) else 0.0
		if _agreed and gap * _speed <= 0.0:
			axis = 0.0  # 已經站住或走過頭：停下來就好，不再轉身
	_speed = move_toward(_speed, axis * SPEED * _unit, braking * delta)
	_actor.position.x = clampf(_actor.position.x + _speed * delta, float(step["range"][0]), float(step["range"][1]))
	if absf(axis) > 0.1 and _actor.facing != int(signf(axis)):
		_actor.face(int(signf(axis)))
	var pose := &"walk" if absf(_speed) > 8.0 else &"idle"
	if _actor.pose != pose:
		_actor.set_pose(pose)
	_follow(delta)
	_hear()
	var there := absf(float(step["to"]) - _actor.position.x) <= CLOSE
	if step.has("prompt"):
		_agreed = _agreed or (there and (Input.is_action_just_pressed(&"interact") or (plays_itself() and axis == 0.0)))
		var asking := there and not _agreed
		if asking != _shown:
			_shown = asking
			write_prompt(_prompt, str(step["prompt"]) if asking else "")
		if asking:
			hold_prompt_over(_prompt, _actor.position, PROMPT_UP * _unit)
		finished = _agreed and _speed == 0.0  # 站穩了才往下演，不在跨到一半時接下一個動作
	else:
		finished = there


func _follow(delta: float) -> void:
	var gap := _camera_goal() - host.cam_pos.x
	if gap * _actor.facing < 0.0:
		gap = 0.0  # 人還沒走到鏡頭中間：鏡頭先不動，不往反方向退
	_camera_speed += (CAMERA_PULL * CAMERA_PULL * gap - 2.0 * CAMERA_PULL * _camera_speed) * delta
	host.cam_pos.x += _camera_speed * delta


## 人在畫面中間，但不拍到舞台外面。
func _camera_goal() -> float:
	var room := host.stage_rect()
	return clampf(_actor.position.x, room.position.x + _half_view(), room.end.x - _half_view())


func _half_view() -> float:
	return get_viewport().get_visible_rect().size.x * 0.5 / host.cam_zoom


func _hear() -> void:
	if step.has("hear"):
		var hear: Dictionary = step["hear"]
		var away := clampf(absf(_actor.position.x - float(hear["x"])) / float(hear["reach"]), 0.0, 1.0)
		host.set_drip_volume(lerpf(float(hear["near"]), float(hear["far"]), away))
