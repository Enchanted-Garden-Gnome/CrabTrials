-- Item rule: ctx.services.items (core/itemrules.lua). "salvage" = can't take it, can still sell it.
return {
    id = "bff_tony",
    name = "BFF Tony",
    description = "Outside shops, every item except keys is salvage only. Shops work normally.",
    scope = "whole_run",
    stars = 3,
    activate = function(ctx)
        ctx.services.items:add(ctx.challenge.id, ctx.challenge.name, function(item)
            if item.island ~= "Shop" then return "salvage", "sell everything outside shops" end
        end)
    end,
    deactivate = function(ctx)
        ctx.services.items:remove(ctx.challenge.id)
    end,
}
