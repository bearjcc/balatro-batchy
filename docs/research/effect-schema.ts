/**
 * balatro_fast: content data and effect schema (draft 1, 8 Dec 2026).
 *
 * Content (jokers, consumables, decks, sleeves, blinds, enhancements, editions, seals,
 * vouchers, tags, stakes) is plain data: a list of abilities, each one
 * "on <trigger>, when <condition>, do <effects>". The scorer reads the effect ops,
 * works out which ones are pure, and folds runs of them instead of executing
 * one trigger at a time. Anything the data cannot express goes through `script`.
 *
 * Patterns kept from Scalarium (src/game/cards.ts, registry.ts, core/prng.ts, core/replay.ts):
 *   - effects are a discriminated union on `op`;
 *   - content lives in a typed registry of plain objects;
 *   - random draws are counter-based per stream: (seed, version, stream, drawIndex);
 *   - a run is (seed, rulesVersion, contentSet) plus an action log, and has a state digest.
 * Differences are listed in effects-catalogue.md, section 6.
 */
import Decimal from 'break_eternity.js';

// ---------------------------------------------------------------------------
// 1. Numbers
// ---------------------------------------------------------------------------

/**
 * Every numeric field is a Num, not only the score. Joker values, hand levels,
 * money, blind size, ante and retrigger counts can all pass 1e308 under Cryptid
 * (value manipulation such as Oil Lamp and Gemini, or Universum on level-up).
 * The engine keeps a float fast path and promotes to Decimal on overflow.
 */
export type Num = number | Decimal;

/** Literal, a card variable, or a small expression over game counters. */
export type Value =
  | Num
  | { var: string } // this card's own variable, e.g. { var: 'xmult' }
  | { count: Counter; per?: Value; base?: Value } // base + per * count
  | { mul: [Value, Value] }
  | { add: [Value, Value] }
  | { random: { min: Num; max: Num; stream: RngStream } }; // Misprint

/** Things a Value can count. Evaluated once per trigger, never per animation frame. */
export type Counter =
  | { of: 'jokers'; filter?: CardFilter }
  | { of: 'cards'; zone: Zone; filter?: CardFilter }
  | { of: 'handsPlayed' | 'handsLeft' | 'discardsLeft' | 'dollars' | 'ante' | 'round' | 'blindSize' }
  | { of: 'handLevel'; hand?: PokerHandId }
  | { of: 'timesPlayed'; hand?: PokerHandId }
  | { of: 'consumablesUsed'; set?: ConsumableSet }
  | { of: 'event'; event: GameEvent; window: 'thisHand' | 'thisRound' | 'thisAnte' | 'run' };

// ---------------------------------------------------------------------------
// 2. Triggers (when an ability is asked) and conditions (whether it fires)
// ---------------------------------------------------------------------------

/**
 * Trigger points, mapped from SMODS contexts. Scoring triggers run inside the
 * batched scorer; the others are ordinary ordered game events.
 */
export type ScoringTrigger =
  | 'beforeScoring' // context.before
  | 'cardScored' // context.individual + cardarea == play (per scored card)
  | 'cardHeld' // context.individual + cardarea == hand (held-in-hand)
  | 'cardRepetition' // context.repetition (asks for retriggers of a playing card)
  | 'jokerRepetition' // context.retrigger_joker_check
  | 'jokerMain' // context.joker_main
  | 'otherJoker' // context.other_joker (Baseball Card style)
  | 'jokerEdition' // edition pre/post joker
  | 'postTrigger' // context.post_trigger
  | 'finalScoringStep' // context.final_scoring_step
  | 'afterScoring' // context.after
  | 'destroyingCard'; // context.destroy_card / destroying_card

export type GameTrigger =
  | 'runStart'
  | 'blindSelected' | 'blindSkipped' | 'bossDefeated' | 'blindDefeated'
  | 'firstHandDrawn' | 'cardsDrawn'
  | 'preDiscard' | 'cardDiscarded'
  | 'endOfRound' | 'cardEndOfRound' | 'cashOut'
  | 'shopEntered' | 'shopReroll' | 'shopExited'
  | 'cardBought' | 'cardSold' | 'selfSold' | 'selfAdded' | 'selfDestroyed'
  | 'boosterOpened' | 'boosterSkipped'
  | 'consumableUsed' | 'tagAdded'
  | 'handLevelled' | 'anteChanged'
  | 'probabilityRolled' | 'probabilityHit' // Oops! All 6s, Non Verisimile
  | 'valueScaled' // SMODS.scale_card hook
  | 'gameOver'; // Mr. Bones

export type Trigger = ScoringTrigger | GameTrigger;

export type GameEvent = Trigger | `op:${ScoreOpKind}`; // e.g. 'op:xmult' counts xmult triggers (Exponentia)

export type Zone = 'deck' | 'hand' | 'played' | 'scoring' | 'discard' | 'jokers' | 'consumables' | 'shop';

export type Suit = 'S' | 'H' | 'C' | 'D' | string;
export type Rank = '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' | '10' | 'J' | 'Q' | 'K' | 'A' | string;
export type PokerHandId = string; // 'pair', 'flush_five', 'cry_bulwark', ... (data-defined)
export type ConsumableSet = 'tarot' | 'planet' | 'spectral' | 'code' | string;
export type Rarity = 'common' | 'uncommon' | 'rare' | 'legendary' | 'epic' | 'exotic' | 'candy' | 'cursed' | string;

export type CardFilter = {
  suit?: Suit | Suit[];
  rank?: Rank | Rank[];
  face?: boolean;
  parity?: 'odd' | 'even';
  enhancement?: string | string[];
  edition?: string | string[];
  seal?: string | string[];
  rarity?: Rarity | Rarity[];
  key?: string | string[];
  not?: CardFilter;
};

export type Cond =
  | { handContains: PokerHandId } // Jolly Joker
  | { handIs: PokerHandId }
  | { card: CardFilter } // the card this trigger is about (other_card)
  | { cardsInHand: CardFilter; atLeast?: number; atMost?: number; all?: boolean }
  | { playedCount: { atLeast?: number; atMost?: number } } // Half Joker
  | { first: 'handOfRound' | 'scoredFace' | 'discardOfRound' } // Dusk-like, Photograph
  | { last: 'handOfRound' }
  | { counterCmp: Counter; op: '<' | '<=' | '==' | '>=' | '>'; value: Value }
  | { position: 'leftmost' | 'rightmost' | { adjacentTo: 'self' } }
  | { chance: { num: Value; den: Value; stream: RngStream } } // see RNG notes
  | { all: Cond[] }
  | { any: Cond[] }
  | { not: Cond };

// ---------------------------------------------------------------------------
// 3. Effects
// ---------------------------------------------------------------------------

/**
 * Score operations. 'arrow' with n=1 is ^, n=2 is ^^ (tetration), n>=3 is a
 * hyper-operator (Amulet's hyper_mult). Cryptid content only uses add, mul and pow;
 * arrow n>=2 exists for parity with Amulet's API and is capped (see catalogue §4).
 */
export type ScoreTarget = 'chips' | 'mult' | 'score' | 'blindSize';
export type ScoreOpKind = 'chips' | 'xchips' | 'echips' | 'mult' | 'xmult' | 'emult' | 'xscore' | 'arrow';

export type ScoreOp =
  | { op: 'add'; to: ScoreTarget; value: Value } // +chips, +mult, +score
  | { op: 'mul'; to: ScoreTarget; value: Value } // Xmult, Xchips, xblindsize
  | { op: 'pow'; to: ScoreTarget; value: Value } // ^mult, ^chips (Cryptid emult/echips)
  | { op: 'arrow'; to: ScoreTarget; arrows: number; value: Value } // ^^, ^^^, {n}
  | { op: 'balance' } // Plasma deck, Sync Catalyst: chips = mult = (chips+mult)/2
  | { op: 'swap' } // swap chips and mult
  | { op: 'cap'; to: 'score'; max: Value } // The Tax
  | { op: 'setMin'; to: ScoreTarget; value: Value }; // floors, e.g. 'mult cannot exceed chips' uses script for now

export type Effect =
  | ScoreOp
  | { op: 'money'; value: Value; timing?: 'now' | 'endOfRound' } // Golden Joker, gold seal, Business Card
  | { op: 'retrigger'; target: RetriggerTarget; times: Value } // Hack, Sock and Buskin, red seal, Chad
  | { op: 'copy'; of: CopyTarget } // Blueprint, Brainstorm, Old Blueprint
  | { op: 'scale'; var: string; by: Value; mode: 'add' | 'mul' | 'pow'; clampMin?: Num } // Ride the Bus, Exponentia
  | { op: 'resetVar'; var: string; to?: Value } // Ride the Bus reset
  | { op: 'manipulateValues'; target: CardSelector; factor: Value; mode: 'mul' | 'randomise' } // Oil Lamp, Gemini, Glitched, Misprint deck
  | { op: 'create'; what: CreateSpec; count?: Value; ifRoom?: boolean }
  | { op: 'destroy'; target: CardSelector }
  | { op: 'modifyCard'; target: CardSelector; set: CardPatch }
  | { op: 'copyCard'; target: CardSelector; into: Zone; count?: Value } // DNA, Cryptid
  | { op: 'levelHand'; hand: PokerHandId | 'played' | 'mostPlayed' | 'all' | 'random'; levels: Value }
  | { op: 'handStats'; hand: PokerHandId | 'played' | 'all'; chips?: ScaleOp; mult?: ScaleOp } // Universum
  | { op: 'resource'; res: Resource; delta: Value; duration: 'round' | 'permanent' | 'whileOwned' } // Juggler, Troubadour
  | { op: 'shop'; change: ShopChange }
  | { op: 'blind'; change: BlindChange }
  | { op: 'ante'; delta: Value } // Analog, Redeo
  | { op: 'rule'; rule: RuleFlag; value?: Value | boolean } // Four Fingers, Shortcut, Pareidolia, Smeared
  | { op: 'probability'; factor: Value } // Oops! All 6s
  | { op: 'preventDeath'; ifScoreAtLeast: Value } // Mr. Bones
  | { op: 'debuff'; target: CardSelector; on: boolean }
  | { op: 'draw'; count: Value; from?: Zone } // Effarcire, Bountiful deck
  | { op: 'chance'; num: Value; den: Value; stream: RngStream; then: Effect[]; else?: Effect[] }
  | { op: 'repeat'; times: Value; do: Effect[] } // explicit loops in data (Energia-style)
  | { op: 'message'; text: string } // presentation only, never affects state
  | { op: 'script'; id: string; purity: Purity; args?: Record<string, unknown> }; // escape hatch

export type ScaleOp = { mode: 'add' | 'mul' | 'pow'; value: Value };

export type RetriggerTarget =
  | { cards: CardFilter | 'all'; zone: 'scoring' | 'held' }
  | { jokers: 'self' | 'leftmost' | 'rightmost' | 'left' | 'right' | 'all' | CardFilter };

export type CopyTarget = 'right' | 'leftmost' | 'left' | { key: string } | { index: number };

export type CardSelector =
  | 'self'
  | 'otherCard'
  | 'right' | 'left' | 'leftmost' | 'rightmost'
  | { zone: Zone; filter?: CardFilter; pick?: 'all' | 'random' | 'selected' | { first: number } };

export type CreateSpec =
  | { set: 'joker'; rarity?: Rarity; key?: string; edition?: string }
  | { set: ConsumableSet; key?: string; edition?: string }
  | { set: 'playingCard'; template?: CardPatch }
  | { set: 'tag'; key?: string | 'blindSkipTag' }
  | { set: 'voucher'; key?: string };

export type CardPatch = {
  suit?: Suit | 'random';
  rank?: Rank | 'random' | { delta: number };
  enhancement?: string | null;
  edition?: string | null;
  seal?: string | null;
  sticker?: { key: string; on: boolean };
  flip?: boolean;
};

export type Resource = 'handSize' | 'hands' | 'discards' | 'jokerSlots' | 'consumableSlots' | 'selectionLimit' | 'interestCap';

export type ShopChange =
  | { kind: 'slots'; of: 'cards' | 'boosters' | 'vouchers'; delta: Value }
  | { kind: 'discount'; percent: Value }
  | { kind: 'rerollCost'; delta: Value }
  | { kind: 'freeRerolls'; count: Value }
  | { kind: 'rarityWeight'; rarity: Rarity; factor: Value }
  | { kind: 'editionRate'; factor: Value }
  | { kind: 'banish'; key: string } // ://DELETE
  | { kind: 'interest'; per: Value; cap?: Value };

export type BlindChange =
  | { kind: 'sizeMul'; factor: Value }
  | { kind: 'disable' } // Chicot, Luchador
  | { kind: 'reward'; delta: Value };

export type RuleFlag =
  | 'fourFingers' | 'shortcut' | 'pareidolia' | 'smeared' | 'splash' // vanilla hand-eval rules
  | 'anyNumberSelectable' // Infinite deck
  | 'jokersLocked' // Conveyor deck
  | 'combinedJokerConsumableSlots' // Nostalgic deck
  | 'noVouchers' | 'showdownAnte' | string;

/** RNG streams follow Scalarium's split: one draw never shifts another system. */
export type RngStream =
  | 'shop' | 'booster' | 'deckShuffle' | 'boss' | 'tag'
  | `card:${string}` // per-card chance stream, indexed by (cardUid, triggerIndex)
  | 'misc';

// ---------------------------------------------------------------------------
// 4. Purity, derived from the ops (overridable for `script`)
// ---------------------------------------------------------------------------

/**
 * pure: depends only on (chips, mult) and frozen values; runs of it fold.
 * closedForm: changes its own state, but N repeats have a formula (linear/geometric scaling).
 * sampled: uses a chance; batchable with counter-based RNG (one hash per trial, or binomial above a threshold).
 * ordered: changes shared state (cards, money read by others, joker list, rules); must run in sequence.
 */
export type Purity = 'pure' | 'closedForm' | 'sampled' | 'ordered';

const RANK: Record<Purity, number> = { pure: 0, closedForm: 1, sampled: 2, ordered: 3 };
const worst = (a: Purity, b: Purity): Purity => (RANK[a] >= RANK[b] ? a : b);

function valuePurity(v: Value): Purity {
  if (typeof v === 'number' || v instanceof Decimal) return 'pure';
  if ('var' in v || 'count' in v) return 'pure'; // read-only at trigger time
  if ('random' in v) return 'sampled';
  if ('mul' in v) return worst(valuePurity(v.mul[0]), valuePurity(v.mul[1]));
  return worst(valuePurity(v.add[0]), valuePurity(v.add[1]));
}

export function purityOf(e: Effect): Purity {
  switch (e.op) {
    case 'add':
    case 'mul':
    case 'pow':
    case 'arrow':
      return e.to === 'blindSize' ? 'ordered' : valuePurity(e.value);
    case 'balance':
    case 'swap':
    case 'cap':
    case 'setMin':
    case 'message':
      return 'pure';
    case 'money':
      return 'closedForm'; // additive; ordered only if something later reads dollars (Bull, Bootstraps) - see batching rule B4
    case 'retrigger':
      return valuePurity(e.times); // a count, not an action
    case 'copy':
      return 'pure'; // resolved to the copied ability at plan time
    case 'scale':
    case 'resetVar':
      return 'closedForm';
    case 'chance':
      return worst('sampled', [...e.then, ...(e.else ?? [])].map(purityOf).reduce(worst, 'pure'));
    case 'repeat':
      return e.do.map(purityOf).reduce(worst, valuePurity(e.times));
    case 'script':
      return e.purity;
    default:
      return 'ordered';
  }
}

// ---------------------------------------------------------------------------
// 5. Content definitions
// ---------------------------------------------------------------------------

export interface Ability {
  on: Trigger;
  when?: Cond;
  do: Effect[];
  /** Cryptid force-trigger (Demicolon, ://MALWARE) runs `do` ignoring `when`. Free in data form. */
  forceTriggerable?: boolean;
}

export interface Vars {
  [name: string]: Num | string | boolean;
}

interface BaseDef {
  key: string; // 'j_joker', 'j_cry_exponentia'
  name: string;
  text: string; // localisation template with #var# slots
  pack: 'vanilla' | 'cryptid' | 'sleeves' | 'qol' | string; // toggled from settings
  atlas?: { sheet: string; x: number; y: number };
  vars?: Vars; // initial ability.extra values; all of them can be manipulated
  abilities: Ability[];
}

export interface JokerDef extends BaseDef {
  kind: 'joker';
  rarity: Rarity;
  cost: number;
  blueprintCompat: boolean;
  eternalCompat?: boolean;
  perishableCompat?: boolean;
  retriggerCompat?: boolean;
}
export interface ConsumableDef extends BaseDef {
  kind: 'consumable';
  set: ConsumableSet;
  cost: number;
  select?: { min: number; max: number; zone: Zone }; // highlighted-card requirements
  hand?: { id: PokerHandId; chips: Num; mult: Num }; // planets
}
export interface DeckDef extends BaseDef { kind: 'deck'; start?: StartSpec }
export interface SleeveDef extends BaseDef {
  kind: 'sleeve';
  start?: StartSpec;
  /** Card Sleeves: 20 deck+sleeve pairs swap in a different effect. */
  whenDeck?: Record<string, { start?: StartSpec; abilities?: Ability[] }>;
}
export interface BlindDef extends BaseDef {
  kind: 'blind';
  boss: boolean;
  showdown?: boolean;
  minAnte?: number;
  sizeMul: Num; // 1, 1.5, 2...
  reward: number;
  debuff?: CardFilter;
}
export interface ModifierDef extends BaseDef { kind: 'enhancement' | 'edition' | 'seal' | 'sticker' }
export interface VoucherDef extends BaseDef { kind: 'voucher'; requires?: string[]; cost: number }
export interface TagDef extends BaseDef { kind: 'tag' }
export interface StakeDef extends BaseDef { kind: 'stake'; applies?: string[] }

export interface StartSpec {
  dollars?: Num;
  hands?: number;
  discards?: number;
  handSize?: number;
  jokerSlots?: number;
  consumableSlots?: number;
  vouchers?: string[];
  jokers?: string[];
  consumables?: string[];
  deck?: { remove?: CardFilter; add?: CardPatch[]; patchAll?: CardPatch };
  rules?: RuleFlag[];
}

export type ContentDef =
  | JokerDef | ConsumableDef | DeckDef | SleeveDef | BlindDef
  | ModifierDef | VoucherDef | TagDef | StakeDef;

// ---------------------------------------------------------------------------
// 6. Score plan, fold rules, and the score log for presentation
// ---------------------------------------------------------------------------

/**
 * The scorer first builds a plan: an ordered list of steps, each a resolved
 * op with a multiplicity `times` (a Num, never a loop counter). Retriggers and
 * copies only change `times` or duplicate a step reference; they never queue
 * events. The plan is then folded and applied.
 */
export interface PlanStep {
  source: string; // card uid
  trigger: ScoringTrigger;
  op: Effect;
  times: Num;
  purity: Purity;
}

/** What presentation gets: one line per folded run, never one per trigger. */
export interface ScoreLogEntry {
  source: string;
  label: string; // '+4 Mult x12', 'X1.5^12 Mult'
  chipsAfter: Num;
  multAfter: Num;
}

export type PresentationMode = 'instant' | 'summary' | 'full'; // default 'instant'

/**
 * Fold rule A: the +/x ops on one target form affine maps f(x) = a*x + b, and
 * the x/^ ops are affine in log space. A block of such ops repeated N times
 * collapses in closed form:
 *   f^N(x) = a^N * x + b * (a^N - 1) / (a - 1)   (a != 1)
 *   f^N(x) = x + N * b                             (a == 1)
 * Folding steps one by one is wrong when an op reads another target
 * (balance, swap), so those end a run.
 */
export interface Affine { a: Decimal; b: Decimal }

const D = (v: Num): Decimal => (v instanceof Decimal ? v : new Decimal(v));

export function affineOf(op: ScoreOp, resolved: Num): Affine | null {
  if (op.op === 'add') return { a: D(1), b: D(resolved) };
  if (op.op === 'mul') return { a: D(resolved), b: D(0) };
  return null;
}

/** g after f: x -> g(f(x)) */
export function compose(f: Affine, g: Affine): Affine {
  return { a: f.a.mul(g.a), b: f.b.mul(g.a).add(g.b) };
}

export function affinePow(f: Affine, n: Num): Affine {
  const N = D(n);
  if (N.eq(0)) return { a: D(1), b: D(0) };
  if (f.a.eq(1)) return { a: D(1), b: f.b.mul(N) };
  const aN = f.a.pow(N);
  return { a: aN, b: f.b.mul(aN.sub(1)).div(f.a.sub(1)) };
}

export function applyAffine(f: Affine, x: Num): Decimal {
  return f.a.mul(D(x)).add(f.b);
}

/** ^p repeated N times is ^(p^N); x^p then ^q is ^(p*q). */
export function powRun(x: Num, p: Num, n: Num): Decimal {
  return D(x).pow(D(p).pow(D(n)));
}

/** Scaling a variable by +k on each of N triggers, where trigger i reads the value after its own gain. */
export function linearScaleSum(start: Num, k: Num, n: Num): { final: Decimal; sumOfReads: Decimal } {
  const s = D(start), K = D(k), N = D(n);
  // reads are s+k, s+2k, ..., s+Nk
  return { final: s.add(K.mul(N)), sumOfReads: s.mul(N).add(K.mul(N).mul(N.add(1)).div(2)) };
}

/** Guards for the planner. Exceeding a guard switches to counted multiplicities, never errors. */
export interface PlanGuards {
  maxCopyDepth: number; // Blueprint chains: vanilla stops at #jokers; we resolve statically with cycle detection
  maxJokerRetriggerDepth: number; // retriggers of retrigger-givers (Chad -> Canvas)
  maxExpandedSteps: number; // above this, multiplicities stay symbolic (times = Num)
  maxSequentialIterations: number; // ordered blocks that must loop; beyond this, use the saturation rule
}

export const DEFAULT_GUARDS: PlanGuards = {
  maxCopyDepth: 32,
  maxJokerRetriggerDepth: 8,
  maxExpandedSteps: 100_000,
  maxSequentialIterations: 1_000_000,
};

// ---------------------------------------------------------------------------
// 7. Examples (vanilla, Cryptid, Card Sleeves) - these also typecheck the schema
// ---------------------------------------------------------------------------

export const EXAMPLES: ContentDef[] = [
  {
    kind: 'joker', key: 'j_jolly', name: 'Jolly Joker', pack: 'vanilla', rarity: 'common', cost: 3,
    blueprintCompat: true, text: '+#mult# Mult if played hand contains a Pair', vars: { mult: 8 },
    abilities: [{ on: 'jokerMain', when: { handContains: 'pair' }, do: [{ op: 'add', to: 'mult', value: { var: 'mult' } }] }],
  },
  {
    kind: 'joker', key: 'j_hack', name: 'Hack', pack: 'vanilla', rarity: 'uncommon', cost: 6, blueprintCompat: true,
    text: 'Retrigger each played 2, 3, 4, or 5',
    abilities: [{ on: 'cardRepetition', when: { card: { rank: ['2', '3', '4', '5'] } },
      do: [{ op: 'retrigger', target: { cards: 'all', zone: 'scoring' }, times: 1 }] }],
  },
  {
    kind: 'joker', key: 'j_blueprint', name: 'Blueprint', pack: 'vanilla', rarity: 'rare', cost: 10, blueprintCompat: true,
    text: 'Copies ability of Joker to the right',
    abilities: [{ on: 'jokerMain', do: [{ op: 'copy', of: 'right' }] }], // the planner expands copy for every trigger
  },
  {
    kind: 'joker', key: 'j_ride_the_bus', name: 'Ride the Bus', pack: 'vanilla', rarity: 'common', cost: 6,
    blueprintCompat: true, text: '+#gain# Mult per consecutive hand without a scoring face card', vars: { mult: 0, gain: 1 },
    abilities: [
      { on: 'beforeScoring', when: { not: { cardsInHand: { face: true } } }, do: [{ op: 'scale', var: 'mult', by: { var: 'gain' }, mode: 'add' }] },
      { on: 'beforeScoring', when: { cardsInHand: { face: true } }, do: [{ op: 'resetVar', var: 'mult', to: 0 }] },
      { on: 'jokerMain', do: [{ op: 'add', to: 'mult', value: { var: 'mult' } }] },
    ],
  },
  {
    kind: 'joker', key: 'j_cry_exponentia', name: 'Exponentia', pack: 'cryptid', rarity: 'exotic', cost: 50,
    blueprintCompat: true, text: 'Gains ^#gain# Mult when XMult is triggered (Currently ^#emult#)', vars: { emult: 1, gain: 0.03 },
    abilities: [
      // closed form: the planner counts op:xmult events before this joker's jokerMain step
      { on: 'jokerMain', do: [
        { op: 'scale', var: 'emult', by: { count: { of: 'event', event: 'op:xmult', window: 'thisHand' }, per: { var: 'gain' } }, mode: 'add' },
        { op: 'pow', to: 'mult', value: { var: 'emult' } },
      ] },
    ],
  },
  {
    kind: 'joker', key: 'j_cry_oil_lamp', name: 'Oil Lamp', pack: 'cryptid', rarity: 'epic', cost: 10,
    blueprintCompat: true, text: 'Increase values of Joker to the right by X#factor# at end of round', vars: { factor: 1.2 },
    abilities: [{ on: 'endOfRound', do: [{ op: 'manipulateValues', target: 'right', factor: { var: 'factor' }, mode: 'mul' }] }],
  },
  {
    kind: 'sleeve', key: 'sleeve_casl_red', name: 'Red Sleeve', pack: 'sleeves', text: '+1 discard every round',
    start: { discards: 1 }, abilities: [],
    whenDeck: { b_red: { start: { discards: 0 }, abilities: [{ on: 'runStart', do: [{ op: 'resource', res: 'discards', delta: 1, duration: 'permanent' }] }] } },
  },
  {
    kind: 'blind', key: 'bl_cry_tax', name: 'The Tax', pack: 'cryptid', boss: true, sizeMul: 2, reward: 5,
    text: 'Score per hand capped at 0.4X blind requirements',
    abilities: [{ on: 'finalScoringStep', do: [{ op: 'cap', to: 'score', max: { count: { of: 'blindSize' }, per: 0.4 } }] }],
  },
  {
    kind: 'consumable', key: 'c_cry_revert', name: '://REVERT', pack: 'cryptid', set: 'code', cost: 4,
    text: 'Set game state to start of this Ante',
    abilities: [{ on: 'consumableUsed', do: [{ op: 'script', id: 'cry.revert', purity: 'ordered' }] }],
  },
];
