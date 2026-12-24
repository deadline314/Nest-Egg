class_name UiFx
extends RefCounted
## 選單的動態（NE-611，design/22-living-scenes/UI_SYSTEM.md「選單的動態」）：螢幕通電、大字打散重組、數字逐位跳動、物品圖的光、確認的脈衝。
## 顏色、時間與強度都在 data/ui/ui_style.json 的 colors 與 fx；fx.on 是 0 時這裡全部不做事，選單照舊。
## 全部只是蓋在上面的一層：畫面內容立刻就位，操作不等動畫。「減少閃爍」或「減少介面動態」開啟時改成淡入。

const POWER := preload("res://ui/kit/ui_power.gdshader")
const SCRAMBLE := preload("res://ui/kit/ui_scramble.gdshader")
const ITEM := preload("res://ui/kit/ui_item.gdshader")
const BACKDROP := preload("res://ui/kit/ui_backdrop.gdshader")
const COVER_Z := 8
## 走線貼圖：一格對一個設計像素。
const CIRCUIT_SIZE := Vector2i(640, 360)
const CIRCUIT_LINES := 58
const FADE := 0.14

static var _circuit: ImageTexture
## 照（模糊、走線）各一份，所有選單共用。
static var _backdrops: Dictionary[Vector2i, ShaderMaterial] = {}


static func on() -> bool:
	return UiStyle.value("fx", "on") > 0.0


## 要安靜：只淡入淡出，不掃、不跳、不打散。
static func calm() -> bool:
	return Settings.get_reduce_ui_motion() or Settings.get_reduce_flashes()


## 安靜時背景、漸層與掃光要不要慢慢動：「減少閃爍」「減少介面動態」或低光影品質時停住（低階顯示卡不多花力氣）。
static func flowing() -> bool:
	return on() and not calm() and Settings.get_light_quality() > LightQuality.Tier.LOW


## 把一整頁換成目前的樣式：底換成會動的背景，選到的那一列由選取列畫。樣式是 green（舊螢幕綠）時什麼都不改。
## shade 是這一頁最底下那塊（page 的子節點）；opens 為 true 時順便播通電（不是經由 UiOverlay 打開的頁面）；wires 為 false 時不畫走線（地圖自己就是線，疊在一起會看錯路）。
static func dress(page: Control, shade: ColorRect, opens := false, scene_blur := true, wires := true) -> UiSelector:
	if not on():
		return null
	shade.color = Color(UiStyle.color(&"panel").darkened(0.5), 1.0 if scene_blur else shade.color.a)
	shade.material = backdrop(scene_blur, wires)
	if opens:
		power_on(page)
	return UiSelector.attach(page, shade.get_index() + 1)


static func forget() -> void:
	_backdrops.clear()


static func seconds(name: String) -> float:
	return UiStyle.value("fx", name)


## 打開一整頁：先一條亮線（高度 line_y，畫面的 0～1），再由上往下掃出內容。
static func power_on(page: Control, line_y := 0.5) -> void:
	if not on() or not page.is_inside_tree():
		return
	refresh_flow()
	if calm():
		page.modulate.a = 0.0
		page.create_tween().tween_property(page, "modulate:a", 1.0, FADE)
		return
	var cover := ColorRect.new()
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.z_index = COVER_Z
	var material := _material(POWER)
	material.set_shader_parameter(&"line_y", line_y)
	material.set_shader_parameter(&"dark", UiStyle.color(&"panel").darkened(0.5))
	cover.material = material
	page.add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tween := cover.create_tween()
	tween.tween_method(func(done: float) -> void: material.set_shader_parameter(&"done", done), 0.0, 1.0, seconds("open"))
	tween.tween_callback(cover.queue_free)


## 大字剛換好時從打散的像素重組。page 是這個字所在的整頁。
static func scramble(page: Control, text: Control) -> void:
	if on() and not calm() and page.is_inside_tree():
		page.add_child(_Scramble.new(page, text))


## 數字逐位跳動：由左到右一位一位停在正確的數字。其他字元不動，寬度不變。
static func roll(label: Label) -> void:
	if not on() or calm() or not label.is_inside_tree():
		return
	var text := label.text
	var digits := 0
	for letter in text:
		digits += int(letter.is_valid_int())
	if digits == 0:
		return
	label.create_tween().tween_method(func(done: float) -> void: label.text = _rolled(text, digits, done), 0.0, 1.0, seconds("roll"))


static func _rolled(text: String, digits: int, done: float) -> String:
	var out := ""
	var seen := 0
	for letter in text:
		if letter.is_valid_int():
			seen += 1
			if done * digits < seen - 0.001:
				letter = str(posmod(int(letter) + ceili((float(seen) / digits - done) * 14.0), 10))
		out += letter
	return out


## 物品圖：慢慢浮動、偶爾一道光掃過；換一件時由上往下掃出來。
static func show_picture(picture: TextureRect, animate: bool) -> void:
	if not on():
		return
	var material := picture.material as ShaderMaterial
	if material == null:
		material = _material(ITEM)
		material.set_shader_parameter(&"sheen_every", seconds("sheen_every"))
		picture.material = material
	material.set_shader_parameter(&"bob", seconds("bob") if flowing() else 0.0)
	material.set_shader_parameter(&"reveal", 1.0)
	if animate and not calm() and picture.is_inside_tree():
		picture.create_tween().tween_method(func(done: float) -> void: material.set_shader_parameter(&"reveal", done), 0.0, 1.0, seconds("scramble"))


## 確認：從 at（畫面的 0～1）沿背景走線送出一圈脈衝。
static func pulse(at: Vector2) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if not on() or calm() or tree == null:
		return
	var tween := tree.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_method(func(age: float) -> void:
		for material: ShaderMaterial in _backdrops.values():
			material.set_shader_parameter(&"pulse_at", at)
			material.set_shader_parameter(&"pulse_age", age), 0.0, 1.0, seconds("pulse") * 2.0)


## 選單底的材質。scene_blur 為 false 時保留後面的畫面（主選單的城市燈火），只壓暗。
static func backdrop(scene_blur: bool, wires := true) -> ShaderMaterial:
	var key := Vector2i(int(scene_blur), int(wires))
	if _backdrops.has(key):
		return _backdrops[key]
	var material := _material(BACKDROP)
	material.set_shader_parameter(&"circuit", circuit())
	material.set_shader_parameter(&"trace_color", UiStyle.color(&"trace"))
	material.set_shader_parameter(&"dim", UiStyle.value("shade", "menu") if scene_blur else 0.8)
	material.set_shader_parameter(&"line_dark", UiStyle.value("scan", "dark"))
	if not scene_blur:
		material.set_shader_parameter(&"blur_lod", 0.0)
		material.set_shader_parameter(&"blur_reach", 0.0)
	for name: String in ["haze", "trace", "band", "band_every"]:
		material.set_shader_parameter(name, seconds(name))
	if not wires:
		material.set_shader_parameter(&"trace", 0.0)
	_backdrops[key] = material
	if not Settings.display_changed.is_connected(refresh_flow):
		Settings.display_changed.connect(refresh_flow)
	refresh_flow()
	return material


## 照目前的設定讓共用的背景與標題漸層動或停（打開選單、改設定時）。
static func refresh_flow() -> void:
	var moving := flowing()
	for material: ShaderMaterial in _backdrops.values():
		material.set_shader_parameter(&"motion", 1.0 if moving else 0.0)
	if on():
		UiStyle.title_material().set_shader_parameter(&"flow", seconds("flow") if moving else 0.0)


static func _material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	UiStyle.apply_glow(material)
	return material


## 背景的電路走線：一張小圖，r 有沒有線，g 走到這條線的哪裡，b 這條線的相位。每次都一樣，只算一次。
static func circuit() -> ImageTexture:
	if _circuit != null:
		return _circuit
	var rng := RandomNumberGenerator.new()
	rng.seed = 597
	var image := Image.create(CIRCUIT_SIZE.x, CIRCUIT_SIZE.y, false, Image.FORMAT_RGB8)
	var bounds := Rect2i(Vector2i.ZERO, CIRCUIT_SIZE).grow(-2)
	const SIDES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
	for line in CIRCUIT_LINES:
		var at := Vector2i(rng.randi_range(0, 63), rng.randi_range(0, 35)) * 10 + Vector2i(5, 5)
		var side := rng.randi_range(0, 3) * 2
		var path: Array[Vector2i] = []
		for part in rng.randi_range(2, 5):
			# 直的走長一點，斜的只當轉角。
			for step in rng.randi_range(3, 12) * (10 if side % 2 == 0 else 3):
				if not bounds.has_point(at) or image.get_pixelv(at).r > 0.0:
					break
				path.append(at)
				at += SIDES[side]
			side = posmod(side + (1 if rng.randf() < 0.5 else -1), 8)
		if path.size() < 24:
			continue
		var phase := rng.randf()
		for i in path.size():
			image.set_pixelv(path[i], Color(1.0, float(i) / path.size(), phase))
		for end: int in [0, path.size() - 1]:
			for x in range(-2, 3):
				for y in range(-2, 3):
					var pad := path[end] + Vector2i(x, y)
					if maxi(absi(x), absi(y)) == 2 and bounds.has_point(pad):
						image.set_pixelv(pad, Color(1.0, float(end) / path.size(), phase))
	_circuit = ImageTexture.create_from_image(image)
	return _circuit


## 蓋在大字上的一塊：先把畫面抄一份，再一格一格放回去；位置跟著那個字，排版改變也對得上。
class _Scramble extends BackBufferCopy:
	const REACH := 26.0
	var _page: Control
	var _text: Control
	var _patch := ColorRect.new()

	func _init(page: Control, text: Control) -> void:
		_page = page
		_text = text
		copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
		z_index = COVER_Z - 1
		_patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var material := ShaderMaterial.new()
		material.shader = SCRAMBLE
		_patch.material = material
		add_child(_patch)

	func _ready() -> void:
		var dot := PixelText.dots(PixelText.CELL)
		var material := _patch.material as ShaderMaterial
		material.set_shader_parameter(&"cell", dot * 3.0)
		material.set_shader_parameter(&"reach", dot * REACH * 0.8)
		material.set_shader_parameter(&"chroma", dot * 0.4 * UiStyle.value("fx", "chroma"))
		var tween := create_tween()
		tween.tween_method(func(done: float) -> void: material.set_shader_parameter(&"settle", done), 0.0, 1.0, UiFx.seconds("scramble"))
		tween.tween_callback(queue_free)
		_follow()

	func _process(_delta: float) -> void:
		_follow()

	func _follow() -> void:
		if not is_instance_valid(_text) or not _text.is_visible_in_tree():
			queue_free()
			return
		var area := _page.get_global_transform().affine_inverse() * _text.get_global_rect()
		area = area.grow(4.0)
		_patch.position = area.position
		_patch.size = area.size
