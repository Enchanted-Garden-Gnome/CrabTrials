-- Challenges with lobby = true are also in effect in the lobby while switched on (practice on the
-- target dummies); the run takes over from there.
local t = require("lib.t")
local F = require("lib.fixtures")
local S = F.S

local function spy(id, extra)
    local c = { id = id, name = "Spy " .. id, description = "d", scope = "active_islands", on = 0, off = 0, runs = {} }
    c.activate = function(ctx) c.on = c.on + 1 c.runs[#c.runs + 1] = ctx.run end
    c.deactivate = function() c.off = c.off + 1 end
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end

t.test("a lobby challenge works in the lobby while switched on", function()
    local c = spy("a", { lobby = true })
    local env = F.newSession({ c })
    env.session:update(S("Lobby", "WaitingToStart", 0, "Gold"))
    t.eq(c.on, 0)
    env.session:setOn("a", true)
    t.eq({ c.on, c.off }, { 1, 0 })
    t.eq(c.runs[1].lobby, true)
    env.session:setOn("a", false)
    t.eq({ c.on, c.off }, { 1, 1 })
end)

t.test("the run takes over from the lobby, and it comes back in the lobby", function()
    local c = spy("a", { lobby = true })
    local env = F.newSession({ c })
    env.session:update(S("Lobby", "WaitingToStart", 0, "Gold"))
    env.session:setOn("a", true)
    env.session:update(S("Arena", "PortalCountdown", 1, "Gold"))
    t.eq({ c.on, c.off }, { 1, 1 }, "lobby effect off as the run starts")
    env.session:update(S("Arena", "StartedIsland", 1, "Gold"))
    t.eq({ c.on, c.off }, { 2, 1 }, "the run's own (active islands) effect")
    env.session:update(S("Arena", "ClearedIsland", 1, "Gold"))
    env.session:update(S("Lobby", "WaitingToStart", 0, "Gold"))
    t.eq({ c.on, c.off }, { 3, 2 }, "back in the lobby: on again")
end)

t.test("challenges without lobby = true stay off in the lobby", function()
    local c = spy("b")
    local env = F.newSession({ c })
    env.session:update(S("Lobby", "WaitingToStart", 0, "Gold"))
    env.session:setOn("b", true)
    t.eq(c.on, 0)
end)

t.test("the damage and control challenges are lobby challenges", function()
    for _, id in ipairs({ "no_shooting", "no_melee", "no_abilities", "no_attacks", "feelin_lucky", "grounded",
        "backasswards", "rebind_purgatory", "rebind_hell", "rebind_roulette" }) do
        t.eq(require("challenges." .. id).lobby, true, id)
    end
end)


t.test("challenges that can't be combined: switching on the second is refused with a message", function()
    local a = spy("a", { incompatible = { "b" } })
    local b = spy("b", { lobby = true })
    local c = spy("c")
    local env = F.newSession({ a, b, c })
    env.session:update(S("Lobby", "WaitingToStart", 0, "Gold"))
    t.eq(env.session:setOn("b", true), true)
    t.eq(env.session:setOn("a", true), false)
    t.eq(env.session:isOn("a"), false)
    t.eq(env.notes[#env.notes], "Spy a can't be combined with Spy b")
    t.eq(env.session:setOn("c", true), true, "unrelated challenges are fine")
    env.session:setOn("b", false)
    t.eq(env.session:setOn("a", true), true, "fine once the other is off")
    t.eq(env.session:setOn("b", true), false, "and the other way round")
    t.eq(b.on, 1, "the refused switch-on never activated it")
    t.eq(env.session:incompatibleNames("b"), { "Spy a" })
end)

return t.run()
