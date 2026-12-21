local t = require("lib.t")
local worldrules = require("core.worldrules")

-- A fake island: lists of facts the rules can look at.
local function world(over)
    local w = { island = "Arena", portals = {}, ground = {}, totems = {}, shop = {}, crystals = 0 }
    for k, v in pairs(over or {}) do w[k] = v end
    return {
        island = w.island,
        portals = function() return w.portals end,
        groundItems = function() return w.ground end,
        totems = function() return w.totems end,
        shopItems = function() return w.shop end,
        crystals = function() return w.crystals end,
    }
end

local function portal(dest, pool) return { kind = "portal", dest = dest, pool = pool or "None" } end

t.test("no rules: nothing is locked", function()
    local r = worldrules.new()
    t.eq(r:check(portal("Arena"), world()), nil)
    t.eq(r:isEmpty(), true)
end)

t.test("portal priority: a matching portal on offer locks the others", function()
    local r = worldrules.new()
    r:add("oh", worldrules.portalPriority("Oh Health: Health portals first", function(p) return p.pool == "Health" end))
    local w = world({ portals = { portal("Arena", "Health"), portal("Elite", "Damage") } })
    t.eq(r:check(portal("Elite", "Damage"), w), "Oh Health: Health portals first")
    t.eq(r:check(portal("Arena", "Health"), w), nil)
    -- no Health portal on offer: free choice
    local w2 = world({ portals = { portal("Arena", "Damage"), portal("Elite", "Speed") } })
    t.eq(r:check(portal("Elite", "Speed"), w2), nil)
end)

t.test("portal priority never locks every portal (two priorities)", function()
    local r = worldrules.new()
    r:add("a", worldrules.portalPriority("A", function(p) return p.pool == "Health" end))
    r:add("b", worldrules.portalPriority("B", function(p) return p.pool == "Greed" end))
    local w = world({ portals = { portal("Arena", "Health"), portal("Arena", "Greed"), portal("Arena", "Speed") } })
    t.eq(r:check(portal("Arena", "Health"), w), nil)
    t.eq(r:check(portal("Arena", "Greed"), w), nil)
    t.eq(r:check(portal("Arena", "Speed"), w) ~= nil, true)
end)

t.test("a removed portal priority stops exempting its portals at once", function()
    local r = worldrules.new()
    local greedRule = worldrules.portalPriority("B", function(p) return p.pool == "Greed" end)   -- still referenced
    r:add("a", worldrules.portalPriority("A", function(p) return p.pool == "Health" end))
    r:add("b", greedRule)
    local w = world({ portals = { portal("Arena", "Health"), portal("Arena", "Greed") } })
    t.eq(r:check(portal("Arena", "Greed"), w), nil)
    r:remove("b")
    t.eq(r:check(portal("Arena", "Greed"), w), "A")
    -- and priorities in another rule set never count
    local other = worldrules.new()
    other:add("b", greedRule)
    t.eq(r:check(portal("Arena", "Greed"), w), "A")
end)

t.test("hold portals: matching items on the ground keep every portal locked", function()
    local r = worldrules.new()
    r:add("spin", worldrules.holdPortals("Spin Cycle: take the Spiral / Chaotic Shot first",
        function(i) return i.name == "Spiral Shot" end))
    t.eq(r:check(portal("Arena"), world({ ground = { { name = "Spiral Shot" } } })),
        "Spin Cycle: take the Spiral / Chaotic Shot first")
    t.eq(r:check(portal("Arena"), world({ ground = { { name = "Big Shot" } } })), nil)
    t.eq(r:check({ kind = "totem", totemType = "Loot" }, world({ ground = { { name = "Spiral Shot" } } })), nil)
end)

t.test("hold portals: %s in the message names the items holding the portals", function()
    local r = worldrules.new()
    r:add("greedy", worldrules.holdPortals("Greedy: pick up %s first", function(i) return i.pool == "Greed" end))
    local one = world({ ground = { { name = "Mega Greed", pool = "Greed" }, { name = "Big Shot", pool = "Damage" } } })
    t.eq(r:check(portal("Arena"), one), "Greedy: pick up Mega Greed first")
    local two = world({ ground = { { name = "Mega Greed", pool = "Greed" }, { name = "Bribe", pool = "Greed" } } })
    t.eq(r:check(portal("Arena"), two), "Greedy: pick up Mega Greed and Bribe first")
    local same = world({ ground = { { name = "Bribe", pool = "Greed" }, { name = "Bribe", pool = "Greed" } } })
    t.eq(r:check(portal("Arena"), same), "Greedy: pick up Bribe first")
    local many = world({ ground = { { name = "A", pool = "Greed" }, { name = "B", pool = "Greed" }, { name = "C", pool = "Greed" } } })
    t.eq(r:check(portal("Arena"), many), "Greedy: pick up A, B and 1 more first")
    -- an item without a name still holds the portals
    t.eq(r:check(portal("Arena"), world({ ground = { { pool = "Greed" } } })), "Greedy: pick up an item first")
end)

t.test("totems first: portals locked while a non-Reroll totem is still up", function()
    local r = worldrules.new()
    r:add("sp", worldrules.totemsFirst("Spiritualist: use the totems first", { Reroll = true }))
    local up = { { totemType = "Loot", exploded = false }, { totemType = "Reroll", exploded = false } }
    t.eq(r:check(portal("Arena"), world({ totems = up })), "Spiritualist: use the totems first")
    local done = { { totemType = "Loot", exploded = true }, { totemType = "Reroll", exploded = false } }
    t.eq(r:check(portal("Arena"), world({ totems = done })), nil)
end)

t.test("spend first: on a shop island, portals locked while something is affordable", function()
    local r = worldrules.new()
    r:add("st", worldrules.spendFirst("Spendthrift"))
    local shop = { { cost = 40 }, { cost = 90 } }
    local totems = { { totemType = "Gamble", cost = 18, exploded = false }, { totemType = "Loot", cost = 0, exploded = false } }
    t.eq(r:check(portal("Arena"), world({ island = "Shop", shop = shop, totems = totems, crystals = 20 })),
        "Spendthrift: you can still afford the Gamble totem (18 crystals) - spend it first")
    t.eq(r:check(portal("Arena"), world({ island = "Shop", shop = shop, totems = {}, crystals = 39 })), nil)
    t.eq(r:check(portal("Arena"), world({ island = "Shop", shop = shop, totems = {}, crystals = 40 })) ~= nil, true)
    t.eq(r:check(portal("Arena"), world({ island = "Arena", shop = shop, crystals = 999 })), nil)
end)

t.test("spend first: the lock says what you can still afford", function()
    local r = worldrules.new()
    r:add("st", worldrules.spendFirst("Spendthrift"))
    local shop = { { cost = 40, name = "Drill Shot" }, { cost = 30, name = "Banana" } }
    t.eq(r:check(portal("Arena"), world({ island = "Shop", shop = shop, crystals = 60 })),
        "Spendthrift: you can still afford Banana (30 crystals) - spend it first")
    local totems = { { totemType = "Reroll", cost = 10, exploded = false } }
    t.eq(r:check(portal("Arena"), world({ island = "Shop", totems = totems, crystals = 15 })),
        "Spendthrift: you can still afford the Reroll totem (10 crystals) - spend it first")
end)

t.test("lockKinds: totems / chests / shop items / pickups by kind", function()
    local r = worldrules.new()
    r:add("hell", worldrules.lockKinds("Iridia's Hell", { totem = true, chest = true }))
    t.eq(r:check({ kind = "totem", totemType = "Loot" }, world()), "Iridia's Hell")
    t.eq(r:check({ kind = "chest" }, world()), "Iridia's Hell")
    t.eq(r:check(portal("Arena"), world()), nil)
end)

t.test("paid things: shop items and totems that cost crystals", function()
    local r = worldrules.new()
    r:add("miser", worldrules.lockPaid("Miser: no spending"))
    t.eq(r:check({ kind = "pickup", cost = 50 }, world()), "Miser: no spending")
    t.eq(r:check({ kind = "pickup", cost = 0 }, world()), nil)
    t.eq(r:check({ kind = "totem", cost = 18 }, world()), "Miser: no spending")
    t.eq(r:check({ kind = "totem", cost = 0 }, world()), nil)
end)

t.test("only on some islands: a rule can be limited", function()
    local r = worldrules.new()
    r:add("bm", worldrules.lockKinds("Button-Masher", { pickup = true, chest = true }, { exceptIslands = { Shop = true } }))
    t.eq(r:check({ kind = "pickup", cost = 0 }, world({ island = "Arena" })), "Button-Masher")
    t.eq(r:check({ kind = "pickup", cost = 30 }, world({ island = "Shop" })), nil)
end)

t.test("remove lifts an owner's rules; errors in a rule are ignored", function()
    local r = worldrules.new()
    r:add("x", worldrules.lockKinds("X", { totem = true }))
    r:add("bad", function() error("boom") end)
    t.eq(r:check({ kind = "totem" }, world()), "X")
    r:remove("x")
    t.eq(r:check({ kind = "totem" }, world()), nil)
end)

t.test("flags: drop and slot purchases can be blocked", function()
    local r = worldrules.new()
    t.eq(r:blocks("drop"), nil)
    r:block("miser", "drop", "Miser: dropping items is off")
    r:block("spec", "slots", "Specialist: no buying slots")
    t.eq(r:blocks("drop"), "Miser: dropping items is off")
    t.eq(r:blocks("slots"), "Specialist: no buying slots")
    r:remove("miser")
    t.eq(r:blocks("drop"), nil)
    t.eq(r:blocks("slots"), "Specialist: no buying slots")
end)

t.test("rock protection is counted like a flag", function()
    local r = worldrules.new()
    t.eq(r:wants("rocks"), false)
    r:want("fragile", "rocks")
    r:want("iridia", "rocks")
    r:remove("fragile")
    t.eq(r:wants("rocks"), true)
    r:remove("iridia")
    t.eq(r:wants("rocks"), false)
end)

t.test("only crystal prices count as spending (some shop items cost health)", function()
    local r = worldrules.new()
    r:add("miser", worldrules.lockPaid("Miser: no spending"))
    t.eq(r:check({ kind = "pickup", cost = 50, currency = "Health" }, world()), nil)
    t.eq(r:check({ kind = "pickup", cost = 50, currency = "MaxHealth" }, world()), nil)
    t.eq(r:check({ kind = "pickup", cost = 50, currency = "Crystal" }, world()), "Miser: no spending")
    local r2 = worldrules.new()
    r2:add("st", worldrules.spendFirst("Spendthrift"))
    local shop = { { cost = 10, currency = "Health" }, { cost = 80, currency = "Crystal" } }
    t.eq(r2:check(portal("Arena"), world({ island = "Shop", shop = shop, crystals = 50 })), nil)
    t.ok(r2:check(portal("Arena"), world({ island = "Shop", shop = shop, crystals = 80 })))
end)

t.test("manual-only locks don't apply to the mod's own auto-loot", function()
    local r = worldrules.new()
    r:add("bm", worldrules.lockKinds("BM", { chest = true }), { manualOnly = true })
    r:add("hell", worldrules.lockKinds("Hell", { totem = true }))
    local chest = { kind = "chest", cost = 0 }
    t.eq(r:check(chest, world()), "BM")
    t.eq(r:check(chest, world(), { auto = true }), nil)
    t.eq(r:check({ kind = "totem", totemType = "Health", cost = 0, exploded = false }, world(), { auto = true }), "Hell")
end)

t.test("isClear: no rules, no flags and no wants", function()
    local r = worldrules.new()
    t.eq(r:isClear(), true)
    r:block("x", "drop", "no")
    t.eq(r:isClear(), false, "a flag")
    r:remove("x")
    r:want("x", "rocks")
    t.eq(r:isClear(), false, "a want")
    r:remove("x")
    t.eq(r:isClear(), true)
end)

return t.run()
