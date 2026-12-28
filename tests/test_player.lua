-- game/player.lua's hit listeners: the game's "you took damage" event, told apart by armor / health.
local t = require("lib.t")

local hooks = {}
RegisterHook = function(name, fn) hooks[name:match("[^:]+$")] = fn end

local function object(address, fields)
    local o = fields or {}
    o.IsValid = function() return true end
    o.GetAddress = function() return address end
    return o
end
local function param(v) return { get = function() return v end } end

local HIT = { Armor = 1, ArmorBreak = 2, Health = 3, Crit = 4 }
local ps = object(10, { DamageTaken = 0 })
local me, other = object(1, { PlayerState = ps }), object(2, { PlayerState = object(20, { DamageTaken = 999 }) })
local logs = {}
local player = require("game.player").new {
    gamestate = { localController = function() return me end,
        enumName = function(_, v) for n, i in pairs(HIT) do if i == v then return n end end end },
    log = function(s) logs[#logs + 1] = s end,
}
player:install()

t.test("a hit listener hears the damage counter and whether armor took the hit", function()
    local heard = {}
    player:onHit("a", function(taken, armor) heard[#heard + 1] = { taken, armor } end)
    for i, kind in ipairs({ "Armor", "ArmorBreak", "Health", "Crit" }) do
        ps.DamageTaken = i * 10
        hooks.ClientOnTookDamage(param(me), param(HIT[kind]))
    end
    t.eq(heard, { { 10, true }, { 20, true }, { 30, false }, { 40, false } })
end)

t.test("other players' hits and removed listeners stay quiet; a failing one is logged", function()
    local n = 0
    player:onHit("a", function() n = n + 1 end)
    hooks.ClientOnTookDamage(param(other), param(HIT.Armor))
    t.eq(n, 0)
    player:onHit("a", function() error("boom") end)
    hooks.ClientOnTookDamage(param(me), param(HIT.Armor))
    t.eq(#logs, 1)
    player:onHit("a", function() n = n + 1 end)
    player:offHit("a")
    hooks.ClientOnTookDamage(param(me), param(HIT.Armor))
    t.eq(n, 0)
end)

return t.run()
