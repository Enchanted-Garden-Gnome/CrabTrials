-- Small decisions about weapon mods (Crab Bender, Spin Cycle). Mods are { name, tag }
-- where tag is the ECrabPickupTag name, e.g. "Fire".
local modrules = {}

-- The game's element tags. A weapon mod is elemental if its pickup tag is one of these.
modrules.ELEMENTS = { "Ice", "Fire", "Lightning", "Poison", "Arcane" }

local ELEMENT_SET = {}
for _, e in ipairs(modrules.ELEMENTS) do ELEMENT_SET[e] = true end

function modrules.isElemental(tag)
    return ELEMENT_SET[tag] == true
end

function modrules.hasElemental(mods)
    for _, m in ipairs(mods or {}) do
        if modrules.isElemental(m.tag) then return true end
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
    return string.format("%s: you need an elemental weapon mod (%s) before you can start the run",
        label, table.concat(modrules.ELEMENTS, ", "))
end

return modrules
