--- Pure Archetype 3 evaluator: Boss & Elite Rhythm Survival Loop (EVAL-3, INV-5..8).
-- States: RUNNING_LOOP -> RESOLVED.
-- Tracks elapsed survival time via tick(now_s), HP damage, guard-breaks, disabled states,
-- dodge-fatigue advisories, and signature boss events (Beast of Nurgle vomit buff,
-- Bulwark open-shield window).

local evaluator_base = require("core.evaluators.evaluator_base")
local validators = require("core.validators")

local RhythmLoopEvaluator = {}
RhythmLoopEvaluator.__index = RhythmLoopEvaluator

local VOMIT_BUFF_NAME = "chaos_beast_of_nurgle_hit_by_vomit"

--- Create a new RhythmLoopEvaluator for one boss/elite survival loop.
function RhythmLoopEvaluator.new(spec, eval_opts, rep_id, unit_id)
	local breeds = spec.breeds or {}
	return setmetatable({
		_spec = spec,
		_opts = eval_opts,
		_rep_id = rep_id,
		_unit_id = unit_id,
		_state = "RUNNING_LOOP",
		_breed_name = breeds[1] or "unknown",
		_cue_t = nil,
		_loop_duration_s = eval_opts.loop_duration_s or spec.loop_duration_s or 30,
		_response_t = nil,
		_delta_ms = nil,
		_dodge_angle_deg = nil,
		_counter_type = "NONE",
		_advisory_tags = {},
		_consecutive_dodges = 0,
		_ping_slack_ms = nil,
	}, RhythmLoopEvaluator)
end

function RhythmLoopEvaluator:_resolve_at(t, grade, fail_reason)
	self._response_t = t
	local elapsed_s = self._cue_t and (t - self._cue_t) or 0
	if elapsed_s < 0 then
		elapsed_s = 0
	end
	self._delta_ms = elapsed_s * 1000
	return evaluator_base.build_result(self, "RHYTHM_LOOP", grade, fail_reason)
end

--- Advance loop timer. Resolves CLEAN (SURVIVED) once elapsed >= loop_duration_s.
function RhythmLoopEvaluator:tick(now_s)
	if self._state ~= "RUNNING_LOOP" or not validators.is_finite_number(now_s) then
		return nil
	end
	if self._cue_t == nil then
		self._cue_t = now_s
		return nil
	end
	local elapsed_s = now_s - self._cue_t
	if elapsed_s >= self._loop_duration_s then
		self._counter_type = "SURVIVED"
		return self:_resolve_at(now_s, "CLEAN", nil)
	end
	return nil
end

--- Process a single normalized TrainerEvent. Returns EvalResult when resolved, else nil.
function RhythmLoopEvaluator:handle_event(ev)
	if self._state == "RESOLVED" or not evaluator_base.is_relevant_event(ev, self._unit_id) then
		return nil
	end

	if self._cue_t == nil then
		self._cue_t = ev.t
	end

	local kind = ev.kind

	if kind == "enemy_died" then
		self._counter_type = "SURVIVED"
		return self:_resolve_at(ev.t, "CLEAN", nil)
	end

	if kind == "player_disabled" then
		return self:_resolve_at(ev.t, "FAIL", "FAIL_HIT")
	end

	if kind == "player_damaged" then
		if self._opts.strict_zero_hp and (ev.hp_damage or 0) > 0 then
			return self:_resolve_at(ev.t, "FAIL", "FAIL_HIT")
		end
		return nil
	end

	if kind == "player_buff_applied" and ev.buff_name == VOMIT_BUFF_NAME and self._breed_name == "chaos_beast_of_nurgle" then
		evaluator_base.add_advisory_once(self._advisory_tags, "VOMIT_SLIME")
		return self:_resolve_at(ev.t, "FAIL", "FAIL_HIT")
	end

	if kind == "player_blocked" then
		if ev.block_broken then
			return self:_resolve_at(ev.t, "FAIL", "FAIL_GUARD_BREAK")
		end
		if ev.is_parry_block or ev.is_perfect_block then
			evaluator_base.add_advisory_once(self._advisory_tags, "PARRY_CHAIN")
		end
		return nil
	end

	if kind == "player_dodge" then
		evaluator_base.record_dodge_fatigue(self, ev)
		return nil
	end

	if kind == "attack_resolved" and ev.outcome == "shield_open" then
		evaluator_base.add_advisory_once(self._advisory_tags, "SHIELD_OPEN")
		return nil
	end

	return nil
end

return RhythmLoopEvaluator
