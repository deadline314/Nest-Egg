class_name CutscenePlayable
extends Node
## 過場裡交給玩家操作的一段（play 步驟，ST-83）。舞台、演員、鏡頭、對話框和略過都沿用過場播放器，這裡只管那一段怎麼玩。
## 加一段新的：繼承這個類別，在 GAMES 登記名字；要的參數從 step 讀，要說的台詞寫在 step 的 steps（say，照順序說）。

const GAMES := {"flood_carry": "res://game/cutscene/play/flood_carry.gd", "walk_to": "res://game/cutscene/play/walk_to.gd"}

## 錄影工具用：照原速播，但不等人操作。
static var autopilot := false

## 玩完了：播放器收掉這一段，接著走下一步。
var finished := false
var host: CutscenePlayer
var step: Dictionary


## 步驟的問題（空字串＝沒有）；過場檢查與播放器共用。
static func problem(raw: Dictionary) -> String:
	var game: Variant = raw.get("game")
	if not game is String or not GAMES.has(game):
		return "play 的 game「%s」沒有登記（可用：%s）" % [game, ", ".join(GAMES.keys())]
	return (load(GAMES[game]) as GDScript).call(&"step_problem", raw)


static func open(player: CutscenePlayer, raw: Dictionary) -> CutscenePlayable:
	var issue := problem(raw)
	if not issue.is_empty():
		push_error("[Cutscene] %s" % issue)
		return null
	var game := (load(GAMES[raw["game"]]) as GDScript).new() as CutscenePlayable
	game.host = player
	game.step = raw
	return game


## 各段自己的欄位檢查。
static func step_problem(_raw: Dictionary) -> String:
	return ""


## 開始；回傳 false 代表開不起來（例如沒有演員），播放器記錄後跳過這一段。
func begin() -> bool:
	return true


## 收尾：玩完、略過、中斷都會叫到；借用的東西在這裡還。
func close() -> void:
	pass


## 左上角寫現在要做什麼，墊和生命線一樣的暗底；回傳那一疊字，要再加一行就加在裡面。
func add_objective(hud: Control, text: String) -> VBoxContainer:
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var backing := PanelContainer.new()
	backing.add_theme_stylebox_override(&"panel", UiStyle.shade_box())
	backing.position = Story.framing.safe_rect().position + Vector2(10.0, 7.0)
	hud.add_child(backing)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 1)
	backing.add_child(lines)
	lines.add_child(UiKit.heading(text))
	return lines


## 頭上的按鍵提示；text 空的就收起來。
func add_prompt(hud: Control) -> Label:
	var prompt := UiKit.heading("")
	KeyLegend.attach_key(prompt, &"interact")
	hud.add_child(prompt)
	return prompt


func write_prompt(prompt: Label, text: String) -> void:
	prompt.text = "" if text.is_empty() else InputBindings.format("{interact} " + text)
	prompt.reset_size()


## 提示放在這個人頭上（up 是離腳多高，舞台像素），不超出上面的黑邊。
func hold_prompt_over(prompt: Label, at: Vector2, up: float) -> void:
	var head := host.to_screen(at + Vector2(0.0, -up))
	prompt.position = Vector2(head.x - prompt.size.x * 0.5, maxf(Story.framing.safe_rect().position.y + 34.0, head.y - 8.0))


## 測試加速播放時不等人操作，自己走完。
func plays_itself() -> bool:
	return autopilot or not is_equal_approx(host.speed, 1.0)
