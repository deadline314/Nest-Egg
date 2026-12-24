extends Node
## Explicit terminal segments, optional choices and finite source continuations.
## The general atomic_v1 capability remains absent.
const FlagSources := preload("res://game/story_flag_sources.gd")
const Sources := preload("res://game/story_result_sources.gd")
const Clinic := preload("res://game/story_result_clinic.gd")
const POLICY := Sources.TERMINAL
const CONTINUATION_POLICIES := Sources.CONTINUATION_POLICIES
const COMPLETION_POLICIES := [POLICY] + CONTINUATION_POLICIES
const Bundle := preload("res://core/story_install_bundle.gd")
const InputSeal := preload("res://game/story_result_input_seal.gd")
const Prompt := preload("res://ui/radio_save_prompt.gd")
const SEGMENTS := {
	"ch1_b_dinner_food": "res://data/levels/ch1_pawnshop.tres",
}
# A catalog operation cannot grant a transfer capability on its own.
const TRANSFERS := {
	&"ch1_t_handoff_accept": {"item": "ch1_data_disk", "destination": "ch1_handoff_cabinet"},
	&"ch4_t_lamp_bedside_record": {"item": "ch4_lamp_microphone", "destination": "ch4_lamp_bedside"},
}

var main: Node
var _id: StringName
var _request := 0
var _contract_revision := -1
var _lock := 0
var _prompt: Control
var _events: Array = []
var _changed: Array[String] = []
var _delta := 0
var _recovered_health: HealthComponent
var _health_gain := 0
var _publishing := false
var _user_skipped := false
var _recovery := false
var _reload_original := false
var _choice_retry: Callable
var _choice_target: StringName
var _continuation_target: StringName
var _continuation_context: Dictionary = {}


func choice_pending() -> bool:
	return _choice_target != &"" and _request != 0


## Finite source binding; no new capability can be enabled by arbitrary story data.
## Authored defaults use this gate too; a material default must await its save.
func choose(option: Dictionary, retry: Callable) -> Dictionary:
	if FlagSources.owns(String(Story._current_cinematic)):
		return main.get("_story_completion").refuse_choice()
	var gate := _catalog_gate(Story._current_cinematic, Story.current_presentation_request())
	if gate.get("unavailable_host",false): return {"handled":true,"accepted":false}
	if main.get("_active_run") and gate.get("state") == Sources.Catalog.REFUSED:
		Story.reset_active_presentation(&"leave")
		EventBus.toast_requested.emit(Prompt.copy("這段對話現在不能繼續，之前的進度還在。", "この会話は今は続けられません。前の進行状況は残っています。", "You can't continue this conversation right now. Your earlier progress is still there."))
		return {"handled":true,"accepted":false}
	if not Sources.owns_choice(String(Story._current_cinematic)):
		if choice_pending(): return {"handled": true, "accepted": false}
		var scene: Dictionary = Story._scenes.get(String(Story._current_cinematic), {})
		if Sources.owns_boundary(String(Story._current_cinematic)) or scene.get("completion_policy", "") in COMPLETION_POLICIES:
			push_warning("[StoryResultCompletion] marked segment contains an unregistered choice")
			Story.reset_active_presentation(&"leave")
			EventBus.toast_requested.emit(Prompt.copy("這段對話現在不能繼續，之前的進度還在。", "この会話は今は続けられません。前の進行状況は残っています。", "You can't continue this conversation right now. Your earlier progress is still there."))
			return {"handled": true, "accepted": false}
		return {}
	if not main.get("_active_run") or _publishing:
		return {"handled": true, "accepted": false}
	var id := Story._current_cinematic
	var request := Story.current_presentation_request()
	if _request != 0 and (_request != request or _id != id):
		return {"handled": true, "accepted": false}
	var contract := Sources.choice(String(id), option, Story._scenes, Story._scene_sources)
	if contract.is_empty():
		push_warning("[StoryResultCompletion] %s choice differs from its finite authored contract" % id)
		# An unavailable authored option must not strand a skipped player waiting
		# for a save retry that was never created. Restore its actual entry safely.
		Story.reset_active_presentation(&"leave")
		EventBus.toast_requested.emit(Prompt.copy("這段對話現在不能繼續，之前的進度還在。", "この会話は今は続けられません。前の進行状況は残っています。", "You can't continue this conversation right now. Your earlier progress is still there."))
		return {"handled": true, "accepted": false}
	if not StoryRules.eligible(contract["option"], GameState.has_flag, StoryItems.owns):
		return {"handled": true, "accepted": false}
	if contract.get("return", false):
		return {"handled": true, "accepted": not choice_pending()}
	var player: CutscenePlayer = Story._player if is_instance_valid(Story._player) else null
	if not _choice_control_valid(player, retry):
		return {"handled": true, "accepted": false}
	if main.has_method("_defer_world_operation") and main.call("_defer_world_operation", retry): return {"handled": true, "accepted": false}
	_id = id
	if _request == 0: _contract_revision = Sources.revision()
	_request = request
	_choice_target = StringName(contract["target"])
	_choice_retry = retry
	if _lock == 0:
		_lock = GameplayLock.acquire(self, Input.MOUSE_MODE_VISIBLE)
	var result := _prepare_and_commit(contract, _choice_target, true)
	if not result.get("committed", false) or result.get("recovery", false):
		_recovery = result.get("recovery", false)
		_reload_original = result.get("reload_original", false)
		push_warning("[StoryResultCompletion] %s choice: %s" % [id, str(result.get("error", "committed choice requires reload")).left(512)])
		_show_prompt()
		return {"handled": true, "accepted": false}
	var context := Story.current_presentation_context()
	Story._pending_next[id] = _choice_target
	_publishing = true
	main.call("_accept_story_choice", _choice_target, request, context)
	for flag: String in result["changed"]:
		GameState.flag_changed.emit(StringName(flag), GameState.get_flag(StringName(flag)))
	main.call("_accept_story_choice", _choice_target, request, context)
	finish()
	return {"handled": true, "accepted": true}


func _choice_control_valid(player: CutscenePlayer, retry: Callable) -> bool:
	if not retry.is_valid():
		return false
	if retry.get_object() == Story and retry.get_method() == &"_retry_auto_skip_choices":
		return Story.auto_skip
	if not is_instance_valid(player) or retry.get_object() != player or not player.is_running():
		return false
	if retry.get_method() == &"choose":
		return player.choice_active() and not player.skipping
	return retry.get_method() == &"_retry_skipped_choices" and player.skipped_defaults_pending()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Story.result_completion = self
	Story.presentation_reset.connect(_reset)


func _exit_tree() -> void:
	if Story.result_completion == self:
		Story.result_completion = null
	_clear()


func blocks_save() -> bool:
	return _request != 0 or _publishing


func publishing() -> bool:
	return _publishing


func complete(id: StringName, request: int) -> Dictionary:
	if FlagSources.owns(String(id)):
		return {} # Finite flag sources retain their original owner even with a wrong tag.
	if choice_pending() and id == _id and request == _request:
		return {"handled": true, "ready": false}
	var raw_scene: Variant = Story._scenes.get(String(id), {})
	var gate := _catalog_gate(id, request)
	if gate.get("unavailable_host",false): return {"handled":true,"ready":false}
	var refused: bool = gate.get("state") == Sources.Catalog.REFUSED
	var scene: Dictionary = raw_scene if raw_scene is Dictionary else {}
	if not refused and not Sources.owns_boundary(String(id)) and scene.get("completion_policy", "") not in COMPLETION_POLICIES:
		return {}
	# Standalone tools retain legacy presentation; a real Main cannot fall through.
	if not main.get("_active_run"):
		return {"handled": true, "ready": false}
	if main.has_method("_defer_world_story") and main.call("_defer_world_story", id, request): return {"handled": true, "ready": false}
	if _publishing or (_request != 0 and (_request != request or _id != id)):
		return {"handled": true, "ready": false}
	if _request == 0:
		_contract_revision = Sources.revision()
		var player: CutscenePlayer = Story._player if is_instance_valid(Story._player) else null
		_user_skipped = player != null and player.scene_id == id and player.user_skipped
	_id = id
	_request = request
	if _lock == 0:
		_lock = GameplayLock.acquire(self, Input.MOUSE_MODE_VISIBLE)
	var continuation := Sources.continuation(String(id), Story._scenes, Story._scene_sources) if scene.get("completion_policy") in CONTINUATION_POLICIES else &""
	var closes_here := _clinic_closes_here()
	if closes_here:
		continuation = &""
	var result: Dictionary
	if refused:
		result = {"error":str(gate.get("error","catalog refused")),"reload_original":true}
	elif Sources.owns_boundary(String(id)) and Sources.boundary(String(id), Story._scenes, Story._scene_sources).is_empty():
		result = {"error": "results differ from the finite authored boundary", "reload_original": true}
	elif scene.get("completion_policy") in CONTINUATION_POLICIES and continuation == &"" and not closes_here:
		result = {"error": "continuation differs from its finite authored contract", "reload_original": true}
	else:
		result = _prepare_and_commit(scene, continuation)
	var source_completed := true
	# A semantic refusal can lead to its authored options, but that new position
	# must be durable too. Never treat an IO failure as insufficient credits.
	if not result.get("committed", false) and result.get("status") == "insufficient_credits":
		var fallback := Sources.failure(String(id), "insufficient_credits", Story._scenes, Story._scene_sources)
		if fallback != &"":
			source_completed = false
			continuation = fallback
			result = _prepare_and_commit({"when": scene.get("when", {}), "results": []}, fallback, true)
	if not result.get("committed", false) or result.get("recovery", false):
		_recovery = result.get("recovery", false)
		_reload_original = result.get("reload_original", false)
		push_warning("[StoryResultCompletion] %s: %s" % [id, str(result.get("error", "committed result requires reload")).left(512)])
		_show_prompt()
		return {"handled": true, "ready": false}
	_events = result["events"]
	_changed.assign(result["changed"])
	_delta = result["delta"]
	_recovered_health = result["recovered_health"]
	_health_gain = result["health_gain"]
	_continuation_target = continuation
	_continuation_context = Story.presentation_context_for_request(id, request) if continuation != &"" else {}
	_publishing = true
	if continuation != &"":
		# Accepted results own an unread next segment even when the preceding
		# player was skipped; do not let its legacy then-skip settle the NPC.
		Story._pending_next[id] = continuation
		main.call("_accept_story_choice", continuation, request, _continuation_context)
	elif Story._current_cinematic == id:
		main.call("_clear_cinematic")
	return {"handled": true, "ready": true, "terminal_batch": true, "next_scene": continuation,
		"source_completed": source_completed}


func _clinic_closes_here() -> bool:
	return String(_id) in [Clinic.ROOT,Clinic.LOOK] and (_user_skipped or (_id == StringName(Clinic.ROOT) and StoryItems.owns(&"ch1_grey_cloth")))


func _prepare_and_commit(scene: Dictionary, continuation: StringName = &"", choice := false) -> Dictionary:
	if _contract_revision != Sources.revision():
		return {"error":"NPC contract revision changed; old request must not commit","reload_original":true}
	var problem := Story.outcomes.result_contract_problem(_id, scene)
	if not problem.is_empty():
		return {"error": problem}
	var level := _live_level()
	if level == null or not level.is_initialized() or level.data.resource_path != main.get("_level_path") or not level.data.persistent_world or main.call("_route_pending"):
		return {"error": "terminal results require the current persistent Main Level"}
	if Story._scene_sources.get(String(_id)) != Sources.authored_source(String(_id)):
		return {"error": "terminal producer is not bound to this segment and current authored Level"}
	var npc := {}
	var death := {}
	var reads: InputSeal.Reads
	var source_read := Callable()
	if Sources.supports_bounded_result_source(String(_id)):
		reads = InputSeal.Reads.new()
		source_read = reads.include
		if not Sources.include_route_sources(String(_id), source_read):
			return {"error": "terminal catalog dependency scope is unavailable", "reload_original": true}
	if Clinic.owns(String(_id)):
		death = level.death_presentation_source(_id,_request)
		if not Clinic.owns_source(death):
			return {"error":"first clinic requires its actual current death episode and request"}
	elif not Sources.npc_source(String(_id)).is_empty():
		npc = _npc_source(level, source_read)
		if reads != null and not reads.problem.is_empty():
			return {"error": reads.problem, "reload_original": true}
		if npc.is_empty():
			return {"error": "terminal NPC result requires its actual current authored interaction", "reload_original": true}
	elif SEGMENTS.get(String(_id), "") != level.data.resource_path:
		return {"error": "terminal producer is not bound to this authored Level"}
	if (not choice and str(scene.get("then", "")) != String(continuation) and not (continuation == &"" and _clinic_closes_here())) or Story.offers_choice(scene) or Story._pending_next.has(_id) or scene.has("transfer_items") or not (Story._pending_transfers.get(_id, []) as Array).is_empty():
		return {"error": "result boundary cannot own this choice, continuation or pending transfer"}
	var passive: Array = Story._passive_requests.get(_id, [])
	if not (Story._current_cinematic == _id and Story.current_presentation_request() == _request) and (passive.is_empty() or int(passive[0]) != _request):
		return {"error": "stale terminal request"}
	for item: StoryItemData in StoryItems.catalog():
		if item.trigger == StoryItemData.Trigger.SCENE_FINISHED and item.trigger_scene == _id:
			return {"error": "terminal result has a duplicate automatic item producer"}
	var context := Story.presentation_context_for_request(_id, _request) if continuation != &"" else {}
	var candidate := RunSnapshot.capture(main.get("_level_path"), level.run_snapshot(), String(continuation), main.get("_chapter_complete"), context)
	var definitions := MapLayoutMigration.Definitions.new()
	var original := RunSnapshot.prepare(candidate, level.data, level._layout, definitions)
	if original.has("error"):
		return original
	# Match the writer's JSON precision and validate the decoded baseline again.
	var encoded_original := RunSaveCodec.round_trip(original["data"])
	if encoded_original.has("error"):
		return encoded_original
	var prepared_path: String = encoded_original["data"]["level"]
	var shared_definitions: MapLayoutMigration.Definitions
	if prepared_path == candidate["level"] and prepared_path == level.data.resource_path \
			and is_same(RunSaveCodec.resource(prepared_path, "level", "res://data/levels/"), level.data):
		shared_definitions = definitions
	# Validate encounter identities against the independently authored layout.
	original = RunSnapshot.prepare(encoded_original["data"], null, null, shared_definitions)
	if original.has("error"):
		return original
	if not npc.is_empty() or not death.is_empty():
		# Detach the raw capture from the live area, retaining actual owner facts.
		# Copying the normalized original could silently introduce read-time repairs.
		candidate = candidate.duplicate(true)
	var source := Bundle._capture_source() if reads == null else Bundle.capture_terminal_result_source()
	if source.has("error"):
		return source
	var seal: Bundle.SourceSeal = source["data"]
	var authored: InputSeal
	if reads != null:
		var captured := InputSeal.capture(reads)
		if captured.has("error"):
			return captured
		authored = captured["data"]
	var planned := _plan(scene, candidate, continuation, choice)
	if not planned.get("valid", false):
		return {"error": planned.get("error", "invalid result plan"), "status": planned.get("status", "")}
	var next: Dictionary = planned["next"]
	if choice:
		# A choice/fallback position never publishes the producer's events.
		planned["events"] = []
	candidate["story"]["flags"] = next["flags"]
	candidate["story"]["items"] = next["items"]
	candidate["story"]["seen"] = next["completed"]
	candidate["progression"]["credits"] = next["credits"]
	candidate["progression"]["story_transactions"] = next["ledger"]
	var expected_state: Dictionary = original["data"]["state"].duplicate(true)
	var expected_runtime: Dictionary = original["data"]["runtime"].duplicate(true)
	var health: HealthComponent
	var health_before := 0
	var health_gain := 0
	if not level.data.story_health_rewards.is_empty() and is_instance_valid(level.player):
		var amount := 0
		for event: Dictionary in planned["events"]:
			if event["kind"] == "transaction_committed":
				amount += level.data.story_health_reward(StringName(event["id"]))
		health = level.player.health
		health_before = health.current
		health_gain = health.preview_heal(amount)
		if health_gain > 0:
			candidate["runtime"]["health"] = health_before + health_gain
			expected_runtime["health"] = health_before + health_gain
	if not npc.is_empty() and continuation == &"":
		var key: String = npc["key"]
		var area: String = String(level.data.id)
		var worlds: Array = [candidate["runtime"]["world"], candidate["runtime"]["area"]["world"], candidate["state"]["area_states"][area]["world"], expected_runtime["world"], expected_runtime["area"]["world"], expected_state["area_states"][area]["world"]]
		for world: Dictionary in worlds:
			if JSON.parse_string(JSON.stringify(world.get(key))) != JSON.parse_string(JSON.stringify(npc["prepared"]["before"])):
				return {"error": "terminal NPC requires matching original world state"}
		for world: Dictionary in worlds:
			world[key] = npc["prepared"]["after"].duplicate(true)
	var store: RunSaveStore = main.get("_run_store")
	if store.overwrite_authorized:
		# Establish OLD facts only, using the existing new-run authorization.
		var baseline := main.get("_cinematic_entry") as Dictionary
		if baseline.is_empty():
			baseline = RunSnapshot.capture(main.get("_level_path"), level.run_snapshot())
		if not store.write(baseline):
			return {"error": "initial save: " + "; ".join(store.issues)}
	var prepared := store.prepare_existing_write(candidate, level)
	if prepared.has("error"):
		return prepared
	var write: RunSaveStore.PreparedExistingWrite = prepared["data"]
	var normalized := write.snapshot()
	# A validator may repair legacy saves. Do not install or bill a repaired batch.
	for pair: Array in [[normalized["story"], candidate["story"]], [normalized["progression"], candidate["progression"]], [normalized["state"], expected_state], [normalized["runtime"], expected_runtime], [normalized["navigation"], original["data"]["navigation"]]]:
		if JSON.parse_string(JSON.stringify(pair[0])) != JSON.parse_string(JSON.stringify(pair[1])):
			return {"error": "terminal results need a whole-run repair before retry", "reload_original": true}
	var game := GameState.prepare_install(normalized["state"], next["flags"], "", false)
	var money := Progression.prepare_install(normalized["progression"])
	var items := StoryItems.prepare_install(next["items"])
	var story := Story.prepare_install(next["completed"], false)
	for owner: Dictionary in [game, money, items, story]:
		if owner.has("error"):
			return owner
	var changed: Array[String] = []
	for flag: String in game["data"].flags:
		if GameState.get_flag(StringName(flag)) != game["data"].flags[flag]:
			changed.append(flag)
	if not _sources_match(seal, authored, level, npc, death):
		return {"error": "live source changed before durable terminal write"}
	if health_gain > 0 and (not is_instance_valid(health) or health.current != health_before or health.preview_heal(health_gain) != health_gain):
		return {"error": "live player health changed before durable terminal write"}
	var delta: int = next["credits"] - Progression.credits
	var outcome := store.commit_existing_write(write)
	if not outcome.committed:
		return {"error": "; ".join(outcome.issues), "reload_original": outcome.requires_recovery}
	if outcome.requires_recovery or not _sources_match(seal, authored, level, npc, death):
		return {"committed": true, "recovery": true}
	if health_gain > 0 and (not is_instance_valid(health) or health.current != health_before or health.preview_heal(health_gain) != health_gain):
		return {"committed": true, "recovery": true}
	# No callbacks, loading, validation, saves or world replacement in this section.
	if health_gain > 0:
		health.current = health_before + health_gain
	Progression._install_prepared(money["data"])
	StoryItems._install_prepared(items["data"])
	GameState._install_prepared_flags(game["data"])
	Story._install_prepared(story["data"])
	if not npc.is_empty() and continuation == &"":
		(npc["actor"] as NpcActor).install_story_completion(npc["prepared"])
		level._area["world"][npc["key"]] = npc["prepared"]["after"].duplicate(true)
	return {"committed": true, "events": planned["events"], "changed": changed, "delta": delta,
		"recovered_health": health, "health_gain": health_gain}


func _sources_match(seal: Bundle.SourceSeal, authored: InputSeal, level: Level, npc: Dictionary, death: Dictionary) -> bool:
	if not seal.matches() or (authored != null and not authored.matches()):
		return false
	return _source_unchanged(level, npc, death, authored != null)


func _source_unchanged(level: Level, npc: Dictionary, death: Dictionary, scoped: bool) -> bool:
	if _contract_revision != Sources.revision() or not is_instance_valid(level) or _live_level() != level: return false
	if not _npc_unchanged(level, npc, scoped):
		return false
	if death.is_empty():
		return true
	if not is_instance_valid(level) or level.is_queued_for_deletion() or not level.is_inside_tree() or main.get("_screen") != level:
		return false
	var current := level.death_presentation_source(_id,_request)
	return Clinic.valid(Story._scenes,Story._scene_sources) and Clinic.owns_source(current) and current == death


## A Variant can retain a previously-freed Object. Check its tag and lifetime
## before any `is Level`/cast, including a host retired by a same-turn callback.
func _live_level() -> Level:
	var raw: Variant = main.get("_screen")
	if typeof(raw) != TYPE_OBJECT or not is_instance_valid(raw) or not raw is Level: return null
	return null if raw.is_queued_for_deletion() else raw as Level


func _catalog_gate(id: StringName, request: int) -> Dictionary:
	var level := _live_level()
	if level == null:
		var raw: Variant = main.get("_screen")
		if typeof(raw) == TYPE_OBJECT:
			if not is_instance_valid(raw) or raw is Level:
				return {"state":Sources.Catalog.REFUSED,"unavailable_host":true,"error":"Main Level was released or is leaving"}
		elif raw != null:
			return {"state":Sources.Catalog.REFUSED,"unavailable_host":true,"error":"Main screen has an invalid type"}
	return Sources._route(String(id),Story._scenes,Story._scene_sources,_npc_origin(level,id,request))


## Scope evidence only. Reward-free prepare remains a separate formal-write
## admission; failure there must never downgrade a genuine NPC to legacy.
func _npc_origin(level: Level, id: StringName, request: int, source_read := Callable()) -> Dictionary:
	var context := Story.presentation_context_for_request(id,request)
	var framing: String = context.get("framing_source","")
	if framing not in ["person","object"]: return {"kind":"none"}
	var invalid := {"kind":"invalid","error":"claimed NPC request has no actual original actor/spawn/talk"}
	if not is_instance_valid(level) or level.is_queued_for_deletion() or not level.is_initialized() or level.died or not is_instance_valid(level.data) or level.data.resource_path != main.get("_level_path") or request <= 0: return invalid
	var player: Variant = level.player
	var entities: Variant = level._entities
	if typeof(player) != TYPE_OBJECT or not is_instance_valid(player) or player.is_queued_for_deletion() or player.is_dead() or typeof(entities) != TYPE_OBJECT or not is_instance_valid(entities) or entities.is_queued_for_deletion(): return invalid
	var passive: Array = Story._passive_requests.get(id,[])
	if not (Story._current_cinematic == id and Story.current_presentation_request() == request) and (passive.is_empty() or int(passive[0]) != request): return invalid
	var raw: Variant = context.get("talk_index")
	if not (raw is int or raw is float) or not is_finite(float(raw)) or raw < 0 or floorf(float(raw)) != raw: return invalid
	var index := int(raw)
	for node: Node in entities.get_children():
		if not is_instance_valid(node): continue
		var actor := node as NpcActor
		if actor == null or not level.npc_sources.has(actor) or actor.is_queued_for_deletion() or not actor.is_inside_tree() or not is_instance_valid(actor.data) or actor.state_key() != context.get("source_id") or not actor.is_present() or not actor.get("_talking") or actor.get("_presentation_index") != index or index >= actor.data.talks.size(): continue
		if framing != ("person" if actor.data.kind == NpcData.Kind.PERSON else "object") or not Story.is_npc_presentation(actor.data, index, id, source_read): continue
		for spawn: Dictionary in level._layout.spawns:
			if spawn["resource"] == actor.data and spawn["cell"] == actor.cell:
				return {"kind":"npc","actor":actor,"index":index,"metadata":{"npc":actor.data.resource_path,"index":index,"entry":String(actor.data.talks[index].scene),"talk":_talk_descriptor(actor.data.talks[index])}}
	return invalid


static func _talk_descriptor(talk: NpcTalk) -> Dictionary:
	return {"scene":String(talk.scene),"min_talks":talk.min_talks,"min_deaths":talk.min_deaths,"after_scene":String(talk.after_scene),"requires_flag":String(talk.requires_flag),"unless_flag":String(talk.unless_flag),"requires_item":String(talk.requires_item),"requires_held_item":String(talk.requires_held_item),"unless_held_item":String(talk.unless_held_item),"requires_transferred_item":String(talk.requires_transferred_item),"once":talk.once,"credits":talk.credits,"consumable":talk.consumable.resource_path if talk.consumable else "","story_item":talk.story_item.resource_path if talk.story_item else ""}


func _npc_source(level: Level, source_read := Callable()) -> Dictionary:
	var source: Dictionary = Sources.npc_source(String(_id))
	var allowed: Array = source.get("levels", [])
	if not allowed.has(level.data.resource_path): return {}
	var origin := _npc_origin(level, _id, _request, source_read)
	if origin.get("kind") != "npc": return {}
	var actor: NpcActor = origin["actor"]
	if actor.data.resource_path != source.get("npc",""): return {}
	var prepared := actor.prepare_story_completion(origin["index"])
	if prepared.is_empty():
		return {}
	var talk: NpcTalk = actor.data.talks[origin["index"]]
	var descriptor: Dictionary = origin["metadata"]
	descriptor["kind"] = actor.data.kind
	descriptor["talk_path"] = talk.resource_path
	descriptor["resume_scene"] = talk.resume_scene
	descriptor["reward_text"] = talk.reward_text
	return {"actor": actor, "key": actor.state_key(), "prepared": prepared, "descriptor": descriptor}


func _npc_unchanged(level: Level, expected: Dictionary, scoped: bool) -> bool:
	if expected.is_empty():
		return true
	if not is_instance_valid(level) or level.is_queued_for_deletion() or not level.is_inside_tree() or main.get("_screen") != level or not is_instance_valid(expected["actor"]):
		return false
	var current := _npc_source(level)
	return not current.is_empty() and current["actor"] == expected["actor"] and current["key"] == expected["key"] \
			and (not scoped or current["descriptor"] == expected["descriptor"]) \
			and var_to_bytes(current["prepared"]) == var_to_bytes(expected["prepared"])


func _plan(scene: Dictionary, candidate: Dictionary, continuation: StringName = &"", choice := false) -> Dictionary:
	# The planner needs the active contract and the registered IDs in this
	# run's completion history. Unplayed definitions have no effect here.
	var scenes := {}
	var history: Array = candidate["story"]["seen"]
	for entry: Variant in history:
		if (entry is String or entry is StringName) and Story._scenes.has(String(entry)):
			scenes[String(entry)] = null
	var operations: Array = scene.get("results", []).duplicate(true)
	var producers := {}
	var source: String = Story._scene_sources.get(String(_id), "")
	if source.is_empty() or not scene.get("set_flags", []).is_empty():
		return {"error": "terminal result needs its loaded source and explicit results"}
	for raw: Variant in operations:
		if not raw is Dictionary or not raw.get("kind") is String or not raw.get("id") is String:
			return {"error": "invalid unfiltered terminal operation"}
		var kind: String = raw["kind"]
		var entry := {"scene_id": String(_id), "source": source, "capability": "scene_completion"}
		if kind == "item_acquire":
			entry["capability"] = "scene_manual_item"
		elif kind == "item_transfer":
			var transfer: Dictionary = TRANSFERS.get(_id, {})
			if transfer.is_empty() or raw["id"] != transfer["item"] or raw.get("destination") != transfer["destination"]:
				return {"error": "item and destination must match a registered physical handoff"}
			entry["capability"] = "item_transfer"
			entry["destination"] = raw.get("destination", "")
		producers[kind + ":" + raw["id"]] = [entry]
	scenes[String(_id)] = {"once": true, "condition": Story.outcomes.bind_context_condition(scene.get("when", {})), "results": operations}
	var definitions := {}
	for item: StoryItemData in StoryItems.catalog():
		definitions[String(item.id)] = {"trigger": item.trigger}
	var transactions := {}
	for item: StoryTransactionData in ResourceCatalog.load_dir("res://data/story_transactions", StoryTransactionData, "TerminalStory"):
		if transactions.has(String(item.id)) or item.descriptor().has("error"):
			return {"error": "invalid or duplicate canonical transaction definition"}
		transactions[String(item.id)] = item.descriptor()
	var projection := {"flags": candidate["story"]["flags"], "items": candidate["story"]["items"], "credits": candidate["progression"]["credits"], "ledger": candidate["progression"]["story_transactions"], "area_states": candidate["state"]["area_states"], "completed": candidate["story"]["seen"]}
	var repeatable := Sources.repeatable(String(_id), Story._scenes, Story._scene_sources)
	if choice:
		var fallback_position := operations.is_empty() and Sources.failure(String(_id), "insufficient_credits", Story._scenes, Story._scene_sources) == continuation
		if not Sources.owns_choice(String(_id)) and not fallback_position:
			return {"valid": false, "error": "only registered choices or failure positions may repeat"}
	var previous_history: Array = projection["completed"]
	var previous_completion := previous_history.any(func(entry: Variant) -> bool: return String(entry) == String(_id))
	if previous_completion and (choice or repeatable or _proves_old_insufficient_completion(String(_id), projection, transactions)):
		projection["completed"] = previous_history.filter(func(entry: Variant) -> bool: return String(entry) != String(_id))
	var result := StoryResultPlan.plan(operations, projection, {"scene_id": String(_id), "replay": false, "scenes": scenes, "flag_defaults": GameState.flag_defaults, "item_definitions": definitions, "transaction_definitions": transactions, "producers": producers, "ledger_locked": Progression._story_transactions._locked})
	if not result.get("valid", false):
		return result
	var next: Dictionary = result["next"]
	if choice or (repeatable and previous_completion):
		# Position-only saves and repeatable replies preserve the original history.
		next["completed"] = previous_history.duplicate()
	var next_ledger := StoryConditionTree.verify_ledger({"ledger": next["ledger"]}, {"ledger_locked": Progression._story_transactions._locked, "transaction_definitions": transactions})
	if not next_ledger.get("valid", false):
		return {"valid": false, "error": next_ledger.get("error", "invalid proposed ledger")}
	var facts := func(kind: StringName, key: StringName) -> Variant:
		match kind:
			&"flag": return next["flags"].get(String(key), GameState.flag_defaults.get(String(key), false))
			&"held": return next["items"]["held"].has(key)
			&"receipt": return next["ledger"]["receipts"].has(String(key))
			&"account": return next_ledger["account"] if key == &"ch1_lounge" else ""
		return Story.fact(kind, key)
	for flag: String in Story.outcomes.derived_flags:
		next["flags"][flag] = StoryRules.holds(Story.outcomes.derived_flags[flag], facts)
	if continuation != &"" and not StoryRules.holds(Story.outcomes.bind_context_condition((Story._scenes[String(continuation)] as Dictionary).get("when", {})), facts):
		return {"valid": false, "error": "choice continuation does not admit its proposed facts"}
	return result


## Old builds could record a producer after displaying its insufficient-funds
## branch. Let its actual owner retry without removing any stored history.
func _proves_old_insufficient_completion(id: String, projection: Dictionary, transactions: Dictionary) -> bool:
	var fallback := Sources.failure(id, "insufficient_credits", Story._scenes, Story._scene_sources)
	var completed: Array = projection["completed"]
	if fallback == &"" or not completed.any(func(entry: Variant) -> bool: return String(entry) == String(fallback)):
		return false
	var transaction := ""
	for effect: Dictionary in Sources.boundary(id, Story._scenes, Story._scene_sources).get("operations", []):
		var effect_id: String = effect["id"]
		match effect["kind"]:
			"transaction":
				if not transaction.is_empty() or int(transactions.get(effect_id, {}).get("credits_delta", 0)) >= 0 or projection["ledger"]["receipts"].has(effect_id):
					return false
				transaction = effect_id
			"flag":
				if projection["flags"].get(effect_id) == effect.get("value", true):
					return false
			"item_acquire":
				if projection["items"]["owned"].any(func(entry: Variant) -> bool: return String(entry) == effect_id):
					return false
			_:
				return false
	return not transaction.is_empty()


## Called after the real presentation handle retires, before any completion observer.
func publish() -> void:
	if _health_gain > 0 and is_instance_valid(_recovered_health):
		_recovered_health.publish_heal(_health_gain)
	if _delta != 0:
		Progression.credits_changed.emit(Progression.credits, _delta)
	for event: Dictionary in _events:
		var id := StringName(str(event.get("id", "")))
		match event["kind"]:
			"transaction_committed": Progression.story_transaction_committed.emit(id)
			"item_acquire":
				var item := StoryItems.find(id)
				StoryItems.acquired.emit(item)
				EventBus.toast_requested.emit(StoryItems.acquire_message(item))
			"item_transfer": StoryItems.transferred.emit(StoryItems.find(id))
	for flag: String in _changed:
		GameState.flag_changed.emit(StringName(flag), GameState.get_flag(StringName(flag)))


## All synchronous observers/waiters have returned. Never re-install the proposal.
func finish() -> void:
	if _continuation_target != &"":
		main.call("_accept_story_choice", _continuation_target, _request, _continuation_context)
	if is_instance_valid(_prompt):
		EventBus.toast_requested.emit(Prompt.copy("進度存好了，可以繼續。", "保存しました。続けられます。", "Progress saved. You can continue."))
	_publishing = false
	_clear()
	main.call("_queue_save") # Fresh capture includes ordinary spending/NEW changes.


func _show_prompt() -> void:
	if is_instance_valid(_prompt):
		_prompt.set_recovery(_recovery)
		if _reload_original:
			_prompt.set_original_recovery()
		return
	var canvas := CanvasLayer.new()
	canvas.layer = 110
	add_child(canvas)
	_prompt = Prompt.new()
	_prompt.presentation = "event"
	_prompt.allow_cancel = false
	_prompt.retry_requested.connect(_retry)
	canvas.add_child(_prompt)
	_prompt.set_recovery(_recovery)
	if _reload_original:
		_prompt.set_original_recovery()


func _retry() -> void:
	if main.has_method("_defer_world_operation") and main.call("_defer_world_operation", _retry): return
	if _recovery or _reload_original:
		Story.reset_active_presentation(&"load")
		_clear()
		main.call("_on_continue_requested")
	elif choice_pending():
		if _choice_retry.is_valid() and Story._current_cinematic == _id and Story.current_presentation_request() == _request:
			_choice_retry.call()
		else:
			_reload_original = true
			_show_prompt()
	elif Story._current_cinematic == _id:
		Story._on_cinematic_finished(_id, _request)
	else:
		Story._on_passive_finished(_id, _request)


func _reset(_reason: StringName) -> void:
	_clear()


func _clear() -> void:
	_id = &""
	_request = 0
	_contract_revision = -1
	_user_skipped = false
	_recovery = false
	_reload_original = false
	_choice_retry = Callable()
	_choice_target = &""
	_continuation_target = &""
	_continuation_context.clear()
	_events.clear()
	_changed.clear()
	_recovered_health = null
	_health_gain = 0
	if is_instance_valid(_prompt):
		_prompt.hide()
		_prompt.get_parent().queue_free()
	_prompt = null
	GameplayLock.release(_lock)
	_lock = 0
