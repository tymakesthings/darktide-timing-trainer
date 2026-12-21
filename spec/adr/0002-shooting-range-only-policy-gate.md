# ADR 0002: Hard `shooting_range` + Local-Server Policy Gate

- **Status:** Proposed
- **Date:** 2026-12-21
- **Requirements:** `INV-1`, `GATE-1`, `GATE-2`, `GATE-3`, `NFR-1`

## Context
Fatshark permits client-side Lua mods via DML/DMF, but mods that interfere with live missions, other players, server integrity, or Easy Anti-Cheat risk account enforcement. Because this mod hooks enemy Behavior Tree actions (which only run authoritatively on the server—i.e., locally inside the Psykhanium), leaving any logic active outside the Psykhanium is both useless and policy-risky.

## Decision
Enforce a dual-condition, immutable policy gate before ANY drill command, spawn, player modification, HUD draw, or hook body executes:
1. `Managers.state.game_mode:game_mode_name() == "shooting_range"`
2. `Managers.state.game_session:is_server() == true`

Every hook registered in `shell/hook_adapter.lua` performs a fast-path check (`if not active_gate then return func(...) end`) as its first statement. Exiting `StateGameplay` or leaving `"shooting_range"` unconditionally invokes `drill_controller:stop("state_exit")`.

### Verified Code Inventory (Executable ADR)
| Concept / Pattern | Symbol or Path | Owning Layer | Why It Fits |
| :--- | :--- | :--- | :--- |
| Pure Gate Logic | `scripts/mods/darktide_timing_trainer/core/policy_gate.lua` | `core` | Unit-testable refusal codes (`ERR_OUTSIDE_SHOOTING_RANGE`, `ERR_NOT_LOCAL_SERVER`) |
| Runtime Gate Adapter | `scripts/mods/darktide_timing_trainer/shell/environment_gate.lua` | `shell` | Reads `Managers.state.game_mode` and `game_session:is_server()` safely |
| Lifecycle Cleanup | `scripts/mods/darktide_timing_trainer/shell/lifecycle.lua` | `shell` | Aborts drills and despawns owned units on state exit / unload |
| Negative Gate Tests | `tests/core/policy_gate_test.lua` | `tests` | Verifies every non-Psykhanium mode and remote client is denied |

## Alternatives Considered
- **Allowing `training_grounds` tutorial levels too:** Rejected — scripted tutorial steps fight with custom spawns and are unnecessary when players always train in `shooting_range`.
- **Adding a "live mission overlay" toggle:** Explicitly rejected — violates Non-Goals and turns a training lab into a live-match crutch/alert mod.

## Consequences
- **Positive:** Strictly zero live-mission footprint, zero EAC/TOS risk, `< 0.05ms` idle overhead outside Psykhanium.
- **Trade-offs / Costs:** Players cannot inspect stats HUD outside the Psykhanium (use `/dtt dump` in Psykhanium before leaving).
- **Mechanical Guard:** Layer 1 `tests/core/policy_gate_test.lua` + hook short-circuit replay tests + Layer 3 mandatory Mourningstar/live-mission negative test (`W-NEG-1`, `W-NEG-2`).
