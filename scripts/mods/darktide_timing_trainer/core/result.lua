--- Zero-dependency Result<T, E> value type for expected domain and I/O failures.
-- Pure functional core module (zero Darktide/DMF globals).

local Result = {}

--- Construct a success result carrying `value`.
-- @param value any
-- @return table { ok = true, value = value }
function Result.ok(value)
	return { ok = true, value = value }
end

--- Construct a failure result carrying a stable error `code` and optional `detail`.
-- @param code string Stable error code (e.g. "ERR_OUTSIDE_SHOOTING_RANGE")
-- @param detail string|nil Optional diagnostic detail string
-- @return table { ok = false, code = code, detail = detail }
function Result.err(code, detail)
	return { ok = false, code = code, detail = detail }
end

--- Return true when `res` is a success Result table.
function Result.is_ok(res)
	return type(res) == "table" and res.ok == true
end

--- Return true when `res` is a failure Result table.
function Result.is_err(res)
	return type(res) == "table" and res.ok == false
end

return Result
