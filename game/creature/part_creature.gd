class_name PartCreature
extends Node2D
## 零件式生物（NE-99、NE-100）：一組貼圖零件（掛在父零件的關節上）加上資料驅動的程序動畫，給機械類與動物類的非人形敵人用。
## 資料在 art/creatures/<id>.json：
##   dir / texture_scale   零件圖資料夾與貼圖縮放（預設 0.25：貼圖 4 像素＝世界 1 像素）
##   hit_flash_brightness   受擊時的亮度倍率，範圍 1.0 至 1.45，預設 1.45。
##   parts[]               name、file、pivot（關節在貼圖上的像素位置）、pos（相對父零件關節的世界像素）、parent、z、rot、tint、glow（自己發光，不受場景的光；亮度用 tint）、
##                         aim（跟著瞄準方向轉，倍率）、recoil（開火時往後退的位移 [x, y]）、muzzle（零件座標的槍口 [x, y]）、
##                         eye（鏡頭或眼睛在貼圖上的像素位置，發現與出手前在這裡反光）
##   繞身體長軸翻滾（NE-659，翻身用；呼叫端每格給 roll 與 roll_twist）：
##     turn、turn_frames   這個零件滾一圈的連續圖（橫排），0 度用 file 那張
##     side、reach         長在身體近側（1）或遠側（-1）、離長軸多少世界像素：腿會從下面繞到上面，前後也跟著換；兩個都沒有的（尾巴）照角度翻面
##     whole{file、pivot、pos}  翻過來時改用的完整圖：遠側的腿平常只畫露出來的一截，翻身後根部會露出斷口
##     lead                扭腰：這個零件比身體早轉多少（乘 roll_twist；負的較晚）
##   states{}              每個狀態有 channels[]（part、prop＝rot／x／y／sx／sy、base、amp、freq、phase、abs）與 root{bob_amp、bob_freq、tilt}
##   channels 的 vfreq     頻率隨速度增加：實際頻率 = freq + vfreq × 速度比例（速度 ÷ gait.full_speed，上限 1.5），拍翼隨飛行速度加快用
##   gait{}                腳的步態：stride（一個週期走多遠）、hop（身體起伏）、legs[]（part、phase、swing、lift）
##   turn{}                轉身（NE-659）：time 幾秒轉完、lean 煞住再起步時機身往後傾多少（弧度）、narrow 轉到一半剩多寬（0～1，圓的東西接近 1）、
##                         parts{名稱: [從哪裡開始, 到哪裡轉完, 剩多寬, 是不是圓管]}（0～1 是整個轉身）：頭和鏡頭先轉、尾巴後甩；沒列的跟著身體。沒有這段的瞬間翻面
##   wreck{}               失去動力之後怎麼垂、怎麼倒（NE-659），欄位說明在 CreatureWreck 與 EnemyWreck；沒有的照舊
## 切換狀態時各通道的參數（基準、幅度、頻率）平滑過渡，波形的相位連續，不會跳。資料有錯（缺貼圖、找不到父零件、通道指向不存在的零件）時
## 記錄具體位置並略過那一項，不會崩潰；整份資料不可用時 setup 回傳 false，呼叫端改用程式繪製。

const PATH := "res://art/creatures/%s.json"
const BLEND_SPEED := 8.0
## 有關鍵影格的通道跟上關鍵曲線的速度（每秒）：很快，只用來吃掉進入狀態那一格的跳動。
const KEY_FOLLOW := 12.0
const DEFAULT_TEXTURE_SCALE := 0.25
const FLASH_TIME := 0.06
const FLASH_BRIGHTNESS := 1.45
const RECOIL_RECOVERY := 8.0
const GAIT_THRESHOLD := 6.0
const PROPS: Array[String] = ["rot", "x", "y", "sx", "sy"]
const TURN_BODY := Vector2(0.3, 1.0)  # 身體在整個轉身的哪一段轉
const LIGHT_SHADER := preload("res://art/shaders/character_light.gdshader")

var creature_id := ""
var state: StringName = &"idle"
var state_time := 0.0

## 繞長軸翻滾的角度：0＝腳朝下、PI＝肚子朝上；roll_twist 是頭尾錯開多少。
var roll := 0.0
var roll_twist := 0.0
const WHOLE_UP := 0.6  # 腳朝下的程度低於這個就換成完整的腿
const LIMB_SPREAD := 0.8  # 肚皮朝著鏡頭時，兩側的腿往上下張開多少
const EDGE_ON := 0.3  # 側面轉到只剩邊緣時至少留多厚

var _root: Node2D
var _parts: Array[Dictionary] = []
var _by_name: Dictionary = {}
var _states: Dictionary = {}
var _channels: Dictionary = {}
var _gait: Dictionary = {}
var _time := 0.0
var _gait_phase := 0.0
var _speed_ratio := 0.0
var _speed_all := 0.0
var _aim := 0.0
var _recoil := 0.0
var _flash_left := 0.0
## 站在某種光旁邊時一直亮著的輪廓（水面反光）；受擊的一閃蓋過它，閃完回到這個值。
var _rim_rest := Vector3.ZERO
var _rim_on := false
var _flash_brightness := FLASH_BRIGHTNESS
var _active_flash_brightness := 1.0
var _wear := Color.WHITE
## All caches belong to this instance. Default 0 never binds a material or tint.
var _light_material: ShaderMaterial
var _lighting_fill := 0.0
var _lighting_cap := 0.0
var _lighting_pending := false
var _source_materials: Array[Material] = []
var _source_tints := PackedColorArray()
var _lighting_tints := PackedColorArray()
var _lighting_claimed := PackedByteArray()
## 資料 light_cap_scale：單盞光亮度上限再乘這個倍率（白色裝甲用，免得幾盞光疊起來整片洗白）；1＝和其他敵人一樣。
var _light_cap_scale := 1.0
## 照在它身上的特效光要乘的倍率：白色裝甲會跟著閃光洗白，比單盞光上限再收一半多。
var effect_light_scale: float:
	get:
		return _light_cap_scale * _light_cap_scale
var _eye_sprite: Sprite2D
var _eye := Vector2.INF
var _root_params := {"bob_amp": 0.0, "bob_freq": 1.5, "tilt": 0.0}
var _root_target := {"bob_amp": 0.0, "bob_freq": 1.5, "tilt": 0.0}
var _bob_phase := 0.0
var _shown := PackedStringArray()  # 目前狀態只顯示這些零件；空 = 全部顯示
var _hidden: Dictionary[String, bool] = {}  # 遊戲中被拿掉的零件（例如頭目打壞的砲塔），任何狀態都不顯示
var _tilt := 0.0
## 外部加上的整體變換（受擊的踉蹌、震動、傾斜等）：疊在狀態動畫上。
var extra_position := Vector2.ZERO
var extra_rotation := 0.0
var extra_scale := Vector2.ONE
## 四足動作層（NE-532）：定義檔有 motion 段才有；脊椎、腳踩實地、步態、彈簧與轉身都在這裡。
var _motion: CreatureMotion
## 定義檔的 wreck 段；wreck 有值之後身體交給它，不再演動作。
var wreck_spec: Dictionary = {}
var _turn_spec: Dictionary = {}
var _turn_parts: Array[Dictionary] = []
var _turn_face := 0
var _bent := false  # 有零件正被轉身壓窄
var _turned := 1.0  # 轉到哪裡：0＝剛開始、1＝轉完
var wreck: CreatureWreck


## 建立零件。回傳 false 代表資料無法使用（已記錄原因）。
func setup(id: String) -> bool:
	creature_id = id
	var path := PATH % id
	var data := RigLibrary.load_json(path)
	if data.is_empty():
		return false
	var brightness: Variant = data.get("hit_flash_brightness", FLASH_BRIGHTNESS)
	_flash_brightness = FLASH_BRIGHTNESS
	if (brightness is float or brightness is int) and is_finite(float(brightness)) and float(brightness) >= 1.0 and float(brightness) <= FLASH_BRIGHTNESS:
		_flash_brightness = float(brightness)
	else:
		RigLibrary.report_once(path + "/hit_flash_brightness", "[PartCreature] %s/hit_flash_brightness 需為 1.0 至 %.2f，採用預設值。" % [path, FLASH_BRIGHTNESS])
	var dir := str(data.get("dir", "res://art/creatures/%s/" % id))
	var texture_scale := float(data.get("texture_scale", DEFAULT_TEXTURE_SCALE))
	_root = Node2D.new()
	_root.name = "Root"
	add_child(_root)
	var parts: Variant = data.get("parts", [])
	if typeof(parts) != TYPE_ARRAY or (parts as Array).is_empty():
		RigLibrary.report_once("part_creature_parts:" + id, "[PartCreature] %s 沒有 parts" % (PATH % id))
		return false
	for entry: Variant in parts:
		if typeof(entry) == TYPE_DICTIONARY:
			_add_part(entry as Dictionary, dir, texture_scale)
	if _parts.is_empty():
		return false
	var cap_scale: Variant = data.get("light_cap_scale", 1.0)
	_light_cap_scale = clampf(float(cap_scale), 0.2, 1.0) if (cap_scale is float or cap_scale is int) and is_finite(float(cap_scale)) else 1.0
	if not is_equal_approx(_light_cap_scale, float(cap_scale) if (cap_scale is float or cap_scale is int) else 1.0):
		RigLibrary.report_once(path + "/light_cap_scale", "[PartCreature] %s/light_cap_scale 需為 0.2 至 1.0，已夾到 %.2f。" % [path, _light_cap_scale])
	var motion_config: Variant = data.get("motion", {})
	if motion_config is Dictionary and not (motion_config as Dictionary).is_empty():
		_motion = CreatureMotion.create(self, motion_config as Dictionary, path)
	_states = data.get("states", {})
	_gait = data.get("gait", {})
	wreck_spec = data.get("wreck", {})
	_read_turn(data.get("turn", {}), path)
	for part_name: String in wreck_spec.get("parts", {}):
		if not _by_name.has(part_name):
			RigLibrary.report_once("part_creature_wreck:%s:%s" % [creature_id, part_name], "[PartCreature] %s 的 wreck 指向不存在的零件「%s」" % [path, part_name])
	_collect_channels()
	_apply_state_targets()
	for channel: Dictionary in _channels.values():
		channel["base"] = channel["t_base"]
		channel["amp"] = channel["t_amp"]
		channel["freq"] = channel["t_freq"]
	return true


func _add_part(entry: Dictionary, dir: String, texture_scale: float) -> void:
	var part_name := str(entry.get("name", ""))
	if part_name.is_empty() or _by_name.has(part_name):
		RigLibrary.report_once("part_creature_name:%s:%s" % [creature_id, part_name], "[PartCreature] %s 的零件名稱空白或重複：「%s」" % [PATH % creature_id, part_name])
		return
	var file := str(entry.get("file", ""))
	var path := dir.path_join(file)
	if not ResourceLoader.exists(path):
		RigLibrary.report_once("part_creature_tex:" + path, "[PartCreature] %s 的零件「%s」找不到貼圖：%s" % [PATH % creature_id, part_name, path])
		return
	var parent_name := str(entry.get("parent", ""))
	var parent_node: Node2D = _root
	if not parent_name.is_empty():
		if not _by_name.has(parent_name):
			RigLibrary.report_once("part_creature_parent:%s:%s" % [creature_id, part_name], "[PartCreature] %s 的零件「%s」找不到父零件「%s」（父零件要先定義）" % [PATH % creature_id, part_name, parent_name])
			return
		parent_node = _parts[int(_by_name[parent_name])]["joint"]
	var joint := Node2D.new()
	joint.name = part_name
	joint.position = RigLibrary.vec2(entry.get("pos"))
	joint.rotation = float(entry.get("rot", 0.0))
	joint.z_index = int(entry.get("z", 0))
	parent_node.add_child(joint)
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.texture = LitTextures.load_texture(path, Vector2i(16, 16))
	sprite.offset = -RigLibrary.vec2(entry.get("pivot"))
	sprite.scale = Vector2.ONE * texture_scale
	var tint := float(entry.get("tint", 1.0))
	sprite.self_modulate = Color(tint, tint, tint, 1.0)
	if bool(entry.get("glow", false)):
		sprite.material = LightKit.emissive_material()
	_source_materials.append(sprite.material)
	_source_tints.append(sprite.self_modulate)
	_lighting_tints.append(sprite.self_modulate)
	_lighting_claimed.append(0)
	joint.add_child(sprite)
	var turn: Texture2D = null
	if entry.has("turn"):
		var turn_path := dir.path_join(str(entry["turn"]))
		if ResourceLoader.exists(turn_path):
			turn = LitTextures.load_texture(turn_path)
		else:
			RigLibrary.report_once("part_creature_turn:" + turn_path, "[PartCreature] 找不到翻滾的連續圖 %s，這個零件照角度翻面" % turn_path)
	var whole: Dictionary = entry.get("whole", {})
	var whole_texture: Texture2D = null
	if not whole.is_empty():
		var whole_path := dir.path_join(str(whole.get("file", "")))
		if ResourceLoader.exists(whole_path):
			whole_texture = LitTextures.load_texture(whole_path, Vector2i(16, 16))
		else:
			RigLibrary.report_once("part_creature_whole:" + whole_path, "[PartCreature] 找不到翻身時的完整圖 %s，沿用原本那張" % whole_path)
	if entry.has("eye"):
		_eye_sprite = sprite
		_eye = RigLibrary.vec2(entry["eye"])
	var recoil: Variant = entry.get("recoil", [0.0, 0.0])
	_by_name[part_name] = _parts.size()
	_parts.append({
		"name": part_name, "joint": joint, "sprite": sprite, "glow": bool(entry.get("glow", false)),
		"rest_pos": joint.position, "rest_rot": joint.rotation,
		"aim": float(entry.get("aim", 0.0)),
		"recoil": Vector2(float(recoil[0]), float(recoil[1])) if typeof(recoil) == TYPE_ARRAY and (recoil as Array).size() >= 2 else Vector2.ZERO,
		"muzzle": RigLibrary.vec2(entry.get("muzzle"), Vector2.ZERO) if entry.has("muzzle") else Vector2.INF,
		"pos": Vector2.ZERO, "rot": 0.0, "scale": Vector2.ONE,
		"whole": whole_texture, "whole_offset": -RigLibrary.vec2(whole.get("pivot")), "whole_pos": RigLibrary.vec2(whole.get("pos")), "still_offset": sprite.offset, "still_scale": sprite.scale,
		"still": sprite.texture, "turn": turn, "turn_frames": maxi(1, int(entry.get("turn_frames", 1))),
		"side": float(entry.get("side", 0.0)), "reach": float(entry.get("reach", 0.0)), "lead": float(entry.get("lead", 0.0)), "z": joint.z_index,
	})


## Optional area lighting. Keep alpha, normals, parent flash/wear and foreign
## emission/dissolve materials intact. One cached material, no per-frame arrays.
func set_lighting(fill: float, cap: float) -> void:
	var requested := clampf(fill, 1.0, LightKit.CHARACTER_FILL_MAX) if is_finite(fill) and is_finite(cap) and fill > 0.0 else 0.0
	if requested == 0.0 and _lighting_fill == 0.0 and not _lighting_pending:
		return
	if requested > 0.0:
		var bound := clampf(cap * _light_cap_scale, 0.05, 4.0)
		if _light_material == null:
			_light_material = ShaderMaterial.new()
			_light_material.shader = LIGHT_SHADER
		if not is_equal_approx(requested, _lighting_fill):
			_light_material.set_shader_parameter("fill", requested)
		if not is_equal_approx(bound, _lighting_cap):
			_light_material.set_shader_parameter("light_cap", bound)
		_lighting_cap = bound
	_lighting_pending = false
	for i in _parts.size():
		var sprite: CanvasItem = _parts[i]["sprite"]  # Sprite2D，或四足動作層換上的身體網格（Polygon2D）
		# An existing custom material, or an active foreign effect, owns its
		# entire appearance. Recheck cheap bindings so its eventual release is
		# noticed even when the area's fill/cap have not changed.
		var original: Material = _source_materials[i]
		if original != null or sprite.use_parent_material or (sprite.material != original and sprite.material != _light_material):
			_lighting_pending = _lighting_pending or _lighting_claimed[i] != 0
			continue
		if requested > 0.0:
			if _lighting_claimed[i] == 0:
				_source_tints[i] = sprite.self_modulate
			var tint: Color = _source_tints[i]
			var lit := Color(tint.r * requested, tint.g * requested, tint.b * requested, tint.a)
			if sprite.material != _light_material: sprite.material = _light_material
			if sprite.self_modulate != lit: sprite.self_modulate = lit
			_lighting_tints[i] = lit
			_lighting_claimed[i] = 1
		elif _lighting_claimed[i] != 0:
			if sprite.material == _light_material: sprite.material = original
			# A foreign effect may also own a transient tint; do not erase it.
			if sprite.self_modulate == _lighting_tints[i]: sprite.self_modulate = _source_tints[i]
			_lighting_claimed[i] = 0
	_lighting_fill = requested


## 所有狀態用到的通道（零件＋屬性）合成一份表；每個通道各自有目前參數、目標參數與相位。
func _collect_channels() -> void:
	for state_name: String in _states.keys():
		var def: Variant = _states[state_name]
		if typeof(def) != TYPE_DICTIONARY:
			continue
		for channel: Variant in (def as Dictionary).get("channels", []):
			if typeof(channel) != TYPE_DICTIONARY:
				continue
			var c := channel as Dictionary
			var key := _channel_key(c)
			if key.is_empty() or _channels.has(key):
				continue
			var part_name := str(c.get("part", ""))
			if _motion != null and _motion.virtual.has(part_name):
				_channels[key] = {
					"part": -1, "virtual": part_name, "prop": str(c.get("prop", "")), "abs": false,
					"base": 0.0, "amp": 0.0, "freq": float(c.get("freq", 1.0)), "phase": 0.0, "offset": float(c.get("phase", 0.0)),
					"t_base": 0.0, "t_amp": 0.0, "t_freq": float(c.get("freq", 1.0)), "vfreq": 0.0, "t_vfreq": 0.0,
				}
				continue
			if not _by_name.has(part_name):
				RigLibrary.report_once("part_creature_channel:%s:%s" % [creature_id, part_name], "[PartCreature] %s 的狀態「%s」有通道指向不存在的零件「%s」" % [PATH % creature_id, state_name, part_name])
				continue
			if not PROPS.has(str(c.get("prop", ""))):
				RigLibrary.report_once("part_creature_prop:%s:%s" % [creature_id, key], "[PartCreature] %s 的通道 %s 屬性不是 %s" % [PATH % creature_id, key, PROPS])
				continue
			_channels[key] = {
				"part": int(_by_name[part_name]), "prop": str(c["prop"]), "abs": false,
				"base": 0.0, "amp": 0.0, "freq": float(c.get("freq", 1.0)), "phase": 0.0, "offset": float(c.get("phase", 0.0)),
				"t_base": 0.0, "t_amp": 0.0, "t_freq": float(c.get("freq", 1.0)), "vfreq": 0.0, "t_vfreq": 0.0,
			}


static func _channel_key(channel: Dictionary) -> String:
	var part_name := str(channel.get("part", ""))
	var prop := str(channel.get("prop", ""))
	return "" if part_name.is_empty() or prop.is_empty() else "%s:%s" % [part_name, prop]


func set_state(new_state: StringName) -> void:
	if new_state != state:
		state = new_state
		state_time = 0.0
		_apply_state_targets()


## 目前狀態的各通道目標參數：狀態沒有的通道目標回到「靜止」（基準 0、幅度 0）。
func _apply_state_targets() -> void:
	var def: Dictionary = {}
	var found: Variant = _states.get(String(state), _states.get("idle", {}))
	if typeof(found) == TYPE_DICTIONARY:
		def = found
	elif not _states.is_empty():
		RigLibrary.report_once("part_creature_state:%s:%s" % [creature_id, state], "[PartCreature] %s 沒有狀態「%s」，改用 idle" % [PATH % creature_id, state])
	for channel: Dictionary in _channels.values():
		channel["t_base"] = 0.0
		channel["t_vfreq"] = 0.0
		channel["t_amp"] = 0.0
		channel["t_keys"] = PackedVector2Array()
	for entry: Variant in def.get("channels", []):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var c := entry as Dictionary
		var key := _channel_key(c)
		if not _channels.has(key):
			continue
		var channel: Dictionary = _channels[key]
		channel["t_base"] = float(c.get("base", 0.0))
		channel["t_amp"] = float(c.get("amp", 0.0))
		channel["t_freq"] = float(c.get("freq", channel["t_freq"]))
		channel["t_vfreq"] = float(c.get("vfreq", 0.0))
		channel["abs"] = bool(c.get("abs", false))
		channel["offset"] = float(c.get("phase", 0.0))
		# 一次性的動作（NE-532）：keys＝[[秒, 值], …]，從進入狀態起照時間走（關鍵之間緩入緩出），最後一個值停住；sin 擺動照樣疊上去。
		var keys := PackedVector2Array()
		for point: Variant in c.get("keys", []):
			if point is Array and (point as Array).size() >= 2:
				keys.append(Vector2(float(point[0]), float(point[1])))
		channel["t_keys"] = keys
	_shown = PackedStringArray(def.get("show", []))
	var root: Dictionary = def.get("root", {})
	_root_target = {"bob_amp": float(root.get("bob_amp", 0.0)), "bob_freq": float(root.get("bob_freq", 1.5)), "tilt": float(root.get("tilt", 0.0))}


## 每影格呼叫：velocity 是敵人的速度（步態與傾斜用）、facing 是 -1／1、aim_angle 是瞄準方向相對面向的弧度（有 aim 的零件用）。
func animate(delta: float, new_state: StringName, velocity := Vector2.ZERO, face := 1, aim_angle := 0.0) -> void:
	if _parts.is_empty():
		return
	if wreck != null:
		_update_flash(delta)
		return
	set_state(new_state)
	_time += delta
	state_time += delta
	scale.x = _motion.turn_scale(face, delta) if _motion != null else _turn_width(face, delta)
	_aim = aim_angle
	var blend := 1.0 - exp(-BLEND_SPEED * delta)
	var key_blend := 1.0 - exp(-KEY_FOLLOW * delta)
	for channel: Dictionary in _channels.values():
		var keys: PackedVector2Array = channel.get("t_keys", PackedVector2Array())
		if not keys.is_empty():
			channel["base"] = lerpf(float(channel["base"]), sample_keys(keys, state_time), key_blend)
		else:
			channel["base"] = lerpf(float(channel["base"]), float(channel["t_base"]), blend)
		channel["amp"] = lerpf(float(channel["amp"]), float(channel["t_amp"]), blend)
		channel["freq"] = lerpf(float(channel["freq"]), float(channel["t_freq"]), blend)
		channel["vfreq"] = lerpf(float(channel["vfreq"]), float(channel["t_vfreq"]), blend)
		channel["phase"] = float(channel["phase"]) + TAU * (float(channel["freq"]) + float(channel["vfreq"]) * _speed_all) * delta
	for key: String in _root_params.keys():
		_root_params[key] = lerpf(float(_root_params[key]), float(_root_target[key]), blend)
	_bob_phase += TAU * float(_root_params["bob_freq"]) * delta
	_recoil = move_toward(_recoil, 0.0, RECOIL_RECOVERY * delta)
	_speed_all = clampf(velocity.length() / maxf(1.0, float(_gait.get("full_speed", 80.0))), 0.0, 1.5)
	_update_gait(delta, velocity)
	for part: Dictionary in _parts:
		part["pos"] = Vector2.ZERO
		part["rot"] = 0.0
		part["scale"] = Vector2.ONE
	if _motion != null:
		for values: Dictionary in _motion.virtual.values():
			values["rot"] = 0.0
			values["x"] = 0.0
			values["y"] = 0.0
	for channel: Dictionary in _channels.values():
		var wave := sin(float(channel["phase"]) + float(channel["offset"]))
		if bool(channel["abs"]):
			wave = absf(wave)
		var value := float(channel["base"]) + float(channel["amp"]) * wave
		if channel.has("virtual"):
			var slot: Dictionary = _motion.virtual[channel["virtual"]]
			if slot.has(str(channel["prop"])):
				slot[channel["prop"]] = float(slot[channel["prop"]]) + value
			continue
		var part: Dictionary = _parts[int(channel["part"])]
		match str(channel["prop"]):
			"rot":
				part["rot"] = float(part["rot"]) + value
			"x":
				part["pos"] = (part["pos"] as Vector2) + Vector2(value, 0.0)
			"y":
				part["pos"] = (part["pos"] as Vector2) + Vector2(0.0, value)
			"sx":
				part["scale"] = (part["scale"] as Vector2) + Vector2(value, 0.0)
			"sy":
				part["scale"] = (part["scale"] as Vector2) + Vector2(0.0, value)
	if _motion == null:
		_apply_gait_to_parts()
	for part: Dictionary in _parts:
		var joint: Node2D = part["joint"]
		var rot := float(part["rot"]) + float(part["aim"]) * _aim
		joint.position = (part["rest_pos"] as Vector2) + (part["pos"] as Vector2) + (part["recoil"] as Vector2) * _recoil
		joint.rotation = float(part["rest_rot"]) + rot
		part["jolt"] = 0.0
		joint.scale = part["scale"]
		if roll != 0.0 or part.get("rolled", false):
			_roll_part(part, joint)
		joint.visible = (_shown.is_empty() or _shown.has(str(part["name"]))) and not _hidden.has(str(part["name"]))
	var hop := 0.0 if _motion != null else float(_gait.get("hop", 0.0)) * absf(sin(_gait_phase)) * _speed_ratio
	var bob := sin(_bob_phase) * float(_root_params["bob_amp"]) - hop
	_tilt = lerpf(_tilt, clampf(velocity.x * float(face) / 100.0, -1.0, 1.0) * float(_root_params["tilt"]), blend)
	_root.position = Vector2(0.0, bob) + extra_position
	_root.rotation = _tilt + extra_rotation + _turn_lean()
	_lead_turn()
	_root.scale = extra_scale
	advance_jolt(delta)
	if _motion != null:
		var def: Variant = _states.get(String(state), {})
		_motion.apply(delta, velocity.x * float(face), def if def is Dictionary else {}, state_time)
	_update_flash(delta)


func _read_turn(spec: Dictionary, path: String) -> void:
	_turn_spec = spec
	var parts: Dictionary = spec.get("parts", {})
	for part_name: String in parts:
		if not _by_name.has(part_name):
			RigLibrary.report_once("part_creature_turning:%s:%s" % [creature_id, part_name], "[PartCreature] %s 的 turn 指向不存在的零件「%s」" % [path, part_name])
			continue
		var window: Array = parts[part_name]
		_turn_parts.append({"joint": _parts[int(_by_name[part_name])]["joint"], "from": float(window[0]), "to": float(window[1]), "narrow": float(window[2]), "tube": window.size() > 3 and bool(window[3]), "width": 1.0, "on": -1})
	for part in _turn_parts:  # 砲管裝在轉頭上：轉頭已經變窄的部分不再算一次
		for i in _turn_parts.size():
			if (_turn_parts[i]["joint"] as Node).is_ancestor_of(part["joint"]):
				part["on"] = i


## 還在轉身：有輪子的先煞住，轉完才開。
func is_turning() -> bool:
	return _turned < 1.0 or _motion != null and _motion.is_turning()


## 倒下、掉下來時不演轉身，直接轉完。
func finish_turn(face: int) -> void:
	_turn_face = face
	_turned = 1.0
	scale.x = float(face)
	_straighten()


## 身體現在多寬、朝哪邊：轉到一半最窄，過了一半才翻到另一邊。轉到一半又轉回來就從同一個寬度往回走。
func _turn_width(face: int, delta: float) -> float:
	if _turn_spec.is_empty() or roll != 0.0 or _turn_face == 0:
		_turn_face = face
		_turned = 1.0
		return float(face)
	if face != _turn_face:
		_turn_face = face
		_turned = 1.0 - _turned
	_turned = minf(1.0, _turned + delta / maxf(0.05, float(_turn_spec.get("time", 0.25))))
	return _width_at(TURN_BODY.x, TURN_BODY.y, float(_turn_spec.get("narrow", 0.25)))


func _width_at(from: float, to: float, narrow: float) -> float:
	if _turned >= 1.0:
		return float(_turn_face)
	var way := -cos(PI * clampf((_turned - from) / maxf(0.01, to - from), 0.0, 1.0))
	return _turn_face * signf(way if way != 0.0 else 1.0) * lerpf(narrow, 1.0, absf(way))


## 頭、鏡頭先翻過去，尾巴最後：寬度除以它所在的零件現在的寬度，畫面上就是它自己的寬度。
## 變窄的是畫面的左右，不是零件自己的長軸：朝天舉著的砲管轉身時幾乎不變短，也不會倒過來。
func _lead_turn() -> void:
	if _turned >= 1.0:
		if _bent:  # 角度和大小這一格已經重新擺過，只剩歪斜要收掉
			for part in _turn_parts:
				(part["joint"] as Node2D).skew = 0.0
			_bent = false
		return
	_bent = true
	for part in _turn_parts:
		var joint := part["joint"] as Node2D
		var on := int(part["on"])
		joint.skew = 0.0
		part["rot"] = joint.rotation
		var frame := Transform2D.IDENTITY
		var above := joint.get_parent() as Node2D
		while above != _root and above != null:
			frame = above.transform * frame
			above = above.get_parent() as Node2D
		frame.origin = Vector2.ZERO
		part["width"] = _width_at(part["from"], part["to"], part["narrow"])
		var squash := Transform2D(Vector2(float(part["width"]) / (scale.x if on < 0 else float(_turn_parts[on]["width"])), 0.0), Vector2.DOWN, Vector2.ZERO)
		var at := joint.position
		var shown := squash * frame * Transform2D(joint.transform.x, joint.transform.y, Vector2.ZERO)
		if part["tube"]:  # 圓管從哪一面看都一樣粗：只有長度和方向跟著變，掃過正中間到另一邊
			var along := Vector2(shown.x.x * scale.x, shown.x.y)
			var across := Vector2(-along.y, along.x).normalized() * signf(float(part["width"]))
			shown.y = Vector2(across.x / scale.x, across.y)
		joint.transform = frame.affine_inverse() * shown
		joint.position = at


func _straighten() -> void:
	if not _bent:
		return
	_bent = false
	for part in _turn_parts:
		var joint := part["joint"] as Node2D
		joint.skew = 0.0
		joint.rotation = float(part["rot"])
		joint.scale = Vector2.ONE


## 飛著轉身：先往後傾煞住，翻過去之後同一個方向變成往前加速。
func _turn_lean() -> float:
	if _turned >= 1.0:
		return 0.0
	return signf(scale.x * _turn_face) * float(_turn_spec.get("lean", 0.0)) * sin(PI * _turned)


## 這個零件繞身體長軸轉到現在的角度：換到那一面的圖，或從下面繞到上面。
func _roll_part(part: Dictionary, joint: Node2D) -> void:
	part["rolled"] = roll != 0.0
	var angle := roll + roll_twist * float(part["lead"]) if roll != 0.0 else 0.0
	var side := float(part["side"])
	var up := cos(angle)
	var toward := sin(angle)
	var sprite := part["sprite"] as Sprite2D
	var rest: Vector2 = part["rest_pos"]
	if part["whole"] != null:
		var whole := up < WHOLE_UP
		sprite.texture = part["whole"] if whole else part["still"]
		sprite.offset = part["whole_offset"] if whole else part["still_offset"]
		if whole:
			joint.position += (part["whole_pos"] as Vector2) - rest
			rest = part["whole_pos"]
	joint.position.y += rest.y * (up - 1.0) - side * float(part["reach"]) * toward
	if side != 0.0:
		joint.z_index = absi(int(part["z"])) * (1 if side * up + LIMB_SPREAD * toward > 0.0 else -1)
	if part["turn"] == null:
		var tall := up - side * LIMB_SPREAD * toward
		joint.scale.y *= (1.0 if tall >= 0.0 else -1.0) * maxf(absf(tall), EDGE_ON)
		return
	var frames := int(part["turn_frames"])
	var frame := posmod(roundi(angle / TAU * frames), frames)
	sprite.frame = 0
	sprite.texture = part["still"] if frame == 0 else part["turn"]
	sprite.hframes = 1 if frame == 0 else frames
	sprite.frame = frame


## 關鍵影格取樣：關鍵之間用 smoothstep 緩入緩出（不是等速線性），超出範圍停在頭尾的值。
static func sample_keys(keys: PackedVector2Array, t: float) -> float:
	if t <= keys[0].x:
		return keys[0].y
	for i in range(1, keys.size()):
		if t <= keys[i].x:
			var span := maxf(0.0001, keys[i].x - keys[i - 1].x)
			return lerpf(keys[i - 1].y, keys[i].y, smoothstep(0.0, 1.0, (t - keys[i - 1].x) / span))
	return keys[keys.size() - 1].y


## 受擊（NE-532）：四足動作層的頭與尾往受力方向晃一下，彈簧帶回（dir＝面向座標的方向，+1 往前）。
func hit_impulse(dir: float, strength := 1.0) -> void:
	if _motion != null:
		_motion.impulse(dir, strength)


var _jolt_t := INF  # 受擊後第幾格；INF＝沒有在晃
var _jolt_size := 0.0
var _jolt_living := false


## 受擊時關節錯開（NE-598，內容在 HitReaction）；四足動作層有自己的彈簧，不用這個。
func jolt(living: bool, strength: float) -> void:
	if _motion != null:
		return
	_jolt_t = 0.0
	_jolt_size = strength
	_jolt_living = living


## 停頓中只叫這個：其他動作停著，關節繼續晃。
func advance_jolt(delta: float) -> void:
	if is_inf(_jolt_t):
		return
	_jolt_t += delta * HitReaction.FPS
	var done := _jolt_t > 40.0
	for i in range(1, _parts.size()):  # 第一個是身體，跟著 extra_position 動
		var part := _parts[i]
		var offset := 0.0 if done else HitReaction.joint_offset(_jolt_living, i, _jolt_t) * _jolt_size
		(part["joint"] as Node2D).rotation += offset - float(part.get("jolt", 0.0))
		part["jolt"] = offset
	if done:
		_jolt_t = INF


## 四足動作層（沒有 motion 段時是 null；測試與量測用）。
func motion() -> CreatureMotion:
	return _motion


## 步態：踩一個週期走 stride 像素；速度比例決定腿擺多大（走得慢擺得小）。
func _update_gait(delta: float, velocity: Vector2) -> void:
	var stride := maxf(4.0, float(_gait.get("stride", 14.0)))
	var speed := absf(velocity.x)
	_speed_ratio = clampf(speed / maxf(1.0, float(_gait.get("full_speed", 80.0))), 0.0, 1.0) if speed > GAIT_THRESHOLD else 0.0
	_gait_phase += speed * delta / stride * TAU


func _apply_gait_to_parts() -> void:
	for leg: Variant in _gait.get("legs", []):
		if typeof(leg) != TYPE_DICTIONARY:
			continue
		var l := leg as Dictionary
		var part_name := str(l.get("part", ""))
		if not _by_name.has(part_name):
			continue
		var part: Dictionary = _parts[int(_by_name[part_name])]
		var phase := _gait_phase + float(l.get("phase", 0.0))
		part["rot"] = float(part["rot"]) + float(l.get("swing", 0.6)) * _speed_ratio * sin(phase)
		part["pos"] = (part["pos"] as Vector2) + Vector2(0.0, -float(l.get("lift", 2.0)) * _speed_ratio * maxf(0.0, cos(phase)))


## 受擊的一閃。from：命中從哪一側來；有給、又用共用的受光材質時只提亮那一側的邊緣（NE-595），否則整隻亮一下。
func flash(from := Vector2.ZERO) -> void:
	_flash_left = FLASH_TIME
	var on_edge := from != Vector2.ZERO and _lighting_fill > 0.0
	if on_edge:
		_light_material.set_shader_parameter("hit_rim", LightKit.hit_rim(from, Settings.flash_scale()))
		_rim_on = true
	_active_flash_brightness = 1.0 if on_edge else lerpf(1.0, _flash_brightness, Settings.flash_scale())
	_update_flash(0.0)


## 從 from 那一側照來的輪廓光，一直亮到下次再設；power 0＝沒有。
func rim(from: Vector2, power: float) -> void:
	var rest := LightKit.hit_rim(from, power) if power > 0.0 and _lighting_fill > 0.0 else Vector3.ZERO
	if rest.is_equal_approx(_rim_rest):
		return
	_rim_rest = rest
	if not _rim_on and _light_material != null:
		_light_material.set_shader_parameter("hit_rim", _rim_rest)


func _update_flash(delta: float) -> void:
	_flash_left = maxf(0.0, _flash_left - delta)
	if _rim_on and _flash_left <= 0.0:
		_rim_on = false
		_light_material.set_shader_parameter("hit_rim", _rim_rest)
	var k := _active_flash_brightness if _flash_left > 0.0 else 1.0
	modulate = Color(_wear.r * k, _wear.g * k, _wear.b * k, 1.0)


## 損傷狀態的外觀變舊（乘在所有零件上）。
func set_wear(color: Color) -> void:
	_wear = color


## 開火的後座：有 recoil 的零件往後退，之後回復。
func kick() -> void:
	_recoil = 1.0


## 某個零件的槍口（資料裡的 muzzle）世界座標；沒有設定時回傳該零件關節的世界座標。
func muzzle_global(part_name: String) -> Vector2:
	if not _by_name.has(part_name):
		return global_position
	var part: Dictionary = _parts[int(_by_name[part_name])]
	var joint: Node2D = part["joint"]
	var local: Vector2 = part["muzzle"]
	return joint.to_global(Vector2.ZERO if local == Vector2.INF else local)


## 鏡頭或眼睛的世界座標（資料裡的 eye）；沒有設定時是 INF。
func eye_global() -> Vector2:
	return _eye_sprite.to_global(_eye_sprite.offset + _eye) if _eye_sprite != null else Vector2.INF


## 每一片圖和它的零件名稱（受擊外形用，NE-599）；發光的那幾片是光，打不到。
func body_items() -> Array:
	return _parts.filter(func(part: Dictionary) -> bool: return not part["glow"]).map(func(part: Dictionary) -> Array: return [part["sprite"], StringName(part["name"])])


## 失去動力之後，身體由 CreatureWreck 直接擺（面向座標）。
func parts_now() -> Array[Dictionary]:
	return _parts


func lean_now() -> float:
	return _root.rotation


func offset_now() -> Vector2:
	return _root.position


func place_root(at: Vector2, turn: float) -> void:
	_root.position = at
	_root.rotation = turn


func part_names() -> PackedStringArray:
	var names := PackedStringArray()
	for part: Dictionary in _parts:
		names.append(part["name"])
	return names


## 遊戲中拿掉或放回某個零件（連同掛在它下面的零件）；回傳這個零件是否存在。
func set_part_hidden(part_name: String, hidden: bool) -> bool:
	if not _by_name.has(part_name):
		return false
	if hidden:
		_hidden[part_name] = true
	else:
		_hidden.erase(part_name)
	(_parts[int(_by_name[part_name])]["joint"] as Node2D).visible = not hidden
	return true


## 這個零件（連同接在後面的）斷掉：原本的藏起來，換成會落地躺平的碎件；場上碎件已滿時只藏起來。
func drop_part(part_name: String, push: float, lift := 170.0) -> void:
	if not _by_name.has(part_name):
		return
	var first := _parts[int(_by_name[part_name])]["joint"] as Node2D
	for i in _parts.size():
		var sprite := _parts[i]["sprite"] as Sprite2D
		if sprite == null or not first.is_ancestor_of(sprite):
			continue
		var debris := RigDebris.spawn(sprite.texture, sprite.global_transform, sprite.offset, Vector2(push * randf_range(0.8, 1.2), -lift),
				_source_tints[i] if _lighting_claimed[i] != 0 else sprite.self_modulate, maxf(1.0, _lighting_fill), _lighting_cap, sprite.light_mask)
		if debris == null:
			break
		debris.lie_flat()
		if not Fx.add_world_node(debris):
			debris.cancel()
	set_part_hidden(part_name, true)


## 這個零件換成壞掉的樣子（同資料夾的 <名稱>_torn.png，畫布和原圖一樣大）；藏起來的會再出現。
func show_torn(part_name: String) -> void:
	if not _by_name.has(part_name):
		return
	var path := "res://art/creatures/%s/%s_torn.png" % [creature_id, part_name]
	if not ResourceLoader.exists(path):
		RigLibrary.report_once("part_creature_torn:" + path, "[PartCreature] 找不到壞掉的圖 %s，零件照原樣" % path)
		return
	(_parts[int(_by_name[part_name])]["sprite"] as Sprite2D).texture = LitTextures.load_texture(path)
	set_part_hidden(part_name, false)


## 零件的目前關節（測試與稽核用）。
func joint_of(part_name: String) -> Node2D:
	return _parts[int(_by_name[part_name])]["joint"] if _by_name.has(part_name) else null
