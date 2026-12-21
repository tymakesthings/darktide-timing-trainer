local assert = require("tests.assertions")
local Result = require("core.result")

local M = {}

function M.ok_wraps_value()
	local r = Result.ok(42)
	assert.eq(r.ok, true)
	assert.eq(r.value, 42)
	assert.eq(r.code, nil)
end

function M.err_preserves_code_and_detail()
	local r = Result.err("ERR_UNKNOWN_DRILL_ID", "nope")
	assert.eq(r.ok, false)
	assert.eq(r.code, "ERR_UNKNOWN_DRILL_ID")
	assert.eq(r.detail, "nope")
	assert.eq(r.value, nil)
end

function M.is_ok_and_is_err_helpers()
	assert.truthy(Result.is_ok(Result.ok("x")))
	assert.falsy(Result.is_ok(Result.err("ERR_X")))
	assert.truthy(Result.is_err(Result.err("ERR_X")))
	assert.falsy(Result.is_err(Result.ok("x")))
end

return M
