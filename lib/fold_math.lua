local Num = require("batchy.lib.num")

local M = {}

function M.fold_additive(amount, times)
    return Num.mul(amount, times)
end

function M.fold_multiplicative(amount, times)
    return Num.pow(amount, times)
end

function M.fold_exponential(amount, times)
    return Num.pow(amount, times)
end

local SCORE_KEY_FOLD = {
    chip_mod = "add", mult_mod = "add", h_chips = "add", h_mult = "add",
    chips = "add", mult = "add",
    x_mult = "mul", xmult = "mul", Xmult_mod = "mul", x_chips = "mul", xchips = "mul", Xchip_mod = "mul",
    emult = "pow", echips = "pow", e_mult = "pow", e_chips = "pow", Emult_mod = "pow", Echip_mod = "pow",
}

function M.fold_key(key, amount, times)
    local kind = SCORE_KEY_FOLD[key]
    if not kind then return amount end
    if kind == "add" then return M.fold_additive(amount, times) end
    if kind == "mul" then return M.fold_multiplicative(amount, times) end
    if kind == "pow" then return M.fold_exponential(amount, times) end
    return amount
end

function M.apply_affine(f, x)
    return Num.add(Num.mul(f.a, x), f.b)
end

function M.affine_of_op(op, amount)
    amount = Num.to(amount)
    if op == "add" or op == "chip_mod" or op == "mult_mod" then
        return { a = Num.one(), b = amount }
    end
    if op == "mul" or op == "x_mult" or op == "Xmult_mod" then
        return { a = amount, b = Num.zero() }
    end
    return nil
end

function M.compose(f, g)
    return {
        a = Num.mul(f.a, g.a),
        b = Num.add(Num.mul(f.b, g.a), g.b),
    }
end

-- f applied n times. Uses Num ops throughout: with Amulet the result can be far beyond 1e308
-- (nested retrigger chains), and a plain double would overflow to inf.
function M.affine_pow(f, n)
    n = tonumber(tostring(n)) or 1
    if Num.eq(f.a, 1) then
        return { a = Num.one(), b = Num.mul(f.b, n) }
    end
    local aN = Num.pow(f.a, n)
    if Num.eq(f.b, 0) then return { a = aN, b = Num.zero() } end
    local bN = Num.div(Num.mul(f.b, Num.sub(aN, 1)), Num.sub(f.a, 1))
    return { a = aN, b = bN }
end

return M