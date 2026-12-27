class_name AreaFilm
extends Node2D
## 第一次走進一個區域時演的東西（NE-638），一份存檔只演一次。內容寫在 data/area_films/<關卡 id>.json，寫錯時記錄是哪一筆，然後照平常進場。
## kind：
##   film    大區的進場短片：玩家停手看，可以跳過；用的是真的關卡，演完鏡頭回到玩家身後，直接交還操作
##   glance  小區：不鎖操作，鏡頭拉遠看一眼全貌再推回來；不用寫別的
## film 的欄位（x、y 是格子，可以有小數；秒數由小到大）：
##   length   整段幾秒
##   camera   [[秒, x, y, 倍率], …] 1＝平常的遠近；寫 [秒, "rin"] 就是平常玩的時候鏡頭會停的地方，頭尾一定是它
##   props    [{id, cell, pivot, shadow, rim, path: [[秒, 右, 下, 度], …]}, …] 借用關卡裡這一格的擺設來演。位移是像素，最後一筆一定回到 0：
##            演完它就在關卡擺它的地方，跳過、讀檔、再訪都一樣。整段都畫在所有人、箱子、補給與燈的前面，一直到短片結束。
##            pivot 是吊點在第幾列，角度繞著那一點轉；after＝第幾秒才出現；shadow＝往下散開一片影子，兩邊都比貨先掃過去，
##            rim＝邊和稜線留一道冷光、吊著它的天車帶一盞工作燈，盪到暗處也認得出來
##   slings   {from, to, until}：捲揚機（props 第幾個）和貨（props 第幾個）之間的鋼索與吊具，到第幾秒斷；斷了吊具落在貨頂上
##   actors   [{enemy, at, part}, …] 敵人露一下臉：第幾秒開始，part 照 enemy_entrance.gd 的 cameo
##            寫 under（props 第幾個）的話不是一個人：那件東西經過誰頭上，誰就演這一段（停下來抬頭看）
##   shops    [[格, 秒, 開多高], …] 牆面上的店把鐵門拉起來、開燈，見 film_shops.gd
##   rent     收帳人沿街收錢，收完一間那一間才熄燈，要和 shops 一起寫，見 film_rent.gd
##   flood    {door, at, close, ground} 牆上的大滑門被水衝開，紙箱跟著沖出來，見 film_flood.gd；演完紙箱留在地上
##   lift     {ride, cloud, doors} 搭玻璃電梯穿過雲上來，停在她平常進來的地方，見 film_lift.gd
##   pump     泵室的集水槽與葉輪，平常也在關卡裡，見 pump_sump.gd
##   arms     舊廠天花板上的機械臂，平常也在關卡裡，見 factory_arms.gd
##   passage  灰道後牆鐵柵窗後面的走道，平常也在關卡裡，見 gray_passage.gd
##   tower    廣場看得到的廣播塔與喇叭，平常也在關卡裡，見 station_tower.gd
##   crash    街上一排小攤被卡車撞穿；演過以前攤子好好的，之後就是壞的，見 street_crash.gd
##   captions [[秒, 幾秒, {zh, ja, en}], …] 喇叭裡念出來的字，寫在畫面下緣
##   portal   只有從這個出入口進來才演
##   people   [{npc, from, at, speed, turn}, …] 這一區本來就在的人：先站在第 from 格，第 at 秒走回他平常站的地方；
##            只寫 turn: [秒, 方向] 的人留在原地轉過去看；寫 looks: [[秒, 方向, 動作], …] 可以轉好幾次，動作空著＝放下
##   sounds   [[秒, 音效, 音量], …]　shakes [[秒, 像素, 秒數], …]　dust [[秒, x, y, 顆數, 散開幾像素], …]　sparks [[秒, x, y, 顆數], …]
##   still    {from, until, at: [x, y, 倍率]}：「減少動態」時不走鏡頭，只在這一點淡入看這幾秒

signal ended

const DIR := "res://data/area_films"
const SEEN := "seen_area_%s"
const TRACKS := {"sounds": 3, "shakes": 3, "dust": 5, "sparks": 4}
const LENGTH_MAX := 26.0
const FADE := 0.35
## 小區：拉出去、停著看、推回來各幾秒。
const GLANCE := [0.9, 1.5, 1.2]
## 演完之後，路上的人再停手這麼久。
const SAFE_TAIL := 0.8
const TILE := 16.0
const SHADOW := Color(0.62, 0.64, 0.72)
## 工作燈就在貨的正上方：貨離地每一像素，影子的兩邊各往外散幾像素；最外面這麼寬是軟的。貨還沒到影子就先蓋過去。
const SHADOW_SPREAD := 1.1
const SHADOW_SOFT := 22.0
const RIM := preload("res://game/level/environment/cold_rim.gdshader")
const WORK_LIGHT := Color(0.56, 0.74, 0.92)
const WORK_LIGHT_RADIUS := 170.0
const WORK_LIGHT_ENERGY := 0.45
## 冷光在它落定之後幾秒內退掉。
const RIM_FADE := 1.2
## 貨比走道更靠近鏡頭：完整蓋住底下的人、木箱、補給與燈，不會有誰貼在貨上面。
const MOVING_Z := WorldLayers.FRONT_PROPS
## 捲揚機的圖上（44×20）：鋼索從哪裡出來、兩顆輪子的中心與半徑。
const DRUM := Vector2(21.3, 19.0)
const WHEELS: Array[Vector2] = [Vector2(9.0, 3.1), Vector2(36.9, 3.1)]
const WHEEL_RADIUS := 3.0
## 吊具的圖（四倍解析度，art_src/environment/dock_crane/build.py）：環的中心、兩個鉤子勾住吊孔的點、環與左右兩條腿各在哪一塊。
const SLING := "res://art/environment/scene_props/dock_warehouse/dock_warehouse__container_sling.png"
const SLING_SCALE := 0.25
const SLING_WIDTH := 717.0  ## 上面這些座標是照原圖的寬度量的；匯入時縮小過就跟著換算
const SLING_RING := Vector2(358.0, 25.0)
const SLING_HOOKS: Array[Vector2] = [Vector2(31.0, 212.0), Vector2(685.0, 212.0)]
const SLING_RING_RECT := Rect2(327, 0, 62, 54)
const SLING_LEGS: Array[Rect2] = [Rect2(0, 0, 331, 241), Rect2(386, 0, 331, 241)]
## 貨的吊孔離左右邊與頂邊多遠；吊緊時環在頂邊上面多高，斷了以後落到多高、花幾秒。
const SLING_HOLE := Vector2(3.5, 3.0)
const RING_HEIGHT := 21.0
const RING_LANDED := 3.0
const SLING_FALL := 0.3
const PICKUPS_BACK := 0.6
## 吊著的東西離頭上還有多遠，底下的人就停下來。
const UNDER_LEAD := 48.0
## 捲筒到環：兩股鋼索，暗邊襯著亮的鋼色，暗的牆前面也看得到。
const ROPE := Color(0.42, 0.45, 0.5)
const ROPE_EDGE := Color(0.05, 0.05, 0.07)
const ROPE_GAP := 1.8

## 測其他東西的測試不演（tests/smoke_test.gd 關掉）。
static var enabled := true

var spec: Dictionary
var time := 0.0
var _level: Level
var _movers: Array[Dictionary] = []
var _cast: Array[EnemyEntrance] = []
var _done := {}
var _still := false
var _until := 0.0
var _hud_shown := true
var _hint: CanvasLayer
var _cover: ColorRect
var _over := false
var _view := Rect2()
var _slings := Node2D.new()
var _shops: FilmShops
var _rent: FilmRent
var _flood: FilmFlood
var _lift: FilmLift
var _tower: StationTower
var _crash: StreetCrash
var _captions: Control
var _pump: PumpSump
var _arms: FactoryArms
var _passage: GrayPassage
var _people: Array[Dictionary] = []
var _shade := Node2D.new()
var _sling_art: Texture2D
var _put_away: Array[Pickup] = []


## 這一區有東西要演、這份存檔還沒演過，就掛上去開始。
static func attach(level: Level, again := false) -> AreaFilm:
	var id := level.data.id
	var file := "%s/%s.json" % [DIR, id]
	if not enabled or not FileAccess.file_exists(file) or (not again and seen(id)):
		return null
	var loaded := read(file)
	if loaded.is_empty() or not again and StringName(str(loaded.get("portal", level._entry_portal))) != level._entry_portal:
		return null
	GameState.set_flag(StringName(SEEN % id))
	if loaded["kind"] == "glance" and (Settings.get_reduce_ui_motion() or level.camera == null):
		return null
	var film := AreaFilm.new()
	film.name = "AreaFilm"
	film.spec = loaded
	film._level = level
	level.add_child(film)
	return film


## 留在這一區的東西：演過以後沖出來的紙箱、本來就在的集水槽。
static func leave_traces(level: Level) -> void:
	var file := "%s/%s.json" % [DIR, level.data.id]
	if not FileAccess.file_exists(file):
		return
	var loaded := read(file)
	if loaded.has("arms"):
		FactoryArms.install(level, loaded["arms"])
	if loaded.has("passage"):
		GrayPassage.install(level, loaded["passage"])
	if loaded.has("tower"):
		StationTower.install(level, loaded["tower"])
	if loaded.has("crash"):
		StreetCrash.install(level, loaded["crash"])
	if loaded.has("pump"):
		PumpSump.install(level, loaded["pump"])
	if loaded.has("skywalk"):
		SkyWalk.install(level, loaded["skywalk"])
	if loaded.has("flood") and seen(level.data.id) and not level.has_node(^"FilmFlood"):
		var flood := FilmFlood.create(loaded["flood"])
		level.add_child(flood)
		flood.rest()


## 這一區接下來會演進場短片。
static func awaits(id: StringName) -> bool:
	var file := "%s/%s.json" % [DIR, id]
	return enabled and FileAccess.file_exists(file) and not seen(id) and read(file).get("kind") == "film"


## 每一區「演過了」的旗標；劇本載入時一起登記（理由同 EnemyEntrance.flag_defaults）。
static func flag_defaults() -> Dictionary:
	var flags := {}
	for file in DirAccess.get_files_at(DIR):
		flags[SEEN % file.get_basename()] = false
	return flags


static func seen(id: StringName) -> bool:
	return GameState.has_flag(StringName(SEEN % id))


static func read(file: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	var problem := problem_in(parsed)
	if problem != "":
		push_error("[AreaFilm] %s：%s，這一區照平常進場" % [file, problem])
		return {}
	return parsed


## 回傳第一個寫錯的地方；沒有就是空字串。
static func problem_in(raw: Variant) -> String:
	if not raw is Dictionary:
		return "不是物件"
	if raw.get("kind") == "glance":
		return ""
	if raw.get("kind") != "film":
		return "kind 要是 film 或 glance"
	var length: Variant = raw.get("length")
	if not length is float or length <= 0.0 or length > LENGTH_MAX:
		return "length 要大於 0，最多 %d 秒" % LENGTH_MAX
	for track: String in TRACKS:
		var wrong := _rows_problem(raw.get(track, []), TRACKS[track], length)
		if wrong != "":
			return "%s %s" % [track, wrong]
	var camera: Variant = raw.get("camera")
	if not camera is Array or (camera as Array).size() < 3:
		return "camera 至少要三筆"
	var last := 0.0
	for i in (camera as Array).size():
		var row: Variant = camera[i]
		var home: bool = row is Array and (row as Array).size() == 2 and row[1] is String and row[1] == "rin"
		if not row is Array or not home and not _numbers(row, 4) or not row[0] is float or row[0] < last or row[0] > length:
			return "camera 第 %d 筆要依序寫秒數與位置與倍率（或 rin），而且時間不能往回走" % (i + 1)
		if home != (i == 0 or i == (camera as Array).size() - 1):
			return "camera 只有第一筆和最後一筆是 \"rin\""
		last = row[0]
	var props: Variant = raw.get("props", [])
	if not props is Array:
		return "props 要是清單"
	for i in (props as Array).size():
		var row: Variant = props[i]
		if not row is Dictionary or not row.get("id") is String or not row.get("cell") is Array or not _numbers(row["cell"], 2) or not row.get("pivot", 0.0) is float:
			return "props 第 %d 個要有 id 與 cell" % (i + 1)
		var wrong := _rows_problem(row.get("path"), 4, length)
		if wrong != "":
			return "props 第 %d 個的 path %s" % [i + 1, wrong]
		if not row.get("after", 0.0) is float:
			return "props 第 %d 個的 after 要是秒數" % (i + 1)
		if (row["path"] as Array).is_empty() or row["path"][-1].slice(1) != [0.0, 0.0, 0.0]:
			return "props 第 %d 個的 path 最後一筆要回到 0, 0, 0" % (i + 1)
	var shops := _rows_problem((raw.get("shops", []) as Array).map(func(row: Variant) -> Variant: return row.slice(1) if row is Array else row) if raw.get("shops", []) is Array else null, 2, length)
	if shops != "":
		return "shops %s" % shops
	if raw.has("rent"):
		var rent := FilmRent.problem_in(raw["rent"])
		if rent != "" or not raw.has("shops"):
			return rent if rent != "" else "rent 要和 shops 一起寫"
	var people: Variant = raw.get("people", [])
	if not people is Array:
		return "people 要是清單"
	for i in (people as Array).size():
		var row: Variant = people[i]
		var walks: bool = row is Dictionary and row.get("from") is float and row.get("at") is float and row.get("speed") is float
		var looks: bool = row is Dictionary and row.get("looks") is Array and _rows_problem(row["looks"], 3, length) == ""
		if not row is Dictionary or not row.get("npc") is String or not walks and not looks and not (row.get("turn") is Array and _numbers(row["turn"], 2)):
			return "people 第 %d 個要有 npc，加上 from 與 at 與 speed，或是 turn，或是 looks" % (i + 1)
	if raw.has("flood"):
		var wrong := FilmFlood.problem_in(raw["flood"])
		if wrong != "":
			return wrong
	if raw.has("arms"):
		var wrong := FactoryArms.problem_in(raw["arms"])
		if wrong != "":
			return wrong
	if raw.has("passage"):
		var wrong := GrayPassage.problem_in(raw["passage"])
		if wrong != "":
			return wrong
	if raw.has("tower"):
		var wrong := StationTower.problem_in(raw["tower"])
		if wrong != "":
			return wrong
	var said: Variant = raw.get("captions", [])
	if _rows_problem(said, 3, length) != "" or not (said as Array).all(func(row: Array) -> bool: return row[1] is float and row[2] is Dictionary and row[2].has_all(["zh", "ja", "en"])):
		return "captions 每一筆都要寫開始和持續的秒數以及中日英三種文字"
	if raw.has("crash"):
		var wrong := StreetCrash.problem_in(raw["crash"])
		if wrong != "":
			return wrong
	if raw.has("pump"):
		var wrong := PumpSump.problem_in(raw["pump"])
		if wrong != "":
			return wrong
	if raw.has("skywalk"):
		var wrong := SkyWalk.problem_in(raw["skywalk"])
		if wrong != "":
			return wrong
	if raw.has("lift"):
		var wrong := FilmLift.problem_in(raw["lift"])
		if wrong != "":
			return wrong
	var slings: Variant = raw.get("slings")
	if slings != null and (not slings is Dictionary or not _index(slings.get("from"), props) or not _index(slings.get("to"), props) or not slings.get("until") is float):
		return "slings 要有 from、to（props 第幾個）與 until"
	var actors: Variant = raw.get("actors", [])
	if not actors is Array:
		return "actors 要是清單"
	for i in (actors as Array).size():
		var row: Variant = actors[i]
		if not row is Dictionary or not row.get("enemy") is String or not row.get("at") is float:
			return "actors 第 %d 個要有 enemy 與 at" % (i + 1)
		if row.has("under") and not _index(row["under"], props):
			return "actors 第 %d 個的 under 要是 props 第幾個" % (i + 1)
		var wrong := EnemyEntrance.problem_in(row.get("part"))
		if wrong != "" or row["part"]["kind"] != "cameo" or row["at"] + row["part"]["length"] > length:
			return "actors 第 %d 個的 part：%s" % [i + 1, wrong if wrong != "" else "kind 要是 cameo，而且要在短片結束前演完"]
	var still: Variant = raw.get("still")
	if not still is Dictionary or not still.get("from") is float or not still.get("until") is float or still["from"] >= still["until"] or still["until"] > length or not still.get("at") is Array or not _numbers(still["at"], 3):
		return "still 要有 from、until 與 at"
	return ""


static func _index(value: Variant, list: Array) -> bool:
	return value is float and value >= 0.0 and int(value) < list.size()


static func _numbers(row: Array, count: int) -> bool:
	return row.size() == count and row.all(func(value: Variant) -> bool: return value is float)


static func _rows_problem(rows: Variant, count: int, length: float) -> String:
	if not rows is Array:
		return "要是清單"
	var last := 0.0
	for i in (rows as Array).size():
		var row: Variant = rows[i]
		if not row is Array or (row as Array).size() != count or not row[0] is float or row[0] < last or row[0] > length:
			return "第 %d 筆要有 %d 項，秒數由小到大而且不超過 length" % [i + 1, count]
		last = row[0]
	return ""


## 曲線在 at 這一刻的值：經過每一筆、不會衝過頭（單調三次曲線）；頭尾不減速，所以最後一筆是撞上去的。
static func sample(rows: Array, column: int, at: float) -> float:
	var next := 0
	while next < rows.size() and float(rows[next][0]) <= at:
		next += 1
	if next == 0:
		return rows[0][column]
	if next == rows.size():
		return rows[-1][column]
	var from: float = rows[next - 1][column]
	var to: float = rows[next][column]
	var span := float(rows[next][0]) - float(rows[next - 1][0])
	var t := (at - float(rows[next - 1][0])) / span
	var out := _slope(rows, column, next - 1) * span
	var into := _slope(rows, column, next) * span
	var t2 := t * t
	var t3 := t2 * t
	return from * (2.0 * t3 - 3.0 * t2 + 1.0) + out * (t3 - 2.0 * t2 + t) + to * (3.0 * t2 - 2.0 * t3) + into * (t3 - t2)


static func _slope(rows: Array, column: int, i: int) -> float:
	var before := _rate(rows, column, i - 1) if i > 0 else _rate(rows, column, 0)
	var after := _rate(rows, column, i) if i < rows.size() - 1 else before
	return 2.0 * before * after / (before + after) if before * after > 0.0 else 0.0


static func _rate(rows: Array, column: int, i: int) -> float:
	return (float(rows[i + 1][column]) - float(rows[i][column])) / maxf(0.001, float(rows[i + 1][0]) - float(rows[i][0]))


func _ready() -> void:
	process_physics_priority = -20  # 先算好擺設與鏡頭的位置，鏡頭同一格就用
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	EventBus.cinematic_started.connect(finish)
	tree_exiting.connect(_put_back)
	add_child(_slings)  # 小區用不到，也要掛上去才會跟著一起清掉
	add_child(_shade)
	if spec["kind"] == "glance":
		_view = _level._layout.open_rect()
		_level.player.health.damaged.connect(func(_info: DamageInfo) -> void: finish())
		return
	_still = Settings.get_reduce_ui_motion()
	time = float(spec["still"]["from"]) if _still else 0.0
	_until = float(spec["still"]["until"]) if _still else float(spec["length"])
	Lamp.flicker_hold = 1.0  # 壞燈剛好暗掉時會看不到貨櫃經過的路
	_claim_props()
	for node: Node in _level.find_children("*", "Pickup", true, false):
		if (node as Pickup).visible:
			_put_away.append(node)
			(node as Pickup).visible = false
	if spec.has("slings"):
		_sling_art = LitTextures.load_texture(SLING)
	_claim_people()
	if spec.has("shops") and _level._back_wall != null:
		_shops = FilmShops.attach(_level._back_wall, spec["shops"])
		if spec.has("rent"):
			_rent = FilmRent.start(_level, spec["rent"], _shops)
	if spec.has("flood"):
		_flood = FilmFlood.create(spec["flood"])
		_level.add_child(_flood)
		_flood.open(_level._back_wall)
	if spec.has("arms"):
		_arms = FactoryArms.install(_level, spec["arms"])
	if spec.has("passage"):
		_passage = GrayPassage.install(_level, spec["passage"])
	if spec.has("tower"):
		_tower = StationTower.install(_level, spec["tower"])
	if spec.has("crash"):
		_crash = StreetCrash.install(_level, spec["crash"])
	if spec.has("pump"):
		_pump = PumpSump.install(_level, spec["pump"])
	if spec.has("skywalk"):
		SkyWalk.install(_level, spec["skywalk"])
	if spec.has("lift"):
		_lift = FilmLift.attach(_level, spec["lift"], _level.portal(StringName(spec["portal"])))
	for track: String in TRACKS:
		_done[track] = 0
		while _done[track] < (spec.get(track, []) as Array).size() and float(spec[track][_done[track]][0]) < time:
			_done[track] += 1
	_slings.z_index = MOVING_Z
	_slings.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_slings.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	_slings.draw.connect(_draw_slings)
	var multiply := CanvasItemMaterial.new()
	multiply.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	multiply.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_shade.material = multiply
	_shade.z_index = WorldLayers.KEY_LIGHT_FRONT
	_shade.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	_shade.draw.connect(_draw_shade)
	_hud_shown = _level.hud.visible
	_level.hud.visible = false
	_level.player.set_watching(true, _movers[0]["node"] if not _movers.is_empty() else _crash.watched if _crash != null else _looked_at())
	_level.camera.acquire_presentation_focus(self, _level.camera.rest_point())
	_show_hint()
	if _still:
		_cover.color.a = 1.0
	_step(0.0)
	reset_physics_interpolation()


func _input(event: InputEvent) -> void:
	if spec["kind"] == "film" and not _over and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		finish()


func _physics_process(delta: float) -> void:
	if _over:
		return
	if spec["kind"] == "glance":
		_glance(delta)
	elif _still:
		_step(delta)
		# 夾在 0 以上：負的透明度會反過來把畫面加亮。
		_cover.color.a = clampf(maxf(1.0 - (time - float(spec["still"]["from"])) / FADE, 1.0 - (_until - time) / FADE), 0.0, 1.0)
		if time >= _until:
			finish()
	elif Transition.is_active():
		pass  # 進場的轉場還蓋著：等看得到再開始
	else:
		_step(delta)
		if time >= _until:
			_close(false)


## 看一眼全貌：人照常走，鏡頭只是退後。
func _glance(delta: float) -> void:
	time += delta
	var leave: float = GLANCE[0] + GLANCE[1]
	var amount := smoothstep(0.0, GLANCE[0], time) * (1.0 - smoothstep(leave, leave + GLANCE[2], time))
	_level.camera.glance_at(_view, amount)
	if time >= leave + GLANCE[2]:
		_close(false)


func _step(delta: float) -> void:
	time += delta
	for mover in _movers:
		_place(mover)
	_cue()
	_direct()
	if _shops != null:
		_shops.show_at(time)
	if _rent != null:
		_rent.show_at(time, delta)
	if _flood != null:
		_flood.show_at(time, delta)
	if _arms != null:
		_arms.show_at(time, delta)
	if _passage != null:
		_passage.show_at(time)
	if _tower != null:
		_tower.show_at(time, delta)
	if _crash != null:
		_crash.show_at(time, delta)
	if _captions != null:
		_captions.queue_redraw()
	if _pump != null:
		_pump.show_at(time, delta)
	if _lift != null:
		_lift.show_at(time)
	_quiet(delta)
	var at := _camera_at(time)
	if _still:
		at = Vector3(spec["still"]["at"][0] * TILE, spec["still"]["at"][1] * TILE, spec["still"]["at"][2])
	if _lift != null:
		at.y += _lift.drop()
	_level.camera.drive_presentation(self, Vector2(at.x, at.y), at.z)
	_shade.queue_redraw()
	_slings.queue_redraw()


## 這一刻鏡頭看哪裡（x、y 世界座標，z 倍率）。頭尾兩筆接玩家身後，玩家站在哪裡都接得上。
func _camera_at(at: float) -> Vector3:
	var rows: Array = []
	var home := _level.camera.rest_point() / TILE
	for row: Array in spec["camera"]:
		rows.append([row[0], home.x, home.y, 1.0] if row.size() == 2 else row)
	return Vector3(sample(rows, 1, at) * TILE, sample(rows, 2, at) * TILE, sample(rows, 3, at))


func _claim_props() -> void:
	for row: Dictionary in spec.get("props", []):
		var cell := Vector2((float(row["cell"][0]) + 0.5) * TILE, (float(row["cell"][1]) + 0.5) * TILE)
		var found: PropNode = null
		for node in get_tree().get_nodes_in_group(PropNode.GROUP):
			var prop := node as PropNode
			if prop != null and prop.data.id == StringName(row["id"]) and Rect2(prop.home, prop.data.size).has_point(cell):
				found = prop
		if found == null:
			push_error("[AreaFilm] %s 的 (%s) 沒有擺 %s，短片裡少這一件" % [_level.data.id, row["cell"], row["id"]])
			found = PropNode.new()
			found.data = PropData.new()
			found.home = cell
			add_child(found)
		_movers.append({"node": found, "row": row, "z": found.z_index, "interpolation": found.physics_interpolation_mode, "lit": _light_up(found) if row.get("rim", false) else []})
		found.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON


## 冷光邊與工作燈；掛在擺設底下跟著它動，演完一起拿掉。
func _light_up(prop: PropNode) -> Array:
	var rim := Sprite2D.new()
	rim.texture = RigLibrary.optional_texture(prop.data.texture)
	if rim.texture == null:
		return []
	rim.centered = false
	rim.flip_h = prop.flip
	rim.scale = prop.data.size / rim.texture.get_size()
	rim.material = ShaderMaterial.new()
	rim.material.shader = RIM
	rim.material.set_shader_parameter(&"pixels", prop.data.size)
	prop.add_child(rim)
	var light := LightKit.create_point_light(WORK_LIGHT, WORK_LIGHT_RADIUS, WORK_LIGHT_ENERGY)
	light.position = Vector2(prop.data.size.x * 0.5, prop.data.size.y + 10.0)
	prop.add_child(light)
	return [rim, light]


func _place(mover: Dictionary) -> void:
	var node: PropNode = mover["node"]
	if not is_instance_valid(node):
		return
	var path: Array = mover["row"]["path"]
	node.z_index = MOVING_Z
	node.visible = time >= float(mover["row"].get("after", 0.0))
	if not mover["lit"].is_empty():
		var left := clampf(1.0 - (time - float(path[-1][0])) / RIM_FADE, 0.0, 1.0)
		mover["lit"][0].material.set_shader_parameter(&"strength", left)
		mover["lit"][1].energy = WORK_LIGHT_ENERGY * left
	var shift := Vector2(sample(path, 1, time), sample(path, 2, time))
	var tilt := deg_to_rad(sample(path, 3, time))
	var pivot := Vector2(node.home.x + node.data.size.x * 0.5 + shift.x, float(mover["row"].get("pivot", 0.0)) * TILE)
	node.rotation = tilt
	node.global_position = pivot + (node.home + shift - pivot).rotated(tilt)


func _cue() -> void:
	for track: String in TRACKS:
		var rows: Array = spec.get(track, [])
		while _done[track] < rows.size() and time >= float(rows[_done[track]][0]):
			var row: Array = rows[_done[track]]
			_done[track] += 1
			match track:
				"sounds": Sfx.play(StringName(str(row[1])), row[2])
				"shakes": Feel.shake(row[1], row[2])
				"dust": Fx.dust(Vector2(row[1], row[2]) * TILE, int(row[3]), row[4])
				"sparks": Fx.sparks(Vector2(row[1], row[2]) * TILE, Palette.WARNING, int(row[3]), 170.0, 0.45, Vector2.DOWN, 1.4)
	for actor: Dictionary in spec.get("actors", []):
		if time < float(actor["at"]) or _done.has(actor):
			continue
		if actor.has("under"):
			_startle(actor)
			continue
		_done[actor] = true
		for node in get_tree().get_nodes_in_group(&"enemies"):
			var enemy := node as Enemy
			if enemy != null and enemy.data.id == StringName(actor["enemy"]) and not enemy.is_dying() and (enemy.entrance == null or not enemy.entrance.playing):
				_cast.append(EnemyEntrance.cameo(enemy, actor["part"]))
				break


## 吊著的東西到誰頭上，誰就停下來看；一個人只演一次。
func _startle(actor: Dictionary) -> void:
	var node: PropNode = _movers[int(actor["under"])]["node"]
	var middle := node.to_global(node.data.size * 0.5).x
	for other in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := other as Enemy
		if enemy == null or _done.has(enemy.get_instance_id()) or enemy.data.id != StringName(actor["enemy"]) or enemy.is_dying() or enemy.entrance != null and enemy.entrance.playing:
			continue
		if absf(enemy.global_position.x - middle) < node.data.size.x * 0.5 + UNDER_LEAD and enemy.global_position.y > node.to_global(node.data.size).y:
			_done[enemy.get_instance_id()] = true
			_cast.append(EnemyEntrance.cameo(enemy, actor["part"]))


func _claim_people() -> void:
	for row: Dictionary in spec.get("people", []):
		var found: NpcActor = null
		for node in get_tree().get_nodes_in_group(NpcActor.GROUP):
			if (node as NpcActor).data.id == StringName(row["npc"]) and (node as NpcActor).is_present():
				found = node
		if found == null:
			continue  # 劇情走到別的地方時他可能不在：照樣演，少他一個
		_people.append({"actor": found, "row": row, "home": found.global_position, "facing": found._actor.facing, "went": false, "looked": 0})
		if row.has("from"):
			found.global_position.x = (float(row["from"]) + 0.5) * TILE
			found.reset_physics_interpolation()


func _direct() -> void:
	for person in _people:
		var actor: NpcActor = person["actor"]
		var row: Dictionary = person["row"]
		if person["went"] or not is_instance_valid(actor):
			continue
		while row.has("looks") and person["looked"] < row["looks"].size() and time >= float(row["looks"][person["looked"]][0]):
			var look: Array = row["looks"][person["looked"]]
			person["looked"] += 1
			actor.turn_holding(int(look[1]))
			actor.act(StringName(str(look[2])))
		if row.has("from") and time >= float(row["at"]):
			person["went"] = true
			actor.stroll_to(person["home"].x, float(row["speed"]))
		elif row.has("turn") and time >= float(row["turn"][0]):
			person["went"] = true
			actor.turn(int(row["turn"][1]))


## 沒有借擺設來演的短片：她看著「減少動態」時鏡頭停的那一點，不跟著滑鼠轉。那一點就在她身上時不管。
func _looked_at() -> Node2D:
	var at: Array = spec["still"]["at"]
	var spot := Node2D.new()
	spot.position = Vector2(float(at[0]) * TILE, _level.player.global_position.y)
	add_child(spot)
	return spot if absf(spot.position.x - _level.player.global_position.x) > TILE * 2.0 else null


## 玩家站著看的時候誰都不能打她。
func _quiet(delta: float) -> void:
	_level.player.health.grant_invulnerability(delta * 2.0 + SAFE_TAIL, false)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and not enemy.is_dying() and enemy.is_engaged():
			enemy.hush_for(SAFE_TAIL)


## 跳過、劇情開始：東西直接到位。
func finish() -> void:
	if not _over:
		_close(spec["kind"] == "film" and _level.camera.global_position.distance_to(_level.camera.rest_point()) > TILE)


func _close(cut: bool) -> void:
	_put_back()
	if cut:
		# 鏡頭還在別的地方：在暗的那一瞬間換回來，不要整個倉庫倒帶。
		_level.camera.snap_to_target()
		_cover.color.a = 1.0
		var fade := create_tween()
		fade.tween_property(_cover, ^"color:a", 0.0, FADE)
		fade.tween_callback(queue_free)
	else:
		queue_free()
	ended.emit()


func _put_back() -> void:
	if _over:
		return
	_over = true
	if spec["kind"] == "film":
		Lamp.flicker_hold = -1.0
	for part in _cast:
		if is_instance_valid(part):
			part.cut()
	for person in _people:
		var actor: NpcActor = person["actor"]
		if is_instance_valid(actor):
			actor.halt()
			if person["row"].has("looks"):
				actor.act(&"")
				actor.turn_holding(person["facing"])
			actor.global_position = person["home"]
			actor.turn(person["facing"])
	if is_instance_valid(_rent):
		_rent.done()
	if is_instance_valid(_shops):
		_shops.queue_free()
	if is_instance_valid(_flood):
		_flood.rest()
	if is_instance_valid(_lift):
		_lift.done()
	if is_instance_valid(_arms):
		_arms.rest()
	if is_instance_valid(_passage):
		_passage.rest()
	if is_instance_valid(_tower):
		_tower.rest()
	if is_instance_valid(_crash):
		_crash.rest()
	if is_instance_valid(_pump):
		_pump.rest()
	for mover in _movers:
		var node: PropNode = mover["node"]
		if is_instance_valid(node):
			node.rotation = 0.0
			node.global_position = node.home
			node.z_index = mover["z"]
			node.visible = true
			node.physics_interpolation_mode = mover["interpolation"]
			for extra: Node in mover["lit"]:
				extra.queue_free()
	for pickup in _put_away:
		if is_instance_valid(pickup):
			pickup.visible = true
			pickup.modulate.a = 0.0  # 補給慢慢浮出來，不會在交還操作的那一格突然冒出來
			pickup.create_tween().tween_property(pickup, ^"modulate:a", 1.0, PICKUPS_BACK)
	_shade.queue_redraw()
	_slings.queue_redraw()
	if _hint != null:
		_hint.get_child(1).visible = false
	if _captions != null:
		_captions.visible = false
	if not is_instance_valid(_level) or not is_instance_valid(_level.camera):
		return
	_level.camera.glance_at(Rect2(), 0.0)
	if spec["kind"] == "film":
		_level.camera.release_presentation_focus(self)
		_level.hud.visible = _hud_shown
		if is_instance_valid(_level.player):
			_level.player.set_watching(false)


func _show_hint() -> void:
	_hint = CanvasLayer.new()
	_hint.layer = UiLayers.HUD
	_cover = ColorRect.new()
	_cover.color = Color(0.0, 0.0, 0.0, 0.0)
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_child(_cover)
	_hint.add_child(SkipHint.make())
	if spec.has("captions"):
		_captions = Control.new()
		_captions.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_captions.draw.connect(_draw_captions)
		_hint.add_child(_captions)
	add_child(_hint)


## 喇叭念出來的字，和動畫的字幕同一種寫法。
func _draw_captions() -> void:
	_captions.draw_set_transform(Vector2.ZERO, 0.0, _captions.get_viewport_rect().size / FilmShot.FRAME)
	for row: Array in spec["captions"]:
		var inside := minf(time - float(row[0]), float(row[0]) + float(row[1]) - time)
		if inside > 0.0:
			FilmCaptions.write_on(_captions, UiKit.font(), row[2].get(Story.language, row[2]["zh"]), minf(inside / FilmCaptions.FADE, 1.0))


## 貨往下散開的影子：從貨的頂邊一路蓋到地上，越低越寬、邊緣是軟的；人先暗下來，貨才到。貨落地時縮回貨的後面。
func _draw_shade() -> void:
	if _over:
		return
	for mover in _movers:
		if not mover["row"].get("shadow", false):
			continue
		var node: PropNode = mover["node"]
		var size := node.data.size
		var top_left := node.to_global(Vector2.ZERO)
		var top_right := node.to_global(Vector2(size.x, 0.0))
		var ground := node.home.y + size.y
		var clear := ground - (node.to_global(size * Vector2(0.5, 1.0))).y
		if clear < 1.0:
			continue
		var amount := minf(1.0, clear / 12.0)
		var spread := SHADOW_SPREAD * clear
		var dark := Color.WHITE.lerp(SHADOW, amount)
		var tops := [top_left + Vector2(-1.0, 0.0), top_left, top_right, top_right + Vector2(1.0, 0.0)]
		var feet := [top_left.x - spread - SHADOW_SOFT, top_left.x - spread, top_right.x + spread, top_right.x + spread + SHADOW_SOFT]
		var tones := [Color.WHITE, dark, dark, Color.WHITE]
		for i in 3:
			_shade.draw_polygon([tops[i], tops[i + 1], Vector2(feet[i + 1], ground), Vector2(feet[i], ground)], [tones[i], tones[i + 1], tones[i + 1], tones[i]])


## 捲揚機的輪子、鋼索與吊具。吊緊時環在貨頂上方；斷了以後環掉下來，兩條腿攤平，鋼索的斷頭在捲筒下面晃。
func _draw_slings() -> void:
	var spec_slings: Variant = spec.get("slings")
	if _over or spec_slings == null:
		return
	var crane: PropNode = _movers[int(spec_slings["from"])]["node"]
	var load_node: PropNode = _movers[int(spec_slings["to"])]["node"]
	var loose := time - float(spec_slings["until"])
	for wheel in WHEELS:
		var spoke := Vector2.from_angle(crane.global_position.x / WHEEL_RADIUS) * (WHEEL_RADIUS - 0.6)
		_slings.draw_line(crane.to_global(wheel) - spoke, crane.to_global(wheel) + spoke, Color(0.09, 0.09, 0.1, 0.8), 0.6)
	var middle := load_node.data.size.x * 0.5
	var fallen := clampf(loose / SLING_FALL, 0.0, 1.0)
	fallen *= fallen
	var ring := load_node.to_global(Vector2(middle, -lerpf(RING_HEIGHT, RING_LANDED, fallen)))
	var drum := crane.to_global(DRUM)
	if loose <= 0.0:
		var bow := Vector2(sin(time * 9.0) * 0.8, 0.0)
		_draw_rope([drum, drum.lerp(ring, 0.5) + bow, ring + Vector2(0.0, -SLING_RING.y * SLING_SCALE + 1.0)])
	else:
		var swing := sin(loose * 11.0) * exp(-loose * 1.3) * 0.9
		_draw_rope([drum, drum + Vector2(0.0, 6.0).rotated(swing * 0.6), drum + Vector2(0.0, 14.0).rotated(swing)])
	if _sling_art == null or loose > SLING_FALL and _movers.any(func(mover: Dictionary) -> bool: return mover["row"].has("after") and (mover["node"] as PropNode).visible):
		return
	var shrunk := _sling_art.get_width() / SLING_WIDTH
	for i in 2:
		var hole := load_node.to_global(Vector2(SLING_HOLE.x if i == 0 else load_node.data.size.x - SLING_HOLE.x, SLING_HOLE.y))
		var drawn := SLING_RING - SLING_HOOKS[i]
		_slings.draw_set_transform(hole, (ring - hole).angle() - drawn.angle(), Vector2.ONE * hole.distance_to(ring) / drawn.length())  # 攤平時離環近一點，跟著短一點，不會穿過環
		_slings.draw_texture_rect_region(_sling_art, Rect2(SLING_LEGS[i].position - SLING_HOOKS[i], SLING_LEGS[i].size), _shrink(SLING_LEGS[i], shrunk))
	_slings.draw_set_transform(ring, load_node.rotation, Vector2(1.0, lerpf(1.0, 0.45, fallen)) * SLING_SCALE)
	_slings.draw_texture_rect_region(_sling_art, Rect2(SLING_RING_RECT.position - SLING_RING, SLING_RING_RECT.size), _shrink(SLING_RING_RECT, shrunk))
	_slings.draw_set_transform(Vector2.ZERO)


static func _shrink(rect: Rect2, by: float) -> Rect2:
	return Rect2(rect.position * by, rect.size * by)


func _draw_rope(points: PackedVector2Array) -> void:
	for side: float in [-0.5, 0.5]:
		var strand := points.duplicate()
		for i in strand.size():
			strand[i].x += side * ROPE_GAP
		_slings.draw_polyline(strand, ROPE_EDGE, 1.7)
		_slings.draw_polyline(strand, ROPE, 0.8)
