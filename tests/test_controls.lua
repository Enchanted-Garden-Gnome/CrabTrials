local t = require("lib.t")
local controls = require("core.controls")
local rebind = require("core.rebind")

local function fakeClock()
    local c = { now = 100 }
    c.fn = function() return c.now end
    return c
end

local function new()
    local clock = fakeClock()
    return controls.new { clock = clock.fn }, clock
end

t.test("nothing claimed means nothing wanted", function()
    local c = new()
    t.eq(c:isEmpty(), true)
    t.eq(c:wanted(), { actions = {}, movement = nil })
    t.eq(controls.hasEffect(c:wanted()), false)
end)

t.test("blocked actions are the union of every owner's, released per owner", function()
    local c = new()
    c:blockAction("a", "Reload")
    c:blockAction("b", "Jump")
    c:blockAction("b", "Reload")
    t.eq(c:wanted().actions, { Reload = true, Jump = true })
    c:release("b")
    t.eq(c:wanted().actions, { Reload = true })
    c:release("a")
    t.eq(c:isEmpty(), true)
end)

t.test("movement claims compose in claim order and block directions", function()
    local c = new()
    c:setMovement("inv", { layout = rebind.inverted(), stick = true })
    local m = c:wanted().movement
    t.eq(m, { layout = rebind.inverted(), blocked = {}, stick = true })
    c:setMovement("noforward", { blocked = { forward = true } })
    m = c:wanted().movement
    t.eq(m.layout, rebind.inverted())
    t.eq(m.blocked, { forward = true })
    t.eq(m.stick, false, "the stick only follows when every claim allows it")
    c:release("noforward")
    c:setMovement("inv2", { layout = rebind.inverted(), stick = true })
    t.eq(c:wanted().movement, nil, "two inversions cancel out - nothing to change")
end)

t.test("setMovement replaces an owner's earlier claim", function()
    local c = new()
    local a = { forward = "left", back = "right", left = "forward", right = "back" }
    c:setMovement("r", { layout = rebind.inverted() })
    c:setMovement("r", { layout = a })
    t.eq(c:wanted().movement.layout, a)
end)

t.test("menu open: nothing is effective", function()
    local c = new()
    c:blockAction("a", "Reload")
    c:setMovement("m", { layout = rebind.inverted() })
    t.eq(controls.effective(c:wanted(), true), { actions = {}, movement = nil })
    t.eq(controls.effective(c:wanted(), false), c:wanted())
end)

t.test("diff lists actions to switch and whether movement changes", function()
    local empty = { actions = {}, movement = nil }
    local inv = { layout = rebind.inverted(), blocked = {}, stick = true }
    local a = { actions = { Reload = true, Jump = true }, movement = inv }
    t.eq(controls.diff(empty, a), { disable = { "Jump", "Reload" }, enable = {}, movement = "apply" })
    t.eq(controls.diff(a, a), { disable = {}, enable = {}, movement = nil })
    local b = { actions = { Jump = true }, movement = { layout = rebind.inverted(), blocked = {}, stick = true } }
    t.eq(controls.diff(a, b), { disable = {}, enable = { "Reload" }, movement = nil })
    local c = { actions = { Jump = true }, movement = { layout = rebind.inverted(), blocked = { forward = true } } }
    t.eq(controls.diff(b, c).movement, "apply")
    t.eq(controls.diff(c, empty), { disable = {}, enable = { "Jump" }, movement = "restore" })
end)

local GROUNDED = { action = "Jump", uses = 3, seconds = 3, label = "Grounded" }

t.test("unstuck lifts the block for its seconds and counts uses", function()
    local c, clock = new()
    c:blockAction("g", "Jump")
    t.eq(c:pressUnstuck(), nil, "no unstuck set up yet")
    c:setUnstuck("g", GROUNDED)
    local r = c:pressUnstuck()
    t.eq(r, { status = "granted", left = 2, seconds = 3, label = "Grounded", action = "Jump" })
    t.eq(c:wanted().actions, {})
    clock.now = 102.9
    t.eq(c:wanted().actions, {})
    t.eq(c:pressUnstuck().status, "active", "pressing again while it's on costs nothing")
    clock.now = 103
    t.eq(c:wanted().actions, { Jump = true })
    t.eq(c:pressUnstuck().left, 1)
    clock.now = 110
    t.eq(c:pressUnstuck().left, 0)
    clock.now = 120
    t.eq(c:pressUnstuck(), { status = "out", label = "Grounded", action = "Jump", uses = 3 })
    t.eq(c:wanted().actions, { Jump = true })
end)

t.test("resetUnstuck gives the uses back; release ends an open window", function()
    local c, clock = new()
    c:blockAction("g", "Jump")
    c:setUnstuck("g", GROUNDED)
    for _ = 1, 3 do
        c:pressUnstuck()
        clock.now = clock.now + 10
    end
    t.eq(c:pressUnstuck().status, "out")
    c:resetUnstuck("g")
    t.eq(c:pressUnstuck().left, 2)
    c:release("g")
    t.eq(c:pressUnstuck(), nil)
    c:blockAction("g", "Jump")
    t.eq(c:wanted().actions, { Jump = true }, "the old window doesn't survive a release")
end)

t.test("unstuck messages are short", function()
    t.eq(controls.unstuckMessage({ status = "granted", left = 2, seconds = 3, label = "Grounded", action = "Jump" }),
        "Grounded: Jump on for 3s (2 left this island)")
    t.eq(controls.unstuckMessage({ status = "granted", left = 1, seconds = 3, label = "Grounded", action = "Jump" }),
        "Grounded: Jump on for 3s (1 left this island)")
    t.eq(controls.unstuckMessage({ status = "out", label = "Grounded", action = "Jump", uses = 3 }),
        "Grounded: no unstucks left this island")
    t.eq(controls.unstuckMessage({ status = "active" }), nil)
    t.eq(controls.unstuckMessage(nil), nil)
end)

t.test("key names default to WASD until the real ones are known", function()
    local c = new()
    t.eq(c:keyNames(), { forward = "W", back = "S", left = "A", right = "D" })
    c:setKeyNames({ forward = "Up", left = "Left" })
    t.eq(c:keyNames(), { forward = "Up", back = "S", left = "Left", right = "D" })
end)

return t.run()
