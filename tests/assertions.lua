--- Minimal assertion utilities for the offline LuaJIT test suite.
-- Throws structured errors with context labels on assertion failure.

local M = {}

function M.eq(actual, expected, msg)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", msg or "assert.eq", tostring(expected), tostring(actual)), 2)
	end
end

function M.truthy(value, msg)
	if not value then
		error(string.format("%s: expected truthy value, got %s", msg or "assert.truthy", tostring(value)), 2)
	end
end

function M.falsy(value, msg)
	if value then
		error(string.format("%s: expected falsy value, got %s", msg or "assert.falsy", tostring(value)), 2)
	end
end

function M.near(actual, expected, eps, msg)
	local tolerance = eps or 1e-4
	if type(actual) ~= "number" or math.abs(actual - expected) > tolerance then
		error(string.format("%s: expected %s +/- %s, got %s", msg or "assert.near", tostring(expected), tostring(tolerance), tostring(actual)), 2)
	end
end

function M.is_ok(res, msg)
	if type(res) ~= "table" or res.ok ~= true then
		local code = type(res) == "table" and tostring(res.code) or type(res)
		error(string.format("%s: expected Result.ok, got err(%s)", msg or "assert.is_ok", code), 2)
	end
	return res.value
end

function M.is_err(res, expected_code, msg)
	if type(res) ~= "table" or res.ok ~= false then
		error(string.format("%s: expected Result.err(%s), got ok", msg or "assert.is_err", tostring(expected_code)), 2)
	end
	if expected_code and res.code ~= expected_code then
		error(string.format("%s: expected error code %s, got %s", msg or "assert.is_err", tostring(expected_code), tostring(res.code)), 2)
	end
	return res
end

function M.throws(fn, msg)
	local ok = pcall(fn)
	if ok then
		error(string.format("%s: expected function to throw", msg or "assert.throws"), 2)
	end
end

return M
