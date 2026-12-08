-- Deterministic bench state fingerprint for batchy_bench.log (one-run diagnosis).
local M = {}

local function sorted_keys(t)
    local keys = {}
    if type(t) ~= "table" then return keys end
    for k in pairs(t) do keys[#keys + 1] = tostring(k) end
    table.sort(keys)
    return keys
end

local function stable_serialize(value, depth, seen)
    depth = depth or 0
    if depth > 8 then return '"<deep>"' end
    local tv = type(value)
    if tv == "nil" then return "null" end
    if tv == "boolean" or tv == "number" then return tostring(value) end
    if tv == "string" then return string.format("%q", value) end
    if tv ~= "table" then return '"<' .. tv .. '>"' end
    if seen[value] then return '"<cycle>"' end
    seen[value] = true
    local mt = getmetatable(value)
    if mt ~= nil then return '"<instance>"' end
    if #value > 0 then
        local parts = {}
        for i = 1, #value do parts[#parts + 1] = stable_serialize(value[i], depth + 1, seen) end
        return "[" .. table.concat(parts, ",") .. "]"
    end
    local parts = {}
    for _, k in ipairs(sorted_keys(value)) do
        parts[#parts + 1] = k .. "=" .. stable_serialize(value[k], depth + 1, seen)
    end
    return "{" .. table.concat(parts, ",") .. "}"
end

local function fnv1a(str)
    local h = 2166136261
    for i = 1, #str do
        h = (h ~ string.byte(str, i)) & 0xffffffff
        h = (h * 16777619) & 0xffffffff
    end
    return string.format("%08x", h)
end

local function joker_line(card, i)
    local key = card.config and card.config.center and card.config.center.key or "?"
    local ability = card.ability or {}
    local ed = card.edition and (card.edition.key or card.edition.type) or "-"
    local pos = ""
    if card.T then pos = string.format("%.2f,%.2f", card.T.x or 0, card.T.y or 0) end
    return string.format("j%02d=%s ab=%s ed=%s pos=%s", i, key, fnv1a(stable_serialize(ability)), tostring(ed), pos)
end

local function card_sig(card)
    local r = card.base and card.base.value or "?"
    local s = card.base and card.base.suit or "?"
    local enh = card.config and card.config.center and card.config.center.key or "c_base"
    local ed = card.edition and (card.edition.key or card.edition.type) or ""
    local seal = card.seal or ""
    return string.format("%s%s|%s|%s|%s", r, s, enh, ed, seal)
end

local function area_card_hash(area)
    if not (area and area.cards) then return "0:0" end
    local sigs = {}
    for _, c in ipairs(area.cards) do sigs[#sigs + 1] = card_sig(c) end
    table.sort(sigs)
    return tostring(#area.cards) .. ":" .. fnv1a(table.concat(sigs, ";"))
end

local function hands_levels()
    local parts = {}
    if not (G and G.GAME and G.GAME.hands) then return "" end
    local names = {}
    for n in pairs(G.GAME.hands) do names[#names + 1] = n end
    table.sort(names)
    for _, n in ipairs(names) do
        local h = G.GAME.hands[n]
        parts[#parts + 1] = n .. "=L" .. tostring(h.level or 0)
    end
    return table.concat(parts, " ")
end

local function cry_game_keys()
    local parts = {}
    if not (G and G.GAME) then return "" end
    for _, k in ipairs(sorted_keys(G.GAME)) do
        if k:match("^cry_") then
            parts[#parts + 1] = k .. "=" .. stable_serialize(G.GAME[k], 0, {})
        end
    end
    return table.concat(parts, " ")
end

local function scoring_parameters()
    local params = SMODS and SMODS.Scoring_Parameters
    if not params then return "" end
    local parts = {}
    for _, k in ipairs(sorted_keys(params)) do
        local p = params[k]
        if type(p) == "table" and p.current ~= nil then
            parts[#parts + 1] = k .. "=" .. tostring(p.current)
        end
    end
    return table.concat(parts, " ")
end

local function area_limits()
    local function lim(name)
        local a = G and G[name]
        if not (a and a.config) then return name .. "_lim=?" end
        local hl = a.config.highlighted_limit and (" hl=" .. tostring(a.config.highlighted_limit)) or ""
        return name .. "_lim=" .. tostring(a.config.card_limit or "?") .. hl
    end
    return table.concat({ lim("jokers"), lim("hand"), lim("consumeables"), lim("play"), lim("discard") }, " ")
end

function M.hash(label)
    local lines = M.build(label or "STATE")
    return lines[#lines]:match("hash=(%x+)"), lines
end

function M.build(label)
    label = label or "FINGERPRINT"
    local lines = { label }
    if G and G.jokers and G.jokers.cards then
        local jl = {}
        for i, c in ipairs(G.jokers.cards) do jl[#jl + 1] = joker_line(c, i) end
        lines[#lines + 1] = "jokers_n=" .. #G.jokers.cards .. " " .. table.concat(jl, " ")
    end
    lines[#lines + 1] = area_limits()
    lines[#lines + 1] = "hand=" .. area_card_hash(G and G.hand)
        .. " deck=" .. area_card_hash(G and G.deck)
        .. " play=" .. area_card_hash(G and G.play)
        .. " discard=" .. area_card_hash(G and G.discard)
    lines[#lines + 1] = "hands " .. hands_levels()
    local probs = G and G.GAME and G.GAME.probabilities
    lines[#lines + 1] = "probabilities=" .. (probs and stable_serialize(probs, 0, {}) or "-")
    lines[#lines + 1] = "dollars=" .. tostring(G and G.GAME and G.GAME.dollars)
    lines[#lines + 1] = "consumeables_n=" .. tostring(G and G.consumeables and G.consumeables.cards and #G.consumeables.cards or 0)
    lines[#lines + 1] = "hand_cards_n=" .. tostring(G and G.hand and G.hand.cards and #G.hand.cards or 0)
    if G and G.GAME and G.GAME.used_vouchers then
        lines[#lines + 1] = "used_vouchers=" .. stable_serialize(G.GAME.used_vouchers, 0, {})
    end
    local cry = cry_game_keys()
    if cry ~= "" then lines[#lines + 1] = "cry_game " .. cry end
    if Cryptid then lines[#lines + 1] = "cryptid_mod=1" end
    lines[#lines + 1] = "scoring_params " .. scoring_parameters()
    lines[#lines + 1] = "hash=" .. fnv1a(table.concat(lines, "|"))
    return lines
end

return M