class_name MinigameStation
extends Node2D
## 小遊戲的觸發點（NE-562）：地圖上的一個東西（例如當舖櫃台）。走近出現一句互動提示，
## 按互動鍵打開那種玩法的畫面；世界停住，玩完回到原地。原點在底邊中點（地面）。
## 玩完時畫面呼叫 record_result 一次寫入全部結果旗標與「玩過」旗標並要求存檔；中途離開什麼都不寫。

const GROUP := &"minigame_stations"
## 玩法登記：新增一種玩法在這裡加一行（畫面腳本要有 configure(data, station)、closed 訊號與靜態 validate_round）。
const SCREENS := {
	&"appraisal": preload("res://game/minigames/appraisal/appraisal_screen.gd"),
}

var data: MinigameData
var cell := Vector2i.ZERO

var _prompt: WorldPrompt
var _screen: CanvasLayer
var _starting := false
var _player_ref := PlayerRef.new()


func configure(p_data: MinigameData, p_cell: Vector2i) -> void:
	data = p_data
	cell = p_cell


func _ready() -> void:
	if data == null:
		push_error("[MinigameStation] 格 %s 沒有小遊戲資料，已移除。" % [cell])
		queue_free()
		return
	add_to_group(GROUP)
	if data.mount != null:
		var mount := PropNode.new()
		mount.setup(data.mount, Vector2(-data.mount.size.x * 0.5, -data.mount.size.y))
		add_child(mount)
	_prompt = WorldPrompt.new()
	_prompt.text = data.prompt_for(Story.language)
	_prompt.radius = maxf(data.reach.x, 24.0) + 24.0
	_prompt.offset = Vector2(0.0, -data.prompt_height)
	_prompt.reach_check = interaction_available
	_prompt.interaction_owner = self
	add_child(_prompt)
	Story.framing.register_target(self)
	GameState.flag_changed.connect(_on_flag_changed)
	_apply_state()


func is_done() -> bool:
	return GameState.has_flag(data.done_flag())


func is_offered() -> bool:
	if data.requires_flag != &"" and not GameState.has_flag(data.requires_flag):
		return false
	if data.unless_flag != &"" and GameState.has_flag(data.unless_flag):
		return false
	return data.replayable or not is_done()


## 玩完：一次寫入這一輪的結果旗標（例如 appraisal_ring = "taken"）與玩過旗標，並要求存檔。
func record_result(flags: Dictionary) -> void:
	for flag: Variant in flags:
		GameState.set_flag(StringName(str(flag)), flags[flag], false)
	GameState.set_flag(data.done_flag(), true, false)
	GameState.request_story_save()


func preview_available() -> bool:
	return false


func interaction_available() -> bool:
	if not is_offered() or is_instance_valid(_screen):
		return false
	var player := _player_ref.get_player(get_tree())
	if player == null or player.is_dead() or player.state == Player.State.MOUNTED or player.is_on_phone():
		return false
	var at := player.global_position - global_position
	return absf(at.x) <= data.reach.x and absf(at.y) <= data.reach.y


func _physics_process(_delta: float) -> void:
	if get_tree().paused or GameplayLock.is_locked() or not is_offered():
		return
	if Input.is_action_just_pressed(&"interact") and interaction_available() and Story.framing.is_interaction_target(self):
		start()


## 玩家按下互動：先播開始前的劇情（只播一次），播完人還在旁邊才打開畫面；播的時候再按一次就直接開始。
func start() -> void:
	if _starting:
		Story.drop_bubbles([String(data.intro_scene)])
		return
	_starting = true
	if data.intro_scene != &"":
		await Story.play_and_wait(data.intro_scene)
	_starting = false
	# 聽到一半走開了就不打開，回來再按一次。
	if is_instance_valid(self) and interaction_available():
		open()


## 打開小遊戲畫面（測試與開發快捷也走這裡）。回傳畫面；已經開著就回傳那一個。
func open() -> CanvasLayer:
	if is_instance_valid(_screen):
		return _screen
	var script: Script = SCREENS.get(data.game)
	if script == null:
		push_error("[MinigameStation] 小遊戲 %s 的玩法 %s 沒有登記，打不開。" % [data.id, data.game])
		return null
	_screen = script.new() as CanvasLayer
	_screen.call(&"configure", data, self)
	get_tree().root.add_child(_screen)
	_screen.connect(&"closed", _on_screen_closed, CONNECT_ONE_SHOT)
	return _screen


func _on_screen_closed() -> void:
	_screen = null
	_apply_state()
	if GameState.has_flag(data.done_flag()):
		for scene in data.after_scenes:
			Story.play(scene)


func _on_flag_changed(flag: StringName, _value: Variant) -> void:
	if flag == data.requires_flag or flag == data.unless_flag or flag == data.done_flag():
		_apply_state()


func _apply_state() -> void:
	visible = is_offered() or data.mount != null
	if _prompt != null:
		_prompt.enabled = is_offered()
		_prompt.text = data.prompt_for(Story.language)
