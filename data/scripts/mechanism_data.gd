class_name MechanismData
extends Resource
## 環境機關定義（升降梯、閘門、開關、電力開關）。新增一個機關只需建立 .tres 並在關卡的 legend 對應字元。
## 開關與閘門以 channel 連動：同一個 channel 的開關切換時，閘門跟著開關。

enum Kind {
	## 上下往返的單向平台。
	LIFT,
	## 擋路的閘門；所屬 channel 的開關啟動時打開。
	GATE,
	## 互動後切換 channel 的開關。
	SWITCH,
	## 電力開關：切斷或恢復一段範圍（欄）的電力。斷電的區域熄燈，雷射柵欄、砲台與升降梯停擺。
	POWER_SWITCH,
	## 水坑（以死解謎）：站上坑底的踏板，水在幾秒內漲滿並淹死玩家；channel 的閘門隨之打開，水位與閘門在死後保留，
	## 漲滿的水面上會浮起一排貨櫃讓人走過去。size_tiles 是坑的內部寬×深（格），原點是踏板所在格的底邊中點（坑底正中）。
	FLOOD_PIT,
	## 遭遇：玩家進入範圍後追蹤敵人與增援；一般路線可自由進出，只有明確指定的特殊場地才鎖門。
	## size_tiles 是範圍的寬×高（格），原點是範圍底邊的中點；範圍內事先放好的敵人就是這場遭遇的成員。
	ENCOUNTER,
	## A scheduled warning and sweep inside one marked sector.
	SWEEP_LANE,
}

@export var id: StringName = &"mechanism"
@export var kind: Kind = Kind.SWITCH
@export var display_name: String = "機關"
@export var localized_names: Dictionary[String, String] = {}
## 靠近時顯示的一句提示（可用 {interact}）。
@export var hint: String = ""
@export var localized_hints: Dictionary[String, String] = {}
@export var color: Color = Color(1.0, 0.76, 0.29, 1.0)
## 開關與閘門的連動頻道（也用於電力開關的區域 id）。
## Sweep lanes with a channel start disarmed and follow their encounter controller.
@export var channel: StringName = &""
## 開關（SWITCH、POWER_SWITCH）也能用射擊、近戰或爆炸切換，像蒸汽閥一樣打不壞（NE-563：從升降梯上射地面的電箱）。
@export var shootable := false
## 只通一下的開關（只對 SWITCH，NE-706）：打開之後幾秒自己跳回來，這段時間再按沒有用；同頻道的開關一起動。不存進世界狀態。0＝一般開關。
@export_range(0.0, 60.0, 0.1) var resets_after := 0.0
## 開關第一次打開時，鏡頭拉遠框住這一塊（地圖格，含起點）給玩家看它動了什麼（NE-563：在地面斷電時，看到上面的門開了、
## 腳下的升降梯停了）。空的＝不看。拉遠的倍率由框的大小決定，最多拉到平常的 0.4 倍。
@export var reveal_rect := Rect2i()
@export_range(0.5, 5.0, 0.1) var reveal_seconds := 2.4
## 斷電即開的電磁鎖門（只對 GATE，NE-563）：所在位置有電時鎖著，斷電就打開；不看 channel、不存進世界狀態，一律跟著電力走。
@export var power_lock := false
## 跟著劇情打開的閘門（只對 GATE，NE-637）：進關卡時這個旗標已經成立就是開的，不用開關，也不存進世界狀態。
@export var open_flag: StringName = &""
## 大小（格）：閘門是寬×高，升降梯是寬×1。
@export var size_tiles := Vector2i(1, 4)
## 競技場閘門（只對 GATE）：平常打開，所屬 channel 的鎖場遭遇開始時放下、結束時升起；不存進世界狀態（重生時一定是打開的，不會把人關在裡面）。
@export var arena_gate := false
## 只供明確設計的競技場／特殊空間：遭遇與其 arena_gate 都需指定。普通路線預設不封路。
@export var lock_combat_area := false
@export_group("Latch")
## 門閂門（只對 GATE，NE-430）：門閂在哪一側（-1＝左、1＝右、0＝不是門閂門）。站在那一側按互動鍵拉開，門從此一直開著（回頭的捷徑）；
## hint 是門閂那一側的提示（可用 {interact}），latch_blocked_text 是另一側的提示。門閂門不需要頻道。
@export_range(-1, 1) var latch_side: int = 0
@export var latch_blocked_text: String = ""
@export var localized_latch_blocked_text: Dictionary[String, String] = {}
@export_group("Lift")
## 升降梯往上移動的格數。
@export var travel_tiles: int = 6
@export var speed: float = 50.0
## 兩端停留秒數。
@export var wait_time: float = 1.2
@export_group("Flood")
## 從踏板被踩下到水漲滿的秒數。
@export var rise_time: float = 2.4
@export_group("Encounter")
## 增援：成員剩下 1 個以下時，依序從範圍左右邊緣各加入一個（輪流）。
@export var reinforcements: Array[EnemyData] = []
## 增援一次來幾個（NE-706：分兩波的遭遇把它設成一整波）。
@export_range(1, 6) var reinforcement_wave := 1
## 鎖場最長秒數：超過就強制解鎖並記錄（敵人卡在到不了的地方、掉出地圖時不會把人永遠關住）。
@export var max_lock_seconds: float = 90.0
## 鎖場開始與結束時顯示的一句話（空白＝不顯示）；結束句建議講重點，例如「通道打開了」。
@export var start_text: String = ""
@export var clear_text: String = ""
@export var localized_start_text: Dictionary[String, String] = {}
@export var localized_clear_text: Dictionary[String, String] = {}
## 鎖場開始時播出的氣泡短句場景（空白＝沒有）。
@export var start_scene: StringName = &""
@export_group("Power")
## 電力開關控制的範圍（從開關所在欄往左右各幾欄）。
@export var power_range_tiles := Vector2i(24, 24)
## 斷電時套用的光影；空白則用 blackout。
@export var blackout_profile: LightingProfile

@export_group("Sweep")
@export_range(0.6, 5.0, 0.05) var sweep_warning_seconds := 1.25
@export_range(0.1, 2.0, 0.05) var sweep_live_seconds := 0.22
@export_range(0.5, 10.0, 0.05) var sweep_rest_seconds := 2.5
@export_range(1, 4) var sweep_damage := 1
## 掃到敵人（含頭目）的傷害，算環境機關傷害（頭目會依資料倒地）；每個敵人每一輪只挨一次。0＝不掃敵人。
@export_range(0, 20) var sweep_enemy_damage := 0
## Optional flag for precisely the cover marked to be erased in this sector.
@export var sweep_clear_flag: StringName = &""


func display_name_for(language: String) -> String:
	return StoryLocale.optional_text(localized_names, language, display_name)


func hint_for(language: String) -> String:
	return StoryLocale.optional_text(localized_hints, language, hint)


func latch_blocked_text_for(language: String) -> String:
	return StoryLocale.optional_text(localized_latch_blocked_text, language, latch_blocked_text)


func is_latch_door() -> bool:
	return kind == Kind.GATE and latch_side != 0


func start_text_for(language: String) -> String:
	return StoryLocale.optional_text(localized_start_text, language, start_text)


func clear_text_for(language: String) -> String:
	return StoryLocale.optional_text(localized_clear_text, language, clear_text)


## 舊的一般遭遇門：沒有封路用途，遊戲中不建立、地圖不標示、鎖門稽核也不要求說明。
func is_retired_arena_gate() -> bool:
	return kind == Kind.GATE and arena_gate and not lock_combat_area


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("機關缺少 id")
	match kind:
		Kind.GATE, Kind.SWITCH:
			if channel == &"" and not is_latch_door() and not power_lock and open_flag == &"":
				problems.append("%s 是閘門或開關，必須指定 channel" % id)
			if power_lock and (kind != Kind.GATE or arena_gate or is_latch_door() or channel != &""):
				problems.append("%s 是電磁鎖門，只能是一般閘門、不接 channel（開關跟著電力走）" % id)
			if latch_side != 0 and kind != Kind.GATE:
				problems.append("%s 不是閘門，不能設門閂（latch_side）" % id)
			if is_latch_door():
				if arena_gate:
					problems.append("%s 是門閂門，不能同時是競技場閘門" % id)
				if hint.strip_edges().is_empty() or latch_blocked_text.strip_edges().is_empty():
					problems.append("%s 是門閂門，兩側的提示（hint、latch_blocked_text）都要寫" % id)
				for language in ["ja", "en"]:
					if str(localized_hints.get(language, "")).strip_edges().is_empty() or str(localized_latch_blocked_text.get(language, "")).strip_edges().is_empty():
						problems.append("%s 的門閂提示缺少 %s 譯文" % [id, language])
		Kind.POWER_SWITCH:
			if channel == &"":
				problems.append("%s 是電力開關，必須指定 channel（電力區域 id）" % id)
			if power_range_tiles.x < 0 or power_range_tiles.y < 0 or power_range_tiles.x + power_range_tiles.y < 1:
				problems.append("%s 的電力範圍必須大於 0" % id)
		Kind.FLOOD_PIT:
			if channel == &"":
				problems.append("%s 是水坑，必須指定 channel（漲水後要打開的閘門頻道）" % id)
			if size_tiles.x < 3 or size_tiles.y < 3:
				problems.append("%s 的水坑太小（%dx%d 格，至少 3x3）" % [id, size_tiles.x, size_tiles.y])
			if rise_time <= 0.0:
				problems.append("%s 的 rise_time 必須大於 0" % id)
		Kind.ENCOUNTER:
			if channel == &"":
				problems.append("%s 是鎖場遭遇，必須指定 channel（要鎖的競技場閘門頻道）" % id)
			if size_tiles.x < 6 or size_tiles.y < 4:
				problems.append("%s 的鎖場範圍太小（%dx%d 格，至少 6x4）" % [id, size_tiles.x, size_tiles.y])
			if max_lock_seconds < 10.0:
				problems.append("%s 的 max_lock_seconds 太短（至少 10 秒）" % id)
			for enemy in reinforcements:
				if enemy == null:
					problems.append("%s 的增援清單有空的項目" % id)
		Kind.SWEEP_LANE:
			if not is_finite(sweep_warning_seconds) or sweep_warning_seconds < 0.6 or sweep_warning_seconds > 5.0:
				problems.append("%s 的清掃警示需介於 0.6 至 5 秒" % id)
			if not is_finite(sweep_live_seconds) or sweep_live_seconds < 0.1 or sweep_live_seconds > 2.0:
				problems.append("%s 的清掃生效需介於 0.1 至 2 秒" % id)
			if not is_finite(sweep_rest_seconds) or sweep_rest_seconds < 0.5 or sweep_rest_seconds > 10.0:
				problems.append("%s 的清掃間隔需介於 0.5 至 10 秒" % id)
			if sweep_damage < 1 or sweep_damage > 4 or sweep_enemy_damage < 0 or sweep_enemy_damage > 20 or size_tiles.x > 20 or size_tiles.y > 5:
				problems.append("%s 的清掃範圍或傷害超出安全數值" % id)
		Kind.LIFT:
			if travel_tiles < 1 or speed <= 0.0:
				problems.append("%s 的升降梯行程與速度必須大於 0" % id)
	if reveal_rect.has_area() and kind not in [Kind.SWITCH, Kind.POWER_SWITCH]:
		problems.append("%s 不是開關，不能設 reveal_rect" % id)
	if resets_after > 0.0 and kind != Kind.SWITCH:
		problems.append("%s 不是頻道開關，不能設 resets_after" % id)
	if shootable and kind not in [Kind.SWITCH, Kind.POWER_SWITCH]:
		problems.append("%s 不是開關，不能設 shootable" % id)
	if size_tiles.x < 1 or size_tiles.y < 1:
		problems.append("%s 的大小必須至少 1×1 格" % id)
	return problems
