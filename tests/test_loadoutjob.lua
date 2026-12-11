local t = require("lib.t")
local loadoutjob = require("core.loadoutjob")

local function e(name, unlocked)
    return { key = "DA_" .. name, name = name, unlocked = unlocked ~= false, speed = 10000 }
end
local RIFLE, MINIGUN, WAND = e("Auto Rifle"), e("Minigun", false), e("Arcane Wand")
local GRENADE, HOOK = e("Grenade"), e("Grappling Hook")
local CLAW, HAMMER = e("Claw"), e("Hammer")

local function fakeGame(cur)
    local g = { cur = cur, equips = {}, sticks = true,
        cands = { weapon = { RIFLE, MINIGUN, WAND }, ability = { GRENADE, HOOK }, melee = { CLAW, HAMMER } } }
    function g.current() return { weapon = g.cur.weapon, ability = g.cur.ability, melee = g.cur.melee } end
    function g.candidates(slot) return g.cands[slot] end
    function g.equip(target)
        g.equips[#g.equips + 1] = target
        if g.sticks then g.cur = { weapon = target.weapon, ability = target.ability, melee = target.melee } end
    end
    return g
end

local function newJob(game, opts)
    local env = { logs = {}, notes = {} }
    opts = opts or {}
    env.job = loadoutjob.new {
        game = game,
        log = function(s) env.logs[#env.logs + 1] = s end,
        notify = function(s) env.notes[#env.notes + 1] = s end,
        rng = opts.rng or function() return 1 end,
        maxWaitTicks = opts.maxWaitTicks or 3,
        maxAttempts = opts.maxAttempts or 3,
    }
    return env
end

local PORTAL0 = { islandType = "NewRun", matchState = "PortalCountdown", island = 0 }
local WAIT1 = { islandType = "Arena", matchState = "WaitingToStart", island = 1 }
local START1 = { islandType = "Arena", matchState = "StartedIsland", island = 1 }

local function only(name) return function(x) return x.name == name end end
local function never(name) return function(x) return x.name ~= name end end

local function count(list, needle)
    local n = 0
    for _, l in ipairs(list) do if l:find(needle, 1, true) then n = n + 1 end end
    return n
end

t.test("without wants the job does nothing", function()
    local g = fakeGame({ weapon = RIFLE, ability = GRENADE, melee = CLAW })
    local env = newJob(g)
    env.job:tick(PORTAL0)
    t.eq(g.equips, {})
    t.eq(env.job:phase(), "idle")
end)

t.test("all wants of the tick are combined into one equip, announced, then confirmed on island 1", function()
    local g = fakeGame({ weapon = RIFLE, ability = HOOK, melee = HAMMER })
    local env = newJob(g)
    env.job:want("gangster", "Gangster", { slots = { weapon = { allow = only("Minigun") } } })
    env.job:want("teflon", "Teflon", { slots = { ability = { allow = never("Grappling Hook") },
        melee = { allow = never("Hammer") } } })
    env.job:tick(PORTAL0)
    t.eq(#g.equips, 1)
    t.eq(g.equips[1], { weapon = MINIGUN, ability = GRENADE, melee = CLAW })
    t.eq(env.notes, { "Gangster: Auto Rifle swapped for Minigun", "Teflon: Grappling Hook swapped for Grenade, Hammer swapped for Claw" })
    t.eq(env.job:phase(), "verify")
    env.job:tick(WAIT1)
    t.eq(env.job:phase(), "verify")
    env.job:tick(START1)
    t.eq(env.job:phase(), "done")
    t.eq(#g.equips, 1)
    t.eq(count(env.logs, "loadout confirmed: Minigun / Grenade / Claw"), 1)
end)

t.test("a loadout announcer gets the whole loadout, even items that didn't change", function()
    local g = fakeGame({ weapon = RIFLE, ability = GRENADE, melee = CLAW })
    local env = newJob(g)
    env.job:want("lady_luck", "Lady Luck", { announce = "loadout", slots = {
        weapon = { reroll = true, unlockedOnly = true }, ability = { reroll = true, unlockedOnly = true },
        melee = { reroll = true, unlockedOnly = true } } })
    env.job:tick(PORTAL0)
    t.eq(env.notes, { "Lady Luck: Auto Rifle / Grenade / Claw" })
end)

t.test("if the game puts the old loadout back before island 1, it is equipped again", function()
    local g = fakeGame({ weapon = RIFLE, ability = GRENADE, melee = CLAW })
    local env = newJob(g)
    env.job:want("gangster", "Gangster", { slots = { weapon = { allow = only("Minigun") } } })
    env.job:tick(PORTAL0)
    g.cur = { weapon = RIFLE, ability = GRENADE, melee = CLAW }
    env.job:tick(WAIT1)
    t.eq(#g.equips, 2)
    t.eq(count(env.logs, "equipping again"), 1)
    env.job:tick(START1)
    t.eq(env.job:phase(), "done")
end)

t.test("gives up after a few attempts and says so in the log", function()
    local g = fakeGame({ weapon = RIFLE, ability = GRENADE, melee = CLAW })
    g.sticks = false
    local env = newJob(g, { maxAttempts = 3 })
    env.job:want("gangster", "Gangster", { slots = { weapon = { allow = only("Minigun") } } })
    for _ = 1, 10 do env.job:tick(WAIT1) end
    t.eq(#g.equips, 3)
    t.eq(env.job:phase(), "done")
    t.eq(count(env.logs, "gave up"), 1)
end)

t.test("waits a few polls for candidates to be readable, then goes ahead without them", function()
    local g = fakeGame({ weapon = RIFLE, ability = GRENADE, melee = CLAW })
    g.cands.weapon = {}
    local env = newJob(g, { maxWaitTicks = 2 })
    env.job:want("gangster", "Gangster", { slots = { weapon = { allow = only("Minigun") } } })
    env.job:tick(PORTAL0)
    env.job:tick(PORTAL0)
    t.eq(env.job:phase(), "resolve")
    g.cands.weapon = { MINIGUN }
    env.job:tick(PORTAL0)
    t.eq(#g.equips, 1)
    t.eq(g.equips[1].weapon, MINIGUN)
end)

t.test("nothing allowed for a slot: kept as is, logged and explained", function()
    local g = fakeGame({ weapon = RIFLE, ability = GRENADE, melee = CLAW })
    g.cands.weapon = {}
    local env = newJob(g, { maxWaitTicks = 1 })
    env.job:want("gangster", "Gangster", { slots = { weapon = { allow = only("Minigun") } } })
    env.job:tick(PORTAL0)
    env.job:tick(PORTAL0)
    t.eq(g.equips, {})
    t.eq(env.job:phase(), "done")
    t.eq(count(env.logs, "no weapon allowed"), 1)
end)

t.test("conflicting challenges are explained in chat", function()
    local g = fakeGame({ weapon = RIFLE, ability = GRENADE, melee = CLAW })
    local env = newJob(g)
    env.job:want("gangster", "Gangster", { slots = { weapon = { allow = only("Minigun") } } })
    env.job:want("spin", "Spin Cycle", { slots = { weapon = { allow = only("Arcane Wand") } } })
    env.job:tick(PORTAL0)
    t.eq(g.equips[1].weapon, MINIGUN)
    t.eq(count(env.notes, "Spin Cycle"), 1)
end)

t.test("a loadout that already fits is left alone", function()
    local g = fakeGame({ weapon = MINIGUN, ability = GRENADE, melee = CLAW })
    local env = newJob(g)
    env.job:want("gangster", "Gangster", { slots = { weapon = { allow = only("Minigun") } } })
    env.job:tick(PORTAL0)
    t.eq(g.equips, {})
    t.eq(env.notes, {})
    t.eq(env.job:phase(), "done")
end)

t.test("releasing every want makes the job idle again", function()
    local g = fakeGame({ weapon = RIFLE, ability = GRENADE, melee = CLAW })
    local env = newJob(g)
    env.job:want("gangster", "Gangster", { slots = { weapon = { allow = only("Minigun") } } })
    env.job:release("gangster")
    env.job:tick(PORTAL0)
    t.eq(g.equips, {})
    t.eq(env.job:phase(), "idle")
end)

t.test("game errors are logged, not thrown", function()
    local g = fakeGame({ weapon = RIFLE, ability = GRENADE, melee = CLAW })
    g.equip = function() error("no player state") end
    local env = newJob(g, { maxAttempts = 2 })
    env.job:want("gangster", "Gangster", { slots = { weapon = { allow = only("Minigun") } } })
    for _ = 1, 5 do env.job:tick(WAIT1) end
    t.ok(count(env.logs, "no player state") >= 1)
    t.eq(env.job:phase(), "done")
end)

return t.run()
