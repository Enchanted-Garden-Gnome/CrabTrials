-- Key control: ctx.services.controls (core/controls.lua). The unstuck key itself is
-- registered in main.lua (config.Grounded.UnstuckKey) and calls controls:pressUnstuck().
local config = require("config")

local G = config.Grounded

-- The unstuck key can be changed on the menu's Settings tab, so the text is made when it's shown.
local function describe()
    return string.format("No jumping. Stuck? Press %s to jump for %d s (%d times per island).",
        G.UnstuckKey, G.UnstuckSeconds, G.UnstuckUsesPerIsland)
end

return {
    id = "grounded",
    name = "Grounded",
    description = describe(),
    describe = describe,
    scope = "whole_run",
    stars = 2,
    lobby = true,   -- also in the lobby while switched on
    activate = function(ctx)
        local controls = ctx.services.controls
        controls:blockAction(ctx.challenge.id, "Jump")
        controls:setUnstuck(ctx.challenge.id, { action = "Jump", uses = G.UnstuckUsesPerIsland,
            seconds = G.UnstuckSeconds, label = ctx.challenge.name })
        ctx.notify(string.format("Grounded: no jumping. Stuck? %s = jump for %ds (%d per island)",
            G.UnstuckKey, G.UnstuckSeconds, G.UnstuckUsesPerIsland))
    end,
    onIsland = function(ctx)
        ctx.services.controls:resetUnstuck(ctx.challenge.id)
    end,
    deactivate = function(ctx)
        ctx.services.controls:release(ctx.challenge.id)
    end,
}
