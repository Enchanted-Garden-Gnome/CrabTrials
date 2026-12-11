-- The control challenges (Feelin' Lucky, Grounded, Backasswards, Rebind Purgatory / Hell /
-- Roulette) against a real core/controls, with an injected clock and rng.
local t = require("lib.t")
local config = require("config")
local registry = require("core.registry")
local controlsMod = require("core.controls")
local rebind = require("core.rebind")

local IDS = { "feelin_lucky", "grounded", "backasswards", "rebind_purgatory", "rebind_hell", "rebind_roulette" }

local function load()
    local logs = {}
    local list = registry.load(IDS, require, function(s) logs[#logs + 1] = s end)
    return registry.byId(list), list, logs
end

-- rng returning the given values in turn (then 1 forever).
local function seq(...)
    local values, i = { ... }, 0
    return function(n)
        i = i + 1
        local v = values[i] or 1
        assert(v >= 1 and v <= n)
        return v
    end
end

local function env(id, rng)
    local byId = load()
    local e = { now = 0, notes = {}, challenge = byId[id] }
    e.controls = controlsMod.new { clock = function() return e.now end }
    e.ctx = function(island)
        return { log = function() end, notify = function(s) e.notes[#e.notes + 1] = s end,
            state = { island = island or 1 }, challenge = e.challenge,
            services = { controls = e.controls, rng = rng or seq(1) } }
    end
    return e
end

t.test("all six load cleanly as whole-run victory challenges listed in the index", function()
    local byId, list, logs = load()
    t.eq(logs, {})
    t.eq(#list, 6)
    for _, c in ipairs(list) do
        t.eq(c.scope, "whole_run", c.id)
        t.eq(c.goal, nil, c.id)
    end
    t.eq(byId.feelin_lucky.name, "Feelin' Lucky")
    local index = {}
    for _, name in ipairs(require("challenges.index")) do index[name] = true end
    for _, id in ipairs(IDS) do t.ok(index[id], id .. " is in challenges/index.lua") end
end)

t.test("every control challenge gives back everything when switched off", function()
    for _, id in ipairs(IDS) do
        local e = env(id)
        e.challenge.activate(e.ctx())
        t.eq(controlsMod.hasEffect(e.controls:wanted()), true, id .. " does something")
        e.challenge.deactivate(e.ctx())
        t.eq(e.controls:isEmpty(), true, id .. " released")
    end
end)

t.test("Feelin' Lucky blocks only Reload", function()
    local e = env("feelin_lucky")
    e.challenge.activate(e.ctx())
    t.eq(e.controls:wanted(), { actions = { Reload = true }, movement = nil })
end)

t.test("Grounded blocks Jump, offers the unstuck key, and resets it every island", function()
    local e = env("grounded")
    local g = config.Grounded
    e.challenge.activate(e.ctx())
    t.eq(e.controls:wanted().actions, { Jump = true })
    t.eq(#e.notes, 1)
    t.ok(e.notes[1]:find(g.UnstuckKey, 1, true), e.notes[1])
    for i = 1, g.UnstuckUsesPerIsland do
        local r = e.controls:pressUnstuck()
        t.eq(r.status, "granted")
        t.eq(r.seconds, g.UnstuckSeconds)
        t.eq(e.controls:wanted().actions, {}, "jump works during the window")
        e.now = e.now + g.UnstuckSeconds
        t.eq(e.controls:wanted().actions, { Jump = true })
    end
    t.eq(e.controls:pressUnstuck().status, "out")
    e.challenge.onIsland(e.ctx(2))
    t.eq(e.controls:pressUnstuck().status, "granted")
end)

t.test("Grounded settings default to 3 uses of 3 seconds on a key the mod doesn't use", function()
    local g = config.Grounded
    t.eq(g.UnstuckUsesPerIsland, 3)
    t.eq(g.UnstuckSeconds, 3)
    t.ok(g.UnstuckKey ~= config.Hotkey)
    for _, used in ipairs({ "F5", "F6", "UP_ARROW", "DOWN_ARROW", "LEFT_ARROW", "RIGHT_ARROW", "SPACE",
        "RETURN", "PAGE_UP", "PAGE_DOWN", "E", "X", "L", "R", "F", "G", "W", "A", "S", "D" }) do
        t.ok(g.UnstuckKey ~= used, "unstuck key isn't " .. used)
    end
end)

t.test("Backasswards blocks walking forward and leaves the stick alone", function()
    local e = env("backasswards")
    e.challenge.activate(e.ctx())
    t.eq(e.controls:wanted().movement, { layout = rebind.identity(), blocked = { forward = true }, stick = false })
end)

t.test("Rebind Purgatory inverts movement, stick included", function()
    local e = env("rebind_purgatory")
    e.challenge.activate(e.ctx())
    t.eq(e.controls:wanted().movement, { layout = rebind.inverted(), blocked = {}, stick = true })
end)

t.test("Rebind Hell shuffles once, announces the layout, and ignores new islands", function()
    local e = env("rebind_hell", seq(5, 9))
    e.challenge.activate(e.ctx())
    local expected = rebind.shuffle(seq(5))
    local m = e.controls:wanted().movement
    t.eq(m.layout, expected)
    t.eq(m.stick, false)
    t.eq(e.notes, { "Rebind Hell: " .. rebind.describe(expected, { forward = "W", back = "S", left = "A", right = "D" }) })
    t.eq(e.challenge.onIsland, nil)
end)

t.test("Rebind Hell uses the real key names in its message", function()
    local e = env("rebind_hell", seq(1))
    e.controls:setKeyNames({ forward = "Up", back = "Down", left = "Left", right = "Right" })
    e.challenge.activate(e.ctx())
    t.ok(e.notes[1]:find("^Rebind Hell: Up = "), e.notes[1])
end)

t.test("Rebind Roulette reshuffles to a new layout on every new island", function()
    local e = env("rebind_roulette", math.random)
    e.challenge.activate(e.ctx(1))
    local layouts = { e.controls:wanted().movement.layout }
    for island = 2, 12 do
        e.challenge.onIsland(e.ctx(island))
        local layout = e.controls:wanted().movement.layout
        t.ok(not rebind.isIdentity(layout))
        t.ok(t.show(layout) ~= t.show(layouts[#layouts]), "island " .. island .. " changed the layout")
        layouts[#layouts + 1] = layout
    end
    t.eq(#e.notes, 12, "one message per layout")
    t.ok(e.notes[2]:find("^Rebind Roulette: "), e.notes[2])
end)

t.test("Rebind Roulette started before island 1 keeps that layout for island 1", function()
    local e = env("rebind_roulette", math.random)
    e.challenge.activate(e.ctx(0))
    local first = e.controls:wanted().movement.layout
    e.challenge.onIsland(e.ctx(1))
    t.eq(e.controls:wanted().movement.layout, first)
    t.eq(#e.notes, 1)
    e.challenge.onIsland(e.ctx(2))
    t.eq(#e.notes, 2)
end)

t.test("Rebind Hell plus Backasswards: whichever key goes forward does nothing", function()
    local e = env("rebind_hell", seq(1))
    e.challenge.activate(e.ctx())
    local b = load().backasswards
    b.activate({ log = function() end, notify = function() end, state = {}, challenge = b,
        services = { controls = e.controls } })
    local m = e.controls:wanted().movement
    t.eq(m.blocked, { forward = true })
    t.eq(m.layout, rebind.shuffle(seq(1)))
end)

return t.run()
