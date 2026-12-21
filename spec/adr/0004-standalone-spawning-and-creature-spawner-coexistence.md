# ADR 0004: Standalone `MinionSpawnManager` Spawning and Creature Spawner Coexistence

- **Status:** Proposed
- **Date:** 2026-12-21
- **Requirements:** `INV-3`, `INV-4`, `SPAWN-1..4`, `RESET-1..4`

## Context
Many Darktide players already run `creature_spawner` in the Psykhanium, which hooks `ShootingRangeSteps.sr_unperceivable_loop` and `enemies_loop_condition_func` to control `tg_player_unperceivable` and player invulnerability. Requiring `creature_spawner` as a hard dependency would limit adoption, create cross-mod breaking risk, and still lack blind-angle navmesh projection and owned-unit lifecycle control. Conversely, naively calling `despawn_all_minions()` or overwriting Creature Spawner settings would break users' existing Meat Grinder setups.

## Decision
1. **Standalone Spawning:** Spawn all drill enemies and horde clutter directly via `Managers.state.minion_spawn:spawn_minion(breed_name, position, rotation, 2, params)` using a dedicated fresh `params` table (never mutating the shared `TEMP_INIT_DATA` returned by `request_param_table()`), tagged with `spawn_source = "darktide_timing_trainer"` and tracked in `owned_units[unit] = true`.
2. **Navmesh-Safe Projection:** Project relative polar coordinates (`distance`, `angle`) using `NavQueries.position_on_mesh_with_outside_position` with deterministic fallback angles before refusing with `ERR_NO_NAVMESH_POSITION`.
3. **Owned-Only Cleanup:** Despawn exclusively units in `owned_units` via `MinionSpawnManager:despawn_minion(unit)`. Never invoke `despawn_all_minions()`.
4. **Non-Destructive Coexistence:** Never call `cs_mod:set(...)`. During active drills only, temporarily suppress `tg_player_unperceivable` re-application inside `ShootingRangeSteps.sr_unperceivable_loop`; immediately restore normal vanilla / Creature Spawner behavior when the drill stops or unloads.

### Verified Code Inventory (Executable ADR)
| Concept / Pattern | Symbol or Path | Owning Layer | Why It Fits |
| :--- | :--- | :--- | :--- |
| Spawner Adapter | `scripts/mods/darktide_timing_trainer/shell/spawner_adapter.lua` | `shell` | Encapsulates `MinionSpawnManager` & `owned_units` |
| Navmesh Projection | `scripts/mods/darktide_timing_trainer/shell/navmesh_projection.lua` | `shell` | Safe polar-to-navmesh projection with angle fallbacks |
| Player Reset Adapter | `scripts/mods/darktide_timing_trainer/shell/player_adapter.lua` | `shell` | Safe auto-release across all disabled states + resource restore |
| Ownership Test | `tests/replay/ownership_cleanup_test.lua` | `tests` | Proves non-owned units survive drill stop/exit |

## Alternatives Considered
- **Hard dependency on `creature_spawner`:** Rejected by user and creates unnecessary cross-mod coupling.
- **Calling `MinionSpawnManager:despawn_all_minions()`:** Rejected — wipes default Psykhanium enemies and any Creature Spawner setups.

## Consequences
- **Positive:** Works completely standalone on a fresh DMF install, plays safely alongside Creature Spawner, and guarantees zero leaked units across drill switches and hot-reloads.
- **Trade-offs / Costs:** We maintain our own compact `navmesh_projection.lua` and `sr_unperceivable_loop` suppression wrapper (roughly ~80 lines of focused adapter code).
- **Mechanical Guard:** Layer 1 `ownership_cleanup_test.lua` + Layer 3 coexistence test (`W-P3-2`) and hot-reload stress test (`W-P3-3`).
