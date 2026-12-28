class_name StreetAct
extends Node2D
## 路上的小戲（ST-90）：主角走過時，路人自己演一小段，不鎖操作、不等玩家。走掉就收回原樣，回頭再看得到一次；
## 演完寫旗標，之後人就停在最後的樣子。內容寫在 data/street_acts/<名稱>.json，由地圖 JSON 的 street_acts（路徑清單）掛上：
##   flag 演完寫的旗標；zone [起欄, 訖欄]：主角走進來才開始；row 腳站的那一列；leave 主角離演的地方幾格就當作走掉
##   cast  {名字: {"npc": 人物資料路徑, "col": 起點的欄, "feet": 一開始換上的腳的貼圖, "window": [起欄, 訖欄, 窗台離地, 窗頂離地]（站在窗子裡）}}
##   props {名字: {"texture", "scale", "grip": 握在貼圖的哪一點, "at": [欄, 離地高度]（一開始就擺著）}}；
##         沒有貼圖的寫 "box": [寬, 高] 與 "color"（門縫的光、影子），或 "glow": [寬, 高]（往外淡掉的一灘光，at 是中心），"lit": true 是自己會亮的
##         "sheet": [欄數, 列數] 是一格一格的影片（螢幕裡的畫面），用 film 步驟放
##         cast 寫 "here": true 的是地圖上本來就站在那裡的人，借來演，位置不動
##   voices {講者: [欄, 離地高度]}：看不到人的聲音從哪裡傳出來（廣場的喇叭）
##   since 有這個旗標以後才出現；until 有這個旗標以後就不再出現；not_while [從哪個旗標, 到哪個旗標]：這兩個之間先不出現（別人正在用這個地方）
##         scale 可以寫 [寬, 高] 兩個倍率；cast 的 lift 是站在多高的東西上（階梯，像素）
##         "in_front_of": 名字 是畫在那個人前面的東西（他站在車斗後面，側板擋住他的手）
##   sparks {名字: {"at": [欄, 離地高度], "every": 隔幾秒噴一次}}：漏電的地方，開演前就一直噴，用 sparks 步驟開關
##   hum {"id", "at": [欄, 離地高度], "reach": 幾格外就聽不到, "volume"}：一直在響的東西（怠速的引擎）
##   dogs  {名字: {"col": 柱子在哪一欄, "full": 繞滿幾圈, "turns": 開演時已經繞了幾圈, "window"}}：拴在柱子上的看門狗（TetheredDog）
##   before 開演前就做好的步驟（手上已經提著東西）；steps 依序做，每一步一個 "do"：
##     walk {who, col, speed}　face {who, dir}（0＝面向主角）　pose {who, pose}　gesture {who, gesture, loop}
##     reach {who, hand, at: [前方, 離地高度], angle, time}（"space": "chest" 是抱在身前，at 從腰量 [前方, 下方]，走路時跟著胸口）　carry {who, hand, load}（垂手提著）　release {who, hand}
##       這兩種與 take 可以寫 shape（角色資料的 grip_shapes）：手用那種握法合起來，到 release 才張開
##     take {prop, who, hand, offset: [前方, 下方], angle}　put {prop, at: [欄, 離地高度], time, tone（放下以後的明暗）}　hide {prop}
##     feet {who, texture}（空白＝換回自己的）　wear {who, parts: {部件名稱: 貼圖}}（戴手套、換袖子）　say {scene}（說完才往下）　sound {id, volume}　wait {seconds}
##     glow {prop, to, time}（亮暗 0～1）　slide {prop, at, time}
##     circle {dog, turns, time}（繞到第幾圈）　dog {dog, state}　lead {who, hand, dog}（牽著牠）　dog_walk {dog, col, time}（解開，走到那一欄）
##     hang {prop, who, bone, offset}（掛在身上，跟著那根骨頭）　leave {who, time}（走出去，看不見了；time＝慢慢走進暗處）　appear {who, time}（從門口的暗處走出來）　door {col, open}（離那一欄最近的出入口，把門打開或關上）
##     tilt {prop, who, hand}（扶著，底端不動，跟著手傾斜）　drop {prop, angle, time}（放手，倒到那個角度；0＝平躺，-90＝直立）
##     swing {prop, to, time}（門片繞著握點那一邊轉開；1＝關著，越小開越大）　sparks {sparks, on}
##     film {prop, frames, fps}（把 sheet 的每一格放一遍，停在最後一格）
##     flash {}（遠處一道閃電，雷聲隨後到）
##     song {id, at, volume}（那個位置開始放歌，放到離開這張地圖）
##     seen {}（看過了：後面只剩走掉，主角離開也不用重來）
##   每一步可以寫 "with": true：不等它做完就往下
## 資料有錯時記錄是哪個檔、哪一步，那一齣就不演，不影響關卡。

const DIR := "res://data/street_acts"
## 步驟要有的欄位。
const NEEDS := {"walk": ["who", "col"], "face": ["who", "dir"], "pose": ["who", "pose"], "gesture": ["who", "gesture"], "reach": ["who", "hand", "at"],
	"carry": ["who", "hand"], "release": ["who", "hand"], "take": ["prop", "who", "hand"], "put": ["prop", "at"], "hide": ["prop"], "feet": ["who", "texture"], "say": ["scene"],
	"sound": ["id"], "wait": ["seconds"], "glow": ["prop", "to"], "slide": ["prop", "at"],
	"circle": ["dog", "turns", "time"], "dog": ["dog", "state"], "lead": ["who", "hand", "dog"], "dog_walk": ["dog", "col", "time"],
	"hang": ["prop", "who", "bone"], "leave": ["who"], "appear": ["who"], "door": ["col", "open"], "seen": [], "tilt": ["prop", "who", "hand"], "drop": ["prop", "angle"], "wear": ["who", "parts"], "swing": ["prop", "to"], "sparks": ["sparks", "on"], "film": ["prop", "frames", "fps"], "flash": [], "song": ["id", "at"]}
const FEET: Array[StringName] = [&"foot_front", &"foot_back"]
const LEAVE := 30.0
## 還沒開演、離起演範圍超過這麼多格就先不畫（一個畫面寬 40 格，走進畫面以前就出現）。
const DRAW_REACH := 48.0
## 漏電的聲音聽得到多遠（格）。
const ZAP_REACH := 22.0
const ZAP_VOLUME := -20.0
const REACH_SLACK := 4.0
## 一灘光的貼圖邊長。
const SPOT := 64
## 歌聽得到多遠（格）。
const SONG_REACH := 60.0

## 演出全部跟著自己的節拍等：離開關卡時這個節點連同還在等的步驟一起消失，不會有步驟醒來找不到人。
signal _beat

var path := ""
var playing := false
var done := false

var _spec: Dictionary = {}
var _layout: LevelLayout
var _player: Player
var _entities: Node2D
var _cast: Dictionary[String, NpcActor] = {}
var _props: Dictionary[String, Sprite2D] = {}
var _dogs: Dictionary[String, TetheredDog] = {}
## 誰牽著哪隻狗：狗的名字 → [NpcActor, 哪隻手]。
var _leads := {}
## 窗子裡的人和狗共用同一格窗。
var _windows: Dictionary[Array, Control] = {}
## 拿在手上的東西：名字 → {npc, hand, offset, angle}。
var _held := {}
## 扶著的長東西：名字 → [NpcActor, 哪隻手]；底端不動，跟著手的高低傾斜。
var _tilts := {}
var _level: Level
## 原本的腳、手與袖子（換掉時才記）。
var _own_parts: Dictionary[Sprite2D, Texture2D] = {}
## 漏電的地方：名字 → {node, on, wait}。
var _sparks := {}
## 第幾次演；走掉或離開關卡就加一，還在等的步驟醒來看到號碼不對就停手。
var _run := 0
var _seen := false
## 伸手卻沒摸到的步驟（差多少像素），測試會看。
var misses: PackedStringArray = []
var _aims := {}
var _shown := true


static func read(from: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(from)) if FileAccess.file_exists(from) else null
	var problem := problem_in(parsed)
	if not problem.is_empty():
		push_error("[StreetAct] %s：%s，這一齣不演" % [from, problem])
		return {}
	return parsed


## 資料哪裡不對；空字串＝沒問題。
static func problem_in(spec: Variant) -> String:
	if not spec is Dictionary:
		return "找不到或不是物件"
	for key: String in ["flag", "zone", "row", "cast", "steps"]:
		if not (spec as Dictionary).has(key):
			return "缺少 %s" % key
	var cast: Dictionary = spec["cast"]
	var props: Dictionary = spec.get("props", {})
	for id: String in cast:
		if not ResourceLoader.exists(str(cast[id].get("npc", ""))) or not (cast[id].has("col") or cast[id].get("here", false)):
			return "cast 的 %s 要有讀得到的 npc 與 col（或 here）" % id
	for id: String in props:
		if not props[id].has("box") and not props[id].has("glow") and not ResourceLoader.exists(str(props[id].get("texture", ""))):
			return "props 的 %s 沒有貼圖" % id
	var all: Array = spec.get("before", []) + spec["steps"]
	for i in all.size():
		var step: Dictionary = all[i]
		var verb := str(step.get("do", ""))
		if not NEEDS.has(verb):
			return "第 %d 步的 do「%s」不認得" % [i, verb]
		if not step.has_all(NEEDS[verb]):
			return "第 %d 步 %s 缺少 %s 其中一項" % [i, verb, NEEDS[verb]]
		if step.has("who") and not cast.has(step["who"]) or step.has("prop") and not props.has(step["prop"]) or step.has("dog") and not (spec.get("dogs", {}) as Dictionary).has(step["dog"]):
			return "第 %d 步 %s 指到沒有登記的人或東西" % [i, verb]
		if step.has("sparks") and not (spec.get("sparks", {}) as Dictionary).has(step["sparks"]):
			return "第 %d 步 sparks 指到沒有登記的地方" % i
	return ""


static func scene_ids(from: String) -> PackedStringArray:
	var ids := PackedStringArray()
	for step: Dictionary in read(from).get("steps", []):
		if step["do"] == "say":
			ids.append(str(step["scene"]))
	return ids


static func flag(from: String) -> String:
	return str(read(from).get("flag", ""))


## 每一齣「演過了」的旗標；劇本載入時一起登記（理由同 EnemyEntrance.flag_defaults）。
static func flag_defaults() -> Dictionary:
	var flags := {}
	for file in DirAccess.get_files_at(DIR):
		if file.get_extension() == "json" and flag(DIR.path_join(file)) != "":
			flags[flag(DIR.path_join(file))] = false
	return flags


## 這張地圖登記了哪幾齣。
static func listed(data: LevelData) -> PackedStringArray:
	var raw: Variant = data.load_layout_value("street_acts")
	return PackedStringArray(raw) if raw is Array else PackedStringArray()


## 把地圖 JSON 登記的每一齣掛到關卡上。
static func attach(level: Level, layout: LevelLayout, entities: Node2D) -> void:
	for entry in listed(level.data):
		add(level, layout, entities, entry)


## 掛上一齣；資料壞了或已經過了時候就回 null。
static func add(level: Level, layout: LevelLayout, entities: Node2D, entry: String) -> StreetAct:
	var act := StreetAct.new()
	act.name = entry.get_file().get_basename()
	act.path = entry
	act._spec = read(act.path)
	act._level = level
	act._layout = layout
	act._player = level.player
	act._entities = entities
	if act._spec.is_empty() or GameState.has_flag(StringName(str(act._spec.get("until", "")))):
		act.free()
		return null
	level.add_child(act)
	return act


func _ready() -> void:
	process_priority = 60   # 排在人物之後：東西跟著手走
	for id: String in _spec["cast"]:
		var member: Dictionary = _spec["cast"][id]
		if member.get("here", false):
			_borrow(id, str(member["npc"]))
			continue
		var npc := NpcActor.new()
		npc.configure(load(str(member["npc"])) as NpcData, Vector2i(int(member["col"]), int(_spec["row"])))
		var home: Node = _home_of(member)
		if home != _entities:
			npc.z_index = TetheredDog.PERSON_LAYER
		npc.position = _at(float(member["col"])) - Vector2(0.0, float(member.get("lift", 0.0))) - ((home as Control).position if home is Control else Vector2.ZERO)
		home.add_child(npc)
		_cast[id] = npc
	for id: String in _spec.get("dogs", {}):
		var entry: Dictionary = _spec["dogs"][id]
		var dog := TetheredDog.new()
		dog.full = float(entry.get("full", 3.0))
		dog.z_index = TetheredDog.LAYER - WorldLayers.ENTITY_BEHIND
		_home_of(entry).add_child(dog)
		dog.global_position = _at(float(entry["col"]))
		_dogs[id] = dog
	for id: String in _spec.get("props", {}):
		_props[id] = _make_prop(_spec["props"][id])
	for id: String in _spec.get("sparks", {}):
		var sparks := LampSparks.new()
		sparks.z_index = WorldLayers.ENTITY_BEHIND + 3
		_entities.add_child(sparks)
		sparks.global_position = _spot(_spec["sparks"][id]["at"])
		_sparks[id] = {"node": sparks, "on": true, "wait": 0.0}
	for speaker: String in _spec.get("voices", {}):
		var voice := Node2D.new()
		voice.set_meta(MapBubbles.VOICE_OF, speaker)
		voice.add_to_group(MapBubbles.VOICES)
		_entities.add_child(voice)
		voice.global_position = _spot(_spec["voices"][speaker])
	if _spec.has("hum"):
		_loop(_spec["hum"], float(_spec["hum"].get("reach", SONG_REACH)))
	_set_up()
	if GameState.has_flag(StringName(str(_spec["flag"]))):
		_finish()


## 地圖上本來就在的人；找不到就記錄，用到他的步驟會略過。
func _borrow(id: String, resource_path: String) -> void:
	for node in _entities.get_children():
		if node is NpcActor and (node as NpcActor).data.resource_path == resource_path:
			_cast[id] = node
			return
	push_error("[StreetAct] %s：這張地圖上沒有 %s" % [path, resource_path])


## 還沒到時候（since），或別人正在用這個地方（not_while）：人和東西先收起來。
func _busy() -> bool:
	var since := StringName(str(_spec.get("since", "")))
	if since != &"" and not GameState.has_flag(since):
		return true
	var span: Array = _spec.get("not_while", [])
	return span.size() == 2 and GameState.has_flag(StringName(str(span[0]))) and not GameState.has_flag(StringName(str(span[1])))


func _near() -> bool:
	var column := _player.global_position.x / _layout.tile_size
	return column > float(_spec["zone"][0]) - DRAW_REACH and column < float(_spec["zone"][1]) + DRAW_REACH


func _show_all(on: bool) -> void:
	if on == _shown:
		return
	_shown = on
	for id: String in _cast:
		if not _spec["cast"][id].get("here", false):
			_cast[id].visible = on
	for prop: Sprite2D in _props.values():
		prop.visible = on
	if on:
		_set_up()


## 站在窗子裡面的人（window：[起欄, 訖欄, 窗台離地, 窗頂離地]）只露出窗台以上；其他人直接站在街上。
func _home_of(member: Dictionary) -> Node:
	if not member.has("window"):
		return _entities
	var window: Array = member["window"]
	if _windows.has(window):
		return _windows[window]
	var frame := Control.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.clip_contents = true
	frame.z_index = WorldLayers.ENTITY_BEHIND
	frame.position = _spot([float(window[0]) - 0.5, window[3]])
	frame.size = _spot([float(window[1]) - 0.5, window[2]]) - frame.position
	_entities.add_child(frame)
	_windows[window] = frame
	return frame


func _exit_tree() -> void:
	_run += 1


## 手的位置每個畫面更新一次，拿著的東西在同一個畫面跟上。
func _process(delta: float) -> void:
	for id: String in _held:
		_carry(id)
	for id: String in _tilts:
		_props[id].rotation = _props[id].global_position.angle_to_point((_tilts[id][0] as NpcActor).palm(_tilts[id][1]))
	for id: String in _leads:
		_dogs[id].leash = (_leads[id][0] as NpcActor).palm(_leads[id][1])
	for id: String in _sparks:
		_leak(id, delta)


## 隔一陣子噴一次火花；間隔長短不一。
func _leak(id: String, delta: float) -> void:
	var leak: Dictionary = _sparks[id]
	leak["wait"] -= delta
	if leak["wait"] > 0.0 or not leak["on"]:
		return
	leak["wait"] = float(_spec["sparks"][id].get("every", 1.0)) * randf_range(0.4, 1.6)
	var node: LampSparks = leak["node"]
	node.burst(randi())
	if is_instance_valid(_player) and _player.global_position.distance_to(node.global_position) < ZAP_REACH * _layout.tile_size:
		Sfx.play(&"zap", ZAP_VOLUME)


func _physics_process(_delta: float) -> void:
	_beat.emit()
	if done or not is_instance_valid(_player):
		return
	if not playing:
		_show_all(_near() and not _busy())
		if not _shown:
			return
	var column := _player.global_position.x / _layout.tile_size
	if playing:
		if not _seen and _distance() > float(_spec.get("leave", LEAVE)) * _layout.tile_size:
			_run += 1
			playing = false
			_act_freely(false)
			_set_up()
	elif column >= float(_spec["zone"][0]) and column <= float(_spec["zone"][1]) and _same_floor() and not Story.is_cinematic_active():
		_perform()


## 主角離最近的演員多遠；沒有人出現的就算到起演範圍的中間。
func _distance() -> float:
	var nearest := INF if not _cast.is_empty() else absf(_player.global_position.x - (_at(float(_spec["zone"][0])).x + _at(float(_spec["zone"][1])).x) * 0.5)
	for npc: Variant in _cast.values():   # 打鬥中可能有人被收走
		if is_instance_valid(npc):
			nearest = minf(nearest, absf((npc as NpcActor).global_position.x - _player.global_position.x))
	return nearest


func _same_floor() -> bool:
	return absf(_player.global_position.y - _at(0.0).y) < _layout.tile_size * 6.0


## 開演前的樣子。
func _set_up() -> void:
	_held.clear()
	_aims.clear()
	_tilts.clear()
	_leads.clear()
	for id: String in _dogs:
		_dogs[id].settle(float(_spec["dogs"][id].get("turns", 0.0)))
	for id: String in _cast:
		var npc := _cast[id]
		var member: Dictionary = _spec["cast"][id]
		npc.halt()
		if not member.get("here", false):
			npc.show()
			npc.modulate = Color.WHITE
			npc.global_position.x = _at(float(member["col"])).x
		npc.turn(npc.data.facing)
		npc.act(&"")
		npc.refresh_pose()
		for hand in NpcHandRest.HANDS:
			npc.reach({"hand": String(hand), "release": true, "time": 0.0})
		_undress(npc)
		_wear(npc, _both_feet(str(member.get("feet", ""))))
	for id: String in _sparks:
		_sparks[id]["on"] = true
	for id: String in _props:
		var at: Variant = _spec["props"][id].get("at")
		_props[id].visible = at is Array
		_props[id].rotation = 0.0
		_props[id].frame = 0
		_props[id].scale = _prop_scale(_spec["props"][id])
		_props[id].modulate = Color(str(_spec["props"][id].get("color", "#ffffff")))
		if at is Array:
			_props[id].global_position = _spot(at)
	for step: Dictionary in _spec.get("before", []):   # 開演前就提在手上的東西、擺好的姿勢
		_do(step, true)


func _perform() -> void:
	playing = true
	for id: String in _props:   # 比那個人靠近鏡頭的東西（車斗側板）
		var near: NpcActor = _cast.get(_spec["props"][id].get("in_front_of", ""))
		if near != null:
			_props[id].z_index = near.z_index + WorldLayers.CHARACTER_MAX_Z + 1
	_act_freely(true)
	_run += 1
	var run := _run
	for step: Dictionary in _spec["steps"]:
		if step.get("with", false):
			_do(step, false)
		else:
			await _do(step, false)
		if run != _run or not is_inside_tree():
			return
	playing = false
	done = true
	_act_freely(false)
	_mark_seen()


func _act_freely(on: bool) -> void:
	for npc: NpcActor in _cast.values():
		npc.acting = on


func _mark_seen() -> void:
	_seen = true
	if not GameState.has_flag(StringName(str(_spec["flag"]))):
		GameState.set_flag(StringName(str(_spec["flag"])), true)


## 已經演過：每一步直接到結果。
func _finish() -> void:
	done = true
	if _busy():
		_show_all(false)
	for step: Dictionary in _spec["steps"]:
		_do(step, true)


## 做一步；instant 時不走、不說、不等，只留下結果。
func _do(step: Dictionary, instant: bool) -> void:
	var npc: NpcActor = _cast.get(step.get("who", ""))
	var time := 0.0 if instant else float(step.get("time", 0.4))
	match str(step["do"]):
		"walk":
			var x := _at(float(step["col"])).x
			if instant:
				npc.turn(1 if x > npc.global_position.x else -1)
				npc.global_position.x = x
				return
			npc.stroll_to(x, float(step.get("speed", NpcActor.ENTER_SPEED)))
			var run := _run
			while run == _run and is_inside_tree() and npc.is_strolling():
				await _beat
		"face":
			npc.turn(int(step["dir"]) if int(step["dir"]) != 0 else (1 if _player.global_position.x > npc.global_position.x else -1))
		"pose":
			npc.present_pose(StringName(str(step["pose"])))
		"gesture":
			if not instant or step.has("loop"):
				npc.act(StringName(str(step["gesture"])) if not instant else &"", StringName(str(step.get("loop", ""))))
		"reach":
			if step.get("space", "") == "chest":   # 抱著走：跟著胸口，不釘在腳邊
				_check_reach(step, npc, time)
				npc.reach(_fingers(step, {"space": "chest", "to": step["at"], "angle": float(step.get("angle", 0.0)), "time": time}))
				return
			var side := float(npc.facing_now())
			var to: Array = [side * float(step["at"][0]), -float(step["at"][1])]
			if not npc.reach(_fingers(step, {"space": "actor", "to": to, "angle": side * float(step.get("angle", 0.0)), "time": time})):
				push_warning("[StreetAct] %s：%s 的 %s 手伸不到 %s" % [path, step["who"], step["hand"], step["at"]])
			else:
				_check_reach(step, npc, time)
		"carry":
			npc.reach(_fingers(step, {"space": "carry", "load": float(step.get("load", 0.4)), "time": time}))
		"release":
			_aims.erase("%s/%s" % [step["who"], step["hand"]])
			npc.reach({"hand": step["hand"], "release": true, "time": time})
		"take":
			_take(step, npc)
		"hang":
			_take(step.merged({"hand": "back"}), npc)
		"leave":
			if not instant and step.has("time"):
				create_tween().tween_property(npc, ^"modulate", Color(0.0, 0.0, 0.0, 0.0), time)
				await _pause(time)
			npc.hide()
		"appear":
			npc.show()
			npc.modulate = Color(0.0, 0.0, 0.0, 0.0)
			create_tween().tween_property(npc, ^"modulate", Color.WHITE, maxf(time, 0.01))
		"door":
			var at := _at(float(step["col"]))
			var nearest: Portal = null
			for portal: Portal in _level.find_children("*", "Portal", true, false):
				if nearest == null or portal.global_position.distance_to(at) < nearest.global_position.distance_to(at):
					nearest = portal
			if nearest != null and bool(step["open"]):
				nearest.open_door(instant)
			elif nearest != null:
				nearest.close_door(instant)
		"seen":
			_mark_seen()
		"put":
			await _put(step, time)
		"hide":
			_held.erase(step["prop"])
			_props[step["prop"]].hide()
		"feet":
			_wear(npc, _both_feet(str(step["texture"])))
		"wear":
			_wear(npc, step["parts"])
		"swing":
			var wide := _prop_scale(_spec["props"][step["prop"]]).x * float(step["to"])
			create_tween().tween_property(_props[step["prop"]], ^"scale:x", wide, maxf(time, 0.01)).set_trans(Tween.TRANS_SINE)
		"sparks":
			_sparks[step["sparks"]]["on"] = bool(step["on"])
		"glow":
			create_tween().tween_property(_props[step["prop"]], ^"modulate:a", float(step["to"]), maxf(time, 0.01))
		"slide":
			create_tween().tween_property(_props[step["prop"]], ^"global_position", _spot(step["at"]), maxf(time, 0.01)).set_trans(Tween.TRANS_SINE)
		"circle", "dog_walk":
			await _move_dog(step, instant)
		"dog":
			_dogs[step["dog"]].show_state(StringName(str(step["state"])))
		"lead":
			_leads[step["dog"]] = [npc, StringName(str(step["hand"]))]
		"say":
			if not instant:
				var said := []
				_speak(StringName(str(step["scene"])), said)
				var run := _run
				while run == _run and said.is_empty():
					await _beat
		"sound":
			if not instant:
				Sfx.play(StringName(str(step["id"])), float(step.get("volume", 0.0)))
		"tilt":
			_tilts[step["prop"]] = [npc, StringName(str(step["hand"]))]
		"drop":
			_tilts.erase(step["prop"])
			create_tween().tween_property(_props[step["prop"]], ^"rotation", deg_to_rad(float(step["angle"])), maxf(time, 0.01)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		"film":
			var film := _props[step["prop"]]
			var last := mini(int(step["frames"]), film.hframes * film.vframes) - 1
			var run := _run
			for i in 0 if instant else last:
				film.frame = i
				await _pause(1.0 / float(step["fps"]))
				if run != _run or not is_inside_tree():
					return
			film.frame = last
		"flash":
			if not instant:
				_level.strike_lightning(LightningBolt.Kind.FAR, 0.0)
		"song":
			if not instant:
				if _loop(step, SONG_REACH):   # 這張地圖的配樂先停，不然兩段旋律疊在一起
					Music.stop(2.0)
		"wait":
			if not instant:
				await _pause(float(step["seconds"]))


## 一個東西一直在響（歌、引擎），循環到離開這張地圖；reach 格外聽不到。沒有聲音可放就回 false。
func _loop(step: Dictionary, reach: float) -> bool:
	var takes := Sfx.bank().variants(StringName(str(step["id"])))
	if takes.is_empty() or not AudioRelease.allows_playback():
		if takes.is_empty():
			push_error("[StreetAct] %s：音效庫沒有「%s」，沒有聲音" % [path, step["id"]])
		return false
	var song := AudioStreamPlayer2D.new()
	song.stream = takes[0].duplicate()   # 音效庫共用的那一份不循環
	song.stream.set(&"loop", true)
	song.bus = Ambience.BUS
	song.max_distance = _layout.tile_size * reach
	song.volume_db = Sfx.bank().volume_db(StringName(str(step["id"]))) + float(step.get("volume", 0.0))
	add_child(song)
	song.global_position = _spot(step["at"])
	song.play()
	Sfx.sound_played.emit(StringName(str(step["id"])))
	return true


func _pause(seconds: float) -> void:
	var run := _run
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		if run != _run:
			return
		await _beat


## 台詞說完就在 said 記一筆；不屬於任何一齣，那一齣消失了也不會出錯。
static func _speak(scene: StringName, said: Array) -> void:
	await Story.play_and_wait(scene, false)
	said.append(true)


func _move_dog(step: Dictionary, instant: bool) -> void:
	var dog := _dogs[step["dog"]]
	var goal := float(step["turns"]) if step["do"] == "circle" else _at(float(step["col"])).x - dog.global_position.x
	if step["do"] == "dog_walk":
		dog.loose_x = dog.collar().x - dog.global_position.x - TetheredDog.COLLAR.x * dog.facing()
	if instant:
		dog.set("turns" if step["do"] == "circle" else "loose_x", goal)
		return
	var walk := dog.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	walk.tween_property(dog, "turns" if step["do"] == "circle" else "loose_x", goal, float(step["time"]))
	var run := _run
	while run == _run and is_inside_tree() and walk.is_running():
		await _beat
	walk.kill()


## 伸手的步驟寫了 shape：碰到東西就用那種握法合起來，之後一直合著，到 release 才張開。
func _fingers(step: Dictionary, reach: Dictionary) -> Dictionary:
	reach["hand"] = step["hand"]
	if step.has("shape"):
		reach.merge({"grip": true, "shape": str(step["shape"])})
	return reach


func _take(step: Dictionary, npc: NpcActor) -> void:
	if step.has("shape"):   # 沒有先伸手、照平常的動作拿著
		npc.close_hand(StringName(str(step["hand"])), StringName(str(step["shape"])))
	var id := str(step["prop"])
	var offset: Array = step.get("offset", [0.0, 0.0])
	_held[id] = {"npc": npc, "hand": StringName(str(step["hand"])), "bone": StringName(str(step.get("bone", ""))), "offset": Vector2(offset[0], offset[1]), "angle": float(step.get("angle", 0.0))}
	npc.give(_props[id], StringName(str(step["hand"])))
	_props[id].show()
	_carry(id)


## 放下：從手的位置移到定點，掛回場景。
func _put(step: Dictionary, time: float) -> void:
	var prop := _props[step["prop"]]
	var from := prop.global_position
	_held.erase(step["prop"])
	var turned := prop.rotation
	prop.get_parent().remove_child(prop)   # 不用 reparent：左右翻過的東西會被拆成上下顛倒
	_entities.add_child(prop)
	prop.rotation = turned
	prop.z_index = WorldLayers.ENTITY_BEHIND + int(step.get("layer", 0))
	prop.global_position = from
	if step.has("tone"):   # 放下以後和店裡的東西一樣亮，不再吃拿它的人身上的光
		prop.material = null
		prop.self_modulate = Color.WHITE
		prop.modulate = Color(str(step["tone"]))
	prop.show()
	var to := _spot(step["at"])
	if time <= 0.0:
		prop.global_position = to
		prop.rotation = 0.0
		return
	var fall := create_tween().set_parallel()
	fall.tween_property(prop, ^"global_position", to, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(prop, ^"rotation", 0.0, time)
	await _pause(time)


func _carry(id: String) -> void:
	var hold: Dictionary = _held[id]
	if not is_instance_valid(hold["npc"]):  # 拿著東西的人離開了這一區
		return
	var npc: NpcActor = hold["npc"]
	var palm := npc.palm(hold["hand"]) if hold["bone"] == &"" else npc.bone_global(hold["bone"])
	if not palm.is_finite():
		return
	var side := float(npc.facing_now())
	var prop := _props[id]
	prop.global_position = palm + Vector2(side * hold["offset"].x, hold["offset"].y)
	prop.rotation = side * hold["angle"]
	prop.scale.x = absf(prop.scale.x) * side


## 手伸完了量一次：差太多代表人站得太遠或目標太低，畫面上東西會自己動。
func _check_reach(step: Dictionary, npc: NpcActor, time: float) -> void:
	var key := "%s/%s" % [step["who"], step["hand"]]
	_aims[key] = step
	var run := _run
	var side := npc.facing_now()
	var hugged: bool = step.get("space", "") == "chest"   # 開演前就抱在身前的也要量
	await _pause(time + 0.1)
	if run != _run and hugged:   # 等到一半開演了，重新等滿
		run = _run
		side = npc.facing_now()
		await _pause(time + 0.4)
	for i in 2:   # 機器忙的時候一格畫面裡連跑好幾個物理格，手還沒跟上；等畫面更新過再量
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if run != _run or hugged and side != npc.facing_now() or not is_inside_tree() or done or _aims.get(key) != step:
		return
	var at := Vector2(step["at"][0], step["at"][1])
	var goal := npc.chest_spot(at) if hugged else npc.global_position + Vector2(npc.facing_now() * at.x, -at.y)
	var gap := npc.palm(StringName(str(step["hand"]))).distance_to(goal)
	if gap > REACH_SLACK:
		misses.append("%s %s %s 差 %.0f 像素" % [step["who"], step["hand"], step["at"], gap])


func _both_feet(texture_path: String) -> Dictionary:
	return {FEET[0]: texture_path, FEET[1]: texture_path}


## 換上別的貼圖；空白＝換回自己的。
func _wear(npc: NpcActor, parts: Dictionary) -> void:
	for part_name: String in parts:
		var part := npc.contact_part(StringName(part_name))
		if part == null:
			continue
		if not _own_parts.has(part):
			_own_parts[part] = part.texture
		var texture := load(str(parts[part_name])) as Texture2D if not str(parts[part_name]).is_empty() else null
		part.texture = texture if texture != null else _own_parts[part]


func _undress(npc: NpcActor) -> void:
	for part: Sprite2D in _own_parts:
		if npc.is_ancestor_of(part):
			part.texture = _own_parts[part]


func _make_prop(entry: Dictionary) -> Sprite2D:
	var prop := Sprite2D.new()
	prop.centered = false
	prop.scale = _prop_scale(entry)
	if entry.has("box"):
		var pixel := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
		pixel.fill(Color.WHITE)
		prop.texture = ImageTexture.create_from_image(pixel)
		prop.modulate = Color(str(entry.get("color", "#ffffff")))
	elif entry.has("glow"):
		prop.texture = _soft_spot()
		prop.offset = -prop.texture.get_size() * 0.5
		prop.modulate = Color(str(entry.get("color", "#ffffff")))
	else:
		prop.texture = load(str(entry["texture"])) as Texture2D
		var grip: Array = entry.get("grip", [0.0, 0.0])
		prop.offset = -Vector2(grip[0], grip[1])
		var sheet: Array = entry.get("sheet", [1, 1])
		prop.hframes = int(sheet[0])
		prop.vframes = int(sheet[1])
	if entry.get("lit", false):
		LightKit.mark_emissive(prop)
	prop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	prop.z_index = WorldLayers.ENTITY_BEHIND + int(entry.get("layer", 0))
	_entities.add_child(prop)
	return prop


static func _prop_scale(entry: Dictionary) -> Vector2:
	if entry.has("box"):
		return Vector2(entry["box"][0], entry["box"][1])
	if entry.has("glow"):
		return Vector2(entry["glow"][0], entry["glow"][1]) / SPOT
	var size: Variant = entry.get("scale", 1.0)
	return Vector2(size[0], size[1]) if size is Array else Vector2.ONE * float(size)


## 中間亮、往外淡掉的一灘光。
static func _soft_spot() -> Texture2D:
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var spot := GradientTexture2D.new()
	spot.gradient = fade
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(1.0, 0.5)
	spot.width = SPOT
	spot.height = SPOT
	return spot


## 這一欄的腳底位置。
func _at(column: float) -> Vector2:
	return Vector2((column + 0.5) * _layout.tile_size, (int(_spec["row"]) + 1) * _layout.tile_size)


## [欄, 離地高度] 的世界位置。
func _spot(at: Array) -> Vector2:
	return _at(float(at[0])) - Vector2(0.0, float(at[1]))
