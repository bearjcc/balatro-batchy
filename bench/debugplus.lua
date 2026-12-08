local function try_register()
    local ok, dpAPI = pcall(require, "debugplus-api")
    if not ok or not dpAPI.isVersionCompatible(1) then
        return false
    end
    local dp = dpAPI.registerID("BalatroFast")
    local runner = BalatroFast.bench_runner

    dp.addCommand({
        name = "bfast_bench",
        shortDesc = "Run a BalatroFast bench scenario",
        desc = "Usage: bfast_bench <scenario> [on|off]\nScenarios: light_pair_jolly, medium_hack_red, heavy_cryptid_retrigger, pathological_canvas_chain, scaled_loopy\nSuite: bfast_bench suite\nList: bfast_bench list\nMust be run in a blind with your hand showing. Without on/off each scenario runs batch off then on. Hands play out for real; results land in balatro_fast_bench.log.",
        exec = function(args)
            if args[1] == "list" then return runner.list(), "INFO" end
            local batch = nil
            if args[2] == "on" or (args[2] == "batch" and args[3] == "on") then batch = true end
            if args[2] == "off" or (args[2] == "batch" and args[3] == "off") then batch = false end
            if args[1] == "suite" then return runner.run_suite({ batch = batch }) end
            if not args[1] then return "Usage: bfast_bench list | suite | <scenario> [on|off]", "ERROR" end
            return runner.run_named(args[1], { batch = batch })
        end,
    })

    dp.addCommand({
        name = "bfast_batch",
        shortDesc = "Toggle batching for A/B tests",
        desc = "Usage: bfast_batch on|off|status",
        exec = function(args)
            if args[1] == "on" then BalatroFast.config.enable_batching = true return "batching on" end
            if args[1] == "off" then BalatroFast.config.enable_batching = false return "batching off" end
            return "batching=" .. tostring(BalatroFast.config.enable_batching)
        end,
    })
    return true
end

return { register = try_register }