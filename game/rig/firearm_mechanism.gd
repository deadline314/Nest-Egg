extends Node2D
## Shared weapon art, with three reusable animated assemblies on the player's mount.

const DATA := "res://data/weapon_art/firearm_mechanisms.json"
const SHEET := "res://art/weapons/modular/firearm_mechanisms.png"
const GLOW := "res://art/weapons/modular/firearm_mechanisms_glow.png"
const SLOTS: Array[String] = ["cell", "barrel", "rail"] # WeaponUpgradeData.Effect order.
const GunSlide := preload("res://game/rig/gun_slide.gd")
const FEEDS: Array[String] = ["drop", "rack", "split", "hinge"]

const ROUND := "res://art/weapons/modular/heavy_round.png"
const ROUND_LENGTH := 7.5  # 像素；能換零件的槍寫在那把槍的 round
const ROUND_OFFSET := Vector2(-2.0, 10.0)  # 手從腰側拿出來的位置（相對槍機）
const HAND_UNDER := Vector2(-2.0, 1.0)  # 推彈時手掌在彈的下面
const PUMP := 8.0  # 護木往後拉多遠（像素）
const ROUND_FROM := 0.3
const HOT := Color(1.0, 0.2, 0.04)
const SPARK_EVERY := Vector2(1.6, 3.4)  # 平常隔幾秒跳一下；剛開過槍跳得比較密
const SPARK_EVERY_HOT := Vector2(0.05, 0.16)
const ROUND_TO := 0.72
## 一發一發裝（泵動槍）：手在彈倉口下面拿到一發，往上推進去。位置是相對槍機的像素。
const SHELL_GATE := Vector2(0.5, 1.2)
const SHELL_LOW := Vector2(2.4, 4.8)
const SHELL_HELD := Vector2(1.0, -0.2)  # 彈在手的哪裡
const SHELL_LENGTH := 3.6
const SHELL_SLOWEST := 0.32  # 一個推的動作最多幾秒，剩下的時間手停在彈倉口
const SHELL_HAND := Vector2(0.06, 0.12)  # 換彈進度：手離開護木
const SHELL_BACK := Vector2(0.86, 0.9)  # 手回到護木
const SHELL_RACK := Vector4(0.9, 0.935, 0.945, 0.98)  # 拉護木、推回去
const CHECK_RACK := Vector4(0.62, 0.72, 0.76, 0.86)  # 檢查槍時

static var _recipes: Dictionary = {}
static var _ready_to_resolve := false

var _parts: Array[Sprite2D] = []
var _emitters: Array[Sprite2D] = []
var _sockets: Array[Vector2] = []
var _feed := 0
var _tier := 0
var _quick := false
var _scale := 1.0
var _progress := -1.0
var _round: Sprite2D
var _foregrip := Vector2.ZERO
var _away := 0.0
## 能換零件的槍只有護木會動；其他槍是三塊零件（_parts）。
var _pump: Sprite2D
var _body: Sprite2D
var _round_length := ROUND_LENGTH
var _pump_at := Vector2.ZERO
var _pump_travel := 0.0
## 這一發推到哪裡（0～1；手停著是 0）、手離開護木多少。
var _shell := 0.0
var _shell_away := 0.0
var _hull: Sprite2D
var _port_at := Vector2.ZERO
## 開槍後發紅的那一段，以及電在上下兩緣之間跳的那一段（沒有就是空的）。
var _hot: Sprite2D
var _sparks := Rect2()
var _next_spark := 0.0
## 零件上會來回動的那幾塊。
var _slides: Array[GunSlide] = []
## 換零件的動作；做完才把會動的那幾塊、發紅的那一段放上去。
var _swap: GunSwap
var _dressed: Dictionary = {}


func setup(weapon_root: Node2D, material: Material) -> void:
	hide()
	name = "Mechanism"
	weapon_root.add_child(self)
	for slot in SLOTS:
		var part := Sprite2D.new()
		part.name = slot
		part.centered = false
		part.material = material
		add_child(part)
		_parts.append(part)
		_sockets.append(Vector2.ZERO)
		var emission := Sprite2D.new()
		emission.centered = false
		LightKit.mark_emissive(emission)
		part.add_child(emission)
		_emitters.append(emission)


## Returns the stock shell with art for all three sockets, or null for the assembled fallback.
func present(visual_id: String, grip: Vector2, scale_per_texel: float, flags: int, foregrip := Vector2.ZERO) -> Dictionary:
	visible = false
	_progress = -1.0
	if visual_id.is_empty():
		return {}
	if not _ready_to_resolve:
		_resolve()
	var recipe: Dictionary = _recipes.get(visual_id, {})
	if recipe.is_empty():
		return {}
	_show_pump(false)
	_round_length = ROUND_LENGTH
	_scale = scale_per_texel
	_foregrip = (foregrip - grip) * _scale
	_tier = int((flags & 1) != 0) + int((flags & 2) != 0) + int((flags & 4) != 0)
	_quick = (flags & 4) != 0
	_feed = recipe["feed"]
	var sockets: Array[Rect2] = recipe["sockets"]
	var styles: Array = recipe["styles"]
	for i in _parts.size():
		var upgraded := (flags & (1 << i)) != 0
		var skin: Dictionary = styles[i][1 if upgraded else 0]
		var art: Texture2D = skin["surface"]
		var socket := sockets[i]
		if upgraded:
			if i == 0:
				if _feed == 0:
					socket.size.y *= 1.28
				else:
					socket.size.x *= 1.15
			else:
				socket.position.y -= socket.size.y * 0.09
				socket.size.y *= 1.18
		_parts[i].texture = art
		_emitters[i].texture = skin["glow"]
		_parts[i].scale = socket.size * _scale / art.get_size()
		_sockets[i] = (socket.position - grip) * _scale
	visible = true
	update_reload(0.0)
	return recipe


## 能換零件的槍：槍身由骨架畫，這裡只放護木。gun 是 GunArt.dressed 的結果。
func present_pump(gun: Dictionary, body: Sprite2D) -> void:
	_body = body
	var scale_per_texel := body.scale.x
	var grip := RigLibrary.vec2(gun["grip"])
	var pump: Dictionary = gun["pump"]
	var port: Array = gun["port"]
	if _pump == null:
		_pump = Sprite2D.new()
		_pump.centered = false
		_pump.material = _parts[0].material
		add_child(_pump)
	_pump.texture = LitTextures.load_texture(RigLibrary.WEAPONS_PATH.get_base_dir().path_join(str(pump["file"])))
	_pump.scale = Vector2.ONE * scale_per_texel
	_pump_at = (RigLibrary.vec2(pump["at"]) - grip) * scale_per_texel
	_pump_travel = float(pump["travel"]) * scale_per_texel
	_port_at = (Vector2(port[0], port[1]) + Vector2(port[2], port[3]) * 0.5 - grip) * scale_per_texel
	_foregrip = (RigLibrary.vec2(gun["foregrip"]) - grip) * scale_per_texel
	_show_pump(true)
	visible = true
	_round_length = float(gun.get("round", ROUND_LENGTH))
	_sparks = _on_gun(gun.get("sparks"), grip, scale_per_texel)
	if gun.has("hot") and _hot == null:
		_hot = Sprite2D.new()
		_hot.centered = false
		_hot.region_enabled = true
		_hot.material = CharacterRig._glow_material()
		add_child(_hot)
	if _hot != null:
		_hot.visible = gun.has("hot")
		_hot.self_modulate = Color.BLACK
	if gun.has("hot"):
		var spot := _on_gun(gun["hot"], grip, scale_per_texel)
		_hot.texture = gun["body"]
		_hot.region_rect = Rect2(spot.position / scale_per_texel + grip, spot.size / scale_per_texel)
		_hot.position = spot.position
		_hot.scale = Vector2.ONE * scale_per_texel
	for slide: Dictionary in gun.get("slides", []):
		var moving := GunSlide.new()
		add_child(moving)
		moving.setup(slide, grip, scale_per_texel, _pump.material)
		_slides.append(moving)
	support_hand(0.0)
	reset_physics_interpolation()  # 剛加上去的不從預設的大小和位置補間過來，不然第一格會變得很大


## 同一把槍換了零件：看得到舊的拆下來、新的裝上去。槍口已經是新的，只有樣子慢慢換。
func refit(gun: Dictionary, before: Array[StringName], now: Array[StringName], body: Sprite2D) -> void:
	if _swap == null:
		_swap = GunSwap.new()
	_dressed = gun
	if _swap.begin(gun, before, now, body, _parts[0].material):
		var plain := gun.duplicate()
		for key: String in ["hot", "sparks", "slides"]:
			plain.erase(key)
		present_pump(plain, body)
	else:
		present_pump(gun, body)


func is_refitting() -> bool:
	return _swap != null and _swap.is_moving()


## 開槍、換彈、收槍：不等動作，直接裝好。
func finish_refit() -> void:
	if is_refitting():
		_swap.finish()
		present_pump(_dressed, _body)


## 每個物理格先呼叫，算手要到哪裡。回傳這一步剛好拆下來或裝到底，放聲音用。
func tick_refit(delta: float) -> PartSwap.Beat:
	if _swap == null:
		return PartSwap.Beat.NONE
	var moving := _swap.is_moving()
	var beat := _swap.tick(delta)
	if moving and not _swap.is_moving():
		present_pump(_dressed, _body)
	return beat


## 骨架動完之後呼叫：拿在手裡的零件跟著手。wrist 是後手的手腕，palm 是手腕到掌心。
func place_refit(wrist: Node2D, palm: Vector2) -> void:
	if is_refitting() and wrist != null:
		_swap.place(to_local(wrist.global_position) + palm)


## 換零件時手離開護木多遠。
func refit_hand() -> Vector2:
	return _swap.hand(_foregrip) if is_refitting() else Vector2.ZERO


## 換槍托時槍先放低：放低幾成（0～1）、放到哪裡（從前肩算起的 x、y，槍口的角度）。
func refit_low() -> float:
	return _swap.lowered if is_refitting() else 0.0


func refit_gun() -> Vector3:
	return _swap.low + Vector3(GunSwap.JOLT.x, 0.0, GunSwap.JOLT.y) * _swap.jolt if is_refitting() else Vector3.ZERO


## 後手現在張著（正要去拿零件或剛放開）、後手要畫在零件前面。
func refit_hand_open() -> bool:
	return is_refitting() and _swap.hand_open()


func refit_hand_over() -> bool:
	return is_refitting() and _swap.hand_over()


## 後手離開護木幾成（0～1）：換零件、換上重彈。
func hand_away() -> float:
	return maxf(_away, _swap.hand_away() if is_refitting() else 0.0)


## 開了一槍：簧和槍機動一下。
func fired() -> void:
	finish_refit()
	for slide in _slides:
		slide.fired()


## 蓄力時槍機卡在後面。
func hold(fraction: float) -> void:
	for slide in _slides:
		slide.hold(fraction)


static func _on_gun(box: Variant, grip: Vector2, scale_per_texel: float) -> Rect2:
	if not box is Array or box.size() != 4:
		return Rect2()
	return Rect2((Vector2(box[0], box[1]) - grip) * scale_per_texel, Vector2(box[2], box[3]) * scale_per_texel)


## 每格呼叫：槍口剛開過槍發紅，電叉的兩根棒子偶爾跳一下電。heat 是槍管的熱度（0～1）。
func warm(heat: float, delta: float) -> void:
	if not _has_pump() or not is_visible_in_tree():
		return
	_pump.self_modulate = _body.self_modulate  # 暗處的補光和槍身一樣，不然護木會黑一塊
	for slide in _slides:
		slide.tick(delta, _body.self_modulate)
	var glow := clampf(heat * 4.0, 0.0, 1.0)
	if _hot != null and _hot.visible:
		_hot.self_modulate = HOT * glow
	if not _sparks.has_area():
		return
	_next_spark -= delta
	if _next_spark > 0.0:
		return
	var wait := SPARK_EVERY_HOT if glow > 0.4 else SPARK_EVERY
	_next_spark = randf_range(wait.x, wait.y)
	var at := randf_range(0.0, 0.7)
	Fx.arc(to_global(_sparks.position + _sparks.size * Vector2(at, 0.0)), to_global(_sparks.position + _sparks.size * Vector2(at + randf_range(0.1, 0.3), 1.0)), Fx.SHOCK_COLOR, 0.09, 0.5, 0.3, 0)


func _show_pump(shown: bool) -> void:
	for slide in _slides:
		slide.queue_free()
	_slides.clear()
	if _hot != null:
		_hot.visible = shown
	if _pump != null:
		_pump.visible = shown
	for part in _parts:
		part.visible = not shown


func _has_pump() -> bool:
	return _pump != null and _pump.visible


func update_reload(fraction: float) -> void:
	if not visible or _has_pump() or is_equal_approx(fraction, _progress):
		return
	_progress = fraction
	var latch := smoothstep(0.08, 0.28, fraction) * (1.0 - smoothstep(0.70, 0.94, fraction))
	var travel := smoothstep(0.18, 0.43, fraction) * (1.0 - smoothstep(0.50, 0.82, fraction))
	if _quick:
		travel = smoothstep(0.19, 0.34, fraction) * (1.0 - smoothstep(0.44, 0.67, fraction))
	var size := 1.0 + _tier * 0.11
	var motion := Vector2(-2.0, 23.0)
	var spin := -0.13
	match _feed:
		1:
			motion = Vector2(20.0, 7.0)
			spin = -0.04
		2:
			motion = Vector2(13.0, -16.0)
			spin = 0.18
		3:
			motion = Vector2(-11.0, 18.0)
			spin = 0.32
	_parts[0].position = _sockets[0] + motion * (travel * _scale * size)
	_parts[0].rotation = spin * travel
	var barrel_latch := latch if _tier > 0 else 0.0
	if _tier >= 2:
		barrel_latch = smoothstep(0.05, 0.19, fraction) * (1.0 - smoothstep(0.58, 0.82, fraction))
	_parts[1].position = _sockets[1] + Vector2(-5.0 - 2.0 * _tier, -4.5 * size) * (barrel_latch * _scale)
	var lift := latch
	if _tier == 3:
		# Two-stage servo return, with a short pause while the replacement cell locks.
		lift *= 0.70 + 0.30 * (1.0 - smoothstep(0.49, 0.66, fraction))
	_parts[2].position = _sockets[2] + Vector2(-7.0 - 2.0 * _tier, -10.0 * size) * (lift * _scale)
	_parts[2].rotation = -0.17 * lift
	var seal := smoothstep(0.77, 0.86, fraction) * (1.0 - smoothstep(0.86, 0.98, fraction))
	var gain := 1.0 + seal * _tier * 0.08 * Settings.flash_scale()
	_emitters[2].self_modulate = Color(gain, gain, gain)


## 換上重彈（NE-593）：後手把護木往後拉、退殼，從腰側拿一顆粗彈推進槍機，再抓回護木往前推上。fraction 是蓄到哪裡（0～1）。
## 一般換彈（reloading）在 rack 那一段拉一下護木，手不離開。回傳後手離開前握把多遠（沿著槍的方向）。
func support_hand(fraction: float, reloading := 0.0, rack := CHECK_RACK) -> Vector2:
	_away = 0.0
	if not visible:
		return Vector2.ZERO
	var away := smoothstep(0.17, ROUND_FROM, fraction) * (1.0 - smoothstep(ROUND_TO, 0.88, fraction))
	_away = away
	var pulled := smoothstep(0.0, 0.14, fraction) * (1.0 - smoothstep(0.88, 0.98, fraction))
	if _has_pump():
		pulled = maxf(pulled, smoothstep(rack.x, rack.y, reloading) * (1.0 - smoothstep(rack.z, rack.w, reloading)))
		_pump.position = _pump_at - Vector2(_pump_travel * pulled, 0.0)
	var held := _foregrip - Vector2((_pump_travel if _has_pump() else PUMP) * pulled, 0.0)
	return held.lerp((_port() + ROUND_OFFSET).lerp(_port() + HAND_UNDER, _push(fraction)), away) - _foregrip


func loads_shells() -> bool:
	return visible and _has_pump()


## 泵動槍換彈：pushed 是推到第幾發（小數是這一發推到哪裡），each 是一發佔幾秒。回傳槍身被頂多少（0～1）。
func push_shell(pushed: float, each: float, progress: float) -> float:
	_shell_away = smoothstep(SHELL_HAND.x, SHELL_HAND.y, progress) * (1.0 - smoothstep(SHELL_BACK.x, SHELL_BACK.y, progress))
	_shell = clampf(1.0 - (1.0 - fposmod(pushed, 1.0)) * maxf(1.0, each / SHELL_SLOWEST), 0.0, 1.0) if progress < SHELL_BACK.x else 0.0
	return smoothstep(0.6, 0.8, _shell) * (1.0 - smoothstep(0.82, 1.0, _shell))


## 手從護木到彈倉口的位移；換彈停下來之後停在最後的位置。
func shell_hand() -> Vector2:
	return (_port() + SHELL_LOW.lerp(SHELL_GATE, _shell_push()) - _foregrip) * _shell_away


## 裝子彈時手離開護木幾成（0～1）。
func shell_away() -> float:
	return _shell_away


## 手裡那一發，和開槍拋出來的是同一種；shown 是正在換彈。
func show_shell(shown: bool) -> void:
	shown = shown and _shell > 0.3 and _shell < 0.8
	if _hull == null:
		if not shown:
			return
		_hull = Sprite2D.new()
		_hull.hide()
		_hull.texture = GunfireAtlas.texture()
		_hull.region_enabled = true
		_hull.region_rect = GunfireAtlas.region(GunfireAtlas.pick(&"hull", 0))
		_hull.scale = Vector2.ONE * (SHELL_LENGTH / _hull.region_rect.size.x)
		get_parent().add_child(_hull)
		get_parent().move_child(_hull, 0)  # 畫在槍身後面，推進去就被槍擋住
	var appeared := shown and not _hull.visible
	_hull.visible = shown
	if shown:
		_hull.position = _port() + SHELL_LOW.lerp(SHELL_GATE, _shell_push()) + SHELL_HELD
		if appeared:
			_hull.reset_physics_interpolation()  # 不然第一格還畫在上一發的位置


func _shell_push() -> float:
	return maxf(1.0 - smoothstep(0.0, 0.3, _shell), smoothstep(0.4, 0.78, _shell))


## 手上那顆彈：只在從腰側到推進槍機這一段看得到。
func show_round(fraction: float, tint := Color.WHITE) -> void:
	var shown := visible and fraction > ROUND_FROM and fraction < ROUND_TO
	if _round == null:
		if not shown:
			return
		_round = Sprite2D.new()
		_round.texture = load(ROUND) as Texture2D
		add_child(_round)
	_round.visible = shown
	if shown:
		_round.modulate = tint
		_round.scale = Vector2.ONE * (_round_length / _round.texture.get_width())
		_round.position = (_port() + ROUND_OFFSET - HAND_UNDER).lerp(_port(), _push(fraction))


func _push(fraction: float) -> float:
	return smoothstep(ROUND_FROM, ROUND_TO, fraction)


func _port() -> Vector2:
	if _has_pump():
		return _port_at
	return _sockets[0] + _parts[0].texture.get_size() * _parts[0].scale * 0.5


static func _resolve() -> void:
	_ready_to_resolve = true
	var data := RigLibrary.load_json(DATA)
	var available := RigLibrary.optional_texture(SHEET)
	if available == null:
		push_warning("[FirearmMechanism] 找不到零件圖集，沿用組好的槍械：%s" % SHEET)
		return
	var sheet := LitTextures.load_texture(SHEET)
	var emission := RigLibrary.optional_texture(GLOW)
	if emission != null and emission.get_size() != sheet.get_size():
		push_warning("[FirearmMechanism] 零件發光圖集尺寸錯誤，停用：%s" % GLOW)
		emission = null
	var regions: Variant = data.get("regions")
	var guns: Variant = data.get("guns")
	if not regions is Dictionary or not guns is Dictionary:
		push_warning("[FirearmMechanism] %s 缺少 regions 或 guns" % DATA)
		return
	var styles: Array = []
	var image := Rect2(Vector2.ZERO, sheet.get_size())
	for slot in SLOTS:
		var pair: Variant = regions.get(slot)
		if not pair is Array or pair.size() != 2:
			_invalid(slot)
			return
		var plain := _region(pair[0], image)
		var upgrade := _region(pair[1], image)
		if not plain.has_area() or not upgrade.has_area():
			_invalid(slot)
			return
		styles.append([_skin(sheet, emission, plain), _skin(sheet, emission, upgrade)])
	for name: String in guns:
		var definition: Variant = guns[name]
		if not definition is Dictionary:
			_invalid(name)
			continue
		var body := _region(definition.get("body"), image)
		var visual := RigLibrary.weapon(name)
		var size := RigLibrary.vec2(visual.get("size"))
		var feed := FEEDS.find(str(definition.get("feed")))
		if not body.has_area() or body.size != size or feed < 0:
			_invalid(name)
			continue
		var sockets: Array[Rect2] = []
		for slot in SLOTS:
			var point := _region(definition.get(slot), Rect2(Vector2.ZERO, size))
			if not point.has_area():
				_invalid(name + "/" + slot)
				break
			sockets.append(point)
		if sockets.size() == SLOTS.size():
			_recipes[name] = {"body": _slice(sheet, body), "glow": _slice(emission, body), "feed": feed, "sockets": sockets, "styles": styles}


static func _region(value: Variant, field: Rect2) -> Rect2:
	if not value is Array or value.size() != 4:
		return Rect2()
	for component: Variant in value:
		if (not component is float and not component is int) or not is_finite(float(component)):
			return Rect2()
	var rect := Rect2(float(value[0]), float(value[1]), float(value[2]), float(value[3]))
	return rect if rect.has_area() and field.encloses(rect) else Rect2()


static func _skin(sheet: Texture2D, emission: Texture2D, region: Rect2) -> Dictionary:
	return {"surface": _slice(sheet, region), "glow": _slice(emission, region)}


static func _slice(sheet: Texture2D, region: Rect2) -> AtlasTexture:
	if sheet == null:
		return null
	var texture := AtlasTexture.new()
	texture.atlas = sheet
	texture.region = region
	texture.filter_clip = true
	return texture


static func _invalid(entry: String) -> void:
	push_warning("[FirearmMechanism] %s/%s 的零件資料無效，沿用組好的槍械" % [DATA, entry])
