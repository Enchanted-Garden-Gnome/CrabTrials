local worldrules = require("core.worldrules")

return {
    id = "spendthrift",
    name = "Spendthrift",
    description = "On shop islands, portals stay locked while you can still afford a shop item or paid totem.",
    scope = "whole_run",
    stars = 1,
    activate = function(ctx)
        ctx.services.world:add(ctx.challenge.id, worldrules.spendFirst(
            ctx.challenge.name .. ": you can still afford something - spend it first"))
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
    end,
}
