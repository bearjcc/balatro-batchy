local fold_math = require("batchy.lib.fold_math")
local Num = require("batchy.lib.num")

local M = {}

local FOLDABLE_KEYS = {
    chip_mod = { t = "chips", k = "add" },
    chips = { t = "chips", k = "add" },
    h_chips = { t = "chips", k = "add" },
    mult_mod = { t = "mult", k = "add" },
    mult = { t = "mult", k = "add" },
    h_mult = { t = "mult", k = "add" },
    x_mult = { t = "mult", k = "mul" },
    xmult = { t = "mult", k = "mul" },
    Xmult_mod = { t = "mult", k = "mul" },
    x_chips = { t = "chips", k = "mul" },
    Xmult = { t = "mult", k = "mul" },
    x_mult_mod = { t = "mult", k = "mul" },
    xchips = { t = "chips", k = "mul" },
    Xchip_mod = { t = "chips", k = "mul" },
    emult = { t = "mult", k = "pow" },
    Emult_mod = { t = "mult", k = "pow" },
    echips = { t = "chips", k = "pow" },
    Echip_mod = { t = "chips", k = "pow" },
}

local SCAN_SECTIONS = { "playing_card", "enhancement", "edition", "seals", "jokers", "individual" }

local ORDERED_SCORE_KEYS = {
    "chip_mod", "chips", "h_chips", "mult_mod", "mult", "h_mult",
    "x_chips", "xchips", "Xchip_mod", "x_mult", "xmult", "Xmult", "x_mult_mod", "Xmult_mod",
    "emult", "Emult_mod", "echips", "Echip_mod",
}

local function identity()
    return { a = Num.one(), b = Num.zero() }
end

function M.op_to_affine(kind, val)
    if kind == "add" then return fold_math.affine_of_op("add", val) end
    if kind == "mul" then return fold_math.affine_of_op("mul", val) end
    return nil
end

function M.compose_block(ops)
    local aff = { chips = identity(), mult = identity() }
    local pow = { chips = nil, mult = nil }
    for _, op in ipairs(ops) do
        if op.k == "pow" then
            if pow[op.t] then return nil end
            pow[op.t] = op.v
        elseif op.k == "add" or op.k == "mul" then
            if pow[op.t] then return nil end
            local a = M.op_to_affine(op.k, op.v)
            if not a then return nil end
            aff[op.t] = fold_math.compose(aff[op.t], a)
        else
            return nil
        end
    end
    return aff, pow
end

function M.apply_block_once(ops, chips, mult)
    chips, mult = Num.to(chips), Num.to(mult)
    for _, op in ipairs(ops) do
        if op.t == "chips" then
            if op.k == "add" then chips = Num.add(chips, op.v)
            elseif op.k == "mul" then chips = Num.mul(chips, op.v)
            elseif op.k == "pow" then chips = Num.pow(chips, op.v) end
        else
            if op.k == "add" then mult = Num.add(mult, op.v)
            elseif op.k == "mul" then mult = Num.mul(mult, op.v)
            elseif op.k == "pow" then mult = Num.pow(mult, op.v) end
        end
    end
    return chips, mult
end

function M.fold_block(ops, times, chips0, mult0)
    local aff, pow = M.compose_block(ops)
    if not aff then return nil end
    times = tonumber(tostring(times)) or 1
    local chips, mult = Num.to(chips0), Num.to(mult0)

    if pow.chips or pow.mult then
        if times * #ops > 100000 then return nil end
        return M.unfold_block(ops, times, chips0, mult0)
    end

    chips = fold_math.apply_affine(fold_math.affine_pow(aff.chips, times), chips)
    mult = fold_math.apply_affine(fold_math.affine_pow(aff.mult, times), mult)
    return chips, mult
end

function M.unfold_block(ops, times, chips0, mult0)
    local chips, mult = Num.to(chips0), Num.to(mult0)
    for _ = 1, times do
        chips, mult = M.apply_block_once(ops, chips, mult)
    end
    return chips, mult
end

local IGNORABLE = {
    message = true, colour = true, card = true, juice_card = true, message_card = true,
    scored_card = true, focus = true, remove_default_message = true, no_juice = true,
    sound = true, volume = true, pitch = true, instant = true, edition = true,
    chip_message = true, mult_message = true, xchip_message = true, xmult_message = true,
    dollar_message = true, retrigger_juice = true, retrigger_flag = true, delay = true,
    silent = true, message_colour = true,
}

-- Keys that mean "this effect does something besides chips/mult" when SMODS is absent (tests).
local FALLBACK_SIDE_EFFECT = {
    p_dollars = true, dollars = true, h_dollars = true, score = true, h_score = true,
    xscore = true, x_score = true, swap = true, balance = true, saved = true, remove = true,
    debuff = true, level_up = true, func = true, extra = true, add_to_hand = true,
    remove_from_hand = true, return_to_hand = true, stay_flipped = true, cards_to_draw = true,
    modify = true, post = true, effect = true, pre_func = true,
}

local calc_cache, calc_cache_n = nil, -1
local function calc_key_set()
    local keys = SMODS and SMODS.calculation_keys
    if type(keys) ~= "table" or #keys == 0 then return nil end
    if calc_cache_n ~= #keys then
        calc_cache = {}
        for _, k in ipairs(keys) do calc_cache[k] = true end
        calc_cache_n = #keys
    end
    return calc_cache
end

-- Scan one effect table (the value of a section such as `playing_card` or `jokers`).
-- Returns false + reason when the table does something a fold would drop.
local function scan_effect_table(effect, ops)
    local calc = calc_key_set()
    local found = {}
    for k, v in pairs(effect) do
        if not IGNORABLE[k] then
            local spec = FOLDABLE_KEYS[k]
            if spec and (not calc or calc[k]) then
                if type(v) == "number" or Num.is_big(v) then
                    found[k] = v
                else
                    return false, "non-numeric " .. tostring(k)
                end
            elseif calc then
                if calc[k] and not spec then return false, "side effect key " .. tostring(k) end
            elseif FALLBACK_SIDE_EFFECT[k] then
                return false, "side effect key " .. tostring(k)
            end
        end
    end
    for _, key in ipairs(ORDERED_SCORE_KEYS) do
        local amt = found[key]
        if amt ~= nil then
            local spec = FOLDABLE_KEYS[key]
            ops[#ops + 1] = { t = spec.t, k = spec.k, v = amt, key = key }
        end
    end
    return true
end

local function center_key(card)
    return card and card.config and card.config.center and card.config.center.key
end

-- Registry key that vouches for the effects in `section`. nil => cannot be vouched for.
function M.source_key(section, effect, scored_card)
    local owner = effect.card or effect.scored_card or scored_card
    if section == "playing_card" or section == "enhancement" then
        local k = center_key(owner)
        if k == "c_base" then return "c_base" end
        return k
    elseif section == "edition" then
        return owner and owner.edition and owner.edition.key
    elseif section == "seals" then
        return owner and owner.seal and (tostring(owner.seal):lower() .. "_seal")
    elseif section == "jokers" or section == "individual" then
        return center_key(effect.card)
    end
    return nil
end

-- Returns ops, or nil plus a short reason why the block cannot be folded.
function M.extract_ops_from_effects(effects, scored_card, ctx, allowlist)
    local ops = {}
    for _, effect_table in ipairs(effects) do
        for _, section in ipairs(SCAN_SECTIONS) do
            local sub = effect_table[section]
            if type(sub) == "table" then
                local key = M.source_key(section, sub, scored_card)
                if key ~= "c_base" and not allowlist.can_batch_key(key, ctx) then
                    return nil, "not allowlisted: " .. tostring(key or (section .. "?"))
                end
                local ok, why = scan_effect_table(sub, ops)
                if not ok then return nil, why .. " (" .. tostring(key) .. ")" end
            end
        end
    end
    if #ops == 0 then return nil, "no scoring ops" end
    return ops
end

-- True when none of the repetition entries (retrigger messages, post_trigger effects) would do
-- anything but display a message. Folding drops those entries' effects, so it must be inert.
function M.reps_inert(reps)
    for i = 2, #reps do
        local e = reps[i]
        if type(e) == "table" then
            for _, sub in pairs(e) do
                if type(sub) == "table" then
                    local tmp = {}
                    local ok = scan_effect_table(sub, tmp)
                    if not ok or #tmp > 0 then return false end
                end
            end
        end
    end
    return true
end

function M.near(a, b)
    a, b = tonumber(tostring(a)) or 0, tonumber(tostring(b)) or 0
    if a == b then return true end
    return math.abs(a - b) <= math.max(1e-6, math.abs(a) * 1e-9)
end

return M