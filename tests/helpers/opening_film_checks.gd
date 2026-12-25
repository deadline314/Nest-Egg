extends RefCounted
## 畫好的動畫：圖和聲音都在、字幕落在自己的鏡頭裡而且放得下。

const SMALLEST := 30     ## 字幕縮到比這個小就讀不到


static func run(s: TestSuite) -> void:
	_check_data(s)


static func _check_data(s: TestSuite) -> void:
	for id: String in ["notebook"]:
		var film := Film.open(id)
		s.check(film != null, "動畫 %s 讀得到" % id)
		if film == null:
			continue
		s.check(ResourceLoader.exists(film.sound), "動畫 %s 的聲音在" % id)
		var ends: Dictionary[String, float] = {}
		var at := 0.0
		for shot: Dictionary in film.shots:
			at += float(shot["seconds"])
			ends[shot["id"]] = at
			s.check(ResourceLoader.exists("res://game/cutscene/film/shot_%s.gd" % shot["id"]), "鏡頭 %s 的程式在" % shot["id"])
			for picture: String in shot["art"]:
				s.check(ResourceLoader.exists(FilmShot.ART % picture), "鏡頭 %s 的圖 %s 在" % [shot["id"], picture])
		s.check(is_equal_approx(at, film.length()) and is_equal_approx(at, Film.seconds_of(id)), "動畫 %s 的長度算得對" % id)
		var before := 0.0
		for line: Dictionary in film.captions:
			var from := film.start_of(line["shot"]) + float(line["at"])
			s.check(ends.has(line["shot"]) and from >= before and from + float(line["for"]) < at, "字幕「%s」不和前一句疊在一起" % line["zh"])
			before = from + float(line["for"])
			for code in ["zh", "ja", "en"]:
				var wide := UiKit.font().get_string_size(line.get(code, ""), HORIZONTAL_ALIGNMENT_LEFT, -1, SMALLEST).x
				s.check(wide > 0.0 and wide <= FilmCaptions.ROOM, "字幕（%s）一行放得下：%s" % [code, line.get(code, "")])
		film.free()
	var wrong := CutsceneChecker.validate("film", {"steps": [{"do": "film", "id": "nothing"}]}, {})
	s.check(not wrong.is_empty(), "寫錯動畫名稱會被抓到")
