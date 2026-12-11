local t = require("lib.t")
local siblings = require("core.siblings")

-- A fake world: chests hold pickups; pickups can be taken (unavailable) or vanish.
local function world()
    local w = { chestList = {}, loose = {}, calls = { chests = 0, pickups = 0, pickupsOf = 0 } }
    function w.pickup(name) return { name = name, available = true } end
    function w.chest(...)
        local c = { valid = true, list = { ... } }
        w.chestList[#w.chestList + 1] = c
        return c
    end
    w.adapter = {
        chests = function() -- a fresh list each call, like FindAllOf
            w.calls.chests = w.calls.chests + 1
            return { table.unpack(w.chestList) }
        end,
        pickupsOf = function(c) w.calls.pickupsOf = w.calls.pickupsOf + 1 return c.list end,
        pickups = function()
            w.calls.pickups = w.calls.pickups + 1
            local all = {}
            for _, c in ipairs(w.chestList) do for _, p in ipairs(c.list) do all[#all + 1] = p end end
            for _, p in ipairs(w.loose) do all[#all + 1] = p end
            return all
        end,
        id = function(a) return a end,
        valid = function(c) return c.valid end,
        available = function(p) return p.available end,
    }
    return w
end

local function names(list)
    local out = {}
    for i, p in ipairs(list or {}) do out[i] = p.name end
    table.sort(out)
    return out
end

local function finder(w, now)
    return siblings.new { world = w.adapter, clock = function() return now.t end }
end

t.test("a chest item's siblings are the other items still on offer in that chest", function()
    local w, now = world(), { t = 0 }
    local a, b, c = w.pickup("a"), w.pickup("b"), w.pickup("c")
    w.chest(a, b, c)
    w.chest(w.pickup("other"))
    c.available = false
    local group, others = finder(w, now):find(a, false)
    t.eq(group, "chest")
    t.eq(names(others), { "b" })
end)

t.test("a loose item has no group unless ground grouping is wanted", function()
    local w, now = world(), { t = 0 }
    local x = w.pickup("x")
    w.loose = { x, w.pickup("y") }
    w.chest(w.pickup("in_chest"))
    local f = finder(w, now)
    t.eq({ f:find(x, false) }, { nil, nil })
    local group, others = f:find(x, true)
    t.eq(group, "ground")
    t.eq(names(others), { "in_chest", "y" })
end)

t.test("taken items drop out on the next look (Faulty Chests)", function()
    local w, now = world(), { t = 0 }
    local a, b = w.pickup("a"), w.pickup("b")
    w.chest(a, b)
    local f = finder(w, now)
    t.eq(names(select(2, f:find(a, false))), { "b" })
    b.available = false
    t.eq(names(select(2, f:find(a, false))), {})
end)

t.test("the chest list is re-read at most once a second", function()
    local w, now = world(), { t = 0 }
    local x = w.pickup("x")
    local f = finder(w, now)
    t.eq(f:find(x, false), nil)
    w.chest(x, w.pickup("y"))
    now.t = 0.5
    t.eq(f:find(x, false), nil)
    t.eq(w.calls.chests, 1)
    now.t = 1.1
    t.eq(f:find(x, false), "chest")
    t.eq(w.calls.chests, 2)
end)

t.test("the island's pickup list is cached for half a second, availability re-checked every time", function()
    local w, now = world(), { t = 0 }
    local x, y = w.pickup("x"), w.pickup("y")
    w.loose = { x, y }
    local f = finder(w, now)
    t.eq(names(select(2, f:find(x, true))), { "y" })
    y.available = false
    t.eq(names(select(2, f:find(x, true))), {})
    w.loose[3] = w.pickup("z")
    t.eq(names(select(2, f:find(x, true))), {})
    t.eq(w.calls.pickups, 1)
    now.t = 0.6
    t.eq(names(select(2, f:find(x, true))), { "z" })
end)

t.test("a remembered chest is re-checked; gone or no longer holding the item -> look again", function()
    local w, now = world(), { t = 0 }
    local a = w.pickup("a")
    local c1 = w.chest(a, w.pickup("b"))
    local f = finder(w, now)
    t.eq(f:find(a, false), "chest")
    c1.valid = false
    t.eq(f:find(a, false), nil)
    now.t = 2
    local c2 = w.chest(a, w.pickup("c"))
    local _, others = f:find(a, false)
    t.eq(names(others), { "c" })
    c2.list = { w.pickup("d") }
    t.eq(f:find(a, false), nil)
end)

t.test("world errors count as nothing found", function()
    local w, now = world(), { t = 0 }
    w.adapter.chests = function() error("boom") end
    w.adapter.pickups = function() error("boom") end
    local f = finder(w, now)
    t.eq({ f:find(w.pickup("x"), true) }, { "ground", {} })
end)

return t.run()
