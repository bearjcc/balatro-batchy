-- Shop-start bench: job filtering, ordering, Perkeo eval_card counter.
return function(T)
    local check = T.check
    local root = T.root

    package.loaded["batchy.lib.num"] = package.loaded["batchy.lib.num"] or T.load_mod("lib/num.lua")
    _G.Batchy = _G.Batchy or { path = root, config = { enable_batching = true }, ui = {} }
    Batchy.path = root
    _G.sendInfoMessage = function() end

    local R = loadfile(root .. "bench/runner.lua")()
    local counters = loadfile(root .. "bench/counters.lua")()

    Batchy.bench_scenarios = {
        shop_a = { bench_shop_exit = true, seed = "A" },
        blind_b = { seed = "B" },
        shop_c = { bench_shop_exit = true, seed = "C" },
    }

    local jobs, _, skipped = R.build_jobs({ "shop_a", "blind_b", "shop_c" }, { start_context = "blind" })
    check(#jobs == 2, "blind start omits shop scenarios from jobs (got " .. #jobs .. ")")
    check(#skipped == 2, "skipped_shop lists both shop scenarios (got " .. #skipped .. ")")

    local jobs_shop, _, skipped2 = R.build_jobs({ "shop_a", "blind_b", "shop_c" }, { start_context = "shop" })
    check(#skipped2 == 0, "shop start keeps all jobs")
    check(#jobs_shop == 6, "shop suite six jobs off/on (got " .. #jobs_shop .. ")")
    check(jobs_shop[1].name == "shop_a" and jobs_shop[2].name == "shop_c" and jobs_shop[1].batch == false, "shop block off passes first")
    local first_blind = nil
    for i, j in ipairs(jobs_shop) do if j.name == "blind_b" then first_blind = i; break end end
    check(first_blind == 5, "blind_b starts after shop_a and shop_c off/on pairs (idx " .. tostring(first_blind) .. ")")

    check(R.is_shop_scenario({ bench_shop_exit = true }), "is_shop_scenario true")
    check(not R.is_shop_scenario({}), "is_shop_scenario false")

    local perkeo_card = {
        config = { center = { key = "j_perkeo" } },
        ability = { name = "Perkeo" },
    }
    local other = {
        config = { center = { key = "j_jolly" } },
        ability = { name = "Jolly Joker" },
    }
    _G.eval_card = function(card, context)
        if card == perkeo_card and context.ending_shop and not context.retrigger_joker_check then
            return { jokers = { card = card } }
        end
        return {}
    end
    counters.install()
    counters.reset()
    _G.eval_card(perkeo_card, { ending_shop = true })
    _G.eval_card(perkeo_card, { ending_shop = true, retrigger_joker_check = true })
    _G.eval_card(other, { ending_shop = true })
    local m = counters.read()
    check(m.perkeo_triggers == 1, "perkeo_triggers counts ending_shop eval (got " .. m.perkeo_triggers .. ")")
    check(m.perkeo_retrigger_checks == 1, "perkeo_retrigger_checks counts retrigger_joker_check pass")
    counters.uninstall()
    check(_G.eval_card ~= nil, "eval_card restored after uninstall")
end