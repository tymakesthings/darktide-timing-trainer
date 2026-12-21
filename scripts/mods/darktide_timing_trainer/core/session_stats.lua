--- Pure session statistics tracker (EVAL-6, INV-8).
-- CANCELLED reps are neutral (do not affect streaks, counts, or latency percentiles).
-- TIGHT_PING reps are tracked separately from CLEAN and break the clean streak.
-- Delta samples are bounded via RingBuffer. Unknown grades and non-finite metrics are ignored safely.

local RingBuffer = require("core.ring_buffer")
local validators = require("core.validators")

local SessionStats = {}
SessionStats.__index = SessionStats

local DEFAULT_DELTA_CAPACITY = 256

local function compute_median(ring)
	local copy = ring:to_array()
	local n = #copy
	if n == 0 then
		return nil
	end
	table.sort(copy)
	local mid = math.floor(n / 2)
	if n % 2 == 1 then
		return copy[mid + 1]
	end
	return (copy[mid] + copy[mid + 1]) / 2
end

--- Create a new SessionStats instance for a drill ID.
-- @param drill_id string
-- @param delta_capacity number|nil Bounded ring buffer size for delta_ms samples (default 256, INV-8)
function SessionStats.new(drill_id, delta_capacity)
	return setmetatable({
		_drill_id = drill_id or "",
		_total_reps = 0,
		_clean_count = 0,
		_tight_ping_count = 0,
		_fail_count = 0,
		_cancelled_count = 0,
		_fail_counts = {},
		_current_streak = 0,
		_best_streak = 0,
		_deltas = RingBuffer.new(delta_capacity or DEFAULT_DELTA_CAPACITY),
		_min_ping_slack_ms = nil,
		_last_result = nil,
	}, SessionStats)
end

--- Record an immutable EvalResult into session totals.
-- Rejects unknown grade values (preserving total_reps == clean + tight_ping + fail).
-- @return boolean True when recorded, false when ignored due to invalid shape/grade
function SessionStats:record(res)
	if type(res) ~= "table" or not validators.VALID_GRADES[res.grade] then
		return false
	end
	self._last_result = res

	if res.grade == "CANCELLED" then
		self._cancelled_count = self._cancelled_count + 1
		return true
	end

	self._total_reps = self._total_reps + 1

	if res.grade == "CLEAN" then
		self._clean_count = self._clean_count + 1
		self._current_streak = self._current_streak + 1
		if self._current_streak > self._best_streak then
			self._best_streak = self._current_streak
		end
	elseif res.grade == "TIGHT_PING" then
		self._tight_ping_count = self._tight_ping_count + 1
		self._current_streak = 0
	elseif res.grade == "FAIL" then
		self._fail_count = self._fail_count + 1
		self._current_streak = 0
		if res.fail_reason then
			self._fail_counts[res.fail_reason] = (self._fail_counts[res.fail_reason] or 0) + 1
		end
	end

	if validators.is_finite_number(res.delta_ms) then
		self._deltas:push(res.delta_ms)
	end

	if validators.is_finite_number(res.ping_slack_ms) then
		if self._min_ping_slack_ms == nil or res.ping_slack_ms < self._min_ping_slack_ms then
			self._min_ping_slack_ms = res.ping_slack_ms
		end
	end

	return true
end

--- Return a plain snapshot table suitable for HudPort rendering and diagnostics.
function SessionStats:snapshot()
	return {
		drill_id = self._drill_id,
		total_reps = self._total_reps,
		clean_count = self._clean_count,
		tight_ping_count = self._tight_ping_count,
		fail_count = self._fail_count,
		cancelled_count = self._cancelled_count,
		fail_counts = validators.copy_map(self._fail_counts),
		current_streak = self._current_streak,
		best_streak = self._best_streak,
		median_delta_ms = compute_median(self._deltas),
		min_ping_slack_ms = self._min_ping_slack_ms,
		last_result = self._last_result and validators.copy_map(self._last_result) or nil,
	}
end

return SessionStats
