--- Shell adapter implementing GatePort over Darktide Managers (ADR-0002).
-- Reads game mode and session authority safely without throwing on nil managers.

local M = {}

function M.new()
	return {
		game_mode_name = function()
			local gm = Managers and Managers.state and Managers.state.game_mode
			if not gm or not gm.game_mode_name then
				return nil
			end
			return gm:game_mode_name()
		end,
		is_local_server = function()
			local gs = Managers and Managers.state and Managers.state.game_session
			if not gs or not gs.is_server then
				return false
			end
			return gs:is_server() == true
		end,
	}
end

return M
