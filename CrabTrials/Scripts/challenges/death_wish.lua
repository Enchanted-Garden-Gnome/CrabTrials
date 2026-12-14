-- Death Wish: every portal (but shops) carries the game's own Death Wish blessing, so every island
-- has an elite enemy and 10 random challenge modifiers, and gives a bonus Legendary chest
-- (seen on Arena, Horde, Demolition, Elite and Boss; Gauntlet islands give none).
-- game/world.lua writes the blessing onto the portals while "deathwish" is wanted (core/blessing.lua).
-- It's on in the lobby too, so the New Run portal has it and island 1 is a Death Wish island.
return {
    id = "death_wish",
    name = "Death Wish",
    description = "Every island is a Death Wish island: an elite enemy and 10 random challenge modifiers, "
        .. "and a bonus Legendary chest. Shops are left alone.",
    scope = "whole_run",
    stars = 3,
    lobby = true,   -- also in the lobby while switched on (the New Run portal)
    activate = function(ctx)
        ctx.services.world:want(ctx.challenge.id, "deathwish")
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
    end,
}
