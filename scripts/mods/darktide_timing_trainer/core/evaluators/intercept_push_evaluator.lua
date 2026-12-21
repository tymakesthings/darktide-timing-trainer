--- Pure Archetype 2 evaluator: Active Intercept & Push-Window (EVAL-2, INV-5..7).
-- Handles Pox Hound, Armored Pox Hound (single-step push/cleave) and Poxburster (two-step push + back-dodge).
-- Contract: cue_started should carry `expected_impact_t` for safety-margin slack calculation.

local math_geo = require("core.math_geo")
local evaluator_base = require("core.evaluators.evaluator_base")

local InterceptPushEvaluator = {}
InterceptPushEvaluator.__index = InterceptPushEvaluator

--- Create a new InterceptPushEvaluator for one rep/threat unit.
function InterceptPushEvaluator.new(spec, eval_opts, rep_id, unit_id)
	return setmetatable({
		_spec = spec,
		_opts = eval_opts,
		_rep_id = rep_id,
		_unit_id = unit_id,
		_state = "APPROACHING",
		_breed_name = spec.breeds[1],
		_cue_t = nil,
		_enemy_pos = nil,
		_expected_impact_t = nil,
		_push_t = nil,
		_response_t = nil,
		_delta_ms = nil,
		_dodge_angle_deg = nil,
		_back_dodged = false,
		_counter_type = "NONE",
		_advisory_tags = {},
		_consecutive_dodges = 0,
		_ping_slack_ms = nil,
	}, InterceptPushEvaluator)
end

function InterceptPushEvaluator:_finish(grade, fail_reason)
	return evaluator_base.build_result(self, "INTERCEPT_PUSH", grade, fail_reason)
end

--- Process a single normalized TrainerEvent. Returns EvalResult when resolved, else nil.
function InterceptPushEvaluator:handle_event(ev)
	if self._state == "RESOLVED" or not evaluator_base.is_relevant_event(ev, self._unit_id) then
		return nil
	end

	local kind = ev.kind

	-- Resolve mid-rep death in any active state to prevent drill deadlock
	if kind == "enemy_died" then
		if self._state == "STEP2_BACKDODGE" and self._back_dodged then
			return self:_finish(evaluator_base.grade_margin(self._spec, self._opts, self._ping_slack_ms), nil)
		end
		return self:_finish("CANCELLED", nil)
	end

	if kind == "attack_state_changed" then
		self._enemy_pos = ev.enemy_pos or self._enemy_pos
		if ev.state == "starting" and self._state == "APPROACHING" then
			self._state = "STARTING"
		elseif (ev.state == "leaping" or ev.state == "lunging") and (self._state == "APPROACHING" or self._state == "STARTING") then
			self._state = "ACTIVE_WINDOW"
			self._cue_t = self._cue_t or ev.t
		end
		return nil
	end

	if kind == "cue_started" and (self._state == "APPROACHING" or self._state == "STARTING" or (self._state == "ACTIVE_WINDOW" and self._expected_impact_t == nil)) then
		self._state = "ACTIVE_WINDOW"
		self._cue_t = ev.t
		self._breed_name = ev.breed_name or self._breed_name
		self._enemy_pos = ev.enemy_pos or self._enemy_pos
		self._expected_impact_t = ev.expected_impact_t
		return nil
	end

	if evaluator_base.is_hit_or_disable(ev) then
		return self:_finish("FAIL", "FAIL_HIT")
	end

	-- Premature dodge during Hound "starting" state before takeoff gets curve-tracked
	if kind == "player_dodge" and self._state == "STARTING" and not self._spec.require_back_dodge then
		self._response_t = ev.t
		evaluator_base.record_dodge_fatigue(self, ev)
		return self:_finish("FAIL", "FAIL_EARLY")
	end

	-- Step 1: Push or cleave intercept in ACTIVE_WINDOW
	if kind == "enemy_staggered" and self._state == "ACTIVE_WINDOW" then
		if (ev.source == "push" or ev.source == "melee") and (ev.distance_m == nil or ev.distance_m <= 5.2) then
			self._response_t = ev.t
			self._delta_ms = self._cue_t and (ev.t - self._cue_t) * 1000 or 0
			self._ping_slack_ms = self._expected_impact_t and (self._expected_impact_t - ev.t) * 1000 or nil

			if self._spec.require_back_dodge then
				-- Poxburster requires Step 2 back-dodge before detonation
				self._push_t = ev.t
				self._state = "STEP2_BACKDODGE"
				self._counter_type = "PUSH"
				return nil
			end

			self._counter_type = ev.source == "melee" and "CLEAVE" or "PUSH"
			return self:_finish(evaluator_base.grade_margin(self._spec, self._opts, self._ping_slack_ms), nil)
		end
	end

	-- Step 2: Mandatory back-dodge for Poxburster (only evaluate until first valid back-dodge completes)
	if kind == "player_dodge" and self._state == "STEP2_BACKDODGE" then
		evaluator_base.record_dodge_fatigue(self, ev)
		if self._back_dodged then
			return nil
		end
		local followup_ms = self._push_t and (ev.t - self._push_t) * 1000 or 0
		if followup_ms >= 0 and followup_ms <= self._opts.burster_followup_ms and self._enemy_pos and ev.player_pos and ev.dodge_dir then
			local angle_res = math_geo.dodge_angle_deg(self._enemy_pos, ev.player_pos, ev.dodge_dir)
			if angle_res.ok then
				self._dodge_angle_deg = angle_res.value
				if angle_res.value <= self._opts.max_back_angle_deg then
					self._back_dodged = true
					self._counter_type = "PUSH_AND_BACKDODGE"
				else
					return self:_finish("FAIL", "FAIL_ANGLE")
				end
			end
		end
		return nil
	end

	if kind == "attack_resolved" then
		if ev.outcome == "hit" then
			return self:_finish("FAIL", "FAIL_HIT")
		end
		if ev.outcome == "exploded" then
			if self._state == "STEP2_BACKDODGE" then
				if self._back_dodged then
					return self:_finish(evaluator_base.grade_margin(self._spec, self._opts, self._ping_slack_ms), nil)
				end
				return self:_finish("FAIL", "FAIL_NO_FOLLOWUP")
			end
			return self:_finish("FAIL", "FAIL_HIT")
		end
	end

	return nil
end

return InterceptPushEvaluator
