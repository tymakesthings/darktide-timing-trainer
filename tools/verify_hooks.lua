--- Layer 2 Post-Patch Hook-Drift Verifier (spec/05-testing-and-verification.md).
-- Verifies every Darktide engine file path and critical symbol required by
-- darktide_timing_trainer still exists in the local Aussiemon/Darktide-Source-Code clone.
--
-- Usage: luajit tools/verify_hooks.lua /path/to/darktide-src

local src_root = arg[1]
if not src_root or src_root == "" then
	io.stderr:write("Usage: luajit tools/verify_hooks.lua <path-to-darktide-src>\n")
	os.exit(2)
end

-- Remove trailing slash
src_root = src_root:gsub("/+$", "")

local TARGETS = {
	-- Environment, Spawning & Navmesh
	{ path = "scripts/extension_systems/training_grounds/shooting_range_scenarios.lua", symbols = { "ShootingRangeScenarios" } },
	{ path = "scripts/extension_systems/training_grounds/shooting_range_steps.lua", symbols = { "sr_unperceivable_loop", "tg_player_unperceivable", "enemies_loop" } },
	{ path = "scripts/managers/minion/minion_spawn_manager.lua", symbols = { "MinionSpawnManager.spawn_minion", "MinionSpawnManager.despawn_minion" } },
	{ path = "scripts/utilities/nav_queries.lua", symbols = { "NavQueries.position_on_mesh", "NavQueries.position_on_mesh_with_outside_position" } },

	-- Disablers & Specials (Phase 1)
	{ path = "scripts/extension_systems/behavior/nodes/actions/bt_shoot_net_action.lua", symbols = { "BtShootNetAction", "_start_aiming", "_start_shooting", "net_dodge_sweep_radius" } },
	{ path = "scripts/settings/breed/breed_actions/renegade/renegade_netgunner_actions.lua", symbols = { "aim_duration", "net_speed", "play_weapon_netgunner_wind_up" } },
	{ path = "scripts/extension_systems/behavior/nodes/actions/bt_chaos_hound_leap_action.lua", symbols = { "BtChaosHoundLeapAction", "target_action_push_component", "_leap", "EXTRA_BLOCK_TIMING" } },
	{ path = "scripts/settings/breed/breed_actions/chaos/chaos_hound_actions.lua", symbols = { "start_duration", "start_duration_short" } },
	{ path = "scripts/settings/breed/breed_actions/chaos/chaos_armored_hound_actions.lua", symbols = { "start_duration", "start_duration_short" } },
	{ path = "scripts/settings/specials/chaos_hound_settings.lua", symbols = { "leap_speed", "dodge_collision_radius" } },
	{ path = "scripts/extension_systems/behavior/nodes/actions/bt_mutant_charger_charge_action.lua", symbols = { "BtMutantChargerChargeAction", "_start_charging", "lag_compensation_rewind_s" } },
	{ path = "scripts/settings/breed/breed_actions/cultist/cultist_mutant_actions.lua", symbols = { "close_distance", "dodge_collision_radius" } },
	{ path = "scripts/extension_systems/behavior/nodes/actions/bt_poxwalker_bomber_approach_action.lua", symbols = { "BtPoxwalkerBomberApproachAction", "staggered_by_melee_push", "has_pushed" } },
	{ path = "scripts/extension_systems/behavior/nodes/actions/bt_chaos_poxwalker_explode_action.lua", symbols = { "BtChaosPoxwalkerExplodeAction" } },
	{ path = "scripts/settings/breed/breed_actions/chaos/chaos_poxwalker_bomber_actions.lua", symbols = { "enter_lunge_distance", "fuse_timer" } },
	{ path = "scripts/extension_systems/behavior/nodes/actions/bt_sniper_shoot_action.lua", symbols = { "BtSniperShootAction", "scope_reflection_timing_sfx" } },
	{ path = "scripts/settings/breed/breed_actions/renegade/renegade_sniper_actions.lua", symbols = { "scope_reflection_timing_before_shooting", "play_special_sniper_flash" } },
	{ path = "scripts/extension_systems/behavior/nodes/actions/bt_renegade_plasma_gunner_shoot_action.lua", symbols = { "BtRenegadePlasmaShocktrooperShootAction", "dodge_window" } },
	{ path = "scripts/settings/difficulty/minion_difficulty_settings.lua", symbols = { "renegade_plasma_gunner", "shoot_dodge_window" } },

	-- Melee, Overheads, Backstab & Bosses
	{ path = "scripts/extension_systems/behavior/nodes/actions/bt_melee_attack_action.lua", symbols = { "BtMeleeAttackAction", "check_and_trigger_backstab_sound", "lag_compensation_rewind_s" } },
	{ path = "scripts/settings/breed/breed_actions/chaos/chaos_ogryn_executor_actions.lua", symbols = { "melee_attack_cleave", "attack_anim_damage_timings" } },
	{ path = "scripts/settings/breed/breed_actions/renegade/renegade_executor_actions.lua", symbols = { "melee_cleave_attack", "attack_anim_damage_timings" } },
	{ path = "scripts/settings/damage/damage_profiles/minion_damage_profile_templates.lua", symbols = { "chaos_ogryn_executor_cleave", "melee_executor_cleave", "unblockable = true" } },
	{ path = "scripts/utilities/minion_attack.lua", symbols = { "MinionAttack.check_and_trigger_backstab_sound", "update_lag_compensation_melee" } },
	{ path = "scripts/settings/minion_backstab/minion_backstab_settings.lua", symbols = { "melee_backstab_dot", "play_backstab_indicator_melee" } },
	{ path = "scripts/settings/breed/breed_actions/chaos/chaos_spawn_actions.lua", symbols = { "grab_timings" } },
	{ path = "scripts/settings/breed/breed_actions/chaos/chaos_plague_ogryn_actions.lua", symbols = { "plague_stomp", "catapult_attack", "combo_attack" } },
	{ path = "scripts/settings/breed/breed_actions/chaos/chaos_beast_of_nurgle_actions.lua", symbols = { "chaos_beast_of_nurgle_hit_by_vomit", "attack_tail_whip_right", "attack_tail_whip_left" } },
	{ path = "scripts/settings/breed/breed_actions/chaos/chaos_daemonhost_actions.lua", symbols = { "warp_sweep", "combo_attack" } },
	{ path = "scripts/settings/breed/breed_actions/renegade/renegade_twin_captain_two_actions.lua", symbols = { "power_sword_moving_melee_attack" } },
	{ path = "scripts/settings/breed/breed_actions/renegade/renegade_captain_actions.lua", symbols = { "void_shield_explosion", "plasma_pistol_shoot" } },
	{ path = "scripts/settings/breed/breed_actions/chaos/chaos_ogryn_bulwark_actions.lua", symbols = { "disable_shield_block_timing", "enable_shield_block_timing" } },

	-- Player Defense, Disabled States & Resource Restore
	{ path = "scripts/extension_systems/character_state_machine/character_states/player_character_state_dodging.lua", symbols = { "PlayerCharacterStateDodging.on_enter", "consecutive_dodges", "on_dodge_start" } },
	{ path = "scripts/extension_systems/character_state_machine/character_states/utilities/dodge.lua", symbols = { "Dodge.is_dodging", "Dodge.sucessful_dodge" } },
	{ path = "scripts/extension_systems/weapon/actions/action_push.lua", symbols = { "ActionPush._push", "has_pushed" } },
	{ path = "scripts/utilities/attack/block.lua", symbols = { "PERFECT_BLOCK_WINDOW", "Block.attack_is_blockable" } },
	{ path = "scripts/extension_systems/weapon/player_unit_weapon_extension.lua", symbols = { "PlayerUnitWeaponExtension.blocked_attack" } },
	{ path = "scripts/extension_systems/character_state_machine/character_states/player_character_state_netted.lua", symbols = { "_check_transition", "assist_done" } },
	{ path = "scripts/extension_systems/character_state_machine/character_states/player_character_state_pounced.lua", symbols = { "disabling_unit" } },
	{ path = "scripts/extension_systems/character_state_machine/character_states/player_character_state_mutant_charged.lua", symbols = { "disabling_unit" } },
	{ path = "scripts/extension_systems/character_state_machine/character_states/player_character_state_grabbed.lua", symbols = { "disabling_unit" } },
	{ path = "scripts/extension_systems/character_state_machine/character_states/player_character_state_consumed.lua", symbols = { "disabling_unit" } },
	{ path = "scripts/extension_systems/character_state_machine/character_states/player_character_state_warp_grabbed.lua", symbols = { "disabling_unit" } },
	{ path = "scripts/extension_systems/character_state_machine/character_states/player_character_state_knocked_down.lua", symbols = { "_check_transition", "assist_done" } },
	{ path = "scripts/extension_systems/health/player_unit_health_extension.lua", symbols = { "PlayerUnitHealthExtension.add_heal" } },
	{ path = "scripts/extension_systems/toughness/player_unit_toughness_extension.lua", symbols = { "PlayerUnitToughnessExtension.recover_max_toughness" } },
	{ path = "scripts/utilities/attack/stamina.lua", symbols = { "Stamina.add_stamina_percent" } },
}

local total_files = #TARGETS
local missing_files = 0
local missing_symbols = 0

local function strip_lua_comments(src)
	local out = {}
	local in_block = false
	for line in (src .. "\n"):gmatch("(.-)\n") do
		if in_block then
			local end_pos = line:find("]]", 1, true)
			if end_pos then
				in_block = false
				line = line:sub(end_pos + 2)
			else
				line = ""
			end
		end
		if not in_block then
			local line_comment = line:find("--", 1, true)
			local block_open = line:find("--[[", 1, true)
			if block_open and block_open == line_comment then
				local block_close = line:find("]]", block_open + 4, true)
				if block_close then
					line = line:sub(1, block_open - 1) .. line:sub(block_close + 2)
				else
					in_block = true
					line = line:sub(1, block_open - 1)
				end
			elseif line_comment then
				line = line:sub(1, line_comment - 1)
			end
		end
		out[#out + 1] = line
	end
	return table.concat(out, "\n")
end

local function symbol_exists(code, sym)
	-- Match whole identifier boundaries for simple/dotted identifiers; fall back to plain match for expressions like "unblockable = true".
	if sym:match("^[%w_%.]+$") then
		local escaped = sym:gsub("%.", "%%.")
		return code:find("%f[%w_]" .. escaped .. "%f[^%w_]") ~= nil
	end
	return code:find(sym, 1, true) ~= nil
end

for i = 1, #TARGETS do
	local t = TARGETS[i]
	local full = src_root .. "/" .. t.path
	local f = io.open(full, "r")
	if not f then
		missing_files = missing_files + 1
		io.stderr:write(string.format("[MISSING FILE] %s\n", t.path))
	else
		local raw = f:read("*a")
		f:close()
		if not raw then
			missing_files = missing_files + 1
			io.stderr:write(string.format("[READ ERROR] %s\n", t.path))
		else
			local code = strip_lua_comments(raw)
			for j = 1, #t.symbols do
				local sym = t.symbols[j]
				if not symbol_exists(code, sym) then
					missing_symbols = missing_symbols + 1
					io.stderr:write(string.format("[MISSING SYMBOL] %s -> '%s'\n", t.path, sym))
				end
			end
		end
	end
end

print(string.format("Hook verification complete: %d files checked, %d missing files, %d missing symbols", total_files, missing_files, missing_symbols))
if missing_files > 0 or missing_symbols > 0 then
	os.exit(1)
end
