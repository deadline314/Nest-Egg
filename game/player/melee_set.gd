class_name MeleeSet
extends RefCounted
## 一組近戰招式：combo（連段順序）＋ attacks（招式表）。前搖、出招、收招、判定形狀、前衝、命中取消窗口都是資料。
## 預設那組是 data/feel/melee.json（MeleeData 轉接）；每把近戰武器各有一份 data/melee/<id>.json。
## 資料缺漏或損毀時記錄「檔案、招式、欄位」並退回內建的安全預設（單一輕斬），不崩潰。

const FIELDS: PackedStringArray = ["windup", "active", "recovery", "cancel_after", "damage", "range", "advance", "move_scale", "stagger", "impact", "knockback", "event", "trail", "sounds",
		"shape", "height", "arc_degrees", "min_range", "aim_follow", "sweep", "hitstop", "pose", "impact_fx", "guard_cost",
		"follow", "hits", "body", "path", "grip", "feedback", "feet", "spin", "whip_arc", "behind", "butt", "contact_span",
		"evade_after", "evade_windup", "lift", "hop", "plunge", "coil", "yank", "slip", "answer", "meet", "clear", "auto", "reverse"]  # 最後一行是 NE-277 的完整招式欄位（feet 是 NE-488 的踏步，選用），說明見 MeleeMove；其後是取消與空中（見 _link_field_problems）
## Broad authoring bounds, preserving every existing attack's balance values.
const COMBO_WINDOW_MAX := 2.0
const NUMERIC_LIMITS := {
	"windup": 5.0, "active": 5.0, "recovery": 5.0, "cancel_after": 5.0,
	"damage": 10000.0, "range": 512.0, "advance": 10000.0, "move_scale": 1.0,
	"stagger": 1000.0, "impact": 100.0, "height": 512.0, "arc_degrees": 360.0,
	"min_range": 512.0, "hitstop": 0.25, "guard_cost": 100.0,
}
const KNOCKBACK_COMPONENT_MAX := 10000.0
const TRAIL_NUMERIC_LIMITS := {"radius": 512.0, "arc": 360.0, "width": 64.0}
## 判定形狀：box＝面前的矩形（range 長 × height 高）；arc＝以身體為圓心、半徑 range 的扇形（arc_degrees 為總角度，360＝繞身一圈）。
const SHAPES: PackedStringArray = ["box", "arc"]
## 軌跡樣式：arc 弧形揮砍、thrust 沿揮擊方向的直線刺擊、lash 甩動的鞭痕；命中與揮擊特效種類見 MeleeFx.KINDS。
const TRAIL_STYLES: PackedStringArray = ["arc", "thrust", "lash"]
## 軌跡的限制：持續秒數範圍、峰值亮度上限（HDR 泛光下不過曝）、同時最多幾條。
const TRAIL_LIFE_RANGE := Vector2(0.08, 0.2)
const TRAIL_BRIGHTNESS_MAX := 2.2
## 判定框高度的預設值 0 ＝ 用角色身高。
const DEFAULT_ATTACK := {"windup": 0.05, "active": 0.06, "recovery": 0.16, "cancel_after": 0.05, "damage": 2, "range": 26.0, "advance": 0.0, "move_scale": 0.4, "stagger": 2, "impact": 6.0,
		"knockback": [180.0, -60.0], "event": "player_melee_hit", "trail": {"radius": 20.0, "arc": 130.0, "life": 0.09, "width": 3.0, "brightness": 1.7, "afterimage": true},
		"sounds": {"swing": "melee_swing", "hit": "melee_hit"},
		"shape": "box", "height": 0.0, "arc_degrees": 120.0, "min_range": 0.0, "aim_follow": false, "sweep": false, "hitstop": 0.0, "pose": "slash", "impact_fx": "slash", "guard_cost": 0.0}

var path := ""
var _data: Dictionary = {}
var _guard: Dictionary = {}
var _ready_pose := Vector3.INF
var _loaded := false
var _load_errors := PackedStringArray()


func _init(p_path: String) -> void:
	path = p_path


func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var raw: Variant = read(path)
	_load_errors = definition_problems(raw, path)
	if not _load_errors.is_empty():
		for error in _load_errors:
			push_error("[MeleeSet] " + error + "; using safe default attack")
		_data = {"combo": ["light"], "combo_window": 0.5, "attacks": {"light": DEFAULT_ATTACK.duplicate(true)}}
		return
	_data = raw
	_guard = {}
	if _data.has("guard"):
		var issues := _guard_problems(_data["guard"], path + "/guard")
		if issues.is_empty():
			_guard = (_data["guard"] as Dictionary).merged({"aim_follow": false})
		for issue in issues:
			push_error("[MeleeSet] %s; guarding with the forearm shield instead" % issue)
	var ready: Variant = _data.get("ready")
	_ready_pose = Vector3.INF
	if ready != null:
		if ready is Array and ready.size() == 3 and _number(ready[0]) and _number(ready[1]) and _number(ready[2]) \
				and absf(ready[0]) <= 12.0 and ready[1] >= 3.0 and ready[1] <= 14.0 and absf(ready[2]) <= PI:
			_ready_pose = Vector3(ready[0], ready[1], ready[2])
		else:
			push_warning("[MeleeSet] %s/ready invalid; using the standard carry pose" % path)


## 讀一份招式組。extends 寫另一組的名字時，只寫不一樣的地方，其餘照那一組（重鑄後的武器用）。
static func read(source: String) -> Variant:
	var json: JSON = load(source) as JSON if ResourceLoader.exists(source) else null
	if json == null or not json.data is Dictionary or not json.data.has("extends"):
		return json.data if json != null else null
	var base := source.get_base_dir().path_join("%s.json" % json.data["extends"])
	var under: Variant = null if base == source else read(base)
	if not under is Dictionary:
		push_error("[MeleeSet] %s/extends cannot be read: %s" % [source, base])
		return null
	var merged := _overlay(under, json.data)
	merged.erase("extends")
	return merged


static func _overlay(under: Dictionary, over: Dictionary) -> Dictionary:
	var merged := under.duplicate(true)
	for key: Variant in over:
		merged[key] = _overlay(merged[key], over[key]) if merged.get(key) is Dictionary and over[key] is Dictionary else over[key]
	return merged


func reload() -> void:
	_loaded = false
	_ready_pose = Vector3.INF
	_data = {}
	_load_errors.clear()
	_ensure_loaded()


func combo(extended := false) -> Array:
	_ensure_loaded()
	var list: Variant = _data.get("combo", [])
	var result: Array = (list as Array).duplicate() if typeof(list) == TYPE_ARRAY and not (list as Array).is_empty() else ["light_1"]
	var extension: Variant = _data.get("extension", {})
	if extended and extension is Dictionary and not extension_upgrade().is_empty():
		var id := str(extension.get("attack", ""))
		var tail := live_attack(id)
		var problems := _attack_problems(tail, "%s/attacks/%s" % [path, id])
		problems.append_array(_tail_role_problems(tail, "%s/attacks/%s" % [path, id]))
		for problem in problems:
			push_error("[MeleeSet] " + problem + "; refusing unsafe extension")
		if problems.is_empty() and not tail.is_empty() and not result.has(id):
			result.append(id)
	return result


func extension_upgrade() -> StringName:
	_ensure_loaded()
	var extension: Variant = _data.get("extension", {})
	return StringName(str(extension.get("upgrade", ""))) if extension is Dictionary else &""


func extension_attack() -> String:
	_ensure_loaded()
	var extension: Variant = _data.get("extension", {})
	return str(extension.get("attack", "")) if extension is Dictionary else ""


## 這把武器拿在手上時的待機聲（音效庫的 id；沒有就回傳空字串）。
func idle_sound() -> StringName:
	_ensure_loaded()
	return StringName(str(_data.get("idle_sound", "")))


## 拿這把武器格擋時的聲音：kind 是 block（擋下）或 parry（完美格擋）。資料沒寫就回傳 fallback（臂盾的聲音）。
func guard_sound(kind: String, fallback: StringName) -> StringName:
	_ensure_loaded()
	var sounds: Variant = _data.get("guard_sounds")
	return StringName(str(sounds.get(kind, fallback))) if sounds is Dictionary else fallback


## Local carry offset from the shoulder and blade direction (x, y, angle).
func ready_pose() -> Vector3:
	_ensure_loaded()
	return _ready_pose


## Visible damaging portion along the weapon's local x axis, in world pixels from the grip.
## Optional for data-only/fallback weapons; a soft whip uses its actual whole rope instead.
## 招式可以自己寫一段（def）：錘從頭頂砸下來時，近身的人是被柄打到的。
func contact_span(def: Dictionary = {}) -> Vector2:
	_ensure_loaded()
	var span: Variant = def.get("contact_span", _data.get("contact_span"))
	return Vector2(float(span[0]), float(span[1])) if span != null else Vector2(-512.0, 512.0)


func combo_window() -> float:
	_ensure_loaded()
	var value: Variant = _data.get("combo_window", 0.5)
	if not _number(value) or float(value) <= 0.0 or float(value) > COMBO_WINDOW_MAX:
		push_error("[MeleeSet] %s/combo_window outside finite (0,%s]; using 0.5" % [path, COMBO_WINDOW_MAX])
		return 0.5
	return float(value)


## 用這把武器格擋的動作（MeleeGuard）；沒寫就是空的，照舊用臂盾擋。
func guard() -> Dictionary:
	_ensure_loaded()
	return _guard


## 打在人身上留下哪一種痕跡（MeleeMark.KINDS）；沒寫就只有火花。
func mark() -> String:
	_ensure_loaded()
	return str(_data.get("mark", ""))


## 刀身會燒：砍開金屬的時候邊會燒紅（MeleeMark）。
func mark_hot() -> bool:
	_ensure_loaded()
	return bool(_data.get("mark_hot", false))


## 連段一刀接一刀，不回持刀姿勢（MeleeFlow）。
func flows() -> bool:
	_ensure_loaded()
	return bool(_data.get("flow", false))


## 某一招的即時資料（實驗室直接改這份就會影響下一次出招）；不存在回傳空字典。
func live_attack(id: String) -> Dictionary:
	_ensure_loaded()
	var attacks: Dictionary = _data.get("attacks", {})
	return attacks[id] if attacks.has(id) and typeof(attacks[id]) == TYPE_DICTIONARY else {}


## 某一招的資料（缺欄位補預設）；招式不存在時回傳預設並記錄。
func attack(id: String, frozen_paid_tail := false) -> Dictionary:
	_ensure_loaded()
	var attacks: Dictionary = _data.get("attacks", {})
	var result := DEFAULT_ATTACK.duplicate(true)
	var paid_tail := frozen_paid_tail or (not extension_attack().is_empty() and id == extension_attack())
	if not attacks.has(id) or typeof(attacks[id]) != TYPE_DICTIONARY:
		if paid_tail:
			push_error("[MeleeSet] %s/attacks/%s paid tail missing; refusing swing, no free fallback" % [path, id])
			return {}
		push_error("[MeleeSet] %s 沒有招式「%s」，改用預設" % [path, id])
		return result
	var problems := _attack_problems(attacks[id], "%s/attacks/%s" % [path, id])
	if paid_tail:
		problems.append_array(_tail_role_problems(attacks[id], "%s/attacks/%s" % [path, id]))
	if not problems.is_empty():
		for problem in problems:
			push_error("[MeleeSet] " + problem + ("; refusing paid tail, no free fallback" if paid_tail else "; using safe default attack"))
		return {} if paid_tail else result
	for key: String in (attacks[id] as Dictionary).keys():
		if not key.begins_with("_"):
			result[key] = (attacks[id] as Dictionary)[key]
	return result


## 整組的一次完整連段秒數與平均傷害率（說明與平衡檢查用）。
func damage_per_second(sequence: Array = []) -> float:
	var total_damage := 0.0
	var total_time := 0.0
	for id: Variant in (combo() if sequence.is_empty() else sequence):
		var def := attack(str(id))
		if def.is_empty():
			continue
		total_damage += float(def["damage"])
		total_time += float(def["windup"]) + float(def["active"]) + float(def["recovery"])
	return total_damage / maxf(0.01, total_time)


## 這組裡最遠的攻擊距離。
func max_range(sequence: Array = []) -> float:
	var best := 0.0
	for id: Variant in (combo() if sequence.is_empty() else sequence):
		var def := attack(str(id))
		if not def.is_empty():
			best = maxf(best, float(def["range"]))
	return best


## Validate raw JSON before casts or indexing; errors retain source/attack/field.
static func definition_problems(raw: Variant, source: String) -> PackedStringArray:
	var errors := PackedStringArray()
	if not raw is Dictionary or not raw.get("attacks") is Dictionary:
		return PackedStringArray([source + "/attacks must be an object"])
	for key: Variant in raw:
		if not key is String or (key not in ["combo", "combo_window", "attacks", "extension", "idle_sound", "guard_sounds", "hold", "contact_span", "ready", "links", "flow", "guard", "mark", "mark_hot"] and not key.begins_with("_")):
			errors.append("%s/%s unknown field" % [source, key])
	if raw.has("mark") and (not raw["mark"] is String or not MeleeMark.KINDS.has(raw["mark"])):
		errors.append("%s/mark must be one of %s" % [source, ", ".join(MeleeMark.KINDS)])
	if raw.has("mark_hot") and not raw["mark_hot"] is bool:
		errors.append(source + "/mark_hot must be true or false")
	if raw.has("flow") and not raw["flow"] is bool:
		errors.append(source + "/flow must be true or false")
	if raw.has("guard_sounds"):
		var sounds: Variant = raw["guard_sounds"]
		if not sounds is Dictionary or sounds.size() != 2 or not sounds.get("block") is String or not sounds.get("parry") is String:
			errors.append(source + "/guard_sounds must have exactly block and parry as sound names")
	errors.append_array(_span_problems(raw, source))
	var attacks: Dictionary = raw.attacks
	var combo: Variant = raw.get("combo")
	if not combo is Array or combo.is_empty():
		errors.append(source + "/combo must be a nonempty array")
	else:
		for id: Variant in combo:
			if not id is String or id.is_empty() or not attacks.has(id):
				errors.append("%s/combo unknown attack: %s" % [source, id])
	if not _number(raw.get("combo_window", 0.5)) or float(raw.get("combo_window", 0.5)) <= 0.0 or float(raw.get("combo_window", 0.5)) > COMBO_WINDOW_MAX:
		errors.append(source + "/combo_window must be finite in (0,%s]" % COMBO_WINDOW_MAX)
	for id: Variant in attacks:
		if not id is String or id.is_empty():
			errors.append("%s/attacks invalid id: %s" % [source, id])
			continue
		errors.append_array(_attack_problems(attacks[id], "%s/attacks/%s" % [source, id]))
		if attacks[id] is Dictionary and attacks[id].has("slip") and (not attacks[id].slip is String or not attacks.get(attacks[id].slip) is Dictionary or attacks[attacks[id].slip].has("slip")):
			errors.append("%s/attacks/%s/slip must name the plain move used when there is nobody to slip past" % [source, id])
	if raw.has("guard"):
		errors.append_array(_guard_problems(raw.guard, source + "/guard"))
	if raw.has("hold"):
		errors.append_array(_hold_problems(raw.hold, raw, source + "/hold"))
	if raw.has("links"):
		errors.append_array(_links_problems(raw.links, raw, source + "/links"))
	if raw.has("extension"):
		var extension: Variant = raw.extension
		if not extension is Dictionary:
			errors.append(source + "/extension must be an object")
		else:
			for key: Variant in extension:
				if key not in ["upgrade", "attack"]:
					errors.append("%s/extension/%s unknown field" % [source, key])
			var upgrade: Variant = extension.get("upgrade")
			var id: Variant = extension.get("attack")
			if not upgrade is String or upgrade.is_empty():
				errors.append(source + "/extension/upgrade must name an upgrade")
			if not id is String or not attacks.get(id) is Dictionary or (combo is Array and combo.has(id)):
				errors.append(source + "/extension/attack must name a distinct tail")
			else:
				errors.append_array(_tail_role_problems(attacks[id], "%s/attacks/%s" % [source, id]))
	return errors


## 按住招式（NE-277）：attack 指到招式表裡、不在連段也不是付費尾招的一招；mode 是 charge（蓄力，前搖到了還按著就繼續蓄，
## 最多 max 秒，蓄滿用 full_damage）、sustain（持續，出招到了還按著就維持最多 max 秒，每 interval 秒判定一次；
## 停在 hold_at 的動作進度）、repeat（重複，按著就一直出這一招）或 grab（捲住，按著繃緊、放開或滿 max 秒就接
## release 那一招，沒捲到就收回來）；hint 是一句說明。
## 格擋數字的上限（下限都是 0）：移動與震退的倍率、跟著準星轉幾成、頂飛的速度、錘頭被推出去幾像素。
const GUARD_LIMITS := {"move": 1.5, "push": 3.0, "aim": 1.5, "launch": 600.0, "ram": 14.0, "tap": 1.0, "counter": 3.0, "pull": 400.0, "screen": 24.0, "heat": 0.6}
const HOLD_MODES: PackedStringArray = ["charge", "sustain", "repeat", "grab"]
const HOLD_MAX_SECONDS := 3.0


static func _hold_problems(raw: Variant, data: Dictionary, source: String) -> PackedStringArray:
	var errors := PackedStringArray()
	if not raw is Dictionary:
		return PackedStringArray([source + " must be an object"])
	for key: Variant in raw:
		if key not in ["attack", "mode", "max", "interval", "full_damage", "release", "hold_at", "hint"]:
			errors.append("%s/%s unknown field" % [source, key])
	var id: Variant = raw.get("attack")
	var attacks: Variant = data.get("attacks")
	var combo: Variant = data.get("combo")
	var extension: Variant = data.get("extension")
	if not id is String or not attacks is Dictionary or not (attacks as Dictionary).get(id) is Dictionary:
		errors.append(source + "/attack must name a move in attacks")
	elif (combo is Array and (combo as Array).has(id)) or (extension is Dictionary and (extension as Dictionary).get("attack") == id):
		errors.append(source + "/attack must be its own move, not a combo step or the paid tail")
	var mode: Variant = raw.get("mode")
	if not mode is String or not HOLD_MODES.has(mode):
		errors.append(source + "/mode must be charge, sustain, repeat or grab")
	elif mode != "repeat" and (not _number(raw.get("max")) or float(raw.max) <= 0.0 or float(raw.max) > HOLD_MAX_SECONDS):
		errors.append(source + "/max must be in (0,%s] seconds" % HOLD_MAX_SECONDS)
	if mode == "sustain" and (not _number(raw.get("interval")) or float(raw.interval) < 0.05 or float(raw.interval) > 1.0):
		errors.append(source + "/interval must be within 0.05–1 seconds")
	if mode == "charge" and (not _number(raw.get("full_damage")) or float(raw.full_damage) <= 0.0 or float(raw.full_damage) != floorf(float(raw.full_damage)) or float(raw.full_damage) > 10000.0):
		errors.append(source + "/full_damage must be a positive integer")
	var release: Variant = raw.get("release")
	if (mode == "grab") != raw.has("release"):
		errors.append(source + "/release goes with mode grab")
	elif mode == "grab" and not (release is String and attacks is Dictionary and (attacks as Dictionary).get(release) is Dictionary and bool(attacks[release].get("yank", false)) and attacks.get(id) is Dictionary and bool(attacks[id].get("coil", false))):
		errors.append(source + "/attack must be a coil move and /release a yank move")
	if raw.has("hold_at") and (not _number(raw.hold_at) or float(raw.hold_at) < 0.4 or float(raw.hold_at) > 0.7):
		errors.append(source + "/hold_at must be within the active part 0.4–0.7")
	if not raw.get("hint") is String or str(raw.get("hint")).strip_edges().is_empty() or str(raw.hint).length() > 24:
		errors.append(source + "/hint must be one short sentence (1–24 characters)")
	return errors


## 這把武器的按住招式設定（見 _hold_problems）；沒有或資料有誤回傳空字典。
func hold() -> Dictionary:
	_ensure_loaded()
	var spec: Variant = _data.get("hold")
	if not spec is Dictionary or not _hold_problems(spec, _data, path).is_empty():
		return {}
	return spec


## 從別的動作接進來的招式（NE-237）：links.dash＝閃避中或剛閃避完按近戰（取代連段第一下，之後照常接第二下），
## links.air＝人在空中時按近戰（自己一招，落地後從第一下重新開始）。沒寫就用連段的第一下。
const LINKS: PackedStringArray = ["dash", "air"]


static func _links_problems(raw: Variant, data: Dictionary, source: String) -> PackedStringArray:
	var errors := PackedStringArray()
	if not raw is Dictionary:
		return PackedStringArray([source + " must be an object"])
	var combo: Variant = data.get("combo")
	var extension: Variant = data.get("extension")
	for key: Variant in raw:
		if not key is String or not LINKS.has(key):
			errors.append("%s/%s unknown field" % [source, key])
			continue
		var id: Variant = raw[key]
		if not id is String or not data.attacks.get(id) is Dictionary:
			errors.append("%s/%s must name a move in attacks" % [source, key])
		elif (combo is Array and combo.has(id)) or (extension is Dictionary and extension.get("attack") == id):
			errors.append("%s/%s must be its own move, not a combo step or the paid tail" % [source, key])
	return errors


## kind（LINKS）對應的招式 id；沒有回傳空字串。
func link(kind: String) -> String:
	_ensure_loaded()
	var links: Variant = _data.get("links")
	return str(links.get(kind, "")) if links is Dictionary else ""


## links 用到的全部招式 id（工具與測試逐招檢查用）。
func link_moves() -> Array:
	return Array(LINKS).map(link).filter(func(id: String) -> bool: return not id.is_empty())


## 選用欄位：evade_after 收招幾秒後可以閃避或起跳離開（揮空也算；不寫＝只有命中後的 cancel_after）、
## evade_windup 前搖中可以閃避離開（已付的電量不退）、lift 在空中出手時往上托的速度（一次離地只托一次）、
## hop 站在地上時一開始就往上跳的速度（配 plunge 用：躍起再扎下來）、plunge 在空中時舉著武器以這個速度下墜，落地才出手、
## slip 滑到踉蹌的人背後才出手（SlipPast），面前沒有這種人就改出這裡寫的那一招、
## clear 離他的身體幾像素（滑到背後停在哪、打中後頂開到多遠；不寫用預設）、auto 上一下打到人才有這一下，而且不用再按、
## reverse 這一招反手握（刀尖從小指那邊出來），[從, 到] 是動作進度的哪一段把刀轉回正握；接這一招的時候刀在手裡轉過來、
## answer 格擋後的反擊：不花電、打出去之前不會受傷；meet 撥開他的武器時，刀身從哪裡滑到哪裡碰著它（0 握把～1 刃尖）、
## coil 打中就捲住（鞭）、yank 拉捲住的東西；沒捲到就輪不到它，連段從第一下重來（WhipCatch）。
static func _link_field_problems(raw: Dictionary, recovery: float, source: String) -> PackedStringArray:
	var errors := PackedStringArray()
	if raw.has("evade_after") and (not _number(raw.evade_after) or float(raw.evade_after) < 0.0 or float(raw.evade_after) > recovery):
		errors.append(source + "/evade_after must be within recovery")
	for field: String in ["evade_windup", "coil", "yank", "butt", "answer", "auto"]:
		if raw.has(field) and not raw[field] is bool:
			errors.append("%s/%s must be boolean" % [source, field])
	if raw.has("meet") and not (raw.meet is Array and (raw.meet as Array).size() == 2 and raw.meet.all(func(value: Variant) -> bool: return _number(value) and float(value) >= 0.0 and float(value) <= 1.0)):
		errors.append(source + "/meet must be [from, to] inside 0-1")
	if raw.has("reverse") and not (raw.reverse is Array and (raw.reverse as Array).size() == 2 and raw.reverse.all(_number) and 0.0 < float(raw.reverse[0]) and float(raw.reverse[0]) < float(raw.reverse[1]) and float(raw.reverse[1]) <= 1.0):
		errors.append(source + "/reverse must be [from, to] inside 0-1")
	for field: String in ["lift", "hop", "plunge", "clear"]:
		if raw.has(field) and (not _number(raw[field]) or float(raw[field]) <= 0.0 or float(raw[field]) > 1000.0):
			errors.append("%s/%s must be in (0,1000]" % [source, field])
	return errors


## 按住招式的說明（沒有回傳空字串）。
func hold_hint() -> String:
	return str(hold().get("hint", ""))


## The same role constraints apply to initial validation and every live swing.
## Missing ordinary moves retain their fallback; a paid commitment never does.
static func _tail_role_problems(raw: Variant, source: String) -> PackedStringArray:
	var errors := PackedStringArray()
	if not raw is Dictionary:
		return PackedStringArray([source + " paid tail must be an object"])
	if not _number(raw.get("guard_cost")) or float(raw.guard_cost) <= 0.0 or float(raw.guard_cost) > NUMERIC_LIMITS.guard_cost:
		errors.append(source + "/guard_cost tail must have a positive cost within the supported bound")
	if not _number(raw.get("cancel_after")) or not _number(raw.get("recovery")) or raw.cancel_after != raw.recovery:
		errors.append(source + "/cancel_after tail must pay full recovery")
	if raw.has("evade_after") or raw.has("evade_windup"):
		errors.append(source + "/evade fields are not allowed on a paid tail")
	return errors


static func _number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))


static func _span_problems(raw: Dictionary, source: String) -> PackedStringArray:
	var errors := PackedStringArray()
	if raw.has("contact_span"):
		var span: Variant = raw["contact_span"]
		if not span is Array or span.size() != 2 or not _number(span[0]) or not _number(span[1]):
			errors.append(source + "/contact_span must contain two finite numbers")
		elif float(span[0]) >= float(span[1]) or absf(float(span[0])) > 512.0 or absf(float(span[1])) > 512.0:
			errors.append(source + "/contact_span must be increasing within [-512,512]")
	return errors


static func _attack_problems(raw: Variant, source: String) -> PackedStringArray:
	var errors := PackedStringArray()
	if not raw is Dictionary:
		return PackedStringArray([source + " must be an object"])
	for key: Variant in raw:
		if not key is String or (not FIELDS.has(key) and not key.begins_with("_")):
			errors.append("%s/%s unknown field" % [source, key])
	errors.append_array(_span_problems(raw, source))
	var d := DEFAULT_ATTACK.duplicate(true)
	d.merge(raw, true)
	for field: String in ["windup", "active", "recovery", "cancel_after", "damage", "range", "advance", "move_scale", "stagger", "impact", "height", "arc_degrees", "min_range", "hitstop", "guard_cost"]:
		if not _number(d[field]):
			errors.append("%s/%s must be a finite number" % [source, field])
	for field: String in NUMERIC_LIMITS:
		if _number(d[field]) and absf(float(d[field])) > float(NUMERIC_LIMITS[field]):
			errors.append("%s/%s exceeds supported magnitude %s" % [source, field, NUMERIC_LIMITS[field]])
	# Stop before arithmetic/coercion on invalid values.
	if not errors.is_empty():
		return errors
	for field: String in ["windup", "active", "recovery", "damage", "range"]:
		if not raw.has(field) or float(d[field]) <= 0.0:
			errors.append("%s/%s must be positive" % [source, field])
	for field: String in ["cancel_after", "stagger", "impact", "height", "min_range", "hitstop", "guard_cost"]:
		if float(d[field]) < 0.0:
			errors.append("%s/%s cannot be negative" % [source, field])
	for field: String in ["damage", "stagger"]:
		if float(d[field]) != floorf(float(d[field])) or float(d[field]) >= 9223372036854775808.0:
			errors.append("%s/%s must be a representable integer" % [source, field])
	if not is_finite(float(d.windup) + float(d.active) + float(d.recovery)):
		errors.append(source + "/recovery total duration must be finite")
	if float(d.cancel_after) > float(d.recovery):
		errors.append(source + "/cancel_after exceeds recovery")
	if float(d.min_range) >= float(d.range):
		errors.append(source + "/min_range must be below range")
	if float(d.guard_cost) > 100.0:
		errors.append(source + "/guard_cost exceeds 100")
	if float(d.move_scale) < 0.0 or float(d.move_scale) > 1.0:
		errors.append(source + "/move_scale must be in 0–1")
	if float(d.arc_degrees) <= 0.0 or float(d.arc_degrees) > 360.0:
		errors.append(source + "/arc_degrees must be in (0,360]")
	if not d.knockback is Array or d.knockback.size() != 2 or not _number(d.knockback[0]) or not _number(d.knockback[1]):
		errors.append(source + "/knockback must have two finite numbers")
	elif absf(float(d.knockback[0])) > KNOCKBACK_COMPONENT_MAX or absf(float(d.knockback[1])) > KNOCKBACK_COMPONENT_MAX:
		errors.append("%s/knockback exceeds component magnitude %s" % [source, KNOCKBACK_COMPONENT_MAX])
	for field: String in ["aim_follow", "sweep"]:
		if not d[field] is bool:
			errors.append("%s/%s must be boolean" % [source, field])
	for field: String in ["pose", "shape", "impact_fx", "event"]:
		if not d[field] is String:
			errors.append("%s/%s must be a string" % [source, field])
	if not errors.is_empty():
		return errors
	if not SHAPES.has(d.shape):
		errors.append(source + "/shape unknown shape")
	if not MeleeFx.KINDS.has(d.impact_fx):
		errors.append(source + "/impact_fx unknown effect")
	if d.event is String and not d.event.is_empty() and not Feel.has_event(StringName(d.event)):
		errors.append(source + "/event unknown feedback: " + d.event)
	if not d.sounds is Dictionary:
		errors.append(source + "/sounds must be an object")
	else:
		for key: Variant in d.sounds:
			if key not in ["windup", "swing", "hit"] or not d.sounds[key] is String or not Sfx.has_named(StringName(d.sounds[key])):
				errors.append("%s/sounds/%s unknown sound" % [source, key])
	errors.append_array(MeleeMove.problems(raw, source))
	errors.append_array(_link_field_problems(raw, float(d.recovery), source))
	if not raw.get("trail") is Dictionary:
		errors.append(source + "/trail must be an object")
	else:
		var trail: Dictionary = raw.trail
		for key: Variant in trail:
			if key not in ["radius", "arc", "life", "width", "brightness", "afterimage", "color", "style", "edge_width", "heat", "upright"]:
				errors.append("%s/trail/%s unknown field" % [source, key])
		for field: String in ["radius", "arc", "life", "width", "brightness"]:
			if not _number(trail.get(field)) or float(trail[field]) <= 0.0:
				errors.append("%s/trail/%s must be finite and positive" % [source, field])
		for field: String in TRAIL_NUMERIC_LIMITS:
			if _number(trail.get(field)) and absf(float(trail[field])) > float(TRAIL_NUMERIC_LIMITS[field]):
				errors.append("%s/trail/%s exceeds supported magnitude %s" % [source, field, TRAIL_NUMERIC_LIMITS[field]])
		if _number(trail.get("life")) and (float(trail.life) < TRAIL_LIFE_RANGE.x - 0.0001 or float(trail.life) > TRAIL_LIFE_RANGE.y + 0.0001):
			errors.append(source + "/trail/life outside supported range")
		if _number(trail.get("brightness")) and float(trail.brightness) > TRAIL_BRIGHTNESS_MAX:
			errors.append(source + "/trail/brightness exceeds supported maximum")
		if trail.has("edge_width") and (not _number(trail.edge_width) or float(trail.edge_width) <= 0.0 or float(trail.edge_width) > 12.0):
			errors.append(source + "/trail/edge_width must be between 0 and 12 pixels")
		if trail.has("heat") and (not _number(trail.heat) or float(trail.heat) <= 0.0 or float(trail.heat) > 0.6):
			errors.append(source + "/trail/heat must be between 0 and 0.6 seconds")
		if not trail.get("upright", false) is bool:
			errors.append(source + "/trail/upright must be boolean")
		if not trail.get("afterimage", false) is bool:
			errors.append(source + "/trail/afterimage must be boolean")
		if not trail.get("color", "#35e0ff") is String or not str(trail.get("color", "#35e0ff")).is_valid_html_color():
			errors.append(source + "/trail/color must be an HTML color")
		if not trail.get("style", "arc") is String or not TRAIL_STYLES.has(trail.get("style", "arc")):
			errors.append(source + "/trail/style unknown style")
	return errors


func validate() -> PackedStringArray:
	_ensure_loaded()
	var errors := _load_errors.duplicate()
	errors.append_array(definition_problems(_data, path))
	# 出貨的招式要是完整格式（NE-277）：每一招都帶齊四段、判定、身體、武器路徑、握法與回饋。
	var attacks: Variant = _data.get("attacks", {})
	if attacks is Dictionary:
		for id: Variant in attacks:
			if attacks[id] is Dictionary:
				errors.append_array(MeleeMove.completeness_problems(attacks[id], "%s/attacks/%s" % [path, id], path.begins_with(MeleeData.PROFILE_DIR)))
	if not idle_sound().is_empty() and not Sfx.has_sound(idle_sound()):
		errors.append("%s 的 idle_sound 引用不存在的聲音「%s」" % [path, idle_sound()])
	for kind: String in ["block", "parry"]:
		var guard := guard_sound(kind, &"player_block")
		if not Sfx.has_sound(guard):
			errors.append("%s 的 guard_sounds/%s 引用不存在的聲音「%s」" % [path, kind, guard])
	return errors


## 格擋動作：path、grip 與招式同格式；move 移動倍率、push 被震退的倍率、aim 跟著準星上下轉幾成、times 每一段幾秒、
## stance 站定時兩隻腳往前後多踩幾像素、launch 完美格擋把面前的人頂飛的速度、ram 那時錘頭被活塞推出去幾像素、
## tap 只能按一下（甩空後幾秒不能再擋）、counter 丟回去的傷害是一般反彈的幾倍、pull 把近戰的人扯倒的速度、
## meet 去接對方打過來的武器（高低跟著變，碰到就架住）：[碰在握把到刃尖的哪裡, 轉成跟它垂直幾成]、
## dig 站定之外再踩出去幾像素：{struck 被打那一下, counter 反擊}，各是 [前腳, 後腳]、slip.turn 反擊到這個進度時已經在他背後、轉過來面對他、
## heat 反擊切過去時刀光留幾秒、answer 完美格擋擋下近身的一擊時直接出的那一招（attacks 裡寫 answer: true 的），
## snag 捲到人時反擊改用的 pose 與 path（分段的時間與三個交接的姿勢都和原本一樣）。
static func _guard_problems(raw: Variant, source: String) -> PackedStringArray:
	if not raw is Dictionary or not (raw as Dictionary).get("path") is Array or not (raw as Dictionary).get("pose") is String:
		return PackedStringArray([source + " needs a path and a pose"])
	var def: Dictionary = raw
	for key: Variant in def:
		if key not in ["pose", "path", "grip", "move", "push", "aim", "times", "stance", "launch", "ram", "tap", "counter", "pull", "snag", "slip", "brace", "screen", "meet", "dig", "heat", "answer"]:
			return PackedStringArray(["%s/%s unknown field" % [source, key]])
	var errors := MeleeMove.problems(def, source)
	if def.has("brace") and not def["brace"] is bool:
		errors.append(source + "/brace must be boolean")
	var meet: Variant = def.get("meet", [0, 0])
	if not meet is Array or (meet as Array).size() != 2 or (meet as Array).any(func(value: Variant) -> bool: return not _number(value) or float(value) < 0.0 or float(value) > 1.0):
		errors.append(source + "/meet must be two numbers between 0 and 1")
	for field: String in ["snag", "slip"]:
		var other: Variant = def.get(field, {"pose": "", "path": []})
		if not other is Dictionary or not (other as Dictionary).get("pose") is String or not (other as Dictionary).get("path") is Array:
			errors.append("%s/%s needs a path and a pose" % [source, field])
		elif def.has(field):
			errors.append_array(MeleeMove.problems(other, "%s/%s" % [source, field]))
	for field: String in GUARD_LIMITS:
		if def.has(field) and (not _number(def[field]) or float(def[field]) < 0.0 or float(def[field]) > float(GUARD_LIMITS[field])):
			errors.append("%s/%s must be between 0 and %s" % [source, field, GUARD_LIMITS[field]])
	var stance: Variant = def.get("stance", [0, 0])
	if not stance is Array or (stance as Array).size() != 2 or (stance as Array).any(func(value: Variant) -> bool: return not _number(value) or absf(float(value)) > PlayerVisual.MELEE_FEET_LIMIT):
		errors.append("%s/stance must be two offsets within ±%d" % [source, int(PlayerVisual.MELEE_FEET_LIMIT)])
	var dig: Variant = def.get("dig", {})
	if not dig is Dictionary:
		errors.append(source + "/dig must be an object")
	else:
		for part: Variant in dig:
			var feet: Variant = dig[part]
			if part not in ["struck", "counter"] or not feet is Array or (feet as Array).size() != 2 or (feet as Array).any(func(value: Variant) -> bool: return not _number(value) or absf(float(value)) > PlayerVisual.MELEE_FEET_LIMIT):
				errors.append("%s/dig/%s must be struck or counter with two offsets within ±%d" % [source, part, int(PlayerVisual.MELEE_FEET_LIMIT)])
	if def.get("slip") is Dictionary and def["slip"].has("turn") and (not _number(def["slip"]["turn"]) or float(def["slip"]["turn"]) <= MeleeGuard.STRUCK or float(def["slip"]["turn"]) >= MeleeGuard.COUNTER):
		errors.append(source + "/slip/turn must be between %s and %s" % [MeleeGuard.STRUCK, MeleeGuard.COUNTER])
	var times: Variant = def.get("times", MeleeGuard.TIMES)
	if not times is Array or (times as Array).size() != MeleeGuard.TIMES.size() or (times as Array).any(func(value: Variant) -> bool: return not _number(value) or float(value) < 0.02 or float(value) > 1.0):
		errors.append(source + "/times must be four durations between 0.02 and 1 second")
	return errors
