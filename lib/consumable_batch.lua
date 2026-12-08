-- Fold bulk planet / using_consumeable reactions (Constellation +0.1*N, linear p_dollars, etc.).
local Num = require("batchy.lib.num")

local M = {}

local function now()
    if love and love.timer and love.timer.getTime then return love.timer.getTime() end
    return os.clock()
end

function M.is_active()
    return M.active ~= nil and (M.active.n or 0) > 0
end

function M.begin(n, consumeable)
    M.active = {
        n = math.max(1, tonumber(n) or 1),
        consumeable = consumeable,
        t0 = now(),
        in_context = false,
    }
end

function M.finish()
    M.active = nil
end

function M.elapsed()
    if not M.active or not M.active.t0 then return 0 end
    return now() - M.active.t0
end

local function is_constellation_card(card)
    if not card then return false end
    local key = card.config and card.config.center and card.config.center.key
    local name = card.ability and card.ability.name
    return key == "j_constellation" or name == "Constellation"
end

function M.is_constellation_scale(card, args)
    if not is_constellation_card(card) or type(args) ~= "table" then return false end
    return args.ref_value == "x_mult" and (args.scalar_value == "extra" or args.scalar_table == card.ability.extra)
end

local function copy_args(args)
    local out = {}
    for k, v in pairs(args) do out[k] = v end
    return out
end

function M.planet_hand_type(card)
    if not card then return "Pair" end
    local c = card.config and card.config.center
    return (c and c.config and c.config.hand_type) or card.ability.consumeable.hand_type or "Pair"
end

function M.run_vanilla_uses(card, area, n, level_up_fn, opts)
    opts = opts or {}
    local hand = M.planet_hand_type(card)
    area = area or (G and G.consumeables)
    if opts.single_context and M.active then M.active.expand_single_context = true end
    for _ = 1, n do
        if level_up_fn then level_up_fn(card, hand, 1) end
        if SMODS and SMODS.calculate_context then
            SMODS.calculate_context({
                using_consumeable = true,
                consumeable = card,
                area = area or card.from_area,
            })
        end
    end
    if M.active then M.active.expand_single_context = false end
end

function M.run_batched_use(card, area, n, level_up_fn)
    local hand = M.planet_hand_type(card)
    area = area or (G and G.consumeables)
    if level_up_fn then level_up_fn(card, hand, n) end
    if SMODS and SMODS.calculate_context then
        SMODS.calculate_context({
            using_consumeable = true,
            consumeable = card,
            area = area or card.from_area,
        })
    end
end

function M.install()
    if M._installed then return end
    M._installed = true

    if SMODS and SMODS.calculate_context then
        M._orig_ctx = SMODS.calculate_context
        SMODS.calculate_context = function(context, return_table)
            if M.is_active() and type(context) == "table" and context.using_consumeable then
                if not Batchy.config.enable_batching and M.active.expand_single_context then
                    local last
                    for _ = 1, M.active.n do
                        last = M._orig_ctx(context, return_table)
                    end
                    return last
                end
                if Batchy.config.enable_batching then
                    M.active.in_context = true
                    local r = M._orig_ctx(context, return_table)
                    M.active.in_context = false
                    return r
                end
            end
            return M._orig_ctx(context, return_table)
        end
    end

    if SMODS and SMODS.scale_card then
        M._orig_scale = SMODS.scale_card
        SMODS.scale_card = function(card, args)
            if M.is_active() and Batchy.config.enable_batching and M.is_constellation_scale(card, args) and M.active.n > 1 then
                local a = copy_args(args)
                a.scalar_factor = (a.scalar_factor or 1) * M.active.n
                return M._orig_scale(card, a)
            end
            return M._orig_scale(card, args)
        end
    end

    if SMODS and SMODS.calculate_individual_effect then
        M._orig_indiv = SMODS.calculate_individual_effect
        SMODS.calculate_individual_effect = function(effect, scored_card, key, amount, from_edition)
            if M.is_active() and M.active.in_context and Batchy.config.enable_batching and amount then
                if key == "p_dollars" or key == "dollars" or key == "h_dollars" then
                    amount = amount * M.active.n
                end
            end
            return M._orig_indiv(effect, scored_card, key, amount, from_edition)
        end
    end
end

function M.read_constellation_xmult()
    if not (G and G.jokers and G.jokers.cards) then return nil end
    for _, c in ipairs(G.jokers.cards) do
        if is_constellation_card(c) then return c.ability and c.ability.x_mult end
    end
    return nil
end

function M.hand_level(hand_name)
    if not (G and G.GAME and G.GAME.hands and hand_name) then return nil end
    local h = G.GAME.hands[hand_name]
    return h and h.level
end

function M.metrics_snapshot(card)
    local hand = M.planet_hand_type(card)
    return {
        constellation_xmult = M.read_constellation_xmult(),
        hand_level = M.hand_level(hand),
        hand_name = hand,
        consume_n = M.active and M.active.n,
        dollars = G and G.GAME and G.GAME.dollars,
    }
end

function M.metrics_match(a, b)
    if a == nil or b == nil then return false end
    if a.hand_name ~= b.hand_name then return false end
    if not Num.close(a.constellation_xmult, b.constellation_xmult, 1e-9) then
        if tostring(a.constellation_xmult) ~= tostring(b.constellation_xmult) then return false end
    end
    if not Num.close(a.hand_level, b.hand_level, 1e-9) then
        if tonumber(tostring(a.hand_level)) ~= tonumber(tostring(b.hand_level)) then return false end
    end
    if not Num.close(a.dollars, b.dollars, 1e-9) then
        if tonumber(tostring(a.dollars)) ~= tonumber(tostring(b.dollars)) then return false end
    end
    return true
end

return M