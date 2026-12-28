--- Shell adapter implementing DiagnosticsPort (OBS-1, OBS-2).
-- Never calls mod:echo inside per-frame update loops.

local M = {}

local function is_finite_number(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function format_rep_line(wide_event)
	local grade = tostring(wide_event.grade or "?")
	local reason = wide_event.fail_reason and (" (" .. tostring(wide_event.fail_reason) .. ")") or ""
	local parts = {
		string.format("[DTT #%s] %s %s%s", tostring(wide_event.rep_id), tostring(wide_event.drill_id), grade, reason),
	}
	if wide_event.counter_type then
		parts[#parts + 1] = tostring(wide_event.counter_type)
	end
	if is_finite_number(wide_event.delta_ms) then
		parts[#parts + 1] = string.format("delta=%dms", math.floor(wide_event.delta_ms + 0.5))
	end
	if is_finite_number(wide_event.dodge_angle_deg) then
		parts[#parts + 1] = string.format("angle=%d deg", math.floor(wide_event.dodge_angle_deg + 0.5))
	end
	if is_finite_number(wide_event.ping_slack_ms) then
		local slack = math.floor(wide_event.ping_slack_ms + 0.5)
		parts[#parts + 1] = string.format("slack=%+dms", slack)
	end
	return table.concat(parts, " | ")
end

function M.new(mod, get_diagnostics_opts)
	return {
		emit_rep = function(wide_event)
			local opts = get_diagnostics_opts and get_diagnostics_opts() or nil
			local line = format_rep_line(wide_event)
			if not opts or opts.hud_enabled ~= false then
				mod:echo(line)
			end
			if opts and opts.log_reps_to_console then
				mod:info(line)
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
