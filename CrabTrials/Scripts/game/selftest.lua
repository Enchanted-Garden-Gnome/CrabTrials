--[[
    In-game self-test (debug_selftest.txt only). Runs a real run and checks that the game hooks
    actually stop the game's actions on real objects. Every result is one log line:
      SELFTEST PASS|FAIL|SKIP <name> - <detail>     and finally   SELFTEST DONE <pass>/<fail>/<skip>

    Lobby: a start requirement blocks New Run; Spin Cycle gives and takes back its shots; then a
    run starts with Aura Rizzler + Lady Luck switched on.
    Island 1: Damage Aura is there; rocks are unbreakable while wanted (and breakable after); every
    enemy is killed to clear the island; then on the reward chest, its items and the portals:
    chest lock, take lock, salvage lock, salvage-only, free take, auto-loot filtering, drop lock,
    portal lock and portal priority with the real loot pools; finally the portal to island 2.

    Steps are a list run from main's tick (game thread): each returns the seconds to wait before
    the next step, or { again = seconds } to run again (with a deadline per step).
--]]
local worldrules = require("core.worldrules")

local Selftest = {}
Selftest.__index = Selftest
local selftest = {}

local DEAL_DAMAGE = "/Script/CrabChampions.CrabPlayerC:ServerDealDamage"
local OWNER = "selftest"

local function valid(o) return o ~= nil and o:IsValid() end

-- opts: { log, gamestate, session, itemRules, worldRules, worldGame, loadout, items }
function selftest.new(opts)
    local self = setmetatable(opts, Selftest)
    -- modes are read here (before the steps are built)
    self.counts = { PASS = 0, FAIL = 0, SKIP = 0 }
    self.i = 1
    self.waitUntil = 0
    self.stepStarted = nil
    self.hitQueue = nil
    self.done = false
    self.data = {}
    self:buildSteps()
    return self
end

function Selftest:result(kind, name, detail)
    self.counts[kind] = self.counts[kind] + 1
    self.log(string.format("SELFTEST %s %s - %s", kind, name, tostring(detail or "")))
end
function Selftest:check(ok, name, detail) self:result(ok and "PASS" or "FAIL", name, detail) end

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

function Selftest:pawn() return self.gamestate.localPlayer() end
function Selftest:ps()
    local pc = self.gamestate.localController()
    local ps = pc and pc.PlayerState
    return valid(ps) and ps or nil
end

function Selftest:inventoryCount()
    local ps = self:ps()
    if not ps then return -1 end
    return #ps.Perks + #ps.WeaponMods + #ps.AbilityMods + #ps.MeleeMods + #ps.Relics
end

function Selftest:crystals()
    local ps = self:ps()
    return ps and tonumber(ps.Crystals) or -1
end

function Selftest:teleportNear(actor)
    local pawn = self:pawn()
    if not (pawn and valid(actor)) then return end
    pcall(function()
        local l = actor:K2_GetActorLocation()
        pawn:K2_TeleportTo({ X = l.X + 150, Y = l.Y, Z = l.Z + 100 }, { Pitch = 0, Yaw = 180, Roll = 0 })
    end)
end

-- Deal damage to any actor through the game's own damage path (same trick as Teflon's kill:
-- an empty ServerDealDamage call whose array our pre-hook fills in).
-- by (optional): who deals it (the player if left out).
function Selftest:hit(target, damage, typeName, by)
    local pawn = self:pawn()
    if not (pawn and valid(target)) then return false end
    self.hitQueue = { target = target, damage = damage, by = by, type = self.gamestate.enumValue("ECrabDamageType", typeName or "Unblockable") }
    local ok, err = pcall(function() pawn:ServerDealDamage({}) end)
    self.hitQueue = nil
    if not ok then self.log("selftest hit failed: " .. tostring(err)) end
    return ok
end

function Selftest:onDealDamage(param)
    local q = self.hitQueue
    if not q then return end
    local value = param:get()
    if value:GetArrayNum() ~= 0 then return end
    local _ = value[1]
    local info = value[1]
    info.DamagedActor = q.target
    info.DamagingC = q.by or self:pawn()
    info.Damage = q.damage
    if q.type then info.CrabDamageType = q.type end
end

function Selftest:install()
    RegisterHook(DEAL_DAMAGE, function(_, arr)
        if self.dmgKeys and self.probePhase then pcall(self.logDealDamage, self, arr) end
        if not self.hitQueue then return end
        local ok, err = pcall(self.onDealDamage, self, arr)
        if not ok then self.log("selftest damage hook error: " .. tostring(err)) end
    end)
    if self.dmgKeys then
        RegisterHook("/Script/CrabChampions.CrabPC:ClientNotifyDamageDealt", function(_, info, hitType)
            if not self.probePhase then return end
            pcall(function()
                local i = info:get()
                self.probeCount = (self.probeCount or 0) + 1
                if self.probeCount > 400 then return end
                local target = i.DamagedActor
                self.log(string.format("probe %s NOTIFY type %s dmg %.1f target %s by %s", self.probePhase,
                    self.gamestate.enumName("ECrabDamageType", i.CrabDamageType), i.Damage,
                    valid(target) and target:GetClass():GetFName():ToString() or "?",
                    valid(i.DamagingC) and i.DamagingC:GetClass():GetFName():ToString() or "?"))
            end)
        end)
    end
end

function Selftest:logDealDamage(arr)
    if self.hitQueue then return end
    local value = arr:get()
    value:ForEach(function(_, e)
        local i = e:get()
        self.probeCount = (self.probeCount or 0) + 1
        if self.probeCount > 400 then return end
        local target = i.DamagedActor
        self.log(string.format("probe %s DEALDAMAGE type %s dmg %.1f target %s", self.probePhase,
            self.gamestate.enumName("ECrabDamageType", i.CrabDamageType), i.Damage,
            valid(target) and target:GetClass():GetFName():ToString() or "?"))
    end)
end

function Selftest:portals()
    local out = {}
    for _, p in ipairs(FindAllOf("CrabPortal") or {}) do
        if valid(p) then out[#out + 1] = p end
    end
    return out
end

function Selftest:availablePickups()
    local out = {}
    for _, p in ipairs(FindAllOf("CrabInteractPickup") or {}) do
        if valid(p) and not p.bIsPickupDeactivated then out[#out + 1] = p end
    end
    return out
end

local function isGone(p) return not valid(p) or p.bIsPickupDeactivated == true end

function Selftest:rocks()
    local out = {}
    for _, cls in ipairs({ "BP_Destructible_HealthRock_C", "BP_Destructible_MaxHealthRock_C" }) do
        for _, r in ipairs(FindAllOf(cls) or {}) do
            if valid(r) then out[#out + 1] = r end
        end
    end
    return out
end

local function rockHealth(r)
    local h = nil
    pcall(function() h = tonumber(r.HC.HealthInfo.CurrentHealth) end)
    return h
end

-- Health rocks are spawned by game mechanics, not placed on islands: spawn one in front of the
-- player the way the game spawns actors (deferred spawn + finish).
function Selftest:spawnRock()
    local ok, err = pcall(function()
        local path = "/Game/Blueprint/Destructible/Rock/BP_Destructible_HealthRock.BP_Destructible_HealthRock_C"
        local cls = StaticFindObject(path)
        if not valid(cls) then
            pcall(LoadAsset, "/Game/Blueprint/Destructible/Rock/BP_Destructible_HealthRock")
            cls = StaticFindObject(path)
        end
        if not valid(cls) then error("rock class not found") end
        local pawn = self:pawn()
        local l = pawn:K2_GetActorLocation()
        local transform = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 },
            Translation = { X = l.X + 400, Y = l.Y, Z = l.Z }, Scale3D = { X = 1, Y = 1, Z = 1 } }
        local statics = StaticFindObject("/Script/Engine.Default__GameplayStatics")
        local actor = statics:BeginDeferredActorSpawnFromClass(pawn, cls, transform, 1, nil)
        if not valid(actor) then error("deferred spawn returned nothing") end
        statics:FinishSpawningActor(actor, transform)
    end)
    self.log("selftest: spawned a health rock: " .. (ok and "ok" or tostring(err)))
end

function Selftest:clearRules()
    self.itemRules:remove(OWNER)
    self.worldRules:remove(OWNER)
end

------------------------------------------------------------------------
-- Steps
------------------------------------------------------------------------

function Selftest:buildSteps()
    local S = {}
    local st = self
    local function step(name, fn, deadline) S[#S + 1] = { name = name, fn = fn, deadline = deadline or 30 } end

    -- Lobby ----------------------------------------------------------------
    step("wait for lobby", function(state)
        if state.islandType ~= "Lobby" then return { again = 1 } end
        return 4
    end, 120)

    -- Auto-loot research (debug_selftest_autoloot.txt): no challenges; on each cleared island,
    -- snapshot everything, let the GAME's own auto-loot run, and log exactly what changed.
    if st.autolootResearch then
        local function inv()
            local ps = st:ps()
            local out = { crystals = tonumber(ps.Crystals) or 0, keys = tonumber(ps.Keys) or 0,
                salvaged = tonumber(ps.NumTimesSalvaged) or 0, items = {},
                slots = string.format("wm %d/%d am %d/%d mm %d/%d perk %d/%d relic %d", #ps.WeaponMods, ps.NumWeaponModSlots,
                    #ps.AbilityMods, ps.NumAbilityModSlots, #ps.MeleeMods, ps.NumMeleeModSlots, #ps.Perks, ps.NumPerkSlots, #ps.Relics) }
            local function add(arr, field)
                for i = 1, #arr do
                    local e = arr[i]
                    local da = e[field]
                    if valid(da) then out.items[da:GetFullName()] = { name = da.Name:ToString(), level = e.InventoryInfo.Level } end
                end
            end
            add(ps.WeaponMods, "WeaponModDA"); add(ps.AbilityMods, "AbilityModDA"); add(ps.MeleeMods, "MeleeModDA")
            add(ps.Perks, "PerkDA"); add(ps.Relics, "RelicDA")
            pcall(function() out.weapon = ps.WeaponDA.Name:ToString() end)
            pcall(function() out.ability = ps.AbilityDA.Name:ToString() end)
            pcall(function() out.melee = ps.MeleeDA.Name:ToString() end)
            return out
        end
        local function describe(p)
            if not valid(p) then return "gone" end
            local info = p.PickupInfo
            local da = info.PickupDA
            local f = st.items:factsFor(p, "Arena") or {}
            return string.format("%s [%s/%s lvl %d salvage %d cost %d misc %d picked %d %s]", tostring(f.name), tostring(f.category),
                tostring(f.rarity), info.InventoryInfo.Level, info.SalvageReward, info.Cost, info.MiscPickupType,
                p.NumTimesPickedUp, p.bIsPickupDeactivated and "OFF" or "on")
        end
        local function chestItems(c)
            local list = {}
            pcall(function() c.SpawnedPickups:ForEach(function(_, e) list[#list + 1] = e:get() end) end)
            return list
        end
        local function diff(a, b)
            local parts = {}
            for k, v in pairs(b.items) do
                local o = a.items[k]
                if not o then parts[#parts + 1] = "NEW " .. v.name .. " lvl " .. v.level
                elseif o.level ~= v.level then parts[#parts + 1] = string.format("LEVEL %s %d->%d", v.name, o.level, v.level) end
            end
            for k, v in pairs(a.items) do if not b.items[k] then parts[#parts + 1] = "LOST " .. v.name end end
            if a.weapon ~= b.weapon then parts[#parts + 1] = "WEAPON " .. tostring(a.weapon) .. "->" .. tostring(b.weapon) end
            if a.ability ~= b.ability then parts[#parts + 1] = "ABILITY " .. tostring(a.ability) .. "->" .. tostring(b.ability) end
            if a.melee ~= b.melee then parts[#parts + 1] = "MELEE " .. tostring(a.melee) .. "->" .. tostring(b.melee) end
            parts[#parts + 1] = string.format("crystals %+d, keys %+d, salvages %+d", b.crystals - a.crystals, b.keys - a.keys, b.salvaged - a.salvaged)
            return table.concat(parts, "; ")
        end
        local function looseSummary()
            local n, names = 0, {}
            for _, p in ipairs(st:availablePickups()) do
                n = n + 1
                if #names < 6 then names[#names + 1] = describe(p) end
            end
            return n .. " loose/available: " .. table.concat(names, " | ")
        end

        step("research: start run", function()
            if st.alTakeover then
                -- a rule that forbids nothing: forces the mod's own auto-loot without restricting it
                st.itemRules:add(OWNER, "Research", function() return nil end)
                st.log("research: TAKEOVER mode - the mod runs auto-loot")
            end
            local newRun
            for _, p in ipairs(st:portals()) do if p:GetFName():ToString():find("NewRun", 1, true) then newRun = p end end
            st:pawn():ServerInteract(newRun)
            st.data.lastIsland = 0
            return 2
        end)
        step("research: island", function(state)
            if state.island <= st.data.lastIsland or not (state.matchState == "StartedIsland" or state.matchState == "ClearedIsland") then
                return { again = 1 }
            end
            st.data.lastIsland = state.island
            st.data.isShop = state.islandType == "Shop"
            st.log(string.format("research: ==== %s island %d ====", state.islandType, state.island))
            if st.alFaulty and not st.data.faultyGiven then
                st.data.faultyGiven = true
                local perks = { { "Faulty Chests", "/Game/Blueprint/Pickup/Perk/Legendary/DA_Perk_FaultyChests" } }
                if st.alBig then perks[2] = { "Big Chests", "/Game/Blueprint/Pickup/Perk/Epic/DA_Perk_BigChests" } end
                for _, pk in ipairs(perks) do
                    pcall(LoadAsset, pk[2])
                    local ok = st.loadout:givePerk(pk[1])
                    local ps = st:ps()
                    for j = 1, #ps.Perks do
                        local da = ps.Perks[j].PerkDA
                        if valid(da) and da.Name:ToString() == pk[1] then ps.Perks[j].InventoryInfo.Level = 50 end
                    end
                    st.log("research: " .. pk[1] .. " given: " .. tostring(ok) .. " at level 50")
                end
                if st.alBig then
                    -- tight slots so things stop fitting part-way through a big chest
                    local ps = st:ps()
                    ps.NumPerkSlots = #ps.Perks + 2
                    ps.NumWeaponModSlots = #ps.WeaponMods + 1
                    ps.NumAbilityModSlots = #ps.AbilityMods + 1
                    ps.NumMeleeModSlots = #ps.MeleeMods + 1
                    st.log("research: slots tight: 2 perk, 1 weapon/ability/melee mod")
                end
            end
            return 2
        end, 90)
        step("research: clear", function(state)
            if state.matchState == "ClearedIsland" or state.islandType == "Shop" then return 3 end
            for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                if valid(e) and not e.bIsEliminated then st:hit(e, 10000000, "Unblockable") end
            end
            if state.islandType == "Demolition" then
                for _, d in ipairs(FindAllOf("CrabDestructible") or {}) do
                    if valid(d) and not d:GetClass():GetFName():ToString():find("HealthRock", 1, true) then st:hit(d, 10000000, "Unblockable") end
                end
            end
            return { again = 0.75 }
        end, 120)
        step("research: before", function(state)
            local chests = {}
            for _, c in ipairs(FindAllOf("CrabChest") or {}) do if valid(c) then chests[#chests + 1] = c end end
            st.data.rChests = chests
            -- every other island: open the first chest by hand first (does auto-loot work on open chests?)
            st.data.openedFirst = (state.island % 2 == 0) and #chests > 0 and not st.alCraft
            if st.data.openedFirst then st:pawn():ServerInteract(chests[1]) end
            return st.data.openedFirst and 2 or 0
        end)
        -- Crafted cases (debug_selftest_alcraft.txt): from island 3, open chest 1 and swap its items
        -- for a known set, with perk and weapon mod slots full (relics always fit).
        local function findDAs(className, rarity, exclude)
            local out = {}
            for _, da in ipairs(FindAllOf(className) or {}) do
                if valid(da) and not da:GetFullName():find("Default__", 1, true)
                    and st.gamestate.enumName("ECrabRarity", da.Rarity) == rarity then
                    local n = da.Name:ToString()
                    if n ~= "Default Name" and not (exclude and exclude[n]) then out[#out + 1] = da end
                end
            end
            return out
        end
        -- third field: what the GAME's own auto-loot did with this set (measured twice each)
        local CASES = {
            { "salvage: rarity or first?", { { "CrabPerkDA", "Common" }, { "CrabPerkDA", "Epic" }, { "CrabPerkDA", "Common" } }, { "salvage", 2 } },
            { "all fit: rarity or first?", { { "CrabRelicDA", "Common" }, { "CrabRelicDA", "Epic" }, { "CrabRelicDA", "Common" } }, { "take", 2 } },
            { "owned common vs new epic relic", { { "OWNED", "" }, { "CrabRelicDA", "Epic" }, { "CrabPerkDA", "Epic" } }, { "take", 2 } },
            { "owned perk vs epic perk (no fit)", { { "CrabPerkDA", "Epic" }, { "OWNED", "" }, { "CrabPerkDA", "Legendary" } }, { "take", 2 } },
            { "salvage: legendary later?", { { "CrabPerkDA", "Common" }, { "CrabWeaponModDA", "Common" }, { "CrabPerkDA", "Legendary" } }, { "salvage", 3 } },
            { "fit beats rarity?", { { "CrabPerkDA", "Epic" }, { "CrabRelicDA", "Common" }, { "CrabPerkDA", "Common" } }, { "take", 2 } },
        }
        -- max-level cases (debug_selftest_almax.txt): MAXED = an owned Common perk set to level 255
        -- (the level is a uint8, so 255 is the ceiling). No expectation: we're finding out.
        -- fields: name, items, expectation (nil = find out), free perk slots, free weapon mod slots
        local MAX_CASES = {
            { "maxed owned item, slots full: does it still fit?", { { "CrabPerkDA", "Common" }, { "MAXED", "" }, { "CrabPerkDA", "Common" } }, { markers = { 255, 0, 0 } }, 0, 0 },
            { "greed perk first, perk slots free", { { "CrabPerkDA", "Greed" }, { "CrabPerkDA", "Common" }, { "CrabPerkDA", "Common" } }, { markers = { 0, 1, 0 } }, 3, 3 },
            { "maxed owned item first, slots free", { { "MAXED", "" }, { "CrabPerkDA", "Common" }, { "CrabPerkDA", "Common" } }, { markers = { 0, 1, 0 } }, 3, 3 },
            { "greed perk is the only thing that fits", { { "CrabWeaponModDA", "Common" }, { "CrabPerkDA", "Greed" }, { "CrabWeaponModDA", "Epic" } }, { markers = { 0, 0, 255 } }, 3, 0 },
            { "maxed owned Common vs Epic that doesn't fit", { { "CrabPerkDA", "Epic" }, { "MAXED", "" }, { "CrabPerkDA", "Common" } }, { markers = { 255, 0, 0 } }, 0, 0 },
        }
        -- Faulty Chests with room for only one more perk (debug_selftest_alfaulty.txt + debug_selftest_alcraft2.txt)
        -- markers = what the GAME did to each item (1 taken, 255 salvaged), measured with Faulty Chests
        local FAULTY_CASES = {
            { "faulty, 1 free perk slot, 3 perks", { { "CrabPerkDA", "Common" }, { "CrabPerkDA", "Epic" }, { "CrabPerkDA", "Common" } },
                { markers = { 255, 1, 255 } }, 1 },
            { "faulty, 0 free perk slots, perk + relic + perk", { { "CrabPerkDA", "Common" }, { "CrabRelicDA", "Common" }, { "CrabPerkDA", "Epic" } },
                { markers = { 255, 1, 255 } }, 0 },
        }
        step("research: craft", function(state)
            if not st.alCraft or st.alBig or state.island < 2 then return 0 end
            local c
            for _, ch in ipairs(st.data.rChests) do
                if not ch:GetClass():GetFName():ToString():find("Secret", 1, true) and ch.NumPickupsToSpawn >= 3 then c = ch break end
            end
            if not c then st.log("research: craft skipped - no 3-item chest") return 0 end
            if c.SpawnedPickups:GetArrayNum() == 0 then st:pawn():ServerInteract(c) return { again = 1.5 } end
            local items = chestItems(c)
            if #items < 3 then st.log("research: craft skipped - chest has " .. #items .. " items") return 0 end
            st.data.craftN = (st.data.craftN or 0) + 1
            local list = (st.alMax and MAX_CASES) or (st.alFaulty and FAULTY_CASES) or CASES
            local case = list[(st.data.craftN - 1) % #list + 1]
            local ps = st:ps()
            local owned, ownedDA = {}, nil
            for i = 1, #ps.Perks do
                local da = ps.Perks[i].PerkDA
                if valid(da) then
                    owned[da.Name:ToString()] = true
                    -- the "owned" cases need an owned COMMON perk (an owned Epic changes the case)
                    if st.gamestate.enumName("ECrabRarity", da.Rarity) == "Common" then ownedDA = ownedDA or da end
                end
            end
            for i = 1, #ps.Relics do local da = ps.Relics[i].RelicDA if valid(da) then owned[da.Name:ToString()] = true end end
            -- owned mods would fit as level-ups and change the case: exclude them from random picks too
            for _, sp in ipairs({ { "WeaponMods", "WeaponModDA" }, { "AbilityMods", "AbilityModDA" }, { "MeleeMods", "MeleeModDA" } }) do
                local arr = ps[sp[1]]
                for i = 1, #arr do local da = arr[i][sp[2]] if valid(da) then owned[da.Name:ToString()] = true end end
            end
            local used = {}
            for k, v in pairs(owned) do used[k] = v end
            for i, spec in ipairs(case[2]) do
                local da
                if spec[1] == "OWNED" or spec[1] == "MAXED" then
                    if not ownedDA and spec[1] == "MAXED" then
                        local commons = findDAs("CrabPerkDA", "Common", used)
                        local pick = commons[math.random(#commons)]
                        ps.NumPerkSlots = #ps.Perks + 1
                        if pick and st.loadout:givePerk(pick.Name:ToString()) then ownedDA = pick end
                    end
                    da = ownedDA
                    if not da then st.log("research: craft skipped - no owned Common perk") return 0 end
                    if spec[1] == "MAXED" then
                        local name = da.Name:ToString()
                        for j = 1, #ps.Perks do
                            local pda = ps.Perks[j].PerkDA
                            if valid(pda) and pda.Name:ToString() == name then
                                ps.Perks[j].InventoryInfo.Level = 255
                                st.log(string.format("research: MAXED %s set to level %d", name, ps.Perks[j].InventoryInfo.Level))
                            end
                        end
                        st.data.maxedName = name
                    end
                else
                    local list = findDAs(spec[1], spec[2], used)
                    da = list[math.random(#list)]
                end
                if da then
                    used[da.Name:ToString()] = true
                    items[i].PickupInfo.PickupDA = da
                end
            end
            local extra = (case[4] == true and 3) or (type(case[4]) == "number" and case[4]) or 0
            local wextra = type(case[5]) == "number" and case[5] or extra
            ps.NumWeaponModSlots = #ps.WeaponMods + wextra
            ps.NumPerkSlots = #ps.Perks + extra
            st.log("research: CRAFTED case '" .. case[1] .. "' (" .. extra .. " free perk slots)")
            st.data.rChests = { c }
            st.data.expect = case[3] and { case = case[1], action = case[3][1], idx = case[3][2], markers = case[3].markers,
                items = items } or nil
            return 0.5
        end, 10)

        -- Experiment (debug_selftest_alexp.txt): does opening a chest spawn its items at once, and
        -- does the game's auto-loot skip chests that cost something?
        step("research: experiment", function(state)
            if not st.alExp then return 0 end
            local closed = {}
            for _, c in ipairs(FindAllOf("CrabChest") or {}) do
                if valid(c) and not c:GetClass():GetFName():ToString():find("Secret", 1, true) and c.SpawnedPickups:GetArrayNum() == 0 then
                    closed[#closed + 1] = c
                end
            end
            if #closed == 0 then st.log("research: EXP no closed chests") return 0 end
            local first = closed[1]
            st:pawn():ServerInteract(first)
            st.log(string.format("research: EXP sync-open %s -> spawned right after the call: %d", first:GetClass():GetFName():ToString(),
                first.SpawnedPickups:GetArrayNum()))
            st.data.expPaid = {}
            for i = 2, #closed do
                local c = closed[i]
                st.data.expPaid[#st.data.expPaid + 1] = { chest = c, cost = c.Cost }
                c.Cost = 99999
            end
            st.data.expCry = st:crystals()
            st:pawn():ServerAutoLoot()
            for _, e in ipairs(st.data.expPaid) do
                st.log(string.format("research: EXP right after auto-loot: paid %s spawned %d", e.chest:GetClass():GetFName():ToString(),
                    e.chest.SpawnedPickups:GetArrayNum()))
            end
            return 2
        end)
        step("research: experiment result", function()
            if not st.alExp or not st.data.expPaid then return 0 end
            for _, e in ipairs(st.data.expPaid) do
                local c = e.chest
                local n = valid(c) and c.SpawnedPickups:GetArrayNum() or -1
                local queued = false
                st:pawn().ChestsToAutoLoot:ForEach(function(_, q) if q:get() == c then queued = true end end)
                st.log(string.format("research: EXP 2s later: paid %s spawned %d, still queued %s, crystals %d -> %d",
                    c:GetClass():GetFName():ToString(), n, tostring(queued), st.data.expCry, st:crystals()))
                c.Cost = e.cost
            end
            st.data.expPaid = nil
            return 0.5
        end)

        step("research: auto-loot", function(state)
            st.data.before = inv()
            local b = st.data.before
            st.log(string.format("research: before - %d chest(s), opened first: %s, weapon %s, %s, crystals %d keys %d",
                #st.data.rChests, tostring(st.data.openedFirst), tostring(b.weapon), b.slots, b.crystals, b.keys))
            for i, c in ipairs(st.data.rChests) do
                local items = chestItems(c)
                local d = {}
                for _, p in ipairs(items) do d[#d + 1] = describe(p) end
                local name = "?"
                pcall(function() name = c.Name:ToString() end)
                st.log(string.format("research: chest %d %s (%s, pool %s, rarity %s, %d to spawn, cost %d): %s", i,
                    c:GetClass():GetFName():ToString(), name, st.gamestate.enumName("ECrabLootPool", c.LootPool),
                    st.gamestate.enumName("ECrabRarity", c.Rarity), c.NumPickupsToSpawn, c.Cost,
                    #d > 0 and table.concat(d, " | ") or "(closed)"))
            end
            st.log("research: " .. looseSummary())
            -- from island 3 on: every inventory slot is full (does auto-loot salvage then?)
            if state.island >= 3 and not st.alCraft and not st.alFaulty then
                local ps = st:ps()
                ps.NumWeaponModSlots = #ps.WeaponMods
                ps.NumAbilityModSlots = #ps.AbilityMods
                ps.NumMeleeModSlots = #ps.MeleeMods
                ps.NumPerkSlots = #ps.Perks
                st.log(string.format("research: SLOTS FULL now: wm %d/%d am %d/%d mm %d/%d perk %d/%d", #ps.WeaponMods, ps.NumWeaponModSlots,
                    #ps.AbilityMods, ps.NumAbilityModSlots, #ps.MeleeMods, ps.NumMeleeModSlots, #ps.Perks, ps.NumPerkSlots))
            end
            for _, c in ipairs(FindAllOf("CrabChest") or {}) do
                if valid(c) then
                    st.log(string.format("research: chest state %s opened=%s spawned=%d toSpawn=%d cost=%d currency=%s",
                        c:GetClass():GetFName():ToString(), tostring(c.bIsChestOpened), c.SpawnedPickups:GetArrayNum(),
                        c.PickupsToSpawn:GetArrayNum(), c.Cost, st.gamestate.enumName("ECrabCurrencyType", c.CurrencyType)))
                end
            end
            for i, c in ipairs(st.data.rChests) do
                local owner = "none"
                pcall(function() owner = valid(c.OwningPS) and "player" or "none" end)
                st.log(string.format("research: chest %d owner %s", i, owner))
            end
            st:pawn():ServerAutoLoot()
            local q = {}
            st:pawn().ChestsToAutoLoot:ForEach(function(_, e)
                local c = e:get()
                q[#q + 1] = valid(c) and c:GetClass():GetFName():ToString() or "?"
            end)
            st.log("research: queued right after the call: " .. (#q > 0 and table.concat(q, ", ") or "nothing"))
            st.data.alT = 0
            return 0.25
        end)
        step("research: watch", function()
            st.data.alT = st.data.alT + 1
            if st.alBig and st.data.alT % 8 == 0 and st.data.alT <= 48 then
                for i, c in ipairs(FindAllOf("CrabChest") or {}) do
                    if valid(c) and c.SpawnedPickups:GetArrayNum() > 0 then
                        local d = {}
                        for _, p in ipairs(chestItems(c)) do
                            d[#d + 1] = valid(p) and string.format("%s:%s%s", (st.items:factsFor(p, "Arena") or {}).name or "?",
                                p.bIsPickupDeactivated and "off" or "on", p.NumTimesPickedUp > 0 and ("/p" .. p.NumTimesPickedUp) or "") or "gone"
                        end
                        st.log(string.format("research: t=%.1f chest %d: %s", st.data.alT * 0.25, i, table.concat(d, ", ")))
                    end
                end
            end
            if st.alBig and st.data.alT < 48 then return { again = 0.25 } end
            local queued = st:pawn().ChestsToAutoLoot:GetArrayNum()
            if st.data.alT == 1 or st.data.alT == 4 or st.data.alT == 12 then
                st.log(string.format("research: t=%.2f queue %d, change so far: %s", st.data.alT * 0.25, queued, diff(st.data.before, inv())))
            end
            if st.data.alT < 12 then return { again = 0.25 } end
            for i, c in ipairs(st.data.rChests) do
                local d = {}
                for _, p in ipairs(chestItems(c)) do d[#d + 1] = describe(p) end
                st.log(string.format("research: after chest %d: %s", i, table.concat(d, " | ")))
            end
            st.log("research: after " .. looseSummary())
            st.log("research: RESULT " .. diff(st.data.before, inv()))
            if st.data.maxedName then
                local ps = st:ps()
                for j = 1, #ps.Perks do
                    local da = ps.Perks[j].PerkDA
                    if valid(da) and da.Name:ToString() == st.data.maxedName then
                        st.log(string.format("research: MAXED %s is now level %d", st.data.maxedName, ps.Perks[j].InventoryInfo.Level))
                    end
                end
                st.data.maxedName = nil
            end
            if st.alBig then
                -- the game's own auto-loot leaves nothing untouched in a Faulty chest: take or salvage all
                local left, total = 0, 0
                for _, c in ipairs(FindAllOf("CrabChest") or {}) do
                    if valid(c) and not c:GetClass():GetFName():ToString():find("Secret", 1, true) then
                        for _, p in ipairs(chestItems(c)) do
                            if valid(p) then
                                total = total + 1
                                if not p.bIsPickupDeactivated and p.NumTimesPickedUp == 0 then left = left + 1 end
                            end
                        end
                    end
                end
                st:check(left == 0, "every item in the Big + Faulty chests was taken or salvaged",
                    string.format("%d of %d left untouched", left, total))
            end
            if st.alTakeover then
                -- items from a chest the GAME's auto-loot opened carry MiscPickupType 2; ours don't
                local native = 0
                for _, c in ipairs(FindAllOf("CrabChest") or {}) do
                    if valid(c) then
                        for _, p in ipairs(chestItems(c)) do
                            if valid(p) and p.PickupInfo.MiscPickupType == 2 then
                                native = native + 1
                                st.log(string.format("research: NATIVE item %s from %s", describe(p), c:GetClass():GetFName():ToString()))
                            end
                        end
                    end
                end
                st:check(native == 0, "the game's own auto-loot never ran (the mod did all of it)",
                    native .. " items from game-opened chests")
            end
            local e = st.data.expect
            if e and e.markers then
                st.data.expect = nil
                local got = {}
                for i, p in ipairs(e.items) do got[i] = valid(p) and p.NumTimesPickedUp or -1 end
                local same = true
                for i, m in ipairs(e.markers) do if got[i] ~= m then same = false end end
                st:check(same, "auto-loot matches the game: " .. e.case,
                    "game " .. table.concat(e.markers, ",") .. " / now " .. table.concat(got, ","))
                e = nil
            end
            if e then
                st.data.expect = nil
                local got, gotIdx = "nothing", nil
                for i, p in ipairs(e.items) do
                    local n = valid(p) and p.NumTimesPickedUp or 0
                    if n == 255 then got, gotIdx = "salvage", i elseif n >= 1 then got, gotIdx = "take", i end
                end
                st:check(got == e.action and gotIdx == e.idx, "auto-loot matches the game: " .. e.case,
                    string.format("game did %s #%d, now %s #%s", e.action, e.idx, got, tostring(gotIdx)))
            end
            return 1
        end, 20)
        step("research: faulty presses", function()
            if not st.alFaulty then return 0 end
            st.data.press = (st.data.press or 0) + 1
            if st.data.press > 1 then
                for i, c in ipairs(st.data.rChests) do
                    local d = {}
                    for _, p in ipairs(chestItems(c)) do d[#d + 1] = describe(p) end
                    st.log(string.format("research: after press %d, chest %d: %s", st.data.press, i, table.concat(d, " | ")))
                end
                st.log(string.format("research: after press %d: %s", st.data.press, diff(st.data.before, inv())))
            end
            if st.data.press >= 4 then st.data.press = 0 return 0.5 end
            st:pawn():ServerAutoLoot()
            return { again = 2 }
        end, 20)

        step("research: next", function(state)
            if state.island >= (st.alMaxIsland or 14) then return { gotoEnd = true } end
            local portals = st:portals()
            if #portals == 0 then
                -- the game wants a reward taken first: salvage one item from each chest
                for _, c in ipairs(FindAllOf("CrabChest") or {}) do
                    if valid(c) then
                        for _, p in ipairs(chestItems(c)) do
                            if valid(p) and not p.bIsPickupDeactivated then st:pawn():ServerSalvage(p) break end
                        end
                    end
                end
                st.data.portalWait = (st.data.portalWait or 0) + 1
                if st.data.portalWait == 6 then st:pawn():ServerAutoLoot() end
                if st.data.portalWait > 20 then st:result("FAIL", "research", "no portals") return { gotoEnd = true } end
                return { again = 1 }
            end
            st.data.portalWait = 0
            local function score(p)
                local dest = st.worldGame:portalFacts(p).dest
                if dest == "Arena" or dest == "Horde" or dest == "Elite" or dest == "Shop" then return 2 end
                if dest == "Parkour" or dest == "Demolition" then return 0 end
                return 1
            end
            local pick = portals[1]
            for _, p in ipairs(portals) do if score(p) > score(pick) then pick = p end end
            st:pawn():ServerInteract(pick)
            return { jump = "research: island" }
        end, 40)
    end

    -- Asset lookup (debug_selftest_assets.txt): an item that doesn't exist makes the loader try every
    -- path it guesses from the name (LoadAsset on files that aren't there) - nothing found, no crash.
    if st.assetsTest then
        step("look up items that don't exist", function()
            local t0 = os.clock()
            local perk = st.loadout:findPerkDA("Crab Trials Missing Perk")
            local mod = st.loadout:findWeaponModDA("Crab Trials Missing Shot")
            local relic = st.loadout:findRelicDA("Crab Trials Missing Relic")
            st:check(perk == nil and mod == nil and relic == nil, "made-up items aren't found",
                string.format("%.2f s for 12 guessed paths", os.clock() - t0))
            return 3
        end)
        step("find real non-Greed relics by name", function()
            for _, name in ipairs({ "Ring Of Gravity", "Ring Of Power" }) do
                local wasLoaded = false
                for _, da in ipairs(FindAllOf("CrabRelicDA") or {}) do
                    if valid(da) and not da:GetFullName():find("Default__", 1, true) then
                        local ok, n = pcall(function() return da.Name:ToString() end)
                        if ok and n == name then wasLoaded = true end
                    end
                end
                local da = st.loadout:findRelicDA(name)
                local class = "?"
                if valid(da) then pcall(function() class = da:GetClass():GetFName():ToString() end) end
                st:check(valid(da) and class == "CrabRelicDA", name .. " is found as a relic",
                    string.format("%s, class %s", wasLoaded and "was already loaded" or "had to be loaded", class))
            end
            return 1
        end)
        step("still running", function()
            st:check(st:pawn() ~= nil, "the game is still fine afterwards", "")
            return { gotoEnd = true }
        end)
    end

    -- Randomizer (debug_selftest_random.txt): items given in the lobby and every totem locked by a
    -- test rule; islands 1 and 2 each start with one roll (the items change, the player isn't hurt).
    if st.randomTest then
        local function inv()
            local ps = st:ps()
            local out = {}
            local function add(arr, field)
                for i = 1, #arr do
                    local ok, n = pcall(function() return arr[i][field].Name:ToString() end)
                    out[#out + 1] = ok and n or "?"
                end
            end
            add(ps.WeaponMods, "WeaponModDA"); add(ps.Perks, "PerkDA"); add(ps.Relics, "RelicDA")
            table.sort(out)
            return table.concat(out, ", ")
        end
        local function health()
            local h
            pcall(function() h = tonumber(st:pawn().HC.HealthInfo.CurrentHealth) end)
            return h
        end
        local function rolls() return st.data.rolls or 0 end
        local function clear(state)
            if state.matchState == "ClearedIsland" then return true end
            for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                if valid(e) and not e.bIsEliminated then st:hit(e, 10000000, "Unblockable") end
            end
            return false
        end
        local function newRun()
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then st:pawn():ServerInteract(p) end
            end
        end
        step("random: lobby", function()
            local r = st.session.services.randomizer
            local orig = r.trigger
            r.trigger = function(...)
                local before = health()
                local ok = orig(...)
                if ok then
                    st.data.rolls = rolls() + 1
                    st.data.hurt = (st.data.hurt or 0) + math.max(0, (before or 0) - (health() or 0))
                    st.log(string.format("random test: roll %d, health %s -> %s", rolls(), tostring(before), tostring(health())))
                end
                return ok
            end
            for _, n in ipairs({ "Spiral Shot", "Bubble Shot" }) do st.loadout:giveWeaponMod(n) end
            st.loadout:givePerk("Damage Aura")
            st.loadout:giveRelic("Ring Of Luck")
            st.data.lobbyInv = inv()
            st.log("random test: lobby items " .. st.data.lobbyInv)
            st:check(st.session:setOn("randomizer", true), "Randomizer switches on", "")
            st:check(not st.session:setOn("looter_shooter", true), "Looter Shooter can't be combined with it", "")
            st.worldRules:add(OWNER, worldrules.lockKinds("Selftest: totems locked", { totem = true }))
            newRun()
            return 2
        end)
        step("random: island 1", function(state)
            if not (state.island == 1 and state.matchState == "StartedIsland") then return { again = 0.25 } end
            return 2
        end, 90)
        step("random: island 1 rolled", function(state)
            local now = inv()
            st:check(rolls() == 1, "island 1 starts with one roll, through the totem lock", "rolls " .. rolls())
            st:check(now ~= st.data.lobbyInv, "the items were randomized", st.data.lobbyInv .. " -> " .. now)
            st:check(st.data.hurt == 0, "the player isn't hurt by the roll", "health lost " .. tostring(st.data.hurt))
            st.data.island1Inv = now
            return 1
        end)
        step("random: clear island 1", function(state)
            if not clear(state) then return { again = 1 } end
            st.data.cleared = 0
            return 0
        end, 60)
        step("random: island 1 cleared", function()
            st.data.cleared = st.data.cleared + 1
            if st.data.cleared < 4 then return { again = 1 } end
            st:check(rolls() == 1, "no roll again while island 1 lasts", "rolls " .. rolls())
            return 0
        end)
        step("random: portal", function(state)
            if state.matchState == "PortalCountdown" or state.island >= 2 then return 1 end
            -- portals only come once every reward chest has been looted
            if #st:portals() == 0 then st:pawn():ServerAutoLoot() return { again = 3 } end
            for _, p in ipairs(st:portals()) do
                if not p:GetFName():ToString():find("NewRun", 1, true) then
                    st:teleportNear(p)
                    st:pawn():ServerInteract(p)
                    break
                end
            end
            return { again = 2 }
        end, 40)
        step("random: island 2", function(state)
            if not (state.island == 2 and (state.matchState == "StartedIsland" or state.matchState == "ClearedIsland")) then
                return { again = 0.5 }
            end
            return 3
        end, 90)
        step("random: island 2 rolled", function()
            local now = inv()
            st:check(rolls() == 2, "island 2 starts with a roll too", "rolls " .. rolls())
            st.log("random test: island 2 items " .. now)
            st.worldRules:remove(OWNER)
            return { gotoEnd = true }
        end)
    end

    -- Looter Shooter (debug_selftest_looter.txt): switching on gives its three perks, and the new
    -- run's reward chest won't open.
    if st.looterTest then
        local function clear(state)
            if state.matchState == "ClearedIsland" then return true end
            for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                if valid(e) and not e.bIsEliminated then st:hit(e, 10000000, "Unblockable") end
            end
            return false
        end
        step("looter: watch the mod's own chest opening", function()
            local wg = st.worldGame
            local orig = wg.useAsMod
            wg.useAsMod = function(this, player, target)
                local before = st:crystals()
                orig(this, player, target)
                st.data.opens = (st.data.opens or 0) + 1
                st.data.openGain = (st.data.openGain or 0) + (st:crystals() - before)
            end
            return 0
        end)
        step("looter: switch on", function()
            local before = {}
            for _, p in ipairs(st.loadout:perks()) do before[p.name] = true end
            st:check(st.session:setOn("looter_shooter", true), "Looter Shooter switches on", "")
            local got = {}
            for _, p in ipairs(st.loadout:perks()) do if not before[p.name] then got[#got + 1] = p.name end end
            table.sort(got)
            st:check(table.concat(got, ", ") == "Bounty Hunter, Driller, Rare Treasure", "it gives its three perks",
                table.concat(got, ", "))
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then st:pawn():ServerInteract(p) end
            end
            return 2
        end)
        step("looter: island 1", function(state)
            if not (state.island == 1 and state.matchState == "StartedIsland") then return { again = 1 } end
            return 2
        end, 90)
        step("looter: clear", function(state)
            if not clear(state) then return { again = 1 } end
            local ps = st:ps()
            st.data.cry, st.data.salv, st.data.inv = st:crystals(), ps.NumTimesSalvaged, st:inventoryCount()
            return 0.5
        end, 60)
        step("looter: a reward chest won't open for you", function()
            local chest
            for _, c in ipairs(FindAllOf("CrabChest") or {}) do if valid(c) then chest = c break end end
            if not chest then st:result("SKIP", "a reward chest won't open for you", "no chest on island 1") return 0 end
            local why = st.worldGame:interactBlock(chest)
            st:check(why == "Looter Shooter: chests are locked", "a reward chest won't open for you", tostring(why))
            st.data.t = 0
            return 1
        end)
        step("looter: the portals come anyway", function()
            st.data.t = st.data.t + 1
            if #st:portals() == 0 and st.data.t < 15 then return { again = 1 } end
            local live = 0
            for _, c in ipairs(FindAllOf("CrabChest") or {}) do
                pcall(function() c.SpawnedPickups:ForEach(function(_, e)
                    local p = e:get()
                    if valid(p) and not p.bIsPickupDeactivated then live = live + 1 end
                end) end)
            end
            st:check(#st:portals() > 0, "the reward chests are emptied and the portals open", #st:portals() .. " portals after " .. st.data.t .. " s")
            st:check(live == 0, "nothing is left lying in the chests", live .. " left")
            st:check((st.data.openGain or 0) == 0 and st.data.opens and st.data.opens > 0 and st:inventoryCount() == st.data.inv,
                "you get nothing from them", string.format("%s chest(s) opened by the mod, crystals gained by that %s, items %d -> %d",
                    tostring(st.data.opens), tostring(st.data.openGain), st.data.inv, st:inventoryCount()))
            -- try to take one of the emptied items yourself
            for _, c in ipairs(FindAllOf("CrabChest") or {}) do
                local done = false
                pcall(function() c.SpawnedPickups:ForEach(function(_, e)
                    local p = e:get()
                    if not done and valid(p) then
                        done = true
                        st.data.gone = p
                    end
                end) end)
                if st.data.gone then break end
            end
            if st.data.gone then
                st:teleportNear(st.data.gone)
                st.data.inv = st:inventoryCount()
                st.data.cry = st:crystals()
                st:pawn():ServerInteract(st.data.gone)
                st:pawn():ServerSalvage(st.data.gone)
            end
            return 1.5
        end, 30)
        step("looter: an emptied item can't be taken or salvaged", function()
            if not st.data.gone then st:result("SKIP", "an emptied item can't be taken or salvaged", "no item") return 0 end
            st:check(st:inventoryCount() == st.data.inv and st:crystals() == st.data.cry, "an emptied item can't be taken or salvaged",
                string.format("items %d -> %d, crystals %d -> %d", st.data.inv, st:inventoryCount(), st.data.cry, st:crystals()))
            return 0.5
        end)
        step("looter: on to island 2", function(state)
            if state.island >= 2 then
                st:check(true, "the run goes on to island 2", "")
                st.session:setOn("looter_shooter", false)
                return { gotoEnd = true }
            end
            if state.matchState ~= "PortalCountdown" then
                for _, p in ipairs(st:portals()) do st:teleportNear(p) st:pawn():ServerInteract(p) break end
            end
            return { again = 2 }
        end, 60)
    end

    -- Gallery (debug_selftest_gallery.txt): screenshots for the mod page. Logs "GALLERY SHOT <name>"
    -- at each moment worth a picture; an outside script takes it. BFF Tony, Teflon and Rebind Hell
    -- are switched on (the Teflon bar and the shuffled keys are on screen), island 1 is cleared and
    -- the camera looks at an item in a reward chest: "CAN'T PICK UP (BFF TONY)".
    if st.galleryTest then
        local function lookAt(p, dist, pitch)
            local l = p:K2_GetActorLocation()
            st:pawn():K2_TeleportTo({ X = l.X - (dist or 250), Y = l.Y, Z = l.Z + 60 }, { Pitch = 0, Yaw = 0, Roll = 0 })
            pcall(function() st.gamestate.localController():SetControlRotation({ Pitch = pitch or -25, Yaw = 0, Roll = 0 }) end)
        end
        step("gallery: switch on", function()
            for _, id in ipairs({ "bff_tony", "teflon", "rebind_hell" }) do
                st:check(st.session:setOn(id, true), id .. " switches on", "")
            end
            return 1
        end)
        step("gallery: start", function()
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then st:pawn():ServerInteract(p) end
            end
            return 2
        end)
        step("gallery: island 1", function(state)
            if not (state.island == 1 and state.matchState == "StartedIsland") then return { again = 1 } end
            return 4
        end, 90)
        step("gallery: island shot", function()
            st.log("GALLERY SHOT island")
            return 4
        end)
        step("gallery: clear", function(state)
            if state.matchState == "ClearedIsland" then return 3 end
            for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                if valid(e) and not e.bIsEliminated then st:hit(e, 10000000, "Unblockable") end
            end
            return { again = 0.75 }
        end, 120)
        step("gallery: open chest", function()
            for _, c in ipairs(FindAllOf("CrabChest") or {}) do
                if valid(c) and not c:GetClass():GetFName():ToString():find("Secret", 1, true) then st.data.chest = c break end
            end
            if not st.data.chest then st:result("SKIP", "gallery", "no chest") return { gotoEnd = true } end
            st:teleportNear(st.data.chest)
            st:pawn():ServerInteract(st.data.chest)
            return 2.5
        end)
        step("gallery: look at an item", function()
            st.data.chest.SpawnedPickups:ForEach(function(_, e) local p = e:get() if not st.data.item and valid(p) then st.data.item = p end end)
            if not st.data.item then st:result("SKIP", "gallery", "no item") return { gotoEnd = true } end
            lookAt(st.data.item)
            return 2
        end)
        step("gallery: item shot", function()
            lookAt(st.data.item)
            st.log("GALLERY SHOT item")
            return 4
        end)
        step("gallery: done", function()
            for _, id in ipairs({ "bff_tony", "teflon", "rebind_hell" }) do st.session:setOn(id, false) end
            return { gotoEnd = true }
        end)
    end

    -- 1.4.0 checks (debug_selftest_polish.txt): in the lobby, a setting changed through the menu is
    -- applied and saved, and nobody else is in the game; then a run with Iridia's Hell, whose locked
    -- reward chests are emptied so the portals open.
    if st.polishTest then
        step("polish: settings", function()
            local menu, config = st.menu, require("config")
            local settingsMod = require("core.settings")
            local i
            for n, opt in ipairs(settingsMod.OPTIONS) do if opt.key == "unstuckKey" then i = n end end
            local before = config.Grounded.UnstuckKey
            menu:changeSetting(i, 1)
            local after = config.Grounded.UnstuckKey
            st:check(after ~= before, "the Settings tab changes Grounded's unstuck key", before .. " -> " .. tostring(after))
            local saved = require("core.store").new(st.dataDir):load("settings") or {}
            st:check(saved.unstuckKey == after, "and saves it", "saved: " .. tostring(saved.unstuckKey))
            local grounded
            for _, c in ipairs(st.challenges or {}) do if c.id == "grounded" then grounded = c end end
            st:check(grounded and grounded.describe():find("Press " .. after, 1, true) ~= nil,
                "Grounded's description names the new key", grounded and grounded.describe() or "no Grounded")
            menu:changeSetting(i, -1)
            saved = require("core.store").new(st.dataDir):load("settings") or {}
            st:check(config.Grounded.UnstuckKey == before and saved.unstuckKey == nil, "and back to the default, nothing saved",
                tostring(config.Grounded.UnstuckKey))
            st:check(st.gamestate.playerCount() == 1, "one player in the game", tostring(st.gamestate.playerCount()))
            menu:setOpen(true)
            menu:refresh()
            st:check(menu.vm and menu.vm.warnText == nil, "so no multiplayer warning", tostring(menu.vm and menu.vm.warnText))
            menu:setOpen(false)
            st:check(st.dataDir:find("CrabChampions/Saved/CrabTrials/", 1, true) ~= nil, "records are in the save folder", st.dataDir)
            return 1
        end)
        step("polish: Iridia's Hell on", function()
            st:check(st.session:setOn("iridias_hell", true), "Iridia's Hell switches on", "")
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then st:pawn():ServerInteract(p) end
            end
            return 2
        end)
        step("polish: island 1", function(state)
            if not (state.island == 1 and state.matchState == "StartedIsland") then return { again = 1 } end
            st.data.inv = st:inventoryCount()
            st.log("selftest: polish island 1 is " .. state.islandType)
            return 2
        end, 90)
        step("polish: clear island 1", function(state)
            if state.matchState == "ClearedIsland" then st.data.t = 0 return 0 end
            for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                if valid(e) and not e.bIsEliminated then st:hit(e, 10000000, "Unblockable") end
            end
            return { again = 0.75 }
        end, 120)
        step("polish: portals", function()
            local d = st.data
            d.t = d.t + 0.5
            if #st:portals() == 0 and d.t < 20 then return { again = 0.5 } end
            st:check(#st:portals() > 0, "Iridia's Hell: the portals open after the clear", string.format("after %.1f s", d.t))
            st:check(st:inventoryCount() == d.inv, "and nothing was taken", string.format("items %d -> %d", d.inv, st:inventoryCount()))
            st.session:setOn("iridias_hell", false)
            return { gotoEnd = true }
        end, 40)
    end

    -- The saved run (debug_selftest_continue.txt). Needs a run the lobby offers to continue. Continues
    -- it with different saved runs: none, a won one that fits (twice, with the lobby in between) and
    -- one of another run; then watches a replay (recorded by the Crab Replay mod), which must not count
    -- as a run. Every state change on the way is logged.
    if st.continueTest then
        local store = require("core.store").new(st.dataDir)
        local ID = "no_melee"
        local function seen(state)
            local text = string.format("%s / %s / island %d / %s", state.islandType, state.matchState, state.island, state.difficulty)
            if text ~= st.data.seen then st.data.seen = text st.log("selftest: state " .. text) end
        end
        local function toLobby(label)
            step("continue: to the lobby " .. label, function()
                StaticFindObject("/Script/Engine.Default__GameplayStatics"):OpenLevel(st:pawn(), FName(st.data.lobbyMap), true, "")
                return 3
            end)
            step("continue: in the lobby " .. label, function(state)
                seen(state)
                if state.islandType ~= "Lobby" or not state.mapLoad or #st:portals() == 0 then return { again = 0.25 } end
                return 3
            end, 60)
        end
        -- prepare() sets up the saved run; check(state) looks at the session once the island is up
        local function continue(label, prepare, check)
            step("continue: portal " .. label, function()
                prepare()
                for _, p in ipairs(st:portals()) do
                    if p:GetFName():ToString():find("ContinueRun", 1, true) then st:pawn():ServerInteract(p) return 0 end
                end
                st:result("FAIL", label, "no Continue Run portal")
                return { gotoEnd = true }
            end)
            step("continue: island " .. label, function(state)
                seen(state)
                if state.islandType == "Lobby" or state.island < 2 or state.matchState ~= "StartedIsland" then return { again = 0.25 } end
                st.data.island, st.data.difficulty = state.island, state.difficulty
                return 2
            end, 60)
            step("continue: check " .. label, function(state) check(state) return 1 end)
        end
        local function won()
            return { difficulty = st.data.difficulty, ids = { ID }, victory = true, credited = { [ID] = true }, fullFlex = false,
                island = st.data.island }
        end
        local function ids() return table.concat(st.session:onIds(), ", ") end

        step("continue: start", function()
            st.data.lobbyMap = StaticFindObject("/Script/Engine.Default__GameplayStatics"):GetCurrentLevelName(st:pawn(), true):ToString()
            local f = io.open(st.dataDir .. require("core.datadir").MARKER, "rb")
            st:check(f ~= nil, "the save folder is marked as moved", st.dataDir)
            if f then f:close() end
            st:check(store:load("run") == nil, "no old run was copied into it", "")
            return 0
        end)
        continue("with no saved run", function() end, function()
            st:check(ids() == "", "no saved run: no challenges", ids())
        end)
        toLobby("1")
        local wins
        continue("a won run", function() store:save("run", won()) wins = st.session.records:stats(ID, st.data.difficulty).wins end, function()
            st:check(ids() == ID and st.session:runInfo().restored, "a won run keeps its challenge", ids())
        end)
        step("continue: clear the island", function(state)
            if state.matchState == "ClearedIsland" then return 1 end
            for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                if valid(e) and not e.bIsEliminated then st:hit(e, 1000000000, "Unblockable") end
            end
            return { again = 0.75 }
        end, 120)
        step("continue: not credited twice", function()
            st:check(st.session.records:stats(ID, st.data.difficulty).wins == wins, "clearing it doesn't credit the win again",
                wins .. " win(s)")
            return 0
        end)
        toLobby("2")
        continue("the won run again", function()
            local saved = store:load("run")
            st:check(saved and saved.victory == true and saved.ids[1] == ID and saved.island == st.data.island,
                "the won run is still saved in the lobby", saved and "island " .. tostring(saved.island) or "gone")
        end, function() st:check(ids() == ID, "and can be continued again", ids()) end)
        toLobby("3")
        continue("another run", function()
            local other = won()
            other.victory, other.credited, other.island = false, {}, 1
            store:save("run", other)
        end, function()
            st:check(ids() == "", "a saved run on island 1 isn't put on this one", ids())
            st:check(not st.session.services.damage:isBlocked("melee"), "and its effect is off", "")
        end)
        toLobby("4")
        step("continue: watch a replay", function()
            store:save("run", won())
            local list = io.open(st.dataDir:gsub("CrabTrials/$", "Demos/crabreplay_runs.txt"), "rb")
            local name
            for n in (list and list:read("a") or ""):gmatch("crabreplay_%d+_%d+_%d+") do name = n end
            if list then list:close() end
            if not name then st:result("SKIP", "replay", "no recording to play") return { gotoEnd = true } end
            st.log("selftest: playing " .. name)
            local pc = st.gamestate.localController()
            StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"):ExecuteConsoleCommand(pc, "demoplay " .. name, pc)
            st.data.replayPolls, st.data.runs = 0, 0
            return 0
        end)
        step("continue: replay", function(state)
            seen(state)
            if state.islandType == "None" then st.data.replayPolls = st.data.replayPolls + 1 end
            if st.session:phase() == "run" then st.data.runs = st.data.runs + 1 end
            if st.data.replayPolls < 32 and st.data.runs == 0 then return { again = 0.25 } end
            local saved = store:load("run")
            st:check(st.data.runs == 0, "watching a replay starts no run", st.data.replayPolls .. " polls in the replay")
            st:check(saved and saved.ids[1] == ID and saved.island == st.data.island, "and leaves the saved run alone", "")
            return { gotoEnd = true }
        end, 40)
    end

    -- No Melee and immortal snails (debug_selftest_snail.txt): on island 1 every enemy is given a shield
    -- and an immortal snail joins them. Melee must come back, and go again when one loses its shield.
    if st.snailTest then
        local SNAIL = "/Game/Blueprint/Enemy/Slug/ImmortalSnail/BP_Enemy_ImmortalSnail"
        local function buff(name) return st.gamestate.enumValue("ECrabEnemyBuff", name) end
        -- { enemies }, snails (living ones)
        local function living()
            local list, snails = {}, 0
            for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                if valid(e) and not e.bIsEliminated then
                    local name = e:GetClass():GetFName():ToString()
                    if name:find("ImmortalSnail", 1, true) then snails = snails + 1
                    elseif not name:find("TargetDummy", 1, true) then list[#list + 1] = e end
                end
            end
            return list, snails
        end
        local function meleeOff() return st.session.services.damage:isBlocked("melee") end
        step("snail: start", function()
            st:check(st.session:setOn("no_melee", true), "No Melee switches on", "")
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then st:pawn():ServerInteract(p) end
            end
            return 1
        end)
        step("snail: spawn one", function(state)
            if state.island ~= 1 or state.matchState ~= "StartedIsland" or #living() == 0 then return { again = 0.25 } end
            st:check(meleeOff(), "melee is off with unshielded enemies around", #living() .. " enemies")
            local class = StaticFindObject(SNAIL .. ".BP_Enemy_ImmortalSnail_C")
            if not valid(class) then
                LoadAsset(SNAIL)
                class = StaticFindObject(SNAIL .. ".BP_Enemy_ImmortalSnail_C")
            end
            local pawn = st:pawn()
            local l = pawn:K2_GetActorLocation()
            local transform = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 },
                Translation = { X = l.X + 1500, Y = l.Y, Z = l.Z + 300 }, Scale3D = { X = 1, Y = 1, Z = 1 } }
            local statics = StaticFindObject("/Script/Engine.Default__GameplayStatics")
            statics:FinishSpawningActor(statics:BeginDeferredActorSpawnFromClass(pawn, class, transform, 1, nil), transform)
            return 1
        end, 60)
        step("snail: everything shielded", function()
            local list, snails = living()
            for _, e in ipairs(list) do e.EnemyBuff = buff("Shielded") end   -- (again and again: new ones arrive)
            if meleeOff() then return { again = 0.25 } end
            st:check(#list > 0 and snails > 0, "only shielded enemies and a snail: melee is allowed",
                #list .. " shielded, " .. snails .. " snail(s)")
            list[1].EnemyBuff = buff("None")
            return 2
        end, 20)
        step("snail: one unshielded", function()
            local list, snails = living()
            st:check(meleeOff(), "one enemy without a shield: melee is off again", #list .. " enemies, " .. snails .. " snail(s)")
            return { gotoEnd = true }
        end)
    end

    -- Teflon and armor (debug_selftest_armor.txt): real hits on island 1, with and without plates.
    if st.armorTest then
        local LIMIT = require("config").Teflon.DamageLimit
        local list, lost = {}, 0
        local function near(a, b) return math.abs(a - b) <= 1 end   -- (the counter is in whole numbers)
        step("armor: start", function()
            st:check(st.session:setOn("teflon", true), "Teflon switches on", "")
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then st:pawn():ServerInteract(p) end
            end
            return 1
        end)
        step("armor: island 1", function(state)
            if state.island ~= 1 or state.matchState ~= "StartedIsland" or #(FindAllOf("CrabEnemyC") or {}) == 0 then
                return { again = 0.25 }
            end
            st.player:onHit(OWNER, function(taken, armor) list[#list + 1] = { taken = taken, armor = armor } end)
            return 0
        end, 60)
        -- plates to put on first, damage of the hit (the game scales it by difficulty), does armor take it:
        -- chip the first plate, break it, break the second, hit health, chip a new plate
        for _, case in ipairs({ { 2, 40, true }, { nil, 500, true }, { nil, 500, true }, { nil, 50, false }, { 1, 30, true } }) do
            local plates, damage, armor = table.unpack(case)
            step("armor: hit for " .. damage, function()
                -- the enemies stand still, so only the test's own hits land
                local enemy
                for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                    if valid(e) then e.CustomTimeDilation = 0.0001 enemy = e end
                end
                local pawn = st:pawn()
                pawn.bIsInvulnerable = false
                local h = pawn.HC.HealthInfo
                if plates then h.CurrentArmorPlates, h.CurrentArmorPlateHealth = plates, 100 end
                local before, health, plate, count = st.player:damageTaken(), h.CurrentHealth, h.CurrentArmorPlateHealth,
                    h.CurrentArmorPlates
                local n = #list
                st:hit(pawn, damage, "Radial", enemy)
                local heard = list[n + 1] or {}
                h = pawn.HC.HealthInfo
                local broke = h.CurrentArmorPlates < count
                local offPlate = armor and plate - (broke and 0 or h.CurrentArmorPlateHealth) or 0
                local offHealth = health - h.CurrentHealth
                lost = lost + offHealth
                st:check(#list == n + 1 and heard.armor == armor and (offHealth == 0) == armor
                    and near(heard.taken - before, offPlate + offHealth), "hit for " .. damage,
                    string.format("%d heard, armor %s, counter %s -> %s, health %.0f -> %.0f, plates %d (%.0f)", #list - n,
                        tostring(heard.armor), before, tostring(heard.taken), health, h.CurrentHealth, h.CurrentArmorPlates,
                        h.CurrentArmorPlateHealth))
                return 0.6
            end)
            step("armor: the bar", function()
                local bar = st.damageMeter.state or {}
                st:check(bar.left and near(bar.left, LIMIT - lost) and bar.limit == LIMIT, "the bar after it",
                    tostring(bar.left) .. " / " .. tostring(bar.limit))
                return 0
            end)
        end
        step("armor: end", function() st.player:offHit(OWNER) return { gotoEnd = true } end)
    end

    -- Keys (debug_selftest_keys.txt): under Iridia's Hell, which locks everything, a spawned key chest
    -- must be opened for you and its key must be yours to take. (The key counts: back up your saves.)
    if st.keysTest then
        local CHEST = "/Game/Blueprint/Chest/BP_Chest_Key"
        local chest, key, had
        step("keys: start", function()
            st:check(st.session:setOn("iridias_hell", true), "Iridia's Hell switches on", "")
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then st:pawn():ServerInteract(p) end
            end
            return 1
        end)
        step("keys: spawn a key chest", function(state)
            if state.island ~= 1 or state.matchState ~= "StartedIsland" then return { again = 0.5 } end
            local class = StaticFindObject(CHEST .. ".BP_Chest_Key_C")
            if not valid(class) then
                LoadAsset(CHEST)
                class = StaticFindObject(CHEST .. ".BP_Chest_Key_C")
            end
            local pawn = st:pawn()
            local l = pawn:K2_GetActorLocation()
            local transform = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 },
                Translation = { X = l.X + 300, Y = l.Y, Z = l.Z }, Scale3D = { X = 1, Y = 1, Z = 1 } }
            local statics = StaticFindObject("/Script/Engine.Default__GameplayStatics")
            chest = statics:BeginDeferredActorSpawnFromClass(pawn, class, transform, 1, nil)
            pcall(function() chest.ChestInfo.OwningPS = st:ps() end)
            statics:FinishSpawningActor(chest, transform)
            had = tonumber(st:ps().Keys) or 0
            local facts = st.worldGame:targetFacts(chest)
            st:check(facts.lootPool == "KeyChest", "the chest reads as a key chest", tostring(facts.lootPool))
            st:check(st.worldGame:interactBlock(chest) == nil, "the key chest isn't locked", "")
            return 1
        end, 90)
        step("keys: clear island 1", function(state)
            if state.matchState == "ClearedIsland" then st.data.t = 0 return 0 end
            for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                if valid(e) and not e.bIsEliminated then st:hit(e, 10000000, "Unblockable") end
            end
            return { again = 0.75 }
        end, 120)
        step("keys: chests emptied", function()
            st.data.t = st.data.t + 0.5
            if (#st:portals() == 0 or chest.SpawnedPickups:GetArrayNum() == 0) and st.data.t < 20 then return { again = 0.5 } end
            local n, off, others = 0, 0, 0
            chest.SpawnedPickups:ForEach(function(_, e) key = e:get() n = n + 1 end)
            for _, c in ipairs(FindAllOf("CrabChest") or {}) do
                if valid(c) and c:GetAddress() ~= chest:GetAddress() then
                    c.SpawnedPickups:ForEach(function(_, e)
                        others = others + 1
                        if isGone(e:get()) then off = off + 1 end
                    end)
                end
            end
            st:check(#st:portals() > 0, "the portals open", "")
            st:check(n == 1, "the key chest was opened for you", n .. " item(s)")
            st:check(others > 0 and off == others, "the other chests' items are gone", off .. " of " .. others)
            return 2
        end, 40)
        step("keys: take it", function()
            local facts = st.items:factsFor(key, "Arena") or {}
            st:check(not isGone(key), "the key is still there", string.format("%s [%s]", tostring(facts.name), tostring(facts.lootPool)))
            st:check(st.worldGame:interactBlock(key) == nil, "and isn't locked", "")
            st:pawn():ServerInteract(key)
            return 1
        end)
        step("keys: taken", function()
            local now = tonumber(st:ps().Keys) or 0
            st:check(now > had, "you got the key", had .. " -> " .. now)
            return { gotoEnd = true }
        end)
    end

    -- Button-Masher (debug_selftest_masher.txt): island 1 as it is; island 2 with an item rule (the
    -- mod loots the chests itself) and Death Wish (its bonus chest must stay shut).
    if st.masherTest then
        local wg = st.worldGame
        local function chests()
            local shut, locked, names = 0, 0, {}
            for _, c in ipairs(FindAllOf("CrabChest") or {}) do
                if valid(c) then
                    local items = c.SpawnedPickups:GetArrayNum()
                    local lock = wg:chestLock(c) ~= nil
                    if lock then locked = locked + 1 elseif items == 0 then shut = shut + 1 end
                    names[#names + 1] = string.format("%s (%d items%s)", c:GetClass():GetFName():ToString(), items,
                        lock and ", locked" or "")
                end
            end
            return shut, locked, table.concat(names, ", ")
        end
        step("masher: switch on", function()
            -- note when the clear is first seen, when the first chest is there and when auto-loot runs
            local tick = wg.tick
            wg.tick = function(this, state, now)
                local d = st.data
                if state.matchState == "ClearedIsland" and d.watch == state.island then
                    d.clearedAt = d.clearedAt or now
                    if not d.chestAt and #(FindAllOf("CrabChest") or {}) > 0 then d.chestAt = now end
                end
                local before = this.autoLoots or 0
                tick(this, state, now)
                if (this.autoLoots or 0) > before then
                    d.lootAt = d.lootAt or now
                    d.loots = (d.loots or 0) + 1
                end
            end
            st:check(st.session:setOn("button_masher", true), "Button-Masher switches on", "")
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then st:pawn():ServerInteract(p) end
            end
            return 2
        end)
        for island = 1, 2 do
            local at = "island " .. island .. ": "
            step("masher: wait for island " .. island, function(state)
                if state.island < island and state.matchState ~= "PortalCountdown" then
                    for _, p in ipairs(st:portals()) do
                        if island > 1 and wg:portalFacts(p).dest ~= "Shop" then
                            st:teleportNear(p)
                            pcall(function() p.IslandType = 4 end)   -- an Arena, whatever was on offer
                            st:pawn():ServerInteract(p)
                            break
                        end
                    end
                end
                if not (state.island == island and state.matchState == "StartedIsland") then return { again = 1 } end
                local d = st.data
                d.watch, d.clearedAt, d.chestAt, d.lootAt, d.portalsAt, d.loots, d.t = island, nil, nil, nil, nil, 0, 0
                d.inv, d.salv = st:inventoryCount(), st:ps().NumTimesSalvaged
                st.log("selftest: masher " .. at .. state.islandType)
                return 2
            end, 90)
            step("masher: clear island " .. island, function(state)
                if state.matchState == "ClearedIsland" then return 0 end
                for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                    if valid(e) and not e.bIsEliminated then st:hit(e, 10000000, "Unblockable") end
                end
                return { again = 0.75 }
            end, 120)
            step("masher: result of island " .. island, function()
                local d = st.data
                d.t = d.t + 0.5
                if #st:portals() == 0 and d.t < 20 then return { again = 0.5 } end
                d.portalsAt = d.portalsAt or d.t
                if d.t < d.portalsAt + 4 then return { again = 0.5 } end   -- the looting itself takes a moment
                local shut, locked, names = chests()
                local function since(a) return a and d.clearedAt and string.format("%.2f s", a - d.clearedAt) or "never" end
                st.log(string.format("selftest: masher %sfirst chest after %s, auto-loot after %s (%d call(s)), portals after about %.1f s; chests: %s",
                    at, since(d.chestAt), since(d.lootAt), d.loots, d.portalsAt, names))
                st:check(d.lootAt and d.chestAt and d.lootAt - d.chestAt < 0.1, at .. "auto-loot runs as soon as a chest is there",
                    string.format("chest after %s, auto-loot after %s", since(d.chestAt), since(d.lootAt)))
                st:check(shut == 0, at .. "every reward chest is opened", names)
                st:check(#st:portals() > 0, at .. "the portals open", "after about " .. d.portalsAt .. " s")
                st:check(st:inventoryCount() ~= d.inv or st:ps().NumTimesSalvaged ~= d.salv, at .. "something was taken or salvaged",
                    string.format("items %d -> %d, salvaged %s -> %s", d.inv, st:inventoryCount(), tostring(d.salv), tostring(st:ps().NumTimesSalvaged)))
                if island == 1 then
                    st.itemRules:add(OWNER, "Selftest", function(i) if i.category == "Perk" then return "salvage", "no perks" end end)
                    st.worldRules:want(OWNER, "deathwish")
                    return 1.5
                end
                st:check(locked == 1, at .. "Death Wish's bonus chest is locked and still shut", names)
                st:clearRules()
                st.session:setOn("button_masher", false)
                return { gotoEnd = true }
            end, 40)
        end
    end

    -- Button-Masher, long (debug_selftest_mashlong.txt): nine islands, nothing but the challenge on;
    -- logs every chest's items and the inventory for 5 s after each clear. Even islands get the
    -- game's own Death Wish blessing (without the challenge: the bonus chest is a normal one).
    if st.masherLong then
        local LAST = 9
        local function inv()
            local ps, out = st:ps(), {}
            for _, sp in ipairs({ { "WeaponMods", "WeaponModDA" }, { "AbilityMods", "AbilityModDA" }, { "MeleeMods", "MeleeModDA" },
                { "Perks", "PerkDA" }, { "Relics", "RelicDA" } }) do
                local arr = ps[sp[1]]
                for i = 1, #arr do
                    pcall(function() out[arr[i][sp[2]].Name:ToString()] = tonumber(arr[i].InventoryInfo.Level) or 0 end)
                end
            end
            return out, tonumber(ps.NumTimesSalvaged) or 0
        end
        local function gained(a, b)
            local n, names = 0, {}
            for name, level in pairs(b) do
                local more = level - (a[name] or 0)
                if not a[name] then more = math.max(1, more) end
                if more > 0 then n = n + 1 names[#names + 1] = name .. (a[name] and " (level up)" or "") end
            end
            return n, table.concat(names, ", ")
        end
        local function chestState()
            local out, n, shut, offering = {}, 0, 0, 0
            for _, c in ipairs(FindAllOf("CrabChest") or {}) do
                if valid(c) then
                    local items, on = {}, 0
                    c.SpawnedPickups:ForEach(function(_, e)
                        local p = e:get()
                        if valid(p) then
                            local f = st.items:factsFor(p, "Arena") or {}
                            if not p.bIsPickupDeactivated then on = on + 1 end
                            items[#items + 1] = string.format("%s/%s %s p%s", tostring(f.name), tostring(f.rarity),
                                p.bIsPickupDeactivated and "off" or "ON", tostring(p.NumTimesPickedUp))
                        end
                    end)
                    local name = c:GetClass():GetFName():ToString()
                    if not name:find("Secret", 1, true) and (tonumber(c.Cost) or 0) == 0 then
                        n = n + 1
                        if #items == 0 then shut = shut + 1 elseif on > 0 then offering = offering + 1 end
                    end
                    out[#out + 1] = string.format("%s cost %s [%s]", name, tostring(c.Cost), table.concat(items, "; "))
                end
            end
            return table.concat(out, " || "), n, shut, offering
        end
        step("mashlong: start", function()
            st.session:setOn("button_masher", true)
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then st:pawn():ServerInteract(p) end
            end
            st.data.last = 0
            return 2
        end)
        step("mashlong: island", function(state)
            if state.island <= st.data.last or not (state.matchState == "StartedIsland" or state.islandType == "Shop") then
                return { again = 0.5 }
            end
            st.data.last, st.data.t = state.island, 0
            local b = "?"
            pcall(function() b = tostring(FindFirstOf("CrabGS").Blessing) end)
            st.log(string.format("mashlong: ==== island %d %s, blessing %s", state.island, state.islandType, b))
            return 1
        end, 90)
        step("mashlong: clear", function(state)
            if state.islandType == "Shop" then return 2 end
            if state.matchState == "ClearedIsland" then
                st.data.inv, st.data.salv = inv()
                st.data.before = st.worldGame.autoLoots or 0
                return 0
            end
            for _, cls in ipairs({ "CrabEnemyC", state.islandType == "Demolition" and "CrabDestructible" or nil }) do
                for _, e in ipairs(FindAllOf(cls) or {}) do
                    if valid(e) and not e.bIsEliminated and not st.worldGame:isA(e, "CrabChest")
                        and not e:GetClass():GetFName():ToString():find("HealthRock", 1, true) then
                        st:hit(e, 10000000, "Unblockable")
                    end
                end
            end
            return { again = 0.25 }
        end, 120)
        step("mashlong: watch", function(state)
            if state.islandType == "Shop" then return 0 end
            local d = st.data
            local text, n, shut, offering = chestState()
            if text ~= d.lastText then
                d.lastText = text
                local now, salv = inv()
                local _, names = gained(d.inv, now)
                st.log(string.format("mashlong: +%.2f s, %d portal(s), got: %s; salvaged %d; %s", d.t, #st:portals(), names, salv - d.salv, text))
            end
            d.t = d.t + 0.25
            if d.t < 5 then return { again = 0.25 } end
            local now, salv = inv()
            local count, names = gained(d.inv, now)
            st:check(n > 0 and shut == 0 and offering == 0 and count + salv - d.salv >= 1,
                string.format("island %d %s: all chests looted", state.island, state.islandType),
                string.format("%d chest(s), %d shut, %d still offering items, %d call(s); got %s, salvaged %d", n, shut, offering,
                    (st.worldGame.autoLoots or 0) - d.before, names, salv - d.salv))
            return 0
        end, 30)
        step("mashlong: next", function(state)
            if state.island >= LAST then return { gotoEnd = true } end
            if state.matchState ~= "PortalCountdown" and state.island == st.data.last then
                local pick
                for _, p in ipairs(st:portals()) do
                    local dest = st.worldGame:portalFacts(p).dest
                    if not pick or (dest ~= "Parkour" and dest ~= "Gauntlet" and dest ~= "Shop") then pick = p end
                end
                if pick then
                    if state.island % 2 == 1 then
                        pick.PortalInfo.Blessing = require("core.blessing").DEATH_WISH
                        pcall(function() pick:OnRep_PortalInfo() end)
                    end
                    st:teleportNear(pick)
                    st:pawn():ServerInteract(pick)
                end
                return { again = 2 }
            end
            return { jump = "mashlong: island" }
        end, 60)
    end

    -- Loose items (debug_selftest_loose.txt): Rare Treasure at level 250 makes enemies drop items.
    -- Auto-loot takes every item that's yours, also from the ground. Island 1: the game's own
    -- auto-loot (control); 2: the same with one kind of item locked (the kind of the first drop);
    -- 3: Button-Masher; 4: Button-Masher with one kind salvage-only. Islands 2-4 are Hordes.
    if st.looseTest then
        -- (a taken or salvaged item can stay in the world for a while: NumTimesPickedUp tells)
        local function loose(used)
            local inChest, out = {}, {}
            for _, c in ipairs(FindAllOf("CrabChest") or {}) do
                if valid(c) then
                    c.SpawnedPickups:ForEach(function(_, e) local p = e:get() if valid(p) then inChest[p:GetAddress()] = true end end)
                end
            end
            for _, p in ipairs(FindAllOf("CrabInteractPickup") or {}) do
                local times = valid(p) and tonumber(p.NumTimesPickedUp) or 0
                if valid(p) and not p.bIsPickupDeactivated and (tonumber(p.PickupInfo.Cost) or 0) == 0 and not inChest[p:GetAddress()]
                    and (times > 0) == (used == true) then
                    local f = st.items:factsFor(p, "Arena") or {}
                    local owner = p.PickupInfo.OwningPS
                    out[#out + 1] = { name = tostring(f.name), category = tostring(f.category), actor = p,
                        mine = valid(owner) and owner:GetAddress() == st:ps():GetAddress(), misc = p.PickupInfo.MiscPickupType, times = times }
                end
            end
            return out
        end
        local function text(list)
            local out = {}
            for _, i in ipairs(list) do
                out[#out + 1] = string.format("%s/%s %s p%d", i.name, i.category, i.mine and "mine" or "NOT MINE", i.times)
            end
            return #list .. ": " .. table.concat(out, ", ")
        end
        local function count(list, category)
            local n = 0
            for _, i in ipairs(list) do if i.mine and (not category or i.category == category) then n = n + 1 end end
            return n
        end
        -- used items of the restricted kind: how many were taken, how many salvaged
        local function usedOfKind()
            local taken, salvaged = 0, 0
            for _, i in ipairs(loose(true)) do
                if i.mine and i.category == st.data.kind then
                    if i.times == 255 then salvaged = salvaged + 1 else taken = taken + 1 end
                end
            end
            return taken, salvaged
        end
        step("loose: new run", function()
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then st:pawn():ServerInteract(p) end
            end
            return 2
        end)
        for island = 1, 4 do
            local at = "loose island " .. island .. ": "
            step("loose: island " .. island, function(state)
                if state.island < island and state.matchState ~= "PortalCountdown" then
                    for _, p in ipairs(st:portals()) do
                        local dest = st.worldGame:portalFacts(p).dest
                        if island > 1 and dest ~= "Shop" and dest ~= "Parkour" and dest ~= "Gauntlet" then
                            st:teleportNear(p)
                            p.IslandType = 5   -- ECrabIslandType::Horde
                            st:pawn():ServerInteract(p)
                            break
                        end
                    end
                end
                if not (state.island == island and state.matchState == "StartedIsland") then return { again = 2 } end
                st.data.kind, st.data.peak = nil, 0
                if island == 1 then
                    st.loadout:givePerk("Rare Treasure")
                    local ps = st:ps()
                    for j = 1, #ps.Perks do ps.Perks[j].InventoryInfo.Level = 250 end
                end
                if island == 2 or island == 4 then
                    local verdict = island == 2 and "locked" or "salvage"
                    st.itemRules:add(OWNER, "Selftest", function(i) if i.category == st.data.kind then return verdict, "not this kind" end end)
                end
                if island >= 3 then st.worldRules:want(OWNER, "autoloot") end
                return 2
            end, 90)
            step("loose: clear " .. island, function(state)
                if state.matchState == "ClearedIsland" then
                    st.data.t = 0
                    return island <= 2 and 3 or 0   -- (the reward chests come about a second later)
                end
                local n = 0
                for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                    if valid(e) and not e.bIsEliminated and n < 2 then n = n + 1 st:hit(e, 10000000, "Unblockable") end
                end
                local l = loose()
                st.data.peak = math.max(st.data.peak, count(l))
                for _, i in ipairs(l) do
                    if i.mine and i.category ~= "Consumable" then st.data.kind = st.data.kind or i.category end
                end
                return { again = 0.5 }
            end, 120)
            if island <= 2 then
                step("loose: the game's auto-loot " .. island, function()
                    local l = loose()
                    st.log("selftest: " .. at .. "before auto-loot " .. text(l))
                    st.data.mine, st.data.ofKind = count(l), count(l, st.data.kind)
                    st:pawn():ServerAutoLoot()
                    return 6
                end)
                step("loose: after " .. island, function()
                    local l = loose()
                    st.log("selftest: " .. at .. "after auto-loot " .. text(l))
                    st.log("selftest: " .. at .. "used but still in the world " .. text(loose(true)))
                    if island == 1 then
                        st:check(st.data.mine > 0 and count(l) == 0, at .. "the game's auto-loot takes loose items (control)",
                            string.format("yours lying around: %d -> %d", st.data.mine, count(l)))
                        -- drop a perk: whose is it then?
                        local da
                        for _, p in ipairs(st.loadout:perks()) do if p.name ~= "Rare Treasure" then da = p.da end end
                        if da then pcall(function() st:pawn():ServerDropPickup(da, { Level = 1 }) end) end
                        return 1.5
                    end
                    local taken, salvaged = usedOfKind()
                    st:check(st.data.ofKind > 0 and count(l, st.data.kind) == st.data.ofKind and taken + salvaged == 0,
                        at .. "auto-loot leaves locked items on the ground", string.format("%s: %d -> %d, taken %d, salvaged %d",
                            tostring(st.data.kind), st.data.ofKind, count(l, st.data.kind), taken, salvaged))
                    st:check(count(l) == count(l, st.data.kind), at .. "everything else is looted", text(l))
                    st:clearRules()
                    return 0.5
                end)
                step("loose: dropped " .. island, function()
                    if island == 1 then st.log("selftest: " .. at .. "after dropping a perk " .. text(loose())) end
                    return 0
                end)
            else
                step("loose: Button-Masher " .. island, function()
                    st.data.t = st.data.t + 0.5
                    local l = loose()
                    if st.data.t < 8 then return { again = 0.5 } end
                    st.log("selftest: " .. at .. "8 s after the clear " .. text(l))
                    st:check(st.data.peak > 0 and count(l) == 0, at .. "Button-Masher loots the loose items too",
                        string.format("yours lying around: %d at most before the clear, %d after", st.data.peak, count(l)))
                    if island == 4 then
                        local taken, salvaged = usedOfKind()
                        st:check(taken == 0 and salvaged > 0, at .. "salvage-only items are salvaged, not taken",
                            string.format("%s: taken %d, salvaged %d", tostring(st.data.kind), taken, salvaged))
                    end
                    local da
                    for _, p in ipairs(st.loadout:perks()) do if p.name ~= "Rare Treasure" then da = p.da st.data.dropName = p.name end end
                    if da then pcall(function() st:pawn():ServerDropPickup(da, { Level = 1 }) end) end
                    return 4
                end, 30)
                step("loose: a dropped item stays dropped " .. island, function()
                    local there = false
                    for _, i in ipairs(loose()) do if i.name == st.data.dropName then there = true end end
                    st:check(there, at .. "what you drop yourself isn't looted back", tostring(st.data.dropName) .. "; " .. text(loose()))
                    st:clearRules()
                    return island == 4 and { gotoEnd = true } or 0.5
                end)
            end
        end
    end

    -- Medal icon probe (debug_selftest_medals.txt): lists loaded textures, materials and widget
    -- classes whose names look like medal / difficulty art.
    if st.medalsProbe then
        step("medals: dump", function()
            local n = 0
            for _, cls in ipairs({ "Texture2D", "MaterialInstanceConstant", "Material", "WidgetBlueprintGeneratedClass",
                "PaperSprite", "SlateBrushAsset" }) do
                for _, o in ipairs(FindAllOf(cls) or {}) do
                    pcall(function()
                        local name = o:GetFullName()
                        if name:find("Medal") or name:find("Prismatic") or name:find("Difficulty") or name:find("Rank") then
                            st.log("medals probe: " .. name)
                            n = n + 1
                        end
                    end)
                end
            end
            st.log("medals probe: " .. n .. " objects")
            -- images on screen whose brush is medal art or a material: what they draw and how
            local function full(o) local ok, v = pcall(function() return o:GetFullName() end) return ok and v or tostring(o) end
            for _, img in ipairs(FindAllOf("Image") or {}) do
                pcall(function()
                    local res = img.Brush.ResourceObject
                    if not (res and res:IsValid()) then return end
                    local rn = full(res)
                    if not (rn:find("Medal") or rn:find("Prismatic") or rn:find("Material")) then return end
                    local extra = ""
                    pcall(function() extra = extra .. " parent=" .. full(res.Parent) end)
                    pcall(function()
                        for i = 1, #res.TextureParameterValues do
                            local tp = res.TextureParameterValues[i]
                            extra = extra .. string.format(" tex[%s]=%s", tp.ParameterInfo.Name:ToString(), full(tp.ParameterValue))
                        end
                    end)
                    pcall(function()
                        for i = 1, #res.ScalarParameterValues do
                            local sp = res.ScalarParameterValues[i]
                            extra = extra .. string.format(" scalar[%s]=%s", sp.ParameterInfo.Name:ToString(), tostring(sp.ParameterValue))
                        end
                    end)
                    st.log(string.format("medals image: %s | brush=%s size=%sx%s%s", full(img), rn,
                        tostring(img.Brush.ImageSize.X), tostring(img.Brush.ImageSize.Y), extra))
                end)
            end
            -- the material's own parameters
            pcall(function()
                local m = StaticFindObject("/Game/UI/Material/M_UI_Prismatic.M_UI_Prismatic")
                m:GetClass():ForEachProperty(function(prop) end)
                local names = {}
                pcall(function()
                    local ed = m.CachedExpressionData
                    for _, key in ipairs({ "TextureParameters", "ScalarParameters", "VectorParameters" }) do
                        pcall(function()
                            local arr = ed.Parameters[key] or ed[key]
                            for i = 1, #arr do names[#names + 1] = key .. ":" .. full(arr[i]) end
                        end)
                    end
                end)
                st.log("medals material: " .. full(m) .. " | " .. table.concat(names, ", "))
            end)
            return { gotoEnd = true }
        end)
    end

    -- Item tags probe (debug_selftest_tags.txt): logs every loaded item's type, tag and loot pool.
    if st.tagsProbe then
        step("tags: dump", function()
            local gs = st.gamestate
            local n = 0
            for _, cls in ipairs({ "CrabWeaponModDA", "CrabAbilityModDA", "CrabMeleeModDA", "CrabPerkDA", "CrabRelicDA" }) do
                for _, da in ipairs(FindAllOf(cls) or {}) do
                    if valid(da) and not da:GetFullName():find("Default__", 1, true) then
                        pcall(function()
                            st.log(string.format("tags probe: %s | %s | tag=%s | pool=%s | %s", cls, da.Name:ToString(),
                                gs.enumName("ECrabPickupTag", da.PickupTag), gs.enumName("ECrabLootPool", da.LootPool),
                                da.Description:ToString()))
                            n = n + 1
                        end)
                    end
                end
            end
            st.log("tags probe: " .. n .. " items")
            -- every field of a few items, and of widget classes that look like item cards
            local function fields(obj, label)
                pcall(function()
                    local cls = obj:GetClass()
                    while cls and cls:IsValid() do
                        local cname = cls:GetFName():ToString()
                        cls:ForEachProperty(function(prop)
                            local pname = prop:GetFName():ToString()
                            local ok, v = pcall(function() return obj[pname] end)
                            local text = tostring(v)
                            if ok and type(v) == "userdata" then
                                pcall(function() text = v:ToString() end)
                                pcall(function() if v.GetFullName then text = v:GetFullName() end end)
                            end
                            st.log(string.format("fields probe: %s | %s.%s (%s) = %s", label, cname, pname,
                                prop:GetClass():GetFName():ToString(), text))
                        end)
                        cls = cls:GetSuperStruct()
                    end
                end)
            end
            local want = { ["Fast Shot"] = true, ["Vitality"] = true, ["Vampire"] = true, ["Speed Demon"] = true }
            for _, cls in ipairs({ "CrabWeaponModDA", "CrabMeleeModDA", "CrabPerkDA" }) do
                for _, da in ipairs(FindAllOf(cls) or {}) do
                    local ok, name = pcall(function() return da.Name:ToString() end)
                    if ok and want[name] and not da:GetFullName():find("Default__", 1, true) then
                        want[name] = nil
                        fields(da, name)
                    end
                end
            end
            -- widget / struct classes whose names mention loot, pool, tag, pickup or category
            local seen = 0
            pcall(function()
                ForEachUObject(function(obj)
                    if seen < 400 then
                        local ok, full = pcall(function() return obj:GetFullName() end)
                        if ok and full and (full:find("^WidgetBlueprintGeneratedClass ") or full:find("^Class /Script/CrabChampions"))
                            and (full:find("Pickup") or full:find("Loot") or full:find("Tag") or full:find("Item")
                                or full:find("Inventory") or full:find("Card")) then
                            seen = seen + 1
                            local props = {}
                            pcall(function() obj:ForEachProperty(function(prop)
                                local pn = prop:GetFName():ToString()
                                local l = pn:lower()
                                if l:find("pool") or l:find("tag") or l:find("icon") or l:find("categ") or l:find("type") then
                                    props[#props + 1] = pn
                                end
                            end) end)
                            st.log("classes probe: " .. full .. " | " .. table.concat(props, ", "))
                        end
                    end
                end)
            end)
            return { gotoEnd = true }
        end)
    end

    -- Lobby reload (debug_selftest_reload.txt): Aura Rizzler switched on, then the lobby is loaded
    -- again - from the lobby, and from a run - and its Damage Aura must be given again each time.
    if st.reloadTest then
        local function hasAura()
            for _, p in ipairs(st.loadout:perks()) do if p.name == "Damage Aura" then return true end end
            return false
        end
        -- What the game itself offers for quitting / going to the lobby (logged for reference).
        step("reload: probe", function()
            for _, cname in ipairs({ "CrabPC", "CrabGI", "CrabGM", "CrabGS" }) do
                local obj = FindFirstOf(cname)
                local names = {}
                pcall(function()
                    local cls = obj:GetClass()
                    while cls and cls:IsValid() do
                        cls:ForEachFunction(function(fn)
                            local n = fn:GetFName():ToString()
                            local l = n:lower()
                            if l:find("lobby") or l:find("quit") or l:find("travel") or l:find("restart")
                                or l:find("leave") or l:find("return") then names[#names + 1] = n end
                        end)
                        cls = cls:GetSuperStruct()
                    end
                end)
                st.log("reload probe: " .. cname .. ": " .. table.concat(names, ", "))
            end
            return 0
        end)
        local function quitToLobby()
            local statics = StaticFindObject("/Script/Engine.Default__GameplayStatics")
            st.log("reload: opening " .. st.data.lobbyMap)
            statics:OpenLevel(st:pawn(), FName(st.data.lobbyMap), true, "")
        end
        local function waitLobby(state)
            if state.islandType ~= "Lobby" or not state.mapLoad or state.mapLoad <= st.data.load then return false end
            st.data.load = state.mapLoad
            return true
        end
        step("reload: switch on Aura Rizzler", function(state)
            local statics = StaticFindObject("/Script/Engine.Default__GameplayStatics")
            st.data.lobbyMap = statics:GetCurrentLevelName(st:pawn(), true):ToString()
            st:check(st.session:setOn("no_attacks", true) and hasAura(), "Aura Rizzler gives Damage Aura in the lobby",
                "map " .. st.data.lobbyMap)
            if not state.mapLoad then return { again = 1 } end
            st.data.load = state.mapLoad
            quitToLobby()
            return 3
        end)
        step("reload: lobby again", function(state)
            if not waitLobby(state) then return { again = 1 } end
            return 2
        end, 90)
        step("reload: checks after the lobby reload", function()
            st:check(st.session:isOn("no_attacks"), "Aura Rizzler is still switched on", "")
            st:check(hasAura(), "Damage Aura is given again after quitting to the lobby", "")
            st:check(st.session.services.damage:isBlocked("weapon"), "its lobby effect is on again", "")
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then st:pawn():ServerInteract(p) end
            end
            return 2
        end)
        step("reload: island 1", function(state)
            if not (state.island == 1 and state.matchState == "StartedIsland") then return { again = 1 } end
            st:check(hasAura(), "Damage Aura carried into the run", "")
            quitToLobby()
            return 3
        end, 90)
        step("reload: back in the lobby from the run", function(state)
            if not waitLobby(state) then return { again = 1 } end
            return 2
        end, 90)
        step("reload: checks after quitting the run", function()
            st:check(st.session:phase() == "lobby" and st.session:isOn("no_attacks"), "Aura Rizzler is still switched on", "")
            st:check(hasAura(), "Damage Aura is given again after quitting the run", "")
            st:check(st.session.services.damage:isBlocked("weapon"), "its lobby effect is on again", "")
            st.session:setOn("no_attacks", false)
            st:check(not hasAura(), "switching it off takes the Damage Aura back", "")
            return { gotoEnd = true }
        end)
    end

    -- Death Wish (debug_selftest_deathwish.txt): the challenge blesses the New Run portal in the lobby
    -- (and puts it back when switched off), island 1 is a Death Wish island, every portal after a
    -- clear is blessed, and each special island type works with it: the next portal is steered to
    -- Horde, Demolition, Elite, Boss, Gauntlet and Parkour in turn (written to the portal's
    -- IslandType), and each must start with Death Wish and (except Parkour) be cleared.
    if st.deathWishTest then
        local blessing = require("core.blessing")
        local DW = blessing.DEATH_WISH
        local ISLAND = { Horde = 5, Demolition = 6, Gauntlet = 7, Parkour = 8, Elite = 10, Boss = 11 }  -- ECrabIslandType
        local ORDER = st.dwGauntlet and { "Gauntlet" } or { "Demolition", "Gauntlet", "Horde", "Elite", "Boss", "Parkour" }
        -- Gauntlet islands are started and ended by hand: interact with the start object once, and
        -- choose End Island as soon as it's offered.
        local function gauntletStep(state)
            st.data.gUsed = st.data.gUsed or {}
            local gs = FindFirstOf("CrabGS")
            local wave = 0
            pcall(function() wave = tonumber(gs.GauntletCurrentWave) or 0 end)
            local found, counts = {}, {}
            for _, cls in ipairs({ "BP_Gauntlet_IncreaseChallenge_C", "BP_Gauntlet_EndIsland_C" }) do
                local list = FindAllOf(cls) or {}
                counts[#counts + 1] = cls:gsub("^BP_", ""):gsub("_C$", "") .. "=" .. #list
                for _, a in ipairs(list) do
                    if valid(a) and not st.data.gUsed[a:GetAddress()] then found[cls] = a end
                end
            end
            -- start with IncreaseChallenge (wave 0), then end the island as soon as End Island is offered
            local use = (wave >= 1 and found.BP_Gauntlet_EndIsland_C) or (wave == 0 and found.BP_Gauntlet_IncreaseChallenge_C)
            if use then
                st.data.gUsed[use:GetAddress()] = true
                st:teleportNear(use)
                local ok, err = pcall(function() st:pawn():ServerInteract(use) end)
                st.log(string.format("selftest: gauntlet: wave %d, used %s (%s)", wave, use:GetClass():GetFName():ToString(),
                    ok and "ok" or tostring(err)))
            end
            st.data.gLog = (st.data.gLog or 0) + 1
            if st.data.gLog % 4 == 1 then
                local rewards = "?"
                pcall(function() rewards = tostring(#gs.GauntletRewards) end)
                st.log(string.format("selftest: gauntlet: %s, wave %s, %s reward(s), %s", state.matchState, wave, rewards,
                    table.concat(counts, " ")))
            end
        end
        local function gsInfo()
            local gs = FindFirstOf("CrabGS")
            local b, n, mods = -1, -1, {}
            pcall(function() b = tonumber(gs.Blessing) end)
            pcall(function()
                local arr = gs.ChallengeModifiers
                n = #arr
                for i = 1, n do mods[#mods + 1] = st.gamestate.enumName("ECrabChallengeModifier", arr[i]) end
            end)
            return b, n, table.concat(mods, ",")
        end
        local function newRunPortal()
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then return p end
            end
        end
        local function blessingOf(p)
            local b = -1
            pcall(function() b = tonumber(p.PortalInfo.Blessing) end)
            return b
        end
        local function heal()
            pcall(function()
                local h = st:pawn().HC.HealthInfo
                h.CurrentHealth = h.CurrentMaxHealth
            end)
        end
        local function checkIsland(state, label)
            local b, n, mods = gsInfo()
            st:check(b == DW and n == 10, label .. " is a Death Wish island",
                string.format("%s island %d, blessing %d, %d modifiers (%s)", state.islandType, state.island, b, n, mods))
        end

        step("death wish: switch on in the lobby", function()
            st.data.newRun = newRunPortal()
            if not st.data.newRun then st:result("FAIL", "death wish", "no New Run portal") return { gotoEnd = true } end
            st.data.original = blessingOf(st.data.newRun)
            st.session:setOn("death_wish", true)
            return 1.5
        end)
        step("death wish: lobby portal", function()
            if st.dwOff then return 0 end
            st:check(blessingOf(st.data.newRun) == DW, "the New Run portal gets Death Wish", "blessing " .. blessingOf(st.data.newRun))
            st.session:setOn("death_wish", false)
            return 1.5
        end)
        step("death wish: switched off", function()
            if st.dwOff then st.session:setOn("death_wish", true) return 1.5 end
            st:check(blessingOf(st.data.newRun) == st.data.original, "switching it off puts the portal's blessing back",
                string.format("blessing %d, was %d", blessingOf(st.data.newRun), st.data.original))
            st.session:setOn("death_wish", true)
            return 1.5
        end)
        step("death wish: new run", function()
            st:check(blessingOf(st.data.newRun) == DW, "switched on again, the New Run portal has it again", "")
            if st.dwOff then   -- comparison run: the same islands without Death Wish
                st.session:setOn("death_wish", false)
                st.log("selftest: comparison run - Death Wish switched off")
            end
            st:pawn():ServerInteract(st.data.newRun)
            return 2
        end)
        step("death wish: island 1", function(state)
            if not (state.island >= 1 and state.matchState == "StartedIsland") then return { again = 1 } end
            checkIsland(state, "island 1")
            st.data.next = 1
            return 1
        end, 90)

        -- the loop: clear, check chests and portals, steer the next portal, check the island
        step("death wish: clear", function(state)
            heal()
            if state.matchState == "ClearedIsland" then
                st:result("PASS", state.islandType .. " island with Death Wish can be cleared", "island " .. state.island)
                st.data.clearTries = 0
                return 3
            end
            st.data.clearTries = (st.data.clearTries or 0) + 1
            if st.data.clearTries > 160 then
                st:result("FAIL", state.islandType .. " island with Death Wish can be cleared",
                    "still " .. tostring(state.matchState) .. " after 2 minutes")
                return { gotoEnd = true }
            end
            if state.islandType == "Gauntlet" then gauntletStep(state) end
            if state.matchState ~= "StartedIsland" then return { again = 1 } end
            for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                if valid(e) and not e.bIsEliminated then st:hit(e, 10000000, "Unblockable") end
            end
            if state.islandType == "Demolition" then
                for _, d in ipairs(FindAllOf("CrabDestructible") or {}) do
                    if valid(d) and not d:GetClass():GetFName():ToString():find("HealthRock", 1, true)
                        and not st.worldGame:isA(d, "CrabChest") then
                        st:hit(d, 10000000, "Unblockable")
                    end
                end
            end
            if st.data.clearTries % 20 == 0 then
                st.log(string.format("selftest: %s island %d still %s", state.islandType, state.island, state.matchState))
            end
            return { again = 0.75 }
        end, 150)
        step("death wish: chests", function(state)
            local names, legendary = {}, 0
            local locked = nil
            for _, l in pairs(st.worldGame.lockedChests) do if valid(l.chest) then locked = l.chest end end
            if locked then pcall(function() st.data.bonusAt = locked:K2_GetActorLocation() end) end
            for _, c in ipairs(FindAllOf("CrabChest") or {}) do
                -- the bonus chest stays, locked: count only the Legendary chests you can open
                if valid(c) and not st.worldGame:chestLock(c) then
                    local n = c:GetClass():GetFName():ToString()
                    names[#names + 1] = n
                    if n:find("Legendary", 1, true) then legendary = legendary + 1 end
                end
            end
            st.data.chestTries = (st.data.chestTries or 0) + 1
            local extra = ""
            if state.islandType == "Gauntlet" then
                pcall(function()
                    local gs = FindFirstOf("CrabGS")
                    local picks = {}
                    for _, p in ipairs(FindAllOf("CrabInteractPickup") or {}) do
                        local f = valid(p) and st.items:factsFor(p, "Arena")
                        if f then picks[#picks + 1] = string.format("%s/%s", tostring(f.name), tostring(f.rarity)) end
                    end
                    extra = string.format(" | wave %s, %d gauntlet reward(s), pickups: %s", tostring(gs.GauntletCurrentWave),
                        #gs.GauntletRewards, table.concat(picks, ", "))
                end)
            end
            st.log(string.format("selftest: %s chests +%ds: %s%s", state.islandType, st.data.chestTries,
                table.concat(names, ", "), extra))
            -- the challenge takes the bonus Legendary chest away; a boss keeps its own one
            -- (on a Gauntlet, watch the full 12 s: does a bonus chest come at all?)
            local watchAll = state.islandType == "Gauntlet"
            if (watchAll or not st.worldGame.bonusDone) and st.data.chestTries < 12 then return { again = 1 } end
            if st.dwShot and st.data.bonusAt then
                -- look at where the removed chest stood, then stop for the screenshot
                local l = st.data.bonusAt
                pcall(function()
                    st:pawn():K2_TeleportTo({ X = l.X + 700, Y = l.Y, Z = l.Z + 250 }, { Pitch = 0, Yaw = 180, Roll = 0 })
                    st:pawn().Controller:SetControlRotation({ Pitch = -15, Yaw = 180, Roll = 0 })
                end)
                st.log("selftest: looking at the removed chest's spot for the screenshot")
                return { gotoEnd = true }
            end
            st.data.chestTries = 0
            local want = state.islandType == "Boss" and 1 or 0
            st:check(legendary == want, string.format("%s: the bonus Legendary chest is taken away (%d left)",
                state.islandType, want), table.concat(names, ", "))
            -- try to open the locked one yourself
            st.data.lockedChest = locked
            if locked then
                st:teleportNear(locked)
                pcall(function() st:pawn():ServerInteract(locked) end)
                return 1.5
            end
            return 0.5
        end, 20)
        step("death wish: the locked chest stays shut", function(state)
            local c = st.data.lockedChest
            if not c then return 0 end
            local n = -1
            pcall(function() n = c.SpawnedPickups:GetArrayNum() end)
            st:check(n == 0, state.islandType .. ": the locked bonus chest can't be opened", "items out: " .. n)
            return 0.5
        end)
        step("death wish: portals", function()
            local portals = st:portals()
            if #portals == 0 then
                pcall(function() st:pawn():ServerAutoLoot() end)   -- portals wait for the reward chests
                return { again = 2 }
            end
            return 1.5   -- give the challenge a moment to bless them
        end, 60)
        step("death wish: portals blessed, steer the next one", function(state)
            local parts, bad, target = {}, 0, nil
            for _, p in ipairs(st:portals()) do
                local f = st.worldGame:portalFacts(p)
                local b = blessingOf(p)
                parts[#parts + 1] = f.dest .. ":" .. b
                if f.dest ~= "Shop" and b ~= DW then bad = bad + 1 end
                if f.dest ~= "Shop" and not target then target = p end
            end
            st:check(bad == 0, "every portal after island " .. state.island .. " has Death Wish (shops left alone)",
                table.concat(parts, ", "))
            local want = ORDER[st.data.next]
            if not want then return { gotoEnd = true } end
            if not target then
                -- only a shop on offer (end of a biome): go through it and carry on from there
                local shop = st:portals()[1]
                st.data.fromIsland = state.island
                st:teleportNear(shop)
                st:pawn():ServerInteract(shop)
                return { jump = "death wish: shop" }
            end
            st.data.want = want
            local ok, err = pcall(function() target.IslandType = ISLAND[want] end)
            if not ok then st:result("FAIL", "steer portal to " .. want, tostring(err)) return { gotoEnd = true } end
            st.data.fromIsland = state.island
            st:teleportNear(target)
            st:pawn():ServerInteract(target)
            return 2
        end)
        step("death wish: steered island", function(state)
            if not (state.island > st.data.fromIsland and (state.matchState == "StartedIsland" or state.matchState == "ClearedIsland")) then
                return { again = 1 }
            end
            local want = st.data.want
            st:check(state.islandType == want, "the portal took us to " .. want, state.islandType)
            checkIsland(state, want)
            st.data.next = st.data.next + 1
            if want == "Parkour" then return { gotoEnd = true } end   -- the test can't run a parkour course
            return { jump = "death wish: clear" }
        end, 90)
        step("death wish: shop", function(state)
            if not (state.island > st.data.fromIsland and state.islandType == "Shop") then return { again = 1 } end
            st:result("PASS", "shop island reached", "island " .. state.island)
            return { jump = "death wish: portals" }
        end, 90)
    end

    -- Timer probe (debug_selftest_timer.txt): which game value is the run timer? Logs the candidates
    -- each second through island 1, its clear, and a few seconds after.
    if st.timerProbe then
        local function logTimers(tag, state)
            local gs = FindFirstOf("CrabGS")
            local ps = st:ps()
            local parts = { tag, state.matchState, "island " .. tostring(state.island) }
            for _, f in ipairs({ "CurrentTime", "bIsTimePaused", "CurrentIslandStartTime", "CurrentIslandTimeRemaining" }) do
                local ok, v = pcall(function() return gs[f] end)
                parts[#parts + 1] = f .. "=" .. (ok and tostring(v) or "?")
            end
            local ok, v = pcall(function() return ps.TotalTimeTaken end)
            parts[#parts + 1] = "PS.TotalTimeTaken=" .. (ok and tostring(v) or "?")
            st.log("timer probe: " .. table.concat(parts, " "))
        end
        step("timer: lobby", function(state)
            logTimers("lobby", state)
            st.data.timerRank = state.difficulty
            local before = st.session.records:stats("ninja", state.difficulty)
            st.data.timerBefore = { attempts = before.attempts, island = before.bestIsland }
            st.session:setOn("ninja", true)
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then st:pawn():ServerInteract(p) end
            end
            return 2
        end)
        step("timer: island 1", function(state)
            logTimers("waiting", state)
            if not (state.island >= 1 and state.matchState == "StartedIsland") then return { again = 1 } end
            st.data.timerT = 0
            return 0
        end, 90)
        step("timer: fighting", function(state)
            logTimers("fight", state)
            st.data.timerT = st.data.timerT + 1
            if st.data.timerT < 12 then return { again = 1 } end
            for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                if valid(e) and not e.bIsEliminated then st:hit(e, 10000000, "Unblockable") end
            end
            st.data.timerT = 0
            return 1
        end, 40)
        step("timer: after the clear", function(state)
            logTimers("after", state)
            -- islands can send more than one wave: keep clearing until the island is cleared
            if state.matchState ~= "ClearedIsland" then
                for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                    if valid(e) and not e.bIsEliminated then st:hit(e, 10000000, "Unblockable") end
                end
                return { again = 1 }
            end
            st.data.timerT = st.data.timerT + 1
            if st.data.timerT < 4 then return { again = 1 } end
            local now = st.session.records:stats("ninja", st.data.timerRank)
            local read = st.gamestate.read(false) or {}
            st:check(now.attempts == st.data.timerBefore.attempts + 1, "a new run counts an attempt",
                string.format("Ninja attempts on %s %d -> %d", tostring(st.data.timerRank), st.data.timerBefore.attempts, now.attempts))
            st:check((now.bestIsland or 0) >= 1, "the island reached is recorded",
                string.format("Ninja best island %s -> %s", tostring(st.data.timerBefore.island), tostring(now.bestIsland)))
            st:check(type(read.timeTaken) == "number" and read.timeTaken > 0, "the game state reads the run's time",
                "timeTaken = " .. tostring(read.timeTaken))
            return { gotoEnd = true }
        end, 60)
    end

    -- Dragon's Hoard (debug_selftest_hoard.txt): switching it on gives all 9 Greed relics, switching
    -- off takes them back, and a new run starts with them.
    if st.hoardTest then
        local want = require("config").DragonsHoard.Relics
        local function relicNames()
            local out = {}
            for _, r in ipairs(st.loadout:relics()) do out[#out + 1] = r.name end
            table.sort(out)
            return out
        end
        local function hasAll()
            local have = {}
            for _, n in ipairs(relicNames()) do have[n] = true end
            for _, n in ipairs(want) do if not have[n] then return false, n end end
            return true
        end
        step("hoard: switch on", function()
            st.data.before = #relicNames()
            st.data.onOk = st.session:setOn("dragons_hoard", true)
            return 1
        end)
        step("hoard: on", function()
            local ok, miss = hasAll()
            st:check(st.data.onOk and ok, "switching Dragon's Hoard on gives all 9 Greed relics",
                ok and table.concat(relicNames(), ", ") or ("missing " .. tostring(miss)))
            st.session:setOn("dragons_hoard", false)
            return 1
        end)
        step("hoard: off", function()
            st:check(#relicNames() == st.data.before, "switching it off takes them back", #relicNames() .. " relics")
            st.session:setOn("dragons_hoard", true)
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then st:pawn():ServerInteract(p) end
            end
            return 2
        end)
        step("hoard: island 1", function(state)
            if not (state.island >= 1 and state.matchState == "StartedIsland") then return { again = 1 } end
            return 3
        end, 90)
        step("hoard: in the run", function()
            local ok, miss = hasAll()
            st:check(ok, "the run starts with every Greed relic",
                ok and (#relicNames() .. " relics") or ("missing " .. tostring(miss)))
            return { gotoEnd = true }
        end)
    end

    -- Lobby controls (debug_selftest_lobbycontrols.txt): switching control challenges on in the lobby
    -- changes the real key bindings there, and switching them off puts them back.
    if st.lobbyControls then
        local function bindings()
            local s = StaticFindObject("/Script/Engine.Default__InputSettings")
            local out = { actions = {}, axes = {} }
            s.ActionMappings:ForEach(function(_, e)
                local m = e:get()
                local n = m.ActionName:ToString()
                if n == "Jump" or n == "Reload" then
                    out.actions[n] = (out.actions[n] or "") .. m.Key.KeyName:ToString() .. " "
                end
            end)
            s.AxisMappings:ForEach(function(_, e)
                local m = e:get()
                local k = m.Key.KeyName:ToString()
                if k == "W" or k == "A" or k == "S" or k == "D" then
                    out.axes[k] = string.format("%s %.0f", m.AxisName:ToString(), m.Scale)
                end
            end)
            return out
        end
        local function show(b)
            return string.format("Jump [%s] Reload [%s] W %s, A %s, S %s, D %s", b.actions.Jump or "", b.actions.Reload or "",
                tostring(b.axes.W), tostring(b.axes.A), tostring(b.axes.S), tostring(b.axes.D))
        end
        step("lobby controls: before", function()
            st.data.b0 = bindings()
            st.log("selftest: bindings before: " .. show(st.data.b0))
            st.session:setOn("grounded", true)
            st.session:setOn("feelin_lucky", true)
            st.session:setOn("rebind_purgatory", true)
            return 1.5
        end)
        step("lobby controls: on", function()
            local b = bindings()
            st.log("selftest: bindings with Grounded + Feelin' Lucky + Purgatory: " .. show(b))
            local function onlyNone(x) return x ~= nil and not x:gsub("None", ""):find("%S") end
            st:check(onlyNone(b.actions.Jump), "Grounded takes Jump's keys away in the lobby", b.actions.Jump)
            st:check(onlyNone(b.actions.Reload), "Feelin' Lucky takes Reload's keys away in the lobby", b.actions.Reload)
            st:check(b.axes.W == "MoveForward -1", "Rebind Purgatory makes W walk backwards in the lobby", tostring(b.axes.W))
            st.session:setOn("grounded", false)
            st.session:setOn("feelin_lucky", false)
            st.session:setOn("rebind_purgatory", false)
            return 1.5
        end)
        step("lobby controls: off", function()
            local b, b0 = bindings(), st.data.b0
            st:check(show(b) == show(b0), "switching them off puts every binding back", show(b))
            st.session:setOn("backasswards", true)
            return 1.5
        end)
        for _, id in ipairs({ "backasswards", "rebind_hell", "rebind_roulette" }) do
            step("lobby controls: " .. id, function()
                local b = bindings()
                st:check(show(b) ~= show(st.data.b0), id .. " changes the movement keys in the lobby", show(b))
                st.session:setOn(id, false)
                return 1.5
            end)
            step("lobby controls: " .. id .. " off", function()
                st:check(show(bindings()) == show(st.data.b0), id .. " puts the keys back when switched off", show(bindings()))
                local nextId = ({ backasswards = "rebind_hell", rebind_hell = "rebind_roulette" })[id]
                if nextId then st.session:setOn(nextId, true) end
                return 1.5
            end)
        end
        step("lobby controls done", function() return { gotoEnd = true } end)
    end

    -- Prompt (debug_selftest_prompt.txt): on a chest item, a salvage-only rule hides the pick-up part of
    -- the item's prompt, a locked rule hides the salvage row too, and both come back without a rule.
    if st.promptTest then
        local function lookAt(p, dist, pitch)
            local l = p:K2_GetActorLocation()
            local pawn = st:pawn()
            pawn:K2_TeleportTo({ X = l.X - (dist or 250), Y = l.Y, Z = l.Z + 60 }, { Pitch = 0, Yaw = 0, Roll = 0 })
            pcall(function() st.gamestate.localController():SetControlRotation({ Pitch = pitch or -25, Yaw = 0, Roll = 0 }) end)
        end
        local function portalNamed(part)
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find(part, 1, true) then return p end
            end
        end
        local function vis(p)
            local out = {}
            local ui = p.InteractUI
            if not valid(ui) then return nil end
            for _, n in ipairs({ "InteractMessageText", "InteractKeyText", "SalvageHorizontalBox" }) do
                pcall(function() out[n] = ui[n]:GetVisibility() end)
            end
            pcall(function() out.section = ui.InteractMessageText:GetParent():GetVisibility() end)
            pcall(function() out.keyBox = ui.InteractKeyText:GetParent():GetVisibility() end)
            pcall(function() out.text = ui.InteractMessageText:GetText():ToString() end)
            pcall(function()   -- our own label, if any
                local section = ui.InteractMessageText:GetParent()
                for i = 0, section:GetChildrenCount() - 1 do
                    local c = section:GetChildAt(i)
                    if valid(c) and c:GetFName():ToString():find("CrabTrialsPrompt", 1, true) then
                        out.label = c:GetText():ToString()
                    end
                end
            end)
            return out
        end
        local function show(o)
            if not o then return "no prompt widget" end
            return string.format("label '%s', game text '%s' (vis %s), key box %s, salvage row %s", tostring(o.label),
                tostring(o.text), tostring(o.InteractMessageText), tostring(o.keyBox), tostring(o.SalvageHorizontalBox))
        end
        -- lobby: the New Run portal with an unmet start requirement, and a locked lobby portal
        step("prompt: new run portal", function()
            st.session:setOn("realist", true)
            st.data.np = portalNamed("NewRun")
            if not st.data.np then st:result("SKIP", "portal prompt", "no New Run portal") return 0 end
            lookAt(st.data.np, 300, 0)
            return 1.5
        end)
        step("prompt: new run portal blocked", function()
            if not st.data.np then return 0 end
            lookAt(st.data.np, 300, 0)
            local o = vis(st.data.np)
            st:check(o and o.label == "CAN'T ENTER (REALIST)" and o.keyBox == 1,
                "the New Run portal says CAN'T ENTER (REALIST) while Realist's requirement isn't met", show(o))
            st.session:setOn("realist", false)
            return 1.5
        end)
        step("prompt: new run portal back", function()
            if not st.data.np then return 0 end
            lookAt(st.data.np, 300, 0)
            local o = vis(st.data.np)
            st:check(o and o.label == nil and o.keyBox ~= 1, "and its normal prompt is back once the requirement is gone", show(o))
            st.data.ap = portalNamed("Arcade")
            st.data.oldTestLock = st.worldGame.testLock
            st.worldGame.testLock = function(dest) if dest == "Arcade" then return "Selftest: portal locked" end end
            if st.data.ap then lookAt(st.data.ap, 300, 0) end
            return 1.5
        end)
        step("prompt: locked portal", function()
            if st.data.ap then
                lookAt(st.data.ap, 300, 0)
                local o = vis(st.data.ap)
                st:check(o and o.label == "CAN'T ENTER (SELFTEST)", "a locked portal says CAN'T ENTER (SELFTEST)", show(o))
            end
            st.worldGame.testLock = st.data.oldTestLock
            return 1
        end)

        step("prompt: start run", function()
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then st:pawn():ServerInteract(p) end
            end
            return 2
        end)
        step("prompt: island 1", function(state)
            if not (state.island >= 1 and state.matchState == "StartedIsland") then return { again = 1 } end
            return 2
        end, 90)
        step("prompt: clear", function(state)
            if state.matchState == "ClearedIsland" then return 3 end
            for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                if valid(e) and not e.bIsEliminated then st:hit(e, 10000000, "Unblockable") end
            end
            return { again = 0.75 }
        end, 90)
        step("prompt: find chest", function()
            for _, c in ipairs(FindAllOf("CrabChest") or {}) do
                if valid(c) and not c:GetClass():GetFName():ToString():find("Secret", 1, true) then st.data.chest = c break end
            end
            if not st.data.chest then st:result("SKIP", "prompt", "no chest") return { gotoEnd = true } end
            lookAt(st.data.chest)
            return 1.5
        end)
        step("prompt: chest normal", function()
            lookAt(st.data.chest)
            st.data.chestNormal = vis(st.data.chest)
            st.log("selftest: chest prompt with no rule: " .. show(st.data.chestNormal))
            st.worldRules:add(OWNER, worldrules.lockKinds("Selftest: chests locked", { chest = true }))
            return 1.5
        end)
        step("prompt: chest locked", function()
            lookAt(st.data.chest)
            local o = vis(st.data.chest)
            st:check(o and o.keyBox == 1 and o.InteractMessageText == 1 and o.label == "CAN'T OPEN (SELFTEST)", "a chest you can't open says so, without the key", show(o))
            st.worldRules:remove(OWNER)
            return 1.5
        end)
        step("prompt: chest back", function()
            lookAt(st.data.chest)
            local o, n = vis(st.data.chest), st.data.chestNormal
            st:check(o and n and o.keyBox == n.keyBox and o.InteractMessageText == n.InteractMessageText and o.label == nil, "without the rule the chest's open prompt is back", show(o))
            return 0.5
        end)
        step("prompt: open chest", function()
            st:teleportNear(st.data.chest)
            st:pawn():ServerInteract(st.data.chest)
            return 2.5
        end)
        step("prompt: pick an item", function()
            st.data.item = nil
            st.data.chest.SpawnedPickups:ForEach(function(_, e) local p = e:get() if not st.data.item and valid(p) then st.data.item = p end end)
            if not st.data.item then st:result("SKIP", "prompt", "no item") return { gotoEnd = true } end
            lookAt(st.data.item)
            st.data.normal = vis(st.data.item)
            st.log("selftest: prompt with no rule: " .. show(st.data.normal))
            -- widget tree around the prompt's key / message / salvage parts
            pcall(function()
                local ui = st.data.item.InteractUI
                for _, n in ipairs({ "InteractKeyText", "InteractControllerIcon", "InteractMessageText", "SalvageHorizontalBox" }) do
                    local chain, w = {}, ui[n]
                    for _ = 1, 6 do
                        if not valid(w) then break end
                        chain[#chain + 1] = w:GetFName():ToString() .. "(" .. w:GetClass():GetFName():ToString() .. ", vis " .. tostring(w:GetVisibility()) .. ")"
                        local parent = nil
                        pcall(function() parent = w:GetParent() end)
                        w = parent
                    end
                    st.log("selftest: tree " .. n .. ": " .. table.concat(chain, " < "))
                end
                -- every child of the key text's parent
                local par = ui.InteractKeyText:GetParent()
                if valid(par) then
                    local kids = {}
                    for i = 0, par:GetChildrenCount() - 1 do
                        local c = par:GetChildAt(i)
                        if valid(c) then kids[#kids + 1] = c:GetFName():ToString() .. "(" .. c:GetClass():GetFName():ToString() .. ")" end
                    end
                    st.log("selftest: key parent children: " .. table.concat(kids, ", "))
                end
            end)
            st.itemRules:add(OWNER, "Selftest", function() return "locked", "test lock" end)
            return 1.5
        end)
        step("prompt: locked", function()
            lookAt(st.data.item)
            local o = vis(st.data.item)
            st:check(o and o.keyBox == 1 and o.InteractMessageText == 1 and o.label == "CAN'T PICK UP (SELFTEST)" and o.SalvageHorizontalBox == 1, "a locked item says can't pick up, no key, no salvage", show(o))
            st.itemRules:remove(OWNER)
            return 1.5
        end)
        step("prompt: back", function()
            lookAt(st.data.item)
            local o, n = vis(st.data.item), st.data.normal
            st:check(o and n and o.keyBox == n.keyBox and o.InteractMessageText == n.InteractMessageText and o.label == nil and o.SalvageHorizontalBox == n.SalvageHorizontalBox,
                "without a rule the prompt is back to normal", show(o))
            st.itemRules:add(OWNER, "Selftest", function() return "salvage", "test" end)
            return 1.5
        end)
        step("prompt: salvage only", function()
            lookAt(st.data.item)
            local o = vis(st.data.item)
            st:check(o and o.keyBox == 1 and o.InteractMessageText == 1 and o.label == "CAN'T PICK UP (SELFTEST)" and o.SalvageHorizontalBox ~= 1, "a salvage-only item says can't pick up, keeps salvage", show(o))
            return { gotoEnd = true }   -- (the screenshot is taken now, rule still on)
        end)
    end

    -- Side effects (debug_selftest_sidefx.txt): lobby only. Reads the side-effect values of the
    -- weapons / melees / ability known to have damage side effects, blocks all three sources, checks they're 0, unblocks,
    -- checks they're back.
    if st.sideFx then
        local TARGETS = {
            { "CrabWeaponDA", "Poison Cannon" }, { "CrabWeaponDA", "Ice Staff" }, { "CrabWeaponDA", "Flamethrower" },
            { "CrabMeleeDA", "Hammer" }, { "CrabMeleeDA", "Pickaxe" }, { "CrabAbilityDA", "Black Hole" },
        }
        local function find(cls, name)
            for _, da in ipairs(FindAllOf(cls) or {}) do
                if valid(da) and not da:GetFullName():find("Default__", 1, true) then
                    local ok, n = pcall(function() return da.Name:ToString() end)
                    if ok and n == name then return da end
                end
            end
        end
        local function cdoOf(cls)
            if not (cls and valid(cls)) then return nil end
            local cdo = nil
            pcall(function() cdo = cls:GetCDO() end)
            return cdo
        end
        local function numbers(cdo)
            local out = {}
            if not cdo then return out end
            pcall(function() out[#out + 1] = cdo.Damage end)
            pcall(function() out[#out + 1] = cdo.DamageInfo.Damage end)
            pcall(function() out[#out + 1] = cdo.Debuff.DebuffStack end)
            return out
        end
        -- every side-effect number for one target: { label = value }
        local function read(cls, name)
            local da = find(cls, name)
            local vals = {}
            if not da then return nil end
            if cls == "CrabMeleeDA" then
                vals.meleeDamage = da.Damage
                for i, v in ipairs(numbers(cdoOf(da.ExplosionDamageAreaToSpawn))) do vals["area" .. i] = v end
                pcall(function()
                    local strike = cdoOf(da.ExplosionLineStrikeAction.StrikeToSpawn)
                    for i, v in ipairs(numbers(strike)) do vals["strike" .. i] = v end
                end)
            else
                local pda = da.ProjectileDA
                pcall(function() vals.debuffStack = pda.ExplosionDebuff.DebuffStack end)
                for _, f in ipairs({ "ExplosionDamageAreaToSpawn", "ExplosionBeamToSpawn", "AttachedBeamToSpawn" }) do
                    local c = nil
                    pcall(function() c = pda[f] end)
                    for i, v in ipairs(numbers(cdoOf(c))) do vals[f:sub(1, 12) .. i] = v end
                end
            end
            return vals
        end
        local function show(tag)
            for _, t in ipairs(TARGETS) do
                local v = read(t[1], t[2])
                local parts = {}
                for k, x in pairs(v or {}) do parts[#parts + 1] = k .. "=" .. tostring(x) end
                table.sort(parts)
                st.log(string.format("sidefx %s %s: %s", tag, t[2], v and table.concat(parts, " ") or "NOT LOADED"))
            end
        end
        step("sidefx: before", function()
            show("BEFORE")
            st.data.before = {}
            for _, t in ipairs(TARGETS) do st.data.before[t[2]] = read(t[1], t[2]) end
            local b = st.session.services.damage
            b:block("weapon"); b:block("melee"); b:block("ability")
            return 1
        end)
        step("sidefx: blocked", function()
            show("BLOCKED")
            for _, t in ipairs(TARGETS) do
                local v, before = read(t[1], t[2]), st.data.before[t[2]]
                if v and before then
                    local bad, had = {}, 0
                    for k, x in pairs(v) do
                        if type(before[k]) == "number" and before[k] ~= 0 then
                            had = had + 1
                            if x ~= 0 then bad[#bad + 1] = k .. "=" .. tostring(x) end
                        end
                    end
                    st:check(#bad == 0, "blocked: " .. t[2] .. "'s side effects are 0",
                        had == 0 and "nothing to zero" or (#bad == 0 and (had .. " values zeroed") or table.concat(bad, " ")))
                end
            end
            local b = st.session.services.damage
            b:unblock("weapon"); b:unblock("melee"); b:unblock("ability")
            return 1
        end)
        step("sidefx: restored", function()
            show("AFTER")
            for _, t in ipairs(TARGETS) do
                local v, before = read(t[1], t[2]), st.data.before[t[2]]
                if v and before then
                    local bad = {}
                    for k, x in pairs(before) do
                        if type(x) == "number" and v[k] ~= x then bad[#bad + 1] = k end   -- (object refs differ per read)
                    end
                    st:check(#bad == 0, "unblocked: " .. t[2] .. "'s values are back", table.concat(bad, " "))
                end
            end
            return { gotoEnd = true }
        end)
    end

    -- Damage key probe (debug_selftest_dmgkeys.txt): real gun / claw / ability presses at a lobby target
    -- dummy (a person or an outside script presses the keys), blocks off then on; NOTIFY lines show what hit.
    if st.dmgKeys then
        local function dummy()
            for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
                if valid(e) and e:GetClass():GetFName():ToString():find("TargetDummy", 1, true) then return e end
            end
        end
        local function face(dist)
            local d = dummy()
            if not d then return end
            local l = d:K2_GetActorLocation()
            st:pawn():K2_TeleportTo({ X = l.X - dist, Y = l.Y, Z = l.Z + 20 }, { Pitch = 0, Yaw = 0, Roll = 0 })
            pcall(function() st.gamestate.localController():SetControlRotation({ Pitch = -3, Yaw = 0, Roll = 0 }) end)
        end
        local function press(tag, key, ms, dist, wait)
            step(tag .. " " .. key, function()
                face(dist)
                st.probePhase = tag .. "-" .. key
                st.log(string.format("selftest: KEY %s %d", key, ms))
                return wait
            end)
        end
        local function round(tag)
            press(tag, "LMB", 1500, 600, 3.5)
            press(tag, "F", 120, 160, 1.5)
            press(tag, "F", 120, 160, 2)
            step(tag .. " which ability", function()
                pcall(function() st.log("probe: ability is " .. st:ps().AbilityDA.Name:ToString()) end)
                return 0
            end)
            press(tag, "G", 120, 350, 6)
            press(tag, "G", 400, 200, 6)
        end
        -- debug_selftest_modfx.txt: equip mods whose effects deal their own damage first, so the
        -- damage log (debug_damage_log.txt) shows how those hits arrive and what deals them.
        if st.modFx then
            step("give effect mods", function()
                local got = {}
                for _, n in ipairs({ "Bubble Shot", "Fire Strike", "Spark Shot", "Fireball Shot" }) do
                    if st.loadout:giveWeaponMod(n) then got[#got + 1] = n end
                end
                for _, n in ipairs({ "Fire Explosion", "Bubble Blast", "Crystal Strike" }) do
                    if st.loadout:giveMod("abilityMod", n) then got[#got + 1] = n end
                end
                for _, n in ipairs({ "Fire Claws", "Arcane Claws" }) do
                    if st.loadout:giveMod("meleeMod", n) then got[#got + 1] = n end
                end
                st.log("probe: gave " .. table.concat(got, ", "))
                return 1
            end)
        end
        round("OPEN")
        step("block all three", function()
            st.probePhase = nil
            local b = st.session.services.damage
            b:block("weapon"); b:block("melee"); b:block("ability")
            st.log("probe: weapon, melee and ability blocked")
            -- with effect mods on, let the first round's burn / arcane stacks run out first, so
            -- every hit after this is from the blocked round
            if st.modFx then
                st.log("probe: waiting 25 s for old stacks to run out")
                return 25
            end
            return 1
        end)
        round("BLOCKED")
        step("unblock", function()
            st.probePhase = nil
            local b = st.session.services.damage
            b:unblock("weapon"); b:unblock("melee"); b:unblock("ability")
            return { gotoEnd = true }
        end)
    end

    -- Controls mode (debug_selftest_controls.txt): an outside script presses the keys this asks
    -- for ("selftest: KEY <name> <ms>") into the game window; we measure what the crab did.
    if st.controlsOnly then
        local function keyTest(name, key, ms, measure)
            step(name .. " (press)", function()
                local pawn = st:pawn()
                local l = pawn:K2_GetActorLocation()
                local yaw = math.rad(st.gamestate.localController():GetControlRotation().Yaw)
                st.data.k = { x = l.X, y = l.Y, z = l.Z, fx = math.cos(yaw), fy = math.sin(yaw), maxZ = l.Z, samples = 0 }
                st.log(string.format("selftest: KEY %s %d", key, ms))
                return 0.2
            end)
            step(name, function()
                local k = st.data.k
                local l = st:pawn():K2_GetActorLocation()
                if l.Z > k.maxZ then k.maxZ = l.Z end
                k.samples = k.samples + 1
                if k.samples < 14 then return { again = 0.2 } end
                local dx, dy = l.X - k.x, l.Y - k.y
                local fwd = dx * k.fx + dy * k.fy
                local right = dx * -k.fy + dy * k.fx
                local ok, detail = measure(fwd, right, k.maxZ - k.z)
                st:check(ok, name, detail)
                return 1
            end, 20)
        end
        local function moved(fwd, right, up) return string.format("forward %.0f, right %.0f, up %.0f", fwd, right, up) end
        keyTest("W walks forward with no challenge (control: key presses reach the game)", "W", 1200,
            function(f, r, u) return f > 100, moved(f, r, u) end)
        keyTest("Space jumps with no challenge (control)", "SPACE", 150,
            function(f, r, u) return u > 40, moved(f, r, u) end)
        step("start a run with Rebind Purgatory + Grounded", function()
            st.session:setOn("rebind_purgatory", true)
            st.session:setOn("grounded", true)
            local newRun
            for _, p in ipairs(st:portals()) do
                if p:GetFName():ToString():find("NewRun", 1, true) then newRun = p end
            end
            st:pawn():ServerInteract(newRun)
            return 2
        end)
        step("wait for island 1 (controls)", function(state)
            if not (state.island >= 1 and state.matchState == "StartedIsland") then return { again = 1 } end
            return 5
        end, 90)
        keyTest("Rebind Purgatory: W walks backwards", "W", 1200,
            function(f, r, u) return f < -100, moved(f, r, u) end)
        keyTest("Rebind Purgatory: D walks left", "D", 1200,
            function(f, r, u) return r < -100, moved(f, r, u) end)
        keyTest("Grounded: Space doesn't jump", "SPACE", 150,
            function(f, r, u) return u < 25, moved(f, r, u) end)
        -- Backasswards' path (a blocked direction): swap Purgatory's claim for a blocked forward
        step("switch to a blocked forward (Backasswards)", function()
            local controls = st.session.services.controls
            controls:release("rebind_purgatory")
            controls:setMovement(OWNER, { blocked = { forward = true } })
            return 1.5
        end)
        keyTest("Backasswards: W does nothing", "W", 1200,
            function(f, r, u) return math.abs(f) < 50 and math.abs(r) < 50, moved(f, r, u) end)
        keyTest("Backasswards: S still walks backwards", "S", 1200,
            function(f, r, u) return f < -100, moved(f, r, u) end)
        step("controls done", function()
            st.session.services.controls:release(OWNER)
            return { gotoEnd = true }
        end)
    end

    step("start requirement blocks New Run", function()
        st.session:setOn("realist", true)
        local blockers = st.session:startBlockers()
        local newRun
        for _, p in ipairs(st:portals()) do
            if p:GetFName():ToString():find("NewRun", 1, true) then newRun = p end
        end
        st.data.newRun = newRun
        if not newRun then st:result("SKIP", "start requirement", "no New Run portal") return 1 end
        local weapon = "?"
        pcall(function() weapon = st.loadout:current().weapon.name end)
        if #blockers == 0 then
            st:result("SKIP", "start requirement", "Realist is met with " .. weapon .. " - can't test the block")
            st.session:setOn("realist", false)
            return 1
        end
        st:pawn():ServerInteract(newRun)
        return 3
    end)
    step("start requirement result", function(state)
        if st.session:isOn("realist") then
            st:check(state.islandType == "Lobby" and state.matchState ~= "PortalCountdown",
                "start requirement (Realist) keeps you in the lobby", state.islandType .. "/" .. state.matchState)
            st.session:setOn("realist", false)
        end
        return 1
    end)

    step("Spin Cycle gives its shots", function()
        local before = #st.loadout:weaponMods()
        local free = st.loadout:freeWeaponModSlots()
        if free < 2 then st:result("SKIP", "Spin Cycle give", "only " .. free .. " free weapon mod slots") return 1 end
        st.data.spinOn = st.session:setOn("spin_cycle", true)
        local names = {}
        for _, m in ipairs(st.loadout:weaponMods()) do names[m.name] = true end
        st:check(st.data.spinOn and names["Spiral Shot"] and names["Chaotic Shot"], "Spin Cycle gives Spiral + Chaotic Shot",
            string.format("weapon mods %d -> %d", before, #st.loadout:weaponMods()))
        st.data.modsBefore = before
        return 1
    end)
    step("Spin Cycle takes them back", function()
        if not st.data.spinOn then return 0 end
        st.session:setOn("spin_cycle", false)
        st:check(#st.loadout:weaponMods() == st.data.modsBefore, "Spin Cycle takes its shots back when switched off",
            string.format("weapon mods now %d (was %d)", #st.loadout:weaponMods(), st.data.modsBefore))
        return 1
    end)

    step("start a run with Aura Rizzler + Lady Luck", function()
        local a = st.session:setOn("no_attacks", true)
        local hasAura = false
        for _, p in ipairs(st.loadout:perks()) do if p.name == "Damage Aura" then hasAura = true end end
        st:check(a and hasAura, "Aura Rizzler gives Damage Aura when switched on", "perks " .. #st.loadout:perks())
        st.session:setOn("lady_luck", true)
        pcall(function() st.data.weaponBefore = st.loadout:current().weapon.name end)
        if not st.data.newRun then st:result("FAIL", "new run", "no New Run portal") return false end
        st:pawn():ServerInteract(st.data.newRun)
        return 2
    end)

    -- Island 1 ---------------------------------------------------------------
    step("wait for island 1", function(state)
        if not (state.islandType ~= "Lobby" and state.island >= 1 and state.matchState == "StartedIsland") then
            return { again = 1 }
        end
        st:result("PASS", "new run started", state.islandType .. " island " .. state.island)
        return 4
    end, 90)

    step("run start effects", function()
        local hasAura = false
        for _, p in ipairs(st.loadout:perks()) do if p.name == "Damage Aura" then hasAura = true end end
        st:check(hasAura, "Damage Aura is in your perks on island 1", "perks " .. #st.loadout:perks())
        local cur = {}
        pcall(function() cur = st.loadout:current() end)
        st:result("PASS", "Lady Luck loadout (check by eye)", string.format("weapon %s -> %s, ability %s, melee %s",
            tostring(st.data.weaponBefore), tostring(cur.weapon and cur.weapon.name),
            tostring(cur.ability and cur.ability.name), tostring(cur.melee and cur.melee.name)))
        if #st:rocks() == 0 then st:spawnRock() end
        st.worldRules:want(OWNER, "rocks")
        return 2.5
    end)

    step("rocks unbreakable while wanted", function()
        local rocks = st:rocks()
        if #rocks == 0 then st:result("SKIP", "rocks", "no health rocks on this island") return 0 end
        local r = rocks[1]
        local n = 0
        pcall(function() n = r.ImmuneDamageTypes:GetArrayNum() end)
        st:check(n >= 13, "rocks get every damage type as immune", n .. " immune types, " .. #rocks .. " rocks")
        st.data.rock = r
        st.data.rockHealth = rockHealth(r)
        st:hit(r, 100000, "Unblockable")   -- (Aura Rizzler blocks the gun's damage types; Unblockable isn't)
        return 1.5
    end)
    step("rock survived", function()
        local r = st.data.rock
        if not r then return 0 end
        local h = valid(r) and rockHealth(r) or nil
        st:check(valid(r) and h ~= nil and h > 0, "a protected rock survives big hits",
            string.format("health %s -> %s", tostring(st.data.rockHealth), tostring(h)))
        st.worldRules:remove(OWNER)
        return 2   -- the tick releases the rocks within a second
    end)
    step("rock breakable again", function()
        local r = st.data.rock
        if not valid(r) then return 0 end
        local n = r.ImmuneDamageTypes:GetArrayNum()
        st:check(n < 13, "rocks are restored when no challenge wants them", n .. " immune types")
        st:hit(r, 100000, "Unblockable")
        return 1.5
    end)
    step("rock breaks (control)", function()
        local r = st.data.rock
        if not r then return 0 end
        local h = valid(r) and rockHealth(r) or 0
        st:check(not valid(r) or (h or 0) <= 0, "an unprotected rock breaks from the same hit (proves the test hit works)",
            "health now " .. tostring(h))
        return 0.5
    end)

    step("rocks-only stop", function()
        if st.rocksOnly then return { gotoEnd = true } end
        return 0
    end)

    step("clear the island", function(state)
        if state.matchState == "ClearedIsland" then
            st:result("PASS", "island cleared", "island " .. state.island)
            return 3
        end
        for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
            if valid(e) and not e.bIsEliminated then st:hit(e, 10000000, "Unblockable") end
        end
        return { again = 0.75 }
    end, 90)

    step("chests", function()
        local tt = {}
        for _, t in ipairs(st.worldGame:view().totems()) do tt[#tt + 1] = t.totemType .. " cost " .. t.cost end
        st:result("PASS", "totems read", #tt > 0 and table.concat(tt, ", ") or "none on this island")
        local chests = {}
        for _, c in ipairs(FindAllOf("CrabChest") or {}) do
            if valid(c) then chests[#chests + 1] = c end
        end
        st.data.chests = chests
        st:result(#chests > 0 and "PASS" or "SKIP", "chests found", #chests)
        return 0.5
    end)

    step("chest lock", function()
        local c = st.data.chests[1]
        if not c then return 0 end
        st:teleportNear(c)
        st.worldRules:add(OWNER, worldrules.lockKinds("Selftest: chests locked", { chest = true }))
        st.data.chestBefore = c.SpawnedPickups:GetArrayNum()
        st:pawn():ServerInteract(c)
        return 2
    end)
    step("chest lock result", function()
        local c = st.data.chests[1]
        if not c then return 0 end
        local n = valid(c) and c.SpawnedPickups:GetArrayNum() or -1
        st:check(n == st.data.chestBefore, "a locked chest doesn't open", "spawned pickups " .. st.data.chestBefore .. " -> " .. n)
        st:clearRules()
        st:pawn():ServerInteract(c)
        return 3
    end)
    step("chest opens when allowed", function()
        local c = st.data.chests[1]
        if not c then return 0 end
        local list = {}
        pcall(function()
            c.SpawnedPickups:ForEach(function(_, e) local p = e:get() if valid(p) then list[#list + 1] = p end end)
        end)
        st:check(#list > 0, "an allowed chest opens", #list .. " items spilled")
        st.data.items = list
        return 0.5
    end)

    step("take + salvage blocked on a locked item", function()
        local p = st.data.items and st.data.items[1]
        if not p then st:result("SKIP", "item locks", "no chest items") return 0 end
        local facts = st.items:factsFor(p, "Arena")
        st.data.itemName = facts and facts.name or "?"
        st.itemRules:add(OWNER, "Selftest", function() return "locked" end)
        st.data.inv = st:inventoryCount()
        st.data.cry = st:crystals()
        st:teleportNear(p)
        st:pawn():ServerInteract(p)
        st:pawn():ServerSalvage(p)
        return 1.5
    end)
    step("locked item result", function()
        local p = st.data.items and st.data.items[1]
        if not p then return 0 end
        st:check(not isGone(p) and st:inventoryCount() == st.data.inv, "a locked item can't be taken or salvaged",
            string.format("%s still there: %s, inventory %d -> %d, crystals %d -> %d", st.data.itemName, tostring(not isGone(p)),
                st.data.inv, st:inventoryCount(), st.data.cry, st:crystals()))
        st.itemRules:remove(OWNER)
        st.itemRules:add(OWNER, "Selftest", function() return "salvage" end)
        st:pawn():ServerInteract(p)
        return 1.5
    end)
    step("salvage-only take blocked", function()
        local p = st.data.items and st.data.items[1]
        if not p then return 0 end
        st:check(not isGone(p) and st:inventoryCount() == st.data.inv, "a salvage-only item can't be taken",
            "inventory " .. st:inventoryCount())
        st.data.cry = st:crystals()
        st:pawn():ServerSalvage(p)
        return 1.5
    end)
    step("salvage-only salvage works", function()
        local p = st.data.items and st.data.items[1]
        if not p then return 0 end
        st:check(isGone(p), "a salvage-only item can be salvaged",
            string.format("gone: %s, crystals %d -> %d", tostring(isGone(p)), st.data.cry, st:crystals()))
        st.itemRules:remove(OWNER)
        return 1
    end)
    -- Chests whose loot is still there: unopened (nothing spawned yet) or with an item left.
    local function chestsWithLoot()
        local n = 0
        for _, c in ipairs(st.data.chests or {}) do
            if valid(c) then
                local spawned, left = 0, 0
                pcall(function() c.SpawnedPickups:ForEach(function(_, e)
                    spawned = spawned + 1
                    if not isGone(e:get()) then left = left + 1 end
                end) end)
                if spawned == 0 or left > 0 then n = n + 1 end
            end
        end
        return n
    end
    step("portals appear after the reward is taken", function()
        local parts = {}
        for _, p in ipairs(st.worldGame:view().portals()) do parts[#parts + 1] = p.dest .. "/" .. p.pool end
        if #parts == 0 then
            st.data.portalWait = (st.data.portalWait or 0) + 1
            if st.data.portalWait < 8 then return { again = 1 } end
            -- Portals wait for every reward chest; on an island with more chests than the test empties
            -- here, they only come once auto-loot (below) has emptied the rest.
            local loot = chestsWithLoot()
            st:result(loot > 1 and "SKIP" or "FAIL", "portals appear after the reward is taken",
                string.format("no portals after 8 s, %d chest(s) still holding loot", loot))
            return 0.5
        end
        st:result("PASS", "portals read", table.concat(parts, ", "))
        return 0.5
    end, 20)

    -- Auto-loot probe on the second chest: log what auto-loot does over 4 s with everything locked.
    step("auto-loot probe start", function()
        local c = st.data.chests[2]
        if not valid(c) then st:result("SKIP", "auto-loot probe", "no second chest") return 0 end
        st:teleportNear(c)
        st.itemRules:add(OWNER, "Selftest", function() return "locked" end)
        st.data.inv = st:inventoryCount()
        st.data.probeT = 0
        st.log(string.format("probe: before - chest spawned %d, ChestsToAutoLoot %d, inventory %d",
            c.SpawnedPickups:GetArrayNum(), st:pawn().ChestsToAutoLoot:GetArrayNum(), st:inventoryCount()))
        st:pawn():ServerAutoLoot()
        st.log(string.format("probe: right after - chest spawned %d, ChestsToAutoLoot %d, inventory %d",
            c.SpawnedPickups:GetArrayNum(), st:pawn().ChestsToAutoLoot:GetArrayNum(), st:inventoryCount()))
        return 0.25
    end)
    step("auto-loot probe", function()
        local c = st.data.chests[2]
        if not valid(c) or st.data.probeT == nil then return 0 end
        st.data.probeT = st.data.probeT + 1
        local items = {}
        pcall(function() c.SpawnedPickups:ForEach(function(_, e) local p = e:get()
            items[#items + 1] = valid(p) and (p.bIsPickupDeactivated and "off" or "on") or "gone" end) end)
        st.log(string.format("probe: t=%.2f chest spawned %d [%s], ChestsToAutoLoot %d, inventory %d", st.data.probeT * 0.25,
            c.SpawnedPickups:GetArrayNum(), table.concat(items, ","), st:pawn().ChestsToAutoLoot:GetArrayNum(), st:inventoryCount()))
        if st.data.probeT < 16 then return { again = 0.25 } end
        local items = {}
        pcall(function() c.SpawnedPickups:ForEach(function(_, e) local p = e:get() if valid(p) then items[#items + 1] = p end end) end)
        st:check(st:inventoryCount() == st.data.inv and #items > 0, "auto-loot opens the chest but takes nothing while everything is locked",
            string.format("inventory %d -> %d, chest items %d", st.data.inv, st:inventoryCount(), #items))
        st.itemRules:remove(OWNER)
        -- control: a priority that prefers the LAST item locks the others; auto-loot must take that one
        local last = items[#items]
        if last then
            st.data.preferred = last
            st.itemRules:addPriority(OWNER, "Selftest: last first", function(item) return item.name == (st.items:factsFor(last, "Arena") or {}).name end)
            st.data.inv = st:inventoryCount()
            st.data.lootChests = chestsWithLoot()   -- auto-loot takes one item from each
            st:pawn():ServerAutoLoot()
        end
        return 3
    end, 30)
    step("auto-loot takes the allowed item", function()
        local p = st.data.preferred
        if not p then return 0 end
        local chests = st.data.lootChests or 1
        st:check(isGone(p) and st:inventoryCount() == st.data.inv + chests, "auto-loot takes the item you're allowed to take",
            string.format("preferred taken: %s, inventory %d -> %d (%d chest(s) with loot, one item each)",
                tostring(isGone(p)), st.data.inv, st:inventoryCount(), chests))
        st.data.freeDone = true
        st.itemRules:remove(OWNER)
        return 0.5
    end)

    step("drop blocked", function()
        local perk
        for _, p in ipairs(st.loadout:perks()) do perk = p end
        if not perk then st:result("SKIP", "drop lock", "no perk to drop") return 0 end
        st.data.dropPerk = perk
        st.data.perks = #st.loadout:perks()
        st.worldRules:block(OWNER, "drop", "Selftest: no dropping")
        local ok, err = pcall(function() st:pawn():ServerDropPickup(perk.da, { Level = 1 }) end)
        if not ok then st:result("SKIP", "drop lock", "couldn't call drop: " .. tostring(err)) st.data.dropPerk = nil end
        return 1.5
    end)
    step("drop result", function()
        if not st.data.dropPerk then st.worldRules:remove(OWNER) return 0 end
        st:check(#st.loadout:perks() == st.data.perks, "dropping is blocked", "perks " .. st.data.perks .. " -> " .. #st.loadout:perks())
        st.worldRules:remove(OWNER)
        return 0.5
    end)

    step("portal lock", function()
        local portals = st:portals()
        if #portals == 0 then st:result("FAIL", "portal lock", "no portals after the clear") return 0 end
        st.data.portal = portals[1]
        st.worldRules:add(OWNER, function(target) if target.kind == "portal" then return "Selftest: portals locked" end end)
        st:pawn():ServerInteract(portals[1])
        return 2
    end)
    step("portal lock result", function(state)
        if not st.data.portal then return 0 end
        st:check(state.matchState ~= "PortalCountdown", "a locked portal can't be entered", state.matchState)
        st.worldRules:remove(OWNER)
        -- priority with the real pools: prefer the first portal's pool, try a portal with a different pool
        local facts = st.worldGame:portalFacts(st.data.portal)
        local other
        for _, p in ipairs(st:portals()) do
            local f = st.worldGame:portalFacts(p)
            if f.pool ~= facts.pool then other = p end
        end
        if not other then st:result("SKIP", "portal priority", "every portal has pool " .. facts.pool) return 0.5 end
        st.worldRules:add(OWNER, worldrules.portalPriority("Selftest: " .. facts.pool .. " first",
            function(f) return f.pool == facts.pool end))
        st.data.otherPortal = other
        st:pawn():ServerInteract(other)
        return 2
    end)
    step("portal priority result", function(state)
        if not st.data.otherPortal then return 0 end
        st:check(state.matchState ~= "PortalCountdown", "portal priority locks the other portals (real loot pools)", state.matchState)
        st.worldRules:remove(OWNER)
        return 0.5
    end)

    -- Later islands: keep going until rocks, totems, a shop, Button-Masher and the free-take /
    -- auto-loot checks have all had a chance (up to island 10).
    local function pending()
        local d = st.data
        return not (d.rocksDone and d.totemDone and d.shopDone and d.bmDone and d.freeDone)
    end

    step("next portal", function(state)
        st:clearRules()
        st.worldRules:remove(OWNER .. "_bm")
        if not pending() or state.island >= 10 then
            st:result("PASS", "stopping", string.format("island %d, still untested: %s%s%s%s%s", state.island,
                st.data.rocksDone and "" or "rocks ", st.data.totemDone and "" or "totems ",
                st.data.shopDone and "" or "shop ", st.data.bmDone and "" or "button-masher ",
                st.data.freeDone and "" or "free-take/auto-loot"))
            return { gotoEnd = true }
        end
        local portals = st:portals()
        if #portals == 0 then
            st.data.portalWait = (st.data.portalWait or 0) + 1
            if st.data.portalWait > 25 then
                st:result("FAIL", "next portal", "no portals appeared on island " .. state.island)
                return { gotoEnd = true }
            end
            return { again = 1 }
        end
        st.data.portalWait = 0
        -- Prefer a shop (until tested), then islands the test can clear by killing enemies.
        local function score(p)
            local dest = st.worldGame:portalFacts(p).dest
            if dest == "Shop" and not st.data.shopDone then return 3 end
            if dest == "Arena" or dest == "Horde" or dest == "Elite" then return 2 end
            if dest == "Parkour" or dest == "Demolition" then return 0 end
            return 1
        end
        local pick = portals[1]
        for _, p in ipairs(portals) do
            if score(p) > score(pick) then pick = p end
        end
        st.data.lastIsland = state.island
        st:pawn():ServerInteract(pick)
        return 2
    end, 30)

    step("island arrived", function(state)
        if state.island <= (st.data.lastIsland or 0) or
            not (state.matchState == "StartedIsland" or state.matchState == "ClearedIsland") then
            return { again = 1 }
        end
        st:result("PASS", "island reached", state.islandType .. " island " .. state.island .. " (" .. state.matchState .. ")")
        local kinds = {}
        for _, d in ipairs(FindAllOf("CrabDestructible") or {}) do
            if valid(d) then
                local n = d:GetClass():GetFName():ToString()
                kinds[n] = (kinds[n] or 0) + 1
            end
        end
        local parts = {}
        for n, c in pairs(kinds) do parts[#parts + 1] = n .. " x" .. c end
        st.log("selftest: destructibles here: " .. (#parts > 0 and table.concat(parts, ", ") or "none"))
        return 3
    end, 60)

    step("rocks", function(state)
        if st.data.rocksDone then return 0 end
        local rocks = st:rocks()
        if #rocks == 0 then return 0 end
        st.data.rocksDone = true
        st.worldRules:want(OWNER, "rocks")
        st.data.rock = rocks[1]
        return 2.5
    end)
    step("rock hit while protected", function()
        local r = st.data.rock
        if not (r and st.worldRules:wants("rocks")) then return 0 end
        local n = 0
        pcall(function() n = r.ImmuneDamageTypes:GetArrayNum() end)
        st:check(n >= 13, "rocks get every damage type as immune", n .. " immune types")
        st.data.rockHealth = rockHealth(r)
        st:hit(r, 100000, "Unblockable")
        return 1.5
    end)
    step("rock survived", function()
        local r = st.data.rock
        if not (r and st.worldRules:wants("rocks")) then return 0 end
        local h = valid(r) and rockHealth(r) or nil
        st:check(valid(r) and h ~= nil and h > 0, "a protected rock survives a huge hit",
            string.format("health %s -> %s", tostring(st.data.rockHealth), tostring(h)))
        st.worldRules:remove(OWNER)
        return 2
    end)
    step("rock released", function()
        local r = st.data.rock
        if not valid(r) or st.data.rockReleased then return 0 end
        st.data.rockReleased = true
        st:check(r.ImmuneDamageTypes:GetArrayNum() < 13, "rocks are restored when no challenge wants them",
            r.ImmuneDamageTypes:GetArrayNum() .. " immune types")
        st:hit(r, 100000, "Unblockable")
        return 1.5
    end)
    step("rock breaks (control)", function()
        local r = st.data.rock
        if not r or st.data.rockControl then return 0 end
        st.data.rockControl = true
        local h = valid(r) and rockHealth(r) or 0
        st:check(not valid(r) or (h or 0) <= 0, "an unprotected rock breaks from the same hit (the test hit is real)",
            "health now " .. tostring(h))
        return 0.5
    end)

    step("totems", function()
        if st.data.totemDone then return 0 end
        local totem
        for _, tt in ipairs(FindAllOf("CrabTotem") or {}) do
            if valid(tt) and not tt.bIsExploded and (tonumber(tt.Cost) or 0) <= st:crystals() then totem = tt end
        end
        if not totem then return 0 end
        st.data.totemDone = true
        st.data.totem = totem
        st:teleportNear(totem)
        st.worldRules:add(OWNER, worldrules.lockKinds("Selftest: totems locked", { totem = true }))
        st.data.cry = st:crystals()
        st:pawn():ServerInteract(totem)
        return 2
    end)
    step("totem lock result", function()
        local tt = st.data.totem
        if not tt or st.data.totemChecked then return 0 end
        st.data.totemChecked = true
        local f = st.worldGame:totemFacts(tt)
        st:check(valid(tt) and not tt.bIsExploded, "a locked totem can't be used",
            string.format("%s totem (cost %d): used %s, crystals %d -> %d", f.totemType, f.cost, tostring(tt.bIsExploded),
                st.data.cry, st:crystals()))
        st.worldRules:remove(OWNER)
        st:pawn():ServerInteract(tt)
        return 2.5
    end)
    step("totem allowed (control)", function()
        local tt = st.data.totem
        if not tt or st.data.totemControl then return 0 end
        st.data.totemControl = true
        local used = not valid(tt) or tt.bIsExploded == true or st:crystals() ~= st.data.cry
        st:result(used and "PASS" or "SKIP", "an allowed totem works (control)",
            "used: " .. tostring(used) .. " (some totems need more than one press or a choice)")
        return 0.5
    end)

    step("shop", function(state)
        if st.data.shopDone or state.islandType ~= "Shop" then return 0 end
        local best, bestCost
        for _, p in ipairs(st:availablePickups()) do
            local c = st.worldGame:pickupCost(p)
            if c > 0 and st.worldGame:pickupCurrency(p) == "Crystal" and c <= st:crystals() and (not bestCost or c < bestCost) then
                best, bestCost = p, c
            end
        end
        if not best then st:result("SKIP", "shop", "nothing affordable (" .. st:crystals() .. " crystals)") st.data.shopDone = true return 0 end
        st.data.shopDone = true
        st.data.shopItem = best
        st.data.cry = st:crystals()
        st:teleportNear(best)
        st.worldRules:add(OWNER, worldrules.lockPaid("Selftest: no spending"))
        st:pawn():ServerInteract(best)
        return 2
    end)
    step("shop lock result", function()
        local p = st.data.shopItem
        if not p or st.data.shopChecked then return 0 end
        st.data.shopChecked = true
        st:check(not isGone(p) and st:crystals() == st.data.cry, "a locked shop item can't be bought (Miser)",
            string.format("crystals %d -> %d", st.data.cry, st:crystals()))
        st.worldRules:remove(OWNER)
        st:pawn():ServerInteract(p)
        return 2
    end)
    step("shop buy (control)", function()
        local p = st.data.shopItem
        if not p or st.data.shopControl then return 0 end
        st.data.shopControl = true
        st:check(isGone(p) or st:crystals() < st.data.cry, "an allowed shop item can be bought (control)",
            string.format("crystals %d -> %d", st.data.cry, st:crystals()))
        return 0.5
    end)

    step("arm Button-Masher", function(state)
        if st.data.bmDone or state.matchState ~= "StartedIsland" or state.islandType == "Shop" then return 0 end
        st.data.bmArmed = true
        st.data.bmBefore = st.worldGame.autoLoots or 0
        st.worldRules:want(OWNER .. "_bm", "autoloot")
        return 0
    end)

    step("clear", function(state)
        if state.matchState == "ClearedIsland" or state.islandType == "Shop" then st.data.clearTries = 0 return 3 end
        if state.matchState ~= "StartedIsland" then return { again = 1 } end
        local alive, names = 0, {}
        for _, e in ipairs(FindAllOf("CrabEnemyC") or {}) do
            if valid(e) and not e.bIsEliminated then
                alive = alive + 1
                if #names < 4 then names[#names + 1] = e:GetClass():GetFName():ToString() end
                st:hit(e, 10000000, "Unblockable")
            end
        end
        if state.islandType == "Demolition" then
            -- the targets are destructibles (not the health rocks)
            for _, d in ipairs(FindAllOf("CrabDestructible") or {}) do
                if valid(d) and not d:GetClass():GetFName():ToString():find("HealthRock", 1, true) then
                    st:hit(d, 10000000, "Unblockable")
                end
            end
        end
        st.data.clearTries = (st.data.clearTries or 0) + 1
        if st.data.clearTries % 20 == 0 then
            st.log(string.format("selftest: %s island %d still %s, %d enemies alive (%s)", state.islandType, state.island,
                state.matchState, alive, table.concat(names, ", ")))
        end
        return { again = 0.75 }
    end, 120)

    step("Button-Masher result", function()
        if not st.data.bmArmed or st.data.bmDone then return 0 end
        if (st.worldGame.autoLoots or 0) < st.data.bmBefore + 1 then
            st.data.bmWait = (st.data.bmWait or 0) + 1
            if st.data.bmWait < 10 then return { again = 1 } end
        end
        st.data.bmDone = true
        st:check((st.worldGame.autoLoots or 0) > st.data.bmBefore, "Button-Masher auto-loots after a clear",
            string.format("%d auto-loots", (st.worldGame.autoLoots or 0) - st.data.bmBefore))
        st.worldRules:remove(OWNER .. "_bm")
        return 0.5
    end, 20)

    step("take the rewards (portals need it)", function()
        if #st:portals() > 0 then return 0 end
        st:clearRules()
        local opened = 0
        for _, c in ipairs(FindAllOf("CrabChest") or {}) do
            if valid(c) and c.SpawnedPickups:GetArrayNum() == 0 then st:pawn():ServerInteract(c) opened = opened + 1 end
        end
        return opened > 0 and 2.5 or 0
    end)
    step("salvage one reward per chest", function()
        if #st:portals() > 0 then return 0 end
        for _, c in ipairs(FindAllOf("CrabChest") or {}) do
            if valid(c) then
                local first
                pcall(function() c.SpawnedPickups:ForEach(function(_, e) local p = e:get()
                    if not first and valid(p) and not p.bIsPickupDeactivated then first = p end end) end)
                if first then st:pawn():ServerSalvage(first) end
            end
        end
        return 2
    end)

    step("second chest: auto-loot filter + free take", function()
        if st.data.freeDone then return 0 end
        local chest
        for _, c in ipairs(FindAllOf("CrabChest") or {}) do
            if valid(c) and c.SpawnedPickups:GetArrayNum() == 0 then chest = c end
        end
        if not chest then return 0 end
        st.data.chest2 = chest
        st:teleportNear(chest)
        st:pawn():ServerInteract(chest)
        return 3
    end)
    step("auto-loot with everything locked", function()
        local c = st.data.chest2
        if not c or st.data.freeDone then return 0 end
        local list = {}
        pcall(function() c.SpawnedPickups:ForEach(function(_, e) local p = e:get() if valid(p) then list[#list + 1] = p end end) end)
        if #list == 0 then return 0 end
        st.data.items2 = list
        st.itemRules:add(OWNER, "Selftest", function() return "locked" end)
        st.data.inv = st:inventoryCount()
        st:pawn():ServerAutoLoot()
        return 2
    end)
    step("auto-loot result", function()
        local list = st.data.items2
        if not list or st.data.freeDone then return 0 end
        local still = 0
        for _, p in ipairs(list) do if not isGone(p) then still = still + 1 end end
        st:check(still == #list and st:inventoryCount() == st.data.inv, "auto-loot leaves locked items alone",
            still .. "/" .. #list .. " still there")
        st.itemRules:remove(OWNER)
        st.data.inv = st:inventoryCount()
        st:pawn():ServerInteract(list[1])
        return 2
    end)
    step("free take result", function()
        local list = st.data.items2
        if not list or st.data.freeDone then return 0 end
        st.data.freeDone = true
        st:check(isGone(list[1]), "an allowed item can be taken (nothing blocks normal play)",
            string.format("inventory %d -> %d", st.data.inv, st:inventoryCount()))
        return 0.5
    end)

    step("loop", function() return { jump = "next portal" } end)

    self.steps = S
end

function Selftest:tick(state, now)
    if self.done then return end
    if now < self.waitUntil then return end
    local s = self.steps[self.i]
    if not s then
        self.done = true
        if not self.promptTest then self:clearRules() end   -- (prompt test: keep it for the screenshot)
        self.log(string.format("SELFTEST DONE %d pass / %d fail / %d skip", self.counts.PASS, self.counts.FAIL, self.counts.SKIP))
        return
    end
    self.stepStarted = self.stepStarted or now
    -- the test doesn't fight back: keep the player alive
    pcall(function() local pawn = self:pawn() if pawn then pawn.bIsInvulnerable = true end end)
    local ok, r = pcall(s.fn, state)
    if not ok then
        self:result("FAIL", s.name, "error: " .. tostring(r))
        r = 0.5
    end
    if r == false or (type(r) == "table" and r.gotoEnd) then
        self.i, self.stepStarted = #self.steps + 1, nil
        return
    end
    if type(r) == "table" and r.jump then
        for idx, step in ipairs(self.steps) do
            if step.name == r.jump then self.i = idx end
        end
        self.stepStarted = nil
        self.waitUntil = now + 0.5
        return
    end
    if type(r) == "table" and r.again then
        if now - self.stepStarted > s.deadline then
            self:result("FAIL", s.name, "timed out after " .. s.deadline .. " s")
            self.i, self.stepStarted = self.i + 1, nil
        end
        self.waitUntil = now + r.again
        return
    end
    self.i, self.stepStarted = self.i + 1, nil
    self.waitUntil = now + (tonumber(r) or 0)
end

return selftest
