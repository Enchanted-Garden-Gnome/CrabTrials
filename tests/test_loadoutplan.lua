local t = require("lib.t")
local plan = require("core.loadoutplan")

local function e(name, extra)
    local x = { key = "DA_" .. name, name = name, unlocked = true }
    for k, v in pairs(extra or {}) do x[k] = v end
    return x
end

local W = {
    rifle = e("Auto Rifle", { speed = 75000 }),
    minigun = e("Minigun", { speed = 50000, unlocked = false }),
    scepter = e("Lightning Scepter", { speed = 6500 }),
    wand = e("Arcane Wand", { speed = 6500 }),
    blade = e("Blade Launcher", { speed = 9000, unlocked = false }),
}
local A = { grenade = e("Grenade"), hook = e("Grappling Hook"), hole = e("Black Hole") }
local M = { claw = e("Claw"), hammer = e("Hammer"), katana = e("Katana", { unlocked = false }) }

local function cands()
    return {
        weapon = { W.rifle, W.minigun, W.scepter, W.wand, W.blade },
        ability = { A.grenade, A.hook, A.hole },
        melee = { M.claw, M.hammer, M.katana },
    }
end

local function first(n) return 1 end
local function last(n) return n end

local function names(target)
    return { weapon = target.weapon and target.weapon.name, ability = target.ability and target.ability.name,
        melee = target.melee and target.melee.name }
end

local CURRENT = { weapon = W.rifle, ability = A.grenade, melee = M.claw }

local function only(name) return function(x) return x.name == name end end
local function never(name) return function(x) return x.name ~= name end end

t.test("no wants: nothing changes", function()
    local r = plan.resolve(CURRENT, cands(), {}, first)
    t.eq(names(r.target), names(CURRENT))
    t.eq(r.changes, {})
end)

t.test("a slot whose current item is allowed is kept", function()
    local wants = { { owner = "teflon", label = "Teflon", slots = {
        weapon = { allow = never("Lightning Scepter") }, melee = { allow = never("Hammer") } } } }
    local r = plan.resolve(CURRENT, cands(), wants, first)
    t.eq(names(r.target), names(CURRENT))
    t.eq(r.changes, {})
end)

t.test("a banned current item is swapped for a random allowed one, unlocked first", function()
    local cur = { weapon = W.scepter, ability = A.hook, melee = M.hammer }
    local wants = { { owner = "teflon", label = "Teflon", slots = {
        weapon = { allow = never("Lightning Scepter") },
        ability = { allow = never("Grappling Hook") },
        melee = { allow = never("Hammer") } } } }
    local r = plan.resolve(cur, cands(), wants, last)
    -- last unlocked allowed: weapon Arcane Wand (Blade Launcher is locked), ability Black Hole, melee Claw (Katana locked)
    t.eq(names(r.target), { weapon = "Arcane Wand", ability = "Black Hole", melee = "Claw" })
    t.eq(#r.changes, 3)
    t.eq(r.changes[1], { slot = "weapon", label = "Teflon", from = W.scepter, to = W.wand, reroll = false })
end)

t.test("a forced item is used even if it's locked when nothing unlocked fits", function()
    local wants = { { owner = "gangster", label = "Gangster", slots = { weapon = { allow = only("Minigun") } } } }
    local r = plan.resolve(CURRENT, cands(), wants, first)
    t.eq(r.target.weapon, W.minigun)
    t.eq(r.changes, { { slot = "weapon", label = "Gangster", from = W.rifle, to = W.minigun, reroll = false } })
end)

t.test("reroll picks randomly among unlocked items even when the current one is fine", function()
    local wants = { { owner = "lady_luck", label = "Lady Luck", slots = {
        weapon = { reroll = true, unlockedOnly = true }, ability = { reroll = true, unlockedOnly = true },
        melee = { reroll = true, unlockedOnly = true } } } }
    local r = plan.resolve(CURRENT, cands(), wants, last)
    t.eq(names(r.target), { weapon = "Arcane Wand", ability = "Black Hole", melee = "Hammer" })
    t.eq(#r.changes, 3)
    t.eq(r.changes[1].reroll, true)
end)

t.test("unlockedOnly never falls back to locked items", function()
    local c = cands()
    c.melee = { M.katana }
    local wants = { { owner = "lady_luck", label = "Lady Luck", slots = { melee = { reroll = true, unlockedOnly = true } } } }
    local r = plan.resolve(CURRENT, c, wants, first)
    t.eq(r.target.melee, M.claw)
    t.eq(r.changes, {})
    t.eq(r.problems, { { slot = "melee", kind = "nothing", labels = { "Lady Luck" } } })
end)

t.test("a reroll that lands on the current item is not a change", function()
    local c = cands()
    c.ability = { A.grenade }
    local wants = { { owner = "l", label = "L", slots = { ability = { reroll = true } } } }
    local r = plan.resolve(CURRENT, c, wants, first)
    t.eq(r.changes, {})
end)

t.test("rules on the same slot combine", function()
    local wants = {
        { owner = "teflon", label = "Teflon", slots = { weapon = { allow = never("Lightning Scepter") } } },
        { owner = "spin", label = "Spin Cycle", slots = { weapon = { allow = function(x) return x.speed < 12000 end } } },
    }
    local r = plan.resolve(CURRENT, cands(), wants, first)
    t.eq(r.target.weapon, W.wand)
    t.eq(r.changes[1].label, "Spin Cycle")
end)

t.test("conflicting rules: the later challenge's rule is dropped and reported", function()
    local wants = {
        { owner = "gangster", label = "Gangster", slots = { weapon = { allow = only("Minigun") } } },
        { owner = "spin", label = "Spin Cycle", slots = { weapon = { allow = function(x) return x.speed < 12000 end } } },
    }
    local r = plan.resolve(CURRENT, cands(), wants, first)
    t.eq(r.target.weapon, W.minigun)
    t.eq(r.problems, { { slot = "weapon", kind = "conflict", labels = { "Spin Cycle" }, kept = { "Gangster" } } })
end)

t.test("an unreadable current slot with a rule gets an allowed item", function()
    local wants = { { owner = "teflon", label = "Teflon", slots = { melee = { allow = never("Hammer") } } } }
    local r = plan.resolve({ weapon = W.rifle, ability = A.grenade }, cands(), wants, first)
    t.eq(r.target.melee, M.claw)
    t.eq(r.changes[1].from, nil)
end)

t.test("announcements group changes by challenge", function()
    local changes = {
        { slot = "weapon", label = "Lady Luck", from = W.rifle, to = W.wand, reroll = true },
        { slot = "ability", label = "Lady Luck", from = A.grenade, to = A.hole, reroll = true },
        { slot = "melee", label = "Teflon", from = M.hammer, to = M.claw, reroll = false },
        { slot = "weapon", label = "Gangster", to = W.minigun, reroll = false },
    }
    t.eq(plan.announcements(changes), {
        "Lady Luck: Arcane Wand, Black Hole",
        "Teflon: Hammer swapped for Claw",
        "Gangster: Minigun equipped",
    })
end)

t.test("announcements can skip challenges that announce the whole loadout instead", function()
    local changes = {
        { slot = "weapon", label = "Lady Luck", from = W.rifle, to = W.wand, reroll = true },
        { slot = "melee", label = "Teflon", from = M.hammer, to = M.claw, reroll = false },
    }
    t.eq(plan.announcements(changes, { ["Lady Luck"] = true }), { "Teflon: Hammer swapped for Claw" })
end)

t.test("describe shows the whole loadout", function()
    t.eq(plan.describe({ weapon = W.rifle, ability = A.grenade, melee = M.claw }), "Auto Rifle / Grenade / Claw")
    t.eq(plan.describe({ weapon = W.rifle }), "Auto Rifle / ? / ?")
end)

return t.run()
