return {
	run = function()
		fassert(rawget(_G, "new_mod"), "`darktide_timing_trainer` encountered an error loading the Darktide Mod Framework.")

		new_mod("darktide_timing_trainer", {
			mod_script       = "darktide_timing_trainer/scripts/mods/darktide_timing_trainer/darktide_timing_trainer",
			mod_data         = "darktide_timing_trainer/scripts/mods/darktide_timing_trainer/darktide_timing_trainer_data",
			mod_localization = "darktide_timing_trainer/scripts/mods/darktide_timing_trainer/darktide_timing_trainer_localization",
		})
	end,
	packages = {},
}
