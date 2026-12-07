local fold_math = nil
local allowlist = nil
local guards = nil
local presentation = nil

function BalatroFast.batch_install(lib)
    fold_math = lib.fold_math
    allowlist = lib.allowlist
    guards = lib.guards
    presentation = lib.presentation

    BalatroFast._orig_score_card = SMODS.score_card
    BalatroFast._orig_calc_effect = SMODS.calculate_individual_effect

    SMODS.calculate_individual_effect = presentation.wrap_calculate_effect(
        BalatroFast._orig_calc_effect,
        BalatroFast.config
    )

    SMODS.score_card = function(card, context)
        if not BalatroFast.config.enable_batching then
            return BalatroFast._orig_score_card(card, context)
        end
        if not guards.copy_depth_ok(context) or not guards.joker_retrigger_depth_ok(context) then
            return BalatroFast._orig_score_card(card, context)
        end
        return BalatroFast.score_card_batched(card, context)
    end
end

local function all_effects_batchable(effects)
    for _, effect_table in ipairs(effects) do
        local ej = effect_table.jokers
        if ej and next(ej) and ej.card then
            if not allowlist.can_batch_card(ej.card, BalatroFast._fold_context) then
                return false
            end
        end
    end
    return true
end

local function multiply_effect_table(effect_table, times)
    local out = {}
    for k, v in pairs(effect_table) do
        if type(v) == "table" then
            local copy = {}
            for kk, vv in pairs(v) do copy[kk] = vv end
            if k == "jokers" and v.card and allowlist.can_batch_card(v.card, BalatroFast._fold_context) then
                local foldable = {
                    chip_mod = true, mult_mod = true, h_chips = true, h_mult = true,
                    x_mult = true, xmult = true, Xmult_mod = true, x_chips = true, xchips = true, Xchip_mod = true,
                    emult = true, echips = true, Emult_mod = true, Echip_mod = true,
                }
                for score_key, amt in pairs(copy) do
                    if foldable[score_key] and type(amt) == "number" and allowlist.can_fold_effect(copy, score_key, v.card) then
                        copy[score_key] = fold_math.fold_key(score_key, amt, times)
                        copy.remove_default_message = true
                    end
                end
            end
            out[k] = copy
        else
            out[k] = v
        end
    end
    return out
end

function BalatroFast.trigger_effects_folded(effects, card, times)
    if not times or times <= 1 then
        return SMODS.trigger_effects(effects, card)
    end
    local patched = {}
    for _, et in ipairs(effects) do
        patched[#patched + 1] = multiply_effect_table(et, times)
    end
    for _, et in ipairs(effects) do
        if et.jokers then
            for score_key, amt in pairs(et.jokers) do
                if allowlist.can_fold_effect(et.jokers, score_key, et.jokers.card) then
                    presentation.summarise(score_key, times)
                    break
                end
            end
        end
    end
    return SMODS.trigger_effects(patched, card)
end

function BalatroFast.score_card_batched(card, context)
    local reps = { 1 }
    local j = 1
    BalatroFast._fold_context = context

    while j <= #reps do
        card.repetition_trigger = j > 1 and j - 1
        if reps[j] ~= 1 then
            local _, eff = next(reps[j])
            while eff and eff.retrigger_flag do
                SMODS.calculate_effect(eff, eff.card)
                j = j + 1
                _, eff = reps[j] and next(reps[j])
            end
            if eff then SMODS.calculate_effect(eff, eff.card) end
            percent = (percent or 0) + (percent_delta or 0.08)
        end

        if context.debuffed_calculation then context.debuffed_main_scoring = true
        else context.main_scoring = true end

        local effects = { eval_card(card, context) }
        SMODS.calculate_quantum_enhancements(card, effects, context)
        context.main_scoring = nil
        context.debuffed_main_scoring = nil

        if context.debuffed_calculation then context.debuffed_individual = true
        else context.individual = true end
        context.other_card = card

        if next(effects) then
            SMODS.calculate_card_areas("jokers", context, effects, { main_scoring = true })
            SMODS.calculate_card_areas("individual", context, effects, { main_scoring = true })
        end

        local flags = { calculated = true }
        local folded_fast = false

        if reps[j] == 1 then
            if context.debuffed_calculation then context.debuffed_repetition = true
            else context.repetition = true end
            context.card_effects = effects
            SMODS.calculate_repetitions(card, context, reps)
            context.repetition = nil
            context.debuffed_repetition = nil
            context.card_effects = nil

            local times = #reps
            local min_r = BalatroFast.config.min_reps_to_batch or 4
            if times >= min_r and all_effects_batchable(effects) then
                flags = BalatroFast.trigger_effects_folded(effects, card, times)
                folded_fast = true
                j = #reps + 1
            end
        end

        if not folded_fast then
            flags = SMODS.trigger_effects(effects, card)
        end

        context.individual = nil
        context.debuffed_individual = nil
        if not folded_fast then
            j = j + (flags.calculated and 1 or #reps)
        end
        context.other_card = nil
        card.lucky_trigger = nil
    end

    card.repetition_trigger = nil
    BalatroFast._fold_context = nil
end

return {}