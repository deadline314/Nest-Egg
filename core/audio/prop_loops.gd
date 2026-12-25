class_name PropLoops
extends Node
## 會動的場景部件的定點迴圈（BG-131）：落水管、蒸氣、冷氣外機、通風扇、霓虹、滴水。
## 資料：data/audio/prop_loops.json（哪個部件用哪一種聲音、音量、範圍、同時發聲上限）。新增部件不用改程式。
## 做法同 LampBuzz：每一種聲音只開一個聲道，音量跟著離鏡頭中心最近、在畫面裡的那一個部件（平方衰減，到 range 歸零）；
## 同時發聲的種類取最近的 max_voices 種。掛在環境音匯流排，跟著環境音音量。
## 區域的環境底聲正在播同一個聲音時略過那一種（不疊兩份），過場限制環境音時全部靜音。
# ponytail: 單聲道依距離調音量、沒有左右聲像；要聲像時改用 AudioStreamPlayer2D（需確認遊戲畫面所在的 World2D）。

const PATH := "res://data/audio/prop_loops.json"
const NONE := &"none"
const UPDATE_INTERVAL := 0.1
const SILENT := 0.02

static var _data: Dictionary = {}
static var _kind_cache: Dictionary = {}

var _emitters: Dictionary = {}  # 種類 → Array of [Node2D, 聲音中心相對部件原點的位移]
var _held: Dictionary = {}  # 節點 → 種類：不看遠近，照原音量響
var _players: Dictionary = {}  # 種類 → AudioStreamPlayer
var _gains: Dictionary = {}  # 種類 → 目前的音量比例（0～1）
var _since := 0.0


static func data() -> Dictionary:
	if _data.is_empty():
		reload_data()
	return _data


static func reload_data() -> void:
	_kind_cache.clear()
	var root := AudioData.read_root(PATH, "PropLoops", PackedStringArray(["kinds", "features", "props"]))
	_data = root if not root.is_empty() else {"kinds": {}, "keywords": [], "features": {}, "props": {}}


## 部件用哪一種聲音（&"" 表示不發聲）。id：部件 id（場景包的「包__名稱」也比對名稱部分）；features：部件本身的動態（flow、drip）。
static func kind_for(id: StringName, features: PackedStringArray = PackedStringArray()) -> StringName:
	var key := "%s|%s" % [id, ",".join(features)]
	if _kind_cache.has(key):
		return _kind_cache[key]
	var d := data()
	var text := String(id)
	var base := text.get_slice("__", text.get_slice_count("__") - 1)
	var props: Dictionary = d.get("props", {})
	var kind := str(props.get(text, props.get(base, "")))
	if kind.is_empty():
		kind = AudioData.keyword_kind(text, d.get("keywords", []))
	if kind.is_empty():
		var by_feature: Dictionary = d.get("features", {})
		for feature in features:
			if by_feature.has(feature):
				kind = str(by_feature[feature])
				break
	var result := StringName(kind) if kind != String(NONE) and (d.get("kinds", {}) as Dictionary).has(kind) else &""
	_kind_cache[key] = result
	return result


## 敵人的迴圈種類（例如飛行無人機的懸停聲；&"" 表示沒有）：data 的 enemies 依敵人 id 指定。
static func enemy_kind(enemy_id: StringName) -> StringName:
	var d := data()
	var kind := str((d.get("enemies", {}) as Dictionary).get(String(enemy_id), ""))
	return StringName(kind) if (d.get("kinds", {}) as Dictionary).has(kind) else &""


## 資料檢查：每一種的聲音都在音效庫裡，關鍵字與動態都指到存在的種類。
static func validate(has_sound: Callable) -> PackedStringArray:
	var errors := PackedStringArray()
	var d := data()
	var kinds: Dictionary = d.get("kinds", {})
	for kind: String in kinds.keys():
		if not has_sound.call(StringName(str((kinds[kind] as Dictionary).get("sound", "")))):
			errors.append("%s 的種類「%s」的聲音不在音效庫裡" % [PATH, kind])
	for pair: Variant in d.get("keywords", []):
		if typeof(pair) != TYPE_ARRAY or pair.size() != 2 or not kinds.has(str(pair[1])):
			errors.append("%s 的關鍵字 %s 沒有對到存在的種類" % [PATH, pair])
	for source: Dictionary in [d.get("features", {}), d.get("props", {}), d.get("enemies", {})]:
		for key: String in source.keys():
			if str(source[key]) != String(NONE) and not kinds.has(str(source[key])):
				errors.append("%s 的「%s」對到不存在的種類「%s」" % [PATH, key, source[key]])
	return errors


## 部件登記自己發出 kind 這種聲音；offset＝聲音中心相對部件原點的位移（部件原點在左上角時給半個尺寸）。
## 部件離開場景樹時自動移除。
func add(emitter: Node2D, kind: StringName, offset := Vector2.ZERO) -> void:
	if kind == &"" or not is_instance_valid(emitter):
		return
	var list: Array = _emitters.get(kind, [])
	for entry: Array in list:
		if entry[0] == emitter:
			return
	list.append([emitter, offset])
	_emitters[kind] = list
	var drop := remove.bind(emitter, kind)
	if not emitter.tree_exiting.is_connected(drop):
		emitter.tree_exiting.connect(drop, CONNECT_ONE_SHOT)


## 停止登記（例如升降梯停下時）；音量照常淡出。
func remove(emitter: Node2D, kind: StringName) -> void:
	var list: Array = _emitters.get(kind, [])
	for i in range(list.size() - 1, -1, -1):
		if list[i][0] == emitter:
			list.remove_at(i)


## 過場演到有那個部件的地方：鏡頭看著舞台，不是關卡，所以不算遠近，照原音量響；owner 離開場景樹就停。
func hold(owner: Node, kind: StringName) -> void:
	if not (data().get("kinds", {}) as Dictionary).has(String(kind)):
		AudioData.report("prop_loops_hold_%s" % kind, "[PropLoops] %s 沒有「%s」這種迴圈（%s 要用）" % [PATH, kind, owner.name])
		return
	_held[owner] = kind
	owner.tree_exiting.connect(func() -> void: _held.erase(owner), CONNECT_ONE_SHOT)


func _process(delta: float) -> void:
	_since += delta
	if _since < UPDATE_INTERVAL:
		return
	var step := _since * float(data().get("slew", 2.5))
	_since = 0.0
	var targets := target_gains()
	var kinds := _gains.keys()
	for kind: StringName in targets.keys():
		if not kinds.has(kind):
			kinds.append(kind)
	for kind: StringName in kinds:
		var gain := move_toward(float(_gains.get(kind, 0.0)), float(targets.get(kind, 0.0)), step)
		_gains[kind] = gain
		_apply(kind, gain)


## 每一種現在該有多大聲：最近、在畫面裡的部件的遠近；只留最近的 max_voices 種，其他歸零。
func target_gains() -> Dictionary:
	var result := {}
	if Ambience.restricted_sound() != &"":
		return result
	# 部件可能在別的 SubViewport（音效實驗室）：用部件所在畫面的鏡頭量，不是這個節點的。
	var views := {}  # Viewport → [鏡頭中心, 看得到的範圍]；沒有鏡頭時是空陣列
	var bed := _bed_sounds()
	var range_px := float(data().get("range", 230.0))
	var kinds: Dictionary = data().get("kinds", {})
	for kind: StringName in _emitters.keys():
		if bed.has(str((kinds.get(String(kind), {}) as Dictionary).get("sound", ""))):
			continue
		var best := 0.0
		for entry: Array in _emitters[kind]:
			var emitter: Node2D = entry[0]
			if not is_instance_valid(emitter) or not emitter.is_visible_in_tree():
				continue
			var viewport := emitter.get_viewport()
			if not views.has(viewport):
				views[viewport] = _view_of(viewport)
			var view: Array = views[viewport]
			if view.is_empty():
				continue
			var at: Vector2 = emitter.to_global(entry[1])
			if (view[1] as Rect2).grow(8.0).has_point(at):
				best = maxf(best, nearness(at.distance_to(view[0]), float((kinds.get(String(kind), {}) as Dictionary).get("range", range_px))))
		if best > 0.0:
			result[kind] = best
	for kind: StringName in _held.values():
		result[kind] = 1.0
	var ordered := result.keys()
	ordered.sort_custom(func(a: StringName, b: StringName) -> bool: return result[a] > result[b])
	for kind: StringName in ordered.slice(int(data().get("max_voices", 3))):
		result.erase(kind)
	return result


## 畫面的鏡頭中心與看得到的範圍；沒有鏡頭時是空陣列。
static func _view_of(viewport: Viewport) -> Array:
	var camera := viewport.get_camera_2d() if viewport != null else null
	if camera == null:
		return []
	var centre := camera.get_screen_center_position()
	var size := viewport.get_visible_rect().size / camera.zoom
	return [centre, Rect2(centre - size * 0.5, size)]


## 距離 distance（像素）的部件聽起來有多近（0～1）：平方衰減，到 range_px 歸零。
static func nearness(distance: float, range_px: float) -> float:
	var near := clampf(1.0 - distance / maxf(range_px, 1.0), 0.0, 1.0)
	return near * near


## node 離鏡頭中心的 nearness；沒有鏡頭時當作就在眼前。
static func nearness_to_camera(node: Node2D, range_px: float) -> float:
	var viewport := node.get_viewport()
	var camera := viewport.get_camera_2d() if viewport != null else null
	if camera == null:
		return 1.0
	return nearness(node.global_position.distance_to(camera.get_screen_center_position()), range_px)


func _bed_sounds() -> PackedStringArray:
	var sounds := PackedStringArray()
	for layer: Variant in Ambience.layers_for(Ambience.current_zone()):
		sounds.append(str((layer as Dictionary).get("sound", "")))
	return sounds


func _apply(kind: StringName, gain: float) -> void:
	var player: AudioStreamPlayer = _players.get(kind)
	if gain <= SILENT:
		if player != null and player.playing:
			player.stop()
		return
	if player == null:
		player = _make_player(kind)
		if player == null:
			return
	var spec: Dictionary = (data().get("kinds", {}) as Dictionary).get(String(kind), {})
	player.volume_db = float(spec.get("volume_db", -10.0)) + linear_to_db(gain)
	# 結束程序時不再開聲（同 UiSound）：停掉之後下一次更新也不能把它叫回來。
	if not player.playing and AudioRelease.allows_playback():
		player.play()
		# 和單發音效一樣回報「響了」：音效實驗室與量測工具只聽 Sfx.sound_played（同 UiSound）
		Sfx.sound_played.emit(StringName(str(spec.get("sound", ""))))


func _make_player(kind: StringName) -> AudioStreamPlayer:
	var spec: Dictionary = (data().get("kinds", {}) as Dictionary).get(String(kind), {})
	var sound := StringName(str(spec.get("sound", "")))
	var variants := Sfx.bank().variants(sound)
	if variants.is_empty():
		AudioData.report("prop_loops_%s" % kind, "[PropLoops] 音效庫沒有「%s」，「%s」類部件沒有聲音" % [sound, kind])
		_emitters.erase(kind)
		return null
	var stream: AudioStream = variants[0]
	if &"loop" in stream:
		stream = stream.duplicate()
		stream.set(&"loop", true)
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = Ambience.BUS
	add_child(player)
	_players[kind] = player
	return player


## 全部停掉並歸零（結束程序時由 Ambience.stop_all 呼叫）：迴圈掛在常駐的環境音節點下，不隨關卡釋放，
## 不停掉的話程序結束時還在播，Ogg 串流會被當成沒回收。部件登記保留，之後照常依遠近淡入。
func stop_all() -> void:
	for player: AudioStreamPlayer in _players.values():
		if is_instance_valid(player):
			player.stop()
	_gains.clear()


## 測試與量測用：某一種目前的音量比例、是否正在播放。
func gain(kind: StringName) -> float:
	return float(_gains.get(kind, 0.0))


func is_sounding(kind: StringName) -> bool:
	var player: AudioStreamPlayer = _players.get(kind)
	return player != null and player.playing


func emitter_count(kind: StringName) -> int:
	return (_emitters.get(kind, []) as Array).size()


func has_emitter(kind: StringName, emitter: Node2D) -> bool:
	return (_emitters.get(kind, []) as Array).any(func(entry: Array) -> bool: return entry[0] == emitter)
