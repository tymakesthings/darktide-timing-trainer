--- Pure Archetype 4 evaluator: Multi-Threat Composition (EVAL-4, INV-5..7).
-- Composes multiple child evaluators (SingleCue / InterceptPush / RhythmLoop) keyed by unit_id.
-- Iterates strictly in sorted unit_id order (`_child_order`) for deterministic results (INV-5).
-- Rep fails immediately if ANY child fails; passes when ALL children resolve non-failing
-- (worst non-cancel grade wins: TIGHT_PING beats CLEAN).

local evaluator_base = require("core.evaluators.evaluator_base")
local validators = require("core.validators")

local MultiThreatEvaluator = {}
MultiThreatEvaluator.__index = MultiThreatEvaluator

local GRADE_SEVERITY = {
	CANCELLED = 0,
	CLEAN = 1,
	TIGHT_PING = 2,
	FAIL = 3,
}

--- Create a new MultiThreatEvaluator wrapping a map of unit_id -> child evaluator.
-- @param spec table DrillSpec
-- @param eval_opts table EvaluatorOptions
-- @param rep_id number
-- @param children table|nil Map of { [unit_id] = child_evaluator }
function MultiThreatEvaluator.new(spec, eval_opts, rep_id, children)
	local safe_children = type(children) == "table" and children or {}
	local order = {}
	for uid in pairs(safe_children) do
		order[#order + 1] = uid
	end
	table.sort(order, function(a, b)
		return tostring(a) < tostring(b)
	end)

	local breeds = spec.breeds or {}
	return setmetatable({
		_spec = spec,
		_opts = eval_opts,
		_rep_id = rep_id,
		_state = "RUNNING",
		_breed_name = breeds[1] or "unknown",
		_children = safe_children,
		_child_order = order,
		_child_count = #order,
		_results = {},
		_resolved_count = 0,
		_advisory_tags = {},
		_consecutive_dodges = 0,
	}, MultiThreatEvaluator)
end

function MultiThreatEvaluator:_build_result(fields)
	self._state = "RESOLVED"
	return {
		rep_id = self._rep_id,
		drill_id = self._spec.id,
		archetype = "MULTI_THREAT",
		breed_name = fields.breed_name or self._breed_name,
		grade = fields.grade,
		fail_reason = fields.fail_reason,
		counter_type = fields.counter_type,
		advisory_tags = validators.copy_array(fields.advisory_tags),
		cue_t = fields.cue_t,
		response_t = fields.response_t,
		delta_ms = fields.delta_ms,
		dodge_angle_deg = fields.dodge_angle_deg,
		ping_buffer_ms = self._opts.ping_buffer_ms,
		ping_slack_ms = fields.ping_slack_ms,
		consecutive_dodges = fields.consecutive_dodges or self._consecutive_dodges,
	}
end

function MultiThreatEvaluator:_aggregate_pass()
	local worst_grade = "CANCELLED"
	local worst_slack = nil
	local last_delta = nil
	local last_angle = nil
	local last_cue = nil
	local last_resp = nil

	for i = 1, #self._child_order do
		local uid = self._child_order[i]
		local r = self._results[uid]
		if r then
			if (GRADE_SEVERITY[r.grade] or 0) > (GRADE_SEVERITY[worst_grade] or 0) then
				worst_grade = r.grade
			end
			if r.ping_slack_ms ~= nil and (worst_slack == nil or r.ping_slack_ms < worst_slack) then
				worst_slack = r.ping_slack_ms
			end
			last_delta = r.delta_ms or last_delta
			last_angle = r.dodge_angle_deg or last_angle
			last_cue = r.cue_t or last_cue
			last_resp = r.response_t or last_resp
			if r.consecutive_dodges and r.consecutive_dodges > self._consecutive_dodges then
				self._consecutive_dodges = r.consecutive_dodges
			end
			if type(r.advisory_tags) == "table" then
				for j = 1, #r.advisory_tags do
					evaluator_base.add_advisory_once(self._advisory_tags, r.advisory_tags[j])
				end
			end
		end
	end

	return self:_build_result({
		grade = worst_grade,
		fail_reason = nil,
		counter_type = worst_grade == "CANCELLED" and "NONE" or "MULTI_CLEAR",
		advisory_tags = self._advisory_tags,
		cue_t = last_cue,
		response_t = last_resp,
		delta_ms = last_delta,
		dodge_angle_deg = last_angle,
		ping_slack_ms = worst_slack,
		consecutive_dodges = self._consecutive_dodges,
	})
end

function MultiThreatEvaluator:_record_child_result(uid, res)
	if self._results[uid] ~= nil then
		return nil
	end
	self._results[uid] = res
	self._resolved_count = self._resolved_count + 1
	self._consecutive_dodges = math.max(self._consecutive_dodges, res.consecutive_dodges or 0)

	if res.grade == "FAIL" then
		return self:_build_result({
			breed_name = res.breed_name,
			grade = "FAIL",
			fail_reason = res.fail_reason,
			counter_type = res.counter_type,
			advisory_tags = res.advisory_tags,
			cue_t = res.cue_t,
			response_t = res.response_t,
			delta_ms = res.delta_ms,
			dodge_angle_deg = res.dodge_angle_deg,
			ping_slack_ms = res.ping_slack_ms,
			consecutive_dodges = self._consecutive_dodges,
		})
	end

	if self._resolved_count >= self._child_count then
		return self:_aggregate_pass()
	end
	return nil
end

--- Advance tick-driven child evaluators (e.g., RhythmLoop) in deterministic order.
function MultiThreatEvaluator:tick(now_s)
	if self._state == "RESOLVED" then
		return nil
	end
	if self._child_count == 0 then
		return self:_build_result({ grade = "CANCELLED", counter_type = "NONE", advisory_tags = {} })
	end
	for i = 1, #self._child_order do
		local uid = self._child_order[i]
		local child = self._children[uid]
		if self._results[uid] == nil and type(child.tick) == "function" then
			local res = child:tick(now_s)
			if res then
				local final_res = self:_record_child_result(uid, res)
				if final_res then
					return final_res
				end
			end
		end
	end
	return nil
end

--- Route unit-scoped events to the matching child and player-wide events in deterministic order.
function MultiThreatEvaluator:handle_event(ev)
	if self._state == "RESOLVED" or type(ev) ~= "table" then
		return nil
	end
	if self._child_count == 0 then
		return self:_build_result({ grade = "CANCELLED", counter_type = "NONE", advisory_tags = {} })
	end

	if ev.unit_id ~= nil then
		local child = self._children[ev.unit_id]
		if not child or self._results[ev.unit_id] ~= nil then
			return nil
		end
		local res = child:handle_event(ev)
		if res then
			return self:_record_child_result(ev.unit_id, res)
		end
		return nil
	end

	for i = 1, #self._child_order do
		local uid = self._child_order[i]
		local child = self._children[uid]
		if self._results[uid] == nil then
			local res = child:handle_event(ev)
			if res then
				local final_res = self:_record_child_result(uid, res)
				if final_res then
					return final_res
				end
			end
		end
	end
	return nil
end

return MultiThreatEvaluator
