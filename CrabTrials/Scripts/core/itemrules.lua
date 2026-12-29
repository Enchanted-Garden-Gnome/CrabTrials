--[[
    What the player may do with an item, decided by the active challenges' rules.
      "allowed"  - take it or salvage it as normal
      "salvage"  - salvage-only: can't take it, can still salvage (sell) it
      "locked"   - can't take it and can't salvage it
    Item facts (built by game/items.lua). lootPool is the label shown on the item ("Speed", "Health",
    ...); tag is a hidden value most items don't have - go by lootPool for item classes:
      { category = "WeaponMod", rarity = "Common", tag = "Speed", lootPool = "Damage",
        name = "Big Shot", island = "Arena" }
    Challenges add a rule in activate and remove it in deactivate:
      ctx.services.items:add(ctx.challenge.id, ctx.challenge.name, function(item) ... end)
      ctx.services.items:remove(ctx.challenge.id)
    A rule returns "salvage", "locked", or nothing (= allowed). The strictest rule wins.

    Priorities ("while an X is on offer, the alternatives are locked"):
      ctx.services.items:addPriority(ctx.challenge.id, label, prefer, { appliesTo = fn, ground = bool })
        prefer(item)    -> true for the X items
        appliesTo(item) -> true for items this priority may lock (default: every item)
        ground          -> also group loose items with everything lying on the island
                           (default: only items spilled from the same chest are grouped)
      game/items.lua adds two facts to the item being checked:
        item.group    = "chest" (spilled from a chest) | "ground" (loose) | nil (unknown)
        item.siblings = facts of the other items still on offer in that group
      An item is locked while a sibling the priority prefers is on offer. Items any priority
      prefers are never locked by a priority (two priorities can't deadlock a chest), and a
      preferred sibling that a plain rule locks doesn't count as on offer.
      remove(owner) lifts an owner's rule and priority together.

    Keys are always allowed, whatever the rules say (core/keys.lua).
--]]
local keys = require("core.keys")

local Rules = {}
Rules.__index = Rules

local itemrules = {}

local STRICTNESS = { allowed = 0, salvage = 1, locked = 2 }

function itemrules.new()
    return setmetatable({ list = {}, priorities = {} }, Rules)
end

function Rules:add(owner, label, fn)
    for i = #self.list, 1, -1 do                      -- replaces this owner's plain rule only
        if self.list[i].owner == owner then table.remove(self.list, i) end
    end
    self.list[#self.list + 1] = { owner = owner, label = label, fn = fn }
end

local function dropOwner(list, owner)
    for i = #list, 1, -1 do
        if list[i].owner == owner then table.remove(list, i) end
    end
end

function Rules:addPriority(owner, label, prefer, opts)
    dropOwner(self.priorities, owner)
    opts = opts or {}
    self.priorities[#self.priorities + 1] = { owner = owner, label = label, prefer = prefer,
        appliesTo = opts.appliesTo, ground = opts.ground == true }
end

function Rules:remove(owner)
    dropOwner(self.list, owner)
    dropOwner(self.priorities, owner)
end

function Rules:isEmpty()
    return #self.list == 0 and #self.priorities == 0
end

-- Plain rules only. Returns verdict, label.
function Rules:plainVerdict(item)
    local best, who = "allowed", nil
    for _, rule in ipairs(self.list) do
        -- a rule returns its verdict and, optionally, a short reason ("no weapon mods")
        local ok, v, reason = pcall(rule.fn, item)
        if ok and STRICTNESS[v] and STRICTNESS[v] > STRICTNESS[best] then
            best = v
            who = (type(reason) == "string" and reason ~= "") and (rule.label .. ": " .. reason) or rule.label
        end
    end
    return best, who
end

local function call(fn, item)
    local ok, v = pcall(fn, item)
    return ok and v == true
end

local function applies(p, item)
    return p.appliesTo == nil or call(p.appliesTo, item)
end

-- Is the item preferred by any priority (and so never locked by one)?
function Rules:preferredByAny(item)
    for _, p in ipairs(self.priorities) do
        if call(p.prefer, item) then return true end
    end
    return false
end

-- Which sibling lookups the gate should do for this item: needGroup, needGround.
-- Both false when no priority could lock it (keeps the gate cheap).
function Rules:groupNeeds(item)
    if #self.priorities == 0 or self:preferredByAny(item) then return false, false end
    local group, ground = false, false
    for _, p in ipairs(self.priorities) do
        if applies(p, item) then
            group = true
            if p.ground then ground = true end
        end
    end
    return group, ground
end

-- Label of the first priority that locks this item, or nil.
function Rules:priorityLock(item)
    if item.group == nil or type(item.siblings) ~= "table" then return nil end
    if #self.priorities == 0 or self:preferredByAny(item) then return nil end
    for _, p in ipairs(self.priorities) do
        if (item.group == "chest" or (item.group == "ground" and p.ground)) and applies(p, item) then
            for _, sib in ipairs(item.siblings) do
                if call(p.prefer, sib) and self:plainVerdict(sib) ~= "locked" then return p.label end
            end
        end
    end
    return nil
end

-- The game can't salvage weapons, abilities or melees, so "salvage-only" means locked for them.
local UNSALVAGEABLE = { Weapon = true, Ability = true, Melee = true }

-- Returns verdict, label of the rule that decided it (nil when allowed).
function Rules:verdict(item)
    if keys.is(item) then return "allowed", nil end
    local best, who = self:plainVerdict(item)
    if best == "salvage" and UNSALVAGEABLE[item.category] then best = "locked" end
    if best ~= "locked" then
        local label = self:priorityLock(item)
        if label then best, who = "locked", label end
    end
    return best, who
end

-- Chat line: "Ninja: no weapon mods (salvage OK)", "Gangster: Minigun only" (locked), and without a
-- reason "Ninja: salvage only" / "Iridia's Hell: locked". Priority labels already say why.
function itemrules.message(verdict, who)
    who = who or "Challenge"
    if who:find(":", 1, true) then
        return who .. (verdict == "salvage" and " (salvage OK)" or "")
    end
    return who .. (verdict == "salvage" and ": salvage only" or ": locked")
end

return itemrules
