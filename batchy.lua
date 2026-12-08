---@diagnostic disable: undefined-global
Batchy = Batchy or {}
Batchy.path = SMODS.current_mod.path

local function load_lib(name)
    local f, err = SMODS.load_file("lib/" .. name .. ".lua")
    if not f then error("Batchy: " .. tostring(err)) end
    return f()
end

local function load_bench(name)
    local f, err = SMODS.load_file("bench/" .. name .. ".lua")
    if not f then error("Batchy bench: " .. tostring(err)) end
    return f()
end

SMODS.current_mod.config = SMODS.current_mod.config or {}
local cfg = SMODS.current_mod.config
if cfg.enable_batching == nil then cfg.enable_batching = true end
if cfg.min_reps_to_batch == nil then cfg.min_reps_to_batch = 2 end
if cfg.presentation == nil then cfg.presentation = "instant" end
if cfg.skip_per_trigger_ui == nil then cfg.skip_per_trigger_ui = true end
if cfg.bench_menu == nil then cfg.bench_menu = true end
if cfg.log_hands == nil then cfg.log_hands = true end

Batchy.config = SMODS.current_mod.config

package.loaded["batchy.lib.num"] = load_lib("num")
package.loaded["batchy.lib.fold_math"] = load_lib("fold_math")
package.loaded["batchy.lib.guards"] = load_lib("guards")
package.loaded["batchy.lib.presentation"] = load_lib("presentation")
package.loaded["batchy.lib.allowlist"] = load_lib("allowlist")
package.loaded["batchy.lib.block_fold"] = load_lib("block_fold")

local allowlist = package.loaded["batchy.lib.allowlist"]
allowlist.load_pack("vanilla", load_lib("allowlist_vanilla"))
allowlist.load_pack("cryptid", load_lib("allowlist_cryptid"))

local lib = {
    fold_math = package.loaded["batchy.lib.fold_math"],
    allowlist = allowlist,
    guards = package.loaded["batchy.lib.guards"],
    presentation = package.loaded["batchy.lib.presentation"],
    block_fold = package.loaded["batchy.lib.block_fold"],
}

SMODS.load_file("lib/batch.lua")()
Batchy.batch_install(lib)
local consumable_batch = load_lib("consumable_batch")
consumable_batch.install()
Batchy.consumable_batch = consumable_batch

Batchy.bench_scenarios = load_bench("scenarios")
Batchy.bench_runner = load_bench("runner")
local dp = load_bench("debugplus")
if Batchy.config.bench_menu then
    dp.register()
end

Batchy.ui = Batchy.ui or { status = "" }

local PRESENTATIONS = { "instant", "summary", "full" }
local MIN_REPS_OPTIONS = { "2", "3", "4", "6", "8", "16", "32" }

local function text_row(text, scale, colour)
    return { n = G.UIT.R, config = { align = "cm", padding = 0.02 }, nodes = {
        { n = G.UIT.T, config = { text = text, scale = scale or 0.28, colour = colour or G.C.UI.TEXT_LIGHT } },
    } }
end

local function bench_button(label, which, colour)
    return UIBox_button({
        col = true, label = { label }, button = "batchy_bench_btn",
        id = which, ref_table = { scenario = which },
        minw = 1.75, minh = 0.5, scale = 0.3, colour = colour or G.C.BLUE, padding = 0.04,
    })
end

local function button_row(...)
    return { n = G.UIT.R, config = { align = "cm", padding = 0.04 }, nodes = { ... } }
end

-- Kept narrow on purpose: everything sits in one column <= ~6.5 units wide so the modal fits
-- a 1024-px-wide window. Help text is split into short rows (UI text nodes do not wrap).
function SMODS.current_mod.config_tab()
    local cur_min = 1
    for i, v in ipairs(MIN_REPS_OPTIONS) do
        if v == tostring(Batchy.config.min_reps_to_batch) then cur_min = i end
    end
    local cur_pres = 1
    for i, v in ipairs(PRESENTATIONS) do
        if v == Batchy.config.presentation then cur_pres = i end
    end
    return { n = G.UIT.ROOT, config = { align = "cm", padding = 0.05, colour = G.C.CLEAR }, nodes = {
        { n = G.UIT.C, config = { align = "cm", padding = 0.03 }, nodes = {
            text_row("Batchy", 0.45),
            create_toggle({ label = "Batch retriggers", ref_table = Batchy.config, ref_value = "enable_batching", w = 3, label_scale = 0.35 }),
            create_toggle({ label = "Skip per-trigger UI", ref_table = Batchy.config, ref_value = "skip_per_trigger_ui", w = 3, label_scale = 0.35 }),
            create_option_cycle({
                label = "Presentation", options = PRESENTATIONS, opt_callback = "batchy_set_presentation",
                current_option = cur_pres, w = 3, scale = 0.7,
            }),
            create_option_cycle({
                label = "Min triggers to batch", options = MIN_REPS_OPTIONS, opt_callback = "batchy_set_min_reps",
                current_option = cur_min, w = 1.6, scale = 0.7,
            }),
            text_row("instant: no per-trigger UI for batched blocks"),
            text_row("summary: one 'xN' pop per batched block"),
            text_row("full: vanilla animations (no batching)"),
            { n = G.UIT.R, config = { align = "cm", minh = 0.12 }, nodes = {} },
            text_row("Bench from shop or in-blind (hand showing):", 0.28),
            button_row(bench_button("Light", "light_pair_jolly"), bench_button("Medium", "medium_hack_red"), bench_button("Heavy", "heavy_cryptid_retrigger")),
            button_row(bench_button("Canvas", "pathological_canvas_chain"), bench_button("Loopy", "scaled_loopy"), bench_button("Nested", "capped_nested_chain")),
            button_row(bench_button("Gold UI", "unfoldable_golden_ticket"), bench_button("Steel 30", "held_steel_mime_30"), bench_button("Baron 50", "held_baron_kings_50")),
            button_row(bench_button("Run suite", "suite", G.C.GREEN)),
            { n = G.UIT.R, config = { align = "cm", padding = 0.03 }, nodes = {
                { n = G.UIT.T, config = { ref_table = Batchy.ui, ref_value = "status", scale = 0.28, colour = G.C.UI.TEXT_LIGHT } },
            } },
            text_row("Results: batchy_bench.log (save dir)", 0.24),
            text_row("Console (DebugPlus): batchy_bench list", 0.24),
        } },
    } }
end

G.FUNCS.batchy_set_presentation = function(e)
    Batchy.config.presentation = PRESENTATIONS[e.to_key] or "instant"
end

G.FUNCS.batchy_set_min_reps = function(e)
    Batchy.config.min_reps_to_batch = tonumber(MIN_REPS_OPTIONS[e.to_key]) or 2
end

-- Bench buttons: scenario name (or "suite") arrives via the button's id / ref_table.
G.FUNCS.batchy_bench_btn = function(e)
    local cfgnode = e and e.config or {}
    local which = (cfgnode.ref_table and cfgnode.ref_table.scenario) or cfgnode.id
    local ok, msg = Batchy.bench_runner.start_from_ui(which)
    Batchy.ui.status = msg or ""
    if not ok then Batchy.bench_runner.notify(msg) end
end
