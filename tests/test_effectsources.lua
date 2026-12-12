-- core/effectsources.lua: which of the player's damage sources a mod effect (strike, area, ...) comes from.
local t = require("lib.t")
local effectsources = require("core.effectsources")
local blocklist = require("core.blocklist")
local config = require("config")

t.test("effect names from the game's spawnables table match mod names", function()
    t.eq(effectsources.key("FireStrike"), "firestrike")
    t.eq(effectsources.key("FireExplosionDamageArea"), "fireexplosion")
    t.eq(effectsources.key("Fire Strike"), "firestrike")
    t.eq(effectsources.key("Giant Drill"), "giantdrill")
end)

t.test("sources: the equipped mods that make this effect", function()
    local equipped = { weapon = { "Fire Strike", "Bubble Shot" }, ability = { "Fire Explosion", "Spike Strike" },
        melee = { "Fire Claws" } }
    t.eq(effectsources.sources("FireStrike", equipped), { weapon = true })
    t.eq(effectsources.sources("FireExplosionDamageArea", equipped), { ability = true })
    t.eq(effectsources.sources("SpikeStrike", { weapon = { "Spike Strike" }, ability = { "Spike Strike" } }),
        { weapon = true, ability = true })
    t.eq(effectsources.sources("MeteorShowerStrike", equipped), {}, "a perk's effect matches no mod")
    t.eq(effectsources.sources("Landmine", { weapon = { "Landmine Shot" } }), { weapon = true },
        "a short effect name matches the start of a mod name")
end)

t.test("blocked only when every source that could have made it is blocked", function()
    local b = blocklist.new(config.DamageTypes)
    b:block("weapon")
    t.eq(effectsources.blocked({ weapon = true }, b), true)
    t.eq(effectsources.blocked({ weapon = true, ability = true }, b), false, "the ability could have made it")
    t.eq(effectsources.blocked({}, b), false, "a perk's effect")
    b:block("ability")
    t.eq(effectsources.blocked({ weapon = true, ability = true }, b), true)
end)

return t.run()
