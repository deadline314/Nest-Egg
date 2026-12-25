class_name PropFlame
extends VisibleOnScreenNotifier2D
## 擺設上會動的小火苗（BG-163）：爐口的火，用遊戲裡同一種小火苗（TelegraphFx.flame），排在擺設那一層。
## 畫面外不算；擺設的火被打熄（PropNode.put_out）就不再燒。

const HEIGHT := 3.2
const HALF := 1.1

var _prop: PropNode
var _fire: TelegraphFx
var _time := 0.0


static func attach(prop: PropNode) -> void:
	var flame := PropFlame.new()
	flame._prop = prop
	flame.rect = Rect2(Vector2.ZERO, prop.data.size)
	prop.add_child(flame)
	flame._fire = TelegraphFx.attach(flame)
	flame._fire.z_as_relative = true
	flame._fire.z_index = 0


func _physics_process(delta: float) -> void:
	if _prop.is_out() or not is_on_screen():
		return
	_time += delta
	for i in _prop.data.flames.size():
		var root := _prop.data.flames[i]
		if _prop.flip:
			root.x = _prop.data.size.x - root.x
		var lean := sin(_time * 9.0 + i * 2.1) * 0.6
		var tall := HEIGHT * (0.85 + 0.15 * sin(_time * 13.0 + i * 1.7))
		_fire.flame(_prop.to_global(root), _prop.to_global(root + Vector2(lean, -tall)), 1.0, HALF)
