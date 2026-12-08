# Batchy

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
| Batch retriggers | on | Master toggle |
| Min triggers to batch | 2 | A card block is folded when it triggers at least this many times (base trigger + retriggers) |
| Presentation | instant | `instant`: batched blocks emit no per-trigger UI, one hand-text update. `summary`: plus one "xN" pop per batched block. `full`: no batching at all, vanilla animations |
| Skip per-trigger UI | on | Multi-trigger blocks that could **not** be folded (e.g. a non-allowlisted joker) keep running trigger by trigger, but their per-trigger messages and hand-text updates are silenced (one merged update at the end). Applies only to blocks with at least "min triggers" triggers, whatever the game's own animation setting is |

Amulet's "disable scoring animations" is independent: it makes everything instant but still evaluates every trigger. Batchy's folding removes the evaluations as well.

## Is batching working? (per-hand log line)

After every hand, one line goes to the Lovely log (`%APPDATA%\Balatro\Mods\lovely\log`):

```
hand: scored_cards=5 multi_trigger=5 triggers=10 fold_candidates=5 folded=5 (triggers folded=10) ui_suppressed=0 | batching=true presentation=instant min_reps=2 | eval=0.0123s | not folded: none
```

`triggers` = real card triggers in the hand (collected with batching on or off, so the two can be compared). `multi_trigger` = card blocks that triggered more than once, `folded` = how many of them were folded, `not folded` = the reasons the rest were not (for example `not allowlisted: j_ceremonial x2`).

## Bench

Config tab (Mods > Batchy > Config) has buttons for each scenario and the suite; they need a blind with your hand showing and close the menu before playing. Console (DebugPlus) below does the same.

See [BENCHMARK_PLAN.md](BENCHMARK_PLAN.md). Quick start (DebugPlus):

```
batchy_bench list
batchy_bench suite
```

## Install

[INSTALL.md](INSTALL.md)

## Dev

Reference clones live in `sources/` (gitignored): Steamodded, Cryptid, Amulet, vanilla dump, DebugPlus.

```
luajit /abs/path/to/tests/run.lua   # needs an absolute path; exits non-zero on failure
```

(334 tests: fold maths, allowlist key validation against the real game, effect extraction rules, batched-vs-vanilla score_card equivalence on a stub of Steamodded 26.1002.0, config tab and bench state machine.)

Research uploads mirrored in `docs/research/` (catalogue + schema notes).

## Licence

Private personal mod; Balatro and third-party mod assets belong to their owners.
## Trigger counting (nested retriggers)

SMODS puts more entries into the repetition list than there are card triggers: when a joker retriggers a joker (Chad, Loopy, ...) it adds entries flagged `retrigger_flag` that vanilla only *displays*. Batchy counts real triggers as `1 + unflagged entries` (`Batchy.trigger_count`). Counting raw list length made chained retriggers fold too many times (heavy_cryptid_retrigger scored 7.7e178 batched vs 1.8e105 vanilla); that is fixed and covered by tests. A block is only folded when none of its repetition entries does anything but show a message.
