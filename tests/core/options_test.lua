local assert = require("tests.assertions")
local options = require("core.options")

local M = {}

function M.precedence_runtime_gt_drill_gt_preset_gt_saved_gt_default()
	local resolved = assert.is_ok(options.resolve({
		saved_global = { ping_buffer_ms = 40, clutter_count = 5, show_telegraph_timer = true },
		preset = { ping_buffer_ms = 60, angle_preset = "blind_rear" },
		drill_override = { ping_buffer_ms = 100 },
		runtime = { clutter_count = 12 },
	}))

	-- Runtime wins over saved global
	assert.eq(resolved.spawner.clutter_count, 12)
	-- Per-drill override wins over preset and saved global
	assert.eq(resolved.evaluator.ping_buffer_ms, 100)
	-- Preset wins over saved global (M1 fix: presets are never shadowed by DMF defaults)
	assert.eq(resolved.spawner.angle_preset, "blind_rear")
	-- Saved global wins over code defaults
	assert.eq(resolved.hud.show_telegraph_timer, true)
	-- Code defaults apply when unset
	assert.eq(resolved.evaluator.ping_model, "conservative_flat")
end

function M.rejects_out_of_bounds_options()
	assert.is_err(options.validate({ ping_buffer_ms = -20 }), "ERR_INVALID_OPTION")
	assert.is_err(options.validate({ ping_buffer_ms = 500 }), "ERR_INVALID_OPTION")
	assert.is_err(options.validate({ ping_buffer_ms = "fast" }), "ERR_INVALID_OPTION")
	assert.is_err(options.validate({ ping_buffer_ms = 0 / 0 }), "ERR_INVALID_OPTION")
	assert.is_err(options.validate({ ping_buffer_ms = math.huge }), "ERR_INVALID_OPTION")
	assert.is_err(options.validate({ clutter_count = 99 }), "ERR_INVALID_OPTION")
	assert.is_err(options.validate({ ping_model = "magic" }), "ERR_INVALID_OPTION")
	assert.is_err(options.validate({ cue_jitter_min_s = 1.5, cue_jitter_max_s = 0.5 }), "ERR_INVALID_OPTION")
	assert.is_err(options.validate({ ping_bufer_ms = 120 }), "ERR_INVALID_OPTION")
	-- Partial single-field validation of cue_jitter_min_s should pass without comparing to default max
	assert.is_ok(options.validate({ cue_jitter_min_s = 1.5 }))
end

function M.effective_margin_supports_flat_and_compensated_models()
	assert.near(options.effective_margin_ms(80, "conservative_flat", 0.5), 80, 0.01)
	assert.near(options.effective_margin_ms(80, "compensated", 0.5), 40, 0.01)
	assert.near(options.effective_margin_ms(80, "compensated", 1.0), 0, 0.01)
end

return M
