local M = {}

function M.should_skip_per_trigger(cfg)
    if not cfg then return false end
    if cfg.presentation == "full" then return false end
    if cfg.presentation == "summary" then return false end
    if cfg.skip_per_trigger_ui then return true end
    if cfg.presentation == "instant" then return true end
    if Talisman and Talisman.config and Talisman.config.no_anims then return true end
    return false
end

function M.wrap_calculate_effect(orig, cfg)
    return function(effect, scored_card, from_edition, pre_jokers)
        local skip = M.should_skip_per_trigger(cfg) and BalatroFast and BalatroFast.batch_session
        if skip then
            local saved = SMODS.no_resolve
            SMODS.no_resolve = true
            local ret = orig(effect, scored_card, from_edition, pre_jokers)
            SMODS.no_resolve = saved
            return ret
        end
        return orig(effect, scored_card, from_edition, pre_jokers)
    end
end

function M.summarise(label, times)
    if not label or not times or times <= 1 then return end
    if not G or not G.E_MANAGER then return end
    if BalatroFast and BalatroFast.config and BalatroFast.config.presentation ~= "summary" then return end
    local msg = label .. " x" .. tostring(times)
    if card_eval_status_text and G.hand and G.hand.cards[1] then
        card_eval_status_text(G.hand.cards[1], "extra", nil, nil, nil, { message = msg, colour = G.C.FILTER })
    end
end

return M