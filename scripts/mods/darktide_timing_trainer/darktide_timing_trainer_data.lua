local mod = get_mod("darktide_timing_trainer")

return {
	name = mod:localize("mod_name"),
	description = mod:localize("mod_description"),
	is_togglable = true,
	allow_rehooking = true,
	options = {
		widgets = {
			{
				setting_id = "hud_enabled",
				type = "checkbox",
				default_value = true,
			},
			{
				setting_id = "show_telegraph_timer",
				type = "checkbox",
				default_value = false,
			},
			{
				setting_id = "hud_scale",
				type = "numeric",
				default_value = 1.0,
				range = { 0.7, 1.5 },
				decimals_number = 2,
			},
			{
				setting_id = "ping_model",
				type = "dropdown",
				default_value = "conservative_flat",
				options = {
					{ text = "opt_ping_model_flat", value = "conservative_flat" },
					{ text = "opt_ping_model_compensated", value = "compensated" },
				},
			},
			{
				setting_id = "ping_buffer_ms",
				type = "numeric",
				default_value = 80,
				range = { 0, 250 },
			},
			{
				setting_id = "clutter_count",
				type = "numeric",
				default_value = 0,
				range = { 0, 15 },
			},
			{
				setting_id = "auto_rep",
				type = "checkbox",
				default_value = true,
			},
			{
				setting_id = "reset_resources_between_reps",
				type = "checkbox",
				default_value = true,
			},
			{
				setting_id = "loop_duration_s",
				type = "numeric",
				default_value = 30,
				range = { 15, 120 },
			},
			{
				setting_id = "strict_zero_hp",
				type = "checkbox",
				default_value = true,
			},
			{
				setting_id = "log_reps_to_console",
				type = "checkbox",
				default_value = false,
			},
			{
				setting_id = "start_stop_drill",
				type = "keybind",
				default_value = {},
				keybind_trigger = "pressed",
				keybind_type = "function_call",
				function_name = "kb_start_stop_drill",
			},
			{
				setting_id = "next_drill",
				type = "keybind",
				default_value = {},
				keybind_trigger = "pressed",
				keybind_type = "function_call",
				function_name = "kb_next_drill",
			},
			{
				setting_id = "restart_rep",
				type = "keybind",
				default_value = {},
				keybind_trigger = "pressed",
				keybind_type = "function_call",
				function_name = "kb_restart_rep",
			},
			{
				setting_id = "toggle_hud",
				type = "keybind",
				default_value = {},
				keybind_trigger = "pressed",
				keybind_type = "function_call",
				function_name = "kb_toggle_hud",
			},
		},
	},
}
