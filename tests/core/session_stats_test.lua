local assert = require("tests.assertions")
local SessionStats = require("core.session_stats")

local M = {}

function M.tracks_clean_tight_fail_and_cancelled_neutrality()
	local s = SessionStats.new("trapper")
	s:record({ grade = "CLEAN", delta_ms = 400, ping_slack_ms = 120 })
	s:record({ grade = "CLEAN", delta_ms = 500, ping_slack_ms = 100 })
	s:record({ grade = "CANCELLED", delta_ms = nil, ping_slack_ms = nil })
	s:record({ grade = "TIGHT_PING", delta_ms = 600, ping_slack_ms = 40 })
	s:record({ grade = "FAIL", fail_reason = "FAIL_ANGLE", delta_ms = 450 })

	local snap = s:snapshot()
	assert.eq(snap.total_reps, 4)
	assert.eq(snap.cancelled_count, 1)
	assert.eq(snap.clean_count, 2)
	assert.eq(snap.tight_ping_count, 1)
	assert.eq(snap.fail_count, 1)
	assert.eq(snap.fail_counts.FAIL_ANGLE, 1)
	assert.eq(snap.current_streak, 0)
	assert.eq(snap.best_streak, 2)
	assert.near(snap.min_ping_slack_ms, 40, 0.01)
	-- sorted deltas: 400, 450, 500, 600 -> median = 475
	assert.near(snap.median_delta_ms, 475, 0.01)
end

function M.tight_ping_does_not_inflate_clean_streak()
	local s = SessionStats.new("hound")
	s:record({ grade = "CLEAN", delta_ms = 100, ping_slack_ms = 150 })
	s:record({ grade = "TIGHT_PING", delta_ms = 150, ping_slack_ms = 30 })
	local snap = s:snapshot()
	assert.eq(snap.clean_count, 1)
	assert.eq(snap.tight_ping_count, 1)
	assert.eq(snap.current_streak, 0)
	assert.eq(snap.best_streak, 1)
end

function M.rejects_unknown_grade_ignores_nan_and_computes_odd_median()
	local s = SessionStats.new("trapper")
	assert.falsy(s:record({ grade = "UNKNOWN_GRADE", delta_ms = 100 }))
	assert.truthy(s:record({ grade = "CLEAN", delta_ms = 0 / 0, ping_slack_ms = math.huge }))
	assert.truthy(s:record({ grade = "CLEAN", delta_ms = 300, ping_slack_ms = 90 }))
	assert.truthy(s:record({ grade = "CLEAN", delta_ms = 500, ping_slack_ms = 70 }))
	assert.truthy(s:record({ grade = "CLEAN", delta_ms = 700, ping_slack_ms = 60 }))
	local snap = s:snapshot()
	assert.eq(snap.total_reps, 4)
	assert.eq(snap.clean_count, 4)
	assert.near(snap.median_delta_ms, 500, 0.01)
	assert.near(snap.min_ping_slack_ms, 60, 0.01)
end

return M
