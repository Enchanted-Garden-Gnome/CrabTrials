local t = require("lib.t")
local modrules = require("core.modrules")

t.test("a mod is elemental when it has the Elemental label (its loot pool), whatever its tag", function()
    t.eq(modrules.isElemental({ name = "Fire Shot", tag = "Fire", lootPool = "Elemental" }), true)
    t.eq(modrules.isElemental({ name = "Spore Shot", tag = "None", lootPool = "Elemental" }), true)
    for _, pool in ipairs({ "Damage", "Speed", "Health", "None", "#9", "", nil }) do
        t.eq(modrules.isElemental({ name = "X", tag = "Fire", lootPool = pool }), false, tostring(pool))
    end
end)

t.test("hasElemental looks for at least one elemental mod", function()
    t.eq(modrules.hasElemental({}), false)
    t.eq(modrules.hasElemental({ { name = "Big Shot", lootPool = "Damage" } }), false)
    t.eq(modrules.hasElemental({ { name = "Big Shot", lootPool = "Damage" },
        { name = "Arcane Blast", tag = "None", lootPool = "Elemental" } }), true)
end)

t.test("missing lists wanted names not owned, in wanted order", function()
    local owned = { { name = "Chaotic Shot" }, { name = "Big Shot" } }
    t.eq(modrules.missing(owned, { "Spiral Shot", "Chaotic Shot" }), { "Spiral Shot" })
    t.eq(modrules.missing({}, { "Spiral Shot", "Chaotic Shot" }), { "Spiral Shot", "Chaotic Shot" })
end)

t.test("the start-requirement message names the Elemental label", function()
    local msg = modrules.elementalStartMessage("Crab Bender")
    t.eq(msg, "Crab Bender: you need a weapon mod with the Elemental label before you can start the run")
end)

return t.run()
