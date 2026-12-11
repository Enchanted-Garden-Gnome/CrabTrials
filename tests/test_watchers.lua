local t = require("lib.t")
local watchers = require("core.watchers")

local function newSet()
    local logs = {}
    return watchers.new(function(s) logs[#logs + 1] = s end), logs
end

t.test("watchers run in the order they were added, with the state", function()
    local w = newSet()
    local seen = {}
    w:add("a", function(state) seen[#seen + 1] = "a" .. state.island end)
    w:add("b", function(state) seen[#seen + 1] = "b" .. state.island end)
    w:run({ island = 3 })
    t.eq(seen, { "a3", "b3" })
end)

t.test("adding the same owner again replaces its watcher; remove drops it", function()
    local w = newSet()
    local seen = {}
    w:add("a", function() seen[#seen + 1] = 1 end)
    w:add("a", function() seen[#seen + 1] = 2 end)
    w:run({})
    t.eq(seen, { 2 })
    w:remove("a")
    t.eq(w:isEmpty(), true)
    w:run({})
    t.eq(seen, { 2 })
end)

t.test("a watcher returning true is done and removed", function()
    local w = newSet()
    local n = 0
    w:add("a", function() n = n + 1 return n >= 2 end)
    w:run({}) w:run({}) w:run({})
    t.eq(n, 2)
    t.eq(w:isEmpty(), true)
end)

t.test("an erroring watcher is logged (a few times, not every tick) and the others still run", function()
    local w, logs = newSet()
    local ran = 0
    w:add("bad", function() error("oops") end)
    w:add("good", function() ran = ran + 1 end)
    for _ = 1, 10 do w:run({}) end
    t.eq(ran, 10)
    t.eq(#logs, 3)
    t.ok(logs[1]:find("bad", 1, true) and logs[1]:find("oops", 1, true), logs[1])
end)

t.test("a watcher may remove itself or others while running", function()
    local w = newSet()
    local seen = {}
    w:add("a", function() seen[#seen + 1] = "a" w:remove("b") end)
    w:add("b", function() seen[#seen + 1] = "b" end)
    w:run({})
    w:run({})
    t.eq(seen, { "a", "a" })
end)

return t.run()
