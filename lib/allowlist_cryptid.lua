return {
    { key = "j_cry_mstack", reason = "retrigger played cards; count read from state, no scoring op", purity = "pure", contexts = { repetition = true }, role = "retrigger" },
    { key = "j_cry_iterum", reason = "retrigger played cards (repetition) + fixed xmult per scored card (individual)", purity = "pure", contexts = { repetition = true, individual = true }, role = "block" },
    { key = "j_cry_chad", reason = "joker retrigger not in card block", purity = "pure", contexts = { retrigger_joker_check = true }, role = "retrigger" },
    { key = "j_cry_canvas", reason = "joker retrigger chain not in card block", purity = "pure", contexts = { retrigger_joker_check = true }, role = "retrigger" },
    { key = "j_cry_loopy", reason = "retriggers other jokers (capped at 40); each retriggered joker still has to be allowlisted for the block to fold", purity = "pure", contexts = { retrigger_joker_check = true }, role = "retrigger" },
    { key = "j_cry_primus", reason = "^mult on primes (pow op, no +mix in same block)", purity = "pure", contexts = { individual = true }, role = "block" },
    { key = "j_cry_eternalflame", reason = "frozen xmult per hand", purity = "pure", contexts = { joker_main = true }, role = "block" },
    { key = "j_cry_ember", reason = "+mult per discard used", purity = "pure", contexts = { joker_main = true }, role = "block" },
    { key = "j_cry_nice", reason = "+mult 6/9", purity = "pure", contexts = { individual = true }, role = "block" },
    { key = "j_cry_multiply", reason = "xmult if conditions", purity = "pure", contexts = { joker_main = true }, role = "block" },
    { key = "e_cry_mosaic", reason = "xchips edition", purity = "pure", contexts = { individual = true }, role = "block" },
    { key = "e_cry_astral", reason = "^mult edition (pow-only block)", purity = "pure", contexts = { individual = true }, role = "block" },
}