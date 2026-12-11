local t = require("lib.t")
local modrules = require("core.modrules")

t.test("the five element tags are elemental, nothing else", function()
    for _, tag in ipairs({ "Ice", "Fire", "Lightning", "Poison", "Arcane" }) do
        t.eq(modrules.isElemental(tag), true, tag)
    end
    for _, tag in ipairs({ "None", "Speed", "Healing", "Bounce", "#9", "", nil }) do
        t.eq(modrules.isElemental(tag), false, tostring(tag))
    end
end)

t.test("hasElemental looks for at least one elemental mod", function()
    t.eq(modrules.hasElemental({}), false)
    t.eq(modrules.hasElemental({ { name = "Big Shot", tag = "None" } }), false)
    t.eq(modrules.hasElemental({ { name = "Big Shot", tag = "None" }, { name = "Fire Shot", tag = "Fire" } }), true)
end)

t.test("missing lists wanted names not owned, in wanted order", function()
    local owned = { { name = "Chaotic Shot" }, { name = "Big Shot" } }
    t.eq(modrules.missing(owned, { "Spiral Shot", "Chaotic Shot" }), { "Spiral Shot" })
    t.eq(modrules.missing({}, { "Spiral Shot", "Chaotic Shot" }), { "Spiral Shot", "Chaotic Shot" })
end)

t.test("the start-requirement message names the elements", function()
    local msg = modrules.elementalStartMessage("Crab Bender")
    t.ok(msg:find("Crab Bender", 1, true) and msg:find("elemental", 1, true) and msg:find("Arcane", 1, true), msg)
end)

return t.run()
