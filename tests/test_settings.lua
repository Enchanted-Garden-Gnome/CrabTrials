local t = require("lib.t")
local settings = require("core.settings")

local function cfg()
    return { Hotkey = "F5", LogState = false, Grounded = { UnstuckKey = "J" } }
end

local function find(rows, key)
    for i, r in ipairs(rows) do if r.key == key then return r, i end end
end

t.test("no saved settings: config.lua's values stay", function()
    local c = cfg()
    local s = settings.new(c, nil)
    t.eq(c.Hotkey, "F5")
    t.eq(find(s:rows(), "menuKey").value, "F5")
    t.eq(find(s:rows(), "unstuckKey").value, "J")
    t.eq(find(s:rows(), "logState").value, "Off")
    t.eq(s:data(), {})
end)

t.test("saved settings are applied to the config", function()
    local c = cfg()
    settings.new(c, { menuKey = "F8", unstuckKey = "K", logState = true })
    t.eq(c.Hotkey, "F8")
    t.eq(c.Grounded.UnstuckKey, "K")
    t.eq(c.LogState, true)
end)

t.test("a saved value that isn't one of the choices is ignored", function()
    local c = cfg()
    settings.new(c, { menuKey = "ESCAPE", unstuckKey = 7, logState = "yes" })
    t.eq(c.Hotkey, "F5")
    t.eq(c.Grounded.UnstuckKey, "J")
    t.eq(c.LogState, false)
end)

t.test("cycling steps through the choices and wraps around", function()
    local c = cfg()
    local s = settings.new(c, nil)
    local _, i = find(s:rows(), "menuKey")
    s:cycle(i, 1)
    t.eq(c.Hotkey, "F6")
    s:cycle(i, -1) s:cycle(i, -1)
    t.eq(c.Hotkey, "F4")
    for _ = 1, 4 do s:cycle(i, -1) end
    t.eq(c.Hotkey, "F12")
    local _, l = find(s:rows(), "logState")
    s:cycle(l, 1)
    t.eq(c.LogState, true)
    t.eq(find(s:rows(), "logState").value, "On")
end)

t.test("only changed values are saved, so config.lua stays the default for the rest", function()
    local c = cfg()
    local s = settings.new(c, nil)
    local _, i = find(s:rows(), "unstuckKey")
    s:cycle(i, 1)
    t.eq(s:data(), { unstuckKey = c.Grounded.UnstuckKey })
    t.ok(c.Grounded.UnstuckKey ~= "J", "changed")
    -- back to the default: nothing to save
    s:cycle(i, -1)
    t.eq(s:data(), {})
end)

t.test("a config.lua key that isn't in the list is kept as the first choice", function()
    local c = cfg()
    c.Hotkey = "INSERT"
    local s = settings.new(c, nil)
    local _, i = find(s:rows(), "menuKey")
    t.eq(find(s:rows(), "menuKey").value, "INSERT")
    s:cycle(i, 1)
    t.eq(c.Hotkey, "F1")
    s:cycle(i, -1)
    t.eq(c.Hotkey, "INSERT")
end)

t.test("every key a setting can take, for registering the key binds once", function()
    local c = cfg()
    local s = settings.new(c, nil)
    local keys = s:choices("menuKey")
    t.eq(#keys, 12)
    t.eq(keys[1], "F1")
    t.ok(#s:choices("unstuckKey") >= 5, "a few unstuck keys")
end)

return t.run()
