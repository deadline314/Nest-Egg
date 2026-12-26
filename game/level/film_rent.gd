class_name FilmRent
extends CollectorRound
## 進場短片裡利息沿街收錢（NE-638 公眾攤道）：每一間都停下來，拿到錢、記進帳本、轉身走開，那一間的燈才滅。
## 抱帳本、翻頁、遞東西的手和「跟著收帳人走一圈」是同一套，這裡只排順序。
## 資料：{npc, from 從第幾格走進來, at 第幾秒開始走, speed,
##   stops [{shop 店在第幾格, x, facing 站在哪、面向哪, how, money 圖, payer 誰付, at 錢放在哪}, …]  最後一站是他平常站的地方,
##   extras [{id, rig, x, facing, window, shop}, …] 只在短片裡出現的人；window＝躲在櫃檯後面，只露出這一塊}
## how：hand 攤主先拿好等他　pockets 翻口袋翻很久　left 錢放在那裡，自己拿

const HOWS: Array[String] = ["hand", "pockets", "left"]
## 他離這麼近，付錢的人就開始動。
const NEAR := 74.0
## 到了以後幾秒拿到錢；翻口袋的要等比較久。
const TAKE := {"hand": 0.5, "left": 0.5, "pockets": 2.35}
## 不是從中間拿的東西：捏著上面哪裡（袋口）。
const GRAB := {"pouch": Vector2(0.0, -3.4)}
const REACH_TIME := 0.36
## 拿到錢以後：收進背心、翻開帳本、打勾、闔上轉身、燈滅。
const STOW := 0.12
const WRITE := 0.45
const TICK := 0.86
const GO := 1.14
const DARK := 1.5
const WAITING := Vector2(12.0, -41.0)       ## 拿著錢等的手，從他腳下算（往面向的那一側）
const DUCK := 13.0
const TILE := 16.0

var _film: Dictionary
var _shops: FilmShops
var _extras: Array[NpcActor] = []
var _at_stop := 0
var _arrived := false
var _near := false
var _clock := 0.0
var _facing_home := -1
var _darkened := 0


static func problem_in(raw: Variant) -> String:
	if not raw is Dictionary or not raw.get("npc") is String or not raw.get("from") is float or not raw.get("at") is float or not raw.get("speed") is float:
		return "rent 要有 npc、from、at、speed"
	if not raw.get("stops") is Array or raw["stops"].is_empty() or not raw.get("extras", []) is Array:
		return "rent 要有 stops（清單），extras 也要是清單"
	for i in (raw["stops"] as Array).size():
		var row: Variant = raw["stops"][i]
		if not row is Dictionary or not row.get("shop") is float or not row.get("x") is float or not row.get("facing") is float \
				or not row.get("how") in HOWS or not HEIGHTS.has(row.get("money")):
			return "rent 第 %d 站要有 shop、x、facing、how（%s）、money" % [i + 1, "、".join(HOWS)]
		if row["how"] == "left" and not AreaFilm._numbers(row.get("at"), 2) or row["how"] != "left" and not row.get("payer") is String:
			return "rent 第 %d 站：自己拿的要有 at，別人付的要有 payer" % (i + 1)
	for i in (raw.get("extras", []) as Array).size():
		var row: Variant = raw["extras"][i]
		if not row is Dictionary or not row.get("id") is String or not row.get("rig") is String or not row.get("x") is float or not row.get("facing") is float \
				or row.has("window") and (not AreaFilm._numbers(row["window"], 4) or not row.get("shop") is float):
			return "rent 的 extras 第 %d 個要有 id、rig、x、facing；有 window 的還要有 shop" % (i + 1)
	return ""


static func start(level: Level, spec: Dictionary, shops: FilmShops) -> FilmRent:
	var rent := FilmRent.new()
	rent.name = "FilmRent"
	rent._film = spec
	rent._shops = shops
	rent._playable = false   # 平常那一圈的規則（下雨、被發現、旗標）都不跑
	level.add_child(rent)
	rent._cast_extras(level)
	rent._npc = rent._find(str(spec["npc"]))
	if rent._npc != null and not rent._npc.is_present():
		rent._npc = null   # 劇情走到別的地方，他不在：燈自己一間一間熄
	if rent._npc != null:
		rent._facing_home = rent._npc.looks()
		rent._home = rent._npc.global_position.x
		rent._npc.occupied = true
		rent._npc.hold_still()
		rent._npc.global_position.x = (float(spec["from"]) + 0.5) * TILE
		rent._npc.reset_physics_interpolation()
		rent._hold_book()
		rent._tuck_book(0.0)
	for i in spec["stops"].size():
		var row: Dictionary = spec["stops"][i]
		if row["how"] == "left":
			var money := rent._item(str(row["money"]), null, &"")
			rent._items.erase(str(row["money"]))
			rent._items[rent._money(i)] = money
			money.global_position = Vector2(row["at"][0], row["at"][1])
			money.z_index = WorldLayers.PROPS
			money.visible = false
	return rent


func _money(i: int) -> String:
	return "money%d" % i


func _cast_extras(level: Level) -> void:
	for row: Dictionary in _film.get("extras", []):
		var data := NpcData.new()
		data.id = StringName(str(row["id"]))
		data.rig_id = str(row["rig"])
		data.facing = int(row["facing"])
		data.bystander = true
		if row.has("window"):
			data.window = Rect2(row["window"][0], row["window"][1], row["window"][2], row["window"][3])
			data.window_rise = -DUCK
		var actor := NpcActor.new()
		actor.configure(data, Vector2i(int(float(row["x"]) / TILE), 0))
		level.add_child(actor)
		actor.occupied = true
		actor.global_position = Vector2(row["x"], _floor_y())
		actor.visible = not row.has("window")
		actor.set_meta(&"shop", row.get("shop", -1.0))
		_extras.append(actor)


func _floor_y() -> float:
	var walker := _find(str(_film["npc"]))
	return walker.global_position.y if walker != null else 0.0


## 躲在櫃檯後面的人探出來多少（0 縮著、1 看得到臉）。
func _peek(actor: NpcActor, out: float) -> void:
	var window := actor.data.window
	for opening in actor.get_children():
		if opening is Control and opening.clip_contents:
			var room := opening.get_child(0) as Node2D
			room.create_tween().tween_property(room, "position:y", -window.position.y + DUCK * (1.0 - out), 0.3).set_trans(Tween.TRANS_SINE)


func show_at(time: float, delta: float) -> void:
	_open_up()
	if time < float(_film["at"]):
		return
	if _npc == null:
		var left := int((time - float(_film["at"])) / 0.8)
		while _darkened < mini(left, _film["stops"].size()):
			_go_dark(_film["stops"][_darkened])
		return
	if _at_stop >= _film["stops"].size():
		return
	var stop_row: Dictionary = _film["stops"][_at_stop]
	_other = _find(str(stop_row["payer"])) if stop_row.has("payer") else null
	if not _near and absf(_at() - float(stop_row["x"])) < NEAR:
		_near = true
		_clock = 0.0
		_get_ready(stop_row)
	if not _arrived:
		_clock += delta
		if stop_row["how"] == "pockets" and _near:
			_search(_clock)
		if absf(_at() - float(stop_row["x"])) < 1.0:
			_npc.halt()
			_npc.global_position.x = float(stop_row["x"])
			_npc.turn(int(stop_row["facing"]))
			_npc.act(&"", UPRIGHT)
			_arrived = true
			_time = 0.0
		elif not _npc.is_strolling():
			_npc.stroll_to(float(stop_row["x"]), float(_film["speed"]))
		return
	_time += delta
	_clock += delta
	if stop_row["how"] == "pockets":
		_search(_clock)
	_take(stop_row)


## 門拉起來了，櫃檯上的錢和後面的人才看得到。
func _open_up() -> void:
	for i in _film["stops"].size():
		var money: Sprite2D = _items.get(_money(i))
		if money != null and not money.visible and not money.has_meta(&"taken"):
			money.visible = _shops.open_at(float(_film["stops"][i]["shop"]))
	for actor in _extras:
		if not actor.visible and _shops.open_at(float(actor.get_meta(&"shop"))):
			actor.visible = true
			_peek(actor, 1.0)


func _get_ready(row: Dictionary) -> void:
	for actor in _extras:
		if actor.data.window.has_area() and float(actor.get_meta(&"shop")) == float(row["shop"]):
			_peek(actor, 0.0)
	if _other == null:
		return
	if row["how"] == "hand":
		_offer(row, 0.45)
	else:
		_other.act(&"", READ)


## 把錢遞出去：窗口裡的人伸到窗台上，其他人伸到身前。
func _offer(row: Dictionary, seconds: float) -> void:
	var side := Vector2(_other.looks(), 1.0)
	var to: Vector2 = Vector2(row["at"][0], row["at"][1]) if row.has("at") else _other.global_position + WAITING * side
	var hand := StringName(str(row.get("hand", "front")))
	_pinch(_other, hand, to, seconds, -0.2)
	var money := _item(str(row["money"]), _other, hand)
	_items.erase(str(row["money"]))
	_items[_money(_at_stop)] = money
	_held[_money(_at_stop)] = _held[str(row["money"])]
	_held.erase(str(row["money"]))


## 摸褲袋、摸另一邊、摸胸口，才找到。
func _search(at: float) -> void:
	if _other == null:
		return
	var feet := _other.global_position
	var side := Vector2(_other.looks(), 1.0)
	var step := get_physics_process_delta_time()
	for beat: Array in [[0.05, &"front", Vector2(7.0, -35.0)], [0.75, &"back", Vector2(5.0, -35.0)], [1.4, &"front", Vector2(5.0, -40.0)]]:
		if at >= beat[0] and at - step < beat[0]:
			_reach(_other, beat[1], feet + (beat[2] as Vector2) * side, 0.35, 0.9)
			Sfx.play(&"foley_paper", -20.0)


func _take(row: Dictionary) -> void:
	var name_of := _money(_at_stop)
	var got: float = TAKE[row["how"]]
	var side := Vector2(_npc.looks(), 1.0)
	if row["how"] == "pockets" and _step(got - 0.75) and _other != null:
		_release(_other, &"back")
		_offer(row, 0.4)
		_other.act(&"", UPRIGHT)
	var money: Sprite2D = _items.get(name_of)
	if _step(got - REACH_TIME) and money != null:
		_pinch(_npc, &"front", money.global_position + _grab(row), REACH_TIME - 0.03, -0.2)
	if _step(got) and money != null:
		if not _held.has(name_of):   # 本來放在櫃檯上，現在在他手上
			_held[name_of] = {"who": _npc, "hand": &"front", "off": Vector2.ZERO, "turn": 0.0, "open": 1.0, "art": row["money"]}
			money.z_index = 0
		_pass(name_of, _npc, &"front", _grab(row), 0.0, 0.1)
		Sfx.play(&"pickup" if row["money"] == "token" else &"foley_paper", -14.0)
	if _step(got + STOW):
		_pinch(_npc, &"front", _npc.global_position + Vector2(4.0, -33.0) * side, 0.28)
		if _other != null:
			_release(_other, StringName(str(row.get("hand", "front"))))
	if _step(got + WRITE):
		if money != null:
			money.visible = false
			money.set_meta(&"taken", true)
		_open_book(0.32)
		if _other != null:
			_other.act(&"", &"look_down")
	if _step(got + TICK):
		_pinch(_npc, &"front", _npc.global_position + (OPEN_PAGE + Vector2(-1.6, 2.4)) * side, 0.12, -0.35)
		Sfx.play(&"foley_paper", -17.0)
	if _step(got + GO):
		_tuck_book(0.3)
		if _at_stop + 1 < _film["stops"].size():
			_npc.stroll_to(float(_film["stops"][_at_stop + 1]["x"]), float(_film["speed"]))
	if _step(got + DARK):
		_go_dark(row)
		if _other != null:
			_other.act(&"")
		_at_stop += 1
		_arrived = false
		_near = false


func _grab(row: Dictionary) -> Vector2:
	return GRAB.get(row["money"], Vector2.ZERO)


func _go_dark(row: Dictionary) -> void:
	_shops.darken(float(row["shop"]))
	_darkened += 1
	Sfx.play(&"switch", -8.0)


## 演完或跳過：每個人回到平常的樣子，只在短片裡出現的人拿掉。
func done() -> void:
	for actor in _extras:
		if is_instance_valid(actor):
			actor.queue_free()
	var everyone: Array[NpcActor] = [_npc]
	for row: Dictionary in _film["stops"]:
		if row.has("payer"):
			everyone.append(_find(str(row["payer"])))
	for actor in everyone:
		if is_instance_valid(actor) and not actor in _extras:
			_release(actor, &"front")
			_release(actor, &"back")
			actor.stand_easy()
			actor.act(&"")
	if is_instance_valid(_npc):
		_npc.halt()
		_npc.global_position.x = _home
		_npc.turn(_facing_home)
		_npc.occupied = false
	for money: Sprite2D in _items.values():
		if is_instance_valid(money):
			money.queue_free()
	_items.clear()
	_held.clear()
	queue_free()
