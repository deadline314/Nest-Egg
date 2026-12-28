class_name StageActions
extends RefCounted
## 舞台情境的動作：每個 act_<名稱>(params) 是一個動作，讓遊戲的玩家、敵人、道具做真實的事，聲音由遊戲自己的程式路徑播出。
## 情境資料（data/audio/stage_scenes.json）只寫「動作名稱＋參數」；新增情境不用改程式，新增動作種類只要在這裡加一個 act_ 函式。
## 動作是協程；等待一律用 _wait（受慢動作影響），回傳 false 代表這次執行被新的情境取代了，動作要立刻結束。

const PREFIX := "act_"
## 每個情境結束前多等一下，讓延遲的聲音層與尾音響完（也讓記錄完整）。
const TAIL_TIME := 0.6
## 等連段可以接下一段最多等幾秒的遊戲時間（超過就照按，讓測試看到沒接上）。
const MELEE_CHAIN_TIMEOUT := 1.5
## 連段時限剩不到這麼多秒就不再等節奏，馬上接。
const MELEE_CHAIN_MARGIN := 0.1
## 一段最多按幾次、按下後等幾個物理影格確認有出招。
const MELEE_TAP_TRIES := 3
const MELEE_START_TICKS := 3
## 連射時每隔幾秒重新瞄準一次。
const AIM_REFRESH_TIME := 0.04

var arena: LabArena
## 目前在跑的情境 id（錯誤訊息指出是哪個情境）。
var scene_id := ""
var _token := 0
static var _names: PackedStringArray = PackedStringArray()


func _init(p_arena: LabArena = null) -> void:
	arena = p_arena


## 所有可用的動作名稱（依程式裡的 act_ 函式自動收集）。
static func names() -> PackedStringArray:
	if _names.is_empty():
		for method: Dictionary in StageActions.new().get_script().get_script_method_list():
			var name := str(method["name"])
			if name.begins_with(PREFIX):
				_names.append(name.trim_prefix(PREFIX))
		_names.sort()
	return _names


static func has_action(name: String) -> bool:
	return names().has(name)


## 執行一個動作；動作不存在或參數有問題時記錄具體位置後結束，不崩潰。
func run(action: String, params: Dictionary, p_scene_id := "") -> void:
	_token += 1
	scene_id = p_scene_id
	if not has_action(action):
		_fail("動作「%s」不存在（可用：%s）" % [action, ", ".join(names())])
		return
	await call(PREFIX + action, params)


## 取消目前的動作：放開按住的按鍵，之後醒來的舊動作會發現自己被取代而結束。
func cancel() -> void:
	_token += 1
	if arena != null:
		arena.release_all()


func _wait(seconds: float) -> bool:
	var token := _token
	await arena.wait(seconds)
	return token == _token


## 等到條件成立或超時（秒）；回傳 false 代表被取代。
func _wait_until(condition: Callable, timeout: float) -> bool:
	var token := _token
	var left := timeout
	while left > 0.0 and not condition.call():
		await arena.wait(0.05)
		if token != _token:
			return false
		left -= 0.05
	return token == _token


func _fail(message: String) -> void:
	push_error("[StageActions] 情境「%s」：%s" % [scene_id, message])


func _text(params: Dictionary, key: String, fallback := "") -> String:
	return str(params.get(key, fallback))


# ---------------------------------------------------------------------------
# 武器
# ---------------------------------------------------------------------------

## 玩家用某把武器開火。weapon、shots（預設 3）、target（可選：材質靶的材質，放在前方讓子彈打得到）。
func act_fire(params: Dictionary) -> void:
	var weapon := arena.use_weapon(_text(params, "weapon"))
	if weapon == null:
		_fail("找不到武器「%s」" % _text(params, "weapon"))
		return
	if params.has("target"):
		arena.spawn_target(StringName(_text(params, "target")), 10.0)
	if not await _wait(0.2):
		return
	arena.aim_right()
	if not await _fire_burst(weapon, int(params.get("shots", 3))):
		return
	await _wait(TAIL_TIME)
	arena.release_all()


## 連續開 shots 槍（照武器射速按住射擊）；回傳 false 代表被新的情境取代。
## track 有給時（回傳瞄準的世界座標），射擊期間持續重新瞄準，敵人走動或玩家被擊退都不會打偏。
func _fire_burst(weapon: WeaponData, shots: int, track := Callable()) -> bool:
	if track.is_valid():
		arena.aim_at(track.call())
	if shots <= 1:
		await arena.tap(&"shoot")
		return true
	arena.hold(&"shoot")
	var left := float(shots - 1) * weapon.fire_interval + 0.5 * weapon.fire_interval
	while left > 0.0:
		var step := minf(left, AIM_REFRESH_TIME)
		if not await _wait(step):
			return false
		left -= step
		if track.is_valid():
			arena.aim_at(track.call())
	arena.release(&"shoot")
	return true


## 換彈整段。weapon、left（換彈前彈匣剩幾發，預設 0）。整段由遊戲的換彈聲音時間軸（reload_cues）播出。
func act_reload(params: Dictionary) -> void:
	var weapon := arena.use_weapon(_text(params, "weapon"))
	if weapon == null or not weapon.has_magazine():
		_fail("武器「%s」找不到或沒有彈匣，無法換彈" % _text(params, "weapon"))
		return
	if not await _wait(0.2):
		return
	var loadout := arena.player.loadout
	loadout.set_ammo(loadout.active_slot, int(params.get("left", 0)), weapon.max_reserve)
	if not loadout.start_reload():
		_fail("武器「%s」無法開始換彈（彈匣已滿或沒有備彈）" % weapon.id)
		return
	if not await _wait_until(func() -> bool: return not loadout.is_reloading(), weapon.reload_time * 2.0 + 1.0):
		return
	await _wait(TAIL_TIME)


## 空槍：彈匣與備彈都空了還扣扳機。weapon。
func act_empty(params: Dictionary) -> void:
	var weapon := arena.use_weapon(_text(params, "weapon"))
	if weapon == null:
		_fail("找不到武器「%s」" % _text(params, "weapon"))
		return
	if not await _wait(0.2):
		return
	var loadout := arena.player.loadout
	loadout.set_ammo(loadout.active_slot, 0, 0)
	arena.aim_right()
	for i in 3:
		await arena.tap(&"shoot")
		if not await _wait(0.45):
			return
	await _wait(TAIL_TIME)


## 換槍：先拿 from（預設手槍），再換到 weapon。
func act_equip(params: Dictionary) -> void:
	if arena.use_weapon(_text(params, "from", "pistol")) == null:
		_fail("找不到武器「%s」" % _text(params, "from", "pistol"))
		return
	if not await _wait(0.4):
		return
	if arena.pick_up_weapon(_text(params, "weapon")) == null:
		_fail("找不到武器「%s」" % _text(params, "weapon"))
		return
	await _wait(TAIL_TIME + 0.4)


## 近戰。attacks（連續出幾招，1 輕斬、3 含重斬，預設 1）、target（前方是否放靶，預設 true；false 就是揮空）、
## weapon（預設 pistol＝徒手連段；近戰武器寫 melee/melee_blade 這種路徑）、distance（靶離玩家幾格，預設 1.7；有近身死角的
## 鞭子要放遠）、gap（每一下之間等幾秒，預設 0.34；出招慢的錘要等久一點才接得上下一段）。
func act_melee(params: Dictionary) -> void:
	arena.use_weapon(_text(params, "weapon", "pistol"))
	if bool(params.get("target", true)):
		arena.spawn_target(&"flesh", float(params.get("distance", 1.7)))
	if not await _wait(0.3):
		return
	arena.aim_right()
	# 跟著準星揮的招式（鞭）要等瞄準真的轉到右邊再出手；機器忙時瞄準來不及轉，鞭子會甩向別處。
	if not await _wait_until(func() -> bool: return arena.player == null or arena.player.aim_dir.x > 0.9, 1.0):
		return
	var held := MeleeData.set_of(arena.player.loadout.active_weapon() if arena.player != null else null)
	var attacks := clampi(int(params.get("attacks", 1)), 1, held.combo().size())
	var gap := float(params.get("gap", 0.34))
	var token := _token
	for i in attacks:
		for attempt in MELEE_TAP_TRIES:
			if i > 0 and not await _wait_melee_chain(i - 1, gap if attempt == 0 else 0.0):
				return
			await arena.tap(&"melee")
			# 這一下有沒有真的出招：按鍵的緩衝用真實時間算，機器忙到一個物理影格比緩衝還久時這一下會被吃掉，要再按一次。
			for _tick in MELEE_START_TICKS:
				if _melee_reached(i):
					break
				await arena.get_tree().physics_frame
			if token != _token:
				return
			if _melee_reached(i):
				break
	# 最後一段揮完（命中聲響過）才收尾。
	if not await _wait(0.7) or not await _wait_until(func() -> bool: return arena.player == null or arena.player._melee_phase == Player.MeleePhase.NONE, MELEE_CHAIN_TIMEOUT):
		return
	await _wait(TAIL_TIME)


func _melee_reached(step: int) -> bool:
	return arena.player == null or arena.player._melee_index >= step


## 等到可以接連段的下一段：第 step 段已經出招，而且現在按近戰會接上（命中後可取消，或剛收完、連段時限還沒過）。
## 照 gap 秒的節奏按，但不拖到連段時限快過（揮空時時限只有一半）。全程用物理影格計時：機器忙的時候
## 計時器跑得比遊戲時間快，照秒數按會按太早或太晚，連段就斷了（NE-261）。回傳 false 代表被取代。
func _wait_melee_chain(step: int, gap: float) -> bool:
	var token := _token
	var tick := 1.0 / float(Engine.physics_ticks_per_second)
	var waited := 0.0
	while waited < MELEE_CHAIN_TIMEOUT:
		var player := arena.player
		if player == null:
			break
		if player._melee_index == step and player.is_melee_cancellable():
			var closing := player._melee_phase == Player.MeleePhase.NONE and player._melee_combo_left <= MELEE_CHAIN_MARGIN
			if waited >= gap or closing:
				break
		await arena.get_tree().physics_frame
		if token != _token:
			return false
		waited += tick
	return token == _token


## 終結技：把敵人打到可終結的血量（會暈眩），玩家在身邊按近戰。enemy（預設 grunt）。
func act_finisher(params: Dictionary) -> void:
	var enemy := arena.spawn_enemy(_text(params, "enemy", "grunt"), 1.8)
	if enemy == null:
		_fail("找不到敵人「%s」" % _text(params, "enemy", "grunt"))
		return
	if not await _wait(0.4):
		return
	arena.damage_enemy_to_finishable(enemy)
	if not await _wait(0.3):
		return
	arena.aim_right()
	await arena.tap(&"melee")
	await _wait(TAIL_TIME + 0.6)


# ---------------------------------------------------------------------------
# 命中與材質
# ---------------------------------------------------------------------------

## 玩家對敵人開槍。enemy（預設 grunt）、weapon（預設 rifle）、shots（預設 4）、distance（離玩家幾格，預設 7）、
## height（瞄準敵人腳下往上幾像素，預設 24 打身體；打頭部弱點用 49）、tough（預設 false：true 就給敵人很多血，打不死才能一直看命中回饋）、
## shield（給敵人幾層護盾，子彈會被擋下彈開）。敵人照常行動（暈住的敵人會蹲低，頭打不到）。
func act_shoot_enemy(params: Dictionary) -> void:
	var weapon := arena.use_weapon(_text(params, "weapon", "rifle"))
	var enemy := arena.spawn_enemy(_text(params, "enemy", "grunt"), float(params.get("distance", 7.0)))
	if weapon == null or enemy == null:
		_fail("找不到武器「%s」或敵人「%s」" % [_text(params, "weapon", "rifle"), _text(params, "enemy", "grunt")])
		return
	if bool(params.get("tough", false)):
		enemy.health.setup(9999, 0.0)
	if int(params.get("shield", 0)) > 0:
		enemy.add_shield(int(params["shield"]))
	if not await _wait(0.3):
		return
	var height := float(params.get("height", 24.0))
	if not await _fire_burst(weapon, int(params.get("shots", 4)), func() -> Vector2: return enemy.global_position + Vector2(0.0, -height)):
		return
	await _wait(TAIL_TIME + 0.4)
	arena.release_all()


## 玩家對場景道具開槍（木箱、油桶、玻璃牆…）。prop（data/props 的檔名，預設 crate）、weapon、shots（一輪幾發）、distance；
## 道具有血量的話最多補打三輪，直到它被打破或打光為止（打破的聲音一定要看得到）。
func act_shoot_prop(params: Dictionary) -> void:
	var weapon := arena.use_weapon(_text(params, "weapon", "pistol"))
	var prop := arena.spawn_prop("res://data/props/%s.tres" % _text(params, "prop", "crate"), float(params.get("distance", 6.0)))
	if weapon == null or prop == null:
		_fail("找不到武器「%s」或道具「%s」" % [_text(params, "weapon", "pistol"), _text(params, "prop", "crate")])
		return
	if not await _wait(0.3):
		return
	var track := func() -> Vector2: return prop.global_position + Vector2(0.0, -12.0)
	for round in 3:
		if not await _fire_burst(weapon, int(params.get("shots", 1)), track):
			return
		if not await _wait(0.2):
			return
		if bool(params.get("single", false)) or not (prop is Breakable) or (prop as Breakable).is_broken:
			break
	await _wait(TAIL_TIME + 0.6)
	arena.release_all()


## 玩家對材質靶開槍。material（flesh／armor／metal／concrete／glass／wood／energy／generic）、weapon、shots、distance（預設 5 格；步槍的子彈飛不到太遠）。
func act_shoot_target(params: Dictionary) -> void:
	var weapon := arena.use_weapon(_text(params, "weapon", "rifle"))
	if weapon == null:
		_fail("找不到武器「%s」" % _text(params, "weapon", "rifle"))
		return
	var target := arena.spawn_target(StringName(_text(params, "material", "generic")), float(params.get("distance", 5.0)))
	if not await _wait(0.3):
		return
	if not await _fire_burst(weapon, int(params.get("shots", 3)), func() -> Vector2: return target.global_position + Vector2(0.0, -20.0)):
		return
	await _wait(TAIL_TIME)
	arena.release_all()


## 玩家打到敵人的弱點（頭部等傷害倍率大於 1 的部位）。enemy、hits（預設 2）。
func act_hit_weak(params: Dictionary) -> void:
	var enemy := arena.spawn_enemy(_text(params, "enemy", "grunt"), 4.0)
	if enemy == null:
		_fail("找不到敵人「%s」" % _text(params, "enemy", "grunt"))
		return
	enemy.stun(30.0)
	if not await _wait(0.3):
		return
	for i in int(params.get("hits", 2)):
		arena.damage_enemy(enemy, 1, true)
		if not await _wait(0.5):
			return
	await _wait(TAIL_TIME)


## 爆炸。radius（像素；小於 SMALL_EXPLOSION_RADIUS 是小爆炸）。在玩家前方不遠處，用遊戲自己的爆炸函式。
func act_explosion(params: Dictionary) -> void:
	var at := arena.player.global_position + Vector2(float(params.get("distance", 5.0)) * LabArena.TILE, -12.0)
	Fx.explosion(at, float(params.get("radius", 40.0)), 0, Combat.Team.PLAYER, &"", Palette.WARNING)
	await _wait(TAIL_TIME + 0.8)


# ---------------------------------------------------------------------------
# 玩家格擋
# ---------------------------------------------------------------------------

## 玩家舉盾被敵人子彈打中。mode：block（一般格擋）、parry（舉盾瞬間的完美格擋）、break（連續被打到破防）。
func act_guard(params: Dictionary) -> void:
	var mode := _text(params, "mode", "block")
	arena.aim_right()
	# 先確定上一個情境的舉盾已經放掉，這次才是「剛舉盾」。
	arena.release(&"block")
	var settle_token := _token
	var settle_left := 90
	while arena.player.is_blocking and settle_left > 0:
		await arena.get_tree().physics_frame
		settle_left -= 1
	if settle_token != _token:
		return
	arena.player._since_block_release = 10.0
	arena.hold(&"block")
	# 一個物理影格一個物理影格等舉盾成功：完美格擋要在剛舉盾的窗口內被打中。
	var token := _token
	var frames_left := 90
	while not arena.player.is_blocking and frames_left > 0:
		await arena.get_tree().physics_frame
		frames_left -= 1
	if token != _token:
		return
	# 一般格擋等窗口過了再被打。
	if mode != "parry" and not await _wait(arena.player.parry_window_length() + 0.15):
		return
	var hits := 8 if mode == "break" else 1
	for i in hits:
		arena.enemy_bullet_hits_player(60 if mode == "break" else 1)
		if not await _wait(0.2):
			return
	await _wait(TAIL_TIME)
	arena.release_all()


# ---------------------------------------------------------------------------
# 角色
# ---------------------------------------------------------------------------

## 敵人受傷。enemy（預設 grunt）、hits（預設 3，每次間隔超過受擊叫聲冷卻）。
func act_enemy_hurt(params: Dictionary) -> void:
	var enemy := arena.spawn_enemy(_text(params, "enemy", "grunt"), 5.0)
	if enemy == null:
		_fail("找不到敵人「%s」" % _text(params, "enemy", "grunt"))
		return
	enemy.stun(30.0)
	if not await _wait(0.3):
		return
	for i in int(params.get("hits", 3)):
		arena.damage_enemy(enemy, 1)
		if not await _wait(0.6):
			return
	await _wait(TAIL_TIME)


## 敵人死亡。enemy（預設 grunt）。
func act_enemy_die(params: Dictionary) -> void:
	var enemy := arena.spawn_enemy(_text(params, "enemy", "grunt"), 5.0)
	if enemy == null:
		_fail("找不到敵人「%s」" % _text(params, "enemy", "grunt"))
		return
	enemy.stun(30.0)
	if not await _wait(0.3):
		return
	arena.damage_enemy(enemy, enemy.health.current)
	await _wait(TAIL_TIME + 1.0)


## 讓敵人自己行動一段時間：預兆、攻擊、警戒、開火都由它的 AI 做。enemy、seconds（預設 6）、distance（預設 6）、
## lift（離地高度，飛行的探照無人機要懸在玩家上方才照得到）。
func act_enemy_behave(params: Dictionary) -> void:
	arena.use_weapon("pistol")
	var enemy := arena.spawn_enemy(_text(params, "enemy", "grunt"), float(params.get("distance", 6.0)), float(params.get("lift", 0.0)))
	if enemy == null:
		_fail("找不到敵人「%s」" % _text(params, "enemy", "grunt"))
		return
	await _wait(float(params.get("seconds", 6.0)))


## 玩家受傷。hits（預設 2）、amount（每一下扣幾格血，預設 1；2 以上是重傷）、max_health（可選：先把血量上限設成這個值）。
## 開始前補滿血，每次執行結果一樣；max_health 6、每下 2 格打兩下會掉進危險區，聽得到低血量的心跳。
func act_player_hurt(params: Dictionary) -> void:
	var health := arena.player.health
	if params.has("max_health"):
		health.setup(int(params["max_health"]), health.invulnerability_time)
		health.health_changed.emit(health.current, health.max_health)
	else:
		health.heal(health.max_health)
	for i in int(params.get("hits", 2)):
		arena.enemy_bullet_hits_player(int(params.get("amount", 1)))
		if not await _wait(0.6):
			return
	await _wait(TAIL_TIME)


## 直接依序播幾個聲音（音效或聲音事件的名稱），間隔 gap 秒（預設 0.5）。給沒辦法在場地裡安全重現的時刻用（例如死亡會重建場地）。
func act_sounds(params: Dictionary) -> void:
	for name: Variant in params.get("names", []):
		Sfx.play_named(StringName(str(name)))
		if not await _wait(float(params.get("gap", 0.5))):
			return
	await _wait(TAIL_TIME)


## 戰鬥混音（BG-111）：玩家輪流用幾把槍連打會還手的敵人（敵人打不死、玩家血很多），最後一次爆炸、一次重擊打在玩家身上，
## 聽整體的層級：自己的槍聲與受傷最清楚、命中次之、敵人的槍聲與叫聲在後面。畫面上方標出現在用的槍。
## weapons（預設手槍、步槍、衝鋒槍、霰彈、雷射、軌道砲）、shots（每把幾發，預設 6）、enemies（預設步槍兵、狙擊手）。
func act_battle(params: Dictionary) -> void:
	arena.player.health.setup(999, arena.player.health.invulnerability_time)
	arena.player.health.health_changed.emit(arena.player.health.current, arena.player.health.max_health)
	var foes: Array[Enemy] = []
	var enemies: Array = params.get("enemies", ["grunt", "sniper"])
	for i in enemies.size():
		var foe := arena.spawn_enemy(str(enemies[i]), 6.0 + 2.0 * i)
		if foe == null:
			_fail("找不到敵人「%s」" % enemies[i])
			continue
		foe.health.setup(9999, 0.0)
		foes.append(foe)
	if foes.is_empty() or not await _wait(0.8):
		return
	var target := func() -> Vector2: return foes[0].global_position + Vector2(0.0, -24.0) if is_instance_valid(foes[0]) else arena.player.global_position + Vector2(80.0, -24.0)
	for weapon_id: Variant in params.get("weapons", ["pistol", "rifle", "smg", "spread", "laser", "railgun"]):
		var weapon := arena.use_weapon(str(weapon_id))
		if weapon == null:
			_fail("找不到武器「%s」" % weapon_id)
			continue
		var caption := _compare_caption(str(weapon_id))
		var held := await _fire_burst(weapon, int(params.get("shots", 6)), target)
		held = held and await _wait(0.5)
		if is_instance_valid(caption):
			caption.queue_free()
		if not held:
			arena.release_all()
			return
	Fx.explosion(arena.player.global_position + Vector2(5.0 * LabArena.TILE, -12.0), 40.0, 0, Combat.Team.PLAYER, &"", Palette.WARNING)
	if not await _wait(0.6):
		return
	arena.enemy_bullet_hits_player(2)
	await _wait(TAIL_TIME + 0.8)
	arena.release_all()


## 介面音效（BG-110）：依序播介面事件（data/audio/ui_sounds.json），畫面上方標出事件名稱。
## events（預設全部，照資料的順序）、gap（每個之間停幾秒，預設 0.7）、bursts（預設 true：游標、滑桿、數值跳動、逐字各再連按一串，
## 聽連續觸發時被發聲上限收斂、不疊成噪音）。
func act_ui_sounds(params: Dictionary) -> void:
	var events: Array = params.get("events", UiSound.event_ids())
	var gap := float(params.get("gap", 0.7))
	for event: Variant in events:
		var caption := _compare_caption(str(event))
		UiSound.play(StringName(str(event)))
		var held := await _wait(gap)
		if is_instance_valid(caption):
			caption.queue_free()
		if not held:
			return
	if not bool(params.get("bursts", true)):
		return
	for burst: Array in [["ui_cursor", 8, 0.05], ["ui_slider", 12, 0.02], ["ui_value_tick", 20, 0.015], ["ui_type_char", 24, 0.02]]:
		var caption := _compare_caption("%s × %d" % [burst[0], burst[1]])
		for i in int(burst[1]):
			UiSound.play(StringName(str(burst[0])))
			if not await _wait(float(burst[2])):
				caption.queue_free()
				return
		var held := await _wait(gap)
		if is_instance_valid(caption):
			caption.queue_free()
		if not held:
			return


const COMPARE_DIR := "res://tools/sound_lab/compare/"
## 舊版沒有那一層時用的靜音串流（每個動作物件一份，不用靜態變數：靜態持有的資源會撐到程式結束之後）。
var _silence: AudioStreamWAV


## 新舊對照（BG-109）：每一組先用舊素材跑一次、再用新素材跑一次，畫面上方標出「舊／新」與組名。
## folder（compare 底下存舊素材的資料夾，裡面的 index.json 記每個舊音效的檔案與當時的音量）、gap（兩輪之間停幾秒，預設 0.8）、
## groups：每組 {label, action, params, old: {音效 id: 舊音效 id（空字串＝舊版沒有這一層、舊的那輪靜音），
## 或 [舊音效 id, 補償分貝]（新版把它放進聲音事件、事件多了音量增減時，用補償讓舊的那輪和當時一樣大聲）}}。
## 舊的那一輪只是暫時改播舊檔（Sfx 的試聽覆寫），結束就還原；遊戲的資料與檔案都不動。
func act_compare(params: Dictionary) -> void:
	var folder := COMPARE_DIR + _text(params, "folder", "hit_old") + "/"
	var index := _compare_index(folder)
	var gap := float(params.get("gap", 0.8))
	for group: Variant in params.get("groups", []):
		var g := group as Dictionary
		for old in [true, false]:
			arena.clear_targets()
			Sfx.clear_previews()
			if old:
				for id: Variant in (g.get("old", {}) as Dictionary).keys():
					var value: Variant = g["old"][id]
					var pair: Array = value if typeof(value) == TYPE_ARRAY and (value as Array).size() == 2 else [value, 0.0]
					_preview_old(StringName(str(id)), str(pair[0]), float(pair[1]), index, folder)
			var caption := _compare_caption(("舊：" if old else "新：") + str(g.get("label", "")))
			await call(PREFIX + str(g.get("action", "sounds")), g.get("params", {}) as Dictionary)
			Sfx.clear_previews()
			if is_instance_valid(caption):
				caption.queue_free()
			if not await _wait(gap):
				return


## 舊素材的資料夾不給引擎匯入（.gdignore），所以用 FileAccess 直接讀。
func _compare_index(folder: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "index.json"))
	if typeof(data) != TYPE_DICTIONARY:
		_fail("讀不了 %sindex.json，舊的那一輪全部靜音" % folder)
		return {}
	return data


## 讓 id 暫時改播舊音效 old_id 的舊檔（用它當時的音量）；old_id 空字串或找不到檔就靜音（並記錄是哪一個）。
func _preview_old(id: StringName, old_id: String, extra_db: float, index: Dictionary, folder: String) -> void:
	var streams: Array = []
	var entry: Dictionary = index.get(old_id, {})
	for file: Variant in entry.get("files", []):
		var stream := AudioStreamOggVorbis.load_from_file(folder + str(file))
		if stream != null:
			streams.append(stream)
		else:
			_fail("舊素材讀不到：%s%s" % [folder, file])
	if streams.is_empty():
		if not old_id.is_empty():
			_fail("index.json 沒有舊音效「%s」，舊的那一輪改成靜音" % old_id)
		if _silence == null:
			_silence = AudioStreamWAV.new()
			_silence.mix_rate = 22050
			_silence.data = PackedByteArray([0, 0, 0, 0])
		streams.append(_silence)
	Sfx.set_preview(id, streams, float(entry.get("volume_db", 0.0)) + extra_db)


func _compare_caption(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Palette.WHITE)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	label.position = arena.player.global_position + Vector2(-24.0, -96.0)
	label.z_index = 100
	arena.level.add_child(label)
	return arena.adopt(label) as Label


## 玩家死亡（場地之後會自動重建）。
func act_player_die(_params: Dictionary) -> void:
	arena.player.health.setup(3, 0.0)
	arena.enemy_bullet_hits_player(99)
	await _wait(TAIL_TIME + 1.0)


# ---------------------------------------------------------------------------
# 移動
# ---------------------------------------------------------------------------

## 走路。surface（腳下的地面種類）、seconds（預設 2）。
func act_walk(params: Dictionary) -> void:
	arena.player.surface_override = StringName(_text(params, "surface"))
	arena.hold(&"move_right")
	if not await _wait(float(params.get("seconds", 2.0))):
		return
	arena.release(&"move_right")
	await _wait(0.4)
	arena.player.surface_override = &""


## 從高處落地。surface、height（像素，預設 150）。
func act_land(params: Dictionary) -> void:
	arena.player.surface_override = StringName(_text(params, "surface"))
	arena.player.global_position.y -= float(params.get("height", 150.0))
	arena.player.velocity = Vector2.ZERO
	if not await _wait_until(func() -> bool: return arena.player.is_on_floor(), 3.0):
		return
	await _wait(TAIL_TIME)
	arena.player.surface_override = &""


## 跳躍（落地一併發聲）。surface（可選）。
func act_jump(params: Dictionary) -> void:
	if params.has("surface"):
		arena.player.surface_override = StringName(_text(params, "surface"))
	await arena.tap(&"jump")
	if not await _wait(1.2):
		return
	arena.player.surface_override = &""


## 衝刺：邊走邊按衝刺。
func act_dash(_params: Dictionary) -> void:
	arena.hold(&"move_right")
	if not await _wait(0.3):
		return
	await arena.tap(&"dash")
	if not await _wait(0.8):
		return
	arena.release(&"move_right")
	await _wait(TAIL_TIME)


# ---------------------------------------------------------------------------
# 機關與場景互動
# ---------------------------------------------------------------------------

## 會晃的擺設被穿過（BG-125）：每件擺設放在玩家前方，玩家走過去一次、回到起點衝過去一次，聽輕重兩種碰觸聲。
## props（擺設 id 陣列；scene_props 底下的用「資料夾__名稱」，通用擺設直接寫名稱）。
func act_brush(params: Dictionary) -> void:
	for id: Variant in params.get("props", []):
		for dash: bool in [false, true]:
			arena.place_player()
			var data := PropLibrary.find_in(StringName(str(id)), _prop_dirs(str(id)))
			if data == null:
				_fail("找不到擺設 %s" % id)
				return
			var prop := PropNode.new()
			prop.setup(data, Vector2(arena.player.global_position.x + 3.0 * LabArena.TILE, LabArena.FLOOR_Y - data.size.y))
			arena.level._entities.add_child(arena.adopt(prop))
			if not await _wait(0.3):
				return
			arena.hold(&"move_right")
			if dash:
				await arena.tap(&"dash")
			if not await _wait(1.2 if not dash else 0.7):
				return
			arena.release(&"move_right")
			if not await _wait(0.8):
				return
			prop.queue_free()
	await _wait(TAIL_TIME)


## 打得到的擺設（NE-628）：每件擺設放在玩家前方，挨 hits 下（預設 1），聽打中與打破以後的聲音。props 同 act_brush。
func act_strike_prop(params: Dictionary) -> void:
	for id: Variant in params.get("props", []):
		arena.place_player()
		var data := PropLibrary.find_in(StringName(str(id)), _prop_dirs(str(id)))
		if data == null:
			_fail("找不到擺設 %s" % id)
			return
		var prop := PropNode.new()
		# 吊著的擺設掛高一點，掉下來才有落地聲。
		var lift := 48.0 if data.impacts.has("hang") else 0.0
		prop.setup(data, Vector2(arena.player.global_position.x + 3.0 * LabArena.TILE, LabArena.FLOOR_Y - data.size.y - lift))
		arena.level._entities.add_child(arena.adopt(prop))
		PropImpact.attach(prop)
		if not await _wait(0.4):
			return
		for i in int(params.get("hits", 1)):
			PropImpact.swept(arena.level.get_world_2d().direct_space_state, prop.to_global(data.size * 0.5), data.size, Vector2.RIGHT)
			if not await _wait(0.5):
				return
		if not await _wait(3.0):
			return
		prop.queue_free()
	await _wait(TAIL_TIME)


## 輸送帶（NE-620）：站在旁邊聽它跑，打一下馬達讓它反轉，再聽一段。
func act_conveyor(_params: Dictionary) -> void:
	var belt := arena.spawn_prop("res://data/props/conveyor.tres", 2.0) as Conveyor
	if belt == null:
		_fail("找不到輸送帶")
		return
	for i in 2:
		if not await _wait(2.5):
			return
		belt.reverse()
	await _wait(2.5)
	arena.release_all()


static func _prop_dirs(id: String) -> PackedStringArray:
	var pack := id.get_slice("__", 0) if id.contains("__") else ""
	return PackedStringArray(["res://data/environment/scene_props/" + pack] if not pack.is_empty() else [PropLibrary.DEFAULT_DIR])


## 玩家撥開關，同頻道的閘門打開再放下。switch、gate（data/props 的檔名，預設 switch_a、gate_a）。
func act_mechanism(params: Dictionary) -> void:
	var gate := arena.spawn_prop("res://data/props/%s.tres" % _text(params, "gate", "gate_a"), 4.0)
	var switch := arena.spawn_prop("res://data/props/%s.tres" % _text(params, "switch", "switch_a"), 0.0)
	if gate == null or switch == null:
		_fail("找不到開關或閘門")
		return
	if not await _wait(0.6):
		return
	for i in 2:
		await arena.tap(&"interact")
		if not await _wait(1.6):
			return
	await _wait(TAIL_TIME)


## 玩家撥電力開關：斷電（區域熄燈）再復電。
func act_power(_params: Dictionary) -> void:
	var switch := arena.spawn_prop("res://data/props/power_switch.tres", 0.0)
	if switch == null:
		_fail("找不到電力開關")
		return
	if not await _wait(0.6):
		return
	for i in 2:
		await arena.tap(&"interact")
		if not await _wait(1.8):
			return
	await _wait(TAIL_TIME)


## 義體能力。ability（data/abilities 的檔名：emp_pulse、overclock）；ready 為 true 時只看「能力就緒」（電量剛好補滿的提示音）。
func act_cyber(params: Dictionary) -> void:
	var path := "res://data/abilities/%s.tres" % _text(params, "ability", "emp_pulse")
	var ability := load(path) as CyberAbilityData if ResourceLoader.exists(path) else null
	if ability == null:
		_fail("找不到義體能力：%s" % path)
		return
	var cyber := arena.player.cyber
	cyber.debug_set_ability(ability)
	if bool(params.get("ready", false)):
		cyber.charge = ability.charge_cost - 1.0
		if not await _wait_until(func() -> bool: return cyber.is_ready(), 3.0):
			return
		await _wait(TAIL_TIME)
		return
	arena.spawn_enemy("grunt", 3.0)
	arena.spawn_enemy("drone", 5.0, 40.0)
	cyber.charge = ability.charge_cost + 10.0
	if not await _wait(0.4):
		return
	cyber.try_activate()
	await _wait(TAIL_TIME + 1.2)


## 撿道具：走過去撿。kind 目前只有 health（回復裝甲，撿之前先讓玩家少一點血）。
func act_pickup(_params: Dictionary) -> void:
	arena.enemy_bullet_hits_player(1)
	var pickup := HealthPickup.new()
	pickup.position = Vector2(arena.player.global_position.x + 3.0 * LabArena.TILE, LabArena.FLOOR_Y)
	arena.level._entities.add_child(pickup)
	arena.adopt(pickup)
	if not await _wait(0.3):
		return
	arena.hold(&"move_right")
	if not await _wait(1.6):
		return
	arena.release(&"move_right")
	await _wait(TAIL_TIME)


## 電話亭。mode：call（整段撥號備份：拿起話筒、三聲撥號音、話筒裡的錄音、掛上）、rebirth（死後從這個亭子醒來的來電鈴聲）。
func act_phone(params: Dictionary) -> void:
	var booth := _place_booth()
	if not await _wait(0.4):
		return
	if not booth.start_call(arena.player):
		_fail("玩家無法開始撥號")
		return
	if not await _wait_until(func() -> bool: return not booth.is_calling(), 6.0):
		return
	await _wait(0.6)
	if _text(params, "mode", "call") == "rebirth":
		booth.queue_free()
		await arena.get_tree().process_frame
		_place_booth()
		if not await _wait(2.4):
			return
	await _wait(TAIL_TIME)


func _place_booth() -> Checkpoint:
	var booth := Checkpoint.new()
	booth.position = Vector2(arena.player.global_position.x + 1.4 * LabArena.TILE, LabArena.FLOOR_Y)
	arena.level._entities.add_child(booth)
	arena.adopt(booth)
	return booth


## 雨夜閃電與雷聲：過場動畫的閃電效果（疊在舞台畫面上）。雷聲依距離延遲（BG-102：過場預設 1 公里，約 3 秒），
## 所以等到雷聲響過才結束。
func act_lightning(_params: Dictionary) -> void:
	var cutscene := CutscenePlayer.new()
	arena.add_child(cutscene)
	var thunder := LightningBolt.SECONDS_PER_KM * CutscenePlayer.LIGHTNING_KM + 0.6
	cutscene.play(&"lab_lightning", {"overlay": true, "steps": [{"do": "fx", "kind": "lightning", "time": 0.6}, {"do": "wait", "time": thunder}, {"do": "end"}]})
	var token := _token
	await cutscene.finished
	cutscene.queue_free()
	UiKit.set_cursor_visible(true)
	if token != _token:
		return
	await _wait(TAIL_TIME)


# ---------------------------------------------------------------------------
# 介面
# ---------------------------------------------------------------------------

## 暫停選單：開啟、游標移動、按下按鈕、關閉。
func act_menu(_params: Dictionary) -> void:
	var menu: PauseMenu = arena.level._pause_menu
	menu.open()
	if not await _wait(0.8):
		menu.close()
		return
	var buttons: Array[Button] = []
	for child in menu._menu_panel.body.get_children():
		if child is Button:
			buttons.append(child)
	for i in mini(3, buttons.size()):
		buttons[i].grab_focus()
		if not await _wait(0.5):
			menu.close()
			return
	buttons[0].grab_focus()
	buttons[0].pressed.emit()
	await _wait(TAIL_TIME)
	if menu._root.visible:
		menu.close()
	UiKit.set_cursor_visible(true)


## 整個畫面：主選單或結算畫面（各自的曲子一起響起）。screen：menu、victory。
func act_screen(params: Dictionary) -> void:
	arena.audio_on = true
	var screen: Control = MainMenu.new() if _text(params, "screen", "menu") == "menu" else VictoryScreen.new()
	arena.add_child(screen)
	await _wait(float(params.get("seconds", 5.0)))
	screen.queue_free()
	UiKit.set_cursor_visible(true)


# ---------------------------------------------------------------------------
# 環境音與背景音樂
# ---------------------------------------------------------------------------

## 雨聲與遮蔽（BG-106）：在雨裡依序站在露天、傘下、室內、再回到露天，每段 seconds 秒，最後一聲遠雷、一聲近雷。
## rain（雨勢 0～1，預設 0.95 暴雨：大雨層疊在中雨上）、wind（風）、seconds（每段幾秒，預設 4）。
## 試聽：傘下雨聲略悶並多一層打在傘面的聲音；室內只剩低頻並聽得到屋頂上的雨，旁邊的窗上有清楚的雨打玻璃聲（BG-108）；遠雷低沉、近雷先爆裂。
func act_weather(params: Dictionary) -> void:
	await arena.build(StringName(_text(params, "zone", "rooftop")), true)
	var level := arena.level
	var rain := level._rain if level != null else null
	if rain == null and level != null:
		rain = RainLayer.new()
		rain.tile_size = level._layout.tile_size
		rain.surface_heights = level._layout.surface_heights
		level._world.add_child(rain)
	if rain == null:
		return
	rain.rain = clampf(float(params.get("rain", 0.95)), 0.0, 1.0)
	rain.swing = 0.0
	rain.wind = float(params.get("wind", 0.3))
	rain.enable_audio()
	var seconds := float(params.get("seconds", 4.0))
	if not await _wait(seconds):
		return
	var umbrella := RainShelter.new()
	umbrella.width = 36.0
	umbrella.drip_mode = RainShelter.DripMode.RIM
	umbrella.position = Vector2(0.0, -62.0)
	arena.player.add_child(umbrella)
	var held := await _wait(seconds)
	umbrella.queue_free()
	if not held:
		return
	var column := clampi(int(arena.player.global_position.x / rain.tile_size), 0, rain.surface_heights.size() - 1)
	var ground := rain.surface_heights[column]
	rain.surface_heights[column] = arena.player.global_position.y - 120.0
	# 室內靠窗（BG-108）：主角旁邊一扇從室內往外看的窗，多一層雨打在玻璃上的聲音。
	var pane := WindowRain.new()
	pane.size = Vector2(40.0, 36.0)
	pane.position = Vector2(-20.0, -100.0)
	arena.player.add_child(pane)
	var indoors := await _wait(seconds)
	pane.queue_free()
	rain.surface_heights[column] = ground
	if not indoors or not await _wait(seconds * 0.5):
		return
	Sfx.play(&"thunder_far", 0.0, 0.04)
	if not await _wait(seconds):
		return
	Sfx.play(&"thunder_near", LightingController.NEAR_THUNDER_DB, 0.04)
	await _wait(seconds)


## 在某個光影區段的場地裡待一段時間，環境音與背景音樂像進遊戲一樣自己響。
## zone（光影設定 id）、seconds（預設 6）、state：calm（平靜）、combat（附近有警戒的敵人）、boss（頭目戰開始）、
## safe（站在電話亭旁）、death（玩家倒下的短曲）。
func act_zone(params: Dictionary) -> void:
	await arena.build(StringName(_text(params, "zone", "neutral")), true)
	if not await _wait(1.0):
		return
	if params.has("level"):
		Music.enter_level(StringName(_text(params, "level", "")))
	match _text(params, "state", "calm"):
		"combat":
			var rival: Enemy = null
			for i in 1 if params.has("enemy") else 3:
				rival = arena.spawn_enemy(_text(params, "enemy", "grunt"), 5.0 + float(i) * 1.5)
			if int(params.get("phase", 1)) > 1:
				if not await _wait(3.0):
					return
				rival.health.current = rival.health.max_health / 2
		"boss":
			EventBus.boss_started.emit("實驗室頭目", 100)
			for i in int(params.get("phase", 1)) - 1:
				if not await _wait(3.0):
					return
				Feel.play(Music.PHASE_EVENT)
		"safe":
			_place_booth()
		"death":
			arena.player.health.setup(3, 0.0)
			arena.enemy_bullet_hits_player(99)
	await _wait(float(params.get("seconds", 6.0)))
