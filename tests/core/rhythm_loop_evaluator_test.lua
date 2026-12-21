local assert = require("tests.assertions")
local catalog = require("core.drill_catalog")
local options = require("core.options")
local RhythmLoop = require("core.evaluators.rhythm_loop_evaluator")

local function make_eval(drill_id, overrides)
	local spec = assert.is_ok(catalog.get(drill_id))
	local opts = assert.is_ok(options.resolve({ preset = spec.preset_defaults, runtime = overrides }))
	return RhythmLoop.new(spec, opts.evaluator, 1, 300)
end

local M = {}

function M.chaos_spawn_survives_full_loop_passes_clean()
	local ev = make_eval("chaos_spawn", { loop_duration_s = 30 })
	assert.eq(ev:tick(10.0), nil)
	assert.eq(ev:handle_event({ kind = "player_blocked", t = 15.0, unit_id = 300, block_broken = false, is_parry_block = true }), nil)
	assert.eq(ev:handle_event({ kind = "player_dodge", t = 20.0, consecutive_dodges = 3, dr_start = 2 }), nil)
	assert.eq(ev:tick(39.9), nil)
	local res = ev:tick(40.0)
	assert.truthy(res)
	assert.eq(res.grade, "CLEAN")
	assert.eq(res.counter_type, "SURVIVED")
	assert.near(res.delta_ms, 30000, 1)
	assert.eq(#res.advisory_tags, 2) -- PARRY_CHAIN and DODGE_FATIGUE
end

function M.beast_of_nurgle_vomit_buff_fails_immediately()
	local ev = make_eval("beast_of_nurgle", {})
	ev:tick(10.0)
	local res = ev:handle_event({ kind = "player_buff_applied", t = 14.0, buff_name = "chaos_beast_of_nurgle_hit_by_vomit" })
	assert.truthy(res)
	assert.eq(res.grade, "FAIL")
	assert.eq(res.fail_reason, "FAIL_HIT")
	assert.eq(res.advisory_tags[1], "VOMIT_SLIME")
end

function M.daemonhost_guard_break_and_hp_damage_fail()
	local ev1 = make_eval("daemonhost", {})
	ev1:tick(10.0)
	local r1 = ev1:handle_event({ kind = "player_blocked", t = 12.0, unit_id = 300, block_broken = true })
	assert.eq(r1.grade, "FAIL")
	assert.eq(r1.fail_reason, "FAIL_GUARD_BREAK")

	local ev2 = make_eval("rager_combo", { strict_zero_hp = true })
	ev2:tick(10.0)
	local r2 = ev2:handle_event({ kind = "player_damaged", t = 12.0, unit_id = 300, hp_damage = 12, toughness_damage = 0 })
	assert.eq(r2.grade, "FAIL")
	assert.eq(r2.fail_reason, "FAIL_HIT")
end

function M.bulwark_shield_open_window_tags_advisory()
	local ev = make_eval("bulwark_bait", { loop_duration_s = 15 })
	ev:tick(10.0)
	assert.eq(ev:handle_event({ kind = "attack_resolved", t = 11.0, unit_id = 300, outcome = "shield_open" }), nil)
	assert.eq(ev:handle_event({ kind = "attack_resolved", t = 12.5, unit_id = 300, outcome = "shield_close" }), nil)
	local res = ev:tick(25.0)
	assert.eq(res.grade, "CLEAN")
	assert.eq(res.advisory_tags[1], "SHIELD_OPEN")
end

function M.post_resolution_idempotency_and_non_finite_tick()
	local ev = make_eval("chaos_spawn", { loop_duration_s = 15, strict_zero_hp = false })
	assert.eq(ev:tick(nil), nil)
	assert.eq(ev:tick(0 / 0), nil)
	assert.eq(ev:tick(math.huge), nil)
	assert.eq(ev:tick(10.0), nil)
	-- strict_zero_hp = false allows HP damage
	assert.eq(ev:handle_event({ kind = "player_damaged", t = 12.0, unit_id = 300, hp_damage = 10 }), nil)
	-- Non-beast ignores vomit buff
	assert.eq(ev:handle_event({ kind = "player_buff_applied", t = 13.0, buff_name = "chaos_beast_of_nurgle_hit_by_vomit" }), nil)
	local res = ev:tick(25.0)
	assert.eq(res.grade, "CLEAN")
	assert.eq(ev:tick(30.0), nil)
	assert.eq(ev:handle_event({ kind = "player_disabled", t = 31.0, unit_id = 300 }), nil)
end

return M
