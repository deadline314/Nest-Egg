class_name Film
extends Node2D
## 畫好的動畫（ST-89、NE-685）：照順序播鏡頭。show_at(秒) 可以跳到任何一格。
## 鏡頭表、字幕、聲音在 data/films/<名字>.json：
##   shots 每一列是鏡頭的名字（shot_<名字>.gd）、長度、用到的圖（先在背景讀好，換鏡頭才不會頓）；
##   captions 是「哪一個鏡頭開始後幾秒出現、停多久」，沒有名牌，誰在說話由畫面看得出來；
##   bar 是自己的上下黑邊（0＝用過場原本的畫幅）；leave 是播完那一格淡掉、露出底下要多久（0＝直接接下一步）。

const DATA := "res://data/films/%s.json"
const FADE := 0.55       ## 鏡頭之間從黑裡淡出淡入

var shots: Array = []
var captions: Array = []
var sound := ""
var bar := 0.0
var leave := 0.0
## 正在播的和下一個鏡頭；播過的就放掉，不讓整支片子的圖同時佔著顯示卡。
var _ready_shots: Dictionary[int, FilmShot] = {}
var _art: Dictionary[String, Texture2D] = {}
var _scripts: Array[GDScript] = []       ## 每個鏡頭的程式：開片前先全部讀好，播到一半再讀會頓
var _stage: Node2D
var _dark: ColorRect
var _grade: ColorRect
var _captions: FilmCaptions


## 打開一支動畫；資料讀不到就記錯誤並回傳 null。
static func open(id: String) -> Film:
	var data := read(id)
	if data.is_empty():
		push_error("[Film] 讀不到動畫 %s" % (DATA % id))
		return null
	var film := Film.new()
	film.shots = data["shots"]
	film.captions = data.get("captions", [])
	film.sound = data.get("sound", "")
	film.bar = data.get("bar", 0.0)
	film.leave = data.get("leave", 0.0)
	return film


static func read(id: String) -> Dictionary:
	var path := DATA % id
	var file := load(path) as JSON if ResourceLoader.exists(path) else null
	if file == null or not file.data is Dictionary:
		return {}
	var rows: Variant = (file.data as Dictionary).get("shots")
	if not rows is Array or (rows as Array).is_empty():
		return {}
	for shot: Variant in rows:
		if not shot is Dictionary or not (shot as Dictionary).has_all(["id", "seconds", "art"]) or float(shot["seconds"]) <= 0.0:
			return {}
	return file.data


func _ready() -> void:
	if shots.is_empty():
		return
	for shot: Dictionary in shots:
		_scripts.append(load("res://game/cutscene/film/shot_%s.gd" % shot["id"]))
	_stage = Node2D.new()
	add_child(_stage)
	_dark = _cover(Rect2(Vector2.ZERO, FilmShot.FRAME))
	_grade = _cover(Rect2(Vector2.ZERO, FilmShot.FRAME))
	var look := ShaderMaterial.new()
	look.shader = preload("res://game/cutscene/film/film_grade.gdshader") if LightQuality.film_grade() else preload("res://game/cutscene/film/film_vignette.gdshader")
	_grade.material = look
	for y: float in [0.0, FilmShot.FRAME.y - bar] if bar > 0.0 else []:
		_cover(Rect2(0.0, y, FilmShot.FRAME.x, bar)).color = Color.BLACK
	_captions = FilmCaptions.new()
	_captions.film = self
	add_child(_captions)
	show_at(0.0)


func _cover(area: Rect2) -> ColorRect:
	var sheet := ColorRect.new()
	sheet.position = area.position
	sheet.size = area.size
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sheet)
	return sheet


func length() -> float:
	return _sum(shots)


## 一支動畫有多長（不用打開）；讀不到就是 0。
static func seconds_of(id: String) -> float:
	return _sum(read(id).get("shots", []))


static func _sum(rows: Array) -> float:
	return rows.reduce(func(sum: float, shot: Dictionary) -> float: return sum + float(shot["seconds"]), 0.0)


## 名字是 id 的鏡頭從第幾秒開始；沒有這個鏡頭就記錯誤並回傳片尾。
func start_of(id: String) -> float:
	var start := 0.0
	for shot: Dictionary in shots:
		if shot["id"] == id:
			return start
		start += float(shot["seconds"])
	push_error("[Film] 沒有叫 %s 的鏡頭" % id)
	return start


func show_at(t: float) -> void:
	var now := shots.size() - 1
	var start := length() - float(shots[now]["seconds"])
	while now > 0 and t < start:
		now -= 1
		start -= float(shots[now]["seconds"])
	for index: int in _ready_shots.keys():
		if index != now and index != now + 1:
			_ready_shots[index].queue_free()
			_ready_shots.erase(index)
			for path: String in _art.keys():
				if not _wanted(now, path) and not _wanted(now + 1, path):
					_drop(path)
	var shot := _shot(now)
	if now + 1 < shots.size() and not _ready_shots.has(now + 1):
		_fetch(now + 1)
	var local := clampf(t - start, 0.0, shot.seconds)
	# 下一個鏡頭在這一個播到一半時先準備好，換過去那一格才不會頓。
	if now + 1 < shots.size() and local > shot.seconds * 0.4:
		_shot(now + 1).visible = false
	shot.visible = true
	shot.show_at(local)
	for child in shot.find_children("*", "Node2D", true, false):
		if child.get_script() == null and child.get_class() == "Node2D":
			(child as Node2D).queue_redraw()
	var dark_in := 1.0 - smoothstep(0.0, FADE, local) if shot.fade_in else 0.0
	var dark_out := smoothstep(shot.seconds - FADE, shot.seconds, local) if shot.fade_out else 0.0
	_dark.color = Color(0.008, 0.014, 0.026, maxf(dark_in, dark_out))
	(_grade.material as ShaderMaterial).set_shader_parameter("clock", t)
	_captions.show_at(t)


## 在背景先讀一個鏡頭的圖；拿著讀好的圖，等那個鏡頭用完才放。
func _fetch(index: int) -> void:
	for picture: String in shots[index]["art"]:
		var path := FilmShot.ART % picture
		if _art.has(path):
			if _art[path] == null and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
				_art[path] = ResourceLoader.load_threaded_get(path)
		elif ResourceLoader.exists(path):
			_art[path] = null
			ResourceLoader.load_threaded_request(path)


func _drop(path: String) -> void:
	if _art[path] == null:
		ResourceLoader.load_threaded_get(path)   # 要求過就要領走，不然會一直佔著
	_art.erase(path)


func _exit_tree() -> void:
	for path: String in _art.keys():
		_drop(path)


func _wanted(index: int, path: String) -> bool:
	return index < shots.size() and (shots[index]["art"] as Array).any(func(picture: String) -> bool: return FilmShot.ART % picture == path)


func _shot(index: int) -> FilmShot:
	if not _ready_shots.has(index):
		var shot := _scripts[index].new() as FilmShot
		shot.seconds = shots[index]["seconds"]
		_stage.add_child(shot)
		_ready_shots[index] = shot
	return _ready_shots[index]
