-- Shop-phase bench helpers (exit flow, run frame restore, navigate to blind).
local M = {}

function M.in_shop()
    if not (G and G.STAGE == G.STAGES.RUN and G.GAME and G.jokers) then
        return false, "Not in a run."
    end
    if not (G.STATES and G.STATE == G.STATES.SHOP) then
        return false, "Not in the shop."
    end
    return true
end

function M.capture_run_frame()
    if not G then return nil end
    local frame = { state = G.STATE, stage = G.STAGE }
    if G.GAME and G.GAME.blind then
        frame.in_blind = G.GAME.blind.in_blind
    end
    return frame
end

function M.restore_run_frame(frame)
    if not (frame and G) then return end
    if frame.state ~= nil then G.STATE = frame.state end
    if frame.stage ~= nil then G.STAGE = frame.stage end
    if frame.in_blind ~= nil and G.GAME and G.GAME.blind then
        G.GAME.blind.in_blind = frame.in_blind
    end
end

function M.trigger_shop_exit()
    if G and G.FUNCS and G.FUNCS.cash_out then
        G.FUNCS.cash_out()
        return true
    end
    return false
end

function M.try_enter_blind()
    if not (G and G.FUNCS) then return false end
    if G.FUNCS.select_blind then
        G.FUNCS.select_blind()
        return true
    end
    if G.FUNCS.start_blind then
        G.FUNCS.start_blind()
        return true
    end
    return false
end

function M.consumables_count()
    return (G and G.consumeables and G.consumeables.cards) and #G.consumeables.cards or 0
end

return M