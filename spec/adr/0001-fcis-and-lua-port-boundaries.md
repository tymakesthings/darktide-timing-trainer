# ADR 0001: Functional Core / Imperative Shell and Lua Port Boundaries

- **Status:** Proposed
- **Date:** 2026-12-21
- **Requirements:** `INV-2`, `INV-5`, `INV-8`, `CFG-1`, `HUD-1`, `OBS-1`, `NFR-5`

## Context
The developer authors code on macOS without a local Darktide runtime and tests in-game on a Windows PC. Putting grading math, vector geometry, state machines, and option validation directly inside DMF hook callbacks would make offline automated testing impossible and force slow game-launch debugging loops for every bug.

## Decision
Separate all mod code into three strict layers inside `scripts/mods/darktide_timing_trainer/`:
1. **`core/` (Functional Core):** Pure LuaJIT modules using plain tables (`{ x, y, z }` vectors, `TrainerEvent`, `EvalResult`, `Result<T, E>`). Zero references to Darktide, Stingray, or DMF globals.
2. **`ports/` (Domain Ports):** Narrow consumer-owned contract tables (`ClockPort`, `GatePort`, `SpawnerPort`, `PlayerPort`, `HudPort`, `DiagnosticsPort`, `SettingsPort`).
3. **`shell/` (Imperative Shell):** Thin Darktide/DMF adapters isolating every engine path, `Vector3` conversion, hook callback, spawning call, HUD draw, and lifecycle handler.

Wiring happens exclusively at the single Composition Root `darktide_timing_trainer.lua`.

### Verified Code Inventory (Executable ADR)
Symbols below are planned targets verified mechanically once Phase 1 implementation begins:

| Concept / Pattern | Symbol or Path | Owning Layer | Why It Fits |
| :--- | :--- | :--- | :--- |
| Composition Root | `scripts/mods/darktide_timing_trainer/darktide_timing_trainer.lua` | Root | Single wiring point for options, ports, and shell adapters |
| Result Monad | `scripts/mods/darktide_timing_trainer/core/result.lua` | `core` | Zero-dependency expected-error handling |
| Pure Controller | `scripts/mods/darktide_timing_trainer/core/drill_controller.lua` | `core` | Deterministic orchestration over injected ports |
| Port Contracts | `scripts/mods/darktide_timing_trainer/ports/port_contracts.lua` | `ports` | Isolates `core` from Darktide/DMF APIs |
| Hook Adapter | `scripts/mods/darktide_timing_trainer/shell/hook_adapter.lua` | `shell` | Centralizes all `mod:hook_require` calls for patch-drift checking |
| Architecture Guard | `tests/architecture_guard_test.lua` | `tests` | Blocks forbidden globals and grab-bag modules mechanically |

## Alternatives Considered
- **Single flat `darktide_timing_trainer.lua` file:** Rejected — mixes pure grading math with Stingray userdata, breaks macOS offline testing, and guarantees hook spaghetti by Phase 2.
- **Third-party Lua frameworks / OOP libraries:** Rejected — unnecessary dependencies inside Darktide's embedded LuaJIT environment; plain tables and closures match idiomatic DMF style.

## Consequences
- **Positive:** 100% of grading math, geometry, state machines, options, and multi-rep timelines are verified in milliseconds on macOS via `luajit tests/run_all.lua`. Post-patch Darktide breakage is isolated strictly to `shell/`.
- **Trade-offs / Costs:** Slight conversion boilerplate at the `shell` <-> `core` boundary (`Vector3` -> `{ x, y, z }`).
- **Mechanical Guard:** `tests/architecture_guard_test.lua` fails if any `core/` file references Stingray/Darktide/DMF globals or introduces grab-bag module names.
