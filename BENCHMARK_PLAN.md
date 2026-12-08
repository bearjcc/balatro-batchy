# Benchmark plan

Goal: compare **scoring wall time** with batching **on vs off**, without playing naturally into lag.

## Fast path: built-in bench (Batchy)

Batchy ships a **bench runner** (`bench/runner.lua`) and named scenarios (`bench/scenarios.lua`). No long grinds required.

### Prerequisites

1. Start or load a run (any ante / blind where you can play a hand).
2. Recommended: **DebugPlus** installed (console + save slots). Batchy registers commands when DebugPlus is present.
3. Optional: Cryptid + Amulet for `heavy_*` and `pathological_*` scenarios.

### DebugPlus console (preferred)

Open console: **/** (with DebugPlus). Tab opens the debug menu.

| Command | Purpose |
| --- | --- |
| `batchy_bench list` | List scenario ids |
| `batchy_bench light_pair_jolly` | Light scenario, batching unchanged |
| `batchy_bench heavy_cryptid_retrigger batch off` | One run, batching off |
| `batchy_bench heavy_cryptid_retrigger batch on` | Same scenario, batching on |
| `batchy_bench suite` | Full suite: from **shop**, shop-exit jobs first then auto blind; from **blind**, in-blind jobs only |
| `batchy_bench stress_constellation_1000_planets` | In-blind bulk planet use (Constellation + Hunger parity) |
| `batchy_bench stress_perkeo_shop_retrigger` | Shop-only: Loopy→Chad→Perkeo chain on `cash_out` (needs shop) |
| `batchy_bench scaled_loopy on` | Cryptid Loopy at its cap of 40 retriggers over five allowlisted per-card jokers |
| `batchy_batch status` / `on` / `off` | Toggle batching for A/B |

**Where to stand:** In-blind (`SELECTING_HAND`, hand showing) for play scenarios. In the **shop** (`G.STATE == G.STATES.SHOP`) to include `bench_shop_exit` scenarios (e.g. `stress_perkeo_shop_retrigger`). If you start in a blind, shop-only rows are **skipped** in the log with a hint to restart from the shop.

**Shop suite flow (console):**

1. Advance a run to the shop (DebugPlus shop tools or play naturally).
2. `batchy_bench suite` (or `only=stress_perkeo_shop_retrigger` for a quick check).
3. Runner applies each shop scenario, calls real `G.FUNCS.cash_out`, waits for events to settle, logs `SHOP_EXIT` lines (`perkeo_triggers`, `consumables_n`, `check=OK|MISMATCH`).
4. Between off/on pairs it restores the bench-start `G.GAME` snapshot and shop `G.STATE` so the next pass leaves the shop again.
5. After shop jobs finish it selects the blind and continues the rest of the suite in `SELECTING_HAND`.

In-blind jobs: scenario built in place, real play flow. Log lines appended to `batchy_bench.log`:
`time | scenario | seed | batch | presentation | min_reps | eval_s | to_score_s | total_s | triggers multi folded folded_triggers ui_suppressed | score log10 | check`.
`eval_s` is the time inside `evaluate_play`; `to_score_s` is wall time from pressing play until the final score is added to the round; `total_s` is play until the next hand is ready. `triggers` is the number of real card triggers (same with batching on and off). While a bench runs Amulet's "disable scoring animations" is forced on (and restored after) so the A/B measures evaluation, not animation.

**Exactness check:** for each scenario the batched score is compared with the vanilla one. The batched row ends in `check=OK`, or `check=MISMATCH` plus a `!!!!!!!! MISMATCH ...` line in the log (and Lovely log, and the status line). `batchy_bench stop` aborts a run.

### Mod config UI

**Mods > Batchy > Config**: toggle batching and presentation. The config tab has a button per scenario and **Run suite**; it closes the menu and plays the hands. Outside a shop or blind it shows the start hint in the tab.

### Workflow (A/B)

1. Load a run at a blind (DebugPlus **b** new run or **l** load; see saves below).
2. `batchy_batch off`
3. `batchy_bench suite` (or run scenarios one by one)
4. `batchy_batch on`
5. `batchy_bench suite` again
6. Diff `batchy_bench.log` for matching `scenario=` and `seed=` rows.

Turn **Animations off** (vanilla or Amulet no-anims) for stable CPU comparison. On vanilla 1.0.1o, each scored effect still queues `update_hand_text` / `card_eval_status_text` with roughly **0.6–0.8 s** blocking delays (see `docs/scoring-hot-path.md`); with anims on, wall time is dominated by the event queue, not chip math. Compare batch on/off with **instant / no-anims** first, then repeat with full presentation to measure perceived lag.

## Named scenarios (seeded)

| Id | Tier | Seed | Needs Cryptid | What it stresses |
| --- | --- | --- | --- | --- |
| `light_pair_jolly` | Light | `BATCHY1LIGHT` | No | Pair, Jolly, foil bonus card |
| `medium_hack_red` | Medium | `BATCHY2MED` | No | Hack + red seals on 2–5 |
| `heavy_cryptid_retrigger` | Heavy | `BATCHY3HEAVY` | Yes | M Stack 40 retriggered by Chad 25, Iterum 40, polychrome glass: ~1080 triggers per card, ~5400 per hand, scores beyond 1e308 |
| `pathological_canvas_chain` | Pathological | `BATCHY4PATH` | Yes | Canvas, Blueprint, Brainstorm, xmult stack |
| `scaled_loopy` | Pathological | `BATCHY5LOOPY` | Yes | Loopy 40 retriggers M Stack, Iterum and 5 adders: ~1400 triggers, each replaying the per-card jokers 41x |
| `capped_nested_chain` | Pathological | `BATCHY6CHAIN` | Yes | Every cap at once: M Stack 40 x (1 + Chad 25 + Loopy 40) = 2640 triggers per card, ~13k per hand (slow in vanilla) |
| `unfoldable_golden_ticket` | UI | `BATCHY7GOLD` | Yes | M Stack on one played gold card + Golden Ticket (dollars, cannot fold): held gold; `ui_suppressed` must be > 0 and the score must match |
| `held_steel_mime_30` | Held | `BATCHY8STL30` | No | 30 held steel (red seal) + Mime; play one card |
| `held_steel_mime_50` | Held | `BATCHY9STL50` | No | 50 held steel + Mime (batched held x1.5^n) |
| `held_baron_kings_50` | Held | `BATCHYABRN50` | No | 50 held Kings + Baron + Mime |
| `stress_constellation_1000_planets` | Consume | `BATCHY1KPLN` | Yes | In-blind **consume bulk**: 1000× `c_mercury` (logical bulk via bench), Pair level +1000, Constellation `x_mult` +0.1×N, Hunger +$3×N; log `CONSUME_BULK` with `bulk_s` and `check=OK` |
| `stress_perkeo_shop_retrigger` | Shop | `BATCHYPERKSH` | Yes | **Shop only.** Slots: `j_cry_loopy` (1), `j_cry_chad` (2), `j_perkeo` (3). Loopy `retrigger=25`, Chad `retriggers=25` (Chad only retriggers slot 1). Nested `retrigger_joker_check` → hundreds of Perkeo `ending_shop` fires; log `perkeo_triggers` off vs on must match |
| `stress_perkeo_neg_planets` | Stress | `BATCHYPERKEO` | Yes | 1000 negative `c_mercury`, Perkeo + Constellation |
| `prob_boredom_retrigger` | RNG | `BATCHYBORED` | Yes | `j_cry_boredom` (never folded) |
| `prob_spectrogram_echo` | Retrigger | `BATCHYSPEC` | Yes | `m_cry_echo` + Spectrogram |
| `state_lebaron_james` | State | `BATCHYLEBRN` | Yes | Hand size from played Kings |
| `state_clockwork_steel` | State | `BATCHYCLOCK` | Yes | Clockwork + held steel |
| `play_thirty_hack_red` | Large play | `BATCHY30PLY` | Yes | 30 cards highlighted |
| `play_whole_deck_52` | Large play | `BATCHY52WD` | Yes | 52-card `cry_WholeDeck` hand |

Unless `no_suite_chad` is set, Cryptid runs inject `j_cry_chad` at slot 2 with `extra.retriggers = 25` (Oil Lamp cap equivalent). Post-hand `FINGERPRINT end` hashes are compared; `STATE_MISMATCH` if batch on differs from off.

Held gold + blue seal end-of-round payouts are documented as `held_gold_blue_eor_note` (`bench_skip`); not measured during `evaluate_play`.

Caps (Cryptid 0.5.17d source): Loopy `immutable.limit` 40, M Stack `max_retriggers` 40, Iterum `max_repetitions` 40, Chad `max_retriggers` 25. Joker-retriggering jokers (Chad, Loopy) multiply a retriggered joker's repetitions, so counts compound: 40 x (1 + 25 + 40).

Each scenario restores a bench-start snapshot of all `G.GAME` fields except `blind` (including `dollars`, `current_round`, `hands`, `pseudorandom`), then re-initialises per-stream hashes from the scenario seed. Without restoring `dollars`, Golden Ticket can leak into later runs and inflate dollar-scaling jokers in Canvas. `batchy_bench suite control` runs two vanilla passes and flags `NONDETERMINISTIC` / `NONDETERMINISTIC_ENV` if score or start dollars differ. A/B checks flag `ENV_MISMATCH` when batch-off and batch-on start with different dollars. `order=on_first` runs batch on before off; `trace` logs `hand_start dollars=`, per-card repetitions, and joker scoring lines. `only=heavy_cryptid_retrigger,pathological_canvas_chain` runs a subset. Single scenario: `batchy_bench pathological_canvas_chain trace batch=on`.

## DebugPlus: build on or replace?

**Use DebugPlus as the shell; Batchy owns scenarios and timing.**

DebugPlus already provides:

- Console, `eval`, money/ante/hands/discards tweaks
- **Spawn card** (debug key **3**), editions/seals/enhancements, duplicate (**C**)
- **Save states** (z+1..3 save, x+1..3 load)
- Win blind, shop tools

It does **not** provide: fixed joker lineups + hand + one-shot scored play + batch on/off logging. Batchy fills that gap via `batchy_bench` and the scenario table.

Suggested combo:

1. DebugPlus **b** (new run) or load slot
2. DebugPlus win blind / advance to playable state if needed
3. `batchy_bench <scenario> batch off|on`

You can still use DebugPlus spawn keys to extend a scenario manually; those runs are not logged unless you add a scenario entry in `bench/scenarios.lua`.

## Crafted saves (`save.jkr`)

Format (vanilla): deflate-compressed Lua table literal (`string_packer.lua`: `compress_and_save` / `get_compressed`). Objects in saves use `MANUAL_REPLACE` placeholders; **hand-building a full save is tedious**.

Practical approach for Bear:

1. Play once into the stress lineup (or use `batchy_bench` to spawn pieces, then save with DebugPlus **z+1**).
2. Copy profile save from `%APPDATA%\Balatro\<profile>\save.jkr` into `bench/saves/` in this repo (private; gitignored if you add real saves).
3. Document slot id in a one-line README beside the file.

Batchy does not ship binary saves (no game on CI VM). Optional future: small Lua tool in `tools/` to decompress `save.jkr` for inspection (`inflate` + `loadstring` on a dev machine with LÖVE or a Python zlib wrapper).

Mid-run load: DebugPlus **x+1** after saving the stress state, or Balatro continue from `save.jkr`.

## What to record

Per log line (automated):

- `scenario`, `seed`, `batch`, `eval_s`, `to_score_s`, `total_s`, `triggers`, `score`, `check`

Optional manual notes:

- FPS feel, time-to-score-complete, Cryptid version, Amulet no-anims on/off
- Mod set (Cryptid only vs full stack)

## Success criteria

- Light: batch on/off within noise; correctness unchanged (score total matches).
- Heavy / pathological: batch **on** shows large drop in `eval_s` (order-of-magnitude expected when reps x jokers x hooks is high).
- No allowlisted joker changes score totals between modes (compare chip/mult/score on screen for A/B).

## Headless regression (dev)

Before push:

```bash
luajit tests/run.lua
```

Fold maths and allowlist hooks are covered; in-game bench is still required for end-to-end timing.
## Amulet's scoring coroutine

Amulet (Talisman) runs `evaluate_play` inside a coroutine that yields every ~0.03 s. A wrapper around `G.FUNCS.evaluate_play` therefore only sees the first slice of a long hand (this made `eval_s` read ~0.03 s and `scored_cards=1` in early bench logs). Batchy now wraps the globals `evaluate_play_intro` / `evaluate_play_after` that Amulet's patched `evaluate_play` calls at the start and end of the whole hand, so stats and `eval_s` cover the full hand (wall time, including any yields). While a bench runs, Amulet keeps its normal `coroutine.frametime` (forcing one slice per hand can crash LÖVE on huge hands). Stats wrap `evaluate_play_intro` / `evaluate_play_after` so `eval_s` still covers the whole hand across yields.
