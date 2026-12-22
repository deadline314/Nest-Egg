class_name SoundLabLiveTab
extends ScrollContainer
## 實驗室分頁二：即時試玩。用遊戲裡真正的查表（角色、武器、命中材質、地面、任何音效）播放，換角色、換武器就能聽到差異；
## 每個按鈕旁顯示實際解析到的音效名稱與來源（檔案或合成音）。

const STEP_INTERVAL := 0.32
const KIND_NAMES := {"hurt": "受傷", "hurt_heavy": "重傷", "low_health": "血量低", "death": "死亡", "attack": "攻擊", "telegraph": "攻擊預兆", "alert": "發現玩家"}
const MELEE_NAMES := {"light_1": "輕攻擊一", "light_2": "輕攻擊二", "heavy": "重攻擊"}
const MATERIAL_NAMES := {"generic": "一般", "flesh": "肉體", "armor": "護甲", "metal": "金屬", "glass": "玻璃", "wood": "木頭", "concrete": "水泥", "energy": "能量",
	"player": "玩家", "ricochet": "跳彈", "weak": "弱點", "wet": "濕地", "water": "水", "dirt": "泥土", "grate": "鐵網", "cloth": "布", "tile": "磁磚", "carpet": "地毯", "rubber": "橡膠"}

var lab: SoundLab
var _result: Label
var _character: OptionButton
var _weapon: OptionButton
var _fire_rate: OptionButton
var _material: OptionButton
var _surface: OptionButton
var _any_sound: OptionButton


func _init(p_lab: SoundLab) -> void:
	lab = p_lab
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED


func _ready() -> void:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override(&"separation", 10)
	add_child(box)
	var row := _section(box, "角色")
	_character = _option(row, "", _character_ids(), "選玩家或敵人", _character_names())
	for kind in CharacterSounds.KINDS:
		row.add_child(_button(KIND_NAMES.get(str(kind), str(kind)), func() -> void: play_character(_selected(_character), StringName(kind)), "播這個角色的聲音"))

	row = _section(box, "武器")
	_weapon = _option(row, "", _weapon_ids(), "選一把武器", _weapon_names())
	row.add_child(_button("射擊", func() -> void: play_weapon_fire(_selected(_weapon), 1), "播一發"))
	row.add_child(_button("連發八次", func() -> void: play_weapon_fire(_selected(_weapon), 8), "依射速連播八發"))
	row.add_child(_button("換彈", func() -> void: play_weapon_reload(_selected(_weapon)), "播整段換彈"))
	row.add_child(_button("空槍", func() -> void: play_weapon_kind(_selected(_weapon), &"empty"), "播彈匣空了扣扳機的聲音"))
	row.add_child(_button("換槍", func() -> void: play_weapon_kind(_selected(_weapon), &"equip"), "播切換到這把武器的聲音"))
	_fire_rate = _option(row, "射速", PackedStringArray(["1", "1.25", "1.5", "2"]), "選射速倍率")

	row = _section(box, "近戰")
	for attack_id: Variant in MeleeData.combo():
		row.add_child(_button(MELEE_NAMES.get(str(attack_id), str(attack_id)), func() -> void: play_melee(str(attack_id)), "播這一招的揮擊和命中"))

	row = _section(box, "命中")
	_material = _option(row, "", _material_ids(), "選打到的材質", MATERIAL_NAMES)
	row.add_child(_button("打中材質", func() -> void: play_material(_selected(_material)), "播打中這個材質的聲音"))
	for entry: Array in [["擊殺", &"kill_enemy"], ["子彈命中", &"impact_bullet"], ["雷射命中", &"impact_laser"], ["軌道砲命中", &"impact_rail"], ["弱點", &"hit_weak"], ["清場", &"clear_out"]]:
		row.add_child(_button(entry[0], func() -> void: play_named(entry[1]), "播「%s」" % entry[0]))

	row = _section(box, "防禦與爆炸")
	for entry: Array in [["格擋", &"player_block"], ["完美格擋", &"parry"], ["破防", &"guard_break"], ["大爆炸", &"explosion"], ["小爆炸", &"explosion_small"], ["終結技", &"finisher"]]:
		row.add_child(_button(entry[0], func() -> void: play_named(entry[1]), "播「%s」" % entry[0]))

	row = _section(box, "腳步")
	_surface = _option(row, "", PackedStringArray(Footsteps.surfaces().map(func(s: Variant) -> String: return str(s))), "選腳下的地面", MATERIAL_NAMES)
	row.add_child(_button("走六步", func() -> void: play_footsteps(_selected(_surface), 6), "播六步"))
	row.add_child(_button("落地", func() -> void: play_land(_selected(_surface)), "播從高處落地"))

	row = _section(box, "任何聲音")
	var all_names := PackedStringArray(Sfx.sound_ids())
	for event: Variant in Sfx.event_ids():
		all_names.append("事件：" + str(event))
	_any_sound = _option(row, "", all_names, "選一個音效或聲音事件")
	row.add_child(_button("播放", func() -> void: play_named(StringName(_selected(_any_sound).trim_prefix("事件："))), "播選中的聲音"))
	box.add_child(SoundLabTheme.rule())
	_result = SoundLabTheme.paragraph("", SoundLabTheme.ink(), SoundLabTheme.BODY)
	box.add_child(_result)


# ---------------------------------------------------------------------------
# 播放（測試也直接呼叫這些）
# ---------------------------------------------------------------------------

func play_character(id: String, kind: StringName) -> StringName:
	var attack_category := &"ranged"
	var path := "res://data/enemies/%s.tres" % id
	if ResourceLoader.exists(path):
		attack_category = (load(path) as EnemyData).attack_category
	var name := CharacterSounds.name_for(StringName(id), kind, {"attack_category": attack_category})
	_report("角色 %s ／ %s" % [id, kind], name)
	if name != &"":
		Sfx.play_named(name)
	return name


## 選中的射速倍率（沒有選項時 1）。
func fire_rate() -> float:
	return _selected(_fire_rate).to_float() if _fire_rate != null and not _selected(_fire_rate).is_empty() else 1.0


func play_weapon_fire(id: String, shots: int) -> StringName:
	var weapon := _load_weapon(id)
	if weapon == null:
		return &""
	_report("武器 %s 射擊" % id, weapon.fire_sound)
	var rate := fire_rate()
	for i in shots:
		Sfx.play(weapon.fire_sound, -6.0, 0.06, 0, 1.0, rate)
		if shots > 1:
			await get_tree().create_timer(maxf(0.03, weapon.fire_interval / rate)).timeout
	return weapon.fire_sound


func play_weapon_kind(id: String, kind: StringName) -> StringName:
	var name := WeaponSounds.name_for(StringName(id), kind)
	_report("武器 %s ／ %s" % [id, kind], name)
	if name != &"":
		Sfx.play_named(name)
	return name


## 依這把武器的換彈聲音時間軸（資料：reload_cues）播放整段；段數與時間點和遊戲裡一致。
func play_weapon_reload(id: String) -> void:
	var weapon := _load_weapon(id)
	var time := weapon.reload_time if weapon != null else 1.5
	var elapsed := 0.0
	for cue in ReloadCues.for_weapon(StringName(id)):
		var wait := maxf(0.0, cue.at * time - elapsed)
		if wait > 0.0:
			await get_tree().create_timer(wait).timeout
		elapsed += wait
		var name := ReloadCues.sound_of(StringName(id), cue)
		_report("武器 %s 換彈 %.0f%%" % [id, cue.at * 100.0], name)
		if name != &"":
			Sfx.play_named(name, cue.volume_db)


func play_melee(attack_id: String) -> void:
	var sounds: Dictionary = MeleeData.attack(attack_id)["sounds"]
	_report("近戰 %s" % attack_id, StringName(str(sounds["swing"])))
	Sfx.play_named(StringName(str(sounds["swing"])))
	await get_tree().create_timer(0.14).timeout
	Sfx.play_named(StringName(str(sounds["hit"])))


func play_material(material: String) -> StringName:
	var event := HitFeedback.sound_event(StringName(material))
	_report("材質 %s" % material, event)
	if event != &"":
		Sfx.play_event(event)
	return event


func play_named(id: StringName) -> void:
	_report("聲音", id)
	Sfx.play_named(id)


func play_footsteps(surface: String, count: int) -> void:
	_report("腳步 %s" % surface, Footsteps.name_for(StringName(surface), &"step"))
	for i in count:
		Footsteps.play(StringName(surface), &"step", -14.0)
		await get_tree().create_timer(STEP_INTERVAL).timeout


func play_land(surface: String) -> void:
	_report("落地 %s" % surface, Footsteps.name_for(StringName(surface), &"land"))
	Footsteps.play(StringName(surface), &"land", -8.0)


func _report(label: String, name: StringName) -> void:
	var source := ""
	if name == &"":
		source = "（沒有聲音）"
	elif Sfx.has_event(name):
		source = "（聲音事件）"
	else:
		source = "（%s）" % {&"file": "音效檔", &"synth": "合成音", &"missing": "未定義"}.get(Sfx.source_of(name), "")
	_result.text = "%s → %s %s" % [label, name, source]


# ---------------------------------------------------------------------------
# 介面
# ---------------------------------------------------------------------------

func _load_weapon(id: String) -> WeaponData:
	var path := "res://data/weapons/%s.tres" % id
	return load(path) as WeaponData if ResourceLoader.exists(path) else null


func _character_ids() -> PackedStringArray:
	var ids := PackedStringArray(["player"])
	ids.append_array(_file_ids("res://data/enemies"))
	return ids


func _weapon_ids() -> PackedStringArray:
	return _file_ids("res://data/weapons")


func _material_ids() -> PackedStringArray:
	var ids := PackedStringArray(HitFeedback.material_ids())
	ids.append_array(PackedStringArray(["ricochet", "weak"]))
	return ids


func _file_ids(dir: String) -> PackedStringArray:
	var ids := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".tres"):
			ids.append(file.trim_suffix(".tres"))
	ids.sort()
	return ids


func _selected(option: OptionButton) -> String:
	return str(option.get_item_metadata(option.selected)) if option.item_count > 0 else ""


func _character_names() -> Dictionary:
	var names := {"player": "玩家"}
	for id in _file_ids("res://data/enemies"):
		names[id] = (load("res://data/enemies/%s.tres" % id) as EnemyData).display_name
	return names


func _weapon_names() -> Dictionary:
	var names := {}
	for id in _weapon_ids():
		names[id] = _load_weapon(id).display_name
	return names


## 一種聲音一排：左邊是名稱，右邊是選項與按鈕，放不下就換行。
func _section(parent: Control, title: String) -> HFlowContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := SoundLabTheme.section(title)
	label.custom_minimum_size = Vector2(100, 34)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(label)
	var flow := SoundLabTheme.flow(row)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return flow


## 下拉選單；names 把編號換成看得懂的名稱，編號留在 metadata 與滑鼠說明。
func _option(parent: Control, title: String, items: PackedStringArray, tip: String, names := {}) -> OptionButton:
	if not title.is_empty():
		var label := SoundLabTheme.label(title)
		label.custom_minimum_size = Vector2(0, 34)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		parent.add_child(label)
	var option := OptionButton.new()
	option.tooltip_text = tip
	option.fit_to_longest_item = false
	option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	option.custom_minimum_size = Vector2(210, 0) if items.size() > 4 else Vector2(80, 0)
	for item in items:
		option.add_item(str(names.get(item, item)))
		option.set_item_metadata(option.item_count - 1, item)
		option.set_item_tooltip(option.item_count - 1, item)
	parent.add_child(option)
	return option


func _button(text: String, action: Callable, tip: String) -> Button:
	return SoundLabTheme.button(text, action, tip)
