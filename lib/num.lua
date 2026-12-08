-- Big-number helpers: Amulet/OmegaNum when present, else Lua number with pow cap.
local Num = {}

function Num.is_big(x)
    return type(x) == 'table' and (x.add or x.mul or x.pow or x.is_big)
end

function Num.to(x)
    if x == nil then return 0 end
    if Num.is_big(x) then return x end
    if type(to_big) == 'function' then
        return to_big(x)
    end
    return tonumber(x) or 0
end

function Num.one()
    if type(to_big) == 'function' then return to_big(1) end
    return 1
end

function Num.zero()
    if type(to_big) == 'function' then return to_big(0) end
    return 0
end

function Num.eq(a, b)
    a, b = Num.to(a), Num.to(b)
    if Num.is_big(a) and Num.is_big(b) then return a:eq(b) end
    return a == b
end

function Num.add(a, b)
    a, b = Num.to(a), Num.to(b)
    if Num.is_big(a) then return a:add(b) end
    if Num.is_big(b) then return b:add(a) end
    return a + b
end

function Num.mul(a, b)
    a, b = Num.to(a), Num.to(b)
    if Num.is_big(a) then return a:mul(b) end
    if Num.is_big(b) then return b:mul(a) end
    return a * b
end

function Num.sub(a, b)
    a, b = Num.to(a), Num.to(b)
    if Num.is_big(a) then return a:sub(b) end
    if Num.is_big(b) then return Num.to(a):sub(b) end
    return a - b
end

function Num.div(a, b)
    a, b = Num.to(a), Num.to(b)
    if Num.is_big(a) then return a:div(b) end
    if Num.is_big(b) then return Num.to(a):div(b) end
    return a / b
end

-- relative closeness for numbers or Big values (used by the bench to compare scores)
function Num.close(a, b, rel)
    rel = rel or 1e-9
    a, b = Num.to(a), Num.to(b)
    if Num.is_big(a) or Num.is_big(b) then
        local ok, res = pcall(function()
            a, b = Num.to(a), Num.to(b)
            if a:eq(b) then return true end
            local d = a:sub(b)
            if d.abs then d = d:abs() end
            local tol = a:mul(rel)
            if tol.abs then tol = tol:abs() end
            return d:lte(tol)
        end)
        if ok then return res end
        return tostring(a) == tostring(b)
    end
    if a == b then return true end
    return math.abs(a - b) <= math.max(1e-6, math.abs(a) * rel)
end

function Num.pow(base, exp)
    base, exp = Num.to(base), Num.to(exp)
    if Num.is_big(base) then return base:pow(exp) end
  if Num.is_big(exp) then
        local e = 1e300
        if exp.lt and exp:lt(300) then e = tonumber(tostring(exp)) or e end
        return base ^ e
    end
    return base ^ exp
end

return Num