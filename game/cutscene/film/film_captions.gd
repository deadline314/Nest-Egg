class_name FilmCaptions
extends Node2D
## 動畫的字幕（ST-89）：畫面下緣置中一行，淡入淡出，不放名牌、不放底框。
## 加一句：在 data/films/<名字>.json 的 captions 補一列，時間是「第幾個鏡頭開始後幾秒」，字三種語言都要寫。

const SIZE := 40
const BASELINE := 958.0
const FADE := 0.22
const ROOM := 1500.0

var film: Film
var _font: Font
var _now := {}
var _strength := 0.0
var _warm := false        ## 每一句的字都先畫過一次了沒有


func _ready() -> void:
	_font = UiKit.font()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func show_at(t: float) -> void:
	_strength = 0.0
	for line: Dictionary in film.captions:
		var from := film.start_of(line["shot"]) + float(line["at"])
		var inside := minf(t - from, from + float(line["for"]) - t)
		if inside > 0.0:
			_now = line
			_strength = minf(inside / FADE, 1.0)
	visible = _strength > 0.0 or not _warm
	queue_redraw()


func _draw() -> void:
	# 字第一次出現時要現畫，會頓 30 毫秒；開片那一格先用透明的把每一句畫過一次。
	if not _warm:
		_warm = true
		for line: Dictionary in film.captions:
			_write(line, 0.0)
	if not _now.is_empty():
		_write(_now, _strength)


func _write(line: Dictionary, strength: float) -> void:
	var text: String = line.get(Story.language, line["zh"])
	var size := SIZE
	while size > 24 and _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > ROOM:
		size -= 1
	var at := Vector2((FilmShot.FRAME.x - ROOM) * 0.5, BASELINE)
	draw_string_outline(_font, at + Vector2(0, 2), text, HORIZONTAL_ALIGNMENT_CENTER, ROOM, size, 10, Color(0, 0, 0, 0.45 * strength))
	draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_CENTER, ROOM, size, 5, Color(0.01, 0.015, 0.02, 0.9 * strength))
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_CENTER, ROOM, size, Color(0.96, 0.95, 0.91, strength))
