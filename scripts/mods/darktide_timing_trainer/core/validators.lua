--- Shared pure validation predicates and closed domain enums (AUD-H4, AUD-M4, AUD-M5).
-- Single source of truth for finite-number checks, error codes, and EvalResult grades.

local validators = {}

validators.ERROR_CODES = {
	ERR_OUTSIDE_SHOOTING_RANGE = true,
	ERR_NOT_LOCAL_SERVER = true,
	ERR_NO_NAVMESH_POSITION = true,
	ERR_UNKNOWN_DRILL_ID = true,
	ERR_INVALID_OPTION = true,
	ERR_HOOK_TARGET_MISSING = true,
	ERR_SPAWN_FAILED = true,
	ERR_PLAYER_UNIT_MISSING = true,
	ERR_DEGENERATE_VECTOR = true,
	ERR_UNSUPPORTED_ARCHETYPE = true,
	ERR_NO_ACTIVE_DRILL = true,
	ERR_INVALID_PORT_CONTRACT = true,
}

validators.VALID_GRADES = {
	CLEAN = true,
	TIGHT_PING = true,
	FAIL = true,
	CANCELLED = true,
}

--- Return true strictly for finite IEEE-754 numbers (rejects nil, non-number, NaN, +/-inf).
function validators.is_finite_number(x)
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

--- Shallow-copy an array table.
function validators.copy_array(src)
	local out = {}
	if type(src) == "table" then
		for i = 1, #src do
			out[i] = src[i]
		end
	end
	return out
end

--- Shallow-copy a map/record table.
function validators.copy_map(src)
	local out = {}
	if type(src) == "table" then
		for k, v in pairs(src) do
			out[k] = v
		end
	end
	return out
end

return validators
