-- Key control: ctx.services.controls (core/controls.lua). "forward" is blocked as a direction,
-- so combined with a Rebind challenge it's whichever key ends up walking forward.
-- A gamepad stick is one axis for forward and back, so it can't lose only its forward half:
-- the stick is left alone (keyboard / d-pad challenge).
return {
    id = "backasswards",
    name = "Backasswards",
    description = "Your forward key does nothing. (Keyboard only.)",
    scope = "whole_run",
    stars = 2,
    lobby = true,   -- also in the lobby while switched on
    activate = function(ctx)
        ctx.services.controls:setMovement(ctx.challenge.id, { blocked = { forward = true } })
    end,
    deactivate = function(ctx)
        ctx.services.controls:release(ctx.challenge.id)
    end,
}
