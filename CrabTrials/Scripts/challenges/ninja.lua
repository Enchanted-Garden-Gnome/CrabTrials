-- Item rule: ctx.services.items (core/itemrules.lua). "salvage" = can't take it, can still sell it.
return {
    id = "ninja",
    name = "Ninja",
    description = "No weapon mods (salvage only).",
    scope = "whole_run",
    stars = 2,
    activate = function(ctx)
        ctx.services.items:add(ctx.challenge.id, ctx.challenge.name, function(item)
            if item.category == "WeaponMod" then return "salvage", "no weapon mods" end
        end)
    end,
    deactivate = function(ctx)
        ctx.services.items:remove(ctx.challenge.id)
    end,
}
