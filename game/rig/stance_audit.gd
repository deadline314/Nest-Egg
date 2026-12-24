class_name StanceAudit
extends RefCounted
## 站姿稽核（開發與測試用，NE-627）：持槍的人站得像不像真的踩在地上。
## 鞋底用腳那片圖不透明的像素量，不是量腳踝；重心用人體各段的重量比例（Winter 2009 的表）加上手上的武器算。
##
## measure() 回傳：
##   sole   前腳、後腳鞋底最低點在地面下多少像素（正＝陷進地面、負＝懸空）
##   tilt   前腳、後腳的鞋底有多斜：腳跟與腳尖各自的最低點差多少像素
##   feet   前腳、後腳腳踝離骨盆的前後距離（正＝前面）　spread  兩腳相隔多少
##   base   鞋底著地的範圍（x＝最後面的腳跟、y＝最前面的腳尖）　com  重心的前後位置
##   balance  重心在兩腳踝之間的哪裡（0＝後腳、1＝前腳）
##   knee   前膝、後膝彎幾度　lean  上身前傾幾度

const FEET: Array[StringName] = [&"foot_front", &"foot_back"]
const LEGS: Array[Array] = [[&"leg_front_upper", &"leg_front_lower", &"foot_front"], [&"leg_back_upper", &"leg_back_lower", &"foot_back"]]
## 不透明度到這裡才算鞋底，邊緣的柔邊不算。
const SOLID := 0.5
## 各段占體重的比例，以及重心在這一段的哪裡（從第一根骨頭往第二根骨頭）。
const SEGMENTS: Array[Array] = [
	[&"hip", &"chest", 0.142, 0.1], [&"chest", &"neck", 0.355, 0.45], [&"neck", &"head", 0.081, 1.0],
	[&"arm_front_upper", &"arm_front_lower", 0.028, 0.436], [&"arm_front_lower", &"hand_front", 0.022, 0.6],
	[&"arm_back_upper", &"arm_back_lower", 0.028, 0.436], [&"arm_back_lower", &"hand_back", 0.022, 0.6],
	[&"leg_front_upper", &"leg_front_lower", 0.1, 0.433], [&"leg_front_lower", &"foot_front", 0.0465, 0.433], [&"foot_front", &"foot_front", 0.0145, 0.0],
	[&"leg_back_upper", &"leg_back_lower", 0.1, 0.433], [&"leg_back_lower", &"foot_back", 0.0465, 0.433], [&"foot_back", &"foot_back", 0.0145, 0.0]]
## 武器占持槍者體重的比例（手槍約 1 公斤、步槍 4、狙擊槍 7、噴火器與發射器 9、機槍 16；人連裝備約 90 公斤，重裝約 150）。
const WEAPON_MASS := {"pistol": 0.012, "smg": 0.035, "rifle": 0.045, "sniper": 0.075, "launcher": 0.08, "flamethrower": 0.09, "minigun": 0.12}

static var _soles: Dictionary[String, PackedVector2Array] = {}


static func measure(rig: CharacterRig, weapon := "") -> Dictionary:
	var hip := _at(rig, &"hip")
	var found := {"sole": [0.0, 0.0], "tilt": [0.0, 0.0], "feet": [0.0, 0.0], "knee": [0.0, 0.0], "base": Vector2(INF, -INF)}
	for i in FEET.size():
		var ankle := _at(rig, FEET[i])
		found["feet"][i] = ankle.x - hip.x
		var points := sole_points(rig, FEET[i])
		var low := -INF
		var left := Vector2(INF, 0.0)
		var right := Vector2(-INF, 0.0)
		for point in points:
			low = maxf(low, point.y)
			left = left if left.x <= point.x else point
			right = right if right.x >= point.x else point
		var middle := (left.x + right.x) * 0.5
		var heel := -INF
		var toe := -INF
		for point in points:
			if point.x < lerpf(left.x, middle, 0.8):
				heel = maxf(heel, point.y)
			elif point.x > lerpf(right.x, middle, 0.8):
				toe = maxf(toe, point.y)
		found["sole"][i] = low
		found["tilt"][i] = toe - heel
		found["base"] = Vector2(minf(found["base"].x, left.x), maxf(found["base"].y, right.x))
		var chain := LEGS[i]
		found["knee"][i] = rad_to_deg(absf((_at(rig, chain[1]) - _at(rig, chain[0])).angle_to(ankle - _at(rig, chain[1]))))
	found["spread"] = absf(found["feet"][0] - found["feet"][1])
	var com := center_of_mass(rig, weapon)
	found["com"] = com.x
	var back := hip.x + minf(found["feet"][0], found["feet"][1])
	found["balance"] = (com.x - back) / maxf(0.01, found["spread"])
	var up := _at(rig, &"neck") - hip
	found["lean"] = rad_to_deg(atan2(up.x, -up.y))
	return found


## 全身加武器的重心（骨架座標，面向右）。
static func center_of_mass(rig: CharacterRig, weapon := "") -> Vector2:
	var sum := Vector2.ZERO
	var mass := 0.0
	for segment in SEGMENTS:
		if not (rig.has_bone(segment[0]) and rig.has_bone(segment[1])):
			continue
		sum += _at(rig, segment[0]).lerp(_at(rig, segment[1]), segment[3]) * float(segment[2])
		mass += float(segment[2])
	var held := float(WEAPON_MASS.get(weapon, 0.0))
	if held > 0.0 and rig.weapon_root() != null and rig.has_bone(&"hand_front") and rig.has_bone(&"hand_back"):
		sum += _at(rig, &"hand_front").lerp(_at(rig, &"hand_back"), 0.5) * held * mass
		mass *= 1.0 + held
	return sum / maxf(0.001, mass)


## 骨頭只能轉、不能縮放；只有後腳例外：朝外站時側面看到的鞋變短，最多短到資料寫的 turn_out。
static func is_rigid(rig: CharacterRig, bone: StringName, slack: float) -> bool:
	var size := rig.bone(bone).transform.determinant()
	var least := 1.0
	if bone == &"foot_back":
		least = float((rig.animator._motion["idle"] as Dictionary)["turn_out"])
	return size >= least - slack and size <= 1.0 + slack


## 一隻腳鞋底的輪廓：每一直排最低的不透明像素，換到骨架座標（面向右，y＝0 是地面）。
static func sole_points(rig: CharacterRig, foot: StringName) -> PackedVector2Array:
	var out := PackedVector2Array()
	for item: Array in rig.body_items():
		var sprite := item[0] as Sprite2D
		if item[1] != foot or sprite == null or not sprite.visible or sprite.texture == null:
			continue
		var to_rig := rig.global_transform.affine_inverse() * sprite.global_transform
		var rect := sprite.get_rect()
		for point in _sole_of(sprite.texture):
			out.append(to_rig * (rect.position + point) * rig.body_scale())
	return out


static func _sole_of(texture: Texture2D) -> PackedVector2Array:
	var picture := (texture as CanvasTexture).diffuse_texture if texture is CanvasTexture else texture
	var path := picture.resource_path
	if _soles.has(path):
		return _soles[path]
	var points := PackedVector2Array()
	var image := Image.load_from_file(ProjectSettings.globalize_path(path)) if path != "" else picture.get_image()
	if image != null:
		for x in image.get_width():
			for y in range(image.get_height() - 1, -1, -1):
				if image.get_pixel(x, y).a >= SOLID:
					points.append(Vector2(x + 0.5, y + 1.0))
					break
	_soles[path] = points
	return points


static func _at(rig: CharacterRig, bone: StringName) -> Vector2:
	return rig.animator.bone_pos(bone) * rig.body_scale()


## 站著會出現的樣子，敵人在遊戲裡怎麼給輸入這裡就怎麼給：名稱 → 準星角度、放鬆、瞄準進度、鎖定、開槍、挨打。
const POSES: Dictionary[String, Dictionary] = {
	"calm": {"relaxed": true}, "ready": {}, "aim": {"brace": 1.0, "locked": true},
	"aim_up": {"angle": -0.7, "brace": 1.0, "locked": true}, "aim_down": {"angle": 0.5, "brace": 1.0, "locked": true},
	"recoil": {"brace": 1.0, "locked": true, "fire": true}, "after_hit": {"hit": true}}
const DT := 1.0 / 60.0
const SETTLE := 150


## 站好：把 rig 帶到 POSES 的某一種樣子並穩定下來。回傳用過的輸入，呼叫端可以接著往下播。
static func stand(rig: CharacterRig, data: EnemyData, pose: String) -> RigInput:
	var how := POSES[pose]
	var input := RigInput.new()
	input.two_handed = data.rig_two_handed
	input.shield_forward = data.rig_shield
	input.run_speed = maxf(40.0, data.move_speed * 2.0)
	input.ready_profile = CombatReadiness.profile_for(rig.skin_id)
	input.hit_profile = HitReaction.profile_for(rig.skin_id)
	input.ready_seed = 3
	input.aim_dir = Vector2.RIGHT.rotated(float(how.get("angle", 0.05)))
	input.relaxed = how.get("relaxed", false)
	input.ready_brace = how.get("brace", 0.0)
	input.ready_yields = input.ready_brace > 0.0
	input.ready_locked = how.get("locked", false)
	for i in SETTLE:
		rig.animate(DT, input)
	if how.get("fire", false):
		input.recoil = 1.0
		rig.animate(DT, input)
		input.clear_recoil()
		rig.animate(DT, input)
	if how.get("hit", false):
		input.hurt = true
		input.hit_zone = &"body"
		input.staggered = true
		input.stagger_left = 0.3
		for i in 18:
			rig.animate(DT, input)
			input.hurt = false
			input.stagger_left -= DT
		input.staggered = false
		input.stagger_left = 0.0
		for i in 40:
			rig.animate(DT, input)
	return input


## 有腳的骨架敵人（每一份敵人資料一筆；同一個外觀拿不同武器分開量）。
static func enemies() -> Array[EnemyData]:
	var found: Array[EnemyData] = []
	for folder: String in ["res://data/enemies/", "res://data/enemies/strike/"]:
		for file in DirAccess.get_files_at(folder):
			var data := load(folder + file.trim_suffix(".remap")) as EnemyData if file.trim_suffix(".remap").ends_with(".tres") else null
			if data != null and not data.rig_skin.is_empty():
				found.append(data)
	return found


## 穿好、拿好武器的骨架；沒有兩隻腳的回傳 null。
static func dress(holder: Node, data: EnemyData) -> CharacterRig:
	var rig := CharacterRig.new()
	holder.add_child(rig)
	if not rig.setup(data.rig_skin) or not (rig.has_bone(&"foot_front") and rig.has_bone(&"foot_back")):
		rig.queue_free()
		return null
	rig.set_weapon(data.rig_weapon)
	return rig


## 站著播 seconds 秒：鞋底高度的範圍、兩隻腳各滑了多少、重心位置的範圍、骨盆移動的範圍。
static func watch(rig: CharacterRig, input: RigInput, weapon: String, seconds: float) -> Dictionary:
	var sole := Vector2(INF, -INF)
	var balance := Vector2(INF, -INF)
	var from := [INF, INF]
	var to := [-INF, -INF]
	var hip := Rect2(_at(rig, &"hip"), Vector2.ZERO)
	for i in int(seconds / DT):
		rig.animate(DT, input)
		hip = hip.expand(_at(rig, &"hip"))
		for k in FEET.size():
			var x := _at(rig, FEET[k]).x
			from[k] = minf(from[k], x)
			to[k] = maxf(to[k], x)
		if i % 6 == 0:
			var r := measure(rig, weapon)
			sole = Vector2(minf(sole.x, minf(r["sole"][0], r["sole"][1])), maxf(sole.y, maxf(r["sole"][0], r["sole"][1])))
			balance = Vector2(minf(balance.x, r["balance"]), maxf(balance.y, r["balance"]))
	return {"sole": sole, "balance": balance, "slide": [to[0] - from[0], to[1] - from[1]], "hip": hip}


## 站姿的門檻：鞋底貼地、整隻鞋放平、兩腳前後張開約一個肩寬、膝蓋微彎（不鎖死、不半蹲）、重心落在兩腳之間。
## 肩寬約身高的 0.23 倍（Winter 2009），身高約骨盆高度的兩倍，所以兩腳相隔用骨盆高度來比。
const SOLE_GAP := 0.5
const SOLE_TILT := 1.0
const SPREAD := Vector2(0.36, 0.7)
const BALANCE := Vector2(0.3, 0.8)
const KNEE := Vector2(5.0, 50.0)


## 量到的站姿有哪裡不對（空的代表通過）。
static func problems(r: Dictionary, rig: CharacterRig) -> PackedStringArray:
	var found := PackedStringArray()
	var tall := absf(rig.rest(&"hip").y) * rig.body_scale()
	for i in FEET.size():
		var side: String = ["front", "back"][i]
		if absf(r["sole"][i]) > SOLE_GAP:
			found.append("%s sole %.2f px %s the ground" % [side, absf(r["sole"][i]), "in" if r["sole"][i] > 0.0 else "above"])
		if absf(r["tilt"][i]) > SOLE_TILT:
			found.append("%s foot tilts %.2f px" % [side, r["tilt"][i]])
		if r["knee"][i] < KNEE.x or r["knee"][i] > KNEE.y:
			found.append("%s knee bends %.0f degrees" % [side, r["knee"][i]])
	var spread := float(r["spread"]) / tall
	if spread < SPREAD.x or spread > SPREAD.y or r["feet"][0] <= 0.0 or r["feet"][1] >= 0.0:
		found.append("feet at %.1f and %.1f (%.2f of the hip height apart)" % [r["feet"][0], r["feet"][1], spread])
	if r["balance"] < BALANCE.x or r["balance"] > BALANCE.y:
		found.append("weight at %.2f between the feet" % r["balance"])
	return found
