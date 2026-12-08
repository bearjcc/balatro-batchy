-- Bench runner. Builds a named scenario in the current blind (jokers + hand), plays it through
-- the game's real play flow, and logs end-to-end time, evaluate_play time, fold stats and the
-- resulting score for batching on vs off.
local M = {}

local LOG_FILE = "batchy_bench.log"
M.suite_names = { "light_pair_jolly", "medium_hack_red", "heavy_cryptid_retrigger", "pathological_canvas_chain", "scaled_loopy", "capped_nested_chain", "unfoldable_golden_ticket" }

local function now()
    if love and love.timer and love.timer.getTime then return love.timer.getTime() end
    return os.clock()
end

local Num = require("batchy.lib.num")

local function info(msg)
    if type(sendInfoMessage) == "function" then sendInfoMessage(msg, "Batchy") else print(msg) end
end

local function log_line(s)
    info("bench: " .. s)
    if not love or not love.filesystem then
        print(s)
        return
    end
    local prior = ""
    if love.filesystem.getInfo(LOG_FILE) then
        prior = love.filesystem.read(LOG_FILE) or ""
    end
    love.filesystem.write(LOG_FILE, prior .. s .. "\n")
end

function M.bench_log_path()
    if love and love.filesystem then
        return love.filesystem.getSaveDirectory() .. "/" .. LOG_FILE
    end
    return LOG_FILE
end

-- true, or false + a message fit for showing on screen
function M.in_blind()
    if not (G and G.STAGE == G.STAGES.RUN and G.GAME and G.GAME.blind and G.hand and G.jokers) then
        return false, "Not in a run. Start a run and enter a blind first."
    end
    if G.STATE ~= G.STATES.SELECTING_HAND then
        return false, "Not in a blind. Enter a blind and wait for your hand."
    end
    if G.GAME.blind.in_blind == false then
        return false, "Not in a blind. Enter a blind and wait for your hand."
    end
    return true
end

-- On-screen message. The status line in the config tab is the main channel; this covers the
-- case where the overlay menu is closed.
function M.notify(msg)
    info(msg)
    if type(attention_text) == "function" and G and G.play then
        pcall(attention_text, { text = msg, scale = 0.6, hold = 3, align = "cm", offset = { x = 0, y = -2.5 }, major = G.play })
    end
end

local function big(n)
    if type(to_big) == "function" then return to_big(n) end
    return n
end

-- A blind no scenario can beat (capped chains reach well past 1e308), so the round never ends.
local function unbeatable()
    if type(to_big) == "function" then
        local ok, v = pcall(function() return to_big(10):pow(1000000) end)
        if ok and v then return v end
    end
    return 1e300
end

local function score_log10(v)
    local ok, r = pcall(function()
        if type(v) == "table" and v.log10 then
            local l = tonumber(tostring(v:log10()))
            if l then return l end
        end
        -- Amulet prints big values as "1.762e3,181"
        local m, e = tostring(v):match("^([%d%.]+)e([%d,]+)$")
        if m and e then return math.log(tonumber(m), 10) + tonumber((e:gsub(",", ""))) end
        local n = tonumber(tostring(v))
        if n and n > 0 then return math.log(n, 10) end
    end)
    return ok and r or nil
end

-- The game queues the final chips update, hand draw and state change as events. Reading the
-- score or starting the next hand before the base queue drains races with them (stale chips get
-- added after we reset them, or the next play is ignored).
local function events_idle()
    local ok, idle = pcall(function()
        local q = G.E_MANAGER and G.E_MANAGER.queues and G.E_MANAGER.queues.base
        if not q then return true end
        return #q == 0
    end)
    if ok then return idle end
    return true
end

local function chips_positive()
    local c = G.GAME.chips
    local ok, r = pcall(function()
        if type(c) == "number" then return c > 0 end
        if type(to_big) == "function" then return to_big(0) < c end
        return (tonumber(tostring(c)) or 0) > 0
    end)
    if ok then return r end
    return tostring(c) ~= "0"
end

local function clear_run_areas()
    if G.hand then G.hand.highlighted = {} end
    if G.jokers and G.jokers.cards then
        for i = #G.jokers.cards, 1, -1 do
            local c = G.jokers.cards[i]
            if c.remove_from_deck then c:remove_from_deck() end
            c:remove()
        end
    end
    if G.hand and G.hand.cards then
        for i = #G.hand.cards, 1, -1 do G.hand.cards[i]:remove() end
    end
end

local function spawn_joker(key, extra)
    local center = G.P_CENTERS[key]
    if not center then return nil, "unknown joker key " .. key end
    local card = SMODS.create_card({ key = key, area = G.jokers, skip_materialize = true, no_edition = true })
    if not card then return nil, "could not create " .. key end
    if extra and card.ability and type(card.ability.extra) == "table" then
        for k, v in pairs(extra) do card.ability.extra[k] = v end
    end
    card:add_to_deck()
    G.jokers:emplace(card)
    return card
end

local function spawn_playing_card(spec)
    local front = G.P_CARDS[spec.suit .. "_" .. spec.rank]
    if not front then return nil, "no such card " .. tostring(spec.suit) .. "_" .. tostring(spec.rank) end
    local center = (spec.enhancement and G.P_CENTERS[spec.enhancement]) or G.P_CENTERS.c_base
    local card = create_playing_card({ front = front, center = center }, G.hand, true, true)
    if spec.edition then card:set_edition(spec.edition, true, true) end
    if spec.seal then card:set_seal(spec.seal, true, true) end
    return card
end

-- Build the scenario in the current blind and make the played cards highlighted.
function M.apply_scenario(sc)
    local bad = M.validate(sc)
    if #bad > 0 then return false, "unknown keys: " .. table.concat(bad, ", ") end
    clear_run_areas()
    if sc.seed and G.GAME.pseudorandom then G.GAME.pseudorandom.seed = sc.seed end
    -- keep the blind unwinnable and hands/discards plentiful so the bench never ends the round
    G.GAME.chips = big(0)
    G.GAME.blind.chips = unbeatable()
    G.GAME.current_round.hands_left = 99
    G.GAME.current_round.discards_left = 99
    local need = #(sc.jokers or {}) + 1
    if G.jokers.config.card_limit < need then G.jokers.config.card_limit = need end
    if G.hand.config.card_limit < #(sc.hand or {}) then G.hand.config.card_limit = #sc.hand end

    for _, key in ipairs(sc.jokers or {}) do
        local vars = sc.joker_vars and sc.joker_vars[key]
        local c, err = spawn_joker(key, vars and vars.extra)
        if not c then return false, err end
    end
    for _, spec in ipairs(sc.hand or {}) do
        local c, err = spawn_playing_card(spec)
        if not c then return false, err end
    end
    for _, idx in ipairs(sc.played_indices or { 1, 2 }) do
        local c = G.hand.cards[idx]
        if c then G.hand:add_to_highlighted(c, true) end
    end
    return true
end

-- Every key a scenario uses, checked against the running game. Returns a list of problems.
function M.validate(sc)
    local bad = {}
    local seen = {}
    local function need(tbl, key, what)
        if key == nil then return end
        if not (tbl and tbl[key]) and not seen[what .. key] then
            seen[what .. key] = true
            bad[#bad + 1] = what .. " " .. tostring(key)
        end
    end
    local centers = G and G.P_CENTERS
    for _, k in ipairs(sc.jokers or {}) do need(centers, k, "joker") end
    for _, spec in ipairs(sc.hand or {}) do
        if spec.enhancement then need(centers, spec.enhancement, "enhancement") end
        if spec.edition then need(centers, spec.edition, "edition") end
        if spec.seal and G.P_SEALS then need(G.P_SEALS, spec.seal, "seal") end
        if G.P_CARDS then need(G.P_CARDS, tostring(spec.suit) .. "_" .. tostring(spec.rank), "card") end
    end
    for k in pairs(sc.joker_vars or {}) do need(centers, k, "joker_vars joker") end
    return bad
end

function M.available(name)
    local sc = Batchy.bench_scenarios[name]
    if not sc then return false, "Unknown scenario: " .. tostring(name) end
    if sc.needs_cryptid and not (SMODS.Mods and SMODS.Mods.Cryptid) then
        return false, name .. " needs Cryptid."
    end
    return true, sc
end

local function finish(state, msg)
    Batchy.config.enable_batching = state.restore_batch
    if state.restore_anims ~= nil and _G.Talisman and Talisman.config_file then
        Talisman.config_file.disable_anims = state.restore_anims
    end
    if state.restore_frametime ~= nil and _G.Talisman and Talisman.coroutine then
        Talisman.coroutine.frametime = state.restore_frametime
    end
    if state.mismatches and state.mismatches > 0 then
        msg = string.format("%s  !! %d MISMATCH (batched score differs from vanilla) !!", msg, state.mismatches)
    end
    Batchy.ui = Batchy.ui or {}
    Batchy.ui.status = msg
    M.state = nil
    M.notify(msg)
end

local function fmt_chips(v)
    if v == nil then return "?" end
    return tostring(v)
end

-- Compare the batched score with the unbatched one for the same scenario.
local function check_pair(s, job, score)
    s.scores = s.scores or {}
    if not job.batch then
        s.scores[job.name] = score
        return "n/a"
    end
    local ref = s.scores[job.name]
    if ref == nil then return "no-reference" end
    local la, lb = score_log10(ref), score_log10(score)
    if Num.close(ref, score, 1e-9) or (la and lb and math.abs(la - lb) <= 1e-9 * math.max(1, math.abs(la)) and tostring(ref) == tostring(score)) then return "OK" end
    s.mismatches = (s.mismatches or 0) + 1
    local msg = string.format("MISMATCH %s: vanilla=%s (1e%s) batched=%s (1e%s)", job.name,
        tostring(ref), tostring(score_log10(ref)), tostring(score), tostring(score_log10(score)))
    if type(sendErrorMessage) == "function" then sendErrorMessage(msg, "Batchy") else info(msg) end
    log_line("!!!!!!!! " .. msg .. " !!!!!!!!")
    return "MISMATCH"
end

local function step()
    local s = M.state
    if not s then return true end

    if s.phase == "ready" then
        if G.STATE ~= G.STATES.SELECTING_HAND then
            if now() - s.phase_t > 60 then finish(s, "Bench aborted: hand never became ready.") return true end
            return false
        end
        if not events_idle() then
            s.idle_since = nil
            if now() - s.phase_t > 120 then finish(s, "Bench aborted: game events never settled.") return true end
            return false
        end
        s.idle_since = s.idle_since or now()
        local has_queue = G.E_MANAGER and G.E_MANAGER.queues and G.E_MANAGER.queues.base
        if has_queue and now() - s.idle_since < 0.5 then return false end
        local job = s.jobs[s.i]
        if not job then
            finish(s, "Bench done. See batchy_bench.log")
            return true
        end
        Batchy.config.enable_batching = job.batch
        local ok, err = M.apply_scenario(job.sc)
        if not ok then finish(s, "Bench failed: " .. tostring(err)) return true end
        s.seq0 = Batchy.hand_seq or 0
        s.t_score = nil
        s.t0 = now()
        s.phase, s.phase_t = "playing", now()
        Batchy.ui.status = string.format("Running %s (batch %s) %d/%d", job.name, job.batch and "on" or "off", s.i, #s.jobs)
        G.FUNCS.play_cards_from_highlighted()
        return false
    elseif s.phase == "playing" then
        local last = Batchy.last_hand
        local scored = last and last.seq > s.seq0
        if scored and not s.t_score and chips_positive() then s.t_score = now() - s.t0 end
        local settled = scored and G.STATE == G.STATES.SELECTING_HAND and events_idle()
            and (s.t_score or now() - s.phase_t > 30)
        if settled then
            local job = s.jobs[s.i]
            local score = G.GAME.chips
            local verdict = check_pair(s, job, score)
            local line = string.format(
                "%s | scenario=%s | seed=%s | batch=%s | presentation=%s | min_reps=%s | eval_s=%.4f | to_score_s=%s | total_s=%.2f | triggers=%d multi=%d folded=%d folded_triggers=%d ui_suppressed=%d | score=%s log10=%s | check=%s",
                os.date("%Y-%m-%dT%H:%M:%S"), job.name, job.sc.seed or "?", tostring(job.batch),
                tostring(Batchy.config.presentation), tostring(Batchy.config.min_reps_to_batch),
                last.seconds, s.t_score and string.format("%.2f", s.t_score) or "?", now() - s.t0,
                last.triggers or 0, last.multi or 0, last.folded, last.folded_reps, last.suppressed,
                fmt_chips(score), tostring(score_log10(score) and string.format("%.4f", score_log10(score)) or "?"), verdict)
            log_line(line)
            s.results[#s.results + 1] = { job = job, last = last, total = now() - s.t0 }
            s.i = s.i + 1
            s.phase, s.phase_t = "ready", now()
        elseif now() - s.phase_t > 900 then
            finish(s, "Bench aborted: hand did not finish in 900s.")
            return true
        end
        return false
    end
    return true
end

-- names: list of scenario names (suite repeats each with batching off, then on)
function M.start(names, opts)
    opts = opts or {}
    Batchy.ui = Batchy.ui or { status = "" }
    if M.state then return false, "Bench already running." end
    local ok, why = M.in_blind()
    if not ok then return false, why end
    local problems = {}
    for _, n in ipairs(names) do
        local a, sc = M.available(n)
        if not a then return false, sc end
        for _, b in ipairs(M.validate(sc)) do problems[#problems + 1] = n .. ": " .. b end
    end
    if #problems > 0 then
        return false, "Bench scenario has unknown keys (nothing was changed): " .. table.concat(problems, "; ")
    end
    local jobs = {}
    local batches = opts.batch == nil and { false, true } or { opts.batch }
    for _, b in ipairs(batches) do
        for _, n in ipairs(names) do
            jobs[#jobs + 1] = { name = n, sc = Batchy.bench_scenarios[n], batch = b }
        end
    end
    M.state = {
        jobs = jobs, i = 1, phase = "ready", phase_t = now(), results = {}, mismatches = 0,
        restore_batch = Batchy.config.enable_batching,
    }
    -- Vanilla would otherwise animate thousands of triggers; the A/B is about evaluation cost.
    if _G.Talisman and Talisman.config_file then
        M.state.restore_anims = Talisman.config_file.disable_anims
        Talisman.config_file.disable_anims = true
    end
    -- Amulet slices a hand into ~0.03 s coroutine frames; one slice per hand keeps timings clean.
    if _G.Talisman and Talisman.coroutine and Talisman.coroutine.frametime then
        M.state.restore_frametime = Talisman.coroutine.frametime
        Talisman.coroutine.frametime = math.huge
    end
    G.E_MANAGER:add_event(Event({ trigger = "condition", blocking = false, blockable = false, func = step }), "other")
    return true, string.format("Bench started: %d runs. Log: %s", #jobs, M.bench_log_path())
end

-- Config-tab button entry: closes the menu (the game is paused behind it) and starts.
function M.start_from_ui(which)
    local names = (which == "suite" or which == nil) and M.suite_names or { which }
    local ok, msg = M.in_blind()
    if not ok then return false, msg end
    local started, smsg = M.start(names, {})
    if started and G.OVERLAY_MENU and G.FUNCS.exit_overlay_menu then G.FUNCS.exit_overlay_menu() end
    if started then M.notify("Batchy bench running...") end
    return started, smsg
end

-- Console entry (DebugPlus). opts.batch nil => off then on.
function M.run_named(name, opts)
    local ok, msg = M.start({ name }, opts or {})
    if not ok then return msg, "ERROR" end
    return msg, "INFO"
end

function M.run_suite(opts)
    local ok, msg = M.start(M.suite_names, opts or {})
    if not ok then return msg, "ERROR" end
    return msg, "INFO"
end

function M.stop()
    local s = M.state
    if not s then return "No bench running.", "INFO" end
    finish(s, "Bench stopped.")
    return "Bench stopped.", "INFO"
end

function M.list()
    local lines = {}
    for k, v in pairs(Batchy.bench_scenarios) do
        lines[#lines + 1] = k .. " - " .. (v.description or "")
    end
    table.sort(lines)
    return table.concat(lines, "\n")
end

return M
