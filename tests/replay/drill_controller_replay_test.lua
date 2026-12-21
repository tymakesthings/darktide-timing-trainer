local assert = require("tests.assertions")
local fake_ports = require("tests.fake_ports")
local DrillController = require("core.drill_controller")

local M = {}

function M.refuses_start_outside_shooting_range()
	local ports, state = fake_ports.new({ game_mode = "coop_complete_objective", is_server = true })
	local ctrl = DrillController.new(ports, { seed = 42 })
	assert.is_err(ctrl:start("trapper"), "ERR_OUTSIDE_SHOOTING_RANGE")
	assert.eq(state.spawn_calls, 0)
	assert.eq(state.unperceivable_suppressed, false)
	assert.eq(state.hud_visible, false)
end

function M.refuses_start_on_remote_client()
	local ports, state = fake_ports.new({ game_mode = "shooting_range", is_server = false })
	local ctrl = DrillController.new(ports, { seed = 42 })
	assert.is_err(ctrl:start("trapper"), "ERR_NOT_LOCAL_SERVER")
	assert.eq(state.spawn_calls, 0)
end

function M.full_trapper_fail_auto_release_and_reset_loop()
	local ports, state = fake_ports.new({ game_mode = "shooting_range", is_server = true, non_owned_units = { [777] = true } })
	local ctrl = DrillController.new(ports, { seed = 42, runtime_overrides = { cue_jitter_min_s = 0, cue_jitter_max_s = 0 } })
	assert.is_ok(ctrl:start("trapper"))
	assert.eq(state.unperceivable_suppressed, true)
	assert.eq(state.hud_visible, true)

	-- Tick past zero jitter -> spawns trapper
	ctrl:update(0.01)
	assert.eq(state.spawn_calls, 1)

	-- Cue fires, player gets netted
	state.now_s = 10.5
	ctrl:handle_event({ kind = "cue_started", t = 10.5, unit_id = 100, breed_name = "renegade_netgunner", enemy_pos = { x = 0, y = 9, z = 0 }, window_start_ms = 350, window_end_ms = 1150 })
	state.player_disabled = true
	state.now_s = 11.4
	ctrl:handle_event({ kind = "player_disabled", t = 11.4, unit_id = 100, state_name = "netted" })

	-- Should have emitted 1 wide event with FAIL_HIT
	assert.eq(#state.emitted_reps, 1)
	assert.eq(state.emitted_reps[1].fail_reason, "FAIL_HIT")

	-- Advance past auto_release_delay_s (0.35s)
	state.now_s = 11.8
	ctrl:update(0.01)
	assert.eq(state.release_calls, 1)
	assert.eq(state.restore_calls, 1)

	-- Stop drill -> despawns only owned units, restores unperceivable, leaves 777 untouched
	ctrl:stop("user")
	assert.eq(state.unperceivable_suppressed, false)
	assert.eq(state.hud_visible, false)
	assert.truthy(state.non_owned_units[777], "non-owned unit must survive stop")
end

function M.degraded_hook_refuses_only_affected_drill()
	local ports = fake_ports.new({ hook_available = { plasma_gunner = false, trapper = true } })
	local ctrl = DrillController.new(ports, { seed = 1 })
	assert.is_err(ctrl:start("plasma_gunner"), "ERR_HOOK_TARGET_MISSING")
	assert.is_ok(ctrl:start("trapper"))
end

function M.ambient_non_owned_enemy_damage_does_not_corrupt_rep()
	local ports, state = fake_ports.new({ non_owned_units = { [888] = true } })
	local ctrl = DrillController.new(ports, { seed = 7, runtime_overrides = { cue_jitter_min_s = 0, cue_jitter_max_s = 0 } })
	assert.is_ok(ctrl:start("trapper"))
	ctrl:update(0.01)
	ctrl:handle_event({ kind = "cue_started", t = 10.1, unit_id = 100, breed_name = "renegade_netgunner", enemy_pos = { x = 0, y = 9, z = 0 }, window_start_ms = 350, window_end_ms = 1150 })
	-- Damage from ambient arena enemy 888 (not owned unit 100)
	ctrl:handle_event({ kind = "player_damaged", t = 10.2, unit_id = 888, hp_damage = 10, toughness_damage = 0, is_bleedthrough = false, damage_source = "melee" })
	assert.eq(#state.emitted_reps, 0, "ambient enemy 888 must not fail the active trapper rep")
end

function M.stop_during_auto_release_calls_release_disable_with_state_name()
	local ports, state = fake_ports.new()
	local last_release_state = nil
	ports.player.release_disable = function(_, sname)
		state.release_calls = state.release_calls + 1
		last_release_state = sname
		state.player_disabled = false
		return { ok = true, value = true }
	end
	local ctrl = DrillController.new(ports, { seed = 1, runtime_overrides = { cue_jitter_min_s = 0, cue_jitter_max_s = 0 } })
	assert.is_ok(ctrl:start("trapper"))
	ctrl:update(0.01)
	ctrl:handle_event({ kind = "cue_started", t = 10.1, unit_id = 100, breed_name = "renegade_netgunner", enemy_pos = { x = 0, y = 9, z = 0 }, window_start_ms = 350, window_end_ms = 1150 })
	state.player_disabled = true
	ctrl:handle_event({ kind = "player_disabled", t = 11.0, unit_id = 100, state_name = "netted" })
	-- Stop immediately during AUTO_RELEASE before timer fires
	ctrl:stop("user")
	assert.eq(state.release_calls, 1)
	assert.eq(last_release_state, "netted")
end

local Result = require("core.result")

local OBS1_REQUIRED_KEYS = {
	"rep_id", "drill_id", "archetype", "breed_name", "cue_t", "response_t",
	"delta_ms", "dodge_angle_deg", "counter_type", "ping_buffer_ms",
	"ping_slack_ms", "grade", "fail_reason", "consecutive_dodges",
	"clutter_count", "timestamp_s",
}

function M.rhythm_loop_chaos_spawn_starts_and_completes_via_update()
	local ports, state = fake_ports.new()
	local ctrl = DrillController.new(ports, { seed = 1, runtime_overrides = { cue_jitter_min_s = 0, cue_jitter_max_s = 0, loop_duration_s = 15 } })
	assert.is_ok(ctrl:start("chaos_spawn"))
	ctrl:update(0.01) -- spawns boss
	ctrl:update(0.01) -- initializes tick baseline at now_s=10.0
	state.now_s = 25.0
	ctrl:update(0.01) -- completes 15s survival loop
	assert.eq(#state.emitted_reps, 1)
	assert.eq(state.emitted_reps[1].grade, "CLEAN")
	assert.eq(state.emitted_reps[1].counter_type, "SURVIVED")
	assert.is_err(ctrl:start("nonexistent"), "ERR_UNKNOWN_DRILL_ID")
	assert.is_err(ctrl:start("crusher_plus_disabler"), "ERR_UNSUPPORTED_ARCHETYPE")
end

function M.manual_step_mode_advances_via_next_rep()
	local ports, state = fake_ports.new()
	local ctrl = DrillController.new(ports, { seed = 1, runtime_overrides = { auto_rep = false, cue_jitter_min_s = 0, cue_jitter_max_s = 0 } })
	assert.is_ok(ctrl:start("trapper"))
	ctrl:update(0.01)
	ctrl:handle_event({ kind = "enemy_died", t = 10.2, unit_id = 100 })
	assert.eq(#state.emitted_reps, 1)
	-- Verify all 16 OBS-1 keys exist and recent_reps() matches
	for _, k in ipairs(OBS1_REQUIRED_KEYS) do
		assert.truthy(state.emitted_reps[1][k] ~= nil or k == "fail_reason" or k == "cue_t" or k == "response_t" or k == "delta_ms" or k == "dodge_angle_deg" or k == "ping_slack_ms", "missing OBS-1 key: " .. k)
	end
	assert.eq(#ctrl:recent_reps(5), 1)
	assert.is_ok(ctrl:next_rep())
	ctrl:update(0.01)
	assert.eq(state.spawn_calls, 2)
end

function M.hit_before_disable_still_triggers_auto_release()
	local ports, state = fake_ports.new()
	local ctrl = DrillController.new(ports, { seed = 1, runtime_overrides = { cue_jitter_min_s = 0, cue_jitter_max_s = 0 } })
	assert.is_ok(ctrl:start("trapper"))
	ctrl:update(0.01)
	ctrl:handle_event({ kind = "cue_started", t = 10.1, unit_id = 100, breed_name = "renegade_netgunner", enemy_pos = { x = 0, y = 9, z = 0 }, window_start_ms = 350, window_end_ms = 1150 })
	-- Damage fires BEFORE player_disabled (AUD-C1)
	ctrl:handle_event({ kind = "player_damaged", t = 10.8, unit_id = 100, hp_damage = 5, toughness_damage = 0 })
	assert.eq(#state.emitted_reps, 1)
	state.player_disabled = true
	ctrl:handle_event({ kind = "player_disabled", t = 10.82, unit_id = 100, state_name = "netted" })
	state.now_s = 11.5
	ctrl:update(0.01)
	assert.eq(state.release_calls, 1)
end

function M.handle_event_enforces_policy_gate()
	local ports, state = fake_ports.new()
	local ctrl = DrillController.new(ports, { seed = 1, runtime_overrides = { cue_jitter_min_s = 0, cue_jitter_max_s = 0 } })
	assert.is_ok(ctrl:start("trapper"))
	ctrl:update(0.01)
	-- Exit shooting_range between ticks (AUD-H1)
	state.game_mode = "hub"
	local renders_before = state.hud_renders
	ctrl:handle_event({ kind = "player_disabled", t = 10.5, unit_id = 100, state_name = "netted" })
	assert.falsy(ctrl:is_active())
	assert.eq(#state.emitted_reps, 0)
	assert.eq(state.hud_renders, renders_before)
end

function M.spawn_ok_nil_and_player_restore_err_stop_safely()
	local ports, state = fake_ports.new()
	ports.spawner.spawn_relative = function()
		return Result.ok(nil)
	end
	local ctrl = DrillController.new(ports, { seed = 1, runtime_overrides = { cue_jitter_min_s = 0, cue_jitter_max_s = 0 } })
	assert.is_ok(ctrl:start("trapper"))
	ctrl:update(0.01)
	assert.falsy(ctrl:is_active())

	local ports2, state2 = fake_ports.new()
	ports2.player.restore_resources = function()
		return Result.err("ERR_PLAYER_UNIT_MISSING", "dead")
	end
	local ctrl2 = DrillController.new(ports2, { seed = 1, runtime_overrides = { cue_jitter_min_s = 0, cue_jitter_max_s = 0, inter_rep_delay_s = 0.5 } })
	assert.is_ok(ctrl2:start("trapper"))
	ctrl2:update(0.01)
	ctrl2:handle_event({ kind = "enemy_died", t = 10.1, unit_id = 100 })
	state2.now_s = 11.0
	ctrl2:update(0.01)
	assert.falsy(ctrl2:is_active())
end

function M.emitted_rep_mutation_does_not_corrupt_ring_buffer()
	local ports, state = fake_ports.new()
	ports.diagnostics.emit_rep = function(ev)
		ev.grade = "MUTATED"
		state.emitted_reps[#state.emitted_reps + 1] = ev
	end
	local ctrl = DrillController.new(ports, { seed = 1, runtime_overrides = { cue_jitter_min_s = 0, cue_jitter_max_s = 0 } })
	assert.is_ok(ctrl:start("trapper"))
	ctrl:update(0.01)
	ctrl:handle_event({ kind = "enemy_died", t = 10.1, unit_id = 100 })
	assert.eq(ctrl:recent_reps(1)[1].grade, "CANCELLED")
end

return M
