#!/usr/bin/env luajit
local root = "/agent/repos/batchy/"
if arg and arg[0] and arg[0]:find("/") then
    root = (arg[0]:match("(.*/)") or "./"):gsub("tests/$", "")
    if root == "" then root = "./" end
end
package.path = root .. "?.lua;" .. root .. "?/init.lua;" .. package.path

local function load_mod(path)
    local f = loadfile(root .. path)
    if not f then error("missing " .. path) end
    return f()
end

package.loaded["batchy.lib.num"] = load_mod("lib/num.lua")
package.loaded["batchy.lib.fold_math"] = load_mod("lib/fold_math.lua")
local fold = package.loaded["batchy.lib.fold_math"]
local block_fold = load_mod("lib/block_fold.lua")
local allow = load_mod("lib/allowlist.lua")
allow.load_pack("vanilla", load_mod("lib/allowlist_vanilla.lua"))
allow.load_pack("cryptid", load_mod("lib/allowlist_cryptid.lua"))
local blocks_data = load_mod("tests/blocks_data.lua")

local passed, failed = 0, 0
local function check(cond, msg)
    if cond then passed = passed + 1
    else failed = failed + 1; io.stderr:write("FAIL: " .. msg .. "\n") end
end
local function assert_near(a, b, msg)
    check(block_fold.near(a, b), (msg or "") .. " got " .. tostring(a) .. " want " .. tostring(b))
end

for key, entry in pairs(allow.by_key) do
    check(allow.get(key) ~= nil, "registry " .. key)
end

local N = 12
local c0, m0 = 100, 10

for key, ops in pairs(blocks_data) do
    if key:sub(1, 1) == "_" then goto continue end
    local entry = allow.get(key)
    check(entry ~= nil, "blocks_data missing allowlist entry " .. key)
    if ops == false then
        check(entry.role == "retrigger", "retrigger role for " .. key)
        goto continue
    end
    local cu, mu = block_fold.unfold_block(ops, N, c0, m0)
    local cf, mf = block_fold.fold_block(ops, N, c0, m0)
    assert_near(cu, cf, "fold chips " .. key)
    assert_near(mu, mf, "fold mult " .. key)
    ::continue::
end

local function assert_fold_eq(ops, label)
    local cu, mu = block_fold.unfold_block(ops, N, c0, m0)
    local cf, mf = block_fold.fold_block(ops, N, c0, m0)
    assert_near(cu, cf, label .. " chips")
    assert_near(mu, mf, label .. " mult")
end

assert_fold_eq(blocks_data._mixed_add_x, "mixed + then x")
assert_fold_eq(blocks_data.j_cry_primus, "pow mult")
assert_fold_eq(blocks_data.e_cry_astral, "astral pow")

dofile(root .. "tests/harness/stubs.lua")
hand_chips, mult = c0, m0

local function card(key)
    return { config = { center = { key = key } }, ability = { extra = {} } }
end

local function effects_for(key, ops)
    local j = card(key)
    return { { jokers = { mult_mod = ops[1].v, card = j } } }
end

local ctx = { individual = true }
local eff = effects_for("j_smiley", blocks_data.j_smiley)
local extracted = block_fold.extract_ops_from_effects(eff, card("c_base"), ctx, allow)
check(extracted ~= nil and #extracted >= 1, "extract individual joker block")

local bad = card("j_ceremonial")
local eff2 = { { jokers = { mult_mod = 5, card = card("j_jolly") } }, { jokers = { mult_mod = 1, card = bad } } }
check(block_fold.extract_ops_from_effects(eff2, card("c_base"), ctx, allow) == nil, "non-allowlisted joker blocks fold")

local eff3 = {
    { jokers = { mult_mod = 4, card = card("j_smiley") } },
    { jokers = { Xmult_mod = 1.5, card = card("j_cry_iterum") } },
}
local ex3 = block_fold.extract_ops_from_effects(eff3, card("c_base"), ctx, allow)
if ex3 then
    assert_fold_eq(ex3, "extracted multi-joker block")
else
    check(false, "extract multi-joker")
end

check(allow.get("j_blueprint") == nil, "blueprint removed from allowlist")
check(allow.get("j_brainstorm") == nil, "brainstorm removed")
check(allow.get("j_cry_crustulum") == nil, "crustulum removed")
check(not allow.can_batch_key("j_cry_boredom", { retrigger_joker_check = true }), "Boredom is sampled RNG, never folded")
check(not allow.can_batch_key("j_cry_clockwork", { joker_main = true }), "Clockwork is ordered state, never folded")

check(fold.fold_additive(4, 12) == 48, "add fold sanity")

dofile(root .. "lib/batch.lua")
Batchy.batch_install({
    fold_math = fold,
    allowlist = allow,
    guards = load_mod("lib/guards.lua"),
    presentation = load_mod("lib/presentation.lua"),
    block_fold = block_fold,
})

local T = {
    check = check, root = root, load_mod = load_mod, allow = allow, block_fold = block_fold, fold = fold,
    guards = load_mod("lib/guards.lua"), presentation = load_mod("lib/presentation.lua"),
    dofile = function(path) return dofile(root .. path) end,
}
local batch_tests = loadfile(root .. "tests/batch_test.lua")
batch_tests()(T)
loadfile(root .. "tests/bench_state_test.lua")()(T)
loadfile(root .. "tests/bench_runner_test.lua")()(T)
loadfile(root .. "tests/bench_shop_test.lua")()(T)
loadfile(root .. "tests/consumable_batch_test.lua")()(T)
loadfile(root .. "tests/bench_ui_test.lua")()(T)

io.write(string.format("Tests: %d passed, %d failed\n", passed, failed))
os.exit(failed == 0 and 0 or 1)
os.exit(failed > 0 and 1 or 0)