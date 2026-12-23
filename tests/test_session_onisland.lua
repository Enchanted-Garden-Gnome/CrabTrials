-- The optional onIsland(ctx) challenge callback: called for active challenges when the
-- island number changes during a run (not for the island a run starts or continues on).
local t = require("lib.t")
local F = require("lib.fixtures")
local registry = require("core.registry")
local S = F.S

local LOBBY = S("Lobby", "WaitingToStart", 0, "Gold")

local function islandSpy(id, scope)
    local c = { id = id, name = "Spy " .. id, description = "d", scope = scope or "whole_run", islands = {} }
    c.activate = function() end
    c.deactivate = function() end
    c.onIsland = function(ctx)
        assert(type(ctx.notify) == "function" and ctx.services and ctx.challenge == c)
        c.islands[#c.islands + 1] = ctx.state.island
    end
    return c
end

local function startRun(env, ids)
    env.session:update(LOBBY)
    for _, id in ipairs(ids) do env.session:setOn(id, true) end
    env.session:update(S("Arena", "PortalCountdown", 1, "Gold"))
end

t.test("onIsland fires when the island number changes, not for the first island", function()
    local c = islandSpy("w")
    local env = F.newSession({ c })
    startRun(env, { "w" })
    env.session:update(S("Arena", "StartedIsland", 1, "Gold"))
    env.session:update(S("Arena", "ClearedIsland", 1, "Gold"))
    t.eq(c.islands, {})
    env.session:update(S("Shop", "PortalCountdown", 2, "Gold"))
    env.session:update(S("Shop", "StartedIsland", 2, "Gold"))
    env.session:update(S("Elite", "StartedIsland", 3, "Gold"))
    t.eq(c.islands, { 2, 3 })
end)

t.test("onIsland is not called for switched-off or inactive challenges", function()
    local on = islandSpy("on")
    local off = islandSpy("off")
    local fight = islandSpy("fight", "active_islands")
    local env = F.newSession({ on, off, fight })
    startRun(env, { "on", "fight" })
    env.session:update(S("Shop", "StartedIsland", 2, "Gold"))       -- shop: fight not active
    t.eq(on.islands, { 2 })
    t.eq(off.islands, {})
    t.eq(fight.islands, {})
    env.session:update(S("Arena", "StartedIsland", 3, "Gold"))      -- fight active again
    t.eq(fight.islands, { 3 })
end)

t.test("a continued run starts a fresh baseline; no call on run end", function()
    local c = islandSpy("w")
    local env = F.newSession({ c })
    startRun(env, { "w" })
    env.session:update(S("Arena", "StartedIsland", 2, "Gold"))
    env.session:update(S("Arena", "StartedIsland", 5, "Gold"))
    t.eq(c.islands, { 2, 5 })
    env.session:update(LOBBY)
    env.session:update(S("Arena", "StartedIsland", 4, "Gold"))       -- continue at 4 (the last autosave)
    t.eq(env.session:onIds(), { "w" })
    t.eq(c.islands, { 2, 5 })
    env.session:update(S("Arena", "AllPlayersEliminated", 6, "Gold"))
    t.eq(c.islands, { 2, 5 })
end)

t.test("a failing onIsland is logged and the session keeps going", function()
    local c = islandSpy("w")
    c.onIsland = function() error("boom") end
    local env = F.newSession({ c })
    startRun(env, { "w" })
    env.session:update(S("Arena", "StartedIsland", 2, "Gold"))
    t.eq(F.countMatching(env.logs, "challenge w onIsland failed"), 1)
    env.session:update(S("Arena", "ClearedIsland", 2, "Gold"))
    t.eq(env.session:phase(), "run")
end)

local function fakeRequire(modules)
    return function(name)
        local v = modules[name]
        if v == nil then error("module '" .. name .. "' not found") end
        return v
    end
end

t.test("registry accepts onIsland functions and rejects other values", function()
    local logs = {}
    local base = function(id, onIsland)
        return { id = id, name = id, description = "d", scope = "whole_run", onIsland = onIsland }
    end
    local list = registry.load({ "good", "bad" }, fakeRequire {
        ["challenges.good"] = base("good", function() end),
        ["challenges.bad"] = base("bad", "nope"),
    }, function(s) logs[#logs + 1] = s end)
    t.eq(#list, 1)
    t.eq(list[1].id, "good")
    t.eq(#logs, 1)
    t.ok(logs[1]:find("onIsland must be a function", 1, true), logs[1])
end)

return t.run()
