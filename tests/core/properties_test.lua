local assert = require("tests.assertions")
local PRNG = require("core.prng")
local math_geo = require("core.math_geo")
local catalog = require("core.drill_catalog")
local options = require("core.options")
local SingleCue = require("core.evaluators.single_cue_evaluator")
local InterceptPush = require("core.evaluators.intercept_push_evaluator")
local evaluator_base = require("core.evaluators.evaluator_base")

local M = {}

local GRADE_RANK = {
	FAIL = 1,
	TIGHT_PING = 2,
	CLEAN = 3,
}

function M.dodge_angle_always_in_0_to_180_and_symmetric()
	local rng = PRNG.new(12345)
	for _ = 1, 500 do
		local enemy = { x = rng:range(-20, 20), y = rng:range(-20, 20), z = rng:range(-5, 5) }
		local player = { x = rng:range(-5, 5), y = rng:range(-5, 5), z = rng:range(-5, 5) }
		local dir = { x = rng:range(-1, 1), y = rng:range(-1, 1), z = rng:range(-1, 1) }
		local r = math_geo.dodge_angle_deg(enemy, player, dir)
		if r.ok then
			assert.truthy(r.value >= 0 and r.value <= 180.0001)
			local opp = math_geo.dodge_angle_deg(enemy, player, { x = -dir.x, y = -dir.y, z = dir.z })
			assert.truthy(opp.ok)
			assert.near(r.value + opp.value, 180, 0.05)
		end
	end
end

function M.ping_margin_is_monotonically_tightening_single_cue_and_compensated()
	local rng = PRNG.new(98765)
	local spec = assert.is_ok(catalog.get("mutant")) -- comp_factor = 0.5

	for _ = 1, 500 do
		local model = rng:next_float() < 0.5 and "conservative_flat" or "compensated"
		local p1 = math.floor(rng:range(0, 120))
		local p2 = p1 + math.floor(rng:range(0, 120))
		local resp_offset_s = rng:range(0.38, 1.14)
		local dir = rng:next_float() < 0.7 and { x = 1, y = 0, z = 0 } or { x = 0, y = -1, z = 0 }

		local function run_with(buf_ms)
			local opts = assert.is_ok(options.resolve({ preset = spec.preset_defaults, runtime = { ping_buffer_ms = buf_ms, ping_model = model } }))
			local ev = SingleCue.new(spec, opts.evaluator, 1, 100)
			ev:handle_event({ kind = "cue_started", t = 10.0, unit_id = 100, breed_name = "cultist_mutant", enemy_pos = { x = 0, y = 9, z = 0 }, window_start_ms = 350, window_end_ms = 1150 })
			ev:handle_event({ kind = "player_dodge", t = 10.0 + resp_offset_s, player_pos = { x = 0, y = 0, z = 0 }, dodge_dir = dir, is_slide = false, consecutive_dodges = 1, dr_start = 2 })
			return ev:handle_event({ kind = "attack_resolved", t = 11.5, unit_id = 100, outcome = "missed" })
		end

		local r1 = run_with(p1)
		local r2 = run_with(p2)
		assert.truthy(GRADE_RANK[r2.grade] <= GRADE_RANK[r1.grade], "INV-6 violated on SingleCue")
	end
end

function M.ping_margin_is_monotonically_tightening_intercept_push()
	local rng = PRNG.new(54321)
	local spec = assert.is_ok(catalog.get("hound"))

	for _ = 1, 500 do
		local p1 = math.floor(rng:range(0, 120))
		local p2 = p1 + math.floor(rng:range(0, 120))
		local push_offset_s = rng:range(0.05, 0.49)

		local function run_with(buf_ms)
			local opts = assert.is_ok(options.resolve({ preset = spec.preset_defaults, runtime = { ping_buffer_ms = buf_ms, ping_model = "conservative_flat" } }))
			local ev = InterceptPush.new(spec, opts.evaluator, 1, 200)
			ev:handle_event({ kind = "cue_started", t = 10.0, unit_id = 200, breed_name = "chaos_hound", enemy_pos = { x = 0, y = 4, z = 0 }, expected_impact_t = 10.50 })
			return ev:handle_event({ kind = "enemy_staggered", t = 10.0 + push_offset_s, unit_id = 200, source = "push", distance_m = 3.5 })
		end

		local r1 = run_with(p1)
		local r2 = run_with(p2)
		assert.truthy(GRADE_RANK[r2.grade] <= GRADE_RANK[r1.grade], "INV-6 violated on InterceptPush")
	end
end

function M.determinism_inv5_identical_streams_match()
	local spec = assert.is_ok(catalog.get("trapper"))
	local opts = assert.is_ok(options.resolve({ preset = spec.preset_defaults, runtime = { ping_buffer_ms = 80 } }))
	local stream = {
		{ kind = "cue_started", t = 10.0, unit_id = 100, breed_name = "renegade_netgunner", enemy_pos = { x = 0, y = 9, z = 0 }, window_start_ms = 350, window_end_ms = 1150 },
		{ kind = "player_dodge", t = 10.55, player_pos = { x = 0, y = 0, z = 0 }, dodge_dir = { x = 1, y = 0, z = 0 }, is_slide = false, consecutive_dodges = 1, dr_start = 2 },
		{ kind = "attack_resolved", t = 11.2, unit_id = 100, outcome = "missed" },
	}
	local function run()
		local ev = SingleCue.new(spec, opts.evaluator, 7, 100)
		local out
		for _, e in ipairs(stream) do
			out = ev:handle_event(e) or out
		end
		return out
	end
	local a, b = run(), run()
	assert.eq(a.grade, b.grade)
	assert.eq(a.delta_ms, b.delta_ms)
	assert.eq(a.dodge_angle_deg, b.dodge_angle_deg)
	assert.eq(a.ping_slack_ms, b.ping_slack_ms)
end

function M.grade_margin_fails_closed_when_slack_is_nil()
	local spec = assert.is_ok(catalog.get("hound"))
	local opts = assert.is_ok(options.resolve({ runtime = { ping_buffer_ms = 80, ping_model = "conservative_flat" } }))
	assert.eq(evaluator_base.grade_margin(spec, opts.evaluator, nil), "TIGHT_PING")
	local opts_zero = assert.is_ok(options.resolve({ runtime = { ping_buffer_ms = 0 } }))
	assert.eq(evaluator_base.grade_margin(spec, opts_zero.evaluator, nil), "CLEAN")
end

function M.nil_nan_and_unknown_unit_events_never_throw()
	local rng = PRNG.new(11111)
	local trapper = assert.is_ok(catalog.get("trapper"))
	local hound = assert.is_ok(catalog.get("hound"))
	local opts = assert.is_ok(options.resolve({})).evaluator
	local kinds = { "cue_started", "enemy_died", "attack_resolved", "player_dodge", "player_blocked", "enemy_staggered", "attack_state_changed" }

	for _ = 1, 100 do
		local e1 = SingleCue.new(trapper, opts, 1, 100)
		local e2 = InterceptPush.new(hound, opts, 1, 200)
		e1:handle_event(nil)
		e2:handle_event(nil)
		e1:handle_event({ kind = "cue_started", t = 0 / 0, unit_id = 100 })
		e2:handle_event({ kind = "cue_started", t = math.huge, unit_id = 200 })
		for _ = 1, 5 do
			local ev = {
				kind = kinds[math.floor(rng:range(1, #kinds + 0.999))],
				t = rng:next_float() < 0.2 and nil or rng:range(0, 20),
				unit_id = rng:next_float() < 0.5 and 999 or nil,
				outcome = "missed",
				source = "push",
			}
			e1:handle_event(ev)
			e2:handle_event(ev)
		end
	end
end

return M
