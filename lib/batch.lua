local fold_math = nil
local allowlist = nil
local guards = nil
local presentation = nil
local block_fold = nil

function BalatroFast.batch_install(lib)
    fold_math = lib.fold_math
    allowlist = lib.allowlist
    guards = lib.guards
    presentation = lib.presentation
    block_fold = lib.block_fold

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

function BalatroFast.apply_folded_block(ops, times, scored_card)
    local c0, m0 = hand_chips, mult
    local fc, fm = block_fold.fold_block(ops, times, c0, m0)
    if not fc then return false end
    hand_chips = mod_chips(fc)
    mult = mod_mult(fm)
    if presentation.summarise then
        presentation.summarise("Folded block", times)
    end
    return true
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
            local ops = block_fold.extract_ops_from_effects(effects, card, context, allowlist)
            if times >= min_r and ops and BalatroFast.apply_folded_block(ops, times, card) then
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