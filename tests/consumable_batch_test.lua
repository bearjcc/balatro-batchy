-- consumable_batch: N vanilla using_consumeable passes vs one batched Constellation scale.
return function(T)
    local check = T.check
    local root = T.root

    package.loaded["batchy.lib.num"] = package.loaded["batchy.lib.num"] or T.load_mod("lib/num.lua")
  local cb = T.load_mod("lib/consumable_batch.lua")
    _G.Batchy = { config = { enable_batching = true }, path = root }
    _G.G = {
        GAME = { hands = { Pair = { level = 1 }, }, dollars = 10 },
        jokers = { cards = {} },
        consumeables = {},
    }
    _G.level_up_hand = function(_, hand, _, amount)
        G.GAME.hands[hand].level = (G.GAME.hands[hand].level or 1) + amount
    end
    _G.SMODS = {
        smart_level_up_hand = function(_, hand, _, amount)
            G.GAME.hands[hand].level = (G.GAME.hands[hand].level or 1) + amount
        end,
        calculate_context = function() end,
        scale_card = function(card, args)
            local st = args.scalar_table or args.ref_table
            local scalar = (st and args.scalar_value and st[args.scalar_value]) or 0.1
            local delta = scalar * (args.scalar_factor or 1)
            card.ability.x_mult = (card.ability.x_mult or 1) + delta
            return card.ability.x_mult, delta
        end,
        calculate_individual_effect = function() end,
    }
    cb.install()

    local planet = { config = { center = { config = { hand_type = "Pair" } } }, ability = { consumeable = { hand_type = "Pair" } } }
    local constel = {
        config = { center = { key = "j_constellation" } },
        ability = { name = "Constellation", x_mult = 1, extra = 0.1 }, -- scalar lives on ability.extra
    }
    G.jokers.cards[1] = constel

    local scales = 0
    SMODS.calculate_context = function(ctx)
        if ctx.using_consumeable and constel then
            scales = scales + 1
            SMODS.scale_card(constel, {
                ref_table = constel.ability,
                ref_value = "x_mult",
                scalar_value = "extra",
                no_message = true,
            })
        end
    end

    Batchy.config.enable_batching = false
    scales = 0
    cb.begin(5, planet)
    cb.run_vanilla_uses(planet, G.consumeables, 5, function(c, hand, amt)
        SMODS.smart_level_up_hand(c, hand, true, amt)
    end)
    local off = cb.metrics_snapshot(planet)
    cb.finish()
    check(scales == 5, "vanilla path runs using_consumeable N times (got " .. scales .. ")")
    check(off.hand_level == 6, "vanilla Pair level +5 (got " .. tostring(off.hand_level) .. ")")
    check(math.abs((off.constellation_xmult or 0) - 1.5) < 1e-6, "vanilla constellation +0.1*5")

    Batchy.config.enable_batching = true
    constel.ability.x_mult = 1
    G.GAME.hands.Pair.level = 1
    scales = 0
    cb.begin(5, planet)
    cb.run_batched_use(planet, G.consumeables, 5, function(c, hand, amt)
        SMODS.smart_level_up_hand(c, hand, true, amt)
    end)
    local on = cb.metrics_snapshot(planet)
    cb.finish()
    check(scales == 1, "batched path one using_consumeable sweep (got " .. scales .. ")")
    check(on.hand_level == 6, "batched Pair level +5")
    local match = cb.metrics_match(off, on)
    check(match, string.format(
        "batched metrics match vanilla (off x=%s lvl=%s | on x=%s lvl=%s)",
        tostring(off.constellation_xmult), tostring(off.hand_level),
        tostring(on.constellation_xmult), tostring(on.hand_level)))
end