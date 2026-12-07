_G.mult = 0
_G.hand_chips = 0
_G.percent = 0
_G.percent_delta = 0.08

function mod_mult(v) return v end
function mod_chips(v) return v end

_G.SMODS = _G.SMODS or {}
SMODS.calculate_individual_effect = function() return true end
SMODS.trigger_effects = function() return { calculated = true } end
SMODS.calculate_effect = function() end
SMODS.calculate_card_areas = function() end
SMODS.calculate_quantum_enhancements = function() end
SMODS.calculate_repetitions = function(card, context, reps)
    for i = 2, 12 do reps[i] = { retriggers = { repetitions = 1, card = card } } end
end

function eval_card() return {} end

_G.G = _G.G or {}
G.C = { FILTER = { 1, 1, 1, 1 }, UI = { TEXT_LIGHT = { 1, 1, 1, 1 } } }
G.hand = { cards = {} }

_G.BalatroFast = _G.BalatroFast or {}
BalatroFast.config = { enable_batching = true, min_reps_to_batch = 4, presentation = "instant", skip_per_trigger_ui = true }