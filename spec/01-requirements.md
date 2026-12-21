# Requirements — Darktide Timing Trainer

Stable requirement IDs (`GATE-*`, `SPAWN-*`, `RESET-*`, `EVAL-*`, `PING-*`, `PARRY-*`, `DRILL-*`, `HUD-*`, `CFG-*`, `OBS-*`) govern the Drill Catalog, Design Document, ADRs, and Verification Suite.

---

## 1. Purpose & Non-Goals

- **Goal:** Provide a standalone, zero-friction Psykhanium timing trainer for *Warhammer 40,000: Darktide* that spawns live-AI enemies at controlled distances and angles (including blind behind-camera reps), grades defensive timing/direction/counters with configurable live-server ping margins, and auto-releases/resets on failure so players can build Havoc 40 muscle memory rapidly.
- **Non-Goals:**
  - **No live-mission functionality:** The mod MUST NOT display overlays, enemy alerts, auto-dodge cues, rangefinders, outlines, or audio modifiers in live missions, the Mourningstar hub, or any mode outside the Psykhanium (`shooting_range`).
  - **No automation/macros/cheats:** The mod MUST NOT trigger automatic dodges, blocks, pushes, or attacks for the player, nor alter enemy speed/damage/hitboxes in a way that misleads muscle memory (default drills use authentic Darktide AI).
  - **No Creature Spawner hard dependency:** The mod MUST run standalone using Darktide's native `MinionSpawnManager`, while remaining safe if Creature Spawner is also installed.
  - **No custom 3D assets, textures, or audio packs in V1:** V1 uses vanilla Stingray/Wwise audio cues and DMF HUD primitives only.
  - **No external network telemetry or backend service:** All stats and wide-event diagnostics remain strictly local on the player's machine.

---

## 2. Domain Risk Tiers

| Tier | Subsystems / Paths | Audit Weight | Verification Floor |
| :--- | :--- | :---: | :--- |
| **Tier 1 (Critical)** | Environment Policy Gate (`core/policy_gate.lua`, `shell/environment_gate.lua`); Safe Minion Tracking/Despawn & Player Auto-Release (`shell/spawner_adapter.lua`, `shell/player_adapter.lua`); Hot-Reload & State-Exit Cleanup (`shell/lifecycle.lua`). | 2x | Layer 1 replay E2E + property/fuzz + negative tests + Layer 3 live Mourningstar/mission denial test + 10-cycle `Ctrl+Shift+R` stress test. |
| **Tier 2 (Core)** | Pure `core/` modules (`result.lua`, `math_geo.lua`, `options.lua`, `drill_catalog.lua`, `session_stats.lua`, `drill_controller.lua`, 4 evaluators); `shell/hook_adapter.lua` & `shell/navmesh_projection.lua`. | 1x | Layer 1 unit + property/fuzz + deterministic replay E2E + Layer 2 hook-drift verifier against `~/darktide-src`. |
| **Tier 3 (Presentation)** | `shell/hud_element_trainer.lua`, `darktide_timing_trainer_data.lua`, `darktide_timing_trainer_localization.lua`, chat command parsing/formatting. | 0.5x | Layer 1 fake-port formatting tests + Layer 3 visual & resize check in Psykhanium. |

---

## 3. Domain Invariants (Must Never Be Violated)

1. **`INV-1` (Zero Live-Mission Side Effects):** Outside `game_mode_name == "shooting_range"` **and** `game_session:is_server() == true`, zero drill hooks execute grading/mutation logic, zero units are spawned/despawned, zero player resources are modified, and zero HUD trainer elements are rendered.
2. **`INV-2` (Pure Functional Core):** No module under `scripts/mods/darktide_timing_trainer/core/` reads or writes Stingray/Darktide/DMF globals (`Managers`, `Unit`, `Vector3`, `Quaternion`, `ScriptUnit`, `BLACKBOARDS`, `POSITION_LOOKUP`, `ALIVE`, `HEALTH_ALIVE`, `Wwise`, `GameSession`, `get_mod`, `new_mod`).
3. **`INV-3` (Owned-Unit Tracking & Guaranteed Cleanup):** Every unit spawned by this mod is recorded in an owned-unit table (`owned_units[unit] = true`). Stopping a drill, leaving `shooting_range`, disabling the mod, or unloading on `Ctrl+Shift+R` despawns every still-alive owned unit and NEVER despawns units owned by other mods or the default Psykhanium arena.
4. **`INV-4` (No Stuck Disabled State or Camera):** Auto-release MUST clear disabling inputs/references and restore the player to a valid `walking` state with first-person camera and previous weapon slot restored—even if the disabling enemy was already killed or despawned mid-animation.
5. **`INV-5` (Deterministic Pure Evaluation):** Replaying the identical ordered `TrainerEvent` list and `EvaluatorOptions` against any evaluator produces bit-identical `EvalResult` and `SessionSummary` values regardless of wall-clock time or OS.
6. **`INV-6` (Monotonic Ping-Margin Tightening):** Increasing `ping_buffer_ms` from `p1` to `p2` (`p2 >= p1`) can never turn a `FAIL_*` or `TIGHT_PING` result into a `CLEAN` result, and never increases reported `ping_slack_ms`.
7. **`INV-7` (Nil/Dead-Unit Resilience):** Any event referencing a nil, destroyed, or dead enemy/player unit MUST be ignored safely or resolved to an aborted rep—never throwing an unhandled Lua error.
8. **`INV-8` (Bounded Memory & Per-Frame Discipline):** Diagnostics ring buffers have a fixed compile-time maximum capacity (default `256` reps). The `update(dt)` loop performs zero unbounded array growth, zero `mod:echo` calls, and zero unnecessary per-frame table allocations when idle.

---

## 4. Functional Requirements

### 4.1 Environment Policy Gate (Tier 1)
- **`GATE-1`:** Before starting any drill, spawning any unit, modifying `tg_player_unperceivable` / invulnerability, or emitting trainer HUD data, the mod MUST verify both `game_mode_name == "shooting_range"` and `is_server == true`.
  - *Negative case:* In `coop_complete_objective`, `hub`, `prologue`, `survival`, `expedition`, or any remote-client session, every drill command and keybind MUST refuse with `ERR_OUTSIDE_SHOOTING_RANGE` or `ERR_NOT_LOCAL_SERVER`, produce zero state changes, and emit at most one user-facing refusal message per command invocation.
  - *Verification:* Layer 1 `tests/policy_gate_test.lua` + Layer 3 Mourningstar/mission test.
- **`GATE-2`:** Every hooked engine callback in `shell/hook_adapter.lua` MUST short-circuit immediately on its first lines if `drill_session_active == false` or `policy_gate` denies execution, forwarding untouched arguments to the original engine function with zero side effects.
  - *Negative case:* When a hook fires while a drill is inactive (e.g., player sparring manually in Psykhanium or playing a mission), the hook MUST NOT alter arguments, return values, or internal counters.
  - *Verification:* Layer 1 hook-short-circuit replay test + Layer 3 live mission smoke test.
- **`GATE-3`:** On `on_game_state_changed` exiting `StateGameplay`, or when `game_mode_name` ceases to be `"shooting_range"`, the mod MUST immediately abort the active drill, despawn all owned units, clear active timers, and hide the trainer HUD.
  - *Negative case:* Leaving Psykhanium via the portal mid-rep MUST leave zero stale timers or references pointing to destroyed worlds/units.
  - *Verification:* Layer 1 lifecycle cleanup test + Layer 3 portal-exit test.

### 4.2 Standalone Spawning & Navmesh Projection (Tier 1–2)
- **`SPAWN-1`:** The mod MUST spawn drill targets standalone using `Managers.state.minion_spawn:spawn_minion(breed_name, position, rotation, side_id, param_table)` with `side_id = 2`, `optional_aggro_state = "aggroed"`, `optional_target_unit = player_unit`, and `spawn_source = "darktide_timing_trainer"`.
  - *Negative case:* If `minion_spawn` is unavailable or returns `nil`, fail the spawn cleanly with `ERR_SPAWN_FAILED`, do not record nil in `owned_units`, and pause/abort the rep without crashing.
  - *Verification:* Layer 1 spawner port test + Layer 3 Psykhanium spawn test.
- **`SPAWN-2`:** Relative spawn positions (distance `d`, azimuth angle `theta` relative to player camera forward flat vector) MUST be projected onto the navmesh via `NavQueries.position_on_mesh_with_outside_position` and checked for line-of-sight / raycast clearance. If the primary angle is blocked by a wall or off-navmesh, try deterministic fallback angles (`+25, -25, +50, -50, +90, -90, +180` deg) before returning `ERR_NO_NAVMESH_POSITION`.
  - *Negative case:* Spawning facing a solid wall at `14m` MUST never place a Trapper inside geometry or drop a Hound outside the arena.
  - *Verification:* Layer 1 geometry fallback tests + Layer 3 corner-spawn test in Psykhanium.
- **`SPAWN-3`:** While a drill is actively running, the mod MUST temporarily suppress the Psykhanium's default `tg_player_unperceivable` buff (and coordinate cleanly with Creature Spawner if installed) so spawned enemies actually perceive and attack the player, then restore the prior state when the drill stops. **Because `ShootingRangeSteps.enemies_loop` spawns default arena enemies `aggroed`, active drills MUST isolate the player from ambient arena enemies** (by suppressing/despawning only during drill start OR running in a cleared drill zone / ignoring non-owned units in grading and preventing ambient interference via range/isolation policy verified in Pre-Phase-1 Spike).
  - *Negative case:* Stopping a drill MUST NOT permanently leave the player targetable by default Psykhanium dummy enemies if Creature Spawner expects invisibility enabled, and MUST restore prior invulnerability setting. Ambient arena enemies MUST NOT corrupt a drill's grade.
  - *Verification:* Layer 1 coexistence replay + Layer 3 Creature Spawner toggle & ambient-aggro isolation test.
- **`SPAWN-4`:** The mod MUST track only its own spawned units (`owned_units`) and despawn them via `MinionSpawnManager:despawn_minion(unit)` (checking `ALIVE[unit]`) on rep reset, drill stop, drill switch, disable, and unload.
  - *Negative case:* Ambient Psykhanium enemies or units spawned manually by Creature Spawner MUST remain untouched when stopping a drill.
  - *Verification:* Layer 1 ownership-isolation test + Layer 3 mixed-spawn test.

### 4.3 Auto-Release & Zero-Friction Rep Reset (Tier 1)
- **`RESET-1`:** On player failure resulting in a disabled state (`netted`, `pounced`, `mutant_charged`, `grabbed`, `consumed`, `warp_grabbed`, `knocked_down`, `catapulted`), the mod MUST record the failure event immediately, display the feedback grade, and execute safe auto-release within `auto_release_delay_s` (default `0.35s`, range `0.0..1.5s`)—never requiring manual restart or waiting for death.
  - *Implementation status:* Clearing `disabling_unit` / despawning the enemy is source-verified for `pounced`, `mutant_charged`, `grabbed`, `consumed`, and `warp_grabbed`. **`netted` and `knocked_down` exit only when `assist_done == true` (private `self._assist` field) — marked `[UNVERIFIED — PRE-PHASE-1 SPIKE]` until a concrete hookable transition path (e.g., hooking `_check_transition` on the state class) is proven in-game.**
  - *Negative case:* If the disabling enemy dies or is despawned before the release delay elapses, the mod MUST still verify the player exits the disabled state without soft-locking.
  - *Verification:* Layer 1 state-release replay + Layer 3 test per disabler/boss state.
- **`RESET-2`:** Between reps (after a configurable `inter_rep_delay_s`, default `2.0s`, range `0.5..5.0s`), the mod MUST restore the player to full HP, clear permanent/corruption damage, restore 100% toughness, restore 100% stamina, and reset `consecutive_dodges` to `0` (when `reset_resources_between_reps` is enabled, default `true`).
  - *Negative case:* If the player unit is invalid/dead during reset, refuse safely with `ERR_PLAYER_UNIT_MISSING` and stop the drill instead of throwing.
  - *Verification:* Layer 3 reset check after taking Crusher overhead / Daemonhost corruption.
- **`RESET-3`:** Single-cue and intercept drills (Archetypes 1 & 2) MUST support **continuous auto-rep mode** (default `true`) and **manual step mode** (next rep via keybind). Boss/elite rhythm drills (Archetype 3) reset on loop duration completion, player failure, or manual restart keybind.
  - *Negative case:* Rapidly pressing the restart keybind multiple times MUST be idempotent and never stack duplicate spawned enemies.
  - *Verification:* Layer 1 idempotent restart test + Layer 3 spam-restart check.
- **`RESET-4`:** When a player presses the **Stop Drill** keybind or executes `/dtt stop`, all pending rep timers cancel immediately, auto-release triggers if disabled, owned units despawn, and prior Psykhanium flags restore.
  - *Negative case:* No enemy may spawn after `/dtt stop` due to a lingering delayed callback.
  - *Verification:* Layer 1 timer-cancellation test.

### 4.4 Timing Evaluation & Grading (Tier 2)
- **`EVAL-1` (Archetype 1 — Single-Cue Dodge/Slide):** Compute `delta_ms = (response_t - cue_t) * 1000` and horizontal `dodge_angle_deg` between the player's world dodge direction vector and the flat enemy-to-player vector (`0 deg` = straight away / back-dodge, `90 deg` = pure perpendicular, `180 deg` = straight toward enemy). Grade into closed outcomes: `CLEAN`, `TIGHT_PING`, `FAIL_EARLY`, `FAIL_LATE`, `FAIL_ANGLE`, `FAIL_HIT`, or `CANCELLED`.
  - *Negative case:* A back-dodge (`dodge_angle_deg < min_perp_angle_deg`, e.g., `< 55 deg` on Trapper/Mutant/Sniper/Plasma) MUST fail with `FAIL_ANGLE` even if the player dodged inside the millisecond window and avoided getting hit by terrain/luck.
  - *Verification:* Layer 1 `math_geo` & evaluator unit/property tests.
- **`EVAL-2` (Archetype 2 — Active Intercept & Push-Window):** For Pox Hound and Poxburster, track leap/lunge start time, active intercept window, player push (`ActionPush._push` / `action_push.has_pushed`) or melee cleave hit (`stagger` / damage applied to target), and for Poxburster verify the **mandatory Step 2 follow-up back-dodge** before detonation.
  - *Negative case:* Pushing a Poxburster inside the leap window and standing still (taking blast damage or skipping follow-up dodge) MUST fail with `FAIL_NO_FOLLOWUP`, never `CLEAN`.
  - *Verification:* Layer 1 two-step state-machine tests + Layer 3 Burster rep test.
- **`EVAL-3` (Archetype 3 — Boss & Elite Rhythm Loop):** Track sustained survival over `loop_duration_s` (default `30s`, configurable `15..120s`). Count HP hits, toughness bleedthrough hits, guard-breaks, max consecutive dodges (dodge fatigue events where `consecutive_dodges > dr_start`), signature-move escapes/hits (Chaos Spawn grab, Plague Ogryn charge/slam, Beast of Nurgle vomit buff `chaos_beast_of_nurgle_hit_by_vomit`, Daemonhost grab/warp sweep, Captain/Rinda overhead/dash).
  - *Negative case:* Completing a 30s loop by spamming dodges past fatigue or eating a Chaos Spawn grab MUST NOT report a `CLEAN` mastery pass.
  - *Verification:* Layer 1 rhythm evaluator replay + Layer 3 Chaos Spawn / Plague Ogryn tests.
- **`EVAL-4` (Archetype 4 — Multi-Threat Audio Discrimination):** Support weighted random selection from a drill's threat pool (e.g., Blind Audio Roulette) and concurrent dual-threat spawning (e.g., Crusher + Disabler). Each active threat runs its own evaluator instance keyed by enemy unit ID, and the rep passes only when **every** concurrent threat resolves cleanly without any `FAIL_*`.
  - *Negative case:* Correctly dodging a Trapper net while getting grabbed by a concurrent Hound MUST record a rep failure attributed to the Hound.
  - *Verification:* Layer 1 concurrent-threat replay tests.
- **`EVAL-5` (Early-Cancel / Kill Resolution):** If the player kills or fatally staggers an enemy *before* the telegraph cue fires (unless the drill explicitly permits pre-cue intercepts), mark the rep `CANCELLED` (neutral—neither breaks streak nor inflates clean count) and queue the next rep.
  - *Negative case:* Killing a spawned Trapper before she clicks her net gun MUST NOT increment `clean_streak`.
  - *Verification:* Layer 1 evaluator unit test.
- **`EVAL-6` (Session Streak & Accuracy Tracking):** Maintain per-drill and session totals: `total_reps`, `clean_count`, `tight_ping_count`, `fail_counts_by_reason`, `current_streak`, `best_streak`, `median_delta_ms`, and `min_ping_slack_ms`.
  - *Negative case:* `CANCELLED` reps MUST NOT alter `current_streak`, `clean_rate`, or latency percentiles.
  - *Verification:* Layer 1 `session_stats` unit/property tests.

### 4.5 Conservative Safety Margin / Ping-Aware Grading (Tier 2)
- **`PING-1`:** Support configurable `ping_buffer_ms` (a conservative timing **safety margin** representing target live-server RTT/jitter) with valid presets `{0, 40, 60, 80, 100, 120}` (integer bounds `0..250`).
  - *Note:* Darktide applies per-attack server-side lag compensation (`lag_compensation_rewind_s`), so effective real-server penalty is lower than raw RTT on compensated attacks (roughly `0.5 × rewind` for Hound/Mutant, full rewind for melee/Sniper/Plasma; see [03-engine-hooks-audit.md](./03-engine-hooks-audit.md#6-lag-compensation-by-attack)). By default, `ping_model` supports `"conservative_flat"` (treats `ping_buffer_ms` directly as safety margin) or `"compensated"` (scales by per-attack `1 - comp_factor`).
  - *Negative case:* Out-of-bounds values (e.g., `-20`, `500`, `"fast"`) MUST be rejected by `ValidateOnStart` / options setter with `ERR_INVALID_OPTION`.
  - *Verification:* Layer 1 options validation tests.
- **`PING-2`:** For every graded timing window, compute `ping_slack_ms = window_end_ms - response_ms` (and equivalent intercept/dodge clearance margin) and compare against `effective_margin_ms`. If the rep succeeded locally (`0ms`) **but** `ping_slack_ms < effective_margin_ms`, downgrade the grade from `CLEAN` to `TIGHT_PING` and display the exact warning (e.g., `TIGHT — MARGIN <80ms`).
  - *Negative case:* `TIGHT_PING` reps MUST be tracked distinctly from `CLEAN` reps and never falsely report full margin-safe mastery.
  - *Verification:* Layer 1 monotonic property test (`INV-6`).
- **`PING-3`:** Optionally display the configured ping buffer continuously in the HUD header when `ping_buffer_ms > 0` so the player always knows the active grading standard.
  - *Verification:* Layer 3 HUD inspection.

### 4.6 Auto-Parry & Weapon-Counter Recognition (Tier 2)
- **`PARRY-1`:** Detect `perfect_block` (`block_component.is_perfect_blocking`, base `300ms` window plus `stat_buffs.perfect_block_timing`), weapon special `parry_block` (Devil's Claw Sword), and `block_unblockable` actions (`Block.attack_is_blockable`) when evaluating Crusher/Mauler overheads, Rager flurries, Bulwark attacks, and Boss melee swings.
  - *Negative case:* Standard non-parry blocking of an `unblockable = true` Crusher overhead (`chaos_ogryn_executor_cleave`) MUST NOT register as a valid parry counter; it registers as `FAIL_GUARD_BREAK` / `FAIL_HIT`.
  - *Verification:* Layer 1 parry event replay + Layer 3 Devil's Claw vs regular sword test.
- **`PARRY-2`:** Grade clean parry/perfect-block counters as `CLEAN` with counter-type tag `PARRY` (or `PERFECT_BLOCK`) and compute reaction slack against the attack's `attack_anim_damage_timings` value.
  - *Verification:* Layer 1 evaluator unit test + Layer 3 in-game parry check.

### 4.7 Drill Catalog & Global Modifiers (Tier 2)
- **`DRILL-1`:** Load all 23 V1 drills declaratively from `core/drill_catalog.lua` as documented in [02-drill-catalog.md](./02-drill-catalog.md).
  - *Negative case:* Selecting an unknown drill ID MUST return `ERR_UNKNOWN_DRILL_ID` without altering the active drill.
  - *Verification:* Layer 1 catalog schema validator.
- **`DRILL-2`:** Provide a global **Horde Clutter** modifier (`clutter_count`, integer `0..15`, default `0`) that spawns `clutter_count` `chaos_poxwalker` units orbiting at `4..8m` to simulate realistic dodge-lane congestion and audio mixing on any drill.
  - *Negative case:* Clutter units are owned by `owned_units` and despawned on drill stop/switch; they MUST NOT overwrite the primary threat's grading outcome unless `strict_zero_damage` is enabled for the drill.
  - *Verification:* Layer 1 clutter modifier test + Layer 3 mixed-horde rep check.
- **`DRILL-3`:** Provide spawn-angle presets: `front` (`0 deg`), `flank_left` (`-90 deg`), `flank_right` (`+90 deg`), `flank_random` (`±90 deg`), `blind_rear` (`180 deg ± 20 deg`), and `random_360` (`0..359 deg`).
  - *Verification:* Layer 1 geometry tests + Layer 3 blind rear audio reps.
- **`DRILL-4`:** Provide a **Randomized Cue Delay** option (`cue_jitter_min_s`, `cue_jitter_max_s`, default `0.0..0.8s`) before spawn/engage so players cannot memorize a metronome cadence instead of reacting to audio cues.
  - *Verification:* Layer 1 PRNG determinism test.
- **`DRILL-5`:** Allow `armored_hound_variant` toggle on Hound drills to practice against `chaos_armored_hound` alongside standard `chaos_hound`.
  - *Verification:* Layer 1 catalog check + Layer 3 Psykhanium spawn check.

### 4.8 HUD, Controls & Localization (Tier 3)
- **`HUD-1`:** Register a single compact HUD element via `mod:register_hud_element` displaying: active drill name & rep counter, active ping buffer, last-rep grade banner (`CLEAN` / `TIGHT @80ms` / `FAIL: ANGLE`), reaction delta (`+420ms`), dodge angle (`88 deg PERP`) or counter tag (`PUSH`, `PARRY`, `CLEAVE`), and current/best streak.
  - *Negative case:* HUD element MUST render nothing (invisible / zero-cost draw) whenever outside `shooting_range` or when no drill is active (unless pinned for layout preview inside `shooting_range`).
  - *Verification:* Layer 1 fake `HudPort` + Layer 3 Custom HUD compatibility check.
- **`HUD-2`:** Provide optional **minimal audio-only training mode** (`show_telegraph_timer = false` by default) so players train real ears/eyes rather than watching a countdown bar. Users may enable `show_telegraph_timer = true` strictly for initial learning/calibration.
  - *Verification:* Layer 3 toggle inspection.
- **`HUD-3`:** Provide DMF keybinds (`start_stop_drill`, `next_drill`, `restart_rep`, `toggle_hud`) and chat commands (`/dtt start <drill_id>`, `/dtt stop`, `/dtt list`, `/dtt ping <ms>`, `/dtt clutter <n>`, `/dtt stats`, `/dtt dump`).
  - *Negative case:* Keybinds MUST be ignored when chat input is open (`Managers.ui:chat_using_input()`).
  - *Verification:* Layer 1 command parser tests + Layer 3 chat-open check.
- **`HUD-4`:** Store all visible UI strings in `darktide_timing_trainer_localization.lua` (`en` complete for V1).
  - *Verification:* Layer 1 localization key coverage check.

### 4.9 Configuration & Options (Tier 2)
- **`CFG-1`:** Enforce strict ISP-sliced option tables (`GateOptions`, `SpawnerOptions`, `EvaluatorOptions`, `HudOptions`, `DiagnosticsOptions`) composed at the single entry point `darktide_timing_trainer.lua`.
  - *Verification:* Layer 1 architecture guard + options unit tests.
- **`CFG-2`:** Apply explicit configuration precedence (highest wins) so drill presets are never shadowed by DMF widget defaults:
  1. Runtime chat/keybind override (session-scoped)
  2. Explicit per-drill user override (stored only when user explicitly changed a field for that drill)
  3. Active drill preset defaults (`core/drill_catalog.lua`)
  4. Saved global DMF Mod Options (`mod:get`)
  5. Safe static code defaults (`core/options.lua`)
  *(Note: Because DMF `mod:get` always returns either a saved value or a widget's `default_value`, placing drill presets above global defaults prevents silent shadowing.)*
  - *Verification:* Layer 1 precedence test matrix.
- **`CFG-3`:** Validate all option types, min/max bounds, and cross-field constraints (`cue_jitter_min_s <= cue_jitter_max_s`) via `validate_options` on startup and on every `on_setting_changed`.
  - *Negative case:* Invalid option values fall back to safe defaults with a structured `ERR_INVALID_OPTION` diagnostic log (never crashing the game load).
  - *Verification:* Layer 1 options validation tests.

### 4.10 Observability & Patch-Drift Safety (Tier 2)
- **`OBS-1`:** Emit exactly **one structured wide-event record per completed rep** into a bounded ring buffer (`max_entries = 256`) containing: `rep_id`, `drill_id`, `archetype`, `breed_name`, `cue_t`, `response_t`, `delta_ms`, `dodge_angle_deg`, `counter_type`, `ping_buffer_ms`, `ping_slack_ms`, `grade`, `fail_reason`, `consecutive_dodges`, `clutter_count`, `timestamp_s`.
  - *Verification:* Layer 1 ring-buffer overflow & schema tests.
- **`OBS-2`:** Provide `/dtt dump` (or optional DMF debug toggle) to print a compact summary / last-N reps to DMF console logs; zero `mod:echo` calls inside `update(dt)` or per-frame hooks.
  - *Verification:* Layer 1 architecture guard scanning hot paths for `echo`.
- **`OBS-3`:** Attach hooks via `pcall`-guarded `hook_require` registration so that if a future Fatshark patch renames a single non-core BT action (e.g., `BtRenegadePlasmaShocktrooperShootAction`), the mod logs `ERR_HOOK_TARGET_MISSING` with the exact script/symbol name, marks only that drill unavailable, and leaves all other drills operational.
  - *Verification:* Layer 1 degraded-hook test + Layer 2 `tools/verify_hooks.lua`.

---

## 5. Non-Functional Requirements

- **`NFR-1` (Policy & EAC Safety):** Pure client-side Lua via standard DML/DMF bundle patching. Zero DLLs, zero memory patching, zero network packet manipulation, zero live-mission gameplay alterations.
- **`NFR-2` (Frame-Time & Allocation Targets):** Aspirational targets (measured in Layer 3 via `os.clock()` micro-profiling / optional debug counter during 60s clutter runs): idle overhead outside drills `< 0.05ms/frame` (single boolean short-circuit per hook); active drill `update(dt)` `< 0.25ms/frame` with zero per-frame allocations of history/string tables.
- **`NFR-3` (Reliability & Hot-Reload Safety):** Pressing `Ctrl + Shift + R` (DMF hot-reload) mid-drill MUST cleanly despawn owned units, restore Psykhanium buffs, re-register hooks safely via `allow_rehooking = true` / clean uninstall, and never leave duplicate active hooks or orphaned HUD elements.
- **`NFR-4` (Patch Maintainability):** Every Darktide script path and symbol lives exclusively in `shell/hook_adapter.lua`, `shell/spawner_adapter.lua`, `shell/player_adapter.lua`, and `shell/navmesh_projection.lua` so post-patch diffs stay isolated and machine-checkable via `tools/verify_hooks.lua`.
- **`NFR-5` (Cross-Platform Dev Ergonomics):** 100% of `core/` logic and offline tests run on macOS using stock `luajit` with zero Windows/Darktide runtime dependencies.
