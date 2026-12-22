--- Shell adapter implementing PlayerPort (RESET-1..2, INV-4).
-- Source-verified release for pounced/mutant_charged/grabbed/consumed/warp_grabbed.
-- netted & knocked_down release uses a guarded _check_transition flag (SPK-1).

local Result = require("core.result")
local Stamina = require("scripts/utilities/attack/stamina")

local M = {}

local function get_local_player_unit()
	local pm = Managers and Managers.player
	local player = pm and pm:local_player(1)
	if player and player:unit_is_alive() then
		return player.player_unit
	end
	return nil
end

local function raw_player_pose()
	local unit = get_local_player_unit()
	if not unit or not ALIVE or not ALIVE[unit] then
		return nil, nil, nil
	end
	local ude = ScriptUnit.has_extension(unit, "unit_data_system")
	if not ude then
		return nil, nil, nil
	end
	local pos = Unit.world_position(unit, 1)
	local fp = ude:read_component("first_person")
	local fwd = fp and fp.rotation and Quaternion.forward(fp.rotation) or Vector3.forward()
	return unit, pos, fwd
end

function M.new(hook_adapter, mod)
	local despawn_unit_fn = nil
	return {
		raw_player_pose = raw_player_pose,
		set_despawn_fn = function(fn)
			despawn_unit_fn = fn
		end,
		get_state = function()
			local unit, pos, fwd = raw_player_pose()
			if not unit then
				return Result.err("ERR_PLAYER_UNIT_MISSING", "local player unit unavailable")
			end
			local ude = ScriptUnit.has_extension(unit, "unit_data_system")
			local dcs = ude and ude:read_component("disabled_character_state")
			return Result.ok({
				pos = { x = pos.x, y = pos.y, z = pos.z },
				forward = { x = fwd.x, y = fwd.y, z = fwd.z },
				is_disabled = (dcs and dcs.is_disabled == true) or false,
			})
		end,
		release_disable = function(disabling_unit, state_name)
			local unit = get_local_player_unit()
			if not unit or not ALIVE or not ALIVE[unit] then
				return Result.err("ERR_PLAYER_UNIT_MISSING", "cannot release missing player unit")
			end
			local ude = ScriptUnit.has_extension(unit, "unit_data_system")
			if not ude then
				return Result.err("ERR_PLAYER_UNIT_MISSING", "unit_data_system missing")
			end

			local loco_ext = ScriptUnit.has_extension(unit, "locomotion_system")
			if loco_ext and loco_ext.set_parent_unit then
				loco_ext:set_parent_unit(nil)
			end

			local disabled_input = ude:write_component("disabled_state_input")
			if disabled_input then
				disabled_input.wants_disable = false
				disabled_input.disabling_unit = nil
				disabled_input.trigger_animation = "none"
			end

			-- SPK-1: netted & knocked_down exit only when assist_done == true; signal _check_transition hook.
			if state_name == "netted" or state_name == "knocked_down" then
				hook_adapter.request_assist_release(state_name)
			end

			if disabling_unit and despawn_unit_fn then
				despawn_unit_fn(disabling_unit)
			end

			return Result.ok(true)
		end,
		restore_resources = function()
			local unit = get_local_player_unit()
			if not unit or not ALIVE or not ALIVE[unit] then
				return Result.err("ERR_PLAYER_UNIT_MISSING", "cannot restore missing player unit")
			end
			local health_ext = ScriptUnit.has_extension(unit, "health_system")
			if health_ext then
				local max_hp = health_ext:max_health()
				-- Clear permanent/corruption damage first using verified permanent_heal_types entry
				health_ext:add_heal(max_hp, "blessing_health_station", false)
				health_ext:add_heal(max_hp, "medkit", false)
			end
			local toughness_ext = ScriptUnit.has_extension(unit, "toughness_system")
			if toughness_ext and toughness_ext.recover_max_toughness then
				toughness_ext:recover_max_toughness("dtt_reset", true)
			end
			local ok_stamina, err_stamina = pcall(Stamina.add_stamina_percent, unit, 1)
			if not ok_stamina and mod and mod.warning then
				mod:warning("[DTT] add_stamina_percent failed: " .. tostring(err_stamina))
			end

			local ude = ScriptUnit.has_extension(unit, "unit_data_system")
			if ude then
				local dodge_comp = ude:write_component("dodge_character_state")
				if dodge_comp then
					dodge_comp.consecutive_dodges = 0
					dodge_comp.consecutive_dodges_cooldown = 0
				end
			end
			return Result.ok(true)
		end,
		raycast_clearance = function(_dir_vec, _dist_m)
			return true
		end,
	}
end

return M
