extends RefCounted
## 開場動畫（ST-89）：圖都在、字幕落在自己的鏡頭裡而且放得下、整支比 90 秒長一點、播完與跳過都會收乾淨。

const SCENE := &"ch1_o_film"
const SMALLEST := 30     ## 字幕縮到比這個小就讀不到


static func run(s: TestSuite) -> void:
	_check_data(s)
	await _check_new_game(s)
	var level_group := UiLayers.HIDES_LEVEL_GROUP
	for way in ["skip", "whole"]:
		var player := CutscenePlayer.new()
		player.speed = 1.0 if way == "skip" else 40.0
		var done: Array[StringName] = []
		player.finished.connect(func(id: StringName) -> void: done.append(id))
		s.runner.add_child(player)
		player.play(SCENE, Story._scenes[String(SCENE)])
		await s.frames(6)
		s.check(player.is_in_group(level_group) and GameplayLock.is_locked(), "開場動畫 %s：播的時候蓋住關卡、鎖住操作" % way)
		s.check(not player._stage_holder.visible, "開場動畫 %s：播的時候舞台收起來，不會有人疊在畫面上" % way)
		if way == "skip":
			player.skip()
		for frame in 600:
			if not done.is_empty():
				break
			await s.frames(1)
		await s.frames(2)
		s.check(done == [SCENE] and not is_instance_valid(player), "開場動畫 %s：會結束並收掉" % way)
		s.check(s.runner.get_tree().get_nodes_in_group(level_group).is_empty() and not GameplayLock.is_locked(), "開場動畫 %s：之後關卡露出來、可以操作" % way)


## 開新遊戲會播這一支；看過就不再播；載入的轉場底下還在準備時先不蓋上來。
static func _check_new_game(s: TestSuite) -> void:
	var data := load(CampaignEdition.current().first_level) as LevelData
	s.check(data.intro_scene == SCENE, "開新遊戲的第一關會播開場動畫")
	GameState.start_new_run(GameState.difficulties[1])
	var started: Array[StringName] = []
	var note := func(id: StringName, _mode: StringName) -> void: started.append(id)
	Story.scene_started.connect(note)
	for time in ["first", "again"]:
		var level := Level.new()
		level.configure(data, false)
		level.hold_intro = true
		s.runner.get_tree().root.add_child(level)
		await s.frames(4)
		s.check(started.count(SCENE) == (0 if time == "first" else 1), "%s：關卡還在準備時動畫沒有蓋上來" % time)
		level.release_intro()
		await s.frames(4)
		Story.skip_cinematic()
		for frame in 120:
			if not Story.is_cinematic_active():
				break
			await s.frames(1)
		await s.frames(2)
		s.check(started.count(SCENE) == 1, "%s：開場動畫只播一次" % time)
		s.check(not GameplayLock.is_locked(), "%s：動畫之後可以操作" % time)
		await s.end_level(level)
	Story.scene_started.disconnect(note)


static func _check_data(s: TestSuite) -> void:
	for id: String in ["opening", "notebook", "flood", "wake", "thorn", "roof", "names", "names_cut"]:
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
	for picture: String in ["name", "name_window"]:
		s.check(ResourceLoader.exists("res://art/title/%s.png" % picture), "片名的圖 %s 在" % picture)
	var long := Film.seconds_of("opening")
	s.check(long > 90.0 and long < 110.0, "開場動畫比 90 秒長一點（%.1f）" % long)
	var wrong := CutsceneChecker.validate("film", {"steps": [{"do": "film", "id": "nothing"}]}, {})
	s.check(not wrong.is_empty(), "寫錯動畫名稱會被抓到")
