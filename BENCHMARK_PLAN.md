# Benchmark plan

Goal: compare **scoring wall time** with batching **on vs off**, without playing naturally into lag.

## Fast path: built-in bench (BalatroFast)

BalatroFast ships a **bench runner** (`bench/runner.lua`) and named scenarios (`bench/scenarios.lua`). No long grinds required.

### Prerequisites

1. Start or load a run (any ante / blind where you can play a hand).
2. Recommended: **DebugPlus** installed (console + save slots). BalatroFast registers commands when DebugPlus is present.
3. Optional: Cryptid + Amulet for `heavy_*` and `pathological_*` scenarios.

### DebugPlus console (preferred)

Open console: **/** (with DebugPlus). Tab opens the debug menu.

| Command | Purpose |
| --- | --- |
| `bfast_bench list` | List scenario ids |
| `bfast_bench light_pair_jolly` | Light scenario, batching unchanged |
| `bfast_bench heavy_cryptid_retrigger batch off` | One run, batching off |
| `bfast_bench heavy_cryptid_retrigger batch on` | Same scenario, batching on |
| `bfast_bench suite` | Runs all scenarios with batch off then on |
| `bfast_bench scaled_loopy on` | Cryptid Loopy at its cap of 40 retriggers over five allowlisted per-card jokers |
| `bfast_batch status` / `on` / `off` | Toggle batching for A/B |

Run these inside a blind with your hand showing. The scenario (jokers + hand) is built in place, played through the real play flow, and one line per run is appended to `balatro_fast_bench.log`:
`time | scenario | seed | batch | presentation | min_reps | eval_s | total_s | folded folded_triggers ui_suppressed | score`.
`eval_s` is the time inside `evaluate_play`; `total_s` is play-to-ready wall time (includes animations unless Amulet's "disable scoring animations" is on); `score` must match between batch off and on.

### Mod config UI

**Mods > Balatro Fast > Config**: toggle batching and presentation. The config tab has a button per scenario and **Run suite**; it closes the menu and plays the hands. Outside a blind it shows "Not in a blind" in the tab.

### Workflow (A/B)

1. Load a run at a blind (DebugPlus **b** new run or **l** load; see saves below).
2. `bfast_batch off`
3. `bfast_bench suite` (or run scenarios one by one)
4. `bfast_batch on`
5. `bfast_bench suite` again
6. Diff `balatro_fast_bench.log` for matching `scenario=` and `seed=` rows.

Turn **Animations off** (vanilla or Amulet no-anims) for stable CPU comparison. On vanilla 1.0.1o, each scored effect still queues `update_hand_text` / `card_eval_status_text` with roughly **0.6–0.8 s** blocking delays (see `docs/scoring-hot-path.md`); with anims on, wall time is dominated by the event queue, not chip math. Compare batch on/off with **instant / no-anims** first, then repeat with full presentation to measure perceived lag.

## Named scenarios (seeded)

| Id | Tier | Seed | Needs Cryptid | What it stresses |
| --- | --- | --- | --- | --- |
| `light_pair_jolly` | Light | `BFAST1LIGHT` | No | Pair, Jolly, foil bonus card |
| `medium_hack_red` | Medium | `BFAST2MED` | No | Hack + red seals on 2–5 |
| `heavy_cryptid_retrigger` | Heavy | `BFAST3HEAVY` | Yes | M Stack, Iterum, Chad, polychrome glass |
| `pathological_canvas_chain` | Pathological | `BFAST4PATH` | Yes | Canvas, Blueprint, Brainstorm, xmult stack |
| `scaled_loopy` | Pathological | `BFAST5LOOPY` | Yes | Loopy x40 retriggering 5 per-card jokers on a red-seal/polychrome flush |

Seeds are written into `G.GAME.pseudorandom.seed` when the scenario is applied (deterministic draws where the game respects that field).

## DebugPlus: build on or replace?

**Use DebugPlus as the shell; BalatroFast owns scenarios and timing.**

DebugPlus already provides:

- Console, `eval`, money/ante/hands/discards tweaks
- **Spawn card** (debug key **3**), editions/seals/enhancements, duplicate (**C**)
- **Save states** (z+1..3 save, x+1..3 load)
- Win blind, shop tools

It does **not** provide: fixed joker lineups + hand + one-shot scored play + batch on/off logging. BalatroFast fills that gap via `bfast_bench` and the scenario table.

Suggested combo:

1. DebugPlus **b** (new run) or load slot
2. DebugPlus win blind / advance to playable state if needed
3. `bfast_bench <scenario> batch off|on`

You can still use DebugPlus spawn keys to extend a scenario manually; those runs are not logged unless you add a scenario entry in `bench/scenarios.lua`.

## Crafted saves (`save.jkr`)

Format (vanilla): deflate-compressed Lua table literal (`string_packer.lua`: `compress_and_save` / `get_compressed`). Objects in saves use `MANUAL_REPLACE` placeholders; **hand-building a full save is tedious**.

Practical approach for Bear:

1. Play once into the stress lineup (or use `bfast_bench` to spawn pieces, then save with DebugPlus **z+1**).
2. Copy profile save from `%APPDATA%\Balatro\<profile>\save.jkr` into `bench/saves/` in this repo (private; gitignored if you add real saves).
3. Document slot id in a one-line README beside the file.

BalatroFast does not ship binary saves (no game on CI VM). Optional future: small Lua tool in `tools/` to decompress `save.jkr` for inspection (`inflate` + `loadstring` on a dev machine with LÖVE or a Python zlib wrapper).

Mid-run load: DebugPlus **x+1** after saving the stress state, or Balatro continue from `save.jkr`.

## What to record

Per log line (automated):

- `scenario`, `seed`, `batch`, `score_time_s`

Optional manual notes:

- FPS feel, time-to-score-complete, Cryptid version, Amulet no-anims on/off
- Mod set (Cryptid only vs full stack)

## Success criteria

- Light: batch on/off within noise; correctness unchanged (score total matches).
- Heavy / pathological: batch **on** shows large drop in `score_time_s` (order-of-magnitude expected when reps x jokers x hooks is high).
- No allowlisted joker changes score totals between modes (compare chip/mult/score on screen for A/B).

## Headless regression (dev)

Before push:

```bash
luajit tests/run.lua
```

Fold maths and allowlist hooks are covered; in-game bench is still required for end-to-end timing.