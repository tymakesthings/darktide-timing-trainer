# Architecture & Design — Darktide Timing Trainer

Architectural contract linking [01-requirements.md](./01-requirements.md), [02-drill-catalog.md](./02-drill-catalog.md), and [03-engine-hooks-audit.md](./03-engine-hooks-audit.md) to module boundaries, schemas, state machines, ports, options, errors, and observability.

---

## 1. Layering: Functional Core, Imperative Shell (FCIS)

```text
[Darktide / Stingray / DMF]        Imperative Shell (shell/)
  hook_adapter, spawner_adapter,     • parse engine args -> normalized TrainerEvent
  player_adapter, navmesh_proj,      • enforce shooting_range + is_server Policy Gate
  environment_gate, hud_element,     • execute spawn / despawn / auto-release commands
  diagnostics_sink, lifecycle        • render HUD snapshots & handle DMF options/cmds
                │ implements
          [ports/*.lua]            Narrow consumer-owned port contracts (zero engine types)
                │ calls
          [core/*.lua]             Pure Functional Core (LuaJIT-runnable on macOS)
            result, math_geo,        • zero globals (Managers, Unit, Vector3, get_mod, etc.)
            options, policy_gate,    • deterministic PRNG (injected seed)
            drill_catalog,           • 4 evaluator FSMs + DrillController
            evaluators/*,            • pure session stats & bounded ring buffer
            session_stats,
            drill_controller
```

### Exact Repository & DMF Mod Layout (`~/src/darktide-timing-trainer/`)

```text
darktide-timing-trainer/
├── darktide_timing_trainer.mod               # DMF entry descriptor (new_mod)
├── scripts/
│   └── mods/
│       └── darktide_timing_trainer/
│           ├── darktide_timing_trainer.lua   # Single Composition Root (wiring only)
│           ├── darktide_timing_trainer_data.lua
│           ├── darktide_timing_trainer_localization.lua
│           ├── core/                         # PURE — zero Darktide/DMF globals
│           │   ├── result.lua
│           │   ├── prng.lua
│           │   ├── math_geo.lua
│           │   ├── options.lua
│           │   ├── policy_gate.lua
│           │   ├── drill_catalog.lua
│           │   ├── session_stats.lua
│           │   ├── ring_buffer.lua
│           │   ├── drill_controller.lua
│           │   └── evaluators/
│           │       ├── single_cue_evaluator.lua
│           │       ├── intercept_push_evaluator.lua
│           │       ├── rhythm_loop_evaluator.lua
│           │       └── multi_threat_evaluator.lua
│           ├── ports/                        # Narrow contract docs/validators
│           │   └── port_contracts.lua
│           └── shell/                        # IMPERATIVE — Darktide/DMF adapters only
│               ├── environment_gate.lua
│               ├── navmesh_projection.lua
│               ├── spawner_adapter.lua
│               ├── player_adapter.lua
│               ├── hook_adapter.lua
│               ├── hud_element_trainer.lua
│               ├── diagnostics_sink.lua
│               └── lifecycle.lua
├── tests/                                    # Offline macOS LuaJIT suite
│   ├── run_all.lua
│   ├── architecture_guard_test.lua
│   ├── fake_ports.lua
│   ├── core/
│   └── replay/
├── tools/
│   └── verify_hooks.lua                      # Post-patch drift checker vs ~/darktide-src
└── spec/                                     # This specification suite
```

**Allowed dependency direction:**
- `darktide_timing_trainer.lua` (Composition Root) -> `shell/*`, `ports/*`, `core/*`
- `shell/*` -> `ports/*`, `core/*` (reads `core/result`, `core/math_geo`, `core/policy_gate`)
- `core/*` -> `core/*` only (NEVER `shell/*`, NEVER Darktide/DMF globals)
- Zero grab-bag filenames (`utils.lua`, `helpers.lua`, `common.lua`, `misc.lua`) anywhere in the repo.

---

## 2. Domain Model & Normalized Schemas

### 2.1 Plain Vector Type (Pure `core/`)
`core/` uses plain Lua tables `{ x = number, y = number, z = number }` — never Stingray `Vector3` userdata. `shell/` converts `Vector3` at the boundary.

### 2.2 `TrainerEvent` (Normalized Inbound Events)
Every engine hook emits a flat discriminated table with `kind` and `t` (gameplay seconds):

```lua
-- Enemy cues & lifecycle
{ kind = "enemy_spawned",        t = number, unit_id = number, breed_name = string }
{ kind = "cue_started",          t = number, unit_id = number, breed_name = string,
  cue_id = string, enemy_pos = Vec3, expected_impact_t = number|nil,
  window_start_ms = number|nil, window_end_ms = number|nil,
  is_unblockable = boolean|nil }
{ kind = "attack_state_changed", t = number, unit_id = number, state = string,
  enemy_pos = Vec3, distance_m = number|nil }
{ kind = "attack_resolved",      t = number, unit_id = number, outcome = "missed"|"hit"|"exploded"|"shield_open"|"shield_close" }
{ kind = "enemy_staggered",      t = number, unit_id = number, source = "push"|"melee"|"ranged", distance_m = number }
{ kind = "enemy_died",           t = number, unit_id = number }

-- Player actions & outcomes
{ kind = "player_dodge",         t = number, player_pos = Vec3, dodge_dir = Vec3,
  is_slide = boolean, consecutive_dodges = number, dr_start = number }
{ kind = "player_slide",         t = number, player_pos = Vec3, slide_dir = Vec3 }
{ kind = "player_push",          t = number, player_pos = Vec3, push_dir = Vec3,
  hit_unit_ids = { number } }
{ kind = "player_blocked",       t = number, unit_id = number, block_broken = boolean,
  is_perfect_block = boolean, is_parry_block = boolean }
{ kind = "player_damaged",       t = number, unit_id = number|nil, hp_damage = number,
  toughness_damage = number, is_bleedthrough = boolean, damage_source = "melee"|"ranged"|"explosion"|"vomit" }
{ kind = "player_buff_applied",  t = number, buff_name = string }
{ kind = "player_disabled",      t = number, unit_id = number|nil, state_name = string }
{ kind = "player_camera_turned", t = number, player_forward = Vec3 }
```

### 2.3 `EvalResult` (Immutable Output of One Rep / Threat)

```lua
{
  rep_id             = number,
  drill_id           = string,
  archetype          = "SINGLE_CUE"|"INTERCEPT_PUSH"|"RHYTHM_LOOP"|"MULTI_THREAT",
  breed_name         = string,
  grade              = "CLEAN"|"TIGHT_PING"|"FAIL"|"CANCELLED",
  fail_reason        = nil|"FAIL_EARLY"|"FAIL_LATE"|"FAIL_ANGLE"|"FAIL_NO_FOLLOWUP"|"FAIL_NO_SLIDE"|"FAIL_GUARD_BREAK"|"FAIL_HIT"|"FAIL_CAMERA_TURN",
  counter_type       = "NONE"|"DODGE"|"SLIDE"|"PUSH"|"CLEAVE"|"PUSH_AND_BACKDODGE"|"BLOCK"|"PERFECT_BLOCK"|"PARRY"|"SURVIVED",
  advisory_tags      = { string }, -- e.g. "WALL_CLIP", "DODGE_FATIGUE", "RIGHT_DODGE"
  cue_t              = number|nil,
  response_t         = number|nil,
  delta_ms           = number|nil,
  dodge_angle_deg    = number|nil,
  ping_buffer_ms     = number,
  ping_slack_ms      = number|nil,
  consecutive_dodges = number,
}
```

### 2.4 `DrillSpec` (Declarative Catalog Entry)

```lua
{
  id                  = string,
  phase               = 1|2|3,
  archetype           = "SINGLE_CUE"|"INTERCEPT_PUSH"|"RHYTHM_LOOP"|"MULTI_THREAT",
  display_name_key    = string,
  breeds              = { string },
  default_spawn       = { angle_preset = string, min_dist_m = number, max_dist_m = number },
  timing              = { ... },   -- archetype-specific windows (ms / m)
  valid_counters      = { string },
  allow_parry         = boolean,
  require_back_dodge  = boolean,
  require_slide       = boolean,
  loop_duration_s     = number|nil,
  health_modifier     = number|nil,
  threat_pool         = { { drill_id = string, weight = number } }|nil,
  concurrent_pairs    = { ... }|nil,
  mastery_streak      = number,
}
```

### 2.5 `SessionSummary` (HUD Snapshot & Stats Output)

```lua
{
  drill_id           = string,
  active             = boolean,
  state              = "IDLE"|"WAIT_JITTER"|"ACTIVE_REP"|"AUTO_RELEASE"|"INTER_REP"|"DEGRADED",
  total_reps         = number,
  clean_count        = number,
  tight_ping_count   = number,
  fail_count         = number,
  cancelled_count    = number,
  fail_counts        = { [string] = number },
  current_streak     = number,
  best_streak        = number,
  median_delta_ms    = number|nil,
  min_ping_slack_ms  = number|nil,
  last_result        = EvalResult|nil,
}
```

---

## 3. Pure Geometry, Ping-Margin Math & 4 Evaluator FSMs

### 3.1 Horizontal Dodge Angle (`core/math_geo.lua`)
Compute strictly on the horizontal `XY` plane (`z` ignored). **`shell/hook_adapter.lua` MUST rotate `dodge_character_state_component.dodge_direction` (which is input-local: `x`=strafe, `y`=back) by the player's flat first-person yaw before emitting `player_dodge`:**

```text
away_vec = normalize_xy(player_pos - enemy_pos)
move_vec = normalize_xy(world_dodge_dir)
cos_theta = clamp(dot_xy(away_vec, move_vec), -1.0, 1.0)
dodge_angle_deg = deg(acos(cos_theta))

0 deg   = straight away from enemy (pure back-dodge)
90 deg  = pure perpendicular sidestep (left or right)
180 deg = straight toward enemy
```

### 3.2 Authoritative Engine Outcome & Monotonic Safety-Margin Grading (`INV-6`)
**Precedence rule:** The real engine outcome (`Dodge.sucessful_dodge` / missed vs. hit / disabled / damage) is **authoritative** for pass vs. fail. Tunable timing windows and angle cutoffs supply diagnostics and explicit coaching overrides (e.g., `FAIL_ANGLE` on a back-dodge even if terrain/luck avoided the hit).

For every passing response with raw slack `ping_slack_ms` and effective margin `effective_margin_ms` (`ping_buffer_ms` under `ping_model = "conservative_flat"`, or `ping_buffer_ms * (1 - comp_factor[attack])` under `ping_model = "compensated"`):

```text
if passed_locally then
    if effective_margin_ms > 0 and ping_slack_ms < effective_margin_ms then
        grade = "TIGHT_PING"
    else
        grade = "CLEAN"
    end
end
```

- **Archetype 1 (`SINGLE_CUE`):** `ping_slack_ms = window_end_ms - delta_ms` (where `delta_ms = (response_t - cue_t) * 1000`). If the player dodged early before `window_start_ms`, fail immediately with `FAIL_EARLY`.
- **Archetype 2 (`INTERCEPT_PUSH`):** `ping_slack_ms = (predicted_impact_t - push_or_cleave_t) * 1000`.
- **Monotonicity invariant (`INV-6`):** For any `p2 >= p1`, `effective_margin_ms(p2) >= effective_margin_ms(p1)`, so increasing `ping_buffer_ms` can only maintain or downgrade `CLEAN -> TIGHT_PING`.

### 3.3 The 4 Evaluator State Machines

1. **`SingleCueEvaluator` (`core/evaluators/single_cue_evaluator.lua`)**
   - States: `WAITING_CUE -> WINDOW_OPEN -> AWAITING_RESOLUTION -> RESOLVED`
   - Handles: `trapper`, `mutant`, `sniper`, `plasma_gunner`, `crusher_overhead`, `mauler_overhead`, `blind_backstab`, `ranged_volley`.
   - Enemy dies before `WINDOW_OPEN` -> `CANCELLED`.
   - Player dodges/blocks/parries inside `WINDOW_OPEN` -> record `response_t`, `delta_ms`, `dodge_angle_deg`, `counter_type`; validate direction/slide/parry rules (`FAIL_ANGLE`, `FAIL_NO_SLIDE`).
   - Player takes hit or enters disabled state -> `FAIL_HIT` (or `FAIL_GUARD_BREAK` if non-parry block hit an `unblockable` strike).
   - Attack resolves missed with valid counter recorded -> finalize `CLEAN` or `TIGHT_PING`.

2. **`InterceptPushEvaluator` (`core/evaluators/intercept_push_evaluator.lua`)**
   - States: `APPROACHING -> ACTIVE_WINDOW -> [STEP2_BACKDODGE] -> RESOLVED`
   - Handles: `hound`, `armored_hound`, `poxburster`.
   - Hound: push or melee stagger/cleave in `ACTIVE_WINDOW` -> `CLEAN`/`TIGHT_PING`. Early dodge during `starting` -> `FAIL_EARLY`. Pounced -> `FAIL_HIT`.
   - Poxburster: push in `ACTIVE_WINDOW` transitions to `STEP2_BACKDODGE`. Requires back-dodge (`dodge_angle_deg <= 45 deg`) within `850ms` and `0` explosion damage when `exploded` fires. Explosion without back-dodge -> `FAIL_NO_FOLLOWUP`.

3. **`RhythmLoopEvaluator` (`core/evaluators/rhythm_loop_evaluator.lua`)**
   - States: `RUNNING_LOOP -> RESOLVED`
   - Handles: `chaos_spawn`, `plague_ogryn`, `beast_of_nurgle`, `daemonhost`, `twin_rinda`, `scab_captain`, `dreg_rager`, `scab_rager`, `bulwark_bait`.
   - Tracks `elapsed_s` up to `loop_duration_s`.
   - Immediate fail on: `player_disabled`, `hp_damage > 0` (when `strict_zero_hp = true`), `block_broken == true`, or `chaos_beast_of_nurgle_hit_by_vomit` buff applied (when strict).
   - Tracks advisory tags: `DODGE_FATIGUE` (`consecutive_dodges > dr_start`), `RIGHT_DODGE` (Chaos Spawn grab dodged right), `SHIELD_WINDOW_HIT` (Bulwark struck during open timing).
   - Timer reaches `loop_duration_s` with zero failures -> `CLEAN` (`counter_type = "SURVIVED"`).

4. **`MultiThreatEvaluator` (`core/evaluators/multi_threat_evaluator.lua`)**
   - Holds `children[unit_id] = <child_evaluator>` (reuses Evaluators 1–3!).
   - Dispatches each `TrainerEvent` to the matching child (by `unit_id`) or broadcasts player events (`player_dodge`, `player_push`, `player_blocked`, `player_damaged`).
   - Rep resolves `FAIL` immediately if ANY child fails; resolves `CLEAN` / `TIGHT_PING` only when ALL children resolve non-failing (worst child grade wins: `TIGHT_PING` beats `CLEAN`).

---

## 4. Narrow Port Contracts (`ports/port_contracts.lua`)

Every port is a plain Lua table of required functions (no optional nil hooks; tests inject fakes):

| Port | Required Methods | Responsibility |
| :--- | :--- | :--- |
| `ClockPort` | `now_s() -> number` | Monotonic gameplay time (`Managers.time:time("gameplay")`). |
| `GatePort` | `game_mode_name() -> string|nil`, `is_local_server() -> boolean` | Raw environment facts for `core/policy_gate.lua`. |
| `SpawnerPort` | `spawn_relative(breed, angle_deg, dist_m, opts) -> Result<unit_id, Err>`, `despawn_unit(unit_id)`, `despawn_all_owned()`, `set_unperceivable_suppressed(bool)` | Navmesh-safe spawning & strict ownership cleanup. |
| `PlayerPort` | `get_state() -> Result<PlayerSnapshot, Err>`, `release_disable(unit_id|nil, state_name) -> Result<bool, Err>`, `restore_resources() -> Result<bool, Err>`, `raycast_clearance(dir_vec, dist_m) -> boolean` | Player snapshot, auto-release, HP/corruption/toughness/stamina/dodge reset, wall-clip probe. |
| `HudPort` | `render(summary, options)`, `notify(message_key, params)`, `set_visible(bool)` | Render HUD state and user feedback without coupling `core/` to UI. |
| `DiagnosticsPort` | `emit_rep(wide_event)`, `log(level, code, message)` | Wide-event recording & rate-limited structured logs. |
| `SettingsPort` | `get_saved() -> table`, `set_saved(key, value)` | Persistence wrapper over DMF `mod:get`/`mod:set`. |

---

## 5. Configuration: Options Pattern & Precedence

Explicit precedence order (highest overrides lowest), composed solely in `darktide_timing_trainer.lua`:
1. **Runtime overrides** (session-only chat commands `/dtt ping`, `/dtt clutter`, etc.)
2. **Explicit per-drill user overrides** (stored only when user explicitly changed a field for that drill)
3. **Active drill preset defaults** (`core/drill_catalog.lua`)
4. **Saved global DMF Mod Options** (`SettingsPort:get_saved()`)
5. **Safe static code defaults** (`core/options.lua`)

| ISP Option Slice | Fields & Valid Bounds (`ValidateOnStart`) |
| :--- | :--- |
| `GateOptions` | `require_shooting_range = true` (immutable in V1), `require_local_server = true` (immutable in V1) |
| `SpawnerOptions` | `angle_preset` (closed enum), `clutter_count` (`0..15`, default `0`), `cue_jitter_min_s` (`0..3`), `cue_jitter_max_s` (`0..3`, must be `>= min`), `armored_hound_variant` (bool), `boss_high_hp` (bool) |
| `EvaluatorOptions` | `ping_model` (`"conservative_flat"` or `"compensated"`, default `"conservative_flat"`), `ping_buffer_ms` (`0..250`, default `80`), `min_perp_angle_deg` (`30..85`, default `55`), `max_back_angle_deg` (`15..75`, default `45`), `burster_followup_ms` (`400..1500`, default `850`), `auto_rep` (bool, default `true`), `auto_release_delay_s` (`0..1.5`, default `0.35`), `inter_rep_delay_s` (`0.5..5.0`, default `2.0`), `reset_resources_between_reps` (bool, default `true`), `loop_duration_s` (`15..120`, default `30`), `strict_zero_hp` (bool, default `true`) |
| `HudOptions` | `hud_enabled` (bool), `show_telegraph_timer` (bool, default `false`), `hud_scale` (`0.7..1.5`, default `1.0`) |
| `DiagnosticsOptions` | `ring_buffer_capacity` (`256`, bounded), `log_reps_to_console` (bool, default `false`) |

---

## 6. Error Taxonomy (`core/result.lua`) & Lifecycle

Zero-dependency in-repo Result type:
- `Result.ok(value)` -> `{ ok = true, value = value }`
- `Result.err(code, detail)` -> `{ ok = false, code = code, detail = detail }`

Closed error codes:
- `ERR_OUTSIDE_SHOOTING_RANGE` — attempted drill action outside `shooting_range`
- `ERR_NOT_LOCAL_SERVER` — attempted drill action on non-host/remote session
- `ERR_NO_NAVMESH_POSITION` — primary + all fallback spawn angles failed navmesh/LOS projection
- `ERR_UNKNOWN_DRILL_ID` — unrecognized drill identifier
- `ERR_INVALID_OPTION` — type, bounds, or cross-field option validation failed
- `ERR_HOOK_TARGET_MISSING` — Darktide patch moved/renamed a hooked module or method (`OBS-3` degradation)
- `ERR_SPAWN_FAILED` — `MinionSpawnManager.spawn_minion` returned `nil` or threw
- `ERR_PLAYER_UNIT_MISSING` — local player unit unavailable or dead during spawn/reset
- `ERR_DEGENERATE_VECTOR` — zero-length vector in horizontal angle calculation

### Lifecycle & Hot-Reload Safety (`shell/lifecycle.lua`)
- **`on_all_mods_loaded`:** Probe optional Creature Spawner presence (`get_mod("creature_spawner")`) strictly for logging/coexistence awareness; never fail if absent.
- **`on_game_state_changed(status, state_name)`:** On exiting `StateGameplay` or leaving `"shooting_range"`, call `drill_controller:stop("state_exit")` -> cancel timers, despawn owned units, restore `tg_player_unperceivable` behavior, hide HUD.
- **`on_setting_changed(setting_id)`:** Re-run `options.validate(...)`; on failure revert invalid field and log `ERR_INVALID_OPTION`.
- **`on_disabled` / `on_unload` (`Ctrl+Shift+R`):** Execute identical full cleanup (`stop("unload")`), release disabled state if active, flush ring-buffer references safely, and mark `allow_rehooking = true` for clean hot-reload.

---

## 7. Observability: Bounded Wide-Event Ring Buffer

- **Module:** `core/ring_buffer.lua` — fixed-capacity circular buffer (`capacity = 256`), O(1) push, zero unbounded memory growth (`INV-8`).
- **One Wide Event per Rep:** Includes `rep_id`, `drill_id`, `archetype`, `breed_name`, `cue_t`, `response_t`, `delta_ms`, `dodge_angle_deg`, `counter_type`, `advisory_tags`, `ping_buffer_ms`, `ping_slack_ms`, `grade`, `fail_reason`, `consecutive_dodges`, `clutter_count`, `timestamp_s`.
- **No Hot-Path Spam:** `update(dt)` never calls `mod:echo` or allocates event records; events emit exclusively on rep completion or error transitions.
- **`/dtt dump`:** Prints session summary plus the most recent 10 wide events to DMF console log for post-session coaching review.
