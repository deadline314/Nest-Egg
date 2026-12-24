extends ScenarioBase
## 動作圖譜的取樣（NE-535）：無頭執行，把每個角色每個動作、每段過場的骨架狀態逐格寫成 JSON 行，交給
## tools/motion_atlas.py 用零件的實際貼圖算遮擋、圖層、穿插、重心、關節角度（不需要 GPU）。
##   godot --headless --path . res://tools/motion_atlas.tscn --fixed-fps 60 -- --out=<資料夾> --mode=rigs|npc|melee|cutscenes|controls
##       [--chars=rin,egret] [--scenes=ch2_t_s13_fall] [--every=10] [--shard=0/3] [--facing=1|-1]
## 模式：
##   rigs      主角與敵人的戰鬥動畫（待機、瞄準、走跑、蹲、蹲走、格擋、硬直、受傷、跳、落地、衝刺、專屬動作、倒下）
##   npc       每個角色當 NPC／過場演員：姿勢切換（每一組 a>b）、停住的姿勢、說話聆聽揮手、工作循環、手勢
##   melee     主角五把近戰武器的每一招（真的遊戲裡出手）
##   cutscenes 劇本裡每一段動畫過場照順序播完，台詞自動推進
##   controls  故意改壞的對照（每一項檢查都要抓得到）
## 每 --every 格寫一行 {"kind":"sample",...}；每一段結束寫一行 {"kind":"seq",...}（逐格量的單格跳動）。

const DT := 1.0 / 60.0
const POP_LIMIT := 0.9          # AnimAudit.LIMITS.angle_pop：單格骨頭角度跳動（弧度）
const ACTION_POP_SCALE := 2.2   # AnimAudit：專屬動作允許較大的單格變化
const GROUPS := {
	&"neck": "head", &"head": "head", &"hair_1": "head", &"hair_2": "head",
	&"hip": "torso", &"chest": "torso", &"coat_1": "torso", &"coat_2": "torso",
	&"arm_front_upper": "arm_f", &"arm_front_lower": "arm_f", &"hand_front": "arm_f",
	&"arm_back_upper": "arm_b", &"arm_back_lower": "arm_b", &"hand_back": "arm_b",
	&"leg_front_upper": "leg_f", &"leg_front_lower": "leg_f", &"foot_front": "leg_f",
	&"leg_back_upper": "leg_b", &"leg_back_lower": "leg_b", &"foot_back": "leg_b",
}
const GAME_WEAPONS := {"rin": "rifle"}  # 敵人用 data/enemies 的 rig_weapon

var _out := ""
var _mode := "rigs"
var _only_chars: PackedStringArray = []
var _only_scenes: PackedStringArray = []
var _every := 10
var _shard := Vector2i(0, 1)
var _facings: Array[int] = [1, -1]
var _file: FileAccess
var _enemy_weapons := {}
var _dfs_cache := {}
var _tri_cache := {}
var _samples := 0
var _capture_frames := {}  # 過場：影格 → 存檔路徑（--mode=capture）
var _convert: SubViewport


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=").replace("\\", "/")
		elif argument.begins_with("--mode="):
			_mode = argument.trim_prefix("--mode=")
		elif argument.begins_with("--chars="):
			_only_chars = argument.trim_prefix("--chars=").split(",", false)
		elif argument.begins_with("--scenes="):
			_only_scenes = argument.trim_prefix("--scenes=").split(",", false)
		elif argument.begins_with("--every="):
			_every = maxi(1, int(argument.trim_prefix("--every=")))
		elif argument.begins_with("--shard="):
			var parts := argument.trim_prefix("--shard=").split("/")
			_shard = Vector2i(int(parts[0]), maxi(1, int(parts[1])))
		elif argument.begins_with("--facing="):
			_facings = [int(argument.trim_prefix("--facing="))]
	if _out.is_empty():
		push_error("[motion_atlas] 需要 --out=<資料夾>")
		get_tree().quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_file = FileAccess.open(_out.path_join("%s_%d.jsonl" % [_mode, _shard.x]), FileAccess.WRITE)
	_run.call_deferred()


func _run() -> void:
	Story.auto_skip = true
	_load_enemy_weapons()
	match _mode:
		"rigs":
			for skin in _cast(true):
				for facing in _facings:
					_game_rig(skin, facing)
		"npc":
			for skin in _cast(false):
				for facing in _facings:
					_npc_rig(skin, facing)
		"melee":
			await _melee()
		"cutscenes":
			await _cutscenes()
		"controls":
			await _controls()
		"capture":
			await _capture_list()
		"rest":  # 站姿原位（bind pose，沒有播任何動畫）的一張取樣：檢查補底層後站姿拼合不變
			for skin in _cast(false):
				var rig := _spawn(skin, "npc", "")
				if rig != null:
					_write_sample({"seq": "rest", "cat": "rest", "char": skin, "facing": 1, "kind": "rest", "grounded": true, "f": 0},
							[{"id": skin, "rig": rig, "ground": 0.0, "facing": 1, "pose": "rest", "busy": false, "order": 0, "z": 0}])
					rig.get_parent().queue_free()
		_:
			push_error("[motion_atlas] 不認得的 --mode=%s" % _mode)
	_file.close()
	print("MOTION_ATLAS_DONE mode=%s shard=%d samples=%d" % [_mode, _shard.x, _samples])
	await AudioRelease.settle(get_tree())
	get_tree().quit(0)


# ---------------------------------------------------------------- 名單

func _load_enemy_weapons() -> void:
	for file in DirAccess.get_files_at("res://data/enemies"):
		if not file.ends_with(".tres"):
			continue
		var data := load("res://data/enemies/" + file)
		if data == null or not "rig_skin" in data or str(data.rig_skin).is_empty():
			continue
		_enemy_weapons[str(data.rig_skin)] = str(data.get("rig_weapon")) if "rig_weapon" in data else ""


## 全部角色（art/characters/*/character.json）；game＝true 只取主角與敵人。依 --shard 分給不同程序。
func _cast(game: bool) -> PackedStringArray:
	var ids := PackedStringArray()
	for dir in DirAccess.get_directories_at("res://art/characters"):
		if not FileAccess.file_exists("res://art/characters/%s/character.json" % dir):
			continue
		if game and dir != PlayerVisual.SKIN_ID and not _enemy_weapons.has(dir):
			continue
		if not _only_chars.is_empty() and dir not in _only_chars:
			continue
		ids.append(dir)
	ids.sort()
	var mine := PackedStringArray()
	for i in ids.size():
		if i % _shard.y == _shard.x:
			mine.append(ids[i])
	return mine


# ---------------------------------------------------------------- 戰鬥動畫

func _spawn(skin: String, kind: String, weapon: String, at := Vector2.ZERO) -> CharacterRig:
	var holder := Node2D.new()
	holder.position = at
	add_child(holder)
	var rig := CharacterRig.new()
	holder.add_child(rig)
	if not rig.setup(skin, kind):
		holder.queue_free()
		return null
	rig.set_weapon(weapon)
	return rig


func _game_rig(skin: String, facing: int) -> void:
	var weapon: String = GAME_WEAPONS.get(skin, _enemy_weapons.get(skin, ""))
	var rig := _spawn(skin, "", weapon)
	if rig == null:
		return
	var input := RigInput.new()
	_reset(input, rig, facing)
	var ctx := {"char": skin, "facing": facing, "kind": "game", "rig": rig}
	_hold(ctx, input, 30, "", "")
	_hold(ctx, input, 60, "idle", "locomotion")
	for aim: float in [-1.0, 1.0]:
		input.aim_dir = Vector2(facing, 0).rotated(aim * facing)
		_hold(ctx, input, 30, "aim_up" if aim < 0 else "aim_down", "combat")
	input.aim_dir = Vector2(facing, 0)
	for pair: Array in [["walk", 60.0], ["run", 150.0]]:
		input.velocity = Vector2(facing * float(pair[1]), 0)
		input.run_speed = 150.0
		_hold(ctx, input, 90, pair[0], "locomotion")
	input.velocity = Vector2.ZERO
	_hold(ctx, input, 30, "stop", "locomotion")
	input.crouching = true
	input.crouch_uses_kneel = not rig.weapon_def().is_empty()
	_hold(ctx, input, 40, "crouch", "locomotion")
	input.crouch_walking = true
	input.velocity = Vector2(facing * 40.0, 0)
	_hold(ctx, input, 90, "crouch_walk", "locomotion")
	input.crouch_walking = false
	input.velocity = Vector2.ZERO
	input.crouching = false
	_hold(ctx, input, 30, "stand_up", "locomotion")
	input.blocking = true
	_hold(ctx, input, 30, "block", "combat")
	input.blocking = false
	input.staggered = true
	_hold(ctx, input, 40, "stagger", "combat")
	input.staggered = false
	input.hurt = true
	input.hurt_scale = 2.2
	_hold(ctx, input, 30, "hurt", "combat")
	input.on_floor = false
	input.jumped = true
	input.velocity = Vector2(facing * 80.0, -200)
	_hold(ctx, input, 20, "jump", "air", false)
	input.velocity = Vector2(facing * 80.0, 260)
	_hold(ctx, input, 20, "fall", "air", false)
	input.on_floor = true
	input.velocity = Vector2.ZERO
	input.landed = 0.75
	_hold(ctx, input, 30, "land", "locomotion")
	input.dash_started = true
	input.dashing = true
	input.velocity = Vector2(facing * 300.0, 0)
	_hold(ctx, input, 12, "dash", "air", false)
	input.dashing = false
	input.velocity = Vector2.ZERO
	_hold(ctx, input, 30, "dash_exit", "locomotion")
	for action in _actions_of(skin):
		_play_action(ctx, input, action)
	rig.get_parent().queue_free()
	for dir: float in [1.0, -1.0]:
		var corpse := _spawn(skin, "", weapon)
		if corpse == null:
			continue
		var dead := RigInput.new()
		_reset(dead, corpse, facing)
		var dctx := {"char": skin, "facing": facing, "kind": "game", "rig": corpse}
		_hold(dctx, dead, 20, "", "")
		dead.dead = true
		dead.death_dir = dir
		dead.death_force = 1.0
		_hold(dctx, dead, 90, "death_%s" % ("front" if dir > 0 else "back"), "death", false)
		corpse.get_parent().queue_free()


func _actions_of(skin: String) -> PackedStringArray:
	var names := PackedStringArray()
	var actions: Variant = RigLibrary.load_json(HumanoidAnimator.ACTIONS_PATH).get("actions", {})
	if typeof(actions) != TYPE_DICTIONARY:
		return names
	var owners := [skin]
	for file in DirAccess.get_files_at("res://data/enemies"):
		var data := load("res://data/enemies/" + file) if file.ends_with(".tres") else null
		if data != null and "rig_skin" in data and str(data.rig_skin) == skin:
			owners.append(file.get_basename())
	for key: String in actions:
		var owner := key.get_slice(".", 0)
		if owner in owners and not (skin == PlayerVisual.SKIN_ID and key.contains(".melee_")):
			names.append(key)  # 主角近戰在 --mode=melee 用真的出招量
	return names


func _play_action(ctx: Dictionary, input: RigInput, action: String) -> void:
	var def: Dictionary = (RigLibrary.load_json(HumanoidAnimator.ACTIONS_PATH)["actions"] as Dictionary)[action]
	var duration := maxf(0.05, float(def.get("duration", 0.5)))
	input.action = StringName(action)
	var frames := int(ceil((duration + 0.3) / DT))
	var t := 0.0
	var seq := _seq_begin(ctx, "action:" + action.get_slice(".", 1), "action", true, ACTION_POP_SCALE)
	for i in frames:
		input.action_t = clampf(t / duration, 0.0, 1.0)
		ctx["rig"].animate(DT, input)
		_seq_step(seq)
		t += DT
	_seq_end(seq)
	input.action = &""
	input.action_t = 0.0
	_hold(ctx, input, 30, "after:" + action.get_slice(".", 1), "action")


func _reset(input: RigInput, rig: CharacterRig, facing: int) -> void:
	input.facing = facing
	input.on_floor = true
	input.aim_dir = Vector2(facing, 0)
	input.velocity = Vector2.ZERO
	input.shield_forward = rig.skin_id == "enforcer"
	input.two_handed = rig.skin_id != "enforcer" and not rig.weapon_def().is_empty()


## 播 frames 格；label 空字串＝只推進不記錄。一次性事件只在第一格有效。
func _hold(ctx: Dictionary, input: RigInput, frames: int, label: String, category: String, grounded := true) -> void:
	var seq := _seq_begin(ctx, label, category, grounded, 1.0) if not label.is_empty() else {}
	for i in frames:
		ctx["rig"].animate(DT, input)
		input.hurt = false
		input.recoil = 0.0
		input.jumped = false
		input.landed = 0.0
		input.dash_started = false
		if not seq.is_empty():
			_seq_step(seq)
	if not seq.is_empty():
		_seq_end(seq)


# ---------------------------------------------------------------- NPC／過場演員

func _npc_rig(skin: String, facing: int) -> void:
	var data: Dictionary = RigLibrary.load_json("res://art/rigs/npc_animations.json")
	var rig := _spawn(skin, "npc", "")
	if rig == null:
		return
	var input := RigInput.new()
	_reset(input, rig, facing)
	input.two_handed = false
	var ctx := {"char": skin, "facing": facing, "kind": "npc", "rig": rig}
	var animator := rig.animator as NpcAnimator
	for key: String in (data.get("transitions", {}) as Dictionary):
		if not key.contains(">"):
			continue
		input.npc_pose = StringName(key.get_slice(">", 0))
		_hold(ctx, input, 90, "", "")
		input.npc_pose = StringName(key.get_slice(">", 1))
		_hold(ctx, input, 100, "transition:" + key, "transition", key.get_slice(">", 1) not in ["lie", "lie_pillow", "carried", "sit"])
	for pose: String in (data.get("poses", {}) as Dictionary):
		input.npc_pose = StringName(pose)
		_hold(ctx, input, 120, "", "")
		_hold(ctx, input, 40, "pose:" + pose, "pose", pose not in ["lie", "lie_pillow", "carried", "sit", "lean", "rest"])
	input.npc_pose = &"stand"
	_hold(ctx, input, 90, "", "")
	for overlay: String in ["talk", "listen", "wave"]:
		input.set(overlay + "ing" if overlay != "wave" else "waving", true)
		_hold(ctx, input, 60, "overlay:" + overlay, "overlay")
		input.set(overlay + "ing" if overlay != "wave" else "waving", false)
	input.talking = false
	input.listening = false
	for loop: String in (data.get("loops", {}) as Dictionary):
		input.npc_loop = StringName(loop)
		_hold(ctx, input, 120, "loop:" + loop, "loop")
		input.npc_loop = &""
		_hold(ctx, input, 40, "", "")
	for gesture: String in (data.get("gestures", {}) as Dictionary):
		if animator == null or not animator.play_gesture(StringName(gesture)):
			continue
		_hold(ctx, input, 90, "gesture:" + gesture, "gesture")
		_hold(ctx, input, 30, "", "")
	rig.get_parent().queue_free()


# ---------------------------------------------------------------- 主角近戰（真的出招）

func _melee() -> void:
	var data := NewEnemiesSuite.arena_data()
	data.chapter = &"ch1_kasa"
	await open_arena("", 12.0, data)
	Engine.max_physics_steps_per_frame = 1
	for weapon_id: String in ["blade", "dagger", "glaive", "maul", "whip"]:
		var weapon := load("res://data/weapons/melee/melee_%s.tres" % weapon_id) as WeaponData
		var set := MeleeData.set_of(weapon)
		var moves: Array = set.combo()
		if not set.extension_attack().is_empty():
			moves.append(set.extension_attack())
		if not set.hold().is_empty():
			moves.append(str(set.hold()["attack"]))
		for facing in _facings:
			for id: Variant in moves:
				player._interrupt_melee()
				player.loadout.reset(weapon)
				player._melee_cooldown_left = 0.0
				player._melee_combo_left = 0.0
				place_player(12.0)
				player.facing = facing
				player.aim_dir = Vector2(facing, 0)
				AimInput.using_gamepad = true
				AimInput._last_stick_dir = Vector2(facing, 0)
				await settle(40)
				if not player._start_melee_attack(false):
					continue
				player._melee_attack = set.attack(str(id), str(id) == set.extension_attack())
				var ctx := {"char": "rin", "facing": facing, "kind": "melee", "rig": player._visual.rig}
				var seq := _seq_begin(ctx, "melee:%s/%s" % [weapon_id, id], "melee", true, ACTION_POP_SCALE)
				var tail := 0
				var guard := 0
				while (player.melee_pose_progress() >= 0.0 or tail < 20) and guard < 400:
					await get_tree().physics_frame
					await get_tree().process_frame
					guard += 1
					if player.melee_pose_progress() < 0.0:
						tail += 1
					_seq_step(seq)
				_seq_end(seq)
	await finish()


# ---------------------------------------------------------------- 過場

func _cutscenes() -> void:
	var ids := PackedStringArray()
	for id: String in Story.scene_ids():
		var scene: Dictionary = Story._scenes[id]
		if str(scene.get("mode", "")) != "animated" or bool(scene.get("overlay", false)):
			continue
		if not _only_scenes.is_empty() and id not in _only_scenes:
			continue
		ids.append(id)
	for i in ids.size():
		if i % _shard.y != _shard.x:
			continue
		var id := ids[i]
		var player := CutscenePlayer.new()
		add_child(player)
		player.play(StringName(id), Story._scenes[id])
		var seqs := {}
		var frame := 0
		while is_instance_valid(player) and player.is_running() and frame < 60 * 240:
			await get_tree().process_frame
			if not is_instance_valid(player):
				break
			frame += 1
			if frame % 45 == 0:
				player._advance_requested = true
				if player.choice_active():
					player.choose(0)  # 選項一律選第一個，過場照常播完
			var actors: Array[Dictionary] = []
			for actor_id: StringName in player._actors:
				var actor: CutsceneActor = player._actors[actor_id]
				if not is_instance_valid(actor) or actor.rig == null or not actor.is_visible_in_tree():
					continue
				# ground_y 是演員在舞台裡的本地 y，要換成和骨頭同一個世界座標
				var ground := actor.global_position.y
				if is_finite(actor.ground_y) and actor.get_parent() is Node2D:
					ground = ((actor.get_parent() as Node2D).global_transform * Vector2(actor.position.x, actor.ground_y)).y
				actors.append({"id": str(actor_id), "rig": actor.rig, "ground": ground, "facing": actor.facing, "pose": str(actor.pose),
						"busy": actor.hand_targets_active(), "order": actor.get_index(), "z": _abs_z(actor)})
				var key := str(actor_id)
				if not seqs.has(key):
					seqs[key] = _seq_begin({"char": actor.rig.skin_id, "facing": actor.facing, "kind": "cutscene", "rig": actor.rig}, "cutscene:%s/%s" % [id, key], "cutscene", true, 1.0)
				_seq_step(seqs[key], false)
			if _capture_frames.has(frame):
				await _save_frame(_capture_frames[frame])
			if frame % _every == 0 and not actors.is_empty() and _mode != "capture":
				_write_sample({"seq": "cutscene:" + id, "cat": "cutscene", "scene": id, "where": player._current_where, "f": frame}, actors)
		for key: String in seqs:
			_seq_end(seqs[key])
		if is_instance_valid(player):
			if player.is_running():
				player.skip()
			await get_tree().process_frame
			if is_instance_valid(player):
				player.queue_free()
		await settle(3)


func _abs_z(item: CanvasItem) -> int:
	var z := 0
	var node: Node = item
	while node is CanvasItem:
		z += (node as CanvasItem).z_index
		if not (node as CanvasItem).z_as_relative:
			break
		node = node.get_parent()
	return z


# ---------------------------------------------------------------- 實際畫面（最差的幾張）

## --mode=capture --list=<json>：[{"file","line","out","scene"?, "f"?}]。過場照同樣的節奏重播、在那一格拍；其他的用記錄下來的
## 骨頭姿勢重建，放大到過場倍率 3.4 拍（Forward+ 原生視窗，不能 --headless）。
func _capture_list() -> void:
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string(_list_path()))
	_convert = _make_converter()
	var by_scene := {}
	for entry: Dictionary in list:
		if entry.has("scene") and entry["scene"] != null:
			if not by_scene.has(entry["scene"]):
				by_scene[entry["scene"]] = {}
			by_scene[entry["scene"]][int(entry["f"])] = str(entry["out"])
		else:
			await _replay_pose(entry)
	for scene: String in by_scene:
		_only_scenes = [scene]
		_capture_frames = by_scene[scene]
		_shard = Vector2i(0, 1)
		await _cutscenes()
	_capture_frames = {}


func _list_path() -> String:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--list="):
			return argument.trim_prefix("--list=")
	return ""


func _replay_pose(entry: Dictionary) -> void:
	var file := FileAccess.open(str(entry["file"]), FileAccess.READ)
	var sample: Dictionary = {}
	var index := 0
	while not file.eof_reached():
		var line := file.get_line()
		if index == int(entry["line"]):
			sample = JSON.parse_string(line)
			break
		index += 1
	if sample.is_empty():
		return
	var stage := Node2D.new()
	add_child(stage)
	stage.add_child(LightKit.create_environment())
	var bg := ColorRect.new()
	bg.color = Color("2a3140")
	bg.size = Vector2(4000, 4000)
	bg.position = Vector2(-2000, -2000)
	bg.z_index = -100
	stage.add_child(bg)
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for actor: Dictionary in sample["actors"]:
		var holder := Node2D.new()
		holder.scale = Vector2.ONE * 3.4
		stage.add_child(holder)
		var rig := CharacterRig.new()
		holder.add_child(rig)
		if not rig.setup(str(actor["skin"]), "npc"):
			continue
		rig.facing = -1 if bool(actor["flip"]) else 1
		var names := {}
		for part: Dictionary in actor["parts"]:
			names[part["n"]] = true
		for part in rig._parts:
			part.visible = names.has(str(part.name))
		for bone in rig.bone_order():
			var b: Array = actor["bones"].get(str(bone), [])
			if b.is_empty():
				continue
			var x_axis := Vector2(b[2], b[3])
			var y_axis := Vector2(-b[3], b[2]) * (-1.0 if bool(actor["flip"]) else 1.0)
			rig.bone(bone).global_transform = holder.global_transform * Transform2D(x_axis, y_axis, Vector2(b[0], b[1]))
			var p: Vector2 = holder.global_transform * Vector2(b[0], b[1])
			lo = lo.min(p)
			hi = hi.max(p)
		rig.refresh_limbs()
		var floor_line := Line2D.new()
		floor_line.points = PackedVector2Array([holder.global_transform * Vector2(-400, actor["ground"]), holder.global_transform * Vector2(400, actor["ground"])])
		floor_line.width = 3.0
		floor_line.default_color = Color("56607a")
		floor_line.z_index = -50
		stage.add_child(floor_line)
	var camera := Camera2D.new()
	camera.position = (lo + hi) * 0.5
	stage.add_child(camera)
	camera.make_current()
	for i in 4:
		await get_tree().process_frame
	await _save_frame(str(entry["out"]))
	stage.queue_free()
	await get_tree().process_frame


func _make_converter() -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = get_viewport().get_texture().get_size()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var view := TextureRect.new()
	view.texture = get_viewport().get_texture()
	view.size = Vector2(viewport.size)
	var shader := Shader.new()
	shader.code = "shader_type canvas_item; void fragment() { vec3 c = clamp(texture(TEXTURE, UV).rgb, 0.0, 1.0); COLOR = vec4(mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c)), 1.0); }"
	var material := ShaderMaterial.new()
	material.shader = shader
	view.material = material
	viewport.add_child(view)
	add_child(viewport)
	return viewport


## 轉換用的 SubViewport 顯示的是前一格的畫面：多等一格再讀。
func _save_frame(path: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := _convert.get_texture().get_image()
	image.save_png(path)
	print("MOTION_ATLAS_CAPTURE ", path)


# ---------------------------------------------------------------- 故意改壞的對照

func _controls() -> void:
	for control: String in ["base", "ankle", "elbow_reverse", "knee_reverse", "legs_merge", "far_arm_front", "hand_face", "float", "sink", "com", "pop", "pair"]:
		var rig := _spawn("rin", "npc", "")
		var input := RigInput.new()
		_reset(input, rig, 1)
		input.two_handed = false
		var ctx := {"char": "rin", "facing": 1, "kind": "control", "rig": rig}
		_hold(ctx, input, 60, "", "")
		var other: CharacterRig = null
		if control == "pair":
			other = _spawn("egret", "npc", "", Vector2(4, 0))
			var other_input := RigInput.new()
			_reset(other_input, other, -1)
			for i in 60:
				other.animate(DT, other_input)
		var seq := _seq_begin(ctx, "control:" + control, "control", true, 1.0)
		for i in 20:
			rig.animate(DT, input)
			_break(rig, control, i)
			_seq_step(seq, true, other)
		_seq_end(seq)
		rig.get_parent().queue_free()
		if other != null:
			other.get_parent().queue_free()
		await get_tree().process_frame


func _break(rig: CharacterRig, control: String, frame: int) -> void:
	match control:
		"ankle":
			rig.bone(&"foot_front").rotation += 1.75   # 小腿照原本，腳掌轉 100°：靴子立起來
		"elbow_reverse":  # 手肘往反方向折 50°（螢幕座標、朝右：屈曲是上臂到前臂逆時針）
			_bend(rig, &"arm_front_upper", &"arm_front_lower", &"hand_front", 0.9)
		"knee_reverse":  # 膝往前反折 50°
			_bend(rig, &"leg_front_upper", &"leg_front_lower", &"foot_front", -0.9)
		"legs_merge":
			for pair: Array in [[&"leg_back_upper", &"leg_front_upper"], [&"leg_back_lower", &"leg_front_lower"], [&"foot_back", &"foot_front"]]:
				rig.bone(pair[0]).global_transform = rig.bone(pair[1]).global_transform
		"far_arm_front":
			for bone: StringName in [&"arm_back_upper", &"arm_back_lower", &"hand_back"]:
				for child in rig.bone(bone).get_children():
					if child is CanvasItem and not child is Bone2D:
						(child as CanvasItem).z_index = 30
		"hand_face":  # 上臂舉到朝上、前臂往回折：手掌蓋在臉上
			var upper := rig.bone(&"arm_front_lower").global_position - rig.bone(&"arm_front_upper").global_position
			rig.bone(&"arm_front_upper").rotation += angle_difference(upper.angle(), Vector2(0.25, -1.0).angle())
			_bend(rig, &"arm_front_upper", &"arm_front_lower", &"hand_front", -2.7)
		"float":
			rig.get_parent().position.y = -8.0
		"sink":
			rig.get_parent().position.y = 8.0
		"com":  # 整個人以腳底為軸往前傾 26°，沒有東西撐：重心跑到腳尖外
			rig.get_parent().rotation = 0.45
		"pop":
			if frame == 10:
				rig.bone(&"arm_front_upper").rotation += 1.6
	rig.refresh_limbs()


## 對照用：把下段轉到「上段方向再轉 angle 弧度」（朝右、沒有鏡像的骨架）。
func _bend(rig: CharacterRig, a: StringName, b: StringName, c: StringName, angle: float) -> void:
	var upper := rig.bone(b).global_position - rig.bone(a).global_position
	var lower := rig.bone(c).global_position - rig.bone(b).global_position
	rig.bone(b).rotation += angle_difference(lower.angle(), upper.rotated(angle).angle())


# ---------------------------------------------------------------- 逐格量測與取樣

func _seq_begin(ctx: Dictionary, label: String, category: String, grounded: bool, pop_scale: float) -> Dictionary:
	return {"ctx": ctx, "label": label, "cat": category, "grounded": grounded, "frame": 0, "prev": {}, "pop": 0.0, "pop_bone": "",
			"pop_frame": -1, "pops": 0, "limit": POP_LIMIT * pop_scale}


func _seq_step(seq: Dictionary, sample := true, other: CharacterRig = null) -> void:
	var ctx: Dictionary = seq["ctx"]
	if not is_instance_valid(ctx["rig"]):
		return
	var rig: CharacterRig = ctx["rig"]
	var prev: Dictionary = seq["prev"]
	var flip := rig.get_global_transform().determinant() < 0.0
	for bone in rig.bone_order():
		if not GROUPS.has(bone):
			continue
		var angle := rig.bone(bone).global_rotation
		if flip:
			angle = PI - angle
		if prev.has(bone):
			var step := absf(angle_difference(prev[bone], angle))
			if step > float(seq["pop"]):
				seq["pop"] = step
				seq["pop_bone"] = str(bone)
				seq["pop_frame"] = seq["frame"]
			if step > float(seq["limit"]):
				seq["pops"] += 1
		prev[bone] = angle
	if sample and int(seq["frame"]) % _every == 0:
		var actors: Array[Dictionary] = [{"id": ctx["char"], "rig": rig, "ground": rig.get_parent().global_position.y if ctx["kind"] != "melee" else player.global_position.y,
				"facing": ctx["facing"], "pose": seq["label"], "busy": false, "order": 0, "z": 0}]
		if ctx["kind"] == "control":
			actors[0]["ground"] = 0.0
		if other != null:
			actors.append({"id": other.skin_id, "rig": other, "ground": 0.0, "facing": -1, "pose": "stand", "busy": false, "order": 1, "z": 0})
		_write_sample({"seq": seq["label"], "cat": seq["cat"], "char": ctx["char"], "facing": ctx["facing"], "kind": ctx["kind"],
				"grounded": seq["grounded"], "f": seq["frame"]}, actors)
	seq["frame"] += 1


func _seq_end(seq: Dictionary) -> void:
	var ctx: Dictionary = seq["ctx"]
	_file.store_line(JSON.stringify({"kind": "seq", "seq": seq["label"], "cat": seq["cat"], "char": ctx["char"], "facing": ctx["facing"],
			"frames": seq["frame"], "pop": snappedf(float(seq["pop"]), 0.001), "pop_bone": seq["pop_bone"], "pop_frame": seq["pop_frame"],
			"pops": seq["pops"], "limit": seq["limit"]}))


func _write_sample(meta: Dictionary, actors: Array[Dictionary]) -> void:
	var out_actors: Array = []
	for entry in actors:
		out_actors.append(_actor_state(entry))
	meta["kind"] = "sample"
	meta["actors"] = out_actors
	_file.store_line(JSON.stringify(meta))
	_samples += 1


func _actor_state(entry: Dictionary) -> Dictionary:
	var rig: CharacterRig = entry["rig"]
	var bones := {}
	for bone in rig.bone_order():
		var xf := rig.bone(bone).global_transform
		var rest := rig.bone(bone).rest.get_rotation()
		bones[str(bone)] = [snappedf(xf.origin.x, 0.01), snappedf(xf.origin.y, 0.01), snappedf(xf.x.x, 0.0001), snappedf(xf.x.y, 0.0001),
				snappedf(rig.bone(bone).rotation - rest, 0.0001)]
	var skinned := {}
	for geometry: Dictionary in rig.active_pose_mesh_geometries():
		skinned[(geometry["mesh"] as Object).get_instance_id()] = geometry["vertices"]
	var skeleton_xf: Transform2D = rig._skeleton.global_transform
	var dfs := _dfs_order(rig)
	var parts: Array = []
	for part in rig._parts:
		if not is_instance_valid(part) or not part.is_visible_in_tree() or part.modulate.a * part.self_modulate.a < 0.05:
			continue
		var bone_name := _part_bone(rig, part)
		var record := {"g": GROUPS.get(bone_name, "torso"), "b": str(bone_name), "n": str(part.name),
				"z": [_abs_z(part), int(entry["order"]), int(dfs.get(part.get_instance_id(), 0))]}
		if part is Sprite2D:
			var sprite := part as Sprite2D
			var path := _texture_path(sprite.texture)
			if path.is_empty():
				continue
			var size := sprite.texture.get_size()
			var region := sprite.region_rect if sprite.region_enabled else Rect2(Vector2.ZERO, size)
			var frame_size := region.size / Vector2(maxi(1, sprite.hframes), maxi(1, sprite.vframes))
			var origin := sprite.offset - (frame_size * 0.5 if sprite.centered else Vector2.ZERO)
			var m := sprite.get_global_transform() * Transform2D(0.0, origin)
			record["t"] = path
			record["ts"] = [size.x, size.y]
			record["m"] = [m.x.x, m.x.y, m.y.x, m.y.y, m.origin.x, m.origin.y]
			record["r"] = [region.position.x, region.position.y, frame_size.x, frame_size.y]
			record["fl"] = [sprite.flip_h, sprite.flip_v]
		elif part is Polygon2D:
			var polygon := part as Polygon2D
			var path := _texture_path(polygon.texture)
			if path.is_empty() or polygon.uv.size() != polygon.polygon.size():
				continue
			var world := PackedFloat32Array()
			if skinned.has(part.get_instance_id()):
				for v: Vector2 in skinned[part.get_instance_id()]:
					var w := skeleton_xf * v
					world.append_array([w.x, w.y])
			else:
				var xf := polygon.get_global_transform()
				for v in RigPartMesh.drawn_points(polygon):
					var w := xf * (v + polygon.offset)
					world.append_array([w.x, w.y])
			var uv := PackedFloat32Array()
			for v in polygon.uv:
				uv.append_array([v.x, v.y])
			record["t"] = path
			record["ts"] = [polygon.texture.get_size().x, polygon.texture.get_size().y]
			record["v"] = world
			record["uv"] = uv
			record["tri"] = _triangles(polygon)
		else:
			continue
		parts.append(record)
	return {"id": entry["id"], "skin": rig.skin_id, "ground": entry["ground"], "facing": entry["facing"], "pose": entry["pose"],
			"busy": entry["busy"], "flip": rig.get_global_transform().determinant() < 0.0, "bones": bones, "parts": parts}


func _part_bone(rig: CharacterRig, part: CanvasItem) -> StringName:
	if part.get_parent() is Bone2D:
		return StringName(part.get_parent().name)
	var slot := StringName(str(part.name).get_slice("__", 1))
	var slot_data: Dictionary = rig._pose_slots.get(slot, {})
	var base: CanvasItem = slot_data.get("base")
	return StringName(base.get_parent().name) if base != null and base.get_parent() is Bone2D else &"chest"


func _texture_path(texture: Texture2D) -> String:
	if texture is CanvasTexture:
		texture = (texture as CanvasTexture).diffuse_texture
	return texture.resource_path if texture != null else ""


func _triangles(polygon: Polygon2D) -> PackedInt32Array:
	var key := polygon.get_instance_id()
	if _tri_cache.has(key) and (_tri_cache[key][0] as int) == polygon.polygon.size():
		return _tri_cache[key][1]
	var result := PackedInt32Array()
	if not polygon.polygons.is_empty():
		for poly: Variant in polygon.polygons:
			var indices := PackedInt32Array(poly)
			for i in range(1, indices.size() - 1):
				result.append_array([indices[0], indices[i], indices[i + 1]])
	else:
		result = Geometry2D.triangulate_polygon(polygon.uv)
	_tri_cache[key] = [polygon.polygon.size(), result]
	return result


## 同一個骨架裡零件的樹狀順序（z 相同時後面的畫在上面）。
func _dfs_order(rig: CharacterRig) -> Dictionary:
	var key := rig.get_instance_id()
	if _dfs_cache.has(key):
		return _dfs_cache[key]
	var order := {}
	var stack: Array[Node] = [rig]
	var index := 0
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		order[node.get_instance_id()] = index
		index += 1
		var children := node.get_children()
		children.reverse()
		for child in children:
			stack.append(child)
	_dfs_cache[key] = order
	return order
