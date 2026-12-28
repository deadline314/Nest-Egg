class_name HaulEncounter
extends Node2D
## 後巷被老鬼追（NE-559，待看 103）：一路跑到地下室門口，七段各一種動作，中間不停下來。灰衣人打不傷也不用跑，
## 從她剛經過的門走出來，一步一步跟著；抓到她就扛回這一段的開頭放下，這一段的捲門、竹竿、曬衣架和鐵皮棚全部復原。
## 被抓滿 catches 次，他自己把她送到門口。
## 他走得到哪裡直接從地圖算（_spread）：矮的東西撐著傘飄過去，拉下的捲門、只剩兩格高的洞過不去，他就繞路，繞的那幾秒看不到他；
## 出來之前燈籠的光先照到那裡的牆上。放下她之後 SAFE_SECONDS 內不再抓。
## 出口、可以擋他的東西與數字在 data/encounters/ch5_haul.json，由 LevelData.haul 指定。

enum Phase { AWAY, GLOW, ARRIVE, STALK, TELL, LUNGE, MISS, SWING, ROPE, PULL, SMOKE, CIRCLE, CALL, CARRY, LOWER, ACT, LEAVE, SLIP, FADE, FAREWELL, GONE }

const KEYS: Array[String] = ["id", "rig", "bare_rig", "helper_rig", "npc", "prop", "identified", "delivered", "stretches", "door", "coat", "catches", "words"]
const TILE := 16.0
## 他站著要有這麼多格的高度才過得去（凜蹲下只要兩格）。
const HEADROOM := 4
## 比這矮的東西擋不住他：撐著傘飄過去，提早這麼遠升起來，升降多快。
const GLIDE_ROWS := 3
const GLIDE_AHEAD := 26.0
const GLIDE_SPEED := 190.0
## 燈籠的光比人早這麼久到。
const GLOW_SECONDS := 1.2
const GLOW_ENERGY := 1.7
const HALO := 0.26
## 鋪在梯口的外套和他身上那件是同一件：原圖偏米色，調成一樣的藍灰。
const LAID_COAT_TINT := Color(0.74, 0.8, 0.93)
## 放下她之後這麼久之內不會再抓第二次。
const SAFE_SECONDS := 6.0
## 出來的地方：照她現在的速度算他出來時她會在哪裡，落在她後面這麼多格最好；太近看不到光，太遠看不到人。
const EXIT_NEAR := 5
const EXIT_FAR := 24
const EXIT_BEHIND := 9.0
const EXIT_LEAD := 1.6
const SAME_FLOOR := 24.0
## 走近、撲過去：看得到他把手張開才撲，撲的距離固定，跳起來、衝刺或在上面都抓不到。
const STALK_SPEED := 50.0
## 她跑開時他撐著傘飄在後面：離得遠就比她快一點，跟到 HOLD 這麼近就慢下來，她停下來鑽洞、開門才追得上。
const CHASE_SPEED := 104.0
const CATCH_UP := 1.25
const HOLD := 120.0
## 槍口貼到這麼近，傘撐不開。
const MUZZLE_REACH := 62.0
## 比這快就用飄的，腳離地這麼高。
const FLOAT_FROM := 120.0
const FLOAT_UP := 9.0
## 她不在他走得到的地方這麼久，他就去繞路。
const GIVE_UP := 1.0
## 離他這麼近才吹得到用處：半個畫面，看得到他。
const HUSH_REACH := 260.0
const TOO_FAR := 380.0
const GRAB_FROM := 130.0
const GRAB_REACH := 84.0
const GRAB_WIDTH := 15.0
## 手張開之後最少停這麼久；她還沒靠近就繼續張著等，最多等到 TELL_MAX。
const TELL_SECONDS := 0.45
const TELL_MAX := 1.1
const OPEN_ARMS := 0.25
const TELL_REACH := 68.0
const LUNGE_SECONDS := 0.32
const MISS_SECONDS := 0.95
const MISS_PASSED := 0.5
const TRIES := 4
const STALK_SECONDS := 20.0
const PASSED := 60.0
## 同一個出口剛用過，有別的就先用別的。
const USED := 12.0
const LEAVE_SECONDS := 0.45
const ROOF := 210.0
const FLOAT_SECONDS := 1.0
const DOOR_SECONDS := 0.2
const FOG_SECONDS := 0.5
const STEP_OUT := 0.4
const SWING_SECONDS := 0.75
const ROPE_SECONDS := 0.5
const ROPE_REACH := 156.0
const PULL_SECONDS := 0.4
const CIRCLE_SECONDS := 1.5
const CIRCLE_SIDE := 74.0
## 在煙裡身體還看得到多少；過台階時往下走多快。
const IN_SMOKE := 0.3
const NO_LANTERN_IN_SMOKE := 0.55   ## 沒有燈籠可以看的時候
const STEP_DOWN := 200.0
const CALL_SECONDS := 0.8
const HELPERS_STAY := 6.0
const HELPERS_SEEN := 14.0 * TILE   ## 她走到離他們那扇門這麼近才開門：一定看得到人從哪裡出來
const HELPER_PACE := 62.0
const HELPER_SHIFT := 13.0          ## 跟著她左右挪這麼遠，擋在她前面
const HELPER_ARMS := 0.9
const HELPER_REACH := 78.0         ## 她靠到這麼近才伸手攔，其他時候手垂著
const CARRY_SPEED := 95.0
## 扛著走這麼久還沒到入口就轉暗，亮起來已經在入口。
const CARRY_MAX := 2.2
## 要去的地方就在這麼近、又走得到，就一路走過去；不然才轉暗，暗之前與暗的時候都在走。
const NEAR_DOOR := 230.0
const BREAK_FREE_HOLD := 1.6
const BREAK_FREE_TAPS := 7
const LOWER_SECONDS := 0.55
const SET_DOWN_IMPACT := 0.7
const FADE_SECONDS := 0.4
## 她揮刀：他側身退一步，用傘柄把刀勾偏，順手推開她。刀碰不到他，慢下來的是她。
const SLIP_SECONDS := 0.6
const SLIP_STEP := 20.0
const HOOK_AT_TIME := 0.12
const PUSH := Vector2(230.0, -70.0)
const PUSH_STAGGER := 0.3
## 她把帶走的燈籠吹熄（NE-614）：他沒有燈，看不到路，站在原地等。一段一次。
const CAN_HUSH: Array[Phase] = [Phase.STALK, Phase.TELL, Phase.MISS, Phase.SWING, Phase.CALL]
const CAN_SLIP: Array[Phase] = [Phase.STALK, Phase.TELL, Phase.MISS, Phase.SWING, Phase.CALL, Phase.LEAVE]
## 她到了之後：彎腰鋪外套多久、直起身看她到什麼時候才轉身走。
const LAY_SECONDS := 0.7
const FAREWELL_SECONDS := 1.6
## 離鐵門這麼近時收傘、推門。
const DOOR_FROM := 52.0
## 進了門往樓梯上走幾秒、走到多小、上了多高。
const CLIMB_SECONDS := 1.5
const CLIMB_SIZE := 0.62
const CLIMB_RISE := 13.0
## 放下她之後做的小事：手停在哪個姿勢、多久；做到一半她就可以走。
const ACTS := [[&"tend", 1.7], [&"cover", 2.1], [&"give", 1.8]]
const ACT_HOLDS_HER := 0.9
const SET_DOWN_X := 18.0
const KNEEL_X := 31.0    ## 他要跪下來還鑰匙的那一次：放遠一點，才不會被她的腿擋住
const DROPPED_X := 8.0
const HIP := Vector2(0.0, 28.0)
const ROPE_COLOR := Color("8f7452")
const ROPE_SHADE := Color("2e241b")
const DOOR_LIGHT := Color(1.0, 0.74, 0.42)
## 濕的斜坡：往下滑多快、左右能快慢多少、多久濺一次水。
const SLIDE_SPEED := 225.0
const SLIDE_SPRAY := 0.05
## 蒸氣每隔幾秒噴一陣、一陣多久。
const STEAM_EVERY := 3.2
const STEAM_FOR := 1.5
const STEAM := Color(0.62, 0.67, 0.72, 0.34)
const DROPPED := "res://art/environment/scene_props/ch2_medic_transport/ch2_medic_transport__maintenance_key.png"

var phase := Phase.AWAY
var porter: HaulPorter
var player: Player
var stretch := 0
var carried := 0
var whistle := true:
	set(value):
		whistle = value
		if porter != null:
			porter.has_whistle = value

var _spec: Dictionary
var _layout: LevelLayout
var _coat: NpcActor
var _coat_prop: PropNode
var _time := 0.0
var _rest := 0.7         ## 再多久他會從下一個地方出來
var _safe := 0.0         ## 再多久他才會再抓她
var _lane := {}          ## 他現在走得到的欄 → 那一欄的地面列
var _lost := 0.0
var _exit := {}
var _blocks: Array[HaulBlock] = []
var _tries := 0
var _side := 1            ## 他朝哪一邊
var _from := Vector2.ZERO
var _move := ""
var _to_door := false
var _escaped := false
var _taps := 0
var _hold := 0.0
var _act := -1
var _step_left := 0.0
var _smoke_left := 0.0
var _shade := 0.0
var _shade_at := Vector2.ZERO
var _rope_tip := 0.0
var _spray := 0.0
var _steam := 0.0
var _reached := 0        ## 她到過最後面的那一段：新的一段他馬上就來
var _door_light: PointLight2D
var _door_halo: Sprite2D
var _dropped: Sprite2D
var _handed_back := false
var _helpers: Array[HaulPorter] = []
var _helpers_time := -1.0   ## 負的就是沒有人在外面
var _helpers_due := false
var _helper_door: HaulDoor
var _helper_stand: Array = []
var _called := false
var _brought := false
var _climb := 0.0
var _curtain: ColorRect
var _drawn := false
var _doors: Array[HaulDoor] = []
var _loop: Texture2D
var _hushed := 0.0
var _hushed_in := -1     ## 在哪一段吹熄過


static func read(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not parsed is Dictionary or not (parsed as Dictionary).has_all(KEYS):
		push_error("[HaulEncounter] %s：找不到、不是物件，或缺少必要的欄位（%s）" % [path, "、".join(KEYS)])
		return {}
	var stretches: Array = parsed["stretches"]
	for i in stretches.size():
		var part: Dictionary = stretches[i]
		if not part.has_all(["from", "entry", "end", "detour", "exits", "blocks"]) or (part["exits"] as Array).is_empty():
			push_error("[HaulEncounter] %s：第 %d 段缺少範圍、入口或他出來的地方" % [path, i])
			return {}
		for place: Dictionary in part["exits"]:
			if not str(place.get("by")) in ["roof", "door", "fog"] or not str(place.get("move")) in ["grab", "rope", "smoke"] \
					or not place.has("row") or float(place.get("x", 0)) <= float(part["from"]) or float(place["x"]) > float(part["end"]) + 1.0:
				push_error("[HaulEncounter] %s：第 %d 段有一個地方寫錯：%s" % [path, i, place])
				return {}
		if part.has("helpers") and not (part["helpers"] is Dictionary and part["helpers"].has_all(["door", "row", "scale", "stand"])):
			push_error("[HaulEncounter] %s：第 %d 段的 helpers 要有門、地面列、門的大小和兩個人站的地方" % [path, i])
			return {}
		for thing: Dictionary in part["blocks"]:
			if not thing.has_all(["id", "kind", "cells"]) or not HaulBlock.STAYS.has(StringName(str(thing["kind"]))) or not parsed["words"].has(thing["kind"]):
				push_error("[HaulEncounter] %s：第 %d 段有一樣擋路的東西寫錯：%s" % [path, i, thing])
				return {}
	return parsed


## 這條巷子會出現的外觀，進關卡前先載好。
static func skins(path: String) -> Array[String]:
	var names: Array[String] = []
	if not path.is_empty():
		var spec := read(path)
		for key: String in ["rig", "bare_rig", "helper_rig"]:
			if spec.has(key):
				names.append(str(spec[key]))
	return names


func configure(spec: Dictionary, layout: LevelLayout, p_player: Player, coat: NpcActor, coat_prop: PropNode) -> bool:
	_spec = spec
	_layout = layout
	player = p_player
	_coat = coat
	_coat_prop = coat_prop
	if spec.is_empty() or coat == null or coat_prop == null:
		push_error("[HaulEncounter] 缺少資料、外套的互動點或外套擺設")
		return false
	add_to_group(WorldState.GROUP)
	if GameState.has_flag(StringName(str(spec["identified"]))):
		phase = Phase.GONE   # 外套看過了：這條巷子只剩雨
		set_physics_process(false)
		return true
	porter = _person(5, str(spec["rig"]), str(spec["bare_rig"]))
	if porter == null:
		return false
	porter.struck.connect(_slip_aside)
	_door_light = LightKit.create_point_light(DOOR_LIGHT, 86.0, 0.0)
	add_child(_door_light)
	# 牆是一整張大圖，照著它的燈太多時引擎會略過新的光：光暈另外畫一層，一定看得到。
	_door_halo = Sprite2D.new()
	_door_halo.texture = _door_light.texture
	_door_halo.scale = Vector2.ONE * _door_light.texture_scale
	_door_halo.z_index = WorldLayers.ENTITY_BEHIND - 2
	var glow := CanvasItemMaterial.new()
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_door_halo.material = glow
	_door_light.add_child(_door_halo)
	_dropped = Sprite2D.new()
	_dropped.texture = LitTextures.load_texture(DROPPED)
	if _dropped.texture != null:
		_dropped.scale = Vector2.ONE * (8.0 / _dropped.texture.get_height())
	_dropped.rotation = PI * 0.5   # 平躺在地上
	_dropped.z_index = WorldLayers.level_actor_z(8)
	_dropped.hide()
	add_child(_dropped)
	_loop = LitTextures.load_texture(HaulPorter.CARRY_ART % "rope_loop")
	_add_prompt("free", Vector2(0, -98), func() -> bool: return phase == Phase.CARRY and not _to_door)
	_add_prompt("snatch", Vector2(0, -114), func() -> bool: return phase == Phase.CARRY and whistle and carried > 0 and not _to_door)
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	_curtain = ColorRect.new()
	_curtain.color = Color(0, 0, 0, 0)
	_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_curtain)
	for part: Dictionary in spec["stretches"]:
		for place: Dictionary in part["exits"]:
			if place["by"] == "door" and not place.get("drawn", false):   # drawn：地圖上已經有一扇
				var door := HaulDoor.new()
				door.position = Vector2(_px(float(place["x"])), float(place["row"]) * TILE)
				add_child(door)
				_doors.append(door)
		for thing: Dictionary in part["blocks"]:
			var block := HaulBlock.new()
			add_child(block)
			block.setup(thing, _words(str(thing["kind"])), _words("raise") if thing["kind"] == "shutter" else "")
			block.changed.connect(func() -> void: _lane_from(_x(), _ground()))
			_blocks.append(block)
		if part.has("helpers"):
			_helper_door = HaulDoor.new()
			_helper_door.position = Vector2(_px(float(part["helpers"]["door"])), float(part["helpers"]["row"]) * TILE)
			_helper_door.scale = Vector2.ONE * float(part["helpers"]["scale"])
			_helper_stand = part["helpers"]["stand"]
			add_child(_helper_door)
	_coat.set_local_available(false)
	_coat_prop.hide()
	_vanish()
	return true


func _person(slot: int, look: String, bare := "") -> HaulPorter:
	var body := HaulPorter.new()
	body.z_index = WorldLayers.level_actor_z(slot)
	add_child(body)
	if body.setup(look, bare):
		return body
	body.queue_free()
	return null


func _words(key: String) -> String:
	var words: Dictionary = _spec["words"][key]
	return str(words.get(Story.language, words["text"]))


func _add_prompt(key: String, offset: Vector2, when: Callable) -> void:
	var prompt := WorldPrompt.new()
	prompt.text = _words(key)
	prompt.offset = offset
	prompt.reach_check = when
	porter.actor.add_child(prompt)


# --- 位置 -------------------------------------------------------------------

func _part() -> Dictionary:
	return _spec["stretches"][stretch]


func _px(column: float) -> float:
	return (column + 0.5) * TILE


func _col(x: float) -> int:
	return int(floorf(x / TILE))


## 這一格現在是什麼：放下的鐵捲門、門閂、摺梯蓋過地圖。
func _cell(at: Vector2i) -> String:
	for block in _blocks:
		if at in block.cells and block.tile() != "":
			return block.tile()
	return _layout.cell(at.x, at.y)


func _fits(at: Vector2i) -> bool:
	if not _cell(at) in ["#", "="]:
		return false
	for i in range(1, HEADROOM + 1):
		if _cell(at - Vector2i(0, i)) == "#":
			return false
	return true


## 從一個站得住的地方往兩邊走得到的每一欄；一步上下一格是台階，三格以內撐傘飄過去。
func _spread(column: int, row: int) -> Dictionary:
	if not _fits(Vector2i(column, row)):
		return {}
	var lane := {column: row}
	for way: int in [-1, 1]:
		var at := Vector2i(column, row)
		while true:
			var next := Vector2i(-1, -1)
			for up: int in [0, -1, 1, -2, 2, -GLIDE_ROWS, GLIDE_ROWS]:
				if _fits(at + Vector2i(way, up)):
					next = at + Vector2i(way, up)
					break
			if next.x < 0:
				break
			lane[next.x] = next.y
			at = next
	return lane


func _lane_from(x: float, y: float) -> void:
	if porter == null or _layout == null:
		return
	var lane := _spread(_col(x), roundi(y / TILE))
	_lane = lane if not lane.is_empty() else {_col(x): roundi(y / TILE)}   # 東西剛好落在他身上：先站著不動


## 他腳下的地面。
func _ground() -> float:
	return _floor(_x())


## 他旁邊的地面：坡道上兩步之間就差半個人的腳，照他腳下的高度放會放進坡裡。
func _beside(off: float) -> Vector2:
	var x := _x() + off
	var y := _layout.floor_below(_col(x), int(_ground() / TILE) - 1)
	var ramp := _layout.slope_height(x, y)
	return Vector2(x, ramp if is_finite(ramp) else y)


func _floor(x: float) -> float:
	var y := float(_lane.get(_col(x), _lane.values()[0] if not _lane.is_empty() else roundi(porter.actor.position.y / TILE))) * TILE
	return minf(y, _layout.slope_height(x, y))   # 坡道上踩的是斜面，不是格子


func _lane_x(x: float) -> float:
	var columns: Array = _lane.keys()
	return x if columns.is_empty() else clampf(x, _px(float(columns.min())), _px(float(columns.max())))


## 放到一個地方；row 是地面那一列。
func _place(x: float, row: int, up := 0.0) -> void:
	_lane_from(x, row * TILE)
	porter.actor.position = Vector2(x, _floor(x) - up)
	porter.actor.ground_y = porter.actor.position.y


func _x() -> float:
	return porter.actor.position.x


func _on_his_floor() -> bool:
	return _lane.has(_col(player.global_position.x)) and absf(player.global_position.y - _floor(player.global_position.x)) < SAME_FLOOR


func _can_catch(at: float, width: float) -> bool:
	return _on_his_floor() and player.state == Player.State.NORMAL and absf(player.global_position.x - at) < width


func _toward_player() -> int:
	return 1 if player.global_position.x >= _x() else -1


func _look(side: int) -> void:
	_side = side
	porter.face(side)


## 走一步，回傳還有沒有在走。
func _walk(to: float, speed: float, delta: float) -> bool:
	var before := _x()
	porter.actor.position.x = move_toward(before, _lane_x(to), speed * delta)
	_glide(signf(to - before), speed, delta)
	var moving := not is_equal_approx(_x(), before)
	porter.walking(moving)
	if moving:
		_step_left -= absf(_x() - before)
		if _step_left <= 0.0:
			_step_left = 21.0
			Sfx.play(&"step_wet", -12.0)
	return moving


## 前面有矮的東西：先升到它的高度，過去之後再慢慢降下來。台階與坡照走。
func _glide(way: float, speed: float, delta: float) -> void:
	var at := porter.actor.position.y
	var ground := _ground()
	var ahead := _floor(_lane_x(_x() + way * GLIDE_AHEAD))
	var over := ahead < ground - TILE * 1.5
	var fast := speed > FLOAT_FROM
	var to := (minf(ground, ahead) if over else ground) - (FLOAT_UP if fast else 0.0)
	var floats := over or fast or ground - at > TILE * 0.75
	porter.actor.position.y = move_toward(at, to, (GLIDE_SPEED if floats else speed * 1.5) * delta)
	porter.actor.ground_y = maxf(porter.actor.position.y, ground)
	if floats and porter.stance == &"over":
		porter.take(&"float")
		Sfx.play(&"umbrella_glide", -6.0)
	elif not floats and porter.stance == &"float":
		porter.take(&"over")


func _set_phase(next: Phase) -> void:
	phase = next
	_time = 0.0


# --- 每一格 -----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or player.is_dead() or GameplayLock.is_locked():
		return
	_time += delta
	porter.muzzle_close = absf(player.global_position.x - _x()) < MUZZLE_REACH
	_safe = maxf(0.0, _safe - delta)
	_use_blocks(delta)
	_tick_smoke(delta)
	_tick_helpers(delta)
	_tick_slide(delta)
	_tick_steam(delta)
	_follow_her()
	_door_light.energy = move_toward(_door_light.energy, 0.0, delta * 1.2 * GLOW_ENERGY)
	_tick_doors()
	if _hushed > 0.0:
		_wait_in_the_dark(delta)
		return
	match phase:
		Phase.AWAY: _wait_for_her(delta)
		Phase.GLOW: _glow()
		Phase.ARRIVE: _arrive()
		Phase.STALK: _stalk(delta)
		Phase.TELL:
			if _time >= OPEN_ARMS and _can_catch(_x(), GRAB_WIDTH):
				_begin_carry()   # 自己跑進他張開的手裡
			elif _time >= OPEN_ARMS and _fleeing() and absf(player.global_position.x - _x()) > GRAB_REACH:
				_begin_stalk()   # 她已經跑開了：不站著等，收手接著追
			elif _time >= TELL_SECONDS and (_time >= TELL_MAX or absf(player.global_position.x - _x()) < TELL_REACH):
				_lunge()
		Phase.LUNGE: _reach_out()
		Phase.SLIP: _slip()
		Phase.MISS:
			if _time >= (MISS_PASSED if absf(player.global_position.x - _x()) > PASSED else MISS_SECONDS):
				_after_miss()
		Phase.SWING:
			_side = _toward_player()
			porter.face(_side)
			if _time >= SWING_SECONDS:
				_rope_tip = _x()
				Sfx.play(&"rope_throw")
				_set_phase(Phase.ROPE)
		Phase.ROPE: _throw_rope()
		Phase.PULL: _pull()
		Phase.SMOKE:
			if _time >= SWING_SECONDS:
				_release_smoke()
		Phase.CIRCLE: _circle(delta)
		Phase.CALL:
			if _time >= CALL_SECONDS:
				_after_miss()
		Phase.CARRY: _carry(delta)
		Phase.LOWER: _lower()
		Phase.ACT: _finish_act()
		Phase.LEAVE: _leave(delta)
		Phase.FADE: _fade(delta)
		Phase.FAREWELL: _farewell(delta)
	if phase in [Phase.GLOW, Phase.ARRIVE, Phase.STALK, Phase.TELL, Phase.LUNGE, Phase.MISS, Phase.SMOKE, Phase.CIRCLE, Phase.CALL, Phase.LEAVE] and _at_the_door():
		_begin_farewell()
	var draws := phase in [Phase.ARRIVE, Phase.SWING, Phase.ROPE, Phase.PULL]
	if draws or _drawn:
		queue_redraw()
	_drawn = draws


## 光漏出來的那扇門開一條縫，他要出來了就整扇打開，人走開就關上。
func _tick_doors() -> void:
	_door_halo.modulate = Color(DOOR_LIGHT, HALO * _door_light.energy / GLOW_ENERGY)
	for door in _doors:
		var here := absf(door.position.x - _door_light.position.x) < 60.0 and absf(door.position.y - 40.0 - _door_light.position.y) < 4.0
		door.glow = clampf(_door_light.energy / GLOW_ENERGY, 0.0, 1.0) if here else 0.0
		var out := here and porter.visible and porter.actor.position.distance_to(door.position) < 26.0 and porter.shown > 0.0
		door.goal = 1.0 if out else (HaulDoor.AJAR if door.glow > 0.15 else 0.0)


func _at_the_door() -> bool:
	var stretches: Array = _spec["stretches"]
	return stretch == stretches.size() - 1 and player.global_position.x >= _px(float(stretches[-1]["end"]))


func _vanish() -> void:
	porter.show_body(0.0)
	porter.show_lantern(0.0)
	porter.reachable(false)
	porter.visible = false
	_shade = 0.0


func _use_blocks(delta: float) -> void:
	for block in _blocks:
		block.shove(_x() if porter.visible and phase != Phase.FAREWELL else -INF)
	if phase in [Phase.CARRY, Phase.LOWER, Phase.FADE] or not Input.is_action_pressed(&"interact"):
		return
	for block in _blocks:
		if block.lift(player.global_position, delta):
			Sfx.play(&"shutter_slip", -2.0)
	if not Input.is_action_just_pressed(&"interact"):
		return
	for block in _blocks:
		if block.try_use(player.global_position):
			Sfx.play(&"shutter_fall" if block.kind == &"shutter" else &"rattle", -3.0)
			return


func _wait_for_her(delta: float) -> void:
	_rest -= delta
	if _at_the_door():
		_begin_farewell()
		return
	if maxf(_rest, _safe - GLOW_SECONDS) > 0.0:
		return
	var place := _next_exit()
	if place.is_empty():
		_rest = 0.1
	else:
		_begin_arrive(place)


## 段落看她站在哪裡；第一次跑進新的一段，他很快就跟上來。
func _follow_her() -> void:
	if phase in [Phase.CARRY, Phase.LOWER, Phase.ACT, Phase.FADE, Phase.FAREWELL, Phase.GONE]:
		return
	var stretches: Array = _spec["stretches"]
	var at := player.global_position.x / TILE
	for i in stretches.size():
		if at >= float(stretches[i]["from"]):
			stretch = i
	if stretch > _reached:
		_reached = stretch
		_rest = minf(_rest, 0.2)


## 下一次從哪裡出來：她剛經過的門。光亮的這一秒多她還在跑，所以算的是他走出來那時候她在哪。
func _next_exit() -> Dictionary:
	var column := player.global_position.x / TILE
	var then := column + player.velocity.x / TILE * EXIT_LEAD
	var row := roundi(player.global_position.y / TILE)
	var best := {}
	var least := INF
	for place: Dictionary in _part()["exits"]:
		var away := -EXIT_BEHIND if str(place["by"]) == "roof" else float(place["x"]) - then   # 從上面下來的跟著她落地
		if absf(away) < EXIT_NEAR or absf(away) > EXIT_FAR or _spread(int(place["x"]), int(place["row"])).is_empty():
			continue
		var score := absf(away + EXIT_BEHIND) + (12.0 if absi(int(place["row"]) - row) > 6 else 0.0) + (USED if place == _exit else 0.0)
		if score < least:
			least = score
			best = place
	return best


# --- 濕的斜坡與蒸氣 ---------------------------------------------------------

## 站在濕的斜坡上就往下滑：左右只能快一點慢一點，跳起來才離得開。
func _tick_slide(delta: float) -> void:
	if not player.is_on_floor() or player.state != Player.State.NORMAL or player.shouldered != 0:
		return
	var at := player.global_position.x / TILE
	for run: Array in _part().get("slides", []):
		if at < float(run[0]) or at > float(run[1]) + 1.0:
			continue
		player.slide_speed = SLIDE_SPEED
		_spray -= delta
		if _spray <= 0.0:
			_spray = SLIDE_SPRAY
			Fx.splash(player.global_position + Vector2(randf_range(-12.0, 4.0), 0.0))


## 洗衣間的蒸氣：各個管口輪流噴一陣，只遮視線，不傷人。
func _tick_steam(delta: float) -> void:
	var vents: Array = _part().get("steam", [])
	if vents.is_empty():
		return
	var before := _steam
	_steam += delta
	if floorf(before / 0.1) == floorf(_steam / 0.1):
		return
	for i in vents.size():
		var turn := fposmod(_steam + STEAM_EVERY * i / vents.size(), STEAM_EVERY)
		var at := Vector2(_px(float(vents[i][0])), float(vents[i][1]) * TILE)
		if turn < 0.1:
			Sfx.play(&"steam_burst", -16.0)
		if turn < STEAM_FOR:
			Fx.smoke(at, 2, 34.0, 1.5, 46.0, STEAM)


func _begin_arrive(place: Dictionary) -> void:
	_exit = place
	_move = str(place["move"])
	_tries = 0
	_lost = 0.0
	_from = Vector2(_px(float(place["x"])), float(place["row"]) * TILE)
	porter.visible = true
	porter.show_body(0.0)
	_place(_from.x, int(place["row"]))
	_look(_toward_player())
	_set_phase(Phase.GLOW)
	_frame(porter.actor)


## 鏡頭拉遠一點，把後面的他留在畫面裡；null＝回到平常。
func _frame(who: Node2D) -> void:
	var camera := get_viewport().get_camera_2d() as LevelCamera
	if camera != null:
		camera.chaser = who


## 光先到：從他要出來的那一側慢慢照過去，越來越亮。
func _glow() -> void:
	var out := minf(1.0, _time / GLOW_SECONDS)
	if str(_exit["by"]) == "roof":
		_from = _behind_her()
	_shine(_from.x - _side * 46.0 * (1.0 - out), _from.y, GLOW_ENERGY * smoothstep(0.0, 1.0, out))
	if out < 1.0:
		return
	match str(_exit["by"]):
		"roof":
			_place(_from.x, int(_exit["row"]), ROOF)
			porter.take(&"float", 0.0)
			porter.show_body(1.0)
			porter.show_lantern(1.0)
			_shade_at = _from
			Sfx.play(&"umbrella_glide")
		"door":
			porter.take(&"over", 0.0)
			Sfx.play(&"door_steel_open", -10.0)
		"fog":
			porter.take(&"over", 0.0)
	_set_phase(Phase.ARRIVE)


func _shine(x: float, floor_y: float, energy: float) -> void:
	_door_light.position = Vector2(x, floor_y - 40.0)
	_door_light.energy = energy


func _arrive() -> void:
	match str(_exit["by"]):
		"roof":
			var down := minf(1.0, _time / FLOAT_SECONDS)
			_from = _behind_her()
			porter.actor.position = _from + Vector2(sin(down * PI * 2.0) * 7.0, -ROOF * (1.0 - down) * (1.0 + down * 0.25))
			_shade = down
			porter.reachable(down > 0.3)
			if fmod(_time, 0.22) < 0.017:
				Fx.splash(_from + Vector2(randf_range(-22.0, 22.0), 0.0))
			if down < 1.0:
				return
			Sfx.play(&"land_wet", -8.0)
			_place(_from.x, roundi(_from.y / TILE))
			_land()
		"door":
			_door_light.energy = GLOW_ENERGY
			_step_out(_time - DOOR_SECONDS)
		"fog":
			porter.show_lantern(smoothstep(0.0, 0.5, _time))
			_step_out(_time - FOG_SECONDS)


## 從上面下來的時候一路跟著她：落在她後面 HOLD 的地方；那裡沒有地方站就停在上一個站得住的地方。
func _behind_her() -> Vector2:
	var x := player.global_position.x - HOLD
	var y := _layout.floor_below(_col(x), roundi(player.global_position.y / TILE) - GLIDE_ROWS - 1)
	if x < _px(float(_part()["entry"][0])) or not _fits(Vector2i(_col(x), roundi(y / TILE))):
		return _from
	var ramp := _layout.slope_height(x, y)
	return Vector2(x, ramp if is_finite(ramp) else y)


func _step_out(since: float) -> void:
	porter.show_body(clampf(since / STEP_OUT, 0.0, 1.0))
	if str(_exit["by"]) == "door":
		porter.show_lantern(porter.shown)
	if since >= STEP_OUT:
		_land()


func _land() -> void:
	_shade = 0.0
	porter.actor.position.y = _ground()
	porter.actor.ground_y = porter.actor.position.y
	porter.show_body(1.0)
	porter.reachable(true)
	match _move:
		"rope":
			_begin_swing()
		"smoke":
			porter.take(&"toss")
			_set_phase(Phase.SMOKE)
		_:
			_begin_stalk()


# --- 走近與撲 ---------------------------------------------------------------

func _begin_stalk() -> void:
	porter.take(&"over")
	_set_phase(Phase.STALK)


func _stalk(delta: float) -> void:
	var gap := player.global_position.x - _x()
	if _toward_player() != _side:
		_look(_toward_player())
	_lost = 0.0 if _on_his_floor() else _lost + delta
	if _lost > GIVE_UP or _time > STALK_SECONDS or absf(gap) > TOO_FAR:
		_begin_leave()
		return
	var fleeing := _fleeing()
	if _safe <= 0.0 and _on_his_floor() and absf(gap) < (TELL_REACH if fleeing else GRAB_FROM):
		porter.walking(false)
		porter.take(&"spread")
		Sfx.play(&"brush_cloth", -8.0)
		_set_phase(Phase.TELL)
		return
	var speed := STALK_SPEED
	if fleeing:
		speed = maxf(CHASE_SPEED, absf(player.velocity.x) * CATCH_UP) if absf(gap) > HOLD else CHASE_SPEED
	elif absf(gap) > GRAB_FROM:
		speed = CHASE_SPEED
	_walk(player.global_position.x if absf(gap) > 30.0 else _x(), speed, delta)


func _fleeing() -> bool:
	return signf(player.velocity.x) == signf(player.global_position.x - _x()) and absf(player.velocity.x) > 40.0


func _lunge() -> void:
	_look(_toward_player())   # 只是跑過去的話，他一轉身就抱得到
	_from.x = _x()
	porter.take(&"grab", 0.08)
	Fx.dust(porter.actor.position, 5, 70.0)
	Sfx.play(&"step_wet", -4.0)
	_set_phase(Phase.LUNGE)


func _reach_out() -> void:
	var out := minf(1.0, _time / LUNGE_SECONDS)
	porter.actor.position.x = _lane_x(_from.x + _side * GRAB_REACH * (1.0 - (1.0 - out) * (1.0 - out)))
	porter.actor.position.y = _ground()
	if _can_catch(_x() + _side * 8.0, GRAB_WIDTH):
		_begin_carry()
	elif out >= 1.0:
		_miss()


## 現在吹熄燈籠有沒有用：要看得到他；旁邊有捲門、竹竿可以動的時候，互動鍵先給它們。
func can_hush() -> bool:
	return porter != null and phase in CAN_HUSH and _hushed <= 0.0 and _hushed_in != stretch \
			and porter.visible and porter.shown > 0.5 and absf(player.global_position.x - _x()) < HUSH_REACH and not _blocks.any(func(block: HaulBlock) -> bool: return block.in_reach())


func hush(seconds: float) -> void:
	_hushed = seconds
	_hushed_in = stretch
	porter.walking(false)
	porter.take(&"over", 0.3)
	_set_phase(Phase.STALK)
	queue_redraw()   # 甩到一半的繩圈收掉


func is_hushed() -> bool:
	return _hushed > 0.0


func _wait_in_the_dark(delta: float) -> void:
	_hushed -= delta
	_time = 0.0
	_glide(0.0, STALK_SPEED, delta)   # 飄在半空的話先落地
	if _at_the_door():
		_hushed = 0.0
		_begin_farewell()


func _miss() -> void:
	_tries += 1
	porter.take(&"bent", 0.15)
	_set_phase(Phase.MISS)


func _after_miss() -> void:
	if not _called and _part().has("helpers"):
		_called = true
		porter.take(&"call")   # 哨子被拿走的話，手伸到嘴邊才發現沒有東西
		_set_phase(Phase.CALL)
		if whistle:
			Sfx.play(&"iron_whistle", 0.0)
			_helpers_due = true
	elif _tries >= TRIES or (_move == "rope" and not _on_his_floor()):   # 她爬上去了，繩子搆不到
		_begin_leave()
	elif _move == "rope":
		_begin_swing()
	else:
		_begin_stalk()


func _slip_aside(_info: DamageInfo) -> void:
	if not phase in CAN_SLIP:
		return
	_hushed = 0.0   # 打他就知道她在哪裡
	_look(_toward_player())
	_from.x = _x()
	porter.walking(false)
	porter.take(&"hook", 0.09)
	Sfx.play(&"brush_cloth", -6.0)
	_set_phase(Phase.SLIP)


func _slip() -> void:
	var before := _time - get_physics_process_delta_time()
	porter.actor.position.x = _lane_x(_from.x - _side * SLIP_STEP * smoothstep(0.0, 0.16, _time))
	porter.actor.position.y = _ground()
	if before < HOOK_AT_TIME and _time >= HOOK_AT_TIME:
		Sfx.play(&"umbrella_hit")
		Fx.sparks(player.global_position + Vector2(-_side * 12.0, -38.0), Color(0.9, 0.86, 0.76), 5, 120.0, 0.18)
		if player.state in [Player.State.NORMAL, Player.State.DASH]:
			player.stagger(PUSH_STAGGER)
			player.velocity = Vector2(PUSH.x * _side, PUSH.y)
	if _time >= SLIP_SECONDS:
		_begin_stalk()


# --- 繩圈 -------------------------------------------------------------------

## 甩一圈的聲音和畫面同步（_draw 裡的角速度）。
func _begin_swing() -> void:
	porter.take(&"swing")
	Sfx.play(&"rope_swing")
	_set_phase(Phase.SWING)


func _throw_rope() -> void:
	var out := minf(1.0, _time / ROPE_SECONDS)
	_rope_tip = _x() + _side * ROPE_REACH * sin(out * PI * 0.5)
	if player.is_on_floor() and _can_catch(_rope_tip, 13.0):
		player.set_avoidance_held(true)
		_from = player.global_position
		porter.take(&"pull", 0.1)
		Sfx.play(&"rope_catch")
		_set_phase(Phase.PULL)
	elif out >= 1.0:
		_miss()


func _pull() -> void:
	var out := minf(1.0, _time / PULL_SECONDS)
	player.global_position.x = lerpf(_from.x, _x() + _side * 14.0, out * out)
	_rope_tip = player.global_position.x
	if out >= 1.0:
		player.set_avoidance_held(false)
		_begin_carry()


# --- 煙與哨子 ---------------------------------------------------------------

func _release_smoke() -> void:
	_smoke_left = 4.2
	porter.reachable(false)
	Sfx.play(&"smoke_tin")
	_from.x = _x()
	_set_phase(Phase.CIRCLE)


func _tick_smoke(delta: float) -> void:
	if _smoke_left <= 0.0:
		return
	if fmod(_smoke_left, 0.09) < delta:
		var center := (player.global_position.x + _x()) * 0.5
		Fx.smoke(Vector2(center + randf_range(-95.0, 95.0), _ground() - randf_range(4.0, 50.0)), 3, 20.0, 1.9, 52.0, Color(0.3, 0.33, 0.37, 0.5))
		if phase == Phase.CIRCLE:   # 他走到哪裡，煙就濃在哪裡
			Fx.smoke(Vector2(_x() + randf_range(-16.0, 16.0), porter.actor.position.y - randf_range(6.0, 46.0)), 3, 8.0, 0.9, 40.0, Color(0.3, 0.33, 0.37, 0.75))
	_smoke_left -= delta


## 人在煙裡只剩一個暗影子，看得清楚的是他的燈籠，繞到她另一邊。
func _circle(delta: float) -> void:
	var out := minf(1.0, _time / CIRCLE_SECONDS)
	porter.show_body(maxf(IN_SMOKE if porter.has_lantern else NO_LANTERN_IN_SMOKE, maxf(1.0 - _time * 3.0, (out - 0.75) * 4.0)))
	var away := CIRCLE_SIDE
	# 站著等的話繞到她背後；一直往前跑的話，就在她前面等。
	var to := player.global_position.x - away
	if player.velocity.x > 60.0:
		to = player.global_position.x + away + player.velocity.x * (CIRCLE_SECONDS - _time + TELL_SECONDS)
	porter.actor.position.x = lerpf(_from.x, _lane_x(to), smoothstep(0.0, 1.0, out))
	porter.actor.position.y = move_toward(porter.actor.position.y, _ground(), STEP_DOWN * delta)
	porter.actor.ground_y = porter.actor.position.y
	porter.walking(out < 1.0)
	porter.face(_toward_player())
	if fmod(_time, 0.36) < 0.017:
		Sfx.play(&"step_wet", -9.0)
	if out < 1.0:
		return
	_look(_toward_player())
	porter.reachable(true)
	porter.walking(false)
	porter.take(&"spread")
	_set_phase(Phase.TELL)


func _call_helpers() -> void:
	while _helpers.size() < 2:
		var body := _person(6 + _helpers.size(), str(_spec["helper_rig"]))
		if body == null:
			return
		body.plain = true
		body.reachable(false)
		body.take(&"empty", 0.0)
		body.show_body(0.0)
		body.actor.position = _helper_door.position
		_helpers.append(body)
	_helpers_time = 0.0
	Sfx.play(&"door_steel_open", -4.0)


## 灰衣人的兩個同伴從後門走出來，張著手擋在路上，跟著她左右挪；從頭上過去就好，撞上去會被推回來。站夠了就走回門裡。
func _tick_helpers(delta: float) -> void:
	if _helpers_due and absf(player.global_position.x - _helper_door.position.x) < HELPERS_SEEN:
		_helpers_due = false
		_call_helpers()
	if _helpers_time < 0.0:
		return
	_helpers_time += delta
	# 攔不到了（老鬼不追了）就不站在原地，直接回去。
	var away := _helpers_time > HELPERS_STAY or phase == Phase.FAREWELL
	var inside := 0
	for i in _helpers.size():
		var body := _helpers[i]
		var at := body.actor.position
		var here := player.global_position.x
		var goal := _px(float(_helper_stand[i]))
		if away:
			goal = _helper_door.position.x
		else:
			goal += clampf(here - goal, -HELPER_SHIFT, HELPER_SHIFT)
		var out := _helpers_time > 0.35 + 0.8 * i
		var moving := out and absf(goal - at.x) > (1.0 if away else 5.0) or body.actor.pose == &"walk" and absf(goal - at.x) > 1.0
		if moving:
			body.actor.position.x = move_toward(at.x, goal, HELPER_PACE * delta)
			body.face(signi(int(goal - at.x)) if away or absf(goal - at.x) > HELPER_SHIFT * 2.0 else signi(int(here - at.x)))
		elif not away:
			body.face(signi(int(here - at.x)))
		var arms: StringName = &"empty"
		if not away and out and absf(goal - at.x) < 26.0 and absf(here - at.x) < HELPER_REACH:
			arms = &"block" if int(_helpers_time / HELPER_ARMS + 0.5 * i) % 2 == 0 else &"wave_off"
		if body.stance != arms:
			body.take(arms, 0.35)
		body.walking(moving)
		var gone := away and not moving
		body.show_body(move_toward(body.shown, 0.0 if gone or not out else 1.0, delta * 3.0))
		body.visible = body.shown > 0.0
		inside += int(gone and not body.visible)
		if out and body.shown > 0.8 and player.global_position.distance_to(body.actor.position) < 13.0:
			player.velocity.x = -190.0 if here < at.x else 190.0
	_helper_door.goal = 0.0 if inside == _helpers.size() or _helpers_time > 2.4 and not away else 1.0
	if inside == _helpers.size():
		_helpers_time = -1.0


# --- 扛著走 -----------------------------------------------------------------

func _begin_carry() -> void:
	_smoke_left = 0.0   # 抱起來之後不再冒煙：放下那一刻要看得清楚
	_taps = 0
	_hold = 0.0
	_to_door = carried + 1 >= int(_spec["catches"])
	_side = 1 if _goal().x > _x() else -1
	porter.reachable(false)
	porter.face(_side)
	porter.take(&"carry", 0.15)
	player.velocity = Vector2.ZERO
	player.shouldered = _side
	player.z_index = WorldLayers.level_actor_z(4)   # 她在他另一側的肩上：他的手臂和頭在她前面
	Sfx.play(&"haul_lift")
	_set_phase(Phase.CARRY)


## 最後一次放她下來時，她口袋裡的鑰匙掉在兩個人中間；他蹲下來把它推回她腳邊。
func _drop_from_her() -> void:
	_dropped.position = Vector2(_x() + _side * DROPPED_X, porter.shoulder().y + 8.0)
	_dropped.show()
	var fall := create_tween()
	fall.tween_property(_dropped, "position:y", _ground() - 2.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_callback(func() -> void: Sfx.play(&"key_drop"))


func _seat() -> Vector2:
	return porter.shoulder() + HIP


func _carry(delta: float) -> void:
	player.global_position = player.global_position.lerp(_seat(), minf(1.0, _time / 0.25))
	player.shouldered = _side
	if _to_door:
		_carry_on(delta)
		return
	if Input.is_action_just_pressed(&"interact"):
		_taps += 1
	_hold = _hold + delta if Input.is_action_pressed(&"interact") else 0.0
	if _taps >= BREAK_FREE_TAPS or _hold >= BREAK_FREE_HOLD:
		_break_free()
		return
	if whistle and Input.is_action_just_pressed(&"melee"):
		whistle = false
		Sfx.play(&"whistle_snatch")
	_carry_on(delta)


## 往要放下她的地方走：又近又走得到就一路走過去，不然走幾步就轉暗。
func _carry_on(delta: float) -> void:
	var goal := _goal()
	var walks := _reaches(goal)
	var moving := _walk(goal.x if walks else _x() + _side * 60.0, CARRY_SPEED, delta)
	if walks:
		if not moving:
			_begin_lower()
	elif not moving or _time >= CARRY_MAX:
		_set_phase(Phase.FADE)


## 放下她的地方：這一段的開頭；被抓滿 catches 次是地下室門口。
func _goal() -> Vector2:
	if _to_door:
		return Vector2(_px(float(_spec["door"])) - 20.0, _layout.floor_below(int(_spec["door"]), int(_last()["entry"][1])))
	return Vector2(_px(float(_part()["entry"][0])), float(_part()["entry"][1]) * TILE)


func _reaches(goal: Vector2) -> bool:
	return absf(goal.x - _x()) < NEAR_DOOR and is_equal_approx(float(_lane.get(_col(goal.x), -1)) * TILE, goal.y)


func _last() -> Dictionary:
	return (_spec["stretches"] as Array)[-1]


func _off_shoulder() -> void:
	_curtain.color.a = 0.0
	player.shouldered = 0
	player.being_lowered = false
	player.z_index = WorldLayers.PLAYER_Z


func _break_free() -> void:
	_off_shoulder()
	player.teleport_to(Vector2(_x() - _side * 12.0, _ground() - 26.0))
	player.velocity = Vector2(-_side * 130.0, -150.0)
	Sfx.play(&"brush_cloth", -2.0)
	_tries = TRIES   # 掙脫之後他就退開，不在原地再撲一次
	_safe = SAFE_SECONDS
	porter.walking(false)
	porter.reachable(true)
	porter.take(&"bent", 0.12)
	_set_phase(Phase.MISS)


func _begin_lower() -> void:
	porter.walking(false)
	porter.take(&"tend", 0.25)
	_from = player.global_position
	_off_shoulder()
	player.set_avoidance_held(true)
	player.being_lowered = true
	_act = 2 if _to_door else carried % 2
	if _act == 2:
		_drop_from_her()
	carried += 1
	_mend()
	_set_phase(Phase.LOWER)


## 從這一段的開頭重來：動過的東西全部復原，掉下去的鐵皮棚也補回來。
func _mend() -> void:
	_hushed_in = -1
	for block in _blocks:
		if block.id in (_part()["blocks"] as Array).map(func(thing: Dictionary) -> String: return thing["id"]):
			block.mend()
	for walkway: CrumblingWalkway in get_tree().get_nodes_in_group(CrumblingWalkway.GROUP):
		walkway.mend()


func _set_down_x() -> float:
	return KNEEL_X if _act == 2 else SET_DOWN_X


func _lower() -> void:
	var out := smoothstep(0.0, 1.0, minf(1.0, _time / LOWER_SECONDS))
	player.global_position = _from.lerp(_beside(_side * _set_down_x()), out)
	if out < 1.0:
		return
	player.being_lowered = false
	player.teleport_to(player.global_position)
	(player._visual as PlayerVisual).notify_land(SET_DOWN_IMPACT)   # 膝蓋彎一下才站直
	Sfx.play(&"haul_set_down")
	porter.take(ACTS[_act][0], 0.3)
	_set_phase(Phase.ACT)


func _finish_act() -> void:
	if _act == 2 and _time > 0.7 and not _handed_back:
		_handed_back = true
		create_tween().tween_property(_dropped, "position:x", _x() + _side * _set_down_x(), 0.3).set_trans(Tween.TRANS_SINE)
		Sfx.play(&"key_set")
	if _time >= ACT_HOLDS_HER and _safe <= 0.0:
		player.set_avoidance_held(false)
		_safe = SAFE_SECONDS
	if _time >= float(ACTS[_act][1]):
		if _to_door:
			_retire(true)
			_begin_farewell(true)
		else:
			_begin_leave()


func _fade(delta: float) -> void:
	var out := _time / FADE_SECONDS
	_curtain.color.a = clampf(out if out < 1.0 else 2.4 - out, 0.0, 1.0)
	var goal := _goal()
	if out >= 1.0 and not _reaches(goal):
		stretch = (_spec["stretches"] as Array).size() - 1 if _to_door else stretch
		_place(goal.x - _side * 60.0, roundi(goal.y / TILE))
		if not _reaches(goal):   # 入口旁邊沒有六十像素的平地
			_place(goal.x, roundi(goal.y / TILE))
		player.teleport_to(_seat())
	_walk(goal.x if _reaches(goal) else _x() + _side * 60.0, CARRY_SPEED, delta)
	player.global_position = _seat()
	if out >= 2.4:
		_curtain.color.a = 0.0
		_begin_lower()


# --- 退開 -----------------------------------------------------

func _begin_leave() -> void:
	porter.reachable(false)
	_look(-_toward_player())
	porter.take(&"over")
	_act = -1
	_set_phase(Phase.LEAVE)


func _leave(delta: float) -> void:
	_walk(_x() + _side * 60.0, 42.0, delta)
	porter.show_body(1.0 - _time / LEAVE_SECONDS)
	porter.show_lantern(porter.shown)
	if _time >= LEAVE_SECONDS:
		_vanish()
		_rest = float(_part()["detour"]) - GLOW_SECONDS
		_set_phase(Phase.AWAY)


# --- 道別 -------------------------------------------------------------------

## 她到了：他把外套鋪在木箱上（自己跑到的話，他已經彎著腰在鋪），鋪好收起傘，走進鐵門，門在他身後關上，不再回來。
func _begin_farewell(here := false) -> void:
	_frame(null)
	_retire(here)
	_brought = here
	if here:
		porter.take(&"over")
	else:
		_place(_px(float(_spec["coat"])), roundi(_layout.floor_below(int(_spec["coat"]), int(_last()["entry"][1])) / TILE))
		porter.visible = true
		porter.wear_coat(false)
		porter.show_body(0.0)
		_look(-1)
		porter.take(&"lay", 0.0)
		porter.show_lantern(1.0)
	_set_phase(Phase.FAREWELL)


func _farewell(delta: float) -> void:
	if not _coat_prop.visible:
		_lay_it_down(delta)
	elif _time >= FAREWELL_SECONDS:
		_go_in(delta)


func _lay_it_down(delta: float) -> void:
	porter.show_body(1.0 if _brought else minf(1.0, _time / 0.3))
	if porter.stance != &"lay":
		if _walk(_px(float(_spec["coat"])), 46.0, delta):
			_time = 0.0
			return
		porter.take(&"lay", 0.3)
	if _time >= LAY_SECONDS:
		_lay_coat()
		porter.take(&"over", 0.3)


func _go_in(delta: float) -> void:
	var door: Portal = (get_parent() as Level)._portals.get(StringName(str(_spec["way_out"])))
	var to := door.global_position.x if door != null else _px(float(_spec["door"]))
	if absf(to - _x()) > 2.0:   # 到了門口就保持原來的方向走進去
		_look(1 if to > _x() else -1)
	if door != null and absf(to - _x()) < DOOR_FROM and not door.is_door_open():
		porter.take(&"stand", 0.3)   # 傘收起來才過得了門
		door.open_door()
	if _walk(to, 46.0, delta):
		return
	_climb += delta / CLIMB_SECONDS
	porter.walking(true)
	porter.scale = Vector2.ONE * lerpf(1.0, CLIMB_SIZE, _climb)   # 門裡的樓梯往裡面去：越走越小、越暗
	porter.position = porter.actor.position * (1.0 - porter.scale.x) + Vector2(0.0, -CLIMB_RISE * _climb)
	if _climb > 0.6 and door != null:
		door.close_door()
	porter.show_body(1.0 - smoothstep(0.35, 1.0, _climb))
	porter.show_lantern(porter.shown)
	if _climb >= 1.0:
		_vanish()
		_set_phase(Phase.GONE)
		_coat.set_local_available(true)
		set_physics_process(false)


func _lay_coat() -> void:
	if not _coat_prop.visible:
		Sfx.play(&"brush_cloth", -2.0)
	porter.wear_coat(false)
	_coat_prop.modulate = LAID_COAT_TINT
	_coat_prop.show()


func _retire(delivered: bool) -> void:
	if delivered:
		GameState.set_flag(StringName(str(_spec["delivered"])))


# --- 影子與繩子 -------------------------------------------------------------

func _draw() -> void:
	if _shade > 0.0 and phase == Phase.ARRIVE:
		var wide := lerpf(26.0, 64.0, _shade)
		draw_texture_rect(LightKit.soft_texture(), Rect2(_shade_at.x - wide * 0.5, _shade_at.y - 4.0, wide, 9.0), false, Color(0, 0, 0, 0.75 * _shade))
	if phase not in [Phase.SWING, Phase.ROPE, Phase.PULL]:
		return
	var hand := porter.actor.position + porter.actor.hand_contact_local(&"front")
	var tip := Vector2(_rope_tip, _floor(_rope_tip) - 2.0)
	var loop := Vector2(12.0, 3.0)
	if phase == Phase.SWING:
		tip = hand + Vector2(cos(_time * 15.0) * 15.0, -13.0 + sin(_time * 15.0) * 3.0)
		loop = Vector2(10.0, 3.6)
	var line := PackedVector2Array()
	for i in 13:
		var t := i / 12.0
		line.append(hand.lerp(tip, t) + Vector2(0, sin(t * PI) * (2.0 if phase == Phase.PULL else 9.0)))
	var near := 1.0 if hand.x > tip.x else -1.0   # 繩結朝著他的手
	line[-1] = tip + loop * Vector2(0.86 * near, 0.1)
	draw_polyline(line, ROPE_SHADE, 1.8, true)
	draw_polyline(line, ROPE_COLOR, 0.9, true)
	if _loop != null:
		draw_set_transform(tip, 0.0, Vector2(near, 1.0))
		draw_texture_rect(_loop, Rect2(-loop, loop * 2.0), false)


# --- 存檔 -------------------------------------------------------------------

func state_key() -> String:
	return str(_spec["id"])


func capture_state() -> Variant:
	if porter == null or phase == Phase.GONE:
		return {"done": true}
	return {"done": phase == Phase.FAREWELL, "carried": carried, "whistle": whistle}


func restore_state(value: Variant) -> void:
	if porter == null or not value is Dictionary:
		return
	if value.get("done", false):
		_retire(false)
		_lay_coat()
		_set_phase(Phase.GONE)
		_coat.set_local_available(true)
		set_physics_process(false)
		return
	carried = clampi(int(value.get("carried", 0)), 0, int(_spec["catches"]) - 1)
	whistle = bool(value.get("whistle", true))
