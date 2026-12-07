# balatro_fast: effect catalogue and schema notes

Draft 1, 8 Dec 2026 (NZDT). Built from public sources only; Bear's copy of Balatro is not on minttop yet. The schema is in `effect-schema.ts` beside this file, and `effect-schema.check.ts` tests its fold maths against step-by-step evaluation (12/12 pass).

## 1. Sources

Shallow clones in `/workspace/balatro-fast-research/sources/`:

| Repo | Folder | Commit | Commit date | Version |
| --- | --- | --- | --- | --- |
| github.com/Steamodded/smods | `smods` | `9d41e5ec0de2` | 2026-12-05 | current main |
| github.com/SpectralPack/Cryptid | `Cryptid` | `cdb0ddc9b489` | 2026-10-08 | 0.5.17c (needs Amulet ≥2.7, Steamodded ≥26.829.0) |
| github.com/frostice482/amulet | `amulet` | `9c952a253090` | 2026-10-25 | 3.6.2 |
| github.com/SpectralPack/Talisman (archived) | `Talisman` | `6bfa4b915a44` | 2026-05-14 | last release |
| github.com/larswijn/CardSleeves | `CardSleeves` | `f655dfc5687c` | 2026-08-24 | 1.9.4 |
| github.com/balatro-src/balatro-src-reverse-engineering | `vanilla-ref` | `3a42f6133a0e` | - | vanilla Lua dump, reference only |

Helper outputs: `classify_cryptid.py` → `cryptid_items.json` (one row per Cryptid item with its feature flags and contexts), and `bench-break-eternity.mjs` (number-range and speed checks).

## 2. Where the time goes today (confirmed in source)

- `SMODS.score_card` (smods `src/utils.lua`) handles each scored card with a `reps` list. For every repetition it calls `eval_card`, then `SMODS.calculate_card_areas('jokers', …)` with `context.individual`, then `trigger_effects`. So the work is **scored cards × repetitions × jokers**.
- `SMODS.calculate_repetitions` calls `eval_card` on every joker to collect retriggers. With `post_trigger` turned on, every inserted repetition can run another full `SMODS.calculate_context` sweep.
- With `retrigger_joker` turned on, `SMODS.calculate_retriggers` runs after **every joker trigger**: it calls `eval_card` with `retrigger_joker_check` on every joker and every individual area. That makes each joker trigger cost O(jokers), and retriggered jokers repeat it.
- `SMODS.scale_card` (the scaling helper Cryptid uses) runs a full `SMODS.calculate_context` sweep **every time a value scales**, so other jokers can react to the scaling. A scaling joker hit by N retriggers costs N full sweeps.
- Every applied effect queues UI work: `card_eval_status_text`, `juice_up`, and `G.E_MANAGER:add_event`.
- Cryptid adds a `forcetrigger` branch to 169 jokers. `lib/forcetrigger.lua` is about 1,300 lines that re-describe vanilla joker effects by hand, because vanilla effects are code, not data.
- Amulet's fix (`talisman/coroutine.lua`, `noanims.lua`) counts `calculate_joker` calls and yields every 250 calls or 0.03 s. Its no-animations mode skips juice, status text and money animations. It forces garbage collection once Lua memory passes 1 GB. **Per-trigger cost is unchanged; Amulet only spreads it over frames.**

**Conclusion:** cost comes from the number of evaluations, the sweeps across contexts, and the queued events. Arithmetic is a small share. balatro_fast should never execute or display one repetition at a time.

## 3. Effect taxonomy

Purity classes, as used in the schema:

- **P (pure):** depends only on the current (chips, mult) and values frozen when the hand starts. A run of these folds into one op.
- **C (closed-form):** changes its own state, but N repeats have a formula (linear or geometric scaling, money adds).
- **S (sampled):** uses a chance roll. It can be batched with a counter-based RNG.
- **O (ordered):** changes shared state other effects read (cards, joker list, rules, blind, shop), so it must run in sequence. This is usually fine because most of these fire outside scoring.

Cryptid counts come from heuristic regex flags over the 226 non-test joker definitions (`cryptid_items.json`). One card can have several kinds, so the columns don't sum to 226. Read them as rough sizes, not exact figures.

| # | Kind | Examples (vanilla / Cryptid) | Fires in (SMODS context → schema trigger) | Purity | Cryptid jokers (≈) |
| --- | --- | --- | --- | --- | --- |
| 1 | +Chips | Banner, Bonus card, foil / Crustulum | `joker_main`, `individual` → `jokerMain`, `cardScored`, `cardHeld` | P | 28 |
| 2 | +Mult | Jolly Joker, Mult card / Exoplanet, Jolly edition | same | P | 40 |
| 3 | ×Mult, ×Chips | Cavendish, glass card, polychrome / Spy, Mosaic edition (×Chips) | same | P | 50 ×Mult, 8 ×Chips |
| 4 | ^Mult, ^Chips (`emult`, `echips`) | Exponentia, Primus, Astral edition, Abstract card, Critical deck | `joker_main`, `individual`, `final_scoring_step` | P (value can be C) | 13 jokers, 18 items in all |
| 5 | Hyper ops (^^, ^^^, {n}) | Amulet API only: `ee_mult`, `eee_mult`, `hyper_mult`, and the matching chips keys | - | P | **0 in Cryptid content** (only read in the `cry_possessed` inversion code) |
| 6 | Score-level ops | `xscore`, `+score`, The Tax (cap), Plasma deck and Sync Catalyst (`balance`), `swap` | `final_scoring_step`, `after` | P; ends a fold run | ~3 |
| 7 | Money | Golden Joker, gold seal, Business Card, To the Moon / Tenebris, Number Blocks | `individual`, `end_of_round`, `cash_out` | C (O if a later effect reads dollars: Bull, Bootstraps) | 22 |
| 8 | Card retriggers | Hack, Sock and Buskin, Dusk, red seal / Iterum, M Stack, Echo card | `repetition` → `cardRepetition` | P (it's a count) | 16 |
| 9 | Joker retriggers | - / Chad, Canvas, Loopy, Boredom | `retrigger_joker_check` → `jokerRepetition` | P (count); guard depth | 8 |
| 10 | Copy effects | Blueprint, Brainstorm / Old Blueprint, Speculo, Gemini-adjacent | `blueprint` recursion → `copy` | P after expansion; guard cycles | 10 |
| 11 | Self-scaling | Ride the Bus, Green Joker, Constellation, Hologram / Exponentia, Primus, Duplicare, Jimball, Python | `before`, `individual`, `using_consumeable`, `end_of_round`, scale-card hook | C (linear: `final = s + N·k`; geometric: `s·k^N`) | 62 flags, 26 jokers are only this |
| 12 | Event-counting scaling | Lucky Cat, Glass Joker / Exponentia (gains when ×Mult triggers), Non Verisimile (gains on probability hits) | `post_trigger`, `probability` hooks | C if counted before the reader in the plan, else O | ~10 |
| 13 | Value manipulation | - / Oil Lamp, Gemini, Glitched edition, Oversaturated edition, Misprint deck | `end_of_round`, edition apply | O (out of scoring) | 4 jokers + editions/decks |
| 14 | Probability | Bloodstone, Lucky card, 8 Ball, Space Joker, Oops! All 6s / Googol Play, Boredom, Echo card | any; `mod_probability`, `pseudorandom_result` | S | 22 |
| 15 | Card creation | DNA, Cartomancer, Riff-raff / Reverse Card, Tredecim, Energia (tags) | `before`, `setting_blind`, `end_of_round` | O | 36 |
| 16 | Destruction | Ceremonial Dagger, Madness, Trading Card / Monkey Dagger, Gateway, Cut | `setting_blind`, `destroy_card`, `end_of_round` | O | 39 |
| 17 | Playing-card modification | Vampire, Midas Mask, Hiker / Light card, ://CLASS, ://VARIABLE | `before`, `individual` | O (P if it only changes chip values, like Hiker) | 21 |
| 18 | Hand levels and stats | Space Joker, planets, Burnt Joker / Universum (×Mult and ×Chips on level-up), White Hole, ://EXPLOIT | `before`, `using_consumeable`, level-up hook | O | 1 joker, 16 consumables |
| 19 | Resources | Juggler, Drunkard, Troubadour, Merry Andy / Spy (+joker slot), Tenebris | owned / `setting_blind` | O (static modifiers) | 13 |
| 20 | Shop and economy | Chaos the Clown, Flash Card, vouchers / Starfruit (loses ^Mult per reroll), Multistock, ://DELETE | `reroll_shop`, `buying_card`, shop creation | O | 25 jokers, all 31 vouchers |
| 21 | Blind modifiers | Chicot, Luchador, boss blinds / The Clock, Lavender Loop (real time), The Joke, Obsidian Orb | `setting_blind`, `debuff_card`, `press_play` | O | 12 jokers; 32 blinds |
| 22 | Rule changes | Four Fingers, Shortcut, Pareidolia, Smeared / Infinite deck (any selection), Conveyor deck, Nostalgic deck (shared slots) | passive | O (read at hand-eval time) | 23 |
| 23 | Debuffs | boss blinds, Matador / The Box, The Pin, Possessed, cursed jokers | `debuff_card`, passive | O | 35 |
| 24 | Ante | - / Analog (+ante), Redeo (−ante), Asteroglyph | `modify_ante` | O | 1 |
| 25 | Death prevention | Mr. Bones | `game_over` | O | rare |
| 26 | Force-trigger | - / Demicolon, ://MALWARE: trigger a card's effect regardless of its condition | `forcetrigger` | Same as the card's own effects (`forceTriggerable`) | 169 cards implement it |
| 27 | Code-card oddities | ://REVERT, ://RUN, ://CRASH, ://DECLARE, ://MERGE, POINTER://, Double-Sided edition | consumable use | O / script | 34 Code cards |

Cryptid totals from the clone (`object_type` count): 230 jokers (226 outside `test.lua`), 72 consumables (34 Code, 17 Spectral, 15 Planet, 5 Tarot, 1 Unique), 23 decks, 32 blinds, 31 vouchers, 31 tags, 24 stakes, 10 editions, 3 enhancements, 2 seals and 7 stickers.

Per-joker purity heuristic (one class per joker, worst of its flags): **61 pure**, **26 closed-form scaling only**, **4 sampled**, **123 ordered somewhere**, and 12 unclassified (passive or odd). Most "ordered" flags fire outside scoring: create on blind select, destroy at end of round, shop effects. Their scoring contributions are still pure, which is why the schema tags purity **per effect**, not per card.

Vanilla reference (`vanilla-ref/game.lua`): 150 jokers, 22 Tarot, 12 Planet, 18 Spectral, 32 vouchers, 15 decks, 30 blinds (28 boss + Small and Big), 8 enhancements, 4 editions, 4 seals, 24 tags and 8 stakes. Card Sleeves: 15 sleeves (+ "none"). 20 deck+sleeve pairings swap in an alternate effect, modelled as `SleeveDef.whenDeck`.

## 4. Big numbers

**What pushes past 1e308:**

- ×Mult chains: X1.5 retriggered ~1,750 times reaches 1e308. Cryptid retrigger counts (M Stack, Loopy, Canvas, Iterum) get there quickly.
- ^Mult and ^Chips from Exponentia, Primus, Astral and Critical deck, especially when the exponent itself scales.
- Hand levels and hand stats: Universum multiplies hand chips and mult on every level-up, so they grow exponentially.
- Joker values: Oil Lamp and Gemini multiply another joker's numbers each round, so a joker's ×Mult becomes a Big.
- Blind size at high ante: vanilla hits naneinf around ante 39. Amulet's BigAnte makes the ante a Big.
- Money and retrigger counts in Cryptid's endless runs.

The last three are why Talisman broke so many mods: comparisons all over the code base met table numbers. In balatro_fast **every numeric field is a `Num`** (float fast path, promoted to `Decimal`), and conditions compare through one helper.

**Cryptid's ^ and hyper ops:** Cryptid content uses only `emult`/`echips` (^). Amulet registers ^, ^^, ^^^ and `hyper` ({n} arrows, any n) for chips, mult and score through `OmegaNum:arrow(n, a)`. Values can still climb into tetration territory because ^ repeats: (m^a)^b… = m^(a·b·…), and the scaling exponents compound. In practice, Cryptid runs end at about e-towers of height 2 to 4.

**What break_eternity.js 2.2.2 covers** (tested in `bench-break-eternity.mjs`):

- Addition, multiplication, powers, `tetrate` (10^^1e6 is fine; the limit is around 10^^9e15), `slog`, `iteratedexp` and `layeradd`.
- `pentate` works only for tiny heights: 10^^^2 is OK, 10^^^3 = Infinity.
- **No general `arrow(n)` for n ≥ 3.** OmegaNum (Amulet) has it.

Speed check: 1e6 sequential `mul`s take 433 ms, and drift in the 6th significant digit. The closed form `x.pow(1e6)` is instant and exact to float precision. 1e12 folded retriggers took 1 ms in `effect-schema.check.ts`.

**Verdict:** break_eternity.js is enough for vanilla + Cryptid + Amulet-class play, as long as the scorer folds runs. Keep `arrow` in the schema for parity. Implement n=1 and 2 exactly. For n ≥ 3, saturate: treat it as "beyond tetration", clamp to `Decimal.dInf`, and show a notation. Only write an OmegaNum-style type if a real content pack needs ^^^ arithmetic that stays finite. Keep `Num` behind one module, as Scalarium's `decimal.ts` does, so the number type can be swapped later.

## 5. Schema shape (`effect-schema.ts`)

- **Num / Value:** a number or Decimal; a card variable `{var}`; a counter expression `{count, per, base}`; `{mul}`/`{add}`; or `{random}`.
- **Triggers:** 12 scoring triggers mapped from SMODS contexts (`beforeScoring`, `cardScored`, `cardHeld`, `cardRepetition`, `jokerRepetition`, `jokerMain`, `otherJoker`, `jokerEdition`, `postTrigger`, `finalScoringStep`, `afterScoring`, `destroyingCard`), plus about 30 game triggers (blind, shop, round, sell/buy, consumable, level-up, probability, scale, game over).
- **Conditions (`Cond`):** a union covering hand contains / is, card filters (suit, rank, face, parity, enhancement, edition, seal, rarity), counts in hand, played count, first/last, counter comparisons, position, chance, and `all`/`any`/`not`.
- **Effects:** a discriminated union on `op`, about 30 ops:
  - Score ops: `add`, `mul`, `pow`, `arrow`, `balance`, `swap`, `cap`, `setMin` on chips, mult, score or blind size.
  - `money`, `retrigger`, `copy`, `scale`, `resetVar`, `manipulateValues`.
  - `create`, `destroy`, `modifyCard`, `copyCard`, `levelHand`, `handStats`.
  - `resource`, `shop`, `blind`, `ante`, `rule`, `probability`, `preventDeath`, `debuff`, `draw`.
  - `chance`, `repeat`, `message`, and `script` (the escape hatch, which declares its own purity).
- **Purity:** `purityOf(effect)` derives P, C, S or O from the op and its values. Only `script` is hand-tagged.
- **Content:** `Ability = { on, when?, do[], forceTriggerable? }`. Definitions are `JokerDef`, `ConsumableDef`, `DeckDef`, `SleeveDef` (with `whenDeck` overrides), `BlindDef`, `ModifierDef` (enhancement, edition, seal, sticker), `VoucherDef`, `TagDef` and `StakeDef`. Each has a `pack` field, so vanilla, Cryptid, Sleeves and QoL can be switched in settings.
- **Scoring plan:** `PlanStep { source, trigger, op, times: Num, purity }`. `ScoreLogEntry` is one line per folded run. `PresentationMode = 'instant' | 'summary' | 'full'`, default `instant`.
- **Fold maths:** `affineOf`, `compose`, `affinePow`, `applyAffine`, `powRun`, `linearScaleSum`. Defaults: `DEFAULT_GUARDS` = copy depth 32, joker-retrigger depth 8, 100k expanded steps, 1e6 sequential iterations.
- **Examples (they typecheck):** Jolly Joker, Hack, Blueprint, Ride the Bus, Exponentia, Oil Lamp, Red Sleeve (with a Red-deck override), The Tax, ://REVERT (script).

### Batching rules

- **B1. Plan, then apply.** Walk the triggers once and build the plan. Retriggers multiply a step's `times` (a Num). Copies are expanded statically into the copied ability. Nothing is queued per trigger.
- **B2. Run-length merge.** Consecutive identical pure ops on the same target merge:
  - N×(+m) → +N·m
  - N×(×m) → ×m^N
  - N×(^p) → ^(p^N)
  - adjacent ×a then ×b → ×ab
  - ^a then ^b → ^ab
- **B3. Affine folding.** Any run of +/× on one target is an affine map. A repeated block (for example "+4 Mult then ×1.5", retriggered N times) folds with `affinePow` in O(log N) Decimal ops. Runs of ×/^ are affine in log space and fold the same way. `balance` and `swap` end a run.
- **B4. Closed-form state.** Linear scaling over N triggers uses `final = s + N·k`, and the sum of reads is `N·s + k·N(N+1)/2`. Geometric scaling uses `s·k^N`.
  - Event-counting scalers (Exponentia) take a count from the plan. This is valid when all counted events in that phase come before the reader; otherwise that segment runs sequentially. That is still cheap, because there are no events.
  - Money is folded as a sum unless a later step in the same plan reads dollars.
- **B5. Saturation.** Once |value| / |b| > 1e17, adding b no longer changes the mantissa (break_eternity keeps about 16 significant digits). Drop the + terms so a mixed block becomes log-affine and folds. This stops big ordered loops from iterating for nothing.
- **B6. Sampled effects.** Chance draws use Scalarium-style counter-based RNG: `streamUint(seed, stream, cardUid ⊕ triggerIndex)`. Every draw is addressable without stepping a generator.
  - Below a threshold (say 10k trials), run one hash per trial. That costs no events and preserves seeds exactly.
  - Above it, draw Binomial(N, p) from one hash. This is a documented fidelity trade-off, and settings can turn it off.
- **B7. Guards.**
  - Copy chains are resolved with cycle detection; a self-loop resolves to nothing, as in vanilla.
  - Joker-retrigger depth is capped (Chad → Canvas → …). Beyond the cap, counts stay symbolic instead of erroring.
  - If the expanded step count passes `maxExpandedSteps`, the planner switches to symbolic multiplicities.
- **B8. Presentation is separate.** `instant` (the default) applies the final state in one frame. `summary` shows one capped line per folded run ("Hack ×12 → +48 Mult"). `full` animates, with a time budget and skip-to-end. Animation never blocks input or touches state (Agency's cinematic rule).

## 6. Scalarium patterns reused, and differences

**Reused:**

- The discriminated-union `CardEffect` with an `op` tag (`cards.ts`) and the registry of plain objects (`registry.ts`).
- Decorrelated, counter-based RNG streams, `RULES_VERSION`, and seed-text hashing (`core/prng.ts`).
- `(seed, version, unlockedSet) + action log` replay with `stateDigest` (`core/replay.ts`).
- A headless bot ladder and marginal tier lists (`core/sim.ts`, `marginal.ts`) as the base for balance analysis.
- break_eternity via one `decimal.ts` module with closed-form helpers (`applyRate`, `towerExp`).
- Bots scoring in log10 space.

**Different in balatro_fast:**

- Scalarium effects are verbs with no conditions or triggers (the board decides when they run). Balatro needs `Ability { on, when, do }`.
- Scalarium resolves Body by Body with a fixed formula. balatro_fast needs a general plan/fold layer because retriggers and copies are content-driven.
- Purity tagging and the per-effect `script` escape hatch are new.
- Numbers everywhere are `Num`. Scalarium only uses Decimal for Energy.
- Content packs need toggles (`pack`), and sleeves need per-deck overrides.
- Card Sleeves and Cryptid content are mod-style additions, so the registry must accept packs registered after vanilla and still resolve keys deterministically (sort by pack priority, then key).

## 7. Effects that need the scripting escape hatch

Use `{ op: 'script', id, purity }`: a named TypeScript function registered by a pack, which gets a narrow API (state read, a typed mutation set, its own RNG stream).

- **Run-state surgery:** ://REVERT (snapshot restore to the start of the ante; easy with immutable run state and replay), ://CRASH (a deliberate game-breaker; stub it out), ://RUN (a shop during a blind: a state-machine change).
- **New hand types and evaluation hooks:** ://DECLARE (player-built poker hands), ://EXPLOIT (next hand counts as a chosen hand), Cryptid's Ascension Power, quantum enhancements (a card counting as several enhancements).
- **Card identity changes:** Double-Sided edition (flip to another card; merge), ://MERGE (consumable into playing card), POINTER:// (pick any card: needs a UI chooser), Gateway/Analog-style wipe-and-create can be data but are listed here for their UI.
- **Self-rewriting content:** RNJoker (rerolls its own abilities each ante; could become data if it picks from an ability pool), ERROR joker, Misprint/Glitched randomisation of every numeric var (data `manipulateValues: randomise` once all values are data, otherwise script).
- **Real-time blinds:** The Clock and Lavender Loop scale with seconds spent. They need an engine time source recorded in the action log, or a turn-based reinterpretation, for replay.
- **Meta and profile writes:** Sapphire Stamp (unlocks the "None" hand on the profile), achievements, Deck of Equilibrium / Ace Aequilibrium (collection-order pools), Conveyor deck (moves jokers on its own).
- **Composite bosses:** Obsidian Orb (all defeated bosses at once, composable as data if blinds are pure data), Vermillion Virus.
- **Mixed-target score rules:** Lemon Trophy ("mult cannot exceed chips"); `setMin`/`cap` cover most of it, but the rest needs script.

## 8. Decisions to make early that keep the deck-builder-builder possible

1. All content is data with a versioned schema. Code exists only as named `script` functions with declared purity. Never inline code in definitions.
2. Derive purity from ops; only allow hand tags on scripts. The scorer, the force-trigger mechanic and the balance tools all depend on it.
3. Every numeric field is `Num`. All value manipulation goes through one generic path.
4. The rules core is headless and deterministic: counter-based RNG streams, the action log, and a state digest. Real-time effects are recorded inputs.
5. Packs register in a fixed priority order, so hot-reloading a pack is just re-registering it and replaying the log.
6. Presentation only consumes `ScoreLogEntry` and state diffs, so the editor can preview a card without the renderer.
7. Keep the headless simulator (Scalarium's `sim.ts` pattern) running from the MVP onward, so bulk runs, score curves and broken-combo detection come for free later.
