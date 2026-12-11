-- A fake services.loadout (game/loadout.lua) over plain lists, for challenge tests.
--   local inv, loadout = require("lib.fakeloadout").new { mods = {...}, freeSlots = 4, ... }
-- inv holds the lists (mods, perks, relics, current) so a test can look at or change them.
local fakeloadout = {}

local function removeNamed(list, name)
    for i = #list, 1, -1 do
        if list[i].name == name then table.remove(list, i) return true end
    end
    return false
end

-- opts: mods, perks, relics, freeSlots (weapon mods, default 4), freePerkSlots (default 4),
--       giveFails = { [name] = true }, candidates = { [slot] = { entries } }, current
function fakeloadout.new(opts)
    opts = opts or {}
    local inv = {
        mods = opts.mods or {}, perks = opts.perks or {}, relics = opts.relics or {},
        freeSlots = opts.freeSlots or 4, freePerkSlots = opts.freePerkSlots or 4,
        current = opts.current or { weapon = { name = "Auto Rifle", speed = 75000 },
            ability = { name = "Grenade" }, melee = { name = "Claw" } },
    }
    local fails = opts.giveFails or {}
    local loadout = {
        weaponMods = function() return inv.mods end,
        freeWeaponModSlots = function() return inv.freeSlots end,
        giveWeaponMod = function(_, name)
            if fails[name] then return false end
            inv.mods[#inv.mods + 1] = { name = name, tag = "None" }
            inv.freeSlots = inv.freeSlots - 1
            return true
        end,
        removeWeaponMod = function(_, name)
            if not removeNamed(inv.mods, name) then return false end
            inv.freeSlots = inv.freeSlots + 1
            return true
        end,
        perks = function() return inv.perks end,
        freePerkSlots = function() return inv.freePerkSlots end,
        givePerk = function(_, name)
            if fails[name] or inv.freePerkSlots < 1 then return false end
            inv.perks[#inv.perks + 1] = { name = name }
            inv.freePerkSlots = inv.freePerkSlots - 1
            return true
        end,
        removePerk = function(_, name)
            if not removeNamed(inv.perks, name) then return false end
            inv.freePerkSlots = inv.freePerkSlots + 1
            return true
        end,
        relics = function() return inv.relics end,
        freeRelicSlots = function() return 10 - #inv.relics end,
        giveRelic = function(_, name)
            if fails[name] or #inv.relics >= 10 then return false end
            inv.relics[#inv.relics + 1] = { name = name }
            return true
        end,
        removeRelic = function(_, name) return removeNamed(inv.relics, name) end,
        candidates = function(_, slot) return (opts.candidates or {})[slot] or {} end,
        current = function() return inv.current end,
    }
    return inv, loadout
end

return fakeloadout
