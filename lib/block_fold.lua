local fold_math = require("balatro_fast.lib.fold_math")
local Num = require("balatro_fast.lib.num")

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
    "x_chips", "xchips", "Xchip_mod", "x_mult", "xmult", "Xmult_mod",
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

local function card_from_effect(effect, fallback)
    if not effect then return fallback end
    return effect.card or effect.juice_card or effect.message_card or fallback
end

local function scan_effect_table(effect, owner_card, ctx, allowlist, ops, reject)
    if type(effect) ~= "table" then return end
    local src = card_from_effect(effect, owner_card)
    if src and src.config and src.config.center and not allowlist.can_batch_card(src, ctx) then
        reject[1] = true
    end
    for _, key in ipairs(ORDERED_SCORE_KEYS) do
        local amt = effect[key]
        local spec = FOLDABLE_KEYS[key]
        if spec and amt ~= nil and (type(amt) == "number" or Num.is_big(amt)) then
            ops[#ops + 1] = { t = spec.t, k = spec.k, v = amt, key = key }
        end
    end
    for _, bad in ipairs({ "swap", "balance", "func", "level_up" }) do
        if effect[bad] then reject[1] = true end
    end
end

function M.extract_ops_from_effects(effects, scored_card, ctx, allowlist)
    local ops = {}
    local reject = { false }

    for _, effect_table in ipairs(effects) do
        for _, tk in ipairs(SCAN_SECTIONS) do
            local sub = effect_table[tk]
            if sub then
                local owner = scored_card
                if tk == "jokers" and sub.card then owner = sub.card end
                scan_effect_table(sub, owner, ctx, allowlist, ops, reject)
            end
        end
    end

    if reject[1] then return nil end
    if #ops == 0 then return nil end
    return ops
end

function M.near(a, b)
    a, b = tonumber(tostring(a)) or 0, tonumber(tostring(b)) or 0
    if a == b then return true end
    return math.abs(a - b) <= math.max(1e-6, math.abs(a) * 1e-9)
end

return M