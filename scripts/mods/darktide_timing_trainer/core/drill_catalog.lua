--- Declarative catalog of all 23 V1 timing drills (spec/02-drill-catalog.md).
-- Breed names and lag-comp factors are sourced from Darktide 1.14.3 (185d23f0).
-- Default angles, distances, windows, and mastery streaks are tunable coaching presets.

local Result = require("core.result")

local drill_catalog = {}

local DRILLS = {
	-- Phase 1 — Archetype 1 (SINGLE_CUE) & Archetype 2 (INTERCEPT_PUSH)
	{
		id = "trapper",
		phase = 1,
		archetype = "SINGLE_CUE",
		display_name_key = "drill_trapper",
		breeds = { "renegade_netgunner" },
		default_spawn = { angle_preset = "blind_rear", min_dist_m = 8, max_dist_m = 11 },
		preset_defaults = { angle_preset = "blind_rear" },
		comp_factor = 0.0, -- zero dodge linger on incapacitating_net
		require_perp_angle = true,
		allow_parry = false,
		require_slide = false,
		mastery_streak = 10,
	},
	{
		id = "hound",
		phase = 1,
		archetype = "INTERCEPT_PUSH",
		display_name_key = "drill_hound",
		breeds = { "chaos_hound" },
		default_spawn = { angle_preset = "front", min_dist_m = 10, max_dist_m = 13 },
		preset_defaults = { angle_preset = "front" },
		comp_factor = 0.5, -- 0.5 * lag_compensation_rewind_s in bt_chaos_hound_leap_action.lua:487
		require_back_dodge = false,
		mastery_streak = 10,
	},
	{
		id = "armored_hound",
		phase = 1,
		archetype = "INTERCEPT_PUSH",
		display_name_key = "drill_armored_hound",
		breeds = { "chaos_armored_hound" },
		default_spawn = { angle_preset = "front", min_dist_m = 10, max_dist_m = 13 },
		preset_defaults = { angle_preset = "front" },
		comp_factor = 0.5,
		require_back_dodge = false,
		mastery_streak = 10,
	},
	{
		id = "mutant",
		phase = 1,
		archetype = "SINGLE_CUE",
		display_name_key = "drill_mutant",
		breeds = { "cultist_mutant" },
		default_spawn = { angle_preset = "front", min_dist_m = 14, max_dist_m = 18 },
		preset_defaults = { angle_preset = "front" },
		comp_factor = 0.5, -- 0.5 * lag_compensation_rewind_s in bt_mutant_charger_charge_action.lua:348
		require_perp_angle = true,
		allow_parry = false,
		require_slide = false,
		mastery_streak = 10,
	},
	{
		id = "poxburster",
		phase = 1,
		archetype = "INTERCEPT_PUSH",
		display_name_key = "drill_poxburster",
		breeds = { "chaos_poxwalker_bomber" },
		default_spawn = { angle_preset = "front", min_dist_m = 10, max_dist_m = 14 },
		preset_defaults = { angle_preset = "front" },
		comp_factor = 0.0,
		require_back_dodge = true,
		mastery_streak = 8,
	},
	{
		id = "sniper",
		phase = 1,
		archetype = "SINGLE_CUE",
		display_name_key = "drill_sniper",
		breeds = { "renegade_sniper" },
		default_spawn = { angle_preset = "front", min_dist_m = 18, max_dist_m = 25 },
		preset_defaults = { angle_preset = "front" },
		comp_factor = 1.0, -- min(rewind, MAX_LAG_COMPENSATION) in bt_sniper_shoot_action.lua:241
		require_perp_angle = true,
		allow_parry = false,
		require_slide = false,
		mastery_streak = 10,
	},
	{
		id = "plasma_gunner",
		phase = 1,
		archetype = "SINGLE_CUE",
		display_name_key = "drill_plasma_gunner",
		breeds = { "renegade_plasma_gunner" },
		default_spawn = { angle_preset = "front", min_dist_m = 12, max_dist_m = 16 },
		preset_defaults = { angle_preset = "front" },
		comp_factor = 1.0, -- lag_compensation_rewind_s in bt_renegade_plasma_gunner_shoot_action.lua:236
		require_perp_angle = true,
		allow_parry = false,
		require_slide = false,
		mastery_streak = 10,
	},
	{
		id = "crusher_overhead",
		phase = 1,
		archetype = "SINGLE_CUE",
		display_name_key = "drill_crusher_overhead",
		breeds = { "chaos_ogryn_executor" },
		default_spawn = { angle_preset = "front", min_dist_m = 3.5, max_dist_m = 5.0 },
		preset_defaults = { angle_preset = "front" },
		comp_factor = 1.0, -- bt_melee_attack_action.lua:187
		require_perp_angle = false,
		allow_parry = true,
		require_slide = false,
		mastery_streak = 8,
	},
	{
		id = "mauler_overhead",
		phase = 1,
		archetype = "SINGLE_CUE",
		display_name_key = "drill_mauler_overhead",
		breeds = { "renegade_executor" },
		default_spawn = { angle_preset = "front", min_dist_m = 3.5, max_dist_m = 5.0 },
		preset_defaults = { angle_preset = "front" },
		comp_factor = 1.0,
		require_perp_angle = false,
		allow_parry = true,
		require_slide = false,
		mastery_streak = 8,
	},
	{
		id = "blind_backstab",
		phase = 1,
		archetype = "SINGLE_CUE",
		display_name_key = "drill_blind_backstab",
		breeds = { "chaos_poxwalker", "renegade_melee" },
		default_spawn = { angle_preset = "blind_rear", min_dist_m = 2.0, max_dist_m = 3.5 },
		preset_defaults = { angle_preset = "blind_rear" },
		comp_factor = 1.0,
		require_perp_angle = false,
		allow_parry = true,
		allow_block = true,
		require_slide = false,
		mastery_streak = 10,
	},
	{
		id = "ranged_volley",
		phase = 1,
		archetype = "SINGLE_CUE",
		display_name_key = "drill_ranged_volley",
		breeds = { "renegade_rifleman", "cultist_assault" },
		default_spawn = { angle_preset = "front", min_dist_m = 12, max_dist_m = 16 },
		preset_defaults = { angle_preset = "front" },
		comp_factor = 1.0,
		require_perp_angle = false,
		allow_parry = false,
		require_slide = true,
		mastery_streak = 8,
	},

	-- Phase 2 — Archetype 3 (RHYTHM_LOOP)
	{
		id = "chaos_spawn",
		phase = 2,
		archetype = "RHYTHM_LOOP",
		display_name_key = "drill_chaos_spawn",
		breeds = { "chaos_spawn" },
		default_spawn = { angle_preset = "front", min_dist_m = 6, max_dist_m = 8 },
		preset_defaults = { angle_preset = "front", loop_duration_s = 30 },
		comp_factor = 1.0,
		loop_duration_s = 30,
		mastery_streak = 3,
	},
	{
		id = "plague_ogryn",
		phase = 2,
		archetype = "RHYTHM_LOOP",
		display_name_key = "drill_plague_ogryn",
		breeds = { "chaos_plague_ogryn" },
		default_spawn = { angle_preset = "front", min_dist_m = 6, max_dist_m = 10 },
		preset_defaults = { angle_preset = "front", loop_duration_s = 30 },
		comp_factor = 1.0,
		loop_duration_s = 30,
		mastery_streak = 3,
	},
	{
		id = "beast_of_nurgle",
		phase = 2,
		archetype = "RHYTHM_LOOP",
		display_name_key = "drill_beast_of_nurgle",
		breeds = { "chaos_beast_of_nurgle" },
		default_spawn = { angle_preset = "front", min_dist_m = 8, max_dist_m = 10 },
		preset_defaults = { angle_preset = "front", loop_duration_s = 30 },
		comp_factor = 0.0,
		loop_duration_s = 30,
		mastery_streak = 3,
	},
	{
		id = "daemonhost",
		phase = 2,
		archetype = "RHYTHM_LOOP",
		display_name_key = "drill_daemonhost",
		breeds = { "chaos_daemonhost" },
		default_spawn = { angle_preset = "front", min_dist_m = 5, max_dist_m = 7 },
		preset_defaults = { angle_preset = "front", loop_duration_s = 30 },
		comp_factor = 1.0,
		loop_duration_s = 30,
		mastery_streak = 3,
	},
	{
		id = "twin_rinda",
		phase = 2,
		archetype = "RHYTHM_LOOP",
		display_name_key = "drill_twin_rinda",
		breeds = { "renegade_twin_captain_two" },
		default_spawn = { angle_preset = "front", min_dist_m = 6, max_dist_m = 8 },
		preset_defaults = { angle_preset = "front", loop_duration_s = 30 },
		comp_factor = 1.0,
		loop_duration_s = 30,
		mastery_streak = 3,
	},
	{
		id = "scab_captain",
		phase = 2,
		archetype = "RHYTHM_LOOP",
		display_name_key = "drill_scab_captain",
		breeds = { "renegade_captain" },
		default_spawn = { angle_preset = "front", min_dist_m = 7, max_dist_m = 9 },
		preset_defaults = { angle_preset = "front", loop_duration_s = 30 },
		comp_factor = 1.0,
		loop_duration_s = 30,
		mastery_streak = 3,
	},
	{
		id = "dreg_rager",
		phase = 2,
		archetype = "RHYTHM_LOOP",
		display_name_key = "drill_dreg_rager",
		breeds = { "cultist_berzerker" },
		default_spawn = { angle_preset = "front", min_dist_m = 4, max_dist_m = 6 },
		preset_defaults = { angle_preset = "front", loop_duration_s = 20 },
		comp_factor = 1.0,
		loop_duration_s = 20,
		mastery_streak = 5,
	},
	{
		id = "scab_rager",
		phase = 2,
		archetype = "RHYTHM_LOOP",
		display_name_key = "drill_scab_rager",
		breeds = { "renegade_berzerker" },
		default_spawn = { angle_preset = "front", min_dist_m = 4, max_dist_m = 6 },
		preset_defaults = { angle_preset = "front", loop_duration_s = 20 },
		comp_factor = 1.0,
		loop_duration_s = 20,
		mastery_streak = 5,
	},
	{
		id = "bulwark_bait",
		phase = 2,
		archetype = "RHYTHM_LOOP",
		display_name_key = "drill_bulwark_bait",
		breeds = { "chaos_ogryn_bulwark" },
		default_spawn = { angle_preset = "front", min_dist_m = 3.5, max_dist_m = 5.0 },
		preset_defaults = { angle_preset = "front", loop_duration_s = 20 },
		comp_factor = 1.0,
		loop_duration_s = 20,
		mastery_streak = 5,
	},

	-- Phase 3 — Archetype 4 (MULTI_THREAT)
	{
		id = "audio_roulette",
		phase = 3,
		archetype = "MULTI_THREAT",
		display_name_key = "drill_audio_roulette",
		breeds = { "renegade_netgunner", "chaos_hound", "chaos_poxwalker_bomber", "renegade_sniper", "chaos_poxwalker" },
		default_spawn = { angle_preset = "blind_rear", min_dist_m = 8, max_dist_m = 14 },
		preset_defaults = { angle_preset = "blind_rear", cue_jitter_min_s = 0.2, cue_jitter_max_s = 1.2 },
		threat_pool = {
			{ drill_id = "trapper", weight = 25 },
			{ drill_id = "hound", weight = 25 },
			{ drill_id = "poxburster", weight = 20 },
			{ drill_id = "sniper", weight = 15 },
			{ drill_id = "blind_backstab", weight = 15 },
		},
		mastery_streak = 8,
	},
	{
		id = "crusher_plus_disabler",
		phase = 3,
		archetype = "MULTI_THREAT",
		display_name_key = "drill_crusher_plus_disabler",
		breeds = { "chaos_ogryn_executor", "renegade_netgunner", "chaos_hound" },
		default_spawn = { angle_preset = "front", min_dist_m = 4, max_dist_m = 11 },
		preset_defaults = { angle_preset = "front" },
		concurrent_pairs = {
			primary = "crusher_overhead",
			secondary_pool = { "trapper", "hound" },
		},
		mastery_streak = 5,
	},
	{
		id = "hound_plus_burster",
		phase = 3,
		archetype = "MULTI_THREAT",
		display_name_key = "drill_hound_plus_burster",
		breeds = { "chaos_hound", "chaos_poxwalker_bomber" },
		default_spawn = { angle_preset = "flank_random", min_dist_m = 9, max_dist_m = 12 },
		preset_defaults = { angle_preset = "flank_random" },
		concurrent_pairs = {
			primary = "hound",
			secondary_pool = { "poxburster" },
		},
		mastery_streak = 5,
	},
}

local BY_ID = {}
for i = 1, #DRILLS do
	BY_ID[DRILLS[i].id] = DRILLS[i]
end

--- Look up a drill specification by ID.
-- @param id string
-- @return Result<DrillSpec, "ERR_UNKNOWN_DRILL_ID">
function drill_catalog.get(id)
	local spec = BY_ID[id]
	if not spec then
		return Result.err("ERR_UNKNOWN_DRILL_ID", tostring(id))
	end
	return Result.ok(spec)
end

--- Return an ordered array of all V1 drill specs.
function drill_catalog.list()
	local out = {}
	for i = 1, #DRILLS do
		out[i] = DRILLS[i]
	end
	return out
end

--- Return all V1 drill specs belonging to a delivery phase (1, 2, or 3).
function drill_catalog.list_by_phase(phase)
	local out = {}
	for i = 1, #DRILLS do
		if DRILLS[i].phase == phase then
			out[#out + 1] = DRILLS[i]
		end
	end
	return out
end

return drill_catalog
