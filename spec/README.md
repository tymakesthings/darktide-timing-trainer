# Darktide Timing Trainer — Specification Suite

Comprehensive, source-verified specification suite for **`darktide_timing_trainer`**, a standalone *Warhammer 40,000: Darktide* Mod Framework (DMF) mod for drilling disabler, special, elite, backstab, ranged, and boss defensive timings inside the Psykhanium (`shooting_range`).

> **Reference Source Pin:** Every engine file path, class, method, breed ID, BT action, and numeric timing constant in this suite was audited read-only against `Aussiemon/Darktide-Source-Code` commit `185d23f0469d9e90bf3db0f91dae99052ff35935` (`2026-12-15`, Darktide Version `1.14.3`).

---

## 1. Document Index

| Document | Purpose | Audience / Owner |
| :--- | :--- | :--- |
| [01-requirements.md](./01-requirements.md) | Purpose, non-goals, Domain Risk Tiers, Domain Invariants (`INV-1..8`), functional requirements (`GATE`, `SPAWN`, `RESET`, `EVAL`, `PING`, `PARRY`, `DRILL`, `HUD`, `CFG`, `OBS`), negative cases, and NFRs. | Product / Verification |
| [02-drill-catalog.md](./02-drill-catalog.md) | Full declarative specification of every V1 drill across the 4 Archetypes and 3 Delivery Phases (exact breeds, cues, verified engine timings, counters, failure modes, pass criteria). | Gameplay / Content |
| [03-engine-hooks-audit.md](./03-engine-hooks-audit.md) | Commit-pinned audit of Darktide `1.14.3` source files, BT actions, player states, parry/block/dodge internals, spawn/navmesh APIs, patch-breakage risk map, and Creature Spawner coexistence notes. | Shell / Patch Maintenance |
| [04-architecture-and-design.md](./04-architecture-and-design.md) | Functional Core / Imperative Shell (FCIS) architecture, directory layout, normalized event schema, 4 pure evaluator state machines, narrow ports, Options precedence, `Result<T, E>`, wide-event observability, and hot-reload lifecycle. | Implementation |
| [05-testing-and-verification.md](./05-testing-and-verification.md) | 3-layer verification strategy: macOS offline LuaJIT suite (unit + property/fuzz + replay E2E + architecture guards), post-patch hook-drift verifier against `~/darktide-src`, and Windows Psykhanium E2E matrix. | QA / CI |
| [adr/0001-fcis-and-lua-port-boundaries.md](./adr/0001-fcis-and-lua-port-boundaries.md) | Executable ADR: Functional Core / Imperative Shell and narrow Lua port boundaries. | Architecture |
| [adr/0002-shooting-range-only-policy-gate.md](./adr/0002-shooting-range-only-policy-gate.md) | Executable ADR: Hard `shooting_range` + local-server policy gate for EAC/TOS safety. | Security / Policy |
| [adr/0003-four-evaluator-architecture-and-ping-margin.md](./adr/0003-four-evaluator-architecture-and-ping-margin.md) | Executable ADR: 4 reusable evaluator archetypes + live-ping margin grading. | Core Domain |
| [adr/0004-standalone-spawning-and-creature-spawner-coexistence.md](./adr/0004-standalone-spawning-and-creature-spawner-coexistence.md) | Executable ADR: Standalone `MinionSpawnManager` spawning & safe coexistence with Creature Spawner. | Integration |

---

## 2. V1 Delivery Roadmap (3 Phases)

| Phase | Scope | Key Deliverables | Exit Gate |
| :--- | :--- | :--- | :--- |
| **Phase 1 — Foundation + Archetypes 1 & 2** | Core engine, Policy Gate, Standalone Spawner, Navmesh projection, Auto-Release/Reset, Ping-Margin Grading, HUD widget, and all single-cue & intercept drills. | `trapper`, `hound`, `armored_hound`, `mutant`, `poxburster`, `sniper`, `plasma_gunner`, `crusher_overhead`, `mauler_overhead`, `blind_backstab`, `ranged_volley`. | Offline LuaJIT suite green + hook verifier green + Windows Psykhanium Phase 1 matrix passed (`0` errors on Mourningstar / live-mission negative check). |
| **Phase 2 — Archetype 3 (Boss & Elite Rhythm)** | Sustained 30–60s rhythm survival evaluator, dodge-fatigue & guard-break tracking, boss signature-move grading, and parry/block-counter recognition. | `chaos_spawn`, `plague_ogryn`, `beast_of_nurgle`, `daemonhost`, `twin_rinda`, `scab_captain`, `dreg_rager`, `scab_rager`, `bulwark_bait`. | All Phase 2 replay E2E tests green + clean auto-release across `grabbed`, `consumed`, `warp_grabbed`, `knocked_down`. |
| **Phase 3 — Archetype 4 (Chaos & Polish)** | Multi-threat audio discrimination roulette, stacked threat combos, Global Horde Clutter modifier, session diagnostics export, hot-reload stress polish. | `audio_roulette`, `crusher_plus_disabler`, `hound_plus_burster`, `horde_clutter` (`0..15` poxwalkers). | Full V1 regression + `Ctrl+Shift+R` 10-cycle hot-reload test + Creature Spawner coexistence check passed. |

---

## 3. End-to-End Traceability Matrix

| Requirement Group | Drill IDs (`02-drill-catalog.md`) | Engine Hooks (`03-engine-hooks-audit.md`) | Design Section (`04-architecture-and-design.md`) | ADR | Verification Layer (`05-testing-and-verification.md`) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `GATE-1..3` (Policy Gate) | All drills | `Managers.state.game_mode`, `game_session:is_server()` | §1 Layering, §6 Lifecycle | ADR-0002 | Layer 1 Guard + Layer 3 Negative Test (`Mourningstar` / live mission) |
| `SPAWN-1..4` (Standalone Spawn) | All drills + `horde_clutter` | `MinionSpawnManager.spawn_minion`, `despawn_minion`, `NavQueries` | §4 `SpawnerPort`, §6 Cleanup | ADR-0004 | Layer 1 Replay + Layer 3 Navmesh & Cleanup |
| `RESET-1..4` (Auto-Release & Restore) | All drills | `PlayerCharacterState*`, `PlayerUnitHealthExtension`, `PlayerUnitToughnessExtension`, `Stamina` | §4 `PlayerPort`, §6 Cleanup | ADR-0004 | Layer 1 Replay + Layer 3 Disabled-State Release |
| `EVAL-1..6` (4 Evaluators & Vectors) | Archetypes 1–4 | `BtShootNetAction`, `BtChaosHoundLeapAction`, `BtMutantChargerChargeAction`, `BtPoxwalkerBomberApproachAction`, `BtSniperShootAction`, `BtRenegadePlasmaShocktrooperShootAction`, `BtMeleeAttackAction`, boss BT actions | §2 Event Schema, §3 Evaluator FSMs | ADR-0003 | Layer 1 Unit + Property/Fuzz + Replay E2E |
| `PING-1..3` (Ping Buffer Grading) | Archetypes 1, 2, 4 | `ClockPort` (`gameplay` time) | §3 Ping Slack Math | ADR-0003 | Layer 1 Property Test (monotonic tightening) |
| `PARRY-1..2` (Parry & Block-Counter) | `crusher_overhead`, `mauler_overhead`, `dreg_rager`, `scab_rager`, bosses | `Block.attack_is_blockable`, `PlayerUnitWeaponExtension.blocked_attack`, `ActionPush` | §2 Event Schema, §3 Archetypes 1 & 3 | ADR-0003 | Layer 1 Replay + Layer 3 Devil's Claw Test |
| `DRILL-1..5` (Catalog & Modifiers) | All 23 V1 drills + clutter | `ShootingRangeSteps.sr_unperceivable_loop` | §2 `DrillSpec`, §3 Archetype 4 | ADR-0003, ADR-0004 | Layer 1 Catalog Validator + Layer 3 Full Matrix |
| `HUD-1..4` (HUD & Controls) | All drills | `mod:register_hud_element`, DMF options/commands | §4 `HudPort`, §1 Shell | ADR-0001 | Layer 1 Fake HudPort + Layer 3 Visual Check |
| `CFG-1..3` (Options & Precedence) | All drills | DMF `mod:get` / `mod:set` | §5 Options Precedence & `ValidateOnStart` | ADR-0001 | Layer 1 Options Validation Tests |
| `OBS-1..3` (Wide Events & Drift) | All drills | All audited `scripts/...lua` paths | §7 Observability Ring Buffer | ADR-0001 | Layer 1 Ring-Buffer Test + Layer 2 Hook-Drift Verifier |

---

## 4. Development & Sync Workflow (macOS -> Windows)

1. **Author & Test on macOS:** Edit Lua code in `~/src/darktide-timing-trainer/` and run `luajit tests/run_all.lua` plus `luajit tools/verify_hooks.lua ~/darktide-src`.
2. **Pull & Hot-Reload on Windows:** Clone `darktide-timing-trainer` directly into `<Darktide>/mods/darktide_timing_trainer/`. After pulling updates, press `Ctrl + Shift + R` inside the Psykhanium (DMF Developer Mode enabled) to reload without restarting Darktide.
3. **Never ship blindly after a Fatshark patch:** Update `~/darktide-src`, run `tools/verify_hooks.lua`, check git diff on changed Darktide files, update `spec/03-engine-hooks-audit.md`, and re-run the affected Layer 3 checks.
