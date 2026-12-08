-- Unit tests for bench runner event-queue wait / timeout (mocked G.E_MANAGER).
return function(T)
    local check = T.check
    local root = T.root

    package.loaded["batchy.lib.num"] = package.loaded["batchy.lib.num"] or T.load_mod("lib/num.lua")
    _G.Batchy = _G.Batchy or { config = { enable_batching = true }, ui = {} }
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
end