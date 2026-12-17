class_name AppraisalScreen
extends CanvasLayer
## 早上的櫃台（NE-562，設計見 design/24-minigames/DESIGN.md）：凜顧當舖櫃台，一位一位接客人。
## 每位客人：入座說一句 → 東西放上絨布墊（有票就放在旁邊，沒有票就是一張空白新票）→ 選部位細看（放大鏡推近整體圖，
## 痕跡是疊上去的文字圖層；桌上的大小看不出字，只看得到有刻痕）→ 蓋章收下或推回去 → 客人回一句離開。
## 三位都決定完才寫結果（MinigameStation.record_result）並翻開帳本；中途離開什麼都不寫。
## 世界停住（GameplayLock）。背景是早上的當舖內部（模糊過的關卡畫面），櫃台、檯燈、銅鈴、印章與印泥都是畫好的圖。
## 每影格只重畫，不配置物件；換行結果快取起來。
##
## 回合（客人）資料，見 validate_round：
##   name（三語）、portrait（頭像路徑，朝右畫，這裡左右翻成朝向凜）、opening（三語，入座那一句）
##   item：{ name（三語）, image（整體圖路徑）, width_cm（實物寬度，公分；照客人的比例放上櫃台） }
##   ticket（可省略＝新當，畫一張空白新票）：{ header（三語）, lines：[{ label（三語）, value（三語）}] }
##   looks：細看次數（要比部位少）
##   parts：[{ id, name（三語）, rect：[u, v, w, h]（圖上 0～1）, note（三語，凜看到的一句）, reply（三語，可省略：客人看到你細看這裡時說的話）,
##            react（可省略：away 把臉別開／lean 往前靠，細看這裡時客人的反應）,
##            marks：[{ kind：engrave／hand／stamp／scratch, text（三語或字串）, at：[u, v], size（字高，圖高的比例）, angle（度）,
##                      arc（可省略：沿圓弧排字，圓心 center：[u, v]）, rect：[u, v, w, h]（scratch 用）, count, color（"#rrggbbaa"）}] }]
##   flag：結果旗標；outcomes：{ taken：{ line（三語）, ledger（三語）}, returned：{ line, ledger } }

signal closed

enum Phase { ARRIVE, BROWSE, ZOOM, DECIDE, REACT, LEAVE, LEDGER, CLOSING }
enum Pick { PART, STAMP, PUSH }

const LAYER_ORDER := 90
const ART := "res://art/minigames/appraisal/"
## 版面（640×360 畫面像素）。櫃台圖（counter.webp）的墊子位置與這裡一致（art_src/minigames/appraisal/build.py）。
const COUNTER_TOP := 214.0
const ITEM_FOOT := Vector2(196, 290)       # 東西放在墊子上，底邊中點
const PX_PER_CM := 10.0                    # 客人的頭寬約 15 公分＝125 像素，櫃台上的東西照這個比例最多誇大 1.2 倍
const MIN_HIT := 16.0                      # 很小的部位，滑鼠可點的範圍至少這麼大
const MIN_READABLE_PX := 7.0               # 字高不到這麼多像素就畫不出字，只畫刻痕
const TICKET_CENTER := Vector2(334, 284)
const TICKET_SIZE := Vector2(80, 102)
const TICKET_ANGLE := -0.08
const STAMP_FOOT := Vector2(56, 330)       # 印章底邊中點：燈座右邊、墊子左下角前面，玩家要看得到
const STAMP_HEIGHT := 46.0
const INKPAD_CENTER := Vector2(56, 254)    # 印泥在印章後面，燈桿與墊子左緣之間
const INKPAD_WIDTH := 36.0
## 檯燈是離鏡頭最近的前景，照實際比例（銀行檯燈高約 38 公分，比客人近）從左緣、上緣與下緣切出去，只看得到燈罩下半與燈桿。
## LAMP_STEM 是燈桿在貼圖寬度的位置（0～1），LAMP_STEM_X 是它在畫面上的 x。
const LAMP_HEIGHT := 560.0
const LAMP_TOP := -75.0
const LAMP_STEM := 0.52
const LAMP_STEM_X := -4.0
## 銅鈴寬約 8 公分，放在櫃台遠端。
const BELL_FOOT := Vector2(384, 226)
const BELL_WIDTH := 64.0
## 標題在燈罩右邊、客人頭像左邊；放不下（英文字距寬）就縮小字。
const TITLE_AT := Vector2(172, 26)
const PUSH_ZONE := Rect2(246, 222, 40, 34)  # 墊子靠客人那一側：把東西往這裡推回去
const PUSH_TOWARD := Vector2(70, -60)       # 推回去：從墊子中間往客人那邊（櫃台遠端）滑
const PORTRAIT := Rect2(404, 22, 212, 212)
const NAME_AT := Vector2(420, 234)
const LINE_BOX := Rect2(420, 240, 206, 70)
## 放大鏡在畫面左半，客人的臉留著；凜看到的一句在鏡片下面。
const LOUPE_CENTER := Vector2(176, 138)
const LOUPE_RADIUS := 100.0
const NOTE_BOX := Rect2(70, 268, 250, 56)
const NOTE_CLEARANCE := 4.0
const LEDGER_BOX := Rect2(104, 54, 432, 240)
const LOUPE_SEGMENTS := 48
## 帳本與票上的手寫字用哪一個字型角色；介面線定案手寫字型後改這裡。
const HAND_FONT_ROLE := &"body"
## 動作時間（秒）。
const ARRIVE_SECONDS := 0.55
const ZOOM_SECONDS := 0.32
const REACT_SECONDS := 0.4
const STAMP_SECONDS := 1.0
const STAMP_DIP := Vector2(0.18, 0.28)     # 先沾印泥
const STAMP_PRESS := 0.5                    # 蓋下去的那一刻
const PUSH_SECONDS := 0.6
const REACT_MIN := 0.6
const REACT_AUTO := 3.2
const LEAVE_SECONDS := 0.45
const LEDGER_LINE_SECONDS := 0.55
## 顏色。
const INK := Color("1d2333")
const STAMP_RED := Color("b3262b")
const RIN_TINT := Color("7fd6e6")
const LEATHER := Color("3b2218")
const RIBBON := Color("8c1f24")
const MORNING := Color(1.0, 0.86, 0.62)
const TEXT := {
	"round": {"zh": "%d／%d", "ja": "%d／%d", "en": "%d/%d"},
	"new_ticket": {"zh": "新當", "ja": "新規", "en": "New pawn"},
	"take": {"zh": "收下", "ja": "預かる", "en": "Take it"},
	"return": {"zh": "推回去", "ja": "突き返す", "en": "Hand it back"},
	"look": {"zh": "細看", "ja": "よく見る", "en": "Look closer"},
	"stamp_face": {"zh": "收", "ja": "受", "en": "IN"},
	"browse": {"zh": "{ui_left}/{ui_right} 選擇　{ui_accept} %s　{ui_cancel} 離開", "ja": "{ui_left}/{ui_right} 選ぶ　{ui_accept} %s　{ui_cancel} やめる",
			"en": "{ui_left}/{ui_right} Choose　{ui_accept} %s　{ui_cancel} Leave"},
	"zoom": {"zh": "{ui_accept} 放下", "ja": "{ui_accept} 戻す", "en": "{ui_accept} Put it down"},
	"next": {"zh": "{ui_accept} 下一位", "ja": "{ui_accept} 次の客", "en": "{ui_accept} Next"},
	"done": {"zh": "{ui_accept} 闔上帳本", "ja": "{ui_accept} 帳簿を閉じる", "en": "{ui_accept} Close the ledger"},
	"ledger": {"zh": "今早", "ja": "今朝", "en": "This morning"},
}
## 句尾、句中標點不放在行首；開頭的引號不放在行尾。
const NO_LINE_START := "，。、！？：；」』）…,.!?:;)"
const NO_LINE_END := "「『（("

var data: MinigameData
var station: MinigameStation
var phase := Phase.ARRIVE
var customer := 0
var looks_left := 0
var selection := 0
## 這一輪每位客人的決定：flag -> "taken"／"returned"。
var decisions: Dictionary = {}
var ledger_lines: PackedStringArray = []

var _language := "zh"
var _lock := 0
var _time := 0.0
var _phase_time := 0.0
var _canvas: _Stage
var _legend: KeyLegend
var _round: Dictionary = {}
var _item_tex: Texture2D
var _portrait_tex: Texture2D
var _art: Dictionary = {}                 # 名稱 -> Texture2D（櫃台、紙、背景、檯燈、銅鈴、印章、印泥）
var _picks: Array[Dictionary] = []   # { kind: Pick, part: int }
var _looked: Dictionary = {}          # 部位序號 -> true
var _zoom_part := -1
var _line := ""
var _note := ""
var _last_choice := &""
var _reported: Dictionary = {}
var _wrapped: Dictionary = {}         # 換行快取：key -> PackedStringArray


func configure(p_data: MinigameData, p_station: MinigameStation) -> void:
	data = p_data
	station = p_station


## 這一回合（客人）的資料有什麼問題；每一項說明是哪一欄。
static func validate_round(round: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	for key in ["name", "opening"]:
		MinigameData.check_text(round.get(key), key, problems)
	if not ResourceLoader.exists(str(round.get("portrait", ""))):
		problems.append("portrait 找不到：%s" % round.get("portrait", ""))
	var item: Variant = round.get("item")
	if not item is Dictionary:
		problems.append("缺少 item")
	else:
		MinigameData.check_text((item as Dictionary).get("name"), "item.name", problems)
		if not ResourceLoader.exists(str((item as Dictionary).get("image", ""))):
			problems.append("item.image 找不到：%s" % (item as Dictionary).get("image", ""))
		var width: Variant = (item as Dictionary).get("width_cm")
		if not (width is float or width is int) or float(width) <= 0.0 or float(width) > 40.0:
			problems.append("item.width_cm 要是 0～40 公分的實物寬度：%s" % [width])
	var ticket: Variant = round.get("ticket")
	if ticket != null:
		if not ticket is Dictionary:
			problems.append("ticket 要是字典或省略")
		else:
			MinigameData.check_text((ticket as Dictionary).get("header"), "ticket.header", problems)
			var lines: Variant = (ticket as Dictionary).get("lines")
			if not lines is Array or (lines as Array).is_empty():
				problems.append("ticket.lines 沒有內容")
			else:
				for i in (lines as Array).size():
					var line: Variant = (lines as Array)[i]
					if not line is Dictionary:
						problems.append("ticket.lines[%d] 要是字典" % i)
						continue
					MinigameData.check_text((line as Dictionary).get("label"), "ticket.lines[%d].label" % i, problems)
					MinigameData.check_text((line as Dictionary).get("value"), "ticket.lines[%d].value" % i, problems)
	var parts: Variant = round.get("parts")
	if not parts is Array or (parts as Array).size() < 2:
		problems.append("parts 至少要兩個部位")
	else:
		for i in (parts as Array).size():
			var part: Variant = (parts as Array)[i]
			if not part is Dictionary:
				problems.append("parts[%d] 要是字典" % i)
				continue
			MinigameData.check_text((part as Dictionary).get("name"), "parts[%d].name" % i, problems)
			MinigameData.check_text((part as Dictionary).get("note"), "parts[%d].note" % i, problems)
			if (part as Dictionary).has("reply"):
				MinigameData.check_text((part as Dictionary)["reply"], "parts[%d].reply" % i, problems)
			if not str((part as Dictionary).get("react", "away")) in ["away", "lean"]:
				problems.append("parts[%d].react 只能是 away 或 lean" % i)
			if not _is_rect((part as Dictionary).get("rect")):
				problems.append("parts[%d].rect 要寫四個 0～1 之間的數字（左、上、寬、高）" % i)
		var looks := int(round.get("looks", 0))
		if looks < 1 or looks >= (parts as Array).size():
			problems.append("looks = %d：細看次數要至少 1、而且比部位（%d）少" % [looks, (parts as Array).size()])
	if str(round.get("flag", "")).is_empty():
		problems.append("缺少結果旗標 flag")
	var outcomes: Variant = round.get("outcomes")
	if not outcomes is Dictionary:
		problems.append("缺少 outcomes")
	else:
		for key in ["taken", "returned"]:
			var outcome: Variant = (outcomes as Dictionary).get(key)
			if not outcome is Dictionary:
				problems.append("outcomes.%s 缺少" % key)
				continue
			MinigameData.check_text((outcome as Dictionary).get("line"), "outcomes.%s.line" % key, problems)
			MinigameData.check_text((outcome as Dictionary).get("ledger"), "outcomes.%s.ledger" % key, problems)
	return problems


static func _is_rect(value: Variant) -> bool:
	if not value is Array or (value as Array).size() != 4:
		return false
	for v: Variant in value:
		if not (v is float or v is int) or float(v) < 0.0 or float(v) > 1.0:
			return false
	return true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = LAYER_ORDER
	_language = Story.language
	if data == null or data.rounds.is_empty() or not data.validate().is_empty():
		push_error("[AppraisalScreen] 小遊戲資料不能用（%s），直接關閉：%s" % [data.id if data != null else "null", "；".join(data.validate()) if data != null else ""])
		_close.call_deferred()
		return
	_lock = GameplayLock.acquire(self, Input.MOUSE_MODE_VISIBLE)
	for key in ["counter.webp", "paper.webp", "backdrop.webp", "lamp.png", "bell.png", "stamp.png", "inkpad.png"]:
		_art[key.get_basename()] = _load_texture(ART + key, key)
	var root := Control.new()
	root.theme = UiKit.theme()
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	UiKit.fill_parent(root)
	add_child(root)
	_canvas = _Stage.new()
	_canvas.screen = self
	UiKit.fill_parent(_canvas)
	root.add_child(_canvas)
	root.gui_input.connect(_on_gui_input)
	_legend = KeyLegend.new()
	_legend.position = Vector2(24, 342)
	root.add_child(_legend)
	_begin_customer(0)


func _exit_tree() -> void:
	GameplayLock.release(_lock)


func text(key: String) -> String:
	var table: Dictionary = TEXT[key]
	return str(table.get(_language, table["zh"]))


func t(value: Variant) -> String:
	return MinigameData.text(value, _language)


func art(key: String) -> Texture2D:
	return _art.get(key)


func round_data() -> Dictionary:
	return _round


func item_texture() -> Texture2D:
	return _item_tex


func portrait_texture() -> Texture2D:
	return _portrait_tex


func parts() -> Array:
	return _round.get("parts", [])


func picks() -> Array[Dictionary]:
	return _picks


func current_line() -> String:
	return _line


func current_note() -> String:
	return _note


func zoom_part() -> int:
	return _zoom_part


func has_looked(part: int) -> bool:
	return _looked.has(part)


func last_choice() -> StringName:
	return _last_choice


func phase_time() -> float:
	return _phase_time


func elapsed() -> float:
	return _time


## 細看這個部位時客人的反應（away／lean）；沒寫而且客人有話要說，就是把臉別開。
func reaction(part: int) -> String:
	if part < 0 or part >= parts().size():
		return ""
	var p := parts()[part] as Dictionary
	return str(p.get("react", "away" if p.has("reply") else ""))


# --- 流程 -----------------------------------------------------------------------

func _begin_customer(index: int) -> void:
	customer = index
	_round = data.rounds[index]
	_item_tex = _load_texture(str((_round.get("item", {}) as Dictionary).get("image", "")), "item.image")
	_portrait_tex = _load_texture(str(_round.get("portrait", "")), "portrait")
	looks_left = int(_round.get("looks", 1))
	_looked.clear()
	_zoom_part = -1
	_note = ""
	_last_choice = &""
	_line = t(_round.get("opening"))
	_rebuild_picks()
	selection = 0
	_enter(Phase.ARRIVE)
	Sfx.play(&"shop_bell", -13.0)


func _load_texture(path: String, field: String) -> Texture2D:
	var tex := load(path) as Texture2D if ResourceLoader.exists(path) else null
	if tex == null and not _reported.has(path):
		_reported[path] = true
		push_error("[AppraisalScreen] %s 第 %d 位客人的 %s 讀不到（%s），改畫剪影" % [data.id, customer + 1, field, path])
	return tex


## 可以選的東西：還能細看的部位（或看過的）＋收下＋推回去。
func _rebuild_picks() -> void:
	_picks.clear()
	for i in parts().size():
		if looks_left > 0 or _looked.has(i):
			_picks.append({"kind": Pick.PART, "part": i})
	_picks.append({"kind": Pick.STAMP, "part": -1})
	_picks.append({"kind": Pick.PUSH, "part": -1})
	selection = clampi(selection, 0, _picks.size() - 1)


func _enter(next: Phase) -> void:
	phase = next
	_phase_time = 0.0
	_refresh_legend()


func _refresh_legend() -> void:
	if _legend == null:
		return
	match phase:
		Phase.BROWSE:
			_legend.template = text("browse") % _accept_label()
		Phase.ZOOM:
			_legend.template = text("zoom")
		Phase.REACT:
			_legend.template = text("next")
		Phase.LEDGER:
			_legend.template = text("done")
		_:
			_legend.template = ""


func _accept_label() -> String:
	if _picks.is_empty():
		return ""
	match int(_picks[selection]["kind"]):
		Pick.STAMP:
			return text("take")
		Pick.PUSH:
			return text("return")
	return text("look")


func _process(delta: float) -> void:
	if phase == Phase.CLOSING:
		return
	_time += delta
	_phase_time += delta
	match phase:
		Phase.ARRIVE:
			if _phase_time >= ARRIVE_SECONDS:
				_enter(Phase.BROWSE)
			elif _phase_time - delta < 0.3 and _phase_time >= 0.3:
				Sfx.play(&"felt_slide", -16.0)
		Phase.BROWSE:
			if Input.is_action_just_pressed(&"ui_left"):
				move(-1)
			elif Input.is_action_just_pressed(&"ui_right"):
				move(1)
			elif Input.is_action_just_pressed(&"ui_accept"):
				confirm()
			elif Input.is_action_just_pressed(&"ui_cancel"):
				leave()
		Phase.ZOOM:
			if _phase_time >= ZOOM_SECONDS and (Input.is_action_just_pressed(&"ui_accept") or Input.is_action_just_pressed(&"ui_cancel")):
				put_down()
		Phase.DECIDE:
			_tick_decide(delta)
		Phase.REACT:
			if _phase_time >= REACT_AUTO or (_phase_time >= REACT_MIN and Input.is_action_just_pressed(&"ui_accept")):
				_enter(Phase.LEAVE)
				Sfx.play(&"door_wood_close", -12.0)
		Phase.LEAVE:
			if _phase_time >= LEAVE_SECONDS:
				if customer + 1 < data.rounds.size():
					_begin_customer(customer + 1)
				else:
					_open_ledger()
		Phase.LEDGER:
			if _phase_time >= LEDGER_LINE_SECONDS * ledger_lines.size() and (Input.is_action_just_pressed(&"ui_accept") or Input.is_action_just_pressed(&"ui_cancel")):
				_close()
	_canvas.queue_redraw()


## 選下一個／上一個可選的東西（鍵盤、手把、測試都走這裡）。
func move(step: int) -> void:
	if phase != Phase.BROWSE or _picks.is_empty():
		return
	selection = wrapi(selection + step, 0, _picks.size())
	Sfx.play(&"ui_move", -14.0)
	_refresh_legend()


func select_pick(kind: Pick, part := -1) -> bool:
	for i in _picks.size():
		if int(_picks[i]["kind"]) == kind and int(_picks[i]["part"]) == part:
			selection = i
			_refresh_legend()
			return true
	return false


func selected_kind() -> int:
	return -1 if _picks.is_empty() else int(_picks[selection]["kind"])


func confirm() -> void:
	if phase != Phase.BROWSE or _picks.is_empty():
		return
	var pick := _picks[selection]
	match int(pick["kind"]):
		Pick.PART:
			look(int(pick["part"]))
		Pick.STAMP:
			decide(&"taken")
		Pick.PUSH:
			decide(&"returned")


## 細看一個部位：第一次看要用掉一次細看；看過的再看不用。
func look(part: int) -> void:
	if phase != Phase.BROWSE or part < 0 or part >= parts().size():
		return
	if not _looked.has(part):
		if looks_left <= 0:
			return
		looks_left -= 1
		_looked[part] = true
		var reply: Variant = (parts()[part] as Dictionary).get("reply")
		if reply != null:
			_line = t(reply)
	_zoom_part = part
	_note = t((parts()[part] as Dictionary).get("note"))
	_enter(Phase.ZOOM)
	Sfx.play(&"foley_paper", -12.0)


func put_down() -> void:
	if phase != Phase.ZOOM:
		return
	_zoom_part = -1
	_rebuild_picks()
	_enter(Phase.BROWSE)


## 收下（先沾印泥再蓋章）或推回去（東西滑回客人那邊）。動作演完才換客人的回話。
func decide(choice: StringName) -> void:
	if phase != Phase.BROWSE or (choice != &"taken" and choice != &"returned"):
		return
	_last_choice = choice
	decisions[str(_round.get("flag", ""))] = String(choice)
	var outcome: Dictionary = (_round.get("outcomes", {}) as Dictionary).get(String(choice), {})
	ledger_lines.append(t(outcome.get("ledger")))
	_enter(Phase.DECIDE)
	if choice == &"returned":
		Sfx.play(&"felt_slide", -12.0)


func _tick_decide(delta: float) -> void:
	var seconds := STAMP_SECONDS if _last_choice == &"taken" else PUSH_SECONDS
	if _last_choice == &"taken" and _phase_time - delta < STAMP_PRESS and _phase_time >= STAMP_PRESS:
		Sfx.play(&"ink_stamp", -7.0)
		Feel.shake_strength(1.5, 0.12)
	if _phase_time >= seconds:
		var outcome: Dictionary = (_round.get("outcomes", {}) as Dictionary).get(String(_last_choice), {})
		_line = t(outcome.get("line"))
		_note = ""
		_enter(Phase.REACT)


## 三位都決定完：一次寫入結果（MinigameStation.record_result），翻開帳本。
func _open_ledger() -> void:
	if station != null:
		station.record_result(decisions)
	_line = ""
	_enter(Phase.LEDGER)
	Sfx.play(&"foley_paper", -6.0)


## 中途離開：什麼都不寫。
func leave() -> void:
	if phase == Phase.CLOSING:
		return
	Sfx.play(&"ui_cancel", -10.0)
	_close()


func _close() -> void:
	phase = Phase.CLOSING
	GameplayLock.release(_lock)
	_lock = 0
	closed.emit()
	queue_free()


# --- 換行 -----------------------------------------------------------------------

## 把一句話排成寬度不超過 width 的幾行，每行長度平均（不留單字在最後一行），標點不放在行首。結果快取。
func wrap(font: Font, line: String, px: int, width: float) -> PackedStringArray:
	var key := "%s|%d|%d" % [line, px, int(width)]
	if _wrapped.has(key):
		return _wrapped[key]
	var tokens := _tokens(line)
	var widths := PackedFloat32Array()
	var total := 0.0
	for token in tokens:
		var w := font.get_string_size(token, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		widths.append(w)
		total += w
	var lines := PackedStringArray()
	if total <= width or tokens.size() < 2:
		lines.append(line.strip_edges())
	else:
		var count := int(ceil(total / width))
		var limit := total / float(count)
		while true:
			lines = _greedy(tokens, widths, maxf(limit, 1.0))
			if lines.size() <= count or limit >= width:
				break
			limit = minf(width, limit * 1.06)
		if lines.size() == 2:
			lines = _break_at_pause(tokens, widths, width, lines)
	_wrapped[key] = lines
	return lines


## 兩行時，能在逗號或句號後斷就在那裡斷（兩邊都放得下、離平均斷點不到半行），不從詞中間切開。
func _break_at_pause(tokens: PackedStringArray, widths: PackedFloat32Array, width: float, fallback: PackedStringArray) -> PackedStringArray:
	var total := 0.0
	for w in widths:
		total += w
	var best := -1
	var best_gap := total / 4.0
	var used := 0.0
	for i in tokens.size() - 1:
		used += widths[i]
		var token := tokens[i].strip_edges()
		if token.is_empty() or not "、，,；。！？.!?".contains(token.right(1)):
			continue
		if used > width or total - used > width:
			continue
		var gap := absf(used - total * 0.5)
		if gap < best_gap:
			best_gap = gap
			best = i
	if best < 0:
		return fallback
	var first := ""
	var second := ""
	for i in tokens.size():
		if i <= best:
			first += tokens[i]
		else:
			second += tokens[i]
	return PackedStringArray([first.strip_edges(), second.strip_edges()])


func _greedy(tokens: PackedStringArray, widths: PackedFloat32Array, limit: float) -> PackedStringArray:
	var lines := PackedStringArray()
	var current := ""
	var used := 0.0
	for i in tokens.size():
		if not current.is_empty() and used + widths[i] > limit + 0.5:
			lines.append(current.strip_edges())
			current = ""
			used = 0.0
		current += tokens[i]
		used += widths[i]
	if not current.is_empty():
		lines.append(current.strip_edges())
	return lines


## 斷行單位：英文一個字（連後面的空白），中日文一個字；標點黏在前一個字後面，開頭的引號黏在下一個字前面。
static func _tokens(line: String) -> PackedStringArray:
	var tokens := PackedStringArray()
	var word := ""
	var hold := ""
	for i in line.length():
		var ch := line.substr(i, 1)
		var code := ch.unicode_at(0)
		if NO_LINE_START.contains(ch) and (not word.is_empty() or not tokens.is_empty()):
			if not word.is_empty():
				word += ch
			else:
				tokens[tokens.size() - 1] += ch
			continue
		if NO_LINE_END.contains(ch):
			if not word.is_empty():
				tokens.append(word)
				word = ""
			hold += ch
			continue
		if code < 0x2E80:
			word += hold + ch
			hold = ""
			if ch == " ":
				tokens.append(word)
				word = ""
		else:
			if not word.is_empty():
				tokens.append(word)
				word = ""
			tokens.append(hold + ch)
			hold = ""
	if not word.is_empty() or not hold.is_empty():
		tokens.append(word + hold)
	return tokens


# --- 幾何（畫面與滑鼠命中共用） --------------------------------------------------

## 整體圖在櫃台上的位置：照實物寬度放，底邊貼著墊子。
## 凜的一句放在放大鏡下方；壓到桌上的東西就往下移到它下面，下面放不下再移到它左邊。
static func note_block(size: Vector2, item: Rect2) -> Rect2:
	var block := Rect2(Vector2(LOUPE_CENTER.x - size.x * 0.5, NOTE_BOX.position.y + 6.0), size)
	var avoid := item.grow(NOTE_CLEARANCE)
	if not block.intersects(avoid):
		return block
	var below := Rect2(Vector2(block.position.x, avoid.end.y), size)
	if below.end.y <= NOTE_BOX.end.y + 14.0:
		return below
	return Rect2(Vector2(maxf(6.0, avoid.position.x - size.x), block.position.y), size)


func item_rect() -> Rect2:
	var size := Vector2(1, 1) if _item_tex == null else Vector2(_item_tex.get_size())
	var width := float((_round.get("item", {}) as Dictionary).get("width_cm", 5.0)) * PX_PER_CM
	var drawn := Vector2(width, width * size.y / size.x)
	return Rect2(Vector2(ITEM_FOOT.x - drawn.x * 0.5, ITEM_FOOT.y - drawn.y), drawn)


## 部位在畫面上的框（整體圖上）。
func part_rect(part: int) -> Rect2:
	var r: Array = (parts()[part] as Dictionary).get("rect", [0, 0, 1, 1])
	var item := item_rect()
	return Rect2(item.position + item.size * Vector2(float(r[0]), float(r[1])), item.size * Vector2(float(r[2]), float(r[3])))


## 細看時放大鏡裡看到的範圍（圖的像素），撐成正方形。
func zoom_source(part: int) -> Rect2:
	var r: Array = (parts()[part] as Dictionary).get("rect", [0, 0, 1, 1])
	var tex_size := Vector2(1, 1) if _item_tex == null else Vector2(_item_tex.get_size())
	var src := Rect2(Vector2(float(r[0]), float(r[1])) * tex_size, Vector2(float(r[2]), float(r[3])) * tex_size)
	var size := Vector2.ONE * maxf(src.size.x, src.size.y) * 1.08
	var center := src.get_center()
	return Rect2(center - size * 0.5, size)


## 印章（站著的樣子）在畫面上的框。
func stamp_rect() -> Rect2:
	var tex := art("stamp")
	var aspect := 0.86 if tex == null else float(tex.get_width()) / float(tex.get_height())
	var size := Vector2(STAMP_HEIGHT * aspect, STAMP_HEIGHT)
	return Rect2(STAMP_FOOT - Vector2(size.x * 0.5, size.y), size)


func push_rect() -> Rect2:
	return PUSH_ZONE


func pick_rect(index: int) -> Rect2:
	var pick := _picks[index]
	match int(pick["kind"]):
		Pick.STAMP:
			return stamp_rect()
		Pick.PUSH:
			return push_rect()
	var r := part_rect(int(pick["part"]))
	return r.grow_individual(maxf(0.0, (MIN_HIT - r.size.x) * 0.5), maxf(0.0, (MIN_HIT - r.size.y) * 0.5),
			maxf(0.0, (MIN_HIT - r.size.x) * 0.5), maxf(0.0, (MIN_HIT - r.size.y) * 0.5))


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and phase == Phase.BROWSE:
		var at := _canvas.get_local_mouse_position()
		for i in _picks.size():
			if pick_rect(i).has_point(at) and i != selection:
				selection = i
				_refresh_legend()
				break
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var button := (event as InputEventMouseButton).button_index
		if button == MOUSE_BUTTON_RIGHT:
			if phase == Phase.ZOOM:
				put_down()
			elif phase == Phase.BROWSE:
				leave()
		elif button == MOUSE_BUTTON_LEFT:
			match phase:
				Phase.BROWSE:
					if pick_rect(selection).has_point(_canvas.get_local_mouse_position()):
						confirm()
				Phase.ZOOM:
					if _phase_time >= ZOOM_SECONDS:
						put_down()
				Phase.REACT:
					if _phase_time >= REACT_MIN:
						_enter(Phase.LEAVE)
				Phase.LEDGER:
					if _phase_time >= LEDGER_LINE_SECONDS * ledger_lines.size():
						_close()


## 畫面：當舖背景、客人、櫃台與上面的東西、細看與帳本。全部用 _draw 畫。
class _Stage:
	extends Control

	var screen: AppraisalScreen

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s := screen
		if s == null or s.data == null or s.phase == Phase.CLOSING:
			return
		var open := clampf(s.elapsed() / 0.35, 0.0, 1.0)
		var zoom := 0.0
		if s.phase == Phase.ZOOM:
			zoom = _ease(clampf(s.phase_time() / ZOOM_SECONDS, 0.0, 1.0))
		_draw_backdrop(open)
		if s.phase == Phase.LEDGER:
			_draw_tex(s.art("counter"), Rect2(0, COUNTER_TOP, 640, 360 - COUNTER_TOP), Color(1, 1, 1, open))
			_draw_title(open)
			_draw_ledger()
			return
		# 細看時背景壓暗，客人照亮著：他的反應是這一刻要看的。
		draw_rect(Rect2(0, 0, 640, COUNTER_TOP), Color(0.01, 0.012, 0.02, 0.5 * zoom))
		_draw_customer()
		_draw_light()
		_draw_tex(s.art("counter"), Rect2(0, COUNTER_TOP, 640, 360 - COUNTER_TOP), Color.WHITE)
		_draw_bell()
		_draw_inkpad()
		_draw_ticket()
		_draw_item()
		_draw_stamp()
		_draw_lamp()
		if zoom > 0.0:
			draw_rect(Rect2(0, COUNTER_TOP, 640, 360 - COUNTER_TOP), Color(0.01, 0.012, 0.02, 0.72 * zoom))
		_draw_title(open)
		_draw_speech()
		if s.phase == Phase.ZOOM:
			_draw_zoom(zoom)
		elif s.phase == Phase.BROWSE:
			_draw_selection()

	# --- 背景與光 ---

	func _draw_backdrop(open: float) -> void:
		var tex := screen.art("backdrop")
		if tex == null:
			draw_rect(Rect2(0, 0, 640, 360), Color(0.08, 0.06, 0.05))
			return
		draw_texture_rect(tex, Rect2(0, 0, 640, 360), false, Color(1, 1, 1, open))

	## 早上的光從右邊的門窗斜進來，落在客人與櫃台上。
	func _draw_light() -> void:
		var top := Color(MORNING, 0.16)
		var low := Color(MORNING, 0.0)
		draw_polygon(PackedVector2Array([Vector2(560, 0), Vector2(660, 0), Vector2(600, COUNTER_TOP + 30.0), Vector2(430, COUNTER_TOP + 30.0)]),
				PackedColorArray([top, top, low, low]))

	func _draw_title(open: float) -> void:
		var s := screen
		var kicker := Typography.font(&"kicker")
		var kicker_size := UiKit.role_size(&"kicker")
		var title: String = s.data.title_for(s._language)
		var body := Typography.font(&"body")
		var count: String = s.text("round") % [s.customer + 1, s.data.rounds.size()] if s.phase != Phase.LEDGER else ""
		var count_width := body.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.role_size(&"body")).x if not count.is_empty() else 0.0
		var room := PORTRAIT.position.x - 10.0 - TITLE_AT.x - count_width - 8.0
		var size := kicker_size
		while size > kicker_size * 0.6 and kicker.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > room:
			size -= 1
		_shadowed_line(kicker, TITLE_AT, title, size, Color(UiStyle.color(&"ink"), 0.9 * open))
		if not count.is_empty():
			var w := kicker.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			_shadowed_line(body, TITLE_AT + Vector2(w + 8.0, 0.0), count, UiKit.role_size(&"body"), Color(UiStyle.color(&"muted"), open))

	# --- 客人 ---

	func _draw_customer() -> void:
		var s := screen
		var tex: Texture2D = s.portrait_texture()
		var alpha := 1.0
		var shift := Vector2.ZERO
		var grow := 1.0
		var shade := 1.0
		if s.phase == Phase.ARRIVE:
			var k := _ease(clampf(s.phase_time() / ARRIVE_SECONDS, 0.0, 1.0))
			alpha = k
			shift.x = (1.0 - k) * 36.0
		elif s.phase == Phase.LEAVE:
			var k := clampf(s.phase_time() / LEAVE_SECONDS, 0.0, 1.0)
			alpha = 1.0 - k
			shift.x = k * 40.0
		elif s.phase == Phase.ZOOM:
			# 看到要命的地方：別開臉往後縮一點，或往前靠過來。
			var k := _ease(clampf((s.phase_time() - 0.15) / REACT_SECONDS, 0.0, 1.0))
			match s.reaction(s.zoom_part()):
				"away":
					shift += Vector2(9, -2) * k
					shade -= 0.2 * k
				"lean":
					shift += Vector2(-12, 4) * k
					grow += 0.05 * k
		shift.y += sin(s.elapsed() * 1.7) * 0.8   # 呼吸
		var size := PORTRAIT.size * grow
		var r := Rect2(Vector2(PORTRAIT.end.x - size.x, PORTRAIT.end.y - size.y) + shift, size)
		if tex == null:
			draw_circle(r.get_center() + Vector2(0, -20), 44.0, Color(0.15, 0.17, 0.2, alpha))
			return
		# 頭像朝右畫，左右翻成朝向凜；早上的光偏暖。
		draw_set_transform(Vector2(r.end.x, r.position.y), 0.0, Vector2(-1, 1))
		draw_texture_rect(tex, Rect2(Vector2.ZERO, r.size), false, Color(1.0 * shade, 0.95 * shade, 0.88 * shade, alpha))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	## 客人說的話掛在他的名牌下面（字幕），不和凜的觀察疊在一起。
	func _draw_speech() -> void:
		var s := screen
		var alpha := 1.0
		if s.phase == Phase.ARRIVE:
			alpha = clampf(s.phase_time() / ARRIVE_SECONDS, 0.0, 1.0)
		elif s.phase == Phase.LEAVE:
			alpha = 1.0 - clampf(s.phase_time() / LEAVE_SECONDS, 0.0, 1.0)
		var label := Typography.font(&"label")
		_shadowed_line(label, NAME_AT + Vector2(0, 8), s.t(s.round_data().get("name")), UiKit.role_size(&"label"), Color(UiStyle.color(&"accent"), alpha))
		var line: String = s.current_line()
		if line.is_empty():
			return
		var body := Typography.font(&"body")
		var px := UiKit.role_size(&"heading")
		var y := LINE_BOX.position.y + px + 8.0
		for row in s.wrap(body, line, px, LINE_BOX.size.x):
			_shadowed_line(body, Vector2(LINE_BOX.position.x, y), row, px, Color(UiStyle.color(&"ink"), alpha))
			y += px + 5.0

	func _shadowed_line(font: Font, at: Vector2, line: String, size: int, color: Color) -> void:
		draw_string(font, at + Vector2(1, 1), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.75 * color.a))
		draw_string(font, at, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

	# --- 櫃台上的東西 ---

	func _draw_tex(tex: Texture2D, rect: Rect2, modulate: Color) -> void:
		if tex != null:
			draw_texture_rect(tex, rect, false, modulate)

	## 站在櫃台上的圖：foot 是底邊中點。
	func _draw_sprite(tex: Texture2D, foot: Vector2, scale: float, modulate := Color.WHITE) -> void:
		if tex == null:
			return
		var size := Vector2(tex.get_size()) * scale
		draw_texture_rect(tex, Rect2(foot - Vector2(size.x * 0.5, size.y), size), false, modulate)

	func _draw_lamp() -> void:
		var tex := screen.art("lamp")
		if tex == null:
			return
		var size := Vector2(LAMP_HEIGHT * float(tex.get_width()) / float(tex.get_height()), LAMP_HEIGHT)
		draw_texture_rect(tex, Rect2(Vector2(LAMP_STEM_X - size.x * LAMP_STEM, LAMP_TOP), size), false)

	func _draw_bell() -> void:
		var tex := screen.art("bell")
		if tex == null:
			return
		_draw_sprite(tex, BELL_FOOT, BELL_WIDTH / float(tex.get_width()))

	func _draw_inkpad() -> void:
		var tex := screen.art("inkpad")
		if tex == null:
			return
		var size := Vector2(INKPAD_WIDTH, INKPAD_WIDTH * float(tex.get_height()) / float(tex.get_width()))
		draw_texture_rect(tex, Rect2(INKPAD_CENTER - size * 0.5, size), false)

	func _item_offset() -> Vector2:
		var s := screen
		var toward := PUSH_TOWARD
		if s.phase == Phase.ARRIVE:
			var k := _ease(clampf((s.phase_time() - 0.15) / (ARRIVE_SECONDS - 0.15), 0.0, 1.0))
			return toward * (1.0 - k)
		if s.phase == Phase.BROWSE and s.selected_kind() == Pick.PUSH:
			# 選了推回去：東西往客人那邊挪一點，再挪回來。
			return toward.normalized() * (3.0 + 3.0 * sin(s.elapsed() * 6.0))
		if s.phase == Phase.DECIDE and s.last_choice() == &"returned":
			return toward * _ease(clampf(s.phase_time() / PUSH_SECONDS, 0.0, 1.0))
		if s.phase == Phase.DECIDE and s.last_choice() == &"taken":
			return Vector2(-40, 90) * _ease(clampf((s.phase_time() - 0.62) / 0.36, 0.0, 1.0))
		if (s.phase == Phase.REACT or s.phase == Phase.LEAVE) and s.last_choice() != &"":
			return toward if s.last_choice() == &"returned" else Vector2(-40, 90)
		return Vector2.ZERO

	func _item_alpha() -> float:
		var s := screen
		if s.phase == Phase.ARRIVE:
			return clampf((s.phase_time() - 0.15) / 0.25, 0.0, 1.0)
		if s.last_choice() != &"" and (s.phase == Phase.REACT or s.phase == Phase.LEAVE):
			return 0.0
		if s.phase == Phase.DECIDE:
			var start := 0.15 if s.last_choice() == &"returned" else 0.62
			var span := PUSH_SECONDS - 0.15 if s.last_choice() == &"returned" else 0.36
			return 1.0 - clampf((s.phase_time() - start) / span, 0.0, 1.0)
		return 1.0

	func _draw_item() -> void:
		var s := screen
		var rect: Rect2 = s.item_rect()
		rect.position += _item_offset()
		var alpha := _item_alpha()
		if alpha <= 0.0:
			return
		var tex: Texture2D = s.item_texture()
		# 影子：絨布上一塊壓暗的橢圓，檯燈在左上，影子落向右下。
		var shadow := PackedVector2Array()
		var foot := Vector2(rect.get_center().x + rect.size.x * 0.08, rect.end.y - rect.size.y * 0.04)
		for i in 20:
			var a := TAU * float(i) / 20.0
			shadow.append(foot + Vector2(cos(a) * rect.size.x * 0.46, sin(a) * maxf(2.0, rect.size.y * 0.07)))
		draw_colored_polygon(shadow, Color(0, 0, 0, 0.4 * alpha))
		if tex == null:
			draw_circle(rect.get_center(), minf(rect.size.x, rect.size.y) * 0.35, Color(0.4, 0.42, 0.45, alpha))
			return
		draw_texture_rect(tex, rect, false, Color(1, 1, 1, alpha))
		_draw_marks(Rect2(Vector2.ZERO, Vector2(1, 1)), rect, alpha)

	## 痕跡圖層：src 是圖上 0～1 的範圍，dst 是畫面上的框。整體與細看用同一份資料、同一個函式，所以對得起來。
	## 字小到讀不出來（櫃台上的大小）就只畫刻痕：看得出有東西，要細看才知道寫什麼。
	func _draw_marks(src: Rect2, dst: Rect2, alpha: float) -> void:
		var s := screen
		var tex: Texture2D = s.item_texture()
		var tex_size := Vector2(1, 1) if tex == null else Vector2(tex.get_size())
		var scale := dst.size / src.size   # 0～1 → 畫面
		var to_screen := func(uv: Vector2) -> Vector2: return dst.position + (uv - src.position) * scale
		for part: Dictionary in s.parts():
			for mark: Variant in part.get("marks", []):
				if not mark is Dictionary:
					continue
				var m := mark as Dictionary
				var kind := str(m.get("kind", "engrave"))
				var color := Color(str(m.get("color", "#2a241fd9")))
				color.a *= alpha
				if kind == "scratch":
					_scratches(m, to_screen, scale, tex_size, alpha)
					continue
				var line := s.t(m.get("text", ""))
				var at: Vector2 = to_screen.call(Vector2(float(m.get("at", [0.5, 0.5])[0]), float(m.get("at", [0.5, 0.5])[1])))
				var px := maxf(1.0, float(m.get("size", 0.05)) * scale.y)
				if px < MIN_READABLE_PX:
					_mark_hint(line, at, deg_to_rad(float(m.get("angle", 0.0))), px, color)
					continue
				var font := Typography.font(&"title") if kind != "hand" else Typography.font(HAND_FONT_ROLE)
				if m.has("arc"):
					var center: Vector2 = to_screen.call(Vector2(float(m["center"][0]), float(m["center"][1])))
					_arc_text(font, line, center, float(m["arc"]) * scale.y, deg_to_rad(float(m.get("angle", -90.0))), int(px), color, kind)
				else:
					_mark_text(font, line, at, deg_to_rad(float(m.get("angle", 0.0))), int(px), color, kind)

	## 讀不出的字：一排細細的暗痕，長度跟字一樣。
	func _mark_hint(line: String, at: Vector2, angle: float, px: float, color: Color) -> void:
		var count := clampi(line.length(), 1, 8)
		var w := px * 0.9 * float(count)
		draw_set_transform(at, angle, Vector2.ONE)
		for i in count:
			var x := -w * 0.5 + (float(i) + 0.5) * w / float(count)
			draw_line(Vector2(x - px * 0.3, -px * 0.25), Vector2(x + px * 0.3, px * 0.25), Color(color, color.a * 0.55), 0.6)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	## 銼痕：長短、角度、亮暗都不一樣的細線，集中在號碼附近。用雜湊取值，每影格畫出來都一樣、不配置物件。
	func _scratches(m: Dictionary, to_screen: Callable, scale: Vector2, tex_size: Vector2, alpha: float) -> void:
		var r: Array = m.get("rect", [0, 0, 0, 0])
		var count := int(m.get("count", 10))
		if scale.y < 300.0:
			count = mini(count, 6)   # 櫃台上的大小：幾道就夠，細看才看得到整片
		var base := deg_to_rad(float(m.get("angle", 12.0)))
		var width := maxf(0.5, scale.y * 0.0015)
		for i in count:
			var u := float(r[0]) + float(r[2]) * _hash(i, 1.0)
			var v := float(r[1]) + float(r[3]) * (0.3 + 0.4 * _hash(i, 2.0))
			var length := float(r[3]) * (0.35 + 0.65 * _hash(i, 3.0))
			var angle := base + (_hash(i, 4.0) - 0.5) * 0.5
			var half := Vector2(sin(angle), cos(angle)) * length * 0.5 * Vector2(tex_size.y / tex_size.x, 1.0)
			var bright := _hash(i, 5.0) > 0.45
			var tint := Color(0.93, 0.91, 0.86, 0.75 * alpha) if bright else Color(0.24, 0.23, 0.21, 0.6 * alpha)
			draw_line(to_screen.call(Vector2(u, v) - half), to_screen.call(Vector2(u, v) + half), tint, width)

	static func _hash(i: int, salt: float) -> float:
		return fposmod(sin(float(i) * 12.9898 + salt * 78.233) * 43758.5453, 1.0)

	func _mark_text(font: Font, line: String, at: Vector2, angle: float, px: int, color: Color, kind: String) -> void:
		var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		draw_set_transform(at, angle, Vector2.ONE)
		var origin := Vector2(-w * 0.5, px * 0.35)
		if kind == "engrave":
			draw_string(font, origin + Vector2(0.6, 0.6), line, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(1, 1, 1, 0.35 * color.a))
		draw_string(font, origin, line, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	## 沿圓弧排字（錶背、戒指內圈）：每個字各自轉向圓心。
	func _arc_text(font: Font, line: String, center: Vector2, radius: float, middle: float, px: int, color: Color, kind: String) -> void:
		var total := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var angle := middle - total / maxf(radius, 1.0) * 0.5
		for i in line.length():
			var ch := line.substr(i, 1)
			var cw := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var a := angle + cw * 0.5 / maxf(radius, 1.0)
			var p := center + Vector2(cos(a), sin(a)) * radius
			_mark_text(font, ch, p, a + PI * 0.5, px, color, kind)
			angle += cw / maxf(radius, 1.0)

	# --- 票與印章 ---

	## 一張紙（票或帳本頁）：紙的質感來自 paper 圖，四角給的是紙在畫面上的位置。
	func _paper(points: PackedVector2Array, tint: Color) -> void:
		var tex := screen.art("paper")
		if tex == null:
			draw_colored_polygon(points, Color(Color("d9cfb8"), tint.a))
			return
		var uvs := PackedVector2Array()
		var box := Rect2(points[0], Vector2.ZERO)
		for p in points:
			box = box.expand(p)
		for p in points:
			uvs.append((p - box.position) / 512.0 + Vector2(0.1, 0.1))
		draw_colored_polygon(points, tint, uvs, tex)

	func _draw_ticket() -> void:
		var s := screen
		var ticket: Variant = s.round_data().get("ticket")
		var c := TICKET_CENTER
		var size := TICKET_SIZE
		var alpha := 1.0
		if s.phase == Phase.ARRIVE:
			alpha = clampf((s.phase_time() - 0.3) / 0.25, 0.0, 1.0)
			c += Vector2(40, -30) * (1.0 - alpha)
		draw_set_transform(c, TICKET_ANGLE, Vector2.ONE)
		var half := size * 0.5
		# 紙：一角折起、下緣撕過的鋸齒；影子落在右下。
		var paper := PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x - 9.0, -half.y), Vector2(half.x, -half.y + 9.0)])
		for i in 9:
			paper.append(Vector2(half.x - float(i) * size.x / 8.0, half.y - (1.5 if i % 2 == 0 else 0.0)))
		var shade := PackedVector2Array()
		for p in paper:
			shade.append(p + Vector2(3, 4))
		draw_colored_polygon(shade, Color(0, 0, 0, 0.4 * alpha))
		_paper(paper, Color(1.0, 0.97, 0.9, alpha))
		draw_colored_polygon(PackedVector2Array([Vector2(half.x - 9.0, -half.y), Vector2(half.x - 9.0, -half.y + 9.0), Vector2(half.x, -half.y + 9.0)]), Color(0.72, 0.66, 0.55, alpha))
		var label_font := Typography.font(&"label")
		var label_size := maxi(7, UiKit.role_size(&"label") - 1)
		var hand := Typography.font(HAND_FONT_ROLE)
		var header := s.t((ticket as Dictionary).get("header")) if ticket is Dictionary else s.text("new_ticket")
		var header_size := label_size
		while header_size > 5 and label_font.get_string_size(header, HORIZONTAL_ALIGNMENT_LEFT, -1, header_size).x > size.x - 14.0:
			header_size -= 1
		draw_string(label_font, Vector2(-half.x + 6.0, -half.y + 12.0), header, HORIZONTAL_ALIGNMENT_LEFT, -1, header_size, Color(INK, 0.8 * alpha))
		draw_line(Vector2(-half.x + 6.0, -half.y + 16.0), Vector2(half.x - 8.0, -half.y + 16.0), Color(INK, 0.4 * alpha), 1.0)
		var y := -half.y + 28.0
		if ticket is Dictionary:
			for line: Dictionary in (ticket as Dictionary).get("lines", []):
				draw_string(label_font, Vector2(-half.x + 6.0, y), s.t(line.get("label")), HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, Color(INK, 0.6 * alpha))
				_hand(hand, s.t(line.get("value")), Vector2(-half.x + 8.0, y + 12.0), 10, Color(INK, 0.92 * alpha), hash(header) + int(y))
				y += 24.0
		else:
			# 新當：還沒寫的空白格線。
			for i in 3:
				draw_line(Vector2(-half.x + 8.0, y + 12.0), Vector2(half.x - 10.0, y + 12.0), Color(INK, 0.25 * alpha), 1.0)
				y += 24.0
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_draw_imprint(c)

	## 手寫：每個字稍微歪一點、上下差一點（用雜湊，不配置物件）。
	func _hand(font: Font, line: String, at: Vector2, px: int, color: Color, jitter: int) -> void:
		var x := at.x
		for i in line.length():
			var ch := line.substr(i, 1)
			var lean := (_hash(jitter + i, 7.0) - 0.5) * 0.16
			var lift := (_hash(jitter + i, 8.0) - 0.5) * 1.6
			var cw := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			draw_string(font, Vector2(x, at.y + lift), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
			x += cw * 0.98 + lean

	func _stamp_progress() -> float:
		var s := screen
		if s.last_choice() != &"taken":
			return -1.0
		if s.phase == Phase.DECIDE:
			return s.phase_time()
		if s.phase == Phase.REACT or s.phase == Phase.LEAVE:
			return 10.0
		return -1.0

	func _draw_imprint(center: Vector2) -> void:
		var p := _stamp_progress()
		if p < STAMP_PRESS:
			return
		var face := Typography.font(&"title")
		var s := screen
		var k := clampf((p - STAMP_PRESS) / 0.06, 0.0, 1.0)
		var alpha := k * (1.0 - clampf(s.phase_time() / LEAVE_SECONDS, 0.0, 1.0) if s.phase == Phase.LEAVE else 1.0)
		draw_set_transform(center + Vector2(12, 20), -0.18, Vector2.ONE)
		draw_arc(Vector2.ZERO, 13.0, 0.0, TAU, 28, Color(STAMP_RED, 0.8 * alpha), 2.0)
		var mark := s.text("stamp_face")
		var w := face.get_string_size(mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string(face, Vector2(-w * 0.5, 5.0), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(STAMP_RED, 0.8 * alpha))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	## 印章：拿起來先在印泥裡沾一下，移到票上蓋下去（壓扁一點），再放回原位。
	func _draw_stamp() -> void:
		var s := screen
		var tex := s.art("stamp")
		var foot := STAMP_FOOT
		var lift := 0.0
		var squash := 1.0
		var p := _stamp_progress()
		var dip := INKPAD_CENTER + Vector2(0, 4)
		var target := TICKET_CENTER + Vector2(12, 34)
		if p >= 0.0 and p < STAMP_SECONDS:
			if p < STAMP_DIP.x:
				var k := _ease(p / STAMP_DIP.x)
				foot = STAMP_FOOT.lerp(dip, k)
				lift = 14.0 * sin(k * PI)
			elif p < STAMP_DIP.y:
				foot = dip
				squash = 1.0 - 0.06 * sin((p - STAMP_DIP.x) / (STAMP_DIP.y - STAMP_DIP.x) * PI)
			elif p < STAMP_PRESS - 0.06:
				var k := _ease((p - STAMP_DIP.y) / (STAMP_PRESS - 0.06 - STAMP_DIP.y))
				foot = dip.lerp(target, k)
				lift = 18.0 * sin(k * PI) + 6.0 * k
			elif p < STAMP_PRESS:
				foot = target
				lift = 6.0 * (1.0 - (p - (STAMP_PRESS - 0.06)) / 0.06)
			elif p < STAMP_PRESS + 0.1:
				foot = target
				squash = 0.9
			else:
				var k := _ease(clampf((p - STAMP_PRESS - 0.1) / (STAMP_SECONDS - STAMP_PRESS - 0.1), 0.0, 1.0))
				foot = target.lerp(STAMP_FOOT, k)
				lift = 16.0 * sin(k * PI)
		var rect := s.stamp_rect()
		var size := Vector2(rect.size.x, rect.size.y * squash)
		# 影子在原位的桌面上，拿起來越高越淡。
		draw_colored_polygon(_ellipse(foot + Vector2(4, 1), Vector2(size.x * 0.55, 4.0)), Color(0, 0, 0, 0.45 / (1.0 + lift * 0.08)))
		if tex == null:
			draw_rect(Rect2(foot - Vector2(size.x * 0.5, size.y + lift), size), Color(0.35, 0.22, 0.14))
			return
		draw_texture_rect(tex, Rect2(foot - Vector2(size.x * 0.5, size.y + lift), size), false)

	func _ellipse(center: Vector2, radii: Vector2) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in 16:
			var a := TAU * float(i) / 16.0
			points.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
		return points

	# --- 選取、細看 ---

	func _draw_selection() -> void:
		var s := screen
		if s.picks().is_empty():
			return
		var pick: Dictionary = s.picks()[s.selection]
		var rect: Rect2 = s.pick_rect(s.selection)
		var pulse := 0.75 + 0.25 * sin(s.elapsed() * 5.0)
		var accent := UiStyle.color(&"accent")
		# 四個角的括號（不畫整個框）。
		var arm := clampf(minf(rect.size.x, rect.size.y) * 0.3, 3.0, 8.0)
		for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
			var dx := arm if corner.x == rect.position.x else -arm
			var dy := arm if corner.y == rect.position.y else -arm
			draw_polyline(PackedVector2Array([corner + Vector2(dx, 0), corner, corner + Vector2(0, dy)]), Color(accent, pulse), 1.5)
		var label := ""
		match int(pick["kind"]):
			Pick.STAMP:
				label = s.text("take")
			Pick.PUSH:
				label = s.text("return")
			_:
				label = s.t((s.parts()[int(pick["part"])] as Dictionary).get("name"))
				if s.has_looked(int(pick["part"])):
					label += " ✓"
		var font := Typography.font(&"label")
		var size := UiKit.role_size(&"label")
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var at := Vector2(clampf(rect.get_center().x - w * 0.5, 8.0, 632.0 - w), rect.position.y - 5.0)
		_shadowed_line(font, at, label, size, accent)
		_draw_loupe_count()

	## 細看次數：放大鏡加數字，放在墊子左上。
	func _draw_loupe_count() -> void:
		var s := screen
		var c := Vector2(98, COUNTER_TOP + 30.0)
		var tint := UiStyle.color(&"ink") if s.looks_left > 0 else UiStyle.color(&"muted")
		draw_arc(c, 6.0, 0.0, TAU, 20, tint, 1.5)
		draw_line(c + Vector2(4.2, 4.2), c + Vector2(9, 9), tint, 2.0)
		var font := Typography.font(&"numeral")
		draw_string(font, c + Vector2(13, 5), "×%d" % s.looks_left, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.role_size(&"numeral"), tint)

	func _draw_zoom(k: float) -> void:
		var s := screen
		var part: int = s.zoom_part()
		if part < 0:
			return
		# 放大鏡從部位的位置推到畫面左半。
		var from: Rect2 = s.part_rect(part)
		var center := from.get_center().lerp(LOUPE_CENTER, k)
		var radius := lerpf(maxf(4.0, minf(from.size.x, from.size.y) * 0.5), LOUPE_RADIUS, k)
		var tex: Texture2D = s.item_texture()
		var src: Rect2 = s.zoom_source(part)
		var tex_size := Vector2(1, 1) if tex == null else Vector2(tex.get_size())
		# 鏡片：圓形多邊形，貼圖座標對到放大的範圍（圖外是透明邊，不會有裁切線）。
		var points := PackedVector2Array()
		var uvs := PackedVector2Array()
		for i in LOUPE_SEGMENTS:
			var a := TAU * float(i) / float(LOUPE_SEGMENTS)
			var unit := Vector2(cos(a), sin(a))
			points.append(center + unit * radius)
			uvs.append((src.get_center() + unit * src.size * 0.5) / tex_size)
		draw_colored_polygon(points, Color(0.07, 0.13, 0.11, 0.97 * k))
		if tex != null:
			draw_colored_polygon(points, Color(1, 1, 1, k), uvs, tex)
		var dst := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
		_draw_marks(Rect2(src.position / tex_size, src.size / tex_size), dst, k)
		# 鏡框：一圈黃銅，左上一道反光。
		draw_arc(center, radius + 3.0, 0.0, TAU, LOUPE_SEGMENTS, Color(0.08, 0.07, 0.05, k), 8.0, true)
		draw_arc(center, radius + 3.0, 0.0, TAU, LOUPE_SEGMENTS, Color(0.62, 0.49, 0.26, k), 3.0, true)
		draw_arc(center, radius + 4.5, PI * 1.1, PI * 1.5, 12, Color(1.0, 0.9, 0.65, 0.6 * k), 1.0, true)
		draw_arc(center, radius - 6.0, PI * 1.05, PI * 1.45, 12, Color(1, 1, 1, 0.22 * k), 2.0, true)
		# 部位名稱在鏡框下緣，凜看到的一句在名稱下面。
		var label := Typography.font(&"label")
		var part_name := s.t((s.parts()[part] as Dictionary).get("name"))
		var name_width := label.get_string_size(part_name, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.role_size(&"label")).x
		_shadowed_line(label, Vector2(center.x - name_width * 0.5, center.y + radius + 16.0), part_name, UiKit.role_size(&"label"), Color(UiStyle.color(&"accent"), k))
		var note: String = s.current_note()
		if note.is_empty():
			return
		var body := Typography.font(&"body")
		var px := UiKit.role_size(&"heading")
		var shown := clampf((s.phase_time() - 0.2) / 0.25, 0.0, 1.0)
		var rows := s.wrap(body, note, px, NOTE_BOX.size.x)
		var line_height := px + 5.0
		var block_width := 0.0
		for row in rows:
			block_width = maxf(block_width, body.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
		var block := AppraisalScreen.note_block(Vector2(block_width, rows.size() * line_height), s.item_rect())
		var y := block.position.y + px
		for row in rows:
			var w := body.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			_shadowed_line(body, Vector2(block.get_center().x - w * 0.5, y), row, px, Color(RIN_TINT, shown))
			y += line_height

	# --- 帳本 ---

	func _draw_ledger() -> void:
		var s := screen
		var box := LEDGER_BOX
		var k := _ease(clampf(s.phase_time() / 0.4, 0.0, 1.0))
		draw_set_transform(box.get_center() + Vector2(0, (1.0 - k) * 30.0), -0.025, Vector2.ONE)
		var half := box.size * 0.5
		# 攤開的兩頁：中間的書脊稍微凹下去。
		var left := PackedVector2Array([Vector2(-half.x, -half.y + 6), Vector2(-4, -half.y), Vector2(-4, half.y), Vector2(-half.x, half.y - 4)])
		var right := PackedVector2Array([Vector2(4, -half.y), Vector2(half.x, -half.y + 6), Vector2(half.x, half.y - 4), Vector2(4, half.y)])
		draw_colored_polygon(PackedVector2Array([Vector2(-half.x + 6, -half.y + 12), Vector2(half.x + 6, -half.y + 12), Vector2(half.x + 6, half.y + 8), Vector2(-half.x + 6, half.y + 8)]), Color(0, 0, 0, 0.45 * k))
		# 皮面封面比紙大一圈，下緣露出幾層紙邊。
		draw_colored_polygon(PackedVector2Array([Vector2(-half.x - 9, -half.y + 2), Vector2(0, -half.y - 7), Vector2(half.x + 9, -half.y + 2),
				Vector2(half.x + 9, half.y + 7), Vector2(0, half.y + 9), Vector2(-half.x - 9, half.y + 7)]), Color(LEATHER, k))
		for layer in 3:
			var drop := 2.0 + float(layer) * 1.6
			var edge := Color(0.66, 0.6, 0.5).darkened(0.15 * float(layer + 1))
			draw_line(Vector2(-half.x + 2, half.y - 4 + drop), Vector2(-4, half.y + drop), Color(edge, k), 1.0)
			draw_line(Vector2(4, half.y + drop), Vector2(half.x - 2, half.y - 4 + drop), Color(edge, k), 1.0)
		_paper(left, Color(0.86, 0.82, 0.74, k))
		_paper(right, Color(1.0, 0.97, 0.9, k))
		draw_line(Vector2(0, -half.y), Vector2(0, half.y), Color(0, 0, 0, 0.35 * k), 3.0)
		# 書脊旁的陰影與夾在中間的書籤帶。
		draw_polygon(PackedVector2Array([Vector2(-4, -half.y), Vector2(-26, -half.y + 2), Vector2(-26, half.y - 1), Vector2(-4, half.y)]),
				PackedColorArray([Color(0, 0, 0, 0.22 * k), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.22 * k)]))
		draw_polygon(PackedVector2Array([Vector2(4, -half.y), Vector2(20, -half.y + 2), Vector2(20, half.y - 1), Vector2(4, half.y)]),
				PackedColorArray([Color(0, 0, 0, 0.14 * k), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.14 * k)]))
		draw_colored_polygon(PackedVector2Array([Vector2(6, -half.y - 4), Vector2(13, -half.y - 4), Vector2(15, half.y + 16), Vector2(10, half.y + 11), Vector2(5, half.y + 16)]), Color(RIBBON, k))
		var hand := Typography.font(HAND_FONT_ROLE)
		# 左頁：之前幾天的帳，淡淡的寫過的字跡。
		for i in 9:
			var y := -half.y + 28.0 + float(i) * 22.0
			draw_line(Vector2(-half.x + 14, y + 4), Vector2(-12, y + 4), Color(INK, 0.15 * k), 1.0)
			var length := 60.0 + 90.0 * _hash(i, 9.0)
			for j in int(length / 7.0):
				var x := -half.x + 18.0 + float(j) * 7.0
				draw_line(Vector2(x, y - 1.0 + _hash(i * 31 + j, 3.0) * 2.0), Vector2(x + 4.0, y - 3.0 + _hash(i * 17 + j, 4.0) * 3.0), Color(INK, 0.2 * k), 1.0)
		# 右頁：今早的三行，一行一行寫上去。
		var label := Typography.font(&"label")
		draw_string(label, Vector2(18, -half.y + 22), s.text("ledger"), HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.role_size(&"label"), Color(INK, 0.7 * k))
		for i in s.ledger_lines.size():
			var y := -half.y + 52.0 + float(i) * 34.0
			draw_line(Vector2(14, y + 6), Vector2(half.x - 14, y + 6), Color(INK, 0.18 * k), 1.0)
			var appear := clampf((s.phase_time() - 0.35 - float(i) * LEDGER_LINE_SECONDS) / 0.35, 0.0, 1.0)
			if appear <= 0.0:
				continue
			var line: String = s.ledger_lines[i]
			var shown := line.substr(0, int(ceil(float(line.length()) * appear)))
			# 長的那一行（英文）縮小字級塞進頁面，不跑出紙外。
			var px := 12
			while px > 8 and hand.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > half.x - 36.0:
				px -= 1
			_hand(hand, shown, Vector2(20, y), px, Color(INK, 0.9 * k), i * 97)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	static func _ease(x: float) -> float:
		return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)
