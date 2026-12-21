-- core/autoloot.lua: the game's auto-loot choice, each case taken from what the game did.
local t = require("lib.t")
local autoloot = require("core.autoloot")

local function it(name, category, rarity) return { name = name, category = category, rarity = rarity or "Common" } end
local ROOMY = { owned = {}, free = { WeaponMod = 8, AbilityMod = 8, MeleeMod = 8, Perk = 8 } }
local FULL = { owned = {}, free = { WeaponMod = 0, AbilityMod = 0, MeleeMod = 0, Perk = 0 } }
local function owning(inv, name)
    local o = { owned = { [name] = true }, free = inv.free }
    return o
end

t.test("all fit, same rarity: the first item (14 natural chests)", function()
    local a, i = autoloot.choose({ it("Vampire", "MeleeMod"), it("Liquid Core", "Perk") }, ROOMY)
    t.eq({ a, i }, { "take", 1 })
end)

t.test("all fit: the rarest wins even when it's last (Checklist, 4th of 4)", function()
    local items = { it("Explosive Armor", "Perk"), it("Boomerang Shot", "WeaponMod"), it("High Caliber", "WeaponMod"),
        it("Checklist", "Perk", "Epic") }
    t.eq({ autoloot.choose(items, ROOMY) }, { "take", 4 })
    t.eq({ autoloot.choose({ it("A", "Relic"), it("Ring Of Fury", "Relic", "Epic"), it("B", "Relic") }, FULL) }, { "take", 2 })
end)

t.test("owning an item doesn't beat order at equal rarity (Arcane Blast over an owned Checklist)", function()
    local items = { it("Arcane Blast", "WeaponMod", "Epic"), it("Money Shot", "WeaponMod", "Epic"),
        it("Double Vision", "Perk", "Epic"), it("Checklist", "Perk", "Epic") }
    t.eq({ autoloot.choose(items, owning(ROOMY, "Checklist")) }, { "take", 1 })
end)

t.test("slots full: an item you own still fits (it levels up)", function()
    local items = { it("Personal Space", "Perk"), it("Endurance", "Perk"), it("Vitality", "Perk") }
    t.eq({ autoloot.choose(items, owning(FULL, "Endurance")) }, { "take", 2 })
end)

t.test("fit beats rarity: a fitting Common relic over a non-fitting Epic perk", function()
    local items = { it("Grim Reaper", "Perk", "Epic"), it("Ring Of Healing", "Relic"), it("Hot Shot", "Perk") }
    t.eq({ autoloot.choose(items, FULL) }, { "take", 2 })
    local items2 = { it("Money Is Power", "Perk", "Epic"), it("Liquid Core", "Perk"), it("Faulty Chests", "Perk", "Legendary") }
    t.eq({ autoloot.choose(items2, owning(FULL, "Liquid Core")) }, { "take", 2 })
end)

t.test("among fitting items the rarest wins (new Epic relic over an owned Common perk)", function()
    local items = { it("Liquid Core", "Perk"), it("Ring Of Defense", "Relic", "Epic"), it("Bonus Crystals", "Perk", "Epic") }
    t.eq({ autoloot.choose(items, owning(FULL, "Liquid Core")) }, { "take", 2 })
end)

t.test("nothing fits: salvage the rarest (Epic in the middle, Legendary last)", function()
    t.eq({ autoloot.choose({ it("Bullseye", "Perk"), it("Flammable Armor", "Perk", "Epic"), it("High Voltage", "Perk") }, FULL) },
        { "salvage", 2 })
    t.eq({ autoloot.choose({ it("Hard Target", "Perk"), it("Accelerating Shot", "WeaponMod"), it("Fireslide", "Perk", "Legendary") }, FULL) },
        { "salvage", 3 })
    t.eq({ autoloot.choose({ it("Magnify", "Perk"), it("Valued Customer", "Perk"), it("Elemental Expert", "Perk") }, FULL) },
        { "salvage", 1 })
end)

t.test("keys and other consumables always fit", function()
    t.eq({ autoloot.choose({ it("Key", "Consumable") }, FULL) }, { "take", 1 })
end)

t.test("challenge verdicts: only allowed items are taken, locked ones aren't salvaged either", function()
    local items = { it("Common Perk", "Perk"), it("Epic Perk", "Perk", "Epic"), it("Relic", "Relic") }
    -- Peasant-like: the Epic is salvage-only -> the best allowed fitting item is the first Common
    local v = { "allowed", "salvage", "allowed" }
    t.eq({ autoloot.choose(items, ROOMY, function(i) return v[i] end) }, { "take", 1 })
    -- nothing allowed to take: salvage the rarest one that may be salvaged
    local v2 = { "salvage", "locked", "salvage" }
    t.eq({ autoloot.choose(items, ROOMY, function(i) return v2[i] end) }, { "salvage", 1 })
    -- everything locked: nothing happens
    t.eq({ autoloot.choose(items, ROOMY, function() return "locked" end) }, { nil, nil })
end)

t.test("a maxed item you own (level 255) doesn't fit, even with free slots", function()
    local maxed = { owned = { Endurance = true }, levels = { Endurance = 255 }, free = FULL.free }
    t.eq({ autoloot.choose({ it("Streamer Loot", "Perk"), it("Endurance", "Perk"), it("Danger Close", "Perk") }, maxed) },
        { "salvage", 1 })
    local roomy = { owned = { Endurance = true }, levels = { Endurance = 255 }, free = ROOMY.free }
    t.eq({ autoloot.choose({ it("Endurance", "Perk"), it("Power Armor", "Perk"), it("Special Delivery", "Perk") }, roomy) },
        { "take", 2 })
    t.eq({ autoloot.choose({ it("Damage Aura", "Perk", "Epic"), it("Endurance", "Perk"), it("Speed Demon", "Perk") }, maxed) },
        { "salvage", 1 })
    -- below the cap it still levels up
    local lvl10 = { owned = { Endurance = true }, levels = { Endurance = 10 }, free = FULL.free }
    t.eq({ autoloot.choose({ it("Streamer Loot", "Perk"), it("Endurance", "Perk") }, lvl10) }, { "take", 2 })
end)

t.test("Greed items are never taken, and rank below Epic when salvaging", function()
    t.eq({ autoloot.choose({ it("Double Trouble", "Perk", "Greed"), it("Powerslide", "Perk"), it("Elemental Specialist", "Perk") }, ROOMY) },
        { "take", 2 })
    local wmFull = { owned = {}, free = { WeaponMod = 0, AbilityMod = 8, MeleeMod = 8, Perk = 8 } }
    t.eq({ autoloot.choose({ it("Big Mag", "WeaponMod"), it("Bribe", "Perk", "Greed"), it("Juiced", "WeaponMod", "Epic") }, wmFull) },
        { "salvage", 3 })
    t.eq({ autoloot.choose({ it("Leap Of Faith", "Perk", "Greed") }, ROOMY) }, { "salvage", 1 })
end)

t.test("a relic you already own doesn't fit (relics don't stack): it's salvaged", function()
    local inv = { owned = { Thrusters = true }, levels = { Thrusters = 1 }, free = ROOMY.free }
    t.eq({ autoloot.choose({ it("Thrusters", "Relic") }, inv) }, { "salvage", 1 })
    t.eq({ autoloot.choose({ it("Thrusters", "Relic", "Epic"), it("Ring Of Fury", "Relic") }, inv) }, { "take", 2 })
end)

t.test("relics stop fitting at 10 (the game won't hand out an 11th)", function()
    local full = { owned = {}, levels = {}, free = { WeaponMod = 0, AbilityMod = 0, MeleeMod = 0, Perk = 1, Relic = 0 } }
    t.eq({ autoloot.choose({ it("Ring Of Luck", "Relic", "Epic"), it("Some Perk", "Perk") }, full) }, { "take", 2 })
    local none = { owned = {}, levels = {}, free = { WeaponMod = 0, AbilityMod = 0, MeleeMod = 0, Perk = 0, Relic = 0 } }
    t.eq({ autoloot.choose({ it("Ring Of Luck", "Relic", "Epic") }, none) }, { "salvage", 1 })
end)

-- When to run auto-loot for the player (Button-Masher): chests as { key, unopened, offers }
local function chest(key, unopened, offers) return { key = key, unopened = unopened, offers = offers } end

t.test("due: as soon as a chest is there, once per chest", function()
    local seen = {}
    t.eq(autoloot.due(seen, {}, 10), false, "nothing to loot yet")
    t.eq(autoloot.due(seen, { chest("a", true) }, 10.25), true, "the first chest, at once")
    t.eq(autoloot.due(seen, { chest("a", false, true) }, 10.5), false, "looted: what it left behind is the player's")
    t.eq(autoloot.due(seen, { chest("a", false, false), chest("b", true) }, 12), true, "a late chest")
    t.eq(autoloot.due(seen, { chest("a", false, false), chest("b", false, false) }, 30), false)
end)

t.test("due: a chest opened before the clear counts if it still has items, an empty one doesn't", function()
    t.eq(autoloot.due({}, { chest("a", false, true) }, 1), true)
    t.eq(autoloot.due({}, { chest("a", false, false) }, 1), false)
end)

t.test("due: something that's gone is forgotten (its address can be reused by a new item)", function()
    local seen = {}
    t.eq(autoloot.due(seen, { chest("a", false, true) }, 1), true)
    t.eq(autoloot.due(seen, {}, 2), false)
    t.eq(autoloot.due(seen, { chest("a", false, true) }, 3), true)
end)

t.test("due: a chest that stays shut is tried again every second, 5 times at most", function()
    local seen, shut = {}, { chest("a", true) }
    local calls = 0
    for i = 0, 80 do if autoloot.due(seen, shut, i * 0.25) then calls = calls + 1 end end
    t.eq(calls, 5)
    seen = {}
    t.eq(autoloot.due(seen, shut, 0), true)
    t.eq(autoloot.due(seen, shut, 0.75), false)
    t.eq(autoloot.due(seen, shut, 1), true)
end)

return t.run()
