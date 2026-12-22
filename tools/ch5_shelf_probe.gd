extends "res://tools/ch4_archive_probe.gd"
## Shared helpers for the Chapter Five probes (wages, ledger call). The lamp search itself is covered by LampSearchSuite.

const SHOP := "res://data/levels/ch5_pawnshop.tres"


func _cancel_talk(source: StringName, target: StringName, options: Array = []) -> void:
	var station := _object(source)
	_check(station != null, "cancellable interaction has a live map source")
	if station == null:
		return
	_level.player.global_position = station.global_position + Vector2(-22, 0)
	await _settle(12)
	var done := [false]
	var talk := func() -> void:
		await station._talk()
		done[0] = true
	talk.call()
	await _drive(options, func() -> bool: return done[0] or Story._current_cinematic == target)
	_check(Story._current_cinematic == target, "requested skip runs at %s" % target)
	Story.skip_cinematic()
	await _drive([], func() -> bool: return done[0])
	_check(done[0], "the skipped interaction releases the map")


func _capture(name: String) -> void:
	var frame := preload("res://tools/viewport_capture.gd").image(get_viewport())
	_check(frame.save_jpg(_out_dir.path_join(name + ".jpg"), 0.86) == OK, "captured the physical inventory board")
