--[[
    Where an item's data asset lives, worked out from its in-game name, so giving an item the game
    hasn't loaded yet needs no path table. The game's naming (seen in its files):
      /Game/Blueprint/Pickup/<Folder>/<Rarity>/DA_<Prefix>_<Name without spaces>.DA_<Prefix>_<...>
    e.g. Spiral Shot -> WeaponMod/Common/DA_WeaponMod_SpiralShot, Damage Aura -> Perk/Epic/
    DA_Perk_DamageAura, Mega Greed -> Relic/Greed/DA_Relic_MegaGreed.
    The rarity isn't known from the name, so every rarity folder is a candidate (most likely first).
--]]
local assetpaths = {}

local KINDS = {
    weaponMod = { folder = "WeaponMod", prefix = "WeaponMod", rarities = { "Common", "Epic", "Legendary", "Greed" } },
    perk = { folder = "Perk", prefix = "Perk", rarities = { "Common", "Epic", "Legendary", "Greed" } },
    relic = { folder = "Relic", prefix = "Relic", rarities = { "Greed", "Common", "Epic", "Legendary" } },
    abilityMod = { folder = "AbilityMod", prefix = "AbilityMod", rarities = { "Common", "Epic", "Legendary", "Greed" } },
    meleeMod = { folder = "MeleeMod", prefix = "MeleeMod", rarities = { "Common", "Epic", "Legendary", "Greed" } },
}

-- "Ring Of Favoritism" -> "RingOfFavoritism" (letters and digits only)
function assetpaths.fileName(name)
    return (name:gsub("[^%w]", ""))
end

-- Full object paths to try, most likely first.
function assetpaths.candidates(kind, name)
    local k = KINDS[kind]
    if not k then error("assetpaths: unknown kind " .. tostring(kind), 2) end
    local file = string.format("DA_%s_%s", k.prefix, assetpaths.fileName(name))
    local out = {}
    for _, rarity in ipairs(k.rarities) do
        out[#out + 1] = string.format("/Game/Blueprint/Pickup/%s/%s/%s.%s", k.folder, rarity, file, file)
    end
    return out
end

return assetpaths
