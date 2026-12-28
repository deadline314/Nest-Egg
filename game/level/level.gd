class_name Level
extends Node2D
## 關卡場景：依 LevelData 建立地形、實體、玩家、鏡頭與 UI，並處理頭目戰、死亡與過關流程。
## 關卡本身不保存進度（交給 GameState），重來時直接重建整個 Level，保證狀態乾淨、不殘留記憶體。

signal retry_requested
signal menu_requested
signal completed
signal critical_save_requested
## Main 把轉場底下的準備做完了，開場過場可以蓋上來。
signal intro_released
## 玩家穿過出入口：請 Main 載入目標區域（路徑是 LevelData 的 .tres）。
signal area_requested(level_path: String)
## 最後一章的結尾短片播完：Main 存檔、開主選單跑製作名單。
signal credits_requested
## Main owns durable skip results; standalone Level previews remain local.
static var skip_handler: Callable
static var channel_handler: Callable

## 敵人身上現在有多少錢：和損血記在同一份，鍵是這個開頭加上生成鍵。
const PURSE := "purse_"
## 敵人換了打法沒有（Enemy.habit）：和錢記在同一份。
const HABIT := "habit_"
const EXIT_EDGE := 16
const ENCOUNTER_SNAPSHOT = preload("res://game/level/encounter_snapshot.gd")
const PLAYER_TUNING_PATH := "res://data/player/player_tuning.tres"
const ENTRY_BUILD_SLICE_USEC := 6000
const DEATH_SCREEN_DELAY := 1.1
const ORDINARY_DEATH_SCREEN_DELAY := 0.7
## 登場的敵人等門打開最多多久（毫秒）：門卡住或被別的東西關著時也照樣登場。
const DOOR_WAIT_MSEC := 1500
const VICTORY_DELAY := 2.8
## 章末畫面內容全部出現後停留幾秒。
const END_CARD_HOLD := 2.8
const BOSS_SPAWN_DELAY := 0.8
## 進入戰場左界多少像素後觸發頭目戰。
const ARENA_TRIGGER_MARGIN := 40.0
const FALL_LIMIT_MARGIN := 48.0
const BOSS_LIGHTING_ID := &"boss"
## 燈往上幾格內有實心地形就算吊在天花板；立桿與落地燈具離地最遠多少像素（約 4.5 公尺：再高的桿子比例不對，要把燈放低）。
const LAMP_CEILING_REACH := 6
const LAMP_POLE_MAX := 150.0
const BOSS_LIGHTING_FADE := 1.5
## 重生後多久播出「死亡次數的反應」通訊（等轉場揭開、玩家看清楚畫面）。
const RESPAWN_REACTION_DELAY := 1.2
## 沿電話線走時，雜訊完全蓋住畫面後至少停多久 (NE-646)：加上蓋住與揭開，整段一秒左右。
const LINE_HOLD := 0.35
## 第一次登記復原點後，重生時的提示。

var data: LevelData
var player: Player
var camera: LevelCamera
var hud: Hud
## 玩家死亡後為 true（Main 據此選擇重來的轉場）。
var died := false
## Pending automatic results keep route callbacks from saving half an event.
var channel_result_pending := false
var channel_sources: Array[Node] = []
## Only original authored map actors may settle durable NPC results.
var npc_sources: Array[NpcActor] = []
var _area_route_controls: Array[Dictionary] = []
var _area_route_before: Dictionary = {}

var _layout: LevelLayout
var _world: Node2D
var _entities: Node2D
## 角色圖層組的使用狀況（1 = 有角色在用），見 _claim_actor_layer。
var _actor_slots := PackedByteArray()
## 這一區實際用的光影區段（套過色彩腳本的複本），第一次用到時才建。
var _lighting_zones: Array[LightingZone] = []
var _lighting_zones_ready := false
var _back_wall: BackWall
var _facade_haze: FacadeHaze
var _bubbles: MapBubbles
var _tokens: AttackTokens
var _pause_menu: PauseMenu
var _inventory: InventoryScreen
var _background: LevelBackground
var _scenery_walls: BackWallGeometry
## 站在地上的擺設的接地陰影（BG-63）；擺設擺完後一次畫好。
var _prop_grounding: PropGrounding
## 地圖上手擺的道具佔的範圍：互動點的反光要落在它說的那件東西上。
var _prop_rects: Array[Rect2] = []
var _fog: FogLayer
## 這一關的雨（不下雨時是 null）。
var _rain: RainLayer
var _wet_ground: WetGround
var _stands: Array[StandLook.Stand] = []
var _lighting: LightingController
var _post: PostProcess
var _light_budget: LightBudget
var _foreground: ForegroundLayer
var _power_grid: PowerGrid
## 資料裡的光影事件加上目前斷電區域的事件（斷電變化時重建）。
var _lighting_event_list: Array[LightingEvent] = []
var _lighting_event_ids: Dictionary[StringName, bool] = {}
## 正在生效中的光影事件（id -> true）。
var _active_lighting_events: Dictionary[StringName, bool] = {}
var _arena_triggered := false
var _death_can_continue := true
var _boss_spawned := false
var _finished := false
var _next_story_trigger := 0
## 走過時條件還沒成立、成立後要補播的隨行通訊（NE-686）。
var _waiting_radio: Array[StringName] = []
## 持久世界（LevelData.persistent_world）：本輪的世界狀態跨區域與死亡保留。
var _persistent := false
## 穿過哪個出入口進來（空白＝不是穿過出入口進來的）。
var _entry_portal: StringName = &""
## 這一輪之前到過這個區域（地點標示用短版）。
var _revisit := false
## 結尾過場或章末畫面正在播（chapter_card_flag）。
var _chapter_card_playing := false
## 這次建立是不是從檢查點重生（沒有穿過出入口、且檢查點在這個區域）。
var _from_checkpoint := false
## 從電話線的這一頭走出來 (NE-646)：站在復原點那座亭子旁邊、手上拿著話筒；生命與彈藥照原本帶過來，不是重生。
var _by_phone := false
## 頭目倒下前不能用的電話亭：{腳底座標: 旗標}（地圖 JSON 的 locked_checkpoints，NE-461）。
var _checkpoint_locks := {}
## 本區域這一輪的狀態（GameState.area_state 的參考；非持久世界為空字典）。
var _area: Dictionary = {}
var _layout_revision := 1
var _resumed_presentation_completed := false
var _resumed_presentation_settled := false
var _resume_presentation_generation := 0
## 生成格鍵 -> 節點（敵人與拾取物；離開或死亡時據此判斷誰被消滅或撿走，節點可能已被釋放，所以不用型別字典）。
var _tracked: Dictionary = {}
var _training_stations: Array[TrainingStation] = []
var _portals: Dictionary[StringName, Portal] = {}
var _resume: Dictionary = {}
## True only after the entire live scene and resume state have been installed.
var _initialization_complete := false
var _slice_entry := false
var _building_entry := false
var _entry_slice_started := 0
var _death_entry: Dictionary = {}
var _death_cause: StringName = &""


## While Main's transition keeps the world paused, slice entry construction at
## safe phase boundaries; embedded levels retain synchronous initialization.
func configure(p_data: LevelData, slice_entry := false) -> void:
	data = p_data
	_slice_entry = slice_entry


func configure_resume(snapshot: Dictionary) -> void:
	_resume = snapshot


func is_initialized() -> bool:
	return _initialization_complete


## Original map surface for startup queries before the physics broadphase syncs.
## Dynamic objects remain the physics query's responsibility; missing map floor is INF.
func authored_floor_below(world_point: Vector2, max_distance := 320.0) -> Vector2:
	if _layout == null or _layout.tile_size <= 0 or not world_point.is_finite() or max_distance < 0.0 or absf(global_transform.determinant()) < 0.000001:
		return Vector2.INF
	var local_point := to_local(world_point)
	var tile := float(_layout.tile_size)
	var floor_y := _layout.floor_below(floori(local_point.x / tile), ceili(local_point.y / tile))
	if not is_finite(floor_y): return Vector2.INF
	var surface := to_global(Vector2(local_point.x, floor_y))
	if not is_equal_approx(surface.x, world_point.x) or surface.y < world_point.y or surface.y > world_point.y + max_distance:
		return Vector2.INF
	return surface


## 掉落物能不能落在這個地面點：不是尖刺，也不在會淹水的坑裡。
func is_item_spot(floor_point: Vector2) -> bool:
	if _layout == null or _layout.tile_size <= 0:
		return true
	var local := to_local(floor_point)
	if _layout.cell(floori(local.x / _layout.tile_size), floori((local.y - 2.0) / _layout.tile_size)) == "^":
		return false
	return not _entities.get_children().any(func(node: Node) -> bool: return node is FloodPit and (node as FloodPit).holds(floor_point))


func is_building_entry() -> bool:
	return _building_entry


func _ready() -> void:
	_building_entry = true
	if _slice_entry:
		await get_tree().process_frame  # 顯示轉場的載入文字後，才開始建立關卡。
	_entry_slice_started = Time.get_ticks_usec()
	await _build_entry()
	_building_entry = false


func _entry_checkpoint() -> void:
	if not _slice_entry or Time.get_ticks_usec() - _entry_slice_started < ENTRY_BUILD_SLICE_USEC:
		return
	await get_tree().process_frame
	_entry_slice_started = Time.get_ticks_usec()


func _build_entry() -> void:
	_layout = LevelBuilder.parse(data)
	if not _layout.is_valid():
		push_error("[Level] 關卡資料無效，返回主選單。")
		menu_requested.emit.call_deferred()
		return

	# Direct resume callers must obey the same strict identity boundary as RunSave.
	var definition := MapLayoutMigration.read(data)
	if definition.has("error"):
		push_warning("[Level] %s；原存檔保留。" % definition["error"])
		process_mode = Node.PROCESS_MODE_DISABLED
		menu_requested.emit.call_deferred()
		return
	_layout_revision = int(definition["revision"])
	if not _resume.is_empty():
		var migrated := MapLayoutMigration.runtime(_resume, data, _layout)
		if migrated.has("error"):
			push_warning("[Level] %s；原存檔保留。" % migrated["error"])
			process_mode = Node.PROCESS_MODE_DISABLED
			menu_requested.emit.call_deferred()
			return
		_resume = migrated["data"]
		var membership := ENCOUNTER_SNAPSHOT.prepare(_resume, data, _layout)
		if membership.has("error"):
			push_warning("[Level] %s；返回主選單，未套用遭遇狀態。" % membership["error"])
			process_mode = Node.PROCESS_MODE_DISABLED
			menu_requested.emit.call_deferred()
			return
	var pending_area: Dictionary = {}
	var restored_checkpoint: Dictionary = {}
	if data.persistent_world:
		var previous_area: Variant = GameState.area_states.get(String(data.id), {"consumed": {}, "damage": {}, "world": {}})
		if not previous_area is Dictionary:
			push_warning("[Level] %s/area：狀態不是物件；原存檔保留。" % data.resource_path)
			process_mode = Node.PROCESS_MODE_DISABLED
			menu_requested.emit.call_deferred()
			return
		var migrated_area := MapLayoutMigration.area(previous_area, definition)
		if migrated_area.has("error"):
			push_warning("[Level] %s %s；原存檔保留。" % [data.resource_path, migrated_area["error"]])
			process_mode = Node.PROCESS_MODE_DISABLED
			menu_requested.emit.call_deferred()
			return
		pending_area = migrated_area["data"]
		# 沿電話線過來時，復原點已經是現在這一版地圖的位置，不再換算。
		if previous_area.get("layout_revision", 1) != _layout_revision and GameState.checkpoint_applies(data.resource_path) and GameState.pending_booth == GameState.NO_BOOTH:
			restored_checkpoint = MapLayoutMigration.checkpoint(GameState.checkpoint_world, GameState.checkpoint_position, definition, _layout)
			if restored_checkpoint.has("error"):
				push_warning("[Level] %s %s；原存檔保留。" % [data.resource_path, restored_checkpoint["error"]])
				process_mode = Node.PROCESS_MODE_DISABLED
				menu_requested.emit.call_deferred()
				return
	await _entry_checkpoint()
	_persistent = data.persistent_world
	if _resume.get("dead", false):
		died = true
		_finished = true
		_death_entry = _resume.get("death_entry", {})
		_death_cause = StringName(_resume.get("death_cause", "unknown"))
		_death_can_continue = _resume.get("can_continue", true)
	elif _resume.get("ending", false):
		_finished = true
	GameState.current_level_path = data.resource_path
	# 這一輪之前到過這裡（地圖已有探索紀錄）：地點標示用短版。要在這次進場揭露地圖之前判斷。
	_revisit = QuestMapState.for_run().explored.has(data.resource_path)
	_entry_portal = GameState.take_pending_portal()
	_from_checkpoint = _entry_portal == &"" and GameState.checkpoint_applies(data.resource_path)
	_by_phone = GameState.take_pending_booth() != GameState.NO_BOOTH and _from_checkpoint
	if _persistent:
		_area = GameState.area_state(data.id)
		_area.merge(pending_area, true)
		if not restored_checkpoint.is_empty():
			GameState.checkpoint_world = restored_checkpoint["world"]
			GameState.checkpoint_position = restored_checkpoint["position"]
	elif not _resume.is_empty():
		_area = _resume.get("area", {"consumed": {}, "damage": {}, "world": {}})
	# 成長進度（信用點、改裝）：從檢查點重生就還原成檢查點當下，否則還原成進入關卡時；要在玩家（武器欄）建立之前。
	# 持久世界不回溯：成長一直往前累積（死亡只扣信用點）。
	if not _persistent and _resume.is_empty():
		Progression.restore(GameState.checkpoint_progress if _from_checkpoint else GameState.level_start_progress)
	# 環境光：沒被光源照到的東西會被壓暗；發光的東西用自發光材質不受影響（見 LightKit.mark_emissive）。
	var ambient := CanvasModulate.new()
	ambient.name = "Ambient"
	add_child(ambient)

	_background = LevelBackground.new()
	if data.environment != null:
		_background.backdrop = data.environment.backdrop
		_background.sky = data.environment.sky
		_background.daytime = data.environment.daytime
		_background.open_sky = data.environment.open_sky
	add_child(_background)
	_world = Node2D.new()
	_world.name = "World"
	add_child(_world)
	add_child(PropLife.new())

	RigInput.slopes = _layout.slopes + _layout.ramps
	RigInput.treads = _layout.stairs
	_stands = StandLook.of_level(data, _layout)
	var back_wall := BackWall.new()
	back_wall.name = "BackWall"
	_world.add_child(back_wall)
	back_wall.interior_rects = BackWall.interior_from_layout(data.load_layout_value("interior_backs"), _layout.tile_size, "%s（%s）" % [data.id, data.layout_path])
	back_wall.plate_id = String(data.id)
	back_wall.setup(_layout, hash(data.id), data.environment)
	_scenery_walls = back_wall.geometry
	_background.cover = OpaqueCover.new(_layout, _scenery_walls.support_rects)
	_back_wall = back_wall
	_spawn_facade_haze(back_wall)
	await _entry_checkpoint()

	_prop_grounding = PropGrounding.new()
	PropNode.set_tone(back_wall.plate.tone if back_wall.plate != null else {})
	PropNode.set_air(_profile_at_tile(0).fog_color if _profile_at_tile(0) != null else data.fog_color)
	var scenery_start := _world.get_child_count()
	await _spawn_decor()
	_lower_scenery(scenery_start, WorldLayers.DECOR)
	await _entry_checkpoint()
	# 牆上的影子畫在背牆與牆面裝飾之上、擺設與角色之下。
	var wall_shadows := WallShadows.new()
	wall_shadows.name = "WallShadows"
	wall_shadows.setup(_scenery_walls.support_rects, _layout)
	_world.add_child(wall_shadows)
	scenery_start = _world.get_child_count()
	await _spawn_props()
	_lower_scenery(scenery_start, WorldLayers.PROPS)
	await _entry_checkpoint()

	var terrain := Terrain.new()
	terrain.name = "Terrain"
	terrain.z_index = WorldLayers.TERRAIN
	_world.add_child(terrain)
	terrain.wall_geometry = back_wall.geometry
	terrain.has_ground_section = data.load_layout_value("ground_section") != null
	terrain.build(_layout, data.environment, data.load_regions(), _stands)
	_spawn_ground_section()
	_spawn_containers()
	_world.add_child(_prop_grounding)
	_prop_grounding.build_chunks(Rect2(Vector2.ZERO, _layout.pixel_size()))
	if not _layout.ghost_rects.is_empty():
		var ghosts := GhostPlatforms.new()
		ghosts.name = "GhostPlatforms"
		_world.add_child(ghosts)
		ghosts.build(_layout)
	await _entry_checkpoint()

	_entities = Node2D.new()
	_entities.name = "Entities"
	_world.add_child(_entities)
	_entities.child_entered_tree.connect(_send_behind_characters)

	var projectiles := Node2D.new()
	projectiles.name = "Projectiles"
	projectiles.z_index = WorldLayers.PROJECTILES
	_world.add_child(projectiles)
	ProjectilePool.bind_container(projectiles)

	var fx := Node2D.new()
	fx.name = "Fx"
	fx.z_index = WorldLayers.FX
	_world.add_child(fx)
	Fx.bind_container(fx)
	LightKit.mark_flashes(fx)

	_spawn_atmosphere()
	_foreground = ForegroundLayer.new()
	# 上下落差大的關卡，各欄地面的中位數會落在半空中，前景欄杆就橫在下層的路前面；地圖可以寫 foreground_row 指定最低那層地面的列。
	var foreground_row: Variant = data.load_layout_value("foreground_row")
	_foreground.ground_y = float(foreground_row) * _layout.tile_size if foreground_row is float or foreground_row is int else _layout.ground_y
	add_child(_foreground)

	if _slice_entry:
		await QuestMapIndex.prepare_chapter(data.chapter, _entry_checkpoint)
	hud = Hud.new()
	add_child(hud)
	await _entry_checkpoint()

	_power_grid = PowerGrid.new()
	_power_grid.name = "PowerGrid"
	_power_grid.tile_size = _layout.tile_size
	add_child(_power_grid)
	_power_grid.zone_changed.connect(func(_zone: StringName, _powered: bool) -> void: _rebuild_lighting_events())

	await _spawn_static_entities()
	await _entry_checkpoint()
	await _spawn_cinematic_entries()
	await _entry_checkpoint()
	var player_textures: Array[Texture2D] = []
	if _slice_entry:
		player_textures = await RigLibrary.prepare_skin_textures(PlayerVisual.SKIN_ID, _entry_checkpoint)
	_spawn_player()
	await _spawn_haul()
	player_textures.clear()
	await _entry_checkpoint()
	_spawn_puzzle_rooms()
	_fit_doors_to_props()
	# 從檢查點重生：還原被打破的箱子、開關、閘門與電力（要在光影設定之前，事件才會正確）。
	WorldState.restore(get_tree(), _resume.get("world", {}) if not _resume.is_empty() else (_area.get("world", {}) if _persistent else GameState.checkpoint_world))
	_rebuild_lighting_events()

	for problem in data.validate_lighting():
		push_error("[Level] %s" % problem)
	# 背景音樂先知道進入了哪一關，之後光影區段的宣告（zone_changed）才會選出曲目。
	Music.enter_level(data.id)
	tree_exiting.connect(Music.leave_level)
	_post = PostProcess.new()
	add_child(_post)
	var render_scale := RenderScale.new()
	render_scale.setup(self, _post)
	add_child(render_scale)
	_lighting = LightingController.new()
	add_child(_lighting)
	_lighting.setup(_scripted_zones(), _layout.tile_size, player, ambient, _background, _fog, data.fog_color, _post)
	_lighting.facade_haze = _facade_haze
	_lighting.lightning_rate = Weather.lightning_rate(data.id)
	_lighting.near_lightning_rate = Weather.near_lightning_rate(data.id)
	_lighting.weather = _rain
	_spawn_key_light()
	_spawn_near_foreground()
	# 從檢查點重生時若正好在事件範圍內，直接套用，不從區段光影漸變。
	_update_lighting_events(0.0)
	_lighting.snap()
	_light_budget = LightBudget.new()
	add_child(_light_budget)
	await _entry_checkpoint()

	camera = LevelCamera.new()
	camera.follow_player(player)
	add_child(camera)
	camera.set_bounds(_layout.view_rect())
	camera.set_restrained_view(data.restrained_view_columns, _layout.tile_size, _layout.width, data.resource_path)
	camera.snap_to_target()
	# 恢復arena會鎖camera；須在玩家與鏡頭完成初始化後領回runtime。
	if not _restore_run_entities():
		process_mode = Node.PROCESS_MODE_DISABLED
		menu_requested.emit.call_deferred()
		return
	_spawn_traversal_trial()
	_spawn_lamp_search()
	_spawn_meal_round()
	_spawn_collector_round()
	NamedWatch.attach(self)
	RecorderLoop.attach(self)
	SlipLoop.attach(self)
	LunchboxLoop.attach(self)
	WardListLoop.attach(self)
	LanternLoop.attach(self)
	SongBookLoop.attach(self)
	PayerLedger.attach(self)
	LedgerVisitors.attach(self, _layout, _entities)
	OpeningErrand.attach(self)
	HomeMeal.attach(self)
	StreetAct.attach(self, _layout, _entities)
	WalkCompanion.attach(self, _layout)
	await _entry_checkpoint()

	_tokens = AttackTokens.new(data.attack_caps)
	AttackTokens.active = _tokens
	tree_exiting.connect(func() -> void:
		if AttackTokens.active == _tokens:
			AttackTokens.active = null)

	_bubbles = MapBubbles.new()
	_bubbles.anchor_resolver = _bubble_anchor
	_bubbles.crosshair = hud.crosshair
	add_child(_bubbles)
	Story.set_bubble_host(_bubbles)

	_pause_menu = PauseMenu.new()
	_pause_menu.chapter = data.chapter
	if data.skip_portal != &"":
		_pause_menu.skip_label = data.skip_label
		_pause_menu.skip_note = data.skip_note
		_pause_menu.skip_label_i18n = data.skip_label_i18n
		_pause_menu.skip_note_i18n = data.skip_note_i18n
	add_child(_pause_menu)
	_pause_menu.skip_requested.connect(_skip_area)
	_pause_menu.retry_requested.connect(_request_retry)
	_pause_menu.menu_requested.connect(_request_menu)
	await _entry_checkpoint()

	_inventory = InventoryScreen.new()
	_inventory.configure(player)
	add_child(_inventory)

	EventBus.player_died.connect(_on_player_died)
	# 遊戲中以準星取代系統游標；離開關卡時還原。
	UiKit.set_cursor_visible(false)
	tree_exiting.connect(UiKit.set_cursor_visible.bind(true))
	EventBus.boss_defeated.connect(_on_boss_defeated)
	if not data.channel_scenes.is_empty() or not data.channel_done_flags.is_empty() or not data.channel_cleared_flags.is_empty():
		EventBus.mechanism_toggled.connect(_on_channel_toggled)  # 關卡釋放時自動斷線
	# 玩家在這個區域的時候，背景預載鄰居與接下來的過場舞台（下次進場不用當場解碼貼圖）。
	_initialization_complete = true
	player.arrive()
	hud.quest_guidance.sample_exploration()
	if _entry_portal == &"":   # 從選單、死亡重來或電話亭進來：滑鼠還停在按鈕上，先別跟著它轉
		var way := hud.quest_guidance.way_from(player.global_position.x) if _resume.is_empty() else 0
		player.rest_aim(player.aim_dir if way == 0 else Vector2(way, 0))
	if data.complete_on_flag != &"":
		GameState.flag_changed.connect(_on_completion_flag)
		if GameState.has_flag(data.complete_on_flag):
			_on_completion_flag.call_deferred(data.complete_on_flag, true)
	if data.chapter_card_flag != &"":
		GameState.flag_changed.connect(_on_chapter_card_flag)
		_catch_up_chapter_card()
	if data.jacket_off_flag != &"":
		GameState.flag_changed.connect(_on_jacket_flag)
		player.wear_jacket(not GameState.has_flag(data.jacket_off_flag))
	if data.jacket_taken_flag != &"" and GameState.has_flag(data.jacket_taken_flag):
		GameState.set_flag(data.jacket_taken_flag, false)
	if _arena_triggered and not _boss_spawned and not _resume.get("ending", false) and not _resume.get("dead", false):
		_resume_pending_boss.call_deferred()
	AssetPrefetch.schedule_neighbors(data)
	# 換到這個區域之後、以及離開它之後，把沒有人在用的環境貼圖放掉（BG-32）。
	TextureRelease.request()
	tree_exited.connect(TextureRelease.request)
	if _resume.get("dead", false):
		_resume_death.call_deferred()
	elif _resume.get("cinematic", "") != "":
		# A resumed important radio must acquire its pause before the first
		# physics turn; deferring at a flooded plate can otherwise kill the player.
		if Story.scene_mode(StringName(_resume["cinematic"])) == Story.MODE_RADIO:
			_resume_cinematic()
		else:
			_resume_cinematic.call_deferred()
	elif _resume.get("ending", false):
		_resume_ending.call_deferred()
	else:
		_begin_intro.call_deferred()
		_begin_death_reactions.call_deferred()


## 讓天氣打一次閃電（頭目戰的主雷用）；間隔與亮度上限照天氣的規則，太近就回傳 false、什麼都不做。
func strike_lightning(kind := LightningBolt.Kind.NEAR, gap := LightingController.LIGHTNING_MIN_GAP, reach := 1.0) -> bool:
	return _lighting != null and _lighting.strike(kind, gap, reach)


## 短片要在這一刻打閃電：不管上一次是多久以前（進關卡後本來有幾秒不打）。
func strike_on_cue() -> void:
	if _lighting != null:
		_lighting.clear_lightning_gap()
		_lighting.strike(LightningBolt.Kind.NEAR)


func lightning_level() -> float:
	return _lighting.lightning_level() if _lighting != null else 0.0


func _process(delta: float) -> void:
	if _initialization_complete and not _finished and is_instance_valid(player) and not player.is_dead():
		GameState.run_time += delta


func _physics_process(delta: float) -> void:
	if _tokens != null:
		_tokens.advance(delta)  # 令牌的保留時間跟敵人預兆用同一個遊戲時鐘（NE-431）
	if not _initialization_complete or _layout == null or not is_instance_valid(player):
		return
	_check_story_triggers()
	if not _waiting_radio.is_empty() and not Story.waits_to_follow(_waiting_radio.back()):
		Story.cut_radio()  # 走到這裡之前那段沒說完的話已經過時了
		Story.play(_waiting_radio.pop_back())
	_put_gun_away()
	_update_lighting_events()
	if _arena_triggered or _layout.arena_x < 0.0:
		return
	if player.global_position.x > _layout.arena_x + ARENA_TRIGGER_MARGIN:
		_start_boss_fight()


# ---------------------------------------------------------------------------
# 劇情
# ---------------------------------------------------------------------------

## 開場：從關卡開頭進入時播放開場過場，接著標示地點（從檢查點重生時略過）。
## 地點標示（NE-421）：章節名不疊在遊戲畫面上，只在暫停、存檔、任務與地圖出現；進入地點時右下角淡入地名。
## 章節第一個區域、穿過出入口、從主選單接續存檔時顯示；回訪用短版；死亡重生不顯示。
func _begin_intro() -> void:
	if not is_inside_tree():
		return
	# 接續存檔（_resume 只在主選單「繼續遊戲」時有內容）：就算這一區登記過檢查點也告訴玩家人在哪裡。
	if not _resume.is_empty() and _announces_location():
		_show_location()
	if _from_checkpoint:
		AreaFilm.leave_traces(self)  # 從電話亭重來也一樣要有會抓人的手臂、會摔死的步道
		if _by_phone and _announces_location():
			_show_location()
		return
	if data.intro_scene != &"" and not Story.was_seen(data.intro_scene):
		if hold_intro:
			await intro_released
		if not await _play_flow_scene(data.intro_scene):
			return
		if not is_inside_tree():
			return
	# 第一次走進來（NE-638）；舊存檔早就來過的區域不補演。
	var film: AreaFilm = null
	if not _finished and _resume.is_empty() and _entry_portal != &"" and not _revisit:
		film = AreaFilm.attach(self)
	if _resume.is_empty() and (_entry_portal != &"" or data.show_chapter_card) and _announces_location():
		_show_location(film)
	if _finished:
		return
	AreaFilm.leave_traces(self)
	if data.complete_after_intro:
		_finished = true
		_close_menus()
		await _run_ending()
	elif data.after_intro_portal != &"":
		var portal: Portal = _portals.get(data.after_intro_portal)
		if portal == null:
			push_error("[Level] %s 的 after_intro_portal「%s」在地圖上找不到" % [data.id, data.after_intro_portal])
		else:
			portal.try_use()


## 過場一蓋上來關卡就不畫了：畫質要先量完、關卡要先畫過幾格，才換它（由 Main 設定與放行）。
var hold_intro := false


func release_intro() -> void:
	hold_intro = false
	intro_released.emit()


func _put_gun_away() -> void:
	if not data.unarmed:
		return
	var away := (data.unarmed_after.is_empty() or GameState.has_flag(data.unarmed_after)) and (data.unarmed_to <= 0.0 or player.global_position.x < data.unarmed_to)
	if player.unarmed_here != away:   # 只在走進走出的那一刻換；其他時候空著手是手上有別的事，不能每一格把槍塞回去
		player.unarmed_here = away
		player.set_noncombat_room(away)


## 氣泡的講者在地圖上的位置：凜是玩家，其餘是 speaker 對得上、目前在場的場景人物（物件與耳機裡的聲音不算）；
## 找不到回傳 null（該段改用通訊）。
func _bubble_anchor(speaker_id: String) -> Node2D:
	if speaker_id == "rin":
		return player if is_instance_valid(player) else null
	for node in get_tree().get_nodes_in_group(NpcActor.GROUP):
		var npc := node as NpcActor
		if npc != null and npc.data != null and npc.data.kind == NpcData.Kind.PERSON and npc.is_present() \
				and (npc.data.speaker == speaker_id or String(npc.data.id) == speaker_id):
			for voice: Node2D in get_tree().get_nodes_in_group(MapBubbles.VOICES):
				if voice.has_meta(MapBubbles.VOICE_CARRIED) and String(voice.get_meta(MapBubbles.VOICE_OF, &"")) == speaker_id and is_instance_valid(player) \
						and absf(voice.global_position.y - player.global_position.y) < absf(npc.global_position.y - player.global_position.y):
					return voice
			return npc
	var nearest: Enemy = null  # 頭目開打前後說的話（NE-567）；同一種有好幾個時是離玩家最近的那個
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.data == null or String(enemy.data.id) != speaker_id or enemy.is_dying():
			continue
		if nearest == null or is_instance_valid(player) and enemy.global_position.distance_squared_to(player.global_position) < nearest.global_position.distance_squared_to(player.global_position):
			nearest = enemy
	if nearest == null:
		for node in get_tree().get_nodes_in_group(MapBubbles.VOICES):
			if String(node.get_meta(MapBubbles.VOICE_OF, &"")) == speaker_id:
				return node as Node2D
	return nearest


## 死亡重生後：累計死亡達到次數時，播出這一章設定的反應通訊（見 StoryReactions）。只改措辭，不影響流程與難度。
func _begin_death_reactions() -> void:
	if not GameState.consume_respawn() or not is_inside_tree():
		return
	await get_tree().create_timer(RESPAWN_REACTION_DELAY, false).timeout
	if not is_inside_tree():
		return
	if GameState.consume_checkpoint_notice():
		# 說明由醒來的那座電話亭自己說（NE-494）；找不到亭子才退回畫面上的橫幅。
		var booth := _booth_at(GameState.checkpoint_position)
		var registered := Checkpoint.copy_text("registered")
		if booth != null:
			booth.show_caption(registered, Checkpoint.CAPTION_NOTICE)
		else:
			EventBus.toast_requested.emit(registered)
	Story.play_respawn_reactions(data.chapter)


## 這個位置上的電話亭（重生點）；沒有回傳 null。
func _booth_at(point: Vector2) -> Checkpoint:
	for node in _entities.get_children():
		if node is Checkpoint and (node as Checkpoint).global_position.distance_to(point) < 1.0:
			return node
	return null


## 這一區要不要標示地點：章末收尾與進場後自動離開的過渡區域不標示。
func _announces_location() -> bool:
	return data.announce_area and not data.complete_after_intro and data.after_intro_portal == &""


func _show_location(film: AreaFilm = null) -> LocationMarker:
	# 精簡模式（NE-510）：回訪不再標示地名，第一次到訪才需要知道到了哪裡。
	if _revisit and not bool(HudRules.value("location_revisit")):
		return null
	var marker := LocationMarker.for_level(data, Story.language, _revisit)
	if marker != null:
		if film != null and film.spec["kind"] == "film":  # 短片裡沒有儀表，地名放到她的另一側，不壓在她身上；儀表一回來就讓出右下角
			marker.left_side = player.global_position.x > camera.rest_point().x
			film.ended.connect(marker.go_left)
		add_child(marker)
	return marker


## 章末畫面：全片少數保留的章節卡（章名在這裡第一次正式出現）。
func _end_card(info: Dictionary, returns_to_world := false) -> ChapterCard:
	var card := ChapterCard.new()
	card.returns_to_world = returns_to_world
	var parts := ChapterCard.split_end_title(str(info.get("title", "")), str(info["end_title"]))
	card.title = str(info["end_title"])
	card.chapter_number = parts[0]
	card.chapter_name = parts[1]
	card.seal_text = parts[2]
	card.subtitle = str(info.get("teaser", ""))
	card.hold = END_CARD_HOLD
	add_child(card)
	return card


## Actor capability without a reverse dependency from enemies to Level.
func has_durable_channel_owner() -> bool:
	return data != null and data.durable_channel_results and channel_handler.is_valid()


## 機關頻道啟動時播放對應的場景（LevelData.channel_scenes）。
func _on_channel_toggled(channel: StringName, active: bool) -> void:
	if channel_handler.is_valid() and channel_handler.call(self, channel, active): return
	var flags := data.channel_done_flags if active else data.channel_cleared_flags
	if flags.has(channel):
		var extra: PackedStringArray = (data.channel_done_extra_flags if active else data.channel_cleared_extra_flags).get(channel, PackedStringArray())
		if extra.size() > LevelData.MAX_CHANNEL_RESULT_FLAGS:
			push_warning("[Level] channel/%s extra flags exceed supported bound" % channel)
			return
		var names := PackedStringArray([String(flags[channel])])
		names.append_array(extra)
		var changed := false
		for flag: String in names:
			if not flag.is_empty() and not GameState.has_flag(StringName(flag)):
				GameState.set_flag(StringName(flag))
				changed = true
		if changed: Story.outcomes.refresh_derived()
	if active and data.channel_scenes.has(channel):
		Story.play(data.channel_scenes[channel])


## 資料裡的光影事件加上斷電區域的事件；電力變化或還原檢查點後重建。
func _rebuild_lighting_events() -> void:
	_lighting_event_list.clear()
	_lighting_event_list.append_array(data.lighting_events)
	_lighting_event_list.append_array(_power_grid.blackout_events())
	_lighting_event_ids.clear()
	for event in _lighting_event_list:
		if event != null:
			_lighting_event_ids[event.id] = true


## 玩家進入／離開光影事件範圍（停電走廊、斷電區域…）時請求或結束覆蓋。fade_override >= 0 時用它當淡入時間。
func _update_lighting_events(fade_override := -1.0) -> void:
	var tile := player.global_position.x / float(_layout.tile_size)
	for event in _lighting_event_list:
		if event == null or event.profile == null:
			continue
		var inside := event.contains_tile(tile) and (event.requires_flag == &"" or GameState.has_flag(event.requires_flag))
		if inside and not _active_lighting_events.has(event.id):
			_active_lighting_events[event.id] = true
			EventBus.lighting_override_requested.emit(event.id, event.profile, event.fade_in if fade_override < 0.0 else maxf(0.01, fade_override))
		elif not inside and _active_lighting_events.has(event.id):
			_active_lighting_events.erase(event.id)
			EventBus.lighting_override_cleared.emit(event.id, event.fade_out)
	# 事件本身消失了（電力恢復）：結束仍在生效的覆蓋。
	if _has_stale_active_event():
		for id in _active_lighting_events.keys():
			if not _lighting_event_ids.has(id):
				_active_lighting_events.erase(id)
				EventBus.lighting_override_cleared.emit(id, PowerGrid.BLACKOUT_FADE_OUT)


func _has_stale_active_event() -> bool:
	for id in _active_lighting_events:
		if not _lighting_event_ids.has(id):
			return true
	return false


## 玩家越過 & 觸發點時播放對應的通訊（每輪只播一次，重生後不重播）。
func _check_story_triggers() -> void:
	while _next_story_trigger < _layout.story_triggers.size():
		var trigger: Dictionary = _layout.story_triggers[_next_story_trigger]
		if player.global_position.x < trigger["x"]:
			return
		if Story.waits_to_follow(trigger["scene"]):
			_waiting_radio.append(trigger["scene"])
		else:
			Story.play(trigger["scene"])
		_next_story_trigger += 1


# ---------------------------------------------------------------------------
# 建立實體
# ---------------------------------------------------------------------------

func _spawn_static_entities() -> void:
	for cells in _layout.spike_rects:
		var spikes := Spikes.new()
		spikes.setup(_layout.cells_to_pixels(cells))
		_entities.add_child(spikes)
	for i in _layout.laser_rects.size():
		var fence := LaserFence.new()
		fence.setup(_layout.cells_to_pixels(_layout.laser_rects[i]), i * 0.7)
		_entities.add_child(fence)
	for voice in MapBubbles.voices_from_layout(data.load_layout_value("voices"), _layout, "%s（%s）" % [data.id, data.layout_path]):
		_entities.add_child(voice)
	_checkpoint_locks = Checkpoint.locks_from_layout(data.load_layout_value("locked_checkpoints"), _layout, "%s（%s）" % [data.id, data.layout_path])
	for pos in _layout.checkpoints:
		var checkpoint := Checkpoint.new()
		checkpoint.position = pos
		checkpoint.requires_flag = _checkpoint_locks.get(pos, &"")
		checkpoint.host = self
		checkpoint.look_id = PhoneLine.look_id(data.resource_path, PhoneLine.cell_at(pos, _layout.tile_size))
		checkpoint.travel_requested.connect(_on_phone_travel)
		checkpoint.modulate = _fixture_tint()
		_entities.add_child(checkpoint)
		if data.load_layout_value("fixture_tint") != null:
			checkpoint.catch_sun()
	for pos in _layout.health_pickups:
		var key := "health@%d,%d" % [int(pos.x), int(pos.y)]
		if _area.get("consumed", {}).has(key):
			continue
		var pickup := HealthPickup.new()
		pickup.position = pos
		_entities.add_child(pickup)
		_tracked[key] = pickup
	# 每個光影區段亮著的燈依序輪到供電狀況訂的狀態（穩定、接觸不良、快壞了）。
	var lit_lamps_by_zone := {}
	var buzzing: Array[Lamp] = []
	var fixture_overrides := _lamp_fixture_overrides()
	# 指定燈具的燈（補光用）不佔輪流換款、左右鏡像與供電狀況的序號：加了它們，原本那些燈的樣子一盞都不變。
	var style_ordinal := 0
	for i in _layout.lamps.size():
		await _entry_checkpoint()
		var lamp := Lamp.new()
		lamp.position = _layout.lamps[i] + Vector2(0, 2)
		# 風格由所在區段決定；沒有區段時維持霓虹三原色交錯。
		var tile := int(lamp.position.x / _layout.tile_size)
		lamp.floor_y = _layout.floor_below(tile, int(lamp.position.y / _layout.tile_size))
		var profile := _profile_at_tile(tile)
		var cell := Vector2i(tile, int(_layout.lamps[i].y / _layout.tile_size))
		var placed := fixture_overrides.has(cell)
		lamp.ceiling_y = _lamp_ceiling(tile, cell.y, placed)
		var ordinal := style_ordinal
		if not placed:
			style_ordinal += 1
		if profile != null and profile.lamp_style != null:
			lamp.flipped = ordinal % 2 == 1
			lamp.apply_style(profile.lamp_style, hash(Vector2i(tile, int(lamp.position.y))), _lamp_supports(lamp, _scenery_walls), ordinal)
			if placed:
				# 補光的燈是為了讀得出地形與站位：不會是壞的，也不閃。
				var placed_spec: Dictionary = fixture_overrides[cell]
				lamp.energy *= float(placed_spec["energy"])
				lamp.radius *= float(placed_spec["radius"])
				lamp.glow_scale = float(placed_spec["glow"])
				lamp.use_fixture(placed_spec["id"], _lamp_supports(lamp, _scenery_walls))
				lamp.dead = false
				lamp.lit_flag = placed_spec["flag"]
				lamp.emergency = placed_spec["emergency"]
				lamp.by_day = placed_spec["by_day"]
				lamp.wall_shadow = placed_spec["wall_shadow"]
		else:
			lamp.color = [Palette.CYAN, Palette.MAGENTA, Palette.NEON_YELLOW][i % 3]
			var supports := _lamp_supports(lamp, _scenery_walls)
			if placed:
				# 沒有光影區段的地方也照地圖寫明的燈具（與燈色）畫，NE-462。
				var free_spec: Dictionary = fixture_overrides[cell]
				if free_spec["color"] != null:
					lamp.color = free_spec["color"]
					# 寫明的燈色要看得出來：燈具本身的光色只留一點（預設只混 0.18，冷白的燈具會蓋過寫的暖色）。
					lamp.zone_tint = 0.85
				lamp.energy *= float(free_spec["energy"])
				lamp.radius *= float(free_spec["radius"])
				lamp.glow_scale = float(free_spec["glow"])
				lamp.use_fixture(free_spec["id"], supports)
				lamp.lit_flag = free_spec["flag"]
				lamp.emergency = free_spec["emergency"]
				lamp.by_day = free_spec["by_day"]
				lamp.wall_shadow = free_spec["wall_shadow"]
			else:
				lamp.use_fixture(LampFixtures.pick(PackedStringArray(), supports, i, 0), supports)
		var lamp_row := int(lamp.position.y / _layout.tile_size)
		lamp.settle(func(x: float) -> float: return _layout.floor_below(int(x / _layout.tile_size), lamp_row),
				func(at: Vector2) -> bool: return _scenery_walls == null or _scenery_walls.covers(Rect2(at - Vector2(2.0, 2.0), Vector2(4.0, 4.0))))
		if profile != null and profile.lamp_style != null and not lamp.dead:
			var state := LampFlicker.STABLE
			if placed:
				# 補光的燈在電力不足的區域也只是接觸不良（大多亮著、偶爾暗一下），不會是快壞的：要讀得出地形。
				state = LampFlicker.STABLE if profile.lamp_style.supply_id() == LampFlicker.STABLE else &"loose"
			else:
				var lit: int = lit_lamps_by_zone.get(profile.id, 0)
				lit_lamps_by_zone[profile.id] = lit + 1
				state = LampFlicker.state_for(profile.lamp_style.supply_id(), lit)
			lamp.use_flicker(state, hash(Vector2i(tile, lamp_row)))
			if LampFlicker.buzz(lamp.flicker_state) > 0.0:
				buzzing.append(lamp)
		lamp.shootable = data.shootable_lamps or data.scenery_reacts
		lamp.hinted = data.shootable_lamps
		_world.add_child(lamp)
	if not buzzing.is_empty():
		var buzz := LampBuzz.new()
		buzz.name = "LampBuzz"
		buzz.setup(buzzing)
		_world.add_child(buzz)
	for hint in _layout.hints:
		var sign := HintSign.new()
		sign.text = str(hint["text"])
		sign.position = hint["position"]
		_entities.add_child(sign)
	var staged := StagedEntrance.parse(data.load_layout_value("staged_enemies"), "%s（%s）" % [data.id, data.layout_path])
	for spawn in _layout.spawns:
		await _entry_checkpoint()
		var resource: Resource = spawn["resource"]
		var key := _spawn_key(spawn)
		var trackable := resource is EnemyData or resource is WeaponData or resource is ConsumableData or resource is StoryItemData or resource is CreditPileData
		if trackable and _area.get("consumed", {}).has(key):
			continue  # 本輪已經被消滅或撿走
		var stage: Dictionary = staged.get(spawn["cell"], {}) if resource is EnemyData else {}
		if not stage.is_empty() and not GameState.has_flag(stage["flag"]):
			_stage_entrance(spawn, key, stage)  # 旗標成立後才從門口登場（NE-457）
			continue
		_add_spawn(spawn, key, trackable)


## 生成地圖上的一個東西並登記（出入口、頻道、追蹤的敵人與拾取）；回傳節點，資料壞掉時是 null。
func _add_spawn(spawn: Dictionary, key: String, trackable: bool) -> Node2D:
	var resource: Resource = spawn["resource"]
	var node := _create_prop(spawn) if _is_prop_resource(resource) else _create_entity(resource)
	if node != null:
		node.position = spawn["position"]
		_entities.add_child(node)
		if node is NpcActor: npc_sources.append(node)
		if node is Enemy or node is MechanismSwitch or node is FloodPit or node is EncounterZone:
			channel_sources.append(node)
		if node is Vehicle:
			(node as Vehicle).fall_limit_y = _fall_limit()
		if node is Portal:
			_portals[(resource as PortalData).id] = node
			node.used.connect(_on_portal_used)
			node.modulate = _fixture_tint()
		if trackable:
			_tracked[key] = node
			var lost: int = int(_area.get("damage", {}).get(key, 0))
			if lost > 0 and node is Enemy:
				(node as Enemy).restore_lost_health(lost)
			if node is Enemy and _area.get("damage", {}).has(PURSE + key):
				(node as Enemy).credits_moved = int(_area["damage"][PURSE + key]) - (node as Enemy).data.credit_value
			if node is Enemy and _area.get("damage", {}).has(HABIT + key):
				(node as Enemy).restore_habit(int(_area["damage"][HABIT + key]))
		if node is Enemy:
			EnemyEntrance.attach(node)
	return node


## 旗標還沒成立的登場敵人：放一個等待的節點，旗標在這一趟成立、主角走近門口時才生成並從門走出來。
func _stage_entrance(spawn: Dictionary, key: String, stage: Dictionary) -> void:
	var entrance := StagedEntrance.new()
	entrance.name = "StagedEntrance_%s" % key.validate_node_name()
	entrance.flag = stage["flag"]
	var door: Vector2i = stage["door"]
	entrance.door_position = Vector2((door.x + 0.5) * _layout.tile_size, (spawn["position"] as Vector2).y)
	entrance.entered.connect(func(door_position: Vector2) -> void:
		_play_staged_entry(spawn, key, door_position, _portal_at(door)))
	add_child(entrance)


## 登場的順序（BG-84 之後）：門打開 → 開到位才生成、從門口淡入走到站位 → 門關上。門那一格沒有出入口時照舊直接淡入。
## ponytail: 只找出入口的門；要從閘門或門閂門登場時，再加 Gate.open／close 的分支。
func _play_staged_entry(spawn: Dictionary, key: String, door_position: Vector2, portal: Portal) -> void:
	if portal != null:
		portal.open_door()
		var deadline := Time.get_ticks_msec() + DOOR_WAIT_MSEC
		while is_inside_tree() and portal.door_openness() < 0.98 and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
	if not is_inside_tree():
		return
	var enemy := _add_spawn(spawn, key, true)
	if enemy != null:
		var entrance: EnemyEntrance = enemy.entrance if enemy is Enemy else null
		if entrance != null:
			entrance.arriving = true
		await StagedEntrance.play_entry(enemy, door_position, self).finished
		if is_instance_valid(entrance):
			entrance.arriving = false
	if portal != null and is_instance_valid(portal):
		portal.close_door()


## 出入口本身不畫、門就在場景擺設上的：找蓋住它的那一件，門板從圖上切出來動（BG-165）。
func _fit_doors_to_props() -> void:
	for portal: Portal in _portals.values():
		if portal.data.style != "hidden":
			continue
		for prop: PropNode in get_tree().get_nodes_in_group(PropNode.GROUP):
			if is_ancestor_of(prop) and Rect2(prop.global_position, prop.data.size).grow(1.0).has_point(portal.global_position - Vector2(0.0, 4.0)):
				portal.fit_prop(prop)


## 這一關的出入口；沒有這個 id 時回傳 null。
func portal(id: StringName) -> Portal:
	return _portals.get(id)


## 天空照片上的一點（太陽）現在在世界的哪裡；這一關沒有照片天空時是 INF。
func sun_at(uv: Vector2) -> Vector2:
	return _background.sky_point(uv, camera.global_position.x)


## 畫面下緣的前景剪影；鏡頭低到地面底下時（進場短片搭電梯）要先收起來，不然會橫在半空中。
func show_foreground(on: bool) -> void:
	_foreground.modulate.a = 1.0 if on else 0.0


## 門和電話亭也吃這一關的光（地圖 JSON 的 fixture_tint [紅, 綠, 藍]）；沒寫就照原色。
func _fixture_tint() -> Color:
	var raw: Variant = data.load_layout_value("fixture_tint")
	if raw == null:
		return Color.WHITE
	if not raw is Array or not AreaFilm._numbers(raw, 3):
		push_error("[Level] %s（%s）的 fixture_tint 要三個數字，照原色畫" % [data.id, data.layout_path])
		return Color.WHITE
	return Color(raw[0], raw[1], raw[2])


func _portal_at(cell: Vector2i) -> Portal:
	for portal: Portal in _portals.values():
		if is_instance_valid(portal) and portal.cell == cell:
			return portal
	return null


## 不是角色的實體（看板、檢查點、出入口、開關、拾取物…）排在所有角色零件之下；已經有自己圖層的不動。
## 角色各拿一整組圖層（WorldLayers.level_actor_z）：玩家在最上面，其他角色拿最低的空組，離開關卡時歸還。
func _send_behind_characters(node: Node) -> void:
	var item := node as CanvasItem
	if item == null:
		return
	if node is Player:
		item.z_index = WorldLayers.PLAYER_Z
	elif node is NpcActor and (node as NpcActor).data != null and (node as NpcActor).data.window.has_area():
		item.z_index = WorldLayers.ENTITY_BEHIND   # 窗口後面的人：街上的人一律從前面走過去
	elif WorldLayers.is_character(node):
		_claim_actor_layer(item)
	elif item.z_index == 0:
		item.z_index = WorldLayers.ENTITY_BEHIND


func _claim_actor_layer(actor: CanvasItem) -> void:
	if _actor_slots.is_empty():
		_actor_slots.resize(WorldLayers.LEVEL_ACTOR_SLOTS)
	var slot := _actor_slots.find(0)
	if slot < 0:
		slot = WorldLayers.LEVEL_ACTOR_SLOTS - 1
		push_warning("[Level] %s 同時在場的角色超過 %d 組圖層，%s（格 %s）和最後一組共用圖層，重疊時零件可能交錯"
				% [data.id, WorldLayers.LEVEL_ACTOR_SLOTS, actor.name, Vector2i((actor as Node2D).position / _layout.tile_size)])
	else:
		_actor_slots[slot] = 1
		actor.tree_exiting.connect(func() -> void: _actor_slots[slot] = 0, CONNECT_ONE_SHOT)
	actor.z_index = WorldLayers.level_actor_z(slot)


## 把剛生成的靜態場景節點（還在預設圖層的）排到所有角色零件之下；已經有自己圖層的（前景道具）不動。
func _lower_scenery(from_child: int, z: int) -> void:
	for i in range(from_child, _world.get_child_count()):
		var node := _world.get_child(i) as CanvasItem
		if node != null and node.z_index == 0:
			node.z_index = z


## 招牌、看板、排氣孔等裝飾（畫在地形與角色之後方）。
func _spawn_decor() -> void:
	for entry in _layout.decor:
		await _entry_checkpoint()
		if entry["kind"] in ["neon_sign", "neon_sign_h", "billboard"] and not _scenery_walls.covers(ScenerySupport.decor_rect(entry, data)):
			push_warning("[Level] %s 裝飾 %s 格 %s 沒有完整牆面支撐，已略過" % [data.id, entry["kind"], entry["cell"]])
			continue
		var cell: Vector2i = entry["cell"]
		var position: Vector2 = entry["position"]
		var hash_value := absi(cell.x * 73856093 ^ cell.y * 19349663)
		var zone_profile := _profile_at_tile(cell.x)
		var palette: PackedColorArray = zone_profile.neon_colors if zone_profile != null and not zone_profile.neon_colors.is_empty() else PackedColorArray(Palette.NEON_COLORS)
		var neon: Color = palette[hash_value % palette.size()]
		var neon_intensity := zone_profile.neon_energy if zone_profile != null else 1.0
		match str(entry["kind"]):
			"neon_sign", "neon_sign_h":
				var sign := NeonSign.new()
				sign.vertical = entry["kind"] == "neon_sign"
				sign.text = data.sign_texts[hash_value % data.sign_texts.size()] if not data.sign_texts.is_empty() else "OPEN"
				sign.color = neon
				sign.intensity = neon_intensity
				sign.position = position
				sign.floor_y = _layout.floor_below(cell.x, cell.y)
				_world.add_child(sign)
			"billboard":
				var board := HoloBillboard.new()
				board.position = position
				board.color = neon
				board.ads = data.billboard_ads
				_world.add_child(board)
			"steam_vent":
				var vent := SteamVent.new()
				vent.position = position + Vector2(_layout.tile_size * 0.5, _layout.tile_size)
				_world.add_child(vent)
			_:
				var prop := PropLibrary.find_in(StringName(str(entry["kind"])), _prop_dirs())
				if prop == null:
					push_warning("[Level] 未知的裝飾種類：%s" % entry["kind"])
				else:
					var top_left := position + Vector2(0.0, _layout.tile_size - prop.size.y)
					var footing := Rect2(top_left, prop.size)
					var standing := ScenerySupport.has_ground(_layout, footing, prop.id)
					_place_prop(prop, top_left, false, standing)
					if standing:
						_prop_grounding.add_prop(prop, footing)


## 地圖 JSON 的 props 清單（見 LevelData.load_props）：以道具資料的 id 擺放。
func _spawn_props() -> void:
	var dirs := _prop_dirs()
	var entries := data.load_props()
	var taken: Array[Rect2] = []
	var script_entry := ColorScript.entry_for(data.id)
	var area_main: Color = Color(script_entry["main"], 1.0) if not script_entry.is_empty() else Color(1, 1, 1, 0)
	var key_color := _map_key_color()
	for entry in entries:
		await _entry_checkpoint()
		var prop := PropLibrary.find_in(StringName(str(entry["id"])), dirs)
		if prop == null:
			continue
		var placed := PropPlacement.resolve(entry, prop, _layout)
		if placed.is_empty():
			push_warning("[Level] 道具 %s 第 %d 欄下方沒有地表，已略過" % [prop.id, int(entry["x"])])
			continue
		var rect: Rect2 = placed["rect"]
		var issue := ScenerySupport.check_prop(entry, prop, rect, _layout, _scenery_walls, entries, dirs)
		if not issue.is_empty():
			push_warning("[Level] %s 道具 %s 第 %d 欄支撐無效（%s），已略過" % [data.id, prop.id, int(entry["x"]), issue])
			continue
		var standing := str(entry.get("support", "ground")) == "ground"
		var node := _place_prop(prop, rect.position, bool(placed["flip"]), standing)
		ShutDoor.attach(node, "%s@%d" % [data.id, int(entry["x"])])
		# BG-74：手擺的非互動、不發光擺設也吃區段色調；有主光時白色石材壓到角色以下。
		if Midground.tones_hand_prop(prop):
			node.modulate = Midground.hand_tint_for(prop, area_main, key_color)
		taken.append(rect)
		if standing:
			# 會依劇情搬走、換掉或消失的擺設自己帶著陰影：東西不在了，地上也不留影子。
			if entry.has("react"):
				node.add_child(PropGrounding.Carried.new(prop, bool(placed["flip"])))
			else:
				_prop_grounding.add_prop(prop, rect, bool(placed["flip"]))
		# 依劇情旗標換樣子的擺設（NE-240）：地圖的道具項目寫 "react": "<反應 id>"。
		if entry.has("react"):
			PropReaction.attach(node, str(entry["react"]), prop.size, bool(placed["flip"]), data.scenery_reacts)
	_prop_rects = taken.duplicate()
	await _spawn_midground(dirs, entries, taken)


## 中景（BG-69）：地圖 JSON 寫了 midground 才有；依規則排出位置（不重疊、不擋實體、密度有上限），
## 和手擺的擺設走同一套放置、支撐檢查與接地陰影，畫得比角色暗一階。
func _spawn_midground(dirs: PackedStringArray, entries: Array[Dictionary], taken: Array[Rect2]) -> void:
	var spec: Variant = data.load_layout_value("midground")
	if spec == null:
		return
	var entity_x := PackedFloat32Array()
	var enemy_x := PackedFloat32Array()
	for spawn in _layout.spawns:
		entity_x.append((spawn["position"] as Vector2).x)
		if spawn["resource"] is EnemyData:
			enemy_x.append((spawn["position"] as Vector2).x)
	for hint in _layout.hints:
		entity_x.append((hint["position"] as Vector2).x)
	var planned := Midground.plan(spec, _layout, dirs, taken, entity_x, enemy_x, "%s（%s）" % [data.id, data.layout_path], _scenery_walls)
	var key_color := _map_key_color()
	for entry in planned:
		await _entry_checkpoint()
		var prop := PropLibrary.find_in(StringName(str(entry["id"])), dirs)
		var placed := PropPlacement.resolve(entry, prop, _layout)
		if placed.is_empty():
			continue
		var rect: Rect2 = placed["rect"]
		var issue := ScenerySupport.check_prop(entry, prop, rect, _layout, _scenery_walls, entries, dirs)
		if not issue.is_empty():
			push_warning("[Level] %s 中景 %s 第 %d 欄支撐無效（%s），已略過" % [data.id, prop.id, int(entry["x"]), issue])
			continue
		var node := _place_prop(prop, rect.position, bool(placed["flip"]), true)
		node.modulate = Midground.tint_for(prop, key_color)
		node.set_meta(Midground.META, true)
		_prop_grounding.add_prop(prop, rect, bool(placed["flip"]))


## 主光這時還沒生成：直接讀地圖的主光顏色（只要顏色，不建立節點）；沒有主光時 alpha 為 0。
func _map_key_color() -> Color:
	var raw: Variant = data.load_layout_value("key_light")
	var key_data := KeyLightData.parse(raw, data.id) if raw != null else null
	return Color(key_data.color, 1.0) if key_data != null else Color(1, 1, 1, 0)


## standing：站在地上（底部有髒污）；掛在牆上、天花板的不是。
func _place_prop(prop: PropData, top_left: Vector2, flip: bool, standing: bool) -> PropNode:
	var node := PropNode.new()
	node.setup(prop, top_left, flip, standing)
	_world.add_child(node)
	if not prop.impacts.is_empty():
		PropImpact.attach(node, data.scenery_reacts)
	if prop.id == DrinkMachine.PROP:
		var machine := DrinkMachine.create(node)
		if machine != null:
			_world.add_child(machine)
	return node


func _prop_dirs() -> PackedStringArray:
	return data.environment.prop_dirs() if data.environment != null else PackedStringArray([PropLibrary.DEFAULT_DIR])


## 地面剖面（BG-72）：地圖 JSON 寫了 ground_section 才有。緊接在地形後面加入（同一層、畫在地形上面、角色與近前景下面）。
## 這時光影還沒建立：色調取第一個光影區段的環境光，亮邊取地圖主光的顏色（沒有主光用白色）。
## 某一欄實際用的光影設定（套過色彩腳本與時段的那份）：燈與招牌用它，白天室外的霓虹才會變弱（BG-79）。
func _profile_at_tile(tile: int) -> LightingProfile:
	var result: LightingProfile = null
	for zone in _scripted_zones():
		if zone != null and zone.profile != null and zone.start_tile <= tile:
			result = zone.profile
	return result


## 這一區實際用的光影區段：色彩腳本（BG-74）套在區段的複本上，共用的光影設定檔不變。
func _scripted_zones() -> Array[LightingZone]:
	if not _lighting_zones_ready:
		_lighting_zones_ready = true
		_lighting_zones = ColorScript.apply_zones(data.id, data.lighting_zones)
	return _lighting_zones


## 貨櫃蓋在覆蓋區原本的鐵皮上面（BG-161）；畫不成貨櫃的（太窄、太高）維持鐵皮。
func _spawn_containers() -> void:
	var serial := 0
	for region in data.load_regions():
		var cells := Rect2i(int(region.get("x0", 0)), int(region.get("y0", 0)), 0, 0)
		cells.end = Vector2i(int(region.get("x1", -1)) + 1, int(region.get("y1", -1)) + 1)
		var box := ContainerBox.create(Rect2(cells.position * _layout.tile_size, cells.size * _layout.tile_size), StringName(str(region.get("material", ""))), serial)
		if box == null:
			continue
		serial += 1
		box.z_index = WorldLayers.TERRAIN
		_world.add_child(box)


func _spawn_ground_section() -> void:
	var spec: Variant = data.load_layout_value("ground_section")
	if spec == null:
		return
	var ambient := Color(0.3, 0.3, 0.32)
	for zone in _scripted_zones():
		if zone != null and zone.profile != null:
			ambient = zone.profile.ambient_color
			break
	var raw_key: Variant = data.load_layout_value("key_light")
	var key_data := KeyLightData.parse(raw_key, data.id) if raw_key != null else null
	# 可以是一份或一串（同一區不同段用不同材質，例如當舖：後空地是室外地基、店裡是室內樓板）。
	var specs: Array = spec if typeof(spec) == TYPE_ARRAY else [spec]
	# 貨櫃這類有自己材質的覆蓋區不畫剖面（NE-462：倉庫的貨櫃原本被畫成室內樓板的米色牆板）。
	var covered: Array[Rect2i] = []
	var covered_art: Array[Dictionary] = []
	for region in data.load_regions():
		var x0 := int(region.get("x0", 0))
		var y0 := int(region.get("y0", 0))
		var cells := Rect2i(x0, y0, int(region.get("x1", x0)) - x0 + 1, int(region.get("y1", y0)) - y0 + 1)
		covered.append(cells)
		var path := "res://data/environment/materials/%s.tres" % str(region.get("material", ""))
		var material := load(path) as TerrainMaterialData if ResourceLoader.exists(path) else null
		if material != null:
			covered_art.append({"rect": cells, "texture": LitTextures.load_texture(material.body, Vector2i(64, 64)), "scale": material.effective_body_scale()})
			if region.get("stairs", false):
				covered_art[-1].merge({"tread": LitTextures.load_texture(material.top, Vector2i(64, 8)), "tread_scale": float(material.texture_scale)})
	for index in specs.size():
		var section := GroundSection.new()
		section.covered = covered
		section.covered_art = covered_art if index == 0 else ([] as Array[Dictionary])  # 一區有幾段剖面也只畫一次
		# 基樁的受光面朝主光（沒有主光時從左邊來）。
		if key_data != null:
			section.key_x = key_data.tile.x * _layout.tile_size
		if not section.setup(_layout, specs[index], "%s（%s）第 %d 段" % [data.id, data.layout_path, index + 1], ambient, key_data.color if key_data != null else Color.WHITE):
			section.free()
			continue
		section.z_index = WorldLayers.TERRAIN
		section.material = LightKit.emissive_material()
		_world.add_child(section)


## 有主光的區段裡，立面窗光往主光色靠的比例（BG-69）。
const WINDOW_KEY_MIX := 0.75


## 立面的空氣感（BG-69）：室外的立面往上漸漸蓋上遠景同一套的霧色。地圖 JSON 的 "facade_haze" 可以調濃淡（0 = 不加）。
func _spawn_facade_haze(back_wall: BackWall) -> void:
	var raw: Variant = data.load_layout_value("facade_haze")
	var strength := FacadeHaze.DEFAULT_STRENGTH
	if raw != null:
		if typeof(raw) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(raw)):
			strength = float(raw)
		else:
			push_error("[Level] %s 的 facade_haze 必須是 0~%.1f 的數字，改用預設 %.2f" % [data.id, FacadeHaze.MAX_STRENGTH, strength])
	var haze := FacadeHaze.new()
	haze.setup(back_wall, float(_layout.tile_size * BackWall.PANEL_TILES), strength)
	if haze.band_count() == 0:
		haze.free()
		return
	_world.add_child(haze)
	_facade_haze = haze


## 區段的主光（BG-67）：地圖 JSON 寫了 key_light 才有；資料壞掉時這個區域照常顯示、沒有主光。
func _spawn_key_light() -> void:
	var key_data := KeyLightData.parse(data.load_layout_value("key_light"), "%s（%s）" % [data.id, data.layout_path])
	if key_data == null:
		return
	# 燈光主光（BG-79）：錨在最近的那盞燈上（畫面上看得到光從哪裡來）；附近沒有燈就不加主光。
	if key_data.source == "lamp":
		var anchor := _nearest_lamp(key_data.tile * float(_layout.tile_size), KeyLightData.LAMP_REACH * _layout.tile_size)
		if is_nan(anchor.x):
			push_error("[KeyLight] %s 的主光是 lamp，但 (%s) 附近 %d 格內沒有燈，這個區域不加主光" % [data.id, key_data.tile, int(KeyLightData.LAMP_REACH)])
			return
		key_data.tile = anchor / float(_layout.tile_size)
	var key := KeyLight.new()
	key.setup(key_data, float(_layout.tile_size), func(x: float) -> float:
		return _layout.surface_heights[clampi(int(x / _layout.tile_size), 0, _layout.surface_heights.size() - 1)])
	_world.add_child(key)
	_lighting.key_light = key
	if key_data.source == "lamp":
		key.follow(Lamp.nearest(key.global_position, KeyLightData.LAMP_REACH * _layout.tile_size))
	# 立面的窗光往主光色靠，只留少數原色當點綴（BG-69）。一棟一棟排好的區域（BG-114）窗光的顏色已經成組，不再改。
	if is_instance_valid(_back_wall) and (data.environment == null or not data.environment.is_arranged(_layout.width)):
		_back_wall.tint_windows(key_data.color, WINDOW_KEY_MIX)


## 離 point 最近、在 reach 以內的燈的位置（像素）；沒有時回傳 NAN。
func _nearest_lamp(point: Vector2, reach: float) -> Vector2:
	var best := Vector2(NAN, NAN)
	var best_distance := reach
	for lamp in _layout.lamps:
		var distance := lamp.distance_to(point)
		if distance <= best_distance:
			best_distance = distance
			best = lamp
	return best


## 近前景（BG-68）：地圖 JSON 寫了 near_foreground 才有。邊緣光用主光的顏色與方向，沒有主光時用光影設定的輪廓光。
func _spawn_near_foreground() -> void:
	var rows: Variant = data.load_layout_value("near_foreground")
	if rows == null:
		return
	var enemy_x := PackedFloat32Array()
	for spawn in _layout.spawns:
		if spawn["resource"] is EnemyData:
			enemy_x.append((spawn["position"] as Vector2).x)
	if not _layout.boss_spawn.is_empty():
		enemy_x.append((_layout.boss_spawn["position"] as Vector2).x)
	var where := "%s（%s）" % [data.id, data.layout_path]
	var placements := NearForeground.plan(rows, surface_y_at, enemy_x, float(_layout.tile_size), where, _layout.ground_y, _layout.stand_heights, _layout.reachable_items())
	if placements.is_empty():
		return
	var near := NearForeground.new()
	# 剪影比走道最暗處還暗：環境光的一小部分。亮邊用主光的顏色，強度是區段資料（沒寫時依有沒有主光給預設值）。
	var ambient := _lighting.current.ambient_color
	var fill := Color(ambient.r * 0.035, ambient.g * 0.03, ambient.b * 0.03)
	var key := _lighting.key_light
	var keyed := is_instance_valid(key)
	var rim := key.data.color if keyed else _lighting.current.rim_color
	var strength := NearForeground.RIM_KEYED if keyed else NearForeground.RIM_PLAIN
	var raw_strength: Variant = data.load_layout_value("near_foreground_rim")
	if raw_strength != null:
		if typeof(raw_strength) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(raw_strength)) and float(raw_strength) >= 0.0:
			strength = minf(float(raw_strength), NearForeground.MAX_RIM)
		else:
			push_error("[Level] %s 的 near_foreground_rim 必須是 0~%.1f 的數字，改用預設 %.2f" % [where, NearForeground.MAX_RIM, strength])
	var side := signf(key.global_position.x - _layout.pixel_size().x * 0.5) if keyed else 1.0
	near.build(placements, fill, rim, strength, side if side != 0.0 else 1.0)
	_world.add_child(near)


## 世界座標 x 處最高的可走地面（地圖外夾在兩端）。
func surface_y_at(x: float) -> float:
	return _layout.surface_heights[clampi(int(x / _layout.tile_size), 0, _layout.surface_heights.size() - 1)]


## 雨與霧（畫在角色前方，低透明度）。
func _spawn_atmosphere() -> void:
	_fog = FogLayer.new()
	_fog.z_index = WorldLayers.FOG
	_fog.ground_y = _layout.ground_y
	_fog.layout = _layout
	_fog.color = data.fog_color
	_world.add_child(_fog)
	# 天氣表有這一區就照天氣（BG-101），沒有就照地圖的 rain 開關。
	var weather := Weather.settings_for(data.id)
	if weather.is_empty() and not data.rain or not weather.is_empty() and float(weather["rain"]) <= 0.0:
		return
	# 濕地面在雨之前加入：同一個圖層裡雨畫在倒影上面。
	_wet_ground = WetGround.new()
	_wet_ground.wetness = float(weather.get("wet", Weather.FALLBACK["wet"]))
	_wet_ground.surface_heights = _layout.surface_heights
	_wet_ground.covered_columns = _layout.dry_columns()
	_wet_ground.thing_columns = _layout.platform_columns()
	_wet_ground.tile_size = _layout.tile_size
	if _wet_ground.wetness > 0.0:
		_world.add_child(_wet_ground)
	else:
		_wet_ground.free()
		_wet_ground = null
	_rain = RainLayer.new()
	_rain.tile_size = _layout.tile_size
	_rain.ground_y = _layout.ground_y
	_rain.surface_heights = _layout.surface_heights
	if not weather.is_empty():
		_rain.configure(weather)
	_rain.daylight = String(ColorScript.time_for(data.id)) == "day"
	_rain.weather_audio = not weather.is_empty()
	_world.add_child(_rain)
	if _wet_ground != null:
		_wet_ground.rain = _rain


## 依資源型別建立對應實體；未知型別記錄警告並略過。
func _create_entity(resource: Resource) -> Node2D:
	if resource is EnemyData:
		return _create_enemy(resource as EnemyData)
	if resource is WeaponData:
		var pickup := WeaponPickup.new()
		pickup.configure(resource as WeaponData)
		return pickup
	if resource is ConsumableData:
		var item := ConsumablePickup.new()
		item.configure(resource as ConsumableData)
		return item
	if resource is StoryItemData:
		var collectible := resource as StoryItemData
		# 已收集的不再出現（收集跟著本輪進度）。
		if StoryItems.owns(collectible.id):
			return null
		var pickup := CollectiblePickup.new()
		pickup.configure(collectible)
		return pickup
	if resource is ChaseData:
		var curtain := LightCurtain.new()
		curtain.configure(resource as ChaseData, _layout.tile_size, _layout.pixel_size().y)
		return curtain
	if resource is VehicleData:
		var vehicle := Vehicle.new()
		vehicle.configure(resource as VehicleData)
		return vehicle
	push_warning("[Level] 不支援的 legend 資源：%s" % resource)
	return null


func _spawn_cinematic_entries() -> void:
	for entry in data.cinematic_entries:
		await _entry_checkpoint()
		if entry == null or entry.cell.x < 0 or entry.cell.y < 0 or entry.cell.x >= _layout.width or entry.cell.y >= _layout.height:
			push_error("[Level] %s 的電影入口位置無效，已略過。" % data.id)
			continue
		var entrance := CinematicEntrance.new()
		entrance.configure(entry)
		entrance.position = _layout.cell_to_feet(entry.cell.x, entry.cell.y)
		_entities.add_child(entrance)


## 一個區域最多擺幾個可投擲物（NE-254）。
const MAX_THROWABLES := 24
var _throwables_placed := 0


## 要在還原檢查點狀態之前加進場景，解開的狀態才會跟著存檔回來。
func _spawn_puzzle_rooms() -> void:
	var switch_channels := {}
	var mechanism_channels := {}
	if not data.puzzle_rooms.is_empty():
		for resource: Variant in data.legend.values():
			var mechanism := resource as MechanismData
			if mechanism != null and mechanism.channel != &"":
				mechanism_channels[mechanism.channel] = true
				if mechanism.kind == MechanismData.Kind.SWITCH:
					switch_channels[mechanism.channel] = true
	for room_data in data.puzzle_rooms:
		if room_data == null:
			push_error("[Level] %s 的謎題房有空項目，已略過" % data.id)
			continue
		var room_problems := room_data.validate()
		room_problems.append_array(room_data.channel_problems(switch_channels, mechanism_channels))
		for problem in room_problems:
			push_error("[Level] %s：%s" % [data.id, problem])
		if not room_problems.is_empty():
			continue
		var room := PuzzleRoom.new()
		room.configure(room_data, _layout.tile_size)
		add_child(room)


static func _is_prop_resource(resource: Resource) -> bool:
	return resource is BreakableData or resource is MechanismData or resource is CreditPileData \
			or resource is ShopData or resource is NpcData or resource is PortalData or resource is ThrowableData or resource is TrainingData \
			or resource is SuspendedLoadData or resource is SteamValveData or resource is LiveCableData or resource is ConveyorData or resource is DecoyRadioData \
			or resource is CrumblingWalkwayData or resource is HidingSpotData or resource is WeaponGrantData or resource is MinigameData


## 生成物在本區域裡固定的鍵（資源 id 加格座標）；地圖資料改版後對不上的鍵會被忽略。
func _spawn_key(spawn: Dictionary) -> String:
	var cell: Vector2i = spawn["cell"]
	var res: Resource = spawn["resource"]
	var res_id := str(res.get(&"id")) if res.get(&"id") != null else res.get_class()
	return "%s@%d,%d" % [res_id, cell.x, cell.y]


## 這一格上方的吊貨鐵樑離地多高（BG-163）；沒有是 INF。
func _beam_height_above(cell: Vector2i) -> float:
	var feet := _layout.cell_to_feet(cell.x, cell.y)
	for stand in _stands:
		if stand.beam and stand.rect.position.x <= feet.x and stand.rect.end.x >= feet.x and stand.rect.end.y < feet.y:
			return feet.y - stand.rect.end.y
	return INF


## 從 cell 的底邊往上、跳過 clearance 格之後遇到的第一塊實心地形（天花板）離底邊多高（像素）；上面沒有天花板就算到地圖頂端。
## include_platforms＝true 時單向平台（雨棚、走道）的底面也算，可以從那裡吊東西下來。
func _ceiling_height_above(cell: Vector2i, clearance: int, include_platforms := false) -> float:
	var row := cell.y - clearance
	while row >= 0 and _layout.cell(cell.x, row) != "#" and not (include_platforms and _layout.cell(cell.x, row) == "="):
		row -= 1
	return float((cell.y - row) * _layout.tile_size)


func _create_prop(spawn: Dictionary) -> Node2D:
	var resource: Resource = spawn["resource"]
	var cell: Vector2i = spawn["cell"]
	if resource is PortalData:
		var portal := Portal.new()
		portal.configure((resource as PortalData).current(), cell)
		portal.area_id = String(data.id)
		return portal
	if resource is BreakableData:
		for problem in (resource as BreakableData).validate():
			push_error("[Level] %s" % problem)
		var breakable := Breakable.new()
		breakable.configure(resource as BreakableData, cell, _layout.tile_size)
		breakable.broken.connect(_on_breakable_broken)
		return breakable
	if resource is SuspendedLoadData:
		var load_data := resource as SuspendedLoadData
		for problem in load_data.validate():
			push_error("[Level] %s（格 %s）" % [problem, cell])
		var hanging := SuspendedLoad.new()
		hanging.configure(load_data, cell, _layout.tile_size, minf(_beam_height_above(cell), _ceiling_height_above(cell, load_data.hang_tiles + load_data.size_tiles.y, true)))  # 也可以吊在走道底下
		return hanging
	if resource is LiveCableData:
		var cable_data := resource as LiveCableData
		for problem in cable_data.validate():
			push_error("[Level] %s（格 %s）" % [problem, cell])
		var cable := LiveCable.new()
		var ceiling := _ceiling_height_above(cell, 2, true)
		if _layout.cell(cell.x, cell.y - int(ceiling / _layout.tile_size)) == "=":
			ceiling += _layout.tile_size * 0.5  # 走道的板子只有上半格厚
		cable.configure(cable_data, cell, ceiling)
		return cable
	if resource is DecoyRadioData:
		var radio_data := resource as DecoyRadioData
		for problem in radio_data.validate():
			push_error("[Level] %s（格 %s）" % [problem, cell])
		var radio := DecoyRadio.new()
		radio.configure(radio_data, cell)
		return radio
	if resource is ConveyorData:
		var belt_data := resource as ConveyorData
		for problem in belt_data.validate():
			push_error("[Level] %s（格 %s）" % [problem, cell])
		var belt := Conveyor.new()
		belt.configure(belt_data, cell, _layout.tile_size)
		return belt
	if resource is CrumblingWalkwayData:
		var walkway_data := resource as CrumblingWalkwayData
		var walkway_problems := walkway_data.validate()
		for problem in walkway_problems:
			push_error("[Level] %s（格 %s）" % [problem, cell])
		if not walkway_problems.is_empty():
			return null
		var walkway := CrumblingWalkway.new()
		walkway.configure(walkway_data, cell, _layout.tile_size)
		return walkway
	if resource is HidingSpotData:
		var spot_data := resource as HidingSpotData
		var spot_problems := spot_data.validate()
		for problem in spot_problems:
			push_error("[Level] %s（格 %s）" % [problem, cell])
		if not spot_problems.is_empty():
			return null
		var spot := HidingSpot.new()
		spot.configure(spot_data, cell, _layout.tile_size)
		return spot
	if resource is SteamValveData:
		var valve_data := resource as SteamValveData
		for problem in valve_data.validate():
			push_error("[Level] %s（格 %s）" % [problem, cell])
		var valve := SteamValve.new()
		valve.configure(valve_data, cell, bool(spawn.get("flip", false)))
		return valve
	if resource is ThrowableData:
		# 每個區域的可投擲物有上限；重進區域時依地圖重新擺放，不會累積。
		if _throwables_placed >= MAX_THROWABLES:
			push_error("[Level] %s 的可投擲物超過上限 %d，略過 %s（格 %s）" % [data.id, MAX_THROWABLES, (resource as ThrowableData).id, cell])
			return null
		_throwables_placed += 1
		var item := Throwable.new()
		item.configure(resource as ThrowableData)
		return item
	if resource is WeaponGrantData:
		var grant := resource as WeaponGrantData
		var problems := grant.validate()
		if not problems.is_empty():
			push_error("[Level] %s 的武器取得資料有誤，略過：%s" % [data.id, "；".join(problems)])
			return null
		var station := WeaponGrantStation.new()
		station.configure(grant, cell)
		return station
	if resource is MinigameData:
		var minigame := resource as MinigameData
		var minigame_problems := minigame.validate()
		if not minigame_problems.is_empty():
			push_error("[Level] %s 的小遊戲資料有誤（格 %s），略過：%s" % [data.id, cell, "；".join(minigame_problems)])
			return null
		var minigame_station := MinigameStation.new()
		minigame_station.configure(minigame, cell)
		return minigame_station
	if resource is NpcData:
		var npc := NpcActor.new()
		npc.configure(resource as NpcData, cell)
		npc.mark_at = NpcActor.mark_point(spawn["position"], _prop_rects)
		return npc
	if resource is TrainingData:
		var station := TrainingStation.new()
		station.configure(resource as TrainingData)
		_training_stations.append(station)
		return station
	if resource is ShopData:
		var shop := resource as ShopData
		for problem in shop.validate():
			push_error("[Level] %s" % problem)
		var station := ShopStation.new()
		station.configure(shop, cell)
		station.mark_at = NpcActor.mark_point(spawn["position"], _prop_rects)
		return station
	if resource is CreditPileData:
		var pile := resource as CreditPileData
		for problem in pile.validate():
			push_error("[Level] %s" % problem)
		var credits := CreditPickup.new()
		credits.configure_pile(pile, cell, spawn.get("elevated_credit", false))
		return credits
	if resource is MechanismData:
		var mechanism := resource as MechanismData
		var problems := mechanism.validate()
		for problem in problems:
			push_error("[Level] %s" % problem)
		match mechanism.kind:
			MechanismData.Kind.SWEEP_LANE:
				if not problems.is_empty():
					return null
				var sweep := preload("res://game/hazards/factory_sweep_lane.gd").new()
				sweep.configure(mechanism, _layout.tile_size)
				return sweep
			MechanismData.Kind.LIFT:
				var lift := Lift.new()
				lift.configure(mechanism, cell, _layout.tile_size)
				return lift
			MechanismData.Kind.GATE:
				var gate := Gate.new()
				gate.configure(mechanism, cell, _layout.tile_size)
				return gate
			MechanismData.Kind.SWITCH:
				var channel_switch := ChannelSwitch.new()
				channel_switch.configure(mechanism, cell)
				return channel_switch
			MechanismData.Kind.POWER_SWITCH:
				var power_switch := PowerSwitch.new()
				power_switch.configure(mechanism, cell)
				return power_switch
			MechanismData.Kind.FLOOD_PIT:
				var pit := FloodPit.new()
				pit.configure(mechanism, cell, _layout.tile_size)
				return pit
			MechanismData.Kind.ENCOUNTER:
				var zone := EncounterZone.new()
				zone.configure(mechanism, cell, _layout.tile_size)
				zone.spawner = _spawn_reinforcement
				return zone
	return null


func bubbles() -> MapBubbles:
	return _bubbles


func tile_size() -> float:
	return float(_layout.tile_size)


## 在格子上放一個敵人（tile 是腳底，單位是格）。
func place_enemy(enemy_data: EnemyData, tile: Vector2) -> Enemy:
	var enemy := _create_enemy(enemy_data)
	if enemy != null:
		enemy.position = tile * tile_size()
		_entities.add_child(enemy)
	return enemy


## 鎖場遭遇的增援：在指定位置生成一個敵人（閃一下警示光），回傳敵人；資料壞掉回傳 null。
func _spawn_reinforcement(enemy_data: EnemyData, world_position: Vector2) -> Enemy:
	var enemy := _create_enemy(enemy_data)
	if enemy == null:
		return null
	enemy.position = world_position
	_entities.add_child(enemy)
	Fx.flash_light(world_position + Vector2(0, -24), Palette.DANGER, 120.0, 1.5, 0.4)
	return enemy


## 破壞後生成掉落物（依位置固定的隨機結果）。
func _on_breakable_broken(breakable: Breakable) -> void:
	var position := breakable.world_center()
	if breakable.data.credit_drop > 0:
		var credits := CreditPickup.new()
		credits.value = breakable.data.credit_drop
		credits.position = position
		Pickup.add_deferred(_entities, credits)
	var drop := breakable.roll_drop()
	var item: Node2D = null
	if drop["resource"] != null:
		item = _create_entity(drop["resource"])
	elif drop["health"]:
		item = HealthPickup.new()
	if item == null:
		return
	item.position = position
	Pickup.add_deferred(_entities, item)


func _create_enemy(enemy_data: EnemyData) -> Enemy:
	for problem in enemy_data.validate():
		push_error("[Level] %s" % problem)
	if enemy_data.behavior == null:
		return null
	var instance: Object = enemy_data.behavior.new()
	var enemy := instance as Enemy
	if enemy == null:
		push_error("[Level] %s 的 behavior 沒有繼承 Enemy" % enemy_data.id)
		if instance is Node:
			(instance as Node).free()
		return null
	enemy.configure(enemy_data)
	return enemy


func _spawn_lamp_search() -> void:
	if data.lamp_search.is_empty():
		return
	var search := LampSearch.new()
	search.name = "LampSearch"
	if not search.configure(data.lamp_search, player, data.chapter == LampSearch.CHAPTER):
		search.free()
		return
	add_child(search)


func _spawn_meal_round() -> void:
	if data.meal_round.is_empty():
		return
	var round := MealRound.new()
	round.name = "MealRound"
	if not round.configure(data.meal_round, player, data.chapter == MealRound.CHAPTER):
		round.free()
		return
	add_child(round)


func _spawn_collector_round() -> void:
	if data.collector_round.is_empty():
		return
	var round := CollectorRound.new()
	round.name = "CollectorRound"
	if not round.configure(data.collector_round, player, _rain, data.chapter == CollectorRound.CHAPTER):
		round.free()
		return
	add_child(round)


func _spawn_traversal_trial() -> void:
	const Spec := preload("res://data/scripts/traversal_trial_data.gd")
	const Trial := preload("res://game/props/traversal_trial.gd")
	if data.traversal_trial == null:
		return
	var spec := data.traversal_trial as Spec
	var problem := spec.problem(_layout) if spec != null else "invalid traversal resource type"
	if not problem.is_empty():
		push_warning("[Level] %s traversal: %s" % [data.resource_path, problem])
		return
	var sources := {}
	for node: Node in get_tree().get_nodes_in_group(NpcActor.GROUP):
		if node is NpcActor and is_ancestor_of(node) and node.data.id in [spec.start_source, spec.arrival_source]:
			sources[node.data.id] = node
	var trial := Trial.new()
	trial.name = "TraversalTrial"
	if not trial.configure(spec, _layout, player, sources, hud):
		push_warning("[Level] %s traversal: invalid start, arrival, or localized copy" % data.resource_path)
		trial.free()
		return
	add_child(trial)


func _spawn_haul() -> void:
	if data.haul.is_empty():
		return
	var spec := HaulEncounter.read(data.haul)
	if spec.is_empty():
		return
	var coat: NpcActor
	for node: Node in get_tree().get_nodes_in_group(NpcActor.GROUP):
		if node is NpcActor and is_ancestor_of(node) and node.data.id == StringName(str(spec["npc"])):
			coat = node as NpcActor
			break
	var prepared: Array[Texture2D] = []
	if _slice_entry and not GameState.has_flag(StringName(str(spec["identified"]))):
		prepared = await RigLibrary.prepare_skin_textures(str(spec["rig"]), _entry_checkpoint)
	var haul := HaulEncounter.new()
	haul.name = "Haul"
	add_child(haul)
	if not haul.configure(spec, _layout, player, coat, PropNode.find(get_tree(), StringName(str(spec["prop"])))):
		haul.queue_free()
	prepared.clear()


func _spawn_player() -> void:
	var tuning: PlayerTuning = load(PLAYER_TUNING_PATH) as PlayerTuning if ResourceLoader.exists(PLAYER_TUNING_PATH) else null
	if tuning == null:
		push_error("[Level] 無法載入玩家參數：%s" % PLAYER_TUNING_PATH)
	player = Player.new()
	player.configure(tuning, GameState.difficulty.player_max_health, _resume.get("loadout", GameState.checkpoint_loadout))
	player.position = _entry_position()
	player.fall_limit_y = _fall_limit()
	_entities.add_child(player)
	if not _resume.is_empty():
		var saved_position := RunSaveCodec.vector(_resume.get("position"), Vector2(-1, -1))
		player.position = _entry_position() if saved_position == Vector2(-1, -1) else _safe_resume_position(saved_position)
		player.facing = -1 if _resume.get("facing") == -1 else 1
		player.aim_dir = RunSaveCodec.vector(_resume.get("aim_dir"), Vector2(player.facing, 0))
		AimInput.restore_direction(player.aim_dir)
		player.velocity = RunSaveCodec.vector(_resume.get("velocity"))
		player.is_crouching = _resume.get("crouching", false)
		player.guard = clampf(float(_resume.get("guard", player.guard)), 0, player.guard_max())
		if not _resume.get("dead", false):
			player.health.current = clampi(int(_resume.get("health", player.health.current)), 1, player.health.max_health)
			player.health.health_changed.emit(player.health.current, player.health.max_health)
		else:
			# 此時 Level 尚未接 player_died；只恢復死者姿勢，不再次結算。
			player.health.kill(DamageInfo.create(0, Combat.Team.ENEMY, StringName(_resume.get("death_cause", "unknown"))))
	if GameState.respawn_pending and _from_checkpoint:
		player.play_respawn_fx()
	# 穿過出入口時帶著上一個區域的生命值（不會因為換個房間就補滿）。
	if GameState.carried_health > 0 and (_entry_portal != &"" or _by_phone) and player.health != null:
		player.health.current = clampi(GameState.carried_health, 1, player.health.max_health)
		player.health.health_changed.emit(player.health.current, player.health.max_health)
	GameState.carried_health = -1
	if _by_phone:
		_step_out_of_booth(_booth_at(GameState.checkpoint_position))
	var entry: Portal = _portals.get(_entry_portal)
	if entry != null:
		entry.arrive(player)
	# 續玩或復原點出生時，若正好站在走過即觸發的出入口裡，也要先離開一次才觸發，
	# 否則第一個物理影格就把剛讀回來的玩家送到別區（NE-230）。
	for portal: Portal in _portals.values():
		if portal != entry and portal.contains_point(player.position):
			portal.disarm()


## 玩家出現的位置：穿過的出入口 > 這個區域的檢查點 > 起點 P。出入口找不到時記錄具體位置並退回起點。
func _entry_position() -> Vector2:
	if _entry_portal != &"":
		for spawn in _layout.spawns:
			var resource: Resource = spawn["resource"]
			if resource is PortalData and (resource as PortalData).id == _entry_portal:
				return spawn["position"]
		push_error("[Level] %s 沒有出入口「%s」（%s），改用起點" % [data.id, _entry_portal, data.layout_path])
	elif _from_checkpoint:
		return _checked_checkpoint_position()
	return _layout.player_start


## 復原點的位置：欄位遺失（舊檔、零向量）或落在地圖外時，記錄具體位置並退回最近的電話亭，沒有電話亭就退回起點，不讓玩家出現在牆裡。
func _checked_checkpoint_position() -> Vector2:
	var saved := GameState.checkpoint_position
	var bounds := Rect2(Vector2.ZERO, _layout.pixel_size())
	if saved != Vector2.ZERO and _resume_position_valid(saved):
		return saved
	push_error("[Level] %s 的復原點位置無效（%s，地圖範圍 %s），改用最近的電話亭或起點" % [data.id, saved, bounds])
	var best := _nearest_open_checkpoint(saved.x)
	return best if best.x >= 0.0 else _layout.player_start


## 離 x 最近、現在可以用的電話亭（頭目倒下前鎖著的不算，NE-461）；沒有回傳 (-1, -1)。
## 死亡重生、首次死亡登記、復原點失效時的退路都經過這裡，所以「重生不會落在還沒打倒的頭目後面」只在這裡管。
func _nearest_open_checkpoint(x: float) -> Vector2:
	var best := Vector2(-1, -1)
	for pos in _layout.checkpoints:
		var flag: StringName = _checkpoint_locks.get(pos, &"")
		if flag != &"" and not GameState.has_flag(flag):
			continue
		if best.x < 0.0 or absf(pos.x - x) < absf(best.x - x):
			best = pos
	return best


func _fall_limit() -> float:
	return _layout.pixel_size().y + FALL_LIMIT_MARGIN


# ---------------------------------------------------------------------------
# 頭目戰
# ---------------------------------------------------------------------------

func _lock_boss_arena() -> void:
	_arena_triggered = true
	if data.boss_lighting != null:
		EventBus.lighting_override_requested.emit(BOSS_LIGHTING_ID, data.boss_lighting, BOSS_LIGHTING_FADE)
	if not data.lock_boss_arena:
		return
	var tile := float(_layout.tile_size)
	# 關上身後的閘門並鎖住鏡頭左界。
	var gate := StaticBody2D.new()
	gate.collision_layer = Layers.WORLD
	var shape := RectangleShape2D.new()
	shape.size = Vector2(tile, _layout.pixel_size().y)
	var shape_node := CollisionShape2D.new()
	shape_node.shape = shape
	shape_node.position = Vector2(_layout.arena_x - tile * 0.5, _layout.pixel_size().y * 0.5)
	gate.add_child(shape_node)
	_world.add_child(gate)
	var gate_visual := _GateVisual.new()
	gate_visual.position = Vector2(_layout.arena_x - tile, 0)
	gate_visual.size = Vector2(tile, _layout.pixel_size().y)
	_world.add_child(gate_visual)
	camera.lock_left(_layout.arena_x)


func _start_boss_fight() -> void:
	_lock_boss_arena()
	if data.lock_boss_arena:
		Feel.play(&"boss_arena_lock")
	EventBus.toast_requested.emit(NoticeText.of(&"boss"))
	if _layout.boss_spawn.is_empty():
		push_warning("[Level] 有戰場標記 B 但沒有頭目")
		return
	await get_tree().create_timer(BOSS_SPAWN_DELAY, false).timeout
	if not is_inside_tree():
		return
	if not await _play_flow_scene(data.boss_scene):
		return
	if is_inside_tree() and not _finished:
		_spawn_boss()


func _spawn_boss() -> void:
	if not is_inside_tree() or _layout.boss_spawn.is_empty():
		return
	var boss := _create_enemy(_layout.boss_spawn["resource"])
	if boss == null:
		return
	_boss_spawned = true
	boss.position = _layout.boss_spawn["position"]
	# 場地範圍：從戰場左界到關卡右緣（機動型頭目與場地機關用）。
	if boss.has_method(&"set_arena"):
		boss.call(&"set_arena", Rect2(_layout.arena_x, 0.0, _layout.pixel_size().x - _layout.arena_x - _layout.tile_size, _layout.pixel_size().y))
	_entities.add_child(boss)
	Fx.flash_light(boss.position + Vector2(0, -24), Palette.DANGER, 220.0, 2.5, 0.8)


# ---------------------------------------------------------------------------
# 流程
# ---------------------------------------------------------------------------

func _on_player_died(cause: StringName) -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if _finished:
		return
	_finished = true
	died = true
	_close_menus()
	var card := DefeatCodex.unlock(cause, Story.language)
	var can_continue := GameState.register_death()
	Story.count_restoration(data.chapter, cause)
	_death_can_continue = can_continue
	# 特殊的死亡場景（第一次死亡的診間）：不扣復原費（劇情必死）、不經過死亡畫面，直接播完再重生。
	var scene_entry := Story.death_scene_entry(data.chapter, cause) if can_continue else {}
	_death_entry = scene_entry
	_death_cause = cause
	if scene_entry.is_empty() and can_continue and GameState.has_checkpoint:
		Story.note_ordinary_restoration(data.chapter)
	_apply_death_to_world(not bool(scene_entry.get("free", false)))
	# 同一份快照先落死亡計數、世界與扣款；黑幕前必須保存。
	critical_save_requested.emit()
	await get_tree().create_timer(_death_presentation_delay(scene_entry), false).timeout
	if not is_inside_tree():
		return
	if not scene_entry.is_empty():
		await _run_death_scene(scene_entry)
		return
	var screen := DeathScreen.new()
	screen.sequence = Story.death_sequence(data.chapter)
	screen.setup(card, can_continue)
	screen.retry_requested.connect(_request_retry)
	screen.menu_requested.connect(_request_menu)
	add_child(screen)


## Authored story deaths retain their established entrance; only ordinary retry is shorter.
func _death_presentation_delay(scene_entry: Dictionary) -> float:
	return DEATH_SCREEN_DELAY if not scene_entry.is_empty() else ORDINARY_DEATH_SCREEN_DELAY


## 死亡後、重生前的特殊過場（見 StoryReactions 的 death_scenes）。播完（含按 Esc 跳過）才登記復原點，然後重生。
## once = false：是否再播由資料的旗標決定，過場中途退出就會從頭再播。
## Live source evidence, not a serialized permission or an NPC completion.
func death_presentation_source(id: StringName = &"", request := 0) -> Dictionary:
	if not is_inside_tree() or is_queued_for_deletion() or not died or not _death_can_continue or not is_instance_valid(player) or not is_ancestor_of(player) or not player.is_dead() or GameState.deaths <= 0:
		return {}
	if id != &"" and (Story._current_cinematic != id or Story.current_presentation_request() != request):
		return {}
	return {"level":self,"player":player,"data":data,"chapter":String(data.chapter),"root":str(_death_entry.get("scene","")),"entry":_death_entry.duplicate(true),"cause":String(_death_cause),"deaths":GameState.deaths,"request":request,"scene":String(id),"context_request":Story._context_request,"context_facts":Story.outcomes.context_facts.duplicate(true)}


func _run_death_scene(entry: Dictionary, resumed: StringName = &"") -> bool:
	var completed: bool
	if resumed != &"":
		completed = await Story.play_contextual_and_wait(resumed,[&"first_clinic"])
	else:
		completed = await _play_flow_scene(StringName(str(entry.get("scene",""))),false)
	if not completed or not is_inside_tree() or is_queued_for_deletion():
		return false
	_finish_death_scene(entry)
	return true


func _finish_death_scene(entry: Dictionary) -> void:
	if bool(entry.get("register_checkpoint",false)) and _register_nearest_checkpoint():
		GameState.checkpoint_notice_pending = true
	_request_retry()


## 本輪還沒有復原點時，登記離死亡位置最近的電話亭，之後從那裡醒來。已經有復原點就不動。
## 這個區域沒有電話亭時，用這一章排在最前面的那一座（街道旁邊的電話亭巷）；整章都沒有才記錄錯誤並回傳 false（重生退回區域起點，不崩潰）。
func _register_nearest_checkpoint() -> bool:
	if GameState.has_checkpoint:
		return false
	if _layout == null or _layout.checkpoints.is_empty():
		var booth := PhoneLine.first_booth(data) if _persistent else {}
		if not booth.is_empty() and not booth["route_open"]:
			return false  # 還走不到那裡（開場的屋頂）：退回區域起點，劇情才不會被跳過
		if not booth.is_empty():
			GameState.checkpoint_loadout = player.checkpoint_snapshot() if is_instance_valid(player) else GameState.checkpoint_loadout
			GameState.move_checkpoint(booth["level"], booth["position"])
			GameState.request_story_save()
			return true
		push_error("[Level] %s 沒有電話亭可登記復原點（%s），重生會退回區域起點" % [data.id, data.layout_path])
		return false
	var from := player.global_position if is_instance_valid(player) else _layout.player_start
	var best := _nearest_open_checkpoint(from.x)
	if best.x < 0.0:
		push_error("[Level] %s 的電話亭都還鎖著（%s），重生會退回區域起點" % [data.id, data.layout_path])
		return false
	var snapshot := player.checkpoint_snapshot() if is_instance_valid(player) else GameState.checkpoint_loadout
	GameState.set_checkpoint(best, snapshot, {}, Progression.snapshot())
	return true


func _on_boss_defeated() -> void:
	EventBus.lighting_override_cleared.emit(BOSS_LIGHTING_ID, BOSS_LIGHTING_FADE * 2.0)
	if _finished:
		return
	_finished = true
	_close_menus()
	await get_tree().create_timer(VICTORY_DELAY, false).timeout
	if not is_inside_tree():
		return
	await _run_ending()


func _on_jacket_flag(flag: StringName, value: Variant) -> void:
	if flag == data.jacket_off_flag and is_instance_valid(player):
		player.wear_jacket(not bool(value))


## complete_on_flag 成立（例如章末對話播完）：和「進場後結束」一樣播章末卡並通關；死亡、已結束時不動作。
func _on_completion_flag(flag: StringName, value: Variant) -> void:
	if flag != data.complete_on_flag or not bool(value) or _finished or died or not is_inside_tree():
		return
	_finished = true
	_close_menus()
	await _run_ending()


## chapter_card_flag 成立：等寫旗標的那一段收完再播，趕在這一格畫面之前，中間不會閃出關卡。
func _on_chapter_card_flag(flag: StringName, value: Variant) -> void:
	if flag == data.chapter_card_flag and bool(value):
		_play_chapter_card.call_deferred()


## 進場時旗標已經成立、章末畫面還沒播過：上次播到一半離開，或是還沒有這個畫面時的存檔，補播一次。
## 只有章末卡的區域，從門走進來代表早就往下一章去了，不再補。
func _catch_up_chapter_card() -> void:
	if not GameState.has_flag(data.chapter_card_flag) or GameState.has_flag(_chapter_card_seen()):
		return
	if data.outro_scene == &"" and _entry_portal != &"":
		GameState.set_flag(_chapter_card_seen())
	elif str(_resume.get("cinematic", "")) == "":
		_play_chapter_card.call_deferred()   # 停在過場裡的存檔由 _resume_cinematic 播完再接


func _chapter_card_seen() -> StringName:
	return StringName(ChapterCard.SEEN % data.chapter)


## 結尾過場和章末畫面，播完留在原地；播完才記，所以只會看到一次。
func _play_chapter_card() -> void:
	if _chapter_card_playing or _finished or died or not is_inside_tree() or GameState.has_flag(_chapter_card_seen()):
		return
	var info := Story.chapter_info(data.chapter)
	if not info.has("end_title") and not info.has("credits_scene"):
		push_warning("[Level] %s 沒有章末文字，不播章末畫面" % data.chapter)
		return
	_chapter_card_playing = true
	if await _play_flow_scene(data.outro_scene) and is_inside_tree():
		if info.has("credits_scene"):
			await _end_the_story(StringName(str(info["credits_scene"])))
		else:
			await _end_card(info, true).finished
			GameState.set_flag(_chapter_card_seen())
	_chapter_card_playing = false


## 最後一章不出章末畫面：接著播最後一支短片，再到主選單跑名單。店裡先蓋黑，短片收掉到換畫面之間不會閃出來。
func _end_the_story(film: StringName) -> void:
	var cover := CanvasLayer.new()
	cover.layer = 90
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.add_child(black)
	add_child(cover)
	if await _play_flow_scene(film) and is_inside_tree():
		GameState.set_flag(_chapter_card_seen())
		credits_requested.emit()
	else:
		cover.queue_free()


## 結尾：結尾過場、章末卡、帶走裝備，然後通關（頭目戰勝利與「進場後結束」的區域共用）。
func _run_ending() -> void:
	if not is_inside_tree():
		return
	if not await _play_flow_scene(data.outro_scene):
		return
	if not is_inside_tree():
		return
	var info := Story.chapter_info(data.chapter)
	if info.has("end_title"):
		var card := _end_card(info)
		await card.finished
	if is_inside_tree():
		if is_instance_valid(player):
			GameState.carry_over(player.checkpoint_snapshot())
		completed.emit()


## 死亡或過關時關閉並鎖住背包與暫停選單，避免和結算畫面同時出現。
func _close_menus() -> void:
	_pause_menu.allowed = false
	_inventory.allowed = false
	_inventory.close()
	for node in get_tree().get_nodes_in_group(ShopScreen.OVERLAY_GROUP):
		if node is InventoryScreen:
			node.allowed = false
		node.close()


func _request_retry() -> void:
	# 持久世界從暫停選單重來：先存下目前的世界（死亡時已經存過，不重複覆蓋以免抵銷頭目回復）。
	if not died:
		_save_area_state(0.0)
	retry_requested.emit()


# ---------------------------------------------------------------------------
# 區域與持久世界
# ---------------------------------------------------------------------------

## 玩家走進／按下出入口：存下這個區域的狀態，請 Main 載入目標區域。
func _on_portal_used(portal: Portal) -> void:
	if channel_result_pending or _finished or not is_instance_valid(player) or player.is_dead():
		return
	var target := portal.data.target_level
	var cached := ResourceLoader.get_cached_ref(target)
	if not ResourceLoader.exists(target) or (cached != null and not cached is LevelData):
		_report_invalid_portal(target, portal.data)
		return
	if portal.data.farewell_scene != &"" and not Story.was_seen(portal.data.farewell_scene):
		var said := await _play_flow_scene(portal.data.farewell_scene)
		if not said or not is_inside_tree() or _finished or not is_instance_valid(player) or player.is_dead():
			return
	# Resolving an uncached destination belongs to Main's covered route.
	_leave_area(target, portal.data)


## 存下這一區、記好要從哪裡出現，請 Main 換區。portal 是空的就是沿電話線走，從 booth 那座亭子出來。
func _leave_area(target: String, portal: PortalData, booth := GameState.NO_BOOTH) -> void:
	_area_route_before = {"portal": portal, "pending_portal": GameState.pending_portal,
		"carried_health": GameState.carried_health, "checkpoint_loadout": GameState.checkpoint_loadout}
	_finished = true
	_area_route_controls.clear()
	for control: Node in [_pause_menu, _inventory] + get_tree().get_nodes_in_group(ShopScreen.OVERLAY_GROUP):
		_area_route_controls.append({"node": weakref(control), "allowed": control.allowed})
	_close_menus()
	_save_area_state(0.0)
	if _persistent:
		GameState.checkpoint_loadout = player.checkpoint_snapshot()
	GameState.pending_portal = portal.target_portal if portal != null else &""
	GameState.pending_booth = booth
	GameState.carried_health = player.health.current if player.health != null else -1
	area_requested.emit(target)


## 電話亭選好要去的地方 (NE-646)。別區走一般換區流程；同一張地圖的另一座亭子直接過去，不重建地圖，打到一半的敵人、
## 掉在地上的錢都照原樣。
func _on_phone_travel(place: Dictionary) -> void:
	if channel_result_pending or _finished or not is_instance_valid(player) or player.is_dead():
		return
	var position: Vector2 = place["position"]
	if place["level"] != data.resource_path:
		_leave_area(place["level"], null, position)
		return
	var booth := _booth_at(position)
	if booth == null:
		push_error("[Level] %s 的 %s 沒有電話亭，留在原地" % [data.resource_path, position])
		return
	await Transition.play(Transition.PHONE, _cross_to_booth.bind(booth), -1.0, Vector2(0.5, 0.5), place["name"], LINE_HOLD)


func _cross_to_booth(booth: Checkpoint) -> void:
	if not is_instance_valid(booth) or not is_instance_valid(player) or player.is_dead() or _finished:
		return
	for node in _entities.get_children():
		if node is Checkpoint:
			(node as Checkpoint).drop_call()
	GameState.checkpoint_loadout = player.checkpoint_snapshot()
	GameState.move_checkpoint(data.resource_path, booth.position)
	_step_out_of_booth(booth)
	booth.mark_current()
	camera.snap_to_target()
	_update_lighting_events(0.0)
	_lighting.snap()
	GameState.request_story_save()


## 站到亭子旁邊、手上拿著話筒，之後自己掛上。兩邊都站得下時站左邊 (面向右)。
func _step_out_of_booth(booth: Checkpoint) -> void:
	if booth == null:
		push_error("[Level] %s 的 %s 沒有電話亭，從復原點直接出現" % [data.resource_path, GameState.checkpoint_position])
		return
	for face: int in [1, -1]:
		var side := booth.standing_point(face)
		if _layout.fits_body(side, Player.BODY_SIZE) and not _layout.fits_body(side + Vector2(0, 4), Player.BODY_SIZE):
			player.position = side
			player.teleport_to(player.global_position)
			booth.receive_call(player, face)
			return
	booth.receive_call(player, 1)


## 戰場已經鎖上、頭目還沒出來的那幾秒 (NE-646：這時不能從電話亭去別的地方)。
func is_boss_pending() -> bool:
	return _arena_triggered and not _boss_spawned and not _layout.boss_spawn.is_empty()


## 這一區目前的東西 (敵人、機關、出入口、電話亭)。
func entities() -> Array[Node]:
	return _entities.get_children()


## A refused destination can stay in its original live area without losing menus.
func cancel_area_route() -> void:
	GameState.pending_booth = GameState.NO_BOOTH
	if died or not is_instance_valid(player) or player.is_dead(): return
	_finished = false
	for entry: Dictionary in _area_route_controls:
		var control: Node = entry["node"].get_ref()
		if is_instance_valid(control): control.allowed = entry["allowed"]
	_area_route_controls.clear()
	if not _area_route_before.is_empty():
		GameState.pending_portal = _area_route_before["pending_portal"]
		GameState.carried_health = _area_route_before["carried_health"]
		GameState.checkpoint_loadout = _area_route_before["checkpoint_loadout"]
		_area_route_before.clear()


func reject_area_destination(path: String) -> void:
	_report_invalid_portal(path, _area_route_before.get("portal") as PortalData)
	cancel_area_route()


func _report_invalid_portal(path: String, portal: PortalData) -> void:
	var id := String(portal.id) if portal != null else "?"
	push_error("[Level] %s 的出入口「%s」目標不是可載入的區域：%s" % [data.id, id, path])
	EventBus.toast_requested.emit((portal if portal != null else PortalData.new()).locked_text_for(Story.language))


## 確認略過：真 Main 先保存結果；獨立預覽保留原本本地行為。
func _skip_area() -> void:
	var candidate: Variant = _portals.get(data.skip_portal)
	if not is_instance_valid(candidate) or not candidate is Portal or candidate.is_queued_for_deletion() or _finished:
		push_error("[Level] %s 的略過出口「%s」不存在，略過取消" % [data.id, data.skip_portal])
		return
	var portal := candidate as Portal
	if skip_handler.is_valid() and skip_handler.call(self):
		return
	Story.reset_active_presentation(&"route")
	for flag in data.skip_flags:
		GameState.set_flag(StringName(flag))
	Story.outcomes.refresh_derived()
	_on_portal_used(portal)


## 持久世界：把殺掉的敵人、撿走的東西、機關與受傷的頭目存進本輪狀態。
## boss_recovery：受傷的頭目回復其已損血量的比例（死亡時用）。
func _save_area_state(boss_recovery: float) -> void:
	if not _persistent or _area.is_empty():
		return
	_area["world"] = WorldState.capture(get_tree())
	var consumed: Dictionary = _area["consumed"]
	var damage: Dictionary = _area["damage"]
	for key: String in _tracked:
		var node: Variant = _tracked[key]
		var gone: bool = not is_instance_valid(node) or (node as Node).is_queued_for_deletion()
		if not gone and node is Enemy:
			gone = (node as Enemy).is_dying()
		_save_enemy_changes(damage, key, node if not gone else null)
		if gone:
			consumed[key] = true
			damage.erase(key)
		elif node is Enemy and (node as Enemy).data.persists_damage:
			var lost := int(round(float((node as Enemy).lost_health()) * (1.0 - boss_recovery)))
			if lost > 0:
				damage[key] = lost
			else:
				damage.erase(key)


## 活著的敵人身上的錢和原本的賞金不一樣時（掉了一些、撿了同伴的）記下來，不然離開再回來又是全額，可以一直拿。換過的打法也記在這裡。
func _save_enemy_changes(damage: Dictionary, key: String, node: Variant) -> void:
	var enemy := node as Enemy
	if enemy != null and enemy.credits_moved != 0:
		damage[PURSE + key] = maxi(0, enemy.data.credit_value + enemy.credits_moved)
	else:
		damage.erase(PURSE + key)
	var habit := enemy.habit() if enemy != null else 0
	if habit > 0:
		damage[HABIT + key] = habit
	else:
		damage.erase(HABIT + key)


## 死亡時（持久世界）：保留世界、頭目回復一部分，扣信用點、帶走現在的裝備。
func _apply_death_to_world(charge_fee := true) -> void:
	if not _persistent:
		return
	_save_area_state(data.death_boss_recovery)
	# 真續玩暫存一般敵人損血；死亡仍沿資料的 persists_damage 規則回復。
	for key: String in _tracked:
		var node: Variant = _tracked[key]
		if is_instance_valid(node) and node is Enemy and not node.data.persists_damage:
			_area["damage"].erase(key)
	if is_instance_valid(player):
		GameState.checkpoint_loadout = player.checkpoint_snapshot()
	if not charge_fee:
		return
	var lost := Progression.lose_credits_fraction(data.death_credit_penalty, data.death_credit_cap)
	if lost > 0:
		EventBus.toast_requested.emit(NoticeText.of(&"credits_down") % lost)


func _request_menu() -> void:
	menu_requested.emit()


## 只在保存事件或退出時捕捉，不每影格複製世界。
func run_snapshot() -> Dictionary:
	if not _initialization_complete or not is_instance_valid(player) or _layout == null:
		return {}
	var enemy_ids: Dictionary = {}
	var enemies := _capture_enemies(enemy_ids)
	var encounters := _capture_encounters(enemy_ids)
	var area := _capture_run_area()
	if _persistent and not died:
		_area.merge(area, true)
	var result := {"position": [player.position.x, player.position.y], "velocity": [player.velocity.x, player.velocity.y],
		"facing": player.facing, "crouching": player.is_crouching, "guard": player.guard,
		"aim_dir": [player.aim_dir.x, player.aim_dir.y],
		"health": player.health.current, "loadout": player.checkpoint_snapshot(), "world": area["world"],
		"area": area, "dead": died, "death_cause": String(_death_cause), "death_entry": _death_entry,
		"ending": _finished and not died, "arena": _arena_triggered, "boss_pending": _arena_triggered and not _boss_spawned,
		"can_continue": _death_can_continue,
		"loose": _capture_loose(), "enemies": enemies, "encounters": encounters,
		"encounter_members_version": ENCOUNTER_SNAPSHOT.MEMBERS_VERSION}
	if _layout_revision > 1:
		result["layout_revision"] = _layout_revision
	return result


func _capture_run_area() -> Dictionary:
	var result := {"consumed": _area.get("consumed", {}).duplicate(true), "damage": _area.get("damage", {}).duplicate(true), "world": WorldState.capture(get_tree())}
	if _layout_revision > 1:
		result["layout_revision"] = _layout_revision
	for key: String in _tracked:
		var node: Variant = _tracked[key]
		var gone := not is_instance_valid(node) or (node as Node).is_queued_for_deletion()
		if not gone and node is Enemy:
			gone = node.is_dying()
		_save_enemy_changes(result["damage"], key, node if not gone else null)
		if gone:
			result["consumed"][key] = true
			result["damage"].erase(key)
		elif node is Enemy:
			# 真續玩保留所有敵人目前損血；死亡重建沿原規則。
			result["damage"][key] = node.lost_health()
	return result


func _safe_resume_position(position: Vector2) -> Vector2:
	if _resume_position_valid(position):
		return position
	push_warning("[RunSave] run/runtime/position %s 在%s越界或受阻，退有效起點" % [position, data.resource_path])
	return _checked_checkpoint_position() if _from_checkpoint else _layout.player_start


func _resume_position_valid(position: Vector2) -> bool:
	return _layout.fits_body(position, Player.BODY_SIZE)


## 已結算的死亡只恢復演出／重試，不再次 register_death 或扣款。
func _resume_death() -> void:
	_finished = true
	died = true
	_death_entry = _resume.get("death_entry", {})
	_death_cause = StringName(_resume.get("death_cause", "unknown"))
	_death_can_continue = _resume.get("can_continue", true)
	_close_menus()
	if not _death_entry.is_empty():
		var clinic := preload("res://game/story_result_clinic.gd")
		if _death_entry.get("scene") == clinic.ROOT:
			var plan := clinic.resume(death_presentation_source(),str(_resume.get("cinematic","")),GameState.world_flags,Story.progress_snapshot(),StoryItems.owns(&"ch1_grey_cloth"))
			if plan.get("valid",false) and clinic.valid(Story._scenes,Story._scene_sources):
				if plan["scene"].is_empty():
					_finish_death_scene(_death_entry)
					return
				var generation := Story.presentation_generation()
				if await _run_death_scene(_death_entry,StringName(plan["scene"])):
					return
				if generation != Story.presentation_generation() or not is_inside_tree() or is_queued_for_deletion():
					return # A real started request was cancelled; respect its owner.
			push_warning("[Level] 首次診間續玩來源或條件不符，保留物品與歷史並提供原復原選擇")
		else:
			await _run_death_scene(_death_entry)
			return
	var screen := DeathScreen.new()
	screen.sequence = Story.death_sequence(data.chapter)
	screen.setup(DefeatCodex.unlock(_death_cause, Story.language), _death_can_continue)
	screen.retry_requested.connect(_request_retry)
	screen.menu_requested.connect(_request_menu)
	add_child(screen)


## 空白／已完成的舊資料維持原流程；真正入隊後被取消則停止後續結算。
func _play_flow_scene(id: StringName, once := true, context: Dictionary = {}) -> bool:
	var expected := Story.has_scene(id) and (not once or not Story.was_seen(id))
	var completed := await Story.play_and_wait(id, once, context)
	return completed or not expected


func _resume_cinematic() -> void:
	_resume_presentation_generation += 1
	var generation := _resume_presentation_generation
	_resumed_presentation_completed = false
	_resumed_presentation_settled = false
	var scene := StringName(_resume["cinematic"])
	if Story.uses_world_actions(scene):
		# 只有實體道具段落等新碰撞同步與玩家的真實接地步。
		# 一般凍結演出維持立即續玩，不讓戰鬥多跑一個物理步。
		# 不等空中角色落地、不解除其他鎖，前置檢查仍可安全拒絕。
		var story_generation := Story.presentation_generation()
		await get_tree().physics_frame
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion() or generation != _resume_presentation_generation \
				or story_generation != Story.presentation_generation():
			_resumed_presentation_settled = true
			return
	var context := Story.presentation_context(_resume.get("cinematic_context", {}))
	var completed := false
	var resumed_owner := false
	if context.get("framing_source", "") in ["person", "object"]:
		for node in get_tree().get_nodes_in_group(&"stateful"):
			if not node is NpcActor or node.state_key() != context.get("source_id", ""):
				continue
			var source := "person" if node.data.kind == NpcData.Kind.PERSON else "object"
			var index: int = context.get("talk_index", -1)
			if source == context["framing_source"] and node.can_resume_presentation(scene, index):
				resumed_owner = true
				completed = await node.resume_presentation(scene, index)
			break
		if not resumed_owner:
			push_warning("[Level] 續玩來源不符，不發放NPC獎勵：%s / %s" % [context.get("source_id", ""), scene])
	if not resumed_owner:
		completed = await Story.play_and_wait(scene, false, context)
	if generation != _resume_presentation_generation:
		return
	_resumed_presentation_completed = completed
	_resumed_presentation_settled = true
	if not is_inside_tree() or not completed:
		return
	if _resume.get("ending", false) or data.complete_after_intro:
		_finished = true
		_close_menus()
		await _run_ending()
	elif data.chapter_card_flag != &"" and GameState.has_flag(data.chapter_card_flag):
		await _play_chapter_card()


## 取消演出只還原物品／世界暫定資料，不套玩家health、state、位置或死亡原因。
func rollback_presentation_world(runtime: Dictionary) -> void:
	_area = GameState.area_state(data.id) if _persistent else runtime.get("area", {}).duplicate(true)
	WorldState.restore(get_tree(), runtime.get("world", {}))
	if is_instance_valid(player):
		var loadout: Dictionary = runtime.get("loadout", {})
		player.loadout.restore(loadout, player.tuning.default_weapon)
		player.consumables.restore(loadout.get("consumables", {}))


func _resume_ending() -> void:
	_finished = true
	_close_menus()
	await _run_ending()


func _resume_pending_boss() -> void:
	if not _initialization_complete or not is_inside_tree():
		return
	await get_tree().process_frame
	if not _initialization_complete or not is_inside_tree():
		return
	if _resume.get("cinematic", "") != "":
		var generation := _resume_presentation_generation
		while not _resumed_presentation_settled and generation == _resume_presentation_generation and is_inside_tree():
			await get_tree().process_frame
		if generation != _resume_presentation_generation or not _resumed_presentation_completed:
			return
	else:
		if not await _play_flow_scene(data.boss_scene):
			return
	if is_inside_tree() and not _finished and not _boss_spawned:
		_spawn_boss()


func _capture_loose() -> Array:
	var result: Array = []
	for node in _entities.get_children():
		if not node is Pickup or node.is_queued_for_deletion() or _tracked.values().has(node):
			continue
		var at: Vector2 = node.rest_position()
		var entry := {"position": [at.x, at.y]}
		if node is CreditPickup and node.cell == Vector2i(-1, -1) and not node.collected and node.paid_by == &"":
			entry.merge({"kind": "credit", "value": node.value})
		elif node is HealthPickup:
			entry["kind"] = "health"
		elif node is AmmoPickup:
			entry["kind"] = "ammo"
		elif node is WeaponPickup:
			entry.merge({"kind": "weapon", "resource": node.weapon.resource_path})
		elif node is ConsumablePickup:
			entry.merge({"kind": "consumable", "resource": node.item.resource_path})
		else:
			continue
		result.append(entry)
	return result


func _capture_enemies(enemy_ids: Dictionary = {}) -> Array:
	var result: Array = []
	for node in _entities.get_children():
		if not node is Enemy or node.is_dying() or node.is_queued_for_deletion():
			continue
		var key := ""
		for tracked_key: String in _tracked:
			if is_same(_tracked[tracked_key], node):
				key = tracked_key
				break
		var snapshot_id := "enemy:%d" % result.size()
		enemy_ids[node.get_instance_id()] = snapshot_id
		result.append({"snapshot_id": snapshot_id, "key": key, "resource": node.data.resource_path,
			"position": [node.position.x, node.position.y], "lost": node.lost_health(), "habit": node.habit()})
	return result


func _capture_encounters(enemy_ids: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for node in _entities.get_children():
		if node is EncounterZone and node.state == &"active":
			result[node.state_key()] = {"reinforce": node.get("_reinforce_index"), "time": node.get("_lock_time"),
				"members": node.capture_members(enemy_ids)}
	return result


func _restore_run_entities() -> bool:
	if _resume.get("arena", false) and _layout.arena_x >= 0.0:
		_lock_boss_arena()
		_boss_spawned = not _resume.get("boss_pending", false)
	for entry: Dictionary in _resume.get("loose", []):
		var node: Node2D
		match entry["kind"]:
			"credit":
				node = CreditPickup.new()
				node.value = entry["value"]
			"health": node = HealthPickup.new()
			"ammo": node = AmmoPickup.new()
			"weapon", "consumable": node = _create_entity(load(entry["resource"]))
		if node != null:
			node.position = RunSaveCodec.vector(entry["position"])
			_entities.add_child(node)
	var snapshot_enemies: Dictionary = {}
	for entry: Dictionary in _resume.get("enemies", []):
		var node := _tracked.get(entry["key"]) as Enemy if entry["key"] != "" else null
		if node == null and entry["key"] == "":
			node = _create_enemy(load(entry["resource"]) as EnemyData)
			if node != null:
				_entities.add_child(node)
		if node == null and _resume.has("encounter_members_version"):
			push_warning("[Level] run/runtime/enemies/%s/key：%s 無法還原已識別敵人；返回主選單，原存檔保留。" % [entry["snapshot_id"], entry["key"]])
			return false
		if node != null:
			node.position = RunSaveCodec.vector(entry["position"])
			node.restore_lost_health(entry["lost"])
			if entry["key"] == "" and entry.get("habit", 0) > 0:  # 地圖上原有的敵人生成時已經照區域紀錄還原
				node.restore_habit(entry["habit"])
			if _resume.has("encounter_members_version"):
				snapshot_enemies[entry["snapshot_id"]] = node
			if node.has_method(&"set_arena") and _arena_triggered:
				node.call(&"set_arena", Rect2(_layout.arena_x, 0.0, _layout.pixel_size().x - _layout.arena_x - _layout.tile_size, _layout.pixel_size().y))
	for node in _entities.get_children():
		if not node is EncounterZone or not _resume.get("encounters", {}).has(node.state_key()):
			continue
		var entry: Dictionary = _resume["encounters"][node.state_key()]
		node.state = &"active"
		node.set("_reinforce_index", clampi(entry["reinforce"], 0, node.data.reinforcements.size()))
		node.set("_lock_time", minf(entry["time"], node.data.max_lock_seconds))
		var members: Array[WeakRef] = []
		if _resume.has("encounter_members_version"):
			for snapshot_id: String in entry["members"]:
				var enemy := snapshot_enemies.get(snapshot_id) as Enemy
				if enemy == null:
					# Resource/map creation failure must not masquerade as a defeated member.
					push_warning("[Level] run/runtime/encounters/%s/members：%s 無法還原；返回主選單，原存檔保留。" % [node.state_key(), snapshot_id])
					return false
				members.append(weakref(enemy))
		else:
			# Explicit compatibility for valid older snapshots lacking identities.
			for enemy in _entities.get_children():
				if enemy is Enemy and node.call("_zone_world_rect").has_point(enemy.position):
					members.append(weakref(enemy))
		node.set("_members", members)
		node.set_physics_process(true)
	return true


## 頭目戰閘門外觀。
class _GateVisual:
	extends Node2D

	var size := Vector2(16, 368)
	var _time := 0.0

	func _ready() -> void:
		LightKit.mark_emissive(self)

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Palette.TERRAIN_FILL)
		var y := 0.0
		while y < size.y:
			draw_line(Vector2(0, y), Vector2(size.x, y + 8), Palette.TERRAIN_EDGE, 2.0)
			y += 12.0
		var glow := LightKit.glow(Palette.DANGER, 1.5 + 0.5 * sin(_time * 6.0))
		draw_line(Vector2(size.x - 1, 0), Vector2(size.x - 1, size.y), glow, 2.0)


## 燈頭上最近的天花板底面（世界 y）：往上 LAMP_CEILING_REACH 格內有實心地形才算；沒有回傳 INF。
## 地圖指定的燈（placed）緊貼在踏板底下時掛在踏板上（BG-149），不另外立一根桿子擋住底下的攤子。
func _lamp_ceiling(tile: int, row: int, placed := false) -> float:
	if placed and _layout.cell(tile, row - 1) == LevelBuilder.PLATFORM:
		return float(row * _layout.tile_size)
	for step in range(1, LAMP_CEILING_REACH + 1):
		if _layout.cell(tile, row - step) == LevelBuilder.SOLID:
			return float((row - step + 1) * _layout.tile_size)
	return INF


## 地圖 JSON 的 "lamp_fixtures"：{"欄,列": 燈具 id 或 {"fixture": id, "glow": 0～1, "energy": 0～1, "radius": 0～1, "color": "#rrggbb", "flag": 劇情旗標, "wall_shadow": false}}，指定那一格的燈用哪一款
## （補光時要一盞說得通的燈，不讓相鄰的燈輪流換款換到警示燈）；glow／energy 把燈具的發光與光量壓低（NE-462：不要過曝）；
## radius 把光池縮小（BG-124：照一堆貨的工作燈，貨的頂面亮、往下很快變暗，不是整面牆一樣亮）。
## color 只給不在光影區段裡的燈（區段裡照區段的燈色）；flag 成立前燈是熄的；wall_shadow false 的燈不投牆上的影子；by_day 的燈白天也亮（攤子自己的燈）。格式或燈具 id 不對的那一項略過並記錄位置，其他照常。
## 回傳 {格: {"id", "glow", "energy", "radius", "color", "flag", "wall_shadow"}}。
func _lamp_fixture_overrides() -> Dictionary:
	var result := {}
	var raw: Variant = data.load_layout_value("lamp_fixtures")
	if raw == null:
		return result
	if typeof(raw) != TYPE_DICTIONARY:
		push_warning("[Level] %s 的 lamp_fixtures 必須是物件，已略過" % data.id)
		return result
	for key: Variant in raw:
		var parts := str(key).split(",")
		var spec: Variant = raw[key]
		var entry := {"id": StringName(str(spec)), "glow": 1.0, "energy": 1.0, "radius": 1.0, "color": null, "flag": &"", "wall_shadow": true, "emergency": false, "by_day": false}
		if typeof(spec) == TYPE_DICTIONARY:
			entry["id"] = StringName(str((spec as Dictionary).get("fixture", "")))
			for field: String in ["glow", "energy", "radius"]:
				var value: Variant = (spec as Dictionary).get(field, 1.0)
				entry[field] = clampf(float(value), 0.05, 1.0) if typeof(value) in [TYPE_INT, TYPE_FLOAT] else 1.0
			# 燈色（"#rrggbb"）：只用在不在任何光影區段裡的燈（區段裡的燈照區段的燈色）。
			entry["flag"] = StringName(str((spec as Dictionary).get("flag", "")))
			entry["wall_shadow"] = (spec as Dictionary).get("wall_shadow", true) != false
			entry["emergency"] = (spec as Dictionary).get("emergency", false) == true
			entry["by_day"] = (spec as Dictionary).get("by_day", false) == true
			var hex := str((spec as Dictionary).get("color", ""))
			if not hex.is_empty():
				if Color.html_is_valid(hex):
					entry["color"] = Color.html(hex)
				else:
					push_warning("[Level] %s 的 lamp_fixtures[%s] 的 color「%s」不是 #rrggbb，照輪流的燈色" % [data.id, key, hex])
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int() or LampFixtures.fixture(entry["id"]).is_empty():
			push_warning("[Level] %s 的 lamp_fixtures[%s]＝%s 不是「欄,列」或沒有這款燈具，已略過" % [data.id, key, spec])
			continue
		result[Vector2i(int(parts[0]), int(parts[1]))] = entry
	return result


## 這盞燈周圍能用的安裝方式：頭上有天花板、背後有牆、腳下不遠處有地面。
func _lamp_supports(lamp: Lamp, walls: BackWallGeometry) -> Dictionary:
	var drop := lamp.floor_y - lamp.position.y
	var on_wall := walls != null and walls.covers(Rect2(lamp.position - Vector2(8.0, 8.0), Vector2(16.0, 16.0)))
	lamp.wall_behind = on_wall
	return {&"ceiling": lamp.ceiling_y != INF, &"wall": on_wall,
		&"pole": lamp.floor_y != INF and drop <= LAMP_POLE_MAX, &"ground": lamp.floor_y != INF and drop <= LAMP_POLE_MAX}
