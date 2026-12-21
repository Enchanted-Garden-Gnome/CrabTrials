--[[
    Item facts and verdicts for pickups in the world. game/world.lua asks verdictFor(pickup) when
    you try to take / salvage / auto-loot something, and cancels the action if it isn't allowed.
    Chest priorities: when a priority could lock the item, the other items still on offer in its
    chest (or, for priorities that ask, on the island) are described too - see core/siblings.lua -
    and passed as item.group / item.siblings.
--]]
local siblingsModule = require("core.siblings")

local Items = {}
Items.__index = Items

local items = {}

-- The real world for core/siblings: chests (CrabChest.SpawnedPickups) and pickups.
local function arrayItems(arr)
    local out = {}
    if arr == nil then return out end
    local ok = pcall(function()
        arr:ForEach(function(_, elem)
            local obj = elem:get()
            if obj and obj:IsValid() then out[#out + 1] = obj end
        end)
    end)
    if not ok then out = {} end
    return out
end

local function validActors(className)
    local out = {}
    for _, a in ipairs(FindAllOf(className) or {}) do
        if a:IsValid() then out[#out + 1] = a end
    end
    return out
end

-- Can this item still be picked up? A taken item isn't always gone: one from the ground stays in
-- the world for a while, only its counter says it was used (255 = salvaged; seen in game).
function items.available(p)
    if not p:IsValid() or p.bIsPickupDeactivated then return false end
    local most = 1
    pcall(function() most = math.max(1, tonumber(p.PickupInfo.MaxPickups) or 1) end)
    return (tonumber(p.NumTimesPickedUp) or 0) < most
end

local WORLD = {
    chests = function() return validActors("CrabChest") end,
    pickupsOf = function(chest) return arrayItems(chest.SpawnedPickups) end,
    pickups = function() return validActors("CrabInteractPickup") end,
    id = function(actor) return actor:GetAddress() end,
    valid = function(chest) return chest:IsValid() end,
    available = function(p) return items.available(p) end,
}

-- opts: { gamestate, rules (core/itemrules set), log, world (optional, for tests) }
function items.new(opts)
    local self = setmetatable(opts, Items)
    self.siblings = siblingsModule.new { world = opts.world or WORLD }
    self.lastLog = nil
    self.factsCache = {}      -- [actor id] = { facts, da = data asset address }; an item's data never changes
    return self
end

-- describe(), but each actor is read from the game only once (cleared on map change via clearCache).
-- Reading names/enums from game objects 16x a second is what UE4SS's string handling chokes on.
function Items:factsFor(actor, islandType)
    if actor == nil then return nil end
    local okId, id = pcall(self.siblings.world.id, actor)
    if not okId or id == nil then return self:describe(actor, islandType) end
    -- Memory of a taken item can be reused by the next item spawned on the island, at the same address:
    -- the item's data asset (one pointer read, no text) tells whether it's still the same item.
    local okDa, daAddress = pcall(function() return actor.PickupInfo.PickupDA:GetAddress() end)
    if not okDa then daAddress = nil end
    local cached = self.factsCache[id]
    if cached == nil or cached.da ~= daAddress then
        cached = { facts = self:describe(actor, islandType) or false, da = daAddress }
        self.factsCache[id] = cached
    end
    if not cached.facts then return nil end
    local facts = {}
    for k, v in pairs(cached.facts) do facts[k] = v end
    facts.island = islandType
    return facts
end

-- Facts about an item lying in the world, or nil if it isn't one (portals, totems, ...).
function Items:describe(actor, islandType)
    if actor == nil or not actor:IsValid() then return nil end
    local ok, facts = pcall(function()
        local da = actor.PickupInfo.PickupDA
        if not (da and da:IsValid()) then return nil end
        local gs = self.gamestate
        local name = ""
        pcall(function() name = da.Name:ToString() end)
        -- Description + level description (Fragile reads "max health" from them). Read once per item.
        local description = ""
        pcall(function() description = da.Description:ToString() end)
        pcall(function() description = description .. " " .. da.LevelDescription:ToString() end)
        local category = gs.enumName("ECrabPickupType", da.PickupType)
        -- Enhancement-type weapon mods (Chaos): ECrabEnhanceableType on the weapon mod's data.
        local enhanceable = nil
        if category == "WeaponMod" then
            pcall(function()
                local v = da.EnhanceableType
                if type(v) == "number" then enhanceable = gs.enumName("ECrabEnhanceableType", v) end
            end)
        end
        return {
            category = category,
            rarity = gs.enumName("ECrabRarity", da.Rarity),
            tag = gs.enumName("ECrabPickupTag", da.PickupTag),
            lootPool = gs.enumName("ECrabLootPool", da.LootPool),
            name = name,
            description = description,
            island = islandType,
            enhanceable = enhanceable,
        }
    end)
    if ok then return facts end
    return nil
end

-- Adds group / siblings to the facts when a chest priority could lock this item.
function Items:addSiblings(actor, facts, islandType)
    local needGroup, needGround = self.rules:groupNeeds(facts)
    if not needGroup then return end
    local group, others = self.siblings:find(actor, needGround)
    facts.group = group
    facts.siblings = {}
    for _, other in ipairs(others or {}) do
        local f = self:factsFor(other, islandType)
        if f then facts.siblings[#facts.siblings + 1] = f end
    end
end

-- The verdict for one pickup (with its chest siblings when a priority needs them).
function Items:verdictFor(actor, islandType)
    local facts = self:factsFor(actor, islandType)
    if not facts then return "allowed", nil end
    self:addSiblings(actor, facts, islandType)
    local verdict, who = self.rules:verdict(facts)
    self:logChange(facts, verdict, who)
    return verdict, who
end

-- Forget cached item facts and chest groups (map change).
function Items:clearCache()
    self.factsCache = {}
    pcall(function() self.siblings:reset() end)
end

-- One log line each time what you're looking at (or its verdict) changes.
function Items:logChange(facts, verdict, who)
    if not facts then
        self.lastLog = nil
        return
    end
    local sibs = {}
    for i, f in ipairs(facts.siblings or {}) do
        if i > 6 then sibs[#sibs + 1] = "..." break end
        sibs[#sibs + 1] = f.name
    end
    local line = string.format("%s [%s/%s/%s/%s%s] group=%s siblings=%d (%s) -> %s%s", facts.name,
        facts.category, facts.rarity, facts.tag, facts.lootPool,
        facts.enhanceable and ("/" .. facts.enhanceable) or "", tostring(facts.group),
        #(facts.siblings or {}), table.concat(sibs, ", "), verdict, who and (" by " .. who) or "")
    if line ~= self.lastLog then
        self.lastLog = line
        if self.log then self.log("item gate: " .. line) end
    end
end

return items
