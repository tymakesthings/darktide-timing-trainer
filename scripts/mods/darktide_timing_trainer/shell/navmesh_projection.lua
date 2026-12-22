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

local MIN_FLAT_LEN_SQ = 1e-6

--- Return a valid Stingray Vector3 without masking arbitrary userdata types.
local function require_vec3(v)
	if v == nil then
		return nil, "nil"
	end
	if type(v) == "table" then
		local x, y, z = v.x, v.y, v.z
		if type(x) == "number" and type(y) == "number" and type(z) == "number" then
			return Vector3(x, y, z), nil
		end
		return nil, "table"
	end
	if Vector3.is_valid(v) then
		return v, nil
	end
	local ok_unbox, unboxed = pcall(Vector3Box.unbox, v)
	if ok_unbox and unboxed ~= nil and Vector3.is_valid(unboxed) then
		return unboxed, nil
	end
	return nil, type(v)
end

--- Compute a safe navmesh spawn position and look-at-player rotation.
-- @param player_pos Vector3|Vector3Box|{x,y,z}
-- @param camera_forward Vector3|Vector3Box|{x,y,z} Flat forward direction
-- @param angle_deg number Polar angle relative to camera forward (0 = front, 180 = rear)
-- @param dist_m number Desired horizontal distance in meters
-- @return Result<{ position = Vector3, rotation = Quaternion }, "ERR_NO_NAVMESH_POSITION">
function M.project(player_pos, camera_forward, angle_deg, dist_m)
	local nav_world = Managers and Managers.state and Managers.state.nav_mesh and Managers.state.nav_mesh:nav_world()
	if not nav_world then
		return Result.err("ERR_NO_NAVMESH_POSITION", "nav_world unavailable")
	end

	local p_pos, p_err = require_vec3(player_pos)
	if not p_pos then
		return Result.err("ERR_NO_NAVMESH_POSITION", "invalid player_pos (" .. tostring(p_err) .. ")")
	end
	local cam_fwd, c_err = require_vec3(camera_forward)
	if not cam_fwd then
		return Result.err("ERR_NO_NAVMESH_POSITION", "invalid camera_forward (" .. tostring(c_err) .. ")")
	end

	local flat_raw = Vector3.flat(cam_fwd)
	local flat_fwd = Vector3.length_squared(flat_raw) >= MIN_FLAT_LEN_SQ and Vector3.normalize(flat_raw) or Vector3.forward()
	for i = 1, #FALLBACK_OFFSETS_DEG do
		local total_rad = math.rad(angle_deg + FALLBACK_OFFSETS_DEG[i])
		local rot = Quaternion.axis_angle(Vector3.up(), total_rad)
		local dir = Quaternion.rotate(rot, flat_fwd)
		local candidate = Vector3.add(p_pos, Vector3.multiply(dir, dist_m))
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
			local look_raw = Vector3.flat(Vector3.subtract(p_pos, projected))
			local look_dir = Vector3.length_squared(look_raw) >= MIN_FLAT_LEN_SQ and Vector3.normalize(look_raw) or Vector3.multiply(dir, -1)
			local look_rot = Quaternion.look(look_dir, Vector3.up())
			return Result.ok({ position = projected, rotation = look_rot })
		end
	end

	return Result.err("ERR_NO_NAVMESH_POSITION", "no valid navmesh point across fallback angles")
end

return M
