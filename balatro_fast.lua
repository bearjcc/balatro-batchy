---@diagnostic disable: undefined-global
BalatroFast = BalatroFast or {}
BalatroFast.path = SMODS.current_mod.path

local function load_lib(name)
    local f, err = SMODS.load_file("lib/" .. name .. ".lua")
    if not f then error("BalatroFast: " .. tostring(err)) end
    return f()
end

local function load_bench(name)
    local f, err = SMODS.load_file("bench/" .. name .. ".lua")
    if not f then error("BalatroFast bench: " .. tostring(err)) end
    return f()
end

SMODS.current_mod.config = SMODS.current_mod.config or {}
if SMODS.current_mod.config.enable_batching == nil then SMODS.current_mod.config.enable_batching = true end
if SMODS.current_mod.config.min_reps_to_batch == nil then SMODS.current_mod.config.min_reps_to_batch = 4 end
if SMODS.current_mod.config.presentation == nil then SMODS.current_mod.config.presentation = "instant" end
if SMODS.current_mod.config.skip_per_trigger_ui == nil then SMODS.current_mod.config.skip_per_trigger_ui = true end
if SMODS.current_mod.config.bench_menu == nil then SMODS.current_mod.config.bench_menu = true end

BalatroFast.config = SMODS.current_mod.config

package.loaded["balatro_fast.lib.num"] = load_lib("num")
package.loaded["balatro_fast.lib.fold_math"] = load_lib("fold_math")
package.loaded["balatro_fast.lib.guards"] = load_lib("guards")
package.loaded["balatro_fast.lib.presentation"] = load_lib("presentation")
package.loaded["balatro_fast.lib.allowlist"] = load_lib("allowlist")
package.loaded["balatro_fast.lib.block_fold"] = load_lib("block_fold")

local allowlist = package.loaded["balatro_fast.lib.allowlist"]
allowlist.load_pack("vanilla", load_lib("allowlist_vanilla"))
allowlist.load_pack("cryptid", load_lib("allowlist_cryptid"))

local lib = {
    fold_math = package.loaded["balatro_fast.lib.fold_math"],
    allowlist = allowlist,
    guards = package.loaded["balatro_fast.lib.guards"],
    presentation = package.loaded["balatro_fast.lib.presentation"],
    block_fold = package.loaded["balatro_fast.lib.block_fold"],
}

SMODS.load_file("lib/batch.lua")()
BalatroFast.batch_install(lib)

BalatroFast.bench_scenarios = load_bench("scenarios")
BalatroFast.bench_runner = load_bench("runner")
local dp = load_bench("debugplus")
if BalatroFast.config.bench_menu then
    dp.register()
end

function SMODS.current_mod.config_tab()
    local nodes = {
        create_toggle({
            label = "Enable retrigger batching",
            ref_table = BalatroFast.config,
            ref_value = "enable_batching",
        }),
        create_toggle({
            label = "Skip per-trigger UI (instant totals)",
            ref_table = BalatroFast.config,
            ref_value = "skip_per_trigger_ui",
        }),
        create_option_cycle({
            label = "Presentation",
            options = { "instant", "summary", "full" },
            opt_callback = "balatro_fast_set_presentation",
            current_option = ({ instant = 1, summary = 2, full = 3 })[BalatroFast.config.presentation] or 1,
        }),
        create_slider({
            label = "Min repetitions to batch",
            ref_table = BalatroFast.config,
            ref_value = "min_reps_to_batch",
            min = 2,
            max = 32,
            step = 1,
        }),
        { n = G.UIT.T, config = { text = "Bench: console bfast_bench list (needs DebugPlus) or use buttons below.", scale = 0.35, colour = G.C.UI.TEXT_LIGHT } },
    }
    nodes[#nodes + 1] = { n = G.UIT.T, config = { text = "Bench scenarios: see BENCHMARK_PLAN.md (DebugPlus: bfast_bench).", scale = 0.35, colour = G.C.UI.TEXT_LIGHT } }
    return { n = G.UIT.ROOT, config = { align = "cm", padding = 0.05 }, nodes = nodes }
end

G.FUNCS.balatro_fast_set_presentation = function(e)
    local opts = { "instant", "summary", "full" }
    BalatroFast.config.presentation = opts[e.to_key] or "instant"
end

G.FUNCS.balatro_fast_bench_btn = function(e)
    local id = e.config and e.config.id
    if id and BalatroFast.bench_runner then
        BalatroFast.bench_runner.run_named(id, { instant_ui = true })
    end
end