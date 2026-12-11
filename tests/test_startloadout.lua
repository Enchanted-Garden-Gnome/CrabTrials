-- core/startloadout.lua: a challenge's declared starting loadout (loadout = { weapon = {...}, need = ... }).
local t = require("lib.t")
local startloadout = require("core.startloadout")

local MINIGUN = {
    weapon = { allow = function(w) return w.name == "Minigun" end, reason = "Minigun only" },
    need = "equip the Minigun to start the run",
}
local SLOW = {
    weapon = { allow = function(w) return w.speed == nil or w.speed < 15000 end, reason = "slow weapons only" },
    need = function(bad) return bad.weapon.name .. " is too fast" end,
}
local BANS = {
    weapon = { allow = function(w) return w.name ~= "Lightning Scepter" end, reason = "no Lightning Scepter", lockPickups = false },
    ability = { allow = function(a) return a.name ~= "Grappling Hook" end, reason = "no Grappling Hook", lockPickups = false },
    melee = { allow = function(m) return m.name ~= "Hammer" end, reason = "no Hammer", lockPickups = false },
    need = function(bad)
        local names = {}
        for _, slot in ipairs({ "weapon", "ability", "melee" }) do
            if bad[slot] then names[#names + 1] = bad[slot].name end
        end
        return "unequip " .. table.concat(names, " and ") .. " to start the run"
    end,
}

t.test("startloadout: allowed loadout passes, wrong one gives need", function()
    t.eq(startloadout.blocker(MINIGUN, { weapon = { name = "Minigun" } }), nil)
    t.eq(startloadout.blocker(MINIGUN, { weapon = { name = "Auto Rifle" } }), "equip the Minigun to start the run")
end)

t.test("startloadout: need can be a function of the bad slots", function()
    local cur = { weapon = { name = "Lightning Scepter" }, ability = { name = "Grenade" }, melee = { name = "Hammer" } }
    t.eq(startloadout.blocker(BANS, cur), "unequip Lightning Scepter and Hammer to start the run")
end)

t.test("startloadout: unknown current / unknown speed never blocks", function()
    t.eq(startloadout.blocker(MINIGUN, nil), nil)
    t.eq(startloadout.blocker(MINIGUN, { ability = { name = "Grenade" } }), nil, "no weapon entry")
    t.eq(startloadout.blocker(SLOW, { weapon = { name = "Weird" } }), nil)
    t.eq(startloadout.blocker(SLOW, { weapon = { name = "Auto Rifle", speed = 75000 } }), "Auto Rifle is too fast")
end)

t.test("startloadout: item rule locks other weapons with the reason, uses candidate speeds", function()
    local rule = startloadout.itemRule(SLOW, { weapon = { { name = "Ice Staff", speed = 10000 },
        { name = "Auto Rifle", speed = 75000 } } })
    t.eq({ rule({ category = "Weapon", name = "Auto Rifle" }) }, { "locked", "slow weapons only" })
    t.eq({ rule({ category = "Weapon", name = "Ice Staff" }) }, {})
    t.eq({ rule({ category = "Weapon", name = "Never Seen" }) }, {}, "unknown speed: allowed")
    t.eq({ rule({ category = "Perk", name = "Auto Rifle" }) }, {})
    local mini = startloadout.itemRule(MINIGUN, {})
    t.eq({ mini({ category = "Weapon", name = "Auto Rifle" }) }, { "locked", "Minigun only" })
end)

t.test("startloadout: lockPickups = false adds no rule", function()
    t.eq(startloadout.itemRule(BANS, {}), nil)
end)

t.test("startloadout: validate rejects an unknown slot, a missing allow and a missing need", function()
    t.eq(startloadout.validate(MINIGUN), nil)
    t.eq(startloadout.validate(BANS), nil)
    t.ok(startloadout.validate({ hat = { allow = function() return true end }, need = "x" }), "unknown slot")
    t.ok(startloadout.validate({ weapon = { reason = "r" }, need = "x" }), "missing allow")
    t.ok(startloadout.validate({ weapon = { allow = function() return true end } }), "missing need")
    t.ok(startloadout.validate({ need = "x" }), "no slot at all")
    t.ok(startloadout.validate("nope"), "not a table")
end)

return t.run()
