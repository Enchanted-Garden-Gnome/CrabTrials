--[[
    Enforces item rules (core/itemrules) and world rules (core/worldrules) inside the game by
    hooking the game's own actions and cancelling them for locked targets. UE4SS 4.0 can't skip
    a call, but a pre-hook can rewrite its parameters: nulling the target turns the call into a
    harmless no-op (verified in-game). No key bindings are touched.

      CrabPlayerC:ServerInteract(target)   take item / buy shop item / open chest / use totem /
                                           enter portal -> item verdict or world lock
      CrabPlayerC:ServerSalvage(pickup)    salvage -> locked items
      CrabPlayerC:ServerDropPickup(da,..)  drop -> Miser
      CrabPS:ServerIncrementNumInventorySlots(type, cost)  buy slot -> Specialist
      CrabPlayerC:ServerAutoLoot()         the game loots already-open chests and your items on the
                                           ground inside the call and queues closed chests
                                           (ChestsToAutoLoot) for the next frame, all past every
                                           hook. While item rules are on (or chests are locked), the
                                           mod hides those items for the call, empties the queue,
                                           and runs the game's own choice itself (core/autoloot.lua)
                                           over only the items the challenges allow
    Also keeps health rocks unbreakable (Fragile / Iridia) and runs Button-Masher's auto-loot.
    The New Run portal also obeys start requirements (startBlocked).
--]]
local itemrules = require("core.itemrules")
local prompttext = require("core.prompttext")
local autoloot = require("core.autoloot")
local blessing = require("core.blessing")
local keys = require("core.keys")
local itemsModule = require("game.items")

local World = {}
World.__index = World

local world = {}

local HOOKS = {
    interact = "/Script/CrabChampions.CrabPlayerC:ServerInteract",
    salvage = "/Script/CrabChampions.CrabPlayerC:ServerSalvage",
    drop = "/Script/CrabChampions.CrabPlayerC:ServerDropPickup",
    autoloot = "/Script/CrabChampions.CrabPlayerC:ServerAutoLoot",
    slots = "/Script/CrabChampions.CrabPS:ServerIncrementNumInventorySlots",
}
local ROCK_CLASSES = { "BP_Destructible_HealthRock_C", "BP_Destructible_MaxHealthRock_C" }
local ALL_DAMAGE_TYPES = 12   -- ECrabDamageType None(0) .. Unblockable(12)

-- opts: { gamestate, log, items (game/items.lua), itemRules, worldRules, startBlocked = fn,
--         testLock = fn(islandType) -> message|nil, island = fn() -> current island type }
function world.new(opts)
    local self = setmetatable(opts, World)
    self.classes = {}
    self.lastMessageAt = -10
    self.autoQueue = {}      -- chests our own auto-loot still has to handle
    self.autoHidden, self.autoPriced = {}, {}   -- temporary changes during the game's auto-loot call
    self.promptHidden = {}   -- [pickup address] = { actor, ui, parts = { [widget] = original visibility } }
    self.autoNextAt = 0
    self.autoLooting = false -- our own auto-loot is acting (manual-only locks don't apply)
    self.rocks = {}          -- [address] = { actor, original immune types }
    self.rockCheckAt = 0
    self.blessed = {}        -- [portal address] = { portal, original blessing } (Death Wish)
    self.lockedChests = {}   -- [chest address] = { chest, message } (Death Wish's bonus chest)
    self.blessCheckAt = 0
    self.autoLootSeen = {}   -- chests and items Button-Masher's auto-loot has handled (core/autoloot.lua due)
    self.trace = false
    return self
end

------------------------------------------------------------------------
-- Facts
------------------------------------------------------------------------

local function valid(o) return o ~= nil and o:IsValid() end

function World:isA(actor, className)
    local cls = self.classes[className]
    if not valid(cls) then
        cls = StaticFindObject("/Script/CrabChampions." .. className)
        self.classes[className] = cls
        if not valid(cls) then return false end
    end
    return actor:IsA(cls)
end

local function num(v) return tonumber(v) or 0 end

function World:portalFacts(p)
    local gs = self.gamestate
    local pool = "None"
    pcall(function() pool = gs.enumName("ECrabLootPool", p.PortalInfo.RewardLootPool) end)
    return { kind = "portal", dest = gs.enumName("ECrabIslandType", p.IslandType), pool = pool }
end

function World:totemFacts(tt)
    return { kind = "totem", totemType = self.gamestate.enumName("ECrabTotemType", tt.TotemType),
        cost = num(tt.Cost), exploded = tt.bIsExploded == true }
end

function World:pickupCost(p)
    local cost = 0
    pcall(function() cost = num(p.PickupInfo.Cost) end)
    return cost
end

function World:pickupCurrency(p)
    local currency = "Crystal"
    pcall(function() currency = self.gamestate.enumName("ECrabCurrencyType", p.PickupInfo.CurrencyType) end)
    return currency
end

function World:targetFacts(target)
    if self:isA(target, "CrabInteractPickup") then
        local cost = self:pickupCost(target)
        local pool = "None"
        pcall(function() pool = self.gamestate.enumName("ECrabLootPool", target.PickupInfo.PickupDA.LootPool) end)
        return { kind = "pickup", cost = cost, currency = cost > 0 and self:pickupCurrency(target) or "Crystal",
            lootPool = pool }
    end
    if self:isA(target, "CrabPortal") then return self:portalFacts(target) end
    if self:isA(target, "CrabTotem") then return self:totemFacts(target) end
    if self:isA(target, "CrabChest") then
        local cost, pool = 0, "None"
        pcall(function() cost = num(target.Cost) end)
        pcall(function() pool = self.gamestate.enumName("ECrabLootPool", target.LootPool) end)
        return { kind = "chest", cost = cost, lootPool = pool }
    end
    return nil
end

local function available(p)
    return p ~= nil and itemsModule.available(p)
end

-- What rules may look at on the current island. Each list is built only if a rule asks.
function World:view()
    local this = self
    local island = self.island()
    local cache = {}
    local function once(key, build)
        return function()
            if cache[key] == nil then
                local ok, list = pcall(build)
                cache[key] = ok and list or {}
            end
            return cache[key]
        end
    end
    return {
        island = island,
        portals = once("portals", function()
            local out = {}
            for _, p in ipairs(FindAllOf("CrabPortal") or {}) do
                if valid(p) then out[#out + 1] = this:portalFacts(p) end
            end
            return out
        end),
        groundItems = once("ground", function()
            local out = {}
            for _, p in ipairs(FindAllOf("CrabInteractPickup") or {}) do
                if available(p) and this:pickupCost(p) == 0 then
                    local f = this.items:factsFor(p, island)
                    if f then out[#out + 1] = f end
                end
            end
            return out
        end),
        shopItems = once("shop", function()
            local out = {}
            for _, p in ipairs(FindAllOf("CrabInteractPickup") or {}) do
                local c = available(p) and this:pickupCost(p) or 0
                if c > 0 then
                    local f = this.items:factsFor(p, island)
                    out[#out + 1] = { cost = c, currency = this:pickupCurrency(p), name = f and f.name }
                end
            end
            return out
        end),
        totems = once("totems", function()
            local out = {}
            for _, tt in ipairs(FindAllOf("CrabTotem") or {}) do
                if valid(tt) then out[#out + 1] = this:totemFacts(tt) end
            end
            return out
        end),
        crystals = function()
            local pc = this.gamestate.localController()
            local ps = pc and pc.PlayerState
            return valid(ps) and num(ps.Crystals) or 0
        end,
    }
end

------------------------------------------------------------------------
-- Hooks
------------------------------------------------------------------------

function World:say(message)
    self.log("locked: " .. message:gsub("\n", " | "))
    local now = os.clock()
    if now - self.lastMessageAt < 1.0 then return end
    self.lastMessageAt = now
    for line in message:gmatch("[^\n]+") do pcall(self.gamestate.notify, line) end
end

-- Why this interaction is blocked, or nil.
function World:interactBlock(target)
    local facts = self:targetFacts(target)
    if not facts then return nil end
    local island = self.island()
    if facts.kind == "chest" then
        local m = self:chestLock(target)
        if m then return m end
    end
    if facts.kind == "portal" then
        if self.testLock then
            local m = self.testLock(facts.dest)
            if m then return m end
        end
        if facts.dest == "NewRun" and self.startBlocked then
            local m = self.startBlocked()
            if m then return m end
        end
        if island == "Lobby" then return nil end
    end
    if facts.kind == "pickup" and island ~= "Lobby" and not self.itemRules:isEmpty() then
        local verdict, who = self.items:verdictFor(target, island)
        if verdict ~= "allowed" then return itemrules.message(verdict, who) end
    end
    if island ~= "Lobby" and not self.worldRules:isEmpty() then
        return self.worldRules:check(facts, self:view(), { auto = self.autoLooting })
    end
    return nil
end

function World:onInteract(targetParam)
    if self.modUsing then return end
    local target = targetParam:get()
    if not valid(target) then return end
    local reason = self:interactBlock(target)
    if self.trace then self.log("interact check: " .. target:GetFName():ToString() .. " -> " .. tostring(reason)) end
    if reason then
        targetParam:set(nil)
        self:say(reason)
    end
end

-- The mod itself uses something for the player (the Randomizer challenge's totem): no lock
-- applies to that one interaction.
function World:useAsMod(player, target)
    self.modUsing = true
    local ok, err = pcall(function() player:ServerInteract(target) end)
    self.modUsing = false
    if not ok then error(err, 0) end
end

function World:onSalvage(pickupParam)
    local pickup = pickupParam:get()
    if not valid(pickup) then return end
    local island = self.island()
    if island == "Lobby" then return end
    local reason = nil
    local flag = self.worldRules:blocks("salvage")
    if flag and island ~= "Shop" and not self.autoLooting then reason = flag end   -- by hand only
    if not reason and not self.itemRules:isEmpty() then
        local verdict, who = self.items:verdictFor(pickup, island)
        if verdict == "locked" then reason = itemrules.message(verdict, who) end
    end
    if reason then
        pickupParam:set(nil)
        self:say(reason)
    end
end

function World:onDrop(daParam)
    local reason = self.worldRules:blocks("drop")
    if reason and self.island() ~= "Lobby" then
        daParam:set(nil)
        self:say(reason)
    end
end

function World:onBuySlot(typeParam, costParam)
    local reason = self.worldRules:blocks("slots")
    if reason then
        typeParam:set(0)   -- ECrabPickupType::None
        costParam:set(0)
        self:say(reason)
    end
end

-- Auto-loot must not take items you couldn't take yourself, but otherwise should behave exactly
-- like the game's (measured: core/autoloot.lua). While item rules are on, the mod takes it over.
local function isRewardChest(c)
    if not valid(c) then return false end
    if c:GetClass():GetFName():ToString():find("Secret", 1, true) then return false end   -- the game skips these
    return (tonumber(c.Cost) or 0) == 0
end

-- Items still on offer in a chest. With Faulty Chests, taken items stay active, so anything already
-- picked up (NumTimesPickedUp > 0; 255 = salvaged) doesn't count.
local function chestPickups(c, skip)
    local list = {}
    pcall(function() c.SpawnedPickups:ForEach(function(_, e)
        local p = e:get()
        if available(p) and (tonumber(p.NumTimesPickedUp) or 0) == 0 and not (skip and skip[p:GetAddress()]) then
            list[#list + 1] = p
        end
    end) end)
    return list
end

-- Your items on the ground that auto-loot would take: free, still on offer, not in any chest. Items
-- you dropped yourself and a Secret Chest's items have no owner; the game leaves those alone.
function World:looseItems()
    local pc = self.gamestate.localController()
    local ps = pc and pc.PlayerState
    if not valid(ps) then return {} end
    local me, inChest, out = ps:GetAddress(), {}, {}
    for _, c in ipairs(FindAllOf("CrabChest") or {}) do
        if valid(c) then
            c.SpawnedPickups:ForEach(function(_, e)
                local p = e:get()
                if valid(p) then inChest[p:GetAddress()] = true end
            end)
        end
    end
    for _, p in ipairs(FindAllOf("CrabInteractPickup") or {}) do
        if available(p) and (tonumber(p.NumTimesPickedUp) or 0) == 0 and self:pickupCost(p) == 0
            and not inChest[p:GetAddress()] then
            local owner = p.PickupInfo.OwningPS
            if valid(owner) and owner:GetAddress() == me then out[#out + 1] = p end
        end
    end
    return out
end

-- The "emptychests" wish (Looter Shooter). Measured in the game: the portals come once every
-- reward chest has been opened (taking the items isn't needed), and a salvage from far away does
-- nothing. So the mod opens each reward chest itself and switches its items off, the way the game
-- leaves an item that was picked up: nobody gets anything from them. A key chest is opened too, but
-- its key stays for you to take (core/keys.lua).
local function switchOff(pickup)
    pickup.bIsPickupDeactivated = true
    pcall(function() pickup:OnRep_IsPickupDeactivated() end)
end

-- Returns how many items it switched off.
function World:emptyRewardChests(player)
    local n = 0
    for _, c in ipairs(FindAllOf("CrabChest") or {}) do
        if isRewardChest(c) then
            if c.SpawnedPickups:GetArrayNum() == 0 then self:useAsMod(player, c) end
            if not keys.is(self:targetFacts(c)) then
                for _, p in ipairs(chestPickups(c)) do
                    switchOff(p)
                    n = n + 1
                end
            end
        end
    end
    if n > 0 then self.log(string.format("reward chests emptied: %d item(s)", n)) end
    return n
end

-- Does a challenge keep this chest shut, also for the mod's own auto-loot?
function World:chestBlocked(chest)
    return self:chestLock(chest) or self.worldRules:check(self:targetFacts(chest), self:view(), { auto = true })
end

function World:takingOver()
    if self.island() == "Lobby" then return false end
    return not self.itemRules:isEmpty()
        or self.worldRules:check({ kind = "chest", cost = 0 }, self:view(), { auto = true }) ~= nil
end

-- Before the call: the game loots the first chest inside the call (open or closed) and queues the
-- rest; it skips chests that cost something (measured). So for the call every reward chest gets a
-- price, and open ones and the ground hide their items; both are put back right after (and by tick, as a safety net).
-- (bIsChestOpened is a packed bool UE4SS can't read or write, so it can't be used for this.)
-- The game skips chests you can't AFFORD (it will buy one you can: seen with 388k crystals), so the
-- price is the largest the int32 Cost field holds.
local CALL_PRICE = 2147483647

function World:beforeAutoLoot()
    self:restoreAutoLootChanges()
    for _, l in pairs(self.lockedChests) do
        if valid(l.chest) then
            self.autoPriced[#self.autoPriced + 1] = { chest = l.chest, cost = l.chest.Cost }
            l.chest.Cost = CALL_PRICE
        end
    end
    if not self:takingOver() then return end
    local function hide(list)
        for _, p in ipairs(list) do
            p.bIsPickupDeactivated = true
            self.autoHidden[#self.autoHidden + 1] = p
        end
    end
    hide(self:looseItems())
    for _, c in ipairs(FindAllOf("CrabChest") or {}) do
        if isRewardChest(c) and not self:chestLock(c) then   -- (a locked chest is priced above)
            self.autoPriced[#self.autoPriced + 1] = { chest = c, cost = c.Cost }
            c.Cost = CALL_PRICE
            hide(chestPickups(c))
        end
    end
end

function World:restoreAutoLootChanges()
    for _, p in ipairs(self.autoHidden or {}) do
        if valid(p) then p.bIsPickupDeactivated = false end
    end
    for _, e in ipairs(self.autoPriced or {}) do
        if valid(e.chest) then e.chest.Cost = e.cost end
    end
    self.autoHidden, self.autoPriced = {}, {}
end

-- After the call: put them back, empty the game's queue, and queue our own auto-loot.
function World:afterAutoLoot()
    self:restoreAutoLootChanges()
    if not self:takingOver() then return end
    local player = self.gamestate.localPlayer()
    if not player then return end
    pcall(function() player.ChestsToAutoLoot:Empty() end)
    local n = 0
    for _, c in ipairs(FindAllOf("CrabChest") or {}) do
        if isRewardChest(c) and not self:chestBlocked(c) and (c.SpawnedPickups:GetArrayNum() == 0 or #chestPickups(c) > 0) then
            local queued = false
            for _, job in ipairs(self.autoQueue) do if job.chest == c then queued = true end end
            if not queued then
                self.autoQueue[#self.autoQueue + 1] = { chest = c, stage = "open" }
                n = n + 1
            end
        end
    end
    local loose = #self:looseItems()
    if loose > 0 then
        local queued = false
        for _, job in ipairs(self.autoQueue) do queued = queued or job.loose end
        -- (its list of items is made anew at every step)
        if not queued then self.autoQueue[#self.autoQueue + 1] = { loose = true, stage = "rest" } end
    end
    if n + loose > 0 then
        self.log(string.format("auto-loot: handling %d chest(s) and %d item(s) on the ground (item rules are on)", n, loose))
    end
end

-- What the inventory has room for: free slots per type and the names you own (they level up).
function World:inventoryRoom()
    local inv = { owned = {}, levels = {}, free = {} }
    local pc = self.gamestate.localController()
    local ps = pc and pc.PlayerState
    if not valid(ps) then return inv end
    local specs = {
        { "WeaponMod", "WeaponMods", "WeaponModDA", "NumWeaponModSlots" },
        { "AbilityMod", "AbilityMods", "AbilityModDA", "NumAbilityModSlots" },
        { "MeleeMod", "MeleeMods", "MeleeModDA", "NumMeleeModSlots" },
        { "Perk", "Perks", "PerkDA", "NumPerkSlots" },
        { "Relic", "Relics", "RelicDA", nil },
    }
    for _, sp in ipairs(specs) do
        local arr = ps[sp[2]]
        local count = #arr
        for i = 1, count do
            local da = arr[i][sp[3]]
            if valid(da) then
                pcall(function()
                    local name = da.Name:ToString()
                    inv.owned[name] = true
                    inv.levels[name] = tonumber(arr[i].InventoryInfo.Level) or 0
                end)
            end
        end
        if sp[4] then inv.free[sp[1]] = (tonumber(ps[sp[4]]) or 0) - count end
        if sp[1] == "Relic" then inv.free.Relic = autoloot.MAX_RELICS - count end
    end
    return inv
end

-- One step of our own auto-loot (from tick): open the chest, then take or salvage one item the
-- way the game would (core/autoloot.lua), among the items the challenges allow.
-- All queued chests are worked on side by side (each waits for its own items to spawn).
function World:runAutoQueue(now)
    local player = self.gamestate.localPlayer()
    local inv = nil   -- one inventory count shared by all chests this tick (same relic in two chests)
    for i = #self.autoQueue, 1, -1 do
        local job = self.autoQueue[i]
        if not (player and (job.loose or valid(job.chest))) then
            job.done = true
        elseif now >= (job.nextAt or 0) then
            inv = inv or self:inventoryRoom()
            self:runAutoJob(job, player, now, inv)
        end
        if job.done then table.remove(self.autoQueue, i) end
    end
end

-- The items a job can still act on (skip: those it already tried).
function World:jobPickups(job, skip)
    if not job.loose then return chestPickups(job.chest, skip) end
    local list = {}
    for _, p in ipairs(job.items) do
        if available(p) and not skip[p:GetAddress()] then list[#list + 1] = p end
    end
    return list
end

function World:runAutoJob(job, player, now, inv)
    if job.stage == "open" then
        -- open the chest; its items finish spawning over the next frames
        job.stage = "pick"
        if job.chest.SpawnedPickups:GetArrayNum() == 0 then
            self.autoLooting = true
            pcall(function() player:ServerInteract(job.chest) end)
            self.autoLooting = false
        end
        job.nextAt = now + 0.6
        return
    end
    job.tried = job.tried or {}
    if job.loose then job.items = self:looseItems() end   -- once per step: searching the world is slow
    local island = self.island()

    -- 1. wait until the chest has finished spawning (Big Chests spawn items over several frames)
    if job.stage == "pick" then
        local n = job.chest.SpawnedPickups:GetArrayNum()
        if n ~= job.lastCount then
            job.lastCount, job.stableSince = n, now
            job.nextAt = now + 0.1
            return
        end
        if n == 0 or now - job.stableSince < 0.4 then
            if n == 0 and now - job.stableSince > 3 then job.done = true end   -- nothing ever spawned
            job.nextAt = now + 0.1
            return
        end
    end

    -- 2. "pick": one item, then a tick to see which leftovers stay (Faulty Chests) or vanish;
    --    "rest": everything still on offer in one go, like the game (own count of free slots)
    -- takes from the last tick that didn't happen: try again (at most 3 times); an item the game
    -- won't let you take doesn't fit, so in the end it's salvaged like the game does with those
    for _, p in ipairs(job.pendingTakes or {}) do
        if valid(p) and not p.bIsPickupDeactivated and (tonumber(p.NumTimesPickedUp) or 0) == 0 then
            local key = p:GetAddress()
            job.retries = job.retries or {}
            job.retries[key] = (job.retries[key] or 0) + 1
            if job.retries[key] <= 3 then
                job.tried[key] = nil
                self.log("auto-loot: a take didn't happen - retrying")
            elseif self.items:verdictFor(p, island) ~= "locked" then
                self.autoLooting = true
                pcall(function() player:ServerSalvage(p) end)
                self.autoLooting = false
                self.log("auto-loot: couldn't take an item - salvaged it instead")
            end
        end
    end
    job.pendingTakes = {}
    inv = inv or self:inventoryRoom()
    local limit = job.stage == "pick" and 1 or 200
    local acted = 0
    while acted < limit do
        local pickups, items = self:jobPickups(job, job.tried), {}
        if self.traceAuto and job.chest then
            self.log(string.format("auto-loot trace: %s, %d candidates of %d", job.stage, #pickups,
                job.chest.SpawnedPickups:GetArrayNum()))
        end
        if #pickups == 0 then break end
        for i, p in ipairs(pickups) do
            local f = self.items:factsFor(p, island) or {}
            items[i] = { name = f.name, category = f.category, rarity = f.rarity }
        end
        local action, idx = autoloot.choose(items, inv, function(i)
            return (self.items:verdictFor(pickups[i], island))
        end)
        if not action then
            if job.stage == "pick" and acted == 0 then self:say("Auto-loot: nothing in this chest you're allowed to take or salvage") end
            break
        end
        local p, item = pickups[idx], items[idx]
        job.tried[p:GetAddress()] = true
        if action == "take" then job.pendingTakes[#job.pendingTakes + 1] = p end
        self.autoLooting = true
        pcall(function()
            if action == "take" then player:ServerInteract(p) else player:ServerSalvage(p) end
        end)
        self.autoLooting = false
        acted = acted + 1
        if action == "take" and item.name then
            -- keep our own count, in case the inventory updates a frame later
            if (not inv.owned[item.name] or item.category == "Relic") and inv.free[item.category] then
                inv.free[item.category] = inv.free[item.category] - 1
            end
            inv.owned[item.name] = true
            inv.levels[item.name] = (inv.levels[item.name] or 0) + 1
        end
        self.log(string.format("auto-loot: %s %s", action == "take" and "took" or "salvaged", tostring(item.name)))
    end
    if job.stage == "pick" and acted > 0 then
        job.stage = "rest"
        job.idleSince = now
        job.nextAt = now + 0.1
        return
    end
    if job.stage == "rest" then
        -- big chests can keep spawning a while: stay on the chest until nothing new for 1.5 s
        if acted > 0 or not job.idleSince then job.idleSince = now end
        if now - job.idleSince < 1.5 then
            job.nextAt = now + 0.25
            return
        end
    end
    job.done = true
end

local function guard(self, label, fn)
    return function(...)
        local ok, err = pcall(fn, self, ...)
        if not ok then self.log(label .. " error: " .. tostring(err)) end
    end
end

function World:install()
    -- the moment you look at something new, fix its prompt (the tick keeps it fixed)
    RegisterHook("/Script/CrabChampions.CrabPlayerC:ServerSetActiveInteractable", function() end, function(_, target)
        pcall(function() self:applyPrompt(target:get()) end)
    end)
    RegisterHook(HOOKS.interact, guard(self, "interact lock", function(s, _, target) s:onInteract(target) end))
    RegisterHook(HOOKS.salvage, guard(self, "salvage lock", function(s, _, pickup) s:onSalvage(pickup) end))
    RegisterHook(HOOKS.drop, guard(self, "drop lock", function(s, _, da) s:onDrop(da) end))
    RegisterHook(HOOKS.slots, guard(self, "slot lock", function(s, _, pickupType, cost) s:onBuySlot(pickupType, cost) end))
    RegisterHook(HOOKS.autoloot, guard(self, "auto-loot pre", function(s) s:beforeAutoLoot() end),
        guard(self, "auto-loot post", function(s) s:afterAutoLoot() end))
end

------------------------------------------------------------------------
-- Per-tick work: rocks and Button-Masher's auto-loot (game thread, from main's tick)
------------------------------------------------------------------------

function World:protectRock(rock)
    local key = rock:GetAddress()
    -- Already protected - unless a new rock took a broken one's memory (its immunity list is the game's again).
    if self.rocks[key] and #rock.ImmuneDamageTypes == ALL_DAMAGE_TYPES + 1 then return end
    local original = {}
    rock.ImmuneDamageTypes:ForEach(function(_, e) original[#original + 1] = e:get() end)
    local arr = rock.ImmuneDamageTypes
    arr:Empty()
    for v = 0, ALL_DAMAGE_TYPES do arr[v + 1] = v end
    self.rocks[key] = { actor = rock, original = original }
end

function World:releaseRocks()
    for key, r in pairs(self.rocks) do
        if valid(r.actor) then
            pcall(function()
                local arr = r.actor.ImmuneDamageTypes
                arr:Empty()
                for i, v in ipairs(r.original) do arr[i] = v end
            end)
        end
        self.rocks[key] = nil
    end
end

------------------------------------------------------------------------
-- The item's prompt: on an item you may not take, the "pick up" part (key, icon, text) is hidden so
-- only "salvage" shows; on a locked item the salvage row is hidden too. Put back if it's allowed again.
------------------------------------------------------------------------
local COLLAPSED = 1   -- ESlateVisibility::Collapsed

-- An item you may not take keeps its prompt, but without the key and saying "Can't pick up (Ninja)";
-- a locked item also loses the salvage row; a chest you may not open says "Can't open (Miser)".
-- Everything is put back if it becomes allowed. Re-applied every tick (the game re-shows the key).

function World:applyPrompt(actor)
    if not valid(actor) then return end
    local facts = self:targetFacts(actor)
    if not facts then return end
    -- the same check that blocks the action (item rules, world locks, start requirements)
    local reason = self:interactBlock(actor)
    local verdict, text = "allowed", nil
    if reason then
        local kind = facts.kind
        if kind == "pickup" and (facts.cost or 0) > 0 then kind = "shop" end
        text = prompttext.text(kind, reason)
        verdict = "blocked"
        if facts.kind == "pickup" then
            -- the salvage row goes too if you can't salvage it either
            local island = self.island()
            local itemVerdict = (not self.itemRules:isEmpty()) and self.items:verdictFor(actor, island) or "allowed"
            local noSalvage = self.worldRules:blocks("salvage") and island ~= "Shop"
            if itemVerdict == "locked" or noSalvage then verdict = "locked" end
        end
    end
    local ui = nil
    pcall(function() ui = actor.InteractUI end)
    if not valid(ui) then return end
    local key = actor:GetAddress()
    local changed = self.promptHidden[key]
    if changed and changed.ui:GetAddress() ~= ui:GetAddress() then   -- the game rebuilt the prompt
        self.promptHidden[key] = nil
        changed = nil
    end
    if verdict == "allowed" then
        if changed then self:restorePrompt(changed) end
        self.promptHidden[key] = nil
        return
    end
    changed = changed or { actor = actor, ui = ui, parts = {}, widgets = {} }
    self.promptHidden[key] = changed
    -- The game keeps rewriting the key and the message text, but leaves hidden boxes hidden: so the key
    -- box and the game's text are hidden and our own label takes the text's place.
    if not changed.widgets.KeyBox then
        pcall(function()
            local box = ui.InteractKeyText:GetParent()
            if valid(box) and box:GetAddress() ~= ui.InteractMessageText:GetParent():GetAddress() then
                changed.widgets.KeyBox = box
            end
        end)
    end
    local parts = { "KeyBox", "InteractMessageText" }
    if verdict == "locked" then parts[#parts + 1] = "SalvageHorizontalBox" end
    for _, name in ipairs(parts) do
        pcall(function()
            local w = changed.widgets[name] or ui[name]
            if valid(w) then
                local vis = w:GetVisibility()
                if vis ~= COLLAPSED then
                    if changed.parts[name] == nil then changed.parts[name] = vis end
                    w:SetVisibility(COLLAPSED)
                end
            end
        end)
    end
    if not (changed.label and valid(changed.label)) then
        pcall(function()
            local msg = ui.InteractMessageText
            local section = msg:GetParent()
            -- A fresh name every time: a removed label lingers until garbage collection, and constructing
            -- a second object with the same name in the same outer can crash the engine.
            self.promptLabels = (self.promptLabels or 0) + 1
            local tb = StaticConstructObject(StaticFindObject("/Script/UMG.TextBlock"), ui.WidgetTree or ui,
                FName("CrabTrialsPrompt" .. self.promptLabels))
            pcall(function() tb:SetFont(msg.Font) end)
            pcall(function() tb:SetColorAndOpacity(msg.ColorAndOpacity) end)
            local slot = section:AddChild(tb)
            pcall(function() slot:SetVerticalAlignment(2) end)   -- centred like the game's text
            changed.label = tb
        end)
    end
    pcall(function()
        if changed.labelText ~= text then
            changed.label:SetText(FText(text))
            changed.labelText = text
        end
    end)
end

function World:restorePrompt(changed)
    for name, vis in pairs(changed.parts) do
        pcall(function() (changed.widgets[name] or changed.ui[name]):SetVisibility(vis) end)
    end
    if changed.label then pcall(function() changed.label:RemoveFromParent() end) end
end

-- Every tick: the item you're looking at, and any prompt we changed (its verdict can change).
function World:refreshPrompts()
    local player = self.gamestate.localPlayer()
    if player then
        pcall(function() self:applyPrompt(player.BestInteractable) end)
        pcall(function() self:applyPrompt(player.ActiveInteractable) end)
    end
    for key, h in pairs(self.promptHidden) do
        if not valid(h.actor) then self.promptHidden[key] = nil
        else pcall(self.applyPrompt, self, h.actor) end
    end
end

-- Death Wish: every portal that should have it (core/blessing.lua) gets the Death Wish blessing.
-- Each portal's own blessing is kept, to be put back if the challenge is switched off.
function World:blessPortals(inLobby)
    local n = 0
    for _, p in ipairs(FindAllOf("CrabPortal") or {}) do
        if valid(p) and blessing.shouldBless(self:portalFacts(p).dest, inLobby) then
            local current = tonumber(p.PortalInfo.Blessing) or 0
            if current ~= blessing.DEATH_WISH then
                local key = p:GetAddress()
                if not self.blessed[key] then self.blessed[key] = { portal = p, original = current } end
                p.PortalInfo.Blessing = blessing.DEATH_WISH
                pcall(function() p:OnRep_PortalInfo() end)
                n = n + 1
            end
        end
    end
    if n > 0 then self.log(string.format("Death Wish blessing put on %d portal(s)", n)) end
end

function World:unblessPortals()
    for key, b in pairs(self.blessed) do
        if valid(b.portal) and tonumber(b.portal.PortalInfo.Blessing) == blessing.DEATH_WISH then
            b.portal.PortalInfo.Blessing = b.original
            pcall(function() b.portal:OnRep_PortalInfo() end)
        end
        self.blessed[key] = nil
    end
end

-- Death Wish takes the blessing's bonus Legendary chest away: once per cleared Death Wish island,
-- the first unopened Legendary chest that shows up within BONUS_WATCH seconds of the clear is
-- locked: it can't be opened, and auto-loot (the game's and ours) skips it. It must NOT be
-- destroyed: the game keeps its own list of the island's reward chests and crashed on a destroyed
-- one; and emptying it didn't work: the game switched its items back on (both seen in game).
local BONUS_WATCH = 15
local BONUS_LOCK = "Death Wish: no bonus Legendary chest"

function World:takeBonusChest(state, now)
    if self.bonusDone then return end
    -- the island's blessing is read while it's fought (it may not be kept once it's cleared)
    if state.matchState ~= "ClearedIsland" then
        local gs = FindFirstOf("CrabGS")
        if valid(gs) then self.islandBlessing = tonumber(gs.Blessing) end
        return
    end
    self.bonusSince = self.bonusSince or now
    if now - self.bonusSince > BONUS_WATCH then
        self.bonusDone = true
        self.log("Death Wish: no Legendary chest to lock on this island")
        return
    end
    if self.islandBlessing ~= blessing.DEATH_WISH or not blessing.givesBonusChest(state.islandType) then
        self.bonusDone = true
        self.log(string.format("Death Wish: no bonus chest on this island (%s, blessing %s)", state.islandType,
            tostring(self.islandBlessing)))
        return
    end
    local chests, names = {}, {}
    for _, c in ipairs(FindAllOf("CrabChest") or {}) do
        if valid(c) and c.SpawnedPickups:GetArrayNum() == 0 then   -- unopened
            chests[#chests + 1] = c
            names[#names + 1] = c:GetClass():GetFName():ToString()
        end
    end
    local i = blessing.bonusChest(names)
    if not i then return end
    self.lockedChests[chests[i]:GetAddress()] = { chest = chests[i], message = BONUS_LOCK }
    self.bonusDone = true
    self.log(string.format("Death Wish: bonus Legendary chest locked (unopened chests here: %s)", table.concat(names, ", ")))
end

function World:chestLock(chest)
    local l = valid(chest) and self.lockedChests[chest:GetAddress()]
    if l and valid(l.chest) then return l.message end
    return nil
end

-- Death Wish: bless the portals as they appear (checked twice a second); put them back when off.
-- Runs in the lobby too (main.lua), for the New Run portal.
function World:tickBlessing(state, now)
    if self.worldRules:wants("deathwish") then
        if now >= self.blessCheckAt then
            self.blessCheckAt = now + 0.5
            local ok, err = pcall(self.blessPortals, self, state.islandType == "Lobby")
            if not ok and not self.blessErrorLogged then
                self.blessErrorLogged = true
                self.log("couldn't bless the portals: " .. tostring(err))
            end
        end
        if state.islandType ~= "Lobby" then
            local ok, err = pcall(self.takeBonusChest, self, state, now)
            if not ok then
                self.bonusDone = true
                self.log("couldn't take the bonus chest away: " .. tostring(err))
            end
        end
    elseif next(self.blessed) or next(self.lockedChests) then
        self.lockedChests = {}
        local ok, err = pcall(self.unblessPortals, self)
        if not ok then self.log("couldn't put the portal blessings back: " .. tostring(err)) self.blessed = {} end
    end
end

-- Map change: the old island's rocks, prompts and chests are gone.
function World:mapChanged()
    self.promptHidden = {}
    self.blessed = {}
    self.bonusDone, self.bonusSince, self.islandBlessing = false, nil, nil
    self.lockedChests = {}
    self.rocks = {}
    self.autoLootSeen = {}
    self.autoQueue = {}
end

function World:tick(state, now)
    local okP, errP = pcall(self.refreshPrompts, self)
    if not okP and not self.promptErrorLogged then
        self.promptErrorLogged = true
        self.log("prompt error: " .. tostring(errP))
    end
    if (self.autoPriced and #self.autoPriced > 0) or (self.autoHidden and #self.autoHidden > 0) then
        self.log("auto-loot: restoring chest changes the post-hook missed")
        self:restoreAutoLootChanges()
    end
    if #self.autoQueue > 0 then
        local ok, err = pcall(self.runAutoQueue, self, now)
        if not ok then
            self.log("auto-loot error: " .. tostring(err))
            self.autoQueue = {}
            self.autoLooting = false
        end
    end
    if self.worldRules:wants("rocks") then
        if now >= self.rockCheckAt then
            self.rockCheckAt = now + 1.0
            local n = 0
            for _, className in ipairs(ROCK_CLASSES) do
                for _, rock in ipairs(FindAllOf(className) or {}) do
                    if valid(rock) then
                        local ok, err = pcall(self.protectRock, self, rock)
                        if ok then n = n + 1 elseif self.rockErrorLogged ~= true then
                            self.rockErrorLogged = true
                            self.log("couldn't protect a rock: " .. tostring(err))
                        end
                    end
                end
            end
            if n > 0 and n ~= self.lastRockCount then self.log(string.format("health rocks unbreakable: %d", n)) end
            self.lastRockCount = n
        end
    elseif next(self.rocks) then
        self:releaseRocks()
        self.lastRockCount = 0
    end

    self:tickBlessing(state, now)

    -- Looter Shooter: once a (non-shop) island is cleared, its reward chests are emptied for nothing
    -- (the game only opens the portals once every reward chest has been looted).
    if self.worldRules:wants("emptychests") and state.matchState == "ClearedIsland" and state.islandType ~= "Shop"
        and now >= (self.emptyChestsAt or 0) then
        self.emptyChestsAt = now + 0.2
        local player = self.gamestate.localPlayer()
        if player then
            local ok, err = pcall(self.emptyRewardChests, self, player)
            if not ok and not self.emptyErrorLogged then
                self.emptyErrorLogged = true
                self.log("couldn't empty the reward chests: " .. tostring(err))
            end
        end
    end

    -- Button-Masher: once a (non-shop) island is cleared, auto-loot every reward chest and every item
    -- of yours on the ground as soon as it's there. After tickBlessing, so Death Wish's bonus chest is already locked.
    if self.worldRules:wants("autoloot") and state.matchState == "ClearedIsland" and state.islandType ~= "Shop" then
        local ok, err = pcall(self.autoLootRewards, self, now)
        if not ok and not self.autoLootErrorLogged then
            self.autoLootErrorLogged = true
            self.log("auto-loot failed: " .. tostring(err))
        end
    end
end

function World:autoLootRewards(now)
    local player = self.gamestate.localPlayer()
    if not player then return end
    local chests = {}
    for _, c in ipairs(FindAllOf("CrabChest") or {}) do
        -- a chest a challenge locks (Looter Shooter, Death Wish's bonus one) isn't looted
        if isRewardChest(c) and not self:chestBlocked(c) then
            chests[#chests + 1] = { key = c:GetAddress(), unopened = c.SpawnedPickups:GetArrayNum() == 0,
                offers = #chestPickups(c) > 0 }
        end
    end
    local things, loose = { table.unpack(chests) }, self:looseItems()
    for _, p in ipairs(loose) do things[#things + 1] = { key = p:GetAddress(), offers = true } end
    if autoloot.due(self.autoLootSeen, things, now) then
        player:ServerAutoLoot()
        self.autoLoots = (self.autoLoots or 0) + 1
        self.log(string.format("auto-loot (Button-Masher): %d chest(s), %d item(s) on the ground", #chests, #loose))
    end
end

return world
