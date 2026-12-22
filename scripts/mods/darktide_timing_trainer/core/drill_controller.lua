--- Pure drill orchestration controller over narrow injected ports (ADR-0001..0004).
-- Zero Darktide/DMF globals (INV-2). Enforces GATE-1..3, SPAWN-1..4, RESET-1..4, OBS-1.

local Result = require("core.result")
local PRNG = require("core.prng")
local policy_gate = require("core.policy_gate")
local options = require("core.options")
local drill_catalog = require("core.drill_catalog")
local SessionStats = require("core.session_stats")
local RingBuffer = require("core.ring_buffer")
local validators = require("core.validators")
local SingleCueEvaluator = require("core.evaluators.single_cue_evaluator")
local InterceptPushEvaluator = require("core.evaluators.intercept_push_evaluator")
local RhythmLoopEvaluator = require("core.evaluators.rhythm_loop_evaluator")

local DrillController = {}
DrillController.__index = DrillController

-- Table-driven evaluator factory registry (OCP).
-- MULTI_THREAT is intentionally unregistered until multi-unit spawning is wired in _spawn_rep().
local EVALUATOR_FACTORIES = {
	SINGLE_CUE = SingleCueEvaluator.new,
	INTERCEPT_PUSH = InterceptPushEvaluator.new,
	RHYTHM_LOOP = RhythmLoopEvaluator.new,
}

local function build_evaluator(spec, eval_opts, rep_id, unit_id_or_children)
	local factory = EVALUATOR_FACTORIES[spec.archetype]
	if not factory then
		return nil
	end
	return factory(spec, eval_opts, rep_id, unit_id_or_children)
end

local function pick_angle_deg(preset, rng)
	if preset == "front" then
		return 0
	elseif preset == "flank_left" then
		return -90
	elseif preset == "flank_right" then
		return 90
	elseif preset == "flank_random" then
		return rng:next_float() < 0.5 and -90 or 90
	elseif preset == "blind_rear" then
		return 180 + rng:range(-20, 20)
	elseif preset == "random_360" then
		return rng:range(0, 359)
	end
	return 0
end

--- Create a new DrillController wired to narrow ports.
-- Precondition: caller (Composition Root) validates ports via ports/port_contracts.lua (AUD-H7).
-- @param ports table
-- @param config table|nil Optional { seed, runtime_overrides, saved_global, drill_overrides }
function DrillController.new(ports, config)
	config = config or {}
	local base_opts_res = options.resolve({
		saved_global = config.saved_global or ports.settings.get_saved(),
		runtime = config.runtime_overrides,
	})
	local base_opts
	if base_opts_res.ok then
		base_opts = base_opts_res.value
	else
		ports.diagnostics.log("error", base_opts_res.code, base_opts_res.detail or "invalid base options; using defaults")
		base_opts = options.resolve({}).value
	end

	return setmetatable({
		_ports = ports,
		_rng = PRNG.new(config.seed or 1),
		_runtime_overrides = config.runtime_overrides or {},
		_drill_overrides = config.drill_overrides or {},
		_ring_buffer = RingBuffer.new(base_opts.diagnostics.ring_buffer_capacity),
		_active = false,
		_state = "IDLE",
		_spec = nil,
		_opts = base_opts,
		_stats = nil,
		_rep_id = 0,
		_evaluator = nil,
		_active_unit_id = nil,
		_pending_disable_state = nil,
		_pending_disable_unit = nil,
		_resources_restored_for_rep = false,
		_owned_set = {},
		_timer_target_s = nil,
	}, DrillController)
end

--- True when a drill session is currently active.
function DrillController:is_active()
	return self._active
end

--- Return current diagnostics ring buffer entries (oldest -> newest).
function DrillController:recent_reps(n)
	return self._ring_buffer:last_n(n or 10)
end

function DrillController:_check_gate()
	return policy_gate.check(self._ports.gate.game_mode_name(), self._ports.gate.is_local_server())
end

function DrillController:_render_hud()
	local snap = self._stats and self._stats:snapshot() or { drill_id = "", total_reps = 0, current_streak = 0, best_streak = 0 }
	snap.active = self._active
	snap.state = self._state
	self._ports.hud.render(snap, self._opts.hud)
end

--- Start a drill by catalog ID. Fails safely outside shooting_range or on missing hooks/archetypes.
function DrillController:start(drill_id)
	local gate_res = self:_check_gate()
	if not gate_res.ok then
		self._ports.hud.notify(gate_res.code, { drill_id = drill_id })
		return gate_res
	end

	local spec_res = drill_catalog.get(drill_id)
	if not spec_res.ok then
		return spec_res
	end
	local spec = spec_res.value

	if not EVALUATOR_FACTORIES[spec.archetype] then
		return Result.err("ERR_UNSUPPORTED_ARCHETYPE", "archetype not yet implemented: " .. tostring(spec.archetype))
	end

	if not self._ports.spawner.is_hook_available(drill_id) then
		return Result.err("ERR_HOOK_TARGET_MISSING", "drill hook unavailable: " .. drill_id)
	end

	local opts_res = options.resolve({
		saved_global = self._ports.settings.get_saved(),
		preset = spec.preset_defaults,
		drill_override = self._drill_overrides[drill_id],
		runtime = self._runtime_overrides,
	})
	if not opts_res.ok then
		return opts_res
	end

	-- Idempotent clean restart if another drill was already active
	if self._active then
		self:stop("switch")
	end

	self._spec = spec
	self._opts = opts_res.value
	self._stats = SessionStats.new(drill_id, self._opts.diagnostics.ring_buffer_capacity)
	self._active = true
	self._owned_set = {}
	self._ports.spawner.set_unperceivable_suppressed(true)
	self._ports.hud.set_visible(self._opts.hud.hud_enabled)
	self:_queue_next_rep()
	self:_render_hud()
	return Result.ok(true)
end

--- Manually advance to the next rep when auto_rep is false (RESET-3).
function DrillController:next_rep()
	if not self._active then
		return Result.err("ERR_NO_ACTIVE_DRILL", "no active drill")
	end
	local gate_res = self:_check_gate()
	if not gate_res.ok then
		self:stop("state_exit")
		return gate_res
	end
	if self._state == "AUTO_RELEASE" then
		if not self:_perform_release() then
			return Result.err("ERR_PLAYER_UNIT_MISSING", "release_disable failed")
		end
	end
	self:_cleanup_active_unit()
	if self._opts.evaluator.reset_resources_between_reps and not self._resources_restored_for_rep then
		if not self:_restore_player_resources() then
			return Result.err("ERR_PLAYER_UNIT_MISSING", "restore_resources failed")
		end
	end
	self:_queue_next_rep()
	self:_render_hud()
	return Result.ok(true)
end

function DrillController:_queue_next_rep()
	local now_s = self._ports.clock.now_s()
	local jitter = self._rng:range(self._opts.spawner.cue_jitter_min_s, self._opts.spawner.cue_jitter_max_s)
	self._state = "WAIT_JITTER"
	self._timer_target_s = now_s + jitter
	self._evaluator = nil
	self._active_unit_id = nil
	self._resources_restored_for_rep = false
end

function DrillController:_spawn_rep()
	local spec = self._spec
	local angle_deg = pick_angle_deg(self._opts.spawner.angle_preset, self._rng)
	local dist_m = self._rng:range(spec.default_spawn.min_dist_m, spec.default_spawn.max_dist_m)
	local breed = spec.breeds[1]
	if spec.id == "hound" and self._opts.spawner.armored_hound_variant then
		breed = "chaos_armored_hound"
	end

	local spawn_res = self._ports.spawner.spawn_relative(breed, angle_deg, dist_m, {
		aggro_state = "aggroed",
		health_modifier = self._opts.spawner.boss_high_hp and 5.0 or 1.0,
	})
	if not spawn_res.ok or spawn_res.value == nil then
		local code = spawn_res.ok and "ERR_SPAWN_FAILED" or spawn_res.code
		local detail = spawn_res.ok and "spawner returned nil unit_id" or (spawn_res.detail or "spawn failed")
		self._ports.diagnostics.log("error", code, detail)
		self:stop("spawn_error")
		return
	end

	self._rep_id = self._rep_id + 1
	self._active_unit_id = spawn_res.value
	self._owned_set[spawn_res.value] = true
	self._evaluator = build_evaluator(spec, self._opts.evaluator, self._rep_id, self._active_unit_id)
	self._state = "ACTIVE_REP"
	self._timer_target_s = nil
end

function DrillController:_perform_release()
	local uid = self._pending_disable_unit or self._active_unit_id
	local sname = self._pending_disable_state or "unknown"
	self._pending_disable_unit = nil
	self._pending_disable_state = nil
	local res = self._ports.player.release_disable(uid, sname)
	if res and not res.ok then
		self._ports.diagnostics.log("error", res.code or "ERR_PLAYER_UNIT_MISSING", res.detail or "release_disable failed")
		self:stop("player_missing")
		return false
	end
	return true
end

function DrillController:_restore_player_resources()
	local res = self._ports.player.restore_resources()
	if res and not res.ok then
		self._ports.diagnostics.log("error", res.code or "ERR_PLAYER_UNIT_MISSING", res.detail or "restore_resources failed")
		self:stop("player_missing")
		return false
	end
	self._resources_restored_for_rep = true
	return true
end

function DrillController:_finish_rep(eval_result, needs_release, disable_state_name)
	-- Construct a fresh wide-event table so EvalResult stays immutable (AUD-M7)
	local wide_event = validators.copy_map(eval_result)
	wide_event.clutter_count = self._opts.spawner.clutter_count
	wide_event.timestamp_s = self._ports.clock.now_s()
	self._stats:record(eval_result)
	self._ring_buffer:push(wide_event)
	self._ports.diagnostics.emit_rep(validators.copy_map(wide_event))
	self._evaluator = nil
	self._resources_restored_for_rep = false

	if needs_release then
		self._state = "AUTO_RELEASE"
		self._pending_disable_state = disable_state_name
		self._pending_disable_unit = self._active_unit_id
		self._timer_target_s = self._ports.clock.now_s() + self._opts.evaluator.auto_release_delay_s
	else
		self:_cleanup_active_unit()
		if self._opts.evaluator.auto_rep then
			self._state = "INTER_REP"
			self._timer_target_s = self._ports.clock.now_s() + self._opts.evaluator.inter_rep_delay_s
		else
			self._state = "IDLE"
			self._timer_target_s = nil
		end
	end
	self:_render_hud()
end

function DrillController:_cleanup_active_unit()
	if self._active_unit_id ~= nil then
		self._ports.spawner.despawn_unit(self._active_unit_id)
		self._owned_set[self._active_unit_id] = nil
		self._active_unit_id = nil
	end
end

--- Advance internal timers. Zero allocations when idle (INV-8).
function DrillController:update(_dt)
	if not self._active then
		return
	end

	-- Re-verify policy gate cheaply (GATE-3)
	local gate_res = self:_check_gate()
	if not gate_res.ok then
		self:stop("state_exit")
		return
	end

	if self._state == "ACTIVE_REP" and self._evaluator and type(self._evaluator.tick) == "function" then
		local tick_res = self._evaluator:tick(self._ports.clock.now_s())
		if tick_res then
			self:_finish_rep(tick_res, false, nil)
		end
		return
	end

	if self._timer_target_s == nil then
		return
	end
	if self._ports.clock.now_s() < self._timer_target_s then
		return
	end

	if self._state == "WAIT_JITTER" then
		self:_spawn_rep()
	elseif self._state == "AUTO_RELEASE" then
		if not self:_perform_release() then
			return
		end
		self:_cleanup_active_unit()
		if self._opts.evaluator.reset_resources_between_reps then
			if not self:_restore_player_resources() then
				return
			end
		end
		if self._opts.evaluator.auto_rep then
			self._state = "INTER_REP"
			self._timer_target_s = self._ports.clock.now_s() + self._opts.evaluator.inter_rep_delay_s
		else
			self._state = "IDLE"
			self._timer_target_s = nil
		end
	elseif self._state == "INTER_REP" then
		if self._opts.evaluator.reset_resources_between_reps and not self._resources_restored_for_rep then
			if not self:_restore_player_resources() then
				return
			end
		end
		self:_queue_next_rep()
	end
end

--- Forward a normalized TrainerEvent into the active evaluator.
-- Enforces the shooting_range + local-server policy gate (AUD-H1),
-- handles late player_disabled events outside ACTIVE_REP (AUD-C1, INV-4),
-- and filters out non-owned ambient Psykhanium enemies (H3 isolation).
function DrillController:handle_event(ev)
	if not self._active or type(ev) ~= "table" then
		return
	end

	local gate_res = self:_check_gate()
	if not gate_res.ok then
		self:stop("state_exit")
		return
	end

	-- AUD-C1: Even if a prior player_damaged already finished the rep and moved to
	-- INTER_REP/IDLE, still auto-release if player_disabled arrives late.
	if ev.kind == "player_disabled" and self._state ~= "ACTIVE_REP" then
		self._state = "AUTO_RELEASE"
		self._pending_disable_state = ev.state_name
		self._pending_disable_unit = ev.unit_id or self._active_unit_id
		self._timer_target_s = self._ports.clock.now_s() + self._opts.evaluator.auto_release_delay_s
		return
	end

	if self._state ~= "ACTIVE_REP" or self._evaluator == nil then
		return
	end

	-- Filter out ambient non-owned enemy events so they never corrupt rep grading
	if ev.unit_id ~= nil and not self._owned_set[ev.unit_id] then
		return
	end

	local res = self._evaluator:handle_event(ev)
	if res then
		local needs_release = (ev.kind == "player_disabled")
		self:_finish_rep(res, needs_release, ev.state_name)
	end
end

--- Stop the active drill, release player if disabled (INV-4, RESET-4),
-- cancel timers, despawn owned units, and restore Psykhanium state.
-- @param reason string|nil Optional diagnostic stop reason (logged when non-nil)
function DrillController:stop(reason)
	if not self._active and next(self._owned_set) == nil then
		return
	end
	local needs_release = self._state == "AUTO_RELEASE" or self._pending_disable_state ~= nil
	-- Transition to IDLE before releasing so a re-entrant stop() from _perform_release() cannot recurse.
	self._active = false
	self._state = "IDLE"
	self._timer_target_s = nil
	self._evaluator = nil
	self._resources_restored_for_rep = false
	if needs_release then
		self:_perform_release()
	end
	self._active_unit_id = nil
	self._pending_disable_state = nil
	self._pending_disable_unit = nil
	self._owned_set = {}
	self._ports.spawner.despawn_all_owned()
	self._ports.spawner.set_unperceivable_suppressed(false)
	self._ports.hud.set_visible(false)
	if reason then
		self._ports.diagnostics.log("info", "DRILL_STOPPED", reason)
	end
end

return DrillController
