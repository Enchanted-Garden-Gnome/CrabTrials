-- core/blessing.lua: which portals Death Wish puts its blessing on.
local t = require("lib.t")
local blessing = require("core.blessing")

t.test("in a run every portal gets it except shops", function()
    for _, dest in ipairs({ "Arena", "Horde", "Demolition", "Gauntlet", "Parkour", "Elite", "Boss", "Biome",
        "CrabIsland", "Loop" }) do
        t.eq(blessing.shouldBless(dest, false), true, dest)
    end
    t.eq(blessing.shouldBless("Shop", false), false)
end)

t.test("in the lobby only the New Run portal gets it (island 1)", function()
    t.eq(blessing.shouldBless("NewRun", true), true)
    for _, dest in ipairs({ "ContinueRun", "Arcade", "Holdout", "Lobby" }) do
        t.eq(blessing.shouldBless(dest, true), false, dest)
    end
end)

t.test("portals that lead out of a run are left alone", function()
    t.eq(blessing.shouldBless("Lobby", false), false)
    t.eq(blessing.shouldBless("None", false), false)
    t.eq(blessing.shouldBless(nil, false), false)
end)

t.test("Death Wish is blessing 6 (ECrabBlessing::DeathWish)", function()
    t.eq(blessing.DEATH_WISH, 6)
end)

return t.run()
