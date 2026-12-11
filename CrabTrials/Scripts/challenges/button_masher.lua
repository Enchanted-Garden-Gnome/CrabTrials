-- Outside shops you can't pick up, salvage or open chests yourself; once an island is cleared the
-- mod runs the game's auto-loot for you (game/world.lua, "autoloot").
local worldrules = require("core.worldrules")

return {
    id = "button_masher",
    name = "Button-Masher",
    description = "Outside shops you can't pick up, salvage or open chests - auto-loot does it after each clear.",
    scope = "whole_run",
    stars = 2,
    activate = function(ctx)
        local id, name = ctx.challenge.id, ctx.challenge.name
        local message = name .. ": auto-loot collects everything when the island is cleared"
        ctx.services.world:add(id, worldrules.lockKinds(message, { pickup = true, chest = true },
            { exceptIslands = { Shop = true } }), { manualOnly = true })
        ctx.services.world:block(id, "salvage", message)
        ctx.services.world:want(id, "autoloot")
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
    end,
}
