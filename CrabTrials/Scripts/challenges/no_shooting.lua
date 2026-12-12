-- ctx.services.damage is the shared damage blocklist (core/blocklist.lua).
return {
    id = "no_shooting",
    name = "No Shooting",
    description = "Your gun and its weapon mods can't hurt enemies (no damage, no stacks).",
    scope = "active_islands",
    stars = 1,
    lobby = true,   -- also on the lobby's target dummies while switched on
    activate = function(ctx)
        ctx.services.damage:block("weapon")
    end,
    deactivate = function(ctx)
        ctx.services.damage:unblock("weapon")
    end,
}
