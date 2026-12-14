-- Small decisions about weapon mods (Crab Bender, Spin Cycle). Mods are { name, lootPool, ... }
-- where lootPool is the ECrabLootPool name: the label (word + icon) shown on the item, e.g. "Elemental".
local modrules = {}

-- A weapon mod is elemental when it has the Elemental label. (Not its hidden pickup tag: Spore
-- Shot, Arcane Blast and Random Shot are Elemental but have no tag.)
function modrules.isElemental(mod)
    return type(mod) == "table" and mod.lootPool == "Elemental"
end

function modrules.hasElemental(mods)
    for _, m in ipairs(mods or {}) do
        if modrules.isElemental(m) then return true end
    end
    return false
end

-- Names in wanted that no mod in owned has, in wanted order.
function modrules.missing(owned, wanted)
    local have = {}
    for _, m in ipairs(owned or {}) do have[m.name] = true end
    local list = {}
    for _, name in ipairs(wanted) do
        if not have[name] then list[#list + 1] = name end
    end
    return list
end

function modrules.elementalStartMessage(label)
    return string.format("%s: you need a weapon mod with the Elemental label before you can start the run", label)
end

return modrules
