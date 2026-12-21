--- Fake port implementations for deterministic replay E2E tests.

local Result = require("core.result")

local M = {}

function M.new(initial)
	initial = initial or {}
	local state = {
		now_s = initial.now_s or 10.0,
		game_mode = initial.game_mode or "shooting_range",
		is_server = initial.is_server ~= false,
		next_unit_id = 100,
		owned_units = {},
		non_owned_units = initial.non_owned_units or {},
		unperceivable_suppressed = false,
		spawn_calls = 0,
		despawn_calls = 0,
		despawn_all_calls = 0,
		release_calls = 0,
		restore_calls = 0,
		hud_renders = 0,
		hud_visible = false,
		last_summary = nil,
		notifications = {},
		emitted_reps = {},
		logs = {},
		saved = initial.saved or {},
		fail_next_spawn = nil,
		player_pos = initial.player_pos or { x = 0, y = 0, z = 0 },
		player_forward = initial.player_forward or { x = 0, y = 1, z = 0 },
		player_disabled = false,
		wall_blocked = false,
		hook_available = initial.hook_available or {},
	}

	local ports = {}

	ports.clock = {
		now_s = function()
			return state.now_s
		end,
	}

	ports.gate = {
		game_mode_name = function()
			return state.game_mode
		end,
		is_local_server = function()
			return state.is_server
		end,
	}

	ports.spawner = {
		spawn_relative = function(breed, angle_deg, dist_m, opts)
			state.spawn_calls = state.spawn_calls + 1
			if state.fail_next_spawn then
				local code = state.fail_next_spawn
				state.fail_next_spawn = nil
				return Result.err(code, "simulated spawn failure")
			end
			local id = state.next_unit_id
			state.next_unit_id = id + 1
			state.owned_units[id] = {
				id = id,
				breed = breed,
				angle_deg = angle_deg,
				dist_m = dist_m,
				opts = opts,
			}
			return Result.ok(id)
		end,
		despawn_unit = function(unit_id)
			state.despawn_calls = state.despawn_calls + 1
			state.owned_units[unit_id] = nil
		end,
		despawn_all_owned = function()
			state.despawn_all_calls = state.despawn_all_calls + 1
			state.owned_units = {}
		end,
		set_unperceivable_suppressed = function(flag)
			state.unperceivable_suppressed = flag
		end,
		is_hook_available = function(drill_id)
			if state.hook_available[drill_id] == false then
				return false
			end
			return true
		end,
	}

	ports.player = {
		get_state = function()
			return Result.ok({
				pos = { x = state.player_pos.x, y = state.player_pos.y, z = state.player_pos.z },
				forward = { x = state.player_forward.x, y = state.player_forward.y, z = state.player_forward.z },
				is_disabled = state.player_disabled,
			})
		end,
		release_disable = function()
			state.release_calls = state.release_calls + 1
			state.player_disabled = false
			return Result.ok(true)
		end,
		restore_resources = function()
			state.restore_calls = state.restore_calls + 1
			return Result.ok(true)
		end,
		raycast_clearance = function()
			return not state.wall_blocked
		end,
	}

	ports.hud = {
		render = function(summary)
			state.hud_renders = state.hud_renders + 1
			state.last_summary = summary
		end,
		notify = function(key, params)
			state.notifications[#state.notifications + 1] = { key = key, params = params }
		end,
		set_visible = function(flag)
			state.hud_visible = flag
		end,
	}

	ports.diagnostics = {
		emit_rep = function(wide_event)
			state.emitted_reps[#state.emitted_reps + 1] = wide_event
		end,
		log = function(level, code, msg)
			state.logs[#state.logs + 1] = { level = level, code = code, msg = msg }
		end,
	}

	ports.settings = {
		get_saved = function()
			return state.saved
		end,
		set_saved = function(k, v)
			state.saved[k] = v
		end,
	}

	return ports, state
end

return M
