local assert = require("tests.assertions")
local policy_gate = require("core.policy_gate")

local M = {}

function M.allows_shooting_range_local_server()
	assert.is_ok(policy_gate.check("shooting_range", true))
end

function M.rejects_non_shooting_range_modes()
	local denied_modes = { "hub", "coop_complete_objective", "survival", "expedition", "training_grounds", "" }
	for _, mode in ipairs(denied_modes) do
		assert.is_err(policy_gate.check(mode, true), "ERR_OUTSIDE_SHOOTING_RANGE", "mode=" .. mode)
	end
	assert.is_err(policy_gate.check(nil, true), "ERR_OUTSIDE_SHOOTING_RANGE", "mode=nil")
end

function M.rejects_remote_client_even_in_shooting_range()
	assert.is_err(policy_gate.check("shooting_range", false), "ERR_NOT_LOCAL_SERVER")
	assert.is_err(policy_gate.check("shooting_range", nil), "ERR_NOT_LOCAL_SERVER")
end

return M
