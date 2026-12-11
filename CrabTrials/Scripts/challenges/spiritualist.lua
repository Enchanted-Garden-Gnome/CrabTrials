-- World locks: ctx.services.world (core/worldrules.lua).
local worldrules = require("core.worldrules")

return {
    id = "spiritualist",
    name = "Spiritualist",
    description = "Use up every totem (except Reroll) before the portals open.",
    scope = "whole_run",
    stars = 1,
    activate = function(ctx)
        ctx.services.world:add(ctx.challenge.id, worldrules.totemsFirst(
            ctx.challenge.name .. ": use up the totems before you go on", { Reroll = true }))
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
    end,
}
