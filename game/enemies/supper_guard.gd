extends "res://game/enemies/grunt.gd"
## 倉庫後門吃麵的守衛（NE-682）：坐在矮桌的藍凳子上吃麵，吃幾口就加辣椒，背對著街，安全帽放在對面的凳子上。
## 聽到槍聲、被碰到、被打到，或她從面前走過，才站起來，之後和一般清掃兵一樣。
## 桌子在哪裡就坐哪裡；地圖上沒有桌子時照常巡邏。倒下的是他，倉庫裡等人敲碗的就不是他（RecorderLoop）。

const TABLE := &"dawn_noodle_stall__noodle_bowls_table"
const DOWN := &"ch1_noodle_guard_down"
const LINE := &"ch1_b_noodle_guard_up"
const BOTTLE_ART := "res://art/props/noodle_guard/chili.png"
## 桌上少了什麼 → 補上去的那一塊、貼在原圖的哪裡；TABLE_WIDTH 是原圖多寬（匯入時可能縮小）。
const TABLE_PATCHES := {
	&"bowl": ["res://art/props/noodle_guard/table_without_bowl.png", Vector2(291, 51)],
	&"both": ["res://art/props/noodle_guard/table_without_both.png", Vector2(291, 51)],
}
const TABLE_WIDTH := 1370.0
const HEAD_ART := "res://art/props/noodle_guard/bare_head.png"
## 脖子掛在身上，不跟著頭轉：頭繞著頭骨下緣點下去，低頭時脖子才不會變長。
const NECK_ART := "res://art/props/noodle_guard/bare_neck.png"
const NECK_PIVOT := Vector2(47, 196)
const SKULL := Vector2(56, 130)
const HEAD_SCALE := 0.046
## 頭骨下緣離領口的骨頭多遠。
const SKULL_AT := Vector2(0.4, -1.5)
const HELMET_ART := "res://art/characters/sweeper/parts/head.png"
## 桌子圖左上角算起：對面凳子的座面、自己那碗麵放著的時候。
const HELMET_AT := Vector2(35.0, 13.2)
const BOWL_AT := Vector2(13.49, 6.89)
## 腳踩的地方離桌子圖左緣多遠：屁股在凳子上，腳往前。
const SEAT := 14.7
const BITES := 3
const MEAL_SECONDS := 3.0
const CHILI_SECONDS := 3.2
const RISE_SECONDS := 0.7
const DROP_AT := 0.2
## 站起來的聲音各在第幾秒：碗筷放下、凳子往後推、拿槍（槍握好的那一聲落在 RISE_SECONDS）。
const RISE_SOUNDS := {&"guard_bowl_down": 0.15, &"guard_stool_back": 0.3, &"guard_gun_up": 0.35}
## 瓶子離開桌子、放回桌子（佔動作的比例）。
const BOTTLE := Vector2(0.21, 0.8)
## 碗放在桌上的那一段（佔動作的比例）；這時候近側的手去拿瓶子。
const BOWL_DOWN := Vector2(0.12, 0.88)
const MOUTH_AT := Vector2(82, 1)   # 頭的圖上，從頭骨下緣量
const HEARS := 260.0
const SEES := 100.0
const BUMP := 15.0
const LOOK_SECONDS := 4.0
## 拿筷子的手、端碗的手（連袖口，手腕是支點）；拇指另外畫一次，壓在碗邊上。
const STICKS_HAND := "res://art/props/noodle_guard/hand_sticks.png"
const STICKS_THUMB := "res://art/props/noodle_guard/hand_sticks_thumb.png"
const STICKS_WRIST := Vector2(16, 84)
const STICKS_SCALE := 0.0236
const BOWL_HAND := "res://art/props/noodle_guard/hand_bowl.png"
const BOWL_THUMB := "res://art/props/noodle_guard/hand_bowl_thumb.png"
const BOWL_WRIST := Vector2(12.7, 93)
const BOWL_SCALE := 0.025
const BOWL_ART := "res://art/props/noodle_guard/bowl.png"
const BOWL_MIDDLE := Vector2(144, 42)
## 碗在桌上的大小；端起來離桌子近的那一側，看起來小一點。
const BOWL_SIZE := 0.0292
const LIFTED := 0.85
## 離手腕多遠：手指夾住東西的地方、碗的中間。
const PINCH := Vector2(4.72, -0.24)
const CUP := Vector2(6.51, -0.93)
## 筷子穿過拇指和食指中間的地方；到尖端多長、從另一邊露出多長。
const HELD := Vector2(4.15, -0.24)
const STICK := 5.0
const STICK_BACK := 2.6
## 筷子放下來橫在碗上：尖端離碗的中間多遠、朝哪裡。
const STICKS_DOWN := Vector2(-2.8, -1.0)
const LAID := Vector2(-0.996, 0.087)
const STICK_COLOR := Color(0.52, 0.41, 0.28)
const NOODLE_COLOR := Color(0.74, 0.66, 0.46)
const BOTTLE_HEIGHT := 7.4
const LACQUER := Color(0.62, 0.61, 0.6)  ## 碗和桌上其他東西一樣舊

var _table: PropNode
var _bites := 0
var _heard := Vector2.INF
var _bottle: Texture2D
var _bowl: Texture2D
var _missing := &""        ## 桌上現在少了什麼（TABLE_PATCHES）
var _setting: Node2D       ## 碗、筷子、麵、瓶子和壓在上面的手指；畫在兩隻手前面
var _own_hands := {}       ## 換掉之前的手：骨頭 → [圖, offset, scale]
var _head: Sprite2D


func _setup_states() -> void:
	super._setup_states()
	fsm.add(&"meal", _meal_tick, _meal_enter)
	fsm.add(&"chili", _meal_tick)
	fsm.add(&"rise", _rise_tick, _rise_enter, _rise_exit)
	_bottle = load(BOTTLE_ART) as Texture2D
	_bowl = load(BOWL_ART) as Texture2D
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
	_pick_up()
	GameState.set_flag(DOWN, false)   # 重來一次他又坐在這裡
	fsm.transition(&"meal")


## 吃麵不能戴著頭盔：頭換成沒戴的，帽子擺到對面的凳子上（他倒了也還在那裡）。
func _bare_head() -> void:
	var head := rig.contact_part(&"head") if rig != null else null
	if head == null:
		return
	head.texture = LitTextures.load_texture(HEAD_ART)
	head.offset = -SKULL
	head.scale = Vector2.ONE * HEAD_SCALE
	for glow in head.get_children():
		(glow as CanvasItem).hide()
	_head = head
	var neck := head.duplicate() as Sprite2D
	neck.texture = LitTextures.load_texture(NECK_ART)
	neck.offset = -NECK_PIVOT
	neck.z_index = head.z_index - 1
	rig.bone(&"neck").add_child(neck)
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
	if fsm.is_in(&"chili"):
		var share := fsm.time_in_state / CHILI_SECONDS
		_take_bottle(share >= BOTTLE.x and share < BOTTLE.y)
		_wear_hand(&"hand_front", BOWL_HAND if _holds_bowl() else STICKS_HAND)
		if share >= 1.0:
			_bites = 0
			fsm.transition(&"meal")
	elif fsm.time_in_state >= MEAL_SECONDS * BITES:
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
	if fsm.time_in_state >= DROP_AT:
		_put_down()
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
	_put_down()
	GameState.set_flag(DOWN, true)
	super._on_defeated(info)


## 坐著吃一圈一圈重複。
func _update_rig_action() -> void:
	super._update_rig_action()
	if fsm.is_in(&"meal") and _rig_input.action == StringName(str(data.rig_actions.get("meal", ""))):
		_rig_input.action_t = _bite()


# --- 手上的東西 -------------------------------------------------------------

## 端起碗、拿起筷子：桌上那碗麵收掉，改由手拿著。
func _pick_up() -> void:
	if _setting != null or rig == null or rig.bone(&"hand_front") == null:
		return
	_setting = Node2D.new()
	_setting.name = "Supper"
	_setting.z_index = rig.z_index + rig.hand_draw_z(&"front") + 1
	_setting.draw.connect(func() -> void: _draw_supper(_setting))
	add_child(_setting)
	rig.bind_attachment(_setting)
	_wear_hand(&"hand_front", BOWL_HAND)
	_wear_hand(&"hand_back", STICKS_HAND)
	_clear_table(&"bowl")


## 碗回到桌上，筷子橫放在碗上，手換回原本的。
func _put_down() -> void:
	if _setting == null:
		return
	if is_instance_valid(_table):
		for side: float in [-0.4, 0.4]:
			var line := Line2D.new()
			line.width = 0.3
			line.default_color = STICK_COLOR.darkened(0.35)
			for along: float in [0.0, STICK + STICK_BACK]:
				line.add_point(BOWL_AT + STICKS_DOWN - LAID * along + LAID.orthogonal() * side * (0.5 + 0.9 * along / STICK))
			_table.add_child(line)
	_setting.queue_free()
	_setting = null
	_clear_table(&"")
	for bone: StringName in _own_hands:
		var hand := rig.contact_part(bone)
		if hand != null:
			hand.texture = _own_hands[bone][0]
			hand.offset = _own_hands[bone][1]
			hand.scale = _own_hands[bone][2]
			hand.flip_v = false
	_own_hands.clear()


func _wear_hand(bone: StringName, art: String) -> void:
	var hand := rig.contact_part(bone)
	var texture := LitTextures.load_texture(art)
	if hand == null or hand.texture == texture:
		return
	if not _own_hands.has(bone):
		_own_hands[bone] = [hand.texture, hand.offset, hand.scale]
	var wrist := BOWL_WRIST if art == BOWL_HAND else STICKS_WRIST
	hand.texture = texture
	hand.flip_v = bone == &"hand_back"   # 圖是同一隻手；從另一邊伸過來，手背在上
	hand.offset = -Vector2(wrist.x, texture.get_height() - wrist.y if hand.flip_v else wrist.y)
	hand.scale = Vector2.ONE * (BOWL_SCALE if art == BOWL_HAND else STICKS_SCALE)


func _take_bottle(out: bool) -> void:
	if out != (_missing == &"both") and _setting != null:
		_clear_table(&"both" if out else &"bowl")
		Sfx.play(&"ch2_roof_cup", -20.0, 0.06)


func _clear_table(missing: StringName) -> void:
	if _missing == missing or not is_instance_valid(_table):
		return
	_missing = missing
	var art: String = TABLE_PATCHES[missing][0] if TABLE_PATCHES.has(missing) else ""
	_table.redraw_art("#" + missing, _patch_table.bind(art, missing), _patch_table.bind(art.replace(".png", "_n.png"), missing))


func _patch_table(image: Image, art: String, missing: StringName) -> void:
	if art == "":
		return
	var patch := (load(art) as Texture2D).get_image()
	if patch.is_compressed():
		patch.decompress()
	var fit := image.get_width() / TABLE_WIDTH
	patch.resize(roundi(patch.get_width() * fit), roundi(patch.get_height() * fit), Image.INTERPOLATE_LANCZOS)
	patch.convert(image.get_format())
	image.blit_rect(patch, Rect2i(Vector2i.ZERO, patch.get_size()), Vector2i((TABLE_PATCHES[missing][1] * fit).round()))


func _bite() -> float:
	return fmod(fsm.time_in_state, MEAL_SECONDS) / MEAL_SECONDS if fsm.is_in(&"meal") else 0.0


func _holds_bowl() -> bool:
	var share := fsm.time_in_state / CHILI_SECONDS
	return not fsm.is_in(&"chili") or share < BOWL_DOWN.x or share >= BOWL_DOWN.y


## 手骨上的一點（本地座標）。
func _on_hand(bone: StringName, at: Vector2) -> Vector2:
	return to_local(rig.bone(bone).to_global(at))


## 兩根筷子的尖端和尾端；伸進碗裡的那一截被湯蓋住。吃的時候尖端從碗裡抬到嘴邊，加辣椒的時候拿開。
func _sticks() -> Array[PackedVector2Array]:
	var bite := _bite()
	var raised := smoothstep(0.17, 0.36, bite) * (1.0 - 0.75 * smoothstep(0.62, 0.8, bite) - 0.25 * smoothstep(0.88, 1.0, bite))
	var grip := _on_hand(&"hand_back", HELD)
	var food := _bowl_at() + Vector2(0.2 * facing, 0.1)
	var goal := food.lerp(to_local(_head.to_global(MOUTH_AT)), raised) - grip
	var way := goal.normalized()
	var clear := 0.0   # 筷子移開、不再對著碗或嘴
	if fsm.is_in(&"chili"):
		var share := fsm.time_in_state / CHILI_SECONDS
		clear = smoothstep(0.0, 0.1, share) * (1.0 - smoothstep(0.88, 1.0, share))
		way = way.slerp(Vector2(-0.87 * facing, 0.5), clear)
	elif fsm.is_in(&"rise"):
		clear = smoothstep(0.0, DROP_AT * 0.8, fsm.time_in_state)
		way = way.slerp(Vector2(LAID.x * facing, LAID.y), clear)
	var shown := lerpf(clampf(goal.length(), STICK - 2.0, STICK + 1.2), STICK, clear)
	var tip := grip + way * shown
	var out: Array[PackedVector2Array] = []
	for side: float in [-0.4, 0.4]:
		var line := PackedVector2Array()
		for along: float in [0.0, shown + STICK_BACK]:
			line.append(tip - way * along + way.orthogonal() * side * (0.5 + 0.9 * (along + STICK - shown) / STICK))
		out.append(line)
	return out


func _bowl_at() -> Vector2:
	var table := to_local(_table.to_global(BOWL_AT)) if is_instance_valid(_table) else Vector2.INF
	if table.is_finite() and (not _holds_bowl() or fsm.is_in(&"rise") and fsm.time_in_state > DROP_AT * 0.75):
		return table
	return _on_hand(&"hand_front", CUP)


func _draw_supper(on: CanvasItem) -> void:
	var bowl := _bowl_at()
	var up := clampf((to_local(_table.to_global(BOWL_AT)).y - bowl.y) / 3.7, 0.0, 1.0) if is_instance_valid(_table) else 1.0
	on.draw_set_transform(bowl, 0.0, Vector2(facing, 1.0) * BOWL_SIZE * lerpf(1.0, LIFTED, up))
	on.draw_texture(_bowl, -BOWL_MIDDLE, LACQUER)
	on.draw_set_transform(Vector2.ZERO)
	for stick: PackedVector2Array in _sticks():
		on.draw_line(stick[0], stick[1], STICK_COLOR.darkened(0.5), 0.42, true)
		on.draw_line(stick[0], stick[1], STICK_COLOR, 0.22, true)
	_draw_noodles(on, bowl)
	_draw_finger(on, rig.contact_part(&"hand_back"), LitTextures.load_texture(STICKS_THUMB))
	var hand := rig.contact_part(&"hand_front")
	if _missing == &"both":
		var share := fsm.time_in_state / CHILI_SECONDS
		var tilt := smoothstep(BOTTLE.x, 0.32, share) * (1.0 - smoothstep(0.68, BOTTLE.y, share)) * -2.3 * facing   # 瓶口朝自己那碗
		var size := Vector2(_bottle.get_width(), _bottle.get_height()) * BOTTLE_HEIGHT / _bottle.get_height()
		on.draw_set_transform(_on_hand(&"hand_front", PINCH), tilt)
		on.draw_texture_rect(_bottle, Rect2(-size.x * 0.5, -size.y * 0.55, size.x, size.y), false, LACQUER)
	var finger := hand.texture if _missing == &"both" else LitTextures.load_texture(BOWL_THUMB) if _holds_bowl() else null
	_draw_finger(on, hand, finger)


## 手上壓在東西外面的那一塊，照手的位置再畫一次。
func _draw_finger(on: CanvasItem, hand: Sprite2D, finger: Texture2D) -> void:
	if hand == null or finger == null:
		return
	on.draw_set_transform_matrix(on.get_global_transform().affine_inverse() * hand.get_global_transform())
	on.draw_texture_rect(finger, Rect2(hand.offset, finger.get_size() * Vector2(1.0, -1.0 if hand.flip_v else 1.0)), false,
			Color(hand.self_modulate.r / maxf(on.self_modulate.r, 0.001), hand.self_modulate.g / maxf(on.self_modulate.g, 0.001), hand.self_modulate.b / maxf(on.self_modulate.b, 0.001)))   # on 已經乘過補光
	on.draw_set_transform(Vector2.ZERO)


## 夾起來的麵從碗裡拉到嘴邊，吸一口就短一截。
func _draw_noodles(on: CanvasItem, bowl: Vector2) -> void:
	var bite := _bite()
	var sticks := _sticks()
	var tip := (sticks[0][0] + sticks[1][0]) * 0.5
	var long := (bowl.y + 0.5 - tip.y) * (1.0 - smoothstep(0.4, 0.62, bite)) if bite > 0.17 else 0.0
	if long < 0.8:
		return
	for i in 5:   # 一根一根垂下來，每根彎的地方不一樣
		var x := (i - 2) * 0.27
		var strand := PackedVector2Array()
		for along in 7:
			var down := along / 6.0
			strand.append(tip + Vector2(x * (0.55 + 0.6 * down) + sin(down * 5.0 + i * 2.1) * 0.13 + (bowl.x - tip.x) * 0.35 * down * smoothstep(1.0, 4.0, long), down * long * (1.0 - 0.04 * i)))
		on.draw_polyline(strand, NOODLE_COLOR.darkened(0.5), 0.3, true)
		on.draw_polyline(strand, NOODLE_COLOR.darkened(0.07 * (i % 3)), 0.17, true)


func redraw_look() -> void:
	super.redraw_look()
	if is_instance_valid(_head):
		_head.position = SKULL_AT.rotated(-rig.bone(&"head").rotation)
	if _setting != null:
		_setting.queue_redraw()
