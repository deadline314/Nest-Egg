class_name RingingBowl
extends Throwable
## 麵攤的空碗（NE-612）：掉到地上會響一聲，附近的人走過去看；等宵夜的守衛在多遠都聽得到。
## 打不破，撿起來可以再用；規則和錄音機共用（DecoyRadio.call_enemies）。

signal rang(at: Vector2)

const DATA := "res://data/props/noodle_bowl.tres"
const CALL := "res://data/props/ch1_recorder_call.tres"
const ART := "res://art/environment/scene_props/common/common__chipped_bowl.png"
const LISTEN_SECONDS := 4.0


func _ready() -> void:
	configure(load(DATA) as ThrowableData)
	super._ready()
	var sprite := Sprite2D.new()
	sprite.texture = load(ART)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.scale = Vector2.ONE * data.size.x / sprite.texture.get_width()
	sprite.position.y = -sprite.texture.get_height() * sprite.scale.y * 0.5
	add_child(sprite)


func _to_rest() -> void:
	super._to_rest()
	if touched:
		ring()


func ring() -> void:
	Sfx.play(&"rattle", -4.0, 0.0, 0, 1.6)
	DecoyRadio.call_enemies(self, load(CALL) as DecoyRadioData, LISTEN_SECONDS)
	rang.emit(global_position)
