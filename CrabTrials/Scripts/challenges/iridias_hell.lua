local worldrules = require("core.worldrules")

return {
    id = "iridias_hell",
    name = "Iridia's Hell",
    description = "Nothing except keys can be taken, salvaged or bought, chests and totems are locked (reward chests are emptied for you), and health rocks can't be broken.",
    scope = "whole_run",
    stars = 4,
    activate = function(ctx)
        local id, name = ctx.challenge.id, ctx.challenge.name
        ctx.services.items:add(id, name, function() return "locked", "nothing can be taken" end)
        ctx.services.world:add(id, worldrules.lockKinds(name .. ": everything is locked", { totem = true, chest = true }))
        ctx.services.world:want(id, "rocks")
        -- The game only opens the portals once every reward chest is opened: the mod empties
        -- them for you (game/world.lua), and you get nothing from them.
        ctx.services.world:want(id, "emptychests")
    end,
    deactivate = function(ctx)
        ctx.services.items:remove(ctx.challenge.id)
        ctx.services.world:remove(ctx.challenge.id)
    end,
}
