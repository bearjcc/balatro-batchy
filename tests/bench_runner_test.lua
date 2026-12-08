-- Unit tests for bench runner event-queue wait / timeout (mocked G.E_MANAGER).
return function(T)
    local check = T.check
    local root = T.root

    package.loaded["batchy.lib.num"] = package.loaded["batchy.lib.num"] or T.load_mod("lib/num.lua")
    _G.Batchy = _G.Batchy or { path = root, config = { enable_batching = true }, ui = {} }
    Batchy.path = root
    _G.sendInfoMessage = function() end
    local R = loadfile(root .. "bench/runner.lua")()

    check(R.event_blocks_progress({ blocking = false, blockable = false }) == false, "non-blocking UI event")
    check(R.event_blocks_progress({ blocking = true }) == true, "blocking event")
    check(R.event_blocks_progress({}) == true, "default event is blocking")

    _G.G = _G.G or {}
    G.E_MANAGER = { queues = { base = {} } }

    G.E_MANAGER.queues.base = { { blocking = false }, { blocking = false } }
    local n, b = R.base_queue_stats()
    check(n == 2 and b == 0, "base stats non-blocking only")
    check(R.scoring_settled(), "settled with lingering non-blocking UI")

    G.E_MANAGER.queues.base = { { blocking = false }, { blocking = true } }
    _, b = R.base_queue_stats()
    check(b == 1, "blocking counted")
    check(not R.scoring_settled(), "not settled with blocking event")

    local t = 1000
    _G.love = {
        timer = { getTime = function() return t end },
        filesystem = { getInfo = function() return false end, write = function() end },
    }
    R = loadfile(root .. "bench/runner.lua")()
    G.E_MANAGER.queues.base = { { blocking = true } }
    R.state = { phase_t = t, settle_since = nil, restore_batch = true, results = {}, mismatches = 0 }
    local settled, aborted = R.wait_settled(R.state, 60)
    check(not settled and not aborted, "still waiting under timeout")
    t = t + 61
    settled, aborted = R.wait_settled(R.state, 60)
    check(not settled and aborted, "timeout when blocking never clears")
    check(R.state == nil, "timeout_abort clears runner state")

    G.E_MANAGER.queues.base = {}
    t = 2000
    R = loadfile(root .. "bench/runner.lua")()
    _G.love.timer.getTime = function() return t end
    local state = { phase_t = t, settle_since = nil }
    settled, aborted = R.wait_settled(state, 60)
    check(not settled and not aborted, "debounce before settled")
    t = t + 0.2
    settled, aborted = R.wait_settled(state, 60)
    check(settled and not aborted, "settled after debounce")

    -- Regression: hand evaluated and SELECTING_HAND with no blocking events, but G.GAME.chips
    -- still zero (Amulet timing); bench must still log using last_hand.round_chips.
    Batchy.last_hand = {
        seq = 2, seconds = 0.05, triggers = 3, multi = 0, folded = 0, folded_reps = 0, suppressed = 0,
        round_chips = 940,
    }
    Batchy.hand_seq = 2
    Batchy.stats = nil
    G.STATE = 1
    G.STATES = { SELECTING_HAND = 1 }
    G.GAME = { chips = 0 }
    G.E_MANAGER.queues.base = { { blocking = false, blockable = false } }
    t = 3000
    _G.love.timer.getTime = function() return t end
    R = loadfile(root .. "bench/runner.lua")()
    R.state = {
        phase = "playing", seq0 = 1, chips0 = 0, phase_t = t, settle_since = nil, t_score = nil, t0 = t,
        jobs = { { name = "light", sc = { seed = "x" }, batch = false } }, i = 1,
        restore_batch = false, results = {}, mismatches = 0,
    }
    check(R.hand_scored(R.state), "hand_scored with last_hand.seq > seq0")
    check(R.chips_gt_zero(R.read_hand_score(R.state)), "read_hand_score uses round_chips snapshot")
    R.step_for_test()
    t = t + 0.2
    R.step_for_test()
    check(R.state == nil, "one-job bench finishes after playing phase with chips=0 on GAME")

    R = loadfile(root .. "bench/runner.lua")()
    check(#R.parse_skip_list("scaled_loopy,capped_nested_chain") == 2, "parse_skip_list splits names")
    Batchy.bench_scenarios = Batchy.bench_scenarios or { a = {}, b = {}, c = {} }
    local jobs = (function()
        local j = R.build_jobs({ "a", "b", "c" }, { skip = { "b" } })
        return j
    end)()
    check(#jobs == 4, "build_jobs skips one scenario x2 batch modes (got " .. #jobs .. ")")
    local saw_b = false
    for _, j in ipairs(jobs) do if j.name == "b" then saw_b = true end end
    check(not saw_b and jobs[1].name == "a" and jobs[2].name == "c", "skipped b")
end