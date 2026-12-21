--- Windows Psykhanium Pre-Phase-1 Spike Helper (SPK-1..4).
-- Run manually in Psykhanium once on Windows to verify the 4 runtime unknowns:
--   SPK-1: netted / knocked_down _check_transition release restores 1P camera & weapon slot.
--   SPK-2: Whether set_invulnerable(true) suppresses PlayerUnitHealthExtension.add_damage callbacks.
--   SPK-3: Whether ShootingRangeSteps.enemies_loop ambient enemies aggro when tg_player_unperceivable is removed.
--   SPK-4: renegade_twin_captain_two display name & chaos_daemonhost Psykhanium aggro behavior.
--
-- Usage: Paste or require from DMF dev console inside shooting_range only.

local M = {}

function M.run_checks(mod)
	local gm = Managers.state and Managers.state.game_mode and Managers.state.game_mode:game_mode_name()
	if gm ~= "shooting_range" then
		mod:echo("[DTT SPIKE] Must be inside shooting_range (got " .. tostring(gm) .. ")")
		return
	end

	-- SPK-4a: Confirm Twin localization
	local Breeds = require("scripts/settings/breed/breeds")
	for _, bname in ipairs({ "renegade_twin_captain", "renegade_twin_captain_two" }) do
		local b = Breeds[bname]
		local key = b and b.display_name
		local loc = key and Localize(key) or "missing"
		mod:echo(string.format("[SPK-4] %s -> display_name=%s (localized=%s)", bname, tostring(key), tostring(loc)))
	end

	-- SPK-2: Report current invulnerability state
	local pm = Managers.player:local_player(1)
	local unit = pm and pm.player_unit
	local h_ext = unit and ScriptUnit.has_extension(unit, "health_system")
	if h_ext then
		mod:echo("[SPK-2] player is_invulnerable=" .. tostring(h_ext:is_invulnerable()))
	end

	-- SPK-3: Report tg_player_unperceivable status
	local scenario_sys = Managers.state and Managers.state.extension and Managers.state.extension:system("scripted_scenario_system")
	if unit and scenario_sys and scenario_sys.has_scenario_buff then
		mod:echo("[SPK-3] has tg_player_unperceivable=" .. tostring(scenario_sys:has_scenario_buff(unit, "tg_player_unperceivable")))
	end

	mod:echo("[DTT SPIKE] Static probes done. Test netted release (SPK-1) with /dtt start trapper.")
end

return M
