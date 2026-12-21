# Drill Catalog — V1 Declarative Specification

Every V1 drill belongs to one of **4 reusable Archetypes** and **3 Delivery Phases**. All breed names, Behavior Tree (BT) action names, Wwise audio events, and timing numbers are verified directly against `Aussiemon/Darktide-Source-Code` commit `185d23f0469d9e90bf3db0f91dae99052ff35935` (Darktide `1.14.3`).

> **Notation:** Times are in seconds (`s`) or milliseconds (`ms`). Spawn angle `0 deg` = directly in front of player camera; `+90 deg` = right flank; `-90 deg` = left flank; `180 deg` = directly behind player. Dodge angle `0 deg` = straight away (back-dodge); `90 deg` = pure perpendicular sidestep; `180 deg` = straight toward attacker.
>
> **Number Tags:** Constants copied from `~/darktide-src` (`185d23f0`) are engine ground truth; grading cutoffs (e.g., `55 deg`, `45 deg`, `80ms` safety margin, `850ms` follow-up, mastery streaks, default spawn distances) are **`[TUNABLE]`** coaching heuristics. When an engine outcome (`Dodge.sucessful_dodge` / hit / disable) conflicts with a tunable timing heuristic, **the engine outcome is authoritative** unless an explicit coaching override (e.g., `FAIL_ANGLE` on a back-dodge) applies.

---

## 1. Summary Table (23 V1 Entries)

| Phase | Drill ID | Name | Archetype | Primary Breed ID(s) | Valid Counter(s) |
| :---: | :--- | :--- | :--- | :--- | :--- |
| 1 | `trapper` | Scab Trapper Blind/Front Net | 1 (`SINGLE_CUE`) | `renegade_netgunner` | Perpendicular dodge / slide (`>= 55 deg`) |
| 1 | `hound` | Pox Hound Leap Intercept | 2 (`INTERCEPT_PUSH`) | `chaos_hound` | Timed push OR melee cleave intercept |
| 1 | `armored_hound` | Armored Pox Hound Intercept | 2 (`INTERCEPT_PUSH`) | `chaos_armored_hound` | Timed push OR heavy cleave intercept |
| 1 | `mutant` | Mutant Charge Sidestep | 1 (`SINGLE_CUE`) | `cultist_mutant` | Late perpendicular dodge (`>= 55 deg`) |
| 1 | `poxburster` | Poxburster Push + Back-Dodge | 2 (`INTERCEPT_PUSH`) | `chaos_poxwalker_bomber` | Push inside leap window + back-dodge |
| 1 | `sniper` | Scab Sniper Flash Dodge | 1 (`SINGLE_CUE`) | `renegade_sniper` | Perpendicular dodge / slide on flash |
| 1 | `plasma_gunner` | Scab Plasma Gunner Dodge-Slide | 1 (`SINGLE_CUE`) | `renegade_plasma_gunner` | Perpendicular dodge-slide before bolt |
| 1 | `crusher_overhead` | Crusher Hang-Time Overhead | 1 (`SINGLE_CUE`) | `chaos_ogryn_executor` | Late dodge OR `parry_block` (`S`) |
| 1 | `mauler_overhead` | Mauler Hang-Time Overhead | 1 (`SINGLE_CUE`) | `renegade_executor` | Late dodge OR `parry_block` (`S`) |
| 1 | `blind_backstab` | Blind Melee Backstab Whoosh | 1 (`SINGLE_CUE`) | `chaos_poxwalker` / `renegade_melee` | Block, parry, OR perpendicular dodge |
| 1 | `ranged_volley` | Ranged Volley Slide-Close | 1 (`SINGLE_CUE`) | `renegade_rifleman` / `cultist_assault` | Dodge-slide through burst window |
| 2 | `chaos_spawn` | Chaos Spawn Dance & Grab | 3 (`RHYTHM_LOOP`) | `chaos_spawn` | Right-dodge grab, block flurry, hold range |
| 2 | `plague_ogryn` | Plague Ogryn Bait & Charge | 3 (`RHYTHM_LOOP`) | `chaos_plague_ogryn` | Back-dodge stomp, side-dodge slam/charge |
| 2 | `beast_of_nurgle` | Beast of Nurgle Vomit & Tail | 3 (`RHYTHM_LOOP`) | `chaos_beast_of_nurgle` | Side-dodge vomit (0 slime), dodge tail |
| 2 | `daemonhost` | Daemonhost Survival Arc | 3 (`RHYTHM_LOOP`) | `chaos_daemonhost` | Arc dodge-slide, zero guard-break |
| 2 | `twin_rinda` | Karnak Twin — Rinda (Melee) | 3 (`RHYTHM_LOOP`) | `renegade_twin_captain_two` | Diagonal dodge / parry sweeps & dashes |
| 2 | `scab_captain` | Scab Captain Duel | 3 (`RHYTHM_LOOP`) | `renegade_captain` | Dodge plasma, parry/dodge melee, shield burst |
| 2 | `dreg_rager` | Dreg Rager Flurry | 3 (`RHYTHM_LOOP`) | `cultist_berzerker` | Block/parry/dodge fast flurry, 0 HP bleed |
| 2 | `scab_rager` | Scab Rager Flurry | 3 (`RHYTHM_LOOP`) | `renegade_berzerker` | Block/parry/dodge flurry, 0 HP bleed |
| 2 | `bulwark_bait` | Bulwark Bait & Open | 3 (`RHYTHM_LOOP`) | `chaos_ogryn_bulwark` | Dodge/block swing, strike open window |
| 3 | `audio_roulette` | Blind Audio Roulette | 4 (`MULTI_THREAT`) | Pool: `trapper`, `hound`, `poxburster`, `sniper`, `blind_backstab` | Correct per-threat counter |
| 3 | `crusher_plus_disabler` | Crusher + Disabler Split | 4 (`MULTI_THREAT`) | `chaos_ogryn_executor` + (`renegade_netgunner` or `chaos_hound`) | Clear both threats without panic |
| 3 | `hound_plus_burster` | Hound + Burster Switch | 4 (`MULTI_THREAT`) | `chaos_hound` + `chaos_poxwalker_bomber` | Hound intercept vs Burster push+back |

*(Plus Global Modifier: `horde_clutter`, `0..15` `chaos_poxwalker` units applicable to any drill.)*

---

## 2. Phase 1 — Archetype 1 (`SINGLE_CUE`) & Archetype 2 (`INTERCEPT_PUSH`)

### 2.1 `trapper` — Scab Trapper Net Dodge
- **Breed:** `renegade_netgunner`
- **BT Action / Cue:** `BtShootNetAction._start_aiming` (`shoot_net` action data)
  - Audio cue: `wwise/events/minions/play_weapon_netgunner_wind_up`
  - **Engine timings (`renegade_netgunner_actions.lua`):**
    - `aim_duration = 0.8333s` (`833ms`)
    - `aoe_bot_threat_timing = 0.5s` (`500ms`)
    - `net_speed = 20 m/s`, `max_net_distance = 14m`
    - `net_sweep_radius = 0.5m`, `net_dodge_sweep_radius = 0.35m`
  - **Crucial Engine Note:** `Dodge.is_dodging` grants **zero `dodge_linger_time`** for `incapacitating_net`. The player must be actively dodging/sliding as the net arrives, not relying on linger.
- **Spawn Presets:** Default `blind_rear` (`180 deg ± 20 deg`, `8..11m`); selectable `front`, `flank_random`, `random_360`.
- **Valid Counter:** Dodge or dodge-slide perpendicular (`dodge_angle_deg >= 55`, ideal `75..105 deg`).
- **Timing Window (relative to `aim_start_t`):**
  - **Authoritative engine pass condition (`bt_shoot_net_action.lua:305-332`):** Player is actively dodging (`Dodge.is_dodging` — zero linger) at net sphere overlap AND lateral offset `> net_dodge_sweep_radius (0.35m)`.
  - **`[TUNABLE]` Coaching diagnostics:** Too-early warning if dodge starts `< 250ms` after `aim_start_t`; reference optimal range at `9m` (`flight ≈ 450ms`) ≈ `380..1150ms` (with safety margin measured to `shot_pass_or_impact_t - dodge_end_t` and `response_t - window_end_t`).
- **Failure Taxonomy:** `FAIL_EARLY` (dodged before lock committed / dodge ended early), `FAIL_LATE` (did not dodge before net sweep), `FAIL_ANGLE` (`dodge_angle_deg < 55`, catches back-dodging), `FAIL_HIT` (netted -> triggers auto-release).
- **Reset & Mastery:** Continuous auto-rep (`2.0s` beat). Mastery benchmark: `10` consecutive `CLEAN` reps in `blind_rear` at `80ms` ping buffer.

### 2.2 `hound` & `armored_hound` — Pox Hound Intercept
- **Breeds:** `chaos_hound` (`hound`), `chaos_armored_hound` (`armored_hound`)
- **BT Action / Cue:** `BtChaosHoundLeapAction.enter` + `_leap` (`leap` action data)
  - **Engine timings (`chaos_hound_actions.lua`, `chaos_armored_hound_actions.lua`, `chaos_hound_settings.lua`):**
    - `start_duration = 0.6667s` (long leap, `speed >= 6 m/s` and `distance >= 14m`)
    - `start_duration_short = 0.8s` (short leap, `< 14m` or `< 6 m/s`)
    - `leap_speed = 21 m/s`, `collision_radius = 0.8m`, `dodge_collision_radius = 0.65m`, `max_pounce_dot = 0.1`
    - **Push Intercept Check (exact source logic!):** `BtChaosHoundLeapAction.run` checks `target_action_push_component.has_pushed` within `distance_squared < 25` (`5.0m` radius!) and applies `push_enemies_power_level = 2000` (`in_air_stagger_duration = 0.9s`, SFX `play_specials_push_unarmored`).
  - **Crucial Engine Note:** `Dodge.is_dodging` grants **zero `dodge_linger_time`** for `incapacitating_pounce`.
- **Spawn Presets:** Default `front` (`10..13m`); optional `blind_rear`, `flank_random`, `random_360` (`12..16m` for long leaps).
- **Valid Counters:**
  1. `PUSH`: Push inside the active `5.0m` / leap window (staggers Hound in-air).
  2. `CLEAVE`: Melee swing / heavy cleave hitting Hound during `starting` or `leaping` state (tags `CLEAVE`).
  3. `BLOCK` (advisory/fallback tag): Holding block extends server lag-comp check (`EXTRA_BLOCK_TIMING` in `bt_chaos_hound_leap_action.lua:494-498`); can pair with push-block timing tag.
  4. `DODGE` (secondary/warned): Late perpendicular dodge allowed if it clears `dodge_collision_radius`, but `FAIL_EARLY` flags dodges executed during `starting` before `_leap`.
- **Ping Slack Calculation:** For `PUSH`, slack = time remaining between `push_t` and predicted impact `impact_t` (minus `ping_buffer_ms`). If hound impact would land within `ping_buffer_ms` of push registration -> `TIGHT_PING`.
- **Failure Taxonomy:** `FAIL_EARLY` (pushed outside `5.0m` / before leap window or dodged prematurely), `FAIL_LATE` / `FAIL_HIT` (`pounced` -> auto-release).
- **Reset & Mastery:** Continuous auto-rep. Mastery: `10` consecutive `CLEAN` push/cleave intercepts at `80ms` ping buffer.

### 2.3 `mutant` — Mutant Charge Sidestep
- **Breed:** `cultist_mutant`
- **BT Action / Cue:** `BtMutantChargerChargeAction._start_charging` / `_update_charging` (`charge` action data)
  - **Engine timings (`cultist_mutant_actions.lua`):**
    - `charge_speed_min = 8 m/s`, `charge_speed_max = 12 m/s` (reaches max at `4.5s`)
    - `close_distance = 5m`, `aoe_bot_threat_distance = 8m`, `collision_radius = 1.0m`, `dodge_collision_radius = 0.5m`
    - `close_rotation_speed = 3`, `dodge_rotation_speed = 0.01`, `charged_past_dot_threshold = 0.1`
    - Miss check: `dot < 0.95 and target_dodged_during_attack and distance < 5`
  - **Crucial Engine Note:** `incapacitating_grab` **does** use `dodge_linger_time` (`uses_melee_dodge_rules = is_melee or is_grab`).
- **Spawn Presets:** Default `front` (`14..18m`); optional `blind_rear`, `flank_random`.
- **Valid Counter:** Late perpendicular dodge (`dodge_angle_deg >= 55`) initiated when Mutant distance `<= 6.5m` (cleanest `2.5..5.5m`).
- **Failure Taxonomy:** `FAIL_EARLY` (dodged at `> 8.0m`, Mutant re-tracks), `FAIL_ANGLE` (`< 55 deg`), `FAIL_LATE` / `FAIL_HIT` (`mutant_charged` -> auto-release).
- **Wall-Awareness Bonus Warning:** If the player dodges perpendicular into a nearby solid wall (`< 1.8m` raycast in dodge direction), attach advisory tag `WALL_CLIP`.

### 2.4 `poxburster` — Poxburster Two-Step (Push + Back-Dodge)
- **Breed:** `chaos_poxwalker_bomber`
- **BT Action / Cue:** `BtPoxwalkerBomberApproachAction._start_lunge` (`approach` action data) + `BtChaosPoxwalkerExplodeAction.enter` (`explode`)
  - **Engine timings (`chaos_poxwalker_bomber_actions.lua`):**
    - `enter_lunge_distance = 6m`, `enter_walk_distance = 5m`
    - `lunge_duration = 1.2222s`, `move_during_lunge_duration = 0.6667s`
    - `fuse_timer = 1.5s`, `stagger_duration_modifier_during_lunge = 0.175`
    - **Push Check:** `action_push_component.has_pushed` within `distance < 5.0m` during `state == "lunging"` triggers `push_enemies_power_level = 2000` and sets `death_component.staggered_during_lunge = true`!
    - Also supports standing melee-push stagger (`staggered_by_melee_push`), triggering `fuse_timer = 1.5s`.
- **Spawn Presets:** Default `front` (`10..14m`); optional `blind_rear`, `flank_random`.
- **Two-Step Counter Requirement (`EVAL-2`):**
  1. **Step 1 (`PUSH`):** Push lands inside `5.0m` (staggers bomber into lunge-push/fuse state).
  2. **Step 2 (`BACK_DODGE`):** Player dodges backward (`dodge_angle_deg <= 45 deg`, moving away from bomber) within `850ms` of push and takes **0 explosion damage** when `BtChaosPoxwalkerExplodeAction.enter` fires.
- **Failure Taxonomy:** `FAIL_EARLY` (pushed outside `5m`), `FAIL_NO_FOLLOWUP` (pushed cleanly but failed to back-dodge / ate blast), `FAIL_ANGLE` (dodged forward/into blast), `FAIL_HIT` (exploded without push or took blast damage).
- **Reset & Mastery:** Bomber always dies/despawns on detonation or failure; fresh bomber spawns after `inter_rep_delay_s`. Mastery: `8` consecutive `CLEAN` two-step reps at `80ms` ping buffer.

### 2.5 `sniper` — Scab Sniper Flash Dodge
- **Breed:** `renegade_sniper`
- **BT Action / Cue:** `BtSniperShootAction._update_aiming` (`shoot` action data)
  - Audio cue: `wwise/events/weapon/play_special_sniper_flash`
  - **Engine timings (`renegade_sniper_actions.lua`):**
    - `aim_duration = 1.5s` (standing/crouching)
    - `in_sight_duration_shoot_requirement = {1.0, 0.65, 0.35, 0.35, 0.35}` (Damnation/Auric = `0.35s`)
    - **`scope_reflection_timing_before_shooting = 0.45s` (`450ms`)** from flash/chirp to shot!
    - Also triggers `MinionAttack.check_and_trigger_backstab_sound` (`ranged_backstab_dot = 0.3`).
- **Spawn Presets:** Default `front` (`18..25m` navmesh max within Psykhanium sightline); optional `flank_random`, `blind_rear`.
- **Valid Counter:** Perpendicular dodge or dodge-slide (`dodge_angle_deg >= 55`) between flash cue and shot firing (`0..450ms`, slack measured against `shoot_at_t - response_t`).
- **Failure Taxonomy:** `FAIL_EARLY` (dodged before scope flash lock), `FAIL_LATE` / `FAIL_HIT` (shot hits player), `FAIL_ANGLE` (back-dodged straight down laser line).

### 2.6 `plasma_gunner` — Scab Plasma Gunner Dodge-Slide
- **Breed:** `renegade_plasma_gunner`
- **BT Action / Cue:** `BtRenegadePlasmaShocktrooperShootAction._update_aiming` (`shoot` action data)
  - Charge FX: `renegade_plasma_gunner_charge_up`
  - **Engine timings (`renegade_plasma_gunner_actions.lua`, `minion_difficulty_settings.lua`):**
    - `aim_durations = 0.75s` (`750ms`)
    - `shoot_dodge_window = 0.6s` (`600ms`)
    - `time_per_shot = 2.0s`, `shoot_cooldown = 2.0..2.4s`, `min_distance_to_target = 10m`, `max_distance_to_target = 25m`
    - Calls `Dodge.is_dodging(target_unit, attack_types.ranged)` inside `dodge_window` to freeze aim position (`stored_target_position`).
- **Spawn Presets:** Default `front` (`12..16m`); optional `flank_random`, `blind_rear`.
- **Valid Counter:** Perpendicular dodge or dodge-slide (`dodge_angle_deg >= 55`) during the `600ms` lock `dodge_window`.
- **Failure Taxonomy:** `FAIL_EARLY`, `FAIL_LATE`, `FAIL_ANGLE`, `FAIL_HIT`.

### 2.7 `crusher_overhead` & `mauler_overhead` — Cleave Overhead Drill
- **Breeds:** `chaos_ogryn_executor` (`crusher_overhead`), `renegade_executor` (`mauler_overhead`)
- **BT Action / Cue:** `BtMeleeAttackAction` — **grade ONLY the cleave overhead actions** (`melee_attack_cleave` / `moving_melee_attack_cleave` for Crusher; `melee_cleave_attack` / `moving_melee_cleave_attack` for Mauler). *Note: `attack_down_01` sits in the `down` bucket (`bt_melee_attack_action.lua:141-158`) and is only selected when the target stands **below** the attacker (`z_diff < down_threshold`), NOT on flat Psykhanium ground.*
  - **Engine timings:**
    - **Crusher (`chaos_ogryn_executor_actions.lua:330-354, 546-570`):** `melee_attack_cleave` (`attack_01 = 1.471s`, `attack_02 = 1.310s`, `attack_07 = 1.655s`, `attack_08 = 1.586s`); `moving_melee_attack_cleave` (`attack_move_01 = 1.531s`). Damage profile **`chaos_ogryn_executor_cleave.unblockable = true`**, `block_cost_multiplier = 20`.
    - **Mauler (`renegade_executor_actions.lua:390-434`):** `melee_cleave_attack` (`attack_01 = 1.471s`, `attack_02 = 1.241s`). Damage profile **`melee_executor_cleave.unblockable = true`**, `block_cost_multiplier = 10` (`minion_damage_profile_templates.lua:2455-2465`).
  - **Note on non-overhead swings:** On flat Psykhanium ground, if the Crusher/Mauler rolls a normal swing (`attack_03..06`), ignore it for overhead grading or tag separately, always reading `action_data.attack_anim_damage_timings[anim_event]` dynamically.
- **Spawn Presets:** Default `front` (`3.5..5.0m`).
- **Valid Counters:**
  1. `DODGE`: Late dodge inside `[TUNABLE]` `[damage_timing - 0.55s, damage_timing - 0.03s]` (engine outcome authoritative; accounts for melee `dodge_linger_time`).
  2. `PARRY` / `PERFECT_BLOCK`: Active `parry_block` (Devil's Claw special) or `block_unblockable` action blocking the strike cleanly (`Block.attack_is_blockable`).
- **Failure Taxonomy:** `FAIL_EARLY` (panic-dodged before `damage_timing - 0.55s` `[TUNABLE]`), `FAIL_GUARD_BREAK` (regular-blocked an `unblockable = true` overhead), `FAIL_LATE` / `FAIL_HIT`.

### 2.8 `blind_backstab` — Blind Melee Backstab Whoosh
- **Breeds:** `chaos_poxwalker` (trash) or `renegade_melee` (bruiser; configurable toggle)
- **BT Action / Cue:** `MinionAttack.check_and_trigger_backstab_sound` (hooked directly!)
  - **Engine constants (`minion_backstab_settings.lua`):**
    - `melee_backstab_dot = 0.52`
    - `melee_backstab_event = "wwise/events/player/play_backstab_indicator_melee"`
    - `melee_elite_backstab_event = "wwise/events/player/play_backstab_indicator_melee_elite"`
- **Spawn Presets:** Strictly `blind_rear` (`180 deg ± 25 deg`, `2.0..3.5m`) with `cue_jitter_min_s..max_s` randomized delay.
- **Valid Counters:** `BLOCK`, `PARRY`, `PERFECT_BLOCK`, or `DODGE` triggered after the whoosh SFX fires and before the swing lands (`0 HP` and `0 toughness` damage taken).
- **Failure Taxonomy:** `FAIL_HIT` (took HP/toughness damage), `FAIL_CAMERA_TURN` (optional strict audio-only mode warning if player turned camera `> 90 deg` toward attacker before countering), `FAIL_LATE`.

### 2.9 `ranged_volley` — Ranged Volley Slide-Close
- **Breeds:** `renegade_rifleman` (Scab Shooter) or `cultist_assault` (Dreg Stalker)
- **BT Action / Cue:** `BtShootAction` (verified in `renegade_rifleman_behavior_tree.lua` and `cultist_assault_behavior_tree.lua`) and `BtRunStopAndShootAction` (verified in `cultist_assault_behavior_tree.lua`).
  - `cultist_assault`: `shoot_dodge_window = 0.5s`, `aim_durations = 0.4..0.5s`, `num_shots = 4..5` (`minion_difficulty_settings.lua:832-838`).
  - `renegade_rifleman` specific shoot timing table: `[UNVERIFIED — verify in Pre-Phase-1 Spike]`.
- **Spawn Presets:** `front` (`12..16m`), optional `group_size` (`1..3`).
- **Valid Counter:** `SLIDE` (dodge-slide) through the active burst window closing distance while taking **0 toughness and 0 HP damage**.
- **Failure Taxonomy:** `FAIL_HIT` (took ranged damage during window), `FAIL_NO_SLIDE` (dodged without transitioning to slide when slide mode is required).

---

## 3. Phase 2 — Archetype 3 (`RHYTHM_LOOP`: Bosses & Elites)

All Archetype 3 drills run continuous survival loops (`loop_duration_s = 30s` default, configurable `15..120s`), grading **zero HP damage**, **dodge-fatigue discipline**, **guard-break avoidance**, and **signature killer-move counters**. Player weapons can still be used to test parries/staggers; optional `boss_high_hp` modifier sets `optional_health_modifier = 5.0` so you don't accidentally melt the boss before finishing the dance loop.

### 3.1 `chaos_spawn` — Chaos Spawn Dodge Dance & Grab
- **Breed:** `chaos_spawn`
- **Key Actions (`chaos_spawn_actions.lua`, `BtChaosSpawnGrabAction`):**
  - Signature Grab: `grab_timings = 0.7667..0.9333s`, `grab_durations = 1.3333s` (human) / `1.9667s` (ogryn), `total_grab_durations = 10.3333s`.
  - Combo flurries & leap punish if player retreats.
- **Spawn Preset:** `front` (`6..8m`).
- **Graded Events:** Grab dodges (bonus tag `RIGHT_DODGE` when dodging right relative to spawn facing), flurry blocks (rewarded over panic-dodging past `dr_start`), zero `grabbed` disables.
- **Failure Triggers:** Player enters `grabbed` state (immediate failure + auto-release), takes HP damage, or hits guard-break.

### 3.2 `plague_ogryn` — Plague Ogryn Bait & Charge
- **Breed:** `chaos_plague_ogryn`
- **Key Actions (`chaos_plague_ogryn_actions.lua`, `chaos_plague_ogryn_behavior_tree.lua`):**
  - `plague_stomp`: `attack_stomp = 1.0606s` (duration `1.9697s`)
  - `catapult_attack`: `attack_catapult = 0.8254s` (duration `2.2857s`)
  - `combo_attack` (`BtMeleeAttackAction`, `ignore_blocked = true`): `attack_sword_combo` (duration `3.5556s`, 3 sweep windows: `1.096..1.215s`, `1.807..1.926s`, `2.696..2.844s`).
  - `charge` (`BtChargeAction`): `charge_speed_min = 7.7 m/s`, `charge_speed_max = 12.1 m/s`, `close_distance = 8m`, `dodge_rotation_speed = 0.01`, `collision_radius = 2.0m`.
- **Spawn Preset:** `front` (`6..10m`).
- **Graded Events:** Stomp back-dodge, catapult/slam side-dodge, charge perpendicular slide-dodge (`dodge_angle_deg >= 55`).
- **Failure Triggers:** `catapulted` hit, HP damage, or guard-break.

### 3.3 `beast_of_nurgle` — Beast of Nurgle Vomit & Tail
- **Breed:** `chaos_beast_of_nurgle`
- **Key Actions (`chaos_beast_of_nurgle_actions.lua`, `BtBeastOfNurgleConsumeAction`):**
  - `vomit`: `aim_duration = 0.5s`, `attack_duration = 1.2s`, `on_hit_buff = "chaos_beast_of_nurgle_hit_by_vomit"`.
  - `tail_whip_right` / `tail_whip_left`: sweep duration `1.9444s`.
  - `tail_slam`: `attack_tail_slam = 0.8182s` (duration `1.5152s`).
- **Spawn Preset:** `front` (`8..10m`).
- **Graded Events:** Track zero applications of `chaos_beast_of_nurgle_hit_by_vomit`, tail-whip/slam dodges, zero `consumed` disables.
- **Failure Triggers:** Receiving vomit buff (advisory or strict fail, configurable; default `FAIL_HIT`), entering `consumed` state (auto-release), or HP damage.

### 3.4 `daemonhost` — Daemonhost Survival Arc
- **Breed:** `chaos_daemonhost`
- **Key Actions (`chaos_daemonhost_actions.lua`, `chaos_daemonhost_settings.lua`):**
  - `passive` -> aggro activation: `STAGES` verified (`passive=1`, `aggroed=6`). Spawned with `optional_aggro_state = "aggroed"` and forced target `player_unit`; **fallback anger trigger if still passive in Psykhanium is `[UNVERIFIED — PRE-PHASE-1 SPIKE]`**.
  - `warp_sweep`: `push_sweep = 0.3611s` (duration `1.3889s`).
  - `combo_attack`: `attack_combo` (`1.095s, 2.452s`), `attack_combo_2` (`0.690s, 1.500s`), `attack_combo_3` (`0.400s, 0.867s, 1.267s, 1.600s, 2.333s`).
  - `melee_attack`: **`ignore_blocked = true`** — in `minion_attack.lua:1274`, `ignore_blocked = true` means a blocked hit does **not** interrupt the enemy's combo (it keeps swinging through your block), NOT that the attack is unblockable. Grade sustained block/stamina/dodge cadence, not instant guard-break.
- **Spawn Preset:** `front` (`5..7m`).
- **Graded Events:** Dodge-fatigue count (warning when `consecutive_dodges > dr_start`), warp-sweep spacing, zero `warp_grabbed`, zero HP/corruption damage.
- **Failure Triggers:** `warp_grabbed` (auto-release), `knocked_down`, or HP damage.

### 3.5 `twin_rinda` — Karnak Twin (Rinda, Melee)
- **Breed:** `renegade_twin_captain_two` (inferred from Power Sword actions; `renegade_twin_captain` carries `slot_plasma_pistol`; **localization identity Rinda vs Rodin `[UNVERIFIED — confirm in Layer 3]`**).
- **Key Actions (`renegade_twin_captain_two_actions.lua`):**
  - `power_sword_moving_melee_attack`: `attack_move_01 = 0.938s`, `attack_move_02 = 1.111s`, `attack_move_03 = 1.111s`.
  - `power_sword_melee_combo_attack`: `attack_swing_combo_01` (`0.624s, 1.075s, ...`).
  - Dash attacks (`dash_effect_template_name = "renegade_captain_power_sword_sweep"`), kicks (`0.427..0.667s`).
- **Spawn Preset:** `front` (`6..8m`).
- **Graded Events:** Parry/perfect-block counters, dash-dodge timings, zero HP damage.

### 3.6 `scab_captain` — Scab Captain Duel
- **Breed:** `renegade_captain`
- **Key Actions (`renegade_captain_actions.lua`):**
  - `plasma_pistol_shoot` / `plasma_pistol_shoot_volley` (`slot_plasma_pistol`, `shoot_dodge_window`).
  - `void_shield_explosion` (`renegade_captain_actions.lua:1214-1232`): `force_shield_knockback`, damage timing `0.552s`, duration `1.143s`.
  - Melee power-weapon sweeps.
- **Spawn Preset:** `front` (`7..9m`).
- **Graded Events:** Dodge plasma pistol shots, parry/dodge melee chains, zero HP damage or shield-burst knockdowns.

### 3.7 `dreg_rager` & `scab_rager` — Rager Flurry Drills
- **Breeds:** Isolated per drill — `dreg_rager` spawns `cultist_berzerker` (Dreg Rager); `scab_rager` spawns `renegade_berzerker` (Scab Rager).
- **Key Actions:**
  - **Dreg (`cultist_berzerker_actions.lua`):** `attack_move_combo_01_fast` (7 hits: `0.667, 1.357, 1.429, 2.119, 2.167, 2.881, 2.952s`), `attack_move_combo_08_fast` (5 hits: `0.500, 1.194, 1.250, 2.167, 2.889s`). **`ignore_blocked = true`** — per `minion_attack.lua:1274`, blocked hits do **not** interrupt the combo (they swing through your block), NOT that the attack is unblockable.
  - **Scab (`renegade_berzerker_actions.lua`):** `attack_combo_01` (7 hits: `0.747, 1.520, 1.600, 2.373, 2.427, 3.227, 3.307s`). **`ignore_blocked = true`** (same non-interrupting combo behavior).
- **Spawn Preset:** `front` (`4..6m`, optional `group_size = 1..3`).
- **Graded Events:** Clean dodge/parry/block-push rhythm with **0 HP bleedthrough**.

### 3.8 `bulwark_bait` — Bulwark Bait & Open
- **Breed:** `chaos_ogryn_bulwark`
- **Key Actions (`chaos_ogryn_bulwark_actions.lua`):**
  - `attack_01`: shield opens at `0.4545s`, sweep hits `0.909..1.182s`, shield closes at `1.9697s`.
  - `attack_02`: shield opens at `0.1282s`, sweep hits `0.846..1.154s`, shield closes at `1.9231s`.
  - `attack_03`: shield opens at `1.1111s`, sweep hits `1.467..1.733s`, shield closes at `2.5556s`.
- **Spawn Preset:** `front` (`3.5..5.0m`).
- **Graded Events:** Bait swing, avoid sweep damage, land a counter-hit while shield is open (`disable_shield_block_timing .. enable_shield_block_timing`).

---

## 4. Phase 3 — Archetype 4 (`MULTI_THREAT`) & Global Modifiers

### 4.1 `audio_roulette` — Blind Audio Roulette
- **Threat Pool (weighted, configurable):** `trapper` (25%), `hound` (25%), `poxburster` (20%), `sniper` (15%), `blind_backstab` (15%).
- **Spawn Preset:** `blind_rear` or `random_360` (per-threat distance preset) with `cue_jitter_min_s = 0.2`, `cue_jitter_max_s = 1.2`.
- **Pass Criteria:** Player must identify the threat purely from audio and satisfy that threat's native evaluator (e.g., Hound = push/cleave, Burster = push + back-dodge, Trapper/Sniper = perpendicular dodge).

### 4.2 `crusher_plus_disabler` — Crusher + Disabler Split
- **Pair:** `chaos_ogryn_executor` (`front`, `4.0m`) + random `{renegade_netgunner (blind_rear/flank, 9m), chaos_hound (flank, 11m)}`.
- **Pass Criteria:** Both concurrent evaluator instances resolve without `FAIL_*`. Highlights panic-dodging the Crusher hang-time when an audio cue fires.

### 4.3 `hound_plus_burster` — Hound + Burster Counter-Switch
- **Pair:** `chaos_hound` (`front` or `flank_left`, `11m`) + `chaos_poxwalker_bomber` (`flank_right`, `10m`), staggered spawn delay `0.5..2.0s`.
- **Pass Criteria:** Intercept Hound cleanly AND complete Burster push + back-dodge cleanly.

### 4.4 Global Modifier — `horde_clutter`
- **Breed:** `chaos_poxwalker`
- **Count:** `0..15` (default `0`).
- **Behavior:** Spawns ambient Poxwalkers in a `4..8m` ring around the player (`owned_units`). Forces authentic dodge-lane navigation and realistic audio ducking during any drill.

---

## 5. Verified V2 Stretch Candidates (Out of V1 Scope)
Confirmed present in Darktide `1.14.3` for potential post-V1 expansion:
- **`chaos_poxwalker_spewer`** (`scripts/settings/breed/breeds/chaos/chaos_poxwalker_spewer_breed.lua`, `bt_spewer_vomit_action.lua`)
- **`renegade_wizard`** (`scripts/settings/breed/breeds/renegade/renegade_wizard_breed.lua`, `bt_wizard_*_action.lua`)
- **`renegade_twin_captain`** (Rodin Karnak ranged/plasma twin companion drill paired with Rinda)
- **`cultist_captain`** (`scripts/settings/breed/breeds/cultist/cultist_captain_breed.lua`)
