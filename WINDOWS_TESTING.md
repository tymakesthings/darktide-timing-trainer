# Windows Psykhanium Testing Runbook

Step-by-step instructions to install, run spikes, and verify `darktide_timing_trainer` on Windows.

---

## 1. Prerequisites
- Darktide Mod Loader (**DML**) + Darktide Mod Framework (**DMF**) installed and patched (`toggle_darktide_mods.bat` already run).
- `git` installed on Windows (optional if copying manually).
- **Recommended:** Enable **DMF Developer Mode** (`F4` -> *Mod Options* -> *Darktide Mod Framework* -> *Developer Mode* = On) so `Ctrl + Shift + R` hot-reloads mods and Lua errors surface immediately.

---

## 2. Install / Update the Mod

From PowerShell inside your cloned `darktide-timing-trainer` repo:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\setup_windows.ps1
```

If Darktide is in a custom Steam library:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\setup_windows.ps1 `
  -DarktidePath "D:\SteamLibrary\steamapps\common\Warhammer 40,000 DARKTIDE"
```

- Default `-Mode Junction` links `<Darktide>\mods\darktide_timing_trainer` to your repo so future updates are just `git pull` + `Ctrl + Shift + R` in-game.
- Use `-Mode Copy` if you prefer copying files into `mods\`.
- The script automatically appends `darktide_timing_trainer` to `<Darktide>\mods\mod_load_order.txt` if missing.

---

## 3. Quick Smoke Check (Before Entering Psykhanium)

1. Launch Darktide and load into the **Mourningstar hub**.
2. Open chat and run:
   - `/dtt list` — should print all drills (`[P1] trapper ...`).
   - `/dtt start trapper` — **`W-NEG-1`**: MUST refuse cleanly with `ERR_OUTSIDE_SHOOTING_RANGE`, zero HUD, zero Lua errors.
3. Open chat and press your configured `start_stop_drill` / `restart_rep` keybinds — **`W-NEG-4`**: MUST be ignored while chat has focus.
4. *(Separate pass)* Join a **live mission** as a non-host (**`W-NEG-2`**): confirm `/dtt start trapper` refuses cleanly, zero HUD renders, and normal gameplay is untouched.

---

## 4. Enter Psykhanium & Run Spikes (`SPK-1..4`)

Walk into the **Psykhanium (Meat Grinder)** and run:

```
/dtt spike
```

This checks and prints:
- **`SPK-4`**: `renegade_twin_captain` and `renegade_twin_captain_two` `display_name` + localized strings.
- **`SPK-2`**: Player `is_invulnerable` state.
- **`SPK-3`**: Whether `tg_player_unperceivable` is currently applied.

Then manually test:
- **`SPK-1` (Auto-release):** Run `/dtt start trapper`. Let the Trapper net you. Confirm you exit `netted` cleanly within ~`0.5s`, your first-person camera and weapon slot recover normally, and the next rep queues cleanly. Repeat with `/dtt stop` mid-disable.
- **`SPK-2` (Damage callbacks):** During `/dtt start trapper` or `/dtt start hound`, take a hit and check `/dtt dump` to confirm `FAIL_HIT` fires while invulnerability/reset works as expected.
- **`SPK-3` (Ambient enemies):** While a drill is running (`tg_player_unperceivable` suppressed), observe whether ambient Meat Grinder enemies aggro you or interfere with grading.
- **`SPK-4` (Daemonhost):** Check `chaos_daemonhost` behavior once Phase 2 drills are enabled.

---

## 5. Phase 1 Functional Checks (`W-P1-1..5`)

| Drill Command | What to Verify |
| :--- | :--- |
| `/dtt start trapper` | Spawns on navmesh behind you (`blind_rear`). Perpendicular dodge = `CLEAN`/`TIGHT_PING`; back-dodge = `FAIL_ANGLE`; netted = `FAIL_HIT` + auto-release. |
| `/dtt start hound` | Push inside `5m` = `CLEAN`/`TIGHT_PING`; cleave = `CLEAVE`; pounce = `FAIL_HIT` + auto-release. |
| `/dtt start armored_hound` | Same as `hound` (confirm breed label is `chaos_armored_hound`, not `chaos_hound`). |
| `/dtt start poxburster` | Push + stand still = `FAIL_NO_FOLLOWUP`; push + back-dodge + 0 dmg = `CLEAN`. |
| `/dtt start mutant` | Dodge window fires; grab auto-releases cleanly. |
| `/dtt start sniper` / `plasma_gunner` | Cues fire (provisional `_start_aiming` timing until Phase 2 `_update_aiming` refinement). |
| `/dtt start crusher_overhead` / `mauler_overhead` | Cues fire; note Devil's Claw `parry_block` vs normal perfect block (`is_parry_block`) is still deferred (`false`). |
| `/dtt start blind_backstab` / `ranged_volley` | Backstab audio cue filters to local player; ranged volley checks dodge/slide rules. |
| `/dtt ping 100` then `/dtt ping 0` | Tight valid reps show `TIGHT_PING` at `100ms` and `CLEAN` at `0ms`. |
| `/dtt dump` | Prints the last 10 reps (`grade`, `fail_reason`, `delta_ms`, `dodge_angle_deg`, `ping_slack_ms`) to the DMF log. |
| Exit portal mid-rep (**`W-NEG-3`**) | Spawns are despawned, timers cancel, zero errors returning to hub. |

---

## 6. Collecting Logs & Reporting Results

If anything errors or behaves unexpectedly:
1. Run `/dtt dump` in chat.
2. Grab the latest log from:
   `%APPDATA%\Fatshark\Darktide\console_logs\`
3. Share any lines containing `[DTT]`, `[SPK-`, or `Lua Error` (plus whether `SPK-1..4` passed or failed).
4. Remember to test **10 consecutive `Ctrl + Shift + R` hot-reloads** mid-rep once basic drills pass (`W-P3-3`).
