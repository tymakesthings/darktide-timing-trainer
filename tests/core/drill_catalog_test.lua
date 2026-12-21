local assert = require("tests.assertions")
local catalog = require("core.drill_catalog")

local M = {}

function M.contains_all_22_v1_drills_with_valid_schema()
	local all = catalog.list()
	assert.eq(#all, 22, "expected 22 V1 drills")
	local seen = {}
	for _, spec in ipairs(all) do
		assert.truthy(spec.id and #spec.id > 0)
		assert.falsy(seen[spec.id], "duplicate drill id: " .. spec.id)
		seen[spec.id] = true
		assert.truthy(spec.phase == 1 or spec.phase == 2 or spec.phase == 3)
		assert.truthy(spec.archetype == "SINGLE_CUE" or spec.archetype == "INTERCEPT_PUSH" or spec.archetype == "RHYTHM_LOOP" or spec.archetype == "MULTI_THREAT")
		assert.truthy(type(spec.breeds) == "table" and #spec.breeds > 0, "breeds missing for " .. spec.id)
		assert.truthy(spec.mastery_streak and spec.mastery_streak > 0, "mastery_streak invalid for " .. spec.id)
	end
end

function M.lookup_returns_ok_or_err_unknown_drill()
	local trapper = assert.is_ok(catalog.get("trapper"))
	assert.eq(trapper.archetype, "SINGLE_CUE")
	assert.eq(trapper.breeds[1], "renegade_netgunner")

	local crusher = assert.is_ok(catalog.get("crusher_overhead"))
	assert.eq(crusher.allow_parry, true)

	assert.is_err(catalog.get("does_not_exist"), "ERR_UNKNOWN_DRILL_ID")
end

function M.list_by_phase_matches_roadmap()
	assert.eq(#catalog.list_by_phase(1), 11)
	assert.eq(#catalog.list_by_phase(2), 8)
	assert.eq(#catalog.list_by_phase(3), 3)
end

return M
