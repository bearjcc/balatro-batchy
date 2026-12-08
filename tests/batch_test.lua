-- Behavioural tests for lib/batch.lua against a faithful stub of Steamodded 26.1002.0's
-- score_card loop. Called from run.lua with: ctx = { check, root, load_mod, allow, block_fold, fold }.
return function(T)
    local check, block_fold, allow = T.check, T.block_fold, T.allow

    local function reset_globals()
        _G.percent, _G.percent_delta = 0, 0.08
        _G.hand_chips, _G.mult = 100, 10
        _G.mod_mult = function(v) return v end
        _G.mod_chips = function(v) return v end
    end

    local W -- current world
    local function new_world(o)
        reset_globals()
        W = { ces = 0, uht = 0, last_uht = nil, triggers = 0, n = o.n or 5, jokers = o.jokers or {}, joker_copies = o.joker_copies or 1,
              card = o.card, fail_on_trigger = o.fail_on_trigger }
        _G.SMODS = {
            Scoring_Parameters = { chips = { current = 100 }, mult = { current = 10 } },
            calculation_keys = nil,
        }
        local S = _G.SMODS
        _G.G = { C = { FILTER = {}, UI = { TEXT_LIGHT = {} } }, FUNCS = {}, hand = { cards = {} } }
        _G.card_eval_status_text = function() W.ces = W.ces + 1 end
        _G.update_hand_text = function(_, v) W.uht = W.uht + 1; W.last_uht = v end
        _G.eval_card = function(c, ctx)
            if ctx.main_scoring then return { playing_card = { chips = 11, scored_card = c } } end
            return {}
        end
        S.calculate_quantum_enhancements = function() end
        S.calculate_card_areas = function(kind, ctx, effects)
            if kind ~= "jokers" then return end
            for _, jk in ipairs(W.jokers) do
                for _ = 1, W.joker_copies do
                    effects[#effects + 1] = { jokers = { mult_mod = jk.mult, card = { config = { center = { key = jk.key } } } } }
                end
            end
        end
        S.calculate_repetitions = function(card, ctx, reps)
            for i = 2, W.n do reps[i] = { { message = "Again!", card = card } } end
        end
        S.calculate_effect = function() _G.card_eval_status_text() end
        local function apply(sec)
            if sec.chips then _G.hand_chips = _G.hand_chips + sec.chips; S.Scoring_Parameters.chips.current = _G.hand_chips end
            if sec.chip_mod then _G.hand_chips = _G.hand_chips + sec.chip_mod; S.Scoring_Parameters.chips.current = _G.hand_chips end
            if sec.mult_mod then _G.mult = _G.mult + sec.mult_mod; S.Scoring_Parameters.mult.current = _G.mult end
            if sec.mult then _G.mult = _G.mult + sec.mult; S.Scoring_Parameters.mult.current = _G.mult end
            if sec.x_mult then _G.mult = _G.mult * sec.x_mult; S.Scoring_Parameters.mult.current = _G.mult end
            _G.card_eval_status_text(); _G.update_hand_text({}, { chips = _G.hand_chips, mult = _G.mult })
        end
        S.trigger_effects = function(effects)
            if W.fail_on_trigger then error("boom") end
            W.triggers = W.triggers + 1
            for _, e in ipairs(effects) do
                for _, k in ipairs({ "playing_card", "enhancement", "edition", "seals", "jokers" }) do
                    if e[k] then apply(e[k]) end
                end
            end
            return { calculated = true }
        end
        -- verbatim control flow of SMODS.score_card from Steamodded 26.1002.0
        S.score_card = function(card, context)
            local reps = { 1 }
            local j = 1
            while j <= #reps do
                card.repetition_trigger = j > 1 and j - 1
                if reps[j] ~= 1 then
                    local _, eff = next(reps[j])
                    while eff.retrigger_flag do
                        S.calculate_effect(eff, eff.card); j = j + 1; _, eff = next(reps[j])
                    end
                    S.calculate_effect(eff, eff.card)
                    percent = percent + percent_delta
                end
                context.main_scoring = true
                local effects = { eval_card(card, context) }
                S.calculate_quantum_enhancements(card, effects, context)
                context.main_scoring = nil
                context.individual = true
                context.other_card = card
                if next(effects) then
                    S.calculate_card_areas("jokers", context, effects, { main_scoring = true })
                    S.calculate_card_areas("individual", context, effects, { main_scoring = true })
                end
                local flags = S.trigger_effects(effects, card)
                context.individual = nil
                if reps[j] == 1 and flags.calculated then
                    context.repetition = true
                    context.card_effects = effects
                    S.calculate_repetitions(card, context, reps)
                    context.repetition = nil
                    context.card_effects = nil
                end
                j = j + (flags.calculated and 1 or #reps)
                context.other_card = nil
            end
            card.repetition_trigger = nil
        end
        _G.BalatroFast = { config = { enable_batching = true, min_reps_to_batch = 2, presentation = "instant", skip_per_trigger_ui = true } }
        for k, v in pairs(o.cfg or {}) do BalatroFast.config[k] = v end
        T.dofile("lib/batch.lua")
        BalatroFast.batch_install({
            fold_math = T.fold, allowlist = allow, guards = T.guards, presentation = T.presentation, block_fold = block_fold,
        })
        return W
    end

    local function snapshot() return { chips = _G.hand_chips, mult = _G.mult, pc = SMODS.Scoring_Parameters.chips.current, pm = SMODS.Scoring_Parameters.mult.current, ces = W.ces, uht = W.uht } end

    local function run_both(o)
        local base_card = function() return { config = { center = { key = o.card_key or "c_base" } }, edition = o.edition, seal = o.seal } end
        new_world(o); local ctx = { cardarea = "play" }
        BalatroFast._orig_score_card(base_card(), ctx)
        local vanilla = snapshot()
        new_world(o); ctx = { cardarea = "play" }
        SMODS.score_card(base_card(), ctx)
        local ours = snapshot()
        return vanilla, ours, W
    end

    local function same(a, b, label)
        check(block_fold.near(a.chips, b.chips), label .. " chips " .. tostring(a.chips) .. " vs " .. tostring(b.chips))
        check(block_fold.near(a.mult, b.mult), label .. " mult " .. tostring(a.mult) .. " vs " .. tostring(b.mult))
    end

    -- A: plain card + allowlisted joker folds exactly, with no per-trigger UI, state synced
    do
        local v, o, w = run_both({ n = 5, jokers = { { key = "j_smiley", mult = 5 } } })
        same(v, o, "A fold")
        check(o.ces == 0, "A: folded block emits no per-trigger messages (got " .. o.ces .. ")")
        check(v.ces > 5, "A: vanilla did emit per-trigger messages")
        check(o.uht == 1, "A: exactly one hand-text update (got " .. o.uht .. ")")
        check(block_fold.near(o.pc, o.chips) and block_fold.near(o.pm, o.mult), "A: Scoring_Parameters.current synced")
        check(w.triggers == 0, "A: trigger_effects never ran for the folded block")
        check(w.last_uht and block_fold.near(w.last_uht.chips, o.chips), "A: hand text shows final chips")
    end

    -- A2: stats via evaluate_play hook accounting
    do
        new_world({ n = 5, jokers = { { key = "j_smiley", mult = 5 } } })
        G.FUNCS.evaluate_play = function() SMODS.score_card({ config = { center = { key = "c_base" } } }, {}) end
        BalatroFast._eval_hooked = nil
        check(BalatroFast.hook_evaluate_play(), "hook installs when G.FUNCS.evaluate_play exists")
        G.FUNCS.evaluate_play()
        local lh = BalatroFast.last_hand
        check(lh and lh.folded == 1 and lh.folded_reps == 5 and lh.candidates == 1, "stats: folded block counted")
        check(lh and lh.summary:find("folded=1", 1, true) ~= nil, "summary line mentions folded count")
    end

    -- B: non-allowlisted joker: not folded, exact totals, first trigger shown, rest silenced
    do
        local v, o, w = run_both({ n = 5, jokers = { { key = "j_ceremonial", mult = 5 } } })
        same(v, o, "B unfolded")
        check(w.triggers == 5, "B: all five triggers still ran (got " .. w.triggers .. ")")
        check(o.ces < v.ces and o.ces == 2, "B: only the first trigger's messages shown (got " .. o.ces .. " vs vanilla " .. v.ces .. ")")
        check(block_fold.near(o.pc, o.chips) and block_fold.near(o.pm, o.mult), "B: params synced")
        check(_G.card_eval_status_text ~= nil and _G.update_hand_text ~= nil, "B: UI functions restored")
        check(w.last_uht and block_fold.near(w.last_uht.chips, o.chips) and block_fold.near(w.last_uht.mult, o.mult), "B: one merged hand-text update with final totals")
    end

    -- B2: the reject reason is recorded
    do
        new_world({ n = 5, jokers = { { key = "j_ceremonial", mult = 5 } } })
        G.FUNCS.evaluate_play = function() SMODS.score_card({ config = { center = { key = "c_base" } } }, {}) end
        BalatroFast._eval_hooked = nil; BalatroFast.hook_evaluate_play(); G.FUNCS.evaluate_play()
        local lh = BalatroFast.last_hand
        check(lh.rejects["not allowlisted: j_ceremonial"] == 1, "reject reason recorded")
        check(lh.suppressed == 1 and lh.folded == 0, "suppressed counted, nothing folded")
    end

    -- C: presentation=full is exactly vanilla
    do
        local v, o = run_both({ n = 5, jokers = { { key = "j_smiley", mult = 5 } }, cfg = { presentation = "full" } })
        same(v, o, "C full")
        check(o.ces == v.ces and o.uht == v.uht, "C: full presentation keeps every vanilla UI call")
    end

    -- D: below the min-repetition threshold nothing changes
    do
        local v, o, w = run_both({ n = 3, jokers = { { key = "j_smiley", mult = 5 } }, cfg = { min_reps_to_batch = 6 } })
        same(v, o, "D below threshold")
        check(o.ces == v.ces and o.uht == v.uht and w.triggers == 3, "D: below threshold = vanilla behaviour")
    end

    -- E: skip_per_trigger_ui off => unfolded multi-trigger blocks keep their UI
    do
        local v, o = run_both({ n = 5, jokers = { { key = "j_ceremonial", mult = 5 } }, cfg = { skip_per_trigger_ui = false } })
        same(v, o, "E ui kept")
        check(o.ces == v.ces, "E: skip_per_trigger_ui=false leaves UI alone")
    end

    -- F: errors propagate and UI functions are restored
    do
        new_world({ n = 5, jokers = { { key = "j_ceremonial", mult = 5 } }, fail_on_trigger = true })
        local ces, uht = _G.card_eval_status_text, _G.update_hand_text
        local ok, err = pcall(SMODS.score_card, { config = { center = { key = "c_base" } } }, {})
        check(not ok and tostring(err):find("boom"), "F: error propagates")
        check(_G.card_eval_status_text == ces and _G.update_hand_text == uht, "F: globals intact after error")
        check(BalatroFast._fold_context == nil, "F: fold context cleared after error")
    end

    -- G: Loopy-style expansion: every allowlisted joker effect repeated 41x inside the block
    do
        local v, o, w = run_both({ n = 2, joker_copies = 41, jokers = { { key = "j_smiley", mult = 5 }, { key = "j_greedy_joker", mult = 3 }, { key = "j_scholar", mult = 4 } } })
        same(v, o, "G loopy expansion")
        check(w.triggers == 0 and o.ces == 0, "G: expanded block folded with no UI")
    end

    -- H: edition owned by the scored card (key lives on card.edition, not on the center)
    do
        local function ed_world()
            new_world({ n = 4, jokers = {} })
            _G.eval_card = function(c, ctx)
                if ctx.main_scoring then return { playing_card = { chips = 11, scored_card = c }, edition = { chip_mod = 50, scored_card = c } } end
                return {}
            end
        end
        local function card(ed) return { config = { center = { key = "c_base" } }, edition = ed and { key = ed } } end
        ed_world(); BalatroFast._orig_score_card(card("e_foil"), {}); local v = snapshot()
        ed_world(); SMODS.score_card(card("e_foil"), {}); local o = snapshot()
        same(v, o, "H foil"); check(o.ces == 0 and o.uht == 1, "H: foil card folds")
        ed_world(); SMODS.score_card(card("e_negative"), {}); local n = snapshot()
        check(n.ces > 0, "H: non-allowlisted edition is not folded")
    end

    -- I: lucky enhancement hides random mult in playing_card: must never fold
    do
        new_world({ n = 5, jokers = {} })
        _G.eval_card = function(c, ctx)
            if ctx.main_scoring then return { playing_card = { chips = 11, mult = 20, scored_card = c } } end
            return {}
        end
        SMODS.score_card({ config = { center = { key = "m_lucky" } } }, {})
        check(W.triggers == 5 and W.ces > 0 and W.ces ~= 0, "I: m_lucky is not folded (random roll per trigger)")
        local ops, why = block_fold.extract_ops_from_effects({ { playing_card = { chips = 11, mult = 20 } } }, { config = { center = { key = "m_lucky" } } }, { individual = true }, allow)
        check(ops == nil and why:find("m_lucky"), "I: extract rejects m_lucky with reason")
    end

    -- J: effects with side effects (dollars, extra, func) are never folded
    do
        for _, k in ipairs({ "p_dollars", "dollars", "extra", "func", "level_up" }) do
            local eff = { { jokers = { mult_mod = 4, [k] = 1, card = { config = { center = { key = "j_smiley" } } } } } }
            local ops, why = block_fold.extract_ops_from_effects(eff, { config = { center = { key = "c_base" } } }, { individual = true }, allow)
            check(ops == nil and why and why:find(k, 1, true), "J: " .. k .. " blocks fold")
        end
        -- UI-only keys are fine
        local eff = { { jokers = { mult_mod = 4, message = "hi", colour = {}, card = { config = { center = { key = "j_smiley" } } } } } }
        check(block_fold.extract_ops_from_effects(eff, { config = { center = { key = "c_base" } } }, { individual = true }, allow) ~= nil, "J: message/colour do not block fold")
    end

    -- K: calculation_keys gating (when Steamodded is present, only keys it processes count)
    do
        _G.SMODS = { calculation_keys = { "chips", "mult", "x_mult", "message", "p_dollars", "extra" } }
        local eff = { { playing_card = { chips = 11, bogus_key = 3 } } }
        check(block_fold.extract_ops_from_effects(eff, { config = { center = { key = "c_base" } } }, { individual = true }, allow) ~= nil, "K: unknown non-calculation key ignored")
        local eff2 = { { playing_card = { chips = 11, p_dollars = 2 } } }
        check(block_fold.extract_ops_from_effects(eff2, { config = { center = { key = "c_base" } } }, { individual = true }, allow) == nil, "K: calculation key we cannot fold rejects")
        _G.SMODS = nil
    end

    -- L: Iterum (retrigger + fixed xmult per scored card) and Loopy registry shape
    do
        local it = allow.get("j_cry_iterum")
        check(it and it.contexts.individual and it.contexts.repetition, "L: Iterum allowed for its individual xmult")
        check(allow.can_batch_key("j_cry_iterum", { individual = true }), "L: Iterum folds in individual context")
        local lp = allow.get("j_cry_loopy")
        check(lp and lp.role == "retrigger" and lp.purity == "pure", "L: Loopy is on the allowlist as a pure retrigger source")
        check(not allow.can_batch_key("j_cry_loopy", { individual = true }), "L: Loopy itself never contributes a score op")
    end

    -- M: every allowlist key exists in the real game (known_keys.txt from minttop)
    do
        local known = {}
        for line in io.lines(T.root .. "tests/known_keys.txt") do
            if line:sub(1, 1) ~= "#" and line ~= "" then known[line] = true end
        end
        for key in pairs(allow.by_key) do
            check(known[key], "M: allowlist key exists in game: " .. key)
        end
    end
end
