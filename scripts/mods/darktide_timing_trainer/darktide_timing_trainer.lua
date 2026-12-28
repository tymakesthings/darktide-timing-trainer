--- Single Composition Root for darktide_timing_trainer (ADR-0001).
-- Wires pure core/ to thin shell/ adapters, validates ports, and exposes DMF commands/keybinds.

local mod = get_mod("darktide_timing_trainer")

-- DMF does not add the mod directory to Lua's package.path. Install a narrow loader shim
-- so mod-local require("core.*"), require("ports.*"), and require("shell.*") resolve via
-- mod:io_dofile while keeping core/ untouched and testable under standalone LuaJIT.
-- Clear mod-local entries from package.loaded on every load so DMF hot-reload (Ctrl+Shift+R)
-- picks up changes in core/, ports/, and shell/ instead of serving stale cached modules.
for k, _ in pairs(package.loaded) do
	if type(k) == "string" and (k:match("^core%.") or k:match("^ports%.") or k:match("^shell%.")) then
		package.loaded[k] = nil
	end
end

local MOD_ROOT_PREFIX = "darktide_timing_trainer/scripts/mods/darktide_timing_trainer/"
local mod_searchers = package.searchers or package.loaders
if mod_searchers and not mod._dtt_loader_installed then
	mod._dtt_loader_installed = true
	table.insert(mod_searchers, 1, function(modname)
		if modname:match("^core%.") or modname:match("^ports%.") or modname:match("^shell%.") then
			local rel_path = MOD_ROOT_PREFIX .. modname:gsub("%.", "/")
			return function()
				return mod:io_dofile(rel_path)
			end
		end
	end)
end

local DrillController = require("core.drill_controller")
local drill_catalog = require("core.drill_catalog")
local port_contracts = require("ports.port_contracts")

local environment_gate = require("shell.environment_gate")
local diagnostics_sink = require("shell.diagnostics_sink")
local hud_element_trainer = require("shell.hud_element_trainer")
local hook_adapter_mod = require("shell.hook_adapter")
local player_adapter_mod = require("shell.player_adapter")
local spawner_adapter_mod = require("shell.spawner_adapter")
local lifecycle = require("shell.lifecycle")

local controller = nil
local spawner_adapter = nil
local update_halted = false
local trace_events = false
local runtime_overrides = {}
local active_drill_index = 1
local phase1_drills = drill_catalog.list_by_phase(1)

local function read_saved_options()
	return {
		hud_enabled = mod:get("hud_enabled"),
		show_telegraph_timer = mod:get("show_telegraph_timer"),
		hud_scale = mod:get("hud_scale"),
		ping_model = mod:get("ping_model"),
		ping_buffer_ms = mod:get("ping_buffer_ms"),
		clutter_count = mod:get("clutter_count"),
		auto_rep = mod:get("auto_rep"),
		reset_resources_between_reps = mod:get("reset_resources_between_reps"),
		loop_duration_s = mod:get("loop_duration_s"),
		strict_zero_hp = mod:get("strict_zero_hp"),
		log_reps_to_console = mod:get("log_reps_to_console"),
	}
end

local diagnostics = diagnostics_sink.new(mod, read_saved_options)
local gate = environment_gate.new()
local hud = hud_element_trainer.new(mod)

local hook_adapter = hook_adapter_mod.new(
	mod,
	function(ev)
		if trace_events and type(ev) == "table" then
			local owned_tag = ev.unit_id == nil and "nil" or (spawner_adapter and spawner_adapter.is_owned(ev.unit_id) and "owned" or "other")
			mod:echo(string.format("[DTT EVT] %s unit=%s outcome=%s", tostring(ev.kind), owned_tag, tostring(ev.outcome or "-")))
		end
		if controller then
			controller:handle_event(ev)
		end
	end,
	function()
		return controller ~= nil and controller:is_active()
	end,
	function()
		return spawner_adapter ~= nil and spawner_adapter.is_unperceivable_suppressed()
	end,
	function(unit)
		return spawner_adapter ~= nil and spawner_adapter.is_owned(unit)
	end
)

local player_adapter = player_adapter_mod.new(hook_adapter, mod)
spawner_adapter = spawner_adapter_mod.new(mod, hook_adapter, player_adapter)
player_adapter.set_despawn_fn(spawner_adapter.despawn_unit)

local ports = {
	clock = {
		now_s = function()
			return Managers and Managers.time and Managers.time:time("gameplay") or 0
		end,
	},
	gate = gate,
	spawner = spawner_adapter,
	player = player_adapter,
	hud = hud,
	diagnostics = diagnostics,
	settings = {
		get_saved = read_saved_options,
		set_saved = function(k, v)
			mod:set(k, v)
		end,
	},
}

local pcheck = port_contracts.validate(ports)
if not pcheck.ok then
	mod:error("[DTT][" .. pcheck.code .. "] " .. tostring(pcheck.detail))
	return
end

controller = DrillController.new(ports, {
	saved_global = read_saved_options(),
	runtime_overrides = runtime_overrides,
})

lifecycle.attach(mod, controller, diagnostics)

mod.update = function(dt)
	if not update_halted and controller and controller:is_active() then
		local ok, err = pcall(controller.update, controller, dt)
		if not ok then
			update_halted = true
			mod:error("[DTT][ERR_UPDATE_FAILED] " .. tostring(err))
			local stop_ok, stop_err = pcall(controller.stop, controller, "update_error")
			if not stop_ok then
				mod:error("[DTT][ERR_STOP_FAILED] " .. tostring(stop_err))
			end
		end
	end
end

local function chat_active()
	return Managers and Managers.ui and Managers.ui.chat_using_input and Managers.ui:chat_using_input()
end

mod.kb_start_stop_drill = function()
	if chat_active() then
		return
	end
	if controller:is_active() then
		controller:stop("keybind")
	else
		local spec = phase1_drills[active_drill_index]
		if spec then
			local res = controller:start(spec.id)
			if res and res.ok then
				update_halted = false
			end
		end
	end
end

mod.kb_next_drill = function()
	if chat_active() then
		return
	end
	active_drill_index = (active_drill_index % #phase1_drills) + 1
	local spec = phase1_drills[active_drill_index]
	mod:echo("[DTT] Selected: " .. mod:localize(spec.display_name_key))
end

mod.kb_restart_rep = function()
	if chat_active() then
		return
	end
	controller:next_rep()
end

mod.kb_toggle_hud = function()
	if chat_active() then
		return
	end
	local cur = mod:get("hud_enabled")
	mod:set("hud_enabled", not cur)
	hud.set_visible(not cur and controller:is_active())
end

mod:command("dtt", "Darktide Timing Trainer: /dtt <start|stop|list|ping|clutter|dump|spike|debug|trace>", function(sub, arg)
	if sub == "start" and arg then
		local res = controller:start(arg)
		if res.ok then
			update_halted = false
			mod:echo("[DTT] Started: " .. tostring(arg))
		else
			mod:echo("[DTT] " .. res.code .. ": " .. tostring(res.detail))
		end
	elseif sub == "stop" then
		controller:stop("command")
	elseif sub == "list" then
		local all = drill_catalog.list()
		for i = 1, #all do
			mod:echo(string.format("[P%d] %s (%s)", all[i].phase, all[i].id, all[i].archetype))
		end
	elseif sub == "ping" and tonumber(arg) then
		runtime_overrides.ping_buffer_ms = math.floor(tonumber(arg))
		mod:echo("[DTT] runtime ping_buffer_ms=" .. tostring(runtime_overrides.ping_buffer_ms))
	elseif sub == "clutter" and tonumber(arg) then
		runtime_overrides.clutter_count = math.floor(tonumber(arg))
		mod:echo("[DTT] runtime clutter_count=" .. tostring(runtime_overrides.clutter_count))
	elseif sub == "dump" then
		local reps = controller:recent_reps(10)
		for i = 1, #reps do
			local r = reps[i]
			mod:info(string.format("[DTT DUMP] #%s %s %s %s delta=%s angle=%s slack=%s",
				tostring(r.rep_id), tostring(r.drill_id), tostring(r.grade), tostring(r.fail_reason),
				tostring(r.delta_ms), tostring(r.dodge_angle_deg), tostring(r.ping_slack_ms)))
		end
		mod:echo(string.format("[DTT] Dumped %d recent reps to DMF log.", #reps))
	elseif sub == "spike" then
		if gate.game_mode_name() ~= "shooting_range" or not gate.is_local_server() then
			mod:echo("[DTT] ERR_OUTSIDE_SHOOTING_RANGE: /dtt spike runs only in local shooting_range.")
			return
		end
		local ok, spike = pcall(function()
			return mod:io_dofile("darktide_timing_trainer/spike/dtt_spike")
		end)
		if not ok or type(spike) ~= "table" or type(spike.run_checks) ~= "function" then
			mod:echo("[DTT] Failed to load spike/dtt_spike.lua: " .. tostring(spike))
			return
		end
		local run_ok, run_err = pcall(spike.run_checks, mod)
		if not run_ok then
			mod:echo("[DTT] spike.run_checks failed: " .. tostring(run_err))
		end
	elseif sub == "debug" then
		local p_unit = player_adapter.raw_player_pose()
		local scenario_sys = Managers and Managers.state and Managers.state.extension and Managers.state.extension:system("scripted_scenario_system")
		local has_scenario = scenario_sys and scenario_sys._current_scenario ~= nil
		local has_unperc = "n/a"
		if p_unit and has_scenario and scenario_sys.has_scenario_buff then
			has_unperc = tostring(scenario_sys:has_scenario_buff(p_unit, "tg_player_unperceivable") and true or false)
		end
		local ai_ext = p_unit and ScriptUnit.has_extension(p_unit, "attack_intensity_system")
		local can_disable_atk = (ai_ext and ai_ext.attack_allowed) and tostring(ai_ext:attack_allowed("disabling")) or "n/a"
		local buff_ext = p_unit and ScriptUnit.has_extension(p_unit, "buff_system")
		local is_undisableable = (buff_ext and buff_ext.has_keyword) and tostring(buff_ext:has_keyword("undisableable")) or "n/a"
		local owned = spawner_adapter.get_owned_units()
		local reps = controller:recent_reps(5)
		mod:echo(string.format("[DTT DBG] active=%s halted=%s owned=%d reps=%d hud=%s log=%s trace=%s unperc_supp=%s has_unperc=%s atk_disabling=%s undisableable=%s",
			tostring(controller:is_active()), tostring(update_halted), #owned, #reps,
			tostring(mod:get("hud_enabled")), tostring(mod:get("log_reps_to_console")), tostring(trace_events),
			tostring(spawner_adapter.is_unperceivable_suppressed()), has_unperc, can_disable_atk, is_undisableable))
		local t_now = (Managers and Managers.time and Managers.time.has_timer and Managers.time:has_timer("gameplay")) and Managers.time:time("gameplay") or 0
		for i = 1, #owned do
			local u = owned[i]
			local alive = ALIVE and ALIVE[u] or false
			local bb = alive and BLACKBOARDS and BLACKBOARDS[u]
			local pc = bb and bb.perception
			local bc = bb and bb.behavior
			local net_cd = (bc and type(bc.shoot_net_cooldown) == "number") and string.format("%.1f", bc.shoot_net_cooldown - t_now) or "n/a"
			mod:echo(string.format("[DTT DBG] unit[%d] alive=%s aggro=%s has_tgt=%s tgt_is_player=%s dist=%.1f los=%s net_ready=%s net_cd=%s",
				i, tostring(alive),
				tostring(pc and pc.aggro_state or "nil"),
				tostring(pc ~= nil and pc.target_unit ~= nil),
				tostring(p_unit ~= nil and pc ~= nil and pc.target_unit == p_unit),
				tonumber(pc and pc.target_distance or -1),
				pc ~= nil and tostring(pc.has_line_of_sight) or "nil",
				bc ~= nil and tostring(bc.net_is_ready) or "nil",
				net_cd))
		end
	elseif sub == "trace" then
		trace_events = not trace_events
		mod:echo("[DTT] Event trace: " .. (trace_events and "ON" or "OFF"))
	else
		mod:echo("[DTT] Usage: /dtt <start <id>|stop|list|ping <ms>|clutter <n>|dump|spike|debug|trace>")
	end
end)
