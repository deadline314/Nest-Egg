class_name GunFx
extends RefCounted
## 開槍的一整套樣子（NE-579）：槍口火焰、照亮四周的光、燃燒顆粒、煙、彈殼、停火後的餘煙。玩家、敵人、頭目與載具共用。
## 樣子全部來自 data/feel/gunfire.json；子彈外觀決定用哪一份，新增一種槍只加資料。
## 預算：每發最多 1 張火焰、1 盞光、3 團煙、1 個彈殼與少量顆粒；低檔畫質不出煙與顆粒，火焰與光照樣在。

const PATH := "res://data/feel/gunfire.json"
const FRAME := 1.0 / 60.0
## 槍口的煙、塵土這些不發光的東西在暗處要跟著暗：環境亮度 0 時剩這個比例。
const DARKEST := 0.55
const POWDER_LIGHT := Color(1.0, 0.72, 0.42)
const SMOKE_COLOR := Color(0.72, 0.72, 0.75)
## 剛噴出來的煙被火焰照成暖色。
const LIT_SMOKE := Color(1.0, 0.82, 0.62)
const CURL_SMOKE := Color(0.84, 0.8, 0.76)  # 捲煙：暖色太重會像土塊
const CASING_LIFE := 2.6
## 火焰最後縮回槍口的長度（倍率）：前端先燒完，根部一直貼著槍口。
const FLAME_SHRINK := 0.55
const HEAVY_MARK := 1.4
## 切割光束：接觸點多寬、切痕多長、多久冷掉（秒）。
const CUT_SPOT := 9.0
const CUT_LENGTH := 9.5
const CUT_COOL := 1.1
const SPALL_CHIP := 1.9
const SPALL := {"speed": 95.0, "gain": 1.6, "life": 1.7}  ## 從背面掉下來的：比被子彈打飛的慢，落在牆腳
const BURNT := Color(0.05, 0.04, 0.04)
## 電離痕跡每一段多長、留多久（秒）。
const WAKE_STEP := 46.0
const WAKE_LIFE := 0.2
## 彈痕留在牆上幾秒、往牆裡陷多少。
const MARK_LIFE := 14.0
## 電弧在相鄰兩顆鐵砂之間：太近看不出來、太遠不連；每一格有這個機會拉一道。
const ARC_GAP := Vector2(3.0, 40.0)
const ARC_CHANCE := 0.1
const ARC_JUMP := Vector2(15.0, 26.0)
## 鐵砂飛這麼遠掉一點火星；落地的餘火多寬、燒幾秒。
const EMBER_STEP := 13.0
const EMBER_HALF := 3.5
const EMBER_LIFE := Vector2(0.9, 1.7)
const EMBER_GRAVITY := 620.0
const RESIDUES: Array[StringName] = [&"ember", &"arc"]
const CONDUCTORS: Array[StringName] = [&"metal", &"machine", &"armor", &"energy"]
const MARK_DEPTH := 1.4
const MOLTEN := Color(1.0, 0.56, 0.2)
const BORE_CHIPS := {"speed": 260.0, "size": 3.4, "flat": 0.6, "gain": 1.8}

static var _looks: Dictionary = {}
static var _styles: Dictionary = {}
static var _default := {}
static var _loaded := false
static var _reported: Dictionary = {}


static func reload() -> void:
	_loaded = false
	_looks = {}
	_styles = {}
	_reported = {}
	_ensure_loaded()


static func look_ids() -> Array:
	_ensure_loaded()
	return _looks.keys()


## 一發子彈該用哪一份樣子：規格指定的優先，其次依外觀；都沒有就用預設並記錄一次。
static func look_for(spec: ProjectileSpec) -> Dictionary:
	_ensure_loaded()
	if spec == null:
		return _default
	var id := String(spec.gunfire) if spec.gunfire != &"" else str(_styles.get(spec.visual_style, ""))
	if _looks.has(id):
		return _looks[id]
	if not _reported.has(id + spec.visual_style):
		_reported[id + spec.visual_style] = true
		push_error("[GunFx] %s 找不到開槍的樣子「%s」（外觀 %s，%s），改用預設" % [PATH, id, spec.visual_style, spec.source_context()])
	return _default


## 資料檢查：回傳錯誤訊息（空＝沒問題）。
static func validate() -> PackedStringArray:
	_ensure_loaded()
	var errors := PackedStringArray()
	if _looks.is_empty():
		errors.append("%s 沒有 looks" % PATH)
	for id: String in _looks:
		var look: Dictionary = _looks[id]
		for field in ["length", "frames", "glow", "tint", "sparks", "light", "heat", "kick", "rise", "strain", "casing_size"]:
			var value: Variant = look.get(field)
			if (typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT) or not is_finite(float(value)) or float(value) < 0.0:
				errors.append("%s 的 %s.%s 要是不小於 0 的數字" % [PATH, id, field])
		for field in ["flash", "casing", "wake"]:
			var cell := StringName(str(look.get(field, "")))
			if cell != &"" and not GunfireAtlas.has(cell):
				errors.append("%s 的 %s.%s 指到圖集沒有的「%s」" % [PATH, id, field, cell])
		var smoke_cell := StringName(str((look.get("smoke", {}) as Dictionary).get("cell", "smoke")))
		if not GunfireAtlas.has(smoke_cell):
			errors.append("%s 的 %s.smoke.cell 指到圖集沒有的「%s」" % [PATH, id, smoke_cell])
		if float(look.get("frames", 0)) < 1.0 or float(look.get("frames", 0)) > 3.0:
			errors.append("%s 的 %s.frames 要在 1～3 格（太久槍會顯得慢）" % [PATH, id])
		if float(look.get("glow", 0.0)) > LightKit.HDR_PEAK_MAX:
			errors.append("%s 的 %s.glow 超過發光上限" % [PATH, id])
		if look.has("residue") and not StringName(str(look["residue"])) in RESIDUES:
			errors.append("%s 的 %s.residue 只能是 %s" % [PATH, id, RESIDUES])
		if look.has("color") and not Color.html_is_valid(str(look["color"])):
			errors.append("%s 的 %s.color 不是顏色" % [PATH, id])
		if look.has("sound") and not Sfx.has_sound(StringName(str(look["sound"]))):
			errors.append("%s 的 %s.sound 找不到音效「%s」" % [PATH, id, look["sound"]])
		if look.has("gust"):
			var gust: Dictionary = look["gust"] if look["gust"] is Dictionary else {}
			for field in ["reach", "spread", "count", "size"]:
				if not (gust.get(field) is float or gust.get(field) is int) or float(gust[field]) <= 0.0:
					errors.append("%s 的 %s.gust.%s 要是大於 0 的數字" % [PATH, id, field])
	for style: String in _styles:
		if not _looks.has(str(_styles[style])):
			errors.append("%s 的 styles.%s 指到不存在的「%s」" % [PATH, style, _styles[style]])
	return errors


## 開火那一瞬照亮四周的顏色與時間：火藥是暖橘色，電能武器才是武器自己的顏色。
static func light_color(look: Dictionary, color: Color) -> Color:
	if look.has("color"):
		return shot_color(look, color)
	return POWDER_LIGHT.lerp(color, float(look.get("tint", 1.0)))


## 這種彈自己的顏色；沒寫就用武器或子彈的。
static func shot_color(look: Dictionary, color: Color) -> Color:
	return Color.from_string(str(look["color"]), color) if look.has("color") else color


static func light_time(look: Dictionary) -> float:
	return float(look.get("light", 0.06))


## 開槍聲：這種樣子（零件槍口）有自己的就用它的，沒寫就用武器的。
static func fire_sound(look: Dictionary, weapon: WeaponData) -> StringName:
	return StringName(str(look.get("sound", weapon.fire_sound)))


## 一發的槍口特效。color 是武器或子彈的顏色；strength 是整體大小與亮度（連射很快的敵人用小一點）；
## length、sparks 給玩家武器用（WeaponData 的 muzzle_flare_size、muzzle_spark_count），不給就用這份樣子自己的。
## follow 回傳槍口現在的世界座標：槍會後座，火焰的根部每一格都跟著槍口，直到燒完。
static func fire(look: Dictionary, muzzle: Vector2, direction: Vector2, color: Color, strength := 1.0, length := -1.0, sparks := -1, follow := Callable()) -> void:
	var field := Fx.sprites()
	if field == null or look.is_empty():
		return
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector2.RIGHT
	var flash := StringName(str(look["flash"]))
	if flash != &"":
		var flash_scale := Settings.flash_scale()
		length = (length if length >= 0.0 else float(look["length"])) * strength * randf_range(0.86, 1.16)
		var tint := Color.WHITE.lerp(color, float(look["tint"]))
		var glow := float(look["glow"]) * lerpf(0.75, 1.0, strength)
		var life := float(look["frames"]) * FRAME - 0.001
		var flip := randf() < 0.5
		# 上下翻轉是同一張圖的第二種樣子，連射時不會每發都一樣。
		if not field.emit(flash, muzzle, Vector2.ZERO, life, length, length * FLAME_SHRINK, SpriteField.premultiplied(tint, flash_scale, glow),
				SpriteField.premultiplied(tint, 0.3 * flash_scale, glow * 0.8), dir.angle(), 0.0, 0.0, 0.0, 0.0, INF, flip, 1.0, follow):
			Fx.flare(muzzle, color, length * 0.6, 0.05)
	color = shot_color(look, color)
	if look.has("gust"):
		var gust: Dictionary = look["gust"]
		Fx.gust(muzzle, dir, float(gust["reach"]) * strength, float(gust["spread"]), int(gust["count"]), float(gust["size"]) * strength)
	if str(look.get("residue", "")) == "arc":
		for side: float in [-1.0, 1.0]:
			Fx.arc(muzzle + dir.orthogonal() * side * 2.5, muzzle + dir.rotated(side * randf_range(0.1, 0.5)) * randf_range(12.0, 22.0), color, 0.06)
	if LightQuality.tier() == LightQuality.Tier.LOW:
		return
	var grains := sparks if sparks >= 0 else int(look["sparks"])
	if grains > 0 and strength > 0.5:
		var ember := color.lerp(Color(1.0, 0.62, 0.24), 0.6 - float(look["tint"]) * 0.6)
		if look.has("spark_spread"):  # 一顆一顆從槍口各處噴，長短不一；同一點同時噴會排成箭頭
			for i in grains:
				var from := muzzle + dir * randf_range(-3.0, 9.0) + dir.orthogonal() * randf_range(-2.5, 2.5)
				Fx.sparks(from, ember, 1, randf_range(90.0, 340.0), randf_range(0.08, 0.26), dir, float(look["spark_spread"]), 260.0)
		else:
			Fx.sparks(muzzle + dir * 3.0, ember, grains, 300.0, 0.13, dir, 0.55, 260.0)
	_muzzle_smoke(field, look["smoke"], muzzle, dir, strength)


static func _muzzle_smoke(field: SpriteField, smoke: Dictionary, muzzle: Vector2, dir: Vector2, strength: float) -> void:
	var shade := ambient_shade()
	for i in int(smoke["count"]):
		var speed := float(smoke["speed"]) * randf_range(0.55, 1.2) * (1.0 - 0.25 * i)
		var velocity := dir.rotated(randf_range(-0.3, 0.3)) * speed + Vector2(0.0, -8.0)
		var alpha := float(smoke["alpha"]) * strength
		var lit := (CURL_SMOKE if smoke.has("cell") else LIT_SMOKE) * shade
		var cold := SMOKE_COLOR * shade * 0.85
		field.emit(StringName(str(smoke.get("cell", "smoke"))), muzzle + dir * (4.0 + 5.0 * i), velocity, float(smoke["life"]) * randf_range(0.75, 1.2), float(smoke["size"]) * strength,
				float(smoke["grow"]) * strength * randf_range(0.8, 1.2), SpriteField.premultiplied(lit, alpha), SpriteField.premultiplied(cold, 0.0),
				randf() * TAU, randf_range(-1.2, 1.2), -16.0, 3.4)


## 榴彈與砲彈飛過留下的一小團捲煙，呼叫端每隔一段時間放一團。
static func trail_smoke(at: Vector2) -> void:
	var field := Fx.sprites()
	if field != null:
		field.emit(&"puff", at, Vector2(randf_range(-5.0, 5.0), randf_range(-14.0, -5.0)), randf_range(0.5, 0.85), 3.5, randf_range(9.0, 13.0),
				SpriteField.premultiplied(CURL_SMOKE * ambient_shade(), 0.6), Color(0.0, 0.0, 0.0, 0.0), randf() * TAU, randf_range(-1.0, 1.0), -8.0, 1.6)


## 拋殼：從槍身往後上方飛出、翻滾、落地彈一下再躺著。floor_y 由呼叫端查一次（INF＝掉出畫面外）。
static func eject(look: Dictionary, at: Vector2, facing: int, floor_y: float) -> bool:
	var field := Fx.sprites()
	var cell := StringName(str(look.get("casing", "")))
	if field == null or cell == &"" or look.is_empty():
		return false
	var shade := maxf(ambient_shade(), 0.8)
	var color := SpriteField.premultiplied(Color(shade, shade, shade), 1.0)
	var size := float(look["casing_size"])
	# casing_back 往後飛多少（1＝照舊）：手槍舉在臉前面，往後拋會掃過臉，改成往前上方。
	var back := float(look.get("casing_back", 1.0))
	var velocity := Vector2(-facing * randf_range(34.0, 78.0) * back, randf_range(-150.0, -96.0) * lerpf(1.25, 1.0, back))
	return field.emit(cell, at, velocity, CASING_LIFE * randf_range(0.8, 1.1), size, size, color, SpriteField.premultiplied(Color.BLACK, 0.0),
			randf() * TAU, randf_range(16.0, 30.0) * -facing, 640.0, 0.3, 0.86, floor_y)


## 停火後從槍口飄出的一縷煙；heat 0～1。
static func wisp(muzzle: Vector2, heat: float) -> void:
	var field := Fx.sprites()
	if field == null or LightQuality.tier() == LightQuality.Tier.LOW:
		return
	var color := SMOKE_COLOR * ambient_shade()
	field.emit(&"wisp", muzzle, Vector2(randf_range(-3.0, 3.0), randf_range(-22.0, -14.0)), randf_range(0.7, 1.1), 5.0, randf_range(12.0, 17.0),
			SpriteField.premultiplied(color, 0.34 * heat), SpriteField.premultiplied(color, 0.0), randf_range(-1.9, -1.2), randf_range(-0.4, 0.4), -4.0, 0.8)


## 子彈飛過之後空氣裡留下的電離痕跡（軌道砲）：呼叫端每飛一段（WAKE_STEP）放一片，跟著實際彈道走，很快散掉。
static func wake(look: Dictionary, from: Vector2, to: Vector2, color: Color) -> void:
	var field := Fx.sprites()
	var length := from.distance_to(to)
	if field == null or length < 4.0:
		return
	field.emit(StringName(str(look["wake"])), (from + to) * 0.5, Vector2(0.0, -5.0), WAKE_LIFE, length * 1.5, length * 1.5,
			SpriteField.premultiplied(Color.WHITE.lerp(color, 0.55), 0.8 * Settings.flash_scale(), 1.1), SpriteField.premultiplied(color, 0.0),
			(to - from).angle(), 0.0, 0.0, 0.0, 0.0, INF, randf() < 0.5)


## 帶火或帶電的鐵砂飛過的路上。mate 是同一槍裡的上一顆；flown 是到這一格為止飛了多遠。
static func residue_trail(look: Dictionary, from: Vector2, at: Vector2, flown: float, mate: Vector2) -> void:
	if look["residue"] == "arc":
		var gap := at.distance_to(mate) if mate.is_finite() else 0.0
		if gap > ARC_GAP.x and gap < ARC_GAP.y and randf() < ARC_CHANCE:
			Fx.arc(at, mate, shot_color(look, Color.WHITE), 0.05)
	elif int(flown / EMBER_STEP) != int((flown - from.distance_to(at)) / EMBER_STEP) and LightQuality.tier() != LightQuality.Tier.LOW:
		Fx.sparks(at, shot_color(look, Color.WHITE), 1, 60.0, 0.3, from - at, 1.2, 260.0)


## 鐵砂飛完了。hit 是打到什麼材質，空的＝在空中熄掉。
static func residue_end(look: Dictionary, at: Vector2, normal: Vector2, hit: StringName) -> void:
	var color := shot_color(look, Color.WHITE)
	if look["residue"] == "arc":
		if hit == &"":
			return
		var along := normal.orthogonal() * (1.0 if randf() < 0.5 else -1.0)
		if not hit in CONDUCTORS:
			Fx.arc(at, at + along * randf_range(5.0, 9.0) + normal * 2.0, color, 0.07)
			return
		var land := at + along * randf_range(ARC_JUMP.x, ARC_JUMP.y) + normal * 2.0
		Fx.arc(at, land, color, 0.13)
		Fx.sparks(land, color, 2, 150.0, 0.16, normal, 1.4, 380.0)
		return
	if hit != &"":
		Fx.gust(at + normal * 2.0, normal, 9.0, 0.9, 2, 9.0)
	var floor_y := Fx.floor_y_below(at, 90.0)
	var field := Fx.sprites()
	if field == null or is_inf(floor_y) or randf() < 0.4:
		return
	var speed := Vector2(normal.x * randf_range(10.0, 45.0), randf_range(-40.0, 0.0))
	var fall := (-speed.y + sqrt(speed.y * speed.y + 2.0 * EMBER_GRAVITY * maxf(0.0, floor_y - at.y))) / EMBER_GRAVITY
	var life := randf_range(EMBER_LIFE.x, EMBER_LIFE.y)
	field.emit(&"chip", at, speed, fall + life, 2.0, 1.4, SpriteField.premultiplied(Color(1.0, 0.56, 0.16), 1.0, 1.5), SpriteField.premultiplied(Color(0.2, 0.03, 0.01), 0.8),
			randf() * TAU, randf_range(-12.0, 12.0), EMBER_GRAVITY, 0.0, 0.35, floor_y)
	Fx.burn_ground(Vector2(at.x + speed.x * fall, floor_y), EMBER_HALF, life * 0.8, fall)


## 命中面噴出來的一團東西（塵土、水花、電光）。資料：cell、length、life、alpha、tint，light＝自己發光（不跟著環境變暗）、
## upright＝永遠朝上（水花），其他的沿 out 方向噴。
static func puff(def: Dictionary, position: Vector2, out: Vector2, color: Color, grown := 1.0) -> void:
	var field := Fx.sprites()
	if field == null:
		return
	var size := float(def["length"]) * randf_range(0.8, 1.2) * grown
	var life := float(def["life"]) * randf_range(0.85, 1.2)
	var opacity := float(def["alpha"])
	var tint := (color if str(def.get("tint", "projectile")) == "projectile" else Color.html(str(def["tint"]))) * float(def.get("gain", 1.0))
	var upright := bool(def.get("upright", false))
	var first: Color
	if bool(def.get("light", false)):
		first = SpriteField.premultiplied(Color.WHITE.lerp(tint, 0.6), opacity * Settings.flash_scale(), 1.2)
	else:
		first = SpriteField.premultiplied(tint * ambient_shade(), opacity)
	field.emit(StringName(str(def["cell"])), position, Vector2.ZERO if upright else out * size * 0.5, life, size * 0.45, size, first, Color(0.0, 0.0, 0.0, 0.0),
			randf_range(-0.12, 0.12) if upright else out.angle() + randf_range(-0.2, 0.2), 0.0, 0.0, 2.0, 0.15, INF, not upright and randf() < 0.5)


## 打下來的碎塊：沿 out 方向飛出、翻滾、落地彈一下。def 的 flat 是壓扁的倍率，沒寫就是原形；gain 是提亮的倍率（圖集的灰在 HDR 畫面會再暗一次）；start 是離 position 多遠開始飛。
static func chips(def: Dictionary, count: int, position: Vector2, out: Vector2, color: Color, start := 1.0, grown := 1.0) -> void:
	var field := Fx.sprites()
	if field == null or count <= 0:
		return
	var floor_y := Fx.floor_y_below(position, 90.0)
	var tint := (color if str(def.get("color", "projectile")) == "projectile" else Color.html(str(def["color"]))) * float(def.get("gain", 1.0))
	var first := SpriteField.premultiplied(tint * maxf(0.5, ambient_shade()), 1.0)
	for i in count:
		var velocity := out.rotated(randf_range(-0.8, 0.8)) * float(def["speed"]) * randf_range(0.35, 1.0) + Vector2(0.0, -30.0)
		var size := float(def["size"]) * randf_range(0.6, 1.35) * grown
		field.emit(&"chip", position + velocity.normalized() * start, velocity, randf_range(0.55, 1.1) * float(def.get("life", 1.0)), size, size, first, Color(0.0, 0.0, 0.0, 0.0),
				randf() * TAU, randf_range(-22.0, 22.0), 620.0, 0.8, 0.7, floor_y, false, float(def.get("flat", 1.0)))


## 被打到發白的那一點：三格就沒了。
static func hot_spot(at: Vector2, size: float) -> void:
	var field := Fx.sprites()
	if field != null:
		size *= randf_range(0.85, 1.15)
		field.emit(&"hot_spot", at, Vector2.ZERO, 3.0 * FRAME - 0.001, size, size * 0.6, SpriteField.premultiplied(Color.WHITE, Settings.flash_scale(), 1.15),
				SpriteField.premultiplied(Color(1.0, 0.7, 0.5), 0.6 * Settings.flash_scale()), randf() * TAU, 0.0, 0.0, 0.0, 0.0, INF, randf() < 0.5)


## 切割光束打到東西：接觸點白熱、鐵水往下滴；marks＝牆不會動，留一道慢慢變暗的切痕。
static func cut(at: Vector2, normal: Vector2, marks: bool) -> void:
	var field := Fx.sprites()
	if field == null:
		return
	hot_spot(at, CUT_SPOT)
	var melted := SpriteField.premultiplied(MOLTEN, 1.0, 1.5)
	if LightQuality.tier() != LightQuality.Tier.LOW:
		var floor_y := Fx.floor_y_below(at, 90.0)
		for i in 3:
			field.emit(&"chip", at + normal * 1.5, Vector2(normal.x * randf_range(8.0, 42.0) + randf_range(-10.0, 10.0), randf_range(-24.0, 16.0)), randf_range(0.5, 0.95), randf_range(1.3, 2.0), 0.9,
					melted, SpriteField.premultiplied(BURNT, 1.0), randf() * TAU, 0.0, 560.0, 0.3, 0.12, floor_y)
	if not marks or Fx.marks() == null:
		return
	var turn := normal.angle() + PI * 0.5 + randf_range(-0.06, 0.06)
	var flip := randf() < 0.5
	var pick := randi()
	Fx.marks().emit(&"cut", at - normal * MARK_DEPTH, Vector2.ZERO, MARK_LIFE, CUT_LENGTH, CUT_LENGTH, SpriteField.premultiplied(BURNT, 0.95), Color(0.0, 0.0, 0.0, 0.0),
			turn, 0.0, 0.0, 0.0, 0.0, INF, flip, 1.15, Callable(), pick)
	field.emit(&"cut", at - normal * MARK_DEPTH, Vector2.ZERO, CUT_COOL, CUT_LENGTH * 0.8, CUT_LENGTH * 0.45, melted, SpriteField.premultiplied(Color(0.5, 0.06, 0.02), 0.0),
			turn, 0.0, 0.0, 0.0, 0.0, INF, flip, 0.45, Callable(), pick)


## 牆沒有打穿，但震到背面：out 是背面那一點，混凝土一塊一塊掉下來。
static func spall(out: Vector2, along: Vector2, material: StringName) -> void:
	HitFeedback.spill(material, out, along, 9, HitFeedback.PLAIN_CLOTH, SPALL_CHIP, SPALL)
	Fx.smoke(out + along * 3.0, 2, 5.0, 0.7, 14.0, Color(0.5, 0.49, 0.47, 0.35))


## 牆面上留下的彈痕：側面看牆，痕跡沿著牆面壓扁，慢慢淡掉。heavy＝軌道槍與砲彈：大一號，外面一圈燒黑。
static func mark(def: Dictionary, position: Vector2, normal: Vector2, heavy := false) -> void:
	var field := Fx.marks()
	if field == null:
		return
	var size := float(def["size"]) * randf_range(0.8, 1.25) * (HEAVY_MARK if heavy else 1.0)
	var shade := maxf(0.45, ambient_shade())
	if heavy:
		shade *= 0.6  # 洞口也燻黑了，不然焦痕中間亮一圈像眼睛
		field.emit(&"blast_smoke", position - normal * MARK_DEPTH, Vector2.ZERO, MARK_LIFE, size * 1.05, size * 1.05, SpriteField.premultiplied(BURNT, 0.7),
				Color(0.0, 0.0, 0.0, 0.0), normal.angle() + PI * 0.5, 0.0, 0.0, 0.0, 0.75, INF, randf() < 0.5, 0.4)
	field.emit(StringName(str(def["cell"])), position - normal * MARK_DEPTH, Vector2.ZERO, MARK_LIFE, size, size, SpriteField.premultiplied(Color(shade, shade, shade), 0.95),
			Color(0.0, 0.0, 0.0, 0.0), normal.angle() + PI * 0.5, 0.0, 0.0, 0.0, 0.75, INF, randf() < 0.5, 0.55)


## 子彈打穿牆（NE-648）：射進去那一邊濺回來一點，穿出去那一邊整片金屬往外噴，兩端留下破口。paint 是鐵皮的漆色。
static func bore(from: Vector2, to: Vector2, material: StringName, color: Color, paint: Color) -> void:
	var along := (to - from).normalized()
	HitFeedback.play(material, from, -along, color)
	HitFeedback.play(material, to, along, MOLTEN)
	Fx.sparks(to, MOLTEN, 14, 330.0, 0.5, along, 0.9, 620.0)
	chips(BORE_CHIPS, 5, to, along, WallBore.STEEL, 4.0)
	chips(BORE_CHIPS, 4, to, along, paint * 1.4, 4.0)
	if LightQuality.tier() != LightQuality.Tier.LOW:
		Fx.smoke(to + along * 5.0, 3, 5.0, 0.9, 16.0, Color(0.5, 0.46, 0.44, 0.3))
	Fx.flash_light(to, MOLTEN, 84.0, 1.3, 0.22)
	var marks := Fx.wall_bore()
	if marks != null:
		marks.punch(from, to, paint)


## 不發光的東西在目前環境裡的明暗（0～1）。
static func ambient_shade() -> float:
	return lerpf(DARKEST, 1.0, clampf(LightKit.ambient_luma * 1.4, 0.0, 1.0))


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_default = {}
	var json: JSON = load(PATH) as JSON if ResourceLoader.exists(PATH) else null
	if json == null or typeof(json.data) != TYPE_DICTIONARY or typeof((json.data as Dictionary).get("looks")) != TYPE_DICTIONARY:
		push_error("[GunFx] 無法讀取開槍資料：%s（需要 looks 字典）" % PATH)
		return
	var data := json.data as Dictionary
	_looks = data["looks"]
	_styles = data.get("styles", {}) if typeof(data.get("styles")) == TYPE_DICTIONARY else {}
	_default = _looks.get(str(data.get("default", "")), {})
