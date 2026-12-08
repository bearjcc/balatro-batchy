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

-- Can an effect owned by registry key `key` be folded in the given scoring context?
function M.can_batch_key(key, context)
    if not key then return false end
    local entry = M.get(key)
    if not entry then return false end
    if entry.purity == "ordered" or entry.purity == "sampled" then return false end
    context = context or {}
    local c = ctx_name(context)
    if entry.contexts[c] == true then return true end
    if entry.contexts.joker_main and (context.joker_main or context.main_scoring) then return true end
    if entry.contexts.individual and (context.individual or context.debuffed_individual) then return true end
    if entry.contexts.repetition and context.repetition then return true end
    if entry.contexts.retrigger_joker_check and context.retrigger_joker_check then return true end
    return entry.purity == "pure" and next(entry.contexts) == nil
end

function M.can_batch_card(card, context)
    if not card or not card.config or not card.config.center then return false end
    return M.can_batch_key(card.config.center.key, context)
end

return M
