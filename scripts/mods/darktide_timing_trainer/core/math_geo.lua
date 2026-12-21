--- Pure horizontal (XY) geometry utilities over plain { x, y, z } vectors.
-- Never uses Stingray Vector3/Quaternion globals (INV-2).

local Result = require("core.result")
local validators = require("core.validators")

local math_geo = {}

local EPSILON = 0.001
local RAD_TO_DEG = 180 / math.pi

local function clamp(x, lo, hi)
	if x < lo then
		return lo
	end
	if x > hi then
		return hi
	end
	return x
end

local function is_valid_xy(v)
	return type(v) == "table" and validators.is_finite_number(v.x) and validators.is_finite_number(v.y)
end

local function len_xy(v)
	return math.sqrt(v.x * v.x + v.y * v.y)
end

--- Horizontal XY distance between two plain vectors.
-- Precondition: a and b have finite numeric .x and .y fields.
-- @return number Non-negative distance in meters
function math_geo.distance_xy(a, b)
	local dx = a.x - b.x
	local dy = a.y - b.y
	return math.sqrt(dx * dx + dy * dy)
end

--- Normalize the XY projection of a plain vector.
-- @return Result<table, "ERR_DEGENERATE_VECTOR">
function math_geo.normalize_xy(v)
	if not is_valid_xy(v) then
		return Result.err("ERR_DEGENERATE_VECTOR", "vector coordinates must be finite numbers")
	end
	local l = len_xy(v)
	if not validators.is_finite_number(l) or l < EPSILON then
		return Result.err("ERR_DEGENERATE_VECTOR", "zero-length XY vector")
	end
	return Result.ok({ x = v.x / l, y = v.y / l, z = 0 })
end

--- Rotate an input-local dodge direction (x=strafe right, y=forward/back) into world XY space
-- using the player's flat camera forward vector (right-handed Z-up: right = forward x up).
-- @return Result<table, "ERR_DEGENERATE_VECTOR">
function math_geo.local_to_world_xy(local_dir, camera_forward)
	local fwd_res = math_geo.normalize_xy(camera_forward)
	if not fwd_res.ok then
		return fwd_res
	end
	if not is_valid_xy(local_dir) then
		return Result.err("ERR_DEGENERATE_VECTOR", "local_dir coordinates must be finite numbers")
	end
	local fwd = fwd_res.value
	-- Z-up right-handed: cross(fwd, (0,0,1)) = (fwd.y, -fwd.x, 0)
	local right_x = fwd.y
	local right_y = -fwd.x
	return math_geo.normalize_xy({
		x = right_x * local_dir.x + fwd.x * local_dir.y,
		y = right_y * local_dir.x + fwd.y * local_dir.y,
		z = 0,
	})
end

--- Horizontal angle in degrees between world dodge direction and away-from-enemy vector.
-- 0 deg = straight away (back-dodge), 90 deg = pure perpendicular, 180 deg = toward enemy.
-- @return Result<number, "ERR_DEGENERATE_VECTOR">
function math_geo.dodge_angle_deg(enemy_pos, player_pos, world_dodge_dir)
	if not is_valid_xy(enemy_pos) or not is_valid_xy(player_pos) then
		return Result.err("ERR_DEGENERATE_VECTOR", "positions must have finite numeric x/y coordinates")
	end
	local away_res = math_geo.normalize_xy({
		x = player_pos.x - enemy_pos.x,
		y = player_pos.y - enemy_pos.y,
		z = 0,
	})
	if not away_res.ok then
		return away_res
	end
	local move_res = math_geo.normalize_xy(world_dodge_dir)
	if not move_res.ok then
		return move_res
	end
	local away = away_res.value
	local move = move_res.value
	local dot = clamp(away.x * move.x + away.y * move.y, -1.0, 1.0)
	return Result.ok(math.acos(dot) * RAD_TO_DEG)
end

return math_geo
