class_name HitFeedback
extends RefCounted
## 命中材質回饋（NE-140）：依命中物的材質查表（data/feel/materials.json），產生對應的火花、碎屑、塵土、閃光與聲音；
## 弱點與跳彈（被擋）疊上各自的特別回饋。材質標籤缺漏或不認得時退回 generic。
## 粒子數有預算（令牌桶）：短時間內大量命中（連發、霰彈）會依剩餘預算縮減數量，不會爆量。
## 聲音分兩層（BG-109）：材質層（打中什麼：肉、護甲、金屬、能量盾）與「什麼打中」層（flags 的 impact：子彈外觀 → impacts 表的聲音事件）。

const PATH := "res://data/feel/materials.json"
const FALLBACK := &"generic"
## 碎屑與火花往子彈彈開的方向偏多少：斜著打的牆，火花會順著彈道飛出去。
const BOUNCE_LEAN := 0.9
const CLOTH := &"cloth"
const FLESH := &"flesh"
## 沒說打中的是誰時，傷口那團霧的顏色。
const BLOOD := Color("6b1216")
## 重的命中：碎片放大多少、白熱的點多寬（像素）。
const HEAVY_CHIP := 1.6
const HEAVY_PUFF := 1.8
const HEAVY_SPOT := 15.0
## 設定關掉「血」時，命中的那一小團霧是這個顏色。
const NO_BLOOD := "#8f877d"
const PLAIN_CLOTH := Color("8a8378")  ## 不知道是哪件衣服時的布色

static var _data: Dictionary = {}
static var _loaded := false
static var _tokens := -1.0
static var _last_msec := 0
static var _reported: Dictionary = {}
static var _terrain: Terrain
## 診斷：累計播放次數與因預算縮減掉的粒子數。
static var played_count := 0
static var trimmed_particles := 0


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var json: JSON = load(PATH) as JSON if ResourceLoader.exists(PATH) else null
	if json == null or typeof(json.data) != TYPE_DICTIONARY or typeof((json.data as Dictionary).get("materials")) != TYPE_DICTIONARY:
		_report("load", "[HitFeedback] 無法讀取命中材質資料：%s（需要 materials 字典）" % PATH)
		return
	_data = json.data


static func reload() -> void:
	_loaded = false
	_data = {}
	_ensure_loaded()


static func material_ids() -> Array:
	_ensure_loaded()
	return (_data.get("materials", {}) as Dictionary).keys()


## 某個命中材質（或 ricochet、weak）對應的聲音事件；沒有登記回傳空字串（實驗室試聽用）。
static func sound_event(material: StringName) -> StringName:
	_ensure_loaded()
	var def: Variant = _data.get(String(material)) if material == &"ricochet" or material == &"weak" else (_data.get("materials", {}) as Dictionary).get(String(material))
	return StringName(str((def as Dictionary).get("sound", ""))) if typeof(def) == TYPE_DICTIONARY else &""


## 近戰砍在這種材質上刀會怎樣：kick 彈回幾弧度、drag 幾秒內退到最遠、freeze 命中停頓的倍率、sparks 火花留幾成。沒寫就照一般處理。
static func melee_grip(material: StringName) -> Dictionary:
	_ensure_loaded()
	var def: Variant = (_data.get("materials", {}) as Dictionary).get(String(material))
	var grip: Variant = (def as Dictionary).get("melee") if def is Dictionary else null
	return grip if grip is Dictionary else {}


## 打在這種材質上會不會冒火花（肉和布不會）。
static func throws_sparks(material: StringName) -> bool:
	_ensure_loaded()
	return ((_data.get("materials", {}) as Dictionary).get(String(material), {}) as Dictionary).has("sparks")


## 地形上這一點的命中材質：地形材質 → 地面種類（和腳步聲同一份登記）→ surfaces 表。
static func surface_at(tree: SceneTree, point: Vector2) -> StringName:
	_ensure_loaded()
	if _terrain == null or not is_instance_valid(_terrain):
		_terrain = tree.get_first_node_in_group(&"terrain") as Terrain
	return material_of(_terrain.material_id_at(point) if _terrain != null else &"")


## 這種地形材質打到時算哪一種命中材質。
static func material_of(id: StringName) -> StringName:
	_ensure_loaded()
	var own := str((_data.get("terrain", {}) as Dictionary).get(String(id), ""))  # 磚和磁磚：腳步聲和水泥一樣，彈痕不一樣
	if own != "":
		return StringName(own)
	var surface := Footsteps.surface_for_material(id)
	return StringName(str((_data.get("surfaces", {}) as Dictionary).get(String(surface), "concrete")))


## 資料檢查：回傳錯誤訊息清單（空 = 沒問題）。
static func validate() -> PackedStringArray:
	_ensure_loaded()
	var errors := PackedStringArray()
	var materials: Dictionary = _data.get("materials", {})
	if not materials.has(String(FALLBACK)):
		errors.append("%s 缺少預設材質「%s」" % [PATH, FALLBACK])
	var entries: Dictionary = materials.duplicate()
	entries["ricochet"] = _data.get("ricochet", {})
	entries["weak"] = _data.get("weak", {})
	for id: String in entries.keys():
		var def: Variant = entries[id]
		if typeof(def) != TYPE_DICTIONARY:
			errors.append("%s 的「%s」不是字典" % [PATH, id])
			continue
		if not (def as Dictionary).has("sound"):
			errors.append("%s 的「%s」缺少 sound（不發聲要寫空字串）" % [PATH, id])
		var sound := StringName(str((def as Dictionary).get("sound", "")))
		if sound != &"" and not Sfx.has_event(sound):
			errors.append("%s 的「%s」引用不存在的聲音事件「%s」" % [PATH, id, sound])
		var opened := StringName(str((def as Dictionary).get("sound_opened", "")))
		if opened != &"" and not Sfx.has_event(opened):
			errors.append("%s 的「%s」的 sound_opened 引用不存在的聲音事件「%s」" % [PATH, id, opened])
		for kind in ["puff", "mark"]:
			if (def as Dictionary).has(kind) and (typeof((def as Dictionary)[kind]) != TYPE_DICTIONARY or not GunfireAtlas.has(StringName(str(((def as Dictionary)[kind] as Dictionary).get("cell", ""))))):
				errors.append("%s 的「%s」的 %s 指到開槍圖集沒有的 cell" % [PATH, id, kind])
		for kind in ["sparks", "chips"]:
			if (def as Dictionary).has(kind) and (typeof((def as Dictionary)[kind]) != TYPE_DICTIONARY or int(((def as Dictionary)[kind] as Dictionary).get("count", 0)) <= 0):
				errors.append("%s 的「%s」的 %s 要有大於 0 的 count" % [PATH, id, kind])
		var grip: Variant = (def as Dictionary).get("melee", {})
		for key in ["kick", "drag", "freeze", "sparks"]:
			var value: Variant = (grip as Dictionary).get(key, 0.0) if grip is Dictionary else null
			if not (value is float or value is int) or not is_finite(float(value)) or float(value) < 0.0 or float(value) > 2.0:
				errors.append("%s 的「%s」的 melee.%s 要是 0～2 的數字" % [PATH, id, key])
	for id: String in _data.get("terrain", {}):
		if not materials.has(str(_data["terrain"][id])):
			errors.append("%s 的 terrain「%s」指到沒有的材質" % [PATH, id])
	for surface: String in Footsteps.surfaces():
		if not materials.has(str((_data.get("surfaces", {}) as Dictionary).get(surface, ""))):
			errors.append("%s 的 surfaces 缺少地面種類「%s」對應的材質" % [PATH, surface])
	var impacts: Variant = _data.get("impacts")
	if typeof(impacts) != TYPE_DICTIONARY or typeof((impacts as Dictionary).get("styles")) != TYPE_DICTIONARY:
		errors.append("%s 缺少 impacts（{default, styles}）" % PATH)
		return errors
	var entries_of_impacts: Dictionary = ((impacts as Dictionary)["styles"] as Dictionary).duplicate()
	entries_of_impacts["default"] = (impacts as Dictionary).get("default", "")
	for style: String in entries_of_impacts.keys():
		var event := StringName(str(entries_of_impacts[style]))
		if event != &"" and not Sfx.has_event(event):
			errors.append("%s 的 impacts「%s」引用不存在的聲音事件「%s」" % [PATH, style, event])
	return errors


## 「什麼打中」層的聲音事件：style 是子彈外觀；空字串＝不疊。沒列的外觀用 default 並記錄一次（指出是哪個外觀）。
static func impact_event(style: StringName) -> StringName:
	_ensure_loaded()
	var impacts: Dictionary = _data.get("impacts", {})
	var styles: Dictionary = impacts.get("styles", {})
	if styles.has(String(style)):
		return StringName(str(styles[String(style)]))
	_report("impact:" + String(style), "[HitFeedback] %s 的 impacts 沒有子彈外觀「%s」，改用 default" % [PATH, style])
	return StringName(str(impacts.get("default", "")))


## 在 position 播放材質回饋。normal 是命中面朝外的方向；color 是攻擊方的顏色（材質設定成 projectile 時用）。
## flags：weak（弱點）、ricochet（跳彈／被擋）、impact（子彈外觀，疊上「什麼打中」層；不給就不疊）、
## quiet_db（聲音再小幾分貝）、incoming（子彈的速度，火花順著彈開的方向飛）、cloth（那件衣服的顏色）、inside（身體裡流的是什麼顏色）、own_sparks（攻擊的人已經噴了自己的火花，材質的火花就不噴）、marks（打在不會動的牆上，留彈痕）、heavy（軌道槍、砲彈、重彈：碎片多一倍也大一號，金屬有一塊白熱的點，牆上的彈痕大一號、邊緣燒黑）、
## opened（護甲已經打穿，改播材質的 sound_opened）、
## through（子彈從背後穿出去的那一點，順著彈道再噴一次）、cut（切割光束：燒紅的切口與往下滴的鐵水）。回傳實際使用的材質 id。
static func play(material: StringName, position: Vector2, normal: Vector2, color: Color, flags: Dictionary = {}) -> StringName:
	_ensure_loaded()
	var materials: Dictionary = _data.get("materials", {})
	var id := material
	if id == &"" or not materials.has(String(id)):
		if id != &"":
			_report("material:" + String(id), "[HitFeedback] 沒有這個命中材質「%s」（%s），改用 %s" % [id, PATH, FALLBACK])
		id = FALLBACK
	var def: Dictionary = {}
	if bool(flags.get("ricochet", false)):
		def = _data.get("ricochet", {})
	elif materials.has(String(id)):
		def = materials[String(id)]
	if id == CLOTH:
		color = flags.get("cloth", PLAIN_CLOTH)
	elif id == FLESH:
		color = flags.get("inside", BLOOD)
	var own_sparks := bool(flags.get("own_sparks", false))
	if own_sparks and def.has("sparks"):
		def = def.duplicate()
		def.erase("sparks")
	if bool(flags.get("opened", false)) and def.has("sound_opened"):
		def = def.merged({"sound": def["sound_opened"]}, true)
	played_count += 1
	FeelRecord.capture("material", String(id), {"x": snappedf(position.x, 0.1), "y": snappedf(position.y, 0.1), "weak": bool(flags.get("weak", false)), "ricochet": bool(flags.get("ricochet", false))})
	Feel.record("材質", String(id) + (" 跳彈" if bool(flags.get("ricochet", false)) else (" 弱點" if bool(flags.get("weak", false)) else "")))
	var out := normal
	var incoming: Vector2 = flags.get("incoming", Vector2.ZERO)
	if incoming != Vector2.ZERO and normal != Vector2.ZERO:
		out = (normal + incoming.normalized().bounce(normal.normalized()) * BOUNCE_LEAN).normalized()
	# 帶著子彈外觀的是玩家自己的子彈：聲音接在槍聲後面；近戰招式自己有命中聲，材質聲墊在底下（quiet_db）。
	var place := HitSpace.at(position, flags.has("impact"))
	place["volume_db"] += float(flags.get("quiet_db", 0.0))
	_apply(def, position, normal, out, color, bool(flags.get("marks", false)), place, bool(flags.get("heavy", false)))
	if bool(flags.get("cut", false)):
		GunFx.cut(position, normal, bool(flags.get("marks", false)))
	elif bool(flags.get("heavy", false)):
		var chips: Variant = def.get("chips")
		if typeof(chips) == TYPE_DICTIONARY and LightQuality.tier() != LightQuality.Tier.LOW:
			GunFx.chips(chips, _spend(int((chips as Dictionary)["count"])), position, out, color, 1.0, HEAVY_CHIP)
		if throws_sparks(id):
			GunFx.hot_spot(position, HEAVY_SPOT)
	var through: Vector2 = flags.get("through", Vector2.INF)
	if through.is_finite() and incoming != Vector2.ZERO:
		var away := incoming.normalized()
		var again := def.duplicate()
		again.erase("sound")
		_apply(again, through, away, away, color, false, place, bool(flags.get("heavy", false)))
	if bool(flags.get("weak", false)) and not bool(flags.get("ricochet", false)):
		var extra: Dictionary = _data.get("weak", {})
		_apply(extra if throws_sparks(id) and not own_sparks else {"sound": extra.get("sound", "")}, position, normal, out, color, false, place)
	if flags.has("impact") and not bool(flags.get("ricochet", false)) and not bool(def.get("sound_alone", false)):
		var impact := impact_event(StringName(str(flags["impact"])))
		if impact != &"":
			Sfx.play_event(impact, place)
	return id


## 只噴這種材質的碎屑，不出聲（近戰武器自己的痕跡用）；沒有碎屑的材質就什麼都不噴。
static func spill(material: StringName, position: Vector2, out: Vector2, count: int, cloth := PLAIN_CLOTH, grown := 1.0, own := {}) -> void:
	_ensure_loaded()
	var chips: Variant = (_data.get("materials", {}) as Dictionary).get(String(material), {}).get("chips")
	if typeof(chips) == TYPE_DICTIONARY:
		GunFx.chips((own as Dictionary).merged(chips), _spend(count), position, out, cloth, 1.0, grown)


## out 是東西噴出去的方向（介於牆面朝外與子彈彈開的方向之間）；marks＝牆不會動，可以留彈痕。
static func _apply(def: Dictionary, position: Vector2, normal: Vector2, out: Vector2, color: Color, marks: bool, place: Dictionary, heavy := false) -> void:
	if def.is_empty():
		return
	var sparks: Variant = def.get("sparks")
	if typeof(sparks) == TYPE_DICTIONARY:
		var s := sparks as Dictionary
		var count := _spend(int(s.get("count", 0)))
		if count > 0:
			Fx.sparks(position, _color_of(s.get("color"), color), count, float(s.get("speed", 240.0)), float(s.get("life", 0.25)), out, 1.3, 420.0)
	var puff: Variant = def.get("puff")
	if typeof(puff) == TYPE_DICTIONARY and _spend(1) > 0:
		if (puff as Dictionary).get("gore", false) and not Settings.get_blood():
			puff = (puff as Dictionary).merged({"tint": NO_BLOOD}, true)
		GunFx.puff(puff, position, out, color, HEAVY_PUFF if heavy else 1.0)
	var chips: Variant = def.get("chips")
	if typeof(chips) == TYPE_DICTIONARY and LightQuality.tier() != LightQuality.Tier.LOW:
		GunFx.chips(chips, _spend(roundi(float((chips as Dictionary)["count"]) * Settings.get_feel_scale("particles"))), position, out, color)
	if marks and typeof(def.get("mark")) == TYPE_DICTIONARY:
		GunFx.mark(def["mark"], position, normal, heavy)
	var flare := float(def.get("flare", 0.0))
	if flare > 0.0 and _spend(1) > 0:
		Fx.flare(position, _color_of(null, color), flare, 0.07)
	var sound := StringName(str(def.get("sound", "")))
	if sound != &"":
		Sfx.play_event(sound, place)


static func _color_of(value: Variant, projectile_color: Color) -> Color:
	if typeof(value) == TYPE_STRING and String(value).begins_with("#"):
		return Color.html(String(value))
	return projectile_color


## 令牌桶：回傳這次實際能用的粒子數（預算不足時縮減，至少保留 1 顆讓每次命中都看得到）。
static func _spend(wanted: int) -> int:
	if wanted <= 0:
		return 0
	var budget: Dictionary = _data.get("budget", {})
	var capacity := float(budget.get("capacity", 60))
	var now := GameClock.msec()
	if _tokens < 0.0:
		_tokens = capacity
	else:
		_tokens = minf(capacity, _tokens + float(now - _last_msec) * 0.001 * float(budget.get("refill_per_second", 240)))
	_last_msec = now
	var granted := mini(wanted, maxi(1, int(_tokens)))
	_tokens = maxf(0.0, _tokens - float(granted))
	trimmed_particles += wanted - granted
	return granted


static func reset_budget() -> void:
	_tokens = -1.0
	played_count = 0
	trimmed_particles = 0


static func _report(key: String, message: String) -> void:
	if _reported.has(key):
		return
	_reported[key] = true
	push_error(message)
