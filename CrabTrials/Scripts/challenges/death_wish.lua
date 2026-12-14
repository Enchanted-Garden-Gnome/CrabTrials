-- Death Wish: every portal (but shops) carries the game's own Death Wish blessing, so every island
-- has an elite enemy and 10 random challenge modifiers. The blessing's reward, a bonus Legendary
-- chest, is taken away again: one Legendary chest is locked after each clear, so a Legendary chest
-- you'd have had anyway (a boss's) stays open. game/world.lua does both while "deathwish" is wanted
-- (core/blessing.lua).
-- It's on in the lobby too, so the New Run portal has it and island 1 is a Death Wish island.
return {
    id = "death_wish",
    name = "Death Wish",
    description = "Every island is a Death Wish island: an elite enemy and 10 random challenge modifiers, "
        .. "without the bonus Legendary chest. Shops are left alone.",
    scope = "whole_run",
    stars = 5,
    lobby = true,   -- also in the lobby while switched on (the New Run portal)
    activate = function(ctx)
        ctx.services.world:want(ctx.challenge.id, "deathwish")
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
    end,
}
