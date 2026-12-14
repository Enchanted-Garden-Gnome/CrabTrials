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

t.test("bonusChest: one Legendary chest is the Death Wish bonus", function()
    t.eq(blessing.bonusChest({ "BP_Chest_Regeneration_C", "BP_Chest_Legendary_C", "BP_Chest_Damage_C" }), 2)
    -- a boss gives its own Legendary chest too: only one of the two is the bonus
    t.eq(blessing.bonusChest({ "BP_Chest_Legendary_C", "BP_Chest_Legendary_C", "BP_Chest_Health_C" }), 1)
    t.eq(blessing.bonusChest({ "BP_Chest_Epic_C", "BP_Chest_Secret_C" }), nil)
    t.eq(blessing.bonusChest({}), nil)
end)

t.test("bonusChest: Gauntlet and shops give no bonus chest", function()
    t.eq(blessing.givesBonusChest("Arena"), true)
    t.eq(blessing.givesBonusChest("Boss"), true)
    t.eq(blessing.givesBonusChest("Gauntlet"), false)
    t.eq(blessing.givesBonusChest("Shop"), false)
end)

t.test("Death Wish is blessing 6 (ECrabBlessing::DeathWish)", function()
    t.eq(blessing.DEATH_WISH, 6)
end)

return t.run()
