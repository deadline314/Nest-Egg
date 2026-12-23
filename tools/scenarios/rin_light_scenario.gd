extends ScenarioBase
## NE-71 情境：凜在三種代表性光影下的樣子（轉運站的冷白光、停電的近乎全黑、霓虹市集的彩色光），
## 不加任何額外燈光、不畫輔助框，確認法線（輪廓光）、發光層與暗處的可讀性。
## 用法：screenshot.tscn -- --out=<資料夾> --scenario=rin_light [--safe]
## --safe 另外拍受傷無敵的提亮：最亮、亮到一半、減少閃光（NE-596）。

const LIGHTING := {
	"transfer": "res://data/lighting/transfer.tres",
	"blackout": "res://data/lighting/blackout.tres",
	"market": "res://data/lighting/market.tres",
}


func run() -> void:
	for tag: String in LIGHTING.keys():
		await open_arena(LIGHTING[tag], 18.0)
		player.health.setup(999, 0.0)
		var trooper := spawn_enemy("res://data/enemies/grunt.tres", 21.0)
		trooper.process_mode = Node.PROCESS_MODE_DISABLED
		place_player(18.0)
		await wait(1.2)
		AimInput.set_virtual_gamepad(player, true)
		AimInput.restore_direction(Vector2(90, -6))
		await wait(0.5)
		capture("rin_light_%s" % tag)
		if "--safe" in OS.get_cmdline_user_args():
			await _capture_safe(tag)
		await finish()


func _capture_safe(tag: String) -> void:
	player.health.set_physics_process(false)
	var reduced := Settings.get_reduce_flashes()
	for shot: Array in [["peak", 0.99, false], ["half", 0.9, false], ["steady", 0.9, true]]:
		Settings.set_reduce_flashes(shot[2])
		player.health._invulnerable_left = shot[1]
		await settle(4)
		capture("rin_safe_%s_%s" % [tag, shot[0]])
	player.health._invulnerable_left = 0.0
	Settings.set_reduce_flashes(reduced)
