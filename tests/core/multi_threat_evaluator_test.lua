local assert = require("tests.assertions")
local catalog = require("core.drill_catalog")
local options = require("core.options")
local SingleCue = require("core.evaluators.single_cue_evaluator")
local InterceptPush = require("core.evaluators.intercept_push_evaluator")
local MultiThreat = require("core.evaluators.multi_threat_evaluator")

local M = {}

function M.crusher_plus_trapper_fails_immediately_if_either_child_fails()
	local combo_spec = assert.is_ok(catalog.get("crusher_plus_disabler"))
	local trapper_spec = assert.is_ok(catalog.get("trapper"))
	local crusher_spec = assert.is_ok(catalog.get("crusher_overhead"))
	local opts = assert.is_ok(options.resolve({ runtime = { ping_buffer_ms = 0 } })).evaluator

	local mt = MultiThreat.new(combo_spec, opts, 1, {
		[101] = SingleCue.new(crusher_spec, opts, 1, 101),
		[102] = SingleCue.new(trapper_spec, opts, 1, 102),
	})

	mt:handle_event({ kind = "cue_started", t = 10.0, unit_id = 102, breed_name = "renegade_netgunner", enemy_pos = { x = 0, y = 9, z = 0 }, window_start_ms = 350, window_end_ms = 1150 })
	local res = mt:handle_event({ kind = "player_disabled", t = 10.9, unit_id = 102, state_name = "netted" })
	assert.truthy(res)
	assert.eq(res.grade, "FAIL")
	assert.eq(res.fail_reason, "FAIL_HIT")
	assert.eq(res.breed_name, "renegade_netgunner")
end

function M.hound_plus_burster_worst_grade_wins_when_both_pass()
	local combo_spec = assert.is_ok(catalog.get("hound_plus_burster"))
	local hound_spec = assert.is_ok(catalog.get("hound"))
	local burster_spec = assert.is_ok(catalog.get("poxburster"))
	local opts = assert.is_ok(options.resolve({ runtime = { ping_buffer_ms = 80 } })).evaluator

	local mt = MultiThreat.new(combo_spec, opts, 1, {
		[201] = InterceptPush.new(hound_spec, opts, 1, 201),
		[202] = InterceptPush.new(burster_spec, opts, 1, 202),
	})

	-- Hound pushed with tight slack (30ms < 80ms -> TIGHT_PING)
	mt:handle_event({ kind = "cue_started", t = 10.0, unit_id = 201, breed_name = "chaos_hound", enemy_pos = { x = 0, y = 4, z = 0 }, expected_impact_t = 10.30 })
	assert.eq(mt:handle_event({ kind = "enemy_staggered", t = 10.27, unit_id = 201, source = "push", distance_m = 3.0 }), nil)

	-- Burster pushed + back-dodged cleanly (250ms slack >= 80ms -> CLEAN)
	mt:handle_event({ kind = "cue_started", t = 10.0, unit_id = 202, breed_name = "chaos_poxwalker_bomber", enemy_pos = { x = 5, y = 0, z = 0 }, expected_impact_t = 10.50 })
	assert.eq(mt:handle_event({ kind = "enemy_staggered", t = 10.25, unit_id = 202, source = "push", distance_m = 3.2 }), nil)
	mt:handle_event({ kind = "player_dodge", t = 10.45, player_pos = { x = 0, y = 0, z = 0 }, dodge_dir = { x = -1, y = 0, z = 0 }, is_slide = false, consecutive_dodges = 1, dr_start = 2 })
	local res = mt:handle_event({ kind = "attack_resolved", t = 11.7, unit_id = 202, outcome = "exploded" })
	assert.truthy(res)
	assert.eq(res.grade, "TIGHT_PING")
	assert.eq(res.counter_type, "MULTI_CLEAR")
end

function M.all_cancelled_empty_children_and_immutability()
	local combo_spec = assert.is_ok(catalog.get("crusher_plus_disabler"))
	local trapper_spec = assert.is_ok(catalog.get("trapper"))
	local opts = assert.is_ok(options.resolve({ runtime = { ping_buffer_ms = 0 } })).evaluator

	-- Empty children resolves CANCELLED instead of hanging
	local empty_mt = MultiThreat.new(combo_spec, opts, 1, nil)
	local empty_res = empty_mt:tick(10.0)
	assert.eq(empty_res.grade, "CANCELLED")
	assert.eq(empty_res.counter_type, "NONE")

	-- Two CANCELLED children -> CANCELLED with counter_type NONE
	local cancel_mt = MultiThreat.new(combo_spec, opts, 2, {
		[1] = SingleCue.new(trapper_spec, opts, 2, 1),
		[2] = SingleCue.new(trapper_spec, opts, 2, 2),
	})
	assert.eq(cancel_mt:handle_event({ kind = "enemy_died", t = 10.0, unit_id = 1 }), nil)
	local r = cancel_mt:handle_event({ kind = "enemy_died", t = 10.1, unit_id = 2 })
	assert.eq(r.grade, "CANCELLED")
	assert.eq(r.counter_type, "NONE")
	r.advisory_tags[1] = "MUTATED"
	assert.eq(#cancel_mt._advisory_tags, 0)
end

function M.multi_threat_tick_drives_rhythm_child()
	local combo_spec = assert.is_ok(catalog.get("crusher_plus_disabler"))
	local boss_spec = assert.is_ok(catalog.get("chaos_spawn"))
	local RhythmLoop = require("core.evaluators.rhythm_loop_evaluator")
	local opts = assert.is_ok(options.resolve({ runtime = { loop_duration_s = 15 } })).evaluator
	local mt = MultiThreat.new(combo_spec, opts, 3, {
		[10] = RhythmLoop.new(boss_spec, opts, 3, 10),
	})
	assert.eq(mt:tick(10.0), nil)
	local res = mt:tick(25.0)
	assert.truthy(res)
	assert.eq(res.grade, "CLEAN")
	assert.eq(res.counter_type, "MULTI_CLEAR")
end

return M
