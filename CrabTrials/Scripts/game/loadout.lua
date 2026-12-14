--[[
    The local player's loadout and weapon mods, inside the game (thin; decisions live in
    core/loadoutplan.lua, core/loadoutjob.lua and core/modrules.lua).

    Items are handed out as plain entries:
      { key = "<asset full name>", name = "Minigun", unlocked = true, speed = 50000, da = <data asset> }

    Unlocks (isUnlocked): an item is unlocked if
      - the game's debug "unlock all" is on (CrabGI.bDebugUnlockAllContent), or
      - it doesn't need unlocking (CrabPickupDA.bRequiresUnlock == false), or
      - it is in the save game's unlock list (CrabGI.SG.UnlockedWeapons / UnlockedAbilities /
        UnlockedMeleeWeapons - arrays of CrabPickupDA in UCrabSG).
    If the save game can't be read, every player item counts as unlocked (logged once).
--]]
local Loadout = {}
Loadout.__index = Loadout

local loadout = {}

local SLOTS = {
    weapon = { class = "CrabWeaponDA", field = "WeaponDA", unlocked = "UnlockedWeapons", label = "weapons" },
    ability = { class = "CrabAbilityDA", field = "AbilityDA", unlocked = "UnlockedAbilities", label = "abilities" },
    melee = { class = "CrabMeleeDA", field = "MeleeDA", unlocked = "UnlockedMeleeWeapons", label = "melee weapons" },
}

local assetpaths = require("core.assetpaths")

-- opts: { gamestate, log }
function loadout.new(opts)
    return setmetatable({ gamestate = opts.gamestate, log = opts.log, warnedNoSave = false }, Loadout)
end

local function nameOf(da)
    local ok, name = pcall(function() return da.Name:ToString() end)
    return ok and name or ""
end


local function valid(obj) return obj ~= nil and obj:IsValid() end

-- An item's data asset by name: one the game has loaded, else the file its name points to
-- (core/assetpaths.lua) - already in memory, else loaded. LoadAsset takes the object path for
-- weapon mods and perks and the package path for relics (the forms that worked in the game).
local LOADED_CLASS = { weaponMod = "CrabWeaponModDA", perk = "CrabPerkDA", relic = "CrabRelicDA",
    abilityMod = "CrabAbilityModDA", meleeMod = "CrabMeleeModDA" }
local function findItemDA(self, kind, name)
    for _, da in ipairs(FindAllOf(LOADED_CLASS[kind]) or {}) do
        if valid(da) and not da:GetFullName():find("Default__", 1, true) and nameOf(da) == name then return da end
    end
    local paths = assetpaths.candidates(kind, name)
    for _, path in ipairs(paths) do
        local da = StaticFindObject(path)
        if valid(da) then return da end
    end
    for _, path in ipairs(paths) do
        self.log("loadout: loading " .. path)
        local ok, loaded = pcall(LoadAsset, kind == "relic" and path:match("^(.-)%.") or path)
        -- A relic is loaded by its package path, which may hand back the package, not the relic:
        -- the relic itself is fetched by object path below.
        if kind ~= "relic" and ok and valid(loaded) then return loaded end
        local da = StaticFindObject(path)
        if valid(da) then return da end
    end
    return nil
end

function Loadout:playerState()
    local pc = self.gamestate.localController()
    local ps = pc and pc.PlayerState
    if valid(ps) then return ps end
    return nil
end

function Loadout:gameInstance()
    local gi = FindFirstOf("CrabGI")
    if valid(gi) then return gi end
    return nil
end

-- { set = { [full name] = true }, all = bool, readable = bool } for one slot.
function Loadout:unlockInfo(slot)
    local info = { set = {}, all = false, readable = false, list = {} }
    local gi = self:gameInstance()
    if not gi then return info end
    pcall(function() info.all = gi.bDebugUnlockAllContent == true end)
    pcall(function()
        local sg = gi.SG
        if not valid(sg) then return end
        local arr = sg[SLOTS[slot].unlocked]
        for i = 1, #arr do
            local da = arr[i]
            if valid(da) then
                info.set[da:GetFullName()] = true
                info.list[#info.list + 1] = da
            end
        end
        info.readable = true
    end)
    return info
end

-- The one place that decides whether an item counts as unlocked.
function Loadout:isUnlocked(da, unlocks)
    if unlocks.all or not unlocks.readable then return true end
    local needs = true
    pcall(function() needs = da.bRequiresUnlock ~= false end)
    if not needs then return true end
    return unlocks.set[da:GetFullName()] == true
end

local function projectileSpeed(da)
    local ok, speed = pcall(function()
        local p = da.ProjectileDA
        if not valid(p) then return nil end
        return tonumber(p.Speed)
    end)
    return ok and speed or nil
end

function Loadout:entry(slot, da, unlocks)
    if not valid(da) then return nil end
    local unlocked = true
    if unlocks then unlocked = self:isUnlocked(da, unlocks) end
    return {
        key = da:GetFullName(),
        name = nameOf(da),
        unlocked = unlocked,
        speed = slot == "weapon" and projectileSpeed(da) or nil,
        da = da,
    }
end

-- Player items for a slot (enemy weapons, whose Name is "Default Name", are left out).
function Loadout:candidates(slot)
    local spec = SLOTS[slot]
    local unlocks = self:unlockInfo(slot)
    if not unlocks.readable and not self.warnedNoSave then
        self.warnedNoSave = true
        self.log("loadout: can't read the save game's unlock lists - counting every item as unlocked")
    end
    local seen, list, unlockedCount = {}, {}, 0
    local function consider(da)
        if not valid(da) then return end
        local path = da:GetFullName()
        if seen[path] or not path:find("/Game/", 1, true) or path:find("Default__", 1, true) then return end
        seen[path] = true
        local e = self:entry(slot, da, unlocks)
        if e and e.name ~= "" and e.name ~= "Default Name" then
            list[#list + 1] = e
            if e.unlocked then unlockedCount = unlockedCount + 1 end
        end
    end
    for _, da in ipairs(FindAllOf(spec.class) or {}) do consider(da) end
    for _, da in ipairs(unlocks.list) do consider(da) end
    table.sort(list, function(a, b) return a.name < b.name end)
    self.log(string.format("loadout: %d %s, %d unlocked (unlocks from %s)", #list, spec.label, unlockedCount,
        unlocks.all and "debug unlock-all" or (unlocks.readable and "save game" or "nothing - all counted")))
    return list
end

function Loadout:current()
    local ps = self:playerState()
    if not ps then return nil end   -- no player yet: nothing to check
    local cur = {}
    for slot, spec in pairs(SLOTS) do
        cur[slot] = self:entry(slot, ps[spec.field], nil)
    end
    return cur
end

-- target = { weapon = entry, ability = entry, melee = entry }; missing slots keep what's equipped.
function Loadout:equip(target)
    local ps = self:playerState()
    if not ps then error("no player state") end
    local w = target.weapon and target.weapon.da or ps.WeaponDA
    local a = target.ability and target.ability.da or ps.AbilityDA
    local m = target.melee and target.melee.da or ps.MeleeDA
    ps:ServerEquipInventory(w, a, m)
    local saved = "?"
    pcall(function()
        local sg = self:gameInstance().SG
        saved = nameOf(sg.WeaponDA) .. " / " .. nameOf(sg.AbilityDA) .. " / " .. nameOf(sg.MeleeDA)
    end)
    self.log(string.format("loadout: ServerEquipInventory(%s, %s, %s) - save game loadout now %s",
        nameOf(w), nameOf(a), nameOf(m), saved))
end

------------------------------------------------------------------------
-- Weapon mods
------------------------------------------------------------------------

-- { { name, tag, level }, ... } (tag = ECrabPickupTag name)
function Loadout:weaponMods()
    local ps = self:playerState()
    if not ps then return {} end
    local list = {}
    local arr = ps.WeaponMods
    for i = 1, #arr do
        local da = arr[i].WeaponModDA
        if valid(da) then
            list[#list + 1] = { name = nameOf(da), tag = self.gamestate.enumName("ECrabPickupTag", da.PickupTag),
                lootPool = self.gamestate.enumName("ECrabLootPool", da.LootPool), da = da }
        end
    end
    return list
end

function Loadout:freeWeaponModSlots()
    local ps = self:playerState()
    if not ps then return 0 end
    return (tonumber(ps.NumWeaponModSlots) or 0) - #ps.WeaponMods
end

function Loadout:findWeaponModDA(name) return findItemDA(self, "weaponMod", name) end

-- Adds an inventory entry at level 1 (same technique as Perk Spawner: touching index #arr + 1 grows a
-- UE4SS 4.0 TArray by one zeroed element). Both steps are retried a few times; a retry reuses the
-- element the array already grew, so a failed give never leaves a second blank entry behind.
-- (UE4SS 4.0 arrays can't remove a single element.) Returns true when it stuck.
local GIVE_TRIES = 3
local function addEntry(self, ps, arrayField, daField, da, name)
    local count = #ps[arrayField]
    for _ = 1, GIVE_TRIES do
        local _ = ps[arrayField][count + 1]
        if #ps[arrayField] == count + 1 then break end
    end
    if #ps[arrayField] ~= count + 1 then
        self.log(string.format("loadout: %s did not grow (%d -> %d) - can't give %s", arrayField, count,
            #ps[arrayField], name))
        return false
    end
    for try = 1, GIVE_TRIES do
        local entry = ps[arrayField][count + 1]
        entry[daField] = da
        entry.InventoryInfo.Level = 1
        local stored = ps[arrayField][count + 1][daField]
        if valid(stored) and stored:GetAddress() == da:GetAddress() then
            ps:OnRep_Inventory()
            self.log(string.format("loadout: gave %s (%s %d -> %d%s)", name, arrayField, count, count + 1,
                try > 1 and (", try " .. try) or ""))
            return true
        end
    end
    self.log(string.format("loadout: %s did not stick after %d tries - %s has a blank entry", name, GIVE_TRIES,
        arrayField))
    return false
end

-- Adds a weapon mod at level 1. Returns true when it stuck.
function Loadout:giveWeaponMod(name)
    local ps = self:playerState()
    if not ps then self.log("loadout: no player state - can't give " .. name) return false end
    local da = self:findWeaponModDA(name)
    if not da then self.log("loadout: weapon mod " .. name .. " not found") return false end
    return addEntry(self, ps, "WeaponMods", "WeaponModDA", da, name)
end

-- Removes a weapon mod through the game's own ServerRemoveWeaponMod(ECrabWeaponModType).
function Loadout:removeWeaponMod(name)
    local ps = self:playerState()
    if not ps then return false end
    for _, m in ipairs(self:weaponMods()) do
        if m.name == name then
            local before = #ps.WeaponMods
            ps:ServerRemoveWeaponMod(m.da.WeaponModType)
            pcall(function() ps:OnRep_Inventory() end)
            self.log(string.format("loadout: removed %s (weapon mods %d -> %d)", name, before, #ps.WeaponMods))
            return true
        end
    end
    return false
end

------------------------------------------------------------------------
-- Perks (Aura Rizzler's Damage Aura). Same technique as weapon mods.
------------------------------------------------------------------------

-- { { name, da }, ... }
function Loadout:perks()
    local ps = self:playerState()
    if not ps then return {} end
    local list = {}
    local arr = ps.Perks
    for i = 1, #arr do
        local da = arr[i].PerkDA
        if valid(da) then list[#list + 1] = { name = nameOf(da), da = da } end
    end
    return list
end

function Loadout:freePerkSlots()
    local ps = self:playerState()
    if not ps then return 0 end
    return (tonumber(ps.NumPerkSlots) or 0) - #ps.Perks
end

function Loadout:findPerkDA(name) return findItemDA(self, "perk", name) end

-- Adds a perk at level 1. Returns true when it stuck.
function Loadout:givePerk(name)
    local ps = self:playerState()
    if not ps then self.log("loadout: no player state - can't give " .. name) return false end
    local da = self:findPerkDA(name)
    if not da then self.log("loadout: perk " .. name .. " not found") return false end
    return addEntry(self, ps, "Perks", "PerkDA", da, name)
end

-- Removes a perk through the game's own ServerRemovePerk(ECrabPerkType).
function Loadout:removePerk(name)
    local ps = self:playerState()
    if not ps then return false end
    for _, p in ipairs(self:perks()) do
        if p.name == name then
            local before = #ps.Perks
            ps:ServerRemovePerk(p.da.PerkType)
            pcall(function() ps:OnRep_Inventory() end)
            self.log(string.format("loadout: removed %s (perks %d -> %d)", name, before, #ps.Perks))
            return true
        end
    end
    return false
end

------------------------------------------------------------------------
-- Relics (Dragon's Hoard). Same technique; the game holds at most 10 and never two of one.
------------------------------------------------------------------------

local MAX_RELICS = require("core.autoloot").MAX_RELICS

function Loadout:relics()
    local ps = self:playerState()
    if not ps then return {} end
    local list = {}
    local arr = ps.Relics
    for i = 1, #arr do
        local da = arr[i].RelicDA
        if valid(da) then list[#list + 1] = { name = nameOf(da), da = da } end
    end
    return list
end

function Loadout:freeRelicSlots()
    local ps = self:playerState()
    if not ps then return 0 end
    return MAX_RELICS - #ps.Relics
end

function Loadout:findRelicDA(name) return findItemDA(self, "relic", name) end

-- Adds an ability mod or melee mod at level 1 (kind "abilityMod" / "meleeMod"). True when it stuck.
local MOD_ARRAYS = { abilityMod = { "AbilityMods", "AbilityModDA" }, meleeMod = { "MeleeMods", "MeleeModDA" } }
function Loadout:giveMod(kind, name)
    local arrays = MOD_ARRAYS[kind]
    if not arrays then error("giveMod: kind must be abilityMod or meleeMod") end
    local ps = self:playerState()
    if not ps then self.log("loadout: no player state - can't give " .. name) return false end
    local da = findItemDA(self, kind, name)
    if not da then self.log("loadout: " .. kind .. " " .. name .. " not found") return false end
    return addEntry(self, ps, arrays[1], arrays[2], da, name)
end

function Loadout:giveRelic(name)
    local ps = self:playerState()
    if not ps then self.log("loadout: no player state - can't give " .. name) return false end
    local da = self:findRelicDA(name)
    if not da then self.log("loadout: relic " .. name .. " not found") return false end
    return addEntry(self, ps, "Relics", "RelicDA", da, name)
end

-- Removes a relic through the game's own ServerRemoveRelic(ECrabRelicType).
function Loadout:removeRelic(name)
    local ps = self:playerState()
    if not ps then return false end
    for _, r in ipairs(self:relics()) do
        if r.name == name then
            local before = #ps.Relics
            ps:ServerRemoveRelic(r.da.RelicType)
            pcall(function() ps:OnRep_Inventory() end)
            self.log(string.format("loadout: removed %s (relics %d -> %d)", name, before, #ps.Relics))
            return true
        end
    end
    return false
end

return loadout
