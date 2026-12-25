class_name UiKit
extends RefCounted
## UI 共用工具：主題、字型、常用控制項。所有畫面共用同一份主題，確保風格一致且只建立一次。
## Tooltip 原則：一句話講重點（做什麼／怎麼用），不寫廢話。

## 平滑樣式依遊戲語言使用繁中或日文內文字型；像素樣式沿用 Cubic 11。
const FONT_STYLES := {
	"smooth": {"path": "res://art/fonts/NestEggTextTC-Regular.otf", "pixel": false},
	"pixel": {"path": "res://art/fonts/Cubic_11.ttf", "pixel": true},
}
const DEFAULT_FONT_STYLE := "smooth"
const JAPANESE_BODY_PATH := "res://art/fonts/NestEggTextJP-Regular.otf"
const BODY_FALLBACK_PATH := "res://art/fonts/NotoSansTC-Regular-subset.ttf"
## 像素字檔（PixelText 與「像素」內文樣式共用）。
const FONT_PATH := "res://art/fonts/Cubic_11.ttf"
## 系統備援字型（專案字體載入失敗，或遇到字體沒有的字時使用）。
const FONT_NAMES: Array[String] = [
	"Noto Sans CJK TC", "Noto Sans TC", "Microsoft JhengHei", "PingFang TC", "Heiti TC",
	"Source Han Sans TC", "Noto Sans CJK JP", "sans-serif",
]
## 內文與標題的設計字級；像素字實際用的字級由 PixelText 換算。新增畫面只從這三個挑。
const FS_BODY := 11
const FS_TITLE := 22
## 整頁畫面標題的字級（screen_title）。
const SCREEN_TITLE_SIZE := 36
const FS_DISPLAY := 33
const SENTENCE_ENDS := "。！？.!?"
## 中日文可以換行的標點。
const PHRASE_ENDS := "，。、；：！？」』）　"
## 句尾要黏在一起的字數（含句號）、零寬的不可斷行字元、中日文字與全形標點的起點。
const TAIL_CHARS := 5
const WORD_JOINER := "\u2060"
const CJK_START := 0x2E80
const BASE_FONT_SIZE := FS_BODY
## 版面角色（NE-422）：字體、字級與字距來自共用的字體階層 Typography（data/ui/typography.json）。
## 說明小字（地點、計數）用 9、段落標題用 14。
const FS_CAPTION := 9
const FS_HEADING := 14
const ROLE_META := &"ui_text_role"
const TEXT_GROUP := &"ui_scalable_text"
const TEXT_SIZE_META := &"ui_base_font_size"

static var _theme: Theme
## 工具與測試用：不為空時強制用這個樣式（不讀也不寫設定檔，截圖比較字型時不會把使用者的設定改掉）。
static var style_override := ""
## 工具用（NE-555 換字型比較）：有填的字型改用這個字檔，可以是專案外的絕對路徑。
## 鍵是 "zh"（繁中與英文內文）或 "ja"（日文內文）。
static var face_override: Dictionary[String, String] = {}
## 公開的字型是一層 FontVariation：切換樣式時只換它的 base_font，所有已經拿著它的控制項、繪圖節點立刻跟著換。
static var _font: FontVariation
static var _font_language := "zh"
static var _system_fallback: SystemFont
# TextServer can still draw glyphs from the previous face after a live switch.
# Retain the configured faces and fallback chains for the finite set of styles and roles.
static var _body_fonts: Dictionary[String, Font] = {}
static var _bundled_fallback: FontFile


static func font() -> Font:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = _load_font(font_style())
	return _font


## 像素字的字檔（PixelText 用）；載入失敗時退回內文字型。
static func pixel_face() -> Font:
	return _load_font("pixel")


static func set_font_language(language: String) -> void:
	var selected := "ja" if language == "ja" else "zh"
	if _font_language == selected:
		return
	_font_language = selected
	if _font != null and font_style() == DEFAULT_FONT_STYLE:
		apply_font_style()


## 目前的字型樣式（設定裡沒有或寫錯時用預設）。
static func font_style() -> String:
	if not style_override.is_empty() and FONT_STYLES.has(style_override):
		return style_override
	var style: String = Settings.get_ui_font()
	return style if FONT_STYLES.has(style) else DEFAULT_FONT_STYLE


## 套用設定裡的字型樣式（設定畫面切換時呼叫）。
static func apply_font_style() -> void:
	font()
	_font.base_font = _load_font(font_style())
	UiStyle.strong_font()  # 像素字不加粗
	UiStyle.inverse_font()
	# 像素樣式的字級要取銳利的倍數。
	apply_text_scale()


static func _system_font() -> SystemFont:
	if _system_fallback == null:
		_system_fallback = SystemFont.new()
		_system_fallback.font_names = PackedStringArray(FONT_NAMES)
		_system_fallback.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return _system_fallback


## 新字型缺字時先找同包的備援，最後才用系統字型。
static func _load_font(style: String) -> Font:
	var entry: Dictionary = FONT_STYLES.get(style, FONT_STYLES[DEFAULT_FONT_STYLE])
	var pixel: bool = entry["pixel"]
	var path: String = JAPANESE_BODY_PATH if not pixel and _font_language == "ja" else entry["path"]
	if not pixel:
		path = face_override.get("ja" if _font_language == "ja" else "zh", path)
	if _body_fonts.has(path):
		return _body_fonts[path]
	var fallback: Font = _system_font() if pixel else _smooth_fallback()
	var face := _load_project_font(path, pixel)
	if face == null:
		push_warning("UiKit: 介面字型載入失敗（%s），使用備援字型。" % path)
		return fallback
	if face != fallback:  # 內文就是備援字檔本身時（換字型比較會用到），沿用它自己的系統字型備援
		face.fallbacks = [fallback]
	_body_fonts[path] = face
	return face


static func _smooth_fallback() -> Font:
	if _bundled_fallback == null:
		_bundled_fallback = _load_project_font(BODY_FALLBACK_PATH, false)
		if _bundled_fallback == null:
			return _system_font()
		_bundled_fallback.fallbacks = [_system_font()]
	return _bundled_fallback


static func _load_project_font(path: String, pixel: bool) -> FontFile:
	var loaded: Variant = load(path) if ResourceLoader.exists(path) else null
	var font_file := loaded as FontFile
	if font_file == null:
		# 尚未匯入（例如新 clone 沒開過編輯器）時，直接讀檔案。
		var bytes := FileAccess.get_file_as_bytes(path)
		if bytes.is_empty():
			return null
		font_file = FontFile.new()
		font_file.data = bytes
	# 像素字只有關掉抗鋸齒與次像素定位才銳利；平滑字用灰階抗鋸齒與輕度微調。
	font_file.antialiasing = TextServer.FONT_ANTIALIASING_NONE if pixel else TextServer.FONT_ANTIALIASING_GRAY
	font_file.hinting = TextServer.HINTING_NONE if pixel else TextServer.HINTING_LIGHT
	font_file.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED if pixel else TextServer.SUBPIXEL_POSITIONING_AUTO
	font_file.allow_system_fallback = true
	return font_file


## 任何字級對應到最近的設計字級（<=16 內文、<=27 標題、其餘大標）。
static func snap_size(size: int) -> int:
	if size <= 16:
		return FS_BODY
	if size <= 27:
		return FS_TITLE
	return FS_DISPLAY


static func theme() -> Theme:
	if _theme == null:
		_theme = UiTheme.build(font(), scaled_size(BASE_FONT_SIZE))
	return _theme


## 換了樣式：依樣式建好的主題、底盒與背景下次要用時重建。
static func forget_style() -> void:
	_theme = null
	FlatStyle.forget()
	UiFx.forget()
	SceneBackdrop.forget()


static func scaled_size(base: int) -> int:
	if FONT_STYLES[font_style()]["pixel"]:
		return PixelText.size_at(base)
	return maxi(1, roundi(float(base) * Settings.get_ui_text_scale()))


## 版面角色目前的實際字級（依字體樣式與文字大小設定）；未知角色用內文字級。
static func role_size(role: StringName) -> int:
	var base := Typography.base_size(role)
	return PixelText.size_at(base) if Typography.face(role) == &"pixel" else scaled_size(base)


static func caption_size() -> int:
	return role_size(&"caption")


## 僅在設定改變時更新；群組不持有節點，關閉頁面不留下參照。
static func apply_text_scale() -> void:
	if _theme != null:
		_theme.default_font_size = scaled_size(BASE_FONT_SIZE)
		_theme.set_font_size(&"font_size", &"TooltipLabel", scaled_size(BASE_FONT_SIZE))
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for node in tree.get_nodes_in_group(TEXT_GROUP):
		_refit_text(node)


## 依這個節點登記的方式（像素字、版面角色、一般字級）重設字級；自繪的節點只要重畫。
static func _refit_text(node: Node) -> void:
	if node.has_meta(PixelText.META):
		PixelText.refit(node)
	elif node is Control and node.has_meta(ROLE_META):
		(node as Control).add_theme_font_size_override(&"font_size", role_size(node.get_meta(ROLE_META)))
	elif node is Label and node.has_meta(TEXT_SIZE_META):
		(node as Label).add_theme_font_size_override(&"font_size", scaled_size(int(node.get_meta(TEXT_SIZE_META))))
	elif node is CanvasItem:
		(node as CanvasItem).queue_redraw()


static func cinematic_skip_hint(language: String, action: StringName = &"ui_cancel", exits := false) -> String:
	var copy := {"zh": "離開", "ja": "やめる", "en": "Leave"} if exits else {"zh": "跳過", "ja": "スキップ", "en": "Skip"}
	return InputBindings.format("{%s} %s" % [action, copy.get(language, copy["zh"])])


static func label(text: String, size := BASE_FONT_SIZE, color := UiStyle.color(&"ink"),
		align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.set_meta(TEXT_SIZE_META, snap_size(size))
	l.add_theme_font_size_override(&"font_size", scaled_size(snap_size(size)))
	l.tree_entered.connect(func() -> void:
		l.add_to_group(TEXT_GROUP)
		_refit_text(l))
	l.add_theme_color_override(&"font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 說明小字標籤：地點、計數、分類標題與按鍵提示這類次要資訊，讓內文與標題拉開層級。
static func caption(text: String, color := UiStyle.color(&"muted"), align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	return _role_label(text, &"caption", color, align)


## 這一頁叫什麼（暫停、設定、圖鑑、商店）：左上角一行小字，內容才是主角（NE-639）。
static func page_name(text: String) -> Label:
	return pixel(text, 12, UiStyle.color(&"muted"))


## 倒下、結算的標題：像素大字，那一句就是這一頁的內容。危險畫面才換顏色。
static func screen_title(text: String, tint := Color.TRANSPARENT, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var title := pixel(text, SCREEN_TITLE_SIZE, UiStyle.color(&"accent") if tint.a <= 0.0 else tint, align)
	if tint.a <= 0.0:
		title.material = UiStyle.title_material()
	return title


## 像素字的標籤：大數字、分類名稱、按鍵、人名、武器代號。缺字時整串改用內文粗體。
static func pixel(text: String, size := BASE_FONT_SIZE, tint := Color.TRANSPARENT, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.material = UiStyle.scan_material()
	l.add_theme_color_override(&"font_color", UiStyle.color(&"ink") if tint.a <= 0.0 else tint)
	PixelText.bind(l, size)
	return l


## 卡片與對話框的標題：短名稱用像素字，完整的句子用內文粗體。
static func heavy(l: Label) -> Label:
	if is_sentence(l.text):
		l.add_theme_font_override(&"font", UiStyle.strong_font())
	else:
		PixelText.bind(l, Typography.base_size(l.get_meta(ROLE_META)) if l.has_meta(ROLE_META) else l.get_meta(TEXT_SIZE_META, BASE_FONT_SIZE))
	return l


static func is_sentence(text: String) -> bool:
	return not text.is_empty() and SENTENCE_ENDS.contains(text[-1])


## 不讓句尾一兩個字自己掉到下一行：每一段最後 TAIL_CHARS 個字之間放「不可斷行」的零寬字元。
## 只處理中日文；西文以單字換行，不會只剩一個字母。
static func keep_tail(text: String) -> String:
	if not text.contains("\n"):
		return _join_tail(text)
	var paragraphs := text.split("\n")
	for i in paragraphs.size():
		paragraphs[i] = _join_tail(paragraphs[i])
	return "\n".join(paragraphs)


static func _join_tail(paragraph: String) -> String:
	var start := paragraph.length() - TAIL_CHARS
	if start < TAIL_CHARS:
		return paragraph
	for i in range(start, paragraph.length()):
		if paragraph.unicode_at(i) < CJK_START:
			return paragraph
	return paragraph.left(start) + WORD_JOINER.join(paragraph.substr(start).split(""))


## 中日文只在標點後面換行，不把一個詞切成兩半（ST-89）；一段比框還寬時引擎才會從中間斷。西文照單字換行。
static func keep_phrases(text: String) -> String:
	var out := ""
	for i in text.length():
		out += text[i]
		if i + 1 < text.length() and text.unicode_at(i) >= CJK_START and text.unicode_at(i + 1) >= CJK_START and not PHRASE_ENDS.contains(text[i]):
			out += WORD_JOINER
	return out


## 段落標題標籤：一頁只給主角（例如選中任務的名稱、目前區域）。
static func heading(text: String, color := UiStyle.color(&"ink"), align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	return _role_label(text, &"heading", color, align)


static func _role_label(text: String, role: StringName, color: Color, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override(&"font_color", color)
	set_text_role(l, role)
	return l


## 依字體階層的角色建立標籤（字體、字級、字距都來自 Typography）。
static func styled(text: String, role: StringName, color := UiStyle.color(&"ink"), align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := _role_label(text, role, color, align)
	apply_role_font(l, role)
	return l


## 讓既有控制項換成某個角色的字體與字級（版面不動）；跟著文字大小與字體樣式更新。
static func apply_role(control: Control, role: StringName) -> void:
	apply_role_font(control, role)
	set_text_role(control, role)


## 只換字體並回傳同一個控制項（方便包在既有的建立式子外面；版面與字級不動）。
static func with_role_font(control: Control, role: StringName) -> Control:
	apply_role_font(control, role)
	return control


## 只換字體（不是內文字體的角色才需要覆寫；內文跟著主題換語言）。
static func apply_role_font(control: Control, role: StringName) -> void:
	if Typography.face(role) == &"pixel":
		PixelText.bind(control, Typography.base_size(role))
	elif Typography.face(role) != &"body" or Typography.spacing(role) != 0:
		control.add_theme_font_override(&"font", Typography.font(role))


## 讓既有控制項（例如小按鈕）使用版面角色字級，並跟著文字大小與字體樣式更新。
static func set_text_role(control: Control, role: StringName) -> void:
	control.set_meta(ROLE_META, role)
	_refit_text(control)
	control.tree_entered.connect(func() -> void:
		control.add_to_group(TEXT_GROUP)
		_refit_text(control))


## 建立按鈕；tooltip 請寫一句重點。選取與確認的音效、動畫由 UiButton 負責。
static func button(text: String, on_pressed: Callable, tooltip := "") -> Button:
	var b := UiButton.new()
	b.text = text
	b.tooltip_text = tooltip
	if on_pressed.is_valid():
		b.pressed.connect(on_pressed)
	return b


## 全螢幕置中面板（死亡／暫停／過關畫面共用）。回傳內容 VBox。
static func centered_panel(parent: Control, min_width := 360.0, dim := 0.6) -> VBoxContainer:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, dim)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(min_width, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 8)
	panel.add_child(box)
	return box


## 讓控制項填滿父節點。在 _ready 內對自己用請用這個：set_anchors_preset 會依「目前尺寸」重算偏移，
## 新節點尺寸是 0，掛在 Control 底下就變成 0 大小（遮罩消失、畫面疊在一起）。
static func fill_parent(control: Control) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func full_rect_root(theme_owner: Node) -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = theme()
	theme_owner.add_child(root)
	return root


## 遊戲中隱藏系統游標（改用準星），選單與暫停時顯示。
static func set_cursor_visible(visible: bool) -> void:
	GameplayLock.set_base_mouse_mode(Input.MOUSE_MODE_VISIBLE if visible else Input.MOUSE_MODE_HIDDEN)


static func format_time(seconds: float) -> String:
	var total := maxf(0.0, seconds)
	return "%02d:%05.2f" % [int(total / 60.0), fmod(total, 60.0)]


## 讓「父節點不是 Control」的畫面（例如直接掛在 Main 底下）永遠填滿視窗。
static func fit_to_viewport(control: Control) -> void:
	var viewport := control.get_viewport()
	if viewport == null:
		return
	# 此分支由 viewport 明確指定尺寸，避免全幅錨點再覆寫同一尺寸。
	control.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var resize := func() -> void:
		if is_instance_valid(control):
			control.position = Vector2.ZERO
			control.size = viewport.get_visible_rect().size
	resize.call()
	viewport.size_changed.connect(resize)
	# 畫面移除時解除連線，避免殘留回呼。
	control.tree_exiting.connect(func() -> void:
		if viewport.size_changed.is_connected(resize):
			viewport.size_changed.disconnect(resize), CONNECT_ONE_SHOT)
