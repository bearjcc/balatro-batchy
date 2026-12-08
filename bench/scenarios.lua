-- Named reproducible bench scenarios. Seed is written to G.GAME.pseudorandom.seed when applied.
-- Card specs: rank is the P_CARDS key part (2-9,T,J,Q,K,A), suit is S/H/C/D.
return {
    light_pair_jolly = {
        label = "light_pair_jolly",
        seed = "BATCHY1LIGHT",
        description = "Pair hand, Jolly Joker, foil 2s, no mod retriggers.",
        needs_cryptid = false,
        jokers = { "j_jolly" },
        hand = {
            { rank = "2", suit = "S", enhancement = "m_bonus", edition = "e_foil" },
            { rank = "2", suit = "H" },
            { rank = "7", suit = "C" },
            { rank = "4", suit = "D" },
            { rank = "9", suit = "S" },
        },
        played_indices = { 1, 2 },
    },
    medium_hack_red = {
        label = "medium_hack_red",
        seed = "BATCHY2MED",
        description = "Hack + red seals on 2-5 line; vanilla retrigger stack.",
        needs_cryptid = false,
        jokers = { "j_hack", "j_jolly" },
        hand = {
            { rank = "2", suit = "S", seal = "Red" },
            { rank = "3", suit = "S", seal = "Red" },
            { rank = "4", suit = "S", seal = "Red" },
            { rank = "5", suit = "S", seal = "Red" },
            { rank = "A", suit = "H" },
        },
        played_indices = { 1, 2, 3, 4 },
    },
    heavy_cryptid_retrigger = {
        label = "heavy_cryptid_retrigger",
        seed = "BATCHY3HEAVY",
        description = "M Stack (cap 40) retriggered by Chad (cap 25), Iterum (cap 40): ~1080 triggers per polychrome glass card, ~5400 per hand.",
        needs_cryptid = true,
        -- order matters: Chad only retriggers the leftmost joker (M Stack)
        jokers = { "j_cry_mstack", "j_cry_chad", "j_cry_iterum", "j_cavendish" },
        hand = {
            { rank = "2", suit = "S", enhancement = "m_glass", edition = "e_polychrome", seal = "Red" },
            { rank = "2", suit = "H", enhancement = "m_glass", edition = "e_polychrome", seal = "Red" },
            { rank = "2", suit = "C", enhancement = "m_glass", edition = "e_polychrome" },
            { rank = "5", suit = "D", enhancement = "m_mult" },
            { rank = "5", suit = "S", enhancement = "m_mult" },
        },
        played_indices = { 1, 2, 3, 4, 5 },
        joker_vars = {
            j_cry_mstack = { extra = { retriggers = 40 } },  -- immutable.max_retriggers = 40
            j_cry_chad = { extra = { retriggers = 25 } },    -- immutable.max_retriggers = 25
            j_cry_iterum = { extra = { repetitions = 40 } }, -- immutable.max_repetitions = 40
        },
    },
    pathological_canvas_chain = {
        label = "pathological_canvas_chain",
        seed = "BATCHY4PATH",
        description = "Canvas + Blueprint + Brainstorm + many pure xmult jokers (stress copy/retrigger guards).",
        needs_cryptid = true,
        jokers = { "j_cry_canvas", "j_blueprint", "j_brainstorm", "j_cavendish", "j_stencil", "j_abstract" },
        hand = {
            { rank = "A", suit = "S", edition = "e_polychrome" },
            { rank = "A", suit = "H", edition = "e_polychrome" },
            { rank = "A", suit = "C", edition = "e_polychrome" },
            { rank = "A", suit = "D", edition = "e_polychrome" },
            { rank = "K", suit = "S" },
        },
        played_indices = { 1, 2, 3, 4, 5 },
    },
    scaled_loopy = {
        label = "scaled_loopy",
        seed = "BATCHY5LOOPY",
        description = "Loopy at its cap (40) retriggers every other joker 40x: M Stack and Iterum cards repeat, and each trigger replays 5 adders + Iterum's xmult 41x. ~1400 triggers x ~250 effects.",
        needs_cryptid = true,
        jokers = { "j_cry_mstack", "j_cry_loopy", "j_greedy_joker", "j_smiley", "j_scholar", "j_fibonacci", "j_even_steven", "j_cry_iterum" },
        hand = {
            { rank = "A", suit = "D", seal = "Red" },
            { rank = "K", suit = "D", seal = "Red", edition = "e_polychrome" },
            { rank = "Q", suit = "D" },
            { rank = "J", suit = "D" },
            { rank = "8", suit = "D" },
        },
        played_indices = { 1, 2, 3, 4, 5 },
        joker_vars = {
            j_cry_loopy = { extra = { retrigger = 40 } },    -- immutable.limit = 40
            j_cry_mstack = { extra = { retriggers = 5 } },
            j_cry_iterum = { extra = { repetitions = 2 } },
        },
    },
    capped_nested_chain = {
        label = "capped_nested_chain",
        seed = "BATCHY6CHAIN",
        description = "Every cap at once: M Stack 40, Chad 25 and Loopy 40 both retrigger M Stack (40 x (1+25+40) = 2640 triggers per card, ~13k per hand), Greedy replayed 41x per trigger.",
        needs_cryptid = true,
        jokers = { "j_cry_mstack", "j_cry_chad", "j_cry_loopy", "j_greedy_joker" },
        hand = {
            { rank = "A", suit = "D" },
            { rank = "K", suit = "D" },
            { rank = "Q", suit = "D" },
            { rank = "J", suit = "D" },
            { rank = "8", suit = "D" },
        },
        played_indices = { 1, 2, 3, 4, 5 },
        joker_vars = {
            j_cry_mstack = { extra = { retriggers = 40 } },
            j_cry_chad = { extra = { retriggers = 25 } },
            j_cry_loopy = { extra = { retrigger = 40 } },
        },
    },
    unfoldable_golden_ticket = {
        label = "unfoldable_golden_ticket",
        seed = "BATCHY7GOLD",
        description = "M Stack x10 on gold cards with Golden Ticket (j_ticket) (pays dollars, cannot be folded): checks that skip-per-trigger-UI silences the unfolded blocks and the score still matches.",
        needs_cryptid = true,
        jokers = { "j_cry_mstack", "j_ticket", "j_greedy_joker" },
        hand = {
            { rank = "A", suit = "D", enhancement = "m_gold" },
            { rank = "K", suit = "D", enhancement = "m_gold" },
            { rank = "Q", suit = "D", enhancement = "m_gold" },
            { rank = "J", suit = "D", enhancement = "m_gold" },
            { rank = "8", suit = "D", enhancement = "m_gold" },
        },
        played_indices = { 1 },
        joker_vars = {
            j_cry_mstack = { extra = { retriggers = 10 } },
        },
    },
    held_steel_mime_30 = {
        label = "held_steel_mime_30",
        seed = "BATCHY8STL30",
        description = "30 held steel (red seal) + Mime; play one deuce. Held-in-hand mult retriggers (~25 cap per source).",
        needs_cryptid = false,
        jokers = { "j_mime" },
        hand = {
            { rank = "2", suit = "H" },
        },
        hand_generate = {
            count = 29,
            spec = { rank = "2", suit = "S", enhancement = "m_steel", seal = "Red" },
        },
        hand_limit = 30,
        played_indices = { 1 },
    },
    held_steel_mime_50 = {
        label = "held_steel_mime_50",
        seed = "BATCHY9STL50",
        description = "50 held steel (red seal) + Mime; play one card. Stress batched held x1.5^n folding.",
        needs_cryptid = false,
        jokers = { "j_mime" },
        hand = {
            { rank = "3", suit = "H" },
        },
        hand_generate = {
            count = 49,
            spec = { rank = "2", suit = "S", enhancement = "m_steel", seal = "Red" },
        },
        hand_limit = 50,
        played_indices = { 1 },
    },
    held_baron_kings_50 = {
        label = "held_baron_kings_50",
        seed = "BATCHYABRN50",
        description = "50 held Kings (red seal) + Baron + Mime; play one deuce. Baron x1.5 per King held, Mime retriggers.",
        needs_cryptid = false,
        jokers = { "j_baron", "j_mime" },
        hand = {
            { rank = "2", suit = "H" },
        },
        hand_generate = {
            count = 49,
            spec = { rank = "K", suit = "S", seal = "Red" },
        },
        hand_limit = 50,
        played_indices = { 1 },
    },
    -- Gold/blue seal dollars and planet creation fire at end of round, not during evaluate_play.
    held_gold_blue_eor_note = {
        label = "held_gold_blue_eor_note",
        bench_skip = true,
        description = "Documented only: held gold + blue seals need an end-of-round bench step (not play scoring).",
        needs_cryptid = false,
    },
}
