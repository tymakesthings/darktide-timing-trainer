--- Offline LuaJIT test runner for darktide_timing_trainer.
-- Usage: luajit tests/run_all.lua

package.path = "./scripts/mods/darktide_timing_trainer/?.lua;./scripts/mods/darktide_timing_trainer/?/init.lua;./?.lua;" .. package.path

local test_files = {
	"tests/architecture_guard_test.lua",
	"tests/core/result_test.lua",
	"tests/core/math_geo_test.lua",
	"tests/core/policy_gate_test.lua",
	"tests/core/options_test.lua",
	"tests/core/ring_buffer_test.lua",
	"tests/core/session_stats_test.lua",
	"tests/core/drill_catalog_test.lua",
	"tests/core/single_cue_evaluator_test.lua",
	"tests/core/intercept_push_evaluator_test.lua",
	"tests/core/rhythm_loop_evaluator_test.lua",
	"tests/core/multi_threat_evaluator_test.lua",
	"tests/core/properties_test.lua",
	"tests/replay/drill_controller_replay_test.lua",
}

local total_pass = 0
local total_fail = 0

for i = 1, #test_files do
	local path = test_files[i]
	local ok, suite = pcall(dofile, path)
	if not ok then
		total_fail = total_fail + 1
		io.stderr:write(string.format("[FAIL] %s (load error): %s\n", path, tostring(suite)))
	elseif type(suite) == "table" then
		for name, fn in pairs(suite) do
			if type(fn) == "function" then
				local test_ok, err = pcall(fn)
				if test_ok then
					total_pass = total_pass + 1
				else
					total_fail = total_fail + 1
					io.stderr:write(string.format("[FAIL] %s :: %s\n       %s\n", path, name, tostring(err)))
				end
			end
		end
	end
end

print(string.format("Tests finished: %d passed, %d failed", total_pass, total_fail))
if total_fail > 0 then
	os.exit(1)
end
