class_name ScreenCensus
extends RefCounted
## 畫面元素普查（NE-510）：數這一格畫面上同時看得到幾樣介面元素，給資訊減法的稽核工具與自動檢查共用。
## 只讀各元件公開的狀態，不改任何東西；每次呼叫都重新走一遍，只在工具與測試裡用，不在遊戲每格呼叫。
## 類別：text（要讀的字：任務、方向、提示、看板、氣泡、通知、地名…）、readout（數值讀數：生命、彈藥、信用點、計時、頭目血條）、
## icon（不帶字的記號：可交談、可調查、武器欄）、combat（戰鬥中敵人頭上的記號，不算雜訊）。

## 看得到的透明度門檻：低於這個值當成已經淡掉（閒置淡出的輪廓不算一樣東西）。
const VISIBLE_ALPHA := 0.2


## 回傳 [{id, kind, label}]；label 是畫面上的字（沒有字時是空字串），給稽核報表用。
static func take(level: Level) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if level == null or not is_instance_valid(level) or level.hud == null:
		return out
	var hud := level.hud
	if hud.visible:
		_hud(hud, out)
	_world(level, out)
	return out


static func count(entries: Array[Dictionary], kind := "") -> int:
	if kind.is_empty():
		return entries.size()
	return entries.filter(func(e: Dictionary) -> bool: return e["kind"] == kind).size()


static func _shown(control: CanvasItem) -> bool:
	if control == null or not is_instance_valid(control) or not control.is_visible_in_tree():
		return false
	var alpha := 1.0
	var node: Node = control
	while node is CanvasItem:
		alpha *= (node as CanvasItem).modulate.a * (node as CanvasItem).self_modulate.a
		node = node.get_parent()
	return alpha >= VISIBLE_ALPHA


static func _add(out: Array[Dictionary], id: String, kind: String, label := "") -> void:
	out.append({"id": id, "kind": kind, "label": label})


static func _hud(hud: Hud, out: Array[Dictionary]) -> void:
	var guidance := hud.quest_guidance
	if guidance != null and guidance.objective_shown():
		_add(out, "objective", "text", guidance.objective_text())
	if guidance != null and guidance.direction_shown():
		_add(out, "direction", "text", guidance.direction_text())
	for item: Array in hud.census_items():
		if _shown(item[1]):
			_add(out, item[0], item[2], item[3])
	if hud.instruments != null:
		if _shown(hud.instruments) and hud.instruments.presence.alpha >= VISIBLE_ALPHA:
			if hud.instruments.max_health > 0:
				_add(out, "vitals", "readout")
			if hud.instruments.weapon != null:
				_add(out, "ammo", "readout")
	else:
		if hud.vitals_tag != null and _shown(hud.vitals_tag) and hud.vitals_tag.presence.alpha >= VISIBLE_ALPHA:
			_add(out, "vitals", "readout")
		if hud.ammo_tray != null and _shown(hud.ammo_tray) and hud.ammo_tray.presence.alpha >= VISIBLE_ALPHA:
			_add(out, "ammo", "readout")
	if hud.toast_banner != null and hud.toast_banner.is_showing():
		_add(out, "banner", "text", hud.toast_banner.shown_text())
	if hud.pickup_feed != null and hud.pickup_feed.is_visible_in_tree():
		for line in hud.pickup_feed.lines():
			_add(out, "pickup_feed", "text", line)
	for marker in hud.get_tree().get_nodes_in_group(LocationMarker.GROUP):
		if (marker as LocationMarker).is_showing():
			_add(out, "location", "text", (marker as LocationMarker).place_name)


static func _world(level: Level, out: Array[Dictionary]) -> void:
	var viewport := level.get_viewport()
	var view := viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()
	for prompt in PromptLayout.prompts():
		if not is_instance_valid(prompt) or not prompt.is_showing() or prompt.display_alpha() < VISIBLE_ALPHA:
			continue
		if not view.intersects(prompt.base_rect()):
			continue
		var kind := "board" if prompt.voice == TextTraffic.Voice.BOARD else ("pickup_info" if prompt.text_kind == &"pickup" else "prompt")
		_add(out, kind, "text", prompt.shown_text())
	if level._bubbles != null:
		for line in level._bubbles.shown_lines():
			_add(out, "bubble", "text", line)
	for node in level.get_tree().get_nodes_in_group(NpcActor.GROUP):
		var npc := node as NpcActor
		if npc != null and npc.is_visible_in_tree() and view.has_point(npc.global_position) and npc.census_mark() != "":
			_add(out, npc.census_mark(), "icon")
	for node in level.get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and view.has_point(enemy.global_position) and enemy.census_mark() != "":
			_add(out, enemy.census_mark(), "combat")
