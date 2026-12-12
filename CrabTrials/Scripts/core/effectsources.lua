--[[
    Which of the player's damage sources (weapon, ability, melee) a mod effect comes from. Mod effects
    (strikes, damage areas, ...) are listed in the game's spawnables table under names like
    "FireStrike" or "FireExplosionDamageArea", which match the mods that make them ("Fire Strike",
    "Fire Explosion"). An effect whose name matches none of the player's mods - a perk's, like
    "MeteorShowerStrike" - has no source and is never blocked.
--]]
local effectsources = {}

local SOURCES = { "weapon", "ability", "melee" }

-- "FireExplosionDamageArea" / "Fire Explosion" -> "fireexplosion"
function effectsources.key(name)
    return (tostring(name):gsub("DamageArea$", ""):gsub("[^%w]", ""):lower())
end

-- equipped = { weapon = { mod names }, ability = { ... }, melee = { ... } }
-- Returns { [source] = true } for each source with a mod that makes this effect. A mod matches when
-- its name is the effect's name, or starts with it ("Landmine" -> "Landmine Shot").
function effectsources.sources(effectName, equipped)
    local effect = effectsources.key(effectName)
    local out = {}
    if effect == "" then return out end
    for _, source in ipairs(SOURCES) do
        for _, mod in ipairs((equipped or {})[source] or {}) do
            local m = effectsources.key(mod)
            if m == effect or m:sub(1, #effect) == effect then out[source] = true end
        end
    end
    return out
end

-- Blocked only when every source that could have made it is blocked (a perk's effect never is).
function effectsources.blocked(sources, blocklist)
    local any = false
    for source in pairs(sources) do
        any = true
        if not blocklist:isBlocked(source) then return false end
    end
    return any
end

return effectsources
