local worldrules = require("core.worldrules")

return {
    id = "miser",
    name = "Miser",
    description = "No spending: crystal-priced shop items and totems and all paid chests (also ones that cost keys) are locked, and no dropping items.",
    scope = "whole_run",
    stars = 2,
    activate = function(ctx)
        local name = ctx.challenge.name
        ctx.services.world:add(ctx.challenge.id, worldrules.lockPaid(name .. ": no spending crystals"))
        ctx.services.world:block(ctx.challenge.id, "drop", name .. ": you can't drop items")
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
    end,
}
