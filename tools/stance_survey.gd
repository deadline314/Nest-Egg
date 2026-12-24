extends Node
## 站姿總表（NE-627）：每個有腳的敵人站著、待戰、瞄準（平、上、下）、開槍、挨打站回來，量鞋底與重心。
## 用法：godot --headless --path . res://tools/stance_survey.tscn [-- --enemies=grunt,heavy_gunner] [--poses=calm,aim] [--sway=<秒>]
## --sway：待戰姿勢再播幾秒，印這段時間鞋底高度的範圍與腳踝在地面上滑了多少。

func _ready() -> void:
	var only := PackedStringArray()
	var poses := PackedStringArray(StanceAudit.POSES.keys())
	var sway := 0.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--enemies="):
			only = arg.trim_prefix("--enemies=").split(",", false)
		elif arg.begins_with("--poses="):
			poses = arg.trim_prefix("--poses=").split(",", false)
		elif arg.begins_with("--sway="):
			sway = float(arg.trim_prefix("--sway="))
	print("%-18s %-16s %-9s  sole f/b        tilt f/b       feet f/b       spread  balance  com    knee f/b   lean" % ["enemy", "skin", "pose"])
	for data in StanceAudit.enemies():
		if not only.is_empty() and not only.has(data.id):
			continue
		for pose in poses:
			var rig := StanceAudit.dress(self, data)
			if rig == null:
				continue
			var input := StanceAudit.stand(rig, data, pose)
			var r := StanceAudit.measure(rig, data.rig_weapon)
			print("%-18s %-16s %-9s %6.2f %6.2f  %6.2f %6.2f  %6.1f %6.1f  %5.1f  %6.2f  %6.2f  %4.0f %4.0f  %5.1f  L %.1f" % [data.id, data.rig_skin, pose, r["sole"][0], r["sole"][1],
					r["tilt"][0], r["tilt"][1], r["feet"][0], r["feet"][1], r["spread"], r["balance"], r["com"], r["knee"][0], r["knee"][1], r["lean"], absf(rig.rest(&"hip").y) * rig.body_scale()])
			if sway > 0.0:
				var w := StanceAudit.watch(rig, input, data.rig_weapon, sway)
				print("    %.0f s: sole %.2f..%.2f, slide %.2f %.2f, balance %.2f..%.2f, hip moves %.2f x %.2f" % [sway, w["sole"].x, w["sole"].y, w["slide"][0], w["slide"][1], w["balance"].x, w["balance"].y, w["hip"].size.x, w["hip"].size.y])
			rig.queue_free()
	get_tree().quit(0)
