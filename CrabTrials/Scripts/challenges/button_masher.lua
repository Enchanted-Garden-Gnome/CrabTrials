-- The moment an island is cleared, the mod runs the game's auto-loot for you (game/world.lua,
-- "autoloot"): it picks from the reward chests and takes your items on the ground. Nothing is locked.
return {
    id = "button_masher",
    name = "Button-Masher",
    description = "Reward chests and items on the ground are auto-looted the moment an island is cleared. Shops are left alone.",
    scope = "whole_run",
    stars = 1,
    activate = function(ctx)
        ctx.services.world:want(ctx.challenge.id, "autoloot")
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
    end,
}
