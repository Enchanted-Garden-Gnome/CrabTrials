-- Looter Shooter (three loot perks, chests locked) and Randomizer (the game's Randomizer totem at
-- the start of every island), with fake game services.
local t = require("lib.t")
local config = require("config")
local registry = require("core.registry")
local session = require("core.session")
local watchers = require("core.watchers")

local function load(id)
    local logs = {}
    local list = registry.load({ id }, require, function(s) logs[#logs + 1] = s end)
    t.eq(logs, {}, id .. " loads cleanly")
    return list[1]
end

local function newEnv(opts)
    opts = opts or {}
    local env = { notes = {}, logs = {}, rolls = 0, rollWorks = opts.rollWorks ~= false }
    local inv, loadout = require("lib.fakeloadout").new(opts)
    env.inv = inv
    env.watch = watchers.new(function(s) env.logs[#env.logs + 1] = s end)
    env.world = require("core.worldrules").new()
    env.services = {
        items = require("core.itemrules").new(),
        world = env.world,
        damage = require("core.blocklist").new(config.DamageTypes),
        watch = env.watch,
        loadout = loadout,
        randomizer = { trigger = function()
            if not env.rollWorks then return false end
            env.rolls = env.rolls + 1
            return true
        end },
    }
    return env
end

local function ctx(env, c, run, state)
    return { log = function(s) env.logs[#env.logs + 1] = s end, notify = function(s) env.notes[#env.notes + 1] = s end,
        state = state or {}, services = env.services, challenge = c, run = run }
end

local NEW = { isNew = true, restored = false, difficulty = "Gold" }
local CONTINUED = { isNew = false, restored = true, difficulty = "Gold" }

local function names(list)
    local out = {}
    for i, x in ipairs(list) do out[i] = x.name end
    table.sort(out)
    return out
end

local function noWorld() return { island = "Arena" } end

------------------------------------------------------------------------
-- Looter Shooter
------------------------------------------------------------------------

local LOOT = { "Bounty Hunter", "Driller", "Rare Treasure" }

t.test("Looter Shooter: switching it on gives Rare Treasure, Bounty Hunter and Driller; off takes them back", function()
    local c = load("looter_shooter")
    local env = newEnv()
    t.eq(c.onSwitch(ctx(env, c), true), true)
    t.eq(names(env.inv.perks), LOOT)
    t.eq(env.notes, { "Looter Shooter: you got Rare Treasure, Bounty Hunter and Driller" })
    c.onSwitch(ctx(env, c), false)
    t.eq(env.inv.perks, {})
end)

t.test("Looter Shooter: refuses to switch on without 3 free perk slots", function()
    local c = load("looter_shooter")
    local env = newEnv({ freePerkSlots = 2 })
    t.eq(c.onSwitch(ctx(env, c), true), false)
    t.eq(env.inv.perks, {})
    t.ok(env.notes[1] and env.notes[1]:find("perk slots", 1, true), env.notes[1])
end)

t.test("Looter Shooter: a new run tops the perks up on island 1, a continued run doesn't", function()
    local c = load("looter_shooter")
    local env = newEnv({ perks = { { name = "Driller" } } })
    local x = ctx(env, c, NEW, { island = 1 })
    session.activateEffect(c, x)
    t.eq(names(env.inv.perks), LOOT)
    session.deactivateEffect(c, x)
    local env2 = newEnv()
    local y = ctx(env2, c, CONTINUED, { island = 5 })
    session.activateEffect(c, y)
    t.eq(env2.inv.perks, {})
    session.deactivateEffect(c, y)
end)

t.test("Looter Shooter: every chest is locked, shops included; totems, portals and items aren't", function()
    local c = load("looter_shooter")
    local env = newEnv()
    local x = ctx(env, c, NEW, { island = 1 })
    session.activateEffect(c, x)
    t.eq(env.world:check({ kind = "chest", cost = 0 }, noWorld()), "Looter Shooter: chests are locked")
    t.eq(env.world:check({ kind = "chest", cost = 1 }, { island = "Shop" }), "Looter Shooter: chests are locked")
    t.eq(env.world:check({ kind = "totem", totemType = "Loot", cost = 0 }, noWorld()), nil)
    t.eq(env.world:check({ kind = "portal", dest = "Arena", pool = "Damage" }, noWorld()), nil)
    t.eq(env.world:check({ kind = "pickup", cost = 0 }, noWorld()), nil)
    session.deactivateEffect(c, x)
    t.eq(env.world:check({ kind = "chest", cost = 0 }, noWorld()), nil)
end)

t.test("Looter Shooter: wants the reward chests emptied for you (so the portals still open)", function()
    local c = load("looter_shooter")
    local env = newEnv()
    local x = ctx(env, c, NEW, { island = 1 })
    session.activateEffect(c, x)
    t.eq(env.world:wants("emptychests"), true)
    session.deactivateEffect(c, x)
    t.eq(env.world:wants("emptychests"), false)
end)

------------------------------------------------------------------------
-- Randomizer
------------------------------------------------------------------------

local function island(n, match) return { island = n, matchState = match or "StartedIsland", islandType = "Arena" } end

t.test("Randomizer: rolls once at the start of every island, starting with island 1", function()
    local c = load("randomizer")
    local env = newEnv()
    local x = ctx(env, c, NEW, island(1, "WaitingToStart"))
    session.activateEffect(c, x)
    env.watch:run(island(1, "WaitingToStart"))
    t.eq(env.rolls, 0, "not before the island has started")
    env.watch:run(island(1))
    t.eq(env.rolls, 1, "island 1")
    t.eq(env.notes, { "Randomizer: your mods, perks and relics were randomized" })
    env.watch:run(island(1))
    env.watch:run(island(1, "ClearedIsland"))
    t.eq(env.rolls, 1, "once per island")
    env.watch:run(island(2, "PortalCountdown"))
    t.eq(env.rolls, 1, "not during the portal countdown")
    env.watch:run(island(2))
    t.eq(env.rolls, 2, "island 2")
    -- a shop island (or one already cleared when it's first seen) still counts
    env.watch:run(island(3, "ClearedIsland"))
    t.eq(env.rolls, 3, "island 3")
    session.deactivateEffect(c, x)
    env.watch:run(island(4))
    t.eq(env.rolls, 3, "off after deactivate")
end)

t.test("Randomizer: never rolls in the lobby (the run is starting, the island isn't up yet)", function()
    local c = load("randomizer")
    local env = newEnv()
    local x = ctx(env, c, NEW, island(1))
    session.activateEffect(c, x)
    env.watch:run({ island = 1, matchState = "StartedIsland", islandType = "Lobby" })
    t.eq(env.rolls, 0)
    env.watch:run(island(1))
    t.eq(env.rolls, 1)
    session.deactivateEffect(c, x)
end)

t.test("Randomizer: a continued run doesn't re-roll the island it continues on", function()
    local c = load("randomizer")
    local env = newEnv()
    local x = ctx(env, c, CONTINUED, island(7))
    session.activateEffect(c, x)
    env.watch:run(island(7))
    t.eq(env.rolls, 0)
    env.watch:run(island(8))
    t.eq(env.rolls, 1)
    session.deactivateEffect(c, x)
end)

t.test("Randomizer: when the roll can't happen yet (no player), it tries again on the next poll", function()
    local c = load("randomizer")
    local env = newEnv({ rollWorks = false })
    local x = ctx(env, c, NEW, island(1))
    session.activateEffect(c, x)
    env.watch:run(island(1))
    t.eq(env.rolls, 0)
    env.rollWorks = true
    env.watch:run(island(1))
    t.eq(env.rolls, 1)
    env.watch:run(island(1))
    t.eq(env.rolls, 1)
    session.deactivateEffect(c, x)
end)

t.test("Randomizer can't be combined with the challenges whose gifts it would roll away", function()
    local list = registry.load({ "randomizer", "looter_shooter", "dragons_hoard", "spin_cycle", "no_attacks", "ninja" },
        require, function(s) error(s) end)
    local map = registry.conflicts(list, function(s) error(s) end)
    t.eq(map.randomizer, { looter_shooter = true, dragons_hoard = true, spin_cycle = true, no_attacks = true })
    t.eq(map.ninja, nil, "others are unaffected")
end)

return t.run()
