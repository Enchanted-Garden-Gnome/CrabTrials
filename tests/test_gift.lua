-- core/gift.lua: give in the lobby, take back when switched off, top up on a new run.
local t = require("lib.t")
local gift = require("core.gift")
local fakeloadout = require("lib.fakeloadout")

local function env(opts)
    local inv, loadout = fakeloadout.new(opts)
    local e = { inv = inv, notes = {}, logs = {} }
    e.ctx = { services = { loadout = loadout }, challenge = { id = "c", name = "Chal" },
        notify = function(s) e.notes[#e.notes + 1] = s end, log = function(s) e.logs[#e.logs + 1] = s end }
    return e
end

local function names(list) local out = {} for i, x in ipairs(list) do out[i] = x.name end return out end

t.test("gift: switch on gives what's missing, off takes back only that", function()
    local g = gift.new { kind = "weaponMod", names = { "Spiral Shot", "Chaotic Shot" } }
    local e = env({ mods = { { name = "Chaotic Shot" } } })
    t.eq(g:switch(e.ctx, true), true)
    t.eq(names(e.inv.mods), { "Chaotic Shot", "Spiral Shot" })
    t.eq(e.notes, { "Chal: you got Spiral Shot" })
    t.eq(g:switch(e.ctx, false), true)
    t.eq(names(e.inv.mods), { "Chaotic Shot" })
end)

t.test("gift: no room refuses and gives nothing", function()
    local g = gift.new { kind = "weaponMod", names = { "Spiral Shot", "Chaotic Shot" } }
    local e = env({ freeSlots = 1 })
    t.eq(g:switch(e.ctx, true), false)
    t.eq(e.inv.mods, {})
    t.eq(e.notes, { "Chal needs 2 free weapon mod slots for Spiral Shot and Chaotic Shot" })
end)

t.test("gift: custom texts", function()
    local g = gift.new { kind = "relic", names = { "A", "B" },
        noRoom = function(name, missing) return name .. " no room " .. #missing end,
        gotText = function(name, got) return name .. " got " .. #got end }
    local e = env({ relics = { { name = "x1" }, { name = "x2" }, { name = "x3" }, { name = "x4" }, { name = "x5" },
        { name = "x6" }, { name = "x7" }, { name = "x8" }, { name = "x9" } } })
    t.eq(g:switch(e.ctx, true), false)
    t.eq(e.notes, { "Chal no room 2" })
    local e2 = env()
    t.eq(g:switch(e2.ctx, true), true)
    t.eq(e2.notes, { "Chal got 2" })
end)

t.test("gift: a failed give undoes the rest", function()
    local g = gift.new { kind = "perk", names = { "P1", "P2" } }
    local e = env({ giveFails = { P2 = true } })
    t.eq(g:switch(e.ctx, true), false)
    t.eq(e.inv.perks, {})
    t.eq(e.notes, { "Chal: couldn't give you P2" })
end)

t.test("gift: already owned - nothing given, nothing said, switching off keeps it", function()
    local g = gift.new { kind = "perk", names = { "P1" } }
    local e = env({ perks = { { name = "P1" } } })
    t.eq(g:switch(e.ctx, true), true)
    t.eq(e.notes, {})
    g:switch(e.ctx, false)
    t.eq(names(e.inv.perks), { "P1" })
end)

t.test("gift: switching on again (new lobby map) keeps track of what it gave and still holds", function()
    local g = gift.new { kind = "perk", names = { "P1" } }
    local e = env()
    g:switch(e.ctx, true)
    t.eq(g:switch(e.ctx, true), true, "already held: nothing to give")
    g:switch(e.ctx, false)
    t.eq(e.inv.perks, {}, "still taken back when switched off")
end)

t.test("gift: switching on again after the items were lost gives them again", function()
    local g = gift.new { kind = "perk", names = { "P1" } }
    local e = env()
    g:switch(e.ctx, true)
    e.inv.perks = {}   -- the lobby reloaded and the game cleared the inventory
    t.eq(g:switch(e.ctx, true), true)
    t.eq(names(e.inv.perks), { "P1" })
    t.eq(e.notes, { "Chal: you got P1", "Chal: you got P1" })
end)

t.test("gift: after forget, switching off keeps them", function()
    local g = gift.new { kind = "relic", names = { "A" } }
    local e = env()
    g:switch(e.ctx, true)
    g:forget()
    g:switch(e.ctx, false)
    t.eq(names(e.inv.relics), { "A" })
end)

t.test("gift: topUp gives what's missing and fits, and says what didn't fit", function()
    local g = gift.new { kind = "weaponMod", names = { "Spiral Shot", "Chaotic Shot" } }
    local e = env({ freeSlots = 1 })
    g:topUp(e.ctx)
    t.eq(names(e.inv.mods), { "Spiral Shot" })
    t.eq(e.notes, { "Chal: you got Spiral Shot", "Chal: no free weapon mod slot for Chaotic Shot" })
    local e2 = env({ mods = { { name = "Spiral Shot" }, { name = "Chaotic Shot" } } })
    g:topUp(e2.ctx)
    t.eq(e2.notes, {}, "nothing missing: nothing said")
end)

t.test("gift: unknown kind is an error at load", function()
    t.ok(not pcall(gift.new, { kind = "hat", names = {} }))
end)

return t.run()
