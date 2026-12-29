-- game/world.lua's auto-loot driven with fake actors. The fake game does what the real one was
-- measured to do: auto-loot takes every item that's yours and still on offer, also from the ground
-- (what doesn't fit is salvaged), and a taken item stays in the world for a while, marked as used.
local t = require("lib.t")
local itemrules = require("core.itemrules")
local worldrules = require("core.worldrules")
local items = require("game.items")
local world = require("game.world")

local function isValid(self) return not self.gone end
local nextAddress = 0
local function actor(class, o)
    nextAddress = nextAddress + 1
    local address = nextAddress
    o.class, o.IsValid, o.GetAddress = class, isValid, function() return address end
    o.IsA = function(self, cls) return cls.name == self.class end
    o.GetFName = function() return { ToString = function() return class end } end
    o.GetClass = function() return { GetFName = function() return { ToString = function() return o.bp or class end } end } end
    return o
end

local function tarray(list)
    return { ForEach = function(_, fn) for i, v in ipairs(list) do fn(i, { get = function() return v end }) end end,
        GetArrayNum = function() return #list end, Empty = function() for i = #list, 1, -1 do list[i] = nil end end }
end

local function setup()
    local env = { actors = {}, calls = 0, took = {}, salvaged = {}, island = "Arena" }
    _G.FindAllOf = function(class)
        local out = {}
        for _, a in ipairs(env.actors) do if a.class == class then out[#out + 1] = a end end
        return out
    end
    _G.StaticFindObject = function(path) return { name = path:match("%.(%w+)$"), IsValid = isValid } end
    local ps = actor("CrabPS", { WeaponMods = {}, AbilityMods = {}, MeleeMods = {}, Perks = {}, Relics = {},
        NumWeaponModSlots = 24, NumAbilityModSlots = 12, NumMeleeModSlots = 12, NumPerkSlots = 24 })
    local player = actor("CrabPlayerC", { PlayerState = ps, ChestsToAutoLoot = tarray({}) })
    local rules, worldRules = itemrules.new(), worldrules.new()
    local gamestate = { localPlayer = function() return player end, notify = function() end,
        localController = function() return { PlayerState = ps } end, enumName = function(_, v) return v end }
    env.itemRules, env.worldRules, env.ps = rules, worldRules, ps

    -- an item on the ground (owner: yours unless said otherwise)
    function env.item(name, category, owner, lootPool)
        local da = actor("DA", { Name = { ToString = function() return name end }, PickupType = category or "Perk",
            Rarity = "Common", PickupTag = "None", LootPool = lootPool or "Damage" })
        local p = actor("CrabInteractPickup", { name = name, NumTimesPickedUp = 0, bIsPickupDeactivated = false,
            PickupInfo = { PickupDA = da, Cost = 0, MaxPickups = 1, OwningPS = owner == nil and ps or owner or nil } })
        env.actors[#env.actors + 1] = p
        return p
    end
    function env.chest(contents, lootPool)
        local list = {}
        local c = actor("CrabChest", { Cost = 0, LootPool = lootPool or "Random", SpawnedPickups = tarray(list), list = list, contents = contents })
        env.actors[#env.actors + 1] = c
        return c
    end

    local function onOffer(p) return not p.bIsPickupDeactivated and p.NumTimesPickedUp == 0 end
    local function take(p) p.NumTimesPickedUp = 1 env.took[#env.took + 1] = p.name end
    local function open(c) for _, p in ipairs(c.contents) do c.list[#c.list + 1] = p end end
    function player.ServerInteract(_, target)
        local arg = { value = target, get = function(s) return s.value end, set = function(s, v) s.value = v end }
        env.world:onInteract(arg)
        target = arg.value
        if not target then return end
        if target.class == "CrabChest" then open(target) elseif onOffer(target) then take(target) end
    end
    function player.ServerSalvage(_, p)
        local arg = { value = p, get = function(s) return s.value end, set = function(s, v) s.value = v end }
        env.world:onSalvage(arg)
        if arg.value then p.NumTimesPickedUp = 255 env.salvaged[#env.salvaged + 1] = p.name end
    end
    function player.ServerAutoLoot()
        env.calls = env.calls + 1
        env.world:beforeAutoLoot()
        for _, c in ipairs(FindAllOf("CrabChest")) do if c.Cost == 0 and #c.list == 0 then open(c) end end
        for _, p in ipairs(FindAllOf("CrabInteractPickup")) do
            if onOffer(p) and p.PickupInfo.OwningPS == ps then take(p) end
        end
        env.world:afterAutoLoot()
    end
    env.player = player
    local log = function() end
    env.world = world.new { gamestate = gamestate, log = log, itemRules = rules, worldRules = worldRules,
        items = items.new { gamestate = gamestate, rules = rules, log = log }, island = function() return env.island end }
    env.now = 0
    function env.tick(seconds, matchState)
        for _ = 1, math.ceil((seconds or 0.25) / 0.25) do
            env.now = env.now + 0.25
            env.world:tick({ matchState = matchState or "ClearedIsland", islandType = env.island }, env.now)
        end
    end
    return env
end

local function sorted(list) local out = { table.unpack(list) } table.sort(out) return out end

t.test("a used item that's still in the world isn't on offer (Greedy's portals open again)", function()
    local env = setup()
    local p = env.item("Bribe")
    local hold = worldrules.holdPortals("Greedy", function(i) return i.name == "Bribe" end)
    env.worldRules:add("g", hold)
    local function lock() return env.worldRules:check({ kind = "portal" }, env.world:view()) end
    t.eq(lock(), "Greedy")
    p.NumTimesPickedUp = 1
    t.eq(lock(), nil, "taken")
    p.NumTimesPickedUp = 255
    t.eq(lock(), nil, "salvaged")
    t.eq(items.available(env.item("Mango")), true)
end)

t.test("an item that can be picked up several times stays on offer until it's used up", function()
    local env = setup()
    local p = env.item("Mango")
    p.PickupInfo.MaxPickups = 3
    p.NumTimesPickedUp = 2
    t.eq(items.available(p), true)
    p.NumTimesPickedUp = 3
    t.eq(items.available(p), false)
end)

t.test("Button-Masher loots your items on the ground at the clear, and later ones as they appear", function()
    local env = setup()
    env.worldRules:want("bm", "autoloot")
    env.item("Mango")
    env.tick(1, "StartedIsland")
    t.eq(env.took, {}, "not before the clear")
    env.tick()
    t.eq(env.took, { "Mango" }, "no chest needed")
    env.tick(5)
    t.eq(env.calls, 1)
    env.item("Banana")
    env.tick()
    t.eq(env.took, { "Mango", "Banana" })
end)

t.test("Button-Masher leaves items that aren't yours (the ones you dropped, secret chests) and shops", function()
    local env = setup()
    env.worldRules:want("bm", "autoloot")
    env.item("Dropped", "Perk", false)
    env.tick(3)
    t.eq({ env.calls, #env.took }, { 0, 0 })
    env.island = "Shop"
    env.item("Mango")
    env.tick(3)
    t.eq(env.calls, 0)
end)

t.test("auto-loot under item rules: forbidden items on the ground stay or are only salvaged", function()
    local env = setup()
    env.itemRules:add("x", "X", function(i)
        if i.category == "Perk" then return "locked" end
        if i.category == "WeaponMod" then return "salvage" end
    end)
    local perk = env.item("Mango", "Perk")
    env.item("Big Shot", "WeaponMod")
    env.item("Long Claws", "MeleeMod")
    env.item("Ice Dash", "AbilityMod")
    env.player:ServerAutoLoot()
    t.eq(env.took, {}, "nothing is taken by the game itself")
    t.eq(perk.bIsPickupDeactivated, false, "put back")
    env.tick(3)
    t.eq(sorted(env.took), { "Ice Dash", "Long Claws" })
    t.eq(env.salvaged, { "Big Shot" })
    t.eq(perk.NumTimesPickedUp, 0)
end)

t.test("Button-Masher with item rules: chests and ground items, each once", function()
    local env = setup()
    env.worldRules:want("bm", "autoloot")
    env.itemRules:add("x", "X", function(i) if i.category == "Perk" then return "locked" end end)
    env.item("Mango", "Perk")
    env.item("Long Claws", "MeleeMod")
    env.chest({ })
    env.tick(0.25)
    t.eq(env.calls, 1)
    env.tick(0.75)
    t.eq(env.took, { "Long Claws" })
    t.eq(env.salvaged, {})
end)

t.test("a challenge that locks chests: auto-loot doesn't open them, but takes your ground items", function()
    local env = setup()
    env.worldRules:add("l", worldrules.lockKinds("no chests", { chest = true }))
    env.worldRules:want("bm", "autoloot")
    local c = env.chest({ env.item("Inside") })
    c.list[1] = c.contents[1]   -- open, its item on offer
    local shut = env.chest({ env.item("Shut", "Perk", false) })
    env.tick(3)
    t.eq(env.calls, 0, "nothing to loot")
    env.item("Mango")
    env.tick(3)
    t.eq(env.took, { "Mango" })
    t.eq({ #shut.list, shut.Cost, c.contents[1].NumTimesPickedUp }, { 0, 0, 0 })
end)

-- Keys: no challenge may ever keep you from them (core/keys.lua) ---------------------------

local function keyChest(env)
    local key = env.item("Key", "Consumable", nil, "KeyChest")
    return env.chest({ key }, "KeyChest"), key
end

local function lockEverything(env)
    env.itemRules:add("x", "X", function() return "locked", "nothing can be taken" end)
    env.worldRules:add("x", worldrules.lockKinds("X: everything is locked", { totem = true, chest = true, pickup = true }))
end

t.test("keys: a challenge that locks everything still lets you open the key chest and take the key", function()
    local env = setup()
    lockEverything(env)
    local chest, key = keyChest(env)
    local other = env.chest({ env.item("Mango") })
    env.player:ServerInteract(other)
    t.eq(#other.list, 0, "other chests stay locked")
    env.player:ServerInteract(chest)
    t.eq(#chest.list, 1, "opened")
    env.player:ServerInteract(key)
    t.eq(env.took, { "Key" })
end)

t.test("keys: emptying the reward chests opens the key chest but leaves the key", function()
    local env = setup()
    lockEverything(env)
    env.worldRules:want("x", "emptychests")
    local chest, key = keyChest(env)
    local mango = env.item("Mango")
    env.chest({ mango })
    env.tick(3)
    t.eq(#chest.list, 1, "opened, so the portals come")
    t.eq(mango.bIsPickupDeactivated, true, "other items are gone")
    t.eq(key.bIsPickupDeactivated, false)
    env.player:ServerInteract(key)
    t.eq(env.took, { "Key" })
end)

t.test("keys: auto-loot takes the key also when everything is locked", function()
    local env = setup()
    lockEverything(env)
    keyChest(env)
    env.item("Mango")
    env.player:ServerAutoLoot()
    env.tick(5)
    t.eq({ env.took, env.salvaged }, { { "Key" }, {} })
end)

return t.run()
