class_name BossRespawnAudit
extends RefCounted
## 頭目戰前的存檔點檢查（NE-461）：每一場頭目戰，死在頭目手上要從場地外的電話亭醒來，走一小段才進場地。
## 三條規則（違反＝錯誤）：
##   1. 場地入口之前有存檔點：同一區、在玩家進來那一側、頭目注意範圍外的電話亭；這一區沒有就看「通往這一區的出入口」所在的區域。
##   2. 頭目的注意範圍（醒來、索敵、出手、鍊子地盤取最大）內沒有可以撥號的電話亭；死亡登記「最近的電話亭」只會挑到範圍外那座。
##   3. 頭目後面（離玩家進來那一側較遠的一邊）的電話亭在頭目倒下前要鎖著（地圖 JSON 的 locked_checkpoints）。
## 回頭路（電話亭走到場地入口）以主角跑速換算秒數，只取水平距離，是估計值；超過 CH01_LEVEL.md 原則 5 的 30 秒算錯誤，
## 超過 RUNBACK_TARGET 秒列在報告裡當提醒。
## 頭目的定義：EnemyData 標了 is_boss、persists_damage（迷你頭目，傷會留著），或行為腳本是 PatternBoss。
## 用法：BossRespawnAudit.run() 掃戰役收錄的所有關卡；測試可直接呼叫 audit_area 餵改過的資料做反例。

const ERROR := "error"
const RUNBACK_LIMIT := 30.0
const RUNBACK_TARGET := 10.0
const LEVEL_DIR := "res://data/levels/"
const PLAYER_TUNING := "res://data/player/player_tuning.tres"


## 掃所有戰役關卡：回傳 {rows: [每場頭目一列], problems: [{severity, code, where, message}]}。
static func run() -> Dictionary:
	var levels: Array[LevelData] = []
	var edition := CampaignEdition.current()
	for file in DirAccess.get_files_at(LEVEL_DIR):
		if not file.ends_with(".tres"):
			continue
		var level := load(LEVEL_DIR + file) as LevelData
		if level != null and edition.includes_level(level):
			levels.append(level)
	var layouts := {}
	for level in levels:
		layouts[level.resource_path] = LevelBuilder.parse(level)
	var rows: Array[Dictionary] = []
	var problems: Array[Dictionary] = []
	for level in levels:
		var layout: LevelLayout = layouts[level.resource_path]
		if bosses_in(layout).is_empty():
			continue
		var locks := Checkpoint.locks_from_layout(level.load_layout_value("locked_checkpoints"), layout, level.id)
		var result := audit_area(level, layout, locks, neighbours(level, levels, layouts))
		rows.append_array(result["rows"])
		problems.append_array(result["problems"])
	return {"rows": rows, "problems": problems}


## 這一區裡的頭目出生點（spawns 的那幾筆）。
static func bosses_in(layout: LevelLayout) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spawn: Dictionary in layout.spawns:
		var enemy := spawn["resource"] as EnemyData
		if enemy != null and is_boss(enemy):
			out.append(spawn)
	return out


static func is_boss(enemy: EnemyData) -> bool:
	if enemy.is_boss or enemy.persists_damage:
		return true
	var script := enemy.behavior as Script
	while script != null:
		if script.get_global_name() == &"PatternBoss":
			return true
		script = script.get_base_script()
	return false


## 頭目會注意到主角的距離（像素）：醒來、索敵、出手範圍與鍊子地盤取最大。
static func notice_range(enemy: EnemyData) -> float:
	var reach := maxf(enemy.detect_range, enemy.attack_range)
	if FileAccess.file_exists(BossPattern.DIR % String(enemy.id)):
		var pattern := BossPattern.load_for(enemy.id)
		reach = maxf(reach, maxf(pattern.wake_range, pattern.leash_length + pattern.leash_front))
	return reach


## 通往這一區的出入口：[{booths: 那一區可用的電話亭, door_x: 那一區出入口的 x, entry_x: 這一區對應出入口的 x, level}]。
static func neighbours(level: LevelData, levels: Array[LevelData], layouts: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var here: LevelLayout = layouts[level.resource_path]
	for other in levels:
		if other == level:
			continue
		var layout: LevelLayout = layouts[other.resource_path]
		var locks := Checkpoint.locks_from_layout(other.load_layout_value("locked_checkpoints"), layout, other.id)
		var open: Array[Vector2] = []
		for booth in layout.checkpoints:
			if not locks.has(booth):
				open.append(booth)
		for spawn: Dictionary in layout.spawns:
			var portal := spawn["resource"] as PortalData
			if portal == null or portal.target_level != level.resource_path:
				continue
			var entry := _portal_x(here, portal.target_portal)
			if entry >= 0.0 and not open.is_empty():
				out.append({"level": other, "booths": open, "door_x": (spawn["position"] as Vector2).x, "entry_x": entry})
	return out


static func _portal_x(layout: LevelLayout, id: StringName) -> float:
	for spawn: Dictionary in layout.spawns:
		var portal := spawn["resource"] as PortalData
		if portal != null and portal.id == id:
			return (spawn["position"] as Vector2).x
	return -1.0


## 檢查一區：locks＝{腳底座標: 旗標}，neighbour_list 由 neighbours() 算。
static func audit_area(level: LevelData, layout: LevelLayout, locks: Dictionary, neighbour_list: Array[Dictionary]) -> Dictionary:
	var rows: Array[Dictionary] = []
	var problems: Array[Dictionary] = []
	var tile := float(layout.tile_size)
	var speed := _run_speed()
	for spawn in bosses_in(layout):
		var enemy := spawn["resource"] as EnemyData
		var boss: Vector2 = spawn["position"]
		var cell: Vector2i = spawn["cell"]
		var where := "%s 的 %s（第 %d 欄、第 %d 列，%s）" % [level.id, enemy.id, cell.x, cell.y, level.layout_path]
		var reach := notice_range(enemy)
		var side := -1.0 if layout.player_start.x <= boss.x else 1.0
		var arena_x := boss.x + side * reach
		var best := {}
		for booth in layout.checkpoints:
			var locked := locks.has(booth)
			var booth_cell := Vector2i(int(booth.x / tile), int(booth.y / tile) - 1)
			if locked:
				continue
			if booth.distance_to(boss) < reach:
				problems.append(_problem("booth_in_notice", where, "第 %d 欄的電話亭在頭目的注意範圍（%.0f 像素）裡，死後會在頭目旁邊醒來；搬到場地入口外。" % [booth_cell.x, reach]))
			elif signf(booth.x - boss.x) != side:
				problems.append(_problem("booth_past_boss", where, "第 %d 欄的電話亭在頭目後面，頭目倒下前就能用；在地圖 JSON 的 locked_checkpoints 用頭目倒下的旗標鎖住。" % booth_cell.x))
			else:
				_consider(best, absf(arena_x - booth.x) / tile, "%s 第 %d 欄" % [level.id, booth_cell.x])
		if best.is_empty():
			for neighbour in neighbour_list:
				# 只算從玩家那一側進來的出入口：從頭目後面進來的區域（之後才會到）不是「場地之前」。
				if signf(float(neighbour["entry_x"]) - boss.x) != side:
					continue
				for booth: Vector2 in neighbour["booths"]:
					var tiles := (absf(booth.x - float(neighbour["door_x"])) + absf(arena_x - float(neighbour["entry_x"]))) / tile
					_consider(best, tiles, "%s 第 %d 欄" % [(neighbour["level"] as LevelData).id, int(booth.x / tile)])
		var row := {"level": level.id, "boss": enemy.id, "cell": cell, "notice_tiles": reach / tile,
			"respawn": best.get("label", ""), "runback_tiles": best.get("tiles", -1.0),
			"runback_seconds": best.get("tiles", -1.0) * tile / speed if not best.is_empty() else -1.0,
			"keeps_damage": enemy.persists_damage, "persistent_world": level.persistent_world}
		rows.append(row)
		if best.is_empty():
			problems.append(_problem("no_booth_before", where, "場地入口之前沒有可用的電話亭（這一區與通往這一區的區域都沒有）。"))
		elif row["runback_seconds"] > RUNBACK_LIMIT:
			problems.append(_problem("runback_long", where, "從 %s 走到場地入口約 %.0f 秒，超過 %.0f 秒。" % [row["respawn"], row["runback_seconds"], RUNBACK_LIMIT]))
	return {"rows": rows, "problems": problems}


static func _consider(best: Dictionary, tiles: float, label: String) -> void:
	if best.is_empty() or tiles < float(best["tiles"]):
		best["tiles"] = tiles
		best["label"] = label


static func _run_speed() -> float:
	var tuning := load(PLAYER_TUNING)
	var speed: Variant = tuning.get("run_speed") if tuning != null else null
	return float(speed) if speed is float and speed > 0.0 else 150.0


static func _problem(code: String, where: String, message: String) -> Dictionary:
	return {"severity": ERROR, "code": code, "where": where, "message": message}


## 報告的文字表（工具與測試失敗時印）。
static func format(result: Dictionary) -> String:
	var lines := PackedStringArray(["區域 | 頭目 | 位置 | 注意範圍(格) | 重生的電話亭 | 回頭路(格/秒) | 傷保留"])
	for row: Dictionary in result["rows"]:
		var note := " ← 超過 %.0f 秒" % RUNBACK_TARGET if float(row["runback_seconds"]) > RUNBACK_TARGET else ""
		lines.append("%s | %s | %s | %.1f | %s | %.0f / %.1f%s | %s" % [row["level"], row["boss"], row["cell"], row["notice_tiles"], row["respawn"],
			row["runback_tiles"], row["runback_seconds"], note, "是" if row["keeps_damage"] else "否"])
	for problem: Dictionary in result["problems"]:
		lines.append("[%s] %s：%s" % [problem["code"], problem["where"], problem["message"]])
	return "\n".join(lines)
