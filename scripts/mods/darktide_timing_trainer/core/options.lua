--- ISP-sliced Options pattern with 5-tier precedence and ValidateOnStart (CFG-1..3).
-- Precedence (highest wins):
--   1. runtime          (session-only chat/keybind overrides)
--   2. drill_override   (explicit per-drill user overrides)
--   3. preset           (drill catalog preset defaults)
--   4. saved_global     (DMF global saved options)
--   5. DEFAULTS         (safe static code defaults)

local Result = require("core.result")
local validators = require("core.validators")

local options = {}

options.VALID_ANGLE_PRESETS = {
	front = true,
	flank_left = true,
	flank_right = true,
	flank_random = true,
	blind_rear = true,
	random_360 = true,
}

options.VALID_PING_MODELS = {
	conservative_flat = true,
	compensated = true,
}

local VALID_ANGLE_PRESETS = options.VALID_ANGLE_PRESETS
local VALID_PING_MODELS = options.VALID_PING_MODELS

local DEFAULTS = {
	-- SpawnerOptions
	angle_preset = "front",
	clutter_count = 0,
	cue_jitter_min_s = 0.0,
	cue_jitter_max_s = 0.8,
	armored_hound_variant = false,
	boss_high_hp = false,
	-- EvaluatorOptions
	ping_model = "conservative_flat",
	ping_buffer_ms = 80,
	min_perp_angle_deg = 55,
	max_back_angle_deg = 45,
	burster_followup_ms = 850,
	auto_rep = true,
	auto_release_delay_s = 0.35,
	inter_rep_delay_s = 2.0,
	reset_resources_between_reps = true,
	loop_duration_s = 30,
	strict_zero_hp = true,
	-- HudOptions
	hud_enabled = true,
	show_telegraph_timer = false,
	hud_scale = 1.0,
	-- DiagnosticsOptions
	ring_buffer_capacity = 256,
	log_reps_to_console = false,
}

local function check_number_range(tbl, key, lo, hi, must_be_int)
	local v = tbl[key]
	if v == nil then
		return nil
	end
	if not validators.is_finite_number(v) then
		return Result.err("ERR_INVALID_OPTION", key .. " must be a finite number")
	end
	if must_be_int and math.floor(v) ~= v then
		return Result.err("ERR_INVALID_OPTION", key .. " must be an integer")
	end
	if v < lo or v > hi then
		return Result.err("ERR_INVALID_OPTION", string.format("%s=%s out of bounds [%s, %s]", key, tostring(v), tostring(lo), tostring(hi)))
	end
	return nil
end

local function check_bool(tbl, key)
	local v = tbl[key]
	if v ~= nil and type(v) ~= "boolean" then
		return Result.err("ERR_INVALID_OPTION", key .. " must be a boolean")
	end
	return nil
end

--- Validate a flat options table (partial or complete) against type, range, and cross-field rules.
-- @param flat table
-- @return Result<boolean, "ERR_INVALID_OPTION">
function options.validate(flat)
	if type(flat) ~= "table" then
		return Result.err("ERR_INVALID_OPTION", "options must be a table")
	end

	for k, _ in pairs(flat) do
		if DEFAULTS[k] == nil then
			return Result.err("ERR_INVALID_OPTION", "unknown option key: " .. tostring(k))
		end
	end

	local err = check_number_range(flat, "ping_buffer_ms", 0, 250, true)
		or check_number_range(flat, "clutter_count", 0, 15, true)
		or check_number_range(flat, "cue_jitter_min_s", 0, 3.0, false)
		or check_number_range(flat, "cue_jitter_max_s", 0, 3.0, false)
		or check_number_range(flat, "min_perp_angle_deg", 30, 85, false)
		or check_number_range(flat, "max_back_angle_deg", 15, 75, false)
		or check_number_range(flat, "burster_followup_ms", 400, 1500, true)
		or check_number_range(flat, "auto_release_delay_s", 0, 1.5, false)
		or check_number_range(flat, "inter_rep_delay_s", 0.5, 5.0, false)
		or check_number_range(flat, "loop_duration_s", 15, 120, false)
		or check_number_range(flat, "hud_scale", 0.7, 1.5, false)
		or check_number_range(flat, "ring_buffer_capacity", 16, 1024, true)
		or check_bool(flat, "armored_hound_variant")
		or check_bool(flat, "boss_high_hp")
		or check_bool(flat, "auto_rep")
		or check_bool(flat, "reset_resources_between_reps")
		or check_bool(flat, "strict_zero_hp")
		or check_bool(flat, "hud_enabled")
		or check_bool(flat, "show_telegraph_timer")
		or check_bool(flat, "log_reps_to_console")

	if err then
		return err
	end

	if flat.angle_preset ~= nil and not VALID_ANGLE_PRESETS[flat.angle_preset] then
		return Result.err("ERR_INVALID_OPTION", "invalid angle_preset: " .. tostring(flat.angle_preset))
	end
	if flat.ping_model ~= nil and not VALID_PING_MODELS[flat.ping_model] then
		return Result.err("ERR_INVALID_OPTION", "invalid ping_model: " .. tostring(flat.ping_model))
	end

	if flat.cue_jitter_min_s ~= nil and flat.cue_jitter_max_s ~= nil then
		if flat.cue_jitter_min_s > flat.cue_jitter_max_s then
			return Result.err("ERR_INVALID_OPTION", "cue_jitter_min_s must be <= cue_jitter_max_s")
		end
	end

	return Result.ok(true)
end

local function merge_into(dst, src)
	if type(src) ~= "table" then
		return nil
	end
	for k, v in pairs(src) do
		if v ~= nil then
			if DEFAULTS[k] == nil then
				return Result.err("ERR_INVALID_OPTION", "unknown option key: " .. tostring(k))
			end
			dst[k] = v
		end
	end
	return nil
end

--- Resolve layered option sources into ISP-sliced option tables.
-- @param layers table { saved_global, preset, drill_override, runtime }
-- @return Result<table, "ERR_INVALID_OPTION">
function options.resolve(layers)
	layers = layers or {}
	local flat = {}
	local merge_err = merge_into(flat, DEFAULTS)
		or merge_into(flat, layers.saved_global)
		or merge_into(flat, layers.preset)
		or merge_into(flat, layers.drill_override)
		or merge_into(flat, layers.runtime)
	if merge_err then
		return merge_err
	end

	local check = options.validate(flat)
	if not check.ok then
		return check
	end

	return Result.ok({
		gate = {
			require_shooting_range = true,
			require_local_server = true,
		},
		spawner = {
			angle_preset = flat.angle_preset,
			clutter_count = flat.clutter_count,
			cue_jitter_min_s = flat.cue_jitter_min_s,
			cue_jitter_max_s = flat.cue_jitter_max_s,
			armored_hound_variant = flat.armored_hound_variant,
			boss_high_hp = flat.boss_high_hp,
		},
		evaluator = {
			ping_model = flat.ping_model,
			ping_buffer_ms = flat.ping_buffer_ms,
			min_perp_angle_deg = flat.min_perp_angle_deg,
			max_back_angle_deg = flat.max_back_angle_deg,
			burster_followup_ms = flat.burster_followup_ms,
			auto_rep = flat.auto_rep,
			auto_release_delay_s = flat.auto_release_delay_s,
			inter_rep_delay_s = flat.inter_rep_delay_s,
			reset_resources_between_reps = flat.reset_resources_between_reps,
			loop_duration_s = flat.loop_duration_s,
			strict_zero_hp = flat.strict_zero_hp,
		},
		hud = {
			hud_enabled = flat.hud_enabled,
			show_telegraph_timer = flat.show_telegraph_timer,
			hud_scale = flat.hud_scale,
		},
		diagnostics = {
			ring_buffer_capacity = flat.ring_buffer_capacity,
			log_reps_to_console = flat.log_reps_to_console,
		},
	})
end

--- Compute effective safety margin in ms according to the active ping model.
-- @param ping_buffer_ms number
-- @param ping_model "conservative_flat"|"compensated"
-- @param comp_factor number|nil Lag-compensation factor in [0, 1] (used only for "compensated")
-- @return number Non-negative effective margin in ms
function options.effective_margin_ms(ping_buffer_ms, ping_model, comp_factor)
	local buf = math.max(0, ping_buffer_ms or 0)
	if ping_model == "compensated" then
		local cf = comp_factor or 0
		if cf < 0 then
			cf = 0
		elseif cf > 1 then
			cf = 1
		end
		return buf * (1 - cf)
	end
	return buf
end

return options
