--- Shell adapter implementing DiagnosticsPort (OBS-1, OBS-2).
-- Never calls mod:echo inside per-frame update loops.

local M = {}

function M.new(mod, get_diagnostics_opts)
	return {
		emit_rep = function(wide_event)
			local opts = get_diagnostics_opts and get_diagnostics_opts() or nil
			if opts and opts.log_reps_to_console then
				mod:info(string.format(
					"[DTT REP #%s] drill=%s grade=%s reason=%s counter=%s delta=%s angle=%s slack=%s",
					tostring(wide_event.rep_id),
					tostring(wide_event.drill_id),
					tostring(wide_event.grade),
					tostring(wide_event.fail_reason),
					tostring(wide_event.counter_type),
					tostring(wide_event.delta_ms and math.floor(wide_event.delta_ms) or "n/a"),
					tostring(wide_event.dodge_angle_deg and math.floor(wide_event.dodge_angle_deg) or "n/a"),
					tostring(wide_event.ping_slack_ms and math.floor(wide_event.ping_slack_ms) or "n/a")
				))
			end
		end,
		log = function(level, code, message)
			local line = string.format("[DTT][%s] %s", tostring(code), tostring(message))
			if level == "error" then
				mod:error(line)
			elseif level == "warning" then
				mod:warning(line)
			else
				mod:info(line)
			end
		end,
	}
end

return M
