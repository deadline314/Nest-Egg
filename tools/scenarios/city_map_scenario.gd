extends ScenarioBase
## 第一章世界地圖畫成城市示意圖（NE-673）：剛出門、走到一半有鎖住的路、整章走完，各拍一張，再拍選到別的地方、英文和日文。
##   ... --scenario=city_map   加 --film 是錄影用：每一段多停幾秒，不換語言

const LEVELS := "res://data/levels/%s.tres"
## 檔名 → 人在哪、任務目標、去過哪些、已經發生的事、拿過話筒的電話亭。
const MOMENTS := {
	"city_start": {"at": "ch1_street", "goal": "ch1_warehouse", "been": ["ch1_prologue", "ch1_pawnshop", "ch1_rooftop", "ch1_street"], "flags": ["ch1_prologue_exit", "ch1_dinner_done", "ch1_heard_brief"]},
	"city_middle": {"at": "ch1_vault", "goal": "ch1_vault", "been": ["ch1_prologue", "ch1_pawnshop", "ch1_rooftop", "ch1_street", "ch1_booth_alley", "ch1_warehouse", "ch1_vault"], "flags": ["ch1_prologue_exit", "ch1_dinner_done", "ch1_heard_brief"], "booths": ["ch1_booth_alley", "ch1_warehouse"]},
	"city_end": {"at": "ch1_pawnshop_dawn", "goal": "", "been": [], "flags": ["ch1_prologue_exit", "ch1_dinner_done", "ch1_heard_brief", "ledger_disk_obtained", "ch1_handoff_done", "ch1_lounge_evening_done", "ch1_supper_done"], "booths": ["ch1_booth_alley", "ch1_warehouse", "ch1_vault"]},
}


func run() -> void:
	var maps := QuestMapIndex.for_chapter(&"ch1_kasa")
	for file_name: String in MOMENTS:
		var moment: Dictionary = MOMENTS[file_name]
		GameState.world_flags.clear()
		for flag: String in moment["flags"]:
			GameState.world_flags[flag] = true
		var screen := QuestMapScreen.new()
		screen.catalog = QuestCatalog.new()
		screen.catalog.load_story_sources()
		screen.maps = maps
		screen.state = QuestMapState.new()
		screen.chapter = "ch1_kasa"
		screen.start_page = "world"
		screen.player_path = LEVELS % moment["at"]
		var been: Array = moment["been"]
		for path: String in maps.areas:
			if not been.is_empty() and not path.get_file().get_basename() in been:
				continue
			var cells: Array[Vector2i] = []
			for edge in maps.edges(path):
				cells.append(edge["cell"])
			screen.state.reveal(path, cells)
		for booth: String in moment.get("booths", []):
			screen.state.activate(LEVELS % booth, Vector2.ZERO, 16)
		get_tree().root.add_child(screen)
		if moment["goal"] != "":
			screen._canvas.goal = {"level": LEVELS % moment["goal"]}
			screen._canvas.refresh()
		await wait(0.8)
		capture(file_name + "_drawing")
		await wait(1.5)
		capture(file_name)
		if "--film" in OS.get_cmdline_user_args():
			await wait(5.0)
		elif file_name == "city_end":
			for marker in screen._canvas._markers:
				if marker.get_meta(&"nav_key") == "area:" + LEVELS % "ch1_vault":
					marker.grab_focus()
			await wait(0.3)
			capture("city_end_chosen")
			for language: String in ["en", "ja"]:
				Story.set_language(language)
				await wait(0.6)
				capture("city_end_" + language)
			Story.set_language("zh")
		screen.queue_free()
		await wait(0.2)
	await finish()
