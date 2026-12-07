local M = {}

local LOG_FILE = "balatro_fast_bench.log"

local function log_line(s)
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

local function find_center(key)
    if G and G.P_CENTERS and G.P_CENTERS[key] then return G.P_CENTERS[key] end
    return nil
end

local function spawn_joker(key, vars)
    if not G or not G.jokers then return nil, "no joker area" end
    local center = find_center(key)
    if not center then return nil, "unknown key " .. key end
    local card = SMODS.create_card({ key = key, area = G.jokers, skip_materialize = true, discover = false, bypass_discovery_center = true, bypass_discovery_ui = true, bypass_back = true })
    if vars then
        for k, v in pairs(vars) do
            if card.ability and card.ability.extra then
                card.ability.extra[k] = v
            end
        end
    end
    card:add_to_deck()
    G.jokers:emplace(card)
    return card
end

local function card_from_spec(spec)
    local rank, suit = spec.rank, spec.suit
    local center = nil
    for _, c in pairs(G.P_CARDS) do
        if c.value == rank and c.suit == suit then center = c break end
    end
    if not center then return nil end
    local card = Card(G.hand.T.x, G.hand.T.y, G.CARD_W, G.CARD_H, center, G.P_CENTERS.c_base)
    if spec.enhancement and G.P_CENTERS[spec.enhancement] then
        card:set_ability(G.P_CENTERS[spec.enhancement])
    end
    if spec.edition and G.P_CENTERS[spec.edition] then
        card:set_edition({ [spec.edition:sub(3)] = true }, true, true)
    end
    if spec.seal == "Red" and card.set_seal then
        card:set_seal("Red", true)
    end
    return card
end

function M.clear_run_areas()
    if G.jokers and G.jokers.cards then
        for i = #G.jokers.cards, 1, -1 do G.jokers.cards[i]:remove() end
    end
    if G.hand and G.hand.cards then
        for i = #G.hand.cards, 1, -1 do G.hand.cards[i]:remove() end
    end
end

function M.apply_scenario(sc)
    M.clear_run_areas()
    if sc.seed and G and G.GAME then
        G.GAME.pseudorandom.seed = sc.seed
    end
    for _, key in ipairs(sc.jokers or {}) do
        local vars = sc.joker_vars and sc.joker_vars[key]
        local extra = vars and vars.extra
        local c, err = spawn_joker(key, extra)
        if not c then return false, err end
    end
    for _, spec in ipairs(sc.hand or {}) do
        local c = card_from_spec(spec)
        if c then
            c:add_to_deck()
            G.hand:emplace(c)
        end
    end
    return true
end

function M.play_scenario_hand(sc)
    if not G or G.STATE ~= G.STATES.HAND_PLAYED and G.STATE ~= G.STATES.SELECTING_HAND then
        return nil, "start a run and select a blind first (DebugPlus: new run, or load save)"
    end
    local ok, err = M.apply_scenario(sc)
    if not ok then return nil, err end

    local to_play = {}
    for _, idx in ipairs(sc.played_indices or { 1, 2 }) do
        if G.hand.cards[idx] then to_play[#to_play + 1] = G.hand.cards[idx] end
    end
    for _, c in ipairs(to_play) do
        c.highlighted = true
    end

    local t0 = love.timer.getTime()
    G.FUNCS.evaluate_play()
    local t1 = love.timer.getTime()
    return { seconds = t1 - t0, batching = BalatroFast.config.enable_batching }
end

function M.run_named(name, opts)
    opts = opts or {}
    local scenarios = BalatroFast.bench_scenarios
    local sc = scenarios[name]
    if not sc then return "Unknown scenario: " .. tostring(name), "ERROR" end
    if sc.needs_cryptid and not (SMODS.Mods and SMODS.Mods.Cryptid) then
        return "Scenario needs Cryptid: " .. name, "ERROR"
    end
    if opts.batch ~= nil then
        BalatroFast.config.enable_batching = opts.batch
    end
    local prev = BalatroFast.config.presentation
    if opts.instant_ui then BalatroFast.config.presentation = "instant" end

    local result, err = M.play_scenario_hand(sc)
    BalatroFast.config.presentation = prev

    if not result then return err or "bench failed", "ERROR" end
    local line = string.format(
        "%s | scenario=%s | seed=%s | batch=%s | score_time_s=%.4f",
        os.date("%Y-%m-%dT%H:%M:%S"),
        name,
        sc.seed or "?",
        tostring(result.batching),
        result.seconds
    )
    log_line(line)
    return line .. "\nLog: " .. M.bench_log_path(), "INFO"
end

function M.run_suite(opts)
    opts = opts or {}
    local names = { "light_pair_jolly", "medium_hack_red", "heavy_cryptid_retrigger", "pathological_canvas_chain" }
    local out = {}
    for _, on in ipairs({ false, true }) do
        for _, n in ipairs(names) do
            local msg, lvl = M.run_named(n, { batch = on, instant_ui = true })
            out[#out + 1] = msg
        end
    end
    return table.concat(out, "\n"), "INFO"
end

function M.list()
    local lines = {}
    for k, v in pairs(BalatroFast.bench_scenarios) do
        lines[#lines + 1] = k .. " - " .. (v.description or "")
    end
    table.sort(lines)
    return table.concat(lines, "\n")
end

return M