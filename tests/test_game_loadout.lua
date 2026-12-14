-- game/loadout.lua against fake UE objects (no game needed): unlock filtering, enemy-weapon
-- exclusion, weapon mod give / remove through a TArray that grows like UE4SS 4.0's.
local t = require("lib.t")

local function obj(path, fields)
    local o = fields or {}
    o.IsValid = function() return true end
    o.GetFullName = function() return path end
    o.GetAddress = function() return path end
    return o
end

local function fstring(s) return { ToString = function() return s end } end

local function da(class, path, name, extra)
    local o = obj(class .. " " .. path, extra)
    o.Name = fstring(name)
    return o
end

-- TArray: touching #arr + 1 appends one zeroed element.
local function tarray(items, make)
    local data = {}
    for i, v in ipairs(items) do data[i] = v end
    return setmetatable({}, {
        __len = function() return #data end,
        __index = function(_, i)
            if type(i) == "number" and i == #data + 1 then data[i] = make() end
            return data[i]
        end,
    }), data
end

local function modEntry(d) return { WeaponModDA = d, InventoryInfo = { Level = 1 } } end
local function zeroMod() return { WeaponModDA = nil, InventoryInfo = { Level = 0 } } end

local function setup()
    local W = {
        rifle = da("CrabWeaponDA", "/Game/W/DA_Weapon_AutoRifle", "Auto Rifle",
            { bRequiresUnlock = false, ProjectileDA = obj("p", { Speed = 75000 }) }),
        minigun = da("CrabWeaponDA", "/Game/W/DA_Weapon_Minigun", "Minigun",
            { bRequiresUnlock = true, ProjectileDA = obj("p", { Speed = 50000 }) }),
        wand = da("CrabWeaponDA", "/Game/W/DA_Weapon_ArcaneWand", "Arcane Wand",
            { bRequiresUnlock = true, ProjectileDA = obj("p", { Speed = 6500 }) }),
        enemy = da("CrabWeaponDA", "/Game/E/DA_Weapon_SniperCrab", "Default Name", { bRequiresUnlock = true }),
        cdo = da("CrabWeaponDA", "/Script/CrabChampions.Default__CrabWeaponDA", "", {}),
    }
    local spiral = da("CrabWeaponModDA", "/Game/M/DA_WeaponMod_SpiralShot", "Spiral Shot", { PickupTag = 0, WeaponModType = 6 })
    local fire = da("CrabWeaponModDA", "/Game/M/DA_WeaponMod_FireShot", "Fire Shot", { PickupTag = 7, LootPool = 3, WeaponModType = 37 })
    local unlockedWeapons = tarray({ W.wand }, function() return nil end)
    local gi = obj("GI", { bDebugUnlockAllContent = false,
        SG = obj("SG", { UnlockedWeapons = unlockedWeapons, WeaponDA = W.rifle, AbilityDA = nil, MeleeDA = nil }) })
    local mods, modData = tarray({ modEntry(fire) }, zeroMod)
    local env = { calls = {} }
    local ps = obj("PS", { WeaponDA = W.rifle, NumWeaponModSlots = 3, WeaponMods = mods })
    ps.OnRep_Inventory = function() env.calls[#env.calls + 1] = "OnRep" end
    ps.ServerEquipInventory = function(_, w, a, m) env.calls[#env.calls + 1] = { "equip", w, a, m } end
    ps.ServerRemoveWeaponMod = function(_, modType)
        for i = #modData, 1, -1 do
            if modData[i].WeaponModDA and modData[i].WeaponModDA.WeaponModType == modType then table.remove(modData, i) end
        end
    end
    local pc = obj("PC", { PlayerState = ps })
    FindAllOf = function(class)
        if class == "CrabWeaponDA" then return { W.rifle, W.minigun, W.wand, W.enemy, W.cdo } end
        if class == "CrabWeaponModDA" then return { fire } end
        return {}
    end
    FindFirstOf = function(class) if class == "CrabGI" then return gi end end
    StaticFindObject = function(path) if path:find("SpiralShot", 1, true) then return spiral end end
    LoadAsset = function() return nil end
    local gamestate = {
        localController = function() return pc end,
        enumName = function(enum, v)
            if enum == "ECrabLootPool" then return ({ [0] = "None", [3] = "Elemental" })[v] or "#" .. tostring(v) end
            return ({ [0] = "None", [7] = "Fire" })[v] or "#" .. tostring(v)
        end,
    }
    local logs = {}
    package.loaded["game.loadout"] = nil
    env.loadout = require("game.loadout").new { gamestate = gamestate, log = function(s) logs[#logs + 1] = s end }
    env.W, env.gi, env.ps, env.modData, env.logs = W, gi, ps, modData, logs
    return env
end

t.test("weapon candidates: player weapons only, unlocked = no unlock needed or in the save's list", function()
    local env = setup()
    local list = env.loadout:candidates("weapon")
    local got = {}
    for _, e in ipairs(list) do got[#got + 1] = { e.name, e.unlocked, e.speed } end
    t.eq(got, { { "Arcane Wand", true, 6500 }, { "Auto Rifle", true, 75000 }, { "Minigun", false, 50000 } })
end)

t.test("debug unlock-all counts everything as unlocked", function()
    local env = setup()
    env.gi.bDebugUnlockAllContent = true
    for _, e in ipairs(env.loadout:candidates("weapon")) do t.eq(e.unlocked, true, e.name) end
end)

t.test("an unreadable save game counts everything as unlocked and says so once", function()
    local env = setup()
    env.gi.SG = nil
    for _, e in ipairs(env.loadout:candidates("weapon")) do t.eq(e.unlocked, true, e.name) end
    env.loadout:candidates("weapon")
    local n = 0
    for _, l in ipairs(env.logs) do if l:find("can't read the save game", 1, true) then n = n + 1 end end
    t.eq(n, 1)
end)

t.test("weapon mods, free slots, give and remove", function()
    local env = setup()
    local l = env.loadout
    t.eq(l:weaponMods()[1].name, "Fire Shot")
    t.eq(l:weaponMods()[1].tag, "Fire")
    t.eq(l:weaponMods()[1].lootPool, "Elemental")
    t.eq(l:freeWeaponModSlots(), 2)
    t.eq(l:giveWeaponMod("Spiral Shot"), true)
    t.eq(#env.modData, 2)
    t.eq(env.modData[2].WeaponModDA.Name:ToString(), "Spiral Shot")
    t.eq(env.modData[2].InventoryInfo.Level, 1)
    t.eq(l:freeWeaponModSlots(), 1)
    t.eq(l:giveWeaponMod("Nope Shot"), false)
    t.eq(l:removeWeaponMod("Spiral Shot"), true)
    t.eq(#env.modData, 1)
    t.eq(l:removeWeaponMod("Spiral Shot"), false)
end)

-- An entry whose WeaponModDA write is dropped the first `drops` times.
local function flaky(drops)
    local raw = { InventoryInfo = { Level = 0 } }
    return setmetatable({}, {
        __index = raw,
        __newindex = function(_, k, v)
            if k == "WeaponModDA" and drops > 0 then drops = drops - 1 return end
            raw[k] = v
        end,
    })
end

t.test("a give that doesn't stick is retried on the same entry", function()
    local env = setup()
    env.modData[2] = nil
    local entry = flaky(2)
    local mods = env.ps.WeaponMods
    getmetatable(mods).__index = function(_, i)
        if i == #env.modData + 1 then env.modData[i] = entry end
        return env.modData[i]
    end
    t.eq(env.loadout:giveWeaponMod("Spiral Shot"), true)
    t.eq(#env.modData, 2)
    t.eq(env.modData[2].WeaponModDA.Name:ToString(), "Spiral Shot")
    t.ok(env.logs[#env.logs]:find("try 3", 1, true), env.logs[#env.logs])
end)

t.test("a give that never sticks gives up after 3 tries with a single blank entry", function()
    local env = setup()
    local entry = flaky(99)
    getmetatable(env.ps.WeaponMods).__index = function(_, i)
        if i == #env.modData + 1 then env.modData[i] = entry end
        return env.modData[i]
    end
    t.eq(env.loadout:giveWeaponMod("Spiral Shot"), false)
    t.eq(#env.modData, 2, "no second blank entry")
    t.ok(env.logs[#env.logs]:find("did not stick after 3 tries", 1, true), env.logs[#env.logs])
    t.eq(#env.calls, 0, "no inventory refresh for a failed give")
end)

t.test("equip passes the target's assets and keeps unset slots", function()
    local env = setup()
    env.loadout:equip({ weapon = { da = env.W.minigun } })
    local call = env.calls[#env.calls]
    t.eq(call[1], "equip")
    t.ok(call[2] == env.W.minigun)
    t.eq(env.loadout:current().weapon.name, "Auto Rifle")
end)

t.test("current() is nil without a player (no error)", function()
    local env = setup()
    env.loadout.gamestate.localController = function() return nil end
    local ok, cur = pcall(env.loadout.current, env.loadout)
    t.eq(ok, true, tostring(cur))
    t.eq(cur, nil)
end)

t.test("equip() without a player reports the failure (an error the loadout job logs)", function()
    local env = setup()
    env.loadout.gamestate.localController = function() return nil end
    local ok = pcall(env.loadout.equip, env.loadout, { weapon = env.W.rifle })
    t.eq(ok, false)
end)

t.test("a relic that isn't loaded is loaded by package path, then fetched by object path", function()
    local env = setup()
    local relic = da("CrabRelicDA", "/Game/Blueprint/Pickup/Relic/Greed/DA_Relic_MegaGreed", "Mega Greed")
    local loadedPackages = {}
    StaticFindObject = function(path)
        if path:find("DA_Relic_MegaGreed.DA_Relic_MegaGreed", 1, true) and loadedPackages[path:match("^(.-)%.")] then
            return relic
        end
    end
    -- what UE4SS may hand back for a package path: the package, a valid object that isn't the relic
    LoadAsset = function(path)
        loadedPackages[path] = true
        return obj("Package " .. path)
    end
    t.eq(env.loadout:findRelicDA("Mega Greed"), relic)
end)

return t.run()
