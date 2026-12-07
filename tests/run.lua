#!/usr/bin/env luajit
local root = "/agent/repos/balatro-fast/"
if arg and arg[0] and arg[0]:find("/") then
    root = arg[0]:match("(.*/)") or root
    root = root:gsub("/tests/$", "/")
end
package.path = root .. "?.lua;" .. root .. "?/init.lua;" .. package.path

local function load_mod(path)
    local f = loadfile(root .. path)
    if not f then error("missing " .. path) end
    return f()
end

package.loaded["balatro_fast.lib.num"] = load_mod("lib/num.lua")

local passed, failed = 0, 0
local function assert_eq(a, b, msg)
    if a ~= b and tostring(a) ~= tostring(b) then
        failed = failed + 1
        io.stderr:write("FAIL: " .. (msg or "") .. " got " .. tostring(a) .. " want " .. tostring(b) .. "\n")
    else
        passed = passed + 1
    end
end

local fold = load_mod("lib/fold_math.lua")

assert_eq(fold.fold_additive(4, 12), 48, "add fold")
assert_eq(fold.fold_multiplicative(1.5, 4), 1.5 ^ 4, "mul fold")
assert_eq(fold.fold_key("mult_mod", 3, 10), 30, "mult_mod")
assert_eq(fold.fold_key("Xmult_mod", 2, 5), 32, "xmult pow fold")

local allow = load_mod("lib/allowlist.lua")
allow.load_pack("vanilla", load_mod("lib/allowlist_vanilla.lua"))
assert(allow.get("j_jolly"), "jolly listed")
assert(not allow.get("j_ceremonial") or allow.get("j_ceremonial").purity == "ordered", "ceremonial ordered")

-- fold vs unfold simulation for affine block
local f = fold.compose(fold.affine_of_op("add", 4), fold.affine_of_op("mul", 1.5))
local folded = fold.affine_pow(f, 8)
local x = 10
local y = x
for _ = 1, 8 do
    y = fold.apply_affine(fold.affine_of_op("mul", 1.5), fold.apply_affine(fold.affine_of_op("add", 4), y))
end
assert_eq(math.floor(fold.apply_affine(folded, x) * 1000), math.floor(y * 1000), "affine_pow block")

dofile(root .. "tests/harness/stubs.lua")

local card = { config = { center = { key = "j_jolly" } }, ability = { extra = { mult = 8 } } }
local fake_joker_effect = {
    jokers = { mult_mod = 8, card = card },
}
BalatroFast._fold_context = { joker_main = true, individual = true }

local captured
SMODS.trigger_effects = function(effects)
    captured = effects[1]
    return { calculated = true }
end
dofile(root .. "lib/batch.lua")
BalatroFast.batch_install({
    fold_math = fold,
    allowlist = allow,
    guards = load_mod("lib/guards.lua"),
    presentation = load_mod("lib/presentation.lua"),
})
BalatroFast.trigger_effects_folded({ fake_joker_effect }, card, 12)
assert_eq(captured.jokers.mult_mod, 96, "batch mult fold in trigger")

io.write(string.format("Tests: %d passed, %d failed\n", passed, failed))
os.exit(failed > 0 and 1 or 0)