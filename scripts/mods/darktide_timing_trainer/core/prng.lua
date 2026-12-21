--- Deterministic linear congruential PRNG for reproducible tests and cue jitter.
-- Zero ambient globals (no math.random / os.time).

local validators = require("core.validators")

local PRNG = {}
PRNG.__index = PRNG

local MODULUS = 2147483647 -- 2^31 - 1
local MULTIPLIER = 48271

--- Create a new deterministic PRNG instance from an integer seed.
-- Non-finite or non-positive seeds safely default to 1.
-- @param seed number|nil Integer seed (defaults to 1)
function PRNG.new(seed)
	local num = tonumber(seed)
	if not validators.is_finite_number(num) then
		num = 1
	end
	local s = math.floor(num) % MODULUS
	if s <= 0 then
		s = 1
	end
	return setmetatable({ _state = s }, PRNG)
end

--- Return a uniform float in [0, 1).
function PRNG:next_float()
	self._state = (self._state * MULTIPLIER) % MODULUS
	return (self._state - 1) / (MODULUS - 1)
end

--- Return a uniform float in [min_val, max_val].
function PRNG:range(min_val, max_val)
	if max_val <= min_val then
		return min_val
	end
	return min_val + (max_val - min_val) * self:next_float()
end

return PRNG
