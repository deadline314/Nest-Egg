class_name FilmCaptions
extends Node2D
## 動畫的字幕（ST-89）：畫面下緣置中一行，淡入淡出，不放名牌、不放底框。
## 加一句：在 data/films/<名字>.json 的 captions 補一列，時間是「第幾個鏡頭開始後幾秒」，字三種語言都要寫。
## 字壓在亮的東西上看不清楚時，那一列加 "shade"（0～1），畫面下緣會跟著字慢慢暗下去。

const SIZE := 40
const BASELINE := 958.0
const FADE := 0.22
const ROOM := 1500.0
const SHADE_FROM := 770.0     ## 從這一列往下慢慢變暗
const SHADE_FULL := 925.0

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
	_shade(float(line.get("shade", 0.0)) * strength)
	write_on(self, _font, line.get(Story.language, line["zh"]), strength)


## 一行字幕畫在 on 上（座標是 FilmShot.FRAME 的大小）；區域的進場短片也用這個。
static func write_on(on: CanvasItem, font: Font, text: String, strength: float) -> void:
	var size := SIZE
	while size > 24 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > ROOM:
		size -= 1
	var at := Vector2((FilmShot.FRAME.x - ROOM) * 0.5, BASELINE)
	on.draw_string_outline(font, at + Vector2(0, 2), text, HORIZONTAL_ALIGNMENT_CENTER, ROOM, size, 10, Color(0, 0, 0, 0.45 * strength))
	on.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, ROOM, size, 5, Color(0.01, 0.015, 0.02, 0.9 * strength))
	on.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, ROOM, size, Color(0.96, 0.95, 0.91, strength))


func _shade(strength: float) -> void:
	if strength <= 0.0:
		return
	var clear := Color(0.01, 0.015, 0.02, 0.0)
	var dark := Color(clear, strength)
	var wide := FilmShot.FRAME.x
	draw_polygon([Vector2(0, SHADE_FROM), Vector2(wide, SHADE_FROM), Vector2(wide, SHADE_FULL), Vector2(0, SHADE_FULL)], [clear, clear, dark, dark])
	draw_rect(Rect2(0, SHADE_FULL, wide, FilmShot.FRAME.y - SHADE_FULL), dark)
