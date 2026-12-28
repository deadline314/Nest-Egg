class_name MeleeMove
extends RefCounted
## 一招的完整資料（NE-277）：MeleeSet 的招式表裡每一招除了時間、判定、傷害之外，還自己帶齊下面這些欄位。
## 這裡只放「讀」與「檢查」，不存狀態；招式資料仍是 JSON 的字典，舊欄位照舊由 MeleeSet 讀。
##
##   follow    跟隨段的秒數（收招的前段：武器甩過頭、身體還在往前，之後才是真正的收回）。四段＝前搖、出招、跟隨、收招。
##   hits      判定：[{at 出招後幾秒開始, length 持續幾秒, damage 這一段的傷害（可省略＝招式的 damage）}]，多段攻擊寫多筆；
##             每一段開始時同一個目標可以再被打一次（同一段裡只算一次）。
##   body      身體怎麼動：step 出手時骨盆往前移幾像素（踏步）、drop 往下壓幾像素、twist 胸口轉多少（弧度，正的是往前傾）。
##   path      武器走的路徑：[{t 招式進度 0～1, angle 握把在肩膀的哪個方向（朝右空間的弧度，0＝正前方、正的往下）,
##             reach 握把離肩膀多遠（骨架單位，主角手臂全長約 14）, tilt 武器相對這個方向再轉多少（可省略＝0，順著手臂）}]，
##             4～8 個關鍵點；手去握武器（前手的掌心追著這條路徑），不是武器跟著手臂。stop: true 的關鍵點速度歸零（預備的頂點），
##             其他關鍵點速度連續地穿過去。slide（選用）前手沿著桿子往刃尖的方向移幾像素（大錘架起來時握到錘頭後面）。
##   feet      踏步（選用）：{front: [開始, 結束, 前後位移], back: [...], settle: 開始收回站姿的進度}；進度 0～1，位移是世界像素（正＝往前），
##             踏步期間那隻腳抬起來畫一個弧，其餘時間踩地的腳鎖在地面上（身體被前衝帶走也不跟著滑）；settle 之後兩隻腳一步收回待機站位。
##   spin      整個人轉一圈（選用，NE-653）：[{t, hip, chest, head 骨盆／胸口／頭轉多少弧度（0＝側面，往負的轉先背對鏡頭，-2π＝轉完一圈）,
##             weapon 武器比胸口多轉多少}]，3～10 個關鍵點，從 0 開始、停在 0 或 ±2π。path 照「沒有轉身」來寫，畫的時候才一起轉過去。
##             只有招式組的 flow 是 true 時有效。
##   whip_arc  鞭類（選用）：over 從頭頂甩（預設）、under 反手從下方甩、side 從身後平平地抽過去。多段判定的第二下換另一邊甩。
##   coil／yank  鞭類（選用）：這一下捲住打中的部位、下一下把捲住的東西拉過來（WhipCatch）。
##   behind    [從, 到]（選用）：這段進度武器從身體後面經過，畫在身體後面。
##   butt      true＝打人的是桿尾（選用）：刀光畫在桿尾那一頭，打中也不把刃尖停在他身上。
##   grip      hands 1＝單手、2＝雙手；選用 shaft_side -1＝桿尾、1＝前手前方，避免不相連握區換邊；
##             選用 free [從, 到]＝這段進度後手放開桿子、單手帶著武器走（兩頭各留一小段放開與抓回；到寫 1 就是放開後不抓回來）；再寫 catch -1 或 1＝抓回來握到那一側（換手）；選用 apart＝後手固定離前手幾像素。
##   feedback  命中回饋：reaction 敵人的反應輕重（light／heavy，要和 stagger 一致）、low 低頻的悶擊聲、high 高頻的切割或撞擊聲。
##
## 動作進度（角色姿勢與 path 的 t）：前搖 0～0.4、出招 0.4～0.7、收招 0.7～1（跟隨段在收招的最前面）。

const FIELDS: PackedStringArray = ["follow", "hits", "body", "path", "grip", "feedback"]
const REACTIONS: PackedStringArray = ["light", "heavy"]
const MAX_HITS := 6
const PATH_KEYS := Vector2i(4, 10)
const SPIN_KEYS := Vector2i(3, 10)
const SPIN_FIELDS: PackedStringArray = ["hip", "chest", "head", "weapon"]
const BODY_LIMITS := {"step": Vector2(-16.0, 24.0), "drop": Vector2(-4.0, 14.0), "twist": Vector2(-0.8, 0.8)}
const REACH_LIMITS := Vector2(2.0, 14.0)
const TILT_LIMIT := TAU * 1.5  # 桿子可以一路往同一個方向轉過一整圈再收回來
const SLIDE_LIMIT := 20.0
## 姿勢的關鍵點數量（art/rigs/action_poses.json 的 rin.melee_<pose>）：每一招 4～10 個（骨盆、胸口、手的時間各自錯開）。
const POSE_KEYS := Vector2i(4, 10)
const POSE_PREFIX := "rin.melee_"
const POSES_PATH := "res://art/rigs/action_poses.json"
const EPSILON := 0.0001
## 收回站姿那一步在動作進度的這裡踩回地面。
const SETTLE_END := 0.95
## 後手放開與抓回桿子各花多少進度。
const FREE_BLEND := 0.06


## 跟隨段秒數；沒寫用收招的四成。
static func follow(def: Dictionary) -> float:
	var value: Variant = def.get("follow")
	return float(value) if _number(value) else float(def.get("recovery", 0.0)) * 0.4


## 判定的各段；沒寫就是「出招開始一次，持續整個出招」（搬到新格式之前的行為）。
static func hits(def: Dictionary) -> Array:
	var value: Variant = def.get("hits")
	if value is Array and not (value as Array).is_empty():
		return value
	return [{"at": 0.0, "length": float(def.get("active", 0.0))}]


## 第 i 段的傷害。
static func hit_damage(def: Dictionary, i: int) -> int:
	var list := hits(def)
	if i >= 0 and i < list.size() and _number((list[i] as Dictionary).get("damage")):
		return int((list[i] as Dictionary)["damage"])
	return int(def.get("damage", 0))


## 刀往上還是往下揮：出招那一段（進度 0.4～0.6）武器角度的變化，1＝往下劈、-1＝往上撩、0＝直刺。
static func swing(def: Dictionary) -> float:
	var path: Variant = def.get("path")
	if not path is Array or (path as Array).size() < 2:
		return 0.0
	return clampf(_angle_at(path, 0.6) - _angle_at(path, 0.4), -1.0, 1.0)


static func _angle_at(path: Array, progress: float) -> float:
	for i in range(1, path.size()):
		var to: Dictionary = path[i]
		if float(to["t"]) >= progress:
			var from: Dictionary = path[i - 1]
			return lerpf(float(from["angle"]), float(to["angle"]), clampf(inverse_lerp(float(from["t"]), float(to["t"]), progress), 0.0, 1.0))
	return float((path.back() as Dictionary)["angle"])


## 身體的位移在這個動作進度的值：前搖時往後縮一點（預兆）、出手時到最前、跟隨段留在那裡、收招回到原位。
## 回傳 (骨盆前後, 骨盆上下, 胸口轉角)。
static func body_at(def: Dictionary, progress: float) -> Vector3:
	var body: Variant = def.get("body")
	if not body is Dictionary or progress < 0.0:
		return Vector3.ZERO
	var step := float((body as Dictionary).get("step", 0.0))
	var drop := float((body as Dictionary).get("drop", 0.0))
	var twist := float((body as Dictionary).get("twist", 0.0))
	var follow_end := 0.7 + 0.3 * clampf(follow(def) / maxf(EPSILON, float(def.get("recovery", 1.0))), 0.0, 1.0)
	var lead: float
	var low: float
	if progress < 0.4:
		var u := progress / 0.4
		lead = lerpf(0.0, -0.25, smoothstep(0.0, 0.6, u)) if u < 0.6 else lerpf(-0.25, 1.0, smoothstep(0.6, 1.0, u))
		low = smoothstep(0.0, 1.0, u)
	elif progress < follow_end:
		lead = 1.0
		low = 1.0
	else:
		var v := smoothstep(follow_end, 1.0, progress)
		lead = 1.0 - v
		low = 1.0 - v
	return Vector3(step * lead, drop * low, twist * lead)


## 武器路徑在這個動作進度的 (握把方向, 握把離肩膀的距離, 武器的傾角)；沒有路徑回傳空陣列。
## 關鍵點之間用速度連續的三次曲線（KeyCurve）：起點、終點與寫了 stop 的關鍵點（預備的頂點）停住，其餘直接穿過去（揮過接觸點不減速）。
## 每一招的曲線資料只整理一次，存在招式字典的 _path_curve（資料換了新的字典就重整）。
static func path_at(def: Dictionary, progress: float) -> PackedFloat32Array:
	var path: Variant = def.get("path")
	if not path is Array or (path as Array).size() < 2 or progress < 0.0:
		return PackedFloat32Array()
	var curve: Array = def.get("_path_curve", [])
	if curve.is_empty() or not is_same(curve[0], path):
		curve = _path_curve(path)
		def["_path_curve"] = curve
	return PackedFloat32Array([KeyCurve.sample(curve[1], curve[2], curve[5], progress), KeyCurve.sample(curve[1], curve[3], curve[5], progress),
			KeyCurve.sample(curve[1], curve[4], curve[5], progress)])


## 前手這時候沿著桿子移了幾像素（path 的 slide）。照直線內插：手一路滑過去，不需要曲線。
static func slide_at(def: Dictionary, progress: float) -> float:
	var path: Variant = def.get("path")
	if not path is Array or progress < 0.0:
		return 0.0
	for i in range(1, (path as Array).size()):
		var to: Dictionary = path[i]
		if float(to["t"]) >= progress:
			var from: Dictionary = path[i - 1]
			return lerpf(float(from.get("slide", 0.0)), float(to.get("slide", 0.0)), clampf(inverse_lerp(float(from["t"]), float(to["t"]), progress), 0.0, 1.0))
	return 0.0


## 轉身在這個動作進度的 (骨盆, 胸口, 頭, 武器比胸口多轉多少)；不轉身的招式是空的。
static func spin_at(def: Dictionary, progress: float) -> PackedFloat32Array:
	var spin: Variant = def.get("spin")
	if not spin is Array or (spin as Array).size() < 2 or progress < 0.0:
		return PackedFloat32Array()
	var curve: Array = def.get("_spin_curve", [])
	if curve.is_empty() or not is_same(curve[0], spin):
		var times := PackedFloat64Array()
		var stops := PackedByteArray()
		curve = [spin]
		for key: Dictionary in spin:
			times.append(float(key["t"]))
			stops.append(1 if bool(key.get("stop", false)) else 0)
		for field in SPIN_FIELDS:
			var values := PackedFloat64Array()
			for key: Dictionary in spin:
				values.append(float(key.get(field, 0.0)))
			curve.append(values)
		curve.append_array([times, stops])
		def["_spin_curve"] = curve
	var out := PackedFloat32Array()
	for i in SPIN_FIELDS.size():
		out.append(KeyCurve.sample(curve[5], curve[i + 1], curve[6], progress))
	return out


## 預備姿勢在動作進度的哪裡（起點之後第一個停住的關鍵點）；連段接過來時從這裡開始演。格擋後的反擊（answer）從頭演。
static func windup_at(def: Dictionary) -> float:
	if def.get("answer", false):
		return 0.0
	var path: Variant = def.get("path")
	if path is Array:
		for key: Dictionary in path:
			if float(key["t"]) > 0.0 and bool(key.get("stop", false)):
				return minf(float(key["t"]), 0.4)
	return 0.0


static func _path_curve(keys: Array) -> Array:
	var times := PackedFloat64Array()
	var angles := PackedFloat64Array()
	var reaches := PackedFloat64Array()
	var tilts := PackedFloat64Array()
	var stops := PackedByteArray()
	for key: Dictionary in keys:
		times.append(float(key["t"]))
		angles.append(float(key["angle"]))
		reaches.append(float(key["reach"]))
		tilts.append(float(key.get("tilt", 0.0)))
		stops.append(1 if bool(key.get("stop", false)) else 0)
	return [keys, times, angles, reaches, tilts, stops]


## 這一招到這個進度時兩隻腳各自踏出了多少（世界像素，從招式開始算）與抬起的高度：(前腳位移, 前腳抬起, 後腳位移, 後腳抬起)。
static func feet_at(def: Dictionary, progress: float) -> Vector4:
	var feet: Variant = def.get("feet")
	if not feet is Dictionary or progress < 0.0:
		return Vector4.ZERO
	var front := _step_at((feet as Dictionary).get("front"), progress)
	var back := _step_at((feet as Dictionary).get("back"), progress)
	return Vector4(front.x, front.y, back.x, back.y)


## 這一招最早在動作進度的哪裡踏出第一步；沒有踏步的招式是 0。
static func first_step(def: Dictionary) -> float:
	var out := INF
	for foot: String in ["front", "back"]:
		var step: Variant = (def.get("feet", {}) as Dictionary).get(foot)
		if step is Array and not (step as Array).is_empty():
			out = minf(out, float(step[0]))
	return out if is_finite(out) else 0.0


## 收回站姿的權重（0＝還在招式的腳位，1＝回到待機站位）；沒寫 feet 時是 1（腳一直在待機站位）。
static func feet_settle(def: Dictionary, progress: float) -> float:
	var feet: Variant = def.get("feet")
	if not feet is Dictionary or progress < 0.0:
		return 1.0
	var from := float((feet as Dictionary).get("settle", 0.85))
	# 在收招最後一兩格之前就踩回地面：收招的最後一格進度不一定到 1，腳還抬著就直接換回待機會單格跳。
	return smoothstep(from, maxf(from + 0.01, SETTLE_END), progress)


## 一步：[開始, 結束, 位移]；回傳 (目前位移, 抬起高度)。抬起高度是位移的一半、在 2～3 像素之間（再短的一步也要離地，不然看起來是滑過去）。
static func _step_at(step: Variant, progress: float) -> Vector2:
	if not step is Array or (step as Array).size() != 3:
		return Vector2.ZERO
	var u := smoothstep(float(step[0]), float(step[1]), progress)
	var dx := float(step[2])
	return Vector2(dx * u, (clampf(absf(dx) * 0.5, 2.0, 3.0) if dx != 0.0 else 0.0) * step_arc(u))


## 腳抬起的形狀（0～1）：離地快（前半段用正弦的平方根，腳先離地再往前），落地柔（後半段用正弦，最後幾格高度與水平一起慢下來），
## 不會像滑過去，也不會在最後一格砸到地上。
static func step_arc(u: float) -> float:
	var s := sin(PI * clampf(u, 0.0, 1.0))
	return sqrt(maxf(0.0, s)) if u < 0.5 else s


## 武器這時候在身體後面（behind）。
static func is_behind(def: Dictionary, progress: float) -> bool:
	var span: Variant = def.get("behind")
	return span is Array and progress >= float(span[0]) and progress < float(span[1])


static func _is_stretch(value: Variant) -> bool:
	return value is Array and (value as Array).size() == 2 and _number(value[0]) and _number(value[1]) \
			and float(value[0]) >= 0.0 and float(value[0]) < float(value[1]) and float(value[1]) <= 1.0


static func hands(def: Dictionary) -> int:
	var grip: Variant = def.get("grip")
	return int((grip as Dictionary).get("hands", 1)) if grip is Dictionary else 1


## 手掌比武器多轉幾弧度：反手握的招式舉刀時轉過去，照 reverse 寫的那一段轉回正握。
static func hand_turn(def: Dictionary, progress: float) -> float:
	var reverse: Array = def.get("reverse", [])
	return 0.0 if reverse.is_empty() else PI * smoothstep(0.0, windup_at(def), progress) * (1.0 - smoothstep(float(reverse[0]), float(reverse[1]), progress))


## 後手握著桿子幾成（1＝握著、0＝放開）；見 grip.free。
static func second_hold(def: Dictionary, progress: float) -> float:
	var grip: Variant = def.get("grip")
	var free: Variant = (grip as Dictionary).get("free") if grip is Dictionary else null
	if not free is Array:
		return 1.0
	var back := float(free[1]) if float(free[1]) < 1.0 else INF
	return 1.0 - smoothstep(0.0, FREE_BLEND, minf(progress - float(free[0]), back - progress))


## 後手握在前手的哪一側；寫了 catch 的招式，放開之後（free 的一半起）抓回來握的是 catch 那一側。
static func shaft_side(def: Dictionary, progress := 0.0) -> int:
	var grip: Variant = def.get("grip")
	if not grip is Dictionary or hands(def) != 2:
		return 0
	var value: Variant = (grip as Dictionary).get("shaft_side", 0)
	var free: Variant = (grip as Dictionary).get("free")
	if free is Array and progress >= (float(free[0]) + float(free[1])) * 0.5:
		value = (grip as Dictionary).get("catch", value)
	return int(value) if _number(value) and float(value) in [-1.0, 1.0] else 0


## 後手離前手多遠（桿上幾像素，帶著在哪一側的正負號）；沒寫是 0，照手搆得到的地方挑。
static func apart(def: Dictionary) -> float:
	var grip: Variant = def.get("grip")
	return float(grip["apart"]) * shaft_side(def) if grip is Dictionary and (grip as Dictionary).has("apart") else 0.0


static func reaction(def: Dictionary) -> String:
	var feedback: Variant = def.get("feedback")
	if feedback is Dictionary and (feedback as Dictionary).get("reaction") is String:
		return str(feedback["reaction"])
	return "heavy" if int(def.get("stagger", 0)) >= 3 else "light"


## 命中聲的兩層：low 低頻悶擊、high 高頻（沒寫用招式的 sounds.hit）。
static func hit_layers(def: Dictionary) -> Array[StringName]:
	var feedback: Variant = def.get("feedback")
	var layers: Array[StringName] = []
	var high := StringName(str(MeleeModule.sounds_of(def)["hit"]))
	if feedback is Dictionary:
		if str((feedback as Dictionary).get("high", "")) != "":
			high = StringName(str(feedback["high"]))
		if str((feedback as Dictionary).get("low", "")) != "":
			layers.append(StringName(str(feedback["low"])))
	layers.append(high)
	return layers


# ---------------------------------------------------------------------------
# 資料檢查
# ---------------------------------------------------------------------------

## 新欄位的格式與數值（有寫才檢查；舊格式的招式照舊可以讀）。錯誤訊息帶「檔案/attacks/招式/欄位」。
static func problems(raw: Dictionary, source: String) -> PackedStringArray:
	var errors := PackedStringArray()
	var active := float(raw.get("active", 0.0)) if _number(raw.get("active")) else 0.0
	var recovery := float(raw.get("recovery", 0.0)) if _number(raw.get("recovery")) else 0.0
	if raw.has("follow"):
		if not _number(raw.follow) or float(raw.follow) <= 0.0 or float(raw.follow) > recovery + EPSILON:
			errors.append(source + "/follow must be a positive number no longer than recovery")
	if raw.has("hits"):
		errors.append_array(_hits_problems(raw.hits, active, source + "/hits"))
	if raw.has("body"):
		errors.append_array(_body_problems(raw.body, source + "/body"))
	if raw.has("path"):
		errors.append_array(_path_problems(raw.path, source + "/path"))
	if raw.has("feet"):
		errors.append_array(_feet_problems(raw.feet, source + "/feet"))
	if raw.has("spin"):
		errors.append_array(_spin_problems(raw.spin, source + "/spin"))
	if raw.has("whip_arc") and raw.whip_arc not in ["over", "under", "side"]:
		errors.append(source + "/whip_arc must be over, under or side")
	if raw.has("behind") and not _is_stretch(raw.behind):
		errors.append(source + "/behind must be [from, to] inside 0-1")
	if raw.has("grip"):
		var grip: Variant = raw.grip
		if not grip is Dictionary or not _number((grip as Dictionary).get("hands")) or int(grip.hands) not in [1, 2] or float(grip.hands) != floorf(float(grip.hands)):
			errors.append(source + "/grip/hands must be 1 or 2")
		else:
			for key: Variant in grip:
				if key not in ["hands", "shaft_side", "free", "catch", "apart"]:
					errors.append(source + "/grip has unknown fields")
			if grip.has("shaft_side") and (int(grip.hands) != 2 or not _number(grip.shaft_side) or float(grip.shaft_side) not in [-1.0, 1.0]):
				errors.append(source + "/grip/shaft_side must be -1 (tail) or 1 (front) on a two-handed move")
			if grip.has("apart") and (not grip.has("shaft_side") or not _number(grip.apart) or float(grip.apart) < 5.0 or float(grip.apart) > 40.0):
				errors.append(source + "/grip/apart must be 5-40 on a move with shaft_side")
			if grip.has("catch") and (not grip.has("free") or not _number(grip.catch) or float(grip.catch) not in [-1.0, 1.0]):
				errors.append(source + "/grip/catch must be -1 (tail) or 1 (front) on a move with free")
			if grip.has("free"):
				var free: Variant = grip.free
				if int(grip.hands) != 2 or not free is Array or (free as Array).size() != 2 or not _number(free[0]) or not _number(free[1]) \
						or float(free[0]) < 0.0 or float(free[1]) > 1.0 or float(free[1]) - float(free[0]) < FREE_BLEND * 2.0:
					errors.append(source + "/grip/free must be [from, to] inside 0-1 and at least %.2f long on a two-handed move" % (FREE_BLEND * 2.0))
	if raw.has("feedback"):
		errors.append_array(_feedback_problems(raw.feedback, raw, source + "/feedback"))
	return errors


## 完整格式（出貨的招式資料都要有）：六個欄位都要寫，姿勢要有 4～6 個關鍵點。
## 空手／拿槍時的預設近戰沒有近戰武器可握（手上是槍），不寫武器路徑（needs_path＝false）。
static func completeness_problems(raw: Dictionary, source: String, needs_path := true) -> PackedStringArray:
	var errors := PackedStringArray()
	for field in FIELDS:
		if field == "path" and not needs_path:
			continue
		if not raw.has(field):
			errors.append("%s/%s missing (every move carries follow, hits, body, path, grip and feedback)" % [source, field])
	var pose := str(raw.get("pose", "slash"))
	var actions: Variant = (load(POSES_PATH) as JSON).data.get("actions", {}) if ResourceLoader.exists(POSES_PATH) and load(POSES_PATH) is JSON else {}
	var action: Variant = (actions as Dictionary).get(POSE_PREFIX + pose) if actions is Dictionary else null
	if not action is Dictionary:
		errors.append("%s/pose %s%s not found in %s" % [source, POSE_PREFIX, pose, POSES_PATH])
	else:
		var count := ((action as Dictionary).get("keys", []) as Array).size()
		if count < POSE_KEYS.x or count > POSE_KEYS.y:
			errors.append("%s/pose %s%s has %d key poses; a move needs %d–%d" % [source, POSE_PREFIX, pose, count, POSE_KEYS.x, POSE_KEYS.y])
	return errors


static func _hits_problems(value: Variant, active: float, source: String) -> PackedStringArray:
	var errors := PackedStringArray()
	if not value is Array or (value as Array).is_empty() or (value as Array).size() > MAX_HITS:
		return PackedStringArray([source + " must list 1–%d hit windows" % MAX_HITS])
	var previous_end := -1.0
	for i in (value as Array).size():
		var hit: Variant = value[i]
		var where := "%s/%d" % [source, i]
		if not hit is Dictionary:
			errors.append(where + " must be an object")
			continue
		for key: Variant in hit:
			if key not in ["at", "length", "damage"]:
				errors.append("%s/%s unknown field" % [where, key])
		if not _number(hit.get("at")) or not _number(hit.get("length")) or float(hit.at) < 0.0 or float(hit.length) <= 0.0:
			errors.append(where + " needs at ≥ 0 and length > 0")
			continue
		if float(hit.at) + float(hit.length) > active + EPSILON:
			errors.append(where + " ends after the active phase")
		if float(hit.at) < previous_end - EPSILON:
			errors.append(where + " overlaps or precedes the previous window")
		previous_end = float(hit.at) + float(hit.length)
		if hit.has("damage") and (not _number(hit.damage) or float(hit.damage) <= 0.0 or float(hit.damage) != floorf(float(hit.damage)) or float(hit.damage) > 10000.0):
			errors.append(where + "/damage must be a positive integer")
	return errors


static func _body_problems(value: Variant, source: String) -> PackedStringArray:
	var errors := PackedStringArray()
	if not value is Dictionary:
		return PackedStringArray([source + " must be an object"])
	for key: Variant in value:
		if not BODY_LIMITS.has(key):
			errors.append("%s/%s unknown field" % [source, key])
		elif not _number(value[key]) or float(value[key]) < (BODY_LIMITS[key] as Vector2).x or float(value[key]) > (BODY_LIMITS[key] as Vector2).y:
			errors.append("%s/%s must be within %s" % [source, key, BODY_LIMITS[key]])
	return errors


static func _path_problems(value: Variant, source: String) -> PackedStringArray:
	var errors := PackedStringArray()
	if not value is Array or (value as Array).size() < PATH_KEYS.x or (value as Array).size() > PATH_KEYS.y:
		return PackedStringArray([source + " must have %d–%d keys" % [PATH_KEYS.x, PATH_KEYS.y]])
	var previous := -1.0
	for i in (value as Array).size():
		var key: Variant = value[i]
		var where := "%s/%d" % [source, i]
		if not key is Dictionary or not _number(key.get("t")) or not _number(key.get("angle")) or not _number(key.get("reach")):
			errors.append(where + " needs numeric t, angle and reach")
			continue
		for field: Variant in key:
			if field not in ["t", "angle", "reach", "tilt", "slide", "stop"]:
				errors.append("%s/%s unknown field" % [where, field])
		if float(key.t) <= previous or float(key.t) < 0.0 or float(key.t) > 1.0:
			errors.append(where + "/t must increase within 0–1")
		previous = float(key.t)
		if absf(float(key.angle)) > TAU:
			errors.append(where + "/angle must be within ±2π")
		if float(key.reach) < REACH_LIMITS.x or float(key.reach) > REACH_LIMITS.y:
			errors.append(where + "/reach must be within %s (the arm is about 14 rig units long)" % REACH_LIMITS)
		if key.has("tilt") and (not _number(key.tilt) or absf(float(key.tilt)) > TILT_LIMIT):
			errors.append(where + "/tilt must be a number within ±3π")
		if key.has("slide") and (not _number(key.slide) or float(key.slide) < 0.0 or float(key.slide) > SLIDE_LIMIT):
			errors.append(where + "/slide must be within 0–%d" % int(SLIDE_LIMIT))
		if key.has("stop") and not key.stop is bool:
			errors.append(where + "/stop must be true or false")
	if errors.is_empty() and (absf(float(value[0].t)) > EPSILON or absf(float(value[-1].t) - 1.0) > EPSILON):
		errors.append(source + " must start at t 0 and end at t 1")
	return errors


static func _spin_problems(value: Variant, source: String) -> PackedStringArray:
	var errors := PackedStringArray()
	if not value is Array or (value as Array).size() < SPIN_KEYS.x or (value as Array).size() > SPIN_KEYS.y:
		return PackedStringArray([source + " must have %d–%d keys" % [SPIN_KEYS.x, SPIN_KEYS.y]])
	var previous := -1.0
	for i in (value as Array).size():
		var key: Variant = value[i]
		var where := "%s/%d" % [source, i]
		if not key is Dictionary or not _number(key.get("t")):
			errors.append(where + " needs a numeric t")
			continue
		for field: Variant in key:
			if field == "stop":
				if not key.stop is bool:
					errors.append(where + "/stop must be true or false")
			elif field != "t" and field not in SPIN_FIELDS:
				errors.append("%s/%s unknown field" % [where, field])
			elif not _number(key[field]) or absf(float(key[field])) > TAU + EPSILON:
				errors.append("%s/%s must be a number within ±2π" % [where, field])
		if float(key.t) <= previous or float(key.t) < 0.0 or float(key.t) > 1.0:
			errors.append(where + "/t must increase within 0–1")
		previous = float(key.t)
	if errors.is_empty():
		for field in SPIN_FIELDS:
			if absf(float(value[0].get(field, 0.0))) > EPSILON or absf(sin(float(value[-1].get(field, 0.0)) * 0.5)) > 0.001:
				errors.append("%s/%s must start at 0 and end on a whole turn" % [source, field])
	return errors


static func _feet_problems(value: Variant, source: String) -> PackedStringArray:
	var errors := PackedStringArray()
	if not value is Dictionary:
		return PackedStringArray([source + " must be an object"])
	for key: Variant in value:
		if key == "settle":
			if not _number(value.settle) or float(value.settle) < 0.0 or float(value.settle) > 1.0:
				errors.append(source + "/settle must be within 0–1")
		elif key in ["front", "back"]:
			var step: Variant = value[key]
			if not step is Array or (step as Array).size() != 3 or not (_number(step[0]) and _number(step[1]) and _number(step[2])) 					or float(step[0]) < 0.0 or float(step[1]) > 1.0 or float(step[0]) >= float(step[1]) or absf(float(step[2])) > 24.0:
				errors.append("%s/%s must be [from, to, dx] with 0 ≤ from < to ≤ 1 and |dx| ≤ 24" % [source, key])
		else:
			errors.append("%s/%s unknown field" % [source, key])
	return errors


static func _feedback_problems(value: Variant, raw: Dictionary, source: String) -> PackedStringArray:
	var errors := PackedStringArray()
	if not value is Dictionary:
		return PackedStringArray([source + " must be an object"])
	for key: Variant in value:
		if key not in ["reaction", "low", "high"]:
			errors.append("%s/%s unknown field" % [source, key])
	var react: Variant = value.get("reaction")
	if not react is String or not REACTIONS.has(react):
		errors.append(source + "/reaction must be light or heavy")
	elif _number(raw.get("stagger", 2)) and ((react == "heavy") != (int(raw.get("stagger", 2)) >= 3)):
		errors.append(source + "/reaction must match stagger (heavy ⇔ stagger ≥ 3)")
	for key: String in ["low", "high"]:
		if value.has(key) and (not value[key] is String or not Sfx.has_named(StringName(value[key]))):
			errors.append("%s/%s unknown sound" % [source, key])
	return errors


static func _number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))
