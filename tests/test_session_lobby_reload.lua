-- A freshly loaded lobby map (back from a run, or "Quit to lobby" while already in the lobby)
-- starts every switched-on challenge over: its lobby effect is switched off, onSwitch(on) runs
-- again (so lobby gifts like Aura Rizzler's Damage Aura come back), and the lobby effect goes on.
-- main.lua puts state.mapLoad (a count of loaded maps) in the state once the player is ready.
local t = require("lib.t")
local F = require("lib.fixtures")
local S = F.S

local function lobby(mapLoad)
    local st = S("Lobby", "WaitingToStart", 0, "Gold")
    st.mapLoad = mapLoad
    return st
end

-- onSwitch answers come from `answers` in order (true when it runs out).
local function spy(id, extra, answers)
    local c = { id = id, name = "Spy " .. id, description = "d", scope = "active_islands", on = 0, off = 0,
        calls = {} }
    c.activate = function() c.on = c.on + 1 end
    c.deactivate = function() c.off = c.off + 1 end
    c.onSwitch = function(_, on)
        c.calls[#c.calls + 1] = on
        local answer = answers and answers[#c.calls]
        if answer == nil then return true end
        return answer
    end
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end

t.test("quitting to the lobby from the lobby runs onSwitch again", function()
    local c = spy("a")
    local env = F.newSession({ c })
    env.session:update(lobby(1))
    env.session:setOn("a", true)
    env.session:update(lobby(1))
    t.eq(c.calls, { true }, "same lobby map: nothing again")
    env.session:update(lobby(2))
    t.eq(c.calls, { true, true }, "new lobby map: applied again")
    env.session:update(lobby(2))
    t.eq(c.calls, { true, true }, "only once per lobby map")
    t.eq(env.session:isOn("a"), true)
end)

t.test("a lobby challenge's effect is switched off and on again on a new lobby map", function()
    local c = spy("a", { lobby = true })
    local env = F.newSession({ c })
    env.session:update(lobby(1))
    env.session:setOn("a", true)
    t.eq({ c.on, c.off }, { 1, 0 })
    env.session:update(lobby(2))
    t.eq({ c.on, c.off }, { 2, 1 })
end)

t.test("back from a run: onSwitch again and the lobby effect on once", function()
    local c = spy("a", { lobby = true })
    local env = F.newSession({ c })
    env.session:update(lobby(1))
    env.session:setOn("a", true)
    local run = S("NewRun", "PortalCountdown", 0, "Gold")
    run.mapLoad = 2
    env.session:update(run)
    t.eq({ c.on, c.off }, { 1, 1 }, "lobby effect off as the run starts")
    env.session:update(lobby(3))
    t.eq(c.calls, { true, true })
    t.eq({ c.on, c.off }, { 2, 1 }, "on again once, not switched off twice")
    t.eq(env.session:phase(), "lobby")
end)

t.test("switches that are off are left alone", function()
    local c = spy("a", { lobby = true })
    local env = F.newSession({ c })
    env.session:update(lobby(1))
    env.session:update(lobby(2))
    t.eq(c.calls, {})
    t.eq({ c.on, c.off }, { 0, 0 })
end)

t.test("a challenge that can't be applied again is switched off and chat says so", function()
    local c = spy("a", { lobby = true }, { true, false })
    local env = F.newSession({ c })
    env.session:update(lobby(1))
    env.session:setOn("a", true)
    env.session:update(lobby(2))
    t.eq(env.session:isOn("a"), false)
    t.eq({ c.on, c.off }, { 1, 1 }, "its lobby effect stays off")
    t.eq(env.notes[#env.notes], "Spy a was switched off: it couldn't be applied again")
end)

t.test("an onSwitch error on the new lobby map switches it off and is logged", function()
    local c = spy("a")
    local env = F.newSession({ c })
    env.session:update(lobby(1))
    env.session:setOn("a", true)
    c.onSwitch = function() error("kaboom") end
    env.session:update(lobby(2))
    t.eq(env.session:isOn("a"), false)
    t.eq(F.countMatching(env.logs, "kaboom"), 1)
end)

t.test("no map count yet (player not ready): waits, then applies once it comes", function()
    local c = spy("a", { lobby = true })
    local env = F.newSession({ c })
    env.session:update(lobby(1))
    env.session:setOn("a", true)
    env.session:update(lobby(nil))
    t.eq(c.calls, { true })
    env.session:update(lobby(2))
    t.eq(c.calls, { true, true })
end)

t.test("a run never reapplies, whatever the map count does", function()
    local c = spy("a", { scope = "whole_run" })
    local env = F.newSession({ c })
    env.session:update(lobby(1))
    env.session:setOn("a", true)
    for n = 2, 4 do
        local st = S("Arena", "StartedIsland", n - 1, "Gold")
        st.mapLoad = n
        env.session:update(st)
    end
    t.eq(c.calls, { true })
    t.eq({ c.on, c.off }, { 1, 0 })
end)

return t.run()
