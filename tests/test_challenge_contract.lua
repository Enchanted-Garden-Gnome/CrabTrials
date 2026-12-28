-- The contract every challenge keeps: whatever activate sets up, deactivate takes down again.
-- Runs every real challenge against the real core services (fakes only for the game-side ones).
local t = require("lib.t")
local config = require("config")
local registry = require("core.registry")
local session = require("core.session")

local RUNS = {
    { label = "new run", run = { isNew = true, restored = false, difficulty = "Gold" } },
    { label = "continued run", run = { isNew = false, restored = true, difficulty = "Gold" } },
    { label = "lobby", run = { isNew = false, restored = false, lobby = true }, lobbyOnly = true },
}

local function newServices()
    local env = { wants = {}, hitListeners = {}, meterShown = false }
    local _, loadout = require("lib.fakeloadout").new()
    env.services = {
        items = require("core.itemrules").new(),
        world = require("core.worldrules").new(),
        damage = require("core.blocklist").new(config.DamageTypes),
        controls = require("core.controls").new { clock = os.clock },
        watch = require("core.watchers").new(function() end),
        equip = {
            want = function(_, owner) env.wants[owner] = true end,
            release = function(_, owner) env.wants[owner] = nil end,
        },
        loadout = loadout,
        player = {
            damageTaken = function() return 0 end, isDead = function() return false end,
            kill = function() end, stopKill = function() end,
            onHit = function(_, owner, fn) env.hitListeners[owner] = fn end,
            offHit = function(_, owner) env.hitListeners[owner] = nil end,
        },
        meter = { show = function() env.meterShown = true end, hide = function() env.meterShown = false end },
        randomizer = { trigger = function() return true end },
        rng = function() return 1 end,
        lobby = { modifiers = function() return {} end },
    }
    return env
end

local function leftovers(env)
    local s, out = env.services, {}
    if not s.items:isEmpty() then out[#out + 1] = "item rules" end
    if not s.world:isClear() then out[#out + 1] = "world rules" end
    if not s.damage:isClear() then out[#out + 1] = "damage blocks" end
    if not s.controls:isEmpty() then out[#out + 1] = "control claims" end
    if not s.watch:isEmpty() then out[#out + 1] = "watchers" end
    if next(env.wants) ~= nil then out[#out + 1] = "loadout wants" end
    if next(env.hitListeners) ~= nil then out[#out + 1] = "hit listeners" end
    if env.meterShown then out[#out + 1] = "the meter" end
    return out
end

local list = registry.load(require("lib.challengelist")(), require, function() end)
for _, c in ipairs(list) do
    if c.activate or c.loadout then
        for _, r in ipairs(RUNS) do
            if c.lobby or not r.lobbyOnly then
                t.test(c.id .. " (" .. r.label .. ") cleans up after itself", function()
                    local env = newServices()
                    local ctx = { log = function() end, notify = function() end, services = env.services, challenge = c,
                        state = { island = 1, matchState = "StartedIsland", islandType = "Arena" }, run = r.run }
                    session.activateEffect(c, ctx)
                    -- watchers run at least once, as they would in a real run
                    env.services.watch:run(ctx.state)
                    session.deactivateEffect(c, ctx)
                    t.eq(leftovers(env), {}, c.id .. " (" .. r.label .. ") leaves")
                end)
            end
        end
    end
end

return t.run()
