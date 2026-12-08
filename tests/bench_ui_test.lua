-- Loads the real batchy.lua with a stubbed Steamodded/game and exercises the config tab,
-- bench buttons and the runner state machine.
return function(T)
    local check = T.check
    local root = T.root

    _G.Batchy = nil -- fresh mod state (earlier tests leave hooks installed)
    local events = {}
    local played = 0
    local force_mismatch = false
    _G.percent, _G.percent_delta = 0, 0.08
    _G.hand_chips, _G.mult = 0, 0
    _G.SMODS = {
        current_mod = { path = root, config = {} },
        load_file = function(rel) return loadfile(root .. rel) end,
        score_card = function() end,
        Mods = { Cryptid = {} },
        create_card = function(a) return { key = a.key, ability = { extra = {} }, add_to_deck = function() end, remove = function() end } end,
    }
    local jokers_added, cards_added = {}, {}
    local known = {}
    for line in io.lines(root .. "tests/known_keys.txt") do
        if line:sub(1, 1) ~= "#" and line ~= "" then known[line] = true end
    end
    for k in pairs(known) do G_CENTERS_SEED = G_CENTERS_SEED or {}; G_CENTERS_SEED[k] = {} end
    _G.G = {
        C = { FILTER = {}, UI = { TEXT_LIGHT = {} }, BLUE = {}, GREEN = {}, CLEAR = {} },
        UIT = { ROOT = "ROOT", R = "R", C = "C", T = "T", B = "B", O = "O" },
        STAGES = { RUN = "run" }, STAGE = "main_menu",
        STATES = { SELECTING_HAND = 1, HAND_PLAYED = 2 }, STATE = 1,
        FUNCS = {},
        GAME = {
            blind = { chips = 0 }, current_round = {}, chips = 0,
            pseudorandom = { seed = "TEST" },
            hands = { Pair = { level = 1, mult = 2, chips = 10 } },
        },
        P_CENTERS = setmetatable({}, { __index = function(_, k) return G_CENTERS_SEED and G_CENTERS_SEED[k] end }),
        P_SEALS = { Red = {}, Blue = {}, Gold = {}, Purple = {} },
        P_CARDS = setmetatable({}, { __index = function() return {} end }),
        jokers = { cards = {}, config = { card_limit = 5 }, emplace = function(self, c) self.cards[#self.cards + 1] = c end },
        hand = { cards = {}, highlighted = {}, config = { card_limit = 8 },
                 add_to_highlighted = function(self, c) self.highlighted[#self.highlighted + 1] = c end },
        play = {},
        E_MANAGER = { add_event = function(_, ev) events[#events + 1] = ev end },
    }
    function Event(t) return t end
    function create_toggle(a) return { n = "R", kind = "toggle", label = a.label, w = a.w } end
    function create_option_cycle(a) return { n = "R", kind = "cycle", label = a.label, options = a.options, cb = a.opt_callback } end
    function UIBox_button(a) return { n = "C", kind = "button", label = a.label[1], id = a.id, ref_table = a.ref_table, minw = a.minw } end
    function create_playing_card(init)
        local c = { init = init, remove = function() end, set_edition = function() end, set_seal = function() end }
        G.hand.cards[#G.hand.cards + 1] = c
        return c
    end
    G.FUNCS.exit_overlay_menu = function() G.OVERLAY_MENU = nil end
    G.FUNCS.evaluate_play = function() end
    G.FUNCS.play_cards_from_highlighted = function()
        played = played + 1
        G.STATE = G.STATES.HAND_PLAYED
        G.FUNCS.evaluate_play()
        G.GAME.chips = (force_mismatch and Batchy.config.enable_batching) and 999 or 12345
        G.STATE = G.STATES.SELECTING_HAND
    end
    local logged = {}
    _G.sendInfoMessage = function(m) logged[#logged + 1] = m end
    local bench_t = 0
    _G.love = {
        timer = { getTime = function() bench_t = bench_t + 0.2; return bench_t end },
        filesystem = {
            getInfo = function() return false end,
            read = function() return "" end,
            write = function() end,
        },
    }

    local f, err = loadfile(root .. "batchy.lua")
    check(f ~= nil, "batchy.lua parses: " .. tostring(err))
    if not f then return end
    f()
    check(Batchy.config.min_reps_to_batch == 2, "default min repetitions is 2")
    check(Batchy.bench_scenarios.scaled_loopy ~= nil, "scaled_loopy scenario registered")
    local sc = Batchy.bench_scenarios.scaled_loopy
    check(sc.joker_vars.j_cry_loopy.extra.retrigger == 40, "Loopy scaled to its cap (40)")

    -- every key the scenarios use must exist in the real game (known_keys.txt: vanilla + Cryptid)
    local ranks = { ["2"] = 1, ["3"] = 1, ["4"] = 1, ["5"] = 1, ["6"] = 1, ["7"] = 1, ["8"] = 1, ["9"] = 1, T = 1, J = 1, Q = 1, K = 1, A = 1 }
    local suits = { S = 1, H = 1, C = 1, D = 1 }
    for name, scn in pairs(Batchy.bench_scenarios) do
        for _, jk in ipairs(scn.jokers or {}) do check(known[jk], "scenario " .. name .. ": joker key exists: " .. jk) end
        for jk in pairs(scn.joker_vars or {}) do
            local listed = false
            for _, x in ipairs(scn.jokers) do if x == jk then listed = true end end
            check(listed and known[jk], "scenario " .. name .. ": joker_vars key is a listed, real joker: " .. jk)
        end
        for i, spec in ipairs(scn.hand or {}) do
            if spec.enhancement then check(known[spec.enhancement], name .. " card " .. i .. " enhancement exists: " .. spec.enhancement) end
            if spec.edition then check(known[spec.edition], name .. " card " .. i .. " edition exists: " .. spec.edition) end
            if spec.seal then check(G.P_SEALS[spec.seal], name .. " card " .. i .. " seal exists: " .. spec.seal) end
            check(ranks[spec.rank] and suits[spec.suit], name .. " card " .. i .. " rank/suit valid")
        end
        check(#Batchy.bench_runner.validate(scn) == 0, "scenario " .. name .. " validates against the (stub) game")
    end
    check(Batchy.bench_scenarios.unfoldable_golden_ticket.jokers[2] == "j_ticket", "Golden Ticket uses its real key j_ticket")
    do
        local bad = Batchy.bench_runner.validate({ jokers = { "j_golden_ticket", "j_nope" }, hand = { { rank = "2", suit = "S", enhancement = "m_nope" } } })
        check(#bad == 3, "validate lists every bad key (got " .. #bad .. ": " .. table.concat(bad, ", ") .. ")")
    end

    -- config tab: narrow layout, six bench buttons, short help rows
    local tab = SMODS.current_mod.config_tab()
    local buttons, texts, widest = {}, {}, 0
    local function walk(n)
        if type(n) ~= "table" then return end
        if n.kind == "button" then buttons[#buttons + 1] = n end
        if n.config and n.config.text then
            texts[#texts + 1] = n.config.text
            widest = math.max(widest, #n.config.text * (n.config.scale or 0.3))
        end
        for _, c in ipairs(n.nodes or {}) do walk(c) end
        if n.kind == nil and n.n == nil then for _, c in ipairs(n) do walk(c) end end
    end
    walk(tab)
    check(#buttons == 10, "bench buttons present (got " .. #buttons .. ")")
    local ids = {}
    for _, b in ipairs(buttons) do ids[b.id] = b.ref_table.scenario end
    for _, want in ipairs({
        "light_pair_jolly", "medium_hack_red", "heavy_cryptid_retrigger", "pathological_canvas_chain",
        "scaled_loopy", "capped_nested_chain", "unfoldable_golden_ticket",
        "held_steel_mime_30", "held_baron_kings_50", "suite",
    }) do
        check(ids[want] == want, "button wired for " .. want)
    end
    local maxlen = 0
    for _, t in ipairs(texts) do maxlen = math.max(maxlen, #t) end
    check(maxlen <= 46, "help text rows are short (longest " .. maxlen .. " chars)")
    check(widest <= 14, "widest text row estimate fits the modal (" .. widest .. ")")

    -- buttons outside a run / blind give an on-screen status message
    local btn = G.FUNCS.batchy_bench_btn
    btn({ config = { ref_table = { scenario = "suite" }, id = "suite" } })
    check(Batchy.ui.status:find("shop") or Batchy.ui.status:find("blind"), "not in run => start hint: " .. tostring(Batchy.ui.status))
    G.STAGE = "run"; G.STATE = G.STATES.HAND_PLAYED
    btn({ config = { ref_table = { scenario = "suite" } } })
    check(Batchy.ui.status:find("blind") or Batchy.ui.status:find("shop"), "not playable => clear message: " .. tostring(Batchy.ui.status))
    check(#events == 0 and Batchy.bench_runner.state == nil, "nothing started when not in a blind")

    -- in a blind: single scenario runs batch off then on, and finishes
    G.STATE = G.STATES.SELECTING_HAND
    G.OVERLAY_MENU = {}
    btn({ config = { ref_table = { scenario = "light_pair_jolly" } } })
    check(G.OVERLAY_MENU == nil, "overlay menu closed so the game un-pauses")
    check(#events == 1 and Batchy.bench_runner.state ~= nil, "bench state machine registered")
    local guard = 0
    while Batchy.bench_runner.state and guard < 50 do
        guard = guard + 1
        if events[1].func() then break end
    end
    check(played == 2, "light scenario played twice (off, on) - got " .. played)
    check(Batchy.config.enable_batching == true, "batching setting restored after bench")
    check(Batchy.ui.status:find("Bench done"), "completion status: " .. tostring(Batchy.ui.status))
    local lines = 0
    for _, l in ipairs(logged) do
        if l:find("bench:", 1, true) and l:find("scenario=light_pair_jolly", 1, true) and l:find("| check=", 1, true) then
            lines = lines + 1
        end
    end
    check(lines == 2, "two bench result lines logged (got " .. lines .. ")")
    check(Batchy.hand_seq == 2, "evaluate_play hook counted two hands")

    -- console path rejects outside a blind
    G.STATE = G.STATES.HAND_PLAYED
    local msg, lvl = Batchy.bench_runner.run_named("scaled_loopy", {})
    check(lvl == "ERROR" and msg and (msg:find("hand showing") or msg:find("shop")), "console run outside playable state: " .. tostring(msg))
    -- cryptid-only scenario without Cryptid
    G.STATE = G.STATES.SELECTING_HAND; SMODS.Mods = {}
    msg, lvl = Batchy.bench_runner.run_named("scaled_loopy", {})
    check(lvl == "ERROR" and msg:find("needs Cryptid"), "Cryptid scenario without Cryptid errors clearly")

    -- a batched score that differs from the vanilla one is flagged loudly
    G.STATE = G.STATES.SELECTING_HAND
    local function run_pair()
        for i = #logged, 1, -1 do logged[i] = nil end
        local m, l = Batchy.bench_runner.run_named("light_pair_jolly", {})
        check(l == "INFO", "bench starts: " .. tostring(m))
        local ev = events[#events]
        local g = 0
        while Batchy.bench_runner.state and g < 50 do g = g + 1; if ev.func() then break end end
    end
    run_pair()
    local oks = 0
    for _, l in ipairs(logged) do if l:find("check=OK", 1, true) then oks = oks + 1 end end
    check(oks == 1, "matching scores log check=OK for the batched run (got " .. oks .. ")")
    force_mismatch = true
    run_pair()
    local mm = false
    for _, l in ipairs(logged) do if l:find("MISMATCH", 1, true) then mm = true end end
    check(mm, "differing scores log MISMATCH")
    check(Batchy.ui.status:find("MISMATCH"), "status line shows MISMATCH: " .. tostring(Batchy.ui.status))
    check(Batchy.bench_runner.state == nil, "bench finished after mismatch run")

    -- unknown keys: refused up front with every bad key named, nothing started
    G.STAGE = "run"; G.STATE = G.STATES.SELECTING_HAND
    Batchy.bench_scenarios.__bad = { jokers = { "j_golden_ticket", "j_nope" }, hand = {} }
    local okb, msgb = Batchy.bench_runner.start({ "__bad" }, {})
    Batchy.bench_scenarios.__bad = nil
    check(okb == false and msgb:find("j_golden_ticket", 1, true) and msgb:find("j_nope", 1, true), "start refuses with all bad keys listed: " .. tostring(msgb))
    check(Batchy.bench_runner.state == nil, "nothing started for a scenario with bad keys")

    -- blocking base-queue events stall the next hand; lingering non-blocking UI does not
    G.STAGE = "run"; G.STATE = G.STATES.SELECTING_HAND
    G.E_MANAGER.queues = { base = { { blocking = true } } }
    local before = played
    Batchy.bench_runner.run_named("light_pair_jolly", {})
    local ev2 = events[#events]
    for _ = 1, 5 do ev2.func() end
    check(played == before, "blocking event queue: no hand played yet")
    Batchy.bench_runner.stop()
    check(Batchy.bench_runner.state == nil, "stop() ends the bench")

    G.E_MANAGER.queues = { base = { { blocking = false, blockable = false } } }
    btn({ config = { ref_table = { scenario = "light_pair_jolly" } } })
    ev2 = events[#events]
    guard = 0
    while Batchy.bench_runner.state and guard < 50 do
        guard = guard + 1
        if ev2.func() then break end
    end
    check(played > before, "non-blocking lingering events still allow bench play")
    G.E_MANAGER.queues = nil
end
