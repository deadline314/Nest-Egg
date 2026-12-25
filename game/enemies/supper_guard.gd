extends "res://game/enemies/grunt.gd"
## 倉庫後門吃麵的守衛（NE-682）：坐在矮桌的藍凳子上吃麵，吃幾口就加辣椒，背對著街，安全帽放在對面的凳子上。
## 聽到槍聲、被碰到、被打到，或她從面前走過，才站起來，之後和一般清掃兵一樣。
## 桌子在哪裡就坐哪裡；地圖上沒有桌子時照常巡邏。倒下的是他，倉庫裡等人敲碗的就不是他（RecorderLoop）。

const TABLE := &"dawn_noodle_stall__noodle_bowls_table"
const DOWN := &"ch1_noodle_guard_down"
const LINE := &"ch1_b_noodle_guard_up"
const BOTTLE_ART := "res://art/props/noodle_guard/chili.png"
const BARE_TABLE := "res://art/props/noodle_guard/table_without_chili.png"
## 補的那一塊在原圖的位置，與原圖多寬（匯入時可能縮小）。
const PATCH_AT := Vector2(560, 56)
const TABLE_WIDTH := 1370.0
const HEAD_ART := "res://art/props/noodle_guard/bare_head.png"
const HEAD_PIVOT := Vector2(47, 196)
const HEAD_SCALE := 0.046
const HELMET_ART := "res://art/characters/sweeper/parts/head.png"
## 桌子圖左上角算起：對面凳子的座面、自己那碗麵。
const HELMET_AT := Vector2(35.0, 13.2)
const BOWL_AT := Vector2(13.6, 5.6)
## 腳踩的地方離桌子圖左緣多遠：屁股在凳子上，腳往前。
const SEAT := 14.7
const BITES := 3
const RISE_SECONDS := 0.7
const DROP_AT := 0.2
## 站起來的聲音各在第幾秒：碗筷放下、凳子往後推、拿槍（槍握好的那一聲落在 RISE_SECONDS）。
const RISE_SOUNDS := {&"guard_bowl_down": 0.15, &"guard_stool_back": 0.3, &"guard_gun_up": 0.35}
## 瓶子離開桌子、放回桌子（佔動作的比例）。
const BOTTLE := Vector2(0.17, 0.89)
const MOUTH_AT := Vector2(4.2, -3.0)
const HEARS := 260.0
const SEES := 100.0
const BUMP := 15.0
const LOOK_SECONDS := 4.0
const STICK := 9.5
const STICK_COLOR := Color(0.78, 0.62, 0.4)
const NOODLE_COLOR := Color(0.93, 0.84, 0.6)
const BOTTLE_HEIGHT := 7.4

var _table: PropNode
var _bites := 0
var _heard := Vector2.INF
var _bottle_out := false
var _bottle: Texture2D


func _setup_states() -> void:
	super._setup_states()
	fsm.add(&"meal", _meal_tick, _meal_enter)
	fsm.add(&"chili", _meal_tick)
	fsm.add(&"rise", _rise_tick, _rise_enter, _rise_exit)
	_bottle = load(BOTTLE_ART) as Texture2D
	EventBus.world_noise.connect(_on_noise)
	_sit.call_deferred()   # 桌子這時候都擺好了；她看到他之前就坐著


func is_eating() -> bool:
	return fsm.is_in(&"meal") or fsm.is_in(&"chili")


func takes_entrance() -> bool:
	return false


func _sit() -> void:
	_table = PropNode.find(get_tree(), TABLE) if is_inside_tree() else null
	if _table == null or is_engaged():
		return
	global_position.x = _table.global_position.x + SEAT
	facing = 1
	hold_weapon("")
	contact.active = false
	_bare_head()
	GameState.set_flag(DOWN, false)   # 重來一次他又坐在這裡
	fsm.transition(&"meal")


## 吃麵不能戴著頭盔：頭換成沒戴的，帽子擺到對面的凳子上（他倒了也還在那裡）。
func _bare_head() -> void:
	var head := rig.contact_part(&"head") if rig != null else null
	if head == null:
		return
	head.texture = LitTextures.load_texture(HEAD_ART)
	head.offset = -HEAD_PIVOT
	head.scale = Vector2.ONE * HEAD_SCALE
	for glow in head.get_children():
		(glow as CanvasItem).hide()
	_rig_input.ready_profile = BARE_FACED   # 沒有面罩：要出手的光亮在槍上，不在臉上
	if _table.has_node(^"SupperHelmet"):
		return
	var helmet := Sprite2D.new()
	helmet.name = "SupperHelmet"
	helmet.texture = LitTextures.load_texture(HELMET_ART)
	helmet.scale = Vector2.ONE * 0.05
	helmet.rotation = -0.5   # 帽口是斜的，轉到平放
	helmet.position = HELMET_AT
	_table.add_child(helmet)


func _meal_enter() -> void:
	velocity.x = 0.0


func _meal_tick(_delta: float) -> void:
	velocity.x = 0.0
	if _heard.is_finite() or _notices():
		fsm.transition(&"rise")
		return
	var length := 2.4 if fsm.is_in(&"meal") else 2.6
	if fsm.is_in(&"chili"):
		var share := fsm.time_in_state / length
		_take_bottle(share >= BOTTLE.x and share < BOTTLE.y)
		if share >= 1.0:
			_bites = 0
			fsm.transition(&"meal")
	elif fsm.time_in_state >= length * BITES:
		fsm.transition(&"chili")


## 背後的人看不到，撞到才知道；她蹲著從後面靠近就沒事。
func _notices() -> bool:
	var target := _target() as Player
	if target == null or target.is_dead():
		return false
	var off := target.global_position - global_position
	if absf(off.y) > data.body_size.y:
		return false
	if absf(off.x) < BUMP and not target.is_crouching:
		return true
	return off.x * facing > 0.0 and _can_see_target(SEES)


func _on_noise(at: Vector2, loudness: float) -> void:
	if is_eating() and at.distance_to(global_position) < HEARS * clampf(loudness, 0.2, 1.0):
		_heard = at


func _rise_enter() -> void:
	velocity.x = 0.0
	_take_bottle(false)
	if not _heard.is_finite():
		var target := _target()
		_heard = target.global_position if target != null else global_position
	set_meta(MapBubbles.VOICE_OF, &"wh_guard")
	add_to_group(MapBubbles.VOICES)
	Story.play(LINE)


func _rise_tick(delta: float) -> void:
	velocity.x = 0.0
	for id: StringName in RISE_SOUNDS:
		var at: float = RISE_SOUNDS[id]
		if fsm.time_in_state >= at and fsm.time_in_state - delta < at:
			Sfx.play(id, 0.0, 0.04)
	if fsm.time_in_state >= RISE_SECONDS:
		raise_alert(_heard, LOOK_SECONDS)
		fsm.transition(&"patrol")


func _rise_exit() -> void:
	hold_weapon(data.rig_weapon)
	contact.active = true


func _on_damaged(info: DamageInfo) -> void:
	if is_eating():
		_heard = global_position - Vector2(facing, 0.0)
		fsm.transition(&"rise")
	super._on_damaged(info)


func _on_defeated(info: DamageInfo) -> void:
	_take_bottle(false)
	GameState.set_flag(DOWN, true)
	super._on_defeated(info)


## 坐著吃一圈一圈重複。
func _update_rig_action() -> void:
	super._update_rig_action()
	if fsm.is_in(&"meal") and _rig_input.action == StringName(str(data.rig_actions.get("meal", ""))):
		_rig_input.action_t = fmod(fsm.time_in_state, 2.4) / 2.4


# --- 手上的東西 -------------------------------------------------------------

func _take_bottle(out: bool) -> void:
	if _bottle_out == out or not is_instance_valid(_table):
		return
	_bottle_out = out
	_table.redraw_art("#bare" if out else "#full", func(image: Image) -> void:
		var bare := (load(WallPlate.prop_texture(_table.level_id, BARE_TABLE)) as Texture2D).get_image() if out else null
		if bare != null:
			if bare.is_compressed():
				bare.decompress()
			var fit := image.get_width() / TABLE_WIDTH
			bare.resize(roundi(bare.get_width() * fit), roundi(bare.get_height() * fit), Image.INTERPOLATE_LANCZOS)
			bare.convert(image.get_format())
			image.blit_rect(bare, Rect2i(Vector2i.ZERO, bare.get_size()), Vector2i((PATCH_AT * fit).round())))
	Sfx.play(&"ch2_roof_cup", -20.0, 0.06)


func _draw_held(on: CanvasItem) -> void:
	if is_eating() and _bottle_out:
		var share := fsm.time_in_state / 2.6
		var tilt := smoothstep(0.2, 0.36, share) * (1.0 - smoothstep(0.8, 0.88, share)) * -2.4 * facing   # 瓶口朝自己那碗
		var size := Vector2(_bottle.get_width(), _bottle.get_height()) * BOTTLE_HEIGHT / _bottle.get_height()
		on.draw_set_transform(_hand_point(), tilt)
		on.draw_texture_rect(_bottle, Rect2(-size.x * 0.5, -size.y * 0.55, size.x, size.y), false)
		on.draw_set_transform(Vector2.ZERO)
	elif is_eating() and not (fsm.is_in(&"chili") and fsm.time_in_state > 0.25 and fsm.time_in_state < 2.4) or fsm.is_in(&"rise") and fsm.time_in_state < DROP_AT:
		_draw_sticks(on, _hand_point())


## 筷子：平常尖端在碗裡，抬起來轉向嘴；尖端夾著幾根麵，拉離碗、到嘴邊吸掉。
func _draw_sticks(on: CanvasItem, hand: Vector2) -> void:
	var bowl := to_local(_table.to_global(BOWL_AT)) if is_instance_valid(_table) else hand + Vector2(0.0, 8.0)
	var mouth := to_local(rig.bone(&"head").to_global(MOUTH_AT))
	var bite := fmod(fsm.time_in_state, 2.4) / 2.4 if fsm.is_in(&"meal") else 0.0
	var raised := smoothstep(0.16, 0.34, bite) * (1.0 - smoothstep(0.64, 0.8, bite))
	var aim := bowl.lerp(mouth, raised)
	var way := (aim - hand).normalized()
	var tip := hand + way * minf(STICK * 0.62, aim.distance_to(hand))
	for side: float in [-0.5, 0.5]:
		on.draw_line(hand - way * STICK * 0.38 + way.orthogonal() * side * 1.3, tip + way.orthogonal() * side * 0.4, STICK_COLOR.darkened(0.25 if side < 0.0 else 0.0), 0.4, true)
	var hangs := minf(5.0 * smoothstep(0.16, 0.26, bite) * (1.0 - smoothstep(0.38, 0.58, bite)), bowl.y - tip.y)
	if hangs > 0.3:
		for i in 3:
			on.draw_line(tip + Vector2((i - 1) * 0.5, -0.3), tip + Vector2((i - 1) * 0.7, hangs * (1.0 - 0.14 * i)), NOODLE_COLOR.darkened(0.12 * i), 0.35, true)
