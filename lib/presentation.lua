-- Presentation policy for batched scoring.
--   instant : folded blocks emit no per-trigger UI; one hand-text update with the new totals
--   summary : as instant, plus one "xN" pop on the scored card per folded block
--   full    : no folding at all (vanilla per-trigger animation)
-- skip_per_trigger_ui additionally silences the per-trigger UI of multi-trigger blocks that
-- could not be folded (so lag from non-allowlisted jokers is cut too). It only ever applies to
-- blocks with at least `min_reps_to_batch` triggers, regardless of the game's own animation
-- setting.
local M = {}

local true_orig
local suppress_depth = 0
local pending_uht

function M.force_restore_ui()
    if true_orig then
        _G.card_eval_status_text = true_orig.ces
        _G.update_hand_text = true_orig.uht
        if pending_uht and true_orig.uht then true_orig.uht({ delay = 0 }, pending_uht) end
    end
    true_orig = nil
    suppress_depth = 0
    pending_uht = nil
end

function M.folding_enabled(cfg)
    if not cfg or not cfg.enable_batching then return false end
    return cfg.presentation ~= "full"
end

function M.ui_suppression_enabled(cfg)
    if not M.folding_enabled(cfg) then return false end
    return cfg.skip_per_trigger_ui ~= false
end

-- Swap the per-trigger UI entry points for no-ops until the returned function is called.
-- Score-only update_hand_text calls are merged and replayed once on restore.
function M.suppress_begin()
    if suppress_depth == 0 then
        true_orig = { ces = _G.card_eval_status_text, uht = _G.update_hand_text }
        local function quiet_ces() end
        local function merged_uht(conf, vals)
            if type(vals) ~= "table" then return end
            for k in pairs(vals) do
                if k ~= "chips" and k ~= "mult" then
                    if true_orig and true_orig.uht then return true_orig.uht(conf, vals) end
                    return
                end
            end
            pending_uht = pending_uht or {}
            for k, v in pairs(vals) do if v then pending_uht[k] = v end end
        end
        _G.card_eval_status_text = quiet_ces
        _G.update_hand_text = merged_uht
    end
    suppress_depth = suppress_depth + 1

    return function()
        if suppress_depth <= 0 then return end
        suppress_depth = suppress_depth - 1
        if suppress_depth == 0 and true_orig then
            _G.card_eval_status_text = true_orig.ces
            _G.update_hand_text = true_orig.uht
            if pending_uht and true_orig.uht then true_orig.uht({ delay = 0 }, pending_uht) end
            true_orig = nil
            pending_uht = nil
        end
    end
end

-- Called after a folded block has been applied to the running totals.
function M.after_fold(cfg, times, scored_card)
    if _G.update_hand_text and _G.hand_chips ~= nil and _G.mult ~= nil then
        _G.update_hand_text({ delay = 0 }, { chips = _G.hand_chips, mult = _G.mult })
    end
    if cfg and cfg.presentation == "summary" and _G.card_eval_status_text and scored_card then
        _G.card_eval_status_text(scored_card, "extra", nil, nil, nil,
            { message = "x" .. tostring(times), colour = G and G.C and G.C.FILTER })
    end
end

return M
