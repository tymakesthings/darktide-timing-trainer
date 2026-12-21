local assert = require("tests.assertions")
local catalog = require("core.drill_catalog")
local options = require("core.options")
local InterceptPush = require("core.evaluators.intercept_push_evaluator")

local function make_eval(drill_id, overrides)
	local spec = assert.is_ok(catalog.get(drill_id))
	local opts = assert.is_ok(options.resolve({ preset = spec.preset_defaults, runtime = overrides }))
	return InterceptPush.new(spec, opts.evaluator, 1, 200)
end

local M = {}

function M.hound_push_in_window_passes_clean()
	local ev = make_eval("hound", { ping_buffer_ms = 80 })
	ev:handle_event({
		kind = "cue_started",
		t = 10.0,
		unit_id = 200,
		breed_name = "chaos_hound",
		enemy_pos = { x = 0, y = 4.2, z = 0 },
		expected_impact_t = 10.50,
	})
	local res = ev:handle_event({
		kind = "enemy_staggered",
		t = 10.25, -- 250ms slack >= 80ms
		unit_id = 200,
		source = "push",
		distance_m = 3.2,
	})
	assert.truthy(res)
	assert.eq(res.grade, "CLEAN")
	assert.eq(res.counter_type, "PUSH")
	assert.near(res.ping_slack_ms, 250, 0.5)
end

function M.hound_premature_dodge_fails_early()
	local ev = make_eval("hound", {})
	ev:handle_event({
		kind = "attack_state_changed",
		t = 10.0,
		unit_id = 200,
		state = "starting",
		enemy_pos = { x = 0, y = 10, z = 0 },
		distance_m = 10.0,
	})
	local res = ev:handle_event({
		kind = "player_dodge",
		t = 10.1,
		player_pos = { x = 0, y = 0, z = 0 },
		dodge_dir = { x = 1, y = 0, z = 0 },
		is_slide = false,
		consecutive_dodges = 1,
		dr_start = 2,
	})
	assert.truthy(res)
	assert.eq(res.grade, "FAIL")
	assert.eq(res.fail_reason, "FAIL_EARLY")
end

function M.poxburster_push_and_back_dodge_passes()
	local ev = make_eval("poxburster", { ping_buffer_ms = 80 })
	ev:handle_event({
		kind = "cue_started",
		t = 10.0,
		unit_id = 200,
		breed_name = "chaos_poxwalker_bomber",
		enemy_pos = { x = 0, y = 4.5, z = 0 },
		expected_impact_t = 10.60,
	})
	-- Step 1: push
	assert.eq(ev:handle_event({
		kind = "enemy_staggered",
		t = 10.20,
		unit_id = 200,
		source = "push",
		distance_m = 3.5,
	}), nil, "poxburster must wait for step 2 back-dodge")
	-- Step 2: back-dodge away from (0, 4.5, 0) -> (0, -1, 0)
	ev:handle_event({
		kind = "player_dodge",
		t = 10.45,
		player_pos = { x = 0, y = 0, z = 0 },
		dodge_dir = { x = 0, y = -1, z = 0 },
		is_slide = false,
		consecutive_dodges = 1,
		dr_start = 2,
	})
	local res = ev:handle_event({ kind = "attack_resolved", t = 11.7, unit_id = 200, outcome = "exploded" })
	assert.truthy(res)
	assert.eq(res.grade, "CLEAN")
	assert.eq(res.counter_type, "PUSH_AND_BACKDODGE")
end

function M.poxburster_push_without_back_dodge_fails_no_followup()
	local ev = make_eval("poxburster", { ping_buffer_ms = 0 })
	ev:handle_event({
		kind = "cue_started",
		t = 10.0,
		unit_id = 200,
		breed_name = "chaos_poxwalker_bomber",
		enemy_pos = { x = 0, y = 4.5, z = 0 },
		expected_impact_t = 10.60,
	})
	ev:handle_event({
		kind = "enemy_staggered",
		t = 10.20,
		unit_id = 200,
		source = "push",
		distance_m = 3.5,
	})
	local res = ev:handle_event({ kind = "attack_resolved", t = 11.7, unit_id = 200, outcome = "exploded" })
	assert.truthy(res)
	assert.eq(res.grade, "FAIL")
	assert.eq(res.fail_reason, "FAIL_NO_FOLLOWUP")
end

function M.poxburster_second_dodge_does_not_overwrite_valid_back_dodge()
	local ev = make_eval("poxburster", { ping_buffer_ms = 0 })
	ev:handle_event({ kind = "cue_started", t = 10.0, unit_id = 200, breed_name = "chaos_poxwalker_bomber", enemy_pos = { x = 0, y = 4.5, z = 0 }, expected_impact_t = 10.60 })
	ev:handle_event({ kind = "enemy_staggered", t = 10.20, unit_id = 200, source = "push", distance_m = 3.5 })
	-- Valid back-dodge
	ev:handle_event({ kind = "player_dodge", t = 10.45, player_pos = { x = 0, y = 0, z = 0 }, dodge_dir = { x = 0, y = -1, z = 0 }, is_slide = false, consecutive_dodges = 1, dr_start = 2 })
	-- Subsequent lateral dodge should NOT fail the rep
	ev:handle_event({ kind = "player_dodge", t = 10.80, player_pos = { x = 0, y = -2, z = 0 }, dodge_dir = { x = 1, y = 0, z = 0 }, is_slide = false, consecutive_dodges = 2, dr_start = 2 })
	local res = ev:handle_event({ kind = "attack_resolved", t = 11.7, unit_id = 200, outcome = "exploded" })
	assert.eq(res.grade, "CLEAN")
	assert.eq(res.counter_type, "PUSH_AND_BACKDODGE")
end

function M.hound_mid_leap_death_resolves_cancelled_no_deadlock()
	local ev = make_eval("hound", {})
	ev:handle_event({ kind = "attack_state_changed", t = 10.0, unit_id = 200, state = "starting", enemy_pos = { x = 0, y = 10, z = 0 } })
	local res = ev:handle_event({ kind = "enemy_died", t = 10.2, unit_id = 200 })
	assert.truthy(res)
	assert.eq(res.grade, "CANCELLED")
end

function M.hound_cleave_distance_and_late_cue_started_tight_ping()
	local ev_cleave = make_eval("hound", { ping_buffer_ms = 80 })
	ev_cleave:handle_event({ kind = "attack_state_changed", t = 10.0, unit_id = 200, state = "leaping", enemy_pos = { x = 0, y = 5, z = 0 } })
	-- cue_started arriving AFTER leaping must still populate expected_impact_t (AUD-H3)
	ev_cleave:handle_event({ kind = "cue_started", t = 10.02, unit_id = 200, breed_name = "chaos_hound", enemy_pos = { x = 0, y = 4.8, z = 0 }, expected_impact_t = 10.30 })
	-- Out-of-range stagger (>5.2m) must be ignored
	assert.eq(ev_cleave:handle_event({ kind = "enemy_staggered", t = 10.10, unit_id = 200, source = "melee", distance_m = 6.0 }), nil)
	-- In-range stagger with only 40ms slack (<80ms) must downgrade to TIGHT_PING
	local res = ev_cleave:handle_event({ kind = "enemy_staggered", t = 10.26, unit_id = 200, source = "melee", distance_m = 3.0 })
	assert.truthy(res)
	assert.eq(res.grade, "TIGHT_PING")
	assert.eq(res.counter_type, "CLEAVE")
end

function M.poxburster_rejects_pre_push_dodge_and_flags_fatigue()
	local ev = make_eval("poxburster", { ping_buffer_ms = 0 })
	ev:handle_event({ kind = "cue_started", t = 10.0, unit_id = 200, breed_name = "chaos_poxwalker_bomber", enemy_pos = { x = 0, y = 4.5, z = 0 }, expected_impact_t = 10.60 })
	ev:handle_event({ kind = "enemy_staggered", t = 10.50, unit_id = 200, source = "push", distance_m = 3.5 })
	-- Out-of-order dodge BEFORE push_t (negative followup_ms) must NOT count (AUD-M3)
	ev:handle_event({ kind = "player_dodge", t = 10.30, player_pos = { x = 0, y = 0, z = 0 }, dodge_dir = { x = 0, y = -1, z = 0 }, is_slide = false, consecutive_dodges = 3, dr_start = 2 })
	local res = ev:handle_event({ kind = "attack_resolved", t = 11.7, unit_id = 200, outcome = "exploded" })
	assert.eq(res.grade, "FAIL")
	assert.eq(res.fail_reason, "FAIL_NO_FOLLOWUP")
	assert.eq(res.advisory_tags[1], "DODGE_FATIGUE")
end

function M.poxburster_step2_wrong_angle_fails_angle()
	local ev = make_eval("poxburster", { ping_buffer_ms = 0 })
	ev:handle_event({ kind = "cue_started", t = 10.0, unit_id = 200, breed_name = "chaos_poxwalker_bomber", enemy_pos = { x = 0, y = 4.5, z = 0 }, expected_impact_t = 10.60 })
	ev:handle_event({ kind = "enemy_staggered", t = 10.20, unit_id = 200, source = "push", distance_m = 3.5 })
	-- Dodging straight INTO the burster (180 deg) must fail FAIL_ANGLE
	local res = ev:handle_event({ kind = "player_dodge", t = 10.40, player_pos = { x = 0, y = 0, z = 0 }, dodge_dir = { x = 0, y = 1, z = 0 }, is_slide = false, consecutive_dodges = 1, dr_start = 2 })
	assert.eq(res.grade, "FAIL")
	assert.eq(res.fail_reason, "FAIL_ANGLE")
end

return M
