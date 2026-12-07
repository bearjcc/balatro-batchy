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
        desc = "Usage: bfast_bench <scenario> [batch on|off]\nScenarios: light_pair_jolly, medium_hack_red, heavy_cryptid_retrigger, pathological_canvas_chain\nSuite: bfast_bench suite\nList: bfast_bench list",
        exec = function(args)
            if args[1] == "list" then return runner.list(), "INFO" end
            if args[1] == "suite" then return runner.run_suite({ instant_ui = true }) end
            local batch = nil
            if args[2] == "on" then batch = true end
            if args[2] == "off" then batch = false end
            return runner.run_named(args[1], { batch = batch, instant_ui = true })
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