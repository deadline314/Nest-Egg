class_name EntryWarmup
extends RefCounted
## 轉場還蓋著的時候先把關卡畫幾格（NE-581）：貼圖上傳、管線建立都在這幾格做完，揭開之後才不會頓一下。
## 遊戲啟動後的第一次還會把戰鬥才用得到的著色器各畫一個小點，第一次開槍、爆炸、敵人倒下就不用當場編譯。

const FRAMES := 4
## 關卡一開始看不到、戰鬥中才出現的著色器。場景自己的著色器進關卡時就會畫到，不用列。
const COMBAT_SHADERS: Array[String] = [
	"res://art/shaders/character_light.gdshader", "res://art/shaders/dissolve.gdshader", "res://art/shaders/shock_ring.gdshader",
	"res://game/player/dash_silhouette.gdshader", "res://game/creature/worm_belly.gdshader",
]

static var _shaders_ready := false


## level 是已經放進場景樹、建好的關卡。
static func run(level: Node2D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var samples: Node2D = null
	if not _shaders_ready:
		_shaders_ready = true
		samples = _samples()
		samples.position = level.get_viewport().get_canvas_transform().affine_inverse() * (level.get_viewport_rect().size * 0.5)
		level.add_child(samples)
	var tree := level.get_tree()
	for i in FRAMES:
		await tree.process_frame
	if is_instance_valid(samples):
		samples.queue_free()


static func _samples() -> Node2D:
	var materials: Array[Material] = [null, LightKit.emissive_material()]
	for blend: CanvasItemMaterial.BlendMode in [CanvasItemMaterial.BLEND_MODE_ADD, CanvasItemMaterial.BLEND_MODE_MIX]:
		var plain := CanvasItemMaterial.new()
		plain.blend_mode = blend
		plain.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		materials.append(plain)
	for path in COMBAT_SHADERS:
		var shader := load(path) as Shader if ResourceLoader.exists(path) else null
		if shader == null:
			push_error("[EntryWarmup] 找不到著色器：%s" % path)
			continue
		var material := ShaderMaterial.new()
		material.shader = shader
		materials.append(material)
	var holder := Node2D.new()
	holder.name = "ShaderSamples"
	for index in materials.size():
		var dot := ColorRect.new()
		dot.size = Vector2.ONE
		dot.position.x = index
		dot.material = materials[index]
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(dot)
	return holder
