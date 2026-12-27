--- Shell adapter implementing SpawnerPort via MinionSpawnManager (ADR-0004).
-- Tracks strictly owned units in `owned_units`; never calls despawn_all_minions().
-- Coordinates non-destructively with Creature Spawner around tg_player_unperceivable.

local Result = require("core.result")
local navmesh_projection = require("shell.navmesh_projection")

local M = {}

local SPAWN_SIDE_ID = 2
local SPAWN_SOURCE_TAG = "darktide_timing_trainer"

function M.new(mod, hook_adapter, player_adapter)
	local owned_units = {}
	local suppress_unperceivable = false

	local function despawn_single(unit)
		if unit and ALIVE and ALIVE[unit] then
			local msm = Managers and Managers.state and Managers.state.minion_spawn
			if msm and msm.despawn_minion then
				local ok, err = pcall(msm.despawn_minion, msm, unit)
				if not ok and mod and mod.warning then
					mod:warning("[DTT] despawn_minion failed: " .. tostring(err))
				end
			end
		end
		owned_units[unit] = nil
	end

	return {
		is_owned = function(unit)
			return unit ~= nil and owned_units[unit] == true
		end,
		get_owned_units = function()
			local list = {}
			for u, _ in pairs(owned_units) do
				list[#list + 1] = u
			end
			return list
		end,
		is_unperceivable_suppressed = function()
			return suppress_unperceivable
		end,
		spawn_relative = function(breed_name, angle_deg, dist_m, opts)
			local msm = Managers and Managers.state and Managers.state.minion_spawn
			if not msm or not msm.spawn_minion then
				return Result.err("ERR_SPAWN_FAILED", "MinionSpawnManager unavailable")
			end
			local p_unit, p_pos, cam_fwd = player_adapter.raw_player_pose()
			if not p_unit or not p_pos or not cam_fwd then
				return Result.err("ERR_PLAYER_UNIT_MISSING", "local player pose unavailable")
			end

			local ok_proj, proj_res = pcall(navmesh_projection.project, p_pos, cam_fwd, angle_deg, dist_m)
			if not ok_proj then
				return Result.err("ERR_NO_NAVMESH_POSITION", tostring(proj_res))
			end
			if not proj_res.ok then
				return proj_res
			end

			-- Fresh dedicated param table (never mutate shared TEMP_INIT_DATA)
			local params = {
				optional_aggro_state = (opts and opts.aggro_state) or "aggroed",
				optional_target_unit = p_unit,
				optional_health_modifier = (opts and opts.health_modifier) or 1.0,
				spawn_source = SPAWN_SOURCE_TAG,
			}

			local ok, unit = pcall(msm.spawn_minion, msm, breed_name, proj_res.value.position, proj_res.value.rotation, SPAWN_SIDE_ID, params)
			if not ok or unit == nil then
				return Result.err("ERR_SPAWN_FAILED", tostring(unit))
			end
			owned_units[unit] = true
			return Result.ok(unit)
		end,
		despawn_unit = despawn_single,
		despawn_all_owned = function()
			for unit, _ in pairs(owned_units) do
				despawn_single(unit)
			end
			owned_units = {}
		end,
		-- When flag returns to false, sr_unperceivable_loop automatically re-applies the buff.
		set_unperceivable_suppressed = function(flag)
			suppress_unperceivable = flag == true
			if suppress_unperceivable then
				local p_unit = player_adapter.raw_player_pose()
				local scenario_sys = Managers and Managers.state and Managers.state.extension and Managers.state.extension:system("scripted_scenario_system")
				local has_scenario = scenario_sys and scenario_sys._current_scenario ~= nil
				if p_unit and has_scenario and scenario_sys.has_scenario_buff and scenario_sys:has_scenario_buff(p_unit, "tg_player_unperceivable") then
					local ok, err = pcall(scenario_sys.remove_scenario_buff, scenario_sys, p_unit, "tg_player_unperceivable")
					if not ok and mod and mod.warning then
						mod:warning("[DTT] remove_scenario_buff failed: " .. tostring(err))
					end
				end
			end
		end,
		is_hook_available = function(drill_id)
			return hook_adapter.is_hook_available(drill_id)
		end,
	}
end

return M
