extends Node2D
## 槍上會來回動的一塊和它的簧：反衝托（膠墊頂著肩膀，槍身往後壓簧）、外露的槍機（撞回來再彈回去）。
## 圖和數字都在 weapons.json 那個零件的 slide（art_src/weapons/modular_guns/build.py 產生）。

const PEAK := 0.2  # 壓到底佔整個動作的多少

var _block := Sprite2D.new()
var _spring := Sprite2D.new()
var _split := 0.0
var _width := 0.0
var _travel := 0.0
var _time := 0.1
var _locks := false
var _held := 0.0
var _age := INF


func setup(slide: Dictionary, grip: Vector2, scale_per_texel: float, surface: Material) -> void:
	scale = Vector2.ONE * scale_per_texel
	position = (RigLibrary.vec2(slide["at"]) - grip) * scale_per_texel
	_split = float(slide["split"])
	_travel = float(slide["travel"])
	_time = maxf(0.02, float(slide["time"]))
	_locks = bool(slide.get("locks", false))
	var texture := LitTextures.load_texture(RigLibrary.WEAPONS_PATH.get_base_dir().path_join(str(slide["file"])))
	_width = texture.get_width()
	var left := Rect2(0.0, 0.0, _split, texture.get_height())
	var right := Rect2(_split, 0.0, _width - _split, texture.get_height())
	for part: Sprite2D in [_spring, _block]:
		part.centered = false
		part.texture = texture
		part.material = surface
		part.region_enabled = true
		add_child(part)
	_block.region_rect = left if _travel > 0.0 else right
	_spring.region_rect = right if _travel > 0.0 else left
	tick(0.0, Color.WHITE)


func fired() -> void:
	_age = 0.0


## 蓄力時卡在後面的那種（locks）：fraction 是蓄到哪裡。
func hold(fraction: float) -> void:
	_held = smoothstep(0.0, 0.3, fraction) if _locks else 0.0


## 壓縮了多少（0～1）。
func pressed() -> float:
	var at := _age / _time
	return maxf(_held, at / PEAK if at < PEAK else 1.0 - smoothstep(PEAK, 1.0, at))


## tint 和槍身一樣，暗處的補光才不會差一塊。
func tick(delta: float, tint: Color) -> void:
	_age += delta
	modulate = tint
	var moved := pressed() * _travel
	var length := _width - _split if _travel > 0.0 else _split
	_block.position.x = moved if _travel > 0.0 else _split + moved
	_spring.position.x = _split + moved if _travel > 0.0 else 0.0
	_spring.scale.x = maxf(0.05, 1.0 - absf(moved) / length)
