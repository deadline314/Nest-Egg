class_name UiStyle
extends RefCounted
## 介面的設計語言（NE-511，design/22-living-scenes/UI_SYSTEM.md）：色彩角色、框線、按鍵帽、版面與動態，資料在 data/ui/ui_style.json。
## 檔案缺或欄位錯時記錄「檔案 位置：原因」並用下面的內建預設，遊戲照常運作。
## 也提供全遊戲共用的全像儀表框（panel）與進場掃描（reveal），HUD、通知、對話、選單共用同一套畫法。

const PATH := "res://data/ui/ui_style.json"

const DEFAULTS := {
	"colors": {
		"ink": "e8f4f8", "muted": "8aa0ad", "accent": "35e0ff", "objective": "f5c84b",
		"danger": "ff2e88", "panel": "070b10", "line": "3c4c59",
	},
	"frame": {"cut": 6.0, "panel_alpha": 0.86, "panel_depth": 0.45, "line_fade": 0.85, "tick": 4.0},
	"keycap": {"fill": "16222b", "edge": "6c8997", "cut": 3.0, "pad_x": 3.0, "pad_y": 1.0},
	"layout": {"margin": 12.0},
	"type": {"strong_embolden": 0.4, "heavy_embolden": 0.0, "heavy_embolden_latin": 0.0, "heavy_condense": 1.0},
	"motion": {"snap": 0.08, "enter": 0.12, "move": 0.18, "emphasis": 0.3, "exit": 0.16, "stagger": 0.04, "overshoot": 1.2, "glitch_px": 2.0},
}

static var _data: Dictionary = {}
static var _colors: Dictionary = {}
static var _heavy_sized: Dictionary = {}
static var _heavy: Dictionary = {}
static var _strong: FontVariation


## 測試用：換一份樣式（傳空字典回到檔案）。
static func override(data: Dictionary) -> void:
	_data = _validated(data, str(data.get("_origin", "override"))) if not data.is_empty() else {}
	_colors.clear()


## 色彩角色：ink、muted、accent、objective、danger、panel、line。
static func color(role: StringName) -> Color:
	if _colors.is_empty():
		var section: Dictionary = _style()["colors"]
		for key: String in section:
			_colors[StringName(key)] = Color(str(section[key]))
	return _colors.get(role, Color.MAGENTA)


static func value(section: String, key: String) -> float:
	return float(_style()[section][key])


## 大字用的顯示字：latin＝true 用方角字（英數、大數字），否則用招牌字（含中日文）。
## 招牌字筆畫密，16 px 以下會糊；小標籤用 strong_font（UiKit.heavy 會依字級自己挑）。
static func heavy_font(latin := false) -> Font:
	var font: FontVariation = _heavy.get(latin)
	if font == null:
		font = FontVariation.new()
		font.base_font = UiKit.special_font(&"display" if latin else &"title")
		font.variation_embolden = value("type", "heavy_embolden_latin") if latin else value("type", "heavy_embolden")
		font.variation_transform = Transform2D(Vector2(value("type", "heavy_condense"), 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
		_heavy[latin] = font
	return font


## 小標籤用的粗體（選單項目、標題帶、講者名）：內文字加粗，跟著語言與字體樣式換；像素字不加粗，才不會糊。
static func strong_font() -> Font:
	if _strong == null:
		_strong = FontVariation.new()
		_strong.base_font = UiKit.font()
	_strong.variation_embolden = 0.0 if UiKit.font_style() == "pixel" else value("type", "strong_embolden")
	return _strong


## 大字用的粗窄體：窄化只縮字形、不縮字寬，字越大字縫越寬；依字級把字距收回來（size 是實際畫面字級）。
static func heavy_font_at(size: int, latin := false) -> Font:
	var key := "%s:%d" % [latin, size]
	var font: FontVariation = _heavy_sized.get(key)
	if font == null:
		font = (heavy_font(latin) as FontVariation).duplicate() as FontVariation
		font.spacing_glyph = -roundi(size * (1.0 - float(value("type", "heavy_condense"))) * (0.25 if latin else 0.5))
		_heavy_sized[key] = font
	return font


## 動態的長度（snap、enter、move、emphasis、exit、stagger）。
static func duration(name: String) -> float:
	return value("motion", name)


## 一排 count 個項目依序進場的間隔：規範的 stagger；項目多時縮短，讓最後一個也在 emphasis 內到位。
static func stagger_step(count: int) -> float:
	return minf(duration("stagger"), (duration("emphasis") - duration("move")) / maxf(count - 1, 1.0))


## 套上規範的曲線：out（進場、移動）、in（退場）、settle（確認彈回、新項目出現）。
## PropertyTweener 與 MethodTweener 都可以（兩者都有 set_trans／set_ease，但沒有共同的型別）。
static func ease_tween(tweener: Variant, curve: StringName) -> Variant:
	match curve:
		&"in":
			return tweener.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		&"settle":
			return tweener.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return tweener.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


static func keycap_color(key: String) -> Color:
	return Color(str(_style()["keycap"][key]))


# ---------------------------------------------------------------------------
# 全像儀表框
# ---------------------------------------------------------------------------

## 畫一塊資訊的框：右上與左下 45 度切角、底色由上往下漸深、框線往右下淡出、左緣一條角色色的重點邊；
## selected 時四角加 L 形角標。alpha 是整塊的透明度（淡入淡出用）。open 0～1 是進場掃描拉開的程度。
static func panel(canvas: CanvasItem, rect: Rect2, role: StringName = &"accent", alpha := 1.0, selected := false, open := 1.0) -> void:
	if alpha <= 0.0 or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var shown := rect
	shown.size.x = maxf(1.0, rect.size.x * clampf(open, 0.0, 1.0))
	var cut := minf(value("frame", "cut"), minf(shown.size.x, shown.size.y) * 0.4)
	var points := _chamfer(shown, cut)
	var body := color(&"panel")
	var top := Color(body.lightened(0.04), value("frame", "panel_alpha") * alpha)
	var bottom := Color(body.darkened(value("frame", "panel_depth")), value("frame", "panel_alpha") * alpha)
	var fills := PackedColorArray()
	for p in points:
		fills.append(top.lerp(bottom, (p.y - shown.position.y) / maxf(1.0, shown.size.y)))
	canvas.draw_polygon(points, fills)
	var line := color(&"line")
	var fade := value("frame", "line_fade")
	var edges := PackedColorArray()
	var diagonal := shown.size.length()
	for p in points:
		var far := (p - shown.position).length() / maxf(1.0, diagonal)
		edges.append(Color(line, alpha * (1.0 - fade * far)))
	var closed := points.duplicate()
	closed.append(points[0])
	edges.append(edges[0])
	canvas.draw_polyline_colors(closed, edges, 1.0)
	var accent := color(role)
	canvas.draw_line(shown.position + Vector2(0.5, 0.0), Vector2(shown.position.x + 0.5, shown.end.y - cut), Color(accent, alpha * 0.9), 1.0)
	if open < 1.0:
		# 掃描線：拉開時最前緣的一條亮線。
		canvas.draw_line(Vector2(shown.end.x, shown.position.y), Vector2(shown.end.x, shown.end.y), Color(accent, alpha), 1.0)
	if selected:
		ticks(canvas, shown.grow(2.0), accent, alpha)


## 四角的 L 形角標（選取、焦點）。
static func ticks(canvas: CanvasItem, rect: Rect2, tint: Color, alpha := 1.0) -> void:
	var t := value("frame", "tick")
	var c := Color(tint, tint.a * alpha)
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var sx := 1.0 if corner.x <= rect.get_center().x else -1.0
		var sy := 1.0 if corner.y <= rect.get_center().y else -1.0
		canvas.draw_line(corner, corner + Vector2(t * sx, 0), c, 1.0)
		canvas.draw_line(corner, corner + Vector2(0, t * sy), c, 1.0)


## 進場掃描：經過 elapsed 秒時拉開的程度（0～1）；減少動態時直接 1。
static func reveal(elapsed: float) -> float:
	if Settings.get_reduce_ui_motion():
		return 1.0
	return clampf(elapsed / maxf(0.01, value("motion", "enter")), 0.0, 1.0)


## 進場時的水平錯位（故障）：拉開的前一半偶數格往右錯幾個像素，之後歸零；減少動態或減少閃光時不錯位。
static func glitch_offset(elapsed: float) -> float:
	if Settings.get_reduce_ui_motion() or Settings.get_reduce_flashes():
		return 0.0
	var enter := value("motion", "enter")
	if elapsed >= enter * 0.5:
		return 0.0
	return value("motion", "glitch_px") * (1.0 if int(elapsed * 60.0) % 2 == 0 else -0.5)


## 右上與左下切角的多邊形（順時針）。
static func _chamfer(rect: Rect2, cut: float) -> PackedVector2Array:
	return PackedVector2Array([
		rect.position,
		Vector2(rect.end.x - cut, rect.position.y),
		Vector2(rect.end.x, rect.position.y + cut),
		rect.end,
		Vector2(rect.position.x + cut, rect.end.y),
		Vector2(rect.position.x, rect.end.y - cut),
	])


static func _style() -> Dictionary:
	if _data.is_empty():
		var text := FileAccess.get_file_as_string(PATH)
		var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
		if not parsed is Dictionary:
			push_error("[UiStyle] %s：讀不到或不是 JSON 物件，使用內建預設。" % PATH)
			parsed = {}
		_data = _validated(parsed, PATH)
	return _data


static func _validated(source: Dictionary, origin: String) -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate(true)
	for section: String in out:
		var given: Variant = source.get(section, {})
		if not given is Dictionary:
			push_error("[UiStyle] %s %s：必須是物件。" % [origin, section])
			continue
		for key: String in out[section]:
			if not (given as Dictionary).has(key):
				continue
			var v: Variant = given[key]
			var fallback: Variant = out[section][key]
			if fallback is String:
				if v is String and Color.html_is_valid(v):
					out[section][key] = v
				else:
					push_error("[UiStyle] %s %s.%s：%s 不是色碼，使用預設 %s。" % [origin, section, key, str(v), fallback])
			elif (v is float or v is int) and float(v) >= 0.0:
				out[section][key] = float(v)
			else:
				push_error("[UiStyle] %s %s.%s：必須是不小於 0 的數字，使用預設 %s。" % [origin, section, key, str(fallback)])
	return out
