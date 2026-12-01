extends RefCounted
## Pairs built-in lighting on the physical emitter with floor markings sized
## to the actual sweep sector. Neither presentation controls gameplay timing.

const EMITTER_PATH := "res://art/environment/emitters/factory_sweep.png"
const EMITTER_WIDTH := 25.0
const SCAN_STEPS := 16
const GUIDE := Color(0.82, 0.90, 0.94, 0.78)
const WARN := Color(1.0, 0.69, 0.29, 0.88)
const LIVE := Color(0.55, 0.86, 0.95, 0.88)
const RAIL_SHADOW := Color(0.05, 0.08, 0.12, 0.78)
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
	# The hull receives normal scene lighting. Marks and lens status are
	# composited in front by the emissive lane owner.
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
		push_warning("[FactorySweep] Emitter texture unavailable: %s. Keeping the sweep guides." % EMITTER_PATH)
	return _emitter_texture


static func scan_step(progress: float, reduce_motion: bool) -> int:
	return roundi(SCAN_STEPS * 0.5) if reduce_motion else clampi(roundi(progress * SCAN_STEPS), 0, SCAN_STEPS)


static func draw_warning(canvas: CanvasItem, sector: Rect2, step: int, training: bool) -> void:
	var progress := float(step) / SCAN_STEPS
	if training:
		# Cover rehearsal: an outline around the cover, no machine to anchor to.
		_draw_guides(canvas, sector, GUIDE)
		_draw_floor_track(canvas, sector, WARN, false)
		var y := lerpf(sector.position.y, sector.end.y - 1.0, progress)
		canvas.draw_rect(Rect2(sector.position.x, y, sector.size.x, 1.0), WARN)
		return
	_draw_post_lamps(canvas, sector, WARN)
	_draw_floor_track(canvas, sector, WARN, false)
	_draw_lens(canvas, sector, WARN)
	var x := lerpf(sector.position.x + 1.0, sector.end.x - 1.0, progress)
	# The scan is a faint beam out of the emitter lens down to the floor
	# light it is passing, so it reads as projected by the machine.
	_draw_beam(canvas, lens_position(sector), Vector2(x, sector.end.y - 1.0), WARN)
	var width := minf(sector.size.x, 7.0)
	var left := clampf(x - width * 0.5, sector.position.x, sector.end.x - width)
	canvas.draw_rect(Rect2(left, sector.end.y - 2.0, width, 2.0), WARN)


static func draw_live(canvas: CanvasItem, sector: Rect2, reduce_flashes: bool) -> void:
	var light := Color(LIVE, 0.60) if reduce_flashes else LIVE
	_draw_post_lamps(canvas, sector, light)
	_draw_floor_track(canvas, sector, light, true)
	_draw_lens(canvas, sector, light)
	var spill := minf(sector.size.y, 4.0)
	canvas.draw_rect(Rect2(sector.position.x, sector.end.y - spill, sector.size.x, spill), Color(light, light.a * 0.20))
	# Long, faint glints on the two sides establish height without washing
	# out the wall paint or resembling a modal laid over the scenery.
	var height := minf(sector.size.y, 3.0)
	canvas.draw_rect(Rect2(sector.position, Vector2(sector.size.x, height)), Color(light, light.a * 0.12))


static func lens_position(sector: Rect2) -> Vector2:
	return Vector2(sector.get_center().x - minf(EMITTER_WIDTH, sector.size.x) * 0.07, sector.position.y)


static func _draw_guides(canvas: CanvasItem, sector: Rect2, color: Color) -> void:
	var a := sector.position
	var b := sector.end
	var cap_width := minf(sector.size.x * 0.24, 11.0)
	var side := minf(sector.size.y * 0.34, 11.0)
	for x in [a.x, b.x]:
		canvas.draw_line(Vector2(x, a.y), Vector2(x, b.y), Color(color, color.a * 0.34), 0.75)
		canvas.draw_line(Vector2(x, a.y), Vector2(x, a.y + side), color, 1.0)
		canvas.draw_line(Vector2(x, b.y - side), Vector2(x, b.y), color, 1.0)
	canvas.draw_line(a, a + Vector2(cap_width, 0.0), color, 1.0)
	canvas.draw_line(Vector2(b.x - cap_width, a.y), Vector2(b.x, a.y), color, 1.0)


static func _draw_post_lamps(canvas: CanvasItem, sector: Rect2, color: Color) -> void:
	for x in [sector.position.x, sector.end.x]:
		var top := sector.end.y - POST_HEIGHT
		canvas.draw_rect(Rect2(x - POST_WIDTH * 0.5, top, POST_WIDTH, LAMP_HEIGHT), color)
		canvas.draw_rect(Rect2(x - POST_WIDTH, top - 1.0, POST_WIDTH * 2.0, LAMP_HEIGHT + 2.0), Color(color, color.a * 0.18))


static func _draw_beam(canvas: CanvasItem, from: Vector2, to: Vector2, color: Color) -> void:
	var half := 2.0
	canvas.draw_polygon(
		PackedVector2Array([from + Vector2(-0.5, 0.0), from + Vector2(0.5, 0.0), to + Vector2(half, 0.0), to - Vector2(half, 0.0)]),
		PackedColorArray([Color(color, 0.42), Color(color, 0.42), Color(color, 0.08), Color(color, 0.08)]))


static func _draw_floor_track(canvas: CanvasItem, sector: Rect2, color: Color, active: bool) -> void:
	var y := sector.end.y - 1.0
	canvas.draw_rect(Rect2(sector.position.x, y - 1.0, sector.size.x, 2.0), RAIL_SHADOW)
	if active:
		canvas.draw_rect(Rect2(sector.position.x, y, sector.size.x, 1.0), color)
	# A row of small metallic lamp slots runs along the actual floor of
	# the sector. Long sectors cap the number of marks at 12.
	var slots := clampi(roundi(sector.size.x / 20.0), 2, 12)
	var cell := sector.size.x / slots
	var width := minf(cell * 0.46, 6.0)
	for i in range(slots):
		var start := sector.position.x + cell * (i + 0.5) - width * 0.5
		canvas.draw_rect(Rect2(start, y - 1.0, width, 1.0), Color(color, color.a * 0.85))


static func _draw_lens(canvas: CanvasItem, sector: Rect2, tint: Color) -> void:
	if _emitter_texture == null:
		return
	var center := lens_position(sector)
	var half_width := minf(sector.size.x * 0.25, 5.0)
	canvas.draw_rect(Rect2(center.x - half_width, center.y - 0.6, half_width * 2.0, 0.8), tint)


## Steel wall plate behind the emitter and a marker post at each sector end.
## Drawn behind the hull with normal scene lighting; never occludes actors.
class _Mount:
	extends Node2D

	var sector := Rect2()
	var hull := Rect2()

	func _draw() -> void:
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
			var top := sector.end.y - POST_HEIGHT
			draw_rect(Rect2(x - POST_WIDTH * 0.5, top, POST_WIDTH, POST_HEIGHT), STEEL)
			draw_rect(Rect2(x - POST_WIDTH * 0.5, top, 1.0, POST_HEIGHT), STEEL_EDGE)
			draw_rect(Rect2(x - POST_WIDTH, sector.end.y - 2.0, POST_WIDTH * 2.0, 2.0), STEEL)
			draw_rect(Rect2(x - POST_WIDTH * 0.5, top, POST_WIDTH, LAMP_HEIGHT), BOLT)
