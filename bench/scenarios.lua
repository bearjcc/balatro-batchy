-- Named reproducible bench scenarios. Seed is applied via G.GAME.pseudorandom_seed / start_run when possible.
return {
    light_pair_jolly = {
        label = "light_pair_jolly",
        seed = "BFAST1LIGHT",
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
        seed = "BFAST2MED",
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
        seed = "BFAST3HEAVY",
        description = "Cryptid M Stack, Iterum, Chad, polychrome glass line.",
        needs_cryptid = true,
        jokers = { "j_cry_mstack", "j_cry_iterum", "j_cry_chad", "j_cavendish" },
        hand = {
            { rank = "2", suit = "S", enhancement = "m_glass", edition = "e_polychrome", seal = "Red" },
            { rank = "2", suit = "H", enhancement = "m_glass", edition = "e_polychrome", seal = "Red" },
            { rank = "2", suit = "C", enhancement = "m_glass", edition = "e_polychrome" },
            { rank = "5", suit = "D", enhancement = "m_mult" },
            { rank = "5", suit = "S", enhancement = "m_mult" },
        },
        played_indices = { 1, 2, 3, 4, 5 },
        joker_vars = {
            j_cry_mstack = { extra = { retrigger = 5 } },
        },
    },
    pathological_canvas_chain = {
        label = "pathological_canvas_chain",
        seed = "BFAST4PATH",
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
        joker_vars = {
            j_cry_canvas = { extra = { retriggers = 8 } },
        },
    },
}