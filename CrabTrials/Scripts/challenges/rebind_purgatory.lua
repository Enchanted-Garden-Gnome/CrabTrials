-- Key control: ctx.services.controls (core/controls.lua), layouts from core/rebind.lua.
-- An inversion works on a gamepad stick too, so the stick is inverted as well.
local rebind = require("core.rebind")

return {
    id = "rebind_purgatory",
    name = "Rebind Purgatory",
    description = "Movement keys are inverted: forward walks back, left walks right.",
    scope = "whole_run",
    stars = 3,
    lobby = true,   -- also in the lobby while switched on
    activate = function(ctx)
        ctx.services.controls:setMovement(ctx.challenge.id, { layout = rebind.inverted(), stick = true })
    end,
    deactivate = function(ctx)
        ctx.services.controls:release(ctx.challenge.id)
    end,
}
