local assert = require("tests.assertions")
local math_geo = require("core.math_geo")

local M = {}

function M.back_dodge_is_zero_deg()
	local enemy = { x = 0, y = 10, z = 0 }
	local player = { x = 0, y = 0, z = 0 }
	local dir = { x = 0, y = -1, z = 0 } -- straight away
	local angle = assert.is_ok(math_geo.dodge_angle_deg(enemy, player, dir))
	assert.near(angle, 0, 0.01)
end

function M.perpendicular_dodge_is_ninety_deg()
	local enemy = { x = 0, y = 10, z = 0 }
	local player = { x = 0, y = 0, z = 0 }
	local left = assert.is_ok(math_geo.dodge_angle_deg(enemy, player, { x = -1, y = 0, z = 0 }))
	local right = assert.is_ok(math_geo.dodge_angle_deg(enemy, player, { x = 1, y = 0, z = 0 }))
	assert.near(left, 90, 0.01)
	assert.near(right, 90, 0.01)
end

function M.forward_dodge_is_one_eighty_and_z_is_ignored()
	local enemy = { x = 0, y = 10, z = 50 }
	local player = { x = 0, y = 0, z = -20 }
	local angle = assert.is_ok(math_geo.dodge_angle_deg(enemy, player, { x = 0, y = 1, z = 99 }))
	assert.near(angle, 180, 0.01)
end

function M.degenerate_vectors_return_err()
	assert.is_err(math_geo.dodge_angle_deg({ x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 5 }, { x = 1, y = 0, z = 0 }), "ERR_DEGENERATE_VECTOR")
	assert.is_err(math_geo.dodge_angle_deg({ x = 0, y = 5, z = 0 }, { x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 3 }), "ERR_DEGENERATE_VECTOR")
	assert.is_err(math_geo.normalize_xy({ x = 0 / 0, y = 1, z = 0 }), "ERR_DEGENERATE_VECTOR")
	assert.is_err(math_geo.normalize_xy({ x = math.huge, y = 1, z = 0 }), "ERR_DEGENERATE_VECTOR")
	assert.is_err(math_geo.normalize_xy({ x = "bad", y = 1, z = 0 }), "ERR_DEGENERATE_VECTOR")
	assert.is_err(math_geo.dodge_angle_deg({}, { x = 0, y = 0 }, { x = 1, y = 0 }), "ERR_DEGENERATE_VECTOR")
	assert.is_err(math_geo.dodge_angle_deg({ x = 0, y = 5 }, { x = "bad", y = 0 }, { x = 1, y = 0 }), "ERR_DEGENERATE_VECTOR")
end

function M.rotate_local_to_world_with_nonzero_camera_yaw()
	-- Camera facing +X (east): forward=(1,0,0), right=(0,-1,0) in Z-up RH coordinates.
	-- Local right dodge (1, 0, 0) should map to world (0, -1, 0).
	local fwd = { x = 1, y = 0, z = 0 }
	local world_right = assert.is_ok(math_geo.local_to_world_xy({ x = 1, y = 0, z = 0 }, fwd))
	assert.near(world_right.x, 0, 0.01)
	assert.near(world_right.y, -1, 0.01)

	-- Local back dodge (0, -1, 0) should map to world (-1, 0, 0).
	local world_back = assert.is_ok(math_geo.local_to_world_xy({ x = 0, y = -1, z = 0 }, fwd))
	assert.near(world_back.x, -1, 0.01)
	assert.near(world_back.y, 0, 0.01)

	-- Verify rotated perpendicular dodge against enemy directly ahead at (10,0,0) reads 90 deg.
	local angle = assert.is_ok(math_geo.dodge_angle_deg({ x = 10, y = 0, z = 0 }, { x = 0, y = 0, z = 0 }, world_right))
	assert.near(angle, 90, 0.01)
end

function M.distance_xy_ignores_z()
	assert.near(math_geo.distance_xy({ x = 0, y = 0, z = 0 }, { x = 3, y = 4, z = 100 }), 5.0, 0.001)
end

return M
