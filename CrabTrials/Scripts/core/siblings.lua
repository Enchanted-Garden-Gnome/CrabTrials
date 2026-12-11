--[[
    Finds the "siblings" of an item lying in the world: the other items still on offer next
    to it, for chest priorities (core/itemrules addPriority).
      group "chest"  - the item was spilled from a chest: the other items of that chest
      group "ground" - a loose item (only when asked for): every other item on the island
    The world is injected so this is testable; game/items.lua passes the real one:
      world = {
        chests()      -> list of chest actors
        pickupsOf(c)  -> list of the chest's spilled pickups
        pickups()     -> every pickup actor on the island
        id(actor)     -> a stable key for identity (address)
        valid(chest)  -> is the chest still there
        available(p)  -> is the pickup still on offer (valid, not deactivated, not taken)
      }
    The chest list is re-read at most once a second and the island's pickup list every half
    second; availability is checked fresh on every call, so a taken item drops out at once.
--]]
local siblings = {}

local Finder = {}
Finder.__index = Finder

local CHEST_SECONDS = 1.0
local GROUND_SECONDS = 0.5

-- opts: { world, clock = fn() -> seconds }
function siblings.new(opts)
    return setmetatable({
        world = opts.world,
        clock = opts.clock or os.clock,
        chestList = nil, chestsAt = nil,
        groundList = nil, groundAt = nil,
        homeOf = {},   -- id(pickup) -> chest it was found in
        remembered = 0,
    }, Finder)
end

local function safeList(fn, ...)
    local ok, list = pcall(fn, ...)
    if ok and type(list) == "table" then return list end
    return {}
end

local function safeBool(fn, ...)
    local ok, v = pcall(fn, ...)
    return ok and v == true
end

local function stale(at, now, seconds)
    return at == nil or now - at >= seconds or now < at
end

function Finder:chests()
    local now = self.clock()
    if stale(self.chestsAt, now, CHEST_SECONDS) then
        self.chestList = safeList(self.world.chests)
        self.chestsAt = now
    end
    return self.chestList
end

function Finder:ground()
    local now = self.clock()
    if stale(self.groundAt, now, GROUND_SECONDS) then
        self.groundList = safeList(self.world.pickups)
        self.groundAt = now
    end
    return self.groundList
end

-- Does the (valid) chest still list this pickup? Returns its pickup list if so.
function Finder:holds(chest, key)
    if not safeBool(self.world.valid, chest) then return nil end
    local list = safeList(self.world.pickupsOf, chest)
    for _, p in ipairs(list) do
        local ok, id = pcall(self.world.id, p)
        if ok and id == key then return list end
    end
    return nil
end

function Finder:others(list, key)
    local out = {}
    for _, p in ipairs(list) do
        local ok, id = pcall(self.world.id, p)
        if ok and id ~= key and safeBool(self.world.available, p) then out[#out + 1] = p end
    end
    return out
end

-- Returns group ("chest" | "ground" | nil), list of sibling actors still on offer.
function Finder:find(actor, wantGround)
    local ok, key = pcall(self.world.id, actor)
    if not ok or key == nil then return nil, nil end
    local home = self.homeOf[key]
    local list = home and self:holds(home, key)
    if not list then
        self.homeOf[key] = nil
        for _, chest in ipairs(self:chests()) do
            list = self:holds(chest, key)
            if list then
                if self.remembered >= 256 then self.homeOf, self.remembered = {}, 0 end
                self.homeOf[key] = chest
                self.remembered = self.remembered + 1
                break
            end
        end
    end
    if list then return "chest", self:others(list, key) end
    if wantGround then return "ground", self:others(self:ground(), key) end
    return nil, nil
end

-- Forget everything (new island).
function Finder:reset()
    self.chestList, self.chestsAt, self.groundList, self.groundAt = nil, nil, nil, nil
    self.homeOf, self.remembered = {}, 0
end

return siblings
