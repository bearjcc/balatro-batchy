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
        dollars = 4,
        current_round = { hands_left = 3, discards_left = 2 },
    } }
    local snap = st.capture()
    local hands_ref = G.GAME.hands
    local round_ref = G.GAME.current_round
    G.GAME.hands["Five of a Kind"].level = 3
    G.GAME.pseudorandom.shop = 0.01
    G.GAME.dollars = 88
    G.GAME.current_round.hands_left = 0
    st.restore(snap)
    check(G.GAME.hands["Five of a Kind"].level == 1, "restore hands level")
    check(G.GAME.pseudorandom.shop == 0.77, "restore pseudorandom stream")
    check(G.GAME.dollars == 4, "restore dollars (golden ticket leak guard)")
    check(G.GAME.current_round.hands_left == 3, "restore current_round")
    check(G.GAME.hands == hands_ref, "restore keeps hands table identity")
    check(G.GAME.current_round == round_ref, "restore keeps current_round table identity")

    local Back = {}
    Back.__index = Back
    function Back:calculate() return "black" end
    local back = setmetatable({ key = "b_black", name = "Black Deck" }, Back)
    _G.G = { GAME = {
        hands = {},
        dollars = 5,
        selected_back = back,
        selected_back_key = "b_black",
    } }
    local game_ref = G.GAME
    snap = st.capture()
    check(snap.game.selected_back == nil, "capture skips selected_back instance")
    G.GAME.dollars = 200
    st.restore(snap)
    check(G.GAME == game_ref, "restore never replaces G.GAME table")
    check(G.GAME.selected_back == back, "restore does not replace selected_back instance")
    check(G.GAME.selected_back:calculate() == "black", "selected_back methods intact after restore")
    check(G.GAME.dollars == 5, "restore dollars with live objects present")

    _G.G = {
        jokers = { config = { card_limit = 5, highlighted_limit = 5 } },
        hand = { config = { card_limit = 8, highlighted_limit = 5 } },
        consumeables = { config = { card_limit = 2 } },
        play = { config = { card_limit = 5 } },
        discard = { config = { card_limit = 500 } },
        deck = { config = { card_limit = 52 } },
        GAME = { hands = {}, dollars = 0 },
    }
    snap = st.capture()
    G.jokers.config.card_limit = 50
    G.hand.config.card_limit = 50
    G.hand.config.highlighted_limit = 52
    st.restore(snap)
    check(G.jokers.config.card_limit == 5, "restore jokers card_limit (stencil slots)")
    check(G.hand.config.card_limit == 8, "restore hand card_limit after held scenarios")
    check(G.hand.config.highlighted_limit == 5, "restore hand highlighted_limit after whole-deck scenario")

    _G.G = { GAME = {
        hands = { ["Five of a Kind"] = { level = 1, mult = 8, chips = 120 } },
        pseudorandom = { seed = "OLDBENCH", hashed_seed = 0.5, shop = 0.77 },
        dollars = 4,
        current_round = { hands_left = 3, discards_left = 2 },
    } }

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

    check(R.env_dollars_close(4, 4) and R.env_dollars_close(4, 4.0), "env_dollars_close equal")
    check(not R.env_dollars_close(4, 99), "env_dollars_close detects leak")

    Batchy.bench_scenarios = {
        canvas = { seed = "x" },
        leak_note = { bench_skip = true },
    }
    local suite_jobs = R.build_jobs({ "canvas", "leak_note" }, {})
    check(#suite_jobs == 2, "bench_skip scenarios omitted from suite jobs")

    local specs = R.standard_deck_specs()
    check(#specs == 52, "standard_deck_specs is 52 cards")

    Batchy.bench_scenarios = { plain = { jokers = { "j_jolly" }, needs_cryptid = false } }
    _G.SMODS = { Mods = { Cryptid = true }, create_card = function() return { ability = { extra = {}, immutable = {} }, add_to_deck = function() end, config = { center = { key = "x" } } } end }
    local sc = { jokers = { "j_jolly" } }
    R.ensure_suite_chad(sc)
    check(sc.jokers[2] == "j_cry_chad", "ensure_suite_chad inserts Chad at slot 2")
    check(sc.joker_vars.j_cry_chad.extra.retriggers == 25, "Chad retriggers set to cap 25")
end