local t = require("lib.t")
local damagelimit = require("core.damagelimit")

t.test("new run: damage is counted from the value at run start", function()
    local d = damagelimit.new(1000)
    d:start(true, 40)
    local r = d:observe(40, false)
    t.eq({ r.taken, r.left, r.kill, r.doomed }, { 0, 1000, false, false })
    r = d:observe(340, false)
    t.eq({ r.taken, r.left }, { 300, 700 })
end)

t.test("continued run: the game's restored counter already holds the run's damage", function()
    local d = damagelimit.new(1000)
    d:start(false, 650)
    local r = d:observe(650, false)
    t.eq({ r.taken, r.left }, { 650, 350 })
end)

t.test("if the game resets its counter after the run started, counting restarts from 0", function()
    local d = damagelimit.new(1000)
    d:start(true, 500)          -- stale value from before the run
    local r = d:observe(20, false)
    t.eq({ r.taken, r.left }, { 20, 980 })
    r = d:observe(120, false)
    t.eq(r.taken, 120)
end)

t.test("exactly the limit is fine; going past it kills once, then retries every few polls", function()
    local d = damagelimit.new(1000, 4)
    d:start(true, 0)
    t.eq(d:observe(1000, false).kill, false)
    local r = d:observe(1001, false)
    t.eq({ r.kill, r.doomed, r.left }, { true, true, 0 })
    local kills = {}
    for _ = 1, 8 do kills[#kills + 1] = d:observe(1001, false).kill end
    t.eq(kills, { false, false, false, true, false, false, false, true })
end)

t.test("no retries while dead; retries again if the player comes back (revive)", function()
    local d = damagelimit.new(1000, 2)
    d:start(true, 0)
    t.eq(d:observe(1500, false).kill, true)
    t.eq(d:observe(1500, true).kill, false)
    t.eq(d:observe(1500, true).kill, false)
    local r1 = d:observe(1500, false)
    local r2 = d:observe(1500, false)
    t.ok(r1.kill or r2.kill)
    t.eq(d:observe(1500, false).doomed, true)
end)

t.test("an unreadable counter changes nothing", function()
    local d = damagelimit.new(1000)
    d:start(true, nil)
    local r = d:observe(nil, false)
    t.eq({ r.taken, r.left, r.kill }, { 0, 1000, false })
    d:observe(200, false)
    r = d:observe(nil, false)
    t.eq({ r.taken, r.left, r.kill }, { 200, 800, false })
end)

t.test("damage taken by armor doesn't count", function()
    local d = damagelimit.new(1000)
    d:start(true, 0, {})
    d:hit(60, true)          -- 60 off a plate
    t.eq(d:observe(60, false).left, 1000)
    d:hit(100, false)        -- 40 off your health
    d:hit(1100, true)
    d:hit(1125, false)       -- two hits between polls
    local r = d:observe(1125, false)
    t.eq({ r.taken, r.left, r.kill }, { 65, 935, false })
    r = d:observe(1125 + 936, false)   -- the last hit isn't reported when it eliminates you
    t.eq({ r.taken, r.kill }, { 1001, true })
end)

t.test("armor on a new run whose counter wasn't reset yet", function()
    local d = damagelimit.new(1000)
    d:start(true, 500, {})
    d:hit(30, true)          -- reset to 0, then a hit, before any poll
    t.eq(d:observe(30, false).taken, 0)
    d:hit(50, false)
    t.eq(d:observe(50, false).taken, 20)
end)

t.test("a continued run knows how much of the restored damage was armor, on any island it goes back to", function()
    local keep = {}
    local d = damagelimit.new(1000)
    d:start(true, 0, keep)
    d:hit(100, true)
    d:hit(150, false)        -- the game saves here: 50 health
    d:hit(450, true)
    d:hit(460, false)
    for _, case in ipairs({ { 0, 0 }, { 100, 0 }, { 150, 50 }, { 460, 60 } }) do
        local again = damagelimit.new(1000)
        again:start(false, 0, require("core.serialize").parse(require("core.serialize").dump(keep)))
        t.eq(again:observe(case[1], false).taken, case[2], "restored " .. case[1])
    end
    -- played on from 150: what happened after it the first time no longer counts
    local again = damagelimit.new(1000)
    again:start(false, 0, keep)
    again:observe(150, false)
    again:hit(500, false)
    t.eq(again:observe(500, false).taken, 400)
    again:hit(700, true)
    t.eq(again:observe(700, false).taken, 400)
end)

t.test("a saved run without (or with broken) armor notes counts everything", function()
    for _, keep in ipairs({ {}, { armor = 5 }, { armor = { 7, { damage = "x" }, {} } } }) do
        local d = damagelimit.new(1000)
        d:start(false, 300, keep)
        t.eq(d:observe(300, false).taken, 300)
        d:hit(400, true)
        t.eq(d:observe(400, false).taken, 300)
    end
end)

return t.run()
