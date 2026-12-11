-- game/input.lua against a fake InputSettings (tests/lib/fakeue.lua).
local t = require("lib.t")
local U = require("lib.fakeue")
local rebind = require("core.rebind")

local ORIGINAL_AXES = {
    "W MoveForward 1.0", "S MoveForward -1.0", "Gamepad_LeftY MoveForward 1.0",
    "A MoveRight -1.0", "D MoveRight 1.0", "Gamepad_LeftX MoveRight 1.0", "MouseY LookUp -1.0",
}

local function setup()
    local s = U.install()
    local logs = {}
    local input = require("game.input").new { log = function(m) logs[#logs + 1] = m end }
    return s, input, logs
end

t.test("actions still switch off and on (existing API)", function()
    local s, input = setup()
    input:setEnabled("Jump", false)
    t.eq(U.actionKeys(s, "Jump"), { "None", "None" })
    t.eq(input:keysOf("Jump"), { "SpaceBar", "Gamepad_FaceButton_Bottom" })
    t.eq(input:isEnabled("Jump"), false)
    input:setEnabled("Jump", true)
    t.eq(U.actionKeys(s, "Jump"), { "SpaceBar", "Gamepad_FaceButton_Bottom" })
end)

t.test("axisEntries reads the movement mappings", function()
    local _, input = setup()
    local entries = input:axisEntries()
    t.eq(#entries, 7)
    t.eq(entries[1], { axis = "MoveForward", key = "W", scale = 1.0 })
    t.eq(entries[4], { axis = "MoveRight", key = "A", scale = -1.0 })
end)

t.test("applyAxes writes a plan; restoreAxes puts every entry back", function()
    local s, input, logs = setup()
    local plan = rebind.axisPlan(input:axisEntries(), { layout = rebind.inverted(), stick = true })
    input:applyAxes(plan)
    t.eq(U.axes(s), {
        "W MoveForward -1.0", "S MoveForward 1.0", "Gamepad_LeftY MoveForward -1.0",
        "A MoveRight 1.0", "D MoveRight -1.0", "Gamepad_LeftX MoveRight -1.0", "MouseY LookUp -1.0",
    })
    t.eq(s.rebuilds, 1)
    t.eq(input:axesChanged(), true)
    local logged = table.concat(logs, "\n")
    t.ok(logged:find("W: MoveForward 1.0 -> MoveForward -1.0", 1, true), logged)
    input:restoreAxes()
    t.eq(U.axes(s), ORIGINAL_AXES)
    t.eq(s.rebuilds, 2)
    t.eq(input:axesChanged(), false)
    input:restoreAxes()
    t.eq(s.rebuilds, 2, "restoring with nothing changed doesn't rebuild")
end)

t.test("a second plan is made from the original bindings and replaces the first", function()
    local s, input = setup()
    input:applyAxes(rebind.axisPlan(input:axisEntries(), { layout = rebind.inverted() }))
    t.eq(input:axisEntries()[1], { axis = "MoveForward", key = "W", scale = 1.0 }, "originals while changed")
    local swap = { forward = "left", back = "back", left = "forward", right = "right" }
    input:applyAxes(rebind.axisPlan(input:axisEntries(), { layout = swap }))
    t.eq(U.axes(s), {
        "W MoveRight -1.0", "S MoveForward -1.0", "Gamepad_LeftY MoveForward 1.0",
        "A MoveForward 1.0", "D MoveRight 1.0", "Gamepad_LeftX MoveRight 1.0", "MouseY LookUp -1.0",
    })
    input:restoreAxes()
    t.eq(U.axes(s), ORIGINAL_AXES)
end)

t.test("an empty plan just restores", function()
    local s, input = setup()
    input:applyAxes(rebind.axisPlan(input:axisEntries(), { layout = rebind.inverted() }))
    input:applyAxes({})
    t.eq(U.axes(s), ORIGINAL_AXES)
    t.eq(input:axesChanged(), false)
end)

t.test("restoreAll puts back actions and axes", function()
    local s, input = setup()
    input:setEnabled("Reload", false)
    input:applyAxes(rebind.axisPlan(input:axisEntries(), { blocked = { forward = true } }))
    t.eq(U.axes(s)[1], "W MoveForward 0.0")
    input:restoreAll()
    t.eq(U.axes(s), ORIGINAL_AXES)
    t.eq(U.actionKeys(s, "Reload"), { "R", "Gamepad_FaceButton_Right" })
end)

t.test("restore skips an entry whose key changed under us, and says so", function()
    local s, input, logs = setup()
    input:applyAxes(rebind.axisPlan(input:axisEntries(), { layout = rebind.inverted() }))
    s.AxisMappings.list[1].Key.KeyName = FName("Up")   -- the game rebuilt the list behind our back
    input:restoreAxes()
    t.eq(U.axes(s)[1], "Up MoveForward -1.0")
    t.eq(U.axes(s)[2], "S MoveForward -1.0")
    t.ok(table.concat(logs, "\n"):find("not restoring axis entry 1", 1, true))
end)

return t.run()
