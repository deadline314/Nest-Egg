extends "res://tools/ch6_lamp_control_probe.gd"
## NE-568: the plaza announcement through Main, one test save per outcome.
## Prepares its own save with the roof already resolved (NE-567 is the only writer of that flag; it does not exist yet).
## --mode=write, then --mode=continue in a second process with the same --save-dir. --keep-line picks the full broadcast.

const ROOF := &"ch6_roof_resolved"
const SETTLED := &"ch6_broadcast_settled"
const COMPLETE := &"ch6_broadcast_complete"
const WOMAN := &"ch6_queue_nurse"
const BOARD_OBJECT := &"ch6_plaza_board"
const SHEET_OBJECT := &"ch6_plaza_sheet"
const WOMAN_SCENE := "ch6_t_broadcast_result_queue"
const START := Vector2(700, 320)

var _keep := false
var _outcome := ""


func _ready() -> void:
	_keep = OS.get_cmdline_user_args().has("--keep-line")
	_outcome = "complete" if _keep else "interrupted"
	super._ready()


func _write() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in [REQUESTED, APPROACHED, GAUGE, DIVERTED, DRAINED, POWERED, MET, TRIAL, DECIDED, ROOF]:
		GameState.set_flag(flag)
	GameState.set_flag(RELAYED, not _keep)
	StoryItems.acquire(ORIGINAL)
	var store := _main.get("_run_store") as RunSaveStore
	var fixture := RunSnapshot.capture(PLAZA, {"position": [START.x, START.y], "health": 4, "world": {}, "loadout": {}})
	_check(store.write(fixture, true), "prepared a test save on the plaza with the roof resolved")
	if not await _resume_to(PLAZA):
		return
	await _look("before")
	await _service(BOARD_OBJECT)
	await _service(SHEET_OBJECT)
	_check(_played.has("ch6_t_board_waiting") and _played.has("ch6_t_sheet_waiting"), "before the announcement the board waits and the sheet only explains the columns")
	var woman := _object(WOMAN)
	_check(woman != null and woman.is_silent(), "the woman in line cannot be asked before the announcement")
	var scene := StringName("ch6_t_broadcast_result_" + _outcome)
	await _service(INTERCOM, [], scene)
	_check(not GameState.has_flag(SETTLED) and not GameState.has_flag(COMPLETE), "walking away from the announcement writes nothing")
	if not await _refuse_result_save(store, scene):
		return
	var saved: Dictionary = store.read()["story"]["flags"]
	_check(saved.get(String(SETTLED)) == true and saved.get(String(COMPLETE)) == _keep, "both halves of the result are saved together")
	_check(_played.count(String(scene)) == 2, "one abandoned hearing and one settled hearing")
	await _after()
	_check(StoryItems.holds(ORIGINAL), "the original ledger stays in Rin's bag")
	_check(not woman.is_silent(), "the woman can be asked now")
	await _service(WOMAN)
	_check(_played.has(WOMAN_SCENE) and woman._actor.pose == woman.data.pose, "she answers, then goes on waiting as before")
	_check_audit()


func _continue() -> void:
	if not await _resume_to(PLAZA):
		return
	_check(GameState.has_flag(SETTLED) and GameState.has_flag(COMPLETE) == _keep, "a cold load keeps the result")
	_check(_played.is_empty(), "nothing replays by itself: %s" % [_played])
	await _after()
	_check(StoryItems.holds(ORIGINAL), "the original ledger is still in Rin's bag")


## 結算之後：再接喇叭只是重聽，廣播牌與公共稿只有播出去的頁。
func _after() -> void:
	var before := _result_snapshot((_main.get("_run_store") as RunSaveStore).read())
	await _look("after")
	await _service(INTERCOM)
	await _service(BOARD_OBJECT)
	await _service(SHEET_OBJECT)
	var other := "interrupted" if _keep else "complete"
	_check(_played.has("ch6_t_broadcast_result_%s_again" % _outcome) and _played.has("ch6_t_board_" + _outcome)
			and _played.has("ch6_t_sheet_" + _outcome), "speaker, board and sheet all tell the same outcome")
	_check(_played.filter(func(id: String) -> bool: return id.contains("_" + other)).is_empty(), "nothing of the other outcome plays")
	var shown := {}
	for prop: PropNode in get_tree().get_nodes_in_group(PropNode.GROUP):
		if _level.is_ancestor_of(prop) and String(prop.data.id).contains("__screen_"):
			shown[String(prop.data.id).get_slice("__screen_", 1)] = prop.visible
	_check(shown == {"panes": true, "page_1": true, "pages_2_3": _keep}, "the board in the plaza lights only the aired pages: %s" % shown)
	_check(_result_snapshot((_main.get("_run_store") as RunSaveStore).read()) == before, "listening again changes nothing that is saved")


func _refuse_result_save(store: RunSaveStore, scene: StringName) -> bool:
	var speaker := _object(INTERCOM)
	_level.player.global_position = speaker.global_position + Vector2(-7, 0)
	await _settle(12)
	var done := [false]
	var talk := func() -> void:
		done[0] = await speaker._talk()
	talk.call()
	await _drive([], func() -> bool: return Story._current_cinematic == scene)
	var retained := FileAccess.get_file_as_bytes(store.path)
	if DirAccess.make_dir_absolute(store.path + ".tmp") != OK:
		_check(false, "cannot create the isolated save obstruction")
		return false
	await _drive([], func() -> bool: return is_instance_valid(Story.result_completion.get("_prompt")))
	_check(not done[0] and not GameState.has_flag(SETTLED) and FileAccess.get_file_as_bytes(store.path) == retained,
			"a refused write publishes no result and keeps the previous save")
	_check(DirAccess.remove_absolute(store.path + ".tmp") == OK, "removed the obstruction")
	Story.result_completion.call("_retry")
	await _drive([], func() -> bool: return done[0])
	_check(done[0] and GameState.has_flag(SETTLED), "retry settles it once")
	return done[0]


## 有畫面時拍下廣場上的廣播牌。
func _look(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_level.player.global_position = Vector2(930, 320)
	await get_tree().create_timer(4.5, true, false, true).timeout
	var image := preload("res://tools/viewport_capture.gd").image(get_viewport())
	_check(image.save_png(_out_dir.path_join("plaza-%s-%s.png" % [_outcome, name])) == OK, "captured the board: " + name)
