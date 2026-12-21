--- Pure Archetype 1 evaluator: Single-Cue Dodge / Slide / Parry (EVAL-1, PARRY-1..2, INV-5..7).
-- States: WAITING_CUE -> WINDOW_OPEN -> RESOLVED.
-- Authoritative engine outcome (hit/disable vs missed) takes precedence over timing heuristics;
-- coaching overrides (FAIL_ANGLE, FAIL_NO_SLIDE) and safety margins apply explicitly.

local math_geo = require("core.math_geo")
local evaluator_base = require("core.evaluators.evaluator_base")

local SingleCueEvaluator = {}
SingleCueEvaluator.__index = SingleCueEvaluator

--- Create a new SingleCueEvaluator for one rep/threat unit.
function SingleCueEvaluator.new(spec, eval_opts, rep_id, unit_id)
	return setmetatable({
		_spec = spec,
		_opts = eval_opts,
		_rep_id = rep_id,
		_unit_id = unit_id,
		_state = "WAITING_CUE",
		_breed_name = spec.breeds[1],
		_cue_t = nil,
		_enemy_pos = nil,
		_window_start_ms = 0,
		_window_end_ms = 1200,
		_is_unblockable = false,
		_response_t = nil,
		_delta_ms = nil,
		_dodge_angle_deg = nil,
		_counter_type = "NONE",
		_advisory_tags = {},
		_consecutive_dodges = 0,
		_ping_slack_ms = nil,
		_pending_fail = nil,
	}, SingleCueEvaluator)
end

function SingleCueEvaluator:_finish(grade, fail_reason)
	return evaluator_base.build_result(self, "SINGLE_CUE", grade, fail_reason)
end

function SingleCueEvaluator:_finalize_passed()
	if self._pending_fail then
		return self:_finish("FAIL", self._pending_fail)
	end
	if self._counter_type == "NONE" then
		-- Attack missed with no recorded defensive action (e.g. obstacle)
		return self:_finish("CANCELLED", nil)
	end
	return self:_finish(evaluator_base.grade_margin(self._spec, self._opts, self._ping_slack_ms), nil)
end

--- Process a single normalized TrainerEvent. Returns EvalResult when resolved, else nil.
function SingleCueEvaluator:handle_event(ev)
	if self._state == "RESOLVED" or not evaluator_base.is_relevant_event(ev, self._unit_id) then
		return nil
	end

	local kind = ev.kind

	-- Resolve mid-rep death neutrally to prevent drill deadlock (INV-7)
	if kind == "enemy_died" then
		if self._state == "WAITING_CUE" or self._counter_type == "NONE" then
			return self:_finish("CANCELLED", nil)
		end
		return self:_finalize_passed()
	end

	if kind == "attack_state_changed" then
		if ev.enemy_pos then
			self._enemy_pos = ev.enemy_pos
		end
		return nil
	end

	if kind == "cue_started" and self._state == "WAITING_CUE" then
		self._state = "WINDOW_OPEN"
		self._cue_t = ev.t
		self._breed_name = ev.breed_name or self._breed_name
		self._enemy_pos = ev.enemy_pos
		self._window_start_ms = ev.window_start_ms or 0
		self._window_end_ms = ev.window_end_ms or 1200
		self._is_unblockable = ev.is_unblockable == true
		return nil
	end

	if self._state ~= "WINDOW_OPEN" then
		return nil
	end

	if evaluator_base.is_hit_or_disable(ev) then
		return self:_finish("FAIL", "FAIL_HIT")
	end

	if kind == "player_blocked" then
		if ev.block_broken then
			return self:_finish("FAIL", "FAIL_GUARD_BREAK")
		end
		if self._response_t == nil then
			local chosen_counter = nil
			if ev.is_parry_block and self._spec.allow_parry then
				chosen_counter = "PARRY"
			elseif ev.is_perfect_block and self._spec.allow_parry then
				chosen_counter = "PERFECT_BLOCK"
			elseif self._spec.allow_block and not self._is_unblockable then
				chosen_counter = "BLOCK"
			elseif self._is_unblockable then
				return self:_finish("FAIL", "FAIL_GUARD_BREAK")
			end
			-- Only lock response_t when the block actually counts as a valid counter
			if chosen_counter then
				local delta_ms = (ev.t - self._cue_t) * 1000
				self._response_t = ev.t
				self._delta_ms = delta_ms
				self._ping_slack_ms = self._window_end_ms - delta_ms
				self._counter_type = chosen_counter
			end
		end
		return nil
	end

	if kind == "player_dodge" then
		local delta_ms = (ev.t - self._cue_t) * 1000
		evaluator_base.record_dodge_fatigue(self, ev)

		if self._response_t == nil then
			self._response_t = ev.t
			self._delta_ms = delta_ms
			self._ping_slack_ms = self._window_end_ms - delta_ms
			self._counter_type = ev.is_slide and "SLIDE" or "DODGE"

			if delta_ms < self._window_start_ms then
				self._pending_fail = "FAIL_EARLY"
			end

			if self._enemy_pos and ev.player_pos and ev.dodge_dir then
				local angle_res = math_geo.dodge_angle_deg(self._enemy_pos, ev.player_pos, ev.dodge_dir)
				if angle_res.ok then
					self._dodge_angle_deg = angle_res.value
					if not self._pending_fail and self._spec.require_perp_angle and angle_res.value < self._opts.min_perp_angle_deg then
						self._pending_fail = "FAIL_ANGLE"
					end
				elseif self._spec.require_perp_angle then
					evaluator_base.add_advisory_once(self._advisory_tags, "ANGLE_UNVERIFIED")
				end
			elseif self._spec.require_perp_angle then
				evaluator_base.add_advisory_once(self._advisory_tags, "ANGLE_UNVERIFIED")
			end

			if not self._pending_fail and self._spec.require_slide and not ev.is_slide then
				self._pending_fail = "FAIL_NO_SLIDE"
			end
		end
		return nil
	end

	if kind == "attack_resolved" then
		if ev.outcome == "hit" then
			return self:_finish("FAIL", "FAIL_HIT")
		end
		if ev.outcome == "missed" then
			return self:_finalize_passed()
		end
	end

	return nil
end

return SingleCueEvaluator
