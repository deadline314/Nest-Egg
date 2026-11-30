class_name EnemyScenarios
extends RefCounted
## 角色外觀與第二批敵人的截圖情境登記（NE-44、NE-46～48、NE-70）。
## 用法：screenshot.tscn -- --out=<資料夾> --scenario=<名稱>；新增情境只要在 SCENARIOS 加一行。

const SCENARIOS := {
	"asset_pipeline": "res://tools/scenarios/asset_pipeline_scenario.gd",
	"characters": "res://tools/scenarios/characters_scenario.gd",
	"recon_enemies": "res://tools/scenarios/recon_scenario.gd",
	"heavy_enemies": "res://tools/scenarios/heavy_scenario.gd",
	"assault_enemies": "res://tools/scenarios/assault_scenario.gd",
	"placement": "res://tools/scenarios/placement_scenario.gd",
	"rin_damage": "res://tools/scenarios/rin_damage_scenario.gd",
	"rin_fit": "res://tools/scenarios/rin_fit_scenario.gd",
	"rin_light": "res://tools/scenarios/rin_light_scenario.gd",
	"rin_perf": "res://tools/scenarios/rin_perf_scenario.gd",
	"light_audit": "res://tools/scenarios/light_audit_scenario.gd",
	"sway_kick": "res://tools/scenarios/sway_kick_scenario.gd",
	"layer_overlap": "res://tools/scenarios/layer_overlap_scenario.gd",
	"key_light": "res://tools/scenarios/key_light_scenario.gd",
	"near_foreground": "res://tools/scenarios/near_foreground_scenario.gd",
	"sky_behind": "res://tools/scenarios/sky_behind_scenario.gd",
	"color_script": "res://tools/scenarios/color_script_scenario.gd",
	"gameplay_colors": "res://tools/scenarios/gameplay_colors_scenario.gd",
	"key_light_readability": "res://tools/scenarios/key_light_readability_scenario.gd",
	"story_props": "res://tools/scenarios/story_props_scenario.gd",
	"fixtures_tour": "res://tools/scenarios/fixtures_tour_scenario.gd",
	"breakable_cues": "res://tools/scenarios/breakable_cues_scenario.gd",
	"collage_ui": "res://tools/scenarios/collage_ui_scenario.gd",
	"backdrop_drift": "res://tools/scenarios/backdrop_drift_scenario.gd",
	"lightning": "res://tools/scenarios/lightning_scenario.gd",
	"rain_look": "res://tools/scenarios/rain_look_scenario.gd",
	"rain_contact": "res://tools/scenarios/rain_contact_scenario.gd",
	"wet_ground": "res://tools/scenarios/wet_ground_scenario.gd",
	"ui_motion": "res://tools/scenarios/ui_motion_scenario.gd",
	"presentation": "res://tools/scenarios/presentation_scenario.gd",
	"presentation_audit": "res://tools/scenarios/presentation_audit_scenario.gd",
	"inventory_portrait": "res://tools/scenarios/inventory_portrait_scenario.gd",
	"suspended_load": "res://tools/scenarios/suspended_load_scenario.gd",
	"steam_valve": "res://tools/scenarios/steam_valve_scenario.gd",
	"shootable_lamp": "res://tools/scenarios/shootable_lamp_scenario.gd",
	"live_cable": "res://tools/scenarios/live_cable_scenario.gd",
	"conveyor": "res://tools/scenarios/conveyor_scenario.gd",
	"crumbling_walkway": "res://tools/scenarios/crumbling_walkway_scenario.gd",
	"hiding_spot": "res://tools/scenarios/hiding_spot_scenario.gd",
	"latch_door": "res://tools/scenarios/latch_door_scenario.gd",
	"combat_talk": "res://tools/scenarios/combat_talk_scenario.gd",
	"weapon_grant": "res://tools/scenarios/weapon_grant_scenario.gd",
	"weapon_grant_ch2": "res://tools/scenarios/weapon_grant_ch2_scenario.gd",
	"weapon_grant_ch3": "res://tools/scenarios/weapon_grant_ch3_scenario.gd",
	"decoy_radio": "res://tools/scenarios/decoy_radio_scenario.gd",
	"mechanic_placements": "res://tools/scenarios/mechanic_placements_scenario.gd",
	"staged_entrance": "res://tools/scenarios/staged_entrance_scenario.gd",
	"hazard_avoidance": "res://tools/scenarios/hazard_avoidance_scenario.gd",
	"crate_cover": "res://tools/scenarios/crate_cover_scenario.gd",
	"timed_challenge": "res://tools/scenarios/timed_challenge_scenario.gd",
	"flank": "res://tools/scenarios/flank_scenario.gd",
	"chapter_ready": "res://tools/scenarios/chapter_ready_scenario.gd",
	"caller": "res://tools/scenarios/caller_scenario.gd",
	"stalker_walk": "res://tools/scenarios/stalker_walk_scenario.gd",
	"rin_gaits": "res://tools/scenarios/rin_gaits_scenario.gd",
	"steam_push": "res://tools/scenarios/steam_push_scenario.gd",
	"area_challenge": "res://tools/scenarios/area_challenge_scenario.gd",
	"unseen_challenge": "res://tools/scenarios/unseen_challenge_scenario.gd",
	"scene_packs": "res://tools/scenarios/scene_pack_scenario.gd",
	"lighting_scenes": "res://tools/scenarios/lighting_scene_scenario.gd",
	"enemy_vfx": "res://tools/scenarios/enemy_vfx_scenario.gd",
	"cast_lineup": "res://tools/scenarios/cast_lineup_scenario.gd",
	"warden_core": "res://tools/scenarios/warden_core_scenario.gd",
	"enemy_fit_audit": "res://tools/scenarios/enemy_fit_audit_scenario.gd",
	"hit_reaction": "res://tools/scenarios/hit_reaction_scenario.gd",
	"hit_direction": "res://tools/scenarios/hit_direction_scenario.gd",
	"hurt_parts": "res://tools/scenarios/hurt_parts_scenario.gd",
	"boss_hit_parts": "res://tools/scenarios/boss_hit_parts_scenario.gd",
	"watchdog_fight": "res://tools/scenarios/watchdog_fight_scenario.gd",
	"watchdog_moves": "res://tools/scenarios/watchdog_moves_scenario.gd",
	"watchdog_rhythm": "res://tools/scenarios/watchdog_rhythm_scenario.gd",
	"watchdog_glare": "res://tools/scenarios/watchdog_glare_scenario.gd",
	"watchdog_motion": "res://tools/scenarios/watchdog_motion_scenario.gd",
	"watchdog_spoken": "res://tools/scenarios/watchdog_spoken_scenario.gd",
	"watchdog_head_aim": "res://tools/scenarios/watchdog_head_aim_scenario.gd",
	"yong_moves": "res://tools/scenarios/yong_moves_scenario.gd",
	"yong_fight": "res://tools/scenarios/yong_fight_scenario.gd",
	"ch2_market_enemies": "res://tools/scenarios/ch2_market_enemies_scenario.gd",
	"throwables": "res://tools/scenarios/throwables_scenario.gd",
	"throwables_ch1": "res://tools/scenarios/throwables_ch1_scenario.gd",
	"prop_reaction": "res://tools/scenarios/prop_reaction_scenario.gd",
	"mechanism_states": "res://tools/scenarios/mechanism_states_scenario.gd",
	"camera_ledge": "res://tools/scenarios/camera_ledge_scenario.gd",
	"shield_attach": "res://tools/scenarios/shield_attach_scenario.gd",
	"shield_film": "res://tools/scenarios/shield_film_scenario.gd",
	"melee_contact": "res://tools/scenarios/melee_contact_scenario.gd",
	"gun_balance": "res://tools/scenarios/gun_balance_scenario.gd",
	"creature_combat": "res://tools/scenarios/creature_combat_scenario.gd",
	"exotic_enemies": "res://tools/scenarios/exotic_enemies_scenario.gd",
	"chapter2_expansion": "res://tools/scenarios/chapter2_expansion_scenario.gd",
	"chapter2_art": "res://tools/scenarios/chapter2_art_scenario.gd",
	"machine_hit": "res://tools/scenarios/machine_hit_scenario.gd",
	"enemy_flow": "res://tools/scenarios/enemy_flow_scenario.gd",
	"phone_booth": "res://tools/scenarios/phone_booth_scenario.gd",
	"hit_materials": "res://tools/scenarios/hit_materials_scenario.gd",
	"weapon_feel": "res://tools/scenarios/weapon_feel_scenario.gd",
	"melee_combo": "res://tools/scenarios/melee_combo_scenario.gd",
	"melee_weapons": "res://tools/scenarios/melee_weapons_scenario.gd",
	"strike_enemies": "res://tools/scenarios/strike_enemies_scenario.gd",
	"player_fx": "res://tools/scenarios/player_fx_scenario.gd",
	"fx_melee_pickups": "res://tools/scenarios/fx_melee_pickups_scenario.gd",
	"block_feel": "res://tools/scenarios/block_feel_scenario.gd",
	"feel_lab": "res://tools/scenarios/feel_lab_scenario.gd",
	"dev_menu": "res://tools/scenarios/dev_menu_scenario.gd",
	"main_menu_dev": "res://tools/scenarios/main_menu_dev_scenario.gd",
	"sound_lab": "res://tools/scenarios/sound_lab_scenario.gd",
	"sound_lab_hits": "res://tools/scenarios/sound_lab_hits_scenario.gd",
	"sound_lab_world": "res://tools/scenarios/sound_lab_world_scenario.gd",
	"screen_fx": "res://tools/scenarios/screen_fx_scenario.gd",
	"damage_numbers": "res://tools/scenarios/damage_numbers_scenario.gd",
	"model_vehicle": "res://tools/scenarios/model_vehicle_scenario.gd",
	"ch3_combat": "res://tools/scenarios/ch3_combat_scenario.gd",
}


static func has_scenario(scenario: String) -> bool:
	return SCENARIOS.has(scenario)


## 執行情境（節點加到 host 底下，跑完移除）。
static func run(host: Node, scenario: String, out_dir: String) -> int:
	var path := str(SCENARIOS.get(scenario, ""))
	var script := load(path) as GDScript if not path.is_empty() else null
	var runner := script.new() as ScenarioBase if script != null else null
	if runner == null:
		push_error("[EnemyScenarios] 無法載入情境腳本：%s（%s）" % [scenario, path])
		return 1
	runner.out_dir = out_dir
	host.add_child(runner)
	await runner.run()
	var failures := runner.failures
	runner.queue_free()
	return failures
