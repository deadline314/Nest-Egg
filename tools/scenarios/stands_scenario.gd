class_name StandsScenario
extends ScenarioBase
## 站得上去的東西（BG-163）：整張地圖從左到右拉遠拍（strip_<n>），再用平常的鏡頭站在每一種東西和每段斜坡上各拍一張。
## 用法：--scenario=stands --level=ch5_back_alley；拍完 python tools/level/label_stands.py <資料夾> <輸出.jpg> 圈起來、寫上為什麼。

const COLUMNS := 62.0


func run() -> void:
	var id := "ch5_back_alley"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--level="):
			id = arg.trim_prefix("--level=")
	var path := "res://data/levels/%s.tres" % id
	if not ResourceLoader.exists(path):
		failures += 1
		push_error("[Stands] 沒有這個關卡：%s" % path)
		return
	await open_arena("", 6.0, load(path) as LevelData)
	var strips := await _strips()
	var file := FileAccess.open(out_dir.path_join("strips.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"level": id, "strips": strips}))
	file.close()
	var seen := {}
	for stand: StandLook.Stand in level._stands:
		if not stand.beam and not seen.has(stand.kind):
			seen[stand.kind] = true
			await _close(stand.rect.get_center().x, stand.rect.position.y, stand.kind)
	for i in level._layout.slopes.size():
		var slope: Vector4 = level._layout.slopes[i]
		await _close((slope.x + slope.z) * 0.5, (slope.y + slope.w) * 0.5, "slope_%d" % i)


func _strips() -> Array:
	var layout: LevelLayout = level._layout
	var view := get_viewport().get_visible_rect().size
	var far := Camera2D.new()
	far.zoom = Vector2.ONE * view.x / (COLUMNS * layout.tile_size)
	level.add_child(far)
	var strips := []
	var count := maxi(1, ceili(layout.width / COLUMNS))
	for i in count:
		var middle := COLUMNS * (i + 0.5) if count > 1 else layout.width * 0.5
		middle = minf(middle, maxf(layout.width - COLUMNS * 0.5, layout.width * 0.5))
		var ground: float = layout.floor_below(clampi(int(middle), 1, layout.width - 2), layout.height / 3)
		player.teleport_to(Vector2(middle * layout.tile_size, ground))
		far.position = Vector2(middle * layout.tile_size, ground - 5.0 * layout.tile_size)
		far.make_current()
		far.reset_smoothing()
		await settle(45)
		await capture("strip_%d" % (i + 1))
		var corner := far.position - view / far.zoom * 0.5
		strips.append({"file": "strip_%d.png" % (i + 1), "x": corner.x, "y": corner.y, "width": view.x / far.zoom.x})
	far.enabled = false
	return strips


func _close(x: float, y: float, shot: String) -> void:
	player.teleport_to(Vector2(x, y))
	player.velocity = Vector2.ZERO
	snap_camera()
	await settle(45)
	await capture("on_" + shot)
