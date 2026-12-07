# BalatroFast

Steamodded + Lovely mod for **Bear** (private): speeds up retrigger-heavy scoring by **batching allowlisted pure effects**. Anything not allowlisted runs unchanged.

## Status

MVP batching hooks **`SMODS.score_card` only** (one played or held card per call). After `calculate_repetitions`, if the same card’s full evaluation block (card ops + joker **individual** reactions, in trigger order) is allowlisted and repeats **N** times back-to-back, it folds that block with **`affine_pow`** on chips and mult separately (`lib/block_fold.lua`). Never merges across cards, the held pass, or `joker_main`. Retrigger sources (red seal, Hack, M Stack, …) only extend **N**; they are not score ops in the block. Amulet `to_big` when present.

## Batched vs not

### Batched (allowlisted, pure scoring in context)

See `lib/allowlist_vanilla.lua` and `lib/allowlist_cryptid.lua` (each entry has a `reason`).

Summary:

- **Block fold** (inside one `score_card` repetition run): enhancements, editions, individual jokers, static +/×/^ ops in trigger order (`role = block`).
- **Retrigger-only** (`role = retrigger`): Hack, Dusk, red seal, M Stack, Iterum, Chad, Canvas, Loopy (change **N** only).

### Not batched (always full loop)

- Anything **not** in the allowlists
- Copy jokers (Blueprint, Brainstorm): removed; not proven exact per block
- Crustulum, Exponentia, Ride the Bus, Green Joker: scaling / separate passes
- Any block containing a non-allowlisted joker effect (`extract_ops` rejects)
- `joker_main` pass, other cards, held pass (separate `score_card` calls; order preserved)
- Blueprint depth / joker-retrigger guards: falls back to vanilla `score_card`

## Config

| Setting | Default | Meaning |
| --- | --- | --- |
| Enable retrigger batching | on | Master toggle |
| Min repetitions to batch | 4 | Avoid batching tiny rep counts |
| Presentation | instant | instant / summary / full UI |
| Skip per-trigger UI | on | Uses `SMODS.no_resolve` during batched apply |

## Bench

See [BENCHMARK_PLAN.md](BENCHMARK_PLAN.md). Quick start (DebugPlus):

```
bfast_bench list
bfast_bench suite
```

## Install

[INSTALL.md](INSTALL.md)

## Dev

Reference clones live in `sources/` (gitignored): Steamodded, Cryptid, Amulet, vanilla dump, DebugPlus.

```
luajit tests/run.lua
```

(205 tests: per-allowlist block fold vs unfold, mixed +/×, ^, extract + non-allowlisted guard.)

Research uploads mirrored in `docs/research/` (catalogue + schema notes).

## Licence

Private personal mod; Balatro and third-party mod assets belong to their owners.