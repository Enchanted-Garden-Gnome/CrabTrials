-- ctx.services.damage is the shared damage blocklist (core/blocklist.lua).
return {
    id = "no_abilities",
    name = "No Abilities",
    description = "Your ability and ability mods can't hurt enemies.",
    scope = "active_islands",
    stars = 1,
    lobby = true,   -- also on the lobby's target dummies while switched on
    activate = function(ctx)
        ctx.services.damage:block("ability")
    end,
    deactivate = function(ctx)
        ctx.services.damage:unblock("ability")
    end,
}
