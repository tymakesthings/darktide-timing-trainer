# Darktide Engine Hooks Audit (Source-Verified)

Read-only audit of Darktide Lua engine internals backing `darktide_timing_trainer`.

- **Source Repository:** `https://github.com/Aussiemon/Darktide-Source-Code.git`
- **Pinned Commit SHA:** `185d23f0469d9e90bf3db0f91dae99052ff35935`
- **Commit Date:** `2026-12-15 16:06:54 -0700`
- **Commit Subject:** `Added Version 1.14.3 12-15-26`
- **Companion Reference:** `Aussiemon/Darktide-Mods` (`creature_spawner/scripts/mods/creature_spawner/creature_spawner.lua`)

Every `scripts/...lua` path below was confirmed present in `~/darktide-src/` at the commit above and is **planned** to be checked automatically by `tools/verify_hooks.lua` once Phase 1 scaffolding is created.

---

## 1. Psykhanium Environment, Spawning & Navmesh

| Purpose | Verified Path | Symbol / Signature | Notes / Fragility |
| :--- | :--- | :--- | :--- |
| Game Mode Check | `scripts/extension_systems/training_grounds/shooting_range_scenarios.lua` | `Managers.state.game_mode:game_mode_name() == "shooting_range"` | **Low fragility.** Same gate used by Creature Spawner. |
| Local Server Check | `scripts/managers/minion/minion_spawn_manager.lua` | `Managers.state.game_session:is_server()` | **Low fragility.** Required alongside `shooting_range` (`INV-1`). |
| Psykhanium Invisibility Loop | `scripts/extension_systems/training_grounds/shooting_range_steps.lua` | `ShootingRangeSteps.sr_unperceivable_loop` (`tg_player_unperceivable`) | **Medium fragility.** Continuously re-applies `tg_player_unperceivable` in `condition_func` every tick! **Also note:** `ShootingRangeSteps.enemies_loop` (line 327) spawns ambient arena enemies `aggroed`—removing invisibility causes them to attack the player unless isolated. |
| Psykhanium Invulnerability | `scripts/extension_systems/training_grounds/shooting_range_steps.lua` | `ShootingRangeSteps.make_player_invulnerable` (`health_extension:set_invulnerable(true)`) | **Medium fragility.** Must coordinate cleanly with Creature Spawner (see §5). |
| Standalone Minion Spawn | `scripts/managers/minion/minion_spawn_manager.lua` | `MinionSpawnManager.spawn_minion(self, breed_name, position, rotation, side_id, optional_param_table)` | **Low fragility.** Supports `optional_aggro_state`, `optional_target_unit`, `optional_health_modifier`, `spawn_source`. Note: `request_param_table()` returns shared `TEMP_INIT_DATA`—pass a dedicated fresh table or copy promptly. |
| Standalone Minion Despawn | `scripts/managers/minion/minion_spawn_manager.lua` | `MinionSpawnManager.despawn_minion(self, unit)` | **Low fragility.** Calls `unregister_unit(unit)` then `unit_spawner:mark_for_deletion(unit)`. |
| Navmesh Projection | `scripts/utilities/nav_queries.lua` | `NavQueries.position_on_mesh(nav_world, position, above, below, traverse_logic)` and `NavQueries.position_on_mesh_with_outside_position(nav_world, traverse_logic, position, above, below, lateral, distance_from_nav_mesh)` | **Low fragility.** Also provides `NavQueries.ray_can_go` and `NavQueries.empty_space_near_nav_position`. |

---

## 2. Enemy Behavior Tree (BT) Actions & Breed Data

| Drill / Threat | BT Action Path & Class | Key Methods / Hooks | Breed Action Data Path | Fragility & Patch Fallback |
| :--- | :--- | :--- | :--- | :--- |
| Trapper (`renegade_netgunner`) | `scripts/extension_systems/behavior/nodes/actions/bt_shoot_net_action.lua` (`BtShootNetAction`) | `_start_aiming`, `_start_shooting`, `_update_shooting`, `_start_dragging`, `leave` | `scripts/settings/breed/breed_actions/renegade/renegade_netgunner_actions.lua` | **Low.** If `_start_aiming` renamed, fallback to `enter`. `aim_duration = 0.8333`, `net_speed = 20`, `net_sweep_radius = 0.5`, `net_dodge_sweep_radius = 0.35`. |
| Hound (`chaos_hound`, `chaos_armored_hound`) | `scripts/extension_systems/behavior/nodes/actions/bt_chaos_hound_leap_action.lua` (`BtChaosHoundLeapAction`) | `enter`, `_leap`, `run` (extra push block at line 130: `distance_squared < 25`), `leave` | `scripts/settings/breed/breed_actions/chaos/chaos_hound_actions.lua`, `scripts/settings/breed/breed_actions/chaos/chaos_armored_hound_actions.lua`, `scripts/settings/specials/chaos_hound_settings.lua` | **Low.** `start_duration = 0.6667`, `start_duration_short = 0.8`, `leap_speed = 21`, `dodge_collision_radius = 0.65`. |
| Mutant (`cultist_mutant`) | `scripts/extension_systems/behavior/nodes/actions/bt_mutant_charger_charge_action.lua` (`BtMutantChargerChargeAction`) | `_start_charging`, `_update_charging`, `leave` | `scripts/settings/breed/breed_actions/cultist/cultist_mutant_actions.lua` | **Medium.** Large file (1294 lines); hook `_start_charging` and check `close_distance = 5`, `dodge_collision_radius = 0.5`. |
| Poxburster (`chaos_poxwalker_bomber`) | `scripts/extension_systems/behavior/nodes/actions/bt_poxwalker_bomber_approach_action.lua` (`BtPoxwalkerBomberApproachAction`) & `scripts/extension_systems/behavior/nodes/actions/bt_chaos_poxwalker_explode_action.lua` (`BtChaosPoxwalkerExplodeAction`) | `run` (push check at line 123: `distance < 5`), `leave` (`staggered_by_melee_push`), `enter` (explode) | `scripts/settings/breed/breed_actions/chaos/chaos_poxwalker_bomber_actions.lua` | **Low.** `enter_lunge_distance = 6`, `fuse_timer = 1.5`, `lunge_duration = 1.2222`. |
| Sniper (`renegade_sniper`) | `scripts/extension_systems/behavior/nodes/actions/bt_sniper_shoot_action.lua` (`BtSniperShootAction`) | `_start_aiming`, `_update_aiming` (`scope_reflection_timing_sfx` trigger), `leave` | `scripts/settings/breed/breed_actions/renegade/renegade_sniper_actions.lua` | **Low.** `scope_reflection_timing_before_shooting = 0.45`, `in_sight_duration_shoot_requirement = {1, 0.65, 0.35, 0.35, 0.35}`. |
| Plasma Gunner (`renegade_plasma_gunner`) | `scripts/extension_systems/behavior/nodes/actions/bt_renegade_plasma_gunner_shoot_action.lua` (`BtRenegadePlasmaShocktrooperShootAction`) | `_start_aiming`, `_update_aiming` (`dodge_window`), `_aim` | `scripts/settings/breed/breed_actions/renegade/renegade_plasma_gunner_actions.lua`, `scripts/settings/difficulty/minion_difficulty_settings.lua` | **High (watch class name!).** Filename says `plasma_gunner`, class name is `BtRenegadePlasmaShocktrooperShootAction`. Guard with `pcall` (`OBS-3`). |
| Melee / Overheads / Ragers / Bulwark | `scripts/extension_systems/behavior/nodes/actions/bt_melee_attack_action.lua` (`BtMeleeAttackAction`) | `enter`, `run` (backstab timing at line 506), `leave` | `scripts/settings/breed/breed_actions/chaos/chaos_ogryn_executor_actions.lua`, `scripts/settings/breed/breed_actions/renegade/renegade_executor_actions.lua`, `scripts/settings/breed/breed_actions/cultist/cultist_berzerker_actions.lua`, `scripts/settings/breed/breed_actions/renegade/renegade_berzerker_actions.lua`, `scripts/settings/breed/breed_actions/chaos/chaos_ogryn_bulwark_actions.lua` | **Low.** Read `action_data.attack_anim_damage_timings[anim_event]` dynamically; Crusher `unblockable = true` verified in `scripts/settings/damage/damage_profiles/minion_damage_profile_templates.lua` (`chaos_ogryn_executor_cleave`). |
| Backstab Audio Cue | `scripts/utilities/minion_attack.lua` | `MinionAttack.check_and_trigger_backstab_sound(attacking_unit, action_data, target_unit, wwise_event, dot_threshold, ignore_attack_intensity)` | `scripts/settings/minion_backstab/minion_backstab_settings.lua` | **Low.** Single centralized call site! `melee_backstab_dot = 0.52`, `ranged_backstab_dot = 0.3`. |
| Chaos Spawn (`chaos_spawn`) | `scripts/extension_systems/behavior/nodes/actions/bt_chaos_spawn_grab_action.lua` (`BtChaosSpawnGrabAction`) | `enter`, `run`, `leave` | `scripts/settings/breed/breed_actions/chaos/chaos_spawn_actions.lua` | **Medium.** `grab_timings = {0.7667, 0.9333}`. |
| Plague Ogryn (`chaos_plague_ogryn`) | `scripts/extension_systems/behavior/nodes/actions/bt_charge_action.lua` | `enter`, `leave` | `scripts/settings/breed/breed_actions/chaos/chaos_plague_ogryn_actions.lua` | **Medium.** `attack_stomp = 1.0606`, `attack_catapult = 0.8254`. |
| Beast of Nurgle (`chaos_beast_of_nurgle`) | `scripts/extension_systems/behavior/nodes/actions/bt_beast_of_nurgle_consume_action.lua` (`BtBeastOfNurgleConsumeAction`) & `scripts/extension_systems/behavior/nodes/actions/bt_shoot_liquid_beam_action.lua` | `enter`, `leave` | `scripts/settings/breed/breed_actions/chaos/chaos_beast_of_nurgle_actions.lua` | **Medium.** Vomit buff ID = `chaos_beast_of_nurgle_hit_by_vomit`. |
| Daemonhost (`chaos_daemonhost`) | `scripts/extension_systems/behavior/nodes/actions/bt_chaos_daemonhost_warp_sweep_action.lua` & `scripts/extension_systems/behavior/nodes/actions/bt_chaos_daemonhost_warp_grab_action.lua` | `enter`, `leave` | `scripts/settings/breed/breed_actions/chaos/chaos_daemonhost_actions.lua` | **Medium.** Uses `ChaosDaemonhostSettings.stages` (`passive` -> aggro). |
| Twins & Captain | `scripts/extension_systems/behavior/nodes/actions/bt_melee_attack_action.lua` | `enter`, `leave` | `scripts/settings/breed/breed_actions/renegade/renegade_twin_captain_two_actions.lua`, `scripts/settings/breed/breed_actions/renegade/renegade_twin_captain_actions.lua`, `scripts/settings/breed/breed_actions/renegade/renegade_captain_actions.lua` | **Low.** Verified `renegade_twin_captain_two` = Rinda (Power Sword); `renegade_twin_captain` = Rodin (`slot_plasma_pistol`). |
| V2 Stretch Breeds | `scripts/settings/breed/breeds/chaos/chaos_poxwalker_spewer_breed.lua`, `scripts/settings/breed/breeds/renegade/renegade_wizard_breed.lua` | Deferred to V2 | `scripts/settings/breed/breed_actions/chaos/chaos_poxwalker_spewer_actions.lua` | Audited for existence only. |

---

## 3. Player Defense, Dodge, Slide, Push & Parry Internals

| Purpose | Verified Path | Key Symbols & Findings |
| :--- | :--- | :--- |
| Dodge Enter & Fatigue | `scripts/extension_systems/character_state_machine/character_states/player_character_state_dodging.lua` | Hook **`PlayerCharacterStateDodging.on_enter`** directly (or `on_dodge_start` proc). **Do NOT rely on `tg_on_dodge_enter`** — line 176 compares against `TRAINING_GROUNDS_GAME_MODE_NAME = "training_grounds"` (the tutorial), NOT `"shooting_range"`. **Coordinate-space warning:** `dodge_character_state_component.dodge_direction` is **input-local** (`x` = strafe, `y` = back); rotate by flat first-person yaw (`Quaternion.rotate(flat_unit_rotation, dodge_direction)`) before passing to `core/math_geo.lua`. Fatigue uses `diminishing_return_start` (default `2` + `stat_buffs.extra_consecutive_dodges`) and `diminishing_return_limit` (default `1`). |
| Dodge Evaluation & Linger | `scripts/extension_systems/character_state_machine/character_states/utilities/dodge.lua` | `Dodge.is_dodging(unit, attack_type)` and `Dodge.sucessful_dodge(...)` (note Fatshark's spelling `sucessful_dodge` with one `c`!). **Critical:** `dodge_linger_time` applies ONLY to `melee` and `incapacitating_grab`—NOT `ranged`, `incapacitating_net`, or `incapacitating_pounce`. |
| Slide State | `scripts/extension_systems/character_state_machine/character_states/player_character_state_sliding.lua` | Tracks `movement_state_component.method == "sliding"`. |
| Push Action | `scripts/extension_systems/weapon/actions/action_push.lua` | `ActionPush._push(self, t)` executes `PushAttack.push(...)` and sets `self._action_push_component.has_pushed = true`. |
| Block & Parry Window | `scripts/utilities/attack/block.lua` | `PERFECT_BLOCK_WINDOW = 0.3` (`300ms` base + `stat_buffs.perfect_block_timing`). `Block.attack_is_blockable` checks `damage_profile.unblockable`, `buff_keywords.block_unblockable`, and `action_setting.block_unblockable` / `action_setting.block_goes_brrr` / `action_setting.parry_block`. |
| Blocked Attack Event | `scripts/extension_systems/weapon/player_unit_weapon_extension.lua` | `PlayerUnitWeaponExtension.blocked_attack(self, attacking_unit, hit_world_position, block_broken, weapon_template, attack_type, block_cost, is_perfect_block)` — single authoritative hook for `PARRY`, `PERFECT_BLOCK`, `BLOCK`, and `GUARD_BREAK`! |
| Perfect Block Action | `scripts/extension_systems/weapon/actions/action_block.lua` | Calls `Block.start_block_action` and `Block.update_perfect_blocking`. |
| Parry Special Toggle | `scripts/extension_systems/weapon/actions/action_toggle_weapon_special_with_block.lua` | Calls `Block.start_block_action` for weapons combining special activation with block. |

---

## 4. Disabled States, Auto-Release & Resource Restore

All verified via `scripts/utilities/attack/player_unit_status.lua` and individual character state files:

| Disabled State | File Path | Exact Exit Condition (`return "walking"`) | Safe Auto-Release Strategy |
| :--- | :--- | :--- | :--- |
| `netted` | `scripts/extension_systems/character_state_machine/character_states/player_character_state_netted.lua` | `if assist_done then return "walking" end` (line 238) | **`[UNVERIFIED — PRE-PHASE-1 SPIKE]`** `self._assist` is a private field driven by ally interaction (`remove_net`). Candidate fix: hook `PlayerCharacterStateNetted._check_transition` to return `"walking"` when a drill release flag is set (confirm `on_exit` restores `FirstPersonView.enter` and previous weapon slot cleanly). |
| `pounced` | `scripts/extension_systems/character_state_machine/character_states/player_character_state_pounced.lua` | `if not self._disabled_state_input.disabling_unit` -> stand-up timer -> `return "walking"` (lines 175–185) | Clear `disabled_state_input.disabling_unit = nil` and despawn Hound. |
| `mutant_charged` | `scripts/extension_systems/character_state_machine/character_states/player_character_state_mutant_charged.lua` | `if not self._disabled_state_input.disabling_unit then return "walking" end` (line 218) | Clear `set_parent_unit(nil)`, clear `disabled_state_input.disabling_unit = nil`, despawn Mutant. |
| `grabbed` | `scripts/extension_systems/character_state_machine/character_states/player_character_state_grabbed.lua` | `if not disabling_unit or not HEALTH_ALIVE[disabling_unit] then return "walking" end` (line 245) | Clear `set_parent_unit(nil)`, clear `disabled_state_input.disabling_unit = nil`, despawn Chaos Spawn. |
| `consumed` | `scripts/extension_systems/character_state_machine/character_states/player_character_state_consumed.lua` | `if not disabling_unit or not HEALTH_ALIVE[disabling_unit] then return "walking" end` (line 316) | Clear `set_parent_unit(nil)`, clear `disabled_state_input.disabling_unit = nil`, despawn Beast of Nurgle. |
| `warp_grabbed` | `scripts/extension_systems/character_state_machine/character_states/player_character_state_warp_grabbed.lua` | `if not self._disabled_state_input.disabling_unit then return "walking" end` (line 151) | Clear `disabled_state_input.disabling_unit = nil`, despawn Daemonhost. |
| `knocked_down` | `scripts/extension_systems/character_state_machine/character_states/player_character_state_knocked_down.lua` | `if assist_done then return "walking" end` (line 205) | **`[UNVERIFIED — PRE-PHASE-1 SPIKE]`** Same private `self._assist` constraint as `netted`. Heal player above 0 and hook `_check_transition` to return `"walking"` when release flag is set. |

**Resource Restore APIs:**
- **Health:** `scripts/extension_systems/health/player_unit_health_extension.lua` — `PlayerUnitHealthExtension.add_heal(self, heal_amount, heal_type, clamp_to_current_wound)`. To clear permanent/corruption damage, pass a heal type listed in `scripts/settings/damage/damage_settings.lua` (`DamageSettings.permanent_heal_types`, e.g., `"blessing_health_station"` or `"buff_corruption_healing"`), with `clamp_to_current_wound = false`.
- **Toughness:** `scripts/extension_systems/toughness/player_unit_toughness_extension.lua` — `PlayerUnitToughnessExtension.recover_max_toughness(self, reason, ignore_state_block)` (`ignore_state_block = true`).
- **Stamina:** `scripts/utilities/attack/stamina.lua` — `Stamina.add_stamina_percent(unit, 1)`.
- **Dodge Fatigue:** Reset `unit_data_extension:write_component("dodge_character_state").consecutive_dodges = 0` and `consecutive_dodges_cooldown = 0`.

---

## 5. Coexistence with Creature Spawner

Inspection of `Aussiemon/Darktide-Mods` (`creature_spawner.lua`) revealed two direct shared touchpoints in `shooting_range`:

1. **`tg_player_unperceivable` buff loop:** Creature Spawner hooks `ShootingRangeSteps.sr_unperceivable_loop` to add or remove `tg_player_unperceivable` based on `mod.settings["cs_enable_training_grounds_invisibility"]`.
   - **Coexistence Rule:** When `darktide_timing_trainer` starts a drill, it saves whether `tg_player_unperceivable` was active (and does NOT overwrite Creature Spawner's saved setting via `cs_mod:set`). Instead, during active drills only, our `hook_origin`/wrapper suppresses re-adding `tg_player_unperceivable` in `sr_unperceivable_loop` and removes the buff from `player_unit`. When the drill stops, our hook immediately yields back to Creature Spawner / vanilla Psykhanium behavior.
2. **Invulnerability (`health_extension:set_invulnerable`):** Creature Spawner toggles invulnerability every tick inside `enemies_loop_condition_func` based on `cs_enable_training_grounds_invulnerability`. **`[PRE-PHASE-1 SPIKE]`** `set_invulnerable(true)` feeds directly into `DamageTakenCalculation.calculate_attack_result` (`scripts/utilities/attack/damage_taken_calculation.lua:31, 78, 117`), so `add_damage`-based HP/toughness-bleedthrough hit detection must be verified in-game before relying on it (fallback: temporarily set `set_invulnerable(false)` during drills and auto-reset before lethal HP).
3. **Spawn Ownership:** Our mod NEVER calls `despawn_all_minions()` and tags every spawned unit with `owned_units[unit] = true` + `spawn_source = "darktide_timing_trainer"`. Creature Spawner's enemies are never touched.

---

## 6. Lag Compensation by Attack

Darktide already delays certain hit decisions for remote players using `player:lag_compensation_rewind_s()`:

| Attack / Action | Verified Source Location | Compensation Applied |
| :--- | :--- | :--- |
| Pox Hound leap | `scripts/extension_systems/behavior/nodes/actions/bt_chaos_hound_leap_action.lua:487-498` | `0.5 × rewind` (capped by `MAX_LAG_COMPENSATION`), plus `EXTRA_BLOCK_TIMING` if blocking |
| Mutant charge | `scripts/extension_systems/behavior/nodes/actions/bt_mutant_charger_charge_action.lua:348-350` | `0.5 × rewind` |
| Melee attacks / sweeps | `scripts/extension_systems/behavior/nodes/actions/bt_melee_attack_action.lua:187-188, 231, 319` + `scripts/utilities/minion_attack.lua:1083` | `1.0 × rewind` via `MinionAttack.update_lag_compensation_melee` |
| Trapper net drag | `scripts/extension_systems/behavior/nodes/actions/bt_shoot_net_action.lua:346, 418-424` | `lag_compensation_rewind_s()` applied to drag animation delay |
| Sniper shot | `scripts/extension_systems/behavior/nodes/actions/bt_sniper_shoot_action.lua:241-244` | `min(rewind, MAX_LAG_COMPENSATION)` added to `in_sight_duration_shoot_requirement` |
| Plasma Gunner | `scripts/extension_systems/behavior/nodes/actions/bt_renegade_plasma_gunner_shoot_action.lua:236-240` | `lag_compensation_rewind_s()` added to `dodge_window` |
