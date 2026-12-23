class_name FireFx
extends Node2D
## 手繪動畫風的火（NE-601）：一片片會燒散的火舌，四個分明的色階加上尾端的煙。擁有者掛一個（attach），在自己的物理格裡呼叫 jet／cling，
## 停止呼叫 jet 後從噴口那一端往前熄，前面的火飛完為止。擁有者被頓幀凍結時火也停住。
## 飛在空中的火用散開的火舌；黏在東西上的火（被打到的地方、身上的火苗）用根粗尖細的單根火舌，根部固定不動。
## 同一層一次畫完所有的火舌再畫下一層，重疊的火才會連成一片，輪廓只在最外面。
## 圖集由 art_src/vfx/fire/build.py 產生；遺失時記錄一次並改畫單色的錐形，會燒到人的地方不能看不見。

const TEXTURE_PATH := "res://art/vfx/fire/fire_atlas.png"
const TABLE_PATH := "res://art/vfx/fire/fire_atlas.json"
const SHADER := preload("res://game/fx/fire/fire.gdshader")
## 圖集的格子：九格散開的火舌、三格噴口用的收窄版、三格單根火舌、三格煙。
const FLAMES := 9
const STREAMS := 3
const LICKS := 3
const SMOKES := 3
const MAX_PUFFS := 40
## 每一層：門檻、顏色、隨年紀多燒掉多少。最後一層（火心）只有噴口的柱子有，散開的火舌裡不會有一顆顆亮點。
const CUTS: Array[float] = [0.17, 0.3, 0.5, 0.54]
const AGE_CUTS: Array[float] = [0.0, 0.04, 0.24, 0.0]
const JET_CUTS: Array[float] = [0.22, 0.32, 0.45, 0.54]
const TONES: Array[Color] = [Color(0.5, 0.16, 0.14), Color(0.86, 0.4, 0.17), Color(1.0, 0.68, 0.27), Color(1.0, 0.9, 0.65)]
const SMOKE := Color(0.27, 0.25, 0.25)
const BLUE := Color(0.7, 0.81, 1.0)
const BLUE_CORE := Color(0.93, 0.97, 1.0)
const SMOKE_FROM := 0.5
## 像手繪動畫一樣，噴口的柱子每隔這麼久換一張。
const FRAME_TIME := 0.055
const SPAWN_TIME := 0.034
## 噴滿時的長度：短的火按比例縮小。
const FULL_REACH := 78.0
const DRAG := 1.6
const RISE := 95.0
## 收火時從噴口往前熄的速度。
const TAIL_SPEED := 330.0
## 打到人：火從身體後面的輪廓各自往上、往後竄，臉和衣服留在火的前面。根部分開才像火；共用一個根部會變成一把扇子。
## 每一根：[往身後幾像素, 比中彈處低幾像素, 離噴射方向往上幾度, 長, 粗]。
const BODY_LICKS: Array[Array] = [[5.0, -5.0, 90.0, 16.0, 10.0], [9.0, 9.0, 86.0, 19.0, 11.0], [-1.0, 13.0, 96.0, 15.0, 8.0], [7.0, 21.0, 84.0, 13.0, 8.0]]
## 打到牆：沿著牆面往上爬、尖端往外捲，往下只有一小根；數字的意思同上。
const WALL_LICKS: Array[Array] = [[0.0, 4.0, 98.0, 27.0, 11.0], [0.0, -7.0, 103.0, 20.0, 9.0], [0.0, 6.0, 122.0, 15.0, 9.0], [0.0, 3.0, -96.0, 13.0, 8.0]]
const LICK_IN := 0.09
const LICK_OUT := 0.16
## 身上的火苗長在哪裡（身體範圍的幾分之幾，x 從被燒的那一面算起）與大小：沿著背後的輪廓露出來。
const CLING_SPOTS: Array[Vector3] = [Vector3(0.7, 0.4, 1.0), Vector3(0.6, 0.58, 0.8), Vector3(0.45, 0.24, 0.65)]
const CLING_LENGTH := 19.0
const SMOKE_TIME := 0.11

enum Stop { NONE, BODY, WALL }

static var _texture: Texture2D
static var _cells: Array[Rect2] = []
static var _lick_root := Vector2(0.06, 0.71)
static var _material: ShaderMaterial
static var _loaded := false

var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
var _age := PackedFloat32Array()
var _life := PackedFloat32Array()
var _size := PackedVector2Array()  # 剛噴出、散開時的高度
var _cell := PackedInt32Array()
var _smoke_only := PackedByteArray()
var _cursor := 0
var _alive := 0

var _time := 0.0
var _spawn_left := 0.0
var _smoke_left := 0.0
var _tail := INF  # 收火：離噴口多遠以內已經熄了
var _lick := 0.0  # 被打到的地方的火舌長出多少（0～1）
var _cling := 0.0
var _cling_bounds := Rect2()
var _cling_drift := Vector2.ZERO
var _from := Vector2.ZERO
var _dir := Vector2.RIGHT
var _reach := 0.0
var _stop := INF
var _stop_kind := Stop.NONE
var _fed := false
var _shown := false
var _behind: _Behind
var _clinging := false
var _cling_size := 0.0


func _init() -> void:
	name = "FireFx"
	top_level = true
	z_as_relative = false
	z_index = WorldLayers.ABOVE_CHARACTERS
	light_mask = 0
	_pos.resize(MAX_PUFFS)
	_vel.resize(MAX_PUFFS)
	_age.resize(MAX_PUFFS)
	_life.resize(MAX_PUFFS)
	_size.resize(MAX_PUFFS)
	_cell.resize(MAX_PUFFS)
	_smoke_only.resize(MAX_PUFFS)


func _ready() -> void:
	_ensure_loaded()
	material = _material
	_behind = _Behind.new()
	_behind.fire = self
	_behind.material = _material
	_behind.light_mask = 0
	_behind.z_as_relative = false
	_behind.z_index = WorldLayers.PLAYER_Z + WorldLayers.CHARACTER_MIN_Z - 1
	add_child(_behind)


static func attach(parent: Node) -> FireFx:
	var fx := FireFx.new()
	parent.add_child(fx)
	return fx


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_texture = load(TEXTURE_PATH) as Texture2D if ResourceLoader.exists(TEXTURE_PATH) else null
	var json: JSON = load(TABLE_PATH) as JSON if ResourceLoader.exists(TABLE_PATH) else null
	var rows: Variant = (json.data as Dictionary).get("cells") if json != null and typeof(json.data) == TYPE_DICTIONARY else null
	if typeof(rows) == TYPE_ARRAY:
		for row: Variant in rows:
			if typeof(row) == TYPE_ARRAY and (row as Array).size() == 4:
				_cells.append(Rect2(float(row[0]), float(row[1]), float(row[2]), float(row[3])))
		var root: Variant = (json.data as Dictionary).get("lick_root")
		if typeof(root) == TYPE_ARRAY and (root as Array).size() == 2:
			_lick_root = Vector2(float(root[0]), float(root[1]))
	if _texture == null or _cells.size() != FLAMES + STREAMS + LICKS + SMOKES:
		push_error("[FireFx] 火焰圖集或格子表遺失、格式錯誤：%s、%s；改畫單色的錐形" % [TEXTURE_PATH, TABLE_PATH])
		_texture = null
		return
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"heat", _texture)


## 持續噴出的火：每個物理格呼叫一次。reach 是長度；stop 是前方多遠碰到東西（沿著 direction），kind 決定散開的方式：
## 打到人往後、往上、往下包過去；打到牆沿著牆攤開。
func jet(from: Vector2, direction: Vector2, reach: float, stop := INF, kind := Stop.NONE) -> void:
	_from = from
	_dir = direction.normalized()
	_reach = reach
	_stop = stop if kind != Stop.NONE else INF  # 火還沒長到那裡也先記著：上一次噴出去的火不會穿過去
	_stop_kind = kind if stop < reach else Stop.NONE
	_fed = true
	_tail = 0.0
	set_physics_process(true)


## 身上沾到的小火苗：每個物理格呼叫，bounds 是身體現在的範圍（世界座標），strength 1 → 0 越燒越小；速度讓火往反方向斜。
func cling(bounds: Rect2, velocity: Vector2, strength: float) -> void:
	_cling_bounds = bounds
	_cling_drift = velocity
	_cling = strength
	set_physics_process(true)


func is_burning() -> bool:
	return _fed or _alive > 0 or _tail < _end() or _lick > 0.0 or _cling > 0.0


func _puff(at: Vector2, velocity: Vector2, life: float, size: Vector2, smoke_only := false) -> void:
	var i := _cursor
	_cursor = (_cursor + 1) % MAX_PUFFS
	_pos[i] = at
	_vel[i] = velocity
	_age[i] = 0.0
	_life[i] = life
	_size[i] = size
	_cell[i] = randi() % (FLAMES * 2)  # 後半是上下翻的
	_smoke_only[i] = 1 if smoke_only else 0
	_alive += 1
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_time += delta
	var touching := _fed and _stop_kind != Stop.NONE
	if _fed:
		_feed(delta)
	else:
		_tail += TAIL_SPEED * delta
	_lick = move_toward(_lick, 1.0 if touching else 0.0, delta / (LICK_IN if touching else LICK_OUT))
	_smoke_left -= delta
	if touching and _smoke_left <= 0.0 and LightQuality.tier() != LightQuality.Tier.LOW:
		_smoke_left = SMOKE_TIME
		_puff(_contact() + _dir * randf_range(6.0, 16.0) + Vector2(0.0, -24.0), Vector2(_dir.x * 14.0, -34.0), 0.5, Vector2(8.0, 13.0), true)
	_alive = 0
	for i in MAX_PUFFS:
		if _age[i] >= _life[i]:
			continue
		_age[i] += delta
		if _age[i] >= _life[i]:
			continue
		_alive += 1
		_step(i, delta)
	_shown = _fed or _tail < _end()
	_clinging = _cling > 0.0
	_cling_size = sqrt(_cling)
	_cling = 0.0
	_fed = false
	queue_redraw()
	_behind.queue_redraw()


func _feed(delta: float) -> void:
	var share := clampf(_reach / FULL_REACH, 0.0, 1.2)
	_spawn_left -= delta
	if _spawn_left > 0.0:
		return
	_spawn_left += SPAWN_TIME * (1.7 if LightQuality.tier() == LightQuality.Tier.LOW else 1.0)
	_spawn_left = maxf(_spawn_left, 0.0)
	var life := randf_range(0.34, 0.46) * lerpf(0.45, 1.0, minf(1.0, share))
	var speed := _reach * 0.66 * DRAG / (1.0 - exp(-DRAG)) / life
	var big := randf_range(0.8, 1.2) * lerpf(0.3, 1.0, minf(1.0, share))
	_puff(_from + _dir * _reach * 0.1, _dir.rotated(randf_range(-0.09, 0.09)) * speed, life, Vector2(5.0, 20.0) * big)


## 這一股火實際到多遠：碰到東西就到那裡為止。
func _end() -> float:
	return minf(_reach * 0.9, _stop if _stop_kind != Stop.NONE else INF)


func _contact() -> Vector2:
	return _from + _dir * _stop


func _step(i: int, delta: float) -> void:
	var v := _vel[i]
	v *= maxf(0.0, 1.0 - DRAG / _life[i] * delta)
	v.y -= RISE * delta
	var at := _pos[i] + v * delta
	if _smoke_only[i] == 0:
		var along := (at - _from).dot(_dir)
		# 用火舌的尖端算，不是中心：火停在身前，接著由接觸點的火舌接手。
		if along + _width(i, _age[i] / _life[i]) * 0.5 >= _stop:
			_age[i] = _life[i]
		elif along < _tail:
			_age[i] += delta * 6.0  # 從噴口那一端往前熄
	_vel[i] = v
	_pos[i] = at


func _draw() -> void:
	if not is_burning() and not _clinging and not _shown:
		set_physics_process(false)
		return
	if _texture == null:
		if _shown:
			var side := _dir.orthogonal() * _reach * 0.14
			draw_colored_polygon(PackedVector2Array([_from, _from + _dir * _reach + side, _from + _dir * _reach - side]), TONES[1])
		return
	if LightQuality.tier() != LightQuality.Tier.LOW:
		_draw_smoke()
	var frame := int(_time / FRAME_TIME)
	for layer in CUTS.size():
		if layer < CUTS.size() - 1:
			for i in MAX_PUFFS:
				if _age[i] < _life[i] and _smoke_only[i] == 0:
					_draw_puff(i, layer)
			if _lick > 0.0 and _stop_kind == Stop.WALL:
				_draw_contact(self, WALL_LICKS, Vector2(-_dir.x, -0.2), layer, frame)
		if _shown:
			_draw_stream(layer, frame)
	if _shown and _tail < 4.0:
		var tip := clampf(_reach / FULL_REACH, 0.45, 1.0)
		_stream_quad(frame, _from, Vector2(13.0, 5.0) * tip, 0.0, false, BLUE, 0.3)
		_stream_quad(frame, _from, Vector2(8.0, 3.4) * tip, 0.0, false, BLUE_CORE, 0.3)


## 碰到東西的火。根部不動，每一張只換形狀和長短；curl 是尖端往哪邊捲。
func _draw_contact(on: CanvasItem, specs: Array[Array], curl: Vector2, layer: int, frame: int) -> void:
	for k in specs.size():
		var spec := specs[k]
		var length := float(spec[3]) * _lick * (0.74 + 0.26 * sin(frame * 1.9 + k * 2.3))
		var direction := _dir.rotated(deg_to_rad(spec[2]) * (-signf(_dir.x) if _dir.x != 0.0 else -1.0))
		_lick_quad(on, _contact() + _dir * float(spec[0]) + Vector2(0.0, spec[1]), direction, Vector2(length, float(spec[4]) * lerpf(0.6, 1.0, _lick)), curl, frame / 2 + k, layer)


## 包著人的火與身上的火苗，畫在人後面。
func _draw_behind(on: CanvasItem, layer: int, frame: int) -> void:
	if _lick > 0.0 and _stop_kind == Stop.BODY:
		_draw_contact(on, BODY_LICKS, Vector2(_dir.x * 0.7, -1.0), layer, frame)
	if _clinging:
		var lean := clampf(_cling_drift.x * 0.004, -0.8, 0.8)
		for k in CLING_SPOTS.size():
			var spot := CLING_SPOTS[k]
			var length := CLING_LENGTH * spot.z * _cling_size * (0.84 + 0.16 * sin(frame * 2.3 + k * 1.9))
			var side := spot.x if _dir.x >= 0.0 else 1.0 - spot.x
			_lick_quad(on, _cling_bounds.position + _cling_bounds.size * Vector2(side, spot.y), Vector2(_dir.x * 0.25 - lean, -1.0).normalized(),
					Vector2(length, length * 0.5), Vector2(_dir.x * 0.7, -1.0), frame / 2 + k, layer)


func _lick_quad(on: CanvasItem, root: Vector2, direction: Vector2, size: Vector2, curl: Vector2, frame: int, layer: int) -> void:
	if size.x < 2.0:
		return
	var flipped := direction.orthogonal().dot(curl) < 0.0
	size = Vector2(size.x * 1.1, size.y * 2.1)  # 格子四周與彎曲留的空白
	on.draw_set_transform(root, direction.angle(), Vector2(1.0, -1.0 if flipped else 1.0))
	on.draw_texture_rect_region(_texture, Rect2(-size * _lick_root, size), _cells[FLAMES + STREAMS + frame % LICKS], Color(TONES[layer], 10.0 + CUTS[layer]))


func _draw_puff(i: int, layer: int) -> void:
	var u := _age[i] / _life[i]
	var cut := CUTS[layer] + AGE_CUTS[layer] * u + 0.55 * smoothstep(0.5, 1.0, u) + 0.12 * (1.0 - smoothstep(0.0, 0.2, u))
	if cut < 0.98:
		_quad(i, u, _cells[_cell[i] % FLAMES], TONES[layer], cut, 10.0, Vector2.ZERO)


func _spread(u: float) -> float:
	return (1.0 - exp(-DRAG * u)) / (1.0 - exp(-DRAG))


func _width(i: int, u: float) -> float:
	return _size[i].y * lerpf(1.25, 2.3, _spread(u))


func _draw_smoke() -> void:
	var tone := SMOKE * lerpf(0.55, 1.0, GunFx.ambient_shade())
	for i in MAX_PUFFS:
		if _age[i] >= _life[i] or (_size[i].y < 9.0 and _smoke_only[i] == 0):
			continue
		var u := _age[i] / _life[i]
		if u >= SMOKE_FROM:
			var cell := _cells[FLAMES + STREAMS + LICKS + _cell[i] % SMOKES]
			_quad(i, u, cell, tone, 0.2 + 0.7 * smoothstep(0.55, 1.0, u), 7.0, _vel[i].normalized() * 6.0 * u + Vector2(0.0, -8.0 * u))


func _quad(i: int, u: float, cell: Rect2, tone: Color, cut: float, opacity: float, shift: Vector2) -> void:
	var height := lerpf(_size[i].x, _size[i].y, smoothstep(0.0, 0.8, _spread(u)))
	var width := _width(i, u)
	draw_set_transform(_pos[i] + shift, _vel[i].angle(), Vector2(1.0, -1.0 if _cell[i] >= FLAMES else 1.0))
	draw_texture_rect_region(_texture, Rect2(-width * 0.3, -height * 0.5, width, height), cell, Color(tone, floorf(opacity) + cut))


## 噴口的柱子：兩張收窄的火舌輪流換，一長一短。收火時尾巴往前跑，柱子從噴口那端縮短。
func _draw_stream(layer: int, frame: int) -> void:
	var length := (_end() - _tail) * (1.0 if _stop_kind == Stop.NONE else (1.12 if _stop_kind == Stop.BODY else 1.25))  # 尾端是散開的，碰到東西時補到貼住
	if length < 3.0:
		return
	var root := _from + _dir * _tail
	var height := 15.0 * lerpf(0.4, 1.0, clampf(_reach / FULL_REACH, 0.0, 1.0)) * clampf(length / _end() + 0.35, 0.0, 1.0)
	_stream_quad(frame, root, Vector2(length, height), sin(frame * 2.4) * 0.03, frame % 2 == 0, TONES[layer], JET_CUTS[layer])
	_stream_quad(frame + 1, root, Vector2(length * 0.77, height * 0.7), sin(frame * 1.7 + 1.0) * 0.03, frame % 2 == 1, TONES[layer], JET_CUTS[layer])


func _stream_quad(frame: int, root: Vector2, size: Vector2, tilt: float, flipped: bool, tone: Color, cut: float) -> void:
	draw_set_transform(root, _dir.angle() + tilt, Vector2(1.0, -1.0 if flipped else 1.0))
	draw_texture_rect_region(_texture, Rect2(0.0, -size.y * 0.5, size.x, size.y), _cells[FLAMES + frame % STREAMS], Color(tone, 10.0 + cut))


## 從人後面繞出來的那一半。
class _Behind:
	extends Node2D
	var fire: FireFx

	func _draw() -> void:
		if fire._texture != null:
			for layer in CUTS.size() - 1:
				fire._draw_behind(self, layer, int(fire._time / FRAME_TIME))
