local fold_math, allowlist, guards, presentation, block_fold

local function now()
    if love and love.timer and love.timer.getTime then return love.timer.getTime() end
    return os.clock()
end

local function log(msg)
    if type(sendInfoMessage) == "function" then
        sendInfoMessage(msg, "Batchy")
    else
        print("[Batchy] " .. msg)
    end
end

local function hook_err(where, err)
    local msg = "Batchy hook " .. where .. ": " .. tostring(err)
    if type(sendErrorMessage) == "function" then sendErrorMessage(msg, "Batchy") else log(msg) end
end

local function new_stats()
    return { scored = 0, multi = 0, triggers = 0, candidates = 0, folded = 0, folded_reps = 0, suppressed = 0, rejects = {} }
end

local function first_effect(t)
    if t then
        local _, eff = next(t)
        return eff
    end
end

-- `reps` (SMODS.calculate_repetitions) holds more entries than there are card triggers: joker
-- retriggers (Chad, Loopy, ...) and post_trigger effects insert entries flagged `retrigger_flag`.
-- Vanilla consumes those inside the `while eff.retrigger_flag` loop and then triggers the card once
-- for the next unflagged entry. So triggers = 1 + number of unflagged entries after the first.
-- Using #reps instead over-counted every nested retrigger chain.
function Batchy.trigger_count(reps)
    local n = 1
    for i = 2, #reps do
        local eff = first_effect(reps[i])
        if not (eff and eff.retrigger_flag) then n = n + 1 end
    end
    return n
end

local function reject_summary(rejects)
    local parts = {}
    for why, n in pairs(rejects) do parts[#parts + 1] = why .. " x" .. n end
    table.sort(parts)
    if #parts == 0 then return "none" end
    return table.concat(parts, "; ")
end

function Batchy.hand_summary(st, cfg, seconds)
    return string.format(
        "hand: scored_cards=%d multi_trigger=%d triggers=%d fold_candidates=%d folded=%d (triggers folded=%d) ui_suppressed=%d | batching=%s presentation=%s min_reps=%s | eval=%.4fs | not folded: %s",
        st.scored, st.multi, st.triggers, st.candidates, st.folded, st.folded_reps, st.suppressed,
        tostring(cfg.enable_batching), tostring(cfg.presentation), tostring(cfg.min_reps_to_batch),
        seconds or 0, reject_summary(st.rejects))
end

function Batchy.sync_scoring_parameters()
    local params = SMODS and SMODS.Scoring_Parameters
    if not params then return end
    if params.chips and hand_chips ~= nil then params.chips.current = hand_chips end
    if params.mult and mult ~= nil then params.mult.current = mult end
end

function Batchy.hand_scoring_boundary_reset()
    presentation.force_restore_ui()
    Batchy._fold_context = nil
    Batchy._rep_peek_cache = nil
    Batchy.sync_scoring_parameters()
end

local function trace_rep(rep, card, ops)
    if not Batchy._bench_trace then return end
    Batchy._trace_lines = Batchy._trace_lines or {}
    local key = card and card.config and card.config.center and card.config.center.key or "?"
    Batchy._trace_lines[#Batchy._trace_lines + 1] = string.format(
        "rep=%s card=%s chips=%s mult=%s ops=%s batch=%s",
        tostring(rep), tostring(key), tostring(hand_chips), tostring(mult),
        ops and "foldable" or "-", tostring(Batchy.config and Batchy.config.enable_batching))
end
Batchy.trace_rep = trace_rep

local SCORE_OP_KEYS = {
    chips = true, chip_mod = true, mult = true, mult_mod = true, x_mult = true, Xmult_mod = true,
    emult = true, xchips = true, Xchip_mod = true,
}

local function effect_source_key(sub)
    if not sub or type(sub) ~= "table" then return "?" end
    local c = sub.card or sub.scored_card
    if c and c.config and c.config.center and c.config.center.key then return c.config.center.key end
    return "?"
end

local function trace_joker_trigger(effects, chips0, mult0)
    if not Batchy._bench_trace or Batchy._fold_context then return end
    Batchy._trace_lines = Batchy._trace_lines or {}
    for _, eff in ipairs(effects or {}) do
        for section, sub in pairs(eff) do
            if type(sub) == "table" then
                local has_score = false
                local parts = {}
                for k, v in pairs(sub) do
                    if SCORE_OP_KEYS[k] then
                        has_score = true
                        parts[#parts + 1] = k .. "=" .. tostring(v)
                    end
                end
                if has_score then
                    Batchy._trace_lines[#Batchy._trace_lines + 1] = string.format(
                        "joker rep=- key=%s section=%s %s chips_before=%s mult_before=%s chips_after=%s mult_after=%s batch=%s",
                        effect_source_key(sub), tostring(section), table.concat(parts, " "),
                        tostring(chips0), tostring(mult0), tostring(hand_chips), tostring(mult),
                        tostring(Batchy.config and Batchy.config.enable_batching))
                end
            end
        end
    end
end

local function begin_hand()
    Batchy.hand_scoring_boundary_reset()
    Batchy.stats = new_stats()
    Batchy._hand_t0 = now()
    if Batchy._bench_trace and G and G.GAME then
        Batchy._trace_lines = Batchy._trace_lines or {}
        Batchy._trace_lines[#Batchy._trace_lines + 1] = string.format(
            "hand_start dollars=%s round_chips=%s batch=%s",
            tostring(G.GAME.dollars), tostring(G.GAME.chips),
            tostring(Batchy.config and Batchy.config.enable_batching))
    end
    if Batchy._bench_active and type(Batchy._bench_log_fp) == "function" then
        local lbl = string.format("FINGERPRINT score scenario=%s batch=%s",
            tostring(Batchy._bench_scenario), tostring(Batchy._bench_batch))
        Batchy._bench_log_fp(lbl)
    end
end

local function end_hand()
    local st = Batchy.stats
    if not st then return end
    Batchy.hand_scoring_boundary_reset()
    local dt = now() - (Batchy._hand_t0 or now())
    Batchy.stats = nil
    Batchy.hand_seq = (Batchy.hand_seq or 0) + 1
    st.seconds = dt
    st.seq = Batchy.hand_seq
    if G and G.GAME then st.round_chips = G.GAME.chips end
    st.summary = Batchy.hand_summary(st, Batchy.config, dt)
    Batchy.last_hand = st
    if Batchy.config.log_hands ~= false then log(st.summary) end
end

-- Per-hand stats, one summary line, timing.
-- Amulet/Talisman runs evaluate_play inside a coroutine that yields every ~0.03 s, so wrapping
-- G.FUNCS.evaluate_play only sees the first slice of a long hand (that is how eval_s read 0.03 s and
-- scored_cards=1 on 5-card hands). Amulet's patched evaluate_play calls the globals
-- evaluate_play_intro / evaluate_play_after by name at the start and end of the whole hand, so when
-- they exist we wrap those. eval time then spans the whole hand, including any coroutine yields.
function Batchy.hook_evaluate_play()
    if Batchy._eval_hooked then return true end
    if type(_G.evaluate_play_intro) == "function" and type(_G.evaluate_play_after) == "function" then
        Batchy._eval_hooked = "split"
        local intro, after = _G.evaluate_play_intro, _G.evaluate_play_after
        _G.evaluate_play_intro = function(...)
            local ok, err = pcall(begin_hand)
            if not ok then hook_err("evaluate_play_intro", err) end
            return intro(...)
        end
        _G.evaluate_play_after = function(...)
            local r1, r2, r3 = after(...)
            local ok, err = pcall(end_hand)
            if not ok then hook_err("evaluate_play_after", err) end
            return r1, r2, r3
        end
        return true
    end
    if not (G and G.FUNCS and G.FUNCS.evaluate_play) then return false end
    Batchy._eval_hooked = "whole"
    local orig = G.FUNCS.evaluate_play
    G.FUNCS.evaluate_play = function(...)
        local ok, err = pcall(begin_hand)
        if not ok then hook_err("evaluate_play.begin", err) end
        local ret = orig(...)
        ok, err = pcall(end_hand)
        if not ok then hook_err("evaluate_play.end", err) end
        return ret
    end
    return true
end

function Batchy.batch_install(lib)
    fold_math = lib.fold_math
    allowlist = lib.allowlist
    guards = lib.guards
    presentation = lib.presentation
    block_fold = lib.block_fold

    Batchy._orig_score_card = SMODS.score_card
    Batchy._orig_trigger_effects = SMODS.trigger_effects
    SMODS.trigger_effects = function(effects, ...)
        if Batchy._bench_trace and not Batchy._fold_context and type(effects) == "table" then
            local c0, m0 = hand_chips, mult
            local r1, r2, r3, r4 = Batchy._orig_trigger_effects(effects, ...)
            trace_joker_trigger(effects, c0, m0)
            return r1, r2, r3, r4
        end
        return Batchy._orig_trigger_effects(effects, ...)
    end
    Batchy.hook_evaluate_play()

    -- Stats are collected whether or not batching is on, so runs can be compared. Our own
    -- repetition passes (inside score_card_batched) do their own accounting.
    Batchy._orig_calc_reps = SMODS.calculate_repetitions
    if type(Batchy._orig_calc_reps) == "function" then
        SMODS.calculate_repetitions = function(card, context, reps, ...)
            local r1, r2 = Batchy._orig_calc_reps(card, context, reps, ...)
            local ok, err = pcall(function()
                local st = Batchy.stats
                if st and not Batchy._fold_context and type(reps) == "table" then
                    local n = Batchy.trigger_count(reps)
                    st.triggers = st.triggers + n
                    if n > 1 then st.multi = st.multi + 1 end
                end
            end)
            if not ok then hook_err("calculate_repetitions", err) end
            return r1, r2
        end
    end

    SMODS.score_card = function(card, context)
        local ok, r1, r2, r3, r4 = pcall(function()
            Batchy.hook_evaluate_play() -- lazy: G.FUNCS may not have existed at mod load
            if not presentation.folding_enabled(Batchy.config)
                or not guards.copy_depth_ok(context) or not guards.joker_retrigger_depth_ok(context) then
                if Batchy.stats then Batchy.stats.scored = Batchy.stats.scored + 1 end
                trace_rep(1, card, nil)
                return Batchy._orig_score_card(card, context)
            end
            return Batchy.score_card_batched(card, context)
        end)
        if ok then return r1, r2, r3, r4 end
        hook_err("score_card", r1)
        return Batchy._orig_score_card(card, context)
    end
end

-- Apply a folded block to the running totals. Returns false if the block cannot be folded.
function Batchy.apply_folded_block(ops, times, scored_card)
    local fc, fm = block_fold.fold_block(ops, times, hand_chips, mult)
    if not fc then return false end
    hand_chips = mod_chips(fc)
    mult = mod_mult(fm)
    -- Steamodded keeps its own running copy of each scoring parameter; keep it in sync or the
    -- next unfolded effect would be computed from a stale total.
    local params = SMODS and SMODS.Scoring_Parameters
    if params then
        if params.chips then params.chips.current = hand_chips end
        if params.mult then params.mult.current = mult end
    end
    presentation.after_fold(Batchy.config, times, scored_card)
    return true
end

-- Same control flow as SMODS.score_card (Steamodded 26.x), plus:
--  * if the card's whole evaluation block is allowlisted and repeats >= min_reps times, the
--    repetitions are folded into one exact step (no per-trigger UI at all);
--  * otherwise, for multi-trigger blocks that still run, per-trigger UI is silenced when
--    skip_per_trigger_ui is on;
--  * blocks that cannot be folded run in exactly the vanilla order.
function Batchy.score_card_batched(card, context)
    local cfg = Batchy.config
    local st = Batchy.stats
    local min_r = math.max(2, tonumber(cfg.min_reps_to_batch) or 2)
    local suppress_ok = presentation.ui_suppression_enabled(cfg)
    local restore = nil

    local debuffed = context.debuffed_calculation
    local ind_k = debuffed and "debuffed_individual" or "individual"
    local rep_k = debuffed and "debuffed_repetition" or "repetition"
    local main_k = debuffed and "debuffed_main_scoring" or "main_scoring"

    Batchy._fold_context = context
    if st then st.scored = st.scored + 1 end

    local ok, err = pcall(function()
        local reps = { 1 }
        local j = 1

        local function fill_reps(reps_out, effects, count_stats)
            context[ind_k] = nil
            context[rep_k] = true
            context.card_effects = effects
            SMODS.calculate_repetitions(card, context, reps_out)
            context[rep_k] = nil
            context.card_effects = nil
            if count_stats and st then
                local n = Batchy.trigger_count(reps_out)
                st.triggers = st.triggers + n
                if n > 1 then st.multi = st.multi + 1 end
            end
        end

        local function start_suppression()
            if suppress_ok and not restore and Batchy.trigger_count(reps) >= min_r then
                restore = presentation.suppress_begin()
                if st then st.suppressed = st.suppressed + 1 end
            end
        end

        while j <= #reps do
            card.repetition_trigger = j > 1 and j - 1
            if reps[j] ~= 1 then
                local eff = first_effect(reps[j])
                while eff and eff.retrigger_flag do
                    SMODS.calculate_effect(eff, eff.card)
                    j = j + 1
                    eff = first_effect(reps[j])
                end
                if eff then SMODS.calculate_effect(eff, eff.card) end
                percent = (percent or 0) + (percent_delta or 0.08)
            end

            context[main_k] = true
            local effects = { eval_card(card, context) }
            SMODS.calculate_quantum_enhancements(card, effects, context)
            context[main_k] = nil
            context[ind_k] = true
            context.other_card = card

            if next(effects) then
                SMODS.calculate_card_areas("jokers", context, effects, { main_scoring = true })
                SMODS.calculate_card_areas("individual", context, effects, { main_scoring = true })
            end

            local folded, reject = false, nil
            local ops
            local rep_peek = nil
            if reps[j] == 1 then
                ops, reject = block_fold.extract_ops_from_effects(effects, card, context, allowlist)
                if ops and st then st.candidates = st.candidates + 1 end
                if ops then
                    local peek = { 1 }
                    fill_reps(peek, effects, false)
                    rep_peek = peek
                    local ntrig = Batchy.trigger_count(peek)
                    if ntrig >= min_r then
                        if not block_fold.reps_inert(peek) then
                            reject = "repetition entries have effects"
                        elseif Batchy.apply_folded_block(ops, ntrig, card) then
                            for i = 2, #peek do reps[#reps + 1] = peek[i] end
                            if st then
                                local n = Batchy.trigger_count(peek)
                                st.triggers = st.triggers + n
                                if n > 1 then st.multi = st.multi + 1 end
                                st.folded = st.folded + 1
                                st.folded_reps = st.folded_reps + ntrig
                            end
                            folded = true
                        else
                            reject = "fold refused (non-affine ops)"
                        end
                    end
                end
            end

            if folded then
                trace_rep(j, card, ops)
                context[ind_k] = nil
                j = #reps + 1
            else
                trace_rep(j, card, ops)
                local flags = SMODS.trigger_effects(effects, card)
                context[ind_k] = nil
                if reps[j] == 1 and flags.calculated then
                    if rep_peek then
                        for i = 2, #rep_peek do reps[#reps + 1] = rep_peek[i] end
                        if st then
                            local n = Batchy.trigger_count(rep_peek)
                            st.triggers = st.triggers + n
                            if n > 1 then st.multi = st.multi + 1 end
                        end
                    else
                        fill_reps(reps, effects, true)
                    end
                    if Batchy.trigger_count(reps) >= min_r then
                        if st then
                            local why = reject or "no scoring ops"
                            st.rejects[why] = (st.rejects[why] or 0) + 1
                        end
                        start_suppression()
                    end
                end
                j = j + (flags.calculated and 1 or #reps)
            end
            context.other_card = nil
            card.lucky_trigger = nil
        end
        card.repetition_trigger = nil
    end)

    if restore then restore() end
    Batchy._fold_context = nil
    card.repetition_trigger = nil
    if not ok then
        hook_err("score_card_batched", err)
        return Batchy._orig_score_card(card, context)
    end
end

return {}
