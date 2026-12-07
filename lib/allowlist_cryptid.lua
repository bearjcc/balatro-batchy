-- Verified against calculate paths for scoring-only pure ops (Cryptid 0.5.17c).
-- Excludes forcetrigger-only paths, create/destroy, shop, code cards, value_manip hooks.
return {
    { key = "j_cry_mstack", reason = "M Stack retriggers; repetitions count", purity = "pure", contexts = { repetition = true } },
    { key = "j_cry_iterum", reason = "retrigger played cards", purity = "pure", contexts = { repetition = true } },
    { key = "j_cry_chad", reason = "retrigger right joker", purity = "pure", contexts = { retrigger_joker_check = true } },
    { key = "j_cry_canvas", reason = "retrigger left jokers chain", purity = "pure", contexts = { retrigger_joker_check = true } },
    { key = "j_cry_loopy", reason = "self joker retrigger count", purity = "pure", contexts = { retrigger_joker_check = true } },
    { key = "j_cry_exponentia", reason = "closed-form emult from xmult event count", purity = "closedForm", contexts = { joker_main = true } },
    { key = "j_cry_primus", reason = "^mult on primes scored", purity = "pure", contexts = { individual = true } },
    { key = "j_cry_crustulum", reason = "+chips per ante scaling read as frozen per hand", purity = "pure", contexts = { joker_main = true } },
    { key = "j_cry_eternal_flame", reason = "xmult from hands played", purity = "pure", contexts = { joker_main = true } },
    { key = "j_cry_ember", reason = "+mult per discard used", purity = "pure", contexts = { joker_main = true } },
    { key = "j_cry_nice", reason = "+mult on 6 and 9", purity = "pure", contexts = { individual = true } },
    { key = "j_cry_multiply", reason = "static xmult if conditions", purity = "pure", contexts = { joker_main = true } },
    { key = "e_cry_glitched", reason = "misprint randomise; not pure", purity = "ordered", contexts = {} },
    { key = "e_cry_mosaic", reason = "xchips edition on score", purity = "pure", contexts = { individual = true } },
    { key = "e_cry_astral", reason = "^mult edition", purity = "pure", contexts = { individual = true } },
}