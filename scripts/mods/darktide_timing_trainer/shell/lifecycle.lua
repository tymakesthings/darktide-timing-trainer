--- Lifecycle wiring for state exits, settings changes, disable, and Ctrl+Shift+R hot-reload (GATE-3, NFR-3).

local M = {}

function M.attach(mod, controller, diagnostics)
	mod.on_all_mods_loaded = function()
		local cs = get_mod("creature_spawner")
		if cs then
			diagnostics.log("info", "COEXIST", "creature_spawner detected; non-destructive coexistence active")
		end
	end

	mod.on_game_state_changed = function(status, state_name)
		if state_name ~= "StateGameplay" or status == "exit" then
			controller:stop("state_exit")
		end
	end

	mod.on_setting_changed = function(_setting_id)
		-- Next drill start picks up updated saved options cleanly via CFG-2 precedence
	end

	mod.on_disabled = function()
		controller:stop("disabled")
	end

	mod.on_unload = function()
		controller:stop("unload")
	end
end

return M
