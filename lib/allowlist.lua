local M = { by_key = {}, packs = {} }

local function ctx_name(context)
    if not context then return "unknown" end
    if context.repetition or context.debuffed_repetition then return "repetition" end
    if context.retrigger_joker_check then return "retrigger_joker_check" end
    if context.individual or context.debuffed_individual then return "individual" end
    if context.joker_main or context.main_scoring then return "joker_main" end
    if context.before then return "before" end
    return "other"
end

function M.load_pack(pack, entries)
    M.packs[pack] = entries
    for _, e in ipairs(entries) do
        M.by_key[e.key] = e
        e.pack = pack
    end
end

function M.get(key)
    return M.by_key[key]
end

function M.purity_rank(p)
    local r = { pure = 1, closedForm = 2, sampled = 3, ordered = 4 }
    return r[p] or 99
end

function M.can_batch_card(card, context)
    if not card or not card.config or not card.config.center then return false end
    local entry = M.get(card.config.center.key)
    if not entry then return false end
    if entry.purity == "ordered" or entry.purity == "sampled" then return false end
    local c = ctx_name(context)
    if entry.contexts[c] == true then return true end
    if entry.contexts.joker_main and (context.joker_main or context.main_scoring) then return true end
    if entry.contexts.individual and (context.individual or context.debuffed_individual) then return true end
    if entry.contexts.repetition and context.repetition then return true end
    if entry.contexts.retrigger_joker_check and context.retrigger_joker_check then return true end
    return entry.purity == "pure" and next(entry.contexts) == nil
end

function M.can_fold_effect(effect, key, card)
    if not M.can_batch_card(card or effect.card or effect.juice_card, BalatroFast and BalatroFast._fold_context or {}) then
        return false
    end
    local foldable = {
        chip_mod = true, mult_mod = true, h_chips = true, h_mult = true,
        x_mult = true, xmult = true, Xmult_mod = true, x_chips = true, xchips = true, Xchip_mod = true,
        emult = true, echips = true, Emult_mod = true, Echip_mod = true,
    }
    return foldable[key] == true
end

return M