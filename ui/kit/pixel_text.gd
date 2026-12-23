class_name PixelText
extends RefCounted
## 像素字（Cubic 11）：大數字、分類名稱、按鍵、人名、武器代號（NE-592，design/22-living-scenes/UI_SYSTEM.md 的「字」）。
## 這款字一個字身 11 格高，字級 12 時一格剛好一個像素；字級換算成「實際畫面像素」後一定是 12 的整數倍，每一格一樣大、不糊。
## 要讀的句子用內文字（UiKit.font）。整串裡有一個字缺字，就整串改用內文粗體，同一串不會有兩種字。
##
## 標籤：PixelText.bind(label, 24)；自繪：PixelText.draw(self, 基線左端, "12", 40, 顏色)。
## 視窗大小、文字大小設定或字串改變時，標籤會自己重挑字級與字體。

const CELL := 12
const META := &"pixel_text_size"
## 這個字級以上本來就夠大，「文字大小」設定不再放大它（只放大小字），版面才不會撐破。
const LARGE := 20.0
const COVER_CACHE := 256

static var _faces: Dictionary[Vector2i, FontVariation] = {}
static var _covered: Dictionary[String, bool] = {}
static var _watching := false


## 設計字級 design 在目前視窗與文字大小下，一格是幾個實際像素（至少 1）。正好一半時取小的，版面不會撐破。
static func dots(design: float) -> int:
	var text_scale := Settings.get_ui_text_scale() if design < LARGE else 1.0
	return maxi(1, roundi(design * text_scale * _screen_scale() / CELL - 0.01))


## 交給 draw_string／主題的整數字級（640×360 畫面像素）。視窗倍率不是整數時，差的那一點由字型的縮放補足。
static func size_at(design: float) -> int:
	return ceili(dots(design) * CELL / _screen_scale() - 0.001)


static func font_at(design: float) -> Font:
	var size := size_at(design)
	var key := Vector2i(size, roundi(dots(design) * CELL * 1024.0 / (size * _screen_scale())))
	var face: FontVariation = _faces.get(key)
	if face == null:
		face = FontVariation.new()
		face.base_font = UiKit.pixel_face()
		var fit := key.y / 1024.0
		if not is_equal_approx(fit, 1.0):
			face.variation_transform = Transform2D(Vector2(fit, 0.0), Vector2(0.0, fit), Vector2.ZERO)
		_faces[key] = face
	return face


## 這一串字 Cubic 11 是不是每個字都有。
static func covers(text: String) -> bool:
	if _covered.has(text):
		return _covered[text]
	var face := UiKit.pixel_face()
	var all := true
	for i in text.length():
		var code := text.unicode_at(i)
		if code > 32 and code != 0x2060 and code != 0x3000 and not face.has_char(code):
			all = false
			break
	if _covered.size() >= COVER_CACHE:
		_covered.clear()
	_covered[text] = all
	return all


static func font_for(text: String, design: float) -> Font:
	return font_at(design) if covers(text) else UiStyle.strong_font()


static func size_for(text: String, design: float) -> int:
	return size_at(design) if covers(text) else (UiKit.scaled_size(roundi(design)) if design < LARGE else roundi(design))


static func width(text: String, design: float) -> float:
	return font_for(text, design).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_for(text, design)).x


## 大寫字與數字的高度（9 格），排版時用它對齊，不用字型的行高。
static func cap_height(design: float) -> float:
	return dots(design) * 9.0 / _screen_scale()


## 在基線 at 畫一串字，落在實際像素上。right 為 true 時 at.x 是右緣。
static func draw(canvas: CanvasItem, at: Vector2, text: String, design: float, tint: Color, right := false) -> void:
	if right:
		at.x -= width(text, design)
	# 這款字的大寫與數字落在基線下一格，往上挪一格才是 at 指的位置。
	if covers(text):
		at.y -= dots(design) / _screen_scale()
	canvas.draw_string(font_for(text, design), at.snapped(Vector2.ONE / _screen_scale()), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_for(text, design), tint)


## 讓標籤（或任何有 text 的控制項）用像素字；字串、視窗或文字大小改變時自動重挑。
static func bind(control: Control, design: float) -> Control:
	var first := not control.has_meta(META)
	control.set_meta(META, design)
	refit(control)
	if first:
		control.add_to_group(UiKit.TEXT_GROUP)
		control.minimum_size_changed.connect(refit.bind(control))
		control.draw.connect(refit.bind(control))
	return control


static func refit(control: Control) -> void:
	var design := float(control.get_meta(META, UiKit.FS_BODY))
	var text := str(control.get(&"text"))
	var face := font_for(text, design)
	var size := size_for(text, design)
	if control.get_theme_font(&"font") != face:
		control.add_theme_font_override(&"font", face)
	if control.get_theme_font_size(&"font_size") != size:
		control.add_theme_font_size_override(&"font_size", size)


## 一個設計像素是幾個實際像素（720p＝2、1080p＝3）。第一次用到時開始跟著視窗大小更新標籤。
static func _screen_scale() -> float:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return 1.0
	if not _watching:
		_watching = true
		tree.root.size_changed.connect(UiKit.apply_text_scale)
	var scale := absf(tree.root.get_stretch_transform().get_scale().x)
	# 視窗比 640×360 還小（含無頭測試）時一格不到一個像素：寧可糊也不把字撐大、擠壞版面。
	return maxf(scale, 1.0) if is_finite(scale) else 1.0
