return function(T)
    local check = T.check
    local root = T.root

    _G.pseudohash = function(str)
        return 0.1 + (string.byte(str, 1) or 0) * 0.001
    end
    local st = loadfile(root .. "bench/state.lua")()
    _G.G = { GAME = {
        hands = { ["Five of a Kind"] = { level = 1, mult = 8, chips = 120 } },
        pseudorandom = { seed = "OLDBENCH", hashed_seed = 0.5, shop = 0.77 },
    } }
    local snap = st.capture()
    G.GAME.hands["Five of a Kind"].level = 3
    G.GAME.pseudorandom.shop = 0.01
    st.restore(snap)
    check(G.GAME.hands["Five of a Kind"].level == 1, "restore hands level")
    check(G.GAME.pseudorandom.shop == 0.77, "restore pseudorandom stream")

    st.apply_seed("BATCHY4PATH")
    check(G.GAME.pseudorandom.seed == "BATCHY4PATH", "apply_seed sets seed")
    local h1 = G.GAME.pseudorandom.shop
    st.apply_seed("BATCHY4PATH")
    local h2 = G.GAME.pseudorandom.shop
    check(h1 == h2, "apply_seed is deterministic for streams")

    package.loaded["batchy.lib.num"] = package.loaded["batchy.lib.num"] or T.load_mod("lib/num.lua")
    _G.Batchy = { path = root }
    local R = loadfile(root .. "bench/runner.lua")()
    local l = R.score_log10("23,985")
    local ref = math.log(23985) / math.log(10)
    check(l and math.abs(l - ref) < 1e-6, "score_log10 comma plain number")
    check(R.score_log10(23985) and math.abs(R.score_log10(23985) - ref) < 1e-6, "score_log10 integer")

    Batchy.bench_scenarios = { a = {}, b = {} }
    local jobs = R.build_jobs({ "a", "b" }, { control = true })
    check(#jobs == 4 and jobs[1].control_pass == 1 and jobs[2].control_pass == 2, "control mode two vanilla passes each")

    Batchy.bench_scenarios = {
        heavy_cryptid_retrigger = {}, pathological_canvas_chain = {}, light_pair_jolly = {},
    }
    local only_jobs = R.build_jobs({ "light_pair_jolly" }, { only = { "heavy_cryptid_retrigger", "pathological_canvas_chain" } })
    check(#only_jobs == 4, "only= runs two named scenarios with both batch modes")
end