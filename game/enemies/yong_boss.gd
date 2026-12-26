class_name YongBoss
extends PatternBoss
## 第二章頭目「阿勇」（二樓帳房，NE-265、NE-607）：收帳人的頭，什麼都記帳。每一段由玩家做到一件事結束，不看血量。
##   記帳：裝甲接著電，子彈打不穿，打中一發帳本就多一張紙籤；闔上時照數飛回來。他衝過頭踩上亮著的結帳台就得當場翻帳，第一次結帳撕掉半本，之後還的紙從前後兩邊飛來；第二次結完帳本就散了。
##   翻桌：沒有帳本了，追著揮棍。棍子脫手（被頂飛、卡進家具、手被打壞）之後改舉家具砸人；舉著的時候近戰打他，家具就壓在他自己身上；兩件都垮了才算完。
##   終端：故事端播選擇（ch2_t_s12_choice，寫 yong_link_choice）。
##     斷連（cut）：拔掉牆邊那條線 → 他走去把終端螢幕上的灰擦掉（資料 phase_sets.subdue 的 beat）→ 趁空檔拔背後的電池。
##     保留（keep）：打壞背後的電池 → 倒下並復原一次（keep_revival）→ 蓋子打開（keep_pause）→ 趁空檔拔電池。
## 榕伯那張「清」帶在身上時，靠近可以拿給他看：他停手看一次；不打他，這一段就算了；打他，他就翻臉。
## 招式、階段、位置與劇情接點都在 data/bosses/yong.json。死亡重試：選過就依旗標從第三段接，沒選過從頭打。

const CUT := "cut"
const KEEP := "keep"
const PARLEY_SPEED := 140.0
const PARLEY_MAX_TIME := 3.5
const DOWNED_TIME := 1.4
const BATON_LENGTH := 24.0
const BATON_BUTT := 4.0  ## 握點離尾端多遠
const BATON_HEIGHT := 5.0
## 血條是這一場還剩多少（三段各佔三分之一），不是體力。
const BAR_STEPS := 300
const SWINGS: Array[StringName] = [&"slam", &"slam_combo", &"slam_follow", &"poke"]
## 她站得比他高這麼多就算在平台上：揮棍和衝都搆不到。
const UPSTAIRS := 48.0
## 闔上帳本的時間走到這裡，第一波紙就排好（0～1）。
const PAGES_LINE_UP := 0.5
## 她正在衝過來的時候，紙照她幾秒後會到的地方讓位置。
const DASH_LEAD := 0.15
## 前一波過了她身邊以後，至少隔幾秒才放下一波；離她多近算還沒過。
const WAVE_CLEAR := 0.4
const WAVE_NEAR := 130.0
## 舉家具時貼多近打才算數；離家具多近才搬得到。
const SHOVE_REACH := 52.0
const LIFT_REACH := 12.0
const BATON_FLIGHT := 0.5
const PACE_TIME := 0.8
const HAND_BROKEN := "res://art/characters/yong/parts/hand_broken.png"
const HAND_TOP := 29.0
## 空手去搬家具時走得比平常快幾倍。
const HAUL_SPEED := 1.5
## 空手走這麼久還沒走到，就先對附近的她出手（秒）。
const HAUL_PATIENCE := 1.4
## 一次結帳最多毀掉帳本的一半。
const TEAR_AT := 0.5
## 帳本毀了：舉棍多久之後砸在地上（秒）。
const SMASH_AT := 0.5
## 砸完多久之後開始演（秒）。
const SMASH_REST := 0.4
## 撿起來的那一張多大、離手腕多遠（像素）。
const PAGE_SIZE := Vector2(10.0, 6.4)
const PAGE_HELD := Vector2(6.5, 3.4)
const PAGE_FOLDED := Vector2(6.0, 1.2)
## 擦螢幕：站在螢幕中心前面多遠；整個動作幾秒，其中伸手、收手各幾秒；手掌走過螢幕上哪幾點（寬高的幾成）；上身最多往前傾多少。
const WIPE_STAND := 14.0
const WIPE_TIME := 2.2
const WIPE_REACH := 0.4
const WIPE_LET_GO := 0.25
const WIPE_PATH: Array[Vector2] = [Vector2(0.2, 0.32), Vector2(0.64, 0.34), Vector2(0.54, 0.66), Vector2(0.18, 0.7)]
const WIPE_LEAN := 0.5
## 對女兒說話時手放在螢幕邊上：上緣到下緣之間慢慢摸過哪一段（寬高的幾成）、摸一趟幾秒、伸手和收手各幾秒。
const TOUCH_TOP := Vector2(0.03, 0.08)
const TOUCH_LOW := Vector2(0.03, 0.4)
const TOUCH_STROKE := 2.4
const TOUCH_REACH := 0.45
## 他擦螢幕的時候音樂壓低多少、多久。
const HUSH_DB := -8.0
const HUSH_TIME := 2.6
## 背後的電池：拔掉之後的上身、電池本身、它在上身貼圖的哪裡（像素）。掉在地上要幾秒、彈多高。
const BACK_UNPLUGGED := "res://art/characters/yong/parts/torso_unplugged.png"
const BATTERY := "res://art/characters/yong/parts/battery.png"
const BATTERY_IN_TORSO := Rect2(3.0, 198.0, 30.0, 75.0)
const BATTERY_LAMP := Vector2(-8.4, -6.2)
const BATTERY_FALL := 0.45
const BATTERY_BOUNCE := 7.0
## 裝甲停了以後，膝蓋撞到地上是第幾秒（動作 yong.armor_stops）。
const KNEEL_AT := 0.95

var ledger: YongLedger
var plates: YongPlates
var furniture: Array[YongFurniture] = []
var aftermath: YongAftermath
## 背後那條線與它接著的終端。
var cord: YongCord
var _hooks: Dictionary = {}
var _box: BossHoldPoint
var _pull: BossHoldPoint
var _slip: BossHoldPoint
var _baton_texture: Texture2D
## 背後的電池已經被拔掉。
var battery_out := false
## 開始伸手擦螢幕是演出的第幾秒；負的＝沒在擦。
var _wipe_from := -1.0
## 手上還有鐵棍；掉了以後是地上或家具上的那一支。
var _armed := true
var _loose_baton: Sprite2D
## 帳沒清帳本就爛了：第二段會撲過來揪人。
var _owed := false
var _striking := false
var _poked := false
var _smash_due := false
var _smashed := false
## 撿紙的時候棍子換到另一隻手撐著地。
var _leaning := false
var _touching := false
var _touch := 0.0
var _touch_time := 0.0
var _holds_cord := false
var _page: Sprite2D
var _book_rest := 0.0
var _page_left := 0.0
var _waves := 0
var _load: YongFurniture
var _lift_hits := 0
var _wedges := 0
var _throw_x := 0.0
var _slip_used := false
var _slip_scene := "slip_scene"
var _lent_time := 0.0
var _shown_left := -1
var _busy := false
var _pace_left := 0.0
## 目前的劇情階段：fight（第一、二段）、parley（選擇）、cut_box（等她拔線）、keep_first（保留路還沒倒下）、
## revived（復原後）、subdue（可以拔電池了）、done（制伏完成）。
var stage := "fight"


func _setup_states() -> void:
	super._setup_states()
	_hooks = pattern.hooks
	if GameState.get_flag(StringName(_hook("gone_flag")), false) == true:
		# 已經制伏過（重新進關卡）：不再出現。
		queue_free()
		return
	_armor_hinted = true
	_hinted_back = true
	health.floor_health = 1
	var baton_art: Variant = _hook("baton_art")
	if baton_art is String and baton_art.begins_with("res://"):
		_baton_texture = RigLibrary.optional_texture(baton_art)
	if _baton_texture == null and (not baton_art is String or not baton_art.is_empty()):
		push_warning("[YongBoss] data/bosses/yong.json hooks.baton_art 讀不到貼圖 %s，使用線段備援。" % str(baton_art))
	fsm.add(&"parley", _parley_tick, _parley_enter)
	fsm.add(&"downed", _downed_tick, _downed_enter)
	fsm.add(&"subdued", _subdued_tick, _subdued_enter)
	fsm.add(&"settle", _settle_tick, _settle_enter, _settle_exit)
	fsm.add(&"pinned", _pinned_tick, _pinned_enter, _pinned_exit)
	fsm.add(&"reading", _reading_tick, _reading_enter, _reading_exit)
	health.health_changed.connect(_on_route_health)
	ledger = YongLedger.new()
	ledger.name = "Ledger"
	add_child(ledger)
	ledger.setup(self, int(_hook("ledger_cap", 10)), _projectile("yong_paper"))
	ledger.changed.connect(_on_entries_changed)
	plates = YongPlates.new()
	plates.name = "Plates"
	add_child(plates)
	aftermath = YongAftermath.new()
	aftermath.name = "Aftermath"
	add_child(aftermath)
	if _parts_by_id.has(&"ledger"):
		_parts_by_id[&"ledger"].health.floor_health = ceili(_parts_by_id[&"ledger"].health.max_health * TEAR_AT)
	_build_hold_points()
	_furnish.call_deferred()
	_restore_route()


func _hook(key: String, fallback: Variant = "") -> Variant:
	return _hooks.get(key, fallback)

func _hook_text(key: String, fallback := "") -> String:
	var raw: Variant = _hook(key, fallback)
	var source: String = raw if raw is String else fallback
	var translations: Dictionary[String, String] = {}
	for language: String in ["ja", "en"]:
		var line: Variant = _hook(StoryLocale.field_key(key, language))
		if line is String:
			translations[language] = line
	var localized := StoryLocale.optional_text(translations, Story.language, source)
	if source.contains("{interact}") and not localized.contains("{interact}"):
		return source
	return localized


func _flag(key: String) -> Variant:
	return GameState.get_flag(StringName(str(_hook(key))), null)


# ---------------------------------------------------------------------------
# 劇情階段與重試
# ---------------------------------------------------------------------------

## 依旗標決定從哪裡開始（死亡重試、讀檔）：選過就不再選；斷連成功不會回到保留；保留路的復原只發生一次；沒選過就從頭打。
func _restore_route() -> void:
	var choice := _choice()
	var isolated: bool = _flag("isolated_flag") == true
	var revived: bool = _flag("revived_flag") == true
	if choice != CUT and choice != KEEP:
		return
	_strip()
	if choice == CUT and isolated:
		_enter_subdue("subdue", false)
	elif choice == CUT:
		_start_cut(false)
	elif revived and isolated:
		_enter_subdue("subdue_revived", false)
	elif revived:
		_start_revived(false)
	else:
		_start_keep(false)


func _choice() -> String:
	var choice: Variant = _flag("choice_flag")
	return str(choice) if choice != null else "unset"


## 前兩段已經打過了：帳本、棍子都不在身上，房間也已經亂了。
func _strip() -> void:
	(func() -> void: aftermath.wreck(false)).call_deferred()
	_broken[&"ledger"] = true
	ledger.gone = true
	_armed = false
	_refresh_parts()


## 死亡重來一律從這一段的開頭打，不留上次的傷。
func restore_lost_health(_lost: int) -> void:
	pass


## 第二段結束：資料的 choice 事件。選過了（重試）就直接接那條路，不再暫停。
func _on_phase_event(event: StringName) -> bool:
	if event != &"choice" or stage != "fight":
		return false
	match _choice():
		CUT:
			_start_cut(true)
		KEEP:
			_start_keep(true)
		_:
			if not act_out_phase():
				fsm.transition(&"parley")
	return true


const PARLEY_TRUCE := [&"dormant", &"parley", &"downed", &"subdued", &"reading"]


## 談判、倒地與被制服時不出手，旁邊的人物與帳櫃照常可以互動（NE-432）。
func truce_states() -> Array:
	return PARLEY_TRUCE


func _parley_enter() -> void:
	stage = "parley"
	velocity.x = 0.0
	_telegraph_left = 0.0


## 退到終端前護住機器，到了（或太久到不了）就播選擇說明。
func _parley_tick(_delta: float) -> void:
	if _busy:
		velocity.x = 0.0
		return
	var gap := _terminal_x() - global_position.x
	if absf(gap) > 6.0 and fsm.time_in_state < PARLEY_MAX_TIME and not is_on_wall():
		facing = 1 if gap > 0.0 else -1
		velocity.x = signf(gap) * PARLEY_SPEED
		return
	velocity.x = 0.0
	_face_target()
	_play_choice()


func _terminal_x() -> float:
	return float(_hook("terminal_tile", 56)) * 16.0 + 8.0


func _play_choice() -> void:
	_busy = true
	var scene := StringName(str(_hook("choice_scene")))
	var played: bool = await Story.play_and_wait(scene, false)
	if not is_instance_valid(self) or not is_inside_tree() or _dying:
		return
	var choice := _choice()
	if choice != CUT and choice != KEEP and played:
		# 選擇窗被關掉而沒有選（不預設）：再播一次說明。
		played = await Story.play_and_wait(scene, false)
		if not is_instance_valid(self) or not is_inside_tree() or _dying:
			return
		choice = _choice()
	_busy = false
	if choice == KEEP:
		_start_keep(true)
	elif choice == CUT:
		_start_cut(true)
	else:
		push_error("[YongBoss] 選擇場景 %s 沒有寫入 %s（場景不存在或沒有選），改走斷連路，避免戰鬥卡住" % [scene, _hook("choice_flag")])
		_start_cut(true)


## 斷連路：等玩家拔掉牆邊那條線；裝甲還有電，他照常追擊。
func _start_cut(perform: bool) -> void:
	stage = "cut_box"
	use_phase_set("cut_box", false)
	if _box != null:
		_box.enabled = true
	if perform:
		fsm.transition(&"idle")


func _on_box_completed() -> void:
	var durable := _has_durable_world_owner()
	if not durable:
		# Standalone actor tools retain their original local result path.
		GameState.set_flag(StringName(str(_hook("isolated_flag"))), true)
		GameState.set_flag(StringName(str(_hook("revoked_flag"))), true)
	_enter_subdue("subdue", true)
	if durable:
		EventBus.mechanism_toggled.emit(StringName(str(_hook("isolation_channel"))), true)


func _has_durable_world_owner() -> bool:
	var ancestor := get_parent()
	while ancestor != null:
		if ancestor.has_method("has_durable_channel_owner"):
			return bool(ancestor.call("has_durable_channel_owner"))
		ancestor = ancestor.get_parent()
	return false


## 保留路：裝甲還有電，只有背後的電池打得到；打壞它，他會真的倒下一次。
func _start_keep(perform: bool) -> void:
	stage = "keep_first"
	use_phase_set("keep", false)
	if perform:
		fsm.transition(&"idle")


func _start_revived(perform: bool) -> void:
	stage = "revived"
	_broken[&"cell"] = true
	use_phase_set("revived", perform)


## 拔匣前撐不住：身體挨夠了就跪一下，體力補滿再來。
func _on_route_health(current: int, _maximum: int) -> void:
	if stage != "subdue" or current > 1 or _dying or not _awake or _busy:
		return
	health.heal(health.max_health)
	_queue_stagger(float(_hook("kneel_time", 1.8)), &"kneel")


## 血條看的是這一場的進度，體力變化不換階段。
func _on_health_changed(_current: int, _maximum: int) -> void:
	pass


## 保留路：真正倒下（不是普通擊敗），播復原，回來時是第二階段。
func _downed_enter() -> void:
	velocity.x = 0.0
	_telegraph_left = 0.0
	hurtbox.enabled = false
	if contact != null:
		contact.active = false
	Feel.play(&"boss_phase_shift")
	Fx.burst(_center(), Palette.DANGER, 20, 200.0, 0.5)


func _downed_tick(_delta: float) -> void:
	velocity.x = 0.0
	if _busy or fsm.time_in_state < DOWNED_TIME:
		return
	_play_revival()


func _play_revival() -> void:
	_busy = true
	var scene := StringName(str(_hook("revival_scene")))
	await Story.play_and_wait(scene, true)
	if not is_instance_valid(self) or not is_inside_tree() or _dying:
		return
	if _flag("revived_flag") != true:
		push_error("[YongBoss] 復原場景 %s 沒有寫入 %s，由頭目補寫，避免重試時再復原一次" % [scene, _hook("revived_flag")])
		GameState.set_flag(StringName(str(_hook("revived_flag"))), true)
	_busy = false
	hurtbox.enabled = true
	if contact != null:
		contact.active = true
	_start_revived(true)


## 保留路：匣蓋打開了（故事端的短演出，寫入讀取停止的旗標），之後就能拔。
func _play_latch() -> void:
	_busy = true
	var scene := StringName(str(_hook("latch_scene")))
	await Story.play_and_wait(scene, true)
	if not is_instance_valid(self) or not is_inside_tree() or _dying:
		return
	if _flag("isolated_flag") != true:
		push_error("[YongBoss] 打開蓋子的場景 %s 沒有寫入 %s，由頭目補寫" % [scene, _hook("isolated_flag")])
		GameState.set_flag(StringName(str(_hook("isolated_flag"))), true)
	_busy = false
	_enter_subdue("subdue_revived", true)


## 線拔掉了（斷連）或蓋子開了（保留）：等他露出空檔就能拔電池。
func _enter_subdue(set_name: String, perform: bool) -> void:
	stage = "subdue"
	if _box != null:
		_box.enabled = false
	health.current = health.max_health
	use_phase_set(set_name, perform)


## 拔匣的時機：裝甲沒電了，而且他剛打空、被頂開，或撐不住跪下來。
func can_pull_cell() -> bool:
	return stage == "subdue" and (fsm.is_in(&"yanked") or (fsm.is_in(&"recover") and last_slam_result() != &"hit"))


func _on_pull_completed() -> void:
	fsm.transition(&"subdued")


func _subdued_enter() -> void:
	stage = "done"
	velocity.x = 0.0
	_telegraph_left = 0.0
	hurtbox.enabled = false
	if contact != null:
		contact.active = false
	if _pull != null:
		_pull.enabled = false
	_drop_battery()
	Feel.play(&"boss_death")
	_drop_story_reward()
	EventBus.boss_bar_closed.emit()
	var channel := StringName(str(_hook("done_channel")))
	if channel != &"":
		EventBus.mechanism_toggled.emit(channel, true)


## 電池一離開，裝甲就鎖死，抖兩下，帶著他跪下去。
func _subdued_tick(delta: float) -> void:
	velocity.x = 0.0
	if fsm.time_in_state >= KNEEL_AT and fsm.time_in_state - delta < KNEEL_AT:
		Fx.dust(global_position + Vector2(facing * 6.0, 0.0), 8, 70.0)
		Feel.shake_strength(3.0, 0.2, Vector2.DOWN, global_position)
		Sfx.play(&"yong_knees", 0.0, 0.03, 1)
	if battery_out and fsm.time_in_state >= BATTERY_FALL * 0.7 and fsm.time_in_state - delta < BATTERY_FALL * 0.7:
		Sfx.play(&"yong_cell_land", 0.0, 0.03, 1)


## 電池從背上脫出來，掉在他身後，燈熄掉。
func _drop_battery() -> void:
	battery_out = true
	if cord != null:  # 不是從開戰打過來的（例如直接讀到結果）就沒有線
		cord.unplug()
	var back := rig.contact_surface(&"torso") if rig != null else null
	if back == null or not ResourceLoader.exists(BACK_UNPLUGGED) or not ResourceLoader.exists(BATTERY):
		return
	Fx.sparks(battery_at(), YongCord.LIVE_COLOR, 7, 130.0, 0.3)
	Sfx.play(&"yong_cell_out", 0.0, 0.03, 1)
	back.set(&"texture", LitTextures.load_texture(BACK_UNPLUGGED))
	var loose := Sprite2D.new()
	loose.texture = LitTextures.load_texture(BATTERY)
	loose.scale = back.global_transform.get_scale().abs()
	loose.top_level = true
	add_child(loose)
	var from := battery_at()
	var to := _floor_at(from + Vector2(-facing * 13.0, 0.0)) - Vector2(0.0, BATTERY_IN_TORSO.size.x * loose.scale.x * 0.5)
	var turned := -facing * PI * 0.5
	var fall := loose.create_tween()
	fall.tween_method(func(u: float) -> void:
		var drop := minf(u / 0.7, 1.0)
		var bounce := sin(clampf((u - 0.7) / 0.3, 0.0, 1.0) * PI) * BATTERY_BOUNCE
		loose.global_position = Vector2(lerpf(from.x, to.x, u), lerpf(from.y, to.y, drop * drop) - bounce)
		loose.rotation = turned * drop, 0.0, 1.0, BATTERY_FALL)


## 背後的電池在哪裡、燈亮不亮：第三段一開始它跟終端一起亮，拔掉才熄。
func battery_at() -> Vector2:
	var chest := anchor_node(&"chest")
	return chest.to_global(BATTERY_LAMP) if chest != null else _cell_point()


func battery_lit() -> bool:
	return cord != null and cord.awake and not battery_out


## The original held power-cell action, never the actor's health or death.
func completed_channel() -> StringName:
	if is_subdued() and is_instance_valid(_pull) and _pull.done:
		return StringName(str(_hook("done_channel")))
	if is_instance_valid(_box) and _box.done:
		return StringName(str(_hook("isolation_channel")))
	return &""


func is_subdued() -> bool:
	return stage == "done"


# ---------------------------------------------------------------------------
# 血條與短格
# ---------------------------------------------------------------------------

func _show_boss_bar(display_name: String) -> void:
	EventBus.boss_started.emit(display_name, BAR_STEPS)
	EventBus.boss_phase_marks_changed.emit(_boss_bar_phase_marks())
	_shown_left = -1
	_show_progress()


func _boss_bar_phase_marks() -> PackedFloat64Array:
	return PackedFloat64Array([2.0 / 3.0, 1.0 / 3.0])


func _show_progress() -> void:
	var left := roundi(fight_left() * BAR_STEPS)
	if _awake and left != _shown_left and stage != "done":
		_shown_left = left
		EventBus.boss_health_changed.emit(left, BAR_STEPS)


## 照場地的打法還剩多少（0～1）：三段各佔三分之一，每做對一件事少一截。
func fight_left() -> float:
	var done := 2.0
	match stage:
		"fight":
			done = 1.0 - part_ratio(&"ledger") if phase == 0 else 1.0 + (0.0 if _armed else 0.4) + 0.3 * _wrecks()
		"cut_box":
			done += 0.5 * _box.progress()
		"keep_first":
			done += 0.35 * (1.0 - part_ratio(&"cell"))
		"revived":
			done += 0.35 + 0.35 * (1.0 - part_ratio(&"cover"))
		"subdue":
			done += 0.7 + 0.3 * _pull.progress()
		"done":
			done = 3.0
	return clampf(1.0 - done / 3.0, 0.0, 1.0)


## 帳本記了幾筆：血條下面釘著幾張帳單。
func _on_entries_changed(entries: int) -> void:
	if _awake and in_ledger_stage():
		_emit_cells(float(entries), ledger.cap)


# ---------------------------------------------------------------------------
# 第一段：記帳與結帳台
# ---------------------------------------------------------------------------

func in_ledger_stage() -> bool:
	return stage == "fight" and phase == 0


func in_table_stage() -> bool:
	return stage == "fight" and phase == 1


func _wake() -> void:
	if _awake or is_queued_for_deletion():
		return
	super._wake()
	if in_ledger_stage():
		_book_rest = float(_hook("book_rest", 9.0))
		_on_entries_changed(ledger.entries)


## 裝甲彈開的每一下：第一段記進帳本，看單子時算翻臉，舉著家具時貼身的那幾下會讓他撐不住。
func _on_blocked(info: DamageInfo) -> void:
	super._on_blocked(info)
	if fsm.is_in(&"reading"):
		_refuse()
	elif _load != null and fsm.is_in(&"windup"):
		_on_load_hit(info)
	elif in_ledger_stage() and _awake and not fsm.is_in(&"settle"):
		ledger.write()


func _tick_ledger(delta: float) -> void:
	plates.tick(delta, global_position.x)
	if ledger.risen > 0 and not is_kind_active(&"close_book"):
		ledger.risen = 0  # 闔到一半被打斷：浮起來的紙收回去
	if in_table_stage() and not _armed and furniture.is_empty() and fsm.is_in(&"idle"):
		finish_phase(&"table_down")  # 這一間沒有能搬的東西（擺設遺失）：棍子掉了就算，不讓第二段卡住
		return
	if not in_ledger_stage() or not _awake:
		return
	if not (fsm.is_in(&"windup") and _is_kind(&"close_book")):
		_book_rest = maxf(0.0, _book_rest - delta)
	if ledger.entries > 0 and is_on_floor() and plates.holds(global_position.x) and fsm.current in [&"idle", &"act", &"recover"]:
		fsm.transition(&"settle")


func _settle_enter() -> void:
	velocity.x = 0.0
	_telegraph_left = 0.0
	ledger.risen = 0
	_page_left = float(_hook("settle_page", 0.2)) * 2.0
	if contact != null:
		contact.active = false
	set_tag("settling", true)
	Feel.shake_strength(2.5, 0.15)
	Sfx.play(&"yong_settle", 0.0, 0.03, 1)


## 一頁一頁翻完：記得越多翻越久，帳本也磨得越多。
func _settle_tick(delta: float) -> void:
	velocity.x = 0.0
	_page_left -= delta
	if _page_left > 0.0:
		return
	if ledger.entries <= 0:
		_book_rest = float(_hook("book_rest_torn", 4.0) if ledger.torn else _hook("book_rest", 9.0))
		fsm.transition(&"idle")
		return
	Sfx.play(&"yong_ledger_page", -2.0, 0.1)
	wear_part(&"ledger", int(_hook("settle_wear", 3)), &"settle")
	if not fsm.is_in(&"settle"):
		return
	ledger.strike_off()
	_page_left = float(_hook("settle_page", 0.2)) if ledger.entries > 0 else float(_hook("settle_tail", 0.8))


func _settle_exit() -> void:
	ledger.clear()
	plates.settle()
	if contact != null:
		contact.active = true
	set_tag("settling", false)


## 帳本毀了一半：半本撕掉，正在結的帳到此為止。
func _on_part_worn(info: DamageInfo, id: StringName) -> void:
	super._on_part_worn(info, id)
	if id != &"ledger" or ledger.torn or part_ratio(id) > TEAR_AT:
		return
	_parts_by_id[id].health.floor_health = 0
	ledger.tear()
	Feel.shake_strength(3.5, 0.2)
	_book_rest = float(_hook("book_rest_torn", 4.0))
	if fsm.is_in(&"settle"):
		_queue_stagger(PART_BREAK_STAGGER, &"part_broken")


func _on_part_broken(id: StringName) -> void:
	match id:
		&"ledger":
			_owed = ledger.entries > 0 and not fsm.is_in(&"settle")
			_smash_due = _awake
			_end_ledger_stage()
		&"hand":
			Fx.sparks(_lock_point(), Palette.WARNING, 12, 200.0, 0.35)
			_show_broken_hand()
			_lose_baton()
		&"cell":
			fsm.transition(&"downed")
		&"cover":
			Fx.sparks(_cell_point(), Palette.WARNING, 12, 200.0, 0.35)
			_play_latch()


## 拿棍的手甲掀開、露出線。壞掉的圖上緣比原本的多 HAND_TOP 列，關節才對得上。
func _show_broken_hand() -> void:
	var hand := rig.contact_part(&"hand_front") if rig != null else null
	if hand == null or not ResourceLoader.exists(HAND_BROKEN):
		return
	hand.texture = LitTextures.load_texture(HAND_BROKEN)
	hand.offset.y -= HAND_TOP


## 帳本沒了：短格收掉，改成追著揮棍。
func _end_ledger_stage() -> void:
	ledger.scatter()
	plates.stop()
	finish_phase(&"ledger_gone")
	if _awake:
		_show_boss_bar(pattern.bar_name_for(Story.language, data.display_name_for(Story.language)))


## 帳本散了，他一棍砸在地上：書櫃倒、燈壞、帳頁落一地，然後才演。自己收帳（看完那張「清」）的時候不砸。
func _phase_shift_enter() -> void:
	velocity.x = 0.0
	_pending_shift = false
	_smashed = false
	if _smash_due:
		Feel.play(&"boss_phase_shift")
	elif not _perform_beat():
		super._phase_shift_enter()


func _phase_shift_tick(delta: float) -> void:
	if _smash_due:
		velocity.x = 0.0
		if fsm.time_in_state >= SMASH_AT:
			_smash()
	elif _smashed and fsm.time_in_state >= SMASH_AT + SMASH_REST:
		_smashed = false
		_perform_beat()
	else:
		super._phase_shift_tick(delta)


func _smash() -> void:
	_smash_due = false
	_smashed = true
	Fx.dust(global_position + Vector2(facing * 26.0, 0.0), 10, 90.0)
	Feel.shake_strength(6.0, 0.3)
	Sfx.play(&"yong_ledger_slam", 0.0, 0.03, 1)
	aftermath.wreck()


func _current_pose() -> StringName:
	if fsm.is_in(&"phase_shift") and in_table_stage() and _smash_due:
		return &"yong.windup_overhead"
	if fsm.is_in(&"subdued"):
		return &"yong.armor_stops"
	if fsm.is_in(&"parley") and _busy:
		return &"yong.stand_guard"
	if _armed and _is_kind(&"heave"):  # 另一隻手還拿著棍子
		if fsm.is_in(&"windup"):
			return &"yong.lift_one"
		if fsm.is_in(&"act"):
			return &"yong.hurl_one"
	return super._current_pose()


# ---------------------------------------------------------------------------
# 換階段的演出（資料 phases[].beat，NE-650）
# ---------------------------------------------------------------------------

func beat_point(point_name: StringName) -> Vector2:
	match point_name:
		&"piece":
			var piece := _nearest_piece()
			return piece.foot - Vector2(0.0, 40.0) if piece != null else Vector2.INF
		&"terminal":
			return Vector2(cord.terminal_at().x, global_position.y - 62.0)
	return Vector2.INF


func _beat_cue(cue: StringName, settled: bool) -> void:
	match cue:
		&"lean":
			_leaning = not settled
		&"page_up":
			if not settled:
				_pick_page()
		&"page_folded":
			if _page != null:
				var fold := _page.create_tween().set_parallel()
				fold.tween_property(_page, ^"scale:x", _page.scale.x * 0.5, 0.12)
				fold.tween_property(_page, ^"position", PAGE_FOLDED, 0.12)
		&"page_kept":
			_drop_page()
		&"baton_back":
			_leaning = false
		&"stirs":
			if not settled:
				cord.run_pulse(0.85)
				Fx.sparks(_cell_point(), YongCord.LIVE_COLOR, 4, 90.0, 0.25)
		&"terminal_on":
			cord.wake()
		&"comes":
			if not settled:
				beat().head_for(_terminal_x())
		&"touches":
			_touching = not settled
			_touch_time = 0.0
		&"lets_go":
			_touching = false
		&"holds_cord":
			_holds_cord = true
		&"cord_off":
			cord.unplug(not settled)
			if not settled:
				Fx.sparks(battery_at(), YongCord.LIVE_COLOR, 5, 100.0, 0.25)
		&"terminal_calms":
			cord.calm(not settled)
		&"walks_over":
			if not settled:
				var screen_x := cord.terminal_at().x
				beat().head_for(screen_x - signf(screen_x - global_position.x) * WIPE_STAND)
		&"child_asks":
			if not settled:
				Story.play(StringName(str(_hook("unplugged_scene"))))
		&"mouth_opens":
			if not settled:
				rig.set_expression(&"silent")
				Music.duck(HUSH_DB, HUSH_TIME)  # 她問完以後沒有人回答：戰鬥音樂也讓開
		&"mouth_shuts":
			rig.set_expression(&"")
		&"wipes":
			if not settled:
				_wipe_from = beat().elapsed()


## 手掌真的貼著螢幕，走到哪裡，哪裡的灰就擦掉。
func _wipe_screen() -> void:
	if _wipe_from < 0.0 or beat() == null:
		return
	var t := beat().elapsed() - _wipe_from
	if t < 0.0 or t > WIPE_TIME:
		return
	var stroke := smoothstep(0.0, 1.0, inverse_lerp(WIPE_REACH, WIPE_TIME - WIPE_LET_GO, t)) * (WIPE_PATH.size() - 1)
	var i := mini(floori(stroke), WIPE_PATH.size() - 2)
	var spot := WIPE_PATH[i].lerp(WIPE_PATH[i + 1], stroke - i)
	if facing < 0:
		spot.x = 1.0 - spot.x
	var at := cord.screen_point(spot)
	var shoulder := anchor_node(&"arm_front_upper")
	if not at.is_finite() or shoulder == null:
		return
	var weight := smoothstep(0.0, WIPE_REACH, t) * (1.0 - smoothstep(WIPE_TIME - WIPE_LET_GO, WIPE_TIME, t))
	if rig.place_hand(&"front", at, shoulder.global_position.angle_to_point(at), weight, null, WIPE_LEAN) and weight > 0.99:
		cord.wipe(at)


func _drive_rig(delta: float) -> void:
	super._drive_rig(delta)
	_wipe_screen()
	_touch_screen(delta)
	if cord != null:
		cord.held_by(anchor_node(&"hand_back") if _holds_cord or fsm.is_in(&"parley") and _busy else null, delta)


## 對女兒說話時，手一直貼著螢幕邊上慢慢摸。等台詞講完的時候演出的時間是停的，所以自己計時。
func _touch_screen(delta: float) -> void:
	_touch = move_toward(_touch, 1.0 if _touching else 0.0, delta / TOUCH_REACH)
	var shoulder := anchor_node(&"arm_front_upper")
	if _touch <= 0.0 or shoulder == null:
		return
	_touch_time += delta
	var spot := TOUCH_TOP.lerp(TOUCH_LOW, 0.5 - 0.5 * cos(_touch_time / TOUCH_STROKE * TAU))
	if facing < 0:
		spot.x = 1.0 - spot.x
	var at := cord.screen_point(spot)
	if at.is_finite():
		rig.place_hand(&"front", at, shoulder.global_position.angle_to_point(at), smoothstep(0.0, 1.0, _touch), null, WIPE_LEAN)


## 蹲下撿起來的那一張，夾在前手的指頭裡。
func _pick_page() -> void:
	var hand := anchor_node(&"hand_front")
	if hand == null:
		return
	_page = Sprite2D.new()
	_page.texture = LitTextures.load_texture(YongAftermath.PAGES_ART, Vector2i(YongAftermath.PAGE_CELL) * 2)
	_page.region_enabled = true
	_page.region_rect = Rect2(Vector2.ZERO, YongAftermath.PAGE_CELL - Vector2(23, 16))
	_page.scale = PAGE_SIZE / _page.region_rect.size
	_page.position = PAGE_HELD
	_page.rotation = PI * 0.5
	_page.z_index = rig.hand_draw_z(&"front") - 1
	hand.add_child(_page)


func _drop_page() -> void:
	if _page != null:
		_page.queue_free()
		_page = null


## 演完：第二次換階段接著走原本的選擇，選完之後的第一招一樣放慢。
func _on_beat_ended(told: Dictionary) -> void:
	_drop_page()
	_leaning = false
	_touching = false
	_touch = 0.0
	_holds_cord = false
	_wipe_from = -1.0
	rig.set_expression(&"")
	super._on_beat_ended(told)
	if current_phase()["event"] == "choice" and not _dying:
		fsm.transition(&"parley")


## 第一招是搬家具：人先走到旁邊才出手；房間裡沒有得搬就照平常挑。
func _start_move() -> void:
	if _opening == &"heave":
		if next_piece() == null:
			_opening = &""
			return
		if not _custom_move_usable(&"heave", &"heave"):
			return
	super._start_move()


# ---------------------------------------------------------------------------
# 第二段：棍子與家具
# ---------------------------------------------------------------------------

## 這一間裡搬得動的家具（資料 hooks.furniture 的擺設 id）與結帳台的位置。
func _furnish() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var spots := PackedVector2Array()
	for tile: Variant in _hook("plate_tiles", []):
		spots.append(Vector2(float(tile) * 16.0 + 8.0, global_position.y))  # 剛進場時還打不到地面的射線，用他站的高度
	plates.setup(spots)
	var wanted: Array = _hook("furniture", [])
	var shelf: PropNode = null
	var lamp_prop: PropNode = null
	for node: Node in get_tree().get_nodes_in_group(PropNode.GROUP):
		var prop := node as PropNode
		if prop.data == null:
			continue
		if String(prop.data.id) == str(_hook("shelf")):
			shelf = prop
		if String(prop.data.id) == str(_hook("flicker_prop")):
			lamp_prop = prop
		if wanted.has(String(prop.data.id)):
			var foot := prop.to_global(prop.data.size * Vector2(0.5, 1.0))
			if absf(foot.y - global_position.y) > 8.0:
				push_error("[YongBoss] %s 不在他站的地面上（腳底 y=%.0f，地面 y=%.0f），他搬不到" % [prop.data.id, foot.y, global_position.y])
				continue
			var piece := YongFurniture.new()
			add_child(piece)
			piece.setup(self, prop)
			furniture.append(piece)
	for prop: PropNode in furniture.map(func(piece: YongFurniture) -> PropNode: return piece.prop) + [shelf]:
		var impact := prop.get_node_or_null(^"PropImpact") as PropImpact if prop != null else null
		if impact != null:
			impact.carried = true
	cord = YongCord.new()
	cord.name = "Cord"
	add_child(cord)
	cord.setup(self, float(_hook("box_tile", 60)) * 16.0 + 8.0, global_position.y, PropNode.find(get_tree(), StringName(str(_hook("terminal")))))
	if _choice() != "unset":
		cord.wake()
	if _choice() == CUT and _flag("isolated_flag") == true:  # 重試：線早就拔掉了
		cord.unplug(false)
		cord.calm(false)
	aftermath.setup(global_position.y, _tile_x("floor_left", 8), _tile_x("floor_right", 56), shelf, lamp_prop)
	if furniture.is_empty():
		push_warning("[YongBoss] 這裡沒有 data/bosses/yong.json hooks.furniture 的擺設，第二段沒有東西可以搬")


func is_armed() -> bool:
	return _armed


func is_kind_active(kind: StringName) -> bool:
	return (fsm.is_in(&"windup") or fsm.is_in(&"act")) and _is_kind(kind)


func _is_kind(kind: StringName) -> bool:
	return StringName(_move().get("kind", &"")) == kind


## 棍子脫手：飛到身後插在地上，或卡在 stuck 這件家具上。
func _lose_baton(stuck: YongFurniture = null) -> void:
	if not _armed:
		return
	_armed = false
	set_tag("swinging", false)
	Sfx.play(&"mat_metal", 0.0)
	Fx.sparks(_lock_point(), Palette.WARNING, 8, 180.0, 0.3)
	if _baton_texture == null:
		return
	_loose_baton = Sprite2D.new()
	_loose_baton.texture = _baton_texture
	_loose_baton.scale = Vector2.ONE * (BATON_LENGTH / _baton_texture.get_width())
	if stuck != null:
		stuck.prop.add_child(_loose_baton)
		_loose_baton.position = Vector2(stuck.size().x * (0.35 if facing > 0 else 0.65), 2.0)
		_loose_baton.rotation = 0.6 if facing > 0 else PI - 0.6
		return
	_loose_baton.top_level = true
	add_child(_loose_baton)
	var from := _lock_point()
	var to := _floor_at(Vector2(clampf(from.x - facing * 86.0, _tile_x("floor_left", 8), _tile_x("floor_right", 56)), global_position.y - 8.0)) + Vector2(0, -9)
	var spin := -facing * (TAU * 2.0) + PI * 0.5 + facing * 0.25
	_loose_baton.global_position = from
	var tween := _loose_baton.create_tween()
	tween.tween_method(func(u: float) -> void:
		_loose_baton.global_position = from.lerp(to, u) - Vector2(0, sin(u * PI) * 46.0)
		_loose_baton.rotation = spin * u, 0.0, 1.0, BATON_FLIGHT)
	tween.tween_callback(func() -> void:
		Fx.sparks(to + Vector2(0, 8), Palette.WARNING, 5, 120.0, 0.25)
		Sfx.play(&"yong_baton_drop", 0.0, 0.04, 1))


func _tile_x(key: String, fallback: float) -> float:
	return float(_hook(key, fallback)) * 16.0


## 這一棍被完美格擋頂開：第二段棍子就飛了。
func _on_stunned() -> void:
	var parried := _striking and _armed and in_table_stage()
	super._on_stunned()
	if parried:
		_lose_baton()


## 揮空時棍子前面有家具：砸進去卡住。第一次他硬拔出來，再砸進去就拔不出來了。
func _slam_tick() -> void:
	var swung := _slam_done
	_striking = true
	super._slam_tick()
	_striking = false
	if swung or not _slam_done or _slam_result != &"whiff" or not _armed or not in_table_stage():
		return
	var reach := slam_rect()
	reach.position += global_position
	for piece in furniture:
		if piece.is_resting() and piece.rect().grow(-4.0).intersects(reach):
			if _wedges > 0:
				_lose_baton(piece)
			_wedges += 1
			Sfx.play(&"yong_baton_stuck", 0.0, 0.04, 1)
			Fx.shards(Vector2(clampf(global_position.x + facing * 30.0, piece.rect().position.x, piece.rect().end.x), piece.rect().position.y), Color(0.32, 0.18, 0.12), 6, 150.0, 0.8, 5.0)
			_queue_stagger(float(_hook("wedge_time", 1.4)), &"wedged")
			return


## 要去搬的那一件：空手時（或換階段後的第一招）離他最近、放在地上的。
func next_piece() -> YongFurniture:
	return _nearest_piece() if in_table_stage() and (not _armed or _opening == &"heave") else null


func _nearest_piece() -> YongFurniture:
	var best: YongFurniture = null
	for piece in furniture:
		if piece.is_resting() and (best == null or absf(piece.foot.x - global_position.x) < absf(best.foot.x - global_position.x)):
			best = piece
	return best


func available_moves() -> Array[StringName]:
	var result := super.available_moves().duplicate()
	if not _armed:
		for id in SWINGS:
			result.erase(id)
	elif in_table_stage():
		for id: StringName in [&"heave", &"jab"]:
			result.erase(id)
	if not _owed:
		result.erase(&"snatch")
	return result


func _move_usable(id: StringName) -> bool:
	if (StringName(pattern.moves[id]["kind"]) == &"slam") and _is_upstairs():
		return false
	return (_armed or not SWINGS.has(id)) and super._move_usable(id)


func _is_upstairs() -> bool:
	var target := _target()
	return target != null and global_position.y - target.global_position.y >= UPSTAIRS


## 帳本滿了或時間到就闔上；空手時走到家具旁就搬，路上只在貼身時出一下拳。第一次用出連段時，鷺提醒一句。
func choose_move() -> StringName:
	if in_ledger_stage() and _custom_move_usable(&"close_book", &"close_book"):
		return &"close_book"
	if next_piece() != null:
		if _custom_move_usable(&"heave", &"heave"):
			_last_move = &"heave"
			return &"heave"
		if _band() == "far" or (_last_move != &"heave" and not _is_in_his_way()):  # 搬下一件之前先衝她一次
			return &""
	var choice := super.choose_move()
	if choice == &"slam_combo":
		Story.play(StringName(str(_hook("combo_scene"))), true)
	return choice


## 走去搬家具走了一陣子：她貼著他，或擋在他要去的那一邊，就先對她出手，不會空著手一路走過去。往反方向不追，不然永遠搬不到。
func _is_in_his_way() -> bool:
	if _target() == null or fsm.time_in_state < HAUL_PATIENCE:
		return false
	return _band() == "close" or signf(_target().global_position.x - global_position.x) == signf(next_piece().foot.x - global_position.x)


## 自己走路不踩亮著的結帳台；空手時往家具走；她在平台上就走到她正下方，被結帳台擋住時面向她在旁邊來回踱。
func _idle_speed(target: Node2D) -> float:
	var piece := next_piece()
	if piece != null:
		var gap := piece.foot.x - global_position.x
		if absf(gap) <= LIFT_REACH * 0.5:
			return 0.0
		facing = 1 if gap > 0.0 else -1
		return signf(gap) * data.move_speed * _speed() * HAUL_SPEED
	var speed := super._idle_speed(target)
	if target != null and _is_upstairs():
		var under := target.global_position.x - global_position.x
		speed = 0.0 if absf(under) < 8.0 else signf(under) * data.move_speed * _speed() * 0.6
		if plates.is_next_to(global_position.x, signf(under)):
			_pace_left = PACE_TIME
		if _pace_left > 0.0:
			speed = -speed
	if speed != 0.0 and plates.is_next_to(global_position.x, signf(speed)):
		velocity.x = 0.0
		return 0.0
	return speed


func _implements_kind(kind: StringName) -> bool:
	return kind in [&"close_book", &"heave", &"grab", &"poke"]


func _custom_move_usable(_id: StringName, kind: StringName) -> bool:
	match kind:
		&"close_book":
			return in_ledger_stage() and ledger.entries > 0 and (_book_rest <= 0.0 or ledger.entries >= ledger.cap)
		&"heave":
			var piece := next_piece()
			return piece != null and absf(piece.foot.x - global_position.x) <= LIFT_REACH
		&"poke":
			return _is_upstairs() and absf(_target().global_position.x - global_position.x) <= 14.0
	return _distance_to_target() <= _param_of(_id, "max_distance", 70.0)


func _param_of(id: StringName, key: String, fallback: float) -> float:
	return float((pattern.moves[id]["params"] as Dictionary).get(key, fallback))


func _custom_windup_enter(kind: StringName) -> void:
	if kind == &"heave":
		_load = next_piece()
		_lift_hits = 0
		if contact != null:
			contact.active = false
		Sfx.play(&"yong_furniture_lift", 0.0, 0.04, 1)
	elif kind == &"close_book":
		ledger.risen = 0
		_waves = 0
		Sfx.play(&"yong_ledger_page", 0.0, 0.05)


func _custom_windup_tick(kind: StringName, _delta: float) -> void:
	var t := _windup_amount()
	match kind:
		&"close_book":
			_face_target()
			if not ledger.is_lined_up():
				ledger.cross_over(t, _target_point(), _tile_x("floor_left", 8), _tile_x("floor_right", 56))
			var up := mini(ledger.entries, ceili(ledger.entries * minf(1.0, t / 0.4)))
			if up > ledger.risen:
				ledger.risen = up
				Sfx.play(&"yong_ledger_page", -6.0, 0.1)
			if t >= PAGES_LINE_UP and not ledger.is_lined_up():
				_line_up_pages()
		&"heave":
			if _load == null:
				fsm.transition(&"idle")
				return
			_face_target()
			var target := _target()
			_throw_x = clampf(target.global_position.x if target != null else global_position.x + facing * 120.0, _tile_x("floor_left", 8), _tile_x("floor_right", 56))
			_hold_load(t)


## 兩隻手把家具撐在頭上；舉到頂之後重量讓它左右晃，挨一下就歪一邊。
func _hold_load(t: float) -> void:
	var lifted := clampf(t / 0.45, 0.0, 1.0)
	var shake := sin(_anim_time * 22.0) * 0.02 * lifted + 0.13 * _lift_hits * facing
	if _armed:
		shake = shake * 1.4 + 0.07 * facing * lifted  # 一隻手撐著：往前斜、晃得多一點
	_load.lift(lifted, global_position + Vector2(-facing * 1.0, -data.body_size.y - 3.0), shake)


func _on_load_hit(info: DamageInfo) -> void:
	var target := _target()
	if info.is_projectile or target == null or absf(target.global_position.x - global_position.x) > SHOVE_REACH:
		return
	_lift_hits += 1
	Fx.dust(global_position, 5, 50.0)
	Sfx.play(&"yong_furniture_shove", 0.0, 0.05, 1)
	if _lift_hits >= int(_hook("lift_hits", 2)) + _wrecks():
		fsm.transition(&"pinned")


func _custom_act_enter(kind: StringName) -> void:
	match kind:
		&"close_book":
			_page_left = 0.0
			_book_rest = float(_hook("book_rest", 9.0))
			Sfx.play(&"yong_ledger_slam", 0.0, 0.03, 1)
			Feel.shake_strength(2.5, 0.15)
		&"heave":
			if _load != null:
				_load.throw_to(_throw_x)
				_load = null
			if contact != null:
				contact.active = true
			Sfx.play(&"melee_swing_heavy", -2.0)
		&"poke":
			_poked = false
			Sfx.play(&"melee_swing_heavy", -5.0)
		&"grab":
			velocity.x = facing * _param("speed", 240.0) * _speed()
			Sfx.play(&"dash", -6.0)


func _custom_act_tick(kind: StringName, delta: float) -> void:
	match kind:
		&"close_book":
			_return_pages(delta)
		&"heave":
			if fsm.time_in_state >= 0.35:
				fsm.transition(&"recover")
		&"grab":
			_grab_tick()
		&"poke":
			_poke_tick()


## 三張一波，一波從頭上過、一波貼著地；每一波先排好才飛，中間留得出時間蹲下或跳起來。
func _line_up_pages() -> void:
	if ledger.risen <= 0:
		return
	var her := _target_point() + Vector2(0.0, TARGET_HEIGHT)
	her.y = minf(Fx.floor_y_below(her - Vector2(0.0, 8.0), 400.0), global_position.y + 200.0)
	ledger.line_up(her, _waves % 2 == 1)
	_waves += 1


## 上一波還有紙正朝她飛過去。
func _pages_coming(her: Player) -> bool:
	for child: Node in ProjectilePool.container().get_children():
		var shot := child as Projectile
		if shot != null and shot.active and shot.spec.source_id == ledger.page.source_id:
			var gap := (her.global_position.x - shot.global_position.x) * signf(shot.velocity.x)
			if gap > -12.0 and gap < WAVE_NEAR:
				return true
	return false


func _return_pages(delta: float) -> void:
	velocity.x = 0.0
	var her := _target() as Player
	if her != null:
		ledger.keep_room(her.global_position.x)
		ledger.keep_room(her.global_position.x + her.velocity.x * DASH_LEAD)
		if ledger.risen % YongLedger.WAVE == 0 and _pages_coming(her):
			_page_left = maxf(_page_left, WAVE_CLEAR)
	_page_left -= delta
	if _page_left > 0.0:
		return
	_page_left = _param("interval", 0.12)
	if ledger.risen > 0:
		if not ledger.is_lined_up():
			_line_up_pages()
		var from := ledger.take_page()
		_shoot(ledger.page, ledger.heading, from, 0.2)
		if not ledger.is_lined_up():
			_page_left = _param("wave_rest", 1.0)
			_face_target()
			_line_up_pages()
		Sfx.play(&"yong_ledger_page", -3.0, 0.14)
	if ledger.risen <= 0:
		ledger.clear()
		plates.running = in_ledger_stage()
		fsm.transition(&"recover")


## 棍子往上捅穿平台：站在正上方的人會被頂起來，讓開一步就沒事。
func _poke_tick() -> void:
	velocity.x = 0.0
	if not _poked and fsm.time_in_state >= 0.08:
		_poked = true
		var tip := global_position + Vector2(0, -_param("height", 86.0))
		_strike_player(tip, Vector2(_param("width", 26.0), 28.0), int(_param("damage", 1)), &"yong_baton", 90.0)
		Fx.dust(tip + Vector2(0, 4), 4, 40.0)
		Sfx.play(&"mat_wood", -2.0)
	if fsm.time_in_state >= 0.3:
		fsm.transition(&"recover")


## 伸手揪人：抓到就往自己這邊拖，接一拳。擋不住，只能讓開。
func _grab_tick() -> void:
	var reach := Vector2(_param("reach", 22.0), 40.0)
	var center := global_position + Vector2(facing * (data.body_size.x * 0.5 + reach.x * 0.5), -24.0)
	if _strike_player(center, reach, int(_param("damage", 1)), &"yong_grab", -190.0, true) == &"hit":
		velocity.x = 0.0
		Sfx.play(&"brush_cloth", 0.0)
		_move_id = &"jab"
		_last_move = &"jab"
		fsm.transition(&"windup")
	elif fsm.time_in_state >= _param("active_time", 0.3) or is_on_wall():
		fsm.transition(&"recover")


## 撐不住了：家具壓在自己身上，過一下才推開它。能搬的都垮了，就退到終端前。
func _pinned_enter() -> void:
	velocity.x = 0.0
	_opening = &""
	_opening_slow = 1.0
	_lose_baton()
	_telegraph_left = 0.0
	Fx.dust(global_position, 10, 80.0)
	Sfx.play(&"yong_furniture_land", 0.0, 0.04, 1)
	Feel.play(&"boss_phase_shift")


func _pinned_tick(_delta: float) -> void:
	velocity.x = 0.0
	if _load != null:
		var sag := minf(1.0, fsm.time_in_state / 0.18)
		_load.lift(1.0, global_position + Vector2(-facing * 5.0, lerpf(-data.body_size.y, -31.0, sag * sag)), (0.13 * _lift_hits + 0.02 * sin(_anim_time * 18.0)) * facing)
	if fsm.time_in_state >= float(_hook("pinned_time", 2.2)):
		if _load != null:
			_load.wreck(global_position.x - facing * 34.0)
			_load = null
		if next_piece() != null or not finish_phase(&"table_down"):
			fsm.transition(&"idle")


## 垮掉幾件了。
func _wrecks() -> int:
	var count := 0
	for piece in furniture:
		count += int(piece.wrecked)
	return count


func _pinned_exit() -> void:
	if _load != null:
		_load.drop(global_position.x - facing * 34.0)
	_load = null
	if contact != null:
		contact.active = true


func _phase_burst() -> void:
	pass


# ---------------------------------------------------------------------------
# 榕伯那張「清」
# ---------------------------------------------------------------------------

func can_show_slip() -> bool:
	return _would_read() and GameState.get_flag(StringName(str(_hook("slip_flag"))), "") == str(_hook("slip_kept", KEEP))


func _would_read() -> bool:
	return stage == "fight" and _awake and not _slip_used and fsm.current in [&"idle", &"recover", &"yanked"]


func _on_slip_shown() -> void:
	_slip_used = true
	fsm.transition(&"reading")


## 單子借給鷺的話由她拿出來：打了一陣子才問他，什麼時候不由凜決定。
func _tick_lent_slip(delta: float) -> void:
	if _slip_used or stage != "fight" or not _awake or not GameState.has_flag(StringName(str(_hook("slip_lent")))):
		return
	_lent_time += delta
	if _lent_time >= float(_hook("slip_lent_after", 14.0)) and _would_read():
		_slip_scene = "slip_lent_scene"
		_on_slip_shown()


func _reading_enter() -> void:
	velocity.x = 0.0
	_telegraph_left = 0.0
	ledger.clear()
	plates.stop()
	if contact != null:
		contact.active = false
	Story.play(StringName(str(_hook(_slip_scene))))


func _reading_tick(_delta: float) -> void:
	velocity.x = 0.0
	if fsm.time_in_state < float(_hook("reading_time", 6.0)):
		return
	# 她沒有動手：這一段的帳他自己收掉。
	if phase == 0:
		_broken[&"ledger"] = true
		_end_ledger_stage()
	else:
		_lose_baton()
		finish_phase(&"table_down")


func _reading_exit() -> void:
	if contact != null:
		contact.active = true


## 他在看的時候打他：翻臉，和帳沒清一樣。
func _refuse() -> void:
	_owed = true
	if phase == 0:
		_smash_due = true
		_broken[&"ledger"] = true
		_end_ledger_stage()
	else:
		fsm.transition(&"idle")


# ---------------------------------------------------------------------------
# 機關：牆邊那條線、背後的電池
# ---------------------------------------------------------------------------

func _build_hold_points() -> void:
	var parent := get_parent() as Node2D
	_box = BossHoldPoint.new()
	_box.name = "YongIsolationBox"
	_box.setup(float(_hook("box_hold", 1.5)), _hook_text("box_prompt"), "box")
	_box.completed.connect(_on_box_completed)
	if parent != null:
		parent.add_child.call_deferred(_box)
		_place_box.call_deferred()
	_pull = BossHoldPoint.new()
	_pull.name = "YongPowerCell"
	_pull.setup(float(_hook("pull_hold", 0.6)), _hook_text("pull_prompt"), "none")
	_pull.follow = self
	_pull.completed.connect(_on_pull_completed)
	add_child(_pull)
	_slip = BossHoldPoint.new()
	_slip.name = "YongPaidSlip"
	_slip.setup(0.2, _hook_text("slip_prompt"), "prop")
	_slip.reach = Vector2(56, 40)
	_slip.follow = self
	_slip.completed.connect(_on_slip_shown)
	add_child(_slip)


func _place_box() -> void:
	if not is_instance_valid(_box) or not _box.is_inside_tree():
		return
	_box.global_position = _floor_at(Vector2(float(_hook("box_tile", 60)) * 16.0 + 8.0, global_position.y))


func isolation_box() -> BossHoldPoint:
	return _box


func power_cell() -> BossHoldPoint:
	return _pull


func _exit_tree() -> void:
	super._exit_tree()
	if is_instance_valid(_box) and not _box.is_queued_for_deletion():
		_box.queue_free()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if ledger == null or _dying or is_queued_for_deletion():
		return
	_tick_ledger(delta)
	_tick_tags()
	_pace_left = maxf(0.0, _pace_left - delta)
	_tick_hold_points()
	_tick_lent_slip(delta)
	_show_progress()


## 部位看得到、打得到的時機：帳本與背後的匣子要繞到他背後，拿棍的手要等他揮棍或棍子卡住。
func _tick_tags() -> void:
	var target := _target()
	var behind := target != null and (target.global_position.x - global_position.x) * facing < 0.0
	_mark("ledger_side", behind and in_ledger_stage())
	_mark("swinging", _armed and in_table_stage() and (is_kind_active(&"slam") or fsm.is_in(&"yanked") and _stagger_pose == &"wedged"))
	_mark("cell_bare", behind and stage == "keep_first")
	_mark("cover_bare", behind and stage == "revived")
	_mark("soft", stage == "subdue" and beat() == null)


func _mark(tag: String, on: bool) -> void:
	if has_tag(tag) != on:
		set_tag(tag, on)


func _tick_hold_points() -> void:
	var showing := can_show_slip()
	if showing != _slip.enabled and not _slip.done:
		_slip.enabled = showing
	# 電池在背上偏中間：正面貼近或繞到背後都拿得到。
	_pull.follow_offset = battery_at() - global_position
	# 開始按住就是抓住他：空檔不會在按到一半時結束（放開或受擊會中斷）。
	if _pull.enabled and _pull.progress() > 0.0 and fsm.is_in(&"recover"):
		fsm.time_in_state = minf(fsm.time_in_state, maxf(0.0, _recover_time - 0.2))
	var ready := can_pull_cell()
	if ready != _pull.enabled:
		_pull.enabled = ready
		# 拔匣的空檔裡他沒有攻擊性：貼著他按住互動不會被身體碰撞打斷。
		if contact != null and stage == "subdue":
			contact.active = not ready


# ---------------------------------------------------------------------------
# 外觀
# ---------------------------------------------------------------------------

func _rig_state(input: RigInput) -> void:
	super._rig_state(input)
	input.crouching = fsm.current in [&"downed", &"pinned"]


## 帳本攤在手上：結帳，或正要闔上。
func holds_book() -> bool:
	return fsm.is_in(&"settle") or fsm.is_in(&"windup") and _is_kind(&"close_book")


## 兩隻手中間（拿著帳本或單子的地方）。
func hands_at() -> Vector2:
	var back := anchor_node(&"hand_back")
	return _lock_point().lerp(back.global_position, 0.5) if back != null else _lock_point()


func _cell_point() -> Vector2:
	return global_position + Vector2(-facing * 10.0, -data.body_size.y * 0.7)


func _lock_point() -> Vector2:
	var hand := anchor_node(&"hand_front")
	return hand.global_position if hand != null else global_position + Vector2(facing * 8.0, -data.body_size.y * 0.55)


## 鐵棍沿前臂方向握在前手，棍頭會提示重擊蓄力。
func _draw_held(on: CanvasItem) -> void:
	if not _armed:
		return
	var reading := holds_book() or fsm.is_in(&"reading")  # 手上拿著東西看：棍子吊在手腕上
	var dir := Vector2(-facing * 0.25, 0.97) if reading else _blade_carry(_hand_dir())
	var grip := _hand_point()
	if _leaning:
		grip = to_local(anchor_node(&"hand_back").global_position)
		var tall := minf(-grip.y / (BATON_LENGTH - BATON_BUTT), 1.0)  # 棍頭頂在地上
		dir = Vector2(facing * sqrt(1.0 - tall * tall), tall)
	on.z_index = rig.z_index + rig.held_draw_z(&"back" if _leaning else &"front") if rig != null else on.z_index
	var from := grip - dir * BATON_BUTT
	var to := from + dir * BATON_LENGTH
	if _baton_texture != null:
		on.draw_set_transform(from, dir.angle())
		on.draw_texture_rect(_baton_texture, Rect2(0.0, -BATON_HEIGHT * 0.5, BATON_LENGTH, BATON_HEIGHT), false)
		on.draw_set_transform(Vector2.ZERO)
	else:
		on.draw_line(from, to, Color(0.12, 0.12, 0.14), 3.0)
		on.draw_line(from, to, Color(0.5, 0.52, 0.56), 1.0)


func _show_telegraph() -> void:
	super._show_telegraph()
	if not _armed or not (fsm.is_in(&"windup") and StringName(_move().get("kind", &"")) == &"slam"):
		return
	var hand := anchor_node(&"hand_front")
	var forearm := anchor_node(&"arm_front_lower")
	if hand != null and forearm != null:
		telegraph_fx().glint(hand.global_position + forearm.global_position.direction_to(hand.global_position) * BATON_LENGTH, _windup_amount())


## 撲過來抓人的範圍、家具會砸到哪裡：地上先震起塵土。
func _show_windup(t: float) -> void:
	super._show_windup(t)
	if _is_kind(&"grab"):
		var far := data.body_size.x * 0.5 + _param("reach", 22.0) + _param("speed", 240.0) * _param("active_time", 0.3)
		telegraph_fx().ground(global_position + Vector2(facing * 10.0, 0), global_position + Vector2(facing * far, 0), 0.3 + 0.7 * t, Palette.DANGER)
	elif _load != null:
		var half := _load.size().x * 0.4
		telegraph_fx().ground(Vector2(_throw_x - half, global_position.y), Vector2(_throw_x + half, global_position.y), 0.2 + 0.8 * t, Palette.WARNING)


func _bare_faced() -> bool:
	return true
