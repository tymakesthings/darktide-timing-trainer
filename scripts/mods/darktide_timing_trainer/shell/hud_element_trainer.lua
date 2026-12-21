--- Shell adapter implementing HudPort (HUD-1..2).
-- Renders nothing outside shooting_range or when no drill is active.

local M = {}

function M.new(mod)
	local visible = false
	local latest_summary = nil

	return {
		render = function(summary, _hud_opts)
			latest_summary = summary
		end,
		notify = function(message_key, _params)
			local text = mod:localize(message_key)
			mod:echo(text or tostring(message_key))
		end,
		set_visible = function(flag)
			visible = flag == true
		end,
		get_snapshot = function()
			if not visible then
				return nil
			end
			return latest_summary
		end,
	}
end

return M
