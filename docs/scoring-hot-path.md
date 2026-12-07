# Scoring hot path (verified against vanilla dump)

Source: `balatro-src-reverse-engineering/functions/state_events.lua` and `common_events.lua` (matches Balatro **1.0.1o-FULL** structure; re-check line numbers after game updates).

## Where time goes (vanilla `evaluate_play`)

| Region | Lines (approx.) | Behaviour |
| --- | --- | --- |
| `evaluate_play` entry | 571 | Hand resolution, blind debuff gate |
| Scored-card `reps` loop | 685–778 | Per repetition: `eval_card`, every joker `calculate_joker{individual=true}`, then each effect |
| Held-in-hand `reps` loop | 784–872 | Same pattern for `G.hand` (steel, h_mult, held retriggers) |
| Joker main pass | 877–922 | Edition + `joker_main` + other-joker triggers |

Per repetition (685+): `eval_card` at 692; joker individual at 693–699; chips/mult/dollars/x_mult/edition at 702–776 each pairing **state update** with **UI events**.

## UI queue cost (confirmed)

`update_hand_text` (`common_events.lua` **495**): enqueues `Event` with `trigger = 'before'`, `blockable = not config.immediate`, **`delay = config.delay or 0.8`**. Scoring calls often pass `{delay = 0}` but the event is still queued and processed in the event manager.

`card_eval_status_text` (**779**+): base **`delay = 0.65`** (chips **0.6**), then **`delay = delay * 1.25`** (**878**) before enqueue. Default mult path is about **0.81 s** per pop. Event uses `trigger = 'before'` (**898–900**).

`EventManager:update` (`engine/event.lua` **171–193**): advances on **`queue_dt = 1/60`**; completed events removed with **`table.remove(v, i)`**, so long queues cost more per frame.

**Implication:** lag is often **events x delay**, not arithmetic. Skipping or batching UI (`SMODS.no_resolve`, Amulet no-anims, BalatroFast instant presentation) is a separate win from retrigger batching.

## BalatroFast vs vanilla path

Bear's inventory: **Lovely 0.10** present; **Steamodded / Cryptid / Amulet not in Mods yet** (only BMM-Compat). BalatroFast **requires Steamodded**; it wraps **`SMODS.score_card`** (`smods/src/utils.lua`), not the vanilla loop above directly. With Steamodded, played-card scoring still flows through `score_card` -> `trigger_effects` -> `calculate_individual_effect`, which enqueue similar UI unless suppressed.

Install order for target workload: **Steamodded** -> **Amulet** -> **Cryptid** -> **BalatroFast** (+ optional **DebugPlus** for bench console).