-- game/items.lua driven with fake actors and a fake world: chest priorities reach the verdict the
-- action hooks (game/world.lua) use.
local t = require("lib.t")
local itemrules = require("core.itemrules")
local itemsModule = require("game.items")

-- Enum values are numbers in the game; the fake maps each name to a number and back.
local codes, names = {}, {}
local function code(name)
    if not codes[name] then
        names[#names + 1] = name
        codes[name] = #names
    end
    return codes[name]
end

local function valid() return true end

local function pickup(o)
    local da = {
        IsValid = valid,
        Name = { ToString = function() return o.name end },
        PickupType = code(o.category or "Perk"),
        Rarity = code(o.rarity or "Common"),
        PickupTag = code(o.tag or "None"),
        LootPool = code(o.lootPool or "Damage"),
        EnhanceableType = o.enhanceable and code(o.enhanceable) or nil,
    }
    local p = { PickupInfo = { PickupDA = da }, bIsPickupDeactivated = false, alive = true }
    p.IsValid = function(self) return self.alive end
    p.GetAddress = function(self) return self end
    return p
end

local function setup(rulesFn)
    local env = { logs = {}, chests = {}, loose = {} }
    local gamestate = {
        enumName = function(_, v) return names[v] or ("#" .. tostring(v)) end,
    }
    local world = {
        chests = function() return { table.unpack(env.chests) } end,
        pickupsOf = function(c) return c end,
        pickups = function()
            local all = {}
            for _, c in ipairs(env.chests) do for _, p in ipairs(c) do all[#all + 1] = p end end
            for _, p in ipairs(env.loose) do all[#all + 1] = p end
            return all
        end,
        id = function(a) return a end,
        valid = function() return true end,
        available = function(p) return p.alive and not p.bIsPickupDeactivated end,
    }
    env.rules = itemrules.new()
    rulesFn(env.rules)
    env.gate = itemsModule.new { gamestate = gamestate, rules = env.rules, world = world,
        log = function(s) env.logs[#env.logs + 1] = s end }
    function env.look(p)
        return (env.gate:verdictFor(p, "Arena"))
    end
    return env
end

local LOCKED, SALVAGE, FREE = "locked", "salvage", "allowed"

t.test("gate: a healing item in the chest locks the rest until it's taken (Faulty Chests)", function()
    local env = setup(function(r) r:addPriority("oh", "Oh Health", function(i) return i.tag == "Healing" end) end)
    local heal, other, third = pickup { name = "Heal", tag = "Healing" }, pickup { name = "Big Shot" }, pickup { name = "X" }
    env.chests = { { heal, other, third } }
    t.eq(env.look(other), LOCKED)
    t.eq(env.look(heal), FREE)
    heal.bIsPickupDeactivated = true
    t.eq(env.look(other), FREE)
    heal.bIsPickupDeactivated, heal.alive = false, false
    t.eq(env.look(third), FREE)
end)

t.test("gate: the enhancement fact is read from weapon mods", function()
    local env = setup(function(r)
        r:add("chaos", "Chaos", function(i)
            if i.category == "WeaponMod" and i.enhanceable ~= "Enhanceable" then return "salvage" end
        end)
    end)
    t.eq(env.look(pickup { name = "Popcorn Shot", category = "WeaponMod", enhanceable = "Enhanceable" }), FREE)
    t.eq(env.look(pickup { name = "Big Shot", category = "WeaponMod", enhanceable = "NotEnhanceable" }), SALVAGE)
end)

t.test("gate: ground priority groups loose items with everything on the island", function()
    local env = setup(function(r)
        r:add("chaos", "Chaos", function(i)
            if i.category == "WeaponMod" and i.enhanceable == "NotEnhanceable" then return "salvage" end
        end)
        r:addPriority("chaos", "Chaos", function(i) return i.category == "WeaponMod" and i.enhanceable == "Enhanceable" end,
            { appliesTo = function(i) return i.category == "WeaponMod" end, ground = true })
    end)
    local plain = pickup { name = "Big Shot", category = "WeaponMod", enhanceable = "NotEnhanceable" }
    local enh = pickup { name = "Popcorn Shot", category = "WeaponMod", enhanceable = "Enhanceable" }
    env.loose = { plain }
    t.eq(env.look(plain), SALVAGE)
    env.loose = { plain, enh }
    env.gate.siblings:reset()
    t.eq(env.look(plain), LOCKED)
end)

t.test("gate: logs one line per change of verdict", function()
    local env = setup(function(r) r:addPriority("oh", "Oh Health", function(i) return i.tag == "Healing" end) end)
    local heal, other = pickup { name = "Heal", tag = "Healing" }, pickup { name = "Big Shot" }
    env.chests = { { heal, other } }
    env.look(other)
    env.look(other)
    t.eq(#env.logs, 1)
    t.ok(env.logs[1]:find("Big Shot", 1, true), env.logs[1])
    t.ok(env.logs[1]:find("group=chest siblings=1 (Heal) -> locked by Oh Health", 1, true), env.logs[1])
end)

t.test("gate: an item is read from the game once, not on every check; re-read after a map change", function()
    local env = setup(function(r) r:add("n", "Ninja", function(i) if i.category == "WeaponMod" then return "salvage" end end) end)
    local reads = 0
    local mod = pickup { name = "Big Shot", category = "WeaponMod" }
    mod.PickupInfo.PickupDA.Name = { ToString = function() reads = reads + 1 return "Big Shot" end }
    for _ = 1, 5 do t.eq(env.look(mod), SALVAGE) end
    t.eq(reads, 1)
    env.gate:clearCache()
    t.eq(env.look(mod), SALVAGE)
    t.eq(reads, 2)
end)

t.test("gate: a new item at a taken item's address is read again (its data asset differs)", function()
    local env = setup(function(r) r:add("n", "Ninja", function(i) if i.category == "WeaponMod" then return "salvage" end end) end)
    local item = pickup { name = "Heal" }
    item.PickupInfo.PickupDA.GetAddress = function() return "da-heal" end
    t.eq(env.look(item), "allowed")
    -- the game reuses the memory for a weapon mod
    local mod = pickup { name = "Big Shot", category = "WeaponMod" }
    item.PickupInfo.PickupDA = mod.PickupInfo.PickupDA
    item.PickupInfo.PickupDA.GetAddress = function() return "da-bigshot" end
    t.eq(env.look(item), SALVAGE)
end)

return t.run()
