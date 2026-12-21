--- Shell adapter projecting polar spawn offsets onto Darktide's navmesh (SPAWN-2).
-- Tries deterministic fallback azimuth offsets before returning ERR_NO_NAVMESH_POSITION.

local Result = require("core.result")
local NavQueries = require("scripts/utilities/nav_queries")

local M = {}

local FALLBACK_OFFSETS_DEG = { 0, 25, -25, 50, -50, 90, -90, 180 }
local NAV_ABOVE = 2.0
local NAV_BELOW = 3.0
local NAV_LATERAL = 1.5
local NAV_MIN_CLEARANCE = 0.35

--- Compute a safe navmesh spawn position and look-at-player rotation.
-- @param player_pos Vector3
-- @param camera_forward Vector3 Flat forward direction
-- @param angle_deg number Polar angle relative to camera forward (0 = front, 180 = rear)
-- @param dist_m number Desired horizontal distance in meters
-- @return Result<{ position = Vector3, rotation = Quaternion }, "ERR_NO_NAVMESH_POSITION">
function M.project(player_pos, camera_forward, angle_deg, dist_m)
	local nav_world = Managers.state.nav_mesh and Managers.state.nav_mesh:nav_world()
	if not nav_world then
		return Result.err("ERR_NO_NAVMESH_POSITION", "nav_world unavailable")
	end

	local flat_fwd = Vector3.normalize(Vector3.flat(camera_forward))
	for i = 1, #FALLBACK_OFFSETS_DEG do
		local total_rad = math.rad(angle_deg + FALLBACK_OFFSETS_DEG[i])
		local rot = Quaternion.axis_angle(Vector3.up(), total_rad)
		local dir = Quaternion.rotate(rot, flat_fwd)
		local candidate = player_pos + dir * dist_m
		local projected = NavQueries.position_on_mesh_with_outside_position(
			nav_world,
			nil,
			candidate,
			NAV_ABOVE,
			NAV_BELOW,
			NAV_LATERAL,
			NAV_MIN_CLEARANCE
		)
		if projected then
			local look_dir = Vector3.normalize(Vector3.flat(player_pos - projected))
			local look_rot = Quaternion.look(look_dir, Vector3.up())
			return Result.ok({ position = projected, rotation = look_rot })
		end
	end

	return Result.err("ERR_NO_NAVMESH_POSITION", "no valid navmesh point across fallback angles")
end

return M
