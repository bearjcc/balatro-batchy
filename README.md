# BalatroFast

Steamodded + Lovely mod for **Bear** (private): speeds up retrigger-heavy scoring by **batching allowlisted pure effects**. Anything not allowlisted runs unchanged.

## Status

MVP batching hooks `SMODS.score_card` when repetition count ≥ `min_reps_to_batch` and returned joker effects are allowlisted-pure for that context. Fold rules match the research pack (`N×+m → +N·m`, `N××m → ×m^N`, `N×^p → ^p^N`) via `lib/fold_math.lua` (Amulet `to_big` when present).

## Batched vs not

### Batched (allowlisted, pure scoring in context)

See `lib/allowlist_vanilla.lua` and `lib/allowlist_cryptid.lua` (each entry has a `reason`).

Summary:

- Vanilla: hand-type +mult/+chips jokers (Jolly, Sly, …), suit/face chip/mult jokers, Hack / Sock and Buskin / Dusk retriggers, red seal, foil/holo/polychrome, glass/steel/bonus/mult enhancements, Cavendish, Blueprint/Brainstorm (with depth guards), many static +mult jokers.
- Cryptid (subset, verified for scoring ops): M Stack, Iterum, Chad, Canvas, Loopy, Primus, Exponentia (closed-form path), Crustulum, Astral/Mosaic editions, etc.

### Not batched (always full loop)

- Anything **not** in the allowlists
- `ordered` / `sampled` entries (e.g. Ceremonial, Lucky, Cryptid Glitched)
- Create/destroy, shop, blind modifiers, code cards, forcetrigger branches
- Mixed hands where some jokers return non-allowlisted effects on the same trigger
- When Blueprint/retrigger depth guards trip: falls back to vanilla `score_card`

Closed-form scalers (Ride the Bus, Green Joker, Exponentia) are listed but **full closed-form folding in-loop is partial**; they fall back unless effects stay pure across reps.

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

Research uploads mirrored in `docs/research/` (catalogue + schema notes).

## Licence

Private personal mod; Balatro and third-party mod assets belong to their owners.