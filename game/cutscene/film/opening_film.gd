class_name OpeningFilm
extends Node2D
## 開場動畫「誰付的」（ST-89）：照順序播鏡頭。show_at(秒) 可以跳到任何一格。

const SHOTS: Array[Script] = [
	preload("res://game/cutscene/film/shot_fall.gd"),
	preload("res://game/cutscene/film/shot_carry.gd"),
	preload("res://game/cutscene/film/shot_drift.gd"),
	preload("res://game/cutscene/film/shot_read.gd"),
	preload("res://game/cutscene/film/shot_receipt.gd"),
	preload("res://game/cutscene/film/shot_pocket.gd"),
]
const FADE := 0.55       ## 鏡頭之間從黑裡淡出淡入

var _shots: Array[FilmShot] = []
var _dark: ColorRect


func _ready() -> void:
	for script in SHOTS:
		var shot := script.new() as FilmShot
		add_child(shot)
		_shots.append(shot)
	_dark = ColorRect.new()
	_dark.size = FilmShot.FRAME
	add_child(_dark)
	show_at(0.0)


func length() -> float:
	return _shots.reduce(func(sum: float, shot: FilmShot) -> float: return sum + shot.seconds, 0.0)


func show_at(t: float) -> void:
	var start := 0.0
	for i in _shots.size():
		var shot := _shots[i]
		var last := i == _shots.size() - 1
		shot.visible = t >= start and (t < start + shot.seconds or last)
		if shot.visible:
			var local := minf(t - start, shot.seconds)
			shot.show_at(local)
			for child in shot.find_children("*", "Node2D", true, false):
				if child.get_script() == null and child.get_class() == "Node2D":
					(child as Node2D).queue_redraw()
			var dark_in := 1.0 - smoothstep(0.0, FADE, local) if shot.fade_in and i > 0 else 0.0
			var dark_out := smoothstep(shot.seconds - FADE, shot.seconds, local) if shot.fade_out and i > 0 else 0.0
			var black := maxf(dark_in, dark_out)
			_dark.color = Color(0.008, 0.014, 0.026, black)
		start += shot.seconds
