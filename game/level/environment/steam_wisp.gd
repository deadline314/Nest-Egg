class_name SteamWisp
extends Node2D
## 一縷熱氣（NE-462「場景部件要活」）：碗、杯、鍋口上方緩慢上升、邊走邊散、往上變淡的一細條。
## 不用粒子：一塊細長的四邊形，共用一份著色器，捲動的雜訊加上左右擺動；杯子被拿起來、傾斜時熱氣跟著走，但一直往正上方飄。
## 關卡的擺設（PropNode）與過場舞台的道具圖（StageLayers）都經由 attach() 接上，資料在 PropData.steam_wisps。
## 畫面外不畫（引擎依可見範圍剔除）、沒有每格配置；「減少動態」開啟時停在一個畫面（仍看得出是熱氣）。

const SHADER := preload("res://game/level/environment/steam_wisp.gdshader")
## 預設一縷的大小（世界像素：寬、高）；PropData.steam_wisp_size 可以改。
const DEFAULT_SIZE := Vector2(16.0, 26.0)

static var _material: ShaderMaterial
static var _texture: ImageTexture

var size := DEFAULT_SIZE


## 把 prop 的熱氣掛在 sprite 底下（座標用 sprite 自己的貼圖像素，跟著 sprite 的縮放與翻轉）。
## 一縷的大小是相對擺設自己的大小（PropData.size）：舞台上把擺設放大，熱氣跟著一起放大。資料不對就記錄並不掛（維持原本的靜態圖）。
static func attach(sprite: Sprite2D, prop: PropData) -> Array[SteamWisp]:
	var result: Array[SteamWisp] = []
	if prop == null or prop.steam_wisps.is_empty() or sprite == null or sprite.texture == null:
		return result
	var problem := prop.steam_wisps_problem()
	if not problem.is_empty():
		push_error("[SteamWisp] %s 的 steam_wisps 有問題，不加熱氣：%s" % [prop.id, problem])
		return result
	var tex_size := Vector2(sprite.texture.get_size())
	var per_world := tex_size.x / maxf(prop.size.x, 0.01)
	var frame := sprite.region_rect if sprite.region_enabled else Rect2(Vector2.ZERO, tex_size)
	for i in prop.steam_wisps.size():
		# 圖切成好幾塊貼的道具（桌子一塊、拿在手上的杯子一塊）：熱氣只掛在自己所在的那一塊，跟著它走。
		var local := prop.steam_wisps[i] * tex_size
		if not frame.has_point(local):
			continue
		var wisp := create(prop.steam_wisp_size * per_world, prop.steam_wisp_strength, float(hash(prop.id) % 100) * 0.0628 + i * 2.4)
		wisp.name = "SteamWisp%d" % i
		if prop.steam_wisp_strength <= 1.0:
			wisp.size.y *= 1.0 - 0.2 * float(i % 2)  # 並排的碗、杯高矮錯開；同一口大鍋的幾縷本來就連成一片
		local -= frame.position
		if sprite.flip_h:
			local.x = frame.size.x - local.x
		wisp.position = local + sprite.offset - (frame.size * 0.5 if sprite.centered else Vector2.ZERO)
		sprite.add_child(wisp)
		result.append(wisp)
	return result


## 一縷熱氣：原點是起點，seed 讓每一縷的起伏不同。過場舞台的「steam」圖層直接用這個。
static func create(p_size: Vector2, strength: float, p_seed := 0.0) -> SteamWisp:
	var wisp := SteamWisp.new()
	wisp.size = p_size
	# 材質全部共用，濃度與起伏是每一縷自己的。
	wisp.set_instance_shader_parameter(&"power", strength)
	wisp.set_instance_shader_parameter(&"seed", p_seed)
	return wisp


func _init() -> void:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.set_shader_parameter(&"noise", _noise())
		Settings.display_changed.connect(_sync_motion)
		_sync_motion()
	material = _material
	# 熱氣是細小水珠、會接住四周的光：在暗處也該看得見，不跟著環境光壓暗；亮度在著色器裡壓到低於燈。
	light_mask = 0


static func _sync_motion() -> void:
	if _material != null:
		_material.set_shader_parameter(&"motion", 0.0 if Settings.get_reduce_ui_motion() else 1.0)


static func _noise() -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.035
	noise.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.width = 96
	tex.height = 96
	tex.seamless = true
	tex.noise = noise
	return tex


func _draw() -> void:
	if _texture == null:
		var image := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		_texture = ImageTexture.create_from_image(image)
	# 底邊中點是熱氣的起點（碗裡的湯面），往上長。
	draw_texture_rect(_texture, Rect2(Vector2(-size.x * 0.5, -size.y), size), false)
