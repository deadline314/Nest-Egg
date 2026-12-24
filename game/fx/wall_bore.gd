class_name WallBore
extends Node2D
## 軌道槍打穿牆時牆上看得到的東西（NE-648）：蓄力時牆從裡面慢慢燒紅，看得出會從哪裡穿出去；
## 打穿後兩邊各留一個邊緣熔掉的洞，燒紅的那一段慢慢冷掉。只是畫面，能不能穿由 Terrain.bore 決定。

const HOLES := 4  ## 同時最多留幾個（穿一次是兩個）
const COOL := 4.5  ## 洞口從亮到暗幾秒
const SEAM_COOL := 1.6  ## 牆裡燒紅的那一段多久暗掉
const REST := 45.0  ## 洞留多久（秒）
const SLICES := 16  ## 燒紅的那一段切幾片，一片接一片亮起來
const HEAT := Color(0.85, 0.1, 0.03, 0.75)
const HEAT_CORE := Color(1.5, 0.5, 0.14, 0.7)
const RIM_WARM := Color(0.95, 0.2, 0.05)
const RIM_HOT := Color(1.5, 0.62, 0.18)
const TORN := Color(0.5, 0.56, 0.68)  ## 圖是木頭色，乘上這個變成鐵
const HOLE := 16.0  ## 射進去那個洞多大（像素）
const SCORCH := Color(0.05, 0.04, 0.04, 0.7)

var _holes: Array[Dictionary] = []
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _heat := 0.0
var _target_behind := false
var _held := false
var _texture: Texture2D


func _ready() -> void:
	_texture = GunfireAtlas.texture()
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	blend.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = blend
	set_process(false)


## 蓄力時每個物理格呼叫：amount 0～1，behind＝牆後的路上有敵人（穿出去的那一頭更亮）。停止呼叫就慢慢冷掉。
func warm(from: Vector2, to: Vector2, amount: float, behind: bool) -> void:
	_from = from
	_to = to
	_heat = maxf(amount, 0.0)
	_target_behind = behind
	_held = true
	set_process(true)


## 打穿了：from 是射進去、to 是穿出去的那一點。
func punch(from: Vector2, to: Vector2) -> void:
	warm(from, to, 1.0, true)
	_held = false
	var along := (to - from).normalized()
	for hole: Array in [[from, along, 1.0], [to, -along, 1.35]]:  # 穿出去的那一邊撕得比較開
		_holes.append({"at": hole[0], "into": hole[1], "size": hole[2], "seed": randi() % 997, "age": 0.0})
	while _holes.size() > HOLES:
		_holes.pop_front()


func holes() -> int:
	return _holes.size()


func heat() -> float:
	return _heat


func _process(delta: float) -> void:
	if not _held:
		_heat = maxf(0.0, _heat - delta / SEAM_COOL)
	_held = false
	for hole in _holes:
		hole["age"] = float(hole["age"]) + delta
	_holes = _holes.filter(func(hole: Dictionary) -> bool: return hole["age"] < REST)
	queue_redraw()
	if _heat <= 0.0 and _holes.is_empty():
		set_process(false)


func _draw() -> void:
	if _texture == null:
		return
	if _heat > 0.02 and _to != _from:
		var strength := smoothstep(0.0, 1.0, _heat)
		_draw_heat(2, 15.0 if _target_behind else 11.0, Color(HEAT, HEAT.a * strength))
		_draw_heat(3, 6.5 if _target_behind else 4.0, Color(HEAT_CORE, HEAT_CORE.a * strength * strength))
	for hole in _holes:
		_draw_hole(hole)


## 熱從射進去的那一頭往穿出去的那一頭燒過去：細的進、寬的出。用彈塵那張帶顆粒的圖，看起來是鐵皮變色，不是一條光。
func _draw_heat(variant: int, tall: float, color: Color) -> void:
	var index := GunfireAtlas.pick(&"dust", variant)
	if index < 0:
		return
	var rect := GunfireAtlas.region(index)
	var reach := _from.distance_to(_to)
	draw_set_transform(_to, (_from - _to).angle())
	for i in SLICES:  # 0 是穿出去的那一頭
		var t := float(i) / SLICES
		var arrived := clampf((_heat * 1.3 - (1.0 - t)) * 4.0, 0.0, 1.0)
		if arrived <= 0.0:
			continue
		var from := Rect2(rect.position + Vector2(rect.size.x * t, 0.0), Vector2(rect.size.x / SLICES, rect.size.y))
		draw_texture_rect_region(_texture, Rect2(reach * t, -tall * 0.5, reach / SLICES, tall), from, SpriteField.premultiplied(color, color.a * arrived))
	draw_set_transform(Vector2.ZERO)


## 外面一圈燻黑，再來是撕開的冷鐵皮，只有洞口燒紅，慢慢冷掉。
func _draw_hole(hole: Dictionary) -> void:
	var age := float(hole["age"])
	var hot := clampf(1.0 - age / COOL, 0.0, 1.0)
	var fade := clampf((REST - age) / 4.0, 0.0, 1.0)
	var size := HOLE * float(hole["size"])
	var variant := int(hole["seed"])
	var at: Vector2 = hole["at"] + (hole["into"] as Vector2) * size * 0.42
	var shade := GunFx.ambient_shade()
	_stamp(variant, at, size * 1.7, SpriteField.premultiplied(SCORCH, SCORCH.a * fade))
	_stamp(variant + 1, at, size * 1.15, SpriteField.premultiplied(Color(TORN * shade, 1.0), fade))
	if hot > 0.0:
		_stamp(variant, at, size * 0.85, SpriteField.premultiplied(RIM_WARM.lerp(RIM_HOT, smoothstep(0.7, 1.0, hot)), 0.35 * hot, 2.8))


## 撕開的破口：圖集裡往外翻的那一組，洞在正中間。
func _stamp(variant: int, at: Vector2, size: float, color: Color) -> void:
	var index := GunfireAtlas.pick(&"scar_wood", variant)
	if index < 0:
		return
	draw_set_transform(at, variant * 1.7)
	draw_texture_rect_region(_texture, Rect2(-Vector2.ONE * size * 0.5, Vector2.ONE * size), GunfireAtlas.region(index), color)
	draw_set_transform(Vector2.ZERO)
