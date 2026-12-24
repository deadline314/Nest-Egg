extends GunfireScenario
## 戰鬥短片（NE-579、NE-580）：手槍、步槍、霰彈、近戰、液壓錘、頭目跳壓、打撈臂、纏絲、火焰兵各打一段，敵人照常行動，主角只用玩家的按鍵。
## 給人看的連續畫面，用引擎的 --write-movie 錄（聲音會一起寫進影片）：
##   godot --path . --audio-driver Dummy --fixed-fps 60 --resolution 1920x1080 --write-movie <檔案>.avi res://tools/screenshot.tscn -- --out=<資料夾> --scenario=combat_reel [--place=關卡檔:欄] [--only=0,3] [--sounds=<一套聲音的絕對資料夾>] [--duel=yong,janus] [--materials=flesh,armor,energy:laser]
## --materials：改成站著對每種材質的靶各開三槍（NE-600 的材質短段），冒號後面換武器，預設手槍；一種 2.2 秒，三發依序在近、中、遠。
## --duel：改成一對一，依序和這幾個敵人各打八秒（配樂介紹用）。
## --sounds：同一段打鬥換一套受擊音與配樂來比（NE-600）。資料夾裡有 set.json：sfx 是音效 id → {volume_db, files}，music 是曲目 id → 檔名，路徑都相對於資料夾。

## 武器、敵人與站的距離（格）、主角想保持的距離（像素）、最長幾秒、打不打得死；calm 是先不開火幾秒，看得清楚敵人怎麼出招。
const ROUNDS: Array[Dictionary] = [
	{"weapon": "pistol", "enemies": {"grunt": 11.0}, "keep": 130.0, "seconds": 4.0},
	{"weapon": "rifle", "enemies": {"grunt": 10.0, "elite_grunt": 14.0}, "keep": 140.0, "seconds": 4.5},
	{"weapon": "spread", "enemies": {"collector_heavy": 8.0}, "keep": 62.0, "seconds": 4.0},
	{"weapon": "melee_blade", "enemies": {"grunt": 6.0, "slasher": 10.0}, "keep": 30.0, "seconds": 4.5},
	{"weapon": "melee_maul", "enemies": {"grunt": 5.0, "collector_heavy": 8.5}, "keep": 34.0, "seconds": 5.5},
	{"weapon": "melee_dagger", "enemies": {"grunt": 5.0, "collector_heavy": 8.0}, "keep": 24.0, "seconds": 4.0},
	{"weapon": "rifle", "enemies": {"warden": 9.0}, "keep": 150.0, "seconds": 5.5, "tough": true, "move": "leap_windup"},
	{"weapon": "spread", "enemies": {"salvage_arm": 7.0}, "keep": 80.0, "seconds": 6.0, "tough": true, "calm": 2.6},
	{"weapon": "smg", "enemies": {"tangle_wire": 10.6}, "keep": 66.0, "seconds": 5.0, "tough": true, "height": 34.0, "calm": 2.4},
	{"weapon": "rifle", "enemies": {"flamer": 6.5}, "keep": 70.0, "seconds": 5.5, "calm": 3.0},
]
const BURST := 0.55
const REST := 0.35
const JUMP_AHEAD := 0.2
## 材質短段：三發各自的靶離幾格、每一發佔幾秒。
const MATERIAL_REACH: Array[float] = [6.0, 13.0, 19.0]
const MATERIAL_BEAT := 0.7

var _only: PackedStringArray = []
var _duel: PackedStringArray = []
var _materials: PackedStringArray = []
var _kept: Array[AudioStream] = []


func run() -> void:
	_read_arguments()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			_only = argument.trim_prefix("--only=").split(",", false)
		elif argument.begins_with("--duel="):
			_duel = argument.trim_prefix("--duel=").split(",", false)
		elif argument.begins_with("--materials="):
			_materials = argument.trim_prefix("--materials=").split(",", false)
		elif argument.begins_with("--sounds="):
			_use_sounds(argument.trim_prefix("--sounds="))
	seed(580)
	await _open()
	for actor in get_tree().get_nodes_in_group(NpcActor.GROUP):
		actor.queue_free()  # 路人與對話提示會擋住戰鬥
	level.child_entered_tree.connect(_hide_prompt)
	for prompt: Node in find_children("*", "WorldPrompt", true, false):
		_hide_prompt(prompt)
	for id in _duel:
		await _fight({"weapon": "rifle", "enemies": {id: 9.0}, "keep": 130.0, "seconds": 7.1, "tough": true})
	for entry in _materials:
		await _shoot_material(entry)
	for i in ROUNDS.size() if _duel.is_empty() and _materials.is_empty() else 0:
		if _only.is_empty() or str(i) in _only:
			await _fight(ROUNDS[i])
	await wait(0.5)
	await finish()


## 用資料夾裡的檔蓋過音效庫與配樂（只在這次錄影有效）；讀不到的檔記錄路徑並沿用遊戲裡的。
func _use_sounds(folder: String) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("set.json")))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("戰鬥短片：讀不到 %s/set.json，沿用遊戲裡的聲音" % folder)
		return
	var sounds: Dictionary = (parsed as Dictionary).get("sfx", {})
	for id: String in sounds:
		var streams: Array[AudioStream] = []
		for file: String in sounds[id]["files"]:
			var stream := _read_ogg(folder.path_join(file))
			if stream != null:
				streams.append(stream)
		if not streams.is_empty():
			Sfx.set_preview(StringName(id), streams, float(sounds[id]["volume_db"]))
	var tracks: Dictionary = (parsed as Dictionary).get("music", {})
	for id: String in tracks:
		var stream := _read_ogg(folder.path_join(str(tracks[id])))
		if stream != null:
			stream.take_over_path(str(Music.track_def(StringName(id)).get("file", "")))
			_kept.append(stream)


func _read_ogg(path: String) -> AudioStream:
	var stream := AudioStreamOggVorbis.load_from_file(path) if FileAccess.file_exists(path) else null
	if stream == null:
		push_error("戰鬥短片：讀不到 %s" % path)
	return stream


func _hide_prompt(node: Node) -> void:
	if node is WorldPrompt:
		(node as WorldPrompt).modulate.a = 0.0


## 挨打的動作照演，之後一秒的保護不顯示在身上：錄影裡一直挨打也不會整段閃。
func _protect() -> void:
	player.health.setup(999, 0.0)
	if not player.health.damaged.is_connected(_guard_quietly):
		player.health.damaged.connect(_guard_quietly)


func _guard_quietly(_info: DamageInfo) -> void:
	player.health.grant_invulnerability(player.tuning.hurt_invulnerability, false)


func _fight(entry: Dictionary) -> void:
	await clear_enemies()
	Fx.marks().clear()
	var id := str(entry["weapon"])
	var folder := "melee/" if id.begins_with("melee_") else ""
	player.loadout.select(player.loadout.equip(load("res://data/weapons/%s%s.tres" % [folder, id]) as WeaponData))
	player.loadout.refill_all()
	_protect()
	await _stand()
	var foes: Array[Enemy] = []
	var wanted: Dictionary = entry["enemies"]
	for enemy_id: String in wanted:
		var enemy := spawn_enemy("res://data/enemies/%s.tres" % enemy_id, _x / TILE + float(wanted[enemy_id]), _floor - float(entry.get("height", 0.0)))
		enemy.facing = -1
		if bool(entry.get("tough", false)):
			enemy.health.setup(999, 0.0)
		foes.append(enemy)
	await wait(0.5)
	var move := StringName(str(entry.get("move", "")))
	if move != &"":
		foes[0].fsm.transition(move)  # 指定牠用哪一招
	var left := float(entry["seconds"])
	var clock := 0.0
	var after := 0.9
	while left > 0.0 and after > 0.0:
		await get_tree().physics_frame
		var delta := get_physics_process_delta_time()
		left -= delta
		clock += delta
		get_tree().call_group(SupplyDrops.GROUP, &"queue_free")  # 補給的說明文字會蓋住戰鬥
		var foe := _nearest(foes)
		if foe == null:
			after -= delta
			_release()
			continue
		_act(foe, float(entry["keep"]), folder != "", clock, clock >= float(entry.get("calm", 0.0)))
	_release()
	await wait(0.35)


## 一種材質三發：每一發換一個靶（近、中、遠），用真的射擊鍵。
func _shoot_material(entry: String) -> void:
	var parts := entry.split(":")
	player.loadout.select(player.loadout.equip(load("res://data/weapons/%s.tres" % (parts[1] if parts.size() > 1 else "pistol")) as WeaponData))
	player.loadout.refill_all()
	await _stand()
	for reach in MATERIAL_REACH:
		var target := MaterialDummy.new()
		target.setup(StringName(parts[0]))
		target.position = Vector2(_x + reach * TILE, _floor)
		level._entities.add_child(target)
		await settle(4)
		AimInput._last_stick_dir = (target.hurtbox.center() - player.aim_origin()).normalized()
		await settle(4)
		_hold(&"shoot", true)
		await settle(3)
		_hold(&"shoot", false)
		await wait(MATERIAL_BEAT - 11.0 / 60.0)
		target.queue_free()


## 自動操作：瞄準最近的敵人、保持距離、開一段停一段；貼地的震波快到腳邊就跳過去。
func _act(foe: Enemy, keep: float, melee: bool, clock: float, fire: bool, climbing := false) -> void:
	var to := foe._center() - player.aim_origin()
	AimInput._last_stick_dir = to.normalized() if not melee else Vector2(signf(to.x), 0.0)
	var gap := absf(to.x)
	_hold(&"move_right" if to.x > 0.0 else &"move_left", gap > keep + 12.0)
	_hold(&"move_left" if to.x > 0.0 else &"move_right", gap < keep - 24.0 and not melee)
	var on := fmod(clock, BURST + REST) < BURST
	if melee:
		on = gap < keep + 26.0 and fmod(clock, 0.24) < 0.08
	_hold(&"melee" if melee else &"shoot", on and fire)
	_hold(&"jump", climbing or _wave_near())


func _wave_near() -> bool:
	for shot: Projectile in find_children("*", "Projectile", true, false):
		if shot.active and shot.spec.visual_style == "quake":
			var gap := player.global_position.x - shot.global_position.x
			if gap * shot.velocity.x > 0.0 and absf(gap) < absf(shot.velocity.x) * JUMP_AHEAD:
				return true
	return false


func _nearest(foes: Array[Enemy]) -> Enemy:
	var best: Enemy
	for foe in foes:
		if is_instance_valid(foe) and not foe.is_dying() and (best == null or absf(foe.global_position.x - player.global_position.x) < absf(best.global_position.x - player.global_position.x)):
			best = foe
	return best


func _hold(action: StringName, on: bool) -> void:
	if on and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not on and Input.is_action_pressed(action):
		Input.action_release(action)


func _release() -> void:
	for action: StringName in [&"move_left", &"move_right", &"shoot", &"melee", &"jump"]:
		_hold(action, false)
