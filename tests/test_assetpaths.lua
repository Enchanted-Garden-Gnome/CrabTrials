-- core/assetpaths.lua: where an item's data asset lives, worked out from its name.
local t = require("lib.t")
local assetpaths = require("core.assetpaths")

local function has(list, x)
    for _, v in ipairs(list) do if v == x then return true end end
    return false
end

t.test("assetpaths: name to file name", function()
    t.eq(assetpaths.fileName("Ring Of Favoritism"), "RingOfFavoritism")
    t.eq(assetpaths.fileName("Mega Greed"), "MegaGreed")
    t.eq(assetpaths.fileName("Spiral Shot"), "SpiralShot")
    t.eq(assetpaths.fileName("Iridia's Gift-Wrap"), "IridiasGiftWrap")
end)

t.test("assetpaths: candidates contain today's known paths", function()
    t.ok(has(assetpaths.candidates("weaponMod", "Spiral Shot"),
        "/Game/Blueprint/Pickup/WeaponMod/Common/DA_WeaponMod_SpiralShot.DA_WeaponMod_SpiralShot"))
    t.ok(has(assetpaths.candidates("perk", "Damage Aura"),
        "/Game/Blueprint/Pickup/Perk/Epic/DA_Perk_DamageAura.DA_Perk_DamageAura"))
    t.ok(has(assetpaths.candidates("relic", "Ring Of Favoritism"),
        "/Game/Blueprint/Pickup/Relic/Greed/DA_Relic_RingOfFavoritism.DA_Relic_RingOfFavoritism"))
end)

t.test("assetpaths: relics try the Greed folder first, other kinds Common first", function()
    t.ok(assetpaths.candidates("relic", "X")[1]:find("/Relic/Greed/", 1, true))
    t.ok(assetpaths.candidates("perk", "X")[1]:find("/Perk/Common/", 1, true))
    t.eq(#assetpaths.candidates("perk", "X"), 4)
end)

t.test("assetpaths: unknown kind is an error", function()
    t.ok(not pcall(assetpaths.candidates, "hat", "X"))
end)

t.test("assetpaths: ability and melee mods", function()
    t.ok(has(assetpaths.candidates("abilityMod", "Bubble Blast"),
        "/Game/Blueprint/Pickup/AbilityMod/Epic/DA_AbilityMod_BubbleBlast.DA_AbilityMod_BubbleBlast"))
    t.ok(has(assetpaths.candidates("meleeMod", "Knockback Claws"),
        "/Game/Blueprint/Pickup/MeleeMod/Common/DA_MeleeMod_KnockbackClaws.DA_MeleeMod_KnockbackClaws"))
end)

return t.run()
