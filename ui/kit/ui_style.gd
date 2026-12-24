class_name UiStyle
extends RefCounted
## 介面的設計語言（NE-592，design/22-living-scenes/UI_SYSTEM.md）：螢幕綠的字、紅紫漸層的選取（NE-611）、沒有框、層級靠字的大小。資料在 data/ui/ui_style.json。
## 檔案缺或欄位錯時記錄「檔案 位置：原因」並用下面的內建預設，遊戲照常運作。
## 全部介面共用的三種底也在這裡：暗暈（shade，壓在遊戲畫面上的字後面）、反白塊（block，選到的那一列與按鍵）、細線（line_box，分隔）。

const PATH := "res://data/ui/ui_style.json"

const DEFAULTS := {
	"colors": {
		"ink": "eafff2", "muted": "94b8a4", "accent": "a8ffc8", "danger": "ff3a2f", "panel": "04140b", "line": "5f9477",
		"on": "04140b", "data": "eafff2", "glow_a": "a8ffc8", "glow_b": "a8ffc8", "glow_c": "a8ffc8", "spark": "eafff2", "trace": "5f9477",
	},
	"shade": {"alpha": 0.78, "feather": 14.0, "menu": 0.92},
	"keycap": {"pad_x": 3.0, "pad_y": 0.0},
	"layout": {"margin": 12.0},
	"type": {"strong_embolden": 0.4, "inverse_embolden": 0.65},
	"scan": {"dark": 0.16},
	"motion": {"snap": 0.08, "enter": 0.12, "move": 0.18, "emphasis": 0.3, "exit": 0.16, "stagger": 0.04},
	"fx": {
		"on": 0.0, "lift": 0.12, "flow": 0.05, "open": 0.22, "slide": 0.1, "reveal": 0.13, "scramble": 0.26, "roll": 0.34, "pulse": 0.34,
		"chroma": 0.0, "brackets": 0.0, "haze": 0.0, "trace": 0.0, "band_every": 9.0, "band": 0.0, "bob": 2.0, "sheen_every": 4.5,
	},
}
## 開發時換一套樣式來看：--ui-look=<looks 裡的名稱>。
const LOOK_ARG := "--ui-look="
const SCAN_SHADER := preload("res://ui/kit/scan_lines.gdshader")
## 暗暈貼圖的邊長與柔邊寬度（貼圖像素）。
const SHADE_PX := 48
const SHADE_EDGE := 20

static var _data: Dictionary = {}
static var _colors: Dictionary = {}
static var _strong: FontVariation
static var _inverse: FontVariation
static var _shade_texture: ImageTexture
static var _shade: StyleBoxTexture
static var _scan: ShaderMaterial
static var _title: ShaderMaterial
## 測試用：指定一套樣式（空字串＝照檔案）。
static var _look_override := ""


## 測試用：換一份樣式（傳空字典回到檔案）。
static func override(data: Dictionary) -> void:
	_data = _validated(data, str(data.get("_origin", "override"))) if not data.is_empty() else {}
	_look_override = ""
	_colors.clear()
	_scan = null
	_title = null
	_shade = null
	UiKit.forget_style()


## 測試用：換成檔案裡的某一套樣式（空字串回到檔案指定的那套）。共用的主題與材質一起重建；已經開著的畫面不會變。
static func override_look(look: String) -> void:
	override({})
	_look_override = look


## 色彩角色：ink、muted、accent、danger、panel、line；on（選取列上的字）、data（數據）、glow_a～c（漸層）、spark（電弧與亮線）、trace（背景走線）。
static func color(role: StringName) -> Color:
	if _colors.is_empty():
		var section: Dictionary = _style()["colors"]
		for key: String in section:
			_colors[StringName(key)] = Color(str(section[key]))
	return _colors.get(role, Color.MAGENTA)


static func value(section: String, key: String) -> float:
	return float(_style()[section][key])


## 小標籤用的粗體（選單項目、完整的句子）：內文字加粗，跟著語言與字體樣式換；像素字不加粗，才不會糊。大字與短名稱用 PixelText。
static func strong_font() -> Font:
	if _strong == null:
		_strong = FontVariation.new()
	return _embolden(_strong, "strong_embolden")


## 反白塊裡的內文字：細的深色字落在亮底上會被亮部吃掉、看起來像淺色字，所以再粗一級。
static func inverse_font() -> Font:
	if _inverse == null:
		_inverse = FontVariation.new()
	return _embolden(_inverse, "inverse_embolden")


## 反白時換成加粗的內文字，離開時換回；自己指定過字型的（像素字）不動。
static func invert_font(control: Control, on: bool) -> void:
	if not on:
		if control.has_theme_font_override(&"font") and control.get_theme_font(&"font") == _inverse:
			control.remove_theme_font_override(&"font")
	elif not control.has_theme_font_override(&"font"):
		control.add_theme_font_override(&"font", inverse_font())


static func _embolden(target: FontVariation, amount: String) -> FontVariation:
	var base := (UiKit.font() as FontVariation).base_font  # 直接用同一個字檔：隔一層會少掉備用字型，行高跟著變矮
	if target.base_font != base:
		target.base_font = base
	target.variation_embolden = 0.0 if UiKit.font_style() == "pixel" else value("type", amount)
	return target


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


# ---------------------------------------------------------------------------
# 三種底：暗暈、反白塊、細線
# ---------------------------------------------------------------------------

## 暗暈：字後面一片往外淡掉的深色，沒有邊也沒有角。strength 是中間的不透明度（小於 0 用規範值）。
static func shade_box(strength := -1.0, padding := Vector4(6, 3, 6, 3)) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = _soft_texture()
	box.set_texture_margin_all(SHADE_EDGE)
	box.set_expand_margin_all(value("shade", "feather"))
	box.modulate_color = Color(color(&"panel").darkened(0.5), value("shade", "alpha") if strength < 0.0 else strength)
	return _pad(box, padding) as StyleBoxTexture


## 自繪元件用：在 rect 後面畫一片暗暈。
static func shade(canvas: CanvasItem, rect: Rect2, alpha := 1.0) -> void:
	if alpha <= 0.0 or not rect.has_area():
		return
	if _shade == null:
		_shade = shade_box()
	_shade.modulate_color.a = value("shade", "alpha") * alpha
	_shade.draw(canvas.get_canvas_item(), rect)


## 選到的那一列的底：舊螢幕綠是一整塊；有漸層的樣式是三色漸層。字用 on 色。
static func select_box(padding := Vector4(3, 0, 3, 0)) -> StyleBox:
	if value("fx", "on") <= 0.0:
		return block(color(&"accent"), padding)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray([color(&"glow_a"), color(&"glow_b"), color(&"glow_c")])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.height = 1
	var box := StyleBoxTexture.new()
	box.texture = texture
	return _pad(box, padding)


## 反白塊：按鍵、講者名字。字用 panel 色。
static func block(fill: Color, padding := Vector4(3, 0, 3, 0)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	return _pad(box, padding) as StyleBoxFlat


## 分隔：只有一條細線（預設在上緣）。
static func line_box(padding := Vector4(0, 0, 0, 0), side := SIDE_TOP, strength := 0.6) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.set_border_width(side, 1)
	box.border_color = Color(color(&"line"), strength)
	return _pad(box, padding) as StyleBoxFlat


static func empty_box(padding := Vector4(0, 0, 0, 0)) -> StyleBoxEmpty:
	return _pad(StyleBoxEmpty.new(), padding) as StyleBoxEmpty


static func _pad(box: StyleBox, padding: Vector4) -> StyleBox:
	box.content_margin_left = padding.x
	box.content_margin_top = padding.y
	box.content_margin_right = padding.z
	box.content_margin_bottom = padding.w
	return box


## 中間不透明、四周平滑淡到 0 的一張小圖，九宮格拉伸後柔邊寬度不變。
static func _soft_texture() -> ImageTexture:
	if _shade_texture == null:
		var image := Image.create(SHADE_PX, SHADE_PX, false, Image.FORMAT_RGBA8)
		for y in SHADE_PX:
			for x in SHADE_PX:
				var edge := Vector2(maxf(0.0, SHADE_EDGE - minf(x, SHADE_PX - 1 - x)), maxf(0.0, SHADE_EDGE - minf(y, SHADE_PX - 1 - y)))
				image.set_pixel(x, y, Color(1, 1, 1, smoothstep(1.0, 0.0, edge.length() / SHADE_EDGE)))
		_shade_texture = ImageTexture.create_from_image(image)
	return _shade_texture


## 舊螢幕的掃描線：掛在介面的字上（只有字的像素會變暗一點，不蓋遊戲畫面、不讀畫面、不用重畫）。
static func scan_material() -> ShaderMaterial:
	if _scan == null:
		_scan = ShaderMaterial.new()
		_scan.shader = SCAN_SHADER
		_scan.set_shader_parameter(&"dark", value("scan", "dark"))
	return _scan


## 標題的材質：掃描線加上流動的漸層；沒有漸層的樣式就是一般的掃描線。
static func title_material() -> ShaderMaterial:
	if value("fx", "on") <= 0.0:
		return scan_material()
	if _title == null:
		_title = scan_material().duplicate()
		apply_glow(_title)
		_title.set_shader_parameter(&"gradient", 1.0)
	return _title


## 把漸層的三個顏色與流速交給著色器（ui_glow.gdshaderinc）。
static func apply_glow(material: ShaderMaterial) -> void:
	for role: StringName in [&"glow_a", &"glow_b", &"glow_c", &"spark"]:
		material.set_shader_parameter(role, color(role))
	material.set_shader_parameter(&"lift", value("fx", "lift"))
	material.set_shader_parameter(&"flow", value("fx", "flow") if UiFx.flowing() else 0.0)


static func _style() -> Dictionary:
	if _data.is_empty():
		var text := FileAccess.get_file_as_string(PATH)
		var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
		if not parsed is Dictionary:
			push_error("[UiStyle] %s：讀不到或不是 JSON 物件，使用內建預設。" % PATH)
			parsed = {}
		_data = _validated(parsed, PATH)
		var look := _look_override if not _look_override.is_empty() else str((parsed as Dictionary).get("look", ""))
		if OS.is_debug_build() and _look_override.is_empty():
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with(LOOK_ARG):
					look = arg.trim_prefix(LOOK_ARG)
		if not look.is_empty():
			var looks: Variant = (parsed as Dictionary).get("looks")
			if looks is Dictionary and (looks as Dictionary).get(look) is Dictionary:
				_data = _validated(looks[look], "%s looks.%s" % [PATH, look], _data)
			else:
				push_error("[UiStyle] %s look：沒有「%s」這套樣式，使用舊螢幕綠。" % [PATH, look])
	return _data


static func _validated(source: Dictionary, origin: String, base: Dictionary = DEFAULTS) -> Dictionary:
	var out: Dictionary = base.duplicate(true)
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
