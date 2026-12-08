local function try_register()
    local ok, dpAPI = pcall(require, "debugplus-api")
    if not ok or not dpAPI.isVersionCompatible(1) then
        return false
    end
    local dp = dpAPI.registerID("Batchy")
    local runner = Batchy.bench_runner

    dp.addCommand({
        name = "batchy_bench",
        shortDesc = "Run a Batchy bench scenario",
        desc = "Usage: batchy_bench <scenario> [trace] [on|off|batch=on|batch=off]\nScenarios: batchy_bench list. Stop: batchy_bench stop\nSuite: batchy_bench suite [control] [trace] [order=on_first] [only=a,b] [skip=a,b] [on|off]\nList: batchy_bench list\nStart in a blind (hand showing) or in the shop (shop-exit jobs first, then auto blind).",
        exec = function(args)
            if args[1] == "list" then return runner.list(), "INFO" end
            if args[1] == "stop" then return runner.stop() end
            local batch = nil
            for i = 2, #args do
                local a = args[i]
                if a == "on" or a == "batch=on" or (a == "batch" and args[i + 1] == "on") then batch = true end
                if a == "off" or a == "batch=off" or (a == "batch" and args[i + 1] == "off") then batch = false end
            end
            if args[1] == "suite" then
                local extra = runner.parse_suite_console_args(args)
                extra.batch = batch
                return runner.run_suite(extra)
            end
            if not args[1] then return "Usage: batchy_bench list | suite | <scenario> [on|off]", "ERROR" end
            local extra = runner.parse_run_console_args(args)
            if batch ~= nil then extra.batch = batch end
            return runner.run_named(args[1], extra)
        end,
    })

    dp.addCommand({
        name = "batchy_batch",
        shortDesc = "Toggle batching for A/B tests",
        desc = "Usage: batchy_batch on|off|status",
        exec = function(args)
            if args[1] == "on" then Batchy.config.enable_batching = true return "batching on" end
            if args[1] == "off" then Batchy.config.enable_batching = false return "batching off" end
            return "batching=" .. tostring(Batchy.config.enable_batching)
        end,
    })
    return true
end

return { register = try_register }