class_name CinematicFraming
extends CanvasLayer
## Story 持有的畫幅服務。只改遮幅；不縮放世界、不取得 GameplayLock、不寫故事狀態。
## 正式演出以 owner/token 管理，可巢狀；預告只讀人物／入口當下的可用性。

signal safe_rect_changed(rect: Rect2)
signal preview_target_changed(target: Node2D)

const ASPECT := 21.0 / 9.0
const ENTER_DISTANCE := 80.0
const EXIT_DISTANCE := 100.0
const SWITCH_ADVANTAGE := 16.0
const VERTICAL_RANGE := 56.0
const CHECK_INTERVAL := 0.1
const EASE_SECONDS := 0.28

var amount := 0.0:
	set(value):
		amount = clampf(value, 0.0, 1.0)
		_layout()
var _top: ColorRect
var _bottom: ColorRect
var _scopes: Dictionary[int, Dictionary] = {}
var _next_token := 0
var _targets: Array[Node2D] = []
var _priority_interactions: Array[Node2D] = []
var _consumed_targets: Dictionary[int, bool] = {}
var _selected: Node2D
var _prompt_target: Node2D
var _prompt_frame := -1
var _interaction_target: Node2D
var _interaction_frame := -1
var _player: Player
var _check_left := 0.0
var _goal := 0.0
var _tween: Tween
var _tween_clock_usec := 0


func _ready() -> void:
	layer = UiLayers.FRAMING
	process_mode = Node.PROCESS_MODE_ALWAYS
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bar)
		if top:
			_top = bar
		else:
			_bottom = bar
	get_viewport().size_changed.connect(_layout)
	Settings.display_changed.connect(_settings_changed)
	EventBus.player_spawned.connect(_player_spawned)
	EventBus.player_died.connect(func(_cause: StringName) -> void: reset())
	_layout()
	set_physics_process(false)
	set_process(false)


func _process(_delta: float) -> void:
	if _tween == null or not _tween.is_valid():
		set_process(false)
		return
	var now := Time.get_ticks_usec()
	var elapsed := float(now - _tween_clock_usec) * 0.000001
	_tween_clock_usec = now
	if not _tween.custom_step(elapsed):
		set_process(false)


static func rect_for(view_size: Vector2, ratio := 1.0) -> Rect2:
	var inset := maxf(0.0, (view_size.y - view_size.x / ASPECT) * 0.5) * clampf(ratio, 0.0, 1.0)
	return Rect2(Vector2(0, inset), Vector2(maxf(0, view_size.x), maxf(0, view_size.y - 2.0 * inset)))


func safe_rect() -> Rect2:
	return rect_for(get_viewport().get_visible_rect().size, amount)


func _layout() -> void:
	if not is_instance_valid(_top):
		return
	var view_size := get_viewport().get_visible_rect().size
	var rect := rect_for(view_size, amount)
	_top.position = Vector2.ZERO
	_top.size = Vector2(view_size.x, rect.position.y)
	_bottom.position = Vector2(0, rect.end.y)
	_bottom.size = _top.size
	_top.visible = rect.position.y > 0.0
	_bottom.visible = _top.visible
	safe_rect_changed.emit(rect)


func acquire(owner: Node) -> int:
	if not is_instance_valid(owner) or not owner.is_inside_tree() or owner.is_queued_for_deletion():
		push_error("[CinematicFraming] 演出來源必須位於場景樹中且未等待刪除。")
		return 0
	_next_token += 1
	var token := _next_token
	var cleanup := release.bind(token)
	_scopes[token] = {"owner": weakref(owner), "cleanup": cleanup}
	owner.tree_exiting.connect(cleanup, CONNECT_ONE_SHOT)
	_select(null)
	_set_goal(1.0)
	return token


func release(token: int) -> void:
	if not _scopes.has(token):
		return
	var entry := _scopes[token]
	_scopes.erase(token)
	var owner := (entry.owner as WeakRef).get_ref() as Node
	if is_instance_valid(owner) and owner.tree_exiting.is_connected(entry.cleanup):
		owner.tree_exiting.disconnect(entry.cleanup)
	_set_goal(0.0 if _scopes.is_empty() else 1.0)
	_check_left = 0.0


func scope_count() -> int:
	return _scopes.size()


## Priority interactions supply their full reach check and never preview a cutscene.
func register_target(target: Node2D, priority_interaction := false) -> void:
	if not is_instance_valid(target) or _targets.has(target) or _priority_interactions.has(target):
		return
	if priority_interaction:
		_priority_interactions.append(target)
	else:
		_targets.append(target)
		set_physics_process(true)
	target.tree_exiting.connect(unregister_target.bind(target), CONNECT_ONE_SHOT)


func unregister_target(target: Node2D) -> void:
	_targets.erase(target)
	_priority_interactions.erase(target)
	_consumed_targets.erase(target.get_instance_id())
	if _selected == target:
		_select(null)
		if _scopes.is_empty():
			_set_goal(0.0)
	set_physics_process(not _targets.is_empty())


func selected_target() -> Node2D:
	return _selected if is_instance_valid(_selected) else null


## 開始過的來源須退出距離後才再預告，避免播完站原地又把黑邊收起／展開。
func interaction_started(target: Node2D) -> void:
	_consumed_targets[target.get_instance_id()] = true


## 一次物理影格的互動鍵只選一次；開始交談後的可用性變化不會把同一鍵交給別人。
func is_interaction_target(target: Node2D) -> bool:
	if not Engine.is_in_physics_frame() or not Input.is_action_just_pressed(&"interact"):
		return _nearest_interaction() == target
	var frame := Engine.get_physics_frames()
	if _interaction_frame != frame:
		_interaction_frame = frame
		_interaction_target = _nearest_interaction()
	return _interaction_target == target


## The prompts in one rendered frame share a lookup. An input press uses live availability.
func is_interaction_prompt_target(target: Node2D) -> bool:
	return interaction_prompt_target() == target


func interaction_prompt_target() -> Node2D:
	var frame := Engine.get_process_frames()
	if frame != _prompt_frame:
		_prompt_frame = frame
		_prompt_target = _nearest_interaction()
	return _prompt_target


func _nearest_interaction() -> Node2D:
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if player == null or player is Player and not is_nan(player.cart_drive):
		return null   # 正被帶著走（開門、抱東西）：手上沒空，不提示別的事
	for candidate in _priority_interactions:
		if is_instance_valid(candidate) and bool(candidate.call("interaction_available")):
			return candidate
	var closest: Node2D
	var distance := INF
	if player is Player and player.carry != null:
		closest = player.carry.available_pickup()
		if closest != null:
			distance = absf(closest.global_position.x - player.global_position.x)
	for candidate in _targets:
		if not is_instance_valid(candidate) or HudRules.boss_fight and _waits_for_fight(candidate) or not bool(candidate.call("interaction_available")):
			continue
		var offset := candidate.global_position - player.global_position
		if (candidate is Portal or candidate is Vehicle or absf(offset.y) <= VERTICAL_RANGE) and absf(offset.x) < distance:
			closest = candidate
			distance = absf(offset.x)
	return closest


## 打頭目的時候不能做的事：撥電話、交談、看東西、買賣、小遊戲。門、開關、載具與撿東西照常。
static func _waits_for_fight(target: Node2D) -> bool:
	return target is Checkpoint or target is NpcActor or target is ShopStation or target is MinigameStation or target is CinematicEntrance


func _player_spawned(player: Node2D) -> void:
	_player = player as Player
	_check_left = 0.0


func _physics_process(delta: float) -> void:
	_check_left -= delta
	if _check_left > 0.0 or not _scopes.is_empty():
		return
	_check_left = CHECK_INTERVAL
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Player
	if not is_instance_valid(_player) or _player.is_dead() or _player.state == Player.State.MOUNTED \
			or get_tree().paused or GameplayLock.is_locked() or HudRules.hud_combat():
		_select(null)
		_set_goal(0.0, true)
		return
	var best: Node2D
	var best_distance := ENTER_DISTANCE
	var current_distance := INF
	for target in _targets:
		if not is_instance_valid(target) or not target.is_inside_tree():
			continue
		var offset := target.global_position - _player.global_position
		var id := target.get_instance_id()
		if _consumed_targets.has(id):
			if absf(offset.x) > EXIT_DISTANCE or absf(offset.y) > VERTICAL_RANGE:
				_consumed_targets.erase(id)
			else:
				continue
		if not bool(target.call("preview_available")):
			continue
		if absf(offset.y) > VERTICAL_RANGE:
			continue
		var distance := absf(offset.x)
		if target == _selected and distance <= EXIT_DISTANCE:
			current_distance = distance
		if distance < best_distance:
			best = target
			best_distance = distance
	if current_distance < INF and (best == null or best_distance + SWITCH_ADVANTAGE >= current_distance):
		best = _selected
		best_distance = current_distance
	_select(best)
	_set_goal(clampf((EXIT_DISTANCE - best_distance) / (EXIT_DISTANCE - NpcActor.INTERACT_RANGE), 0.0, 1.0) if best != null else 0.0)


func _select(target: Node2D) -> void:
	if _selected == target:
		return
	_selected = target
	preview_target_changed.emit(target)


func _set_goal(goal: float, immediate := false) -> void:
	if is_equal_approx(_goal, goal) and not immediate:
		return
	_goal = goal
	if _tween != null and _tween.is_valid():
		_tween.kill()
	set_process(false)
	if immediate or Settings.get_reduce_ui_motion():
		amount = goal
		return
	# 單調時鐘保留真正的0.28秒；暫停自動推進，避免另一階段再累加一次。
	_tween = create_tween()
	_tween.pause()
	# 短距離返回保留同樣的平均速度，不讓剛展開的一點黑邊占用整段時間。
	var duration := EASE_SECONDS * amount if is_zero_approx(goal) else EASE_SECONDS
	_tween.tween_property(self, "amount", goal, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween_clock_usec = Time.get_ticks_usec()
	set_process(true)


func _settings_changed() -> void:
	if Settings.get_reduce_ui_motion():
		_set_goal(_goal, true)
	_layout()


func reset() -> void:
	for token in _scopes.keys():
		release(token)
	_select(null)
	_set_goal(0.0, true)
	_check_left = 0.0


func clear_preview() -> void:
	_select(null)
	_set_goal(0.0 if _scopes.is_empty() else 1.0, true)
