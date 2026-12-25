class_name WeaponGrantStation
extends Node2D
## 章節武器取得的擺設（NE-433）：一個架子（WeaponGrantData.mount），劇情旗標成立後架上放著一把槍、旁邊一盞小燈；
## 走近出現互動提示，按互動鍵拿起：槍進武器欄並切換過去、凜看一眼槍並上膛、HUD 那一格亮起，第一次拿到時播一句台詞。
## 不停住遊戲、沒有全螢幕的東西。拿起的狀態跟著世界狀態保存（死亡、換區域、讀檔都記得），
## 槍同時寫進檢查點的裝備，退回比拿起更早的檢查點也不會弄丟。原點在架子底邊中點（地面）。

const REACH := Vector2(26.0, 48.0)
const PROMPT_RADIUS := 52.0
const REVEAL_TIME := 0.6
## 槍的發光層與小燈的亮度（泛光下不過曝）。
const GUN_GLOW := 1.4
## 架上的槍打得到的範圍（以槍為中心）。
const GUN_AREA := Rect2(-16.0, -5.0, 32.0, 10.0)

var grant: WeaponGrantData
var cell := Vector2i.ZERO
var taken := false

var _gun: Node2D
var _light: PointLight2D
var _prompt: WorldPrompt
var _player_ref := PlayerRef.new()


func configure(p_grant: WeaponGrantData, p_cell: Vector2i) -> void:
	grant = p_grant
	cell = p_cell


func _ready() -> void:
	if grant == null or grant.weapon == null:
		push_error("[WeaponGrantStation] 格 %s 沒有武器取得資料，已移除。" % [cell])
		queue_free()
		return
	if grant.mount != null:
		var mount := PropNode.new()
		mount.setup(grant.mount, Vector2(-grant.mount.size.x * 0.5, -grant.mount.size.y))
		add_child(mount)
		PropImpact.attach(mount)
	_gun = _build_gun()
	add_child(_gun)
	var parts: Array[Sprite2D] = []
	parts.assign(_gun.get_children())
	StruckLook.attach(_gun, GUN_AREA, &"metal", null, parts)   # 槍在架上震一下，不留痕跡
	_light = LightKit.create_point_light(grant.light_color, grant.light_radius, grant.light_energy, false)
	_light.position = Vector2(grant.rest_x, -grant.rest_height - 10.0)
	add_child(_light)
	_prompt = WorldPrompt.new()
	_prompt.text = grant.prompt_for(Story.language)
	_prompt.radius = PROMPT_RADIUS
	_prompt.offset = Vector2(0.0, -grant.rest_height - 22.0)
	_prompt.reach_check = interaction_available
	_prompt.interaction_owner = self
	add_child(_prompt)
	add_to_group(WorldState.GROUP)
	Story.framing.register_target(self)
	GameState.flag_changed.connect(_on_flag_changed)
	_apply_state(false)


## 槍：用手持的那張圖（比地上的小圖大、細節多），橫放在架上，加上發光層。
func _build_gun() -> Node2D:
	var root := Node2D.new()
	root.position = Vector2(grant.rest_x, -grant.rest_height)
	root.rotation_degrees = grant.rest_angle
	var definition := RigLibrary.weapon(grant.weapon.visual_id)
	if definition.is_empty():
		push_warning("[WeaponGrantStation] %s 的外觀 %s 不在 weapons.json，架上只放燈" % [grant.id, grant.weapon.visual_id])
		return root
	var base_dir := RigLibrary.WEAPONS_PATH.get_base_dir()
	var size := RigLibrary.vec2(definition.get("size"), Vector2(64, 24))
	var scale := float(definition.get("texture_scale", RigLibrary.weapons().get("texture_scale", 0.25)))
	var body := Sprite2D.new()
	body.texture = LitTextures.load_texture(base_dir.path_join(str(definition.get("file", ""))), Vector2i(size))
	body.scale = Vector2.ONE * scale
	root.add_child(body)
	var glow_texture := RigLibrary.optional_texture(base_dir.path_join(str(definition.get("glow", ""))))
	if glow_texture != null:
		var glow := Sprite2D.new()
		glow.texture = glow_texture
		glow.scale = body.scale
		glow.modulate = LightKit.glow(grant.weapon.color, GUN_GLOW)
		LightKit.mark_emissive(glow)
		root.add_child(glow)
	return root


## 還在等劇情旗標（架上沒有槍）。
func is_waiting() -> bool:
	return grant.requires_flag != &"" and not GameState.has_flag(grant.requires_flag)


func is_offered() -> bool:
	return not taken and not is_waiting()


func preview_available() -> bool:
	return false


## 槍在架上、主角站在架前（活著、沒在騎乘或講電話）時可以拿。
func interaction_available() -> bool:
	if not is_offered():
		return false
	var player := _player_ref.get_player(get_tree())
	if player == null or player.is_dead() or player.state == Player.State.MOUNTED or player.is_on_phone():
		return false
	var at := player.global_position - global_position
	return absf(at.x) <= REACH.x and absf(at.y) <= REACH.y


func _physics_process(_delta: float) -> void:
	if not is_offered() or get_tree().paused:
		return
	if Input.is_action_just_pressed(&"interact") and interaction_available() and Story.framing.is_interaction_target(self):
		take(_player_ref.get_player(get_tree()))


## 拿起槍：進武器欄並切換過去、寫進檢查點的裝備、短的回饋。回傳有沒有拿到。
func take(player: Player) -> bool:
	if player == null or not is_offered():
		return false
	var weapon := grant.weapon
	player.loadout.equip(weapon)
	var slot := player.loadout.find_slot(weapon.id)
	GameState.keep_weapon(weapon, player.loadout.weapon_in(Loadout.PRIMARY))
	taken = true
	_apply_state(true)
	Story.framing.interaction_started(self)
	if player._visual != null:
		player._visual.play_weapon_check()
	WeaponSounds.play(weapon, &"reload_done", -3.0)
	EventBus.pickup_notice_requested.emit(Pickup._pickup_text("picked") % weapon.display_name_for(Story.language), PickupKind.IRON)
	EventBus.weapon_acquired.emit(slot, grant.hint_for(Story.language))
	if grant.pickup_scene != &"" and Story.has_scene(grant.pickup_scene):
		Story.play(grant.pickup_scene, true)
	return true


func _on_flag_changed(flag: StringName, _value: Variant) -> void:
	if flag == grant.requires_flag:
		_apply_state(true)


## 依目前狀態顯示：槍與燈只在「架上有槍」時出現；旗標剛成立時淡入。
func _apply_state(animate: bool) -> void:
	var offered := is_offered()
	_light.visible = offered
	_prompt.enabled = offered
	if _gun.visible == offered:
		return
	_gun.visible = offered
	if offered and animate and is_inside_tree():
		_gun.modulate.a = 0.0
		create_tween().tween_property(_gun, "modulate:a", 1.0, REVEAL_TIME)
	else:
		_gun.modulate.a = 1.0


func state_key() -> String:
	return "weapon_grant@%d,%d" % [cell.x, cell.y]


func capture_state() -> Variant:
	return taken


func restore_state(state: Variant) -> void:
	taken = state == true
	_apply_state(false)
