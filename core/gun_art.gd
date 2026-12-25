class_name GunArt
extends RefCounted
## 能換零件的槍：把裝上的零件貼到槍身上，並說出槍口移到哪裡。
## 圖和接點都寫在 art/weapons/weapons.json 那把槍底下（art_src/weapons/modular_guns/build.py 產生），加零件不用改程式。


## 這把武器裝著、而且有自己的圖的零件。
static func worn(weapon: WeaponData) -> Array[StringName]:
	var result: Array[StringName] = []
	if weapon == null:
		return result
	var drawn: Dictionary = RigLibrary.weapon(weapon.visual_id).get("parts", {})
	for slot in PartData.GUN_SLOTS:  # 照這個順序貼：彈倉要蓋在槍口後面
		var id := Progression.parts.fitted(weapon.id, slot)
		if drawn.has(String(id)):
			result.append(id)
	return result


## 裝著這些零件的槍：weapons.json 那一筆，槍口、會發紅的地方照零件的，外加 body（拿掉護木的槍身）。不能換零件的槍回傳空的。
static func dressed(visual_id: String, parts: Array[StringName]) -> Dictionary:
	var gun := RigLibrary.weapon(visual_id) if not visual_id.is_empty() else {}
	if not gun.has("bare"):
		return {}
	var result := gun.duplicate()
	var pieces: Array[Dictionary] = []
	var slides: Array[Dictionary] = []
	for id in parts:
		var piece: Dictionary = gun["parts"][String(id)]
		pieces.append(piece)
		for key: String in ["muzzle", "hot", "sparks"]:
			if piece.has(key):
				result[key] = piece[key]
		if piece.has("slide"):
			slides.append(piece["slide"])
	result["slides"] = slides
	var folder := RigLibrary.WEAPONS_PATH.get_base_dir()
	var bare := folder.path_join(str(gun["bare"]))
	result["body"] = LitTextures.load_texture(bare)
	if pieces.is_empty():
		return result
	var key := "%s+%s" % [bare, "+".join(parts)]
	var body := LitTextures.cached(key)
	if body == null:
		var joined := _joined(bare, pieces, false)
		if joined != null:
			body = LitTextures.add(key, joined, _joined(bare, pieces, true))
	if body != null:
		result["body"] = body
	return result


## 零件那一塊整塊蓋掉槍身原本的，所以原本的槍口不會從旁邊露出來；寫了 over 的才是疊上去。圖不見了就少那一塊，其餘照常。
static func _joined(bare: String, pieces: Array[Dictionary], normals: bool) -> Texture2D:
	var whole := _image(bare, normals)
	if whole == null:
		return null
	for piece in pieces:
		var over := _image(_file(bare, piece), normals)
		if over == null:
			continue
		var at := Vector2i(RigLibrary.vec2(piece["at"]))
		whole.crop(maxi(whole.get_width(), at.x + over.get_width()), maxi(whole.get_height(), at.y + over.get_height()))
		if piece.get("over", false):
			if normals:  # 法線圖沒有透明度，借那一塊的輪廓
				whole.blit_rect_mask(over, _image(_file(bare, piece), false), Rect2i(Vector2i.ZERO, over.get_size()), at)
			else:
				whole.blend_rect(over, Rect2i(Vector2i.ZERO, over.get_size()), at)
		else:
			whole.blit_rect(over, Rect2i(Vector2i.ZERO, over.get_size()), at)
	whole.generate_mipmaps()
	return ImageTexture.create_from_image(whole)


static func _file(bare: String, piece: Dictionary) -> String:
	return bare.get_base_dir().get_base_dir().path_join(str(piece["file"]))


static func _image(path: String, normals: bool) -> Image:
	var texture := RigLibrary.optional_texture(RigLibrary.companion_normal_path(path) if normals else path)
	var image := texture.get_image() if texture != null else null
	if image == null or image.is_compressed() and image.decompress() != OK:
		push_warning("[GunArt] 讀不到零件的圖：%s" % path)
		return null
	image = image.duplicate() as Image  # 引擎可能給共用的那一張
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	return image
