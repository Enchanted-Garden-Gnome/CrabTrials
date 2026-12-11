-- Key control: ctx.services.controls (core/controls.lua). The game's own auto-reload on an
-- empty magazine doesn't go through the Reload key, so it keeps working.
return {
    id = "feelin_lucky",
    name = "Feelin' Lucky",
    description = "No reload key. Your gun still reloads when it's empty.",
    scope = "whole_run",
    stars = 1,
    lobby = true,   -- also in the lobby while switched on
    activate = function(ctx)
        ctx.services.controls:blockAction(ctx.challenge.id, "Reload")
    end,
    deactivate = function(ctx)
        ctx.services.controls:release(ctx.challenge.id)
    end,
}
