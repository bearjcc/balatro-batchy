-- Snapshot / restore run state so every bench scenario starts from the same baseline.
local M = {}

-- Blind object is live; scenarios tweak blind.chips each apply. Everything else in G.GAME
-- that a prior scenario can mutate (dollars from Golden Ticket, round counters, etc.) is restored.
M.PRESERVE_GAME_KEYS = {
    blind = true,
}

function M.deep_copy(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local copy = {}
    seen[value] = copy
    for k, v in pairs(value) do copy[k] = M.deep_copy(v, seen) end
    return copy
end

function M.capture()
    if not (G and G.GAME) then return nil end
    local snap = { game = {} }
    for k, v in pairs(G.GAME) do
        if not M.PRESERVE_GAME_KEYS[k] and type(v) ~= "function" then
            snap.game[k] = M.deep_copy(v)
        end
    end
    return snap
end

function M.restore(snap)
    if not snap or not (G and G.GAME) then return end
    if snap.game then
        for k, v in pairs(snap.game) do
            G.GAME[k] = M.deep_copy(v)
        end
    end
    -- Legacy snapshots (hands / pseudorandom only).
    if snap.hands and not snap.game then G.GAME.hands = M.deep_copy(snap.hands) end
    if snap.pseudorandom and not snap.game then G.GAME.pseudorandom = M.deep_copy(snap.pseudorandom) end
end

-- Re-derive per-stream hashes from the scenario seed (setting .seed alone is not enough).
function M.apply_seed(seed)
    if not seed or not (G and G.GAME) then return end
    local pr = G.GAME.pseudorandom
    if not pr then
        pr = {}
        G.GAME.pseudorandom = pr
    end
    pr.seed = seed
    for k, v in pairs(pr) do
        if k ~= "seed" and k ~= "hashed_seed" and type(v) == "number" then pr[k] = 0 end
    end
    if type(_G.pseudohash) == "function" then
        pr.hashed_seed = pseudohash(seed)
        for k, v in pairs(pr) do
            if v == 0 then pr[k] = pseudohash(k .. seed) end
        end
    end
end

local function clear_area_cards(area)
    if not (area and area.cards) then return end
    for i = #area.cards, 1, -1 do
        local c = area.cards[i]
        if c.remove_from_deck then c:remove_from_deck() end
        if c.remove then c:remove() end
    end
end

function M.clear_run_areas()
    if G.hand then G.hand.highlighted = {} end
    clear_area_cards(G.jokers)
    clear_area_cards(G.hand)
    clear_area_cards(G.play)
    clear_area_cards(G.discard)
    clear_area_cards(G.consumeables)
    if _G.hand_chips ~= nil then hand_chips = 0 end
    if _G.mult ~= nil then mult = 0 end
    if _G.Batchy and Batchy.hand_scoring_boundary_reset then Batchy.hand_scoring_boundary_reset() end
end

return M