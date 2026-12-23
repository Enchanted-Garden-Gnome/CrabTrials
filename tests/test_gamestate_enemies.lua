-- gamestate.enemies: the enemies No Melee's shield exception looks at.
local t = require("lib.t")
local gamestate = require("game.state")
local blocklist = require("core.blocklist")

-- ECrabEnemyBuff: 0 = None, 1 = Shielded
local function enemy(className, buff, eliminated)
    return {
        EnemyBuff = buff or 0, bIsEliminated = eliminated or false,
        IsValid = function() return true end,
        GetClass = function()
            return { GetFName = function() return { ToString = function() return className end } end }
        end,
    }
end

local SNAIL = "BP_Enemy_ImmortalSnail_C"

local function onlyShielded(list)
    local real = FindAllOf
    FindAllOf = function(class) return class == "CrabEnemyC" and list or nil end
    local ok, result = pcall(function() return blocklist.onlyShielded(gamestate.enemies()) end)
    FindAllOf = real
    if not ok then error(result, 0) end
    return result
end

t.test("immortal snails don't count: a shielded enemy with snails around is still the only one left", function()
    t.eq(onlyShielded({ enemy("BP_Enemy_Crab_C", 1), enemy(SNAIL) }), true)
    t.eq(onlyShielded({ enemy(SNAIL), enemy("BP_Enemy_Crab_C", 1), enemy(SNAIL), enemy("BP_Enemy_Hornet_C", 1) }), true)
end)

t.test("an unshielded enemy still keeps melee off, snails or not", function()
    t.eq(onlyShielded({ enemy("BP_Enemy_Crab_C", 1), enemy("BP_Enemy_Slug_C"), enemy(SNAIL) }), false)
    t.eq(onlyShielded({ enemy("BP_Enemy_Crab_C", 1), enemy("BP_Enemy_Slug_C") }), false)
end)

t.test("nothing but snails left is the same as no enemies left", function()
    t.eq(onlyShielded({ enemy(SNAIL), enemy(SNAIL, 1) }), false)
end)

t.test("eliminated enemies and the lobby's target dummies don't count", function()
    t.eq(onlyShielded({ enemy("BP_Enemy_Crab_C", 1), enemy("BP_Enemy_Slug_C", 0, true), enemy("BP_Enemy_TargetDummy_C") }), true)
end)

return t.run()
