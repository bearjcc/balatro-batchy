-- Bench-only counters via real eval_card / ending_shop (Perkeo nested retrigger chain).
local M = {}

function M.reset()
    Batchy._bench_counters = { perkeo_triggers = 0, perkeo_retrigger_checks = 0 }
end

function M.read()
    local c = Batchy._bench_counters or {}
    return {
        perkeo_triggers = tonumber(c.perkeo_triggers) or 0,
        perkeo_retrigger_checks = tonumber(c.perkeo_retrigger_checks) or 0,
    }
end

local function is_perkeo(card)
    if not card then return false end
    local key = card.config and card.config.center and card.config.center.key
    local name = card.ability and card.ability.name
    return key == "j_perkeo" or name == "Perkeo"
end

function M.install()
    if M._orig_eval then return end
    M._orig_eval = _G.eval_card
    if type(M._orig_eval) ~= "function" then return end
    _G.eval_card = function(card, context)
        local ret = M._orig_eval(card, context)
        if Batchy._bench_counters and type(context) == "table" and is_perkeo(card) and context.ending_shop then
            if context.retrigger_joker_check then
                Batchy._bench_counters.perkeo_retrigger_checks =
                    (Batchy._bench_counters.perkeo_retrigger_checks or 0) + 1
            elseif not context.retrigger_joker and not context.blueprint then
                Batchy._bench_counters.perkeo_triggers = (Batchy._bench_counters.perkeo_triggers or 0) + 1
            end
        end
        return ret
    end
end

function M.uninstall()
    if M._orig_eval then
        _G.eval_card = M._orig_eval
        M._orig_eval = nil
    end
    Batchy._bench_counters = nil
end

return M