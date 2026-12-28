-- Session additions for loadout challenges: ctx.run, onSwitch (lobby switch callback)
-- and canStart (start requirements), plus their registry validation.
local t = require("lib.t")
local F = require("lib.fixtures")
local registry = require("core.registry")
local S = F.S

local LOBBY = S("Lobby", "WaitingToStart", 0, "Gold")

local function challenge(id, extra)
    local c = { id = id, name = "C " .. id, description = "d", scope = "whole_run" }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end

local function loadOne(def)
    local logs = {}
    local list = registry.load({ def.id }, function() return def end, function(s) logs[#logs + 1] = s end)
    return list, logs
end

------------------------------------------------------------------------
-- ctx.run
------------------------------------------------------------------------

local function runSpy(id)
    local c = challenge(id)
    c.seen = {}
    c.activate = function(ctx) c.seen[#c.seen + 1] = { "on", ctx.run } end
    c.deactivate = function(ctx) c.seen[#c.seen + 1] = { "off", ctx.run } end
    return c
end

t.test("a new run gives effects ctx.run with isNew = true", function()
    local c = runSpy("r")
    local env = F.newSession({ c })
    env.session:update(LOBBY)
    env.session:setOn("r", true)
    env.session:update(S("NewRun", "PortalCountdown", 0, "Gold"))
    t.eq(c.seen, { { "on", { isNew = true, restored = false, difficulty = "Gold", keep = {} } } })
end)

t.test("a continued run gives ctx.run with isNew = false and restored = true", function()
    local c = runSpy("r")
    local store = F.memoryStore()
    store:save("run", { difficulty = "Ruby", ids = { "r" }, victory = false, credited = {} })
    local env = F.newSession({ c }, store)
    env.session:update(S("Lobby", "WaitingToStart", 0, "Ruby"))
    env.session:update(S("ContinueRun", "PortalCountdown", 0, "Ruby"))
    t.eq(c.seen, { { "on", { isNew = false, restored = true, difficulty = "Ruby", keep = {} } } })
end)

t.test("deactivate also gets ctx.run", function()
    local c = runSpy("r")
    local env = F.newSession({ c })
    env.session:update(LOBBY)
    env.session:setOn("r", true)
    env.session:update(S("Arena", "StartedIsland", 1, "Gold"))
    env.session:update(LOBBY)
    t.eq(c.seen[2], { "off", { isNew = true, restored = false, difficulty = "Gold", keep = {} } })
end)

------------------------------------------------------------------------
-- onSwitch
------------------------------------------------------------------------

local function switchSpy(id, answer)
    local c = challenge(id)
    c.calls = {}
    c.onSwitch = function(ctx, on)
        assert(type(ctx.log) == "function" and type(ctx.notify) == "function" and ctx.services and ctx.challenge == c)
        c.calls[#c.calls + 1] = on
        if type(answer) == "function" then return answer(on) end
        return answer
    end
    return c
end

t.test("onSwitch is called with true / false when the lobby switch changes", function()
    local c = switchSpy("s")
    local env = F.newSession({ c })
    env.session:update(LOBBY)
    t.eq(env.session:setOn("s", true), true)
    t.eq(env.session:setOn("s", false), true)
    t.eq(c.calls, { true, false })
end)

t.test("onSwitch is not called when the switch doesn't actually change", function()
    local c = switchSpy("s")
    local env = F.newSession({ c })
    env.session:update(LOBBY)
    env.session:setOn("s", false)
    env.session:setOn("s", true)
    env.session:setOn("s", true)
    t.eq(c.calls, { true })
end)

t.test("onSwitch returning false refuses switching on", function()
    local c = switchSpy("s", false)
    local env = F.newSession({ c })
    env.session:update(LOBBY)
    t.eq(env.session:setOn("s", true), false)
    t.eq(env.session:isOn("s"), false)
end)

t.test("an onSwitch error refuses switching on and is logged", function()
    local c = switchSpy("s", function() error("kaboom") end)
    local env = F.newSession({ c })
    env.session:update(LOBBY)
    t.eq(env.session:setOn("s", true), false)
    t.eq(env.session:isOn("s"), false)
    t.eq(F.countMatching(env.logs, "kaboom"), 1)
end)

t.test("switching off always works, even if onSwitch fails or says false", function()
    local c = switchSpy("s", function(on) if not on then error("nope") end end)
    local env = F.newSession({ c })
    env.session:update(LOBBY)
    env.session:setOn("s", true)
    t.eq(env.session:setOn("s", false), true)
    t.eq(env.session:isOn("s"), false)
    t.eq(F.countMatching(env.logs, "nope"), 1)
end)

t.test("onSwitch is never called during a run (switches are locked)", function()
    local c = switchSpy("s")
    local env = F.newSession({ c })
    env.session:update(LOBBY)
    env.session:update(S("Arena", "StartedIsland", 1, "Gold"))
    t.eq(env.session:setOn("s", true), false)
    t.eq(c.calls, {})
end)

------------------------------------------------------------------------
-- canStart (start requirements)
------------------------------------------------------------------------

t.test("startBlockers lists switched-on challenges whose canStart says no", function()
    local ok = challenge("ok", { canStart = function() return true end })
    local no = challenge("no", { canStart = function(ctx)
        assert(ctx.services and ctx.challenge and ctx.log)
        return false, "need a thing"
    end })
    local off = challenge("off", { canStart = function() return false, "never asked" end })
    local env = F.newSession({ ok, no, off })
    env.session:update(LOBBY)
    env.session:setOn("ok", true)
    t.eq(env.session:startBlockers(), {})
    env.session:setOn("no", true)
    t.eq(env.session:startBlockers(), { { id = "no", name = "C no", message = "need a thing" } })
end)

t.test("start requirements are checked once per poll, again after a switch change", function()
    local calls, equipped = 0, false
    local c = challenge("c", { canStart = function() calls = calls + 1 return equipped, "equip it" end })
    local env = F.newSession({ c, challenge("d") })
    env.session:update(LOBBY)
    env.session:setOn("c", true)
    for _ = 1, 3 do t.eq(#env.session:startBlockers(), 1) end
    t.eq(calls, 1)
    equipped = true
    t.eq(#env.session:startBlockers(), 1, "same poll: shared answer")
    env.session:update(LOBBY)
    t.eq(#env.session:startBlockers(), 0, "next poll: checked again")
    t.eq(calls, 2)
    env.session:setOn("d", true)
    env.session:startBlockers()
    t.eq(calls, 3, "a switch change checks again")
end)

t.test("a canStart error never blocks the start (and is logged)", function()
    local bad = challenge("bad", { canStart = function() error("broken") end })
    local env = F.newSession({ bad })
    env.session:update(LOBBY)
    env.session:setOn("bad", true)
    t.eq(env.session:startBlockers(), {})
    t.eq(F.countMatching(env.logs, "broken"), 1)
end)

t.test("a refusal without a message gets a default one", function()
    local c = challenge("c", { canStart = function() return false end })
    local env = F.newSession({ c })
    env.session:update(LOBBY)
    env.session:setOn("c", true)
    t.eq(env.session:startBlockers()[1].message, "C c: you can't start the run yet")
end)

t.test("there are no start blockers during a run", function()
    local c = challenge("c", { canStart = function() return false, "x" end })
    local env = F.newSession({ c })
    env.session:update(LOBBY)
    env.session:setOn("c", true)
    env.session:update(S("Arena", "StartedIsland", 1, "Gold"))
    t.eq(env.session:startBlockers(), {})
end)

------------------------------------------------------------------------
-- registry
------------------------------------------------------------------------

t.test("registry accepts onSwitch and canStart functions", function()
    local list, logs = loadOne(challenge("a", { onSwitch = function() end, canStart = function() end }))
    t.eq(#list, 1)
    t.eq(logs, {})
end)

t.test("registry rejects non-function onSwitch / canStart", function()
    for _, key in ipairs({ "onSwitch", "canStart" }) do
        local list, logs = loadOne(challenge("a", { [key] = "yes" }))
        t.eq(#list, 0, key)
        t.ok(logs[1]:find(key, 1, true), logs[1])
    end
end)

------------------------------------------------------------------------
-- loadout = {...} (core/startloadout.lua)
------------------------------------------------------------------------

local MINIGUN = { weapon = { allow = function(w) return w.name == "Minigun" end, reason = "Minigun only" },
    need = "equip the Minigun to start the run" }

local function loadoutServices(current)
    local items = require("core.itemrules").new()
    return { items = items, loadout = { current = function() return current end,
        candidates = function() return {} end } }
end

t.test("loadout requirement shows in startBlockers with the challenge name", function()
    local cur = { weapon = { name = "Auto Rifle" } }
    local env = F.newSession({ challenge("g", { loadout = MINIGUN }) }, nil, loadoutServices(cur))
    env.session:update(LOBBY)
    env.session:setOn("g", true)
    t.eq(env.session:startBlockers(), { { id = "g", name = "C g", message = "C g: equip the Minigun to start the run" } })
    cur.weapon = { name = "Minigun" }
    env.session:update(LOBBY)
    t.eq(env.session:startBlockers(), {})
end)

t.test("a loadout requirement comes before canStart", function()
    local c = challenge("g", { loadout = MINIGUN, canStart = function() return false, "C g: other thing" end })
    local env = F.newSession({ c }, nil, loadoutServices({ weapon = { name = "Auto Rifle" } }))
    env.session:update(LOBBY)
    env.session:setOn("g", true)
    t.eq(env.session:startBlockers()[1].message, "C g: equip the Minigun to start the run")
end)

t.test("loadout item rule is added on activate and removed on deactivate", function()
    local services = loadoutServices({ weapon = { name = "Minigun" } })
    local env = F.newSession({ challenge("g", { loadout = MINIGUN }) }, nil, services)
    env.session:update(LOBBY)
    env.session:setOn("g", true)
    env.session:update(S("Arena", "StartedIsland", 1, "Gold"))
    local verdict, who = services.items:verdict({ category = "Weapon", name = "Auto Rifle", rarity = "Common" })
    t.eq({ verdict, who }, { "locked", "C g: Minigun only" })
    env.session:update(S("Arena", "AllPlayersEliminated", 1, "Gold"))
    t.eq(services.items:isEmpty(), true)
end)

return t.run()
