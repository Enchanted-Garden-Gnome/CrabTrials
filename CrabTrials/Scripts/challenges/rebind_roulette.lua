-- Key control: ctx.services.controls (core/controls.lua), layouts from core/rebind.lua.
-- Random: ctx.services.rng (math.random in the game, injectable in tests).
-- Like Rebind Hell, but onIsland reshuffles (always to a different layout) on every new island.
-- A layout made before island 1 (the run's start area) is kept for island 1.
local rebind = require("core.rebind")

local current = nil   -- { layout, island } for this run

local function shuffle(ctx)
    local controls = ctx.services.controls
    local layout = rebind.shuffle(ctx.services.rng or math.random, current and current.layout)
    current = { layout = layout, island = tonumber(ctx.state.island) or 0 }
    controls:setMovement(ctx.challenge.id, { layout = layout })
    ctx.notify(ctx.challenge.name .. ": " .. rebind.describe(layout, controls:keyNames()))
end

return {
    id = "rebind_roulette",
    name = "Rebind Roulette",
    description = "Your movement keys are reshuffled every island (shown on screen). (Keyboard only.)",
    scope = "whole_run",
    stars = 4,
    lobby = true,   -- also in the lobby while switched on
    activate = function(ctx)
        current = nil
        shuffle(ctx)
    end,
    onIsland = function(ctx)
        if current and current.island < 1 then
            current.island = tonumber(ctx.state.island) or 0
            return
        end
        shuffle(ctx)
    end,
    deactivate = function(ctx)
        current = nil
        ctx.services.controls:release(ctx.challenge.id)
    end,
}
