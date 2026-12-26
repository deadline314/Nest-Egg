class_name SlipLoopSuite
extends TestSuite
## 寫著「清」的單子（NE-614）：在櫃台上壓平才讀得到字；還、當、留各自改變一件事。

const SHOP := "res://data/levels/ch2_pawnshop.tres"
const MARKET := "res://data/levels/ch2_market.tres"
const ROOF := "res://data/levels/ch2_rooftop.tres"
const DOOR := "res://data/levels/ch2_ledger_front.tres"


func run() -> void:
	_test_data()
	await _test_paper()
	await _test_counter()
	await _test_return()
	await _test_lend()
	await _test_doorman()
	await _test_vig()
	GameState.start_new_run(GameState.difficulties[1])


func _spec() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SlipLoop.PATH))


func _open(path: String, choice := "") -> Level:
	GameState.start_new_run(GameState.difficulties[1])
	GameState.set_flag(&"ch2_brief_done", true)
	StoryItems.acquire(SlipLoop.ITEM, false)
	if choice != "":
		GameState.set_flag(SlipLoop.CHOICE, choice)
	var data := (load(path) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	return await spawn_level(data)


func _loop(level: Level) -> SlipLoop:
	return level.get_node_or_null("SlipLoop") as SlipLoop


func _test_data() -> void:
	var spec := _spec()
	check(SlipLoop.check(spec) == "", "the slip's data is complete")
	for text: Dictionary in (spec["prompts"] as Dictionary).values():
		check(text.has("zh") and text.has("en") and text.has("ja"), "every slip text has three languages")
	var broken := spec.duplicate(true)
	broken["weights"].pop_back()
	check(SlipLoop.check(broken).begins_with("weights"), "too few things to weigh it down is named")
	for id in SlipLoop.scene_ids() + PackedStringArray(SlipLoop.TOLD.keys() + SlipLoop.RECEIVERS.keys() + SlipLoop.SHOWN_TO.keys() + [SlipLoop.DOORMAN]):
		check(Story.has_scene(id), "the slip scene exists: %s" % id)
	# 帶著單子去問利息：付錢那一段照舊從他原本的分流進去，看過單子以後也回到分流。
	var vig := load("res://data/npcs/ch2_vig.tres") as NpcData
	var kept := func(scene: StringName) -> bool: return scene == &"ch2_t_slip_keep"
	var talk := func(flags: Array) -> StringName:
		return vig.talks[vig.pick_talk(0, kept, 0, func(flag: StringName) -> bool: return flag in flags)].scene
	check(talk.call([]) == &"ch2_dispatch_vig", "paying Interest still starts from his own conversation while the slip is in her pocket")
	check(talk.call([&"ch2_market_contact_done"]) == &"ch2_t_slip_vig", "once that is settled she shows him the slip")
	check(talk.call([&"ch2_market_contact_done", &"ch2_slip_vig_seen"]) == &"ch2_dispatch_vig", "and only once")


## 沒壓住的角會捲回來；四個角都壓住才是平的，壓在字上面就讀不到。
func _test_paper() -> void:
	var slip := CurlingSlip.new()
	runner.add_child(slip)
	var held: Array[Vector2] = []
	for corner in CurlingSlip.CORNERS:
		held.append(corner)
	for i in 4:
		check(slip.goal_of(i, []) > slip.goal_of(i, held), "corner %d stays down only while something is on it" % i)
	check(slip.goal_of(3, [held[2]]) >= slip.goal_of(3, []) - 0.01, "a weight on one corner does not hold the other one")
	slip.queue_free()
	await physics_frames(1)


func _test_counter() -> void:
	var level := await _open(SHOP)
	var loop := _loop(level)
	check(loop != null and loop._spot != null, "a slip nobody has read yet can still be looked at on the counter")
	level.player.global_position.x = (float(_spec()["stand"][0]) + float(_spec()["stand"][1])) * 0.5
	await physics_frames(20)
	check(loop._can_look(), "standing at the counter is enough")
	loop._on_decided(&"keep")
	check(SlipLoop.carried() and not loop._can_look(), "a kept slip goes with her and is not offered again")
	await end_level(level)


func _npc(id: StringName) -> NpcActor:
	for npc: NpcActor in runner.get_tree().get_nodes_in_group(NpcActor.GROUP):
		if npc.data.id == id:
			return npc
	return null


func _test_return() -> void:
	var level := await _open(MARKET, "return")
	var loop := _loop(level)
	var him := _npc(&"ch2_banyan")
	level.player.global_position = him.global_position + Vector2(-54.0, 0.0)
	level.player.facing = -1
	await physics_frames(30)
	loop._on_scene_started(SlipLoop.HANDED_BACK, &"dialogue")
	await physics_frames(4)
	check(is_instance_valid(loop._hands) and loop._hands._body.visible, "Rin holds the slip out while they talk")
	check(level.player.facing == 1, "and she faces him")
	loop._on_scene_finished(SlipLoop.HANDED_BACK)
	var loose := 0.0
	for i in 90:
		await physics_frames(1)
		var paper := loop._hands._body.global_position
		loose = maxf(loose, minf(paper.distance_to(loop._hands._rig().hand_contact_global(&"front")), paper.distance_to(him.palm(&"front"))))
	check(loose < 9.0, "the paper is always in one of the two hands (%.1f)" % loose)
	level.player.set_noncombat_room(false)
	check(level.player.is_noncombat_room(), "letting go of something does not draw the gun where she keeps it away")
	check(StoryItems.was_transferred(SlipLoop.ITEM) and GameState.has_flag(SlipLoop.RETURNED), "Banyan has his slip back")
	check(absf(loop._hands._body.global_position.x - him.global_position.x) < 14.0, "it ends up in his hand")
	check(not level.player.is_watching(), "then Rin has her hands back")
	await end_level(level)


func _test_lend() -> void:
	var level := await _open(ROOF, "sell")
	var loop := _loop(level)
	var before := Progression.credits
	loop._on_scene_finished(SlipLoop.LENT_OUT)
	check(GameState.has_flag(SlipLoop.LENT) and Progression.credits == before + int(_spec()["sell_credits"]), "Egret pays for the loan")
	loop._on_scene_finished(SlipLoop.LENT_OUT)
	check(Progression.credits == before + int(_spec()["sell_credits"]), "she pays only once")
	await end_level(level)


func _test_doorman() -> void:
	var level := await _open(DOOR, "keep")
	var loop := _loop(level)
	var man := level.place_enemy(load("res://data/enemies/ch2_escort.tres") as EnemyData, Vector2(36.5, 20))
	level.player.global_position.x = float(_spec()["door"]["at"])
	await physics_frames(20)
	check(loop._can_show(), "the slip can be shown to the men at the door")
	level.player.aim_dir = Vector2.RIGHT
	loop._show_at_door()
	await physics_frames(3)
	check(level.player.facing == -1 and absf(level.player.aim_dir.y) < 0.5, "she turns straight to him, not over her own head")
	check(not loop._can_show(), "it is shown once")
	await physics_frames(200)
	check(not level.player.is_noncombat_room() and not is_instance_valid(loop._hands), "she puts it away again")
	check(man.waves_through and StoryItems.holds(SlipLoop.ITEM), "they let her pass and she keeps the slip")
	level.player.global_position.x = man.global_position.x - 40.0
	await physics_frames(60)
	check(not man.is_engaged(), "the man beside the door leaves her alone")
	man.health.take_damage(DamageInfo.create(1, Combat.Team.PLAYER, &"test"))
	await physics_frames(60)
	check(man.is_engaged(), "hitting him ends the arrangement")
	await end_level(level)


## 拿給利息看：說話時單子舉在手上，說完收回去，東西還是她的。
func _test_vig() -> void:
	var level := await _open(MARKET, "keep")
	var loop := _loop(level)
	level.player.global_position.x = _npc(&"ch2_vig").global_position.x - 30.0
	loop._on_scene_started(&"ch2_t_slip_vig", &"animated")
	await physics_frames(40)
	check(is_instance_valid(loop._hands) and loop._hands.out_amount > 0.95 and loop._hands._body.visible, "the slip is in her hand while Interest looks at it")
	loop._on_scene_finished(&"ch2_t_slip_vig")
	await physics_frames(40)
	check(not is_instance_valid(loop._hands) and StoryItems.holds(SlipLoop.ITEM), "and she puts it away again")
	await end_level(level)
