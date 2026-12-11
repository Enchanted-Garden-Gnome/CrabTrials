-- game/controls.lua: makes the bindings match core/controls every tick (fake InputSettings).
local t = require("lib.t")
local U = require("lib.fakeue")
local controlsMod = require("core.controls")
local rebind = require("core.rebind")

local ORIGINAL_AXES = {
    "W MoveForward 1.0", "S MoveForward -1.0", "Gamepad_LeftY MoveForward 1.0",
    "A MoveRight -1.0", "D MoveRight 1.0", "Gamepad_LeftX MoveRight 1.0", "MouseY LookUp -1.0",
}

local function setup()
    local s = U.install()
    local env = { s = s, logs = {}, menu = false, menuChecks = 0, now = 0 }
    local log = function(m) env.logs[#env.logs + 1] = m end
    env.input = require("game.input").new { log = log }
    env.controls = controlsMod.new { clock = function() return env.now end }
    env.gamestate = { menuOpen = function()
        env.menuChecks = env.menuChecks + 1
        return env.menu
    end }
    env.game = require("game.controls").new { input = env.input, controls = env.controls,
        gamestate = env.gamestate, log = log }
    return env
end

t.test("with nothing claimed the bindings are never touched", function()
    local env = setup()
    for _ = 1, 5 do env.game:tick() end
    t.eq(env.s.rebuilds, 0)
    t.eq(env.menuChecks, 0, "doesn't even look at menus")
    t.eq(U.axes(env.s), ORIGINAL_AXES)
end)

t.test("learns the movement key names on the first tick", function()
    local env = setup()
    env.s.AxisMappings.list[1].Key.KeyName = FName("Up")
    env.game:tick()
    t.eq(env.controls:keyNames().forward, "Up")
end)

t.test("blocked actions go off, and come back when released", function()
    local env = setup()
    env.controls:blockAction("feelin_lucky", "Reload")
    env.game:tick()
    t.eq(U.actionKeys(env.s, "Reload"), { "None", "None" })
    local rebuilds = env.s.rebuilds
    env.game:tick()
    t.eq(env.s.rebuilds, rebuilds, "no rebuild when nothing changed")
    env.controls:release("feelin_lucky")
    env.game:tick()
    t.eq(U.actionKeys(env.s, "Reload"), { "R", "Gamepad_FaceButton_Right" })
end)

t.test("movement claims are applied and restored", function()
    local env = setup()
    env.controls:setMovement("rebind_purgatory", { layout = rebind.inverted(), stick = true })
    env.game:tick()
    t.eq(U.axes(env.s)[1], "W MoveForward -1.0")
    t.eq(U.axes(env.s)[3], "Gamepad_LeftY MoveForward -1.0")
    env.controls:release("rebind_purgatory")
    env.game:tick()
    t.eq(U.axes(env.s), ORIGINAL_AXES)
end)

t.test("a new layout replaces the old one", function()
    local env = setup()
    env.controls:setMovement("r", { layout = rebind.inverted() })
    env.game:tick()
    env.controls:setMovement("r", { layout = { forward = "left", back = "back", left = "forward", right = "right" } })
    env.game:tick()
    t.eq(U.axes(env.s)[1], "W MoveRight -1.0")
    t.eq(U.axes(env.s)[2], "S MoveForward -1.0")
    t.eq(U.axes(env.s)[4], "A MoveForward 1.0")
end)

t.test("an open menu gets the real bindings; closing it re-applies", function()
    local env = setup()
    env.controls:blockAction("g", "Jump")
    env.controls:setMovement("m", { blocked = { forward = true } })
    env.game:tick()
    t.eq(U.actionKeys(env.s, "Jump"), { "None", "None" })
    t.eq(U.axes(env.s)[1], "W MoveForward 0.0")
    env.menu = true
    env.game:tick()
    t.eq(U.actionKeys(env.s, "Jump"), { "SpaceBar", "Gamepad_FaceButton_Bottom" })
    t.eq(U.axes(env.s), ORIGINAL_AXES)
    -- the player rebinds forward to Up in the settings menu
    env.s.AxisMappings.list[1].Key.KeyName = FName("Up")
    env.menu = false
    env.game:tick()
    t.eq(U.actionKeys(env.s, "Jump"), { "None", "None" })
    t.eq(U.axes(env.s)[1], "Up MoveForward 0.0")
    t.eq(env.controls:keyNames().forward, "Up", "key names re-learned after the menu")
    local logged = table.concat(env.logs, "\n")
    t.ok(logged:find("menu open - real key bindings back", 1, true), logged)
    t.ok(logged:find("menu closed - challenge controls on again", 1, true), logged)
end)

t.test("an unstuck window turns the action back on until it ends", function()
    local env = setup()
    env.controls:blockAction("grounded", "Jump")
    env.controls:setUnstuck("grounded", { action = "Jump", uses = 3, seconds = 3, label = "Grounded" })
    env.game:tick()
    t.eq(U.actionKeys(env.s, "Jump"), { "None", "None" })
    env.controls:pressUnstuck()
    env.game:tick()
    t.eq(U.actionKeys(env.s, "Jump"), { "SpaceBar", "Gamepad_FaceButton_Bottom" })
    env.now = 3
    env.game:tick()
    t.eq(U.actionKeys(env.s, "Jump"), { "None", "None" })
end)

t.test("warns once when the unstuck key is also a game binding", function()
    local env = setup()
    env.game = require("game.controls").new { input = env.input, controls = env.controls,
        gamestate = env.gamestate, log = function(m) env.logs[#env.logs + 1] = m end, unstuckKey = "R" }
    env.game:tick()
    env.game:tick()
    t.eq(require("lib.fixtures").countMatching(env.logs, "unstuck key R is also the game's Reload key"), 1)
    t.eq(env.input:actionsOnKey("J"), {})
    t.eq(env.input:actionsOnKey("SpaceBar"), { "Jump" })
end)

t.test("an error while applying is logged and doesn't escape", function()
    local env = setup()
    env.controls:blockAction("x", "Reload")
    _G.StaticFindObject = function() error("game not ready") end
    env.game:tick()
    t.ok(table.concat(env.logs, "\n"):find("couldn't", 1, true))
end)

return t.run()
