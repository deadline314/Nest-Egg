class_name HitSurface
extends RefCounted
## 打在敵人身上的那個地方是什麼做的（NE-658）：同一個人，胸甲是護甲、褲子是布、手是肉。資料在 data/combat/hit_surfaces.json。
## 只決定噴出什麼、發出什麼聲音；近戰的手感與燃燒傷害還是看敵人資料的 hit_material。

const PATH := "res://data/combat/hit_surfaces.json"
const MACHINE := &"machine"


## 這一下打在什麼上面；不是敵人、或打在有自己材質的部位（鎖、線）時就是那個受擊框的材質。
static func of(hurtbox: Hurtbox, info: DamageInfo) -> StringName:
	var enemy := hurtbox.root().get_parent() as Enemy
	if enemy == null or hurtbox != enemy.hurtbox and hurtbox.hit_material != &"":
		return hurtbox.material_id()
	var bone := String(info.bone if info.bone != &"" else info.part)
	if bone.is_empty() and enemy.hurtbox.outline != null and info.contact_point.is_finite():
		bone = String(enemy.hurtbox.outline.bone_at(info.contact_point))
	return on_bone(enemy, bone)


## 這個敵人這根骨頭外面是什麼做的。
static func on_bone(enemy: Enemy, bone: String) -> StringName:
	var skin := _skin(enemy.data.rig_skin)
	if skin.is_empty():
		return MACHINE if enemy.data.hit_material == &"metal" else enemy.data.hit_material
	var result := str(skin.get("default", enemy.data.hit_material))
	var longest := 0
	var bones: Dictionary = skin.get("bones", {})
	for start: String in bones:
		if start.length() > longest and bone.begins_with(start):
			longest = start.length()
			result = str(bones[start])
	return StringName(result)


## 這個外觀身上會被打壞的電器：{part, rect}；沒有是空的。
static func gear(rig_skin: String) -> Dictionary:
	return _skin(rig_skin).get("gear", {})


static func _skin(rig_skin: String) -> Dictionary:
	return (RigLibrary.load_json(PATH).get("skins", {}) as Dictionary).get(rig_skin, {})


## 資料檢查：回傳錯誤訊息清單（空 = 沒問題）。
static func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	var known := HitFeedback.material_ids()
	var skins: Dictionary = RigLibrary.load_json(PATH).get("skins", {})
	if skins.is_empty():
		errors.append("%s 沒有 skins" % PATH)
	for id: String in skins:
		var skin: Dictionary = skins[id]
		var bones: Dictionary = skin.get("bones", {})
		for material: Variant in bones.values() + [skin.get("default", "")]:
			if not known.has(str(material)):
				errors.append("%s 的 skins.%s 用了不存在的材質「%s」" % [PATH, id, material])
		var item: Dictionary = skin.get("gear", {})
		if item.is_empty():
			continue
		var look := RigLibrary.load_json(RigLibrary.character_dir(id).path_join("character.json"))
		var size := Vector2.ZERO
		for part: Dictionary in look.get("parts", []):
			if part.get("name") == item.get("part"):
				size = RigLibrary.vec2((look["textures"][part["texture"]] as Dictionary).get("size"))
		var rect: Variant = item.get("rect")
		if not rect is Array or (rect as Array).size() != 4 or not Rect2(Vector2.ZERO, size).encloses(Rect2(rect[0], rect[1], rect[2], rect[3])):
			errors.append("%s 的 skins.%s.gear：rect 要在零件「%s」的圖裡面（%s）" % [PATH, id, item.get("part"), size])
	return errors
