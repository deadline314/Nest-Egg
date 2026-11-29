class_name CombatTalkScenario
extends ScenarioBase
## 戰鬥中不能開始人物對話（NE-432）：第二章市集入口的巡查員。連拍：平常的交談提示 → 敵人發現主角後提示換成說明 →
## 按互動鍵被拒絕（提示轉紅輕晃）→ 打倒敵人後提示恢復 → 按互動鍵開始對話。任一步不對就記錯誤。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=combat_talk

const LEVEL := "res://data/levels/ch2_market_gate.tres"
const NPC_ID := &"ch2_patroller"


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	level._next_story_trigger = level._layout.story_triggers.size()
	var npc: NpcActor
	for actor in level.npc_sources:
		if actor.data.id == NPC_ID:
			npc = actor
	if npc == null:
		failures += 1
		push_error("[CombatTalkScenario] %s 裡沒有人物 %s" % [LEVEL, NPC_ID])
		await finish()
		return
	var camera := get_viewport().get_camera_2d() as LevelCamera
	var framed := camera != null and camera.acquire_presentation_focus(self, npc.global_position + Vector2(40.0, -50.0))
	await wait(TITLE_CARD_TIME + 0.3)
	player.global_position = npc.global_position + Vector2(-22.0, -2.0)
	player.velocity = Vector2.ZERO
	await wait(1.0)
	capture("NE-432-talk-0-calm")
	var threat := level._create_enemy(load("res://data/enemies/grunt.tres") as EnemyData)
	threat.position = player.position + Vector2(110.0, -4.0)
	level._entities.add_child(threat)
	threat.raise_alert(player.global_position, 30.0)
	await wait(1.0)
	_stand_by(npc)
	await settle(2)
	capture("NE-432-talk-1-combat")
	Input.action_press(&"interact")
	await settle(2)
	Input.action_release(&"interact")
	await settle(1)
	# 拒絕的回饋只有 0.4 秒：按下後一兩格就拍。
	capture("NE-432-talk-2-refused")
	await wait(0.4)
	var blocked_ok := npc.talk_count == 0 and not get_tree().paused and not Story.is_cinematic_active()
	var lethal := DamageInfo.create(9999, Combat.Team.PLAYER, &"scenario")
	lethal.ignore_invulnerability = true
	threat.health.take_damage(lethal)
	await wait(1.2)
	_stand_by(npc)
	await wait(0.6)
	capture("NE-432-talk-3-recovered")
	Story.auto_skip = false
	Input.action_press(&"interact")
	await settle(3)
	Input.action_release(&"interact")
	await settle(20)
	var talk_ok := Story.is_cinematic_active() or get_tree().paused
	capture("NE-432-talk-4-talking")
	print("COMBAT_TALK blocked=%s talk_after=%s" % [blocked_ok, talk_ok])
	if not blocked_ok or not talk_ok:
		failures += 1
		push_error("[CombatTalkScenario] 戰鬥中不應開始對話、打倒敵人後應該能開始對話")
	Story.reset_active_presentation()
	Story.auto_skip = true
	if framed:
		camera.release_presentation_focus(self)
	await finish()


## 被打退或位移後放回人物旁邊，確保每一步都在交談範圍內。
func _stand_by(npc: NpcActor) -> void:
	player.global_position = npc.global_position + Vector2(-22.0, -2.0)
	player.velocity = Vector2.ZERO
