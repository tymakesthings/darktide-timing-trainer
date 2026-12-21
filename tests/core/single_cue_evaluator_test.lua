local assert = require("tests.assertions")
local catalog = require("core.drill_catalog")
local options = require("core.options")
local SingleCue = require("core.evaluators.single_cue_evaluator")

local function make_eval(drill_id, overrides)
	local spec = assert.is_ok(catalog.get(drill_id))
	local opts = assert.is_ok(options.resolve({ preset = spec.preset_defaults, runtime = overrides }))
	return SingleCue.new(spec, opts.evaluator, 1, 100)
end

local M = {}

function M.trapper_clean_perpendicular_dodge()
	local ev = make_eval("trapper", { ping_buffer_ms = 80 })
	ev:handle_event({
		kind = "cue_started",
		t = 10.0,
		unit_id = 100,
		breed_name = "renegade_netgunner",
		enemy_pos = { x = 0, y = 9, z = 0 },
		window_start_ms = 350,
		window_end_ms = 1150,
	})
	ev:handle_event({
		kind = "player_dodge",
		t = 10.50, -- 500ms delta, 650ms slack >= 80ms
		player_pos = { x = 0, y = 0, z = 0 },
		dodge_dir = { x = 1, y = 0, z = 0 },
		is_slide = false,
		consecutive_dodges = 1,
		dr_start = 2,
	})
	local res = ev:handle_event({ kind = "attack_resolved", t = 11.2, unit_id = 100, outcome = "missed" })
	assert.truthy(res)
	assert.eq(res.grade, "CLEAN")
	assert.eq(res.counter_type, "DODGE")
	assert.near(res.delta_ms, 500, 0.5)
	assert.near(res.dodge_angle_deg, 90, 0.1)
	assert.near(res.ping_slack_ms, 650, 0.5)
end

function M.trapper_back_dodge_fails_angle_even_if_missed()
	local ev = make_eval("trapper", { ping_buffer_ms = 0 })
	ev:handle_event({
		kind = "cue_started",
		t = 10.0,
		unit_id = 100,
		breed_name = "renegade_netgunner",
		enemy_pos = { x = 0, y = 9, z = 0 },
		window_start_ms = 350,
		window_end_ms = 1150,
	})
	ev:handle_event({
		kind = "player_dodge",
		t = 10.50,
		player_pos = { x = 0, y = 0, z = 0 },
		dodge_dir = { x = 0, y = -1, z = 0 }, -- back dodge = 0 deg
		is_slide = false,
		consecutive_dodges = 1,
		dr_start = 2,
	})
	local res = ev:handle_event({ kind = "attack_resolved", t = 11.2, unit_id = 100, outcome = "missed" })
	assert.eq(res.grade, "FAIL")
	assert.eq(res.fail_reason, "FAIL_ANGLE")
end

function M.trapper_tight_ping_downgrades_clean()
	local ev = make_eval("trapper", { ping_buffer_ms = 80 })
	ev:handle_event({
		kind = "cue_started",
		t = 10.0,
		unit_id = 100,
		breed_name = "renegade_netgunner",
		enemy_pos = { x = 0, y = 9, z = 0 },
		window_start_ms = 350,
		window_end_ms = 1150,
	})
	ev:handle_event({
		kind = "player_dodge",
		t = 11.11, -- 1110ms -> 40ms slack < 80ms
		player_pos = { x = 0, y = 0, z = 0 },
		dodge_dir = { x = -1, y = 0, z = 0 },
		is_slide = false,
		consecutive_dodges = 1,
		dr_start = 2,
	})
	local res = ev:handle_event({ kind = "attack_resolved", t = 11.2, unit_id = 100, outcome = "missed" })
	assert.eq(res.grade, "TIGHT_PING")
	assert.near(res.ping_slack_ms, 40, 0.5)
end

function M.trapper_kill_before_cue_cancels_neutrally()
	local ev = make_eval("trapper", {})
	local res = ev:handle_event({ kind = "enemy_died", t = 10.4, unit_id = 100 })
	assert.truthy(res)
	assert.eq(res.grade, "CANCELLED")
end

function M.crusher_parry_block_passes_and_regular_block_fails_guard_break()
	local ev_parry = make_eval("crusher_overhead", { ping_buffer_ms = 0 })
	ev_parry:handle_event({
		kind = "cue_started",
		t = 10.0,
		unit_id = 100,
		breed_name = "chaos_ogryn_executor",
		enemy_pos = { x = 0, y = 3, z = 0 },
		window_start_ms = 900,
		window_end_ms = 1440,
		is_unblockable = true,
	})
	ev_parry:handle_event({
		kind = "player_blocked",
		t = 11.30,
		unit_id = 100,
		block_broken = false,
		is_perfect_block = true,
		is_parry_block = true,
	})
	local res_parry = ev_parry:handle_event({ kind = "attack_resolved", t = 11.47, unit_id = 100, outcome = "missed" })
	assert.eq(res_parry.grade, "CLEAN")
	assert.eq(res_parry.counter_type, "PARRY")

	local ev_gb = make_eval("crusher_overhead", { ping_buffer_ms = 0 })
	ev_gb:handle_event({
		kind = "cue_started",
		t = 10.0,
		unit_id = 100,
		breed_name = "chaos_ogryn_executor",
		enemy_pos = { x = 0, y = 3, z = 0 },
		window_start_ms = 900,
		window_end_ms = 1440,
		is_unblockable = true,
	})
	local res_gb = ev_gb:handle_event({
		kind = "player_blocked",
		t = 11.30,
		unit_id = 100,
		block_broken = true,
		is_perfect_block = false,
		is_parry_block = false,
	})
	assert.eq(res_gb.grade, "FAIL")
	assert.eq(res_gb.fail_reason, "FAIL_GUARD_BREAK")
end

function M.blocking_non_blockable_trapper_does_not_lock_out_dodge()
	local ev = make_eval("trapper", { ping_buffer_ms = 0 })
	ev:handle_event({
		kind = "cue_started",
		t = 10.0,
		unit_id = 100,
		breed_name = "renegade_netgunner",
		enemy_pos = { x = 0, y = 9, z = 0 },
		window_start_ms = 350,
		window_end_ms = 1150,
	})
	-- Player briefly holds block before dodging
	ev:handle_event({ kind = "player_blocked", t = 10.2, unit_id = 100, block_broken = false, is_perfect_block = false, is_parry_block = false })
	ev:handle_event({
		kind = "player_dodge",
		t = 10.6,
		player_pos = { x = 0, y = 0, z = 0 },
		dodge_dir = { x = 1, y = 0, z = 0 },
		is_slide = false,
		consecutive_dodges = 1,
		dr_start = 2,
	})
	local res = ev:handle_event({ kind = "attack_resolved", t = 11.2, unit_id = 100, outcome = "missed" })
	assert.eq(res.grade, "CLEAN")
	assert.eq(res.counter_type, "DODGE")
end

function M.mid_rep_enemy_death_resolves_cancelled_no_deadlock()
	local ev = make_eval("trapper", {})
	ev:handle_event({
		kind = "cue_started",
		t = 10.0,
		unit_id = 100,
		breed_name = "renegade_netgunner",
		enemy_pos = { x = 0, y = 9, z = 0 },
		window_start_ms = 350,
		window_end_ms = 1150,
	})
	local res = ev:handle_event({ kind = "enemy_died", t = 10.3, unit_id = 100 })
	assert.truthy(res)
	assert.eq(res.grade, "CANCELLED")
end

function M.early_dodge_preserves_fail_early_over_fail_angle()
	local ev = make_eval("trapper", { ping_buffer_ms = 0 })
	ev:handle_event({
		kind = "cue_started",
		t = 10.0,
		unit_id = 100,
		breed_name = "renegade_netgunner",
		enemy_pos = { x = 0, y = 9, z = 0 },
		window_start_ms = 350,
		window_end_ms = 1150,
	})
	ev:handle_event({
		kind = "player_dodge",
		t = 10.1, -- too early AND back-dodge
		player_pos = { x = 0, y = 0, z = 0 },
		dodge_dir = { x = 0, y = -1, z = 0 },
		is_slide = false,
		consecutive_dodges = 3,
		dr_start = 2,
	})
	local res = ev:handle_event({ kind = "attack_resolved", t = 11.2, unit_id = 100, outcome = "missed" })
	assert.eq(res.grade, "FAIL")
	assert.eq(res.fail_reason, "FAIL_EARLY")
end

function M.duplicate_fatigue_dodges_tag_once()
	local ev = make_eval("trapper", { ping_buffer_ms = 0 })
	ev:handle_event({ kind = "cue_started", t = 10.0, unit_id = 100, breed_name = "renegade_netgunner", enemy_pos = { x = 0, y = 9, z = 0 }, window_start_ms = 350, window_end_ms = 1150 })
	ev:handle_event({ kind = "player_dodge", t = 10.5, player_pos = { x = 0, y = 0, z = 0 }, dodge_dir = { x = 1, y = 0, z = 0 }, is_slide = false, consecutive_dodges = 3, dr_start = 2 })
	ev:handle_event({ kind = "player_dodge", t = 10.8, player_pos = { x = 1, y = 0, z = 0 }, dodge_dir = { x = 1, y = 0, z = 0 }, is_slide = false, consecutive_dodges = 4, dr_start = 2 })
	local res = ev:handle_event({ kind = "attack_resolved", t = 11.2, unit_id = 100, outcome = "missed" })
	assert.eq(#res.advisory_tags, 1)
	assert.eq(res.advisory_tags[1], "DODGE_FATIGUE")
end

function M.ranged_volley_requires_slide()
	local ev = make_eval("ranged_volley", { ping_buffer_ms = 0 })
	ev:handle_event({ kind = "cue_started", t = 10.0, unit_id = 100, breed_name = "cultist_assault", enemy_pos = { x = 0, y = 12, z = 0 }, window_start_ms = 100, window_end_ms = 700 })
	ev:handle_event({ kind = "player_dodge", t = 10.3, player_pos = { x = 0, y = 0, z = 0 }, dodge_dir = { x = 1, y = 0, z = 0 }, is_slide = false, consecutive_dodges = 1, dr_start = 2 })
	local res = ev:handle_event({ kind = "attack_resolved", t = 10.8, unit_id = 100, outcome = "missed" })
	assert.eq(res.grade, "FAIL")
	assert.eq(res.fail_reason, "FAIL_NO_SLIDE")
end

function M.blind_backstab_accepts_block_and_unblockable_fails_without_block_broken()
	local ev = make_eval("blind_backstab", { ping_buffer_ms = 0 })
	ev:handle_event({ kind = "cue_started", t = 10.0, unit_id = 100, breed_name = "chaos_poxwalker", enemy_pos = { x = 0, y = -2, z = 0 }, window_start_ms = 0, window_end_ms = 900 })
	ev:handle_event({ kind = "player_blocked", t = 10.3, unit_id = 100, block_broken = false, is_perfect_block = false, is_parry_block = false })
	local res = ev:handle_event({ kind = "attack_resolved", t = 10.6, unit_id = 100, outcome = "missed" })
	assert.eq(res.grade, "CLEAN")
	assert.eq(res.counter_type, "BLOCK")

	local ev_unb = make_eval("crusher_overhead", { ping_buffer_ms = 0 })
	ev_unb:handle_event({ kind = "cue_started", t = 10.0, unit_id = 100, breed_name = "chaos_ogryn_executor", enemy_pos = { x = 0, y = 3, z = 0 }, window_start_ms = 900, window_end_ms = 1440, is_unblockable = true })
	local res_unb = ev_unb:handle_event({ kind = "player_blocked", t = 11.2, unit_id = 100, block_broken = false, is_perfect_block = false, is_parry_block = false })
	assert.eq(res_unb.grade, "FAIL")
	assert.eq(res_unb.fail_reason, "FAIL_GUARD_BREAK")
end

function M.player_damaged_and_attack_resolved_hit_fail()
	local ev1 = make_eval("trapper", {})
	ev1:handle_event({ kind = "cue_started", t = 10.0, unit_id = 100, breed_name = "renegade_netgunner", enemy_pos = { x = 0, y = 9, z = 0 }, window_start_ms = 350, window_end_ms = 1150 })
	local r1 = ev1:handle_event({ kind = "player_damaged", t = 10.9, unit_id = 100, hp_damage = 15, toughness_damage = 0 })
	assert.eq(r1.grade, "FAIL")
	assert.eq(r1.fail_reason, "FAIL_HIT")

	local ev2 = make_eval("trapper", {})
	ev2:handle_event({ kind = "cue_started", t = 10.0, unit_id = 100, breed_name = "renegade_netgunner", enemy_pos = { x = 0, y = 9, z = 0 }, window_start_ms = 350, window_end_ms = 1150 })
	local r2 = ev2:handle_event({ kind = "attack_resolved", t = 11.2, unit_id = 100, outcome = "hit" })
	assert.eq(r2.grade, "FAIL")
	assert.eq(r2.fail_reason, "FAIL_HIT")
end

return M
