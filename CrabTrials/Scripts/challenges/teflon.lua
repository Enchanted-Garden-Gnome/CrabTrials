--[[
    Teflon.
      - Damage budget: its own health bar (above the game's) shows how much damage you can still take
        (core/damagelimit.lua explains how continued runs are counted). Damage absorbed by armor
        doesn't count. Going past the limit kills you (ctx.services.player:kill, retried every
        second while you're still alive).
      - Loadout: you can't start a run with the banned weapon / ability / melee equipped
        (start requirement). Ring Of Gravity is salvage-only if it shows up.
--]]
local config = require("config")
local damagelimit = require("core.damagelimit")

local LIMIT = config.Teflon.DamageLimit
local BANNED = config.Teflon.Banned
local SALVAGE = {}
for _, name in ipairs(config.Teflon.SalvageOnly) do SALVAGE[name:lower()] = true end


local SLOT_ORDER = { "weapon", "ability", "melee" }

-- "A, B or C" / "A or B" / "A"
local function orList(names)
    if #names <= 1 then return names[1] or "" end
    return table.concat(names, ", ", 1, #names - 1) .. " or " .. names[#names]
end

local bannedNames = {}
for _, slot in ipairs(SLOT_ORDER) do
    if BANNED[slot] then bannedNames[#bannedNames + 1] = BANNED[slot] end
end
local salvageText = #config.Teflon.SalvageOnly == 0 and "" or
    ("; " .. orList(config.Teflon.SalvageOnly):gsub(" or ", " and ") .. (#config.Teflon.SalvageOnly == 1 and " is" or " are")
        .. " salvage only")

return {
    id = "teflon",
    name = "Teflon",
    description = "Taking " .. LIMIT .. " damage to your health in total kills you (bar above it). Armor hits don't count. Can't start with "
        .. orList(bannedNames) .. salvageText .. ".",
    scope = "whole_run",
    stars = 3,
    -- Only the start is banned (lockPickups = false): picking one up later is allowed.
    loadout = {
        weapon = { allow = function(w) return w.name ~= BANNED.weapon end, lockPickups = false },
        ability = { allow = function(a) return a.name ~= BANNED.ability end, lockPickups = false },
        melee = { allow = function(m) return m.name ~= BANNED.melee end, lockPickups = false },
        need = function(bad)
            local using = {}
            for _, slot in ipairs(SLOT_ORDER) do
                if bad[slot] then using[#using + 1] = bad[slot].name end
            end
            return "unequip " .. table.concat(using, " and ") .. " to start the run"
        end,
    },
    activate = function(ctx)
        local s = ctx.services
        local id, name = ctx.challenge.id, ctx.challenge.name
        s.items:add(id, name, function(item)
            if SALVAGE[(item.name or ""):lower()] then return "salvage", "no " .. item.name end
        end)
        local budget = damagelimit.new(LIMIT, 4)
        local start = s.player:damageTaken()
        budget:start(ctx.run.isNew, start, ctx.run.keep)
        ctx.log(string.format("Teflon: counting damage from %s (%s run)", tostring(start),
            ctx.run.isNew and "new" or "continued"))
        s.player:onHit(id, function(taken, armor) budget:hit(taken, armor) end)
        local lastLeft
        s.watch:add(id, function()
            local taken = s.player:damageTaken()
            local r = budget:observe(taken, s.player:isDead())
            if r.left ~= lastLeft then
                lastLeft = r.left
                s.meter:show(r.left, LIMIT)
            end
            if r.kill then
                ctx.log(string.format("Teflon: %d damage taken (limit %d) - killing the player", r.taken, LIMIT))
                s.player:kill()
            end
        end)
    end,
    deactivate = function(ctx)
        local s = ctx.services
        s.items:remove(ctx.challenge.id)
        s.watch:remove(ctx.challenge.id)
        s.player:offHit(ctx.challenge.id)
        s.meter:hide()
        s.player:stopKill()
    end,
}
