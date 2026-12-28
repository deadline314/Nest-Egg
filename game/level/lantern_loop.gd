class_name LanternLoop
extends Node
## 必安的燈籠（NE-614 第五章）：掛在當舖後門旁邊 → 轉一圈看底下的刻痕 → 掛回去，或帶著走。
## 掛回去的話，追逐裡他提的就是這一盞；帶著走的話他手上沒有燈，凜每一段可以吹熄一次，他就站著不動一下子。沒看也走得完，追逐跟原來一樣。
## 老K說完備份的事、從地下室上來以後，燈籠又在鉤子上（或由凜掛回去）；掛回去的，第六章他拿毛巾來。
## 位置與文字在 data/owned_things/ch5_lantern.json。

const PATH := "res://data/owned_things/ch5_lantern.json"
const CHAPTERS: Array[StringName] = [&"ch5_paymaster", &"ch6_unmooring"]
const ITEM := &"ch5_bian_lantern"
const CHOICE := &"ch5_lantern_choice"
const UNSET := "unset"
const HANG := "hang"
const TAKE := "take"
## 他把燈籠拿走了：鉤子空著，直到凜從地下室上來。
const WITH_HIM := &"ch5_lantern_with_him"
const RETURNED := &"ch5_lantern_returned"
const TOWEL_USED := &"ch6_towel_used"
const SINCE := &"ch5_backup_trade_explained"
const AFTER_TAKE := &"ch5_t_lantern_after_take"
const LIT_AGAIN := &"ch5_b_lantern_lit"
const BLOWN := &"ch5_b_lantern_out"
const OLD_K := &"ch5_t_lantern_old_k"
const HUSH_SECONDS := 3.0
const HOOK_ART := preload("res://art/props/bian_carry/wall_hook.png")
const CAN_ART := preload("res://art/props/bian_carry/lamp_oil_can.png")
const HOOK_WIDE := 5.2
const HOOK_TINT := Color(1.5, 1.32, 1.15)   # 就在火光旁邊
## 圖上木把靠著的地方（0～1）。
const CRADLE := Vector2(0.69, 0.82)
## 巷子裡暗，油罐不能比旁邊的牆亮。
const CAN_TINT := Color(0.42, 0.43, 0.46)
const CAN_WIDE := 5.0
const GLOW := Color(1.0, 0.7, 0.36)

var _spec: Dictionary
var _level: Level
var _screen: CounterScreen
var _hands: Node2D
var _on_hook: Node2D
var _lamp: Sprite2D
var _can: Sprite2D
var _hook: Sprite2D
var _lights: Array[CanvasItem] = []
var _worn: WaistLantern
var _haul: HaulEncounter
var _blow_prompt: WorldPrompt
var _towel: Sprite2D
var _time := 0.0


static func attach(level: Level) -> void:
	if not level.data.chapter in CHAPTERS:
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var problem := check(parsed)
	if problem != "":
		push_error("[LanternLoop] %s：%s，後巷沒有燈籠。" % [PATH, problem])
		return
	var loop := LanternLoop.new()
	loop.name = "LanternLoop"
	loop._spec = parsed
	loop._level = level
	level.add_child(loop)


## 第一個寫錯的地方；沒有就是空字串。
static func check(spec: Variant) -> String:
	if not spec is Dictionary:
		return "要是物件"
	for place: String in ["hook", "chase", "towel"]:
		if not spec.get(place) is Dictionary or not spec[place].has("level"):
			return "%s 要有 level" % place
	for key: String in ["at", "stand", "can"]:
		if not spec["hook"].get(key) is Array or spec["hook"][key].size() != 2:
			return "hook/%s 要是兩個數字" % key
	if not spec["hook"].has("floor") or not spec["towel"].has("act"):
		return "hook 要有 floor，towel 要有 act"
	for key: String in [HANG, TAKE]:
		if not spec.get("ledger") is Dictionary or not spec["ledger"].get(key) is Dictionary:
			return "ledger/%s 要有文字" % key
	for key: String in ["look", "turn", "hint", "blow", "hang", "towel"]:
		if not spec.get("prompts") is Dictionary or not spec["prompts"].get(key) is Dictionary:
			return "prompts/%s 要有文字" % key
	return ""


static func scene_ids() -> PackedStringArray:
	return LanternCounter.scene_ids() + PackedStringArray([AFTER_TAKE, LIT_AGAIN, BLOWN])


static func flags() -> PackedStringArray:
	return PackedStringArray([CHOICE, WITH_HIM, RETURNED])


static func choice() -> String:
	return str(GameState.get_flag(CHOICE, UNSET))


## 帳本上寫的是哪一行：上來以後才寫，看燈籠現在在哪裡。沒看過就沒有。
static func ledger_key() -> String:
	if choice() == UNSET or not GameState.has_flag(SINCE):
		return ""
	return HANG if GameState.has_flag(RETURNED) else TAKE


## 燈籠現在是不是掛在鉤子上。
static func on_the_hook() -> bool:
	return not StoryItems.holds(ITEM) and (not GameState.has_flag(WITH_HIM) or GameState.has_flag(SINCE))


func _ready() -> void:
	var here := String(_level.data.id)
	if StoryItems.holds(ITEM):
		_wear()
	if here == _spec["hook"]["level"]:
		_set_out_hook()
	if here == _spec["towel"]["level"]:
		_ready_towel()
	set_physics_process(here in [_spec["hook"]["level"], _spec["chase"]["level"], _spec["towel"]["level"]])


func _wear() -> void:
	if not is_instance_valid(_worn):
		_worn = WaistLantern.hang_on(_level.player)


func _physics_process(delta: float) -> void:
	_time += delta
	if _on_hook != null:
		_lamp.rotation = 0.05 * sin(_time * 1.7) + 0.02 * sin(_time * 4.1)
		for light in _lights:
			light.modulate.a = 0.96 + 0.04 * sin(_time * 9.0) * sin(_time * 2.3)
	elif String(_level.data.id) == _spec["chase"]["level"]:
		_watch_him()


func _free_hands() -> bool:
	var player := _level.player
	return not is_instance_valid(_screen) and not is_instance_valid(_hands) and player.state == Player.State.NORMAL and player.is_on_floor() and not player.is_dead()


func _add_spot(prompt: String, stand: Array, ready: Callable, use: Callable) -> void:
	var spot := LampSearch.Spot.new()
	spot.is_ready = func() -> bool:
		var x := _level.player.global_position.x
		return x >= float(stand[0]) and x <= float(stand[1]) and _free_hands() and bool(ready.call())
	spot.use = use
	spot.text = RecorderLoop.text.bind(_spec, prompt)
	spot.position = Vector2((float(stand[0]) + float(stand[1])) * 0.5, _level.player.global_position.y)
	_level.add_child(spot)


# ---------------------------------------------------------------------------
# 後巷：鉤子、燈籠、燈油
# ---------------------------------------------------------------------------

func _set_out_hook() -> void:
	var spec: Dictionary = _spec["hook"]
	var at := Vector2(spec["at"][0], spec["at"][1])
	_on_hook = Node2D.new()
	_on_hook.z_as_relative = false
	_on_hook.z_index = WorldLayers.PROPS + 1
	_level.add_child(_on_hook)
	_hook = Sprite2D.new()
	var hook := _hook
	hook.texture = HOOK_ART
	hook.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	hook.scale = Vector2.ONE * HOOK_WIDE / HOOK_ART.get_width()
	hook.centered = false
	hook.offset = -CRADLE * HOOK_ART.get_size()
	hook.position = at + Vector2(0.0, 0.6)
	_on_hook.add_child(hook)
	# 牆是一整張大圖，照著它的燈太多時引擎會略過新的光：牆上和地上的光另外畫一層，一定看得到。
	for patch: Array in [[at + Vector2(0, 8), Vector2(116, 104), 0.42], [at + Vector2(0, 9), Vector2(44, 48), 0.4], [Vector2(at.x, float(spec["floor"]) + 1.5), Vector2(104, 12), 0.75]]:
		var glow := Sprite2D.new()
		glow.texture = LightKit.soft_texture()
		glow.scale = (patch[1] as Vector2) / glow.texture.get_size()
		glow.position = patch[0]
		glow.material = LightKit.additive_emissive_material()
		glow.self_modulate = Color(GLOW, patch[2])
		_on_hook.add_child(glow)
		_lights.append(glow)
	_lamp = WaistLantern.lamp_sprite()
	_lamp.position = at
	_on_hook.add_child(_lamp)
	var light := LightKit.create_point_light(GLOW, 78.0, 1.5)
	light.position = Vector2(0.0, WaistLantern.TALL * 0.7) / _lamp.scale
	light.scale = Vector2.ONE / _lamp.scale
	_lamp.add_child(light)
	_can = LunchboxHands.box_sprite(CAN_ART, CAN_WIDE)
	_can.modulate = CAN_TINT
	_can.position = Vector2(spec["can"][0], spec["can"][1])
	_on_hook.add_child(_can)
	_refresh_hook()
	_add_spot("look", spec["stand"], _can_look, look)
	_add_spot("hang", spec["stand"], func() -> bool: return StoryItems.holds(ITEM) and GameState.has_flag(SINCE), _hang_back)


func _refresh_hook() -> void:
	var there := on_the_hook()
	_lamp.visible = there
	_hook.modulate = HOOK_TINT if there else Color.WHITE
	for light in _lights:
		light.visible = there
	_can.visible = choice() == TAKE and GameState.has_flag(SINCE)


func _can_look() -> bool:
	if not on_the_hook():
		return false
	return not Story.was_seen(LanternCounter.COUNT) if GameState.has_flag(SINCE) else choice() == UNSET


## 湊近看。測試與開發快捷也走這裡。
func look() -> LanternCounter:
	if not is_instance_valid(_screen):
		_level.player.facing = 1 if float(_spec["hook"]["at"][0]) > _level.player.global_position.x else -1
		var close := LanternCounter.new()
		close.again = GameState.has_flag(SINCE)
		close.configure(_spec, _level.player)
		close.decided.connect(_on_decided)
		_screen = close
		add_child(close)
	return _screen as LanternCounter


func _on_decided(which: StringName) -> void:
	if which == &"":
		return
	GameState.set_flag(CHOICE, String(which))
	if String(which) == TAKE:
		StoryItems.acquire(ITEM, false)
		_wear()
	else:
		GameState.set_flag(RETURNED, true)
	_refresh_hook()
	GameState.request_story_save()


func _hang_back() -> void:
	if not Story.was_seen(AFTER_TAKE):
		_hands = Node2D.new()   # 說話的時候提示先收起來
		add_child(_hands)
		await Story.play_and_wait(AFTER_TAKE, false)
		_hands.queue_free()
	var hands := LunchboxHands.new()
	hands.art = WaistLantern.ART
	hands.wide = WaistLantern.TALL * WaistLantern.ART.get_width() / WaistLantern.ART.get_height()
	hands.sound = &"brush_chain"
	var at := Vector2(_spec["hook"]["at"][0], _spec["hook"]["at"][1])
	hands.configure(_level.player, at + Vector2(0.0, WaistLantern.TALL * 0.965))
	hands.put_down.connect(_on_hung)
	_hands = hands
	_level.add_child(hands)
	if is_instance_valid(_worn):
		_worn.queue_free()
	var light := LightKit.create_point_light(GLOW, WaistLantern.REACH, WaistLantern.ENERGY)
	light.scale = Vector2.ONE / hands._box.scale
	light.position.y = -WaistLantern.TALL * 0.3 / hands._box.scale.y
	hands._box.add_child(light)
	LightKit.mark_emissive(hands._box)
	hands._box.modulate = WaistLantern.LIT


func _on_hung() -> void:
	if not StoryItems.transfer(ITEM):
		return
	GameState.set_flag(RETURNED, true)
	_refresh_hook()
	GameState.request_story_save()


# ---------------------------------------------------------------------------
# 追逐：他提著這一盞，或凜帶著
# ---------------------------------------------------------------------------

func _watch_him() -> void:
	if _haul == null:
		_haul = _level.get_node_or_null("Haul") as HaulEncounter
		if _haul == null or _haul.porter == null:
			_haul = null
			return
		if is_instance_valid(_worn):
			_haul.porter.has_lantern = false
			_blow_prompt = WorldPrompt.new()
			_blow_prompt.offset = Vector2(0, -78)
			_blow_prompt.text = RecorderLoop.text(_spec, "blow")
			_blow_prompt.reach_check = func() -> bool: return can_blow() and not Story.was_seen(BLOWN)   # 會了就不再提示
			_level.player.add_child(_blow_prompt)
	var here := _haul.porter.visible and _haul.porter.shown > 0.9 and _haul.phase != HaulEncounter.Phase.GONE
	if not is_instance_valid(_worn):
		if here and not GameState.has_flag(WITH_HIM):
			GameState.set_flag(WITH_HIM, true)
			if choice() == HANG and not Story.was_seen(LIT_AGAIN):
				Story.play(LIT_AGAIN)
		return
	if not _worn.lit and not _haul.is_hushed() and _worn._blowing < 0.0:
		_worn.light()
	if can_blow() and Input.is_action_just_pressed(&"interact"):
		blow()


func can_blow() -> bool:
	return is_instance_valid(_worn) and _worn.lit and _worn._blowing < 0.0 and _haul != null and _haul.can_hush() \
			and not get_tree().paused and not GameplayLock.is_locked() and Story.framing.interaction_prompt_target() == null


func blow() -> void:
	_worn.blow()
	_haul.hush(HUSH_SECONDS)
	if not Story.was_seen(BLOWN):
		Story.play(BLOWN)


# ---------------------------------------------------------------------------
# 第六章的當舖：他留下的毛巾
# ---------------------------------------------------------------------------

## 必安放下的毛巾還在櫃台上沒人拿：這時先拿毛巾，帳本等一下再看。
static func towel_waits() -> bool:
	return GameState.has_flag(StringName(StreetAct.flag(LedgerVisitors.ACTS[RETURNED]))) and not GameState.has_flag(TOWEL_USED)


func _ready_towel() -> void:
	var at := _towel_at()
	if not at.is_finite():
		push_error("[LanternLoop] %s 裡沒有放毛巾的步驟，毛巾拿不起來。" % _act_path())
		return
	_add_spot("towel", [at.x - 26.0, at.x + 26.0],
			func() -> bool: return towel_waits() and not LedgerVisitors.talking(_level), take_towel)
	if GameState.has_flag(TOWEL_USED):
		_lay_used.call_deferred(load(TowelHands.DIR % &"towel_used"))


func _act_path() -> String:
	return "%s/%s.json" % [StreetAct.DIR, _spec["towel"]["act"]]


## 毛巾在世界的哪裡：看那一齣把它放在哪裡。
func _towel_at() -> Vector2:
	var act := StreetAct.read(_act_path())
	for step: Dictionary in act.get("steps", []):
		if step["do"] == "put" and step["prop"] == "towel":
			var tile := float(_level._layout.tile_size)
			return Vector2((float(step["at"][0]) + 0.5) * tile, (int(act["row"]) + 1) * tile - float(step["at"][1]))
	return Vector2.INF


func take_towel() -> void:
	var hands := TowelHands.new()
	hands.configure(_level.player, _towel_at())
	hands.picked_up.connect(func() -> void: _show_folded(false))
	hands.put_back.connect(func(look: Texture2D) -> void:
		GameState.set_flag(TOWEL_USED, true)
		_lay_used(look)
		GameState.request_story_save())
	_hands = hands
	_level.add_child(hands)


func _show_folded(on: bool) -> void:
	var act := _level.get_node_or_null(str(_spec["towel"]["act"])) as StreetAct
	if act != null and act._props.has("towel"):
		act._props["towel"].visible = on


func _lay_used(look: Texture2D) -> void:
	_show_folded(false)
	_towel = Sprite2D.new()
	_towel.texture = look
	_towel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_towel.scale = Vector2.ONE * TowelHands.WIDE / look.get_width()
	_towel.centered = false
	_towel.offset = -TowelHands.GRIP
	_towel.modulate = HeavyCarry.IN_ROOM
	_towel.position = _towel_at()
	_towel.z_index = WorldLayers.ENTITY_BEHIND
	_level.add_child(_towel)
