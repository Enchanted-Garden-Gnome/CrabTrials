--[[
    Locks for things in the world that aren't items: portals, totems, chests, shop items, plus
    action flags (dropping items, buying slots) and "protect the health rocks".

    Targets (built by game/world.lua) are plain facts:
      portal  { kind = "portal", dest = <ECrabIslandType name>, pool = <ECrabLootPool name> }
      totem   { kind = "totem", totemType = <ECrabTotemType name>, cost = n, exploded = bool }
      chest   { kind = "chest", cost = n, lootPool = <ECrabLootPool name> }
      pickup  { kind = "pickup", cost = n, currency = <ECrabCurrencyType name>, lootPool = ... }  (cost > 0: shop item)
    The world gives a rule what else is on the island (functions, evaluated only when asked):
      world.island, world.portals(), world.groundItems(), world.totems(), world.shopItems(),
      world.crystals()
    A rule is fn(target, world) -> lock message | nil. Challenges add rules in activate and
    remove them (by owner) in deactivate. The helpers below build the common kinds.
    Keys and key chests are never locked, whatever the rules say (core/keys.lua).
--]]
local keys = require("core.keys")

local worldrules = {}

local Rules = {}
Rules.__index = Rules

function worldrules.new()
    return setmetatable({ list = {}, flags = {}, wanted = {} }, Rules)
end

-- opts.manualOnly: the lock applies to what you do yourself, not to the mod's own auto-loot.
local preferOf = setmetatable({}, { __mode = "k" })   -- portalPriority rule -> its prefer function

function Rules:add(owner, fn, opts)
    self.list[#self.list + 1] = { owner = owner, fn = fn, manualOnly = opts and opts.manualOnly == true,
        prefer = preferOf[fn] }
end

function Rules:remove(owner)
    for i = #self.list, 1, -1 do
        if self.list[i].owner == owner then table.remove(self.list, i) end
    end
    for _, byOwner in pairs(self.flags) do byOwner[owner] = nil end
    for _, byOwner in pairs(self.wanted) do byOwner[owner] = nil end
end

function Rules:isEmpty()
    return #self.list == 0
end

-- Nothing at all: no rules, no action flags, no wants (a challenge that switched off leaves this).
function Rules:isClear()
    if #self.list > 0 then return false end
    for _, byOwner in pairs(self.flags) do if next(byOwner) ~= nil then return false end end
    for _, byOwner in pairs(self.wanted) do if next(byOwner) ~= nil then return false end end
    return true
end

-- First lock message for this target, or nil. how.auto = the mod's own auto-loot is acting.
function Rules:check(target, world, how)
    if keys.is(target) then return nil end
    local auto = how and how.auto
    -- The portal preferences of the priorities in effect right now (see portalPriority).
    local prefs = {}
    for _, rule in ipairs(self.list) do
        if rule.prefer then prefs[#prefs + 1] = rule.prefer end
    end
    for _, rule in ipairs(self.list) do
        if not (auto and rule.manualOnly) then
            local ok, message = pcall(rule.fn, target, world, prefs)
            if ok and type(message) == "string" then return message end
        end
    end
    return nil
end

-- Action flags ("drop", "slots"): block(owner, action, message) / blocks(action) -> message|nil.
function Rules:block(owner, action, message)
    self.flags[action] = self.flags[action] or {}
    self.flags[action][owner] = message
end

function Rules:blocks(action)
    for _, message in pairs(self.flags[action] or {}) do return message end
    return nil
end

-- Counted wishes ("rocks"): want(owner, what) / wants(what).
function Rules:want(owner, what)
    self.wanted[what] = self.wanted[what] or {}
    self.wanted[what][owner] = true
end

function Rules:wants(what)
    return next(self.wanted[what] or {}) ~= nil
end

------------------------------------------------------------------------
-- Rule helpers
------------------------------------------------------------------------

-- Crystal price of something (0 if free or priced in health / keys).
local function crystalCost(x)
    if x.currency ~= nil and x.currency ~= "Crystal" then return 0 end
    return tonumber(x.cost) or 0
end

local function any(list, fn)
    for _, x in ipairs(list or {}) do
        local ok, yes = pcall(fn, x)
        if ok and yes then return true end
    end
    return false
end

-- While a portal matching prefer is on offer, the other portals are locked. A portal that any
-- priority in effect prefers is never locked by a priority, so priorities can't lock every portal.
-- (prefs: the prefer functions of the priorities in the same rule set, passed by Rules:check.)
function worldrules.portalPriority(message, prefer)
    local fn = function(target, world, prefs)
        if target.kind ~= "portal" then return nil end
        for _, p in ipairs(prefs or { prefer }) do
            local ok, yes = pcall(p, target)
            if ok and yes then return nil end
        end
        if any(world.portals(), prefer) then return message end
        return nil
    end
    preferOf[fn] = prefer
    return fn
end

-- "Mega Greed", "Mega Greed and Bribe", "Mega Greed, Bribe and 2 more" (each name once).
local function nameList(items)
    local names, seen = {}, {}
    for _, item in ipairs(items) do
        local name = type(item.name) == "string" and item.name ~= "" and item.name or nil
        if name and not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    if #names == 0 then return "an item" end
    if #names == 1 then return names[1] end
    if #names == 2 then return names[1] .. " and " .. names[2] end
    return string.format("%s, %s and %d more", names[1], names[2], #names - 2)
end

-- Every portal stays locked while an item matching need is lying on the island. A "%s" in the
-- message is replaced by the names of those items ("Greedy: pick up %s first").
function worldrules.holdPortals(message, need)
    return function(target, world)
        if target.kind ~= "portal" then return nil end
        local found = {}
        for _, item in ipairs(world.groundItems() or {}) do
            local ok, yes = pcall(need, item)
            if ok and yes then found[#found + 1] = item end
        end
        if #found == 0 then return nil end
        if not message:find("%s", 1, true) then return message end
        local text = message:gsub("%%s", (nameList(found):gsub("%%", "%%%%")))
        return text
    end
end

-- Portals locked while any totem (except the given types) isn't destroyed yet.
function worldrules.totemsFirst(message, except)
    except = except or {}
    return function(target, world)
        if target.kind ~= "portal" then return nil end
        if any(world.totems(), function(tt) return not tt.exploded and not except[tt.totemType] end) then
            return message
        end
        return nil
    end
end

-- On a shop island, portals locked while the cheapest shop item or paid totem is affordable.
-- The lock message names the cheapest thing: "<label>: you can still afford ...".
function worldrules.spendFirst(label)
    return function(target, world)
        if target.kind ~= "portal" or world.island ~= "Shop" then return nil end
        local crystals = tonumber(world.crystals()) or 0
        local cheapest, what
        for _, item in ipairs(world.shopItems() or {}) do
            local c = crystalCost(item)
            if c > 0 and (not cheapest or c < cheapest) then
                cheapest, what = c, item.name or "a shop item"
            end
        end
        for _, tt in ipairs(world.totems() or {}) do
            local c = tonumber(tt.cost) or 0
            if c > 0 and not tt.exploded and (not cheapest or c < cheapest) then
                cheapest, what = c, "the " .. tostring(tt.totemType or "paid") .. " totem"
            end
        end
        if cheapest and crystals >= cheapest then
            return string.format("%s: you can still afford %s (%d crystals) - spend it first", label, what, cheapest)
        end
        return nil
    end
end

-- Locks whole kinds ({ totem = true, chest = true, pickup = true, portal = true }).
-- opts.exceptIslands = { Shop = true } leaves those islands alone.
function worldrules.lockKinds(message, kinds, opts)
    opts = opts or {}
    return function(target, world)
        if opts.exceptIslands and opts.exceptIslands[world.island] then return nil end
        if kinds[target.kind] then return message end
        return nil
    end
end

-- Locks anything that costs crystals: shop items and paid totems (health-priced items are fine).
function worldrules.lockPaid(message)
    return function(target)
        if (target.kind == "pickup" or target.kind == "totem" or target.kind == "chest")
            and crystalCost(target) > 0 then
            return message
        end
        return nil
    end
end

return worldrules
