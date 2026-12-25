class_name OpeningFilmScenario
extends ScenarioBase
## 開場動畫（ST-89）：拍幾格，或照固定格率整支播一遍給錄影用。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=opening_film --at=0.5,3,7.2 [--film=notebook]
##   錄影：不寫 --at，外面加 --write-movie <檔案.avi> --fixed-fps 60；--from=秒 從哪裡開始。


func run() -> void:
	var stage := CanvasLayer.new()
	stage.layer = 100
	add_child(stage)
	var id := argument("film")
	var film := Film.open(id if not id.is_empty() else "opening")
	film.scale = Vector2.ONE * (get_viewport().get_visible_rect().size.x / FilmShot.FRAME.x)
	stage.add_child(film)
	var at := argument("at")
	if not at.is_empty():
		for t in at.split_floats(","):
			film.show_at(t)
			await settle(2)
			capture("film_%05.2f" % t)
		return
	var t := float(argument("from"))
	while t < film.length():
		film.show_at(t)
		await get_tree().process_frame
		t += get_process_delta_time()


static func argument(id: String) -> String:
	for raw in OS.get_cmdline_user_args():
		if raw.begins_with("--%s=" % id):
			return raw.get_slice("=", 1)
	return ""
