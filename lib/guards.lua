local M = {
    max_copy_depth = 32,
    max_joker_retrigger_depth = 8,
    max_expanded_steps = 100000,
}

function M.in_blueprint(context)
    return context and (context.blueprint or 0) > 0
end

function M.copy_depth_ok(context)
    if not context then return true end
    return (context.blueprint or 0) <= M.max_copy_depth
end

function M.joker_retrigger_depth_ok(context)
    if not context or not context.retrigger_joker then return true end
    local d = type(context.retrigger_joker) == "number" and context.retrigger_joker or 1
    return d <= M.max_joker_retrigger_depth
end

return M