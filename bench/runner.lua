-- Bench runner. Builds a named scenario in the current blind (jokers + hand), plays it through
-- the game's real play flow, and logs end-to-end time, evaluate_play time, fold stats and the
-- resulting score for batching on vs off.
local M = {}

local LOG_FILE = "batchy_bench.log"
M.suite_names = {
    "light_pair_jolly", "medium_hack_red", "heavy_cryptid_retrigger", "pathological_canvas_chain",
    "scaled_loopy", "capped_nested_chain", "unfoldable_golden_ticket",
    "held_steel_mime_30", "held_steel_mime_50", "held_baron_kings_50",
    "stress_constellation_1000_planets", "stress_perkeo_shop_retrigger", "stress_perkeo_neg_planets",
    "prob_boredom_retrigger", "prob_spectrogram_echo",
    "state_lebaron_james", "state_clockwork_steel", "play_thirty_hack_red", "play_whole_deck_52",
}

-- Chad (j_cry_chad): retriggers G.jokers.cards[1]. Bench sets extra.retriggers to 25 (immutable.max_retriggers).
-- In a run, Oil Lamp (j_cry_oil_lamp) multiplies the joker to its right by 1.2 each end_of_round; we use the cap directly.
M.CRYPTID_CHAD_KEY = "j_cry_chad"
M.CRYPTID_CHAD_RETRIGGERS = 25

local WAIT_READY_S = 60
local WAIT_PLAY_S = 120
local WAIT_SHOP_S = 120
local WAIT_NAVIGATE_S = 120
local SETTLE_DEBOUNCE_S = 0.15

local function now()
    if love and love.timer and love.timer.getTime then return love.timer.getTime() end
    return os.clock()
end

local Num = require("batchy.lib.num")

local function load_bench_state()
    local tried = {}
    local function go(base)
        if not base or tried[base] then return end
        tried[base] = true
        local f = loadfile(base .. "bench/state.lua")
        if f then return f() end
    end
    if Batchy and Batchy.path then
        local m = go(Batchy.path)
        if m then return m end
    end
    local f = loadfile("bench/state.lua")
    if f then return f() end
    error("Batchy: bench/state.lua missing")
end
local bench_state = load_bench_state()
M.bench_state = bench_state

local function load_bench_fingerprint()
    local tried = {}
    local function go(base)
        if not base or tried[base] then return end
        tried[base] = true
        local f = loadfile(base .. "bench/fingerprint.lua")
        if f then return f() end
    end
    if Batchy and Batchy.path then
        local m = go(Batchy.path)
        if m then return m end
    end
    local f = loadfile("bench/fingerprint.lua")
    if f then return f() end
    return nil
end
local bench_fingerprint = load_bench_fingerprint()

local function load_bench_module(rel)
    local tried = {}
    local function go(base)
        if not base or tried[base] then return end
        tried[base] = true
        local f = loadfile(base .. rel)
        if f then return f() end
    end
    if Batchy and Batchy.path then
        local m = go(Batchy.path)
        if m then return m end
    end
    local f = loadfile(rel:gsub("^batchy/", ""))
    if f then return f() end
    return nil
end

local bench_shop = load_bench_module("bench/shop.lua") or {}
local bench_counters = load_bench_module("bench/counters.lua") or {}

local function load_consumable_batch()
    local tried = {}
    local function go(base)
        if not base or tried[base] then return end
        tried[base] = true
        local f = loadfile(base .. "lib/consumable_batch.lua")
        if f then return f() end
    end
    if Batchy and Batchy.consumable_batch then return Batchy.consumable_batch end
    if Batchy and Batchy.path then
        local m = go(Batchy.path)
        if m then return m end
    end
    local f = loadfile("lib/consumable_batch.lua")
    if f then return f() end
    return nil
end
local consumable_batch = load_consumable_batch() or {}

function M.log_fingerprint(label)
    if not bench_fingerprint then return end
    for _, line in ipairs(bench_fingerprint.build(label)) do log_line(line) end
end

function M.current_state_hash()
    if not bench_fingerprint or not bench_fingerprint.hash then return nil end
    local h = bench_fingerprint.hash("STATE end")
    return h
end

local DECK_RANKS = { "2", "3", "4", "5", "6", "7", "8", "9", "T", "J", "Q", "K", "A" }
local DECK_SUITS = { "S", "H", "C", "D" }

function M.standard_deck_specs()
    local specs = {}
    for _, suit in ipairs(DECK_SUITS) do
        for _, rank in ipairs(DECK_RANKS) do
            specs[#specs + 1] = { rank = rank, suit = suit }
        end
    end
    return specs
end

function M.ensure_suite_chad(sc)
    if not sc or sc.no_suite_chad or sc.bench_skip then return end
    if not (SMODS and SMODS.Mods and SMODS.Mods.Cryptid) then return end
    sc.jokers = sc.jokers or {}
    local has_chad = false
    for _, k in ipairs(sc.jokers) do
        if k == M.CRYPTID_CHAD_KEY then has_chad = true break end
    end
    sc.joker_vars = sc.joker_vars or {}
    if has_chad then
        sc.joker_vars[M.CRYPTID_CHAD_KEY] = sc.joker_vars[M.CRYPTID_CHAD_KEY] or { extra = { retriggers = M.CRYPTID_CHAD_RETRIGGERS } }
        local ex = sc.joker_vars[M.CRYPTID_CHAD_KEY].extra or {}
        ex.retriggers = math.min(M.CRYPTID_CHAD_RETRIGGERS, tonumber(ex.retriggers) or M.CRYPTID_CHAD_RETRIGGERS)
        sc.joker_vars[M.CRYPTID_CHAD_KEY].extra = ex
        return
    end
    if #sc.jokers == 0 then sc.jokers[1] = "j_jolly" end
    table.insert(sc.jokers, 2, M.CRYPTID_CHAD_KEY)
    sc.joker_vars[M.CRYPTID_CHAD_KEY] = { extra = { retriggers = M.CRYPTID_CHAD_RETRIGGERS } }
end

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
    if love and love.filesystem and love.filesystem.getSaveDirectory then
        local ok, dir = pcall(love.filesystem.getSaveDirectory)
        if ok and dir then return dir .. "/" .. LOG_FILE end
    end
    return LOG_FILE
end

-- true, or false + a message fit for showing on screen
function M.is_shop_scenario(sc)
    return sc and sc.bench_shop_exit == true
end

function M.is_consume_bulk_scenario(sc)
    return sc and sc.bench_consume_bulk == true
end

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

function M.start_context()
    if bench_shop.in_shop and bench_shop.in_shop() then return "shop" end
    if M.in_blind() then return "blind" end
    return nil
end

function M.can_start()
    local ctx = M.start_context()
    if ctx == "shop" then
        return true, nil, ctx
    end
    if ctx == "blind" then
        return true, nil, ctx
    end
    return false, "Start bench from the shop (shop-exit scenarios) or in a blind with your hand showing.", nil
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
        local s = tostring(v)
        -- Amulet big values: "1.762e3,181"
        local m, e = s:match("^([%d%.]+)e([%d,]+)$")
        if m and e then return math.log(tonumber(m)) / math.log(10) + tonumber((e:gsub(",", ""))) end
        -- Comma-grouped plain scores from fmt (e.g. 23,985)
        local plain = tonumber((s:gsub(",", "")))
        if plain and plain > 0 then return math.log(plain) / math.log(10) end
    end)
    return ok and r or nil
end
M.score_log10 = score_log10

-- The game queues the final chips update, hand draw and state change as blocking events on the
-- base queue. The queue is never empty (recurring UI uses blocking=false), so "drained" means no
-- events left that can block hand flow — not #base == 0.
local function event_blocks_progress(ev)
    if type(ev) ~= "table" then return true end
    if ev.blockable == false then return false end
    if ev.blocking == false then return false end
    return true
end

local function base_queue_stats()
    local ok, n, blocking = pcall(function()
        local q = G.E_MANAGER and G.E_MANAGER.queues and G.E_MANAGER.queues.base
        if not q then return 0, 0 end
        local b = 0
        for i = 1, #q do if event_blocks_progress(q[i]) then b = b + 1 end end
        return #q, b
    end)
    if ok then return n, blocking end
    return 0, 0
end

-- true when no blocking events remain on the base queue (safe to play or read chips).
local function scoring_settled()
    local _, blocking = base_queue_stats()
    return blocking == 0
end

M.event_blocks_progress = event_blocks_progress
M.base_queue_stats = base_queue_stats
M.scoring_settled = scoring_settled

local function chips_gt_zero(c)
    if c == nil then return false end
    local ok, r = pcall(function()
        if type(c) == "number" then return c > 0 end
        if type(to_big) == "function" then return to_big(0) < Num.to(c) end
        return (tonumber(tostring(c)) or 0) > 0
    end)
    if ok then return r end
    local s = tostring(c)
    return s ~= "0" and s ~= "" and not s:find("^0+$")
end

local function chips_positive()
    return G and G.GAME and chips_gt_zero(G.GAME.chips)
end

-- The hand finished evaluating (Batchy hooks run for batch on and off).
local function hand_scored(s)
    local lh = Batchy.last_hand
    if lh and lh.seq and lh.seq > s.seq0 then return true end
    local seq = Batchy.hand_seq or 0
    if seq > s.seq0 and G and G.STATES and G.STATE == G.STATES.SELECTING_HAND and not Batchy.stats then
        return true
    end
    return false
end

-- Prefer live round chips; fall back to the snapshot taken when evaluate_play ended.
local function read_hand_score(s)
    local cur = G and G.GAME and G.GAME.chips
    if chips_gt_zero(cur) then return cur end
    local lh = Batchy.last_hand
    if lh and lh.round_chips and chips_gt_zero(lh.round_chips) then return lh.round_chips end
    if s.chips0 ~= nil and cur ~= nil then
        local ok, delta = pcall(function() return Num.sub(cur, s.chips0) end)
        if ok and chips_gt_zero(delta) then return cur end
    end
    return cur
end

local function play_diag(s)
    local lh = Batchy.last_hand
    local hl = (G.hand and G.hand.highlighted) and #G.hand.highlighted or -1
    local hc = (G.hand and G.hand.cards) and #G.hand.cards or -1
    return string.format(
        "scored=%s seq0=%s last_seq=%s hand_seq=%s chips=%s chips_pos=%s t_score=%s highlighted=%d hand_cards=%d state=%s",
        tostring(hand_scored(s)), tostring(s.seq0), tostring(lh and lh.seq), tostring(Batchy.hand_seq),
        tostring(G and G.GAME and G.GAME.chips), tostring(chips_positive()), tostring(s.t_score), hl, hc,
        tostring(G and G.STATE))
end

M.hand_scored = hand_scored
M.read_hand_score = read_hand_score
M.play_diag = play_diag
M.chips_gt_zero = chips_gt_zero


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

local function spawn_consumable(key, edition)
    if not (G.consumeables and SMODS.create_card) then return nil, "no consumeables area" end
    local card = SMODS.create_card({ key = key, area = G.consumeables, skip_materialize = true })
    if not card then return nil, "could not create consumable " .. tostring(key) end
    if edition then card:set_edition(edition, true, true) end
    card:add_to_deck()
    G.consumeables:emplace(card)
    return card
end

-- Build the scenario in the current blind and make the played cards highlighted.
function M.apply_scenario(sc)
    local bad = M.validate(sc)
    if #bad > 0 then return false, "unknown keys: " .. table.concat(bad, ", ") end
    if M.state and M.state.baseline then bench_state.restore(M.state.baseline) end
    if M.state and M.state.shop_frame and bench_shop.restore_run_frame then
        bench_shop.restore_run_frame(M.state.shop_frame)
    end
    bench_state.apply_seed(sc and sc.seed)
    bench_state.clear_run_areas()
    M.ensure_suite_chad(sc)
    -- keep the blind unwinnable and hands/discards plentiful so the bench never ends the round
    G.GAME.chips = big(0)
    if G.GAME.blind then G.GAME.blind.chips = unbeatable() end
    G.GAME.current_round.hands_left = 99
    G.GAME.current_round.discards_left = 99
    local full_deck_n = sc.hand_full_deck and 52 or 0
    local extra_n = (sc.hand_generate and sc.hand_generate.count) or 0
    local hand_n = #(sc.hand or {}) + extra_n + full_deck_n
    local hand_limit = sc.hand_limit or hand_n
    local need = #(sc.jokers or {}) + 1
    if G.jokers.config.card_limit < need then G.jokers.config.card_limit = need end
    if G.hand.config.card_limit < hand_limit then G.hand.config.card_limit = hand_limit end
    if sc.highlight_limit and G.hand and G.hand.config then
        local hl = sc.highlight_limit
        if type(G.hand.config.highlighted_limit) == "number" then
            G.hand.config.highlighted_limit = math.max(G.hand.config.highlighted_limit, hl)
        else
            G.hand.config.highlighted_limit = hl
        end
    end
    if sc.consumable_limit and G.consumeables and G.consumeables.config then
        G.consumeables.config.card_limit = math.max(G.consumeables.config.card_limit or 1, sc.consumable_limit)
    end
    if sc.modifiers and G.GAME then
        G.GAME.modifiers = G.GAME.modifiers or {}
        for k, v in pairs(sc.modifiers) do G.GAME.modifiers[k] = v end
    end

    for _, key in ipairs(sc.jokers or {}) do
        local vars = sc.joker_vars and sc.joker_vars[key]
        local c, err = spawn_joker(key, vars and vars.extra)
        if not c then return false, err end
        if vars and vars.immutable and c.ability and c.ability.immutable then
            for k, v in pairs(vars.immutable) do c.ability.immutable[k] = v end
        end
    end
    for _, spec in ipairs(sc.hand or {}) do
        local c, err = spawn_playing_card(spec)
        if not c then return false, err end
    end
    if sc.hand_full_deck then
        for _, spec in ipairs(M.standard_deck_specs()) do
            local c, err = spawn_playing_card(spec)
            if not c then return false, err end
        end
    end
    local gen = sc.hand_generate
    if gen and gen.count and gen.spec then
        for _ = 1, gen.count do
            local c, err = spawn_playing_card(gen.spec)
            if not c then return false, err end
        end
    end
    local cg = sc.consumable_generate
    if cg and cg.count and cg.key then
        for _ = 1, cg.count do
            local c, err = spawn_consumable(cg.key, cg.edition)
            if not c then return false, err end
        end
    end
    local cs = sc.consume_stack
    if cs and cs.key then
        local c, err = spawn_consumable(cs.key, cs.edition)
        if not c then return false, err end
        if M.state then M.state.consume_card = c end
    end
    local played = sc.played_indices
    if sc.play_all then
        played = {}
        for i = 1, #(G.hand.cards or {}) do played[i] = i end
    end
    for _, idx in ipairs(played or { 1, 2 }) do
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
    local function check_spec(spec)
        if spec.enhancement then need(centers, spec.enhancement, "enhancement") end
        if spec.edition then need(centers, spec.edition, "edition") end
        if spec.seal and G.P_SEALS then need(G.P_SEALS, spec.seal, "seal") end
        if G.P_CARDS then need(G.P_CARDS, tostring(spec.suit) .. "_" .. tostring(spec.rank), "card") end
    end
    for _, spec in ipairs(sc.hand or {}) do check_spec(spec) end
    if sc.hand_generate and sc.hand_generate.spec then check_spec(sc.hand_generate.spec) end
    for k in pairs(sc.joker_vars or {}) do need(centers, k, "joker_vars joker") end
    if sc.consumable_generate and sc.consumable_generate.key then need(centers, sc.consumable_generate.key, "consumable") end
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
    if not state then
        M.state = nil
        return
    end
    if Batchy and Batchy.config and state.restore_batch ~= nil then
        Batchy.config.enable_batching = state.restore_batch
    end
    if state.restore_anims ~= nil and _G.Talisman and Talisman.config_file then
        Talisman.config_file.disable_anims = state.restore_anims
    end
    if bench_counters.uninstall then bench_counters.uninstall() end
    if Batchy then
        Batchy._bench_active = nil
        Batchy._bench_log_fp = nil
        Batchy._bench_scenario = nil
        Batchy._bench_batch = nil
    end
    if state.mismatches and state.mismatches > 0 then
        msg = string.format("%s  !! %d MISMATCH (batched score differs from vanilla) !!", msg, state.mismatches)
    end
    if state.state_mismatches and state.state_mismatches > 0 then
        msg = string.format("%s  !! %d STATE_MISMATCH (post-hand fingerprint differs) !!", msg, state.state_mismatches)
    end
    if state.nondeterministic and state.nondeterministic > 0 then
        msg = string.format("%s  !! %d NONDETERMINISTIC (vanilla pass differed) !!", msg, state.nondeterministic)
    end
    Batchy.ui = Batchy.ui or {}
    Batchy.ui.status = msg
    M.state = nil
    M.notify(msg)
end

local function timeout_abort(state, where, extra)
    local total, blocking = base_queue_stats()
    local st = G and G.STATE
    log_line(string.format(
        "TIMEOUT %s | state=%s | base_events=%d | blocking_base=%d | waited_s=%.1f%s",
        where, tostring(st), total, blocking, now() - state.phase_t,
        extra and (" | " .. extra) or ""))
    finish(state, string.format("Bench aborted: %s timed out after %ds.", where, math.floor(now() - state.phase_t)))
    return true
end

-- returns settled?, aborted?
local function wait_settled(state, limit_s)
    if scoring_settled() then
        state.settle_since = state.settle_since or now()
        if now() - state.settle_since >= SETTLE_DEBOUNCE_S then return true, false end
        return false, false
    end
    state.settle_since = nil
    if now() - state.phase_t > limit_s then
        timeout_abort(state, "event_wait")
        return false, true
    end
    return false, false
end
M.wait_settled = wait_settled

local function fmt_chips(v)
    if v == nil then return "?" end
    return tostring(v)
end

local function env_dollars_close(a, b)
    if a == nil and b == nil then return true end
    if a == nil or b == nil then return false end
    if Num.close(a, b, 1e-9) then return true end
    return tonumber(tostring(a)) == tonumber(tostring(b))
end
M.env_dollars_close = env_dollars_close

local function scores_match(ref, score)
    local la, lb = score_log10(ref), score_log10(score)
    if Num.close(ref, score, 1e-9) then return true end
    if la and lb and math.abs(la - lb) <= 1e-9 * math.max(1, math.abs(la)) and tostring(ref) == tostring(score) then return true end
    return false
end
M.scores_match = scores_match

-- Compare batched vs vanilla, or control passes (vanilla twice).
local function check_pair(s, job, score)
    s.scores = s.scores or {}
    s.control_scores = s.control_scores or {}
    s.control_dollars = s.control_dollars or {}
    s.scenario_env = s.scenario_env or {}
    s.state_fp = s.state_fp or {}
    if job.control_pass then
        local key = job.name
        if job.control_pass == 1 then
            s.control_scores[key] = score
            s.control_dollars[key] = s.start_dollars
            return "control-1"
        end
        local ref = s.control_scores[key]
        if ref == nil then return "no-control-ref" end
        if not env_dollars_close(s.control_dollars[key], s.start_dollars) then
            s.nondeterministic = (s.nondeterministic or 0) + 1
            local msg = string.format("NONDETERMINISTIC_ENV %s: pass1_dollars=%s pass2_dollars=%s", key,
                tostring(s.control_dollars[key]), tostring(s.start_dollars))
            if type(sendErrorMessage) == "function" then sendErrorMessage(msg, "Batchy") else info(msg) end
            log_line("!!!!!!!! " .. msg .. " !!!!!!!!")
            return "NONDETERMINISTIC_ENV"
        end
        if scores_match(ref, score) then return "OK" end
        s.nondeterministic = (s.nondeterministic or 0) + 1
        local msg = string.format("NONDETERMINISTIC %s: pass1=%s (log10=%s) pass2=%s (log10=%s)", key,
            tostring(ref), score_log10(ref) and string.format("%.4f", score_log10(ref)) or "?",
            tostring(score), score_log10(score) and string.format("%.4f", score_log10(score)) or "?")
        if type(sendErrorMessage) == "function" then sendErrorMessage(msg, "Batchy") else info(msg) end
        log_line("!!!!!!!! " .. msg .. " !!!!!!!!")
        return "NONDETERMINISTIC"
    end
    if not job.batch then
        s.scores[job.name] = score
        s.scenario_env[job.name] = s.start_dollars
        if s.end_state_hash then s.state_fp[job.name] = s.end_state_hash end
        return "n/a"
    end
    local ref = s.scores[job.name]
    if ref == nil then return "no-reference" end
    local env_ref = s.scenario_env[job.name]
    if env_ref ~= nil and not env_dollars_close(env_ref, s.start_dollars) then
        s.mismatches = (s.mismatches or 0) + 1
        local msg = string.format("ENV_MISMATCH %s: vanilla_start_dollars=%s batched_start_dollars=%s score_vanilla=%s score_batched=%s",
            job.name, tostring(env_ref), tostring(s.start_dollars), tostring(ref), tostring(score))
        if type(sendErrorMessage) == "function" then sendErrorMessage(msg, "Batchy") else info(msg) end
        log_line("!!!!!!!! " .. msg .. " !!!!!!!!")
        return "ENV_MISMATCH"
    end
    local fp_ref = s.state_fp[job.name]
    if fp_ref and s.end_state_hash and fp_ref ~= s.end_state_hash then
        s.state_mismatches = (s.state_mismatches or 0) + 1
        local msg = string.format("STATE_MISMATCH %s: vanilla_fp=%s batched_fp=%s score_vanilla=%s score_batched=%s",
            job.name, tostring(fp_ref), tostring(s.end_state_hash), tostring(ref), tostring(score))
        if type(sendErrorMessage) == "function" then sendErrorMessage(msg, "Batchy") else info(msg) end
        log_line("!!!!!!!! " .. msg .. " !!!!!!!!")
        return "STATE_MISMATCH"
    end
    if scores_match(ref, score) then return "OK" end
    s.mismatches = (s.mismatches or 0) + 1
    local msg = string.format("MISMATCH %s: vanilla=%s (log10=%s) batched=%s (log10=%s)", job.name,
        tostring(ref), score_log10(ref) and string.format("%.4f", score_log10(ref)) or "?",
        tostring(score), score_log10(score) and string.format("%.4f", score_log10(score)) or "?")
    if type(sendErrorMessage) == "function" then sendErrorMessage(msg, "Batchy") else info(msg) end
    log_line("!!!!!!!! " .. msg .. " !!!!!!!!")
    return "MISMATCH"
end

local function read_shop_metrics()
    local c = bench_counters.read and bench_counters.read() or {}
    return {
        perkeo_triggers = c.perkeo_triggers or 0,
        perkeo_retrigger_checks = c.perkeo_retrigger_checks or 0,
        consumables_n = bench_shop.consumables_count and bench_shop.consumables_count() or 0,
    }
end
M.read_shop_metrics = read_shop_metrics

local function shop_metrics_match(a, b)
    if a.perkeo_triggers ~= b.perkeo_triggers then return false end
    if a.consumables_n ~= b.consumables_n then return false end
    return true
end

local function check_pair_shop(s, job, met)
    s.shop_metrics = s.shop_metrics or {}
    s.scenario_env = s.scenario_env or {}
    s.state_fp = s.state_fp or {}
    if job.control_pass then return "control-n/a-shop" end
    if not job.batch then
        s.shop_metrics[job.name] = met
        s.scenario_env[job.name] = s.start_dollars
        if s.end_state_hash then s.state_fp[job.name] = s.end_state_hash end
        return "n/a"
    end
    local ref = s.shop_metrics[job.name]
    if ref == nil then return "no-reference" end
    local env_ref = s.scenario_env[job.name]
    if env_ref ~= nil and not env_dollars_close(env_ref, s.start_dollars) then
        s.mismatches = (s.mismatches or 0) + 1
        local msg = string.format(
            "ENV_MISMATCH %s (shop): vanilla_start_dollars=%s batched_start_dollars=%s perkeo_vanilla=%d perkeo_batched=%d",
            job.name, tostring(env_ref), tostring(s.start_dollars), ref.perkeo_triggers, met.perkeo_triggers)
        if type(sendErrorMessage) == "function" then sendErrorMessage(msg, "Batchy") else info(msg) end
        log_line("!!!!!!!! " .. msg .. " !!!!!!!!")
        return "ENV_MISMATCH"
    end
    local fp_ref = s.state_fp[job.name]
    if fp_ref and s.end_state_hash and fp_ref ~= s.end_state_hash then
        s.state_mismatches = (s.state_mismatches or 0) + 1
        local msg = string.format("STATE_MISMATCH %s (shop): vanilla_fp=%s batched_fp=%s", job.name, tostring(fp_ref), tostring(s.end_state_hash))
        if type(sendErrorMessage) == "function" then sendErrorMessage(msg, "Batchy") else info(msg) end
        log_line("!!!!!!!! " .. msg .. " !!!!!!!!")
        return "STATE_MISMATCH"
    end
    if shop_metrics_match(ref, met) then return "OK" end
    s.mismatches = (s.mismatches or 0) + 1
    local msg = string.format(
        "MISMATCH %s (shop): vanilla perkeo=%d cons=%d | batched perkeo=%d cons=%d",
        job.name, ref.perkeo_triggers, ref.consumables_n, met.perkeo_triggers, met.consumables_n)
    if type(sendErrorMessage) == "function" then sendErrorMessage(msg, "Batchy") else info(msg) end
    log_line("!!!!!!!! " .. msg .. " !!!!!!!!")
    return "MISMATCH"
end

local function job_is_shop(job)
    return job and job.sc and M.is_shop_scenario(job.sc)
end

local function prepare_for_next_shop_job(s)
    if s.baseline then bench_state.restore(s.baseline) end
    if s.shop_frame and bench_shop.restore_run_frame then bench_shop.restore_run_frame(s.shop_frame) end
end

local function run_consume_bulk(s, job)
    if not (consumable_batch.begin and consumable_batch.run_batched_use) then
        return nil, "consumable_batch missing"
    end
    local sc = job.sc
    local n = (sc.consume_stack and sc.consume_stack.qty) or 1000
    local card = s.consume_card
    if not card and G.consumeables and G.consumeables.cards and G.consumeables.cards[1] then
        card = G.consumeables.cards[1]
    end
    if not card then return nil, "no planet card for bulk use" end
    local function level_up(c, hand, amount)
        if SMODS and SMODS.smart_level_up_hand then
            SMODS.smart_level_up_hand(c, hand, true, amount)
        elseif level_up_hand then
            level_up_hand(c, hand, true, amount)
        end
    end
    consumable_batch.begin(n, card)
    s.t0 = now()
    if job.batch then
        consumable_batch.run_batched_use(card, G.consumeables, n, level_up)
    else
        consumable_batch.run_vanilla_uses(card, G.consumeables, n, level_up)
    end
    local met = consumable_batch.metrics_snapshot(card)
    met.bulk_s = consumable_batch.elapsed()
    consumable_batch.finish()
    return met
end

local function check_pair_consume(s, job, met)
    s.consume_metrics = s.consume_metrics or {}
    s.scenario_env = s.scenario_env or {}
    if job.control_pass then return "control-n/a-consume" end
    if not job.batch then
        s.consume_metrics[job.name] = met
        s.scenario_env[job.name] = s.start_dollars
        return "n/a"
    end
    local ref = s.consume_metrics[job.name]
    if ref == nil then return "no-reference" end
    local env_ref = s.scenario_env[job.name]
    if env_ref ~= nil and not env_dollars_close(env_ref, s.start_dollars) then
        s.mismatches = (s.mismatches or 0) + 1
        local msg = string.format("ENV_MISMATCH %s (consume): vanilla_start_dollars=%s batched_start_dollars=%s",
            job.name, tostring(env_ref), tostring(s.start_dollars))
        if type(sendErrorMessage) == "function" then sendErrorMessage(msg, "Batchy") else info(msg) end
        log_line("!!!!!!!! " .. msg .. " !!!!!!!!")
        return "ENV_MISMATCH"
    end
    if consumable_batch.metrics_match and not consumable_batch.metrics_match(ref, met) then
        s.mismatches = (s.mismatches or 0) + 1
        local msg = string.format(
            "MISMATCH %s (consume): vanilla xmult=%s lvl=%s $=%s | batched xmult=%s lvl=%s $=%s",
            job.name, tostring(ref.constellation_xmult), tostring(ref.hand_level), tostring(ref.dollars),
            tostring(met.constellation_xmult), tostring(met.hand_level), tostring(met.dollars))
        if type(sendErrorMessage) == "function" then sendErrorMessage(msg, "Batchy") else info(msg) end
        log_line("!!!!!!!! " .. msg .. " !!!!!!!!")
        return "MISMATCH"
    end
    return "OK"
end

local function step()
    local s = M.state
    if not s then return true end

    if s.phase == "consume_ready" then
        if G.STATE ~= G.STATES.SELECTING_HAND then
            if now() - s.phase_t > WAIT_READY_S then return timeout_abort(s, "consume_ready_state") end
            return false
        end
        local settled_ready, aborted = wait_settled(s, WAIT_READY_S)
        if aborted or not M.state then return true end
        if not settled_ready then return false end
        local job = s.jobs[s.i]
        if not job then
            finish(s, "Bench done. See batchy_bench.log")
            return true
        end
        if M.state and M.state.baseline then bench_state.restore(M.state.baseline) end
        s.settle_since = nil
        Batchy.config.enable_batching = job.batch
        local ok, err = M.apply_scenario(job.sc)
        if not ok then finish(s, "Bench failed: " .. tostring(err)) return true end
        s.start_dollars = G.GAME and G.GAME.dollars
        local met, err2 = run_consume_bulk(s, job)
        if not met then finish(s, "Bench failed: " .. tostring(err2)) return true end
        local verdict = check_pair_consume(s, job, met)
        local line = string.format(
            "%s | CONSUME_BULK | scenario=%s | seed=%s | batch=%s | n=%d | bulk_s=%.4f | hand=%s lvl=%s | constellation_xmult=%s | dollars=%s | check=%s",
            os.date("%Y-%m-%dT%H:%M:%S"), job.name, job.sc.seed or "?", tostring(job.batch),
            met.consume_n or 0, met.bulk_s or 0, tostring(met.hand_name), tostring(met.hand_level),
            tostring(met.constellation_xmult), tostring(met.dollars), verdict)
        log_line(line)
        s.results[#s.results + 1] = { job = job, consume = met, total = met.bulk_s }
        s.i = s.i + 1
        local next_job = s.jobs[s.i]
        if next_job and M.is_consume_bulk_scenario(next_job.sc) then
            s.phase, s.phase_t, s.settle_since = "consume_ready", now(), nil
        else
            s.phase, s.phase_t, s.settle_since = "ready", now(), nil
        end
        return false
    elseif s.phase == "shop_ready" then
        if G.STATE ~= G.STATES.SHOP then
            if now() - s.phase_t > WAIT_SHOP_S then return timeout_abort(s, "shop_ready_state") end
            return false
        end
        local settled_ready, aborted = wait_settled(s, WAIT_SHOP_S)
        if aborted or not M.state then return true end
        if not settled_ready then return false end
        local job = s.jobs[s.i]
        if not job then
            finish(s, "Bench done. See batchy_bench.log")
            return true
        end
        prepare_for_next_shop_job(s)
        s.settle_since = nil
        Batchy.config.enable_batching = job.batch
        Batchy._bench_trace = s.trace
        Batchy._trace_lines = nil
        local ok, err = M.apply_scenario(job.sc)
        if not ok then finish(s, "Bench failed: " .. tostring(err)) return true end
        if bench_counters.reset then bench_counters.reset() end
        if bench_counters.install then bench_counters.install() end
        s.start_dollars = G.GAME and G.GAME.dollars
        s.t0 = now()
        s.shop_limit_s = job.sc.shop_timeout_s or WAIT_SHOP_S
        local batch_lbl = tostring(job.batch)
        local status = string.format("Shop exit %s (batch %s) %d/%d", job.name, batch_lbl, s.i, #s.jobs)
        Batchy.ui.status = status
        log_line(string.format("START shop-exit scenario=%s | batch=%s | start_dollars=%s | run %d/%d",
            job.name, batch_lbl, tostring(s.start_dollars), s.i, #s.jobs))
        if job.sc.bench_perkeo_chain then
            log_line(string.format("PERKEO_CHAIN %s | slots=Loopy,Chad,Perkeo | loopy_retrigger=%s chad_retriggers=%s",
                job.name,
                tostring(job.sc.joker_vars and job.sc.joker_vars.j_cry_loopy and job.sc.joker_vars.j_cry_loopy.extra and job.sc.joker_vars.j_cry_loopy.extra.retrigger),
                tostring(job.sc.joker_vars and job.sc.joker_vars.j_cry_chad and job.sc.joker_vars.j_cry_chad.extra and job.sc.joker_vars.j_cry_chad.extra.retriggers)))
        end
        Batchy._bench_active = true
        Batchy._bench_scenario = job.name
        Batchy._bench_batch = job.batch
        Batchy._bench_log_fp = M.log_fingerprint
        M.log_fingerprint("FINGERPRINT start scenario=" .. job.name .. " batch=" .. batch_lbl)
        M.notify(status)
        if not (bench_shop.trigger_shop_exit and bench_shop.trigger_shop_exit()) then
            finish(s, "Bench failed: could not trigger shop exit (cash_out).")
            return true
        end
        s.phase, s.phase_t, s.settle_since = "shop_exit_wait", now(), nil
        return false
    elseif s.phase == "shop_exit_wait" then
        local left_shop = G.STATE ~= G.STATES.SHOP
        local settled = left_shop and scoring_settled()
        if settled then
            s.settle_since = s.settle_since or now()
            if now() - s.settle_since < SETTLE_DEBOUNCE_S then return false end
            local job = s.jobs[s.i]
            local met = read_shop_metrics()
            s.end_state_hash = M.current_state_hash()
            if s.end_state_hash then
                M.log_fingerprint("FINGERPRINT end scenario=" .. job.name .. " batch=" .. tostring(job.batch))
            end
            local verdict = check_pair_shop(s, job, met)
            local line = string.format(
                "%s | SHOP_EXIT | scenario=%s | seed=%s | batch=%s | perkeo_triggers=%d | perkeo_retrigger_checks=%d | consumables_n=%d | total_s=%.2f | check=%s",
                os.date("%Y-%m-%dT%H:%M:%S"), job.name, job.sc.seed or "?", tostring(job.batch),
                met.perkeo_triggers, met.perkeo_retrigger_checks, met.consumables_n, now() - s.t0, verdict)
            log_line(line)
            s.results[#s.results + 1] = { job = job, shop = met, total = now() - s.t0 }
            s.i = s.i + 1
            local next_job = s.jobs[s.i]
            if job_is_shop(next_job) then
                s.phase, s.phase_t, s.settle_since = "shop_ready", now(), nil
            elseif s.need_navigate_blind then
                s.phase, s.phase_t, s.settle_since = "navigate_blind", now(), nil
            else
                s.phase, s.phase_t, s.settle_since = "ready", now(), nil
            end
        elseif now() - s.phase_t > (s.shop_limit_s or WAIT_SHOP_S) then
            return timeout_abort(s, "shop_exit", string.format("state=%s perkeo=%d", tostring(G.STATE), read_shop_metrics().perkeo_triggers))
        else
            s.settle_since = nil
        end
        return false
    elseif s.phase == "navigate_blind" then
        if G.STATES and G.STATE == G.STATES.BLIND_SELECT then
            bench_shop.try_enter_blind()
        end
        local in_blind = false
        if G.STATES and G.STATE == G.STATES.SELECTING_HAND and G.GAME and G.GAME.blind and G.GAME.blind.in_blind ~= false then
            in_blind = true
        end
        if in_blind then
            local settled_ready, aborted = wait_settled(s, WAIT_NAVIGATE_S)
            if aborted or not M.state then return true end
            if settled_ready then
                s.need_navigate_blind = false
                s.phase, s.phase_t, s.settle_since = "ready", now(), nil
                log_line("NAVIGATE entered blind; continuing in-blind suite jobs")
            end
            return false
        end
        if now() - s.phase_t > WAIT_NAVIGATE_S then
            return timeout_abort(s, "navigate_blind", "state=" .. tostring(G and G.STATE))
        end
        return false
    end

    if s.phase == "ready" then
        if G.STATE ~= G.STATES.SELECTING_HAND then
            if now() - s.phase_t > WAIT_READY_S then return timeout_abort(s, "ready_state") end
            return false
        end
        local settled_ready, aborted = wait_settled(s, WAIT_READY_S)
        if aborted or not M.state then return true end
        if not settled_ready then return false end
        local job = s.jobs[s.i]
        if not job then
            finish(s, "Bench done. See batchy_bench.log")
            return true
        end
        if M.is_consume_bulk_scenario(job.sc) then
            s.phase, s.phase_t, s.settle_since = "consume_ready", now(), nil
            return false
        end
        s.settle_since = nil
        Batchy.config.enable_batching = job.batch
        Batchy._bench_trace = s.trace
        Batchy._trace_lines = nil
        local ok, err = M.apply_scenario(job.sc)
        if not ok then finish(s, "Bench failed: " .. tostring(err)) return true end
        s.start_dollars = G.GAME and G.GAME.dollars
        s.seq0 = Batchy.hand_seq or 0
        s.chips0 = G.GAME and G.GAME.chips
        s.t_score = nil
        s.t0 = now()
        s.play_limit_s = job.sc.play_timeout_s or WAIT_PLAY_S
        s.phase, s.phase_t, s.settle_since = "playing", now(), nil
        local batch_lbl = job.control_pass and ("control-" .. job.control_pass) or tostring(job.batch)
        local status = string.format("Running %s (batch %s) %d/%d", job.name, batch_lbl == "true" and "on" or (batch_lbl == "false" and "off" or batch_lbl), s.i, #s.jobs)
        Batchy.ui.status = status
        log_line(string.format("START scenario=%s | batch=%s | start_dollars=%s | run %d/%d",
            job.name, batch_lbl, tostring(s.start_dollars), s.i, #s.jobs))
        Batchy._bench_active = true
        Batchy._bench_scenario = job.name
        Batchy._bench_batch = job.batch
        Batchy._bench_log_fp = M.log_fingerprint
        M.log_fingerprint("FINGERPRINT start scenario=" .. job.name .. " batch=" .. batch_lbl)
        M.notify(status)
        G.FUNCS.play_cards_from_highlighted()
        return false
    elseif s.phase == "playing" then
        local last = Batchy.last_hand
        local scored = hand_scored(s)
        local hand_done = scored and G.STATE == G.STATES.SELECTING_HAND
        if hand_done and scoring_settled() and not s.t_score then s.t_score = now() - s.t0 end
        local settled = hand_done and scoring_settled()
        if settled then
            s.settle_since = s.settle_since or now()
            if now() - s.settle_since < SETTLE_DEBOUNCE_S then return false end
            local job = s.jobs[s.i]
            local score = read_hand_score(s)
            s.end_state_hash = M.current_state_hash()
            if s.end_state_hash then
                M.log_fingerprint("FINGERPRINT end scenario=" .. job.name .. " batch=" .. tostring(job.batch))
            end
            local verdict = check_pair(s, job, score)
            local line = string.format(
                "%s | scenario=%s | seed=%s | batch=%s | presentation=%s | min_reps=%s | eval_s=%.4f | to_score_s=%s | total_s=%.2f | triggers=%d multi=%d folded=%d folded_triggers=%d ui_suppressed=%d | score=%s log10=%s | check=%s",
                os.date("%Y-%m-%dT%H:%M:%S"), job.name, job.sc.seed or "?", tostring(job.batch),
                tostring(Batchy.config.presentation), tostring(Batchy.config.min_reps_to_batch),
                (last and last.seconds) or 0, s.t_score and string.format("%.2f", s.t_score) or "?", now() - s.t0,
                (last and last.triggers) or 0, (last and last.multi) or 0,
                (last and last.folded) or 0, (last and last.folded_reps) or 0, (last and last.suppressed) or 0,
                fmt_chips(score), tostring(score_log10(score) and string.format("%.4f", score_log10(score)) or "?"), verdict)
            log_line(line)
            if Batchy._trace_lines then
                for _, tl in ipairs(Batchy._trace_lines) do log_line("TRACE " .. tl) end
                Batchy._trace_lines = nil
            end
            s.results[#s.results + 1] = { job = job, last = last, total = now() - s.t0 }
            s.i = s.i + 1
            s.phase, s.phase_t, s.settle_since = "ready", now(), nil
        elseif now() - s.phase_t > (s.play_limit_s or WAIT_PLAY_S) then
            return timeout_abort(s, "hand_play", play_diag(s))
        else
            s.settle_since = nil
        end
        return false
    end
    return true
end

local function step_safe()
    local ok, ret = pcall(step)
    if not ok then
        local s = M.state
        log_line("ERROR step | " .. tostring(ret))
        finish(s, "Bench aborted: " .. tostring(ret))
        return true
    end
    return ret
end
M.step_for_test = step_safe

function M.parse_skip_list(s)
    local out = {}
    if not s or s == "" then return out end
    for part in tostring(s):gmatch("[^,]+") do
        part = part:match("^%s*(.-)%s*$")
        if part ~= "" then out[#out + 1] = part end
    end
    return out
end

function M.parse_run_console_args(args)
    local extra = {}
    for i = 2, #(args or {}) do
        local a = args[i]
        if type(a) ~= "string" then goto continue end
        if a == "trace" then extra.trace = true end
        if a == "on" or a == "batch=on" or (a == "batch" and args[i + 1] == "on") then extra.batch = true end
        if a == "off" or a == "batch=off" or (a == "batch" and args[i + 1] == "off") then extra.batch = false end
        ::continue::
    end
    return extra
end

function M.parse_only_list(s)
    return M.parse_skip_list(s)
end

function M.resolve_scenario_names(names, opts)
    opts = opts or {}
    if opts.only and #opts.only > 0 then return opts.only end
    local out = {}
    local skip_set = {}
    for _, n in ipairs(opts.skip or {}) do skip_set[n] = true end
    for _, n in ipairs(names) do if not skip_set[n] then out[#out + 1] = n end end
    return out
end

function M.parse_suite_console_args(args)
    local extra = {}
    for i = 2, #(args or {}) do
        local a = args[i]
        if type(a) == "string" then
            local sk = a:match("^skip=(.+)$")
            if sk then extra.skip = M.parse_skip_list(sk) end
            if a == "control" then extra.control = true end
            if a == "trace" then extra.trace = true end
            if a == "order=on_first" then extra.order = "on_first" end
            local only = a:match("^only=(.+)$")
            if only then extra.only = M.parse_only_list(only) end
        end
    end
    return extra
end

function M.build_jobs(names, opts)
    opts = opts or {}
    names = M.resolve_scenario_names(names, opts)
    local ctx = opts.start_context or "blind"
    local skipped_shop = {}
    local skipped_shop_seen = {}
    local function skip_shop_name(n)
        if skipped_shop_seen[n] then return end
        skipped_shop_seen[n] = true
        skipped_shop[#skipped_shop + 1] = n
    end
    local jobs = {}
    if opts.control then
        for _, n in ipairs(names) do
            local sc = Batchy.bench_scenarios[n]
            if sc and not sc.bench_skip then
                if M.is_shop_scenario(sc) and ctx ~= "shop" then
                    skip_shop_name(n)
                else
                    jobs[#jobs + 1] = { name = n, sc = sc, batch = false, control_pass = 1 }
                    jobs[#jobs + 1] = { name = n, sc = sc, batch = false, control_pass = 2 }
                end
            end
        end
        return jobs, opts.skip or {}, skipped_shop
    end
    local default_batches = opts.order == "on_first" and { true, false } or { false, true }
    local batches = opts.batch == nil and default_batches or { opts.batch }
    for _, b in ipairs(batches) do
        for _, n in ipairs(names) do
            local sc = Batchy.bench_scenarios[n]
            if sc and not sc.bench_skip then
                if M.is_shop_scenario(sc) and ctx ~= "shop" then
                    skip_shop_name(n)
                else
                    jobs[#jobs + 1] = { name = n, sc = sc, batch = b }
                end
            end
        end
    end
    if ctx == "shop" and #jobs > 0 then
        local shop_jobs, blind_jobs = {}, {}
        for _, j in ipairs(jobs) do
            if M.is_shop_scenario(j.sc) then shop_jobs[#shop_jobs + 1] = j else blind_jobs[#blind_jobs + 1] = j end
        end
        jobs = {}
        for _, j in ipairs(shop_jobs) do jobs[#jobs + 1] = j end
        for _, j in ipairs(blind_jobs) do jobs[#jobs + 1] = j end
    end
    return jobs, opts.skip or {}, skipped_shop
end

-- names: list of scenario names (suite repeats each with batching off, then on)
function M.start(names, opts)
    opts = opts or {}
    Batchy.ui = Batchy.ui or { status = "" }
    if M.state then return false, "Bench already running." end
    local ok, why, ctx = M.can_start()
    if not ok then return false, why end
    opts.start_context = ctx
    local problems = {}
    for _, n in ipairs(names) do
        local a, sc = M.available(n)
        if not a then return false, sc end
        for _, b in ipairs(M.validate(sc)) do problems[#problems + 1] = n .. ": " .. b end
    end
    if #problems > 0 then
        return false, "Bench scenario has unknown keys (nothing was changed): " .. table.concat(problems, "; ")
    end
    local jobs, skipped, skipped_shop = M.build_jobs(names, opts)
    if #jobs == 0 then
        if skipped_shop and #skipped_shop > 0 then
            return false, "No runnable jobs. Shop-exit scenarios need the shop: start bench while G.STATE is SHOP."
        end
        return false, "Bench: no runs left (all scenarios skipped?)."
    end
    local first_shop = jobs[1] and M.is_shop_scenario(jobs[1].sc)
    local need_nav = false
    if ctx == "shop" then
        for _, j in ipairs(jobs) do
            if not M.is_shop_scenario(j.sc) then need_nav = true; break end
        end
    end
    local first_consume = jobs[1] and M.is_consume_bulk_scenario(jobs[1].sc)
    local phase = "ready"
    if ctx == "shop" and first_shop then phase = "shop_ready"
    elseif first_consume then phase = "consume_ready" end
    M.state = {
        jobs = jobs, i = 1, phase = phase, phase_t = now(), settle_since = nil,
        results = {}, mismatches = 0, nondeterministic = 0,
        restore_batch = Batchy.config.enable_batching,
        baseline = bench_state.capture(),
        shop_frame = bench_shop.capture_run_frame and bench_shop.capture_run_frame() or nil,
        need_navigate_blind = need_nav,
        start_context = ctx,
        trace = opts.trace == true,
    }
    local mode = opts.control and "control" or "ab"
    log_line(string.format("START suite | mode=%s | runs=%d | log=%s", mode, #jobs, M.bench_log_path()))
    if #skipped > 0 then
        log_line("SKIP scenarios | " .. table.concat(skipped, ", "))
    end
    if skipped_shop and #skipped_shop > 0 then
        log_line("SKIP shop-exit scenarios (start bench from shop) | " .. table.concat(skipped_shop, ", "))
    end
    if ctx == "shop" then
        log_line("START context=shop | shop jobs run first via cash_out then auto blind entry")
    end
    if opts.only and #opts.only > 0 then
        log_line("ONLY scenarios | " .. table.concat(opts.only, ", "))
    end
    Batchy.ui.status = string.format("Bench started (%d runs)...", #jobs)
    -- Vanilla would otherwise animate thousands of triggers; the A/B is about evaluation cost.
    if _G.Talisman and Talisman.config_file then
        M.state.restore_anims = Talisman.config_file.disable_anims
        Talisman.config_file.disable_anims = true
    end
    -- Keep Amulet's coroutine frametime: forcing math.huge runs huge hands in one slice and can
    -- crash LÖVE/LuaJIT (KERNELBASE 0xe24c4a04). evaluate_play_intro/after still span the whole hand.
    G.E_MANAGER:add_event(Event({ trigger = "condition", blocking = false, blockable = false, func = step_safe }), "other")
    return true, string.format("Bench started: %d runs. Log: %s", #jobs, M.bench_log_path())
end

-- Config-tab button entry: closes the menu (the game is paused behind it) and starts.
function M.start_from_ui(which)
    local names = (which == "suite" or which == nil) and M.suite_names or { which }
    local ok, msg = M.can_start()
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
    opts = opts or {}
    local ok, msg = M.start(M.suite_names, opts)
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
