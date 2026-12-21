--- Shared pure helpers for all timing evaluator archetypes (ADR-0003).
-- Eliminates duplication of result construction, safety-margin grading,
-- unit_id filtering, dodge-fatigue advisories, and common failure checks.

local options = require("core.options")
local validators = require("core.validators")

local evaluator_base = {}

--- Build a shallow-immutable EvalResult table from an evaluator instance state.
-- Copies `advisory_tags` so callers cannot mutate evaluator internals.
function evaluator_base.build_result(self, archetype, grade, fail_reason)
	self._state = "RESOLVED"
	return {
		rep_id = self._rep_id,
		drill_id = self._spec.id,
		archetype = archetype,
		breed_name = self._breed_name,
		grade = grade,
		fail_reason = fail_reason,
		counter_type = self._counter_type,
		advisory_tags = validators.copy_array(self._advisory_tags),
		cue_t = self._cue_t,
		response_t = self._response_t,
		delta_ms = self._delta_ms,
		dodge_angle_deg = self._dodge_angle_deg,
		ping_buffer_ms = self._opts.ping_buffer_ms,
		ping_slack_ms = self._ping_slack_ms,
		consecutive_dodges = self._consecutive_dodges,
	}
end

--- Grade a locally passing response against the active safety-margin model (INV-6, PING-2).
-- Fail-closed: when eff_margin > 0 and ping_slack_ms is unavailable (nil), returns "TIGHT_PING"
-- rather than certifying unverified "CLEAN" mastery.
-- @return "CLEAN"|"TIGHT_PING"
function evaluator_base.grade_margin(spec, eval_opts, ping_slack_ms)
	local eff_margin = options.effective_margin_ms(eval_opts.ping_buffer_ms, eval_opts.ping_model, spec.comp_factor)
	if eff_margin > 0 then
		if ping_slack_ms == nil or ping_slack_ms < eff_margin then
			return "TIGHT_PING"
		end
	end
	return "CLEAN"
end

--- Return true when `ev` is valid to inspect (table, finite numeric `t`, matching `unit_id`).
function evaluator_base.is_relevant_event(ev, unit_id)
	if type(ev) ~= "table" or not validators.is_finite_number(ev.t) then
		return false
	end
	if ev.unit_id ~= nil and ev.unit_id ~= unit_id then
		return false
	end
	return true
end

--- Return true when `ev` is an immediate hit/disable failure event.
function evaluator_base.is_hit_or_disable(ev)
	if ev.kind == "player_disabled" then
		return true
	end
	if ev.kind == "player_damaged" and ((ev.hp_damage or 0) > 0 or (ev.toughness_damage or 0) > 0) then
		return true
	end
	return false
end

--- Append an advisory tag at most once per rep.
function evaluator_base.add_advisory_once(tags, tag)
	for i = 1, #tags do
		if tags[i] == tag then
			return
		end
	end
	tags[#tags + 1] = tag
end

--- Record consecutive dodges and tag DODGE_FATIGUE once if past diminishing return start (AUD-H5).
function evaluator_base.record_dodge_fatigue(self, ev)
	self._consecutive_dodges = ev.consecutive_dodges or self._consecutive_dodges
	if ev.dr_start and self._consecutive_dodges > ev.dr_start then
		evaluator_base.add_advisory_once(self._advisory_tags, "DODGE_FATIGUE")
	end
end

return evaluator_base
