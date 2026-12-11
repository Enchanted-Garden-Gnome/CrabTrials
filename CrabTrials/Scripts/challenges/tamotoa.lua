-- Item rule: ctx.services.items (core/itemrules.lua). "salvage" = can't take it, can still sell it.
return {
    id = "tamotoa",
    name = "Tamotoa",
    description = "No Common items (salvage only). Consumables are fine.",
    scope = "whole_run",
    stars = 2,
    activate = function(ctx)
        ctx.services.items:add(ctx.challenge.id, ctx.challenge.name, function(item)
            if item.category ~= "Consumable" and item.rarity == "Common" then return "salvage", "no Common items" end
        end)
    end,
    deactivate = function(ctx)
        ctx.services.items:remove(ctx.challenge.id)
    end,
}
