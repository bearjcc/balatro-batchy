-- Snapshot / restore run state so every bench scenario starts from the same baseline.
local M = {}

-- Live game objects: never snapshot or replace (scenarios may tweak blind.chips in apply).
M.EXCLUDE_GAME_KEYS = {
    blind = true,
    selected_back = true,
    selected_back_key = true,
}

local function is_excluded_key(key)
    return M.EXCLUDE_GAME_KEYS[key] == true
end

local function is_live_instance(value)
    if type(value) ~= "table" then return false end
    if getmetatable(value) ~= nil then return true end
    if _G.G and type(_G.G) == "table" then
        for _, obj in pairs(_G.G) do
            if obj == value then return true end
        end
    end
    return false
end

-- Plain data only (no class instances, no G.* references).
function M.copy_plain(value, seen)
    local tv = type(value)
    if tv ~= "table" then return value end
    if is_live_instance(value) then return nil end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local mt = getmetatable(value)
    local copy = {}
    if mt ~= nil then setmetatable(copy, mt) end
    seen[value] = copy
    for k, v in pairs(value) do
        if type(v) ~= "function" and not is_live_instance(v) then
            copy[k] = M.copy_plain(v, seen)
        end
    end
    return copy
end

-- Deep snapshot of plain scalars and plain tables only.
local function snapshot_value(value, seen)
    local tv = type(value)
    if tv == "function" then return nil end
    if tv ~= "table" then return value end
    if is_live_instance(value) then return nil end
    return M.copy_plain(value, seen)
end

local AREA_LIMIT_KEYS = { "jokers", "hand", "consumeables", "play", "discard", "deck" }

local function capture_area_cfg(a)
    if not (a and a.config) then return nil end
    local e = {}
    if type(a.config.card_limit) == "number" then e.card_limit = a.config.card_limit end
    if type(a.config.highlighted_limit) == "number" then e.highlighted_limit = a.config.highlighted_limit end
    if next(e) == nil then return nil end
    return e
end

local function capture_area_limits()
    local lim = {}
    if not G then return lim end
    for _, name in ipairs(AREA_LIMIT_KEYS) do
        local e = capture_area_cfg(G[name])
        if e then lim[name] = e end
    end
    return lim
end

local function restore_area_limits(lim)
    if not lim or not G then return end
    for name, entry in pairs(lim) do
        local a = G[name]
        if a and a.config then
            if type(entry) == "number" then
                a.config.card_limit = entry
            elseif type(entry) == "table" then
                if entry.card_limit ~= nil then a.config.card_limit = entry.card_limit end
                if entry.highlighted_limit ~= nil then a.config.highlighted_limit = entry.highlighted_limit end
            end
        end
    end
end

function M.capture()
    if not (G and G.GAME) then return nil end
    local snap = { game = {}, area_limits = capture_area_limits() }
    for k, v in pairs(G.GAME) do
        if not is_excluded_key(k) and type(v) ~= "function" then
            local sv = snapshot_value(v)
            if sv ~= nil then snap.game[k] = sv end
        end
    end
    return snap
end

-- Merge snapshot into an existing plain table without replacing the table reference.
local function restore_table_inplace(live, snap, seen)
    if type(live) ~= "table" or type(snap) ~= "table" then return end
    if is_live_instance(live) then return end
    seen = seen or {}
    if seen[live] then return end
    seen[live] = true
    for k, v in pairs(snap) do
        if type(v) == "table" and not is_live_instance(v) then
            local cur = live[k]
            if type(cur) == "table" and not is_live_instance(cur) then
                restore_table_inplace(cur, v, seen)
            else
                live[k] = M.copy_plain(v)
            end
        elseif type(v) ~= "function" and not is_live_instance(v) then
            live[k] = v
        end
    end
end

function M.restore(snap)
    if not snap or not (G and G.GAME) then return end
    if snap.area_limits then restore_area_limits(snap.area_limits) end
    if snap.game then
        for k, v in pairs(snap.game) do
            if is_excluded_key(k) then goto continue end
            local live = G.GAME[k]
            if type(v) == "table" and type(live) == "table" and not is_live_instance(live) then
                restore_table_inplace(live, v)
            elseif type(v) ~= "table" then
                G.GAME[k] = v
            elseif type(live) ~= "table" then
                G.GAME[k] = M.copy_plain(v)
            end
            ::continue::
        end
    end
    -- Legacy snapshots (hands / pseudorandom only).
    if snap.hands and not snap.game then
        if type(G.GAME.hands) == "table" and not is_live_instance(G.GAME.hands) then
            restore_table_inplace(G.GAME.hands, snap.hands)
        else
            G.GAME.hands = M.copy_plain(snap.hands)
        end
    end
    if snap.pseudorandom and not snap.game then
        if type(G.GAME.pseudorandom) == "table" and not is_live_instance(G.GAME.pseudorandom) then
            restore_table_inplace(G.GAME.pseudorandom, snap.pseudorandom)
        else
            G.GAME.pseudorandom = M.copy_plain(snap.pseudorandom)
        end
    end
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