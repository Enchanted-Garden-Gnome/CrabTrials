-- Lady Luck, Gangster, Spin Cycle, Crab Bender and Teflon with fake game services.
local t = require("lib.t")
local config = require("config")
local registry = require("core.registry")
local itemrules = require("core.itemrules")
local worldrules = require("core.worldrules")
local watchers = require("core.watchers")
-- What the session does: a challenge's loadout requirement + canStart, and activate + its loadout lock.
local session = require("core.session")

local function load(id)
    local logs = {}
    local list = registry.load({ id }, require, function(s) logs[#logs + 1] = s end)
    t.eq(logs, {}, id .. " loads cleanly")
    return list[1]
end

local function e(name, extra)
    local x = { key = "DA_" .. name, name = name, unlocked = true }
    for k, v in pairs(extra or {}) do x[k] = v end
    return x
end

-- Fake services; env.* records what the challenge did.
local function newEnv(opts)
    opts = opts or {}
    local env = { logs = {}, notes = {}, wants = {}, meter = nil, kills = 0, stopped = 0 }
    env.mods = opts.mods or {}
    env.freeSlots = opts.freeSlots or 4
    env.perks = opts.perks or {}
    env.relics = opts.relics or {}
    env.freePerkSlots = opts.freePerkSlots or 4
    env.damage = opts.damage or 0
    env.current = opts.current or { weapon = { name = "Auto Rifle", speed = 75000 },
        ability = { name = "Grenade" }, melee = { name = "Claw" } }
    env.dead = false
    env.items = itemrules.new()
    env.watch = watchers.new(function(s) env.logs[#env.logs + 1] = s end)
    env.services = {
        items = env.items,
        world = worldrules.new(),
        damage = require("core.blocklist").new(config.DamageTypes),
        watch = env.watch,
        equip = {
            want = function(_, owner, label, spec) env.wants[owner] = { label = label, spec = spec } end,
            release = function(_, owner) env.wants[owner] = nil end,
        },
        loadout = {
            weaponMods = function() return env.mods end,
            freeWeaponModSlots = function() return env.freeSlots end,
            giveWeaponMod = function(_, name)
                if opts.giveFails and opts.giveFails[name] then return false end
                env.mods[#env.mods + 1] = { name = name, tag = "None" }
                env.freeSlots = env.freeSlots - 1
                return true
            end,
            removeWeaponMod = function(_, name)
                for i = #env.mods, 1, -1 do
                    if env.mods[i].name == name then
                        table.remove(env.mods, i)
                        env.freeSlots = env.freeSlots + 1
                        return true
                    end
                end
                return false
            end,
            relics = function() return env.relics end,
            freeRelicSlots = function() return 10 - #env.relics end,
            giveRelic = function(_, name)
                if #env.relics >= 10 then return false end
                env.relics[#env.relics + 1] = { name = name }
                return true
            end,
            removeRelic = function(_, name)
                for i = #env.relics, 1, -1 do
                    if env.relics[i].name == name then table.remove(env.relics, i) return true end
                end
                return false
            end,
            perks = function() return env.perks end,
            freePerkSlots = function() return env.freePerkSlots end,
            givePerk = function(_, name)
                if env.freePerkSlots < 1 then return false end
                env.perks[#env.perks + 1] = { name = name }
                env.freePerkSlots = env.freePerkSlots - 1
                return true
            end,
            removePerk = function(_, name)
                for i = #env.perks, 1, -1 do
                    if env.perks[i].name == name then
                        table.remove(env.perks, i)
                        env.freePerkSlots = env.freePerkSlots + 1
                        return true
                    end
                end
                return false
            end,
            candidates = function(_, slot) return (opts.candidates or {})[slot] or {} end,
            current = function() return env.current end,
        },
        player = {
            damageTaken = function() return env.damage end,
            isDead = function() return env.dead end,
            kill = function() env.kills = env.kills + 1 end,
            stopKill = function() env.stopped = env.stopped + 1 end,
            onHit = function(_, owner, fn) env.hitOwner, env.onHit = owner, fn end,
            offHit = function(_, owner) if owner == env.hitOwner then env.onHit = nil end end,
        },
        meter = {
            show = function(_, left, limit) env.meter = { left = left, limit = limit } end,
            hide = function() env.meter = nil end,
        },
    }
    return env
end

local function ctx(env, c, run)
    return { log = function(s) env.logs[#env.logs + 1] = s end, notify = function(s) env.notes[#env.notes + 1] = s end,
        state = {}, services = env.services, challenge = c, run = run }
end

local NEW = { isNew = true, restored = false, difficulty = "Gold" }
local CONTINUED = { isNew = false, restored = true, difficulty = "Gold" }

local function item(over)
    local it = { category = "Perk", rarity = "Common", tag = "None", lootPool = "Damage", name = "Thing", island = "Arena" }
    for k, v in pairs(over or {}) do it[k] = v end
    return it
end

local function verdict(env, over) return (env.items:verdict(item(over))) end

t.test("all five load as whole-run challenges that win the run", function()
    for _, id in ipairs({ "lady_luck", "gangster", "spin_cycle", "crab_bender", "teflon" }) do
        local c = load(id)
        t.eq(c.id, id)
        t.eq(c.scope, "whole_run", id)
        t.eq(c.goal, nil, id)
    end
end)

------------------------------------------------------------------------
-- Lady Luck
------------------------------------------------------------------------

t.test("Lady Luck rerolls weapon, ability and melee from unlocked items on a new run, and announces it", function()
    local c = load("lady_luck")
    local env = newEnv()
    session.activateEffect(c, ctx(env, c, NEW))
    local w = env.wants.lady_luck
    t.eq(w.spec.announce, "loadout")
    for _, slot in ipairs({ "weapon", "ability", "melee" }) do
        t.eq(w.spec.slots[slot].reroll, true, slot)
        t.eq(w.spec.slots[slot].unlockedOnly, true, slot)
    end
    t.eq(env.items:isEmpty(), true)
    session.deactivateEffect(c, ctx(env, c, NEW))
    t.eq(env.wants.lady_luck, nil)
end)

t.test("Lady Luck doesn't reroll a continued run", function()
    local c = load("lady_luck")
    local env = newEnv()
    session.activateEffect(c, ctx(env, c, CONTINUED))
    t.eq(env.wants.lady_luck, nil)
end)

------------------------------------------------------------------------
-- Gangster
------------------------------------------------------------------------

t.test("Gangster: can't start without the Minigun; nothing is swapped for you", function()
    local c = load("gangster")
    local env = newEnv()
    local ok, why = session.startCheck(c, ctx(env, c))
    t.eq(ok, false)
    t.ok(why:find("Minigun", 1, true), why)
    env.current.weapon = { name = "Minigun" }
    t.eq((session.startCheck(c, ctx(env, c))), true)
    session.activateEffect(c, ctx(env, c, NEW))
    t.eq(env.wants.gangster, nil)
end)

t.test("Gangster: other weapons are locked during the run (weapons can't be salvaged)", function()
    local c = load("gangster")
    local env = newEnv()
    session.activateEffect(c, ctx(env, c, NEW))
    t.eq(verdict(env, { category = "Weapon", name = "Auto Rifle" }), "locked")
    t.eq(verdict(env, { category = "Weapon", name = "Minigun" }), "allowed")
    t.eq(verdict(env, { category = "WeaponMod", name = "Big Shot" }), "allowed")
    session.deactivateEffect(c, ctx(env, c, NEW))
    t.eq(env.items:isEmpty(), true)
end)

------------------------------------------------------------------------
-- Spin Cycle
------------------------------------------------------------------------

local SPIN_WEAPONS = { weapon = { e("Auto Rifle", { speed = 75000 }), e("Ice Staff", { speed = 10000 }),
    e("Arcane Wand", { speed = 6500 }), e("Rocket Launcher", { speed = 20000 }) } }

t.test("Spin Cycle: switching on gives Spiral Shot and Chaotic Shot, switching off takes them back", function()
    local c = load("spin_cycle")
    local env = newEnv()
    t.eq(c.onSwitch(ctx(env, c), true), true)
    t.eq(env.mods, { { name = "Spiral Shot", tag = "None" }, { name = "Chaotic Shot", tag = "None" } })
    c.onSwitch(ctx(env, c), false)
    t.eq(env.mods, {})
end)

t.test("Spin Cycle leaves a shot you already had when switched off", function()
    local c = load("spin_cycle")
    local env = newEnv({ mods = { { name = "Chaotic Shot", tag = "None" } } })
    c.onSwitch(ctx(env, c), true)
    t.eq(#env.mods, 2)
    c.onSwitch(ctx(env, c), false)
    t.eq(env.mods, { { name = "Chaotic Shot", tag = "None" } })
end)

t.test("Spin Cycle: once a run has started, the shots are the run's - switching off later keeps them", function()
    local c = load("spin_cycle")
    local env = newEnv()
    c.onSwitch(ctx(env, c), true)
    session.activateEffect(c, ctx(env, c, NEW))
    session.deactivateEffect(c, ctx(env, c, NEW))
    c.onSwitch(ctx(env, c), false)
    t.eq(#env.mods, 2)
end)

t.test("Spin Cycle refuses to switch on without enough free weapon mod slots", function()
    local c = load("spin_cycle")
    local env = newEnv({ freeSlots = 1 })
    t.eq(c.onSwitch(ctx(env, c), true), false)
    t.eq(env.mods, {})
    t.ok(env.notes[1] and env.notes[1]:find("2 free weapon mod slots", 1, true), tostring(env.notes[1]))
end)

t.test("Spin Cycle undoes a half-done give and refuses when the game won't give a shot", function()
    local c = load("spin_cycle")
    local env = newEnv({ giveFails = { ["Chaotic Shot"] = true } })
    t.eq(c.onSwitch(ctx(env, c), true), false)
    t.eq(env.mods, {})
end)

t.test("Spin Cycle: can't start with a fast weapon; fast weapons are locked in the run", function()
    local c = load("spin_cycle")
    local cutoff = config.SpinCycle.SlowProjectileSpeed
    local env = newEnv({ candidates = SPIN_WEAPONS })
    env.current.weapon = { name = "Rocket Launcher", speed = cutoff }
    local ok, why = session.startCheck(c, ctx(env, c))
    t.eq(ok, false)
    t.ok(why:find("slow", 1, true), why)
    env.current.weapon = { name = "Arcane Wand", speed = cutoff - 1 }
    t.eq((session.startCheck(c, ctx(env, c))), true)
    env.current.weapon = { name = "Weird" } -- speed unknown: never block the start on a guess
    t.eq((session.startCheck(c, ctx(env, c))), true)
    session.activateEffect(c, ctx(env, c, NEW))
    t.eq(env.wants.spin_cycle, nil)
    t.eq(verdict(env, { category = "Weapon", name = "Auto Rifle" }), "locked")
    t.eq(verdict(env, { category = "Weapon", name = "Ice Staff" }), "allowed")
    session.deactivateEffect(c, ctx(env, c, NEW))
    t.eq(env.items:isEmpty(), true)
end)

t.test("Spin Cycle without readable weapon speeds adds no weapon rule (nothing gets wrongly blocked)", function()
    local c = load("spin_cycle")
    local env = newEnv()
    session.activateEffect(c, ctx(env, c, CONTINUED))
    t.eq(verdict(env, { category = "Weapon", name = "Auto Rifle" }), "allowed")
end)

t.test("Spin Cycle tops up missing shots once island 1 has started on a new run", function()
    local c = load("spin_cycle")
    local env = newEnv({ candidates = SPIN_WEAPONS, mods = { { name = "Spiral Shot", tag = "None" } } })
    session.activateEffect(c, ctx(env, c, NEW))
    env.watch:run({ islandType = "NewRun", matchState = "PortalCountdown", island = 0 })
    t.eq(#env.mods, 1)
    env.watch:run({ islandType = "Arena", matchState = "StartedIsland", island = 1 })
    t.eq(env.mods[2].name, "Chaotic Shot")
    env.watch:run({ islandType = "Arena", matchState = "StartedIsland", island = 1 })
    t.eq(#env.mods, 2)
end)

t.test("Spin Cycle's run-start top-up says so when there's no free slot", function()
    local c = load("spin_cycle")
    local env = newEnv({ candidates = SPIN_WEAPONS, freeSlots = 0 })
    session.activateEffect(c, ctx(env, c, NEW))
    env.watch:run({ islandType = "Arena", matchState = "StartedIsland", island = 1 })
    t.eq(env.mods, {})
    t.ok(env.notes[1] and env.notes[1]:find("free weapon mod slot", 1, true), tostring(env.notes[1]))
end)

------------------------------------------------------------------------
-- Crab Bender
------------------------------------------------------------------------

t.test("Crab Bender: non-elemental weapon mods are salvage-only during the run", function()
    local c = load("crab_bender")
    local env = newEnv()
    session.activateEffect(c, ctx(env, c, NEW))
    t.eq(verdict(env, { category = "WeaponMod", tag = "None", lootPool = "Damage", name = "Big Shot" }), "salvage")
    t.eq(verdict(env, { category = "WeaponMod", tag = "Fire", lootPool = "Elemental", name = "Fire Shot" }), "allowed")
    -- the Elemental label decides, not the hidden tag (measured: Spore Shot has no tag)
    t.eq(verdict(env, { category = "WeaponMod", tag = "None", lootPool = "Elemental", name = "Spore Shot" }), "allowed")
    t.eq(verdict(env, { category = "Perk", tag = "None", lootPool = "Damage" }), "allowed")
    session.deactivateEffect(c, ctx(env, c, NEW))
    t.eq(env.items:isEmpty(), true)
end)

t.test("Crab Bender can only start with an elemental weapon mod", function()
    local c = load("crab_bender")
    local env = newEnv({ mods = { { name = "Big Shot", tag = "None", lootPool = "Damage" } } })
    local ok, why = session.startCheck(c, ctx(env, c))
    t.eq(ok, false)
    t.ok(why:find("Elemental", 1, true), why)
    env.mods[2] = { name = "Arcane Blast", tag = "None", lootPool = "Elemental" }
    t.eq((session.startCheck(c, ctx(env, c))), true)
end)

------------------------------------------------------------------------
-- Teflon
------------------------------------------------------------------------

t.test("Teflon: can't start with Lightning Scepter, Grappling Hook or Hammer; Ring Of Gravity salvage-only", function()
    local c = load("teflon")
    local env = newEnv({ current = { weapon = { name = "Lightning Scepter" }, ability = { name = "Grenade" },
        melee = { name = "Hammer" } } })
    local ok, why = session.startCheck(c, ctx(env, c))
    t.eq(ok, false)
    t.ok(why:find("Lightning Scepter", 1, true) and why:find("Hammer", 1, true), why)
    env.current = { weapon = { name = "Minigun" }, ability = { name = "Grenade" }, melee = { name = "Claw" } }
    t.eq((session.startCheck(c, ctx(env, c))), true)
    session.activateEffect(c, ctx(env, c, NEW))
    t.eq(env.wants.teflon, nil)
    t.eq(verdict(env, { category = "Relic", name = "Ring Of Gravity" }), "salvage")
    t.eq(verdict(env, { category = "Weapon", name = "Lightning Scepter" }), "allowed")
    t.eq(verdict(env, { category = "Relic", name = "Ring Of Power" }), "allowed")
end)

t.test("Teflon's bar counts down and the player dies once damage passes the limit", function()
    local c = load("teflon")
    local limit = config.Teflon.DamageLimit
    local env = newEnv({ damage = 30 })
    session.activateEffect(c, ctx(env, c, NEW))
    env.watch:run({})
    t.eq(env.meter, { left = limit, limit = limit })
    env.damage = 30 + 400
    env.watch:run({})
    t.eq(env.meter, { left = limit - 400, limit = limit })
    t.eq(env.kills, 0)
    env.damage = 30 + limit + 1
    env.watch:run({})
    t.eq(env.kills, 1)
    t.eq(env.meter, { left = 0, limit = limit })
    t.eq(#env.notes, 0) -- no chat text, just the bar
    session.deactivateEffect(c, ctx(env, c, NEW))
    t.eq(env.meter, nil)
    t.eq(env.stopped, 1)
    t.eq(env.watch:isEmpty(), true)
    t.eq(env.items:isEmpty(), true)
    t.eq(env.wants.teflon, nil)
end)

t.test("Teflon only counts damage to your health, also after continuing the run", function()
    local c = load("teflon")
    local limit = config.Teflon.DamageLimit
    local env = newEnv()
    local run = { isNew = true, restored = false, difficulty = "Gold", keep = {} }
    session.activateEffect(c, ctx(env, c, run))
    local function hit(damage, armor)
        env.damage = env.damage + damage
        env.onHit(env.damage, armor)
        env.watch:run({})
    end
    hit(limit * 2, true)
    t.eq({ env.meter.left, env.kills }, { limit, 0 })
    hit(150, false)
    t.eq(env.meter.left, limit - 150)
    session.deactivateEffect(c, ctx(env, c, run))
    t.eq(env.onHit, nil)
    session.activateEffect(c, ctx(env, c, { isNew = false, restored = true, difficulty = "Gold", keep = run.keep }))
    env.watch:run({})
    t.eq({ env.meter.left, env.kills }, { limit - 150, 0 })
end)

t.test("Teflon on a continued run counts the game's restored damage and doesn't re-equip", function()
    local c = load("teflon")
    local env = newEnv({ damage = 700 })
    session.activateEffect(c, ctx(env, c, CONTINUED))
    env.watch:run({})
    t.eq(env.meter, { left = config.Teflon.DamageLimit - 700, limit = config.Teflon.DamageLimit })
    t.eq(env.wants.teflon, nil)
end)

t.test("Aura Rizzler: switching it on gives Damage Aura, switching off takes it back", function()
    local c = load("no_attacks")
    local env = newEnv()
    t.eq(c.onSwitch(ctx(env, c), true), true)
    t.eq(env.perks, { { name = "Damage Aura" } })
    t.eq(c.onSwitch(ctx(env, c), false), true)
    t.eq(env.perks, {})
    -- already owned: nothing given, and switching off leaves yours alone
    local env2 = newEnv({ perks = { { name = "Damage Aura" } } })
    c.onSwitch(ctx(env2, c), true)
    c.onSwitch(ctx(env2, c), false)
    t.eq(env2.perks, { { name = "Damage Aura" } })
    -- no free perk slot: the switch stays off and says why
    local env3 = newEnv({ freePerkSlots = 0 })
    t.eq(c.onSwitch(ctx(env3, c), true), false)
    t.ok(env3.notes[1] and env3.notes[1]:find("perk slot", 1, true), env3.notes[1])
end)

t.test("Aura Rizzler: switched on and off in the lobby (where it's also active) takes Damage Aura back", function()
    local c = load("no_attacks")
    local env = newEnv()
    t.eq(c.onSwitch(ctx(env, c), true), true)
    local lobby = ctx(env, c, { isNew = false, restored = false, lobby = true })
    session.activateEffect(c, lobby)      -- what the session does next in the lobby
    session.deactivateEffect(c, lobby)
    c.onSwitch(ctx(env, c), false)
    t.eq(env.perks, {})
end)

t.test("Aura Rizzler: a new run without Damage Aura gets it on island 1, only then", function()
    local c = load("no_attacks")
    local env = newEnv()
    local function act(island, run)
        local x = ctx(env, c, run)
        x.state = { island = island }
        session.activateEffect(c, x)
        session.deactivateEffect(c, x)
    end
    act(1, NEW)
    t.eq(env.perks, { { name = "Damage Aura" } })
    env.perks = {}
    act(2, NEW)
    t.eq(env.perks, {}, "salvaged later: not handed back")
    act(1, { isNew = false, restored = true, difficulty = "Gold" })
    t.eq(env.perks, {}, "continued run: nothing given")
end)

t.test("challenges that give you something say so in chat", function()
    local aura = load("no_attacks")
    local env = newEnv()
    aura.onSwitch(ctx(env, aura), true)
    t.eq(env.notes, { "Aura Rizzler: you got the Damage Aura perk" })
    local env2 = newEnv({ perks = { { name = "Damage Aura" } } })
    aura.onSwitch(ctx(env2, aura), true)
    t.eq(env2.notes, {}, "already had it: nothing to announce")
    local env3 = newEnv()
    local x = ctx(env3, aura, NEW)
    x.state = { island = 1 }
    aura.activate(x)
    t.eq(env3.notes, { "Aura Rizzler: you got the Damage Aura perk" })

    local spin = load("spin_cycle")
    local env4 = newEnv()
    spin.onSwitch(ctx(env4, spin), true)
    t.eq(env4.notes, { "Spin Cycle: you got Spiral Shot and Chaotic Shot" })
    local env5 = newEnv({ mods = { { name = "Spiral Shot", tag = "None" } } })
    spin.onSwitch(ctx(env5, spin), true)
    t.eq(env5.notes, { "Spin Cycle: you got Chaotic Shot" })
end)

local GREED = config.DragonsHoard.Relics

local function names(list) local out = {} for i, r in ipairs(list) do out[i] = r.name end table.sort(out) return out end
local function sorted(list) local out = {} for i, n in ipairs(list) do out[i] = n end table.sort(out) return out end

t.test("Dragon's Hoard: switching it on gives every Greed relic and says so; off takes them back", function()
    local c = load("dragons_hoard")
    t.eq(#GREED, 9)
    local env = newEnv()
    t.eq(c.onSwitch(ctx(env, c), true), true)
    t.eq(names(env.relics), sorted(GREED))
    t.eq(env.notes, { "Dragon's Hoard: you got 9 Greed relics" })
    c.onSwitch(ctx(env, c), false)
    t.eq(env.relics, {})
end)

t.test("Dragon's Hoard: relics you already had are kept when it's switched off", function()
    local c = load("dragons_hoard")
    local env = newEnv({ relics = { { name = "Mega Greed" } } })
    c.onSwitch(ctx(env, c), true)
    t.eq(#env.relics, 9)
    t.eq(env.notes, { "Dragon's Hoard: you got 8 Greed relics" })
    c.onSwitch(ctx(env, c), false)
    t.eq(names(env.relics), { "Mega Greed" })
end)

t.test("Dragon's Hoard: refuses to switch on without room for the relics", function()
    local c = load("dragons_hoard")
    local full = {}
    for i = 1, 5 do full[i] = { name = "Other " .. i } end
    local env = newEnv({ relics = full })
    t.eq(c.onSwitch(ctx(env, c), true), false)
    t.eq(#env.relics, 5)
    t.ok(env.notes[1] and env.notes[1]:find("relic slots", 1, true), env.notes[1])
end)

t.test("Dragon's Hoard: a new run tops up missing relics on island 1, a continued run doesn't", function()
    local c = load("dragons_hoard")
    local env = newEnv({ relics = { { name = "Trigger Ring" } } })
    local x = ctx(env, c, NEW)
    x.state = { island = 1 }
    session.activateEffect(c, x)
    t.eq(#env.relics, 9)
    session.deactivateEffect(c, x)
    local env2 = newEnv()
    local y = ctx(env2, c, { isNew = false, restored = true, difficulty = "Gold" })
    y.state = { island = 5 }
    session.activateEffect(c, y)
    t.eq(env2.relics, {})
end)

return t.run()
