--- Pure environment policy gate (INV-1, ADR-0002).
-- Permits drill execution ONLY in "shooting_range" on a local host server.

local Result = require("core.result")

local policy_gate = {}

--- Verify that the current game mode and session authority allow training drills.
-- @param game_mode_name string|nil Value from game_mode:game_mode_name()
-- @param is_local_server boolean|nil Value from game_session:is_server()
-- @return Result<boolean, "ERR_OUTSIDE_SHOOTING_RANGE"|"ERR_NOT_LOCAL_SERVER">
function policy_gate.check(game_mode_name, is_local_server)
	if game_mode_name ~= "shooting_range" then
		return Result.err("ERR_OUTSIDE_SHOOTING_RANGE", "mode=" .. tostring(game_mode_name))
	end
	if is_local_server ~= true then
		return Result.err("ERR_NOT_LOCAL_SERVER", "local server required")
	end
	return Result.ok(true)
end

return policy_gate
