--- Mechanical architecture guard test.
-- Enforces INV-2 (zero Darktide/DMF globals in core/ & ports/), INV-5 (zero ambient globals),
-- ADR-0001 (core/ only requires core.* — no upward/cyclic deps), and bans grab-bag filenames.

local assert = require("tests.assertions")

local FORBIDDEN_GLOBALS = {
	"Managers",
	"Unit",
	"Vector3",
	"Quaternion",
	"ScriptUnit",
	"BLACKBOARDS",
	"POSITION_LOOKUP",
	"ALIVE",
	"HEALTH_ALIVE",
	"Wwise",
	"GameSession",
	"get_mod",
	"new_mod",
}

local FORBIDDEN_AMBIENT_IN_CORE = {
	"os%.time",
	"os%.clock",
	"os%.getenv",
	"math%.random",
	"math%.randomseed",
	"io%.",
	"debug%.",
	"print",
}

local FORBIDDEN_FILENAMES = {
	["utils.lua"] = true,
	["helpers.lua"] = true,
	["common.lua"] = true,
	["misc.lua"] = true,
}

local function list_lua_files(dir)
	local handle = io.popen('find "' .. dir .. '" -type f -name "*.lua" 2>/dev/null')
	if not handle then
		return {}
	end
	local files = {}
	for line in handle:lines() do
		files[#files + 1] = line
	end
	handle:close()
	return files
end

local function strip_comments_linewise(src)
	local out = {}
	local in_block = false
	for line in (src .. "\n"):gmatch("(.-)\n") do
		if in_block then
			local end_pos = line:find("%]%]", 1, false)
			if end_pos then
				in_block = false
				line = line:sub(end_pos + 2)
			else
				line = ""
			end
		end
		if not in_block then
			-- Strip single-line comments first if they precede any block opener
			local line_comment = line:find("--", 1, true)
			local block_open = line:find("--[[", 1, true)
			if block_open and block_open == line_comment then
				local block_close = line:find("%]%]", block_open + 4, false)
				if block_close then
					line = line:sub(1, block_open - 1) .. line:sub(block_close + 2)
				else
					in_block = true
					line = line:sub(1, block_open - 1)
				end
			elseif line_comment then
				line = line:sub(1, line_comment - 1)
			end
		end
		out[#out + 1] = line
	end
	return table.concat(out, "\n")
end

local function check_dir_for_patterns(dir, patterns, label)
	local files = list_lua_files(dir)
	assert.truthy(#files > 0, "expected " .. dir .. " lua files to exist")
	for _, path in ipairs(files) do
		local f = io.open(path, "r")
		assert.truthy(f, "could not open " .. path)
		local raw = f:read("*a")
		f:close()
		local code = strip_comments_linewise(raw)
		for _, g in ipairs(patterns) do
			local pat = "%f[%w_]" .. g .. "%f[^%w_]"
			assert.falsy(code:find(pat), string.format("%s violated: %s references forbidden token '%s'", label, path, g))
		end
	end
end

local M = {}

function M.core_has_no_forbidden_globals()
	check_dir_for_patterns("scripts/mods/darktide_timing_trainer/core", FORBIDDEN_GLOBALS, "INV-2")
	check_dir_for_patterns("scripts/mods/darktide_timing_trainer/ports", FORBIDDEN_GLOBALS, "ADR-0001")
	check_dir_for_patterns("scripts/mods/darktide_timing_trainer/core", FORBIDDEN_AMBIENT_IN_CORE, "INV-5")
end

function M.core_only_requires_core()
	local files = list_lua_files("scripts/mods/darktide_timing_trainer/core")
	assert.truthy(#files > 0, "expected core/ lua files to exist")
	for _, path in ipairs(files) do
		local f = io.open(path, "r")
		assert.truthy(f, "could not open " .. path)
		local raw = f:read("*a")
		f:close()
		local code = strip_comments_linewise(raw)
		for target in code:gmatch('require%(%s*["\']([^"\']+)["\']%s*%)') do
			assert.truthy(target:sub(1, 5) == "core.", string.format("ADR-0001 violated: %s requires non-core module '%s'", path, target))
		end
	end
end

function M.no_grab_bag_filenames()
	local files = list_lua_files(".")
	assert.truthy(#files > 0, "expected lua files to exist in repo")
	for _, path in ipairs(files) do
		local name = path:match("([^/]+)$")
		assert.falsy(FORBIDDEN_FILENAMES[name], "forbidden grab-bag filename: " .. path)
	end
end

return M
