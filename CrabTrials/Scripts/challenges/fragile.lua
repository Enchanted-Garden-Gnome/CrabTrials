-- Fragile: health rocks can't be broken (game/world.lua, "rocks"), and anything that changes your
-- max health is salvage-only. "Changes max health" is read from the item's own description so
-- new items are covered: it mentions max health, except as a measure ("...of your max health",
-- e.g. Silver Lining, Slippery Slope).
local function changesMaxHealth(text)
    if type(text) ~= "string" then return false end
    local t = text:lower():gsub("of your max health", "")
    return t:find("max health", 1, true) ~= nil
end

return {
    id = "fragile",
    name = "Fragile",
    description = "Health rocks can't be broken, and anything that changes your max health is salvage only.",
    scope = "whole_run",
    stars = 2,
    activate = function(ctx)
        ctx.services.world:want(ctx.challenge.id, "rocks")
        ctx.services.items:add(ctx.challenge.id, ctx.challenge.name, function(item)
            if changesMaxHealth(item.description) then return "salvage", "no max health changes" end
        end)
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
        ctx.services.items:remove(ctx.challenge.id)
    end,
}
