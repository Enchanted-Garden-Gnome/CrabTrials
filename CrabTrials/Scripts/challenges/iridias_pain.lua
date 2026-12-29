local worldrules = require("core.worldrules")

return {
    id = "iridias_pain",
    name = "Iridia's Pain",
    description = "Outside shops, every item except keys is salvage only. Totems are locked and health rocks can't be broken.",
    scope = "whole_run",
    stars = 3,
    activate = function(ctx)
        local id, name = ctx.challenge.id, ctx.challenge.name
        ctx.services.items:add(id, name, function(item)
            if item.island ~= "Shop" then return "salvage", "sell everything outside shops" end
        end)
        ctx.services.world:add(id, worldrules.lockKinds(name .. ": totems are locked", { totem = true }))
        ctx.services.world:want(id, "rocks")
    end,
    deactivate = function(ctx)
        ctx.services.items:remove(ctx.challenge.id)
        ctx.services.world:remove(ctx.challenge.id)
    end,
}
