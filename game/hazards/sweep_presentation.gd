extends RefCounted
## 廠房清掃線看得到的部分：牆上的發射器、兩端的樁與地上的警示漆，加上預警與通電時的光、塵土和電（TelegraphFx）。
## 範圍就是實際會受傷的那一段；這裡不管時間。

const EMITTER_PATH := "res://art/environment/emitters/factory_sweep.png"
const EMITTER_WIDTH := 25.0
const WARN := Color(1.0, 0.69, 0.29)
const LIVE := Color(0.55, 0.86, 0.95)
const SCAN_HALF_ANGLE := 0.13
const REHEARSAL_HEIGHT := 46.0
## 通電時每幾格換一批落點。
const STRIKE_FRAMES := 4
## The hardware that makes the sector read as a machine (NE-462): a steel wall
## plate behind the emitter and a short marker post at each end of the sector.
## Their lamp tips light in the state colour; there are no free-floating lines.
const STEEL := Color(0.22, 0.23, 0.26)
const STEEL_EDGE := Color(0.42, 0.44, 0.48)
const BOLT := Color(0.09, 0.10, 0.11)
const POST_WIDTH := 4.0
const POST_HEIGHT := 14.0
const LAMP_HEIGHT := 3.0

static var _emitter_texture: Texture2D
static var _emitter_checked := false


static func mount_emitter(parent: Node2D, sector: Rect2) -> void:
	var texture := _load_emitter_texture()
	if texture == null:
		return
	var emitter := Sprite2D.new()
	emitter.name = "SweepEmitter"
	emitter.texture = texture
	var scale_factor := minf(EMITTER_WIDTH, sector.size.x) / texture.get_width()
	emitter.scale = Vector2.ONE * scale_factor
	emitter.position = Vector2(sector.get_center().x, sector.position.y - texture.get_height() * scale_factor * 0.35)
	# The hull receives normal scene lighting; the light and current are drawn in front of it.
	emitter.z_index = -1
	var mount := _Mount.new()
	mount.name = "SweepMount"
	mount.sector = sector
	mount.hull = Rect2(emitter.position - texture.get_size() * scale_factor * 0.5, texture.get_size() * scale_factor)
	mount.z_index = -2
	parent.add_child(mount)
	parent.add_child(emitter)


static func _load_emitter_texture() -> Texture2D:
	if _emitter_checked:
		return _emitter_texture
	_emitter_checked = true
	# A checkout has the tiny source PNG even before the editor builds its
	# import cache. Packaged builds use the imported texture from the PCK.
	if FileAccess.file_exists(EMITTER_PATH):
		var bytes := FileAccess.get_file_as_bytes(EMITTER_PATH)
		if not bytes.is_empty():
			var image := Image.new()
			if image.load_png_from_buffer(bytes) == OK:
				_emitter_texture = ImageTexture.create_from_image(image)
	elif ResourceLoader.exists(EMITTER_PATH, "Texture2D"):
		_emitter_texture = load(EMITTER_PATH) as Texture2D
	if _emitter_texture == null:
		push_warning("[FactorySweep] Emitter texture unavailable: %s. Keeping the sweep warning." % EMITTER_PATH)
	return _emitter_texture


## 預警：發射器的鏡頭越來越亮，一道光錐從這頭掃到那頭，會通電的地面整段先震起灰來。
## sector 是世界座標；下一格不再呼叫就會消失。
static func show_warning(fx: TelegraphFx, sector: Rect2, progress: float) -> void:
	_show_lamps(fx, sector, WARN, 0.35 + 0.5 * progress)
	fx.ground(Vector2(sector.position.x, sector.end.y), sector.end, 0.3 + 0.7 * progress, WARN)
	var lens := lens_position(sector)
	fx.charge(lens, progress, WARN, 7.0 + 6.0 * progress)
	fx.cone(lens, Vector2(lerpf(sector.position.x, sector.end.x, progress), sector.end.y), SCAN_HALF_ANGLE, Vector2.UP, 0.7 + 0.3 * progress, WARN)


## 通電：電從發射器往下打，沿著地面竄滿整段；每一下打在不同的地方。
static func show_live(fx: TelegraphFx, sector: Rect2) -> void:
	var lens := lens_position(sector)
	var floor_y := sector.end.y - 2.0
	_show_lamps(fx, sector, LIVE, 1.0)
	fx.charge(lens, 1.0, LIVE, 13.0)
	fx.ground(Vector2(sector.position.x, sector.end.y), sector.end, 1.0, LIVE)
	var strikes := clampi(roundi(sector.size.x / 45.0), 2, 5)
	var beat := Engine.get_physics_frames() / STRIKE_FRAMES
	for i in strikes:
		var along := (i + fposmod(float(beat * 7 + i * 5) * 0.618, 1.0)) / strikes
		fx.arc(lens, Vector2(lerpf(sector.position.x, sector.end.x, along), floor_y), 0.9, LIVE, 15.0)
	var pieces := clampi(ceili(sector.size.x / 40.0), 1, 8)
	for i in pieces:
		fx.arc(Vector2(lerpf(sector.position.x, sector.end.x, float(i) / pieces), floor_y), Vector2(lerpf(sector.position.x, sector.end.x, float(i + 1) / pieces), floor_y), 0.8, LIVE, 7.0)


## 沒有機器在場的演練：掩體整塊的腳下先震起灰來，一道光由上往下照過去。
static func show_rehearsal(fx: TelegraphFx, sector: Rect2, progress: float) -> void:
	fx.ground(Vector2(sector.position.x, sector.end.y), sector.end, 0.3 + 0.7 * progress, WARN)
	fx.cone(Vector2(sector.get_center().x, sector.position.y - REHEARSAL_HEIGHT), Vector2(lerpf(sector.position.x, sector.end.x, progress), sector.end.y), SCAN_HALF_ANGLE * 2.0, Vector2.UP, 1.0, WARN)


static func lens_position(sector: Rect2) -> Vector2:
	return Vector2(sector.get_center().x - minf(EMITTER_WIDTH, sector.size.x) * 0.07, sector.position.y)


static func _show_lamps(fx: TelegraphFx, sector: Rect2, color: Color, amount: float) -> void:
	for x: float in [sector.position.x, sector.end.x]:
		fx.charge(Vector2(x, sector.end.y - POST_HEIGHT + LAMP_HEIGHT * 0.6), amount, color, 6.0)


## Steel wall plate behind the emitter and a marker post at each sector end.
## Drawn behind the hull with normal scene lighting; never occludes actors.
class _Mount:
	extends Node2D

	var sector := Rect2()
	var hull := Rect2()
	var _hangers := PackedVector2Array()
	var _tops := PackedFloat32Array()

	## 地形要到第一個物理影格才查得到；找到天花板就不用再跑。
	func _physics_process(_delta: float) -> void:
		var at := to_global(Vector2(hull.get_center().x, hull.position.y - 1.0))
		_hangers = [at - Vector2(hull.size.x * 0.18, 0.0), at + Vector2(hull.size.x * 0.18, 0.0)]
		_tops = GearArt.hanger_tops(self, _hangers)
		set_physics_process(false)
		queue_redraw()

	func _draw() -> void:
		GearArt.draw_hangers(self, _hangers, _tops)
		# A narrow plate centred behind the hull (the texture has transparent margins).
		var width := hull.size.x * 0.5
		var plate := Rect2(hull.get_center().x - width * 0.5, hull.get_center().y - hull.size.y * 0.5 - 2.0, width, hull.size.y + 3.0)
		draw_rect(plate, STEEL)
		draw_rect(Rect2(plate.position, Vector2(plate.size.x, 1.0)), STEEL_EDGE)
		draw_rect(Rect2(plate.position, Vector2(1.0, plate.size.y)), STEEL_EDGE)
		for corner in [plate.position + Vector2(1.5, 1.5), Vector2(plate.end.x - 1.5, plate.position.y + 1.5),
				Vector2(plate.position.x + 1.5, plate.end.y - 1.5), plate.end - Vector2(1.5, 1.5)]:
			draw_rect(Rect2(corner - Vector2(0.5, 0.5), Vector2.ONE), BOLT)
		for x in [sector.position.x, sector.end.x]:
			GearArt.fit(self, &"post", Rect2(x - POST_WIDTH, sector.end.y - POST_HEIGHT, POST_WIDTH * 2.0, POST_HEIGHT))
			GearArt.fit(self, &"hazard_paint", Rect2(x - 10.0, sector.end.y - 2.4, 20.0, 3.4))
