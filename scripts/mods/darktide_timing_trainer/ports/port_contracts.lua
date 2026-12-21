--- Narrow consumer-owned port contract validators (ADR-0001).
-- Zero Darktide/DMF types; invoked at the Composition Root (darktide_timing_trainer.lua).
--
-- Port Contracts:
--   clock:
--     now_s() -> number                       Monotonic gameplay time in seconds.
--   gate:
--     game_mode_name() -> string|nil          Active Darktide game mode name.
--     is_local_server() -> boolean|nil        True only when running local host session.
--   spawner:
--     spawn_relative(breed, angle_deg, dist_m, opts) -> Result<unit_id, Err>
--       Spawns an owned minion projected onto navmesh at polar offset from player camera.
--     despawn_unit(unit_id) -> nil            Despawns a single owned unit if alive.
--     despawn_all_owned() -> nil              Despawns every unit owned by this mod only.
--     set_unperceivable_suppressed(bool) -> nil
--       Temporarily suppresses tg_player_unperceivable while a drill is active.
--     is_hook_available(drill_id) -> boolean  False when patch drift disabled that drill's hook.
--   player:
--     get_state() -> Result<PlayerSnapshot, Err>
--     release_disable(unit_id|nil, state_name) -> Result<boolean, Err>
--     restore_resources() -> Result<boolean, Err>
--     raycast_clearance(dir_vec, dist_m) -> boolean
--   hud:
--     render(summary, hud_opts) -> nil
--     notify(message_key, params|nil) -> nil
--     set_visible(bool) -> nil
--   diagnostics:
--     emit_rep(wide_event) -> nil             Receives one fresh OBS-1 wide event per completed rep.
--     log(level, code, message) -> nil
--   settings:
--     get_saved() -> table
--     set_saved(key, value) -> nil

local Result = require("core.result")

local port_contracts = {}

local REQUIRED_METHODS = {
	clock = { "now_s" },
	gate = { "game_mode_name", "is_local_server" },
	spawner = { "spawn_relative", "despawn_unit", "despawn_all_owned", "set_unperceivable_suppressed", "is_hook_available" },
	player = { "get_state", "release_disable", "restore_resources", "raycast_clearance" },
	hud = { "render", "notify", "set_visible" },
	diagnostics = { "emit_rep", "log" },
	settings = { "get_saved", "set_saved" },
}

--- Verify that all required ports and methods are present and callable.
-- @param ports table
-- @return Result<boolean, "ERR_INVALID_PORT_CONTRACT">
function port_contracts.validate(ports)
	if type(ports) ~= "table" then
		return Result.err("ERR_INVALID_PORT_CONTRACT", "ports table required")
	end
	for port_name, methods in pairs(REQUIRED_METHODS) do
		local p = ports[port_name]
		if type(p) ~= "table" then
			return Result.err("ERR_INVALID_PORT_CONTRACT", "missing port: " .. port_name)
		end
		for _, method_name in ipairs(methods) do
			if type(p[method_name]) ~= "function" then
				return Result.err("ERR_INVALID_PORT_CONTRACT", string.format("port '%s' missing method '%s'", port_name, method_name))
			end
		end
	end
	return Result.ok(true)
end

return port_contracts
