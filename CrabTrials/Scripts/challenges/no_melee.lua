-- ctx.services.damage is the shared damage blocklist (core/blocklist.lua).
-- Melee comes back while every enemy left on the island is shielded (shields need melee).
-- Immortal snails and target dummies don't count as enemies there (gamestate.enemies).
local SHIELD_EXCEPTION = { exceptWhenOnlyShielded = true }

return {
    id = "no_melee",
    name = "No Melee",
    description = "Your melee and melee mods can't hurt enemies, unless every enemy left is shielded.",
    scope = "active_islands",
    stars = 1,
    lobby = true,   -- also on the lobby's target dummies while switched on
    activate = function(ctx)
        ctx.services.damage:block("melee", SHIELD_EXCEPTION)
    end,
    deactivate = function(ctx)
        ctx.services.damage:unblock("melee", SHIELD_EXCEPTION)
    end,
}
