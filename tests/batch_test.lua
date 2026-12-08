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
        S.calculate_repetitions = o.reps_fn or function(card, ctx, reps)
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
        _G.Batchy = { config = { enable_batching = true, min_reps_to_batch = 2, presentation = "instant", skip_per_trigger_ui = true } }
        for k, v in pairs(o.cfg or {}) do Batchy.config[k] = v end
        T.dofile("lib/batch.lua")
        Batchy.batch_install({
            fold_math = T.fold, allowlist = allow, guards = T.guards, presentation = T.presentation, block_fold = block_fold,
        })
        return W
    end

    local function snapshot() return { chips = _G.hand_chips, mult = _G.mult, pc = SMODS.Scoring_Parameters.chips.current, pm = SMODS.Scoring_Parameters.mult.current, ces = W.ces, uht = W.uht } end

    local function run_both(o)
        local base_card = function() return { config = { center = { key = o.card_key or "c_base" } }, edition = o.edition, seal = o.seal } end
        new_world(o); local ctx = { cardarea = "play" }
        Batchy._orig_score_card(base_card(), ctx)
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
        Batchy._eval_hooked = nil
        check(Batchy.hook_evaluate_play(), "hook installs when G.FUNCS.evaluate_play exists")
        G.FUNCS.evaluate_play()
        local lh = Batchy.last_hand
        check(lh and lh.folded == 1 and lh.folded_reps == 5 and lh.candidates == 1, "stats: folded block counted")
        check(lh and lh.summary:find("folded=1", 1, true) ~= nil, "summary line mentions folded count")
    end

    -- A3: foldable block but repetitions below min_reps (no fold) must match vanilla order
    do
        local v, o, w = run_both({ n = 3, jokers = { { key = "j_smiley", mult = 5 } }, cfg = { min_reps_to_batch = 4 } })
        same(v, o, "A3 fold-candidate no-fold")
        check(w.triggers == 3, "A3: three triggers (got " .. w.triggers .. ")")
        check(o.ces > 0, "A3: unfolded path still ran triggers")
    end

    -- R: pathological-like stack (allowlisted + retrigger, no fold) matches vanilla
    do
        local reps_fn = function(card, ctx, reps)
            for i = 2, 3 do reps[i] = { { message = "Again!", card = card } } end
        end
        local v, o = run_both({
            n = 1, joker_copies = 2,
            jokers = { { key = "j_cavendish", mult = 0 }, { key = "j_smiley", mult = 5 }, { key = "j_abstract", mult = 3 } },
            reps_fn = reps_fn,
            cfg = { min_reps_to_batch = 4 },
        })
        same(v, o, "R canvas-like no-fold")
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
        Batchy._eval_hooked = nil; Batchy.hook_evaluate_play(); G.FUNCS.evaluate_play()
        local lh = Batchy.last_hand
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
        check(Batchy._fold_context == nil, "F: fold context cleared after error")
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
        ed_world(); Batchy._orig_score_card(card("e_foil"), {}); local v = snapshot()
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

    -- N: nested joker-on-joker retrigger chain (M Stack retriggered by Chad). SMODS inserts the
    -- joker-retrigger messages as entries flagged retrigger_flag; they are NOT card triggers.
    -- Regression: folding used #reps (36) instead of the real trigger count (31), which made
    -- heavy_cryptid_retrigger score 7.7e178 batched vs 1.8e105 vanilla on the real game.
    local function chain_reps(mstack, chad)
        return function(card, ctx, reps)
            local function real() return { retriggers = { repetitions = 1, card = card, message = "Again!" } } end
            local function flagged() return { retriggers = { repetitions = 1, card = card, message = "Again!", retrigger_flag = true } } end
            for _ = 1, mstack do reps[#reps + 1] = real() end
            for _ = 1, chad do
                reps[#reps + 1] = flagged()
                for _ = 1, mstack do reps[#reps + 1] = real() end
            end
        end
    end
    local function chain_world(extra, reps_fn)
        extra.reps_fn = reps_fn or chain_reps(5, 5)
        new_world(extra)
        _G.eval_card = function(c, ctx)
            if ctx.main_scoring then return { playing_card = { chips = 7, x_mult = 2, mult = 3, scored_card = c } } end
            return {}
        end
    end
    do
        local function card() return { config = { center = { key = "c_base" } } } end
        chain_world({}); Batchy._orig_score_card(card(), { cardarea = "play" }); local v = snapshot()
        chain_world({}); SMODS.score_card(card(), { cardarea = "play" }); local o = snapshot()
        same(v, o, "N nested chain")
        local reps = { 1 }; chain_reps(5, 5)(card(), {}, reps)
        check(#reps == 36 and Batchy.trigger_count(reps) == 31, "N: trigger_count ignores retrigger_flag entries (#reps=" .. #reps .. ")")
        check(o.ces == 0, "N: chain folded without per-trigger UI")
        -- stats through the evaluate_play hook, batching on and off must agree on trigger counts
        local function hand(on)
            chain_world({ cfg = { enable_batching = on } })
            G.FUNCS.evaluate_play = function() SMODS.score_card(card(), { cardarea = "play" }) end
            Batchy._eval_hooked = nil; Batchy.hook_evaluate_play(); G.FUNCS.evaluate_play()
            return Batchy.last_hand
        end
        local on, off = hand(true), hand(false)
        check(on.triggers == 31 and off.triggers == 31, "N: triggers=31 with batching on (" .. on.triggers .. ") and off (" .. off.triggers .. ")")
        check(on.folded == 1 and on.folded_reps == 31, "N: folded_reps counts real triggers (" .. tostring(on.folded_reps) .. ")")
        check(off.scored == 1 and off.multi == 1 and off.folded == 0, "N: stats are collected with batching off")
    end

    -- O: a repetition entry that does real work (post_trigger effect with xmult) must not be dropped
    do
        local function card() return { config = { center = { key = "c_base" } } } end
        local function w()
            chain_world({}, function(c, ctx, reps)
                for _ = 1, 4 do
                    reps[#reps + 1] = { jokers = { x_mult = 1.5, retrigger_flag = true, card = c } }
                    reps[#reps + 1] = { retriggers = { repetitions = 1, card = c, message = "Again!" } }
                end
            end)
        end
        w(); Batchy._orig_score_card(card(), { cardarea = "play" }); local v = snapshot()
        w(); SMODS.score_card(card(), { cardarea = "play" }); local o = snapshot()
        same(v, o, "O effectful repetition entries")
        check(not block_fold.reps_inert({ 1, { jokers = { x_mult = 1.5, retrigger_flag = true } } }), "O: reps_inert rejects scoring entries")
        check(block_fold.reps_inert({ 1, { retriggers = { repetitions = 1, message = "Again!", retrigger_flag = true } } }), "O: reps_inert accepts message-only entries")
    end

    -- P: Big-number safe folding. A minimal log10 Big (positive values) stands in for Amulet's.
    do
        local Big = {}; Big.__index = Big
        local function mk(m, e) m = m or 0; e = e or 0
            if m ~= 0 then while m >= 10 do m, e = m / 10, e + 1 end while m < 1 do m, e = m * 10, e - 1 end end
            return setmetatable({ m = m, e = e }, Big) end
        local function B(x) if getmetatable(x) == Big then return x end if x == 0 then return mk(0, 0) end return mk(x, 0) end
        function Big:mul(o) o = B(o); if self.m == 0 or o.m == 0 then return mk(0) end return mk(self.m * o.m, self.e + o.e) end
        function Big:div(o) o = B(o); return mk(self.m / o.m, self.e - o.e) end
        function Big:add(o) o = B(o); if self.m == 0 then return o end if o.m == 0 then return self end
            local a, b = self, o; if b.e > a.e then a, b = b, a end
            if a.e - b.e > 30 then return a end return mk(a.m + b.m * 10 ^ (b.e - a.e), a.e) end
        function Big:sub(o) o = B(o); if o.m == 0 then return self end
            if self.e - o.e > 30 then return self end return mk(self.m - o.m * 10 ^ (o.e - self.e), self.e) end
        function Big:pow(n) n = tonumber(tostring(n)) or (type(n) == "table" and n.m * 10 ^ n.e) or 1
            local l = (math.log10(self.m) + self.e) * n; local e = math.floor(l); return mk(10 ^ (l - e), e) end
        function Big:eq(o) o = B(o); return self.m == o.m and self.e == o.e end
        function Big:lte(o) o = B(o); if self.e ~= o.e then return self.e < o.e end return self.m <= o.m end
        function Big:abs() return self end
        function Big:log10() return math.log10(self.m) + self.e end
        local saved = _G.to_big
        _G.to_big = B
        local ops = { { t = "mult", k = "mul", v = 2 }, { t = "mult", k = "mul", v = 1.5 }, { t = "mult", k = "add", v = 3 }, { t = "mult", k = "mul", v = 2 }, { t = "chips", k = "add", v = 7 } }
        local NUM = T.load_mod("lib/num.lua")
        local times = 1081 -- 40 M Stack reps x (1 + 25 Chad) + 40 Iterum + 1
        local cf, mf = block_fold.fold_block(ops, times, 100, 10)
        local cu, mu = block_fold.unfold_block(ops, times, 100, 10)
        check(mf:log10() > 308, "P: scenario really exceeds double range (1e" .. string.format("%.0f", mf:log10()) .. ")")
        check(NUM.close(mf, mu, 1e-6), "P: folded mult equals unfolded beyond 1e308 (" .. tostring(mf:log10()) .. " vs " .. tostring(mu:log10()) .. ")")
        check(NUM.close(cf, cu, 1e-9), "P: folded chips equal unfolded")
        _G.to_big = saved
    end

    -- S: after a folded hand, bench-style reset must clear stale Scoring_Parameters before the next batched hand
    do
        local card = function() return { config = { center = { key = "c_base" } } } end
        local ctx = { cardarea = "play" }
        new_world({ n = 5, jokers = { { key = "j_smiley", mult = 5 } } })
        SMODS.score_card(card(), ctx)
        hand_chips, mult = 100, 10
        SMODS.Scoring_Parameters.chips.current = 9e15
        SMODS.Scoring_Parameters.mult.current = 9e15
        W.n = 3
        W.joker_copies = 2
        W.jokers = {
            { key = "j_cavendish", mult = 0 }, { key = "j_smiley", mult = 5 }, { key = "j_abstract", mult = 3 },
        }
        W.triggers = 0
        Batchy.config.min_reps_to_batch = 4
        SMODS.calculate_repetitions = function(c, cctx, reps)
            for i = 2, 3 do reps[i] = { { message = "Again!", card = c } } end
        end
        Batchy.hand_scoring_boundary_reset()
        hand_chips, mult = 100, 10
        Batchy._orig_score_card(card(), ctx)
        local ref = snapshot()
        hand_chips, mult = 100, 10
        W.triggers = 0
        Batchy.hand_scoring_boundary_reset()
        SMODS.score_card(card(), ctx)
        same(ref, snapshot(), "S canvas-like after heavy fold + boundary reset")
    end

    -- R2: unfoldable fold-candidate must recalc reps after trigger (peek is before trigger).
    do
        local calc_calls = 0
        local armed = false
        local function card() return { config = { center = { key = "m_steel" } } } end
        local ctx = { cardarea = "hand" }
        new_world({ n = 25, jokers = {} })
        _G.eval_card = function(c, cctx)
            if cctx.main_scoring then
                return { enhancement = { x_mult = 1.5, scored_card = c } }
            end
            return {}
        end
        SMODS.calculate_card_areas = function() end
        SMODS.calculate_repetitions = function(c, cctx, reps)
            calc_calls = calc_calls + 1
            if armed and cctx.repetition then
                for i = 2, 25 do reps[i] = { { message = "Again!", card = c } } end
            end
        end
        local orig_trig = SMODS.trigger_effects
        SMODS.trigger_effects = function(effects, c)
            armed = true
            return orig_trig(effects, c)
        end
        Batchy.config.enable_batching = true
        Batchy.config.min_reps_to_batch = 2
        calc_calls = 0
        W.triggers = 0
        SMODS.score_card(card(), ctx)
        check(calc_calls == 2, "unfoldable: peek then post-trigger fill_reps (got " .. calc_calls .. " calc_reps calls)")
        check(W.triggers >= 25, "unfoldable: repetitions run after trigger (got triggers=" .. W.triggers .. ")")
    end

    -- R3: Clockwork-like (ordered joker blocks fold) + Chad-scale held steel reps == vanilla.
    do
        local armed = false
        local function steel_card()
            return { config = { center = { key = "m_steel" } }, enhancement = "m_steel" }
        end
        local held_ctx = { cardarea = "hand" }
        new_world({
            n = 25,
            jokers = { { key = "j_cry_clockwork", mult = 0 } },
            reps_fn = function(card, ctx, reps)
                if armed and ctx.repetition then
                    for i = 2, 25 do reps[i] = { { message = "Again!", card = card } } end
                end
            end,
        })
        _G.eval_card = function(c, ctx)
            if ctx.main_scoring and ctx.cardarea == "hand" then
                return { enhancement = { x_mult = 1.5, scored_card = c } }
            end
            return {}
        end
        local orig_areas = SMODS.calculate_card_areas
        SMODS.calculate_card_areas = function(kind, ctx, effects)
            if kind == "jokers" then
                effects[#effects + 1] = {
                    jokers = { x_mult = 2, card = { config = { center = { key = "j_cry_clockwork" } } } },
                }
                return
            end
            return orig_areas(kind, ctx, effects)
        end
        local orig_trig = SMODS.trigger_effects
        SMODS.trigger_effects = function(effects, c)
            armed = true
            return orig_trig(effects, c)
        end
        Batchy.config.min_reps_to_batch = 2
        Batchy.config.enable_batching = false
        local c = steel_card()
        W.triggers = 0
        Batchy._orig_score_card(c, held_ctx)
        local v = snapshot()
        local t_v = W.triggers
        W.triggers = 0
        armed = false
        hand_chips, mult = 100, 10
        Batchy.config.enable_batching = true
        Batchy.hand_scoring_boundary_reset()
        SMODS.score_card(c, held_ctx)
        same(v, snapshot(), "R3 clockwork+steel batched == vanilla chips/mult")
        check(W.triggers == t_v, "R3 clockwork+steel batched trigger count (got " .. W.triggers .. " want " .. t_v .. ")")
        check(t_v >= 25, "R3 vanilla had nested reps (got " .. t_v .. ")")
    end

    -- R: held-in-hand steel + Mime retriggers fold like played-card blocks.
    do
        local function steel_card()
            return { config = { center = { key = "c_base" } }, enhancement = "m_steel" }
        end
        local held_ctx = { cardarea = "hand" }
        new_world({
            n = 25,
            card = steel_card(),
            jokers = {},
            reps_fn = function(card, ctx, reps)
                for i = 2, 25 do reps[i] = { { message = "Again!", card = card } } end
            end,
        })
        _G.eval_card = function(c, ctx)
            if ctx.main_scoring and ctx.cardarea == "hand" then
                return { enhancement = { x_mult = 1.5, scored_card = c } }
            end
            if ctx.main_scoring then return { playing_card = { chips = 5, scored_card = c } } end
            return {}
        end
        SMODS.calculate_card_areas = function() end
        Batchy.config.min_reps_to_batch = 4
        Batchy.config.enable_batching = true
        local c = steel_card()
        Batchy._orig_score_card(c, held_ctx)
        local v = snapshot()
        W.triggers = 0
        hand_chips, mult = 100, 10
        SMODS.score_card(c, held_ctx)
        same(v, snapshot(), "R held steel mime reps batched == vanilla")
        check(W.triggers == 0, "R held steel fold skips per-rep trigger_effects")
    end

    -- Q: Amulet-style split evaluate_play (globals intro/after, scoring spread over coroutine slices).
    -- Stats must cover the whole hand, not just the first slice.
    do
        chain_world({ cfg = { enable_batching = false } })
        local seen_intro, seen_after = 0, 0
        _G.evaluate_play_intro = function() seen_intro = seen_intro + 1 end
        _G.evaluate_play_after = function() seen_after = seen_after + 1 end
        Batchy._eval_hooked = nil
        check(Batchy.hook_evaluate_play(), "Q: split hook installs")
        check(Batchy._eval_hooked == "split", "Q: uses evaluate_play_intro/after when present")
        local function card() return { config = { center = { key = "c_base" } } } end
        _G.evaluate_play_intro()
        SMODS.score_card(card(), { cardarea = "play" })
        check(Batchy.stats ~= nil, "Q: stats still live after the first slice")
        SMODS.score_card(card(), { cardarea = "play" })
        SMODS.score_card(card(), { cardarea = "play" })
        _G.evaluate_play_after()
        local lh = Batchy.last_hand
        check(seen_intro == 1 and seen_after == 1, "Q: original intro/after still called")
        check(lh and lh.scored == 3 and lh.triggers == 93, "Q: stats span all slices (scored=" .. tostring(lh and lh.scored) .. " triggers=" .. tostring(lh and lh.triggers) .. ")")
        check(Batchy.stats == nil, "Q: stats closed after the hand")
        _G.evaluate_play_intro, _G.evaluate_play_after = nil, nil
    end
end
