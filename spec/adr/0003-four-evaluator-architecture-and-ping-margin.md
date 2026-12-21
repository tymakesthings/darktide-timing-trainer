# ADR 0003: Four Reusable Evaluator Archetypes and Monotonic Ping-Margin Grading

- **Status:** Proposed
- **Date:** 2026-12-21
- **Requirements:** `INV-5`, `INV-6`, `EVAL-1..6`, `PING-1..3`, `PARRY-1..2`, `DRILL-1`

## Context
V1 spans 22 distinct drills across disablers, specials, elites, backstab audio, ranged volleys, bosses, and multi-threat audio roulette. Writing 22 bespoke state machines would duplicate timing math, vector math, ping-margin calculations, and streak accounting 22 times—inviting drift bugs and inconsistent grading. Additionally, the Psykhanium runs locally at `0ms` ping, creating a dangerous muscle-memory trap where last-frame Hound pushes and Trapper dodges pass locally but fail on `60–100ms` live Havoc servers.

## Decision
Model all 22 V1 drills declaratively in `core/drill_catalog.lua` and evaluate every drill with exactly **4 pure evaluator archetypes**:
1. `SingleCueEvaluator` — cue start -> reaction delta + horizontal angle + optional parry/slide check.
2. `InterceptPushEvaluator` — leap/lunge approach -> push/cleave intercept window + optional mandatory Step 2 back-dodge (Poxburster).
3. `RhythmLoopEvaluator` — sustained 15–120s boss/elite survival tracking HP damage, guard-breaks, dodge fatigue, and signature buffs/grabs.
4. `MultiThreatEvaluator` — composes multiple child evaluators (Archetypes 1–3) concurrently keyed by `unit_id`.

Apply a **configurable monotonic safety margin / ping-aware buffer** (`ping_buffer_ms`, default `80ms`, bounds `0..250ms`) with two explicit models: `"conservative_flat"` (default; treats `ping_buffer_ms` directly as a conservative margin) and `"compensated"` (scales by Darktide's per-attack `1 - comp_factor` lag-compensation rewind verified in `03-engine-hooks-audit.md §6`). Locally passing reps whose `ping_slack_ms < effective_margin_ms` are downgraded from `CLEAN` to `TIGHT_PING` and display an explicit warning. Engine outcomes (`Dodge.sucessful_dodge` / hit / disable) remain authoritative over tunable timing cutoffs.

### Verified Code Inventory (Executable ADR)
| Concept / Pattern | Symbol or Path | Owning Layer | Why It Fits |
| :--- | :--- | :--- | :--- |
| Drill Catalog | `scripts/mods/darktide_timing_trainer/core/drill_catalog.lua` | `core` | Declarative data driving all 22 V1 drills |
| Geometry Math | `scripts/mods/darktide_timing_trainer/core/math_geo.lua` | `core` | Shared XY dodge-angle calculation |
| Evaluator 1 | `scripts/mods/darktide_timing_trainer/core/evaluators/single_cue_evaluator.lua` | `core` | Reused across 8 single-cue drills |
| Evaluator 2 | `scripts/mods/darktide_timing_trainer/core/evaluators/intercept_push_evaluator.lua` | `core` | Reused across Hound, Armored Hound, Poxburster |
| Evaluator 3 | `scripts/mods/darktide_timing_trainer/core/evaluators/rhythm_loop_evaluator.lua` | `core` | Reused across all 8 boss & elite rhythm drills |
| Evaluator 4 | `scripts/mods/darktide_timing_trainer/core/evaluators/multi_threat_evaluator.lua` | `core` | Reuses Evaluators 1–3 for audio roulette & combos |

## Alternatives Considered
- **One evaluator module per enemy:** Rejected — massive duplication of timing, angle, and ping-margin rules.
- **Ignoring ping buffer (raw `0ms` pass/fail):** Rejected — teaches unsafe late timing habits that wipe real Havoc 40 matches.

## Consequences
- **Positive:** Adding V2 enemies (e.g., `chaos_poxwalker_spewer`, `renegade_wizard`, Rodin Karnak) requires mostly declarative catalog rows plus at most one new hook entry. Ping-safe mastery transfers directly to live servers.
- **Trade-offs / Costs:** Multi-threat composition adds slight dispatch logic to route player-wide events to all active child evaluators.
- **Mechanical Guard:** Layer 1 property tests verify `INV-6` (monotonic ping-margin tightening) and `INV-5` (determinism) across all 4 evaluators.
