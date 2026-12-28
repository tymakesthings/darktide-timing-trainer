--- Shell adapter isolating all Darktide mod:hook_require registrations (ADR-0001, ADR-0002, OBS-3).
-- Every hook short-circuits immediately when not in shooting_range or when no drill is active.
-- Each hook registration is pcall-guarded so a Fatshark patch renaming one action degrades only that drill.

local math_geo = require("core.math_geo")

local M = {}

local DRILL_REQUIRED_HOOKS = {
	trapper = { "bt_shoot_net_action" },
	hound = { "bt_chaos_hound_leap_action" },
	armored_hound = { "bt_chaos_hound_leap_action" },
	mutant = { "bt_mutant_charger_charge_action" },
	poxburster = { "bt_poxwalker_bomber_approach_action", "bt_chaos_poxwalker_explode_action" },
	sniper = { "bt_sniper_shoot_action" },
	plasma_gunner = { "bt_renegade_plasma_gunner_shoot_action" },
	crusher_overhead = { "bt_melee_attack_action" },
	mauler_overhead = { "bt_melee_attack_action" },
	blind_backstab = { "minion_attack_backstab" },
}

local function to_plain_vec3(v)
	if not v then
		return nil
	end
	return { x = v.x, y = v.y, z = v.z }
end

local function safe_unit_pos(unit)
	if not unit or not ALIVE or not ALIVE[unit] then
		return nil
	end
	local pos = Unit.world_position(unit, 1)
	if not pos or not Vector3.is_valid(pos) then
		return nil
	end
	return to_plain_vec3(pos)
end

local function now_s()
	return Managers and Managers.time and Managers.time:time("gameplay") or 0
end

function M.new(mod, on_event, is_drill_active, is_unperceivable_suppressed, is_owned_unit)
	local hook_status = {}
	local applied_hooks = {}
	local pending_release = { netted = false, knocked_down = false }

	local function safe_hook_require(hook_id, path, fn)
		local ok, err = pcall(function()
			-- mod:hook_require invokes its callback on EVERY require() of `path` (e.g., minion_attack
			-- is required by 25+ enemy actions). Guard with applied_hooks so each target is hooked once.
			mod:hook_require(path, function(instance)
				if applied_hooks[hook_id] then
					return
				end
				applied_hooks[hook_id] = true
				fn(instance)
			end)
		end)
		hook_status[hook_id] = ok
		if not ok then
			mod:error(string.format("[DTT][ERR_HOOK_TARGET_MISSING] hook '%s' (%s): %s", hook_id, path, tostring(err)))
		end
	end

	local function emit(ev)
		if is_drill_active() then
			on_event(ev)
		end
	end

	local function local_player_unit()
		local pm = Managers and Managers.player
		local player = pm and pm:local_player(1)
		return player and player.player_unit or nil
	end

	-- 1. Suppress Psykhanium invisibility loop ONLY while a drill is active (Creature Spawner safe)
	safe_hook_require("sr_unperceivable_loop", "scripts/extension_systems/training_grounds/shooting_range_steps", function(steps)
		local step = steps and steps.sr_unperceivable_loop
		if step and step.condition_func then
			mod:hook(step, "condition_func", function(func, scenario_system, player, scenario_data, step_data, t)
				if is_drill_active() and is_unperceivable_suppressed() then
					return false
				end
				return func(scenario_system, player, scenario_data, step_data, t)
			end)
		end
	end)

	-- 1b. Isolate ambient Psykhanium enemies (SPK-3): when a drill is active, only owned units
	-- may select a target. Ambient Meat Grinder enemies stay passive without despawning them.
	safe_hook_require("minion_perception_isolation", "scripts/extension_systems/perception/minion_perception_extension", function(MinionPerceptionExtension)
		mod:hook(MinionPerceptionExtension, "_update_target_selection", function(func, self, unit, side, target_units, perception_component, breed, dt, t, force_new_target_attempt, force_new_target_attempt_config)
			if is_drill_active() and is_owned_unit and not is_owned_unit(unit) then
				return nil
			end
			return func(self, unit, side, target_units, perception_component, breed, dt, t, force_new_target_attempt, force_new_target_attempt_config)
		end)
	end)

	-- 2. Trapper (renegade_netgunner): stash unit BEFORE enter() runs because enter() calls
	-- _start_aiming() synchronously (bt_shoot_net_action.lua:56) and _start_aiming() has no unit param.
	safe_hook_require("bt_shoot_net_action", "scripts/extension_systems/behavior/nodes/actions/bt_shoot_net_action", function(BtShootNetAction)
		mod:hook(BtShootNetAction, "enter", function(func, self, unit, breed, blackboard, scratchpad, action_data, t)
			if is_drill_active() and scratchpad then
				scratchpad._dtt_unit = unit
			end
			return func(self, unit, breed, blackboard, scratchpad, action_data, t)
		end)
		mod:hook_safe(BtShootNetAction, "_start_aiming", function(_self, t, scratchpad, action_data)
			if not is_drill_active() then
				return
			end
			local unit = scratchpad and scratchpad._dtt_unit or nil
			local aim_ms = (action_data and action_data.aim_duration or 0.8333) * 1000
			emit({
				kind = "cue_started",
				t = t,
				unit_id = unit,
				breed_name = "renegade_netgunner",
				enemy_pos = safe_unit_pos(unit),
				window_start_ms = 250,
				window_end_ms = aim_ms + 320,
			})
		end)
		mod:hook_safe(BtShootNetAction, "leave", function(_self, unit, _breed, _bb, scratchpad, _ad, t)
			if not is_drill_active() then
				return
			end
			emit({
				kind = "attack_resolved",
				t = t,
				unit_id = unit,
				outcome = (scratchpad and scratchpad.behavior_component and scratchpad.behavior_component.hit_target) and "hit" or "missed",
			})
		end)
	end)

	-- 3. Pox Hound / Armored Hound
	safe_hook_require("bt_chaos_hound_leap_action", "scripts/extension_systems/behavior/nodes/actions/bt_chaos_hound_leap_action", function(BtChaosHoundLeapAction)
		mod:hook_safe(BtChaosHoundLeapAction, "enter", function(_self, unit, _breed, _bb, _sp, _ad, t)
			if not is_drill_active() then
				return
			end
			emit({
				kind = "attack_state_changed",
				t = t,
				unit_id = unit,
				state = "starting",
				enemy_pos = safe_unit_pos(unit),
			})
		end)
		mod:hook_safe(BtChaosHoundLeapAction, "_leap", function(_self, unit, scratchpad)
			if not is_drill_active() then
				return
			end
			local t = now_s()
			local breed_name = scratchpad and scratchpad.breed_name or nil
			if not breed_name then
				local ude = ScriptUnit.has_extension(unit, "unit_data_system")
				local breed = ude and ude.breed and ude:breed()
				breed_name = breed and breed.name or "chaos_hound"
			end
			emit({
				kind = "cue_started",
				t = t,
				unit_id = unit,
				breed_name = breed_name,
				enemy_pos = safe_unit_pos(unit),
				expected_impact_t = t + 0.45,
			})
		end)
		mod:hook_safe(BtChaosHoundLeapAction, "leave", function(_self, unit, _breed, _bb, scratchpad, _ad, t, reason)
			if not is_drill_active() then
				return
			end
			if scratchpad and not scratchpad.hit_target then
				local pushed = scratchpad.extra_push_applied == true
				local staggered = scratchpad.stagger_component and scratchpad.stagger_component.num_triggered_staggers > 0
				if pushed or (reason ~= "done" and staggered) then
					emit({
						kind = "enemy_staggered",
						t = t,
						unit_id = unit,
						source = pushed and "push" or "stagger",
					})
				end
			end
		end)
	end)

	-- 4. Mutant
	safe_hook_require("bt_mutant_charger_charge_action", "scripts/extension_systems/behavior/nodes/actions/bt_mutant_charger_charge_action", function(BtMutantChargerChargeAction)
		mod:hook_safe(BtMutantChargerChargeAction, "_start_charging", function(_self, unit, _sp, _ad, t)
			if not is_drill_active() then
				return
			end
			emit({
				kind = "cue_started",
				t = t,
				unit_id = unit,
				breed_name = "cultist_mutant",
				enemy_pos = safe_unit_pos(unit),
				window_start_ms = 200,
				window_end_ms = 1800,
			})
		end)
	end)

	-- 5. Poxburster (lunge cue + both push/lunge stagger branches from Darktide 1.14.3)
	safe_hook_require("bt_poxwalker_bomber_approach_action", "scripts/extension_systems/behavior/nodes/actions/bt_poxwalker_bomber_approach_action", function(BtPoxwalkerBomberApproachAction)
		mod:hook_safe(BtPoxwalkerBomberApproachAction, "_start_lunge", function(_self, unit, _bb, _sp, action_data, _target, t)
			if not is_drill_active() then
				return
			end
			local lunge_ms = (action_data and action_data.lunge_duration or 1.0) * 1000
			emit({
				kind = "cue_started",
				t = t,
				unit_id = unit,
				breed_name = "chaos_poxwalker_bomber",
				enemy_pos = safe_unit_pos(unit),
				window_start_ms = 0,
				window_end_ms = lunge_ms,
			})
		end)
		mod:hook_safe(BtPoxwalkerBomberApproachAction, "leave", function(_self, unit, _breed, _bb, scratchpad, _ad, t)
			if not is_drill_active() then
				return
			end
			local sc = scratchpad and scratchpad.stagger_component
			if sc then
				local staggered_lunge = sc.num_triggered_staggers > 0 and scratchpad.lunge_duration ~= nil
				if staggered_lunge or sc.staggered_by_melee_push then
					emit({
						kind = "enemy_staggered",
						t = t,
						unit_id = unit,
						source = sc.staggered_by_melee_push and "push" or "stagger",
					})
				end
			end
		end)
	end)
	safe_hook_require("bt_chaos_poxwalker_explode_action", "scripts/extension_systems/behavior/nodes/actions/bt_chaos_poxwalker_explode_action", function(BtChaosPoxwalkerExplodeAction)
		mod:hook_safe(BtChaosPoxwalkerExplodeAction, "enter", function(_self, unit, _breed, _bb, _sp, _ad, t)
			if not is_drill_active() then
				return
			end
			emit({ kind = "attack_resolved", t = t, unit_id = unit, outcome = "exploded" })
		end)
	end)

	-- 6. Sniper & Plasma Gunner (verified class name: BtRenegadePlasmaShocktrooperShootAction).
	-- Provisional Phase 2 hooks: actual dodge_window telegraph starts inside _update_aiming.
	safe_hook_require("bt_sniper_shoot_action", "scripts/extension_systems/behavior/nodes/actions/bt_sniper_shoot_action", function(BtSniperShootAction)
		mod:hook_safe(BtSniperShootAction, "_start_aiming", function(_self, unit, t)
			if not is_drill_active() then
				return
			end
			emit({
				kind = "cue_started",
				t = t,
				unit_id = unit,
				breed_name = "renegade_sniper",
				enemy_pos = safe_unit_pos(unit),
				window_start_ms = 0,
				window_end_ms = 1450,
			})
		end)
	end)
	safe_hook_require("bt_renegade_plasma_gunner_shoot_action", "scripts/extension_systems/behavior/nodes/actions/bt_renegade_plasma_gunner_shoot_action", function(BtRenegadePlasmaShocktrooperShootAction)
		mod:hook_safe(BtRenegadePlasmaShocktrooperShootAction, "_start_aiming", function(_self, unit, t)
			if not is_drill_active() then
				return
			end
			emit({
				kind = "cue_started",
				t = t,
				unit_id = unit,
				breed_name = "renegade_plasma_gunner",
				enemy_pos = safe_unit_pos(unit),
				window_start_ms = 0,
				window_end_ms = 750,
			})
		end)
	end)

	-- Extract exact hit window from Darktide 1.14.3 action_data timings (handles single hit,
	-- Rager multi-hit combos, and sweep {start, end} tables). Falls back to 400..1600ms if missing.
	local function extract_melee_window_ms(scratchpad, action_data)
		local attack_event = scratchpad and scratchpad.attack_event
		if not attack_event or not action_data then
			return 400, 1600, nil
		end
		local first_s, last_s
		local wanted_type = type(action_data.attack_type) == "table" and action_data.attack_type[attack_event] or action_data.attack_type
		if wanted_type == "sweep" and action_data.attack_sweep_damage_timings then
			local sweep = action_data.attack_sweep_damage_timings[attack_event]
			if type(sweep) == "table" and sweep[1] ~= nil then
				if type(sweep[1]) == "table" then
					local last_pair = sweep[#sweep]
					first_s = tonumber(sweep[1][1])
					last_s = type(last_pair) == "table" and tonumber(last_pair[2]) or nil
				else
					first_s = tonumber(sweep[1])
					last_s = tonumber(sweep[2])
				end
			end
		elseif action_data.attack_anim_damage_timings then
			local timing = action_data.attack_anim_damage_timings[attack_event]
			if type(timing) == "number" then
				first_s, last_s = timing, timing
			elseif type(timing) == "table" and #timing > 0 then
				first_s = tonumber(timing[1])
				last_s = tonumber(timing[#timing])
			end
		end
		if not first_s or not last_s then
			return 400, 1600, attack_event
		end
		local lead_in_s = 0.55
		local start_ms = math.max(0, math.floor((first_s - lead_in_s) * 1000 + 0.5))
		local end_ms = math.max(start_ms + 100, math.floor(last_s * 1000 + 0.5))
		return start_ms, end_ms, attack_event
	end

	-- 7. Melee Overheads, Rager Flurries & Backstab cue
	safe_hook_require("bt_melee_attack_action", "scripts/extension_systems/behavior/nodes/actions/bt_melee_attack_action", function(BtMeleeAttackAction)
		mod:hook_safe(BtMeleeAttackAction, "enter", function(_self, unit, breed, _bb, scratchpad, action_data, t)
			if not is_drill_active() then
				return
			end
			local win_start_ms, win_end_ms, attack_event = extract_melee_window_ms(scratchpad, action_data)
			emit({
				kind = "cue_started",
				t = t,
				unit_id = unit,
				breed_name = breed and breed.name or "unknown",
				attack_event = attack_event,
				enemy_pos = safe_unit_pos(unit),
				window_start_ms = win_start_ms,
				window_end_ms = win_end_ms,
				is_unblockable = action_data and action_data.damage_profile and action_data.damage_profile.unblockable == true or false,
			})
		end)
		mod:hook_safe(BtMeleeAttackAction, "leave", function(_self, unit, _breed, _bb, _sp, _ad, t, reason, destroy)
			if not is_drill_active() or reason ~= "done" or destroy then
				return
			end
			emit({
				kind = "attack_resolved",
				t = t,
				unit_id = unit,
				outcome = "missed",
			})
		end)
	end)
	safe_hook_require("minion_attack_backstab", "scripts/utilities/minion_attack", function(MinionAttack)
		mod:hook_safe(MinionAttack, "check_and_trigger_backstab_sound", function(attacking_unit, _action_data, target_unit)
			if not is_drill_active() or target_unit ~= local_player_unit() then
				return
			end
			emit({
				kind = "cue_started",
				t = now_s(),
				unit_id = attacking_unit,
				enemy_pos = safe_unit_pos(attacking_unit),
				window_start_ms = 0,
				window_end_ms = 900,
			})
		end)
	end)

	-- 8. Player Dodge (C2 fix: hook on_enter directly & rotate local dodge_direction into world XY)
	safe_hook_require("player_dodge", "scripts/extension_systems/character_state_machine/character_states/player_character_state_dodging", function(PlayerCharacterStateDodging)
		mod:hook_safe(PlayerCharacterStateDodging, "on_enter", function(self, unit, _dt, t)
			if not is_drill_active() then
				return
			end
			local ude = ScriptUnit.has_extension(unit, "unit_data_system")
			local dodge_comp = ude and ude:read_component("dodge_character_state")
			local fp = ude and ude:read_component("first_person")
			local local_dir = dodge_comp and to_plain_vec3(dodge_comp.dodge_direction)
			local cam_fwd = fp and fp.rotation and to_plain_vec3(Quaternion.forward(fp.rotation)) or nil
			local world_dir = local_dir
			if local_dir and cam_fwd then
				local rot_res = math_geo.local_to_world_xy(local_dir, cam_fwd)
				if rot_res.ok then
					world_dir = rot_res.value
				end
			end
			emit({
				kind = "player_dodge",
				t = t,
				player_pos = safe_unit_pos(unit),
				dodge_dir = world_dir,
				is_slide = false,
				consecutive_dodges = dodge_comp and dodge_comp.consecutive_dodges or 0,
				dr_start = 2,
			})
		end)
	end)

	-- 8b. Player Slide
	safe_hook_require("player_slide", "scripts/extension_systems/character_state_machine/character_states/player_character_state_sliding", function(PlayerCharacterStateSliding)
		mod:hook_safe(PlayerCharacterStateSliding, "on_enter", function(_self, unit, _dt, t)
			if not is_drill_active() or unit ~= local_player_unit() then
				return
			end
			local ude = ScriptUnit.has_extension(unit, "unit_data_system")
			local fp = ude and ude:read_component("first_person")
			local dodge_comp = ude and ude:read_component("dodge_character_state")
			local cam_fwd = fp and fp.rotation and to_plain_vec3(Quaternion.forward(fp.rotation)) or nil
			emit({
				kind = "player_dodge",
				t = t,
				player_pos = safe_unit_pos(unit),
				dodge_dir = cam_fwd,
				is_slide = true,
				consecutive_dodges = dodge_comp and dodge_comp.consecutive_dodges or 0,
				dr_start = 2,
			})
		end)
	end)

	-- 9. Player Blocked / Parry / Guard-Break (is_parry_block awaits weapon action inspection)
	safe_hook_require("player_blocked", "scripts/extension_systems/weapon/player_unit_weapon_extension", function(PlayerUnitWeaponExtension)
		mod:hook_safe(PlayerUnitWeaponExtension, "blocked_attack", function(_self, attacking_unit, _pos, block_broken, _wt, _at, _cost, is_perfect_block)
			if not is_drill_active() then
				return
			end
			emit({
				kind = "player_blocked",
				t = now_s(),
				unit_id = attacking_unit,
				block_broken = block_broken == true,
				is_perfect_block = is_perfect_block == true,
				is_parry_block = false,
			})
		end)
	end)

	-- 9b. Player Damaged (FAIL_HIT / strict_zero_hp) & Enemy Died (INV-7 deadlock prevention)
	safe_hook_require("player_damaged", "scripts/extension_systems/health/player_unit_health_extension", function(PlayerUnitHealthExtension)
		mod:hook_safe(PlayerUnitHealthExtension, "add_damage", function(self, damage_amount, _perm, _actor, _dp, _at, _dir, attacking_unit)
			if not is_drill_active() or not damage_amount or damage_amount <= 0 then
				return
			end
			if self._unit and self._unit ~= local_player_unit() then
				return
			end
			emit({
				kind = "player_damaged",
				t = now_s(),
				unit_id = attacking_unit,
				damage_amount = damage_amount,
			})
		end)
	end)
	safe_hook_require("enemy_died", "scripts/managers/minion/minion_death_manager", function(MinionDeathManager)
		mod:hook_safe(MinionDeathManager, "die", function(_self, unit)
			if not is_drill_active() then
				return
			end
			emit({
				kind = "enemy_died",
				t = now_s(),
				unit_id = unit,
			})
		end)
	end)

	-- 10. Player Disabled events & SPK-1 candidate release hooks (exact Darktide 1.14.3 arg signatures)
	safe_hook_require("player_pounced", "scripts/extension_systems/character_state_machine/character_states/player_character_state_pounced", function(PlayerCharacterStatePounced)
		mod:hook_safe(PlayerCharacterStatePounced, "on_enter", function(_self, unit, _dt, t)
			if not is_drill_active() or unit ~= local_player_unit() then
				return
			end
			local ude = ScriptUnit.has_extension(unit, "unit_data_system")
			local dcs = ude and ude:read_component("disabled_character_state")
			emit({ kind = "player_disabled", t = t, state_name = "pounced", unit_id = dcs and dcs.disabling_unit or nil })
		end)
	end)
	safe_hook_require("player_mutant_charged", "scripts/extension_systems/character_state_machine/character_states/player_character_state_mutant_charged", function(PlayerCharacterStateMutantCharged)
		mod:hook_safe(PlayerCharacterStateMutantCharged, "on_enter", function(_self, unit, _dt, t)
			if not is_drill_active() or unit ~= local_player_unit() then
				return
			end
			local ude = ScriptUnit.has_extension(unit, "unit_data_system")
			local dcs = ude and ude:read_component("disabled_character_state")
			emit({ kind = "player_disabled", t = t, state_name = "mutant_charged", unit_id = dcs and dcs.disabling_unit or nil })
		end)
	end)
	safe_hook_require("release_netted", "scripts/extension_systems/character_state_machine/character_states/player_character_state_netted", function(PlayerCharacterStateNetted)
		mod:hook_safe(PlayerCharacterStateNetted, "on_enter", function(_self, unit, _dt, t)
			if not is_drill_active() or unit ~= local_player_unit() then
				return
			end
			local ude = ScriptUnit.has_extension(unit, "unit_data_system")
			local dcs = ude and ude:read_component("disabled_character_state")
			emit({ kind = "player_disabled", t = t, state_name = "netted", unit_id = dcs and dcs.disabling_unit or nil })
		end)
		mod:hook(PlayerCharacterStateNetted, "_check_transition", function(func, self, unit, t, next_state_params, assist_done)
			if is_drill_active() and pending_release.netted then
				pending_release.netted = false
				return "walking"
			end
			return func(self, unit, t, next_state_params, assist_done)
		end)
	end)
	safe_hook_require("release_knocked_down", "scripts/extension_systems/character_state_machine/character_states/player_character_state_knocked_down", function(PlayerCharacterStateKnockedDown)
		mod:hook_safe(PlayerCharacterStateKnockedDown, "on_enter", function(_self, unit, _dt, t)
			if not is_drill_active() or unit ~= local_player_unit() then
				return
			end
			emit({ kind = "player_disabled", t = t, state_name = "knocked_down", unit_id = nil })
		end)
		mod:hook(PlayerCharacterStateKnockedDown, "_check_transition", function(func, self, unit, dt, t, next_state_params, assist_done)
			if is_drill_active() and pending_release.knocked_down then
				pending_release.knocked_down = false
				return "walking"
			end
			return func(self, unit, dt, t, next_state_params, assist_done)
		end)
	end)

	return {
		is_hook_available = function(drill_id)
			local reqs = DRILL_REQUIRED_HOOKS[drill_id]
			if not reqs then
				return true
			end
			for i = 1, #reqs do
				if hook_status[reqs[i]] == false then
					return false
				end
			end
			return true
		end,
		request_assist_release = function(state_name)
			if state_name == "netted" or state_name == "knocked_down" then
				pending_release[state_name] = true
			end
		end,
	}
end

return M
