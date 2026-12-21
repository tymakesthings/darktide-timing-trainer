# Testing & Verification Strategy — Darktide Timing Trainer

Three-layer verification strategy enabling fast offline iteration on macOS while guaranteeing real runtime safety inside Darktide on Windows.

---

## 1. Layer 1 — Offline macOS LuaJIT Automated Suite

**Command:** `luajit tests/run_all.lua` (runs on macOS stock `luajit` with zero Darktide/Windows dependencies; exits non-zero on any failure).

### 1.1 Unit Tests (`tests/core/`)
- `result_test.lua`: `Result.ok`, `Result.err`, error code preservation, no nil-dereference traps.
- `math_geo_test.lua`: horizontal angle accuracy (`0 deg` back-dodge, `90 deg` left/right perpendicular, `180 deg` forward, vertical `Z` ignored), **non-zero camera yaw rotation checks** (verifying input-local dodge vectors rotate cleanly into world space), zero-vector refusal (`ERR_DEGENERATE_VECTOR`).
- `options_test.lua`: full 4-tier precedence matrix (`runtime > saved > preset > default`), boundary enforcement (`ping_buffer_ms` `0..250`, `clutter_count` `0..15`), cross-field check (`cue_jitter_min_s <= cue_jitter_max_s`), safe fallback with `ERR_INVALID_OPTION`.
- `policy_gate_test.lua`: allows ONLY `shooting_range` + `is_server == true`; rejects `hub`, `coop_complete_objective`, `survival`, `expedition`, `nil`, and `is_server == false` with `ERR_OUTSIDE_SHOOTING_RANGE` / `ERR_NOT_LOCAL_SERVER`.
- `drill_catalog_test.lua`: validates every one of the 23 V1 drills has valid ID, phase, archetype, non-empty `breeds`, valid angle preset, and positive mastery streak.
- `session_stats_test.lua`: streak increment/reset, `CANCELLED` neutrality, `TIGHT_PING` distinct from `CLEAN`, median delta computation, fail-reason counts.
- `ring_buffer_test.lua`: exact circular overwrite at `capacity = 256`, ordering preservation, zero unbounded growth (`INV-8`).

### 1.2 Property-Based / Deterministic Fuzz Tests (`tests/core/properties_test.lua`)
Using seeded `core/prng.lua` (`500+` iterations per property):
- **Angle Symmetry:** `angle_deg(enemy, player, dir) == angle_deg(enemy, player, -dir)` when pure perpendicular (`90 deg`), and `angle_deg` always lies in `[0, 180]`.
- **Ping Monotonicity (`INV-6`):** For arbitrary random valid responses, raising `ping_buffer_ms` from `p1` to `p2` (`p2 >= p1`) NEVER upgrades a grade (`FAIL` -> `TIGHT_PING` -> `CLEAN`) and never increases `ping_slack_ms`.
- **Determinism (`INV-5`):** Running identical random `TrainerEvent` streams twice produces bit-identical `EvalResult` tables.
- **Nil/Dead-Unit Safety (`INV-7`):** Random sequences containing `enemy_died`, unknown `unit_id`, duplicate `cue_started`, and out-of-order `attack_resolved` events never throw an error.

### 1.3 Deterministic Replay E2E Tests (`tests/replay/`)
Using `tests/fake_ports.lua` driving the real `core/drill_controller.lua`:
- **Trapper replay:** clean perpendicular dodge (`88 deg`), back-dodge (`10 deg` -> `FAIL_ANGLE`), early dodge (`FAIL_EARLY`), tight ping (`+35ms` slack @ `80ms` buffer -> `TIGHT_PING`), netted (`FAIL_HIT` + auto-release + resource restore + next rep).
- **Hound replay:** clean push inside `5m` (`CLEAN`), cleave intercept (`CLEAVE`), premature dodge (`FAIL_EARLY`), pounced (`FAIL_HIT` + auto-release).
- **Poxburster replay:** push + back-dodge + 0 dmg (`CLEAN`), push + stand still (`FAIL_NO_FOLLOWUP`), push + forward dodge (`FAIL_ANGLE`), blast dmg (`FAIL_HIT`).
- **Crusher Overhead replay:** late dodge (`CLEAN`), Devil's Claw `parry_block` (`CLEAN`, `PARRY`), regular non-parry block (`FAIL_GUARD_BREAK`), panic dodge during hang-time (`FAIL_EARLY`).
- **Boss Rhythm replay:** 30s Chaos Spawn survival (`CLEAN`, `SURVIVED`), grab mid-loop (`FAIL_HIT` + auto-release), Beast of Nurgle vomit buff (`FAIL_HIT`), dodge-fatigue advisory (`DODGE_FATIGUE`).
- **Multi-Threat replay:** `crusher_plus_disabler` where Trapper is dodged cleanly while Hound pounces (`FAIL` attributed to Hound); `audio_roulette` deterministic selection under seed.
- **Policy & Cleanup replay:** exiting `shooting_range` mid-rep cancels timers, despawns all owned units (leaving non-owned units intact), restores `tg_player_unperceivable` state, and ignores ambient non-owned arena enemies during grading.
- **Degraded Hook replay:** simulated `ERR_HOOK_TARGET_MISSING` disables only the affected drill while other drills start cleanly.

### 1.4 Mechanical Architecture Guard (`tests/architecture_guard_test.lua`)
Automated static checks failing CI/tests if:
1. Any file in `core/` references forbidden Darktide/DMF globals (`Managers`, `Unit`, `Vector3`, `Quaternion`, `ScriptUnit`, `BLACKBOARDS`, `POSITION_LOOKUP`, `ALIVE`, `HEALTH_ALIVE`, `Wwise`, `GameSession`, `get_mod`, `new_mod`).
2. Any file is named `utils.lua`, `helpers.lua`, `common.lua`, or `misc.lua`.
3. Any file path cited in Executable ADRs (`spec/adr/*.md` Verified Code Inventory) is missing once implementation begins (supports `--phase=spec` before Phase 1 code lands).
4. Any `update` function in `shell/` calls `mod:echo`.

---

## 2. Layer 2 — Post-Patch Hook-Drift Verifier (`tools/verify_hooks.lua`)

**Command:** `luajit tools/verify_hooks.lua ~/darktide-src`

After every Fatshark patch (once `git -C ~/darktide-src pull` completes):
1. Parses every `scripts/...lua` path and target class/method name registered in `shell/hook_adapter.lua` (and `spec/03-engine-hooks-audit.md`).
2. Verifies each file exists in `~/darktide-src/` and contains the exact symbol definition (e.g., `BtRenegadePlasmaShocktrooperShootAction`, `PlayerCharacterStateDodging.on_enter`, `PlayerUnitWeaponExtension.blocked_attack`, `MinionAttack.check_and_trigger_backstab_sound`).
3. Prints exact missing/renamed symbols and exits non-zero so breakage is caught **before launching Windows Darktide**.

---

## 3. Layer 3 — Windows Psykhanium E2E Verification Matrix

Run inside `<Darktide>/mods/darktide_timing_trainer/` with DMF Developer Mode enabled.

### 3.1 Policy & Safety Negative Tests (Mandatory Every Phase)
| ID | Scenario | Expected Result |
| :--- | :--- | :--- |
| `W-NEG-1` | Enter **Mourningstar hub**, press `start_stop_drill` and run `/dtt start trapper`. | Refuses cleanly with `ERR_OUTSIDE_SHOOTING_RANGE`; HUD stays hidden; zero errors in console. |
| `W-NEG-2` | Join a **live mission** (non-host), verify hooks and `/dtt start trapper`. | Refuses cleanly; zero HUD rendering; normal gameplay untouched; zero console spam. |
| `W-NEG-3` | In **Psykhanium**, walk through exit portal mid-rep while a Trapper is spawned. | Owned unit despawned cleanly; timers cancelled; zero crashes during transition back to hub. |
| `W-NEG-4` | Open chat box and press drill keybinds (`start_stop_drill`, `restart_rep`). | Keybinds ignored while chat has input focus. |

### 3.2 Phase 1 In-Game Tests
- `W-P1-1`: Start `trapper` (`blind_rear`) — confirm enemy spawns behind player on navmesh (not inside wall), fires net, perpendicular dodge grades `CLEAN`/`TIGHT_PING`, back-dodge grades `FAIL_ANGLE`, getting netted auto-releases camera + weapon slot cleanly within `0.35..0.5s` and queues next rep.
- `W-P1-2`: Start `hound` and `armored_hound` — verify push inside `5m` triggers `CLEAN`/`TIGHT_PING`, cleave intercept tags `CLEAVE`, getting pounced auto-releases cleanly.
- `W-P1-3`: Start `poxburster` — verify push + standing still grades `FAIL_NO_FOLLOWUP`, push + back-dodge with 0 dmg grades `CLEAN`.
- `W-P1-4`: Start `mutant`, `sniper`, `plasma_gunner`, `crusher_overhead`, `mauler_overhead`, `blind_backstab`, `ranged_volley` — verify cues fire, grading updates accurately, and Devil's Claw `parry_block` vs standard block differentiates `PARRY` vs `FAIL_GUARD_BREAK` on Crusher overhead.
- `W-P1-5`: Test `ping_buffer_ms = 0` vs `100` — confirm tight reps trigger `TIGHT_PING` warning at `100ms`.

### 3.3 Phase 2 In-Game Tests
- `W-P2-1`: Run `chaos_spawn`, `plague_ogryn`, `beast_of_nurgle`, `daemonhost` — verify Daemonhost aggros immediately, Beast vomit buff triggers `FAIL_HIT`, and auto-release works cleanly for `grabbed`, `consumed`, and `warp_grabbed`.
- `W-P2-2`: Run `twin_rinda`, `scab_captain`, `dreg_rager`, `scab_rager`, `bulwark_bait` — verify `renegade_twin_captain_two` spawns melee Rinda, Bulwark open-shield window tracks properly, and resources fully restore between reps (including corruption damage).

### 3.4 Phase 3 & Coexistence Stress Tests
- `W-P3-1`: Run `audio_roulette`, `crusher_plus_disabler`, `hound_plus_burster`, and `horde_clutter = 12` — confirm smooth frame times, clean dual-threat resolution, and zero orphaned poxwalkers after `/dtt stop`.
- `W-P3-2`: **Creature Spawner Coexistence:** Spawn a manual enemy with Creature Spawner while invisibility is ON; run a `trapper` drill; stop drill. Confirm Creature Spawner's enemy was NOT despawned and Creature Spawner's invisibility setting was NOT overwritten.
- `W-P3-3`: **Hot-Reload Stress (`Ctrl+Shift+R`):** While mid-rep with active clutter, press `Ctrl+Shift+R` **10 consecutive times**. Confirm zero duplicate hooks, zero lua errors, and clean unit cleanup on every reload.

---

## 4. Pre-Phase-1 Spikes (Run on Windows Before Full Implementation)

| Spike ID | Question to Confirm in Live Psykhanium | Spec Ref |
| :--- | :--- | :--- |
| `SPK-1` | Does hooking `PlayerCharacterStateNetted._check_transition` and `PlayerCharacterStateKnockDown._check_transition` to return `"walking"` cleanly exit `netted`/`knocked_down` and restore first-person camera + weapon slot? | `RESET-1` (`C4`) |
| `SPK-2` | When `health_extension:set_invulnerable(true)` is active, do `PlayerUnitHealthExtension.add_damage` / `PlayerUnitToughnessExtension.add_damage` still fire accurately for `FAIL_HIT` & bleedthrough? If not, confirm safe `set_invulnerable(false)` + lethal-guard reset. | `SPAWN-3` (`M4`) |
| `SPK-3` | Verify ambient Psykhanium arena enemies (`ShootingRangeSteps.enemies_loop`) do NOT interfere with drills when `tg_player_unperceivable` is suppressed (confirm suppression/isolation mechanism). | `SPAWN-3` (`H3`) |
| `SPK-4` | Confirm `renegade_twin_captain_two` localization name (Rinda vs Rodin), `chaos_daemonhost` aggro activation trigger when spawned in Psykhanium, and `renegade_rifleman` shoot dodge window. | `02-drill-catalog.md` (`M2`) |
