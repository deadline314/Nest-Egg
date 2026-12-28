class_name CharacterRig
extends Node2D
## 骨架角色：依外觀定義（character.json）與骨架定義（humanoid.json）建立
## Skeleton2D／Bone2D，並把零件圖片掛到骨頭上；動作由 HumanoidAnimator 程式驅動。
##
## 美術替換：只要依 character.json 的 textures 尺寸與支點畫好同名 PNG 覆蓋即可。
## 原點在腳底；面向由 facing 控制（整個骨架水平翻轉）。

signal armor_broken(part_name: StringName)

const GLOW_INTENSITY := 2.4
## 受擊閃白只亮兩格，照真實的格數算：命中停頓時身體不動，閃白照樣熄掉，不會停在最亮的那一格。
## 量身上的光時，從腳底往上到身體中間（像素）。
const BODY_MIDDLE := 32.0
const FLASH_TIME := 2.0 / 60.0
## 受擊閃白亮度：一眼看得出挨打，臉和衣服的紋路還在。
const FLASH_BRIGHTNESS := 1.15
const BREAK_IMPULSE := Vector2(80, -170)
const DROP_LIFT := -60.0  # 手上的東西鬆手掉下來時先往上一點
const DISSOLVE_SHADER := preload("res://art/shaders/dissolve.gdshader")
const LIGHT_SHADER := preload("res://art/shaders/character_light.gdshader")
const EYE_BLINK_SCRIPT := preload("res://game/rig/eye_blink.gd")
## 動畫器登記表：名稱 → 類別（需要繼承 HumanoidAnimator，建構時收到骨架）。外觀定義的 animator 欄位或 setup 的 animator_kind 用這些名稱；
## 特殊角色（專屬骨架、專屬攻擊動作）在這裡加一行即可，不需要動其他角色。
static var ANIMATORS: Dictionary = {"humanoid": HumanoidAnimator, "npc": NpcAnimator}

static var _glow_shared: CanvasItemMaterial
## 開發工具與測試用：true 時新建的角色全部維持剛體零件（不做關節網格），用來並排比較修正前後。
static var force_rigid_limbs := false
## 量測用：NPC 也不用連續身體，照原本的零件組（和新的做法比較每格成本與畫面）。
static var force_plain_body := false

var skin_id := ""
## 外觀裡標了 carried_shield 的零件（手持盾）只在這個角色拿盾時才建；同一套外觀的其他角色不顯示（NE-475）。setup 之前設定。
var carried_shield := false
## Stage actors have their own full-bright canvas, outside the level's CanvasModulate.
var use_level_lighting := true
var _local_ambient_luma := 1.0
## 過場演員的發光層（鞋底霓虹、義肢燈）強度倍率：放大到過場倍率後同樣亮度的發光面積大很多，泛光會蓋過臉；
## 由演員依縮放設定，再乘上舞台環境光（暗的舞台發光也收一點）。1＝和關卡裡一樣。
var stage_glow_scale := 1.0:
	set(value):
		stage_glow_scale = clampf(value, 0.0, 1.0) if is_finite(value) else 1.0
		_apply_stage_glow()
## 鞋底沒電時鞋子剩下的亮度。
const UNLIT_SOLE := 0.42
var _soles_lit := true
var _glow_items: Array[CanvasItem] = []
var _glow_bases: Array[Color] = []
## 用敵人的補光倍率（LightKit.enemy_fill）而不是主角的；敵人的骨架設成 true。
var use_enemy_fill := false
## 這個人的補光再乘幾倍（NpcData.light_gain）。
var light_gain := 1.0
var animator: HumanoidAnimator  # 或它的子類別（NpcAnimator）
## 轉身的演出（NE-590）；null＝翻面就翻面。用 enable_turn() 打開，並在每格最後呼叫 present_turn()。
var turn: RigTurn
var _limbs_wait := false  ## 這一格還要轉身，四肢的網格等轉完再算一次就好
## 腳步聲（BG-132）：NAN＝不播（玩家自己領落腳事件播）；敵人、NPC、過場演員設成相對音量，每次腳掌著地依腳下地面播一聲，
## 離鏡頭中心越遠越小、FOOTSTEP_RANGE 外不播；全場其他角色的腳步每 FOOTSTEP_WINDOW 秒最多 FOOTSTEP_MAX 聲。
var footstep_db := NAN
const FOOTSTEP_RANGE := 300.0
const FOOTSTEP_QUIET_DB := -24.0
const FOOTSTEP_LOUD_DB := -14.0
const FOOTSTEP_WINDOW_MS := 200
const FOOTSTEP_MAX := 3
static var _recent_steps: PackedInt64Array = PackedInt64Array()
var _terrain: Terrain
## 轉身途中側面收窄的比例（1＝平常的寬度）；下一次設定 facing 時生效。
var turn_width := 1.0
var facing := 1:
	set(value):
		facing = 1 if value >= 0 else -1
		scale = Vector2(_base_scale * facing * turn_width, _base_scale)

var _base_scale := 1.0
var _texture_scale := 0.25
var _limb_zone := 0.3
var _limb_art: Dictionary[RigPartMesh, String] = {}  ## 肢體網格用的是哪張貼圖（姿勢專用的記它代替的那張），用來找關節另一側的那一半
var _skeleton: Skeleton2D
var _bones: Dictionary[StringName, Bone2D] = {}
var _rest: Dictionary[StringName, Vector2] = {}
var _parent: Dictionary[StringName, StringName] = {}
var _order: Array[StringName] = []
var _springs: Array[Dictionary] = []
var _sway_targets: Dictionary[StringName, Array] = {}
var _sway_angle: Dictionary[StringName, float] = {}
var hair: HairStrand  ## 會自己跟上的髮束；沒有設定的角色是 null，頭髮照骨頭整片轉
## 會脫落的零件，依脫落順序（先掉在前）；同一個 armor_order 的零件算同一步，一起脫落（例如夾克的四片、前後腿的同一段絲襪）。
var _armor: Array[Array] = []
## 衣物底下的破損層（character.json 零件的 under）：完整衣物都在時被蓋住，不需要畫，第一片脫落後才顯示。
var _under: Array[CanvasItem] = []
## 零件與它們的原始明暗（補光倍率套用在 self_modulate 上，發光層不受影響）。
var _parts: Array[CanvasItem] = []
## Reflective held objects share lighting, but are not body/armor/hurt/bounds parts.
var _attachments: Array[WeakRef] = []
var _attachment_tints: Array[Color] = []
## Validated pose alternatives keyed by the logical parts[].name (not the texture alias).
## A slot keeps the armor-controlled base visibility separately from the currently selected node.
var _pose_slots: Dictionary[StringName, Dictionary] = {}
var _pose_slot_by_base_id: Dictionary[int, StringName] = {}
var _pose_sets: Dictionary[StringName, Dictionary] = {}
var _active_pose_set: StringName = &""
var _pose_rest_snapshot: Dictionary[StringName, Transform2D] = {}
## 做成可彎曲網格的肢體零件（RigPartMesh；也在 _parts 裡）：每格動畫之後依骨頭姿勢重算關節附近的頂點。
var _meshes: Array[RigPartMesh] = []
var _bone_watches: Dictionary[Bone2D, RigPartMesh.BoneWatch] = {}
## 連續的身體（NE-585）：只有 NPC 動畫器的人形有；null＝舊的剛體軀幹（主角與敵人的戰鬥骨架）。
var _soft_body: SoftBody
var _body_meshes: Array[RigBodyMesh] = []
var _rest_at: Dictionary[StringName, Vector2] = {}  ## 骨頭 → 靜止時在骨架上的位置
var _hand_grips: Array[Dictionary] = []
var _hair_parts: Array[CanvasItem] = []
var _hair_ahead := false  # 換槍托時馬尾畫在遠側袖子前面：手肘往後，袖子才不會蓋住頭髮
## 後手這一格有沒有握到近戰武器的桿子（動畫器算完手臂後寫入，下一格換成握拳的手）。
var second_hand_on_weapon := false
## Optional head-only eye state. All textures are resolved once during setup; animation only swaps cached references.
var _eye_blink: RefCounted
var _eye_part: Sprite2D
var _eye_glow: Sprite2D
var _eye_open_texture: Texture2D
var _eye_half_texture: Texture2D
var _eye_closed_texture: Texture2D
var _eye_open_glow: Texture2D
var _eye_half_glow: Texture2D
var _eye_closed_glow: Texture2D
var _eye_state: StringName = &"open"
## 演出用的固定表情（character.json eye_states.expressions：名稱→頭部貼圖）；_expression 不是空的時候不眨眼，頭一直是那張。
var _expressions: Dictionary = {}
var _expression: StringName = &""
var _part_tints: PackedFloat32Array = PackedFloat32Array()
var _dissolve_material: ShaderMaterial
## 零件與武器共用的受光材質（每盞光有亮度上限、不被補光倍率放大；NE-213）。
var _light_material: ShaderMaterial
var _light_cap := LightKit.CHARACTER_LIGHT_CAP_MAX
var _fill := 1.0
var _safe_lift := 0.0
var _armor_visible := 0
var _armor_ratio := 1.0
var _health_worn := 1.0
## 最外層由誰決定：FOLLOWS 照生命（平常）、WORN 穿好、OFF 脫下來了。
enum OuterLayer { FOLLOWS, WORN, OFF }
var _outer_layer := OuterLayer.FOLLOWS
var _armor_debris := true
var _bare_shoulder := Vector2.ZERO
var _shoulder_bare := false
## 外觀資料 light_cap_scale：單盞光的亮度上限再乘這個倍率。白色裝甲用，免得槍光與燈疊起來整片發白。
var _light_cap_scale := 1.0
var _weapon_root: Node2D
var _weapon_sprite: Sprite2D
var _weapon_glow: Sprite2D
var _weapon_def: Dictionary = {}
var _weapon_scale := 0.25
var _anchor_bone: StringName = &"chest"
var _anchor_pos := Vector2.ZERO
var _anchor_reach := 8.0
var _flash_timer: SceneTreeTimer
var _valid := false


## 建立骨架與零件。回傳 false 代表定義缺失（會記錄錯誤，節點仍可安全存在）。
## animator_kind：空字串＝依外觀定義（character.json 的 animator，沒寫就是人形）；"npc"＝NPC 動畫器（場景人物與過場演員用）。
func setup(p_skin_id: String, animator_kind := "") -> bool:
	skin_id = p_skin_id
	_pose_slots.clear()
	_pose_slot_by_base_id.clear()
	_pose_sets.clear()
	_active_pose_set = &""
	_pose_rest_snapshot.clear()
	var skin := RigLibrary.character(skin_id)
	if skin.is_empty():
		return false
	_bare_shoulder = RigLibrary.vec2(skin.get("bare_shoulder"))
	_shoulder_bare = false
	var debris_setting = skin.get("armor_debris", true)
	_armor_debris = true
	if typeof(debris_setting) == TYPE_BOOL:
		_armor_debris = debris_setting
	else:
		push_warning("[CharacterRig] %s/armor_debris must be a boolean; using true" % skin_id)
	var cap_scale: Variant = skin.get("light_cap_scale", 1.0)
	_light_cap_scale = 1.0
	if (cap_scale is float or cap_scale is int) and is_finite(float(cap_scale)) and float(cap_scale) >= 0.2 and float(cap_scale) <= 1.0:
		_light_cap_scale = float(cap_scale)
	else:
		push_warning("[CharacterRig] %s/light_cap_scale must be 0.2 to 1.0; using 1.0" % skin_id)
	var skeleton_def := RigLibrary.load_json(str(skin.get("rig", "")))
	if skeleton_def.is_empty():
		return false
	_base_scale = float(skin.get("scale", 1.0))
	_texture_scale = float(skin.get("texture_scale", 0.25))
	_limb_zone = clampf(float(skeleton_def.get("limb_zone", skin.get("limb_zone", 0.3))), 0.05, 0.6)
	facing = facing
	_light_material = ShaderMaterial.new()
	_light_material.shader = LIGHT_SHADER
	var kind := animator_kind if animator_kind != "" else str(skin.get("animator", "humanoid"))
	if not ANIMATORS.has(kind):
		push_warning("[CharacterRig] %s 的 animator「%s」沒有登記（有：%s），改用人形動畫器。" % [skin_id, kind, ", ".join(ANIMATORS.keys())])
		kind = "humanoid"
	var soft := kind == "npc" and not force_rigid_limbs and not force_plain_body and SoftBody.suits(skeleton_def)
	_build_skeleton(SoftBody.extend(skeleton_def, skin_id, SoftBody.has_skirt(skin)) if soft else skeleton_def)
	if soft:
		_soft_body = SoftBody.new()
		_soft_body.setup(_rest_at, skin_id)
	_build_parts(skin)
	_build_pose_parts(skin)
	_blend_joints()
	for mesh in _body_meshes:
		mesh.bind(_skeleton)
	_rest_at.clear()  # 只有建網格時用得到
	animator = (ANIMATORS[kind] as GDScript).new(self)
	_valid = true
	return true


func is_valid() -> bool:
	return _valid


# ---------------------------------------------------------------------------
# 骨頭存取（動畫器使用）
# ---------------------------------------------------------------------------

func bone(name: StringName) -> Bone2D:
	return _bones.get(name)


func has_bone(name: StringName) -> bool:
	return _bones.has(name)


func rest(name: StringName) -> Vector2:
	return _rest.get(name, Vector2.ZERO)


func parent_of(name: StringName) -> StringName:
	return _parent.get(name, &"")


func bone_order() -> Array[StringName]:
	return _order


## 軀幹是不是連續的身體（有胸椎、肩胛與呼吸骨頭）。
func has_soft_body() -> bool:
	return _soft_body != null


func body_meshes() -> Array[RigBodyMesh]:
	return _body_meshes


## 現在固定著的表情（空＝平常）。
func expression() -> StringName:
	return _expression


## 眨一下眼：人把視線移開時常會同時眨眼。閉眼中或沒有眨眼圖的外觀不做事。
func blink() -> void:
	if _eye_blink != null:
		_eye_blink.blink_now()


## 站立時持槍基準點（武器掛點）離腳底的高度（世界像素）；瞄準的起點用它，準星才和手上的槍同高。
func anchor_height() -> float:
	var y := _anchor_pos.y
	var bone_name := _anchor_bone
	while bone_name != &"":
		y += _rest.get(bone_name, Vector2.ZERO).y
		bone_name = _parent.get(bone_name, &"")
	return -y * _base_scale


## 骨架整體縮放（不含面向的正負號）。
func body_scale() -> float:
	return _base_scale


## 骨架定義的次級動態（彈簧）設定；沒有定義時為空陣列（動畫器改用預設）。
func springs() -> Array[Dictionary]:
	return _springs


## 區域擺動的彈簧（springs 裡有 warp 的項目）：零件圖上的一個區域繞根部彎，不需要自己的骨頭。資料不完整就不收。
## warp.part 是一張貼圖；warp.parts 是好幾張疊在一起、要一起彎的貼圖（例如軀幹的裝甲層與底層，NE-257 胸口）。
## warp.pad 是圖片四邊多留幾個像素（預設 24）：長大衣的下襬擺得遠，不留就會被圖片邊界切掉（NE-603）。
## warp.bounded＝true 時只彎根部到末端這一段，超過末端逐漸回到不動（胸口下方的腰不能跟著轉）。
func _valid_sway(entry: Dictionary) -> bool:
	var warp: Variant = entry.get("warp")
	if str(entry.get("id", "")).is_empty() or typeof(warp) != TYPE_DICTIONARY:
		return false
	var from := RigLibrary.vec2(warp.get("from"), Vector2.INF)
	var to := RigLibrary.vec2(warp.get("to"), Vector2.INF)
	var width: Variant = warp.get("width")
	return not sway_textures(warp).is_empty() and from.is_finite() and to.is_finite() and from.distance_to(to) >= 1.0 		and typeof(width) in [TYPE_INT, TYPE_FLOAT] and float(width) > 0.0


## 擺動區域要套用的貼圖名稱（part 與 parts 合併，去掉空字串）。
static func sway_textures(warp: Dictionary) -> PackedStringArray:
	var names := PackedStringArray()
	if not str(warp.get("part", "")).is_empty():
		names.append(str(warp["part"]))
	var many: Variant = warp.get("parts", [])
	if typeof(many) == TYPE_ARRAY:
		for item: Variant in many:
			if typeof(item) == TYPE_STRING and not str(item).is_empty() and not names.has(str(item)):
				names.append(str(item))
	return names


## 把彈簧目前的角度交給它的區域（HumanoidAnimator 每格呼叫）。沒有這個 id 就什麼也不做。
func set_sway(id: StringName, angle: float) -> void:
	_sway_angle[id] = angle
	for target: Array in _sway_targets.get(id, []):
		(target[0] as CanvasItem).set_instance_shader_parameter(target[1], Vector2(target[2], angle))


## 零件建好之後，把每個區域擺動接到使用那張貼圖的零件上（一個零件最多兩個區域）。
func _bind_sway(skin: Dictionary) -> void:
	var used: Dictionary[int, int] = {}
	var bounds_of: Dictionary[int, Vector2] = {}
	for spring in _springs:
		if not spring.has("warp"):
			continue
		var warp: Dictionary = spring["warp"]
		var textures := sway_textures(warp)
		var bounded := bool(warp.get("bounded", false))
		var found := false
		for i in _parts.size():
			var part := _parts[i]
			if not (part is Sprite2D or part is RigPartMesh) or not textures.has(str((skin.get("parts", []) as Array)[i].get("texture", ""))):
				continue
			var slot := int(used.get(part.get_instance_id(), 0))
			if slot >= 2:
				push_warning("[CharacterRig] %s 的零件 %s 已經有兩個擺動區域，略過 %s" % [skin_id, part.name, spring["id"]])
				continue
			used[part.get_instance_id()] = slot + 1
			var from := RigLibrary.vec2(warp["from"])
			var to := RigLibrary.vec2(warp["to"])
			var names: Array = ["sway_a", "sway_a_shape"] if slot == 0 else ["sway_b", "sway_b_shape"]
			# Mesh UVs already follow weighted vertices; expanding every vertex as a sprite corner tears the mesh.
			part.set_instance_shader_parameter("sway_padding", 0.0 if part is RigPartMesh else maxf(24.0, float(warp.get("pad", 24.0))))
			part.set_instance_shader_parameter(names[0], Vector4(from.x, from.y, to.x, to.y))
			part.set_instance_shader_parameter(names[1], Vector2(float(warp["width"]), 0.0))
			if bounded:
				var bounds: Vector2 = bounds_of.get(part.get_instance_id(), Vector2.ZERO)
				bounds[slot] = 1.0
				bounds_of[part.get_instance_id()] = bounds
				part.set_instance_shader_parameter("sway_bounds", bounds)
			if not _sway_targets.has(StringName(str(spring["id"]))):
				_sway_targets[StringName(str(spring["id"]))] = []
			(_sway_targets[StringName(str(spring["id"]))] as Array).append([part, names[1], float(warp["width"])])
			found = true
		if not found:
			push_warning("[CharacterRig] %s 的擺動區域 %s 找不到用貼圖 %s 的圖片零件" % [skin_id, spring["id"], ", ".join(textures)])


func weapon_anchor() -> Array:
	return [_anchor_bone, _anchor_pos, _anchor_reach]


func weapon_def() -> Dictionary:
	return _weapon_def


func weapon_scale() -> float:
	return _weapon_scale


func weapon_root() -> Node2D:
	return _weapon_root


## 握點相對手腕（骨架單位）；沒有握持變體的角色保持原有 IK。
func hand_grip_offset(hand: StringName) -> Vector2:
	for entry in _hand_grips:
		if entry["bone"] == hand and (entry["closed"] or entry.get("dropping", false)):
			return entry["offset"]
	return Vector2.ZERO


## 手握起來時的握點，不管現在是張著還是握著；沒有握持圖的手是零。
func closed_grip_offset(which: StringName) -> Vector2:
	var hand := &"hand_front" if which == &"front" else &"hand_back"
	for entry in _hand_grips:
		if entry["bone"] == hand:
			return entry["offset"]
	return Vector2.ZERO


## 握近戰武器的桿子時，桿子穿過拳頭的哪裡：握點加上部件的 shaft_offset（沒寫就是握點）。
## 後手的握點在虎口，是從下面托槍用的；握桿子照它放，整個拳頭會掛在桿子下面。
func shaft_grip_offset(hand: StringName) -> Vector2:
	for entry in _hand_grips:
		if entry["bone"] == hand and entry["closed"]:
			return entry["offset"] + entry["shaft"]
	return Vector2.ZERO


func has_hand_grip(which: StringName) -> bool:
	if which not in [&"front", &"back"]:
		return false
	var hand := &"hand_front" if which == &"front" else &"hand_back"
	for entry in _hand_grips:
		if entry["bone"] == hand:
			return true
	return false


## The selected grip's real world point; invalid hands never become an origin target.
func hand_contact_global(which: StringName) -> Vector2:
	if which not in [&"front", &"back"]:
		return Vector2.INF
	var id := &"hand_front" if which == &"front" else &"hand_back"
	var wrist := bone(id)
	return wrist.to_global(hand_grip_offset(id)) if wrist != null and _visible_hand_sprite(which) != null else Vector2.INF


## 骨架空間（未翻轉、未縮放）→ 世界座標。
func skeleton_to_global(point: Vector2) -> Vector2:
	return _skeleton.to_global(point) if _skeleton != null else global_position


# ---------------------------------------------------------------------------
# 動畫與外觀
# ---------------------------------------------------------------------------

func animate(delta: float, input: RigInput) -> void:
	if not _valid:
		return
	if turn != null:
		turn.before_pose(input.facing)
	facing = input.facing
	if _shown_share < 1.0:
		_put_between(1.0)  # 動畫器從真正的姿勢往下算，不從內插到一半的那一格
	_follow_lighting()
	_update_hand_grips(input)
	animator.update(delta, input)
	if hair != null:
		hair.step(delta, Vector2(input.velocity.x * facing, input.velocity.y), input.dead)
	if not is_nan(footstep_db):
		_play_footfalls()
	var scene_tree := get_tree()
	if scene_tree == null or not scene_tree.paused:
		_update_eye_states(delta, input)
	_limbs_wait = turn != null and turn.will_show()
	if not _limbs_wait:
		refresh_limbs()


## 姿勢停在上一格，只跟著場景的光與受擊閃白（NE-581：躺著不動的身體用）。
func hold() -> void:
	if _valid:
		_follow_lighting()


const VIEW_HEIGHT := 90.0  ## 人的身高（骨架單位）抓寬一點


## 整個人都在畫面外；margin 是離畫面邊緣多遠才算（畫面寬高的比例）。
func out_of_view(margin: float) -> bool:
	if not is_inside_tree():
		return false
	var screen := get_viewport_rect()
	var here := get_global_transform_with_canvas()
	var reach := screen.size * margin + Vector2.ONE * absf(here.get_scale().y) * VIEW_HEIGHT
	return not screen.grow_individual(reach.x, reach.y, reach.x, reach.y).has_point(here.origin)


func _follow_lighting() -> void:
	_apply_fill((LightKit.enemy_fill if use_enemy_fill else LightKit.character_fill) * light_gain if use_level_lighting else 1.0)
	if not use_level_lighting:
		_apply_light_cap(LightKit.character_light_cap_for(_local_ambient_luma, 1.0))
	elif is_inside_tree():
		_apply_light_cap(LightKit.shared_light_cap(get_tree(), global_position + Vector2(0.0, -BODY_MIDDLE), LightKit.enemy_light_cap if use_enemy_fill else LightKit.character_light_cap, LightKit.ambient_luma * _fill))


func _end_flash() -> void:
	_flash_timer = null
	if _light_material != null:
		_light_material.set_shader_parameter("hit_rim", Vector3.ZERO)
	if _skeleton != null:
		_skeleton.modulate = Color.WHITE
		_sync_attachments(_fill)


var _pose_before := PackedFloat32Array()


## 和上一次呼叫相比，變得最多的一根骨頭（或頭髮、衣襬）動了多少：轉角是弧度，位移以 100 像素當 1。第一次呼叫回傳 INF。
func pose_change() -> float:
	var now := PackedFloat32Array()
	for bone_name: StringName in _bones:
		var b := _bones[bone_name]
		now.append(b.rotation)
		now.append(b.position.x * 0.01)
		now.append(b.position.y * 0.01)
	for angle: float in animator.spring_angles():
		now.append(angle)
	var most := INF if now.size() != _pose_before.size() else 0.0
	if most == 0.0:
		for i in now.size():
			most = maxf(most, absf(now[i] - _pose_before[i]))
	_pose_from = _pose_before
	_pose_before = now
	return most


var _pose_from := PackedFloat32Array()
var _shown_share := 1.0


## 停在前兩次 pose_change() 之間的姿勢（0～1）：姿勢少算幾次，畫面上照樣每格都在動（NE-581）。
func show_between(share: float) -> void:
	if share != _shown_share and _pose_from.size() == _pose_before.size():
		_put_between(share)
		refresh_limbs()


func _put_between(share: float) -> void:
	_shown_share = share
	var i := 0
	for bone_name: StringName in _bones:
		var turn_from := _pose_from[i]
		var turn_to := _pose_before[i]
		var from := Vector2(_pose_from[i + 1], _pose_from[i + 2])
		var to := Vector2(_pose_before[i + 1], _pose_before[i + 2])
		if turn_from != turn_to:
			_bones[bone_name].rotation = lerpf(turn_from, turn_to, share)
		if from != to:
			_bones[bone_name].position = from.lerp(to, share) * 100.0
		i += 3


func _play_footfalls() -> void:
	var steps := animator.consume_footfalls()
	if steps <= 0:
		return
	var near := PropLoops.nearness_to_camera(self, FOOTSTEP_RANGE)
	if near <= 0.02 or not _step_slot_free():
		return
	var volume := footstep_db + lerpf(FOOTSTEP_QUIET_DB, FOOTSTEP_LOUD_DB, clampf(animator.gait_speed_ratio(), 0.0, 1.0)) + linear_to_db(near)
	Footsteps.play(_ground_surface(), &"step", volume)


## 全場其他角色的腳步加起來不超過上限（一群敵人一起走不會變成一片雜音）。
static func _step_slot_free() -> bool:
	var now := Time.get_ticks_msec()
	while not _recent_steps.is_empty() and now - _recent_steps[0] > FOOTSTEP_WINDOW_MS:
		_recent_steps.remove_at(0)
	if _recent_steps.size() >= FOOTSTEP_MAX:
		return false
	_recent_steps.append(now)
	return true


## 腳下不是地形時（鐵梯）由角色指定地面種類；空的就看地形。
var surface_override: StringName = &""


func _ground_surface() -> StringName:
	if surface_override != &"":
		return surface_override
	if _terrain == null or not is_instance_valid(_terrain):
		_terrain = get_tree().get_first_node_in_group(&"terrain") as Terrain if is_inside_tree() else null
	var material: StringName = _terrain.material_id_at(global_position + Vector2(0.0, 4.0)) if _terrain != null else &""
	return Footsteps.surface_for_material(material)


func refresh_weapon_aim(input: RigInput) -> void:
	if turn != null:  # 開火：上半身與槍立刻到位，子彈從畫面上的槍口出去
		turn.before_pose(input.facing)
		turn.snap_upper()
	facing = input.facing
	_update_hand_grips(input)
	animator.refresh_weapon_aim(input)


## 打開轉身的演出：讀這個角色的 turn.json（沒有就用預設，只做厚度位移）。
func enable_turn() -> void:
	if _valid and turn == null:
		turn = RigTurn.new(self)


## 骨架、兩隻手與武器都就位之後呼叫：把這一格畫成轉到一半的樣子。
func present_turn(delta: float, input: RigInput, kind: StringName, lag := 0.0) -> void:
	if turn == null:
		return
	turn.present(delta, input, kind, lag)
	if turn.is_active():
		refresh_limbs(true)
	elif _limbs_wait or turn.unblended:  # 剛轉完的那一格就算沒重算姿勢，網格也要接回來
		refresh_limbs()
	_limbs_wait = false


## 招式裡整個人轉一圈（RigTurn.present_spin）：骨架、兩隻手與武器都就位之後呼叫，取代這一格的 present_turn。
func present_spin(input: RigInput, angles: Vector3) -> void:
	turn.present_spin(input, angles)
	refresh_limbs(true)
	_limbs_wait = false


## 衣服與裝甲都還在身上（轉身的正面圖畫的是穿好的樣子）。
func wears_everything() -> bool:
	return _armor_visible == _armor.size()


## 轉身用的替換圖：{"bone", "hides": [零件名], "needs_armor", "fixed", "quarter": 圖, "front": 圖}，圖＝{"file", "size", "pivot", "texture_scale", "glow", "flip"}。
## quarter、front 可以只給一種，沒給的角度沿用側面圖；圖層與亮度跟著 hides 的第一個零件。
## 資料有問題時指出位置並回傳空字典，那一塊就沿用側面圖。
func make_turn_art(definition: Variant, where: String) -> Dictionary:
	var item: Dictionary = definition if definition is Dictionary else {}
	var host := _bones.get(StringName(str(item.get("bone", "")))) as Bone2D
	var hides: Array[CanvasItem] = []
	for part_name: Variant in item.get("hides", []):
		for part in _parts:
			if part.name == str(part_name):
				hides.append(part)
	if host == null or hides.is_empty():
		push_warning("[CharacterRig] %s 的 art 需要存在的 bone 與 hides：%s" % [where, item])
		return {}
	var sprites: Array[Sprite2D] = []
	var scales := PackedFloat32Array()
	var hidden: Array[Array] = []  # 每個角度各自藏起來的零件（背面的圖已經畫了馬尾）
	for view: String in ["quarter", "front", "back"]:
		hidden.append(hides.duplicate())
		if not item.has(view):
			sprites.append(null)
			scales.append(0.0)
			continue
		var art: Dictionary = item[view] if item[view] is Dictionary else {}
		hidden[-1].append_array(_parts.filter(func(part: CanvasItem) -> bool: return str(part.name) in art.get("hides", [])))
		var file := where.get_base_dir().path_join(str(art.get("file", "")))
		var art_scale := float(art.get("texture_scale", _texture_scale))
		if not ResourceLoader.exists(file) or not is_finite(art_scale) or art_scale <= 0.0:
			push_warning("[CharacterRig] %s 的 art/%s/%s 缺少可用的圖：%s" % [where, item["bone"], view, file])
			for made in sprites:
				if made != null:
					made.free()
			return {}
		var glow := RigLibrary.optional_texture(where.get_base_dir().path_join(str(art["glow"]))) if art.has("glow") else null
		var sprite := _make_sprite(LitTextures.load_texture(file, Vector2i(RigLibrary.vec2(art.get("size")))), glow,
				RigLibrary.vec2(art.get("pivot")), RigLibrary.vec2(item.get("offset")), 0.0,
				_texture_glow_gain(art.get("glow_gain", 1.0), "turn_%s_%s" % [item["bone"], view]))
		sprite.name = "turn_%s_%s" % [item["bone"], view]
		scales.append(-art_scale if art.get("flip", false) else art_scale)
		sprite.scale = Vector2(scales[-1], art_scale)
		sprite.material = _light_material
		sprite.visible = false
		sprites.append(sprite)
	for sprite in sprites:
		if sprite != null:
			host.add_child(sprite)
	return {"hides": hides, "hidden": hidden, "sprites": sprites, "scales": scales, "needs_armor": bool(item.get("needs_armor", false)), "fixed": bool(item.get("fixed", false))}


## 世界座標的手部接觸（ST-10）：包含鏡像、縮放與父節點旋轉；沒有握持變體時接觸點是手腕。
func place_hand(which: StringName, world_target: Vector2, world_angle: float, weight := 1.0, contact_offset: Variant = null, lean_limit := 0.0, over_face := false) -> bool:
	if not _valid or animator == null or _skeleton == null or not world_target.is_finite() or not is_finite(world_angle):
		return false
	var transform := _skeleton.global_transform
	if not transform.is_finite() or absf(transform.determinant()) < 0.000001:
		return false
	var inverse := transform.affine_inverse()
	var placed := animator.place_hand(which, inverse * world_target, inverse.basis_xform(Vector2.from_angle(world_angle)).angle(), weight, contact_offset, lean_limit, over_face)
	refresh_limbs()  # 沒碰到時手臂也可能停在途中（ArmLimits）
	return placed


## 手腕離肩膀最遠多少（世界像素）；place_hand 的目標超過這裡就會被拒絕。
func arm_length(which: StringName) -> float:
	if not _valid or _skeleton == null:
		return 0.0
	return (rest(StringName("arm_%s_lower" % which)).length() + rest(StringName("hand_%s" % which)).length()) * absf(_skeleton.global_scale.y)


## 世界座標的腳（腳踝）：踩在梯子的橫桿上。toe_down 是腳尖往下幾弧度。
func place_foot(which: StringName, world_target: Vector2, toe_down := 0.0) -> void:
	if not _valid or animator == null or _skeleton == null or not world_target.is_finite():
		return
	animator.reach_leg(&"leg_front_upper" if which == &"front" else &"leg_back_upper", _skeleton.to_local(world_target), toe_down)
	refresh_limbs()


## 看著手上的事：上身往前傾一點、頭再低一點（弧度）。先傾再 place_hand，手才會放在傾過的肩膀搆得到的地方。
func bow(chest: float, head: float, sink := 0.0) -> void:
	if not _valid or animator == null or not is_finite(chest) or not is_finite(head) or not is_finite(sink):
		return
	animator.bow(chest, head, sink)
	refresh_limbs()


## 目前可見手圖的來源像素 → 手骨本地點。只在配置接觸時量，不讀回整張圖片。
func hand_source_point(which: StringName, point: Vector2) -> Vector2:
	if not point.is_finite():
		return Vector2.INF
	var selected := _visible_hand_sprite(which)
	if selected == null or selected.texture == null:
		return Vector2.INF
	var size := Vector2(selected.texture.get_size())
	if point.x < 0.0 or point.y < 0.0 or point.x > size.x or point.y > size.y:
		return Vector2.INF
	return selected.transform * (point + selected.offset - (size * 0.5 if selected.centered else Vector2.ZERO))


## 只解析已登記、唯一且可見的靜態貼圖部件；不開放任意 NodePath。
func contact_part(part_name: StringName) -> Sprite2D:
	var selected: Sprite2D
	for part: CanvasItem in _parts:
		if part.name == part_name and part is Sprite2D and part.visible:
			if selected != null:
				return null
			selected = part
	return selected


## 接觸演出可用同一來源UV綁定動態網格；舊Sprite專用介面保持原型別與行為。
func contact_surface(part_name: StringName) -> Node2D:
	var selected: Node2D
	for part: CanvasItem in _parts:
		if part.name == part_name and (part is Sprite2D or part is RigPartMesh) and part.visible:
			if selected != null:
				return null
			selected = part as Node2D
	return selected


## 讓手上拿的東西（盾牌）掉下來：原本的零件藏起來，換成一片會落地躺平的；場上掉落物已滿時留在手上。
func drop_part(part_name: StringName, push: float) -> bool:
	var part := contact_surface(part_name)
	if part == null:
		return false
	var texture: Texture2D = (part as RigPartMesh).texture if part is RigPartMesh else (part as Sprite2D).texture
	var offset: Vector2 = (part as RigPartMesh).pivot_offset if part is RigPartMesh else (part as Sprite2D).offset
	var debris := RigDebris.spawn(texture, part.global_transform, offset, Vector2(push, DROP_LIFT), part.self_modulate, _fill, _light_cap, part.light_mask)
	if debris == null:
		return false
	debris.lie_flat()
	if not Fx.add_world_node(debris):
		debris.cancel()
		return false
	part.visible = false
	return true


static func part_source_point(part: Sprite2D, point: Vector2) -> Vector2:
	if not is_instance_valid(part) or part.texture == null or not point.is_finite() or part.region_enabled or part.hframes != 1 or part.vframes != 1:
		return Vector2.INF
	var size := Vector2(part.texture.get_size())
	if point.x < 0.0 or point.y < 0.0 or point.x > size.x or point.y > size.y:
		return Vector2.INF
	return point + part.offset - (size * .5 if part.centered else Vector2.ZERO)


## 這隻手現在的握法有沒有前後兩張圖：東西要夾在中間（比手高一層）。
func hand_wraps(which: StringName) -> bool:
	for entry in _hand_grips:
		if entry["bone"] == (&"hand_front" if which == &"front" else &"hand_back"):
			return entry.get("over") != null
	return false


func hand_draw_z(which: StringName) -> int:
	var selected := _visible_hand_sprite(which)
	return selected.z_index if selected != null else 0


## 這隻手拿的東西畫在哪一層：近側的手連同前臂都在東西前面（只壓住手的話，手會像被切下來）；遠側的手只有手在前面。
func held_draw_z(which: StringName) -> int:
	var lowest := hand_draw_z(which)
	if which == &"front":
		for arm: StringName in [&"arm_front_upper", &"arm_front_lower"]:
			var owner_bone := bone(arm)
			if owner_bone != null:
				for child in owner_bone.get_children():
					if child is CanvasItem and _parts.has(child):
						lowest = mini(lowest, child.z_index)
	return lowest - 1


func _visible_hand_sprite(which: StringName) -> Sprite2D:
	if which != &"front" and which != &"back":
		return null
	var owner_bone := bone(&"hand_front" if which == &"front" else &"hand_back")
	if owner_bone == null:
		return null
	var selected: Sprite2D
	for child in owner_bone.get_children():
		if child is Sprite2D and child.visible and _parts.has(child):
			if selected != null:
				return null  # 多個可見手件不能猜哪一張是掌心。
			selected = child
	return selected


## 雙手近戰武器的後手握點（NE-277）；保留原有朝右空間的角度與行為。
func place_second_hand(world_target: Vector2, hand_angle: float, nearest := HumanoidAnimator.SECOND_HAND_MIN) -> bool:
	if not _valid or animator == null:
		return false
	var placed: bool = animator.place_second_hand(to_local(world_target), hand_angle, nearest)
	second_hand_on_weapon = placed
	if placed:
		refresh_limbs()
	return placed


var _limbs_paused := false


## 接下來會連續改好幾次骨頭（擺姿勢、放前手、放後手）：先停住肢體網格，放開時才依最後的姿勢算一次（NE-581）。
func pause_limbs(paused: bool) -> void:
	_limbs_paused = paused
	if not paused:
		refresh_limbs()


## 依骨頭現在的姿勢重算肢體網格（動畫器改過骨頭之後呼叫；animate() 已經會做）。
func refresh_limbs(root_moves := false) -> void:
	if _limbs_paused:
		return
	for bone in _bone_watches:
		_bone_watches[bone].check()
	for mesh in _meshes:
		mesh.follow_bones(root_moves)


## 這一格的姿勢：面向、每根骨頭的本地變換 [轉角, x, y, 縮放x, 縮放y]、每隻手是不是握拳。
## 稽核用：在另一個骨架上原樣重現遊戲裡的一格（apply_pose_snapshot），不經過動畫器（NE-488）。
func pose_snapshot() -> Dictionary:
	var bones := {}
	for name: StringName in _bones:
		var b := _bones[name]
		bones[str(name)] = [b.rotation, b.position.x, b.position.y, b.scale.x, b.scale.y]
	var hands := {}
	for entry in _hand_grips:
		hands[str(entry["bone"])] = bool(entry["closed"])
	return {"facing": facing, "bones": bones, "hands": hands}


## 套回 pose_snapshot 的結果並重算肢體網格；認不得的骨頭或手略過（不同版本的骨架也能比）。
func apply_pose_snapshot(snapshot: Dictionary) -> void:
	facing = int(snapshot.get("facing", 1))
	var bones: Dictionary = snapshot.get("bones", {})
	for name: String in bones:
		var b: Bone2D = _bones.get(StringName(name))
		var v: Array = bones[name]
		if b == null or v.size() != 5:
			continue
		b.rotation = float(v[0])
		b.position = Vector2(float(v[1]), float(v[2]))
		b.scale = Vector2(float(v[3]), float(v[4]))
	var hands: Dictionary = snapshot.get("hands", {})
	for entry in _hand_grips:
		if hands.has(str(entry["bone"])):
			_set_hand_closed(entry, bool(hands[str(entry["bone"])]))
	refresh_limbs()


## 肢體網格（測試與稽核用）。
func limb_meshes() -> Array[RigPartMesh]:
	return _meshes


## 目前可見的原生 pose Polygon2D 蒙皮幾何（骨架本地座標）；供 bounds 與動畫稽核共用。
## 只讀目前選中的邏輯零件，不包含隱藏替代圖、發光子層或舊 RigPartMesh。
func active_pose_mesh_geometries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _skeleton == null or _active_pose_set == &"":
		return result
	var skeleton_xf := _skeleton.global_transform
	if is_zero_approx(skeleton_xf.determinant()):
		return result
	var skeleton_inverse := skeleton_xf.affine_inverse()
	for slot_data: Dictionary in _pose_slots.values():
		if not bool(slot_data.get("base_visible", false)):
			continue
		var alternatives: Dictionary = slot_data.get("alternatives", {})
		var mesh := alternatives.get(_active_pose_set) as Polygon2D
		if mesh == null or mesh is RigPartMesh or not mesh.is_visible_in_tree():
			continue
		var source_vertices := PackedVector2Array()
		var vertices := PackedVector2Array()
		var weights_by_bone: Array[PackedFloat32Array] = []
		var bone_skin_transforms: Array[Transform2D] = []
		var mesh_to_skeleton := skeleton_inverse * mesh.global_transform
		var valid := true
		for bone_index in mesh.get_bone_count():
			var bone_weights := mesh.get_bone_weights(bone_index)
			if bone_weights.size() != mesh.polygon.size():
				valid = false
				break
			var bone := _skeleton.get_node_or_null(mesh.get_bone_path(bone_index)) as Bone2D
			if bone == null:
				valid = false
				break
			weights_by_bone.append(bone_weights)
			bone_skin_transforms.append(skeleton_inverse * bone.global_transform * bone.get_skeleton_rest().affine_inverse())
		if not valid or weights_by_bone.is_empty():
			continue
		for source_vertex in mesh.polygon:
			var in_skeleton := mesh_to_skeleton * source_vertex
			var skinned := Vector2.ZERO
			var weight_sum := 0.0
			for bone_index in weights_by_bone.size():
				var weight := weights_by_bone[bone_index][source_vertices.size()]
				if weight <= 0.0:
					continue
				skinned += (bone_skin_transforms[bone_index] * in_skeleton) * weight
				weight_sum += weight
			if weight_sum <= 0.0:
				valid = false
				break
			source_vertices.append(in_skeleton)
			vertices.append(skinned / weight_sum)
		if valid and vertices.size() == mesh.polygon.size():
			result.append({"mesh": mesh, "source_vertices": source_vertices, "vertices": vertices})
	return result


## 所有看得見的零件（不含手持武器）合起來的世界座標範圍；沒有零件時回傳空的 Rect2。
func visual_bounds() -> Rect2:
	var total := Rect2()
	var first := true
	for part in _parts:
		if part == null or not part.is_visible_in_tree():
			continue
		var xf := part.get_global_transform()
		var corners: Array[Vector2] = []
		if part is RigPartMesh:
			for vertex in (part as RigPartMesh).deformed_vertices():
				corners.append(vertex)
		elif part is Sprite2D and (part as Sprite2D).texture != null:
			var r := (part as Sprite2D).get_rect()
			corners = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		if corners.is_empty():
			continue
		var rect := Rect2(xf * corners[0], Vector2.ZERO)
		for corner in corners:
			rect = rect.expand(xf * corner)
		total = rect if first else total.merge(rect)
		first = false
	for geometry: Dictionary in active_pose_mesh_geometries():
		var vertices: PackedVector2Array = geometry["vertices"]
		if vertices.is_empty():
			continue
		var first_world := _skeleton.global_transform * vertices[0]
		var rect := Rect2(first_world, Vector2.ZERO)
		for vertex in vertices:
			rect = rect.expand(_skeleton.global_transform * vertex)
		total = rect if first else total.merge(rect)
		first = false
	return total


## 套用補光倍率（環境光很暗時把角色零件補亮，見 LightKit.character_fill）。
func _apply_fill(fill: float) -> void:
	_sync_attachments(fill)
	if is_equal_approx(fill, _fill):
		return
	_fill = fill
	_light_material.set_shader_parameter("fill", fill)
	for i in _parts.size():
		var tint := _part_tints[i] * fill
		_parts[i].self_modulate = Color(tint, tint, tint, 1.0)
	if _weapon_sprite != null:
		_weapon_sprite.self_modulate = Color(fill, fill, fill, 1.0)
	if _dissolve_material != null:
		_dissolve_material.set_shader_parameter("fill", fill)


## Independent stages supply their own ambient context, never global level fill.
## White retains the existing stage response; texture/geometry remain caller-owned.
func set_local_lighting(ambient: Color) -> void:
	if not is_finite(ambient.r) or not is_finite(ambient.g) or not is_finite(ambient.b):
		push_warning("[CharacterRig] %s has non-finite local ambient; keeping previous lighting" % skin_id)
		return
	_local_ambient_luma = maxf(0.0, LightKit.luminance(ambient))
	if not use_level_lighting and _light_material != null:
		_apply_fill(1.0)
		_apply_light_cap(LightKit.character_light_cap_for(_local_ambient_luma, 1.0))
		_apply_stage_glow()


## 發光層依 stage_glow_scale 與舞台環境光收斂；第一次呼叫時記下每一層原本的強度（之後只乘，不累積）。
func _apply_stage_glow() -> void:
	if use_level_lighting:
		return
	if _glow_items.is_empty():
		for node: Node in find_children("*", "CanvasItem", true, false):
			if (node as CanvasItem).material == _glow_shared:
				_glow_items.append(node as CanvasItem)
				_glow_bases.append((node as CanvasItem).self_modulate)
	# 暗的舞台收得更多（熄燈的帳房環境光亮度約 0.2 → 0.52；一般室內約 0.4 → 0.83）：視線留在受光的臉與手上，不被鞋底的洋紅搶走。
	var k := stage_glow_scale * clampf(0.2 + 1.6 * _local_ambient_luma, 0.45, 1.0)
	# 白天的舞台也收：加法的發光疊在受光的飾條上會爆成純色（晴岸大廳 BG-119）；環境光 0.4 以下不變。
	k *= clampf(1.0 - 2.5 * (_local_ambient_luma - 0.4), 0.35, 1.0)
	for i in _glow_items.size():
		if is_instance_valid(_glow_items[i]):
			var base := _glow_bases[i]
			_glow_items[i].self_modulate = Color(base.r * k, base.g * k, base.b * k, base.a)


## Bind only reflective attachments. The caller owns texture/normal, geometry and
## emission; foreign materials are never silently replaced. Rebinding is idempotent.
func bind_attachment(item: CanvasItem, tint := Color.WHITE) -> bool:
	if not is_instance_valid(item) or _light_material == null or item.use_parent_material:
		return false
	if item.material != null and item.material != _light_material:
		return false
	var index := _attachment_index(item)
	if index < 0:
		_attachments.append(weakref(item))
		_attachment_tints.append(tint)
	else:
		_attachment_tints[index] = tint
	item.material = _light_material
	item.self_modulate = _attachment_color(item, tint, _fill)
	return true


func unbind_attachment(item: CanvasItem) -> void:
	var index := _attachment_index(item)
	if index < 0:
		return
	if is_instance_valid(item) and item.material == _light_material:
		item.material = null
		item.self_modulate = _attachment_tints[index]
	_attachments.remove_at(index)
	_attachment_tints.remove_at(index)


func _sync_attachments(fill: float) -> void:
	for i in range(_attachments.size() - 1, -1, -1):
		var item := _attachments[i].get_ref() as CanvasItem
		if not is_instance_valid(item):
			_attachments.remove_at(i)
			_attachment_tints.remove_at(i)
		elif not item.use_parent_material and (item.material == null or item.material == _light_material):
			var tint := _attachment_tints[i]
			item.material = _light_material
			item.self_modulate = _attachment_color(item, tint, fill)


func _attachment_index(item: CanvasItem) -> int:
	for i in _attachments.size():
		if _attachments[i].get_ref() == item:
			return i
	return -1


func _attachment_color(item: CanvasItem, tint: Color, fill: float) -> Color:
	# Most held props are rig children, outside Skeleton's flash chain. If an
	# attachment is already below Skeleton, its ancestor supplies flash once.
	var flash_tint := _skeleton.modulate if _skeleton != null and not _skeleton.is_ancestor_of(item) else Color.WHITE
	return Color(tint.r * fill, tint.g * fill, tint.b * fill, tint.a) * flash_tint


## 套用單盞光的亮度上限（亮場景小、暗場景大，見 LightKit.character_light_cap_for）。
func _apply_light_cap(cap: float) -> void:
	cap *= _light_cap_scale
	if is_equal_approx(cap, _light_cap):
		return
	_light_cap = cap
	_light_material.set_shader_parameter("light_cap", cap)
	if _dissolve_material != null:
		_dissolve_material.set_shader_parameter("light_cap", cap)


## 倒下到躺定要多久（秒）；不是人形骨架就是 0。
func fall_time() -> float:
	return (animator as HumanoidAnimator).fall_time() if animator is HumanoidAnimator else 0.0


## 燒融：零件依世界座標的雜訊逐塊燒掉，邊緣發出炭火的光（art/shaders/dissolve.gdshader）。progress 0→1；
## rise＞0 火從腳往上燒、＜0 從頭往下燒、0 沒有方向。發光層與武器隨進度淡出。回傳 false 代表沒有可以燒的零件。
func set_dissolve(progress: float, edge_color := Color("ff7a1a"), rise := 0.0, edge_width := 0.1) -> bool:
	if _parts.is_empty():
		return false
	if _dissolve_material == null:
		_dissolve_material = ShaderMaterial.new()
		_dissolve_material.shader = DISSOLVE_SHADER
		_dissolve_material.set_shader_parameter("fill", _fill)
		_dissolve_material.set_shader_parameter("light_cap", _light_cap)
		_dissolve_material.set_shader_parameter("noise_tex", VfxAtlas.noise_texture())
		_dissolve_material.set_shader_parameter("foot_y", global_position.y)
		_dissolve_material.set_shader_parameter("body_height", maxf(20.0, RigLibrary.standing_height(skin_id)))
		for sprite in _parts:
			sprite.material = _dissolve_material
	_dissolve_material.set_shader_parameter("progress", clampf(progress, 0.0, 1.0))
	_dissolve_material.set_shader_parameter("edge_color", edge_color)
	_dissolve_material.set_shader_parameter("rise", rise)
	_dissolve_material.set_shader_parameter("edge_width", edge_width)
	var fade := clampf(1.0 - progress * 2.2, 0.0, 1.0)
	for sprite in _parts:
		for child in sprite.get_children():
			if child is CanvasItem:
				(child as CanvasItem).modulate.a = fade
	if _weapon_root != null:
		_weapon_root.modulate.a = clampf(1.0 - progress * 1.6, 0.0, 1.0)
	return true


## 世界座標的一個點落在這個角色身體的哪裡（燒融時沿著身體噴餘燼用）：以腳底為準，高度 0~1。
func body_point(height01: float, spread := 6.0) -> Vector2:
	var h := RigLibrary.standing_height(skin_id)
	return global_position + Vector2(randf_range(-spread, spread), -h * clampf(height01, 0.0, 1.0))


## 受擊的一閃。strength 0~1：輕擊較弱。tint：不是受擊的閃光換一種顏色，例如身上帶電。
## from：命中從哪一側來；有給就只提亮那一側的邊緣，臉和衣服不會整片變白（NE-595）。
func flash(strength := 1.0, tint := Color.WHITE, from := Vector2.ZERO) -> void:
	if _skeleton == null:
		return
	if _flash_timer != null:
		_flash_timer.timeout.disconnect(_end_flash)
		_flash_timer = null
	var power := clampf(strength, 0.0, 1.0) * Settings.flash_scale()
	var on_edge := from != Vector2.ZERO and _light_material != null
	if on_edge:
		_light_material.set_shader_parameter("hit_rim", LightKit.hit_rim(from, power))
	var level := 1.0 if on_edge else lerpf(1.0, FLASH_BRIGHTNESS, power)
	_skeleton.modulate = Color(level * tint.r, level * tint.g, level * tint.b, 1)
	_sync_attachments(_fill)
	if is_inside_tree():
		_flash_timer = get_tree().create_timer(FLASH_TIME, false, true)
		_flash_timer.timeout.connect(_end_flash)


## 受傷無敵的提亮（0＝不提亮）：身體從頭到尾不透明，只把暗的地方抬亮。
func set_safe_lift(amount: float) -> void:
	if _light_material != null and not is_equal_approx(amount, _safe_lift):
		_safe_lift = amount
		_light_material.set_shader_parameter("safe_lift", amount)


## 設定手持武器外觀（weapons.json 的 id）；空字串代表空手。
func set_weapon(visual_id: String) -> void:
	_weapon_def = RigLibrary.weapon(visual_id) if not visual_id.is_empty() else {}
	if _weapon_root == null:
		return
	_weapon_root.visible = not _weapon_def.is_empty()
	if _weapon_def.is_empty():
		return
	var base_dir := RigLibrary.WEAPONS_PATH.get_base_dir()
	var size := RigLibrary.vec2(_weapon_def.get("size"), Vector2(64, 24))
	_weapon_scale = float(RigLibrary.weapons().get("texture_scale", 0.25))
	if _weapon_def.has("texture_scale"):
		var scale_override: Variant = _weapon_def["texture_scale"]
		if (scale_override is float or scale_override is int) and is_finite(float(scale_override)) and float(scale_override) > 0.0:
			_weapon_scale = float(scale_override)
		else:
			push_warning("[CharacterRig] weapons.json/%s.texture_scale 必須是有限正數，沿用預設解析度" % visual_id)
	_weapon_sprite.texture = LitTextures.load_texture(base_dir.path_join(str(_weapon_def.get("file", ""))), Vector2i(size))
	_weapon_sprite.offset = -RigLibrary.vec2(_weapon_def.get("grip"))
	_weapon_sprite.scale = Vector2.ONE * _weapon_scale
	var glow := RigLibrary.optional_texture(base_dir.path_join(str(_weapon_def.get("glow", ""))))
	_weapon_glow.texture = glow
	_weapon_glow.visible = glow != null
	_weapon_glow.offset = _weapon_sprite.offset
	_weapon_glow.scale = _weapon_sprite.scale


## 槍口的世界座標（沒有武器時回傳胸口位置）。
func muzzle_global() -> Vector2:
	if _weapon_def.is_empty() or _weapon_sprite == null:
		return skeleton_to_global(rest(&"hip") + rest(&"chest"))
	return _weapon_sprite.to_global(RigLibrary.vec2(_weapon_def.get("muzzle")) + _weapon_sprite.offset)


## 依剩餘生命比例顯示裝甲；減少時脫落的裝甲會噴飛。
## _armor 依 armor_order 由小到大排列：order 越小越先脫落，顯示中的是最後 _armor_visible 步。
func set_armor_ratio(ratio: float, burst := true) -> void:
	if turn != null:
		turn.restore()
	_armor_ratio = clampf(ratio, 0.0, 1.0)
	var target := ceili(_armor_ratio * _armor.size())
	if _outer_layer != OuterLayer.FOLLOWS:
		target = _armor.size() if _outer_layer == OuterLayer.WORN else mini(target, _armor.size() - 1)
	while _armor_visible > target:
		var step := _armor[_armor.size() - _armor_visible]
		_armor_visible -= 1
		var broke := false
		for base_part: CanvasItem in step:
			if _base_part_is_visible(base_part):
				var visible_part := _active_part_for_base(base_part)
				_set_base_part_visible(base_part, false)
				broke = true
				if burst:
					_spawn_debris(visible_part)
		if broke:
			armor_broken.emit(StringName((step[0] as Node).name))
	while _armor_visible < target:
		_armor_visible += 1
		for base_part: CanvasItem in _armor[_armor.size() - _armor_visible]:
			_set_base_part_visible(base_part, true)
	var broken := _armor_visible < _armor.size()
	for base_part in _under:
		_set_base_part_visible(base_part, broken)
	_seat_bare_shoulder(broken)


## 外層脫掉了，肩膀直接露出來。
func is_shoulder_bare() -> bool:
	return _shoulder_bare


## 外層脫掉以後，近側手臂的關節往前移到身體自己的肩膀上；穿著外層時照外套的袖籠（外觀定義的 bare_shoulder）。
func _seat_bare_shoulder(bare: bool) -> void:
	const SHOULDER := &"arm_front_upper"
	if _bare_shoulder == Vector2.ZERO or bare == _shoulder_bare or not _bones.has(SHOULDER):
		return
	_shoulder_bare = bare
	var shift := _bare_shoulder if bare else -_bare_shoulder
	_rest[SHOULDER] += shift
	_bones[SHOULDER].position += shift


## 主角的衣服照血量破（NE-666）：關卡、選單、過場都走這裡，同一個血量就是同一種樣子。
## 設定的「衣服破損」關掉就一直是完整的，切換當下就換；敵人的護甲走 set_armor_ratio，不受影響。
func wear_by_health(ratio: float, burst := false) -> void:
	_health_worn = clampf(ratio, 0.0, 1.0)
	if not Settings.display_changed.is_connected(_refresh_clothes):
		Settings.display_changed.connect(_refresh_clothes)
	set_armor_ratio(_health_worn if Settings.get_torn_clothes() else 1.0, burst)


func _refresh_clothes() -> void:
	wear_by_health(_health_worn)


## 最外面那一層（最先脫落的那一步，例如凜的外套）穿好還是脫下來。說過一次以後就不再跟著生命變：
## 在家裡受過傷的人也穿著外套，掛起來以後補滿生命也不會自己穿回去。
func wear_outer_layer(worn: bool) -> void:
	if _armor.is_empty():
		return
	_outer_layer = OuterLayer.WORN if worn else OuterLayer.OFF
	set_armor_ratio(_armor_ratio, false)


func is_outer_layer_worn() -> bool:
	return _outer_layer != OuterLayer.OFF


## 穿著或拿掉一件（例如圍裙）。
func show_part(part_name: StringName, on: bool) -> void:
	for part: CanvasItem in find_children(String(part_name), "CanvasItem", true, false):
		part.visible = on


## 鞋底的光亮著還是熄了（凜的電池，NE-637）：熄掉時發光層藏起來，鞋子跟著暗一階。
func set_soles_lit(lit: bool) -> void:
	if lit == _soles_lit:
		return
	_soles_lit = lit
	var feet: Array[Node] = _skeleton.find_children("turn_foot*", "Sprite2D", true, false)
	for i in _parts.size():
		if String(_parts[i].name).begins_with("foot_"):
			_part_tints[i] *= 1.0 / UNLIT_SOLE if lit else UNLIT_SOLE
			var tint := _part_tints[i] * _fill
			_parts[i].self_modulate = Color(tint, tint, tint, 1.0)
			feet.append(_parts[i])
	for foot in feet:
		for child in foot.get_children(true):
			if child is CanvasItem and (child as CanvasItem).material == _glow_shared:
				(child as CanvasItem).visible = lit


func armor_count() -> int:
	return _armor.size()


## 肢體斷掉（NE-604）：limb 是骨頭名開頭（leg_front、arm_back），斷口與掉下來那截的圖寫在 character.json 的 broken.<leg|arm>。
## 斷掉的那截落在地上。回傳留在身上的斷口零件；沒有圖就記錄下來、外觀不變，回傳 null。
func break_limb(limb: StringName, push: Vector2) -> Sprite2D:
	if turn != null:
		turn.restore()
	var skin := RigLibrary.character(skin_id)
	var entry: Variant = (skin.get("broken", {}) as Dictionary).get(String(limb).get_slice("_", 0), {})
	var upper := _bones.get(StringName(String(limb) + "_upper")) as Bone2D
	var lower := _bones.get(StringName(String(limb) + "_lower")) as Bone2D
	var stump := _broken_sprite(skin, str((entry as Dictionary).get("stump", "")))
	var dropped := _broken_sprite(skin, str((entry as Dictionary).get("dropped", "")))
	if upper == null or lower == null or stump == null or dropped == null:
		push_error("[CharacterRig] %s 的 broken.%s 缺少斷口圖（stump、dropped）或骨頭，%s 的外觀不變" % [skin_id, String(limb).get_slice("_", 0), limb])
		for sprite: Sprite2D in [stump, dropped]:
			if sprite != null:
				sprite.free()
		return null
	for part in _parts:
		var host := _host_bone(part)
		if host != upper and host != lower and not lower.is_ancestor_of(host):
			continue
		if host == upper and part.name == upper.name:
			stump.z_index = part.z_index
			stump.self_modulate = part.self_modulate
		_set_base_part_visible(part, false)
	stump.name = String(limb) + "_stump"
	stump.material = _light_material
	upper.add_child(stump)
	_parts.append(stump)
	_part_tints.append(stump.self_modulate.r)
	var debris := RigDebris.spawn(dropped.texture, lower.global_transform * Transform2D(0.0, dropped.scale, 0.0, Vector2.ZERO), dropped.offset, push, Color(_fill, _fill, _fill), _fill, _light_cap, stump.light_mask)  # 掉到地上就不在身體的遠側，不跟著壓暗
	dropped.free()
	if debris != null:
		debris.lie_flat(true, String(limb).begins_with("leg"))
		if not Fx.add_world_node(debris):
			debris.cancel()
	return stump


func _broken_sprite(skin: Dictionary, texture_name: String) -> Sprite2D:
	var def: Variant = (skin.get("textures", {}) as Dictionary).get(texture_name)
	if not def is Dictionary:
		return null
	var texture := LitTextures.load_texture(RigLibrary.character_dir(skin_id).path_join(str(def.get("file", ""))), Vector2i(RigLibrary.vec2(def.get("size"))))
	return _make_sprite(texture, null, RigLibrary.vec2(def.get("pivot")), Vector2.ZERO, 0.0, 1.0) if texture != null else null


## 還穿在身上的有幾步（armor_count 是全部幾步）。
func armor_worn() -> int:
	return _armor_visible


## 身上每一片圖和它掛的骨頭（受擊外形用，NE-599）；手上的槍不算。
func body_items() -> Array:
	return _parts.map(func(part: CanvasItem) -> Array: return [part, StringName(_host_bone(part).name)])


## 這個基本零件現在穿在身上（碎掉的盔甲、還沒露出來的底層不算）。
func wears_part(part_name: String) -> bool:
	for part in _parts:
		if part.name == part_name:
			return _base_part_is_visible(part)
	return false


## Select one prevalidated attachment set. Empty clears alternatives and restores the current armor/damage visibility.
## Selection is explicit; animate() performs no pose-set dictionary work per frame.
func set_pose_parts(pose_key: StringName) -> bool:
	if pose_key != &"" and not _pose_sets.has(pose_key):
		push_warning("[CharacterRig] %s.pose_parts.%s is unavailable; keeping pose set '%s'" % [skin_id, pose_key, _active_pose_set])
		return false
	if pose_key == _active_pose_set:
		return true
	if turn != null:
		turn.restore()
	var previous_pose: Dictionary = _pose_sets.get(_active_pose_set, {})
	var pose_def: Dictionary = _pose_sets.get(pose_key, {})
	if not _restore_pose_rests():
		return false
	var bind_pose: Dictionary = pose_def.get("bind_pose", {})
	if not bind_pose.is_empty() and not _apply_pose_bind_pose(bind_pose):
		var previous_bind: Dictionary = previous_pose.get("bind_pose", {})
		if not previous_bind.is_empty():
			_apply_pose_bind_pose(previous_bind)
		return false
	_active_pose_set = pose_key
	_apply_pose_part_visibility()
	return true


func active_pose_parts() -> StringName:
	return _active_pose_set


## 這個外觀有沒有某個姿勢的專屬零件（坐姿的臀腿等）
func has_pose_parts(pose_key: StringName) -> bool:
	return _pose_sets.has(pose_key)


## 換上這組專屬零件的時間點（換姿勢過渡的比例，pose_parts.<姿勢>.switch，預設 0.5＝過半）。
## 離開這組回到平常零件時對稱地用 1 − switch：例如長外套 0.1＝一彎腰就換、幾乎站直才換回。
func pose_parts_switch(pose_key: StringName) -> float:
	return float((_pose_sets.get(pose_key, {}) as Dictionary).get("switch", 0.5))


## 這組零件是照哪個腿的彎法畫的（pose_parts.<姿勢>.legs，[前大腿, 前小腿, 後大腿, 後小腿] 相對上一節的角度）；沒寫是空的。
func pose_parts_legs(pose_key: StringName) -> PackedFloat32Array:
	return (_pose_sets.get(pose_key, {}) as Dictionary).get("legs", PackedFloat32Array())


func _apply_pose_bind_pose(bind_pose: Dictionary) -> bool:
	var current: Dictionary[StringName, Transform2D] = {}
	for bone_name in _order:
		var bone_node: Bone2D = _bones[bone_name]
		current[bone_name] = bone_node.transform
		_pose_rest_snapshot[bone_name] = bone_node.rest
	for bone_name in _order:
		_bones[bone_name].rest = bind_pose[bone_name]
	for bone_name in _order:
		if _bones[bone_name].transform != current[bone_name]:
			push_warning("[CharacterRig] %s.pose_parts changed current bone transform while applying bind pose; restoring prior rests" % skin_id)
			_restore_pose_rests()
			return false
	return true


func _restore_pose_rests() -> bool:
	if _pose_rest_snapshot.is_empty():
		return true
	for bone_name in _order:
		if _pose_rest_snapshot.has(bone_name):
			_bones[bone_name].rest = _pose_rest_snapshot[bone_name]
	_pose_rest_snapshot.clear()
	return true


# ---------------------------------------------------------------------------
# 建立
# ---------------------------------------------------------------------------

func _build_skeleton(definition: Dictionary) -> void:
	_skeleton = Skeleton2D.new()
	_skeleton.name = "Skeleton"
	add_child(_skeleton)
	var bones: Variant = definition.get("bones", [])
	if typeof(bones) != TYPE_ARRAY:
		push_error("[CharacterRig] 骨架定義缺少 bones：%s" % skin_id)
		return
	for entry: Variant in bones:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var bone_name := StringName(str(entry.get("name", "")))
		var parent_name := StringName(str(entry.get("parent", "")))
		if bone_name == &"" or _bones.has(bone_name):
			push_warning("[CharacterRig] 骨頭名稱無效或重複：%s" % bone_name)
			continue
		var parent_node: Node = _skeleton if parent_name == &"" else _bones.get(parent_name)
		if parent_node == null:
			push_error("[CharacterRig] 骨頭 %s 的父骨頭 %s 不存在（父骨頭需先定義）" % [bone_name, parent_name])
			continue
		var pos := RigLibrary.vec2(entry.get("pos"))
		var b := Bone2D.new()
		b.name = String(bone_name)
		b.position = pos
		b.rest = Transform2D(0.0, pos)
		b.set_autocalculate_length_and_angle(false)
		b.set_length(4.0)
		b.set_bone_angle(PI * 0.5)
		parent_node.add_child(b)
		_bones[bone_name] = b
		_rest[bone_name] = pos
		_rest_at[bone_name] = pos + _rest_at.get(parent_name, Vector2.ZERO)
		_parent[bone_name] = parent_name
		_order.append(bone_name)
	var springs: Variant = definition.get("springs", [])
	if typeof(springs) == TYPE_ARRAY:
		for entry: Variant in springs:
			if typeof(entry) == TYPE_DICTIONARY and _bones.has(StringName(str(entry.get("bone", "")))):
				_springs.append(entry)
			elif typeof(entry) == TYPE_DICTIONARY and _valid_sway(entry):
				_springs.append(entry)
			else:
				push_warning("[CharacterRig] %s 的 springs 有無效項目（需要存在的 bone，或 id 加 warp：part／parts、from、to、width）：%s" % [skin_id, entry])
	if not force_rigid_limbs:
		hair = HairStrand.create(definition.get("strand"), _bones, "%s 的骨架" % skin_id)
	var anchor: Variant = definition.get("weapon_anchor", {})
	if typeof(anchor) == TYPE_DICTIONARY:
		_anchor_bone = StringName(str(anchor.get("bone", "chest")))
		_anchor_pos = RigLibrary.vec2(anchor.get("pos"))
		_anchor_reach = float(anchor.get("reach", 8.0))
	_weapon_root = Node2D.new()
	_weapon_root.name = "Weapon"
	_weapon_root.z_index = 7
	_skeleton.add_child(_weapon_root)
	_weapon_sprite = Sprite2D.new()
	_weapon_sprite.centered = false
	_weapon_sprite.material = _light_material
	_weapon_root.add_child(_weapon_sprite)
	_weapon_glow = _make_glow_sprite()
	_weapon_root.add_child(_weapon_glow)
	_weapon_root.visible = false


func _build_parts(skin: Dictionary) -> void:
	var textures: Dictionary = skin.get("textures", {})
	var base_dir := RigLibrary.character_dir(skin_id)
	var parts: Variant = skin.get("parts", [])
	if typeof(parts) != TYPE_ARRAY:
		push_error("[CharacterRig] %s 缺少 parts" % skin_id)
		return
	var armor_entries: Array = []
	var bend_limbs := bool(skin.get("limb_bend", true)) and not force_rigid_limbs
	for entry: Variant in parts:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if entry.get("carried_shield", false) == true and not carried_shield:
			continue
		var tex_name := str(entry.get("texture", ""))
		if _soft_body != null and textures.has(str(entry.get("npc_texture", ""))):
			tex_name = str(entry["npc_texture"])  # 近戰大角度才需要的底層補片，手臂伸直時會凸出輪廓；過場與場景人物用沒補過的圖
		var bone_name := StringName(str(entry.get("bone", "")))
		var target_bone := _bones.get(bone_name) as Bone2D
		if not textures.has(tex_name) or target_bone == null:
			push_error("[CharacterRig] %s 的零件 %s 參照不存在的貼圖或骨頭（%s / %s）" % [skin_id, entry.get("name"), tex_name, bone_name])
			continue
		var tex_def: Dictionary = textures[tex_name]
		var size := RigLibrary.vec2(tex_def.get("size"), Vector2(16, 16))
		var pivot := RigLibrary.vec2(tex_def.get("pivot"))
		var texture := LitTextures.load_texture(base_dir.path_join(str(tex_def.get("file", ""))), Vector2i(size))
		var glow_texture := RigLibrary.optional_texture(base_dir.path_join(str(tex_def.get("glow", ""))))
		var tint := float(entry.get("tint", 1.0))
		var glow_tint := tint
		if glow_texture != null and tex_def.has("glow_gain"):
			glow_tint *= _texture_glow_gain(tex_def["glow_gain"], tex_name)
		var part_name := str(entry.get("name", tex_name))
		var part_pos := RigLibrary.vec2(entry.get("offset"))
		var part_rot := float(entry.get("rotation", 0.0))
		var part: CanvasItem = null
		if hair != null and hair.takes(part_name):
			target_bone = hair.host()
			part = hair.add_piece(texture, size, pivot, Transform2D(part_rot, Vector2.ONE * _texture_scale, 0.0, (part_pos if bone_name == StringName(target_bone.name) else _rest[bone_name] + part_pos)))
		if part == null and _soft_body != null:
			part = _make_body_mesh(bone_name, part_name, texture, glow_texture, size, pivot, Transform2D(part_rot, Vector2.ONE * _texture_scale, 0.0, part_pos), glow_tint)
		if part == null and bend_limbs and is_zero_approx(part_rot) and not (bone_name in [&"hip", &"chest"] and tex_name.begins_with("armor_")):
			part = _make_limb_mesh(bone_name, texture, glow_texture, size, pivot, part_pos, glow_tint, bool(entry.get("root_attach", false)), StringName(str(entry.get("bend_partner", ""))), _texture_scale, false, _joint_edges(tex_def), _seat_span(tex_def, tex_name))
		if part == null:
			part = _make_sprite(texture, glow_texture, pivot, part_pos, part_rot, glow_tint)
		part.name = part_name
		part.material = _light_material
		if part is Polygon2D: part.set_instance_shader_parameter(&"mesh_normal_basis", true)
		part.z_index = int(entry.get("z", 0))
		part.self_modulate = Color(tint, tint, tint, 1.0)
		_parts.append(part)
		_part_tints.append(tint)
		if entry.has("grip_texture"):
			var grip_def: Dictionary = textures.get(str(entry["grip_texture"]), {})
			var grip_path := base_dir.path_join(str(grip_def.get("file", "")))
			var offset := RigLibrary.vec2(entry.get("grip_offset"))
			var shaft := RigLibrary.vec2(entry.get("shaft_offset", [0, 0]))
			var grip_scale: Variant = grip_def.get("texture_scale", _texture_scale)
			if not part is Sprite2D or bone_name not in [&"hand_front", &"hand_back"] or grip_def.is_empty() or not ResourceLoader.exists(grip_path) or not offset.is_finite() or not _is_scale(grip_scale):
				push_warning("[CharacterRig] %s/%s invalid gripping attachment %s (texture_scale=%s); keeping resting hand" % [skin_id, part_name, entry["grip_texture"], str(grip_scale)])
			else:
				_hand_grips.append({"sprite": part, "bone": bone_name, "open_texture": texture, "open_pivot": pivot,
					"grip_texture": LitTextures.load_texture(grip_path, Vector2i(RigLibrary.vec2(grip_def.get("size")))),
					"grip_pivot": RigLibrary.vec2(grip_def.get("pivot")), "open_scale": (part as Sprite2D).scale,
					"grip_scale": Vector2.ONE * float(grip_scale), "offset": offset, "shaft": shaft if shaft.is_finite() else Vector2.ZERO, "closed": false, "over_gun": false})
				_load_grip_shapes(_hand_grips[-1], entry.get("grip_shapes", {}), textures, base_dir)
		(_skeleton if part is RigBodyMesh else target_bone).add_child(part)
		if String(bone_name).begins_with("hair"):
			_hair_parts.append(part)
		if part is RigPartMesh and not part is HairStrand.Piece:
			_limb_art[part as RigPartMesh] = str(entry.get("texture", ""))
		if int(entry.get("armor_order", 0)) > 0:
			armor_entries.append([int(entry["armor_order"]), part])
		if bool(entry.get("under", false)):
			part.visible = false
			_under.append(part)
	# 依脫落順序排序：order 小的先掉，同一個 order 的零件放在同一步。_armor 由先掉到後掉。
	armor_entries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var last_order := -1
	for pair in armor_entries:
		if int(pair[0]) != last_order:
			_armor.append([])
			last_order = int(pair[0])
		_armor[_armor.size() - 1].append(pair[1])
	_armor_visible = _armor.size()
	_bind_sway(skin)
	_setup_eye_states(skin)


## 膝與肘：同一條肢體的上下兩塊（貼圖名稱只差 upper／lower）都是網格時，畫在上面的那一塊在關節處淡入。
## 護膝、護肘這類蓋在外面的東西沒有對應的另一半，維持不透明。
func _blend_joints() -> void:
	for upper: RigPartMesh in _limb_art:
		if not _limb_art[upper].contains("_upper"):
			continue
		var other := _limb_art[upper].replace("_upper", "_lower")
		for lower: RigPartMesh in _limb_art:
			if _limb_art[lower] != other or lower.get_parent().get_parent() != upper.get_parent():
				continue
			# 同一層時照樹的順序畫：下段的骨頭排在上段的圖前面，就是上段在上面。
			var upper_on_top := lower.get_parent().get_index() < upper.get_index() if lower.z_index == upper.z_index else upper.z_index > lower.z_index
			if upper_on_top:
				upper.blend_over(lower)
			else:
				lower.blend_over(upper)


## Pose assets are optional. Validate each whole set before adding any of its nodes so a bad file
## cannot leave a partially selectable pose. Runtime selection only switches cached CanvasItems.
func _build_pose_parts(skin: Dictionary) -> void:
	if not skin.has("pose_parts"):
		return
	var pose_parts_value: Variant = skin.get("pose_parts")
	if typeof(pose_parts_value) != TYPE_DICTIONARY:
		_pose_warning("pose_parts", "expected a dictionary keyed by pose name; ignoring all pose sets")
		return
	var textures_value: Variant = skin.get("textures", {})
	var parts_value: Variant = skin.get("parts", [])
	if typeof(textures_value) != TYPE_DICTIONARY or typeof(parts_value) != TYPE_ARRAY:
		_pose_warning("pose_parts", "textures and parts must be dictionaries/arrays; ignoring all pose sets")
		return
	var textures: Dictionary = textures_value
	var base_entries: Dictionary[StringName, Dictionary] = {}
	var duplicate_base_slots: Dictionary[StringName, bool] = {}
	for entry: Variant in parts_value:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var part_def: Dictionary = entry
		var slot_name := StringName(str(part_def.get("name", part_def.get("texture", ""))))
		if slot_name == &"":
			continue
		if base_entries.has(slot_name):
			duplicate_base_slots[slot_name] = true
		else:
			base_entries[slot_name] = part_def
	var base_nodes: Dictionary[StringName, CanvasItem] = {}
	for part in _parts:
		var slot_name := StringName(str(part.name))
		if base_nodes.has(slot_name):
			duplicate_base_slots[slot_name] = true
		else:
			base_nodes[slot_name] = part

	var base_dir := RigLibrary.character_dir(skin_id)
	for raw_pose_key: Variant in pose_parts_value.keys():
		var pose_key := StringName(str(raw_pose_key))
		var field := "pose_parts.%s" % pose_key
		var pose_def_value: Variant = pose_parts_value[raw_pose_key]
		if pose_key == &"" or typeof(pose_def_value) != TYPE_DICTIONARY:
			_pose_warning(field, "each named pose must be a dictionary; rejecting this set")
			continue
		var pose_def: Dictionary = pose_def_value
		var pose_entries_value: Variant = pose_def.get("parts", [])
		var pose_texture_scale := _texture_scale
		if pose_def.has("texture_scale"):
			var raw_scale: Variant = pose_def["texture_scale"]
			if typeof(raw_scale) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(raw_scale)) or float(raw_scale) <= 0.0:
				_pose_warning(field, "texture_scale must be a finite positive number; rejecting this set")
				continue
			pose_texture_scale = float(raw_scale)
		var switch_at := 0.5
		if pose_def.has("switch"):
			var raw_switch: Variant = pose_def["switch"]
			if typeof(raw_switch) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(raw_switch)) or float(raw_switch) < 0.0 or float(raw_switch) > 1.0:
				_pose_warning(field, "switch must be a fraction in 0..1; using 0.5")
			else:
				switch_at = float(raw_switch)
		var legs := PackedFloat32Array()
		if pose_def.has("legs"):
			if _pose_numeric_pair((pose_def["legs"] as Array).slice(0, 2) if pose_def["legs"] is Array else null, false) \
					and _pose_numeric_pair((pose_def["legs"] as Array).slice(2), false):
				legs = PackedFloat32Array(pose_def["legs"])
			else:
				_pose_warning(field, "legs must be four finite angles; the set is worn at any leg angle")
		if typeof(pose_entries_value) != TYPE_ARRAY or (pose_entries_value as Array).is_empty():
			_pose_warning(field, "each named pose must contain a non-empty parts array; rejecting this set")
			continue
		var seen_slots: Dictionary[StringName, bool] = {}
		var pending: Array[Dictionary] = []
		var failure := ""
		var contains_mesh := false
		for pose_entry: Variant in pose_entries_value:
			if typeof(pose_entry) == TYPE_DICTIONARY and (pose_entry as Dictionary).has("mesh"):
				contains_mesh = true
				break
		var bind_pose: Dictionary = {}
		if contains_mesh:
			var bind_error := _parse_pose_bind_pose(pose_def.get("bind_pose"), bind_pose)
			if not bind_error.is_empty():
				_pose_warning(field, "%s; rejecting this set" % bind_error)
				continue
		for entry: Variant in pose_entries_value:
			if typeof(entry) != TYPE_DICTIONARY:
				failure = "entries must be dictionaries"
				break
			var alternative: Dictionary = entry
			var slot_name := StringName(str(alternative.get("slot", "")))
			if slot_name == &"":
				failure = "every entry requires a logical slot name"
				break
			if seen_slots.has(slot_name):
				failure = "duplicate logical slot '%s'" % slot_name
				break
			seen_slots[slot_name] = true
			if duplicate_base_slots.has(slot_name) or not base_entries.has(slot_name) or not base_nodes.has(slot_name):
				failure = "slot '%s' must resolve to exactly one existing base part" % slot_name
				break
			var base_part := base_nodes[slot_name] as CanvasItem
			var base_def: Dictionary = base_entries[slot_name]
			if base_part == _eye_part and _eye_part != null:
				failure = "slot '%s' is controlled by eye_states blink and cannot be replaced by pose_parts" % slot_name
				break
			var base_bone := StringName(str(base_def.get("bone", "")))
			var is_mesh := alternative.has("mesh")
			var alternative_bone := StringName(str(alternative.get("bone", "")))
			if base_bone == &"" or _host_bone(base_part) != _bones.get(base_bone) or (not is_mesh and alternative_bone != base_bone):
				failure = "slot '%s' must resolve to its existing base bone '%s'" % [slot_name, base_bone]
				break
			if is_mesh and (typeof(alternative["mesh"]) != TYPE_DICTIONARY or alternative.has("offset") or alternative.has("rotation")):
				failure = "slot '%s' mesh must be a dictionary in skeleton-local coordinates without sprite offset/rotation" % slot_name
				break
			var pose_z_value: Variant = alternative.get("z", base_part.z_index)
			if typeof(pose_z_value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(pose_z_value)) or float(pose_z_value) != floorf(float(pose_z_value)) or float(pose_z_value) < WorldLayers.CHARACTER_MIN_Z or float(pose_z_value) > WorldLayers.CHARACTER_MAX_Z:
				failure = "slot '%s' z must be an integer within the existing character layer range [%d,%d]" % [slot_name, WorldLayers.CHARACTER_MIN_Z, WorldLayers.CHARACTER_MAX_Z]
				break
			var texture_key := str(alternative.get("texture", ""))
			if texture_key.is_empty() or typeof(textures.get(texture_key)) != TYPE_DICTIONARY:
				failure = "slot '%s' references a missing texture definition" % slot_name
				break
			var texture_def: Dictionary = textures[texture_key]
			var file_value: Variant = texture_def.get("file", "")
			var size_value: Variant = texture_def.get("size")
			var pivot_value: Variant = texture_def.get("pivot")
			if typeof(file_value) != TYPE_STRING or str(file_value).is_empty():
				failure = "texture '%s' requires a non-empty file path" % texture_key
				break
			if not _pose_numeric_pair(size_value, true) or not _pose_numeric_pair(pivot_value, false):
				failure = "texture '%s' requires finite [width,height] and [pivot_x,pivot_y] pairs" % texture_key
				break
			if float(size_value[0]) > 2147483647.0 or float(size_value[1]) > 2147483647.0:
				failure = "texture '%s' native size exceeds Vector2i limits" % texture_key
				break
			var size := Vector2i(int(size_value[0]), int(size_value[1]))
			var pivot := Vector2(float(pivot_value[0]), float(pivot_value[1]))
			if size.x <= 0 or size.y <= 0 or pivot.x < 0.0 or pivot.y < 0.0 or pivot.x > float(size.x) or pivot.y > float(size.y):
				failure = "texture '%s' has an invalid native size or out-of-canvas pivot" % texture_key
				break
			var base_frame := (base_part as RigBodyMesh).frame if base_part is RigBodyMesh else (base_part as Node2D).transform
			var offset := base_frame.origin
			if alternative.has("offset"):
				if not _pose_numeric_pair(alternative["offset"], false):
					failure = "slot '%s' offset must be a finite pair" % slot_name
					break
				offset = Vector2(float(alternative["offset"][0]), float(alternative["offset"][1]))
			var rotation := base_frame.get_rotation()
			if alternative.has("rotation"):
				if typeof(alternative["rotation"]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(alternative["rotation"])):
					failure = "slot '%s' rotation must be finite" % slot_name
					break
				rotation = float(alternative["rotation"])
			var texture_path := base_dir.path_join(str(file_value))
			if not ResourceLoader.exists(texture_path):
				failure = "texture '%s' file is missing: %s" % [texture_key, texture_path]
				break
			var raw_texture := load(texture_path) as Texture2D
			if raw_texture == null or raw_texture.get_size() != Vector2(size):
				failure = "texture '%s' native size does not match metadata %s: %s" % [texture_key, size, texture_path]
				break
			var base_texture_key := str(base_def.get("texture", ""))
			var base_texture_def: Dictionary = textures.get(base_texture_key, {})
			var base_path := base_dir.path_join(str(base_texture_def.get("file", "")))
			var base_normal_path := _normal_path(base_path)
			var normal_required := ResourceLoader.exists(base_normal_path)
			var normal_path := _normal_path(texture_path)
			var normal_exists := ResourceLoader.exists(normal_path)
			if normal_required and not normal_exists:
				failure = "texture '%s' requires a matching normal map: %s" % [texture_key, normal_path]
				break
			if normal_exists:
				var normal_texture := load(normal_path) as Texture2D
				if normal_texture == null or normal_texture.get_size() != Vector2(size):
					failure = "texture '%s' normal map must match native size %s: %s" % [texture_key, size, normal_path]
					break
			var glow_value: Variant = texture_def.get("glow", "")
			if typeof(glow_value) != TYPE_STRING:
				failure = "texture '%s' glow path must be a string" % texture_key
				break
			var glow_path := base_dir.path_join(str(glow_value)) if not str(glow_value).is_empty() else ""
			var base_has_glow := _part_has_glow(base_part)
			if base_has_glow and glow_path.is_empty():
				failure = "slot '%s' requires a glow companion like its base part" % slot_name
				break
			var glow_texture := RigLibrary.optional_texture(glow_path)
			if not glow_path.is_empty() and (glow_texture == null or glow_texture.get_size() != Vector2(size)):
				failure = "texture '%s' glow must exist and match native size %s: %s" % [texture_key, size, glow_path]
				break
			var lit_texture := LitTextures.load_texture(texture_path, size)
			if lit_texture == null:
				failure = "texture '%s' could not be loaded by LitTextures" % texture_key
				break
			if normal_exists and LitTextures.is_enabled():
				if not lit_texture is CanvasTexture or (lit_texture as CanvasTexture).normal_texture == null:
					failure = "texture '%s' did not retain its CanvasTexture normal channel" % texture_key
					break
			# tint：這個姿勢裡零件的明暗（例如雙膝跪時遠側的靴子暗一階）；沒寫就和原本的零件一樣
			var tint := base_part.self_modulate.r
			if alternative.has("tint"):
				if typeof(alternative["tint"]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(alternative["tint"])) or float(alternative["tint"]) <= 0.0:
					failure = "slot '%s' tint must be a positive number" % slot_name
					break
				tint = float(alternative["tint"])
			var pending_item := {"slot": slot_name, "base": base_part, "texture": lit_texture, "glow": glow_texture,
				"size": size, "pivot": pivot, "offset": offset, "rotation": rotation, "texture_scale": pose_texture_scale, "z": int(pose_z_value), "tint": tint,
				"joint_edges": _joint_edges(texture_def), "rigid": alternative.get("rigid", false) == true}
			if is_mesh:
				var mesh_data: Dictionary = {}
				var mesh_error := _parse_pose_mesh(alternative["mesh"], size, mesh_data)
				if not mesh_error.is_empty():
					failure = "slot '%s' %s" % [slot_name, mesh_error]
					break
				pending_item["mesh"] = mesh_data
			pending.append(pending_item)
		if not failure.is_empty():
			_pose_warning(field, "%s; rejecting this set" % failure)
			continue
		if contains_mesh:
			failure = _pose_mesh_budget_error(seen_slots, pending)
			if not failure.is_empty():
				_pose_warning(field, "%s; rejecting this set" % failure)
				continue
		failure = _pose_layer_counterpart_error(seen_slots, base_entries)
		if not failure.is_empty():
			_pose_warning(field, "%s; rejecting this set" % failure)
			continue
		for item: Dictionary in pending:
			var slot_name: StringName = item["slot"]
			var base_part: CanvasItem = item["base"]
			if not _pose_slots.has(slot_name):
				_pose_slots[slot_name] = {"base": base_part, "base_visible": base_part.visible, "alternatives": {}, "drawn": {}}
			_pose_slot_by_base_id[base_part.get_instance_id()] = slot_name
			# 坐、蹲、跪常用同一張大腿：內容完全一樣就共用同一塊，不重複建。
			var drawn: Dictionary = _pose_slots[slot_name]["drawn"]
			if drawn.has(item):
				(_pose_slots[slot_name]["alternatives"] as Dictionary)[pose_key] = drawn[item]
				continue
			var alternate: CanvasItem
			if item.has("mesh"):
				alternate = _make_pose_mesh(item["mesh"], item["texture"], item["glow"], float(item["tint"]))
			else:
				if _soft_body != null and not item["rigid"]:  # rigid：下襬已經照這個姿勢畫好，不再跟著衣襬骨頭彎一次
					alternate = _make_body_mesh(StringName(_host_bone(base_part).name), String(slot_name), item["texture"], item["glow"], Vector2(item["size"]), item["pivot"],
							Transform2D(float(item["rotation"]), Vector2.ONE * float(item["texture_scale"]), 0.0, item["offset"]), float(item["tint"]))
				# 這個姿勢專用的大腿一樣要在膝蓋彎；髖部本來就照彎好的樣子畫，不再彎一次。
				# rigid：膝蓋也照這個姿勢畫好了，連膝蓋都不再彎。
				if alternate == null and not item["rigid"] and str(_host_bone(base_part).name).begins_with("leg_") and is_zero_approx(float(item["rotation"])) and not force_rigid_limbs:
					alternate = _make_limb_mesh(StringName(_host_bone(base_part).name), item["texture"], item["glow"], Vector2(item["size"]), item["pivot"], item["offset"], float(item["tint"]), false, &"",
							float(item["texture_scale"]), true, item["joint_edges"])
					if alternate != null:
						_limb_art[alternate as RigPartMesh] = str(base_entries[slot_name].get("texture", ""))
				if alternate == null:
					var sprite := _make_sprite(item["texture"], item["glow"], item["pivot"], item["offset"], item["rotation"], float(item["tint"]))
					sprite.scale = Vector2.ONE * float(item["texture_scale"])
					alternate = sprite
			alternate.name = "Pose_%s__%s" % [pose_key, slot_name]
			alternate.material = _light_material
			if alternate is Polygon2D: alternate.set_instance_shader_parameter(&"mesh_normal_basis", true)
			alternate.z_index = int(item["z"])
			alternate.self_modulate = Color(float(item["tint"]), float(item["tint"]), float(item["tint"]), base_part.self_modulate.a)
			alternate.visible = false
			if item.has("mesh"):
				_skeleton.add_child(alternate)
				_configure_pose_mesh_bones(alternate as Polygon2D, item["mesh"])
			elif alternate is RigBodyMesh:
				_skeleton.add_child(alternate)
			else:
				_host_bone(base_part).add_child(alternate)
			(_pose_slots[slot_name]["alternatives"] as Dictionary)[pose_key] = alternate
			if not item.has("mesh"):
				drawn[item] = alternate
			_parts.append(alternate)
			_part_tints.append(float(item["tint"]))
		_pose_sets[pose_key] = {"bind_pose": bind_pose if contains_mesh else {}, "switch": switch_at, "legs": legs}
	_active_pose_set = &""
	_apply_pose_part_visibility()


## Keep pose art coherent across intact armor and the same-bone underlayers it reveals.
func _pose_layer_counterpart_error(selected_slots: Dictionary[StringName, bool], base_entries: Dictionary[StringName, Dictionary]) -> String:
	for slot_name: StringName in selected_slots:
		var part_def: Dictionary = base_entries[slot_name]
		var part_bone := str(part_def.get("bone", ""))
		var is_armor := int(part_def.get("armor_order", 0)) > 0
		var is_under := bool(part_def.get("under", false))
		if not is_armor and not is_under:
			continue
		for counterpart_slot: StringName in base_entries:
			var counterpart: Dictionary = base_entries[counterpart_slot]
			if str(counterpart.get("bone", "")) != part_bone:
				continue
			var counterpart_required := (is_armor and bool(counterpart.get("under", false))) or (is_under and int(counterpart.get("armor_order", 0)) > 0)
			if counterpart_required and not selected_slots.has(counterpart_slot):
				return "slot '%s' must include same-bone armor/damage counterpart '%s'" % [slot_name, counterpart_slot]
	return ""


func _pose_numeric_pair(value: Variant, integral: bool) -> bool:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 2:
		return false
	for component: Variant in value:
		if typeof(component) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(component)):
			return false
		if integral and not is_equal_approx(float(component), roundf(float(component))):
			return false
	return true


func _parse_pose_bind_pose(value: Variant, result: Dictionary) -> String:
	# Bind data is Bone2D-local Transform2D order [xx,xy,yx,yy,ox,oy] for every canonical bone.
	if typeof(value) != TYPE_DICTIONARY:
		return "mesh pose requires a complete bind_pose dictionary"
	var raw: Dictionary = value
	if raw.size() != _order.size():
		return "bind_pose must define every existing bone exactly once (%d required)" % _order.size()
	for bone_name in _order:
		if not raw.has(str(bone_name)):
			return "bind_pose is missing existing bone '%s'" % bone_name
		var matrix: Variant = raw[str(bone_name)]
		if typeof(matrix) != TYPE_ARRAY or (matrix as Array).size() != 6:
			return "bind_pose.%s must be [xx,xy,yx,yy,ox,oy]" % bone_name
		var values: Array = matrix
		var components := PackedFloat32Array()
		for component: Variant in values:
			if typeof(component) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(component)):
				return "bind_pose.%s contains a non-finite transform component" % bone_name
			components.append(float(component))
		for component in components:
			if not is_finite(component):
				return "bind_pose.%s exceeds native transform precision" % bone_name
		var transform := Transform2D(Vector2(components[0], components[1]), Vector2(components[2], components[3]), Vector2(components[4], components[5]))
		if not transform.x.is_finite() or not transform.y.is_finite() or not transform.origin.is_finite() or not is_finite(transform.determinant()):
			return "bind_pose.%s exceeds native transform precision" % bone_name
		if absf(transform.determinant()) <= 0.000001:
			return "bind_pose.%s must be invertible" % bone_name
		result[bone_name] = transform
	for key: Variant in raw.keys():
		if not _bones.has(StringName(str(key))):
			return "bind_pose names unknown bone '%s'" % key
	return ""


func _parse_pose_mesh(value: Dictionary, texture_size: Vector2i, result: Dictionary) -> String:
	# Mesh vertices are in Skeleton2D-local space before the character root transform; UVs stay in native pixels.
	var vertices_value: Variant = value.get("vertices")
	var uvs_value: Variant = value.get("uvs")
	var triangles_value: Variant = value.get("triangles")
	var weights_value: Variant = value.get("weights")
	if typeof(vertices_value) != TYPE_ARRAY or typeof(uvs_value) != TYPE_ARRAY or typeof(triangles_value) != TYPE_ARRAY or typeof(weights_value) != TYPE_ARRAY:
		return "mesh requires vertices, uvs, triangles and weights arrays"
	var raw_vertices: Array = vertices_value
	var raw_uvs: Array = uvs_value
	var raw_triangles: Array = triangles_value
	var raw_weights: Array = weights_value
	if raw_vertices.size() < 3 or raw_uvs.size() != raw_vertices.size() or raw_triangles.size() < 3 or raw_triangles.size() % 3 != 0:
		return "mesh vertex/UV/topology counts are incomplete or mismatched"
	var vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in raw_vertices.size():
		if not _pose_numeric_pair(raw_vertices[i], false) or not _pose_numeric_pair(raw_uvs[i], false):
			return "mesh vertices and UVs must be finite numeric pairs"
		var vertex_pair: Array = raw_vertices[i]
		var uv_pair: Array = raw_uvs[i]
		var vertex := Vector2(float(vertex_pair[0]), float(vertex_pair[1]))
		var uv_point := Vector2(float(uv_pair[0]), float(uv_pair[1]))
		if not vertex.is_finite() or not uv_point.is_finite():
			return "mesh vertex or UV %d exceeds native coordinate precision" % i
		if uv_point.x < 0.0 or uv_point.y < 0.0 or uv_point.x > texture_size.x or uv_point.y > texture_size.y:
			return "mesh UV %d lies outside native texture bounds %s" % [i, texture_size]
		vertices.append(vertex)
		uvs.append(uv_point)
	var triangles := PackedInt32Array()
	var referenced: Dictionary[int, bool] = {}
	for raw_index: Variant in raw_triangles:
		if typeof(raw_index) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(raw_index)) or float(raw_index) != roundf(float(raw_index)):
			return "mesh triangle indices must be finite integers"
		var numeric_index := float(raw_index)
		if numeric_index < 0.0 or numeric_index >= vertices.size():
			return "mesh triangle index %s is outside %d vertices" % [raw_index, vertices.size()]
		var index := int(numeric_index)
		if index < 0 or index >= vertices.size():
			return "mesh triangle index %d is outside %d vertices" % [index, vertices.size()]
		triangles.append(index)
		referenced[index] = true
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		if a == b or b == c or a == c or absf((vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])) <= 0.000001:
			return "mesh triangle %d is degenerate" % (i / 3)
	if referenced.size() != vertices.size():
		return "every mesh vertex must be used by explicit topology"
	if raw_weights.is_empty() or raw_weights.size() > 4:
		return "mesh weights require one to four bone influence arrays"
	var weight_bones: Array[StringName] = []
	var weight_values: Array[PackedFloat32Array] = []
	var unique_bones: Dictionary[StringName, bool] = {}
	var sums := PackedFloat32Array()
	var positive_counts := PackedByteArray()
	sums.resize(vertices.size())
	positive_counts.resize(vertices.size())
	for weight_entry: Variant in raw_weights:
		if typeof(weight_entry) != TYPE_DICTIONARY:
			return "each mesh weight entry must be a {bone, values} dictionary"
		var entry: Dictionary = weight_entry
		var bone_name := StringName(str(entry.get("bone", "")))
		var values_value: Variant = entry.get("values")
		if bone_name == &"" or not _bones.has(bone_name):
			return "mesh weights reference missing bone '%s'" % bone_name
		if unique_bones.has(bone_name):
			return "mesh weights repeat bone '%s'" % bone_name
		if typeof(values_value) != TYPE_ARRAY or (values_value as Array).size() != vertices.size():
			return "mesh weight array for '%s' must match vertex count %d" % [bone_name, vertices.size()]
		var values := PackedFloat32Array()
		for i in vertices.size():
			var component: Variant = values_value[i]
			if typeof(component) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(component)) or float(component) < 0.0 or float(component) > 1.0:
				return "mesh weight '%s' at vertex %d must be finite and in [0,1]" % [bone_name, i]
			var weight := float(component)
			values.append(weight)
			sums[i] += weight
			if weight > 0.0:
				positive_counts[i] += 1
		unique_bones[bone_name] = true
		weight_bones.append(bone_name)
		weight_values.append(values)
	for i in vertices.size():
		if not is_equal_approx(sums[i], 1.0):
			return "mesh weights at vertex %d sum to %s, expected 1" % [i, sums[i]]
		if positive_counts[i] > 4:
			return "mesh vertex %d exceeds four bone influences" % i
	result["vertices"] = vertices
	result["uvs"] = uvs
	result["triangles"] = triangles
	result["weight_bones"] = weight_bones
	result["weight_values"] = weight_values
	return ""


func _pose_mesh_budget_error(replaced_slots: Dictionary[StringName, bool], pending: Array[Dictionary]) -> String:
	var active_vertices := 0
	for mesh in _meshes:
		if not replaced_slots.has(StringName(str(mesh.name))):
			active_vertices += mesh.polygon.size()
	for item: Dictionary in pending:
		if item.has("mesh"):
			active_vertices += (item["mesh"]["vertices"] as PackedVector2Array).size()
	return "active logical mesh geometry uses %d vertices; the existing limit is 500" % active_vertices if active_vertices > 500 else ""


func _make_pose_mesh(mesh_data: Dictionary, texture: Texture2D, glow_texture: Texture2D, tint: float) -> Polygon2D:
	var polygon := Polygon2D.new()
	polygon.texture = texture
	polygon.polygon = mesh_data["vertices"]
	polygon.uv = mesh_data["uvs"]
	polygon.polygons = _pose_mesh_triangles(mesh_data["triangles"])
	polygon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if glow_texture != null:
		var glow := Polygon2D.new()
		glow.name = "Glow"
		glow.texture = glow_texture
		glow.polygon = polygon.polygon
		glow.uv = polygon.uv
		glow.polygons = polygon.polygons
		glow.light_mask = 0
		glow.material = _glow_material()
		glow.self_modulate = Color(GLOW_INTENSITY * tint, GLOW_INTENSITY * tint, GLOW_INTENSITY * tint, 1.0)
		glow.texture_filter = polygon.texture_filter
		polygon.add_child(glow)
	return polygon


func _pose_mesh_triangles(indices: PackedInt32Array) -> Array[PackedInt32Array]:
	var triangles: Array[PackedInt32Array] = []
	for i in range(0, indices.size(), 3):
		triangles.append(PackedInt32Array([indices[i], indices[i + 1], indices[i + 2]]))
	return triangles


func _configure_pose_mesh_bones(polygon: Polygon2D, mesh_data: Dictionary) -> void:
	polygon.skeleton = polygon.get_path_to(_skeleton)
	var bones: Array[StringName] = mesh_data["weight_bones"]
	var weights: Array[PackedFloat32Array] = mesh_data["weight_values"]
	for i in bones.size():
		polygon.add_bone(_skeleton.get_path_to(_bones[bones[i]]), weights[i])
	var glow := polygon.get_node_or_null("Glow") as Polygon2D
	if glow != null:
		glow.skeleton = glow.get_path_to(_skeleton)
		for i in bones.size():
			glow.add_bone(_skeleton.get_path_to(_bones[bones[i]]), weights[i])


func _normal_path(texture_path: String) -> String:
	return texture_path.get_basename() + "_n." + texture_path.get_extension()


func _part_has_glow(part: CanvasItem) -> bool:
	for child in part.get_children():
		if child is Sprite2D and (child as Sprite2D).material == _glow_material() and (child as Sprite2D).texture != null:
			return true
		if child is Polygon2D and (child as Polygon2D).material == _glow_material() and (child as Polygon2D).texture != null:
			return true
	return false


func _pose_warning(field: String, reason: String) -> void:
	push_warning("[CharacterRig] %s.%s invalid; %s" % [skin_id, field, reason])


func _apply_pose_part_visibility() -> void:
	for slot_name: StringName in _pose_slots:
		var slot: Dictionary = _pose_slots[slot_name]
		var base_part: CanvasItem = slot["base"]
		var selected: CanvasItem = base_part
		var alternatives: Dictionary = slot["alternatives"]
		if _active_pose_set != &"" and alternatives.has(_active_pose_set):
			selected = alternatives[_active_pose_set]
		var eligible := bool(slot["base_visible"])
		base_part.visible = eligible and selected == base_part
		for alternative: CanvasItem in alternatives.values():
			alternative.visible = eligible and alternative == selected


func _base_part_is_visible(base_part: CanvasItem) -> bool:
	var slot_name: StringName = _pose_slot_by_base_id.get(base_part.get_instance_id(), &"")
	if slot_name != &"" and _pose_slots.has(slot_name):
		return bool(_pose_slots[slot_name]["base_visible"])
	return base_part.visible


## 這個基本零件目前畫面上實際顯示的是哪一個（姿勢專用零件替換時回傳替換的那一個）。
func shown_part(base_part: CanvasItem) -> CanvasItem:
	return _active_part_for_base(base_part)


func _active_part_for_base(base_part: CanvasItem) -> CanvasItem:
	var slot_name: StringName = _pose_slot_by_base_id.get(base_part.get_instance_id(), &"")
	if slot_name == &"" or not _pose_slots.has(slot_name):
		return base_part
	var alternatives: Dictionary = _pose_slots[slot_name]["alternatives"]
	return alternatives.get(_active_pose_set, base_part) if _active_pose_set != &"" else base_part


func _set_base_part_visible(base_part: CanvasItem, visible: bool) -> void:
	var slot_name: StringName = _pose_slot_by_base_id.get(base_part.get_instance_id(), &"")
	if slot_name == &"" or not _pose_slots.has(slot_name):
		base_part.visible = visible
		return
	_pose_slots[slot_name]["base_visible"] = visible
	_apply_pose_part_visibility()


## Optional top-level eye_states are intentionally separate from portrait.blink, which describes portrait paint-over data.
## A bad or incomplete state set leaves the original head texture and its glow untouched.
func _setup_eye_states(skin: Dictionary) -> void:
	_eye_blink = null
	_eye_part = null
	_eye_glow = null
	_eye_open_texture = null
	_eye_half_texture = null
	_eye_closed_texture = null
	_eye_open_glow = null
	_eye_half_glow = null
	_eye_closed_glow = null
	_eye_state = &"open"
	_expressions = {}
	_expression = &""
	if not skin.has("eye_states"):
		return
	var config: Variant = skin["eye_states"]
	if typeof(config) != TYPE_DICTIONARY:
		_eye_warning("eye_states", "expected a dictionary; keeping the original head")
		return
	var part_name := str(config.get("part", ""))
	if part_name.is_empty():
		_eye_warning("eye_states.part", "expected the name of an existing head Sprite2D")
		return
	var head_sprite: Sprite2D
	for candidate in _parts:
		if str(candidate.name) != part_name:
			continue
		if not candidate is Sprite2D or head_sprite != null:
			_eye_warning("eye_states.part", "must identify exactly one Sprite2D; keeping the original head")
			return
		head_sprite = candidate as Sprite2D
	if head_sprite == null or head_sprite.texture == null:
		_eye_warning("eye_states.part", "does not resolve to a textured Sprite2D; keeping the original head")
		return
	if head_sprite.material != _light_material:
		_eye_warning("eye_states.part", "head does not use the shared character-light material; keeping the original head")
		return

	var texture_defs_value: Variant = skin.get("textures", {})
	var parts_value: Variant = skin.get("parts", [])
	if typeof(texture_defs_value) != TYPE_DICTIONARY or typeof(parts_value) != TYPE_ARRAY:
		_eye_warning("eye_states", "textures and parts must be dictionaries/arrays; keeping the original head")
		return
	var textures: Dictionary = texture_defs_value
	var original_key := ""
	var part_matches := 0
	for entry: Variant in parts_value:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var entry_name := str(entry.get("name", entry.get("texture", "")))
		if entry_name == part_name:
			part_matches += 1
			original_key = str(entry.get("texture", ""))
	if part_matches != 1 or not textures.has(original_key):
		_eye_warning("eye_states.part", "must map to exactly one existing parts texture; keeping the original head")
		return

	var open_key := str(config.get("open_texture", original_key))
	var half_key := str(config.get("half_texture", ""))
	var closed_key := str(config.get("closed_texture", ""))
	if open_key.is_empty() or half_key.is_empty() or closed_key.is_empty():
		_eye_warning("eye_states", "open_texture (optional), half_texture, and closed_texture must name textures")
		return
	var open_def_value: Variant = textures.get(open_key)
	if typeof(open_def_value) != TYPE_DICTIONARY:
		_eye_warning("eye_states.open_texture", "texture definition is missing; keeping the original head")
		return
	var open_def: Dictionary = open_def_value
	var expected_size := head_sprite.texture.get_size()
	var expected_pivot := -head_sprite.offset
	if not _valid_eye_metadata(open_def, expected_size, expected_pivot, "eye_states.open_texture"):
		return
	var open_path := _eye_texture_path(open_def)
	var original_path := _eye_texture_path(textures[original_key])
	var normal_required := ResourceLoader.exists(_eye_normal_map_path(original_path))
	if not ResourceLoader.exists(open_path):
		_eye_warning("eye_states.open_texture", "source file is missing: %s; keeping the original head" % open_path)
		return
	var open_raw := load(open_path) as Texture2D
	if open_raw == null or open_raw.get_size() != Vector2(expected_size):
		_eye_warning("eye_states.open_texture", "source file is unreadable or has the wrong dimensions: %s" % open_path)
		return
	var open_texture := head_sprite.texture if open_key == original_key else LitTextures.load_texture(open_path, expected_size)
	if open_texture == null or open_texture.get_size() != Vector2(expected_size):
		_eye_warning("eye_states.open_texture", "LitTextures returned an invalid texture; keeping the original head")
		return
	if not _eye_normal_map_matches(open_path, expected_size, "eye_states.open_texture", normal_required):
		return

	var half_texture := _load_eye_state_texture(textures, half_key, expected_size, expected_pivot, "eye_states.half_texture", normal_required)
	if half_texture == null:
		return
	var closed_texture := _load_eye_state_texture(textures, closed_key, expected_size, expected_pivot, "eye_states.closed_texture", normal_required)
	if closed_texture == null:
		return

	var glow_node := _find_eye_glow(head_sprite)
	var has_glow := glow_node != null
	var open_glow := _load_eye_glow(open_def, expected_size, has_glow, "eye_states.open_texture")
	if has_glow and open_glow == null:
		return
	var half_def: Dictionary = textures[half_key]
	var half_glow := _load_eye_glow(half_def, expected_size, has_glow, "eye_states.half_texture")
	if has_glow and half_glow == null:
		return
	var closed_def: Dictionary = textures[closed_key]
	var closed_glow := _load_eye_glow(closed_def, expected_size, has_glow, "eye_states.closed_texture")
	if has_glow and closed_glow == null:
		return
	if not has_glow:
		for pair: Array in [["open_texture", open_def], ["half_texture", half_def], ["closed_texture", closed_def]]:
			var glow_value: Variant = pair[1].get("glow", "")
			if typeof(glow_value) != TYPE_STRING or not str(glow_value).is_empty():
				_eye_warning("eye_states.%s" % pair[0], "glow data requires an existing glow slot; keeping the original head")
				return

	var timing_value: Variant = config.get("timing", {})
	var timing: Dictionary = timing_value if typeof(timing_value) == TYPE_DICTIONARY else {}
	if typeof(timing_value) != TYPE_DICTIONARY:
		_eye_warning("eye_states.timing", "expected a dictionary; using EyeBlink safe defaults")
	var blink: Variant = EYE_BLINK_SCRIPT.new()
	blink.setup(skin_id, timing)
	_eye_part = head_sprite
	_eye_glow = glow_node
	_eye_open_texture = open_texture
	_eye_half_texture = half_texture
	_eye_closed_texture = closed_texture
	_eye_open_glow = open_glow
	_eye_half_glow = half_glow
	_eye_closed_glow = closed_glow
	_eye_blink = blink
	_eye_part.texture = _eye_open_texture
	if _eye_glow != null:
		_eye_glow.texture = _eye_open_glow
	_load_expressions(config, textures, expected_size, expected_pivot, normal_required)


## eye_states.expressions：{表情名稱: 貼圖名稱}。貼圖和眨眼圖一樣要與頭同尺寸、同支點、有法線；頭有發光層的角色不支援（沒有對應的發光圖）。
## 壞掉的那一個記錄警告後略過，其他照常。
func _load_expressions(config: Dictionary, textures: Dictionary, expected_size: Vector2i, expected_pivot: Vector2, normal_required: bool) -> void:
	var value: Variant = config.get("expressions", {})
	if typeof(value) != TYPE_DICTIONARY:
		_eye_warning("eye_states.expressions", "expected a dictionary of expression name to texture name")
		return
	for expression_name: Variant in value:
		var field := "eye_states.expressions.%s" % expression_name
		if _eye_glow != null:
			_eye_warning(field, "the head has a glow layer and expressions have none; skipping")
			continue
		var texture := _load_eye_state_texture(textures, str(value[expression_name]), expected_size, expected_pivot, field, normal_required)
		if texture != null:
			_expressions[StringName(str(expression_name))] = texture


## 換成指定的固定表情（空字串＝回到平常、照常眨眼）。沒有這個表情時回傳 false，頭不變。
func set_expression(expression_name: StringName) -> bool:
	if expression_name == &"":
		_expression = &""
		if _eye_part != null:
			_eye_part.texture = {&"half": _eye_half_texture, &"closed": _eye_closed_texture}.get(_eye_state, _eye_open_texture)
		return true
	if _eye_part == null or not _expressions.has(expression_name):
		return false
	_expression = expression_name
	_eye_part.texture = _expressions[expression_name]
	return true


func _valid_eye_metadata(definition: Dictionary, expected_size: Vector2i, expected_pivot: Vector2, field: String) -> bool:
	var file_value: Variant = definition.get("file", "")
	var size_value: Variant = definition.get("size")
	var pivot_value: Variant = definition.get("pivot")
	if typeof(file_value) != TYPE_STRING or str(file_value).is_empty():
		_eye_warning(field, "texture file must be a non-empty path")
		return false
	if typeof(size_value) != TYPE_ARRAY or (size_value as Array).size() != 2:
		_eye_warning(field, "texture size must contain two values")
		return false
	if typeof(pivot_value) != TYPE_ARRAY or (pivot_value as Array).size() != 2:
		_eye_warning(field, "texture pivot must contain two values")
		return false
	for value: Variant in size_value:
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
			_eye_warning(field, "texture size contains a non-finite or non-numeric value")
			return false
	for value: Variant in pivot_value:
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
			_eye_warning(field, "texture pivot contains a non-finite or non-numeric value")
			return false
	var declared_size := Vector2(float(size_value[0]), float(size_value[1]))
	var declared_pivot := Vector2(float(pivot_value[0]), float(pivot_value[1]))
	if declared_size.x <= 0.0 or declared_size.y <= 0.0 or declared_size != Vector2(expected_size):
		_eye_warning(field, "texture size must match the original head canvas %s" % expected_size)
		return false
	if not declared_pivot.is_equal_approx(expected_pivot):
		_eye_warning(field, "texture pivot must match the original head pivot %s" % expected_pivot)
		return false
	return true


func _eye_texture_path(definition: Dictionary) -> String:
	return RigLibrary.character_dir(skin_id).path_join(str(definition.get("file", "")))


func _load_eye_state_texture(textures: Dictionary, texture_key: String, expected_size: Vector2i, expected_pivot: Vector2, field: String, normal_required: bool) -> Texture2D:
	var definition_value: Variant = textures.get(texture_key)
	if typeof(definition_value) != TYPE_DICTIONARY:
		_eye_warning(field, "texture '%s' is missing; keeping the original head" % texture_key)
		return null
	var definition: Dictionary = definition_value
	if not _valid_eye_metadata(definition, expected_size, expected_pivot, field):
		return null
	var path := _eye_texture_path(definition)
	if not ResourceLoader.exists(path):
		_eye_warning(field, "source file is missing: %s; keeping the original head" % path)
		return null
	var raw := load(path) as Texture2D
	if raw == null or raw.get_size() != Vector2(expected_size):
		_eye_warning(field, "source file is unreadable or has the wrong dimensions: %s" % path)
		return null
	if not _eye_normal_map_matches(path, expected_size, field, normal_required):
		return null
	var texture := LitTextures.load_texture(path, expected_size)
	if texture == null or texture.get_size() != Vector2(expected_size):
		_eye_warning(field, "LitTextures returned an invalid texture; keeping the original head")
		return null
	return texture


func _eye_normal_map_path(path: String) -> String:
	return path.get_basename() + "_n." + path.get_extension()


func _eye_normal_map_matches(path: String, expected_size: Vector2i, field: String, required: bool) -> bool:
	var normal_path := _eye_normal_map_path(path)
	if not ResourceLoader.exists(normal_path):
		if required:
			_eye_warning(field, "a normal map is required to preserve the original head lighting: %s" % normal_path)
			return false
		return true
	var normal := load(normal_path) as Texture2D
	if normal == null or normal.get_size() != Vector2(expected_size):
		_eye_warning(field, "normal map must match the head canvas %s: %s" % [expected_size, normal_path])
		return false
	return true


func _find_eye_glow(sprite: Sprite2D) -> Sprite2D:
	for child in sprite.get_children():
		if child is Sprite2D and (child as Sprite2D).material == _glow_material():
			return child as Sprite2D
	return null


func _load_eye_glow(definition: Dictionary, expected_size: Vector2i, required: bool, field: String) -> Texture2D:
	var glow_value: Variant = definition.get("glow", "")
	if typeof(glow_value) != TYPE_STRING:
		_eye_warning(field, "glow must be a path string when present")
		return null
	var glow_file := str(glow_value)
	if glow_file.is_empty():
		if required:
			_eye_warning(field, "glow texture is required to preserve the existing head glow")
		return null
	if not required:
		_eye_warning(field, "glow texture has no existing glow slot; keeping the original head")
		return null
	var path := RigLibrary.character_dir(skin_id).path_join(glow_file)
	if not ResourceLoader.exists(path):
		_eye_warning(field, "glow source file is missing: %s" % path)
		return null
	var glow := RigLibrary.optional_texture(path)
	if glow == null or glow.get_size() != Vector2(expected_size):
		_eye_warning(field, "glow texture must match the head canvas %s: %s" % [expected_size, path])
		return null
	return glow


func _eye_warning(field: String, reason: String) -> void:
	push_warning("[CharacterRig] %s.%s invalid; %s" % [skin_id, field, reason])


## 身體的頭上嘴在哪裡（NE-696）；沒登記的（面罩、機械）嘴不動。
const HEAD_MOUTHS := "res://data/ui/head_mouths.json"
static var _head_mouths: Dictionary = {}
var _jaw_part: Sprite2D
var _jaw_shape := Vector4.ZERO
var _jaw_known := false


## 說話時嘴張多開（0～1）。
func open_mouth(amount: float) -> void:
	if not _jaw_known:
		_jaw_known = true
		_find_mouth()
	if is_instance_valid(_jaw_part):
		_jaw_part.set_instance_shader_parameter(&"jaw_shape", _jaw_shape * Vector4(1.0, 1.0, clampf(amount, 0.0, 1.0), 1.0))


func _find_mouth() -> void:
	if _head_mouths.is_empty():
		_head_mouths = RigLibrary.load_json(HEAD_MOUTHS)
	var mouth: Dictionary = {}
	for part in _parts:
		if part is Sprite2D and part.name == &"head" and part.material == _light_material:
			var art: Texture2D = (part as Sprite2D).texture
			if art is CanvasTexture:
				art = (art as CanvasTexture).diffuse_texture
			# 換了衣服的人借用本人的頭：照圖放在誰的資料夾找
			mouth = _head_mouths.get(art.resource_path.simplify_path().trim_prefix("res://art/characters/").get_slice("/", 0), {}) if art != null else {}
			_jaw_part = part if not mouth.is_empty() else null
	if _jaw_part == null:
		return
	_jaw_part.set_instance_shader_parameter(&"jaw", Vector4(mouth["corner"][0], mouth["corner"][1], mouth["front"][0], mouth["front"][1]))
	_jaw_shape = Vector4(mouth.get("bow", 0.0), mouth["chin"], mouth["open"], float(mouth["scale"]) * (-1.0 if mouth.has("drape") else 1.0))


func _update_eye_states(delta: float, input: RigInput) -> void:
	if _eye_blink == null or _eye_part == null or _expression != &"":
		return
	var state: StringName = _eye_blink.update(delta, input.talking, input.dead)
	if state == _eye_state:
		return
	_eye_state = state
	match state:
		&"open":
			_eye_part.texture = _eye_open_texture
			if _eye_glow != null:
				_eye_glow.texture = _eye_open_glow
		&"half":
			_eye_part.texture = _eye_half_texture
			if _eye_glow != null:
				_eye_glow.texture = _eye_half_glow
		&"closed":
			_eye_part.texture = _eye_closed_texture
			if _eye_glow != null:
				_eye_glow.texture = _eye_closed_glow


const HAIR_OVER_SLEEVE := 4  ## 馬尾從 -9 到遠側袖子（-6）的前面
const HAND_OVER_GUN := 14  ## 後手握著拆下來的零件時往前幾層：從 -6 到槍（第 7 層）的前面


func _update_hand_grips(input: RigInput) -> void:
	if (input.gun_lower > 0.0) != _hair_ahead:
		_hair_ahead = not _hair_ahead
		for part in _hair_parts:
			part.z_index += HAIR_OVER_SLEEVE if _hair_ahead else -HAIR_OVER_SLEEVE
	for entry in _hand_grips:
		var closed := not _weapon_def.is_empty() and not input.dead
		if entry["bone"] == &"hand_front":
			closed = closed or ((input.melee_grip or input.hand_grip_front) and not input.dead)
		if entry["bone"] == &"hand_back":
			_hold_fore_end(entry, closed and input.two_handed and not input.shield_forward and not input.hand_grip_back and input.action == &"",
					maxf(input.back_hand_away, animator.readiness.stand))
			closed = closed and input.two_handed and not input.shield_forward and input.action == &"" and animator.readiness.stand < 0.5
			# 拿著近戰武器時後手握在桿上就一直是握拳；以前用「招式路徑權重 > 0」判斷，收招最後一格權重剛好歸零、動作還沒結束，
			# 那一格會換成張開的手、握點偏移變 0，手腕跳 2 像素（NE-489）。
			closed = closed or (second_hand_on_weapon and input.melee_second and not input.dead and (input.action == &"" or input.melee_grip))
			closed = closed or (input.hand_grip_back and not input.dead)
			# 槍垂下去時托護木的手一離開就張開，不捏著空拳；握點照樣慢慢交接，手腕不會跳
			entry["dropping"] = entry.get("fore", &"") != &"" and animator.readiness.stand >= FORE_END_UNTIL
			closed = closed and not input.back_hand_open and not entry["dropping"]
			if input.back_hand_over != entry["over_gun"]:
				entry["over_gun"] = input.back_hand_over
				(entry["sprite"] as Sprite2D).z_index += HAND_OVER_GUN if input.back_hand_over else -HAND_OVER_GUN
		_set_hand_closed(entry, closed)


const FORE_END_UNTIL := 0.12  ## 手離開護木幾成就不再是托著的樣子


## 後手托著這把槍的護木（weapons.json 的 hold）：用那一種握法；離開時握點和手的角度慢慢換回握拳，手腕不會跳。
func _hold_fore_end(entry: Dictionary, on_gun: bool, away: float) -> void:
	var hold := StringName(str(_weapon_def.get("hold", "")))
	var holds: bool = on_gun and hold != &"" and entry["shapes"].has(hold)
	if not holds and entry.get("fore", &"") == &"":
		return
	var shape := hold if holds and away < FORE_END_UNTIL else &"fist" if holds else &""
	if shape != entry.get("fore", &""):
		entry["fore"] = shape
		set_hand_shape(&"back", hold if shape == hold else &"")
	var turn_back := 1.0
	if holds:
		turn_back = clampf(away, 0.0, 1.0)
		entry["offset"] = (entry["shapes"][hold]["offset"] as Vector2).lerp(entry["shapes"][&""]["offset"], turn_back)
	(entry["sprite"] as Sprite2D).rotation = float(entry["shapes"][hold]["tilt"]) * (1.0 - turn_back) if holds else 0.0


## 角色資料裡的 texture_scale 能不能用：有限的正數。
static func _is_scale(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) > 0.0


## 握拳以外的握法（character.json 的 grip_shapes：名稱→貼圖、接觸點 offset、手腕最多彎幾度 bend），例如拿筷子、托碗。壞掉的那一種記警告後略過。
func _load_grip_shapes(entry: Dictionary, shapes: Variant, textures: Dictionary, base_dir: String) -> void:
	entry["shapes"] = {&"": {"grip_texture": entry["grip_texture"], "grip_pivot": entry["grip_pivot"], "grip_scale": entry["grip_scale"], "offset": entry["offset"], "bend": -1.0, "over": null, "over_z": 2}}
	entry["bend"] = -1.0
	for shape_name: String in (shapes if shapes is Dictionary else {}):
		var shape: Dictionary = shapes[shape_name] if shapes[shape_name] is Dictionary else {}
		var def: Dictionary = textures.get(str(shape.get("texture", "")), {})
		var path := base_dir.path_join(str(def.get("file", "")))
		var offset := RigLibrary.vec2(shape.get("offset"))
		var density: Variant = def.get("texture_scale", _texture_scale)
		if def.is_empty() or not ResourceLoader.exists(path) or not offset.is_finite() or not _is_scale(density):
			push_warning("[CharacterRig] %s/%s 的握法 %s 缺貼圖或接觸點，或 texture_scale（%s）不是正數，略過" % [skin_id, entry["bone"], shape_name, str(density)])
			continue
		entry["shapes"][StringName(shape_name)] = {"grip_texture": LitTextures.load_texture(path, Vector2i(RigLibrary.vec2(def.get("size")))), "grip_pivot": RigLibrary.vec2(def.get("pivot")),
			"grip_scale": Vector2.ONE * float(density), "offset": offset, "bend": deg_to_rad(clampf(float(shape.get("bend", 50.0)), 0.0, 90.0)), "over": null}
		# tilt：整隻手繞著手腕轉幾度，握點跟著轉
		var tilt := deg_to_rad(clampf(float(shape.get("tilt", 0.0)), -90.0, 90.0))
		entry["shapes"][StringName(shape_name)].merge({"offset": offset.rotated(tilt), "tilt": tilt, "over_z": int(shape.get("over_z", 2))}, true)
		# over：握著東西時畫在東西前面的那一片（捏紙的拇指、托槍的四指），和握著的手同一個畫布；over_z 是比手高幾層
		var over_def: Dictionary = textures.get(str(shape.get("over", "")), {})
		var over_path := base_dir.path_join(str(over_def.get("file", "")))
		if not over_def.is_empty() and ResourceLoader.exists(over_path):
			entry["shapes"][StringName(shape_name)]["over"] = LitTextures.load_texture(over_path, Vector2i(RigLibrary.vec2(over_def.get("size"))))


## 手合起來時用哪一種握法（空字串＝握拳）。沒有這種握法時回傳 false，維持原本的。
func set_hand_shape(which: StringName, shape: StringName) -> bool:
	for entry in _hand_grips:
		if entry["bone"] != (&"hand_front" if which == &"front" else &"hand_back"):
			continue
		if not entry["shapes"].has(shape):
			return false
		entry.merge(entry["shapes"][shape], true)
		if entry["closed"]:
			entry["closed"] = false
			_set_hand_closed(entry, true)
		return true
	return shape == &""


## 這種握法手腕最多彎多少（弧度）；負的＝照握拳的上限。
func grip_bend(hand: StringName) -> float:
	for entry in _hand_grips:
		if entry["bone"] == hand:
			return entry["bend"]
	return -1.0


func _set_hand_closed(entry: Dictionary, closed: bool) -> void:
	if closed == entry["closed"]:
		return
	var sprite: Sprite2D = entry["sprite"]
	sprite.texture = entry["grip_texture"] if closed else entry["open_texture"]
	sprite.offset = -entry["grip_pivot"] if closed else -entry["open_pivot"]
	sprite.scale = entry["grip_scale"] if closed else entry["open_scale"]
	entry["closed"] = closed
	_show_over(sprite, entry.get("over") if closed else null, entry.get("over_z", 2))
	sprite.reset_physics_interpolation()  # 兩張圖的大小不同：不從舊的大小補間過來，不然會閃一格巨大的手


## 手指夾著東西：拇指那一片疊在東西前面，位置、大小、亮度都跟手一樣。
func _show_over(hand: Sprite2D, texture: Texture2D, above: int) -> void:
	var over := hand.get_node_or_null(^"Over") as Sprite2D
	if over == null:
		if texture == null:
			return
		over = Sprite2D.new()
		over.name = "Over"
		over.centered = false
		over.use_parent_material = true
		hand.add_child(over)
	over.z_index = above
	over.visible = texture != null
	over.texture = texture
	over.offset = hand.offset
	over.self_modulate = hand.self_modulate


func _texture_glow_gain(value: Variant, tex_name: String) -> float:
	if typeof(value) in [TYPE_INT, TYPE_FLOAT]:
		var gain := float(value)
		if is_finite(gain) and gain >= 0.0 and gain <= 1.5:
			return gain
	push_warning("[CharacterRig] %s/textures/%s/glow_gain must be between 0 and 1.5; using 1.0" % [skin_id, tex_name])
	return 1.0


func _make_sprite(texture: Texture2D, glow_texture: Texture2D, pivot: Vector2, part_pos: Vector2, part_rot: float, glow_tint: float) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.texture = texture
	sprite.offset = -pivot
	sprite.scale = Vector2.ONE * _texture_scale
	sprite.position = part_pos
	sprite.rotation = part_rot
	if glow_texture != null:
		var glow_sprite := _make_glow_sprite()
		glow_sprite.texture = glow_texture
		glow_sprite.offset = sprite.offset
		glow_sprite.self_modulate = Color(GLOW_INTENSITY * glow_tint, GLOW_INTENSITY * glow_tint, GLOW_INTENSITY * glow_tint, 1.0)
		sprite.add_child(glow_sprite)
	return sprite


## 零件在資料裡掛的那根骨頭；連續的身體零件實際掛在骨架底下，從它自己的紀錄拿。
static func _host_bone(part: CanvasItem) -> Bone2D:
	return (part as RigBodyMesh).host if part is RigBodyMesh else part.get_parent() as Bone2D


## 骨盆、胸上的零件與裙襬做成連續的身體網格（NE-585）；其他零件回傳 null，照原本的做法建。
func _make_body_mesh(bone_name: StringName, part_name: String, texture: Texture2D, glow_texture: Texture2D, size: Vector2, pivot: Vector2, frame: Transform2D, glow_tint: float) -> RigBodyMesh:
	var skirt := SoftBody.skirt_of(part_name) if _parent.get(bone_name, &"") == &"hip" and bone_name == &"coat_1" else SoftBody.NONE
	if bone_name != &"hip" and bone_name != &"chest" and skirt == SoftBody.NONE:
		return null
	var mesh := RigBodyMesh.new()
	if not mesh.setup_body(texture, size, pivot, _bones[bone_name], frame, _soft_body, _rest_at, _bones, skirt):
		mesh.free()
		return null
	if glow_texture != null:
		mesh.set_glow(glow_texture, _glow_material(), Color(GLOW_INTENSITY * glow_tint, GLOW_INTENSITY * glow_tint, GLOW_INTENSITY * glow_tint, 1.0))
	_body_meshes.append(mesh)
	return mesh


## 肢體零件（上臂、前臂、大腿、小腿）靠近關節時做成可彎曲的網格，回傳 null＝這個零件維持剛體（不是肢體、碰不到關節、骨架沒有成對的上下段）。
func _make_limb_mesh(bone_name: StringName, texture: Texture2D, glow_texture: Texture2D, size: Vector2, pivot: Vector2, part_pos: Vector2, glow_tint: float, attach_root := false, bend_partner: StringName = &"", texture_scale := _texture_scale, drawn_for_pose := false, joint_edges := PackedFloat32Array(), seat := Vector2.ZERO) -> RigPartMesh:
	var limb := _limb_of(bone_name)
	if bend_partner != &"":
		if not _bones.has(bend_partner) or _parent.get(bend_partner, &"") != bone_name:
			push_warning("[CharacterRig] %s/%s bend_partner must be an immediate child bone: %s; using rigid part" % [skin_id, bone_name, bend_partner])
			return null
		limb = {"upper": true, "partner": bend_partner, "zone": _rest[bend_partner].length() * _limb_zone}
	if limb.is_empty():
		return null
	var partner_name: StringName = limb["partner"]
	var is_upper: bool = limb["upper"]
	var joint_y: float = _rest[partner_name].y if is_upper else 0.0
	var zone: float = float(limb["zone"])
	var direction: int = int(limb.get("direction", 1 if is_upper else -1))
	var node_transform := Transform2D(0.0, Vector2.ONE * texture_scale, 0.0, part_pos)
	if not RigPartMesh.reaches_joint(RigPartMesh.vertical_span(size, pivot, node_transform), joint_y, zone, direction > 0):
		return null
	var mesh := RigPartMesh.new()
	mesh.position = part_pos
	mesh.scale = Vector2.ONE * texture_scale
	mesh.joint_edges = joint_edges
	mesh.seat = seat
	mesh.watches = _bone_watches
	var drawn_poses: Variant = RigLibrary.character(skin_id).get("pose_parts")
	if drawn_poses is Dictionary and drawn_poses.has("crouch"):
		mesh.root_rows = RigPartMesh.ZONE_ROWS
	var root_partner: Bone2D = _bones.get(_parent.get(bone_name, &"")) if is_upper and not drawn_for_pose and (String(bone_name).begins_with("leg_") or attach_root) else null
	# Both thigh textures were cut around the same illustrated hip.
	# A far-side copy offset must not pull that root away from the pelvis.
	var root_origin: Vector2 = Vector2(0.0, _rest[bone_name].y) if String(bone_name).begins_with("leg_") else _rest[bone_name]
	if not mesh.setup(texture, size, pivot, _bones[bone_name], _bones[partner_name], is_upper, _rest[bone_name], _rest[partner_name], zone, direction, root_partner, zone, root_origin):
		mesh.free()
		return null
	if glow_texture != null:
		mesh.set_glow(glow_texture, _glow_material(), Color(GLOW_INTENSITY * glow_tint, GLOW_INTENSITY * glow_tint, GLOW_INTENSITY * glow_tint, 1.0))
	_meshes.append(mesh)
	return mesh


## 貼圖資料裡臀下摺線的位置（RigPartMesh.seat）；沒寫就是臀不在這張圖上。
func _seat_span(texture_def: Dictionary, texture_name: String) -> Vector2:
	if not texture_def.has("seat"):
		return Vector2.ZERO
	var span := RigLibrary.vec2(texture_def["seat"], Vector2.ZERO)
	if not span.is_finite() or span.x <= 0.0 or span.y <= span.x:
		push_warning("[CharacterRig] %s/%s 的 seat 要是兩個由小到大的正數：%s" % [skin_id, texture_name, texture_def["seat"]])
		return Vector2.ZERO
	return span


## 貼圖資料裡關節附近的內側輪廓（RigPartMesh.joint_edges）；沒寫或寫壞就是空的，關節照舊直接混合。
static func _joint_edges(texture_def: Dictionary) -> PackedFloat32Array:
	var edges := PackedFloat32Array()
	var values: Variant = texture_def.get("joint_edges", [])
	if values is Array:
		for value: Variant in values:
			if value is not float or not is_finite(value):
				return PackedFloat32Array()
			edges.append(value)
	return edges


## 骨頭 bone_name 若是肢體的上段（xxx_upper，子骨頭 xxx_lower）或下段，回傳 {upper, lower, partner, zone}；否則空字典。
## 混合半徑 zone ＝ 下段骨頭長度 × limb_zone（骨架定義可用 "limb_zone" 調整，預設 0.3）。
func _limb_of(bone_name: StringName) -> Dictionary:
	if bone_name in [&"hip", &"chest"] and _bones.has(&"chest") and _parent.get(&"chest", &"") == &"hip":
		var is_pelvis := bone_name == &"hip"
		# Chest extends upward: both sides must blend toward the same waist, not away from it.
		return {"upper": is_pelvis, "partner": &"chest" if is_pelvis else &"hip", "zone": _rest[&"chest"].length() * _limb_zone, "direction": -1 if is_pelvis else 1}
	var text := String(bone_name)
	var upper_name := bone_name
	var lower_name := bone_name
	var is_upper := text.ends_with("_upper")
	if is_upper:
		lower_name = StringName(text.trim_suffix("_upper") + "_lower")
	elif text.ends_with("_lower"):
		upper_name = StringName(text.trim_suffix("_lower") + "_upper")
	else:
		return {}
	if not (_bones.has(upper_name) and _bones.has(lower_name)) or _parent.get(lower_name, &"") != upper_name:
		return {}
	var fraction := float(_limb_zone)
	return {"upper": is_upper, "lower": lower_name, "partner": lower_name if is_upper else upper_name, "zone": _rest[lower_name].length() * fraction}


## 發光層：加法混合、不受場景光源影響、HDR 增亮產生泛光。
func _make_glow_sprite() -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.light_mask = 0
	sprite.material = _glow_material()
	return sprite


## 發光層共用的材質（加法混合、不受場景光源影響）。
static func _glow_material() -> CanvasItemMaterial:
	if _glow_shared == null:
		_glow_shared = CanvasItemMaterial.new()
		_glow_shared.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_glow_shared.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _glow_shared


static func _part_transform(part: CanvasItem) -> Transform2D:
	return (part as RigBodyMesh).anchor_transform() if part is RigBodyMesh else (part as Node2D).global_transform


func _spawn_debris(part: CanvasItem) -> void:
	if _armor_debris:
		var offset: Vector2 = (part as RigPartMesh).pivot_offset if part is RigPartMesh else (part as Sprite2D).offset
		var texture: Texture2D = (part as RigPartMesh).texture if part is RigPartMesh else (part as Sprite2D).texture
		var debris := RigDebris.spawn(texture, _part_transform(part), offset, Vector2(BREAK_IMPULSE.x * -facing * randf_range(0.6, 1.2), BREAK_IMPULSE.y * randf_range(0.8, 1.2)), part.self_modulate, _fill, _light_cap, part.light_mask)
		if debris != null:
			debris.lie_flat(true)  # 落地後平躺，不繞著關節轉進地板
			if not Fx.add_world_node(debris):
				debris.cancel()
		Fx.burst(_part_transform(part).origin, Palette.ARMOR, 6, 120.0, 0.3)
	else:
		Fx.cloth_tear(_cloth_debris_origin(part), facing)


## Pose mesh alternatives live at Skeleton origin; resolve them back to their logical part's bone anchor.
func _cloth_debris_origin(part: CanvasItem) -> Vector2:
	if part is RigBodyMesh:
		return _part_transform(part).origin
	if not part is Polygon2D or part is RigPartMesh or part.get_parent() != _skeleton:
		return part.global_position
	for slot_name: StringName in _pose_slots:
		var slot_data: Dictionary = _pose_slots[slot_name]
		var alternatives: Dictionary = slot_data.get("alternatives", {})
		if alternatives.get(_active_pose_set) != part:
			continue
		var base_part := slot_data.get("base") as CanvasItem
		return base_part.global_position if base_part != null else Vector2.INF
	return Vector2.INF
